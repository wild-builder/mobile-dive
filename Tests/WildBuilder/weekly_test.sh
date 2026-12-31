#!/bin/bash
# Recreate each Actions job in a fresh clone. Git can only contact local files.
set -euo pipefail
root=$(cd "$(dirname "$0")/../.." && pwd)
temp=$(mktemp -d)
trap 'rm -rf "$temp"' EXIT
unset $(git rev-parse --local-env-vars)
unset GIT_CONFIG_COUNT GIT_TEMPLATE_DIR
export HOME="$temp" GITHUB_ENV="$temp/env" GITHUB_PATH="$temp/path" GITHUB_STATE="$temp/state"
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 GIT_ALLOW_PROTOCOL=file
export GIT_AUTHOR_NAME=Test GIT_AUTHOR_EMAIL=test@example.invalid
export GIT_COMMITTER_NAME=Test GIT_COMMITTER_EMAIL=test@example.invalid
export GITHUB_REPOSITORY=wild-builder/mobile-dive GITHUB_REF=refs/heads/wild
export GITHUB_OUTPUT="$temp/output" GITHUB_STEP_SUMMARY="$temp/summary"
export FIXTURE="$temp" PATH="$temp:$PATH" GH_TOKEN=fake GITHUB_TOKEN=fake
cd "$temp"
cat >gh <<'STUB'
#!/bin/bash
set -eu
[[ $1 == pr && " $* " == *" --repo wild-builder/mobile-dive "* && " $* " == *" --base wild "* ]]
action=$2
shift 2
while [[ $# -gt 0 && $1 != --head ]]; do shift; done
[[ $2 =~ ^sync/upstream-[0-9]{8}-[0-9a-f]{10}$ ]]
marker="$FIXTURE/${2##*/}"
url="https://github.com/wild-builder/mobile-dive/pull/1"
case "$action" in
    list) if [[ -f $marker ]]; then echo "$url"; else echo; fi ;;
    create)
        echo "$2" >>"$FIXTURE/attempts"
        [[ ! -f $FIXTURE/deny && ! -f $marker ]] || exit 1
        touch "$marker"
        echo "$url" ;;
    *) exit 2 ;;
esac
STUB
chmod +x gh
git init -q --bare -b wild origin
git init -q --bare -b main upstream
git init -q -b main source
cd source
git remote add origin "$temp/upstream"
update() {
    git add .
    git commit -qm "$1"
    git push -q origin main
    tip=$(git rev-parse HEAD)
}
echo base >shared
update base
git push -q "$temp/origin" main main:release/1.0
git clone -q -b main "$temp/origin" "$temp/fork"
(
    cd "$temp/fork"
    git switch -qc wild
    mkdir -p Tools/WildBuilder
    cp "$root"/Tools/WildBuilder/{sync,weekly}.sh Tools/WildBuilder/
    echo local >shared
    git add .
    git commit -qm fork
    git push -q origin wild
)
remote_git() { git -C "$temp/origin" "$@"; }
export GITHUB_SHA
GITHUB_SHA=$(remote_git rev-parse wild)
release=$(remote_git rev-parse release/1.0)
job() {
    local expected=$1 result=0 clone
    shift
    clone=$(mktemp -d "$temp/job.XXXXXX")
    git clone -q "$temp/origin" "$clone"
    git -C "$clone" remote add upstream "$temp/upstream"
    : >"$GITHUB_OUTPUT"
    : >"$GITHUB_STEP_SUMMARY"
    (cd "$clone" && bash Tools/WildBuilder/weekly.sh "$@") >"$temp/log" 2>&1 || result=$?
    if [[ $expected == ok && $result != 0 || $expected == fail && $result == 0 ]]; then
        cat "$temp/log"
        echo "Unexpected status $result for $*"
        exit 1
    fi
    [[ $(remote_git rev-parse wild) == "$GITHUB_SHA" && $(remote_git rev-parse release/1.0) == "$release" ]]
}
check() {
    local before
    before=$(remote_git show-ref)
    job ok --check
    grep -qx "upstream=$tip" "$GITHUB_OUTPUT"
    grep -qx "publish=$1" "$GITHUB_OUTPUT"
    [[ $(remote_git show-ref) == "$before" ]]
}
verify_branch() {
    local branch
    branch=$(remote_git branch --format='%(refname:short)' --list "sync/upstream-*-${tip:0:10}")
    [[ $branch =~ ^sync/upstream-[0-9]{8}-[0-9a-f]{10}$ ]]
    [[ $(remote_git show -s --format=%P "$branch") == "$GITHUB_SHA $tip" ]]
    [[ $(remote_git rev-parse main) == "$tip" ]]
    [[ $(tail -1 "$temp/attempts") == "$branch" ]]
}

check false
echo first >added
update first
check true
old=$tip
echo second >added
update second
job fail --publish "$old"
[[ $(remote_git rev-parse main) == "$release" ]]
check true
job ok --publish "$tip"
verify_branch
grep -qx 'pr=1' "$GITHUB_OUTPUT"
grep -qx "head=$(remote_git rev-parse "$(tail -1 "$temp/attempts")")" "$GITHUB_OUTPUT"
before=$(remote_git show-ref)
job ok --publish "$tip"
grep -qx 'pr=1' "$GITHUB_OUTPUT"
[[ $(remote_git show-ref) == "$before" && $(wc -l <"$temp/attempts") -eq 1 ]]

echo third >added
update third
touch "$temp/deny"
job fail --publish "$tip"
verify_branch
before=$(remote_git show-ref)
rm "$temp/deny"
check true
# Refuse to submit an altered branch as an automated merge after a failed PR.
name=$(tail -1 "$temp/attempts")
saved=$(remote_git rev-parse "$name")
edit=$(remote_git commit-tree "$saved^{tree}" -p "$saved" -m 'unreviewed edit')
remote_git update-ref "refs/heads/$name" "$edit"
job fail --publish "$tip"
remote_git update-ref "refs/heads/$name" "$saved"
job ok --publish "$tip"
verify_branch
[[ $(remote_git show-ref) == "$before" && $(wc -l <"$temp/attempts") -eq 3 ]]

echo remote >shared
update conflict
job fail --check
job fail --publish "$tip"
echo base >shared
mkdir -p .github/workflows
echo changed >.github/workflows/new.yml
update workflow
job fail --check
job fail --publish "$tip"
[[ $(remote_git show-ref) == "$before" && $(wc -l <"$temp/attempts") -eq 3 ]]
git rm -q .github/workflows/new.yml
update clean
remote_git update-ref refs/heads/main "$GITHUB_SHA"
job fail --check
job fail --publish "$tip"
[[ $(remote_git rev-parse main) == "$GITHUB_SHA" ]]
echo 'Weekly checks passed for no changes, SHA drift, PR creation, deduplication, retries and blocked updates.'

#!/bin/bash
# Exercise both modes with disposable local remotes, never GitHub.
set -euo pipefail
root=$(cd "$(dirname "$0")/../.." && pwd)
temp=$(mktemp -d)
trap 'rm -rf "$temp"' EXIT
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
export GIT_AUTHOR_NAME=Test GIT_AUTHOR_EMAIL=test@example.invalid
export GIT_COMMITTER_NAME=Test GIT_COMMITTER_EMAIL=test@example.invalid
cd "$temp"
git init -q --bare -b main origin
git init -q --bare -b main upstream
git init -q -b main local
cd local
git remote add origin "$temp/origin"
git remote add upstream "$temp/upstream"
echo base >shared
git add shared
git commit -qm base
git push -q upstream main
git push -q origin main
git switch -qc wild
mkdir -p Tools/WildBuilder
cp "$root/Tools/WildBuilder/sync.sh" Tools/WildBuilder
echo local >shared
git add .
git commit -qm fork
git push -q origin wild
fork=$(git rev-parse wild)
sync_check() { bash Tools/WildBuilder/sync.sh "$@" >"$temp/result" 2>&1; }
expect_status() {
    expected=$1; shift
    actual=0; sync_check "$@" || actual=$?
    if [[ $actual != "$expected" ]]; then cat "$temp/result"; exit 1; fi
}
expect_status 0
grep -q 'No upstream' "$temp/result"
git clone -q "$temp/upstream" "$temp/other"
echo change >"$temp/other/added"
git -C "$temp/other" add added
git -C "$temp/other" commit -qm clean
git -C "$temp/other" push -q
update=$(git -C "$temp/other" rev-parse HEAD)
touch local-change
expect_status 0 --check
grep -q 'Clean merge' "$temp/result"
expect_status 2 --prepare
[[ -f local-change && $(git branch --show-current) == wild ]]
rm local-change
expect_status 0 --prepare
[[ $(git branch --show-current) == sync/upstream-* && $(git rev-parse MERGE_HEAD) == "$update" ]]
git commit -qm integration
git merge-base --is-ancestor "$update" HEAD
git merge-base --is-ancestor "$fork" HEAD
git switch -q wild
echo remote >"$temp/other/shared"
git -C "$temp/other" commit -qam conflict
git -C "$temp/other" push -q
expect_status 1 --check
grep -q '^shared$' "$temp/result"
[[ $(git rev-parse HEAD) == "$fork" && -z $(git status --porcelain) ]]
expect_status 1 --prepare
[[ $(git branch --show-current) == sync/upstream-* && -n $(git ls-files -u) ]]
git merge --abort
git switch -q wild
[[ $(git rev-parse HEAD) == "$fork" && $(git rev-parse origin/wild) == "$fork" ]]
[[ $(git rev-parse origin/main) == $(git rev-parse main) ]]
git push -q origin wild:main
expect_status 2 --check
grep -q 'diverged' "$temp/result"
echo 'Sync checks passed: no change, preview, dirty worktree, ancestry, conflicts, abort and diverged mirror.'

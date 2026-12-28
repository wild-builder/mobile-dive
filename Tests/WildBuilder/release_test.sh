#!/bin/bash
# Only disposable local repositories can be contacted by this test.
set -euo pipefail
root=$(cd "$(dirname "$0")/../.." && pwd)
temp=$(mktemp -d)
trap 'rm -rf "$temp"' EXIT
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 GIT_ALLOW_PROTOCOL=file
export GIT_AUTHOR_NAME=Test GIT_AUTHOR_EMAIL=test@example.invalid
export GIT_COMMITTER_NAME=Test GIT_COMMITTER_EMAIL=test@example.invalid
cd "$temp"
git init -q --bare -b wild origin
git init -q -b wild local
cd local
git remote add origin "file://$temp/origin"
mkdir -p Tools/WildBuilder iOS
cp "$root/Tools/WildBuilder/release.sh" Tools/WildBuilder/
remote_git() { git -C "$temp/origin" "$@"; }
expect() {
    local expected=$1 result=0
    shift
    bash Tools/WildBuilder/release.sh "$@" >"$temp/result" 2>&1 || result=$?
    if [[ $expected != "$result" ]]; then
        cat "$temp/result"
        echo "Expected $expected, got $result for $*"
        exit 1
    fi
}
build() {
    printf "    MARKETING_VERSION: '%s'\n" "${2:-1.0}" >iOS/project.yml
    echo "$1" >Tools/WildBuilder/BUILD
    git add .
    git commit --allow-empty -qm "Build $1"
}

build 65
base=$(git rev-parse HEAD)
git push -q origin wild HEAD:refs/heads/release/1.0
expect 2 --check
remote_git tag wb-1.0-b65
expect 2 --check
remote_git tag -d wb-1.0-b65 >/dev/null
remote_git tag -am stable wb-1.0-b65
before=$(git show-ref)
expect 0
grep -q wb-1.0-b65 "$temp/result"
[[ $(git show-ref) == "$before" && ! -e .git/FETCH_HEAD ]]
expect 2 --promote
expect 2 --promote "${base:0:8}"
expect 2 --promote "$base"
build 64
git push -q origin wild
expect 2 --promote "$(git rev-parse HEAD)"
build 66 1.1
git push -q origin wild
expect 2 --promote "$(git rev-parse HEAD)"
build invalid
git push -q origin wild
expect 2 --promote "$(git rev-parse HEAD)"
build 66
candidate=$(git rev-parse HEAD)
expect 2 --promote "$candidate"
build 67
git switch -qc feature
build 68
side=$(git rev-parse HEAD)
git switch -q wild
git merge -q --no-ff -s ours -m integrate feature
git push -q origin wild
expect 2 --promote "$side"
grep -q 'first-parent' "$temp/result"
git tag wb-1.0-b66 "$base"
expect 2 --promote "$candidate"
git tag -d wb-1.0-b66 >/dev/null
remote_git tag -am occupied wb-1.0-b66 "$base"
expect 2 --promote "$candidate"
[[ $(remote_git rev-parse 'wb-1.0-b66^{}') == "$base" ]]
remote_git tag -d wb-1.0-b66 >/dev/null

# Even if the server only rejects the tag, neither ref may advance.
printf '%s\n' '#!/bin/sh' 'test "$1" != refs/tags/wb-1.0-b66' >"$temp/origin/hooks/update"
chmod +x "$temp/origin/hooks/update"
expect 1 --promote "$candidate"
[[ $(remote_git rev-parse release/1.0) == "$base" && -z $(git tag -l) ]]
[[ -z $(remote_git tag -l wb-1.0-b66) ]]
rm "$temp/origin/hooks/update"
expect 0 --promote "$candidate"
expect 0 --check
[[ $(remote_git rev-parse release/1.0) == "$candidate" ]]
[[ $(remote_git cat-file -t wb-1.0-b66) == tag ]]
[[ $(remote_git rev-parse 'wb-1.0-b66^{}') == "$candidate" ]]
[[ $(remote_git rev-parse 'wb-1.0-b65^{}') == "$base" ]]
[[ $(remote_git rev-parse wild) == "$(git rev-parse HEAD)" ]]
remote_git update-ref refs/heads/wild "$base"
expect 2 --check
expect 2 --series 2.0 --check
git push -q origin wild

# Checking an uncreated series reports the verified 1.0 floor without
# creating either a local tracking ref or anything on the server.
expect 2 --series
expect 2 --series 2.1 --check
expect 2 --series 2.0 --promote
expect 2 --series 2.0 --promote "${candidate:0:8}"
expect 0 --series 1.0 --check
before=$(git show-ref)
published=$(remote_git show-ref)
expect 0 --series 2.0 --check
grep -Fq 'Verified origin/release/1.0' "$temp/result"
grep -Fq 'wb-1.0-b66' "$temp/result"
grep -Fq 'No origin/release/2.0 yet' "$temp/result"
[[ $(git show-ref) == "$before" && ! -e .git/FETCH_HEAD ]]
[[ $(remote_git show-ref) == "$published" ]]

v1tag=$(remote_git rev-parse refs/tags/wb-1.0-b66)
remote_git update-ref -d refs/heads/release/1.0
expect 2 --series 2.0 --check
remote_git update-ref refs/heads/release/1.0 "$candidate"
remote_git update-ref -d refs/tags/wb-1.0-b66
expect 2 --series 2.0 --check
remote_git tag -am mismatch wb-1.0-b66 "$base"
expect 2 --series 2.0 --check
remote_git update-ref refs/tags/wb-1.0-b66 "$v1tag"
[[ $(remote_git show-ref) == "$published" ]]

expect 2 --series 2.0 --promote "$(git rev-parse HEAD)"
grep -q 'MARKETING_VERSION 2.0' "$temp/result"
build 66 2.0
equal=$(git rev-parse HEAD)
git switch -qc redesign
build 67 2.0
side=$(git rev-parse HEAD)
git switch -q wild
git merge -q --no-ff -m 'Integrate redesign' redesign
first=$(git rev-parse HEAD)
expect 2 --series 2.0 --promote "$first"
git push -q origin wild
expect 2 --series 2.0 --promote "$side"
grep -q 'first-parent' "$temp/result"
expect 2 --series 2.0 --promote "$equal"
grep -q 'increase above 66' "$temp/result"
expect 2 --promote "$first"
grep -q 'MARKETING_VERSION 1.0' "$temp/result"

remote_git tag -am orphan wb-2.0-b1 "$base"
expect 2 --series 2.0 --check
expect 2 --series 2.0 --promote "$first"
grep -q orphaned "$temp/result"
remote_git tag -d wb-2.0-b1 >/dev/null

# Neither half of a fresh release may survive rejection of its tag.
published=$(remote_git show-ref)
printf '%s\n' '#!/bin/sh' 'test "$1" != refs/tags/wb-2.0-b67' >"$temp/origin/hooks/update"
chmod +x "$temp/origin/hooks/update"
expect 1 --series 2.0 --promote "$first"
[[ $(remote_git show-ref) == "$published" && -z $(git tag -l) ]]
rm "$temp/origin/hooks/update"
expect 0 --series 2.0 --promote "$first"
expect 0 --series 2.0 --check
grep -Fq 'Verified origin/release/2.0' "$temp/result"
[[ $(remote_git rev-parse release/2.0) == "$first" ]]
[[ $(remote_git cat-file -t wb-2.0-b67) == tag ]]
[[ $(remote_git rev-parse 'wb-2.0-b67^{}') == "$first" ]]
expect 2 --series 2.0 --promote "$first"

# Subsequent promotions must advance from the validated 2.0 tag.
build 67 2.0
equal=$(git rev-parse HEAD)
build 68 2.0
next=$(git rev-parse HEAD)
git push -q origin wild
expect 2 --series 2.0 --promote "$equal"
grep -q 'increase above 67' "$temp/result"
v2tag=$(remote_git rev-parse refs/tags/wb-2.0-b67)
remote_git update-ref refs/tags/wb-2.0-b67 "$first"
expect 2 --series 2.0 --promote "$next"
grep -q 'annotated tag wb-2.0-b67' "$temp/result"
remote_git update-ref refs/tags/wb-2.0-b67 "$v2tag"
expect 0 --series 2.0 --promote "$next"
expect 0 --series 2.0 --check
[[ $(remote_git rev-parse release/2.0) == "$next" ]]
[[ $(remote_git rev-parse 'wb-2.0-b68^{}') == "$next" ]]
[[ $(remote_git rev-parse wb-2.0-b67) == "$v2tag" ]]
expect 0 --check
grep -Fq 'Verified origin/release/1.0' "$temp/result"
[[ $(remote_git rev-parse release/1.0) == "$candidate" ]]
[[ $(remote_git rev-parse wb-1.0-b66) == "$v1tag" ]]
echo 'Release checks passed for 1.0 and 2.0 baselines, first-parent history, atomic rollback and promotion.'

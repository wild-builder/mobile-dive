#!/bin/bash
# Promote an already tested Wild Builder commit, never the working tree.
set -euo pipefail
cd "$(dirname "$0")/../.."
export GIT_NO_REPLACE_OBJECTS=1
die() { printf '%s\n' "$*" >&2; exit 2; }
series=1.0
if [[ ${1:-} == --series ]]; then
    case "${2:-}" in
        1.0|2.0) series=$2; shift 2 ;;
        *) die 'Expected --series 1.0 or --series 2.0.' ;;
    esac
fi
case "${1:---check}" in
    --check) [[ $# -le 1 ]] || die 'Unexpected argument to --check.' ;;
    --promote) [[ $# == 2 && $2 =~ ^[0-9a-f]{40}$ ]] ||
        die 'Usage: release.sh [--series 1.0|2.0] --promote <full reviewed commit SHA>' ;;
    *) die 'Usage: release.sh [--series 1.0|2.0] [--check | --promote <full reviewed commit SHA>]' ;;
esac

branch="refs/heads/release/$series"
refs=$(git ls-remote origin refs/heads/wild refs/heads/release/1.0 'refs/tags/wb-1.0-b*' \
    "$branch" "refs/tags/wb-$series-b*")
remote_oid() { awk -v ref="$1" '$2 == ref { print $1 }' <<<"$refs"; }
previous=$(remote_oid "$branch")
wild=$(remote_oid refs/heads/wild)
# A new series inherits the last verified release as its ancestry and build
# floor only. The lease must still require an absent destination branch.
baseline=$series
stable=$previous
if [[ $series == 2.0 && -z $previous ]]; then
    if grep -Eq '[[:space:]]refs/tags/wb-2\.0-b' <<<"$refs"; then
        die 'Found orphaned 2.0 release tags without origin/release/2.0.'
    fi
    baseline=1.0
    stable=$(remote_oid refs/heads/release/1.0)
fi
[[ -n $stable && -n $wild ]] || die "Missing origin/release/$baseline or origin/wild."
# Read the advertised snapshot without changing branches, tags or FETCH_HEAD.
git fetch -q --no-tags --no-write-fetch-head --refmap= origin "$stable" "$wild"

read_build() {
    local version number series=$2
    version=$(git show "$1:iOS/project.yml" | awk '$1 == "MARKETING_VERSION:" { print $2 }')
    [[ $version == "'$series'" || $version == "\"$series\"" || $version == "$series" ]] ||
        die "Expected MARKETING_VERSION $series at $1."
    number=$(git show "$1:Tools/WildBuilder/BUILD")
    [[ $number =~ ^[1-9][0-9]*$ ]] || die "Invalid BUILD at $1."
    printf '%s\n' "$number"
}

current=$(read_build "$stable" "$baseline")
tag="wb-$baseline-b$current"
[[ $(remote_oid "refs/tags/$tag^{}") == "$stable" ]] ||
    die "Missing or mismatched annotated tag $tag on origin."
git merge-base --is-ancestor "$stable" "$wild" || die 'Release is outside origin/wild.'
printf 'Verified origin/release/%s at %s (%s).\n' "$baseline" "$stable" "$tag"
if [[ -z $previous ]]; then
    printf 'No origin/release/%s yet. First promotion requires a reviewed %s build above %s.\n' \
        "$series" "$series" "$current"
fi
[[ $# == 2 ]] || exit 0

candidate=$2
# A merged feature commit may be reachable from wild but was never its tip.
git rev-list --first-parent "$stable..$wild" | grep -Fx "$candidate" >/dev/null ||
    die 'Choose a new commit on the first-parent history of origin/wild.'
git merge-base --is-ancestor "$stable" "$candidate" || die 'Release must fast-forward.'
next=$(read_build "$candidate" "$series")
[[ ${#next} -gt ${#current} || ( ${#next} -eq ${#current} && $next > $current ) ]] ||
    die "BUILD must increase above $current."
tag="wb-$series-b$next"
if [[ -n $(remote_oid "refs/tags/$tag") ]] || git show-ref --verify --quiet "refs/tags/$tag"; then
    die "Tag $tag already exists."
fi
[[ $(git remote get-url --push --all origin) == "$(git remote get-url origin)" ]] ||
    die 'Expected a single origin push URL matching the reviewed remote.'

# Create only a tag object. A failed push cannot leave a local release tag.
identity=$(git var GIT_COMMITTER_IDENT)
object=$(printf 'object %s\ntype commit\ntag %s\ntagger %s\n\nWild Builder %s\n' \
    "$candidate" "$tag" "$identity" "$tag" | git mktag)
# Ancestry is checked above. Leases reject concurrent branch or tag changes.
git push --atomic --no-follow-tags --force-with-lease="$branch:$previous" \
    --force-with-lease="refs/tags/$tag:" origin "$candidate:$branch" "$object:refs/tags/$tag"

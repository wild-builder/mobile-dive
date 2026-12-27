#!/bin/bash
# Fetch and preview by default. Nothing in this script pushes, resets, or
# updates the user's wild branch. Run from a checkout of the fork.
set -euo pipefail
cd "$(dirname "$0")/../.."
die() { printf '%s\n' "$*" >&2; exit 2; }
mode="${1:---check}"
case "$mode" in
    --check|--prepare) ;;
    *) die "Usage: bash Tools/WildBuilder/sync.sh [--check|--prepare]" ;;
esac
[[ $# -le 1 ]] || die "Expected just one mode."
git fetch --no-tags origin refs/heads/main:refs/remotes/origin/main refs/heads/wild:refs/remotes/origin/wild
git fetch --no-tags upstream refs/heads/main:refs/remotes/upstream/main
source_tip=$(git rev-parse refs/remotes/upstream/main)
mirror=$(git rev-parse refs/remotes/origin/main)
base=$(git rev-parse refs/remotes/origin/wild)
git merge-base --is-ancestor "$mirror" "$source_tip" ||
    die "Fork main has diverged from upstream/main. Inspect it manually; do not force-push."
printf 'Upstream %s | mirror behind %s | updates missing from wild %s\n' \
    "$(git rev-parse --short "$source_tip")" \
    "$(git rev-list --count "$mirror..$source_tip")" "$(git rev-list --count "$base..$source_tip")"
if [[ "$mirror" != "$source_tip" ]]; then
    printf 'Fast-forward the clean mirror after review: git push origin %s:refs/heads/main\n' "$source_tip"
fi
if git merge-base --is-ancestor "$source_tip" "$base"; then
    echo 'No upstream commits to integrate.'
    exit 0
fi
git log --oneline --first-parent --max-count=12 "$base..$source_tip"
if [[ "$mode" == --check ]]; then
    result=0
    preview=$(git merge-tree --write-tree --name-only --no-messages "$base" "$source_tip") || result=$?
    case "$result" in
        0) echo 'Clean merge preview. Run the tests on a sync branch before merging.' ;;
        1) echo 'Conflicting paths:'; printf '%s\n' "$preview" | tail -n +2; exit 1 ;;
        *) die "Merge preview failed. Check Git version and shared history." ;;
    esac
    exit 0
fi
[[ $(git branch --show-current) == wild && $(git rev-parse HEAD) == "$base" ]] ||
    die "Start on wild at origin/wild. Inspect local commits or fast-forward first."
[[ -z $(git status --porcelain) ]] || die "Commit or set aside local changes first."
branch="sync/upstream-$(date +%Y%m%d)-$(git rev-parse --short=10 "$source_tip")"
git switch --no-track -c "$branch" "$base"
if ! git merge --no-ff --no-commit "$source_tip"; then
    echo 'Resolve conflicts on the sync branch, or use git merge --abort and switch back to wild.' >&2
    exit 1
fi
echo "Review the staged merge on $branch. Run make test and verify the build before committing."
echo 'Open a PR within wild-builder/mobile-dive targeting wild. Preserve both parents with a merge commit.'

#!/bin/bash
# Only --mirror can push, and only the reviewed upstream tip to origin/main.
set -euo pipefail
export GIT_NO_REPLACE_OBJECTS=1
cd "$(dirname "$0")/../.."
die() { printf '%s\n' "$*" >&2; exit 2; }
mode="${1:---check}"
case "$mode" in
    --check) [[ $# -le 1 ]] || die "Expected --check alone." ;;
    --mirror|--prepare) [[ $# == 2 ]] || die "$mode needs the full upstream SHA from --check." ;;
    *) die "Usage: bash Tools/WildBuilder/sync.sh [--check|--mirror SHA|--prepare SHA]" ;;
esac
git fetch --no-tags origin refs/heads/main:refs/remotes/origin/main refs/heads/wild:refs/remotes/origin/wild
git fetch --no-tags upstream refs/heads/main:refs/remotes/upstream/main
source_tip=$(git rev-parse refs/remotes/upstream/main)
mirror=$(git rev-parse refs/remotes/origin/main)
base=$(git rev-parse refs/remotes/origin/wild)
git merge-base --is-ancestor "$mirror" "$source_tip" ||
    die "Fork main has diverged from upstream/main. Inspect it manually; do not force-push."
printf 'Upstream %s | mirror behind %s | updates missing from wild %s\n' \
    "$source_tip" \
    "$(git rev-list --count "$mirror..$source_tip")" "$(git rev-list --count "$base..$source_tip")"
if [[ "$mode" != --check && "$2" != "$source_tip" ]]; then
    die "Upstream tip differs from the reviewed SHA. Run --check again."
fi
if [[ "$mode" == --mirror ]]; then
    if [[ "$mirror" == "$source_tip" ]]; then
        echo "Mirror already current."
        exit 0
    fi
    git diff --quiet "$mirror" "$source_tip" -- .github/workflows ||
        die "Workflow changes require manual review before updating main."
    [[ $(git remote get-url --push --all origin) == "$(git remote get-url origin)" ]] ||
        die 'Expected a single origin push URL matching the reviewed remote.'
    git push --no-follow-tags origin "$source_tip:refs/heads/main"
    exit 0
fi
if [[ "$mirror" != "$source_tip" ]]; then
    [[ "$mode" != --prepare ]] || die "Update the mirror to the reviewed SHA first."
    printf 'After review: bash Tools/WildBuilder/sync.sh --mirror %s\n' "$source_tip"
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
short=$(git rev-parse --short=10 "$source_tip")
pattern="refs/heads/sync/upstream-*-$short"
existing=$(git for-each-ref --format='%(refname:short)' "$pattern")
remote=$(git ls-remote --heads origin "$pattern")
[[ -z "$existing$remote" ]] || die "Check the existing sync branch for this commit: $existing $remote"
branch="sync/upstream-$(date +%Y%m%d)-$short"
git switch --no-track -c "$branch" "$base"
if ! git merge --no-ff --no-commit "$source_tip"; then
    echo 'Resolve conflicts on the sync branch, or use git merge --abort and switch back to wild.' >&2
    exit 1
fi
echo "Review the staged merge on $branch. Run make test and verify the build before committing."
echo 'Open a PR within wild-builder/mobile-dive targeting wild. Preserve both parents with a merge commit.'

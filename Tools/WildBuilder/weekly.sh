#!/bin/bash
# Run only trusted wild code. The upstream worktree is never checked out.
set -euo pipefail
export GIT_NO_REPLACE_OBJECTS=1
cd "$(dirname "$0")/../.."
note() { printf '%s\n' "$*" | tee -a "$GITHUB_STEP_SUMMARY"; }
die() { note "$*" >&2; exit 1; }

repo=wild-builder/mobile-dive
[[ $GITHUB_REPOSITORY == "$repo" && $GITHUB_REF == refs/heads/wild ]] ||
    die 'Run this workflow only on wild-builder/mobile-dive@wild.'
case "$*" in
    --check) ;;
    --publish\ *) [[ $# == 2 && $2 =~ ^[0-9a-f]{40}$ ]] || die 'Expected the reviewed upstream SHA.' ;;
    *) die 'Use --check or --publish SHA.' ;;
esac

# Prefix untrusted commit subjects and filenames in the Actions log.
sync_tool=Tools/WildBuilder/sync.sh
if ! bash "$sync_tool" --check 2>&1 | sed 's/^/git | /'; then
    die 'Upstream check failed. Inspect the log for conflicts, divergence or fetch errors. No refs were pushed.'
fi
base=$(git rev-parse refs/remotes/origin/wild)
tip=$(git rev-parse refs/remotes/upstream/main)
mirror=$(git rev-parse refs/remotes/origin/main)
[[ "$GITHUB_SHA" == "$base" && $(git rev-parse HEAD) == "$base" ]] ||
    die 'wild changed during the run. Start a new run.'
git diff --quiet "$base...$tip" -- .github/workflows ||
    die 'Review upstream workflow changes manually before integration.'
git diff --quiet "$mirror" "$tip" -- .github/workflows ||
    die 'Review upstream workflow changes manually before updating main.'
missing=$(git rev-list --count "$base..$tip")
note "Upstream $tip · main behind $(git rev-list --count "$mirror..$tip") · wild missing $missing"
if [[ $1 == --check ]]; then
    publish=false
    if [[ "$tip" != "$mirror" || "$missing" != 0 ]]; then publish=true; fi
    printf 'upstream=%s\npublish=%s\n' "$tip" "$publish" >>"$GITHUB_OUTPUT"
    exit 0
fi

[[ $tip == "$2" ]] || die 'Upstream changed since preview. Start a new run.'
bash "$sync_tool" --mirror "$tip"
[[ $(git ls-remote origin refs/heads/main | cut -f1) == "$tip" ]] ||
    die 'Verify the remote main branch before proceeding.'
note "Verified main at $tip."
[[ $missing != 0 ]] || exit 0

# Retry a failed PR without overwriting a previous branch or opening duplicates.
short=$(printf '%.10s' "$tip")
matches=$(git ls-remote --heads origin "refs/heads/sync/upstream-*-$short")
if [[ -n $matches ]]; then
    [[ $matches != *$'\n'* ]] || die 'Multiple sync branches match. Inspect them manually.'
    read -r head ref <<<"$matches"
    branch=${ref#refs/heads/}
    [[ $branch =~ ^sync/upstream-[0-9]{8}-[0-9a-f]{10}$ ]] || die 'Unexpected sync branch name.'
    git fetch --no-tags origin "$ref"
    [[ $(git rev-parse FETCH_HEAD) == "$head" ]] && git merge-base --is-ancestor "$tip" "$head" ||
        die 'The existing sync branch changed or lacks the reviewed upstream commit.'
else
    branch="sync/upstream-$(TZ=Asia/Seoul date +%Y%m%d)-$short"
    # Record both histories without running scripts or tests from incoming commits.
    tree=$(git merge-tree --write-tree "$base" "$tip")
    head=$(git -c user.name='github-actions[bot]' \
        -c user.email='41898282+github-actions[bot]@users.noreply.github.com' \
        commit-tree "$tree" -p "$base" -p "$tip" -m "Review upstream main at $tip")
    git push --no-follow-tags origin "$head:refs/heads/$branch"
fi

pr_url() {
    gh pr list --repo "$repo" --base wild --head "$branch" --state all --json url --jq '.[0].url // empty'
}
queue_review() {
    [[ "$url" =~ ^https://github\.com/wild-builder/mobile-dive/pull/([1-9][0-9]*)$ ]] ||
        die 'Unexpected pull request URL.'
    printf 'pr=%s\nhead=%s\nbranch=%s\n' "${BASH_REMATCH[1]}" "$head" "$branch" >>"$GITHUB_OUTPUT"
}
url=$(pr_url)
if [[ -n $url ]]; then
    queue_review
    note "Already reviewed or pending review: $url"
    exit 0
fi
if [[ -n $matches ]]; then
    # Only retry the original automated merge, never publish unrelated edits.
    parent=$(git rev-parse "$head^1")
    [[ $(git show -s --format=%P "$head") == "$parent $tip" ]] &&
        git merge-base --is-ancestor "$parent" "$base" &&
        [[ $(git rev-parse "$head^{tree}") == "$(git merge-tree --write-tree "$parent" "$tip")" ]] ||
        die 'Existing branch is not the expected clean merge. Review it manually.'
    base=$parent
fi
body="Upstream [PallavAg/mobile-dive@$short](https://github.com/PallavAg/mobile-dive/commit/$tip)

- 원본 커밋 $tip
- 검토 기준 wild $base
- 원본과의 병합 충돌 검사를 통과했습니다. 앱 동작은 아직 검증하지 않았습니다.
- 필수 검사와 한글 영향 검토를 통과하면 GitHub Actions가 병합 커밋으로 반영합니다. 보류하려면 PR에 hold 라벨을 붙이세요. 릴리즈와 배포는 별도입니다."
if ! url=$(gh pr create --repo "$repo" --base wild --head "$branch" \
    --title "원본 Mobile Dive 업데이트 검토 · $short" --body "$body"); then
    url=$(pr_url)
    [[ -n $url ]] || die "PR creation failed. Check permissions and rerun. Preserved https://github.com/$repo/compare/wild...$branch"
fi
queue_review
note "Review PR: $url"

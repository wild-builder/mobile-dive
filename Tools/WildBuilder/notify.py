"""Publish one Korean review per verified upstream integration commit."""
import json
import os
import re
import subprocess
import sys
import time

from impact import render

REPO = "wild-builder/mobile-dive"
BOT = "github-actions[bot]"


def api(path, *args, data=None):
    result = subprocess.run(
        ["gh", "api", f"repos/{REPO}/{path}", *args], check=True,
        input=data, stdout=subprocess.PIPE, text=True
    )
    return json.loads(result.stdout)


def git(*args):
    return subprocess.check_output(["git", "--no-replace-objects", *args], text=True).strip()


def codex_status(comments, number, head):
    """Treat the connector's public status as optional, never as an approval."""
    label = "Codex"
    for comment in comments:
        if comment["user"]["login"] != "chatgpt-codex-connector[bot]":
            continue
        match = re.search(r"<!-- codex-review-state:v1 (\{[^\n]+\}) -->", comment["body"])
        if not match:
            continue
        try:
            state = json.loads(match[1])["code_review"]
            if state["commit_sha"] != head:
                continue
            label = f"[Codex](https://github.com/{REPO}/pull/{number}#issuecomment-{int(comment['id'])})"
            if state.get("has_any_findings") is True:
                return False, f"{label} 지적 사항이 있습니다. 해당 리뷰를 먼저 확인하세요."
            if state.get("status") == "completed" and state.get("has_any_findings") is False:
                return True, f"{label} 검토 완료 · 보고된 주요 문제 없음"
        except (KeyError, ValueError, TypeError):
            continue
    return None, f"{label} 검토 결과가 아직 확인되지 않았습니다. PR의 최신 리뷰를 확인하세요."


def send(number, head, base, tests, branch, *, wait=False):
    """Verify the PR again immediately before posting. Do not copy PR text."""
    if not re.fullmatch("[1-9][0-9]*", number) or not all(
            re.fullmatch("[a-f0-9]{40}", sha) for sha in (head, base)):
        raise ValueError("Invalid PR or commit")
    marker = f"<!-- wb-korean-review:{head} -->"
    comments = f"issues/{number}/comments"
    for attempt in range(9):
        pages = api(f"{comments}?per_page=100", "--paginate", "--slurp")
        entries = [c for page in pages for c in page]
        if any(c["user"]["login"] == BOT and marker in c["body"] for c in entries):
            print("An automated report for this head already exists.")
            return
        clear, status = codex_status(entries, number, head)
        if not wait or clear is not None or attempt == 8:
            break
        time.sleep(15)
    pr = api(f"pulls/{number}")
    if pr["state"] != "open":
        print("PR already closed.")
        return
    if (pr["base"]["repo"]["full_name"] != REPO or pr["base"]["ref"] != "wild" or
            pr["head"]["repo"]["full_name"] != REPO or pr["head"]["ref"] != branch or
            pr["head"]["sha"] != head):
        raise ValueError("Unexpected PR target or changed head")
    report = render(base, head, tests)
    stale = pr["base"]["sha"] != base
    if stale or clear is not True:
        report = "\n".join(line for line in report.splitlines() if not line.startswith("- **병합 권고**"))
        reason = "검토 기준 이후 wild가 바뀌었습니다. 최신 변경과 함께 다시 확인하세요." if stale else "Codex 검토와 한글 검사 결과를 확인하세요."
        report = f"**병합 권고** 병합 보류 · {reason}\n\n{report}"
    body = (f"{marker}\n@boom109 [변경 비교](https://github.com/{REPO}/compare/{base}...{head})"
            f" · `{head[:10]}`\n\n{status}\n\n{report}")
    comment = api(comments, "--method", "POST", "--input", "-", data=json.dumps({"body": body}))
    print(f"Korean review posted on PR #{number}, comment {int(comment['id'])}.")


def review(number, head, upstream, result):
    if not all(re.fullmatch("[a-f0-9]{40}", sha) for sha in (head, upstream)):
        raise ValueError("Only immutable commit IDs are accepted")
    if os.environ["GITHUB_REPOSITORY"] != REPO or os.environ["GITHUB_REF"] != "refs/heads/wild":
        raise ValueError("Review only from wild")
    base, other = git("show", "-s", "--format=%P", head).split()
    branch = os.environ["SYNC_BRANCH"]
    if other != upstream or not re.fullmatch("sync/upstream-[0-9]{8}-" + upstream[:10], branch):
        raise ValueError("Unexpected upstream merge")
    git("merge-base", "--is-ancestor", base, os.environ["GITHUB_SHA"])
    if git("rev-parse", head + "^{tree}") != git("merge-tree", "--write-tree", base, other):
        raise ValueError("Expected an unmodified merge")
    status = {"success": "passed", "failure": "failed"}.get(result, "unavailable")
    send(number, head, base, status, branch, wait=True)


if __name__ == "__main__":
    review(*sys.argv[1:])

"""Merge only a trusted, up-to-date PR after its exact GitHub Actions run."""
import json
import os
from pathlib import Path
import re
import subprocess
import time
from urllib.parse import urlencode


REPO = "wild-builder/mobile-dive"
BRANCH = "wild"
CHECKS = {"SoriDive app", "SoriDive repository"}
WORKFLOW = ".github/workflows/required-tests.yml"
ACTIONS = 15368
PROTECTED = ("AGENTS.md", ".github/workflows/", ".github/actions/", "Tools/WildBuilder/auto_merge.py",
             "Tools/WildBuilder/weekly.sh", "Tools/WildBuilder/notify.py", "Tools/WildBuilder/impact.py",
             "Tools/WildBuilder/open_prs.py")
QUERY = """
query($number:Int!) {
  repository(owner:"wild-builder", name:"mobile-dive") {
    pullRequest(number:$number) {
      reviewDecision
      reviewThreads(first:100) { pageInfo {hasNextPage} nodes {isResolved} }
    }
  }
}
"""


class Hold(Exception):
    """A policy decision, not a request to bypass a failed check."""


def require(condition, reason):
    if not condition:
        raise Hold(reason)


def gh(*args):
    return json.loads(subprocess.check_output(["gh", "api", *args], text=True, timeout=45))


def api(path, *args):
    return gh(f"repos/{REPO}/{path}", *args)


def validate_run(run, jobs):
    require(run["path"] == WORKFLOW and run["event"] in ("pull_request", "workflow_dispatch")
            and run["head_repository"]["full_name"] == REPO and run["conclusion"] == "success"
            and re.fullmatch("[0-9a-f]{40}", run["head_sha"]), "Different workflow, repository or result.")
    require(len(jobs) == len(CHECKS) and {job["name"] for job in jobs} == CHECKS and
            all(job["head_sha"] == run["head_sha"] and job["conclusion"] == "success" for job in jobs),
            "Every required job must succeed on the same commit.")


def validate_pr(pr, run, base):
    require(pr["state"] == "open" and not pr["draft"] and
            pr["base"]["repo"]["full_name"] == REPO and pr["base"]["ref"] == BRANCH and
            pr["base"]["sha"] == base and (pr["head"]["repo"] or {}).get("full_name") == REPO and
            pr["head"]["sha"] == run["head_sha"] and pr["head"]["ref"] == run["head_branch"],
            "PR closed, draft, fork or changed since testing.")
    branch = pr["head"]["ref"]
    require(branch.startswith(("feature/", "fix/")) or
            re.fullmatch(r"sync/upstream-[0-9]{8}-[0-9a-f]{10}", branch), "Manual branch.")
    require(not any(label["name"].casefold() in {"hold", "do-not-merge"} for label in pr["labels"]),
            "Maintainer requested a hold.")
    require(pr["mergeable"] is True and pr["mergeable_state"] == "clean",
            "GitHub reports a conflict, pending requirement or outdated branch.")


def check_history(base, head, branch):
    # Git objects only. No script from the candidate is loaded in this job.
    def git(*args):
        return subprocess.check_output(["git", "--no-replace-objects", *args])
    require(git("merge-base", base, head).decode().strip() == base, "Update the branch from wild first.")
    paths = git("diff", "--no-ext-diff", "--no-textconv", "--name-only", "--no-renames", "-z",
                base, head, "--").split(b"\0")
    require(not any(os.fsdecode(path).startswith(PROTECTED) for path in paths),
            "Automation changes need manual review.")
    if branch.startswith("sync/"):
        parents = git("show", "-s", "--format=%P", head).decode().split()
        require(len(parents) == 2 and parents[0] == base and branch.endswith("-" + parents[1][:10])
                and git("rev-parse", head + "^{tree}") == git("merge-tree", "--write-tree", *parents),
                "Not an unmodified upstream merge.")


def review_ready(threads, comments, head, sync):
    require(threads["reviewDecision"] != "CHANGES_REQUESTED", "Changes requested.")
    discussions = threads["reviewThreads"]
    require(not discussions["pageInfo"]["hasNextPage"] and
            all(item["isResolved"] for item in discussions["nodes"]), "Unresolved review threads.")
    report = False
    for item in comments:
        user, body = item["user"]["login"], item["body"]
        if sync and user == "github-actions[bot]" and body.startswith(f"<!-- wb-korean-review:{head} -->"):
            require("병합 보류" not in body and "한글 입력 영향" in body, "Korean report needs review.")
            report = True
        if user == "chatgpt-codex-connector[bot]":
            match = re.search(r"<!-- codex-review-state:v1 (\{[^\n]+\}) -->", body)
            if match:
                state = json.loads(match[1])["code_review"]
                if state["commit_sha"] == head:
                    if state.get("status") in ("running", "queued", "pending"):
                        return False
                    require(state.get("status") == "completed" and
                            state.get("has_unresolved_findings", state.get("has_any_findings")) is False,
                            "Codex review requires attention.")
    return not sync or report


def protected(rules):
    for rule in rules:
        if rule["type"] == "required_status_checks":
            params = rule["parameters"]
            checks = {c["context"] for c in params["required_status_checks"] if c.get("integration_id") == ACTIONS}
            if params["strict_required_status_checks_policy"] and CHECKS <= checks:
                return True
    return False


def merge(run, base):
    head, branch = run["head_sha"], run["head_branch"]
    jobs = api(f"actions/runs/{int(run['id'])}/attempts/{int(run['run_attempt'])}/jobs?per_page=100")
    validate_run(run, jobs["jobs"])
    query = urlencode({"head": "wild-builder:" + branch, "state": "open", "base": BRANCH})
    matches = api("pulls?" + query)
    require(len(matches) == 1, "No unique open PR to wild.")
    number = int(matches[0]["number"])
    pr = api(f"pulls/{number}")
    validate_pr(pr, run, base)
    check_history(base, head, branch)
    for attempt in range(21):
        review = gh("graphql", "-f", "query=" + QUERY, "-F", f"number={number}")
        pages = api(f"issues/{number}/comments?per_page=100", "--paginate", "--slurp")
        if review_ready(review["data"]["repository"]["pullRequest"], sum(pages, []), head, branch.startswith("sync/")):
            break
        if attempt == 20:
            raise Hold("Review or upstream report still pending. Rerun checks once ready.")
        time.sleep(15)
    require(protected(api("rules/branches/wild")), "Required Actions rules are not active.")
    # The REST merge checks the head atomically. Strict rules check the base.
    validate_pr(api(f"pulls/{number}"), run, base)
    result = api(f"pulls/{number}/merge", "--method", "PUT", "-f", "sha=" + head, "-f", "merge_method=merge")
    if result.get("merged") is not True:
        raise RuntimeError("GitHub did not merge the tested commit.")
    return f"Merged PR #{number} into wild at {result['sha']}."


if __name__ == "__main__":
    if (os.environ["GITHUB_REPOSITORY"] != REPO or os.environ["GITHUB_REF"] != "refs/heads/wild"
            or os.environ["GITHUB_EVENT_NAME"] != "workflow_run"):
        raise SystemExit("Requires the trusted workflow_run on wild.")
    event = json.loads(Path(os.environ["GITHUB_EVENT_PATH"]).read_text())
    try:
        result = merge(event["workflow_run"], os.environ["GITHUB_SHA"])
    except Hold as reason:
        result = f"Automatic merge held. {reason}"
    print(result)
    with open(os.environ["GITHUB_STEP_SUMMARY"], "a") as summary:
        print(result, file=summary)

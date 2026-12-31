"""No network or GitHub credentials. Test the same policy used by workflow_run."""
from copy import deepcopy
from pathlib import Path
import sys
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "Tools/WildBuilder"))
import auto_merge as policy


class AutoMerge(unittest.TestCase):
    def setUp(self):
        self.base, self.head = "a" * 40, "b" * 40
        repo = {"full_name": policy.REPO}
        self.run = dict(head_sha=self.head, head_branch="feature/test", head_repository=repo,
                        path=policy.WORKFLOW, event="pull_request", conclusion="success", id=12, run_attempt=1)
        self.jobs = [dict(name=name, head_sha=self.head, conclusion="success") for name in policy.CHECKS]
        self.pr = dict(number=8, state="open", draft=False, labels=[], mergeable=True, mergeable_state="clean",
                       base=dict(repo=repo, sha=self.base, ref="wild"),
                       head=dict(repo=repo, sha=self.head, ref="feature/test"))
        self.review = {"reviewDecision": None, "reviewThreads": {"pageInfo": {"hasNextPage": False}, "nodes": []}}
        self.params = dict(strict_required_status_checks_policy=True,
                           required_status_checks=[dict(context=c, integration_id=15368) for c in policy.CHECKS])
        self.rules = [dict(type="required_status_checks", parameters=self.params)]

    def test_jobs(self):
        policy.validate_run(self.run, self.jobs)
        for mutation in [dict(conclusion="skipped"), dict(conclusion="failure"), dict(head_sha=self.base),
                         dict(name="other")]:
            with self.assertRaises(policy.Hold):
                policy.validate_run(self.run, [dict(self.jobs[0], **mutation), self.jobs[1]])
        for mutation in [dict(event="push"), dict(path="alternate.yml"), dict(head_repository={"full_name":"outside"})]:
            with self.assertRaises(policy.Hold):
                policy.validate_run(dict(self.run, **mutation), self.jobs)

    def test_draft_hold_target_and_stale_commits(self):
        for mutation in [dict(draft=True), dict(state="closed"), dict(labels=[{"name":"hold"}]),
                         dict(mergeable=None), dict(mergeable_state="behind"),
                         dict(base=dict(self.pr["base"], ref="main")), dict(base=dict(self.pr["base"], sha=self.head)),
                         dict(head=dict(self.pr["head"], repo=None)), dict(head=dict(self.pr["head"], sha=self.base))]:
            with self.assertRaises(policy.Hold):
                policy.validate_pr(dict(self.pr, **mutation), self.run, self.base)
        for branch in ["main", "wild", "release/2.0", "sync/upstream-malformed"]:
            pr = dict(self.pr, head=dict(self.pr["head"], ref=branch))
            with self.assertRaises(policy.Hold):
                policy.validate_pr(pr, dict(self.run, head_branch=branch), self.base)

    def test_strict_rules(self):
        self.assertTrue(policy.protected(self.rules))
        self.params["strict_required_status_checks_policy"] = False
        self.assertFalse(policy.protected(self.rules))
        self.params["strict_required_status_checks_policy"] = True
        self.params["required_status_checks"][0]["integration_id"] = 1
        self.assertFalse(policy.protected(self.rules))

    def test_review_hold_and_upstream_report(self):
        ready = lambda: policy.review_ready(self.review, [comment], self.head, True)
        comment = dict(user=dict(login="other"), body=f"<!-- wb-korean-review:{self.head} --> 한글 입력 영향")
        self.assertFalse(ready())
        comment["user"]["login"] = "github-actions[bot]"
        self.assertTrue(ready())
        comment["body"] += " 병합 보류"
        with self.assertRaises(policy.Hold):
            ready()
        with self.assertRaises(policy.Hold):
            policy.review_ready(dict(self.review, reviewDecision="CHANGES_REQUESTED"), [], self.head, False)
        self.review["reviewThreads"]["nodes"] = [{"isResolved": False}]
        with self.assertRaises(policy.Hold):
            policy.review_ready(self.review, [], self.head, False)

    def test_bot_review_is_bound_to_head(self):
        import json
        state = dict(commit_sha=self.head, status="running")
        def ready():
            body = "<!-- codex-review-state:v1 " + json.dumps({"code_review": state}) + " -->"
            item = dict(user=dict(login="chatgpt-codex-connector[bot]"), body=body)
            return policy.review_ready(self.review, [item], self.head, False)
        self.assertFalse(ready())
        state.update(status="completed", has_unresolved_findings=True)
        with self.assertRaises(policy.Hold):
            ready()
        state["has_unresolved_findings"] = False
        self.assertTrue(ready())

    def test_changed_automation_is_held(self):
        for path in [b".github/workflows/auto-merge.yml", b"Tools/WildBuilder/open_prs.py"]:
            with self.subTest(path=path), patch.object(policy.subprocess, "check_output",
                    side_effect=[self.base.encode(), path + b"\0"]):
                with self.assertRaises(policy.Hold):
                    policy.check_history(self.base, self.head, "feature/ci")

    def test_merge_exact_head_once_and_recheck_after_tests(self):
        for moved in [False, True]:
            final = deepcopy(self.pr)
            if moved:
                final["head"]["sha"] = "d" * 40
            responses = [{"jobs":self.jobs}, [self.pr], self.pr, [[]], self.rules, final,
                         {"merged":True, "sha":"c" * 40}]
            graph = {"data":{"repository":{"pullRequest":self.review}}}
            with patch.object(policy, "api", side_effect=responses) as api, patch.object(policy, "gh", return_value=graph), \
                    patch.object(policy, "check_history"):
                if moved:
                    with self.assertRaises(policy.Hold):
                        policy.merge(self.run, self.base)
                    self.assertEqual(api.call_count, 6)
                else:
                    self.assertIn("Merged PR #8", policy.merge(self.run, self.base))
                    api.assert_called_with("pulls/8/merge", "--method", "PUT", "-f",
                                           "sha="+self.head, "-f", "merge_method=merge")


if __name__ == "__main__":
    unittest.main()

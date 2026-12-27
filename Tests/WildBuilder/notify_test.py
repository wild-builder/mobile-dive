"""No network. Exercise notification identity, stale refs and idempotency."""
import json
import os
from pathlib import Path
import sys
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "Tools/WildBuilder"))
import notify


class Notice(unittest.TestCase):
    head, base, upstream = "1" * 40, "2" * 40, "3" * 40
    branch = "sync/upstream-20270101-" + upstream[:10]

    def setUp(self):
        self.comments = []
        self.pr = {"state": "open"}
        for key, ref, sha in [("head", self.branch, self.head), ("base", "wild", self.base)]:
            self.pr[key] = {"ref": ref, "sha": sha, "repo": {"full_name": notify.REPO}}

    def api(self, path, *args, data=None):
        if path == "pulls/15":
            return self.pr
        if path == "issues/15/comments?per_page=100":
            self.assertIn("--paginate", args)
            return [[], self.comments]
        if path == "issues/comments/1":
            self.assertIn("PATCH", args)
            self.comments[-1]["body"] = json.loads(data)["body"]
            return {"id": 1}
        self.assertEqual(path, "issues/15/comments")
        self.assertIn("POST", args)
        self.comments.append({"id": 1, "user": {"login": notify.BOT}, "body": json.loads(data)["body"]})
        return {"id": 1}

    def run_review(self, result="success"):
        def git(*args):
            if args[0] == "show":
                return self.base + " " + self.upstream
            return "tree"
        env = dict(GITHUB_REPOSITORY=notify.REPO, GITHUB_REF="refs/heads/wild",
                   GITHUB_SHA=self.base, SYNC_BRANCH=self.branch)
        with patch.dict(os.environ, env), patch.object(notify.time, "sleep"), patch.object(notify, "api", self.api), \
                patch.object(notify, "git", git), patch.object(notify, "render", lambda b, h, t: t):
            notify.review("15", self.head, self.upstream, result)

    def test_deduplicate_only_bot_report(self):
        self.comments.append({"user": {"login": "other"}, "body": f"<!-- wb-korean-review:{self.head} -->"})
        self.run_review()
        self.run_review()
        self.assertEqual(len(self.comments), 2)
        body = self.comments[-1]["body"]
        self.assertEqual(body.count("@boom109"), 1)
        self.assertIn("passed", body)

    def test_closed_and_stale(self):
        self.pr["state"] = "closed"
        self.run_review()
        self.pr["state"] = "open"
        self.pr["head"]["sha"] = "4" * 40
        with self.assertRaises(ValueError):
            self.run_review()
        self.pr["head"]["sha"] = self.head
        self.pr["base"]["ref"] = "main"
        with self.assertRaises(ValueError):
            self.run_review()
        self.assertFalse(self.comments)

    def test_codex_state_requires_verified_bot_and_commit(self):
        for finding, sha, actor, hold in [
                (False, self.head, "chatgpt-codex-connector[bot]", False),
                (True, self.head, "chatgpt-codex-connector[bot]", True),
                (False, self.base, "chatgpt-codex-connector[bot]", True),
                (False, self.head, "other", True)]:
            state = {"code_review": {"commit_sha": sha, "status": "completed", "has_any_findings": finding}}
            self.comments = [{"user": {"login": actor}, "id": 123,
                              "body": "<!-- codex-review-state:v1 " + json.dumps(state) + " -->"}]
            self.run_review()
            self.assertEqual("병합 보류" in self.comments[-1]["body"], hold)

    def test_missing_codex_falls_back_to_report(self):
        self.run_review()
        self.assertIn("병합 보류", self.comments[0]["body"])
        self.assertIn("아직 확인", self.comments[0]["body"])

    def codex(self, identifier, finding):
        state = {"code_review": {"commit_sha": self.head, "status": "completed", "has_any_findings": finding}}
        return {"user": {"login": "chatgpt-codex-connector[bot]"}, "id": identifier,
                "body": "<!-- codex-review-state:v1 " + json.dumps(state) + " -->"}

    def test_newer_findings_and_unresolved_issues_override_clean_review(self):
        for values in [(False, True), (True, False)]:
            self.comments = [self.codex(i, value) for i, value in enumerate(values, start=40)]
            self.run_review()
            self.assertIn("지적 사항", self.comments[-1]["body"])
            self.assertIn("병합 보류", self.comments[-1]["body"])

    def test_rerun_edits_instead_of_duplicating(self):
        self.comments = [self.codex(40, False)]
        self.run_review()
        self.assertNotIn("병합 보류", self.comments[-1]["body"])
        for result, text in [("failure", "failed"), ("skipped", "unavailable")]:
            self.run_review(result)
            self.assertEqual(len(self.comments), 2)
            self.assertIn(text, self.comments[-1]["body"])
            self.assertIn("병합 보류", self.comments[-1]["body"])
            self.assertEqual(self.comments[-1]["body"].count("@boom109"), 1)

    def test_report_failure_and_stale_base(self):
        self.pr["base"]["sha"] = "4" * 40
        self.run_review("failure")
        self.assertIn("failed", self.comments[0]["body"])
        self.assertIn("병합 보류", self.comments[0]["body"])

    def test_reject_wrong_ref(self):
        self.branch = "feature/another"
        with self.assertRaises(ValueError):
            self.run_review()
        self.assertFalse(self.comments)


if __name__ == "__main__":
    unittest.main()

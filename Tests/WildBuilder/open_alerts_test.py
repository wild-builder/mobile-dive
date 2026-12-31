"""No network or real mentions in these tests."""
from pathlib import Path
import sys
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "Tools/WildBuilder"))
import open_prs as watch


def pull(n=69, **values):
    return dict(dict(number=n, state="open", draft=False, merged_at=None,
                     head={"sha": "a" * 40},
                     base={"repo": {"full_name": watch.SOURCE}, "ref": "main"},
                     title='Fix 한글 keyboard @somebody\n![image](https://example.org) <tag>\u202e'), **values)


class Alerts(unittest.TestCase):
    def setUp(self):
        self.posts = []
        self.open = [pull()]
        self.comments = []
        self.thread = dict(merged=True, base={"ref":"wild", "repo":{"full_name":watch.FORK}},
                           head={"ref":"feature/weekly-pr-watch","repo":{"full_name":watch.FORK}})
        self.issue = f"issues/{watch.THREAD}/comments"
        self.calls = []
        stub = patch.object(watch, "api", self.api)
        stub.start()
        self.addCleanup(stub.stop)

    def api(self, repo, path, *, body=None):
        self.calls.append((repo, path))
        root = path.split("?")[0]
        if body is not None:
            self.assertEqual((repo, path), (watch.FORK, self.issue))
            self.posts.append(body)
            comment = {"body":body,"user":{"login":"github-actions[bot]", "id":41898282}}
            self.comments.append(comment)
            return comment
        start = 100 if path.endswith("&page=2") else 0
        if repo == watch.FORK and root == self.issue:
            return self.comments[start:start+100]
        if repo == watch.FORK and root == f"pulls/{watch.THREAD}":
            return self.thread
        self.assertEqual(repo, watch.SOURCE)
        if root == "pulls":
            return self.open[start:start+100]
        if root.endswith("/files"):
            return [{"filename":"iOS/App/Keyboard.swift", "sha":"b"*40, "status":"added",
                     "patch":"+let keyboard = supportHangul() // @evil ::error::"}]
        return next(pr for pr in self.open if root == "pulls/" + str(pr["number"]))

    def scan(self):
        return watch.scan({}, lambda text: self.assertNotIn("@", text))

    def test_one_digest_even_after_reruns_and_rebases(self):
        self.open += [pull(70), pull(70)]
        rows = self.scan()
        watch.publish(rows)
        watch.publish(rows)
        self.open[0]["head"]["sha"] = "c" * 40
        self.assertFalse(self.scan())
        self.assertEqual(len(self.posts), 1)
        body = self.posts[0]
        self.assertEqual(body.count("@"), 1)
        self.assertIn("@boom109", body)
        self.assertIn("한글", body)
        self.assertIn("/pull/70/files", body)
        for text in ("::error", "@evil", "![", "<tag>", "\u202e", "https://example.org"):
            self.assertNotIn(text, body)

    def test_paste_review_is_scoped_to_notes_and_unsent_kakao_drafts(self):
        files = [{"filename": "iOS/App/PhoneSession.swift", "sha": "e"*40,
                  "status": "modified", "patch": "+driver.paste(text)"}]
        topics, _ = watch.classify("Fix paste on iPhone", files, {})
        watch.publish([[69, "a"*40, topics]])
        body = self.posts[0]
        self.assertIn("메모·카카오톡", body)
        self.assertIn("카카오톡 초안이 전송되지 않는지", body)
        self.assertNotIn("ChatGPT", body)

    def test_draft_then_ready_and_old_prs(self):
        self.open = [pull(68),pull(draft=True),pull(70,state="closed")]
        watch.publish(self.scan())
        self.assertFalse(self.posts)
        self.open[1]["draft"] = False
        watch.publish(self.scan())
        self.assertEqual(len(self.posts), 1)

    def test_revalidate_after_scan(self):
        rows = self.scan()
        for overrides in (dict(merged_at="now"), dict(state="closed"), dict(draft=True),
                          dict(head={"sha":"f" * 40}), dict(base={"ref":"main","repo":{"full_name":"elsewhere/app"}}),
                          dict(base={"ref":"dev","repo":{"full_name":watch.SOURCE}})):
            self.open = [pull(**overrides)]
            watch.publish(rows)
        self.assertEqual(self.posts, [])

    def test_wrong_thread_and_untrusted_topic_cannot_post(self):
        with self.assertRaises(ValueError):
            watch.publish([[69, "a"*40, ["@owner"]]])
        self.thread["merged"] = False
        with self.assertRaises(ValueError):
            watch.publish(self.scan())
        self.assertFalse(self.posts)

    def test_pagination_and_forged_markers(self):
        self.open = [pull(68)] * 100 + [pull()]
        self.comments = [{"user":{"login":"someone","id":33},
                          "body":f"<!-- wb-open-v1 69:{'a'*40} -->"}] * 100
        watch.publish(self.scan())
        watch.publish(self.scan())
        self.assertEqual(len(self.posts), 1)
        self.assertTrue(any("page=2" in url for _,url in self.calls))

    def test_empty_week_does_not_call_publisher(self):
        self.open = []
        watch.publish(self.scan())
        self.assertFalse(self.posts)
        self.assertFalse(any(path.endswith("/files") for _,path in self.calls))


if __name__ == "__main__":
    unittest.main()

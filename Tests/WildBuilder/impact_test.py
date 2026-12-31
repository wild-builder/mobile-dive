"""Check the report against disposable Git history, without using the fork's refs."""

import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "Tools/WildBuilder"))
from impact import render


def git(*args):
    return subprocess.check_output(["git", *args], text=True).strip()


class ImpactTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.addCleanup(os.chdir, os.getcwd())
        os.chdir(temp.name)
        env = patch.dict(os.environ, {
            "HOME": temp.name, "PATH": os.environ["PATH"], "GIT_ALLOW_PROTOCOL": "file",
            "GIT_CONFIG_NOSYSTEM": "1", "GIT_AUTHOR_NAME": "Test", "GIT_COMMITTER_NAME": "Test",
            "GIT_AUTHOR_EMAIL": "test@example.invalid", "GIT_COMMITTER_EMAIL": "test@example.invalid",
        }, clear=True)
        env.start()
        self.addCleanup(env.stop)
        git("init", "-q")
        self.live = "iOS/App/FlightLive.swift"
        self.base = self.commit(self.live, "driver.paste(line)\nlet title = 1\n")

    def commit(self, path, text):
        item = Path(path)
        item.parent.mkdir(parents=True, exist_ok=True)
        item.write_text(text, encoding="utf-8")
        git("add", "-A")
        git("commit", "-qm", "fixture")
        return git("rev-parse", "HEAD")

    def test_docs_and_test_gate(self):
        head = self.commit("Docs/guide.md", "KoreanEntry and clipboard")
        report = render(self.base, head, "passed")
        self.assertIn("낮음", report)
        self.assertIn("변경 경로 1개", report)
        self.assertNotIn("관련 파일", report)
        self.assertNotIn("병합 보류", report)
        for status in ("failed", "unavailable"):
            self.assertIn("병합 보류", render(self.base, head, status))

    def test_changed_lines_in_shared_files(self):
        unrelated = self.commit(self.live, "driver.paste(line)\nlet title = 2\n")
        self.assertNotIn("높음", render(self.base, unrelated, "passed"))
        removed = self.commit(self.live, "let title = 2\n")
        self.assertIn("붙여넣기", render(unrelated, removed, "passed").splitlines()[1])
        self.commit("iOS/App/PhoneSession.swift", 'let op = "computer.text"')
        head = self.commit("iOS/App/FlightDriver.swift", "guard frontPID == pid else { return .uncertain }")
        report = render(removed, head, "passed")
        for word in ("높음", "문장", "중복", "병합 보류", "전송 없이", "시간 초과", "iOS/App/FlightDriver.swift"):
            self.assertIn(word, report)

    def test_routing_and_harness(self):
        self.commit("iOS/App/KoreanEntry.swift", "let limit = 81")
        head = self.commit("Tests/WildBuilder/input_check.sh", "exit 0")
        report = render(self.base, head, "passed")
        for word in ("두벌식", "붙여넣기", "테스트 변경", "병합 보류", "80키", "재시도", "변경 경로 2개"):
            self.assertIn(word, report)

    def test_mixed_keyboard_and_process_identity(self):
        self.commit("iOS/App/KoreanLatin.swift", "let caps = true")
        self.commit("iOS/App/KoreanTyping.swift", "let layers = 3")
        head = self.commit("iOS/Native/Names.rs", "fn input_bundle() {}")
        report = render(self.base, head, "passed")
        for word in ("두벌식", "중복", "KoreanLatin.swift", "KoreanTyping.swift", "Names.rs"):
            self.assertIn(word, report)

    def test_unknown_source_and_untrusted_text(self):
        head = self.commit("iOS/App/@someone\n[hidden].swift", "<!-- ignored --> @reviewer")
        report = render(self.base, head, "passed")
        self.assertIn("검토 필요", report)
        for word in ("@", "hidden", "<!--"):
            self.assertNotIn(word, report)
        malicious = self.commit("iOS/App/@someone\n[hidden].swift", "rr_device_paste() // @reviewer")
        report = render(head, malicious, "passed")
        self.assertIn("높음", report)
        self.assertNotIn("관련 파일", report)
        self.assertNotIn("@", report)
        with self.assertRaises(ValueError):
            render("HEAD", head, "passed")

    def test_oversized_hunk_cannot_receive_clearance(self):
        head = self.commit(self.live, "x" * 200_000)
        report = render(self.base, head, "passed")
        self.assertIn("분석 범위", report)
        self.assertIn("병합 보류", report)
        self.assertLess(len(report), 1000)


if __name__ == "__main__":
    unittest.main()

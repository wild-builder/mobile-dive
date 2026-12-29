"""Offline examples for the upstream iPhone candidate filter."""

from pathlib import Path
import sys
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "Tools/WildBuilder"))
from open_prs import classify


def change(name, before, after):
    return {"filename": "iOS/App/" + name, "status": "modified", "sha": "a" * 40,
            "patch": f"@@ -1 +1 @@\n-{before}\n+{after}"}


class ScreeningTests(unittest.TestCase):
    def check(self, title, files, expected, tree=None):
        topics, _ = classify(title, files, tree if tree is not None else {})
        self.assertEqual(bool(topics), expected, title)

    def test_new_experiments_are_not_iphone_release_improvements(self):
        self.check("Add an opt-in MCP bridge for iPhone control in debug builds", [
            change("FlightLive.swift", "return PhoneSession()",
                   "#if DEBUG && DIVE_MCP\n+if RemoteCall.selected { return RemoteCall() }\n+#endif"),
        ], False)
        self.check("Add experimental iPad support", [
            change("Capture.swift", "guard height > width else { return }",
                   "guard UIDevice.current.userInterfaceIdiom == .pad || height > width else { return }"),
        ], False)

    def test_non_app_files_cannot_claim_a_keyboard_fix(self):
        for name in ("Docs/Keyboard.md", ".github/workflows/untrusted.yml", "Tests/Flight/Moves.swift"):
            with self.subTest(name=name):
                item = change("TypingLayout.swift", "return nil", "return keyboard.layout")
                item["filename"] = name
                self.check("Fix Korean keyboard input and paste", [item], False)

    def test_cosmetic_changes(self):
        title = "Improve keyboard reliability"
        self.check(title, [change("TypingLayout.swift", "return keyboard", "    return keyboard")], False)
        renamed = {"filename": "iOS/App/TypingLayout.swift", "previous_filename": "iOS/App/Layout.swift",
                   "status": "renamed", "sha": "a" * 40}
        self.check(title, [renamed], False)

    def test_already_in_wild(self):
        item = change("FlightLive.swift", "driver.issue(command)", "guard frontPID == pid else { return }")
        self.check("Prevent stale touches after app switch", [item], False,
                   {item["filename"]: item["sha"]})

    def test_require_matching_code_and_avoid_misleading_substrings(self):
        self.check("Fix Korean keyboard", [change("Color.swift", ".red", ".blue")], False)
        item = change("RouterPage.swift", "return nil", "OpenRouter.confirm(pastedKey)")
        topics, _ = classify("Confirm a pasted OpenRouter key before saving it", [item], {})
        self.assertNotIn("페어링·네트워크", topics)
        self.assertIn("외부 AI 연결·인증", topics)
        self.check("Change loop", [change("Loop.swift", "return nil", "for sign in signs { }")], False)

    def test_do_not_suggest_destroying_saved_identity(self):
        self.check("Clear inherited Keychain items on a fresh install", [
            change("GlideAccount.swift", "readPairing()", "SecItemDelete(query as CFDictionary)"),
        ], False)

    def test_reviewable_iphone_changes(self):
        cases = [
            ("Recover touch without replaying gestures after scrolling",
             "FlightLive.swift", "if delivery == .uncertain { await recoverTouch() }"),
            ("Refresh the reported VPN route after a pairing retry replaces the tunnel",
             "FlightConnector.swift", "route = try await tunnel.reconnect(pairing)"),
            ("Keep the Local AI log out of backups and delete it with the model",
             "MindLog.swift", "values.isExcludedFromBackup = true"),
            ("Type each text on the keyboard of its language, with no keyboard to choose",
             "TypingLayout.swift", "return keyboardLayout(for: text.language)"),
            ("한글 입력 시 같은 문장의 중복 입력 방지",
             "PhoneSession.swift", "guard lastKoreanLine != line else { return }"),
        ]
        for title, name, line in cases:
            with self.subTest(name=name):
                self.check(title, [change(name, "return nil", line)], True)


if __name__ == "__main__":
    unittest.main()

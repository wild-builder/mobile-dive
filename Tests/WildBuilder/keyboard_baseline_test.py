"""Check unchanged Build 78 components alongside the real keyboard tests."""
import json
from pathlib import Path
import subprocess
import unittest

ROOT = Path(__file__).resolve().parents[2]
APP = ROOT / "iOS/App"
BASE = "4ecf3058fa5bc94bad08ebe81e2abe79dec6ba59"


class KeyboardBaseline(unittest.TestCase):
    def test_only_keyboard_changes_to_app(self):
        changed = subprocess.check_output(
            ["git", "diff", "--name-only", BASE, "--", "iOS"], cwd=ROOT, text=True
        ).splitlines()
        allowed = {"iOS/Native/Names.rs", "iOS/Native/Context.h"}
        allowed.update("iOS/App/" + unit for unit in (
            "KoreanKeys.swift", "KoreanGrid.swift", "KoreanTyping.swift", "KoreanLatin.swift",
            "KoreanEntry.swift", "HangulComposer.swift", "SoriInputIssue.swift", "TypingLayout.swift",
            "PhoneSession.swift", "FlightLive.swift", "FlightDriver.swift", "Context.h", "Bridge.h",
            "SoriTypingReport.swift", "SoriTypingPage.swift",
            "Localizable.xcstrings", "SettingsPage.swift", "SoriPrivacy.json"))
        self.assertEqual(set(changed) - allowed, set())
        for name in ("KeyboardLayouts.json", "Channel.swift", "LaunchName.swift", "PilotAction.swift",
                     "FlightPolicy.swift", "Capture.swift", "ControlRecovery.swift", "FlightConnector.swift",
                     "FlightModel.swift", "SelfPair.swift", "PrivacyInfo.xcprivacy", "SoriSharing.swift"):
            self.assertEqual((APP / name).read_bytes(), subprocess.check_output(
                ["git", "show", f"{BASE}:iOS/App/{name}"], cwd=ROOT))

    def test_opt_in_only(self):
        self.assertFalse(list(APP.glob("SoriCellular*")))
        callers = [f.name for f in APP.glob("*.swift") if "rr_device_paste(" in f.read_text()]
        self.assertEqual(callers, ["FlightDriver.swift"])
        driver = (APP / "FlightDriver.swift").read_text()
        paste = driver[driver.index("func paste("):driver.index("rr_device_paste(")]
        self.assertIn("line.canPaste(in:bundle,allowed:TypingLayout.pasteAllowed)", paste)
        self.assertEqual((APP / "Context.h").read_bytes(), (ROOT / "iOS/Native/Context.h").read_bytes())
        catalog = json.loads((APP / "Localizable.xcstrings").read_text())["strings"]
        for key in ("Korean · Standard 2-set", "On-screen keyboard", "Allow pasting for Korean text"):
            self.assertTrue(catalog[key]["localizations"]["ko"]["stringUnit"]["value"])
        self.assertIn("붙여넣기를 따로 허용", (APP / "SoriPrivacy.json").read_text())


if __name__ == "__main__":
    unittest.main()

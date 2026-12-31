"""Compare SoriDive's UI-only experiment to upstream and the signed 75 baseline."""
import json
from pathlib import Path
import subprocess
import unittest


ROOT = Path(__file__).resolve().parents[2]
APP = ROOT / "iOS/App"
UPSTREAM = "bef38f141ced1b81f2e3dc215d571140e64e5d50"
BASE = "6ac3c4f8152c9cde681dbd61f03f065e7d61ca3f"


def original(commit, filename):
    return subprocess.check_output(["git", "show", f"{commit}:iOS/App/{filename}"], cwd=ROOT)


class UIOnly(unittest.TestCase):
    def test_original_keyboard_and_session(self):
        for name in ("KeyboardLayouts.json", "TypingLayout.swift", "LaunchName.swift",
                     "Channel.swift", "PhoneSession.swift", "PhoneMove.swift", "PhoneCall.swift",
                     "PilotAction.swift", "FlightPolicy.swift", "AirplaneStep.swift",
                     "Capture.swift", "ControlRecovery.swift", "FlightConnector.swift"):
            with self.subTest(name=name):
                self.assertTrue((APP / name).read_bytes() == original(UPSTREAM, name), name)

    def test_testflight_safety_and_delivery(self):
        for name in ("FlightDriver.swift", "Context.h", "RouterCall.swift", "SoriPrivacy.json",
                     "SoriSharing.swift", "PrivacyInfo.xcprivacy", "MindLog.swift"):
            with self.subTest(name=name):
                self.assertTrue((APP / name).read_bytes() == original(BASE, name), name)
        subprocess.run(["git", "diff", "--exit-code", "--quiet", BASE, "--",
                        "iOS/Native", "iOS/Vendor", "iOS/Route"], check=True, cwd=ROOT)

    def test_read_only_status(self):
        source = (APP / "FlightLive.swift").read_text()
        projections = """    // SoriDive reads the existing states for its call status view.
    var controlsPaused: Bool { phase == .live && recovery.paused }
    var rejoiningCall: Bool { phase == .live && lineUp == .infinity }
"""
        self.assertEqual(source.count(projections), 1)
        self.assertTrue(source.replace(projections, "").encode() == original(BASE, "FlightLive.swift"))

    def test_no_custom_input_or_shortcut(self):
        source = "\n".join(p.read_text() for p in APP.glob("*.swift"))
        for token in ("KoreanEntry", "KoreanKeys", "KoreanGrid", "KoreanTyping", "KoreanLatin",
                      "SoriInputIssue", "CellularShortcut", "SoriCellular", "SoriDiveCellular.dat"):
            self.assertFalse(token in source, token)
        self.assertFalse(list(APP.glob("Korean*.swift")))
        self.assertFalse(list(APP.glob("SoriCellular*")))
        catalog = json.loads((APP / "Localizable.xcstrings").read_text())["strings"]
        self.assertFalse({"Automatic Korean input", "Korean input", "Paste the whole line"} & catalog.keys())
        self.assertIn("On-screen keyboard", catalog)
        self.assertIn("Taps the keys you see. Slower, but works in any language.", catalog)


if __name__ == "__main__":
    unittest.main()

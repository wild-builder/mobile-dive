"""Check SoriDive's own privacy reasons, legacy reports and optional Release archive offline."""

import argparse
from pathlib import Path
import plistlib
import subprocess
import unittest


ROOT = Path(__file__).resolve().parents[2]
APP = ROOT / "iOS/App"


def reasons(bundle):
    manifest = plistlib.loads((bundle / "PrivacyInfo.xcprivacy").read_bytes())
    entries = manifest["NSPrivacyAccessedAPITypes"]
    return {item["NSPrivacyAccessedAPIType"].removeprefix("NSPrivacyAccessedAPICategory"):
            item["NSPrivacyAccessedAPITypeReasons"] for item in entries}


class PrivacyTests(unittest.TestCase):
    archive = None

    def test_app_reasons(self):
        declared = reasons(APP)
        self.assertEqual(declared["DiskSpace"], ["E174.1"])
        self.assertEqual(declared["FileTimestamp"], ["C617.1"])
        self.assertIn("CA92.1", declared["UserDefaults"])
        self.assertIn("35F9.1", declared["SystemBootTime"])

    def test_disk_space_only_gates_model_download(self):
        phone = (APP / "PhoneMind.swift").read_text()
        log = (APP / "MindLog.swift").read_text()
        self.assertNotIn("systemFreeSize", phone + log)
        self.assertNotIn("volumeAvailableCapacity", log)
        self.assertEqual(phone.count("volumeAvailableCapacityForImportantUsageKey"), 1)
        self.assertLess(phone.index("guard free > need"), phone.index("try await download.run()"))
        self.assertIn('case .failed: "failed"', phone)
        shortage = phone.split("catch let shortage as SpaceNeeded {", 1)[1].split("} catch", 1)[0]
        self.assertIn("state = .failed(", shortage)
        self.assertNotIn("MindLog", shortage)

    def test_log_before_and_after_first_call_on_new_build(self):
        # Exercise the real report filter without accessing a user's log or any device.
        source = (APP / "MindLog.swift").read_text()
        start = source.index("    private static let open =")
        end = source.index("    static func add(", start)
        fixture = "import Foundation\nenum MindLog {\n" + source[start:end] + "}\n" + r'''
let previous = """
=== app opened · old
still on part 1 · 5 MB made in 3 files, 43.67 GB free · warm
preparing failed · Free up 3 GB on this iPhone, then try again.
=== call ended · done
"""
let first = MindLog.recent(previous + "\n=== app opened · new", "new")
precondition(!first.contains("43.67") && !first.contains("Free up"))
precondition(first.contains("=== app opened · new"))
let next = MindLog.recent(previous + "\n=== call started · new\nordinary entry\n27 GB free storage", "new")
precondition(next.contains("ordinary entry") && !next.contains("GB free"))
precondition(!next.contains("=== app opened · old"))
precondition(MindLog.recent("12 GB free", "new").isEmpty)
precondition(MindLog.recent("unrelated\n\nentry\n", "new") == "unrelated\n\nentry\n")
'''
        subprocess.run(["swift", "-"], input=fixture, text=True, check=True)

    def test_optional_archive(self):
        if not self.archive:
            self.skipTest("Pass --archive to check the staged Release binary")
        bundle = self.archive / "Products/Applications/MobileDive.app"
        self.assertEqual(reasons(bundle), reasons(APP))
        imports = set(subprocess.check_output(["nm", "-u", bundle / "MobileDive"], text=True).split())
        self.assertIn("_NSURLVolumeAvailableCapacityForImportantUsageKey", imports)
        self.assertNotIn("_NSFileSystemFreeSize", imports)
        self.assertNotIn("_NSURLVolumeAvailableCapacityKey", imports,
                         "Check the staged FluidAudio variant and rebuild with testflight_voice.sh.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--archive", type=Path)
    PrivacyTests.archive = parser.parse_args().archive
    unittest.main(argv=[__file__])

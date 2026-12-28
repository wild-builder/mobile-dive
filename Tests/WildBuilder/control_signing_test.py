"""Exercise archive policy with synthetic entitlements. No signing or account access."""
import contextlib
import datetime
import io
import json
import os
from pathlib import Path
import plistlib
import runpy
import sys
import tempfile
import unittest
from unittest.mock import patch
import zipfile

CHECK = Path(__file__).resolve().parents[1] / "Flight/archive.py"
APP, ROUTE, CONTROL = "MobileDive.app", "MobileDiveRoute.appex", "DiveControls.appex"
BUNDLE = "org.example.dive"
HOST = "EXAMPLE123." + BUNDLE
GROUP = HOST + ".Controls"
ID, TEAM, KEYS = "application-identifier", "com.apple.developer.team-identifier", "keychain-access-groups"


class SigningTest(unittest.TestCase):
    def setUp(self):
        work = tempfile.TemporaryDirectory()
        self.addCleanup(work.cleanup)
        self.previous = Path(work.name) / "old.ipa"
        self.candidate = Path(work.name) / "new.ipa"
        self.entitlements, self.profiles = {}, {}
        with zipfile.ZipFile(self.previous, "w") as old:
            old.writestr(f"Payload/{APP}/Info.plist", b"")
        with zipfile.ZipFile(self.candidate, "w") as ipa:
            for name, suffix in ((APP, ""), (ROUTE, ".route"), (CONTROL, ".Controls")):
                ent = {ID: HOST + suffix, TEAM: "EXAMPLE123"}
                meta = dict(CFBundleVersion="71", CFBundleShortVersionString="2.0",
                            CFBundleIdentifier=BUNDLE + suffix, UIDeviceFamily=[1], CFBundleExecutable="bin")
                if name != CONTROL:
                    ent["com.apple.developer.networking.networkextension"] = ["packet-tunnel-provider"]
                if name == APP:
                    ent[KEYS] = [HOST, GROUP]
                    meta.update(NSCameraUsageDescription="WebRTC", NSMicrophoneUsageDescription="Talk",
                                UIBackgroundModes=["audio", "screen-capture"], DiveControlGroup=GROUP,
                                NSBonjourServices=["_remotepairing-pairable-host._tcp", "_remotepairing._tcp"],
                                BGTaskSchedulerPermittedIdentifiers=[BUNDLE + ".pairing.*", BUNDLE + ".mind.*"],
                                NSSupportsLiveActivities=True)
                if name == CONTROL:
                    ent[KEYS] = [GROUP]
                    meta.update(DiveControlGroup=GROUP,
                                NSExtension={"NSExtensionPointIdentifier": "com.apple.widgetkit-extension"})
                self.entitlements[name] = ent
                permissions = {**ent, KEYS: ["EXAMPLE123.*"], "beta-reports-active": True}
                self.profiles[name] = dict(TeamIdentifier=["EXAMPLE123"], Entitlements=permissions,
                                           ExpirationDate=datetime.datetime(2099, 1, 1))
                prefix = f"Payload/{APP}/" + ("" if name == APP else f"PlugIns/{name}/")
                ipa.writestr(prefix + "Info.plist", plistlib.dumps(meta))
                ipa.writestr(prefix + "bin", b"https://gs.apple.com/TSS/controller?action=2 "
                             b"raw.githubusercontent.com/doronz88/DeveloperDiskImage/ "
                             b"Troubleshooting.md flight-live.json")
        self.old = dict(self.entitlements[APP])

    def tool(self, args, **kwargs):
        item = Path(args[-1])
        if args[0] == "codesign":
            if args[1] == "--verify":
                return b""
            return plistlib.dumps(self.old if "previous" in item.parts else self.entitlements[item.name])
        if args[0] == "otool":
            return b"ScreenCaptureKit.framework WebRTC.framework" if item.parent.name == APP else b""
        self.assertEqual(args[0], "security")
        return plistlib.dumps(self.profiles[item.parent.name])

    def check(self):
        argv = [str(CHECK), str(self.candidate), "--testflight", "--previous-ipa", str(self.previous)]
        out = io.StringIO()
        with patch.object(sys, "argv", argv), patch.dict(os.environ, WB_BUNDLE_ID=BUNDLE), \
                patch("subprocess.check_output", self.tool), contextlib.redirect_stdout(out):
            runpy.run_path(str(CHECK), run_name="__main__")
        self.assertNotIn(HOST, out.getvalue())
        return json.loads(out.getvalue())

    def test_valid_groups(self):
        report = self.check()
        self.assertTrue(report["distributionProfilesChecked"] and report["updateIdentityChecked"])
        self.assertEqual(len(report["products"]), 3)

    def test_prior_primary_group_changed(self):
        self.old[KEYS] = [GROUP, HOST]
        with self.assertRaisesRegex(AssertionError, "keychain order"):
            self.check()

    def test_controls_cannot_access_sign_in(self):
        for invalid in ([], [HOST], [GROUP, HOST]):
            self.entitlements[CONTROL][KEYS] = invalid
            with self.assertRaises(AssertionError):
                self.check()

    def test_wildcard_or_unpermitted_keychain(self):
        profile = self.profiles[CONTROL]["Entitlements"]
        profile[ID] = "EXAMPLE123.*"
        with self.assertRaisesRegex(AssertionError, "explicit profile"):
            self.check()
        profile[ID], profile[KEYS] = GROUP, ["OTHER.*"]
        with self.assertRaisesRegex(AssertionError, "not provisioned"):
            self.check()

    def test_wrong_prefix(self):
        self.entitlements[CONTROL][ID] = "OTHER." + BUNDLE + ".Controls"
        with self.assertRaisesRegex(AssertionError, "status group"):
            self.check()

    def test_development_and_enterprise_profiles(self):
        self.profiles[ROUTE]["ProvisionedDevices"] = ["example"]
        with self.assertRaisesRegex(AssertionError, "App Store distribution"):
            self.check()
        del self.profiles[ROUTE]["ProvisionedDevices"]
        self.profiles[CONTROL]["ProvisionsAllDevices"] = True
        with self.assertRaisesRegex(AssertionError, "App Store distribution"):
            self.check()


if __name__ == "__main__":
    unittest.main()

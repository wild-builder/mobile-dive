"""Inspect SoriDive resources without printing identifiers or touching a device.

Checks the built product, including unsigned development archives. Does not
replace Tests/Flight/archive.py for release signing and entitlements.
"""
import argparse
import os
from pathlib import Path
import plistlib
import re
import subprocess

ROOT = Path(__file__).resolve().parents[2]


def plist(path):
    with path.open("rb") as stream:
        return plistlib.load(stream)


def check(archive):
    identifier = os.getenv("WB_BUNDLE_ID") or subprocess.check_output(
        ["git", "config", "--local", "--get", "wildbuilder.bundleid"], cwd=ROOT, text=True
    ).strip()
    assert identifier, "Configure the existing bundle identifier first."
    build = (ROOT / "Tools/WildBuilder/BUILD").read_text().strip()
    version = re.search(r"MARKETING_VERSION: ['\"]?([\d.]+)", (ROOT / "iOS/project.yml").read_text())[1]
    base = archive / "Products/Applications/MobileDive.app"
    products = {
        base: ("", "SoriDive", "소리다이브"),
        base / "PlugIns/MobileDiveRoute.appex": (".route", "SoriDive Local", "소리다이브 로컬"),
        base / "PlugIns/DiveControls.appex": (".Controls", "SoriDive", "소리다이브"),
    }
    assert set(base.rglob("*.appex")) == set(products) - {base}
    assert not list(base.rglob("*.mobiledevicepairing"))
    assert not list(base.rglob("*.xctest"))
    for path, (suffix, english, korean) in products.items():
        info = plist(path / "Info.plist")
        assert info["CFBundleIdentifier"] == identifier + suffix
        assert info["CFBundleVersion"] == build and info["CFBundleShortVersionString"] == version
        assert info["CFBundleDisplayName"] == english
        ko = path / "ko.lproj"
        purpose = plist(ko / "InfoPlist.strings")
        assert purpose["CFBundleDisplayName"] == korean
        if path == base:
            assert info.get("UIUserInterfaceStyle") in (None, "Automatic")
            assert info["CFBundleIcons"]["CFBundlePrimaryIcon"]["CFBundleIconName"] == "AppIcon"
            assert info["NSSupportsLiveActivities"]
            assert set(info["UIBackgroundModes"]) == {"audio", "screen-capture"}
            assert "OpenAI" in purpose["NSMicrophoneUsageDescription"]
            for key in ["NSLocalNetworkUsageDescription", "NSCameraUsageDescription"]:
                assert purpose[key]
            assert (ko / "AppShortcuts.strings").is_file()
        if suffix != ".route":
            assert (path / "Assets.car").is_file()
            strings = plist(ko / "Localizable.strings")
            assert strings["Start a Call"] == "통화 시작" and strings["Stop Call"] == "통화 종료"
            if path == base:
                assert strings["Automatic Korean input"] == "한글 자동 입력"
    print(f"PASS SoriDive {version} ({build}) · app, controls, local route, Korean copy and icons")
    print("Resource checks only. Signature and provisioning checks are separate.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive", type=Path)
    check(parser.parse_args().archive)

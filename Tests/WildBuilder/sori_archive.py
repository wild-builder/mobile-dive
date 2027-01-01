"""Inspect SoriDive resources without printing identifiers or touching a device.

Checks the built product, including unsigned development archives. Does not
replace Tests/Flight/archive.py for release signing and entitlements.
"""
import argparse
import json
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
    if not __debug__:
        raise SystemExit("Run without Python optimization to check the archive.")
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
    assert not list(base.rglob("*.dmg"))
    if int(build) >= 71:
        policy = (base / "SoriPrivacy.json").read_bytes()
        assert policy == (ROOT / "iOS/App/SoriPrivacy.json").read_bytes()
        rows = json.loads(policy)
        assert rows and all(isinstance(row[language],list) and len(row[language]) == 2 and
                            all(str(part).strip() for part in row[language])
                            for row in rows for language in ("ko", "en"))
        binary = (base / "MobileDive").read_bytes()
        assert b"/AccessibilityAudit.framework/Support/axauditd" not in binary
        assert b"flight_context_heal" not in binary
        assert b"sori.sharing.v1" in binary or b"privacy.revoke" in binary or "공유 동의 철회".encode() in binary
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
            assert not (path / "SoriDiveCellular.dat").exists()
            assert (ko / "AppShortcuts.strings").is_file()
            assert (path / "KeyboardLayouts.json").is_file()
            # Build 78 was an unmodified keyboard comparison. The new keyboard
            # must be bundled, including its independent clipboard permission.
            assert all(name in binary for name in (
                b"ko-2set", b"keyboard.korean.paste", b"sori.keyboard.korean.allowPaste.v1",
                b"KoreanGrid", b"KoreanKeys", b"KoreanLine",
            ))
            assert not any(name in binary for name in (
                b"CellularShortcut", b"settings.korean", b"help.korean",
            ))
        if suffix != ".route":
            assert (path / "Assets.car").is_file()
            strings = plist(ko / "Localizable.strings")
            assert strings["Start a Call"] == "통화 시작" and strings["Stop Call"] == "통화 종료"
            assert strings["Keyboard"] == "키보드" and strings["On-screen keyboard"] == "화면 키보드"
            assert strings["Korean · Standard 2-set"] == "한국어 · 표준 두벌식"
            assert strings["Allow pasting for Korean text"] == "한글 붙여넣기 허용"
            assert "Automatic Korean input" not in strings and "Korean input" not in strings
            if int(build) >= 81 and not suffix:
                assert strings["Korean typing diagnostics"] == "한글 입력 진단"
                assert strings["Copy summary"] == "진단 요약 복사"
                assert strings["Share summary"] == "진단 요약 공유"
                assert b"sori-typing-v1.json" in binary and b"settings.typingDiagnostics" in binary
            if int(build) >= 82 and not suffix:
                assert b"sori.callPauseMinutes.v1" in binary
                assert strings["Pause call"] == "통화 일시 정지"
                assert strings["Resume call"] == "통화 재개"
                assert strings["Mute microphone"] == "마이크 음소거"
                assert strings["Unmute microphone"] == "마이크 음소거 해제"
            if int(build) >= 83 and not suffix:
                assert strings["Restoring iPhone controls…"] == "기기 제어를 복구하고 있어요"
                assert strings["Cancel Start"] == "연결 취소"
                assert b"control-restore" in binary and b"motion-content-changed" in binary
    print(f"PASS SoriDive {version} ({build}) · app, controls, local route, Korean copy and icons")
    print("Resource checks only. Signature and provisioning checks are separate.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive", type=Path)
    check(parser.parse_args().archive)

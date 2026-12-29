"""Generate the Wild Builder project without editing tracked signing settings."""

import argparse
import os
from pathlib import Path
import re
import subprocess
import tempfile


ROOT = Path(__file__).resolve().parents[2]
STAGE = ROOT / "build/TestFlight/src"
SUFFIXES = {"MobileDive": "", "MobileDiveRoute": ".route", "DiveControls": ".Controls"}
IDENTIFIER = r"[A-Za-z0-9][A-Za-z0-9-]*(?:\.[A-Za-z0-9][A-Za-z0-9-]*)+"


def overrides():
    bundle = os.environ.get("WB_BUNDLE_ID")
    if bundle is None:
        result = subprocess.run(
            ["git", "config", "--local", "--get-all", "wildbuilder.bundleid"],
            cwd=ROOT, capture_output=True, text=True,
        )
        lines = result.stdout.splitlines()
        bundle = lines[0] if result.returncode == 0 and len(lines) == 1 else ""
    if not re.fullmatch(IDENTIFIER, bundle):
        raise SystemExit("Set a valid WB_BUNDLE_ID or local Git wildbuilder.bundleid.")
    build = os.environ.get("WB_BUILD")
    if build is None:
        build = Path(__file__).with_name("BUILD").read_text(encoding="utf-8").strip()
    if not re.fullmatch(r"[1-9][0-9]*", build):
        raise SystemExit("WB_BUILD or Tools/WildBuilder/BUILD must be a positive integer.")
    return bundle, build


def render(template, bundle, build):
    """Accept only the known three-target XcodeGen layout. Preserve comments and formatting."""
    error = "Unexpected iOS/project.yml layout. Review upstream changes before preparing."
    targets = re.findall(r"(?ms)^targets:\n(.*?)(?=^\S|\Z)", template)
    if len(targets) != 1:
        raise SystemExit(error)
    blocks = re.findall(r"(?ms)^  (\S+):\n(.*?)(?=^  \S|\Z)", targets[0])
    if len(blocks) != len(SUFFIXES) or {name for name, _ in blocks} != set(SUFFIXES):
        raise SystemExit(error)
    ids = {}
    for name, block in blocks:
        matches = re.findall(rf"(?m)^        PRODUCT_BUNDLE_IDENTIFIER: ({IDENTIFIER})$", block)
        if len(matches) != 1 or block.count("CFBundleVersion: $(CURRENT_PROJECT_VERSION)") != 1:
            raise SystemExit(error)
        ids[name] = matches[0]
    if template.count("PRODUCT_BUNDLE_IDENTIFIER:") != 3 or template.count("CFBundleVersion:") != 3:
        raise SystemExit(error)
    if template.count("CURRENT_PROJECT_VERSION:") != 1:
        raise SystemExit(error)
    text, count = re.subn(r'(?m)^    CURRENT_PROJECT_VERSION: "[0-9]+"$',
                          f'    CURRENT_PROJECT_VERSION: "{build}"', template)
    if count != 1:
        raise SystemExit(error)
    replacements = {}
    for name, suffix in SUFFIXES.items():
        if ids[name] != ids["MobileDive"] + suffix:
            raise SystemExit(error)
        replacements[ids[name]] = bundle + suffix
    return re.sub(rf"(?m)^(        PRODUCT_BUNDLE_IDENTIFIER: )({IDENTIFIER})$",
                  lambda m: m[1] + replacements[m[2]], text)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--staged", action="store_true",
                        help="Reuse prepared sources and dependencies. Only regenerate project settings.")
    parser.add_argument("--cellular-shortcut", type=Path,
                        help="Embed the reviewed Apple-signed .shortcut for this app identifier.")
    args = parser.parse_args()
    shortcut = None
    if args.cellular_shortcut:
        with args.cellular_shortcut.open("rb") as source:
            shortcut = source.read(1024 * 1024 + 1)
        if not shortcut.startswith(b"AEA1") or not 256 < len(shortcut) <= 1024 * 1024:
            raise SystemExit("Expected a signed shortcut archive (up to 1 MiB).")
    template = (ROOT / "iOS/project.yml").read_text(encoding="utf-8")
    project = render(template, *overrides())
    env = os.environ.copy()
    env.pop("WB_BUNDLE_ID", None)
    if STAGE.resolve() != STAGE:
        raise SystemExit("Refusing to write through a symlinked build tree.")
    if not args.staged:
        subprocess.run(["bash", "Tools/prepare.sh"], cwd=ROOT, env=env, check=True)
    if not (STAGE / "App/App.swift").is_file() or not (STAGE / "project.yml").is_file():
        raise SystemExit("Missing staged app. Run prepare.py without --staged first.")
    # Keep app-specific signed files out of Git. Never silently reuse the
    # previous bundle's shortcut when regenerating a staged project.
    asset = STAGE / "App/SoriDiveCellular.dat"
    if asset.is_symlink() or asset.parent.is_symlink():
        raise SystemExit("Unexpected shortcut resource symlink.")
    asset.unlink(missing_ok=True)
    if shortcut:
        with asset.open("xb") as resource:
            resource.write(shortcut)
    with tempfile.NamedTemporaryFile(mode="w", encoding="utf-8", dir=STAGE, delete=False) as out:
        out.write(project)
    Path(out.name).replace(STAGE / "project.yml")
    # XcodeGen diagnostics can include the value of a build setting.
    subprocess.run(["xcodegen", "generate"], cwd=STAGE, env=env, capture_output=True, check=True)


if __name__ == "__main__":
    try:
        main()
    except subprocess.CalledProcessError as exc:
        raise SystemExit(f"{exc.cmd[0]} failed (exit {exc.returncode}).") from None
    except OSError as exc:
        raise SystemExit(f"Project preparation failed ({exc.strerror}).") from None

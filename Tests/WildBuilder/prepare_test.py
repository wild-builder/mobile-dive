"""Exercise the launcher on a disposable fixture with fake Git and XcodeGen."""

import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest


SOURCE = Path(__file__).resolve().parents[2] / "Tools/WildBuilder/prepare.py"
TEMPLATE = 'settings:\n  base:\n    CURRENT_PROJECT_VERSION: "45"\ntargets:\n'
for target, suffix in (("MobileDive", ""), ("MobileDiveRoute", ".route"), ("DiveControls", ".Controls")):
    TEMPLATE += f"""  {target}:
    settings:
      base:
        PRODUCT_BUNDLE_IDENTIFIER: org.example.upstream{suffix}
    info:
      properties:
        CFBundleVersion: $(CURRENT_PROJECT_VERSION)
"""
TEMPLATE += "schemes:\n  MobileDive:\n    build: {}\n"


class PrepareTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name).resolve()
        self.launcher = self.root / "Tools/WildBuilder/prepare.py"
        self.launcher.parent.mkdir(parents=True)
        shutil.copyfile(SOURCE, self.launcher)
        self.launcher.with_name("BUILD").write_text("79\n")
        self.template = self.root / "iOS/project.yml"
        self.template.parent.mkdir()
        self.template.write_text(TEMPLATE)
        self.staged = self.root / "build/TestFlight/src/project.yml"
        (self.root / "Tools/prepare.sh").write_text("""set -eu
mkdir -p build/TestFlight/src/App
touch build/TestFlight/src/App/App.swift
cp iOS/project.yml build/TestFlight/src/project.yml
echo prepared >> prepare.log
""")
        self.tool("git", """test "$*" = "config --local --get-all wildbuilder.bundleid"
echo org.example.local""")
        self.tool("xcodegen", """test "$*" = generate
test -f App/App.swift
test -z "${WB_BUNDLE_ID:-}"
echo generated >> generate.log""")

    def tool(self, name, script):
        path = self.root / name
        path.write_text("#!/bin/sh\nset -eu\n" + script + "\n")
        path.chmod(0o700)

    def launch(self, *args, ok=True, **env):
        proc = subprocess.run(
            [sys.executable, str(self.launcher), *args], cwd=self.root / "Tools",
            env={"PATH": str(self.root) + os.pathsep + os.defpath, **env},
            capture_output=True, text=True,
        )
        self.assertEqual(proc.returncode == 0, ok, proc.stderr)
        self.assertNotIn("org.example.", proc.stdout + proc.stderr)

    def test_local_config_and_staged_override(self):
        self.launch()
        self.assertEqual(self.staged.read_text(), TEMPLATE.replace("upstream", "local").replace('"45"', '"79"'))
        self.launch("--staged", WB_BUNDLE_ID="org.example.override", WB_BUILD="123")
        self.assertEqual(self.staged.read_text(), TEMPLATE.replace("upstream", "override").replace('"45"', '"123"'))
        self.assertEqual(self.template.read_text(), TEMPLATE)
        self.assertEqual((self.root / "prepare.log").read_text(), "prepared\n")
        self.assertEqual(self.staged.with_name("generate.log").read_text(), "generated\n" * 2)

    def test_invalid_inputs(self):
        self.launch("--staged", ok=False)
        for bundle in ("", "org..a", "org.example.bad\n#", "$(TEAM).example", "org.ex_ample"):
            self.launch(ok=False, WB_BUNDLE_ID=bundle)
        for build in ("0", "-1", "2.0", "3\n#"):
            self.launch(ok=False, WB_BUILD=build)
        self.tool("git", "echo org.example.first\necho org.example.second")
        self.launch(ok=False)
        self.assertFalse(self.staged.exists())

    def test_overlapping_identifiers_are_replaced_once(self):
        self.launch(WB_BUNDLE_ID="org.example.upstream.route")
        self.assertEqual(self.staged.read_text(),
                         TEMPLATE.replace("upstream", "upstream.route").replace('"45"', '"79"'))

    def test_cellular_shortcut_is_not_supported(self):
        asset = self.staged.parent / "App/SoriDiveCellular.dat"
        source = self.root / "sample.shortcut"
        source.write_bytes(b"AEA1" + bytes(400))
        self.launch("--cellular-shortcut", str(source), ok=False)
        self.assertFalse(self.staged.exists())
        self.launch()
        self.assertFalse(asset.exists())
        self.launch("--staged", "--cellular-shortcut", str(source), ok=False)
        self.launch("--staged")
        self.assertFalse(asset.exists())

    def test_upstream_layout_drift(self):
        for old, new in ((".route", ".tunnel"), ("DiveControls:", "NewName:"),
                         ("targets:", "targets:\n  Extra:\n    type: application"),
                         ("$(CURRENT_PROJECT_VERSION)", "42"), ("PRODUCT_BUNDLE_IDENTIFIER", "OTHER_SETTING")):
            self.template.write_text(TEMPLATE.replace(old, new, 1))
            self.launch(ok=False)
        self.assertFalse(self.staged.exists())

    def test_generation_failure_is_private(self):
        self.tool("xcodegen", "cat project.yml >&2\nexit 7")
        self.launch(ok=False, WB_BUNDLE_ID="org.example.override")


if __name__ == "__main__":
    unittest.main()

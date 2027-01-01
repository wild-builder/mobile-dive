#!/bin/bash
# Offline simulator only. Stage the real cursor, gesture logic and a disposable local app.
set -euo pipefail
cd "$(dirname "$0")/../../.."
mkdir -p build/TestFlight
d=$(mktemp -d "$PWD/build/TestFlight/scroll.XXXXXXXX")
echo "Scroll simulation in $d"
mkdir "$d"/{App,Tests}
cp Tests/WildBuilder/ScrollSimulator/Fixture.swift "$d/App/"
cp Tests/WildBuilder/ScrollSimulator/ScrollTests.swift "$d/Tests/"
# Optional negative control. Run identical requests against the old decoder.
# Expect assertions to fail if the historical bug is reproduced.
sourceFile() {
    if [[ "${SCROLL_BASELINE_81:-0}" == 1 ]]; then
        git show "wb-2.0-b81:iOS/App/$1.swift"
    elif [[ "${SCROLL_BASELINE_82:-0}" == 1 ]]; then
        git show "8e0790b079a1162edb785c5e70c38ba4c84c6af8:iOS/App/$1.swift"
    else
        cat "iOS/App/$1.swift"
    fi
}
for name in PilotAction LaunchName; do sourceFile "$name" >"$d/Tests/$name.swift"; done
# Exclude the unrelated keychain IPC implementation.
{ echo 'import Foundation'; sourceFile Channel | sed -n '/^enum Gesture:/,/^}/p'; } >"$d/Tests/Gesture.swift"
cd "$d"
cat >project.yml <<'YAML'
name: ScrollProbe
options:
  deploymentTarget:
    iOS: '27.0'
settings:
  base:
    SUPPORTED_PLATFORMS: iphonesimulator
    TARGETED_DEVICE_FAMILY: '1'
    GENERATE_INFOPLIST_FILE: YES
    SWIFT_VERSION: '5.0'
targets:
  Fixture:
    type: application
    platform: iOS
    sources: [App]
    settings:
      base:
        PRODUCT_BUNDLE_IDENTIFIER: local.divelab.scroll.fixture
        INFOPLIST_KEY_UILaunchScreen_Generation: YES
        INFOPLIST_KEY_UIApplicationSceneManifest_Generation: YES
  ScrollTests:
    type: bundle.ui-testing
    platform: iOS
    sources: [Tests]
    settings:
      base:
        PRODUCT_BUNDLE_IDENTIFIER: local.divelab.scroll.tests
        TEST_TARGET_NAME: Fixture
    dependencies:
      - target: Fixture
schemes:
  Probe:
    build:
      targets:
        Fixture: all
    test:
      targets: [ScrollTests]
YAML
xcodegen generate >/dev/null
sim=$(xcrun simctl create "Offline scroll UI" com.apple.CoreSimulator.SimDeviceType.iPhone-18-Pro com.apple.CoreSimulator.SimRuntime.iOS-27-3)
trap 'xcrun simctl shutdown "$sim" >/dev/null 2>&1 || true; xcrun simctl delete "$sim"' EXIT
xcrun simctl boot "$sim"
xcodebuild -project ScrollProbe.xcodeproj -scheme Probe -destination "platform=iOS Simulator,id=$sim" \
  -derivedDataPath "$d/Derived" -parallel-testing-enabled NO CODE_SIGNING_ALLOWED=NO \
  -resultBundlePath "$d/Results.xcresult" test >run.log 2>&1 || {
  grep -E 'PROBE |error:|failed|TEST FAILED' run.log | tail -22 || true
  exit 1
}
grep -E '^Test Case|PROBE |TEST SUCCEEDED' run.log

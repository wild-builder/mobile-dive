#!/bin/bash
# A throwaway simulator, a local search field and real Apple keyboard taps.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
src="$here/../../../iOS/App"
work=$(mktemp -d "${TMPDIR:-/tmp}/dive-keyboard.XXXXXXXX")
runtime=${DIVE_KEYBOARD_RUNTIME:-com.apple.CoreSimulator.SimRuntime.iOS-27-3}
command -v xcodegen >/dev/null
cp -R "$here/App" "$here/Checks" "$here/project.yml" "$work"
cp "$src/KoreanGrid.swift" "$src/KoreanKeys.swift" "$src/KoreanLatin.swift" "$src/KoreanTyping.swift" \
    "$src/SoriInputIssue.swift" "$src/SoriTypingReport.swift" "$work/Checks"
cd "$work"
echo "Keyboard test results in $work"
xcodegen generate
sim=$(xcrun simctl create 'Mobile Dive isolated keyboard' com.apple.CoreSimulator.SimDeviceType.iPhone-18-Pro "$runtime")
cleanup() {
    xcrun simctl shutdown "$sim" >/dev/null 2>&1 || true
    xcrun simctl delete "$sim"
}
trap cleanup EXIT
xcrun simctl boot "$sim"
xcrun simctl bootstatus "$sim" >boot.log
args=(-scheme Grid65 -project Grid65.xcodeproj -configuration Debug
      -destination "platform=iOS Simulator,id=$sim" -derivedDataPath "$work/Derived"
      -parallel-testing-enabled NO CODE_SIGNING_ALLOWED=NO)
xcodebuild "${args[@]}" build >build.log 2>&1
xcrun simctl install "$sim" "$work/Derived/Build/Products/Debug-iphonesimulator/GridApp.app"
# A fresh simulator may present the one-time QuickPath tutorial.
xcrun simctl launch "$sim" local.probe65.search.app >/dev/null
sleep 3
xcrun simctl terminate "$sim" local.probe65.search.app
xcrun simctl ui "$sim" appearance light
# Two isolated multi-line fields with no messaging or account access.
if [[ ${DIVE_DRAFTS_ONLY:-0} == 1 ]]; then
    xcodebuild "${args[@]}" test -only-testing:Checks/Composer
    exit 0
fi
# The 468-tap limit case is opt-in and takes several minutes.
if [[ ${DIVE_TEST_200:-0} == 1 ]]; then
    xcodebuild "${args[@]}" test -only-testing:Checks/Mixed/testKeyboardLimit
    exit 0
fi
xcodebuild "${args[@]}" test -only-testing:Checks/Checks/testQuery
xcrun simctl ui "$sim" appearance dark
xcodebuild "${args[@]}" test -skip-testing:Checks/Checks/testQuery -skip-testing:Checks/Mixed/testKeyboardLimit -skip-testing:Checks/Composer

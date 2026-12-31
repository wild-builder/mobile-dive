#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
work=$(mktemp -d "${TMPDIR:-/tmp}/flight-policy.XXXXXX")
trap 'rm -r "$work"' EXIT
cp iOS/App/KeyboardLayouts.json "$work/"
swiftc -parse-as-library iOS/App/{LaunchName,Channel,PilotAction,TypingLayout,FlightPolicy,OwnerWords,PhoneSetting,Direct,PhoneMove}.swift Tests/Flight/Policy.swift -o "$work/check"
"$work/check"
swiftc -parse-as-library iOS/App/{LaunchName,Channel,TypingLayout,FlightPolicy,OwnerWords,PhoneSetting,Direct,PhoneMove,RouterSetup,RouterModels,MindStep,MindList,ScreenRead,CallStage}.swift Tests/Flight/Moves.swift -o "$work/moves"
"$work/moves"
sed -n '/^enum SoloPhase /p' iOS/App/Consent.swift > "$work/Phase.swift"
# The macOS 26 host SDK predates AppIntents' execution-target type. Only
# model its value in the two host tests. SDK 27 and the app use Apple's type.
targets="$work/IntentTargets.swift"
: > "$targets"
if [[ "$(xcrun --sdk macosx --show-sdk-version)" == 26.* ]]; then
    echo 'enum IntentExecutionTargets: Equatable, Sendable { case main }' > "$targets"
fi
swiftc -swift-version 5 -parse-as-library \
    iOS/App/{StartAction,CallControl,CallStage,StartGate}.swift "$work/Phase.swift" "$targets" Tests/Flight/Control.swift -o "$work/controls"
"$work/controls"
swiftc -swift-version 5 -parse-as-library iOS/App/{Brain,RouterSetup,RouterModels,SoriSharing}.swift \
    Tests/WildBuilder/Sharing.swift -o "$work/sharing"
"$work/sharing"
swiftc -swift-version 5 -parse-as-library \
    iOS/App/AirplaneStep.swift "$work/Phase.swift" "$targets" Tests/Flight/Steps.swift -o "$work/steps"
"$work/steps"
# Build 23 crashed on every notification tap. The async form of this callback
# finishes off the main thread, and iOS ends an app that does that.
if grep -A2 'didReceive response' iOS/App/SessionNotices.swift | grep -q async; then
    echo 'Answer notification taps with a completion handler on the main thread' >&2; exit 1
fi

bash Tests/WildBuilder/hangul79.sh
bash Tests/Flight/ShoppingSimulator/plan.sh

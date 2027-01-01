#!/bin/bash
# Compile the real call state and microphone router without UIKit, a WebRTC
# session, device services, user settings or any actual microphone access.
set -euo pipefail
cd "$(dirname "$0")/../.."
work=$(mktemp -d "${TMPDIR:-/tmp}/sori-hold.XXXXXXXX")
trap 'rm -rf -- "$work"' EXIT
{
    echo 'import Foundation'
    sed -n '/^protocol VoiceInput:/,/^}$/p' iOS/App/PhoneCall.swift
    sed -n '/^final class MicRoute:/,/^}$/p' iOS/App/FlightLive.swift
} >"$work/Route.swift"
swiftc -swift-version 5 -parse-as-library iOS/App/SoriHold.swift "$work/Route.swift" \
    Tests/WildBuilder/hold_checks.swift -o "$work/hold"
"$work/hold"

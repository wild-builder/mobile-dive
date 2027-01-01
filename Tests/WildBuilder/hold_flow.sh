#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
work=$(mktemp -d "${TMPDIR:-/tmp}/soridive-hold-flow.XXXXXXXX")
trap 'rm -rf "$work"' EXIT
# Extract the entire owner control and recovery path, including its Tasks.
# Supply only host-side stand-ins for the phone, media and transport.
{
    sed '$d' Tests/WildBuilder/hold_flow.swift
    sed -n '/^    \/\/ MARK: Owner-controlled media and input$/,/^    \/\/ MARK: Answering Skydive$/p' iOS/App/FlightLive.swift
    echo '}'
} > "$work/HoldFlow.swift"
swiftc -swift-version 5 -parse-as-library iOS/App/SoriHold.swift "$work/HoldFlow.swift" -o "$work/check"
"$work/check"

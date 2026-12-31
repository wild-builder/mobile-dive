#!/bin/bash
# Deterministic tap and interruption checks, no simulator or device needed.
set -euo pipefail
cd "$(dirname "$0")/../../.."
work=$(mktemp -d "${TMPDIR:-/tmp}/sori-typing.XXXXXXXX")
trap 'rm -rf "$work"' EXIT
swiftc -parse-as-library -swift-version 5 iOS/App/{KoreanGrid,KoreanKeys,KoreanLatin,KoreanTyping}.swift \
    Tests/Flight/ShoppingSimulator/Planner.swift -o "$work/plan"
"$work/plan"

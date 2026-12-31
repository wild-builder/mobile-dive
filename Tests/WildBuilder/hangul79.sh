#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
work=$(mktemp -d "${TMPDIR:-/tmp}/soridive-keys.XXXXXXXX")
trap 'rm -rf "$work"' EXIT
swiftc -parse-as-library iOS/App/{HangulComposer,KoreanKeys}.swift Tests/Flight/KoreanKeysTests.swift -o "$work/tests"
"$work/tests"

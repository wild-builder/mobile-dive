#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
work=$(mktemp -d "${TMPDIR:-/tmp}/sori-diagnostic.XXXXXXXX")
trap 'rm -rf "$work"' EXIT
swiftc -swift-version 5 -parse-as-library iOS/App/{KoreanGrid,KoreanKeys,KoreanLatin,KoreanTyping,SoriInputIssue,SoriTypingReport}.swift \
    Tests/WildBuilder/TypingDiagnostics.swift -o "$work/timings"
"$work/timings"

# Swift must produce exactly the schema handled by the offline reader.
"$work/timings" --report | python3 -B Tools/WildBuilder/typing_report.py >"$work/analysis"
grep -q '자판 전달 완료 2건 · 7자' "$work/analysis"
grep -q '감속 2회' "$work/analysis"
grep -q '속도에서 제외 3건' "$work/analysis"
python3 -B Tests/WildBuilder/typing_report_test.py

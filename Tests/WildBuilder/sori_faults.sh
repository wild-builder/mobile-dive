#!/bin/bash
# Compile the real app string catalogs into an isolated host test bundle. This
# exercises language fallback without changing the Mac's language or preferences.
set -euo pipefail
cd "$(dirname "$0")/../.."
work=$(mktemp -d "${TMPDIR:-/tmp}/soridive-strings.XXXXXXXX")
trap 'rm -rf -- "$work"' EXIT
app="$work/SoriFaultTests.app/Contents"
mkdir -p "$app"/{MacOS,Resources}
cat > "$app/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
    <key>CFBundleExecutable</key><string>Check</string>
    <key>CFBundleIdentifier</key><string>local.soridive.test.faults</string>
    <key>CFBundleDevelopmentRegion</key><string>en</string>
    <key>CFBundleLocalizations</key><array><string>en</string><string>ko</string></array>
</dict></plist>
PLIST
for catalog in Localizable AppShortcuts; do
    xcrun xcstringstool compile "iOS/App/$catalog.xcstrings" --output-directory "$app/Resources"
done
swiftc -swift-version 5 -parse-as-library iOS/App/{FlightOpening,FlightFault,SoriBrand,SoriFault}.swift \
    Tests/WildBuilder/SoriFaultChecks.swift -o "$app/MacOS/Check"
for language in en ko; do
    "$app/MacOS/Check" -AppleLanguages "($language)" "$language"
done

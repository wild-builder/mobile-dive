#!/bin/bash
# Compare all three designs in the same native Icon Composer finish.
set -euo pipefail
cd "$(dirname "$0")/../../.."
tools="$PWD/Tools/WildBuilder/Brand"
out="$PWD/build/SoriDive"
composer="$(xcode-select -p)/../Applications/Icon Composer.app/Contents/Executables/ictool"
mkdir -p "$out/Icons"
work="$out/Concepts"
renderIcon() {
    "$composer" "$1" --export-image --platform iOS --rendition "$2" \
      --width 1024 --height 1024 --scale 1 --output-file "$out/Icons/$3.png" \
      --tint-color 0.565 --tint-strength 0.86 >/dev/null
}
for name in Ripple Flow; do
    mkdir -p "$work/$name.icon/Assets"
    cp iOS/App/AppIcon.icon/icon.json "$work/$name.icon/"
    cp "$tools/$name/"*.svg "$work/$name.icon/Assets/"
    renderIcon "$work/$name.icon" Default "$name"
done
for appearance in Default Dark ClearLight ClearDark TintedLight TintedDark; do
    renderIcon "$PWD/iOS/App/AppIcon.icon" "$appearance" "WaveD-$appearance"
done
xcrun swift "$tools/Gallery.swift" "$out"

#!/bin/bash
# Run after prepare.py and before archiving SoriDive. The app uses Paradee,
# not the LFM3 model loaders that inspect the free space on a device.
set -euo pipefail
cd "$(dirname "$0")/../.."
stage=build/TestFlight/src
manifest=iOS/Voice/Package.swift
url=https://github.com/FluidInference/FluidAudio.git
revision=7e73ea3099706a21cf06e478c4440d1e9cdd0830
cache="$PWD/build/SDK/FluidAudio-$revision.git"
die() { echo "$1" >&2; exit 1; }
[[ -f "$stage/Voice/Package.swift" && -d build/SDK ]] || die 'Run prepare.py first.'
[[ "$(cd "$stage/Voice" && pwd -P)" == "$PWD/$stage/Voice" && ! -L "$stage/FluidAudio" ]] || die 'Unexpected stage symlink.'
grep -Fq ".package(url: \"$url\", exact: \"0.18.8\", traits: [\"TTS\"])" "$manifest" ||
    die 'Review the new FluidAudio version and its privacy API usage.'

# Preserve a pinned copy even if Xcode purges its old checkout after resolving a local package.
work=$(mktemp -d "$stage/.voice.XXXXXX")
trap 'rm -rf "$work"' EXIT
if [[ ! -d "$cache" ]]; then
    source="${WB_FLUIDAUDIO_GIT:-build/wild-builder/Derived/SourcePackages/checkouts/FluidAudio}"
    if [[ ! -d "$source" ]]; then
        [[ "${FLIGHT_FETCH_LOCKED:-0}" == 1 ]] || die 'Provide WB_FLUIDAUDIO_GIT or set FLIGHT_FETCH_LOCKED=1 for initial download.'
        source="$url"
    fi
    git clone -q --bare --no-local --depth 1 --branch v0.18.8 "$source" "$work/sdk.git"
    [[ "$(git -C "$work/sdk.git" rev-parse HEAD)" == "$revision" ]] || die 'Unexpected FluidAudio revision.'
    mv "$work/sdk.git" "$cache"
fi
mkdir "$work/FluidAudio"
git -C "$cache" archive "$revision" | tar -xf - -C "$work/FluidAudio" \
    --exclude 'Sources/FluidAudio/ASR/LFM3Audio' --exclude 'Sources/FluidAudio/TTS/LFM3Audio'
rsync -a --delete "$work/FluidAudio/" "$stage/FluidAudio/"
sed 's|url: "https://github.com/FluidInference/FluidAudio.git", exact: "0.18.8"|path: "../FluidAudio"|' \
    "$manifest" >"$work/Package.swift"
mv "$work/Package.swift" "$stage/Voice/Package.swift"

#!/bin/bash
# Recreate the gallery from isolated, synthetic app states only.
set -euo pipefail
cd "$(dirname "$0")/../../.."
unset FLIGHT_SIM_ID FLIGHT_SIM_TEXT
export FLIGHT_LANGUAGE=ko FLIGHT_LOCALE=ko_KR
out="$PWD/build/SoriDive"
scenes=(guest ready sharing listening asking recovering open-settings open-korean)
bash Tools/WildBuilder/Brand/preview.sh
for style in light dark; do
    log="$out/preview-$style.log"
    FLIGHT_SIM_STYLE=$style bash Tests/Flight/run.sh --preview "${scenes[@]}" | tee "$log"
    source_dir=$(sed -n 's/^Preview stills in //p' "$log")
    [[ "$source_dir" == "$PWD"/build/TestFlight/bright/qa/stills.*/screenshots && -d "$source_dir" ]]
    mkdir -p "$out/ko-$style"
    for state in "${scenes[@]}"; do
        cp "$source_dir/$state.png" "$out/ko-$style/"
    done
done
python3 -B Tools/WildBuilder/Brand/preview_ui.py

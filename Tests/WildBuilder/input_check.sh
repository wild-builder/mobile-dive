#!/bin/bash
# Run in a disposable job without secrets or write access. Candidate Swift
# is executed, but the runner and assertions come from the trusted checkout.
set -euo pipefail
cd "$(dirname "$0")/../.."
[[ $# == 1 && $1 =~ ^[0-9a-f]{40}$ ]] || {
    echo 'Usage: bash Tests/WildBuilder/input_check.sh FULL_COMMIT_SHA' >&2
    exit 2
}
command -v swiftc >/dev/null || { echo 'Swift compiler unavailable' >&2; exit 77; }
work=$(mktemp -d /tmp/mobile-dive-input.XXXXXXXX)
cleanup() { rm -r -- "$work"; }
trap cleanup EXIT
ulimit -c 0
mkdir "$work/run"
for unit in HangulComposer KoreanKeys KoreanEntry LaunchName; do
    git show "$1:iOS/App/$unit.swift" > "$work/run/$unit.swift"
done
cp Tests/Flight/KoreanKeysTests.swift Tests/WildBuilder/InputRoutes.swift "$work/run/"
# Keep the trusted script outside the candidate's writable directory.
cat > "$work/check.sh" <<'CHECK'
set -euo pipefail
swiftc -swift-version 5 -parse-as-library HangulComposer.swift KoreanKeys.swift KoreanKeysTests.swift -o keys
swiftc -swift-version 5 -parse-as-library HangulComposer.swift KoreanKeys.swift KoreanEntry.swift LaunchName.swift InputRoutes.swift -o routes
env -i PATH="$PATH" HOME="$PWD" ./keys
env -i PATH="$PATH" HOME="$PWD" ./routes
CHECK
cd "$work/run"
if [[ ${GITHUB_ACTIONS:-} == true && $(uname -s) == Linux ]]; then
    # Only the inner directory changes owner. The runner retains control of
    # the outer directory, script and cleanup path. No less-isolated fallback.
    chmod 711 "$work"
    chmod 644 "$work/check.sh" ./*.swift
    sudo -n chown nobody:nogroup "$work/run"
    cleanup() { sudo -n /bin/rm -r -- "$work"; }
    swift_bin=$(dirname "$(command -v swiftc)")
    # A private PID namespace reaps any leftover children on exit. Never let
    # untrusted compiler diagnostics or test output issue runner commands.
    if ! sudo -n unshare --net --pid --fork --kill-child --mount-proc -- \
        setpriv --reuid=nobody --regid=nogroup --clear-groups --no-new-privs -- \
        env -i PATH="$swift_bin:/usr/local/bin:/usr/bin:/bin" HOME="$PWD" TMPDIR="$PWD" \
        /bin/bash "$work/check.sh" </dev/null >/dev/null 2>&1; then
        echo "Isolated Swift compilation or Korean input checks failed." >&2
        exit 1
    fi
    echo "Isolated Korean key and routing checks passed."
else
    bash "$work/check.sh"
fi

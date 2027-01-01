#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
work=$(mktemp -d "${TMPDIR:-/tmp}/mobile-dive-session.XXXXXXXX")
cp iOS/App/KeyboardLayouts.json "$work/"
trap 'rm -rf "$work"' EXIT
# Compile the actual event handler, input delivery and cursor fence with local
# stand-ins for WebRTC and the phone. No screen sharing, login or network.
{
 sed '$d' Tests/Flight/SessionChecks.swift
 sed -n '/^    \/\/ MARK: Call privacy gates/,/^    \/\/ MARK: End call privacy gates/p; /^    func arm(/,/^    }$/p; /^    private func remember(/,/^    }$/p; /^    private func settle(/,/^    }$/p' iOS/App/PhoneSession.swift
 sed -n '/^    func changeView(/,/^    }$/p; /^    func fence()/,/^    }$/p; /^    func say(/,/^    }$/p; /^    func answer(/,/^    }$/p; /^    private func consent(/,/^    }$/p; /^    private func parting()/,/^    }$/p; /^    private func post(/,/^    }$/p; /^    private func handle(/,/^    }$/p' iOS/App/PhoneSession.swift | sed 's/events?\.asking()/peek.asking()/'
 sed -n '/^    private func koreanFront(/,/^    }$/p; /^    private func typeKorean(/,/^    }$/p; /^    private func deliverKorean(/,/^    }$/p; /^    private func deliver(/,/^    }$/p' iOS/App/FlightLive.swift | sed 's/private func deliver/func deliver/'
 echo '}'
 sed -n '/^struct PilotInstructions {/,/^}$/p' iOS/App/PhoneSession.swift
 sed -n '/^private final class LiveEvents:/,/^}$/p' iOS/App/PhoneSession.swift
 sed '$d' Tests/Flight/StartupSignals.swift
 sed -n '/^    func waitForTracks()/,/^    }$/p; /^    @discardableResult func invalidate()/,/^    }$/p' iOS/App/Capture.swift
 echo '}'
} > "$work/Session.swift"
swiftc -swift-version 5 -parse-as-library Tests/WildBuilder/KoreanSessionChecks.swift iOS/App/{SoriHold,KoreanEntry,KoreanGrid,KoreanKeys,KoreanLatin,KoreanTyping,HangulComposer,SoriInputIssue,SoriTypingReport,LaunchName,OwnerWords,Direct,PhoneMove,PhoneSetting,Channel,ControlRecovery,Brain,SessionNotices,ScreenFrame,TypingLayout,FlightPolicy,FlightOpening,FlightFault,OwnerAsk,ScreenScope,PilotAction,CallMemory}.swift "$work/Session.swift" -o "$work/check"
"$work/check"
swiftc -swift-version 5 -parse-as-library iOS/App/{Brain,SessionNotices}.swift Tests/Flight/Notices.swift -o "$work/notices"
"$work/notices"
{
 sed '$d' Tests/Flight/Recovery.swift
 sed -n '/^    private func ready(_ id:UUID)/,/^    private func tick(_ id:UUID)/p' iOS/App/FlightLive.swift | sed '$d'
 echo '}'
} > "$work/Recovery.swift"
swiftc -swift-version 5 -parse-as-library iOS/App/{SoriHold,LaunchName,OwnerWords,Direct,PhoneMove,PhoneSetting,Channel,ControlRecovery,TypingLayout,FlightPolicy,FlightOpening,Brain,SessionNotices,ScreenPose}.swift "$work/Recovery.swift" -o "$work/recovery"
"$work/recovery"
bash Tests/WildBuilder/typing_diagnostics.sh
bash Tests/WildBuilder/hold_checks.sh
bash Tests/WildBuilder/hold_flow.sh

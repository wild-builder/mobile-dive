#!/bin/bash
# Modified by Wild Builder for Korean input and its regression tests.
set -euo pipefail
cd "$(dirname "$0")/../.."
work=$(mktemp -d "${TMPDIR:-/tmp}/mobile-dive-session.XXXXXXXX")
cp iOS/App/KeyboardLayouts.json "$work/"
trap 'rm -rf "$work"' EXIT
# Compile the actual event handler, input delivery and cursor fence with local
# stand-ins for WebRTC and the phone. No screen sharing, login or network.
{
 sed '$d' Tests/Flight/SessionChecks.swift
 sed -n '/^    func requireFreshFrame()/,/^    }$/p; /^    func requireRecoveryFrame(/,/^    }$/p; /^    private func confirmsRecovery(/,/^    }$/p; /^    private func sentDisplay(/,/^    }$/p' iOS/App/PhoneSession.swift
 sed -n '/^    func changeView(/,/^    }$/p; /^    func fence()/,/^    }$/p; /^    private func frameSent(/,/^    }$/p; /^    func say(/,/^    }$/p; /^    func answer(/,/^    }$/p; /^    private func consent(/,/^    }$/p; /^    private func parting()/,/^    }$/p; /^    private func post(/,/^    }$/p; /^    private func rejectedText(/,/^    }$/p; /^    private func handle(/,/^    }$/p' iOS/App/PhoneSession.swift | sed 's/events?\.asking()/peek.asking()/'
 sed -n '/^    private func koreanFront(/,/^    }$/p; /^    private func typeKorean(/,/^    }$/p; /^    private func deliver(/,/^    }$/p' iOS/App/FlightLive.swift | sed 's/private func deliver/func deliver/'
 echo '}'
 sed -n '/^private final class LiveEvents:/,/^}$/p' iOS/App/PhoneSession.swift
 sed '$d' Tests/Flight/StartupSignals.swift
 sed -n '/^    func waiting(for cutoff:/,/^    }$/p; /^    private func discardDisplay()/,/^    }$/p; /^    func checkDisplay(/,/^    }$/p; /^    private func confirmStill(/,/^    }$/p' iOS/App/Capture.swift
 sed -n '/^    func waitForTracks()/,/^    }$/p; /^    @discardableResult func invalidate()/,/^    }$/p' iOS/App/Capture.swift
 echo '}'
 echo 'extension DisplayCheck {'
 sed -n '/^    func requestDisplayCheck(.* {$/,/^    }$/p' iOS/App/Capture.swift
 echo '}'
} > "$work/Session.swift"
swiftc -swift-version 5 -parse-as-library iOS/App/KoreanKeys.swift Tests/Flight/KoreanKeysTests.swift -o "$work/keys"
"$work/keys"
swiftc -D DEBUG -swift-version 5 -parse-as-library iOS/App/{KoreanEntry,KoreanKeys,KoreanGrid,KoreanLatin,KoreanTyping,SoriInputIssue,LaunchName,OwnerWords,Direct,PhoneMove,PhoneSetting,Channel,ControlRecovery,Brain,SessionNotices,ScreenFrame,TypingLayout,FlightPolicy,FlightOpening,FlightFault,OwnerAsk,ScreenScope,PilotAction,CallMemory}.swift Tests/WildBuilder/KoreanSessionChecks.swift "$work/Session.swift" -o "$work/check"
"$work/check"
swiftc -swift-version 5 -parse-as-library iOS/App/{Brain,SessionNotices}.swift Tests/Flight/Notices.swift -o "$work/notices"
"$work/notices"
{
 sed '$d' Tests/Flight/Recovery.swift
 sed -n '/^    private func ready(_ id:UUID)/,/^    private func tick(_ id:UUID)/p' iOS/App/FlightLive.swift | sed '$d'
 echo '}'
} > "$work/Recovery.swift"
swiftc -swift-version 5 -parse-as-library iOS/App/{LaunchName,OwnerWords,Direct,PhoneMove,PhoneSetting,Channel,ControlRecovery,TypingLayout,FlightPolicy,FlightOpening,Brain,SessionNotices,ScreenPose}.swift "$work/Recovery.swift" -o "$work/recovery"
"$work/recovery"

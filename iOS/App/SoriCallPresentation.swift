// SoriDive · Wild Builder
import SwiftUI

/// A read-only projection. Neither animations nor navigation initiate a call.
struct SoriCallPresentation {
    let mood: SoriWave.Mood
    let headline: String
    let detail: String
    let symbol: String?
    let startStep: StartStep?

    // These are milestones, not an estimate of time remaining. Reconnecting
    // during the foreground check must not appear to start another call.
    enum StartStep: Int, CaseIterable {
        case controls = 1, foreground, sharing, call

        var name: String {
            switch self {
            case .controls: SoriBrand.text("기기 제어 연결", "Phone controls")
            case .foreground: SoriBrand.text("현재 앱 확인", "Active app")
            case .sharing: SoriBrand.text("화면 공유", "Screen sharing")
            case .call: SoriBrand.text("통화 연결", "Call connection")
            }
        }
    }

    @MainActor init(_ model: FlightLive, setup: FlightModel, micDenied: Bool) {
        let t = SoriBrand.text
        let l = SoriBrand.localized
        var icon: String?
        var step: StartStep?
        var state = SoriWave.Mood.idle
        let title: String
        var body = ""
        if setup.pairing || setup.busy {
            title = l(setup.title)
            body = l(setup.info)
            state = .connecting
        } else if model.signingIn {
            title = t("로그인을 마쳐 주세요", "Finish signing in")
            body = t("브라우저에서 승인한 뒤 이곳으로 돌아오세요.", "Approve in the browser, then come back here.")
            state = .connecting
        } else {
            switch model.phase {
            case .idle:
                if let fault = model.fault {
                    title = SoriFault.title(fault)
                    body = SoriFault.message(fault)
                } else if micDenied {
                    title = t("마이크 접근을 허용해 주세요", "Turn on the microphone")
                    body = t("설정에서 마이크를 켜야 음성으로 부탁할 수 있어요.", "Enable microphone access in Settings to speak.")
                    icon = "mic.slash"
                } else if model.checked {
                    title = t("기기 연결을 확인했어요", "Connection works")
                    body = t("이제 이 iPhone을 제어할 수 있어요. 연결 테스트가 끝났어요.", "This iPhone can be controlled. The connection test has ended.")
                    icon = "checkmark"
                } else {
                    title = t("무엇을 도와드릴까요?", "Ready when you are")
                }
            case .waking, .connecting, .testing:
                state = .connecting
                body = t("이 화면에서 잠시 기다려 주세요.", "Keep SoriDive open.")
                if model.checking || model.phase == .testing {
                    title = t("iPhone을 확인하고 있어요", "Checking your iPhone")
                    if !model.status.isEmpty { body = l(model.status) }
                } else if model.phase == .connecting {
                    step = model.todo.isEmpty ? .call : .sharing
                    title = model.todo.isEmpty
                        ? t("통화를 연결하고 있어요", "Connecting the call")
                        : t("공유 창을 닫아 주세요", "Dismiss the sharing panel")
                } else {
                    switch model.status {
                    case "Checking the active app…", "Waiting for iOS to respond…":
                        step = .foreground
                        title = l(model.status)
                    case "Restoring iPhone controls…":
                        step = .foreground
                        state = .recovering
                        icon = "arrow.triangle.2.circlepath"
                        title = l(model.status)
                        body = t("iOS 응답이 늦어 자동으로 다시 연결해요. 이 화면에서 기다려 주세요.",
                                 "iOS is slow to respond. Keep SoriDive open while it reconnects automatically.")
                    case "Preparing screen sharing…":
                        step = .sharing
                        title = l(model.status)
                    default:
                        step = .controls
                        title = t("연결을 준비하고 있어요", "Getting ready")
                        if !model.status.isEmpty { body = l(model.status) }
                    }
                }
            case .sharing:
                step = .sharing
                state = .sharing
                title = t("화면 공유를 승인해 주세요", "Share your screen")
            case .live:
                state = .recovering
                switch model.callHold {
                case .manual:
                    icon = "pause.fill"
                    title = t("통화 일시 정지", "Call paused")
                    body = t("화면·음성 전송과 기기 조작을 멈췄어요. iOS 공유 표시는 남을 수 있어요.",
                             "Screen and audio transmission and phone controls are paused. iOS may still show sharing indicators.")
                    if model.microphoneMuted {
                        body += t("\n재개 후에도 마이크는 음소거 상태예요.", "\nThe microphone will stay muted when you resume.")
                    }
                case .locked:
                    icon = "lock.fill"
                    title = t("잠금으로 일시 정지", "Paused while locked")
                    body = t("잠금을 풀면 화면 공유 상태를 확인하고 통화 복구를 시도해요.",
                             "SoriDive will check sharing and try to resume when you unlock your iPhone.")
                case .recovering:
                    icon = "arrow.triangle.2.circlepath"
                    title = t("통화를 복구하고 있어요", "Restoring the call")
                    body = t("사용할 앱으로 돌아가면 새 화면을 확인하고 통화 복구를 시도해요.",
                             "Return to the app you want to use. SoriDive will check the new screen and try to resume.")
                case .needsSharing:
                    icon = "rectangle.on.rectangle"
                    title = t("화면 공유가 필요해요", "Screen sharing required")
                    body = t("계속하려면 iOS에서 마이크와 전체 화면 공유를 다시 승인해 주세요.",
                             "To continue, allow the microphone and share your entire screen again in iOS.")
                case .running:
                    state = .connected
                    if model.ask != nil {
                        state = .question
                        icon = "hand.raised.fill"
                        title = t("이 작업을 허용할까요?", "Allow this step?")
                    } else if model.rejoiningCall || model.controlsPaused {
                        state = .recovering
                        icon = "arrow.triangle.2.circlepath"
                        title = model.rejoiningCall ? t("통화를 다시 연결하고 있어요", "Reconnecting the call")
                            : t("기기 제어를 다시 연결하고 있어요", "Reconnecting controls")
                        body = model.microphoneMuted
                            ? t("음소거 중에도 화면 공유는 계속될 수 있어요.", "Screen sharing may continue while the microphone is muted.")
                            : t("제어가 멈춰도 화면과 음성 공유는 계속될 수 있어요.", "Screen and microphone sharing can continue while controls are paused.")
                    } else if model.microphoneMuted {
                        icon = "mic.slash.fill"
                        title = t("마이크 음소거", "Microphone muted")
                        body = t("내 목소리는 전달되지 않아요. 다른 앱에서는 화면 공유와 기기 조작이 계속돼요.",
                                 "Your voice is muted. Screen sharing and phone control continue in other apps.")
                    } else {
                        // Returning to the app pauses remote input. Never claim the
                        // service is listening merely because a call is connected.
                        title = t("통화가 연결됐어요", "Call connected")
                        body = t("다른 앱에서 말씀하세요.\n여기서는 글로 답할 수 있어요.", "Switch to another app to speak. You can reply here by text.")
                    }
                }
            case .stopping:
                state = .ending
                title = model.status.isEmpty ? t("연결을 종료하고 있어요", "Disconnecting") : l(model.status)
            }
        }
        mood = state
        headline = title
        detail = body
        symbol = icon
        startStep = step
    }
}

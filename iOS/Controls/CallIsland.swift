// SoriDive · Wild Builder. Keep the activity payload independent of presentation.
import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

/// Compact and minimal modes stay symbolic. Only the expanded view has room for
/// both the action and a clear, reachable stop control.
struct CallIsland: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: DiveCallAttributes.self) { context in
            CallCard(call: CallSight(context.state, stale: context.isStale))
        } dynamicIsland: { context in
            let call = CallSight(context.state, stale: context.isStale)
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    CallMark(call: call).environment(\.colorScheme, .dark)
                        .frame(width: 38, height: 38).padding(.leading, 6).padding(.top, 6)
                        .accessibilityHidden(true)
                }
                DynamicIslandExpandedRegion(.center) {
                    CallTitle(call: call, flat: true).foregroundStyle(.white)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    CallStop().environment(\.colorScheme, .dark).padding(.trailing, 4).padding(.top, 3)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    CallWords(call: call).foregroundStyle(.white).padding(.horizontal, 10).padding(.top, 2)
                }
            } compactLeading: {
                // iOS cuts off whatever reaches the edge, like the ring.
                CallMark(call: call).environment(\.colorScheme, .dark).frame(width: 22, height: 22).padding(2)
            } compactTrailing: {
                EmptyView()
            } minimal: {
                CallMark(call: call).environment(\.colorScheme, .dark).frame(width: 24, height: 24)
            }
            .keylineTint(SoriTheme.accent)
        }
    }
}

private extension CallStage.Kind {
    var label: String {
        guard SoriBrand.korean else { return word }
        switch self {
        case .loading: return "준비 중"
        case .listening: return "듣는 중"
        case .hearing: return "음성 인식 중"
        case .thinking: return "생각 중"
        case .tap: return "탭하는 중"
        case .type: return "입력 중"
        case .scroll: return "스크롤 중"
        case .open: return "여는 중"
        case .wait: return "기다리는 중"
        case .asking: return "승인 필요"
        case .done: return "작업 완료"
        case .stopped: return "작업 중단"
        }
    }
}

private struct CallSight {
    let stage: CallStage?
    let since: Date?
    let word: String
    init(_ state: DiveCallAttributes.ContentState, stale: Bool) {
        // Expired data does not prove that sharing has stopped. Hide the old
        // request and timer but keep Stop available with its original intent.
        since = stale ? nil : state.connectedAt
        stage = since == nil ? nil : state.stage
        if stale {
            word = SoriBrand.text("상태 확인 필요", "Check call")
        } else if since == nil {
            word = SoriBrand.text("연결 중", "Connecting")
        } else {
            word = stage?.kind.label ?? SoriBrand.text("통화 중", "Live")
        }
    }
}

/// The ring fills in the time a step usually takes.
private struct CallMark: View {
    let call: CallSight
    var body: some View {
        GeometryReader { space in
            let size = min(space.size.width, space.size.height)
            ZStack {
                if let stage = call.stage {
                    if let from = stage.from, let until = stage.until, until > from {
                        Circle().stroke(lineWidth: size * 0.09).opacity(0.25)
                        ProgressView(timerInterval: from...until, countsDown: false) {} currentValueLabel: {}
                            .progressViewStyle(.circular)
                    }
                    Image(systemName: stage.kind.symbol)
                        .font(.system(size: size * (stage.from == nil ? 0.62 : 0.42), weight: .semibold))
                } else {
                    Image(.skydive).font(.system(size: size * 0.78))
                }
            }
            .frame(width: space.size.width, height: space.size.height)
        }
        .foregroundStyle(tone).tint(tone)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(call.word)
    }
    private var tone: Color {
        switch call.stage?.kind {
        case .asking, .stopped: SoriTheme.warning
        default: SoriTheme.accent
        }
    }
}

private struct CallTitle: View {
    let call: CallSight
    /// One line in the island, which is at most 160 points tall.
    var flat = false
    var body: some View {
        let row = flat ? AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 8)) : AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
        row {
            Text(call.word).font(.headline).layoutPriority(1)
            more.font(.subheadline).monospacedDigit().opacity(0.8)
        }
        .lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
    private var more: Text {
        guard let stage = call.stage else { return call.since.map { Text($0, style: .timer) } ?? Text(SoriBrand.name) }
        let step = stage.step > 0 ? SoriBrand.text("\(stage.step)단계 · ", "Step \(stage.step) · ") : ""
        if let began = stage.began { return Text("\(step)\(Text(began, style: .timer))") }
        guard stage.kind.ended, let took = stage.took else { return Text(SoriBrand.name) }
        let steps = stage.step > 0 ? SoriBrand.text("\(stage.step)단계 · ", "\(stage.step) step\(stage.step == 1 ? "" : "s") · ") : ""
        return Text(steps + Duration.seconds(took).formatted(.units(allowed: [.minutes, .seconds], width: .abbreviated, fractionalPart: .hide)))
    }
}

/// What its owner asked for and what it does about it. Hidden while locked.
private struct CallWords: View {
    let call: CallSight
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            if let stage = call.stage {
                if !stage.request.isEmpty { Text(verbatim: "“\(stage.request)”").font(.subheadline.weight(.semibold)).lineLimit(1) }
                if !stage.detail.isEmpty { Text(verbatim: stage.detail).font(.subheadline).opacity(0.8).lineLimit(2).fixedSize(horizontal: false, vertical: true) }
                else if stage.request.isEmpty && stage.kind == .listening {
                    Text(SoriBrand.text("무엇을 할지 말씀해 주세요.", "Say what to do.")).font(.subheadline).opacity(0.8)
                }
            }
        }
        .privacySensitive().frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct CallStop: View {
    var body: some View {
        Button(intent: DiveControlIntent(.stop)) {
            Image(systemName: "stop.fill").font(.system(size: 17, weight: .bold)).foregroundStyle(SoriTheme.onAccent)
                .frame(width: 44, height: 44).background(SoriTheme.stop, in: Circle())
        }
        .buttonStyle(.plain).accessibilityLabel("Stop Call")
    }
}

private struct CallCard: View {
    let call: CallSight
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                CallMark(call: call).frame(width: 40, height: 40)
                    .background(SoriTheme.accent.opacity(0.10), in: Circle())
                    .accessibilityHidden(true)
                CallTitle(call: call)
                CallStop()
            }
            if call.stage != nil { CallWords(call: call) }
        }
        .padding(16).foregroundStyle(SoriTheme.ink)
        // Drawn here, because iOS mixes a tint with the wallpaper.
        .frame(maxWidth: .infinity, maxHeight: .infinity).background(SoriTheme.ground)
    }
}

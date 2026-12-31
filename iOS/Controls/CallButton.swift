// Modified by Wild Builder for SoriDive.
import AppIntents
import SwiftUI
import WidgetKit

@main struct DiveControls: WidgetBundle {
    var body: some Widget {
        CallButton()
        CallIsland()
    }
}

struct CallButton: ControlWidget {
    struct Provider: ControlValueProvider {
        var previewValue: CallControl { .idle }
        func currentValue() async throws -> CallControl { .read() }
    }

    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: CallControl.kind, provider: Provider()) { phase in
            ControlWidgetButton(action: DiveControlIntent(phase.action)) {
                switch phase {
                case .idle: Label("Start a Call", image: .skydive)
                case .starting: Label("Cancel Start", systemImage: "xmark.circle.fill")
                case .live: Label("Stop Call", systemImage: "stop.circle.fill")
                case .stopping: Label("Ending Call…", systemImage: "hourglass")
                }
            }
            .tint(tint(for: phase))
        }
        .displayName("SoriDive")
        .description("Start or end a SoriDive call.")
    }

    private func tint(for phase: CallControl) -> Color {
        switch phase {
        case .idle: SoriTheme.accent
        case .starting: .teal
        case .live: .red
        case .stopping: .orange
        }
    }
}

// SoriDive · Wild Builder
import SwiftUI

// Keep the upstream view API while using the shared SoriDive colors.
typealias FlightPalette = SoriTheme

struct FlightButton: ButtonStyle {
    enum Tone { case primary, quiet, stop }
    var tone = Tone.primary
    init(_ tone: Tone = .primary) { self.tone = tone }
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduced

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline).multilineTextAlignment(.center)
            .padding(.horizontal, 20).padding(.vertical, 14)
            .frame(maxWidth: .infinity, minHeight: 58)
            .foregroundStyle(tone == .quiet ? FlightPalette.ink : FlightPalette.onAccent)
            .background(tone == .quiet ? FlightPalette.soft : tone == .stop ? FlightPalette.stop : FlightPalette.accent, in: Capsule())
            .contentShape(Capsule())
            .scaleEffect(configuration.isPressed && !reduced ? 0.98 : 1)
            .opacity(!enabled ? 0.4 : configuration.isPressed ? 0.8 : 1)
            .animation(reduced ? nil : .smooth(duration: 0.17), value: configuration.isPressed)

    }
}

/// The smaller choice beside a main button.
struct FlightTextButton: ButtonStyle {
    var color = FlightPalette.ink
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.subheadline.weight(.medium)).foregroundStyle(color)
            .padding(.horizontal, 6).frame(minHeight: 44).contentShape(Rectangle())
            .opacity(configuration.isPressed ? 0.5 : 1)
    }
}

/// A round control in the corner of a page or beside a main button.
struct FlightIconButton: ButtonStyle {
    var filled = false
    var size: CGFloat = 44
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.system(size: size * 0.41, weight: .medium)).foregroundStyle(FlightPalette.ink)
            .frame(width: size, height: size)
            .background(filled ? FlightPalette.soft : .clear, in: Circle()).contentShape(Circle())
            .opacity(configuration.isPressed ? 0.5 : 1)
    }
}

// SoriDive · Wild Builder
import SwiftUI

struct SoriMark: View {
    var body: some View {
        Image("SoriMark").renderingMode(.template).resizable().scaledToFit().accessibilityHidden(true)
    }
}

/// An ornamental sound field. The light follows the existing capture meter,
/// without requesting permission or starting another audio session.
struct SoriWave: View {
    enum Mood { case idle, connecting, sharing, connected, question, recovering, ending }
    var mood: Mood = .idle
    var level: Double = 0
    var paused = false
    var symbol: String?
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.scenePhase) private var scene
    @Environment(\.colorScheme) private var appearance
    @AppStorage("sori.animations") private var animations = true
    @State private var driver = VoiceLight()

    var body: some View {
        let live = mood == .connected
        let still = reduced || !animations || paused || scene != .active || mood == .question
        TimelineView(.animation(minimumInterval: live ? 1 / 30 : 1 / 18, paused: still)) { clock in
            let sample = driver.sample(time: clock.date.timeIntervalSinceReferenceDate,
                                       level: level, live: live, paused: still, reduced: reduced)
            let intensity = still ? 0 : sample.amplitude
            let time = still ? 0.0 : sample.elapsed
            let t = time * (mood == .connecting ? 1.9 : mood == .recovering ? 0.6 : 1)
            GeometryReader { proxy in
                let diameter = min(proxy.size.height * 0.57, proxy.size.width * 0.46)
                let drift = still ? 0 : sin(t * 1.4) * 0.024
                ZStack {
                    Circle()
                        .fill(RadialGradient(colors: [FlightPalette.mist, FlightPalette.mist.opacity(0)],
                                             center: .center, startRadius: 0, endRadius: diameter * 1.32))
                        .frame(width: diameter * 2.64, height: diameter * 2.64)
                    Canvas { context, size in
                        drawWave(&context, size: size, phase: t, intensity: intensity)
                    }
                    ForEach(0..<2, id: \.self) { index in
                        let ratio = 1.13 + Double(index) * 0.16
                        Circle().stroke(tint.opacity(index == 0 ? 0.18 : 0.09), lineWidth: 0.8)
                            .frame(width: diameter * ratio, height: diameter * ratio)
                            .scaleEffect(1 + intensity * 0.12 + drift * Double(index + 1))
                    }
                    pearl(size: diameter, time: t)
                        .scaleEffect(mood == .ending ? 0.78 : 1 + drift + intensity * 0.075)
                }
                .frame(width: proxy.size.width, height: proxy.size.height)
            }
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }

    private var tint: Color { mood == .recovering ? FlightPalette.warning : FlightPalette.accent }
    private func pearl(size: CGFloat, time: Double) -> some View {
        let warm = mood == .recovering
        let high = warm ? Color(red: 1, green: 0.73, blue: 0.35) : Color(red: 0.21, green: 0.88, blue: 0.77)
        let mid = warm ? Color(red: 0.82, green: 0.42, blue: 0.04) : Color(red: 0, green: 0.54, blue: 0.55)
        let deep = warm ? Color(red: 0.48, green: 0.2, blue: 0.02) : Color(red: 0, green: 0.22, blue: 0.29)
        return ZStack {
            Circle().fill(RadialGradient(colors: [high, mid, deep],
                                         center: UnitPoint(x: 0.29 + 0.12 * sin(time), y: 0.02),
                                         startRadius: 0, endRadius: size * 1.02))
                .overlay {
                    Circle().strokeBorder(LinearGradient(colors: [.white.opacity(0.8), .clear, high.opacity(0.48)],
                                                          startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1.35)
                }
                .shadow(color: mid.opacity(0.22), radius: size * 0.18, y: size * 0.09)
            if let symbol {
                Image(systemName: symbol).font(.system(size: size * 0.38, weight: .semibold))
            } else {
                SoriMark().frame(width: size * 0.51, height: size * 0.51)
            }
        }
        .foregroundStyle(.white)
        .frame(width: size, height: size)
    }

    private func drawWave(_ context: inout GraphicsContext, size: CGSize, phase: Double, intensity: Double) {
        let w = size.width, h = size.height
        let aqua = Color(red: 0.06, green: 0.75, blue: 0.66)
        let colors: [Color] = mood == .recovering ? [.clear, tint, tint, .clear] : [.clear, aqua, tint, aqua, .clear]
        let gradient = GraphicsContext.Shading.linearGradient(Gradient(colors: colors),
            startPoint: CGPoint(x: 0, y: h / 2), endPoint: CGPoint(x: w, y: h / 2))
        let height = h * (0.185 + intensity * 0.15)
        let frequency = mood == .sharing ? 1.6 : 1
        for i in 0...20 {
            let lane = Double(i) / 20
            var path = Path()
            for j in 0...84 {
                let x = Double(j) / 84
                let envelope = sin(x * .pi)
                let curve = sin(11 * x + 2.9 * lane + phase * frequency) * 0.72
                let flow = cos(19 * x - 1.2 * lane - phase * 0.6) * 0.24
                let spread = (lane - 0.5) * 0.75
                let y = h * 0.5 + height * (curve + flow + spread) * envelope
                let p = CGPoint(x: x * w, y: y)
                if j == 0 { path.move(to: p) } else { path.addLine(to: p) }
            }
            context.opacity = (appearance == .dark ? 0.39 : 0.48) * (mood == .question ? 0.55 : 1)
            context.stroke(path, with: gradient, lineWidth: i % 5 == 0 ? 0.95 : 0.53)
        }
    }
}

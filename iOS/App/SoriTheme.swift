// SoriDive · Wild Builder
import SwiftUI

/// Dynamic colors resolve inside sheets and UIKit controls, too.
enum SoriTheme {
    static let ground = color(0xF5F8FA, 0x0A151C)
    static let surface = color(0xFFFFFF, 0x11242D)
    static let soft = color(0xE7EFF1, 0x1C343D)
    static let line = color(0xDCE7EB, 0x29424D)
    static let ink = color(0x14272F, 0xECF6F5)
    static let detail = color(0x4E636D, 0xA9BFC7)
    static let accent = color(0x006D70, 0x6FDED3)
    static let onAccent = color(0xFFFFFF, 0x0A151C)
    static let good = color(0x00735C, 0x68DEB4)
    static let stop = color(0xBE3330, 0xFF8E84)
    static let warning = color(0x9A4B00, 0xFFBD72)
    static let mist = color(0xDAF5F0, 0x0C3036)

    private static func color(_ light: Int, _ dark: Int) -> Color {
        Color(uiColor: UIColor { traits in
            let rgb = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: CGFloat(rgb >> 16) / 255, green: CGFloat((rgb >> 8) & 255) / 255,
                           blue: CGFloat(rgb & 255) / 255, alpha: 1)
        })
    }

    static func scheme(_ preference: String) -> ColorScheme? {
        switch preference {
        case "light": .light
        case "dark": .dark
        default: nil
        }
    }
}

// SoriDive · Wild Builder. Shared by the app and the controls extension.
import Foundation

enum SoriBrand {
    static let korean = Bundle.main.preferredLocalizations.first?.hasPrefix("ko") == true
    static let name = text("소리다이브", "SoriDive")
    static let localName = text("소리다이브 로컬", "SoriDive Local")

    static func text(_ ko: String, _ en: String) -> String { korean ? ko : en }

    // Use only for fixed messages from our own connection and setup code.
    // Never reinterpret user/AI responses, protocol identifiers or stored credentials.
    static func localized(_ english: String) -> String {
        if english.hasSuffix(" Local VPN off.") {
            return localized(String(english.dropLast(" Local VPN off.".count))) + " " + localized("Local VPN off.")
        }
        let string = Bundle.main.localizedString(forKey: english, value: nil, table: nil)
        return string.replacingOccurrences(of: "Mobile Dive Local", with: localName)
            .replacingOccurrences(of: "Mobile Dive", with: name)
    }
}

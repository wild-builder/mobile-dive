// SoriDive · Wild Builder
import Foundation
import CryptoKit

/// One active grant on this device. Changing the route or routing overrides
/// invalidates it. It never replaces the iOS approvals for each call.
enum SoriSharing: Equatable {
    case local, skydive
    case routed(maker: String, model: String, speech: String, routing: String, extra: String)

    static let key = "sori.sharing.v1"
    static let korean = Locale.preferredLanguages.first?.hasPrefix("ko") == true
    static func text(_ ko: String, _ en: String) -> String { korean ? ko : en }

    @MainActor static func current(_ brain: Brain) -> Self {
        switch brain {
        case .phone: return .local
        case .skydive: return .skydive
        case .mix:
            let setup = RouterSetup.saved
            let options = setup.options(for: setup.hands)
            let fallback = options["models"] as? [String] ?? []
            let primary = options["model"] as? String ?? setup.hands.id
            let models = ([primary] + fallback.filter { $0 != primary }).joined(separator: ", ")
            return .routed(maker: setup.hands.maker, model: models, speech: setup.ears.rawValue,
                           routing: setup.tuning.json ?? "", extra: setup.hands.extra ?? "")
        }
    }

    private var token: String? {
        switch self {
        case .local: return nil
        case .skydive: return "openai.skydive"
        case let .routed(maker, model, speech, routing, extra):
            // Do not duplicate free-form routing parameters in UserDefaults.
            let data = try? JSONEncoder().encode([maker, model, speech, routing, extra])
            return data.map { "router." + Data(SHA256.hash(data: $0)).base64EncodedString() }
        }
    }

    func permitted(in store: UserDefaults = .standard) -> Bool {
        if self == .local { return true }
        guard let token else { return false }
        return store.string(forKey: Self.key) == token
    }

    func approve(in store: UserDefaults = .standard) {
        if let token { store.set(token, forKey: Self.key) }
    }

    static func revoke(in store: UserDefaults = .standard) {
        store.removeObject(forKey: key)
    }
}

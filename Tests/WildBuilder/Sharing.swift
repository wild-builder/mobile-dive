import Foundation

// Offline stand-in for the unrelated credit lookup in RouterSetup.
enum RouterVault { static func read() -> String? { nil } }

@main struct SharingTests {
    static func main() {
        let name = "soridive-test-" + UUID().uuidString
        let store = UserDefaults(suiteName: name)!
        defer { store.removePersistentDomain(forName: name) }
        let chat = SoriSharing.skydive
        let local = SoriSharing.local
        let route = SoriSharing.routed(maker: "Sample", model: "model-1", speech: "voice", routing: "user-defined", extra: "")
        precondition(local.permitted(in: store))
        precondition(!chat.permitted(in: store) && !route.permitted(in: store))
        chat.approve(in: store)
        precondition(chat.permitted(in: UserDefaults(suiteName: name)!))
        precondition(!route.permitted(in: store))
        route.approve(in: store)
        precondition(route.permitted(in: store) && !chat.permitted(in: store))
        precondition(!store.string(forKey: SoriSharing.key)!.contains("user-defined"))
        for changed in [
            SoriSharing.routed(maker: "Other", model: "model-1", speech: "voice", routing: "user-defined", extra: ""),
            .routed(maker: "Sample", model: "model-2", speech: "voice", routing: "user-defined", extra: ""),
            .routed(maker: "Sample", model: "model-1", speech: "other", routing: "user-defined", extra: ""),
            .routed(maker: "Sample", model: "model-1", speech: "voice", routing: "other", extra: ""),
            .routed(maker: "Sample", model: "model-1", speech: "voice", routing: "user-defined", extra: "new")
        ] { precondition(!changed.permitted(in: store)) }
        SoriSharing.revoke(in: store)
        precondition(!route.permitted(in: store) && !chat.permitted(in: store))
        precondition(local.permitted(in: store))
        print("Passed opt-in, persistence, AI changes, routing overrides, local calls and withdrawal")
    }
}

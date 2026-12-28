// SoriDive · Wild Builder
import Foundation
import Network
import Observation

/// Owned by the app, like CallRequest. Only a tap in LiveView may create a handoff.
/// There is no inbound URL that can initiate a call.
@MainActor @Observable final class CellularShortcut {
    static let shared = CellularShortcut()
    static let preferenceKey = "sori.automaticCellular"
    nonisolated static let name = "소리다이브 외출 통화"
    static let nameFormatKey = "sori.cellularShortcutNameFormat"
    // Local evidence of a successful handoff, not a copy of the Shortcuts library.
    static let confirmedFormatKey = "sori.cellularShortcut.confirmedFormat.v1"
    // Swift considers composed and decomposed Hangul equal, but Shortcuts
    // receives the actual UTF-8 bytes. The signed file imports as NFD here.
    // Persist the format, not the title, so even an NFC ↔ NFD switch is visible.
    enum NameFormat: String, CaseIterable {
        case decomposed, composed, english
        static let standard = Self.decomposed
        var title: String {
            switch self {
            case .decomposed: return CellularShortcut.name.decomposedStringWithCanonicalMapping
            case .composed: return CellularShortcut.name.precomposedStringWithCanonicalMapping
            case .english: return "SoriDiveCellular"
            }
        }
    }
    enum Destination: String {
        case run = "run-shortcut"
        case editor = "open-shortcut"
    }

    static func url(for format: NameFormat, destination: Destination = .run) -> URL? {
        var parts = URLComponents()
        parts.scheme = "shortcuts"
        parts.host = destination.rawValue
        parts.queryItems = [URLQueryItem(name: "name", value: format.title)]
        return parts.url
    }

    enum State: Equatable {
        case idle, checking(UUID), waiting(UUID), returning(UUID), help
    }
    enum Route: Equatable { case direct, shortcut, ignore }
    enum Intent: Equatable { case normal, start(UUID), ignore }
    private(set) var state = State.idle
    private var ignoreUntil: ContinuousClock.Instant?
    private let defaults: UserDefaults
    private var requestedFormat = NameFormat.standard
    private var checkedID: UUID?
    var busy: Bool { state != .idle && state != .help }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    /// Use separate path monitors. A VPN can hide both underlying interfaces.
    static func cellularOnly() async -> Bool {
        #if targetEnvironment(simulator)
        return ProcessInfo.processInfo.arguments.contains("--test-cellular")
        #else
        async let wifi = available(.wifi)
        async let cell = available(.cellular)
        let status = await (wifi, cell)
        return status.0 == false && status.1 == true
        #endif
    }

    private static func available(_ type: NWInterface.InterfaceType) async -> Bool? {
        let monitor = NWPathMonitor(requiredInterfaceType: type)
        defer { monitor.cancel() }
        for await path in monitor { return path.status == .satisfied }
        return nil
    }

    func begin() -> UUID? {
        guard state == .idle else { return nil }
        let id = UUID()
        state = .checking(id)
        return id
    }

    func route(_ id: UUID, enabled: Bool, cellular: Bool, ready: Bool,
               format: NameFormat = .standard) -> Route {
        guard state == .checking(id) else { return .ignore }
        guard ready, enabled && cellular else {
            state = .idle
            return ready ? .direct : .ignore
        }
        requestedFormat = format
        checkedID = nil
        state = .waiting(id)
        return .shortcut
    }

    // The existing signed workflow checks Wi-Fi before StartSkydive. A direct
    // Siri or Control Center start alone must not mark the workflow as connected.
    func observedWiFiStep() {
        if case .waiting(let id) = state { checkedID = id }
    }

    /// A return from our own shortcut can never toggle an ongoing call off.
    func takeIntent() -> Intent {
        switch state {
        case .waiting(let id):
            state = .returning(id)
            return .start(id)
        case .returning, .help, .checking:
            return .ignore
        case .idle:
            if let ignoreUntil, ContinuousClock.now < ignoreUntil { return .ignore }
            return .normal
        }
    }

    func accept(_ id: UUID) -> Bool {
        guard state == .returning(id) else { return false }
        if checkedID == id {
            defaults.set(requestedFormat.rawValue, forKey: Self.confirmedFormatKey)
        }
        state = .idle
        ignoreUntil = .now + .seconds(2)
        return true
    }

    /// Opening Shortcuts doesn't prove that the named shortcut was installed.
    func failed(_ id: UUID) {
        guard state == .waiting(id) || state == .returning(id) || state == .checking(id) else { return }
        // Only a missed return for this exact name calls the saved status into
        // question. A lock, a rejected screen-share or a failed call does not.
        if state == .waiting(id), defaults.string(forKey: Self.confirmedFormatKey) == requestedFormat.rawValue {
            defaults.removeObject(forKey: Self.confirmedFormatKey)
        }
        state = .help
        ignoreUntil = .now + .seconds(25)
    }

    func reset() {
        if busy { ignoreUntil = .now + .seconds(25) }
        state = .idle
    }
}

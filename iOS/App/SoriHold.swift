// Wild Builder. Pause is a temporary media and input fence, not a new permission.
import Foundation

enum SoriHoldStatus: String, Sendable {
    case running, manual, locked, recovering, needsSharing
}

struct SoriHold: Equatable, Sendable {
    static let preference = "sori.callPauseMinutes.v1"
    static func minutes(_ value: Int) -> Int { [1, 3, 5, 10].contains(value) ? value : 5 }
    // ContinuousClock includes time spent asleep and is immune to wall-clock edits.
    private static let origin = ContinuousClock.now
    static var time: Double {
        let d = origin.duration(to: .now).components
        return Double(d.seconds) + Double(d.attoseconds) / 1e18
    }

    private(set) var userMuted = false
    private(set) var manual = false
    private(set) var locked = false
    private(set) var needsSharing = false
    private(set) var deadline: Double?
    private(set) var epoch: UInt64 = 0

    var status: SoriHoldStatus {
        if locked { return .locked }
        if needsSharing { return .needsSharing }
        if manual { return .manual }
        return deadline == nil ? .running : .recovering
    }
    var blocked: Bool { deadline != nil }
    var quiet: Bool { userMuted || blocked }
    func expired(at now: Double) -> Bool { deadline.map { now >= $0 } ?? false }
    private var unmutedAt: Double?
    mutating func mute(_ value: Bool, at now: Double = SoriHold.time) {
        guard !blocked, userMuted != value else { return }
        userMuted = value
        if !value { unmutedAt = now }
    }
    // A transport created while muted has no audio frames yet. Allow the
    // normal first-packet grace period even after a long muted interval.
    func audioOverdue(at now: Double) -> Bool {
        !quiet && (unmutedAt.map { now - $0 > 8 } ?? true)
    }
    // Repeated lock notifications must not renew the owner's time limit.
    mutating func pause(lock: Bool, manual: Bool, at now: Double, minutes: Int) {
        if deadline == nil { deadline = now + 60 * Double(Self.minutes(minutes)) }
        self.manual = self.manual || manual
        locked = locked || lock
        epoch &+= 1
    }
    mutating func releaseLock() {
        guard locked else { return }
        locked = false
        epoch &+= 1
    }
    mutating func requestResume() {
        guard status == .manual else { return }
        manual = false
        epoch &+= 1
    }
    mutating func requireSharing() {
        guard blocked, !needsSharing else { return }
        needsSharing = true
        epoch &+= 1
    }
    struct Evidence {
        let authenticated, sharing, inBackground, routeConnected: Bool
        let frameAfterResume, audioAfterResume, screenVisible: Bool
        let firstPID, lastPID, ownPID: Int32
        var valid: Bool {
            authenticated && sharing && inBackground && routeConnected &&
            frameAfterResume && audioAfterResume && screenVisible &&
            firstPID > 0 && firstPID == lastPID && lastPID != ownPID
        }
    }
    func mayResume(_ generation: UInt64, at now: Double) -> Bool {
        epoch == generation && status == .recovering && !expired(at: now)
    }
    mutating func complete(_ generation: UInt64, at now: Double, evidence: Evidence) -> Bool {
        guard mayResume(generation, at: now), evidence.valid else { return false }
        deadline = nil
        epoch &+= 1
        return true
    }
}

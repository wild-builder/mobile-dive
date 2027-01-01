import Foundation
import Combine

enum PairStore { static var present = true }
enum ScreenFrame { static func hasContrast(_ frame: Bool) -> Bool { frame } }
struct FlightScene {
    var valid = true
    var pid: Int32? = ProcessInfo.processInfo.processIdentifier + 1
}

@MainActor final class Driver {
    var fenced = false, stopped = false
    var lookups = 0
    var probe: (() -> Void)?
    func fenceInputs(_ value: Bool) { fenced = value }
    func stop() { stopped = true }
    func current(budget: Int) async -> FlightScene? {
        lookups += 1
        probe?()
        return stopped ? nil : FlightScene()
    }
}
@MainActor final class PhoneCapture {
    var onEnd: (() -> Void)?
    var sharingLive = true, held = false, stopped = false
    var lastFrameAt = 0.0, lastAudioAt = 0.0, latestFrame: Bool?
    func holdMedia(_ hold: Bool, prepareFresh: Bool = false) {
        held = hold
        latestFrame = nil
    }
    func finishHold() { held = false }
    func stop() async { stopped = true }
}
@MainActor protocol Call: AnyObject { func close() }
@MainActor final class PhoneSession: Call {
    var canContinueAfterHold = true, mayRejoin = true
    var muted = false, held = false, closed = false
    var fences = 0, arms = 0, views = 0, dials = 0
    let voice = UUID()
    var priorVoice: UUID?
    var onConnected: (() async throws -> Void)?
    func setHeld(_ value: Bool) { held = value }
    func setUserMuted(_ value: Bool) { muted = value }
    func fence() { fences += 1 }
    func close() { closed = true; canContinueAfterHold = false }
    func resumeAfterHold(from previous: PhoneSession) { priorVoice = previous.voice }
    func changeView(_ revision: UInt64, after: Double) { views += 1 }
    func arm() { precondition(!closed && !held && views > arms); arms += 1 }
    func connect(account: Int, capture: PhoneCapture, earlier: String?) async throws {
        precondition(held && capture.held && earlier == nil && priorVoice != nil)
        dials += 1
        try await onConnected?()
    }
}

@MainActor final class Fixtures {
    enum AppState { case active, background }
    var applicationState = AppState.background
    var isProtectedDataAvailable = true, connected = true
    var muted = false, blocked = false
    var control = "", withdrawals = 0, stops = 0, restorations = 0
    var routed: UUID?
    func setPrivacy(muted: Bool, held: Bool) { self.muted = muted; blocked = held }
    func setControls(muted: Bool, hold: String, canPause: Bool) { control = hold }
    func use(_ id: UUID) { routed = id }
    func stop() { stops += 1 }
    func withdraw() { withdrawals += 1 }
    func recovered() {}
    func restored() { restorations += 1 }
}

@main @MainActor final class Flow {
    enum Phase { case live, idle }
    enum Brain { case skydive }
    enum Follow { case start }
    enum Fault { case session(String) }
    let app = Fixtures(), desk = Fixtures(), microphone = Fixtures(), activity = Fixtures()
    let voice = Fixtures(), notices = Fixtures(), recovery = Fixtures()
    let ticket = UUID(), account = 0
    var tunnel: Fixtures? = Fixtures(), session: (any Call)? = PhoneSession()
    var capture: PhoneCapture? = PhoneCapture(), driver: Driver? = Driver()
    var rtc: PhoneSession { session as! PhoneSession }
    var phase = Phase.live, brain = Brain.skydive, follow: Follow?
    var call: Task<Void, Never>?, monitor: Task<Void, Never>?
    var sharingReady = true, signedIn = true, pending = false
    var now = 1.0, level = 1.0, arriving = 1.0, tapped = 1.0, tapBegan = 1.0
    var lineUp = 0.0, lastContext = 0.0, changed = 0.0, askedAt = 0.0, renewedAt = 0.0
    var ask: Int? = 1, lastApp: Int? = 1, outside: Int32 = 1, pid: Int32 = 1
    var revision: UInt64 = 1, tries = 2, rejoins = 2, supervision = 0
    var restarts = 0, finishes = 0
    func replaceDriver(_ id: UUID, old: Driver) async -> FlightScene? {
        precondition(id == ticket && old === driver)
        driver = Driver()
        return FlightScene()
    }
    func finish(_ fault: Fault?, code: String, restartFromHold: Bool = false) {
        finishes += 1
        if restartFromHold { precondition(code == "share-again"); restarts += 1 }
        phase = .idle
    }
    func stop() { phase = .idle }
    func wire(_ next: PhoneSession, _ id: UUID) {
        precondition(id == ticket && next.held && microphone.blocked)
    }
    func supervise(_ id: UUID) { precondition(id == ticket); supervision += 1 }
    func readable(_ error: Error) -> Error { error }
    func dropped(_ id: UUID, _ next: PhoneSession, _ error: Error, code: String) {
        preconditionFailure("unexpected transport failure")
    }
    func freshMedia() {
        now += 1
        capture?.lastFrameAt = now
        capture?.lastAudioAt = now
        capture?.latestFrame = true
    }
    func waitFor(_ condition: () -> Bool) async throws {
        let deadline = ContinuousClock.now + .seconds(5)
        while !condition() {
            precondition(ContinuousClock.now < deadline, "timed out while \(callHold)")
            try await Task.sleep(for: .milliseconds(15))
        }
    }
    func lock() { app.isProtectedDataAvailable = false; locked() }
    func unlock() { app.isProtectedDataAvailable = true; unlocked() }

    static func main() async throws {
        let manual = Flow()
        manual.setMicrophoneMuted(true)
        precondition(manual.rtc.muted && manual.microphone.muted && !manual.rtc.held && manual.level == 0)
        manual.pauseCall()
        precondition(manual.callHold == .manual && manual.microphone.blocked && manual.rtc.held)
        precondition(manual.driver!.fenced && manual.ask == nil && manual.capture!.held && manual.voice.stops == 1)
        manual.lock()
        manual.unlocked()
        precondition(manual.callHold == .locked && manual.activity.control == "locked")
        manual.unlock()
        manual.setMicrophoneMuted(false)
        precondition(manual.callHold == .manual && manual.microphoneMuted && manual.holdTask == nil)
        manual.resumeCall()
        precondition(manual.callHold == .recovering && manual.rtc.arms == 0)
        manual.freshMedia()
        try await manual.waitFor { manual.callHold == .running }
        precondition(!manual.microphone.blocked && !manual.driver!.fenced && !manual.capture!.held)
        precondition(manual.microphone.muted && manual.rtc.muted && manual.rtc.arms == 1)
        manual.setMicrophoneMuted(false)
        precondition(!manual.rtc.muted && !manual.microphone.muted)
        print("PASS manual hold survives lock and unlock; mute preserved independently")

        let auto = Flow()
        let same = auto.rtc
        auto.lock()
        auto.unlock()
        // A relock in the final foreground lookup must invalidate its result.
        auto.driver!.probe = {
            if auto.driver!.lookups == 2 { auto.driver!.probe = nil; auto.lock() }
        }
        auto.freshMedia()
        try await auto.waitFor { auto.callHold == .locked }
        precondition(auto.driver!.fenced && same.arms == 0 && auto.supervision == 0)
        auto.unlock()
        auto.freshMedia()
        try await auto.waitFor { auto.callHold == .running }
        precondition(auto.rtc === same && !same.held && same.arms == 1 && auto.supervision == 1)
        print("PASS automatic resume rechecks lock generation and retains an idle channel")

        let reconnect = Flow()
        reconnect.pending = true
        reconnect.setMicrophoneMuted(true)
        let old = reconnect.rtc, oldDriver = reconnect.driver!
        reconnect.lock()
        old.canContinueAfterHold = false
        reconnect.unlock()
        reconnect.freshMedia()
        try await reconnect.waitFor { reconnect.callHold == .running }
        let next = reconnect.rtc
        precondition(next !== old && old.closed && old.arms == 0 && next.priorVoice == old.voice)
        precondition(oldDriver.stopped && reconnect.driver !== oldDriver && !reconnect.driver!.fenced)
        precondition(next.dials == 1 && next.arms == 1 && next.muted && reconnect.microphone.routed == next.voice)
        print("PASS interrupted input replaces driver and reconnects once while still muted")

        let revoked = Flow()
        revoked.lock()
        revoked.capture = nil
        revoked.unlock()
        precondition(revoked.callHold == .needsSharing && revoked.rtc.closed && revoked.driver!.stopped)
        revoked.resumeCall()
        precondition(revoked.restarts == 0 && revoked.microphone.blocked && revoked.rtc.arms == 0)
        revoked.app.applicationState = .active
        revoked.resumeCall()
        precondition(revoked.restarts == 1 && revoked.follow == .start && revoked.tries == 0)
        print("PASS lost sharing requires explicit foreground approval flow")
    }
    // hold_flow.sh inserts FlightLive's owner controls and recovery methods here.
}

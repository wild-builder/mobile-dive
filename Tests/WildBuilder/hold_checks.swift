// Exercise the production hold policy and microphone route with synthetic samples only.
import Foundation

private final class TestVoice: VoiceInput {
    var deliveredFrames: UInt { UInt(packets.count) }
    var droppedFrames: UInt { 0 }
    private(set) var packets: [Data] = []
    func pushPCM(_ pcm: Data) { packets.append(pcm) }
}

// A deliberately slow hand-off makes a mute/hold race reproducible.
private final class DelayedVoice: VoiceInput, @unchecked Sendable {
    let entered = DispatchSemaphore(value: 0)
    let release = DispatchSemaphore(value: 0)
    let deliveredFrames: UInt = 0
    let droppedFrames: UInt = 0
    func pushPCM(_ pcm: Data) {
        entered.signal()
        precondition(release.wait(timeout: .now() + 10) == .success)
    }
}

@main private enum HoldChecks {
    static let fresh = SoriHold.Evidence(authenticated: true, sharing: true, inBackground: true,
        routeConnected: true, frameAfterResume: true, audioAfterResume: true,
        screenVisible: true, firstPID: 21, lastPID: 21, ownPID: 22)

    static func main() {
        var mic = SoriHold()
        precondition(mic.audioOverdue(at: 9))
        mic.mute(true, at: 10)
        precondition(!mic.audioOverdue(at: 30))
        mic.mute(false, at: 30)
        mic.mute(false, at: 37)
        precondition(!mic.audioOverdue(at: 38) && mic.audioOverdue(at: 38.1))
        deadlines()
        transitions()
        evidenceMatrix()
        microphone()
        handoff()
        combined()
        print("PASS pause deadlines, lock/manual recovery, stale generations, media and foreground checks, microphone privacy")
    }

    static func deadlines() {
        let first = SoriHold.time
        precondition(SoriHold.time >= first)
        for value in [Int.min, -1, 0, 1, 2, 3, 4, 5, 6, 10, 11, Int.max] {
            let minutes = [1, 3, 5, 10].contains(value) ? value : 5
            precondition(SoriHold.minutes(value) == minutes)
            var hold = SoriHold()
            let end = 30.0 + Double(minutes * 60)
            hold.pause(lock: true, manual: false, at: 30, minutes: value)
            precondition(hold.deadline == end)
            hold.pause(lock: true, manual: false, at: end - 1, minutes: 10)
            precondition(hold.deadline == end && !hold.expired(at: end.nextDown))
            hold.releaseLock()
            let epoch = hold.epoch
            precondition(hold.expired(at: end) && !hold.mayResume(epoch, at: end))
            var timely = hold
            precondition(timely.complete(epoch, at: end.nextDown, evidence: fresh))
            precondition(!hold.complete(epoch, at: end, evidence: fresh))
            precondition(!hold.complete(epoch, at: end + 1, evidence: fresh))
            precondition(hold.blocked && hold.quiet)
        }
    }

    static func transitions() {
        var hold = SoriHold()
        let idle = hold
        hold.requestResume()
        hold.releaseLock()
        hold.requireSharing()
        precondition(hold == idle && hold.status == .running && !hold.quiet)
        precondition(!hold.complete(hold.epoch, at: 0, evidence: fresh))

        hold.pause(lock: false, manual: true, at: 10, minutes: 3)
        let manual = hold
        precondition(hold.status == .manual && hold.quiet)
        hold.mute(true)
        hold.releaseLock()
        precondition(hold == manual)
        hold.pause(lock: true, manual: false, at: 15, minutes: 10)
        precondition(hold.status == .locked && hold.manual && hold.deadline == manual.deadline)
        hold.requestResume()
        precondition(hold.manual && !hold.complete(hold.epoch, at: 16, evidence: fresh))
        hold.releaseLock()
        precondition(hold.status == .manual && !hold.mayResume(hold.epoch, at: 17))
        hold.requestResume()
        let firstAttempt = hold.epoch
        precondition(hold.mayResume(firstAttempt, at: 18))
        hold.pause(lock: true, manual: false, at: 19, minutes: 1)
        hold.releaseLock()
        precondition(hold.status == .recovering && hold.deadline == manual.deadline)
        precondition(!hold.complete(firstAttempt, at: 20, evidence: fresh))
        let current = hold.epoch
        var lostShare = hold
        lostShare.requireSharing()
        precondition(lostShare.status == .needsSharing && lostShare.quiet)
        lostShare.pause(lock: true, manual: false, at: 21, minutes: 5)
        precondition(lostShare.status == .locked)
        lostShare.releaseLock()
        lostShare.requestResume()
        precondition(lostShare.status == .needsSharing)
        precondition(!lostShare.complete(lostShare.epoch, at: 22, evidence: fresh))
        precondition(hold.complete(current, at: 22, evidence: fresh))
        precondition(hold.status == .running && !hold.blocked && hold.deadline == nil)
        precondition(!hold.complete(current, at: 23, evidence: fresh))
    }

    static func evidenceMatrix() {
        // A missing authentication, sharing, foreground, route, frame, audio or
        // visibility check must independently prevent a recovery.
        let pairs: [(Int32, Int32)] = [(-1,-1), (0,0), (21,22), (21,23), (22,22), (21,21)]
        for mask in 0..<128 {
            func bit(_ n: Int) -> Bool { mask & (1 << n) != 0 }
            for (first, last) in pairs {
                let evidence = SoriHold.Evidence(authenticated: bit(0), sharing: bit(1),
                    inBackground: bit(2), routeConnected: bit(3), frameAfterResume: bit(4),
                    audioAfterResume: bit(5), screenVisible: bit(6), firstPID: first, lastPID: last, ownPID: 22)
                let expected = mask == 127 && first == 21 && last == 21
                precondition(evidence.valid == expected)
                var hold = SoriHold()
                hold.pause(lock: true, manual: false, at: 0, minutes: 1)
                hold.releaseLock()
                let before = hold
                precondition(hold.complete(before.epoch, at: 5, evidence: evidence) == expected)
                if !expected { precondition(hold == before && hold.blocked) }
            }
        }
    }

    static func microphone() {
        let route = MicRoute()
        let sink = TestVoice()
        route.use(sink)
        for size in [2, 960, 1920] {
            let data = Data(repeating: 7, count: size)
            let silence = Data(count: size)
            let initial = sink.packets.count
            route.setPrivacy(muted: false, held: false)
            route.push(data)
            route.speaking(muted: true)
            route.push(data)
            route.setPrivacy(muted: true, held: false)
            _ = route.listening()
            route.push(data)
            route.speaking(muted: false)
            route.push(data)
            _ = route.listening()
            route.setPrivacy(muted: false, held: true)
            route.push(data)
            route.setPrivacy(muted: true, held: true)
            route.push(data)
            route.setPrivacy(muted: false, held: false)
            route.push(data)
            precondition(Array(sink.packets.dropFirst(initial)) == [data, silence, silence, silence, data])
        }
    }

    static func handoff() {
        let route = MicRoute()
        let sink = DelayedVoice()
        let started = DispatchSemaphore(value: 0)
        let finished = DispatchSemaphore(value: 0)
        route.use(sink)
        DispatchQueue.global().async { route.push(Data(repeating: 3, count: 960)) }
        precondition(sink.entered.wait(timeout: .now() + 5) == .success)
        DispatchQueue.global().async {
            started.signal()
            route.setPrivacy(muted: true, held: true)
            finished.signal()
        }
        precondition(started.wait(timeout: .now() + 5) == .success)
        // The privacy barrier must include an already in-flight delivery.
        precondition(finished.wait(timeout: .now() + 0.075) == .timedOut)
        sink.release.signal()
        precondition(finished.wait(timeout: .now() + 5) == .success)
        let next = TestVoice()
        route.use(next)
        route.push(Data(repeating: 3, count: 960))
        precondition(next.packets.isEmpty)
    }

    static func combined() {
        for muted in [false, true] {
            let route = MicRoute()
            var hold = SoriHold()
            let original = TestVoice(), replacement = TestVoice()
            let data = Data(repeating: 9, count: 960)
            let expected = muted ? Data(count: data.count) : data
            func push() {
                route.setPrivacy(muted: hold.userMuted, held: hold.blocked)
                route.push(data)
            }
            route.use(original)
            hold.mute(muted)
            push()
            hold.pause(lock: true, manual: false, at: 0, minutes: 1)
            hold.mute(!muted)
            push()
            route.use(replacement)
            hold.releaseLock()
            push()
            precondition(hold.status == .recovering && hold.userMuted == muted)
            precondition(original.packets == [expected] && replacement.packets.isEmpty)
            precondition(hold.complete(hold.epoch, at: 2, evidence: fresh))
            push()
            precondition(hold.quiet == muted && replacement.packets == [expected])
            hold.mute(false)
            push()
            precondition(original.packets == [expected] && replacement.packets == [expected, data])
        }
    }
}

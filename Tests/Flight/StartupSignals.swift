import Foundation

// Session.sh adds LiveEvents and the media wait and invalidation methods.
private protocol RTCDataChannelDelegate {}
private final class RTCDataChannel {
    enum State { case connecting, open, closed }
    private let lock = NSLock()
    private var state = State.connecting
    let inspected = AsyncStream<Void>.makeStream()
    var readyState: State {
        get { lock.withLock { inspected.continuation.finish(); return state } }
        set { lock.withLock { state = newValue } }
    }
}

func checkStartupSignals() async throws {
    await DisplayCheck.check()
    // Bound failures even if a readiness event was lost.
    let deadline = Task.detached {
        do { try await Task.sleep(for: .seconds(5)) } catch { return }
        fatalError("Session startup waiter did not resume")
    }
    defer { deadline.cancel() }

    let early = TestTracks()
    early.frame()
    early.audio()
    let ready = try await early.waitForTracks()
    precondition(ready)
    for audioFirst in [true, false] {
        let tracks = TestTracks()
        if audioFirst { tracks.audio() } else { tracks.frame() }
        let waiter = Task { try await tracks.waitForTracks() }
        while !tracks.waiting { await Task.yield() }
        if audioFirst { tracks.frame() } else { tracks.audio() }
        let received = try await waiter.value
        precondition(received && !tracks.waiting)
    }
    for cancelled in [true, false] {
        let tracks = TestTracks()
        tracks.frame()
        let waiter = Task { try await tracks.waitForTracks() }
        while !tracks.waiting { await Task.yield() }
        if cancelled { waiter.cancel() } else { tracks.invalidate() }
        do {
            let received = try await waiter.value
            precondition(!cancelled && !received)
        } catch is CancellationError { precondition(cancelled) }
        precondition(!tracks.waiting)
    }

    let opened = RTCDataChannel()
    opened.readyState = .open
    try await LiveEvents().waitForOpen(opened)
    for state: RTCDataChannel.State in [.open, .closed, .connecting] {
        let events = LiveEvents(), channel = RTCDataChannel()
        let waiter = Task { try await events.waitForOpen(channel) }
        for await _ in channel.inspected.stream { break }
        if state == .connecting { waiter.cancel() }
        else {
            channel.readyState = state
            events.dataChannelDidChangeState(channel)
        }
        do { try await waiter.value; precondition(state == .open) }
        catch is GlideError { precondition(state == .closed) }
        catch is CancellationError { precondition(state == .connecting) }
    }
    print("PASS early and late media, invalidation, channel opening, closure and cancellation")
}

// Session.sh supplies the real request and cancellation paths. No access
// to a device, picker, captured content, or actual screen sharing.
private enum UIApplication {
    static let shared = UIApplicationState()
    struct UIApplicationState { let isProtectedDataAvailable = true }
}
private typealias PhoneMedia = TestTracks
@MainActor private final class DisplayCheck {
    enum Stage { case live, ended }
    final class Stream {
        enum Kind { case screen }
        var isCapturing = true, added = 0, removed = 0
        func addStreamOutput(_ probe: TestTracks.Probe, type: Kind, sampleHandlerQueue: Int) throws { added += 1 }
        func removeStreamOutput(_ probe: TestTracks.Probe, type: Kind) throws { removed += 1 }
    }
    let media: TestTracks? = TestTracks()
    let capture: Stream? = Stream()
    var probeTask: Task<Void, Never>?
    var stage = Stage.live

    static func check() async {
        let test = DisplayCheck(), media = test.media!, stream = test.capture!
        media.frame(at: 1)
        test.requestDisplayCheck(after: 2, allowStill: true)
        media.idle(3, now: 4)
        await test.probeTask?.value
        precondition(stream.added == 0 && media.stillAt == 3)
        test.requestDisplayCheck(after: 5, allowStill: false)
        media.idle(6, now: 7)
        await test.probeTask?.value
        precondition(stream.added == 1 && stream.removed == 1 && media.stillAt == 0)
        test.requestDisplayCheck(after: 8, allowStill: true)
        media.blank()
        media.idle(9, now: 10)
        await test.probeTask?.value
        precondition(stream.added == 1 && media.stillAt == 0)
        media.frame(at: 11)
        test.requestDisplayCheck(after: 12, allowStill: true)
        test.probeTask?.cancel()
        await test.probeTask?.value
        precondition(stream.added == 1 && stream.removed == 1)
        print("PASS display probe registration, idle, strict pixels, blank, timeout and cancellation")
    }
}

private final class TestTracks {
    struct Probe { init(_ media: TestTracks, after cutoff: Double) {} }
    let videoQueue = 0
    func blank() { discardDisplay() }
    private let lock = NSLock()
    private var firstTracks: AsyncStream<Void>.Continuation?
    private var current: Int?, sink: Int? = 1
    private var changed: (@Sendable () -> Void)?
    var pending: Int?, newest: Int?, checkingAfter: Double?, stillAt=0.0, now=0.0, allowStill=false
    func idle(_ event:Double,now:Double) { self.now=now;confirmStill(at:event) }
    var audioAt = 0.0, videoAt = 0.0, peak = 0.0
    var waiting: Bool { lock.withLock { firstTracks != nil } }
    func frame(at time:Double=1) { lock.withLock { current = 1; videoAt = time; if audioAt > 0 { firstTracks?.yield(()) } } }
    func audio() { lock.withLock { audioAt = 1; if current != nil { firstTracks?.yield(()) } } }
}

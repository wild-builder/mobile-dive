import AppIntents
import Foundation

@MainActor enum ControlHost {
    static var presses=[CallDestination]()
    static func press(_ target:CallDestination) async throws { presses.append(target) }
    static var ready=false
    static func toggle() async throws -> Bool { ready }
}

/// Dispatch the same actions as WidgetKit without opening a call or
/// querying any real account, device, or shared Keychain state.
@main struct CallControlChecks {
    @MainActor static func main() async throws {
        let requests = CallRequest.shared
        let suite = "control-test-" + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        precondition(ControlVPN.maySwitch(in: defaults))
        precondition(defaults.object(forKey: ControlVPN.key) == nil)
        defaults.set(false,forKey: ControlVPN.key)
        precondition(!ControlVPN.maySwitch(in: UserDefaults(suiteName: suite)!))
        defaults.set(true,forKey: ControlVPN.key)
        precondition(ControlVPN.maySwitch(in: defaults))
        precondition(requests.take() == nil)
        precondition(DiveControlIntent.supportedModes == .background)
        precondition(DiveControlIntent.allowedExecutionTargets == .main)
        precondition(StartSkydive.allowedExecutionTargets == .main)
        _ = try await DiveControlIntent(.start).perform()
        _ = try await DiveControlIntent(.stop).perform()
        _ = try await DiveControlIntent(.stop).perform()
        _ = try await DiveControlIntent(.refresh).perform()
        precondition(ControlHost.presses == [.start,.stop,.stop,.refresh] && requests.take() == nil)
        await checkControlSync()
        try await checkCellularStart()
        checkShortcutConfirmation(in: defaults)
        requests.ask(.start)
        precondition(requests.take() == .start && requests.take() == nil)
        _ = try await StartSkydive().perform()
        precondition(requests.take() == .toggle && requests.take() == nil)
        // Once setup is done, the call starts or ends without opening the app.
        ControlHost.ready=true
        _ = try await StartSkydive().perform()
        precondition(requests.take() == nil)
        // The app button handed off to Shortcuts. Even when the original
        // toggle would end a call, this return can only request a start.
        let relay = CellularShortcut.shared
        let ticket = relay.begin()!
        precondition(relay.route(ticket, enabled: true, cellular: true, ready: true) == .shortcut)
        _ = try await StartSkydive().perform()
        precondition(requests.take() == .cellular(ticket))
        precondition(relay.accept(ticket))
        do {
            _ = try await StartSkydive().perform()
            preconditionFailure("A duplicate must not advance to the data switch")
        } catch is CancellationError {}
        precondition(requests.take() == nil)
        var gate=ControlFrontGate()
        let own=ProcessInfo.processInfo.processIdentifier
        let one:Int32=own == 17 ? 21:17, two:Int32=own == 18 ? 22:18
        for invalid:Int32? in [nil,0,-1,own] {
            precondition(gate.sample(invalid,at:0) == nil && gate.sample(invalid,at:1) == nil)
        }
        precondition(gate.sample(one,at:2) == nil)
        precondition(gate.sample(two,at:2.4) == nil)
        precondition(gate.sample(nil,at:2.7) == nil)
        precondition(gate.sample(two,at:3) == nil)
        precondition(gate.sample(two,at:3.2) == nil)
        precondition(gate.sample(two,at:3.3) == two)
        precondition(gate.sample(two,at:3.4) == two)
        precondition(gate.sample(two,at:3.8) == nil) // Signaling stopped producing timely samples.
        precondition(gate.sample(one,at:4) == nil)
        precondition(gate.sample(one,at:4.1) == nil)
        precondition(gate.sample(one,at:4.2) == nil)
        precondition(gate.sample(one,at:4.3) == one)
        precondition(gate.sample(own,at:4.31) == nil)
        precondition(gate.sample(one,at:4.32) == nil)
        print("PASS background button, explicit stop, original shortcut and stable foreground")
    }

    @MainActor static func checkShortcutConfirmation(in defaults: UserDefaults) {
        let key = CellularShortcut.confirmedFormatKey
        let flow = CellularShortcut(defaults: defaults)
        func stored() -> String? { defaults.string(forKey: key) }
        func waitForReturn(_ format: CellularShortcut.NameFormat = .standard) -> UUID {
            let id = flow.begin()!
            precondition(flow.route(id, enabled: true, cellular: true, ready: true, format: format) == .shortcut)
            return id
        }
        flow.observedWiFiStep()
        let unrelated = waitForReturn()
        precondition(flow.takeIntent() == .start(unrelated) && flow.accept(unrelated))
        precondition(stored() == nil, "Direct start during wait cannot verify a shortcut")
        let aborted = waitForReturn()
        flow.observedWiFiStep()
        flow.reset()
        precondition(!flow.accept(aborted) && stored() == nil)
        let id = waitForReturn()
        flow.observedWiFiStep()
        precondition(flow.takeIntent() == .start(id) && !flow.accept(aborted) && stored() == nil)
        precondition(flow.accept(id) && stored() == CellularShortcut.NameFormat.standard.rawValue)
        let direct = flow.begin()!
        precondition(flow.route(direct, enabled: true, cellular: false, ready: true) == .direct)
        let other = waitForReturn(.composed)
        flow.failed(other)
        flow.reset()
        precondition(stored() == CellularShortcut.NameFormat.decomposed.rawValue)
        let timeout = waitForReturn()
        flow.failed(timeout)
        precondition(stored() == nil)
        flow.reset()
        let english = waitForReturn(.english)
        flow.observedWiFiStep()
        precondition(flow.takeIntent() == .start(english) && flow.accept(english))
        precondition(stored() == CellularShortcut.NameFormat.english.rawValue)
        print("PASS only matching Wi-Fi step and foreground return confirm a name, recovery on missed return")
    }

    @MainActor static func checkCellularStart() async throws {
        let url = CellularShortcut.url(for: .standard)!
        let parts = URLComponents(url: url, resolvingAgainstBaseURL: false)!
        precondition(parts.scheme == "shortcuts" && parts.host == "run-shortcut")
        precondition(parts.queryItems == [.init(name: "name", value: "소리다이브 외출 통화")])
        precondition(url.absoluteString.contains("%20") && !url.absoluteString.contains("+"))
        let nfc = "소리다이브 외출 통화"
        let nfd = nfc.decomposedStringWithCanonicalMapping
        // Swift equality ignores normalization. URL lookup must preserve all bytes.
        precondition(nfc.utf8.count == 29 && nfd.utf8.count == 62)
        precondition(url.absoluteString.hasPrefix("shortcuts://run-shortcut?name=%E1%84%89"))
        let names: [(CellularShortcut.NameFormat, String)] = [
            (.standard, nfd), (.decomposed, nfd), (.composed, nfc), (.english, "SoriDiveCellular")
        ]
        for (format, name) in names {
            for dest in [CellularShortcut.Destination.run, .editor] {
                let address = CellularShortcut.url(for: format, destination: dest)!
                let parsed = URLComponents(url: address, resolvingAgainstBaseURL: false)!
                precondition(parsed.host == (dest == .editor ? "open-shortcut" : "run-shortcut"))
                precondition(parsed.queryItems?.count == 1 && parsed.queryItems?.first?.name == "name")
                precondition(parsed.queryItems!.first!.value!.utf8.elementsEqual(name.utf8))
                precondition(!address.absoluteString.contains("%25"))
            }
        }
        print("PASS exact NFD, NFC and ASCII encoded names, editor-only check, no double escaping")
        for enabled in [true, false] {
            for cellular in [true, false] {
                for ready in [true, false] {
                    let test = CellularShortcut()
                    let id = test.begin()!
                    precondition(test.begin() == nil && test.takeIntent() == .ignore)
                    precondition(test.route(UUID(), enabled: true, cellular: true, ready: true) == .ignore)
                    let result = test.route(id, enabled: enabled, cellular: cellular, ready: ready)
                    precondition(result == (!ready ? .ignore : enabled && cellular ? .shortcut : .direct))
                    if result == .shortcut {
                        precondition(test.takeIntent() == .start(id))
                        precondition(test.takeIntent() == .ignore && !test.accept(UUID()))
                        precondition(test.accept(id) && !test.accept(id))
                        precondition(test.takeIntent() == .ignore)
                    }
                    precondition(test.state == .idle)
                }
            }
        }
        let interrupted = CellularShortcut()
        let old = interrupted.begin()!
        interrupted.reset()
        precondition(interrupted.route(old, enabled: true, cellular: true, ready: true) == .ignore)
        let id = interrupted.begin()!
        precondition(interrupted.route(id, enabled: true, cellular: true, ready: true) == .shortcut)
        interrupted.failed(old)
        precondition(interrupted.state == .waiting(id))
        interrupted.failed(id)
        precondition(interrupted.state == .help && interrupted.takeIntent() == .ignore)
        interrupted.reset()
        precondition(!interrupted.accept(id) && interrupted.takeIntent() == .ignore)
        print("PASS cellular URL, no clipboard or callback, manual fallback and one-shot return")
    }

    @MainActor static func checkControlSync() async {
        var writes = [CallControl](), reloads = 0, writable = true
        var acknowledged = false, retries = 0, answerAfter = 1
        let control = CallControlSync(save: { writes.append($0); return writable },
                                      reload: { reloads += 1 },
                                      requestIdleRead: { retries = 0; acknowledged = answerAfter == 0; return true },
                                      idleWasRead: { acknowledged },
                                      retry: { retries += 1; acknowledged = retries >= answerAfter },
                                      delays: [.zero, .zero, .zero])
        for phase: SoloPhase in [.waking, .testing, .stopping, .idle] {
            control.update(phase, checking: true)
        }
        precondition(writes.isEmpty && control.state.action == .start)
        for phase: SoloPhase in [.waking, .sharing, .connecting] {
            control.update(phase, checking: false)
        }
        precondition(writes == [.starting] && control.state.action == .stop)
        control.update(.live, checking: false)
        control.publish(renewal: true)
        precondition(writes == [.starting, .live, .live] && reloads == 2)
        control.update(.stopping, checking: false)
        precondition(control.state.action == .refresh && writes.last == .stopping)
        control.update(.idle, checking: false)
        precondition(writes.last == .idle && reloads == 4)
        await control.pending?.value
        precondition(retries == 1 && control.state.action == .start)
        for expected in [0, 2, 10] {
            answerAfter = expected
            control.update(.live, checking: false)
            control.update(.stopping, checking: false)
            control.update(.idle, checking: false)
            await control.pending?.value
            precondition(retries == min(expected, 3))
        }

        // Cancel the picker, then immediately start again. An old idle
        // retry must never clear the new state or issue a stale reload.
        control.update(.sharing, checking: false)
        control.update(.stopping, checking: false)
        writable = false
        control.update(.idle, checking: false)
        let old = control.pending
        writable = true
        control.update(.waking, checking: false)
        let count = reloads
        await old?.value
        precondition(writes.last == .starting && reloads == count && retries == 0)

        // Retry a transient Keychain error. On unlock a fresh
        // publication can also repair a persistent failure.
        control.update(.stopping, checking: false)
        answerAfter = 1
        writable = false
        control.update(.idle, checking: false)
        writable = true
        await control.pending?.value
        precondition(writes.suffix(3) == [.stopping, .idle, .idle])
        control.publish()
        precondition(writes.last == .idle && control.pending == nil)

        let now = Date()
        for (phase, lifetime): (CallControl, Double) in [(.starting, 180), (.live, 90), (.stopping, 15)] {
            let sample = CallControl.Snapshot(phase: phase, time: now)
            precondition(sample.value(at: now.addingTimeInterval(-1)) == .idle)
            precondition(sample.value(at: now.addingTimeInterval(lifetime-1)) == phase)
            precondition(sample.value(at: now.addingTimeInterval(lifetime)) == .idle)
        }
        print("PASS control shutdown, idle confirmation, rapid restart, Keychain retry and expiry")
    }
}

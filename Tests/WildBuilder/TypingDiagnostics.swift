// Offline and deterministic. Only synthetic clocks, counters and a temporary cache.
import Foundation

@main @MainActor enum TypingDiagnosticsTests {
    static func main() throws {
        let suite = "test.sori.typing." + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(suite, isDirectory:true)
        try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
        defer {
            defaults.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at:root)
        }
        let file = root.appendingPathComponent("sori-typing-v1.json")
        func open() -> SoriTypingArchive { .init(directory:root, defaults:defaults) }
        let store = open()
        precondition(store.latest == nil && store.enabled)
        let call = store.start()!
        let probe = call.request()
        probe.line.route = .keyboard
        probe.line.characters = 6
        var pace = KoreanPace(), t = 10.0
        @discardableResult
        func tap(_ key: KoreanPace.Key = .plain, prepare: Double = 0, check: Double = 0,
                 ack: Double = 0.020) -> Int {
            let ready = t + prepare, sent = ready + check, end = sent + ack
            let wait = pace.delayMS(key,ready:ready,dispatched:sent,acknowledged:end)
            probe.accepted(dispatched:sent,acknowledged:end,delay:wait,reset:pace.reset)
            t = end + Double(wait)/1000
            return wait
        }
        precondition((0..<6).map { _ in tap() } == [45,45,25,25,0,0])
        precondition(probe.line.elapsedMS == 260)
        precondition(tap(prepare:0.070) == 85)
        precondition(tap(check:0.10,ack:0.10) == 85)
        precondition(tap() == 45 && tap(ack:0.07) == 85)
        precondition(tap() == 45 && tap(.boundary,prepare:0.07,check:0.1,ack:0.07) == 85)
        probe.line.issue = nil
        let l = probe.line
        precondition(l.taps == 12 && l.noWait == 2 && l.shortWait == 2 && l.warmup == 4)
        precondition(l.slowdowns == 2 && l.verification == 1 && l.receipt == 1 && l.nextKey == 1 && l.boundary == 1)
        precondition(l.longestFastRun == 2 && l.recoveries == 0)
        precondition(l.longestReceiptMS == 100 && l.totalReceiptMS == 420)
        precondition(l.elapsedMS == Int(((t - 10 - 0.085)*1000).rounded()))
        precondition(!FileManager.default.fileExists(atPath:file.path))
        let short = call.request()
        short.line.route = .keyboard
        short.line.characters = 1
        short.accepted(dispatched:500,acknowledged:500.04,delay:85,reset:.boundary)
        short.line.issue = nil
        let paste = call.request()
        paste.line.route = .paste
        paste.line.characters = 200
        paste.line.issue = nil
        let blocked = call.request()
        blocked.line.issue = .duplicate
        let unfinished = call.request()
        unfinished.line.route = .keyboard
        unfinished.line.characters = 200
        unfinished.accepted(dispatched:1,acknowledged:1.1,delay:85,reset:.receipt)
        store.finish(call)
        let saved = try Data(contentsOf:file)
        let read = open().latest!
        precondition(!store.storageError && read == store.latest && read.requests == 5)
        precondition(read.lines.last?.issue == .interrupted && read.completed.count == 2)
        precondition(read.characters == 7 && read.elapsedMS == l.elapsedMS+40)
        precondition(read.charactersPerSecond == 7000.0 / Double(l.elapsedMS+40))
        precondition(read.summary.contains("slowdowns=2 boundary=1 verify=1 ack=1 nextKey=1"))
        precondition(read.summary.contains("wait0=2 wait25=2 wait45=4 wait85=4 fastPct=16.67"))
        precondition(read.summary.contains("route=paste result=sent chars=200\n"))
        precondition(read.summary.components(separatedBy:" cps=").count == 3)
        precondition(!read.summary.contains("ended") && !read.summary.contains("Date"))
        let encoded = try JSONSerialization.jsonObject(with:saved) as! [String:Any]
        precondition(Set(encoded.keys) == ["requests","build","ended","lines"])
        for row in encoded["lines"] as! [[String:Any]] {
            let fields: Set<String> = ["issue","route","characters","elapsedMS","noWait","shortWait",
                "warmup","boundary","verification","receipt","nextKey","slowdowns","recoveries","longestFastRun",
                "totalReceiptMS","longestReceiptMS"]
            precondition(Set(row.keys).isSubset(of:fields))
            for (key,value) in row where key != "route" && key != "issue" { precondition(value is NSNumber) }
        }
        if CommandLine.arguments.contains("--report") { print(read.summary); return }
        // Delayed, then healthy with a sustained zero-extra-wait streak.
        for _ in 1...8 { tap() }
        precondition(probe.line.recoveries == 1 && probe.line.longestFastRun == 4)
        tap(.boundary)
        for _ in 1...5 { tap() }
        precondition(probe.line.recoveries == 1 && probe.line.longestFastRun == 4)
        tap(check:0.11)
        for _ in 1...5 { tap() }
        precondition(probe.line.recoveries == 2)
        // A retained callback from a canceled request must not mutate the frozen call.
        unfinished.line.issue = nil
        store.finish(call)
        precondition(store.latest == read)
        let previous = store.start()!
        let many = store.start()!
        for i in 1...25 { many.request().line.characters = i }
        store.finish(many)
        store.finish(previous)
        let bounded = open().latest!
        precondition(bounded.requests == 25 && bounded.lines.map(\.characters) == Array(14...25))
        precondition(bounded.summary.contains("#14 ") && !bounded.summary.contains("#13 "))
        let blank = store.start()!
        store.finish(blank)
        precondition(open().latest?.requests == 0 && store.latest?.charactersPerSecond == nil)
        let stale = store.start()!
        store.setEnabled(false)
        precondition(store.start() == nil && !open().enabled && !FileManager.default.fileExists(atPath:file.path))
        store.setEnabled(true)
        store.finish(stale)
        precondition(open().latest == nil)
        var unsafe = l
        unsafe.noWait = .max
        let invalid = SoriTypingReport(build:81, ended:Date(), requests:1, lines:[unsafe])
        try JSONEncoder().encode(invalid).write(to:file)
        precondition(open().storageError)
        try Data("invalid".utf8).write(to:file)
        let corrupted = open()
        precondition(corrupted.latest == nil && corrupted.storageError)
        corrupted.clear()
        precondition(!corrupted.storageError && !FileManager.default.fileExists(atPath:file.path))
        let simulatedFailure = SoriTypingArchive(directory:root.appendingPathComponent("absent"), defaults:defaults)
        let session = simulatedFailure.start()!
        simulatedFailure.finish(session)
        precondition(simulatedFailure.storageError && simulatedFailure.latest?.requests == 0)
        print("PASS typing diagnostics · pacing, weighted rate, paste, cancellation, privacy, replacement, opt-out, reload, storage errors")
    }
}

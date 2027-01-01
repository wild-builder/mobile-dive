// SoriDive · Only counters, elapsed times and fixed outcomes enter this report.
import Foundation
import Observation

struct SoriTypingLine: Codable, Equatable, Sendable {
    enum Route: String, Codable, Sendable { case blocked, keyboard, paste }
    var route: Route = .blocked
    // A canceled or in-flight request never counts as a completed line.
    var issue: SoriInputIssue? = .interrupted
    var characters = 0
    var elapsedMS = 0
    var noWait = 0, shortWait = 0, warmup = 0
    var boundary = 0, verification = 0, receipt = 0, nextKey = 0
    var slowdowns = 0, recoveries = 0, longestFastRun = 0
    var totalReceiptMS = 0, longestReceiptMS = 0

    // Reject malformed cache numbers before doing arithmetic in the UI.
    var plausible: Bool {
        let numbers = [characters, elapsedMS, noWait, shortWait, warmup, boundary,
                       verification, receipt, nextKey, slowdowns, recoveries,
                       longestFastRun, totalReceiptMS, longestReceiptMS]
        guard numbers.allSatisfy({ (0...Int(Int32.max)).contains($0) }) else { return false }
        return recoveries <= slowdowns && slowdowns <= delayed && longestFastRun <= noWait &&
               longestReceiptMS <= totalReceiptMS && (route == .keyboard || taps == 0)
    }

    var delayed: Int { verification + receipt + nextKey }
    var cautious: Int { boundary + delayed }
    var taps: Int { noWait + shortWait + warmup + cautious }
    var fastPercent: Double? { taps > 0 ? 100 * Double(noWait) / Double(taps) : nil }
    var complete: Bool { issue == nil && route == .keyboard && taps > 0 && characters > 0 && elapsedMS > 0 }
    var charactersPerSecond: Double? { complete ? Double(characters) * 1000 / Double(elapsedMS) : nil }
}

/// The first dispatch and last receipt use the same monotonic clock as the driver.
/// The start instant, PID, command, coordinates and per-key sequence are never encoded.
@MainActor final class SoriTypingProbe {
    var line = SoriTypingLine()
    private var firstDispatch: TimeInterval?
    private var accelerated = false
    private var waitingForFastStage = false
    private var fastRun = 0

    func accepted(dispatched: TimeInterval, acknowledged: TimeInterval, delay: Int, reset: KoreanPace.Reset?) {
        if firstDispatch == nil { firstDispatch = dispatched }
        let receipt = Int((max(0, acknowledged - dispatched) * 1000).rounded())
        line.totalReceiptMS += receipt
        line.longestReceiptMS = max(line.longestReceiptMS, receipt)
        line.elapsedMS = Int((max(0, acknowledged - (firstDispatch ?? dispatched)) * 1000).rounded())
        if accelerated, let reset, reset != .boundary {
            line.slowdowns += 1
            waitingForFastStage = true
        }
        // One recovery per period of delay, even after repeated slow taps.
        // Mandatory waits alone never start a recovery period.
        if delay == KoreanPace.fastestMS {
            fastRun += 1
            line.longestFastRun = max(line.longestFastRun, fastRun)
            if waitingForFastStage {
                line.recoveries += 1
                waitingForFastStage = false
            }
        } else { fastRun = 0 }
        accelerated = reset == nil
        switch reset {
        case .boundary: line.boundary += 1
        case .verification: line.verification += 1
        case .receipt: line.receipt += 1
        case .nextKey: line.nextKey += 1
        case nil:
            if delay == KoreanPace.fastestMS { line.noWait += 1 }
            else if delay == 25 { line.shortWait += 1 }
            else { line.warmup += 1 }
        }
    }
}

@MainActor final class SoriTypingSession {
    private var probes = [SoriTypingProbe]()
    private var count = 0

    func request() -> SoriTypingProbe {
        let probe = SoriTypingProbe()
        count += 1
        if probes.count == SoriTypingReport.limit { probes.removeFirst() }
        probes.append(probe)
        return probe
    }

    func snapshot() -> SoriTypingReport {
        SoriTypingReport(build: Int(Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "") ?? 0,
                         ended: Date(), requests: count, lines: probes.map(\.line))
    }
}

struct SoriTypingReport: Codable, Equatable, Sendable {
    static let limit = 12
    let build: Int
    let ended: Date
    let requests: Int
    let lines: [SoriTypingLine]
    var completed: [SoriTypingLine] { lines.filter(\.complete) }
    var characters: Int { completed.reduce(0) { $0 + $1.characters } }
    var elapsedMS: Int { completed.reduce(0) { $0 + $1.elapsedMS } }
    var charactersPerSecond: Double? { elapsedMS > 0 ? 1000 * Double(characters) / Double(elapsedMS) : nil }

    // Stable, human-readable numbers for offline analysis. Deliberately exclude
    // even the end date displayed locally. Never attach the general debug log.
    var summary: String {
        var rows = ["SoriDive KR v1 build=\(build) requests=\(requests) shown=\(lines.count)"]
        for (i, line) in lines.enumerated() {
            let result = line.issue?.rawValue ?? "sent"
            var row = "#\(requests - lines.count + i + 1) route=\(line.route.rawValue) result=\(result) chars=\(line.characters)"
            if line.route == .keyboard {
                row += " taps=\(line.taps) ms=\(line.elapsedMS)"
                if let rate = line.charactersPerSecond { row += " cps=\(Self.decimal(rate))" }
                row += " wait0=\(line.noWait) wait25=\(line.shortWait) wait45=\(line.warmup) wait85=\(line.cautious)"
                if let pct = line.fastPercent { row += " fastPct=\(Self.decimal(pct))" }
                row += " slowdowns=\(line.slowdowns) boundary=\(line.boundary) verify=\(line.verification)"
                row += " ack=\(line.receipt) nextKey=\(line.nextKey)"
                row += " recoveries=\(line.recoveries) maxFastRun=\(line.longestFastRun)"
                if line.taps > 0 {
                    row += " avgAckMS=\(Self.decimal(Double(line.totalReceiptMS) / Double(line.taps))) maxAckMS=\(line.longestReceiptMS)"
                }
            }
            rows.append(row)
        }
        return rows.joined(separator: "\n")
    }

    static func decimal(_ n: Double) -> String {
        String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), n)
    }
}

/// One private cache file. It is written once per ended Skydive call, never
/// while typing. Both reading and sharing use a typed allowlist of fields.
@MainActor @Observable final class SoriTypingArchive {
    static let shared = SoriTypingArchive(directory: .cachesDirectory, defaults: .standard)
    private let file: URL
    private let defaults: UserDefaults
    private let disabled = "sori.typingDiagnostics.disabled.v1"
    @ObservationIgnored private weak var current: SoriTypingSession?
    private(set) var latest: SoriTypingReport?
    private(set) var storageError = false
    private(set) var enabled: Bool

    init(directory: URL, defaults: UserDefaults) {
        file = directory.appendingPathComponent("sori-typing-v1.json")
        self.defaults = defaults
        enabled = !defaults.bool(forKey: disabled)
        guard enabled else { clear(); return }
        guard FileManager.default.fileExists(atPath: file.path) else { return }
        do {
            let data = try Data(contentsOf: file)
            let report = try JSONDecoder().decode(SoriTypingReport.self, from: data)
            guard report.lines.count <= SoriTypingReport.limit,
                  report.requests >= 0, report.lines.count == min(report.requests, SoriTypingReport.limit),
                  report.lines.allSatisfy(\.plausible) else { storageError = true; return }
            latest = report
        } catch { storageError = true }
    }

    func setEnabled(_ enabled: Bool) {
        self.enabled = enabled
        defaults.set(!enabled, forKey: disabled)
        if !enabled { clear() }
    }

    func start() -> SoriTypingSession? {
        guard enabled else { return nil }
        let session = SoriTypingSession()
        current = session
        return session
    }

    func finish(_ session: SoriTypingSession) {
        guard enabled, current === session else { return }
        current = nil
        let report = session.snapshot()
        latest = report
        do {
            let data = try JSONEncoder().encode(report)
            #if os(iOS)
            try data.write(to: file, options: [.atomic, .completeFileProtection])
            #else
            // Only the offline Mac tests build this file outside iOS. A locked
            // Mac cannot create an iPhone-class protected file in its temp dir.
            try data.write(to: file, options: .atomic)
            #endif
            storageError = false
        } catch {
            // Never substitute an older call for a failed write.
            try? FileManager.default.removeItem(at: file)
            storageError = true
        }
    }

    func clear() {
        current = nil
        latest = nil
        storageError = false
        if FileManager.default.fileExists(atPath: file.path) {
            do { try FileManager.default.removeItem(at: file) }
            catch { storageError = true }
        }
    }
}

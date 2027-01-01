import Foundation
import CoreGraphics

/// A mock full-width keyboard. No native services, text injection, or clipboard.
@main @MainActor enum PlannerChecks {
    static let normal = KoreanGrid(korean: true, top: 0.70, pitch: 0.06, globe: nil)

    static func longLine(length: Int, sample: String? = nil, taps: Int? = nil) async throws {
        let line = sample ?? String(repeating: "꽃과 밝은 봄날에 ", count: length / 10)
        precondition(line.count == length)
        let keys = KoreanKeys(line)!
        var grid = normal
        var typed = [Character]()
        var stale = false
        var plain = 0, boundaries = 0
        var pace = KoreanPace(), clockMS = 0, fastest = 0
        var lastKey: KoreanPace.Key?
        let runner = KoreanTyping(active: { true }, read: { _ in
            if stale {
                var previous = grid
                previous.uppercase = true
                stale = false
                return previous
            }
            return grid
        }) { point, expected, kind in
            precondition(expected.uppercase == grid.uppercase)
            lastKey = kind
            // Virtual 20 ms hold, no other latency. Measure the planned
            // down-to-down schedule separately from physical typing time.
            let t = Double(clockMS) / 1000
            let delay = pace.delayMS(kind, ready: t, dispatched: t, acknowledged: t + 0.020)
            if delay == KoreanPace.fastestMS { fastest += 1 }
            if kind == .plain {
                plain += 1
            } else {
                precondition(delay == KoreanPace.cautiousMS)
                boundaries += 1
            }
            clockMS += 20 + delay
            let row = Int(((point.y - grid.top) / grid.pitch).rounded())
            if row == 2 && point.x < 0.13 {
                precondition(kind == .boundary)
                grid.uppercase.toggle()
            } else {
                if row == 3 {
                    precondition(point.x == 0.5)  // Never Search/Return.
                    typed.append(" ")
                } else {
                    if grid.uppercase {precondition(kind == .boundary)}
                    let labels = Array(["qwertyuiop", "asdfghjkl", "zxcvbnm"][row])
                    let index = Int(((point.x - 0.5) / 0.098 + Double(labels.count - 1) / 2).rounded())
                    let key = labels[index]
                    typed.append(grid.uppercase ? Character(key.uppercased()) : key)
                }
                stale = grid.uppercase && typed.count == 1
                grid.uppercase = false
            }
            return .sent
        }
        let result = try await runner.enter(keys)
        precondition(result == .sent && typed == keys.keys)
        precondition(plain > boundaries && boundaries > 1 && lastKey == .boundary)
        precondition(fastest > 0)
        if let taps {
            let fixed = (taps - 1) * (20 + KoreanPace.cautiousMS)
            let automatic = clockMS - 20 - KoreanPace.cautiousMS
            precondition(plain + boundaries == taps && automatic * 2 < fixed)
            print("PASS virtual schedule, \(taps) taps, \(automatic) ms vs \(fixed) ms")
        }
    }

    static func timing() {
        var speed = KoreanPace(), t = 1.0
        func next(_ key: KoreanPace.Key = .plain, lag: Double = 0, check: Double = 0, ack: Double = 0.024) -> Int {
            t += lag
            let ms = speed.delayMS(key, ready: t, dispatched: t + check, acknowledged: t + check + ack)
            t += check + ack + Double(ms)/1000
            return ms
        }
        let fast = KoreanPace.fastestMS
        precondition((0...25).contains(fast))
        precondition((0..<6).map { _ in next() } == [45,45,25,25,fast,fast])
        // One 24 fps frame is expected. Two stalled frames or a slow
        // foreground check and receipt must slow down the next sequence.
        precondition(next(lag: 1.0/24) == fast)
        precondition(next(check: 0.045, ack: 0.025) == fast)
        precondition(next(lag: 2.0/24) == 85)
        precondition(next() == 45)
        precondition(next(check: 0.10) == 85)
        precondition(next() == 45)
        precondition(next(ack: 0.1) == 85)
        precondition(next() == 45)
        precondition(next(.boundary) == 85)
        precondition(next() == 45 && next() == 45 && next() == 25)
        precondition(next(ack:0.090) == 85)
        precondition(next() == 45)
        var second = KoreanPace()
        precondition(second.delayMS(.plain,ready:0,dispatched:0,acknowledged:0.020)==45)
        print("PASS adaptive delays, 24 fps, slow receipts, delayed frames and per-line reset")
    }

    static func main() async throws {
        timing()
        for length in [50, 100, 200] { try await longLine(length: length) }
        let note = "오늘 아침에는 공원을 천천히 걸으며 예쁜 꽃을 보고 가족과 맛있는 점심을 먹고 집에 왔어요"
        let chat = "오늘은 아침에 공원을 걷고 점심에는 가족과 식사를 하고 저녁에는 집에서 음악을 들으며 하루를 마무리할 예정입니다"
        try await longLine(length: 50, sample: note, taps: 117)
        try await longLine(length: 62, sample: chat, taps: 137)
        try await longLine(length: 200, sample: String(repeating: note, count: 4), taps: 468)
        let keys = KoreanKeys("한글")!
        for (stop, receipt, expected) in [(1, KoreanTyping.Tap.uncertain, KoreanTyping.Result.interrupted),
                                          (1, .changed, .unissued), (2, .changed, .interrupted),
                                          (2, .uncertain, .interrupted)] {
            var calls = 0
            let runner = KoreanTyping(active: { true }, read: { _ in normal }) { _, _, _ in
                calls += 1
                return calls == stop ? receipt : .sent
            }
            let result = try await runner.enter(keys)
            precondition(result == expected && calls == stop)
        }
        let unknown = KoreanGrid(korean: false, top: 0.7, pitch: 0.06, globe: CGPoint(x: 0.1, y: 0.94))
        let wrong = KoreanTyping(active: { true }, read: { _ in unknown }) { _, _, _ in
            preconditionFailure("Unknown keyboard")
        }
        let refused = try await wrong.enter(keys)
        precondition(refused == .wrongLayout)
        var attempts = 0
        let stuck = KoreanTyping(active: { true }, read: { _ in normal }) { point, _, _ in
            precondition(point.x < 0.13)
            attempts += 1
            return .sent
        }
        let stopped = try await stuck.enter(KoreanKeys("꽃")!)
        precondition(stopped == .wrongLayout && attempts == 1)
        print("PASS 50/100/200 character tap plans, Shift validation, unknown layout and interrupted taps")
    }
}

import Foundation
import CoreGraphics

/// A mock full-width keyboard. No native services, text injection, or clipboard.
@main @MainActor enum PlannerChecks {
    static let normal = KoreanGrid(korean: true, top: 0.70, pitch: 0.06, globe: nil)

    static func longLine(length: Int) async throws {
        let line = String(repeating: "꽃과 밝은 봄날에 ", count: length / 10)
        precondition(line.count == length)
        let keys = KoreanKeys(line)!
        var grid = normal
        var typed = [Character]()
        var stale = false
        let runner = KoreanTyping(active: { true }, read: { _ in
            if stale {
                var previous = grid
                previous.uppercase = true
                stale = false
                return previous
            }
            return grid
        }) { point, expected in
            precondition(expected.uppercase == grid.uppercase)
            let row = Int(((point.y - grid.top) / grid.pitch).rounded())
            if row == 2 && point.x < 0.13 {
                grid.uppercase.toggle()
            } else {
                if row == 3 {
                    precondition(point.x == 0.5)  // Never Search/Return.
                    typed.append(" ")
                } else {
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
    }

    static func main() async throws {
        for length in [50, 100, 200] { try await longLine(length: length) }
        let keys = KoreanKeys("한글")!
        for (stop, receipt, expected) in [(1, KoreanTyping.Tap.uncertain, KoreanTyping.Result.interrupted),
                                          (1, .changed, .unissued), (2, .changed, .interrupted),
                                          (2, .uncertain, .interrupted)] {
            var calls = 0
            let runner = KoreanTyping(active: { true }, read: { _ in normal }) { _, _ in
                calls += 1
                return calls == stop ? receipt : .sent
            }
            let result = try await runner.enter(keys)
            precondition(result == expected && calls == stop)
        }
        let unknown = KoreanGrid(korean: false, top: 0.7, pitch: 0.06, globe: CGPoint(x: 0.1, y: 0.94))
        let wrong = KoreanTyping(active: { true }, read: { _ in unknown }) { _, _ in
            preconditionFailure("Unknown keyboard")
        }
        let refused = try await wrong.enter(keys)
        precondition(refused == .wrongLayout)
        var attempts = 0
        let stuck = KoreanTyping(active: { true }, read: { _ in normal }) { point, _ in
            precondition(point.x < 0.13)
            attempts += 1
            return .sent
        }
        let stopped = try await stuck.enter(KoreanKeys("꽃")!)
        precondition(stopped == .wrongLayout && attempts == 1)
        print("PASS 50/100/200 character tap plans, Shift validation, unknown layout and interrupted taps")
    }
}

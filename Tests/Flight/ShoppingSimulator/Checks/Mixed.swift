import UIKit
import XCTest

/// Exercise the actual planner and layer transitions with the iOS keyboard.
@MainActor final class Mixed: XCTestCase {
    private enum Start { case letters, digits, symbols }

    private func enter(_ words: String, flags: [String] = [], start: Start = .letters) async throws {
        let app = XCUIApplication()
        app.launchArguments = flags
        let field = app.textFields["query"]
        func current(_ digits: Bool) -> KoreanGrid? {
            try? self.capturedKeyboard(allowDigits: digits)
        }
        // A fresh simulator may cover the keyboard with QuickPath education.
        // Relaunch only before any simulated key or input request.
        var ready: KoreanGrid?
        for attempt in 0...1 {
            if attempt > 0 { app.terminate() }
            app.launch()
            XCTAssertTrue(field.waitForExistence(timeout: 7))
            try await Task.sleep(for: .milliseconds(1450))
            ready = current(false)
            if ready != nil { break }
        }
        let first = try XCTUnwrap(ready)
        XCTAssertEqual(first.korean, !flags.contains("english"))
        // Leave the empty field on an actual alternate layer before the request.
        // A dedicated numeric keypad must never be used for this test.
        if start != .letters {
            let empty = field.value as? String
            var keyboard = first
            for row in (start == .symbols ? [3, 2] : [3]) {
                let y = keyboard.top + Double(row) * keyboard.pitch
                app.coordinate(withNormalizedOffset: CGVector(dx: 0.074, dy: y)).tap()
                keyboard = try XCTUnwrap(current(true))
                XCTAssertTrue(keyboard.digits)
                XCTAssertEqual(keyboard.symbols, row == 2)
            }
            XCTAssertEqual(field.value as? String, empty)
        }
        let keys = try XCTUnwrap(KoreanKeys(words, allowLatin: true))
        let runner = KoreanTyping(active: { true }, read: current) { point, expected, kind in
            guard let grid = current(expected.digits),
                  grid.korean == expected.korean, grid.digits == expected.digits,
                  grid.symbols == expected.symbols, grid.uppercase == expected.uppercase,
                  grid.qwerty == expected.qwerty, point != .zero else { return .changed }
            if !grid.korean || grid.uppercase || grid.digits || point == grid.globe {
                XCTAssertEqual(kind,.boundary)
            }
            guard point.x < 0.70 || point.y < grid.top + 2.5 * grid.pitch else {
                XCTFail("Never tap Search or Return during text entry")
                return .changed
            }
            app.coordinate(withNormalizedOffset: CGVector(dx: point.x, dy: point.y)).tap()
            return .sent
        }
        let result = try await runner.enter(keys)
        XCTAssertEqual(result, .sent)
        try await Task.sleep(for: .milliseconds(300))
        XCTAssertEqual(field.value as? String, words)
    }

    func testUnverifiedOrWrongCase() {
        var grid = KoreanGrid(korean: false, top: 0.7, pitch: 0.06, globe: nil)
        XCTAssertNil(grid.latinTap("a"))
        XCTAssertNil(grid.latinShift)
        grid.qwerty = true
        XCTAssertNil(grid.latinTap("A"))
        XCTAssertNotNil(grid.latinTap("a"))
        grid.uppercase = true
        XCTAssertNil(grid.latinTap("a"))
        XCTAssertNotNil(grid.latinTap("A"))
        for ch in "한0@é\n" { XCTAssertNil(grid.latinTap(ch)) }
    }

    func testComplexComposition() async throws { try await enter("쌀 값 읽다 왜 얘", flags: ["noauto"]) }
    func testInitialSearch() async throws { try await enter("ㅋㅋ ㄱㅅ ㅎㅎ", flags: ["noauto"]) }
    func testKeyboardLimit() async throws {
        let words = String(repeating: "오늘 아침에는 공원을 천천히 걸으며 예쁜 꽃을 보고 가족과 맛있는 점심을 먹고 집에 왔어요", count: 4)
        XCTAssertEqual(words.count, 200)
        try await enter(words, flags: ["noauto"])
    }

    func testLongSentence() async throws {
        let words = "오늘 아침에는 공원을 천천히 걸으며 예쁜 꽃을 보고 가족과 맛있는 점심을 먹고 집에 왔어요"
        XCTAssertEqual(words.count, 50)
        try await enter(words, flags: ["noauto"])
    }

    func testMixedProduct() async throws { try await enter("USB-C 2.0 허브") }
    func testEnglishThenKorean() async throws { try await enter("USB 케이블") }
    func testKoreanThenEnglish() async throws { try await enter("한글 Pro") }
    func testEnglishStart() async throws { try await enter("아이폰 18 Pro", flags: ["english"]) }
    func testEnglishInMiddle() async throws { try await enter("메모 App 검색", flags: ["web"]) }
    func testKoreanDigitsStart() async throws { try await enter("사과", start: .digits) }
    func testKoreanSymbolsStart() async throws { try await enter("연필", start: .symbols) }
    func testEnglishDigitsStart() async throws { try await enter("우산", flags: ["english"], start: .digits) }
}

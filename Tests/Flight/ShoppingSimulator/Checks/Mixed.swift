import UIKit
import XCTest

/// Exercise the actual planner and layer transitions with the iOS keyboard.
@MainActor final class Mixed: XCTestCase {
    private func enter(_ words: String, flags: [String] = []) async throws {
        let app = XCUIApplication()
        app.launchArguments = flags
        app.launch()
        let field = app.textFields["query"]
        XCTAssertTrue(field.waitForExistence(timeout: 7))
        try await Task.sleep(for: .milliseconds(1450))
        func current(_ digits: Bool) -> KoreanGrid? {
            try? self.capturedKeyboard(allowDigits: digits)
        }
        let first = try XCTUnwrap(current(false))
        XCTAssertEqual(first.korean, !flags.contains("english"))
        let keys = try XCTUnwrap(KoreanKeys(words, allowLatin: true))
        let runner = KoreanTyping(active: { true }, read: current) { point, expected in
            guard let grid = current(expected.digits),
                  grid.korean == expected.korean, grid.digits == expected.digits,
                  grid.symbols == expected.symbols, grid.uppercase == expected.uppercase,
                  grid.qwerty == expected.qwerty, point != .zero else { return false }
            app.coordinate(withNormalizedOffset: CGVector(dx: point.x, dy: point.y)).tap()
            return true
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

    func testMixedProduct() async throws { try await enter("USB-C 2.0 허브") }
    func testEnglishThenKorean() async throws { try await enter("USB 케이블") }
    func testKoreanThenEnglish() async throws { try await enter("한글 Pro") }
    func testEnglishStart() async throws { try await enter("아이폰 18 Pro", flags: ["english"]) }
    func testEnglishInMiddle() async throws { try await enter("메모 App 검색", flags: ["web"]) }
}

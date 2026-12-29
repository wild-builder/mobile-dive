import CoreImage
import UIKit
import XCTest

@MainActor extension XCTestCase {
    // Match Capture.render's size limit. The screen seen during a call is
    // smaller than a full-resolution simulator screenshot.
    private static let renderer = CIContext(options: [.useSoftwareRenderer: true])
    func capturedKeyboard(allowDigits: Bool = false) throws -> KoreanGrid? {
        let shot = XCUIScreen.main.screenshot()
        let source = CIImage(cgImage: try XCTUnwrap(shot.image.cgImage))
        let ratio = min(1, 1536 / source.extent.height)
        let scaled = source.transformed(by: CGAffineTransform(scaleX: ratio, y: ratio))
        let frame = try XCTUnwrap(Self.renderer.createCGImage(scaled, from: scaled.extent.integral,
            format: .RGBA8, colorSpace: CGColorSpaceCreateDeviceRGB()))
        return KoreanGrid.detect(frame, allowDigits: allowDigits)
    }
}

@MainActor final class Checks: XCTestCase {
    private func keyboard(_ app: XCUIApplication) throws -> KoreanGrid {
        // Only restart before typing, to dismiss first-launch keyboard education.
        for attempt in 0...1 {
            if attempt > 0 { app.terminate() }
            app.launch()
            XCTAssertTrue(app.textFields["query"].waitForExistence(timeout: 7))
            Thread.sleep(forTimeInterval: 1.45)
            if let grid = try capturedKeyboard() {
                return grid
            }
        }
        XCTFail("A full-width Korean or English keyboard is required.")
        throw NSError(domain: "MissingKeyboard", code: 1)
    }

    private func enter(_ words: String, flags: [String] = []) throws {
        let app = XCUIApplication()
        app.launchArguments = flags
        let grid = try keyboard(app)
        guard grid.korean else { XCTFail("Korean keyboard not active"); return }
        let sequence = grid.sequence(for: try XCTUnwrap(KoreanKeys(words)))
        XCTAssertFalse(sequence.isEmpty)
        for stroke in sequence {
            let current = try XCTUnwrap(capturedKeyboard(allowDigits: stroke.digits))
            guard current.digits == stroke.digits, current.symbols == stroke.symbols,
                  stroke.latin == nil, grid.matches(current) else {
                XCTFail("Keyboard moved or changed unexpectedly")
                return
            }
            let p = stroke.point
            app.coordinate(withNormalizedOffset: CGVector(dx: p.x, dy: p.y)).tap()
        }
        Thread.sleep(forTimeInterval: 0.28)
        let final = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        final.name = "After query"
        final.lifetime = .keepAlways
        add(final)
        XCTAssertEqual(app.textFields["query"].value as? String, words)
    }

    func testQuery() throws { try enter("무선 이어폰") }
    func testStore() throws { try enter("주방 세제", flags: ["noauto"]) }
    func testShift() throws { try enter("쌀떡") }
    func testWeb() throws { try enter("어린이 책", flags: ["web"]) }
    func testDigits() throws { try enter("아이폰 18") }
    func testMixed() throws { try enter("아이폰 18 케이스") }

    func testPrice() throws { try enter("할인 12.5%") }
    func testWebSymbols() throws { try enter("책 2+1-3/4", flags: ["web"]) }
    func testPunctuation() throws { try enter("가.,?!-/:;()&@#%*+=나", flags: ["noauto"]) }

    func testGlobe() throws {
        let app = XCUIApplication()
        app.launchArguments = ["english"]
        let grid = try keyboard(app)
        XCTAssertFalse(grid.korean)
        let point = try XCTUnwrap(grid.globe)
        app.coordinate(withNormalizedOffset: CGVector(dx: point.x, dy: point.y)).tap()
        Thread.sleep(forTimeInterval: 0.65)
        XCTAssertTrue(try XCTUnwrap(capturedKeyboard()).korean)
    }
}

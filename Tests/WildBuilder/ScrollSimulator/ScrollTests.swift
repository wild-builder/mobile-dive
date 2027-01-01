import XCTest

// Gesture.valid also references Settings links. No Settings destinations are allowed here.
enum PhoneSetting { static let addresses: Set<String> = [] }

@MainActor final class ScrollTests: XCTestCase {
    func testFeed() throws { try verify(web: false) }
    func testWeb() throws { try verify(web: true) }

    private func verify(web: Bool) throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        if web { app.launchArguments = ["--web"] }
        app.launch()
        defer { app.terminate() }
        let offset = app.staticTexts["offset"].firstMatch
        XCTAssertTrue(offset.waitForExistence(timeout: 10))
        if web { XCTAssertTrue(app.staticTexts["로컬 문서 1"].firstMatch.waitForExistence(timeout: 10)) }
        let window = app.windows.firstMatch
        let size = window.frame.size
        let source = PilotCursor(width: Int(size.width), height: Int(size.height))
        var cursor = source
        // Assert geometry and displacement after the run to log every failed gesture
        // as well as successful ones when exercising a past release.
        var observations: [(dy: Int, x: Double, y: Double, v: Double, motion: Int)] = []
        for (i, dy) in [-8, -8, 8, -2, 2, -20, 20].enumerated() {
            if i >= 2 { cursor = source }
            var request: [String:Any] = ["type":"computer.scroll", "dy":dy]
            if i == 0 {
                // Explicit coordinates must override a stale pointer from an earlier action.
                _ = try cursor.decode(["type":"computer.move", "x":size.width * 0.2, "y":size.height * 0.9], now: 1)
                request["x"] = size.width * 0.65
                request["y"] = size.height * 0.46
            }
            if abs(dy) == 20 {
                // A click on browser chrome must not anchor a later scroll there.
                _ = try cursor.decode(["type":"computer.click", "x":size.width/2, "y":size.height * 0.06], now: 1)
            }
            let command = try cursor.decode(request, now: 2)
            guard case .action(let action) = command,
                  let gesture = action.phoneGesture?.staying, gesture.valid,
                  case let .drag(x,y,u,v,duration) = gesture else { return XCTFail("Missing drag") }
            let before = try XCTUnwrap(Int(offset.label))
            let start = window.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y))
            let end = window.coordinate(withNormalizedOffset: CGVector(dx: u, dy: v))
            let travel = (y - v) * size.height
            let speed = XCUIGestureVelocity(rawValue: abs(travel) / duration)
            start.press(forDuration: 0.02, thenDragTo: end, withVelocity: speed, thenHoldForDuration: 0.12)
            let after = try XCTUnwrap(Int(offset.label))
            print("PROBE web=\(web) dy=\(dy) travel=\(Int(travel))pt offset=\(before) -> \(after)")
            observations.append((dy, x, y, v, after - before))
        }
        for sample in observations {
            if sample.dy == -8 {
                XCTAssertEqual(sample.x, 0.65, accuracy: 0.01)
                XCTAssertEqual((sample.y + sample.v) / 2, 0.46, accuracy: 0.01)
            }
            XCTAssertTrue((0.2...0.8).contains(sample.y), "Drag starts on a toolbar")
            let travel = (sample.y - sample.v) * size.height
            XCTAssertGreaterThan(Double(sample.motion * (sample.dy < 0 ? 1 : -1)), abs(travel) * 0.5)
        }
    }
}

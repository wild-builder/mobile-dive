import XCTest

// Gesture.valid also references Settings links. No Settings destinations are allowed here.
enum PhoneSetting { static let addresses: Set<String> = [] }

@MainActor final class ScrollTests: XCTestCase {
    func testFeed() throws { try verify(web: false) }
    func testWeb() throws { try verify(web: true) }
    func testFeedPanel() throws { try verify(web: false, panel: true) }
    func testWebPanel() throws { try verify(web: true, panel: true) }

    private func verify(web: Bool, panel: Bool = false) throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        if web { app.launchArguments = ["--web"] }
        if panel { app.launchArguments.append("--panel") }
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
        // On the smaller panel, start with an unobstructed gesture so the
        // page can also move up even if subsequent down gestures miss.
        let deltas = panel ? [-8, -8, 8, -20, 20, -8, -8, -12, 12] : [-8, -8, 8, -2, 2, -20, 20]
        for (i, dy) in deltas.enumerated() {
            if i >= 2 { cursor = source }
            var request: [String:Any] = ["type":"computer.scroll", "dy":dy]
            if panel {
                let target = i == 1 ? 0.58 : i == 2 ? 0.42 : 0.50
                _ = try cursor.decode(["type":"computer.move", "x":size.width/2, "y":size.height*target], now: 1)
                if i == 5 { request = ["type":"computer.scroll", "x":0, "y":dy] }
                if i == 7 || i == 8 {
                    request = ["type":"computer.drag",
                               "from":["x":size.width/2,"y":size.height*(i == 7 ? 0.65:0.35)],
                               "to":["x":size.width/2,"y":size.height*(i == 7 ? 0.24:0.76)]]
                }
                if i == 6 { request = ["type":"computer.scroll", "x":["relative":0], "y":["relative":dy]] }
            } else if i == 0 {
                // Explicit coordinates must override a stale pointer from an earlier action.
                _ = try cursor.decode(["type":"computer.move", "x":size.width * 0.2, "y":size.height * 0.9], now: 1)
                request["x"] = size.width * 0.65
                request["y"] = size.height * 0.46
            }
            if !panel && abs(dy) == 20 {
                // A click on browser chrome must not anchor a later scroll there.
                _ = try cursor.decode(["type":"computer.click", "x":size.width/2, "y":size.height * 0.06], now: 1)
            }
            guard case .action(let action)? = try? cursor.decode(request, now: 2),
                  let gesture = action.phoneGesture?.staying, gesture.valid,
                  case let .drag(x,y,u,v,duration) = gesture else {
                print("PROBE web=\(web) panel=\(panel) case=\(i) rejected")
                continue
            }
            let before = try XCTUnwrap(Int(offset.label))
            let start = window.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y))
            let end = window.coordinate(withNormalizedOffset: CGVector(dx: u, dy: v))
            let travel = (y - v) * size.height
            let speed = XCUIGestureVelocity(rawValue: abs(travel) / duration)
            start.press(forDuration: 0.02, thenDragTo: end, withVelocity: speed, thenHoldForDuration: 0.12)
            let after = try XCTUnwrap(Int(offset.label))
            print("PROBE web=\(web) panel=\(panel) case=\(i) dy=\(dy) start=\(y) travel=\(Int(travel))pt offset=\(before) -> \(after)")
            observations.append((dy, x, y, v, after - before))
        }
        for sample in observations {
            if !panel && sample.dy == -8 {
                XCTAssertEqual(sample.x, 0.65, accuracy: 0.01)
                XCTAssertEqual((sample.y + sample.v) / 2, 0.46, accuracy: 0.01)
            }
            let cover = panel ? 0.30 : 0.20
            XCTAssertTrue((cover...(1-cover)).contains(sample.y), "Drag starts on a toolbar")
            let travel = (sample.y - sample.v) * size.height
            XCTAssertGreaterThan(Double(sample.motion * (sample.dy < 0 ? 1 : -1)), abs(travel) * 0.5)
        }
        XCTAssertEqual(observations.count, deltas.count, "Some requests did not produce a drag")
    }
}

import XCTest
import UIKit

@MainActor final class Composer:XCTestCase {
    func testNote()async throws {
        try await runCase("오늘 아침에는 공원을 천천히 걸으며 예쁜 꽃을 보고 가족과 맛있는 점심을 먹고 집에 왔어요",false,117)
    }
    func testChat()async throws {
        try await runCase("오늘은 아침에 공원을 걷고 점심에는 가족과 식사를 하고 저녁에는 집에서 음악을 들으며 하루를 마무리할 예정입니다",true,137)
    }
    func runCase(_ words:String,_ chat:Bool,_ expected:Int) async throws {
        continueAfterFailure=false
        let app = XCUIApplication()
        app.launchArguments = chat ? ["-draft","-chat"] : ["-draft"]
        let field = app.textViews["draft"]
        let zero="Send 0 Return 0 Paste 0"
        func capture(_ allowDigits:Bool)->KoreanGrid? {
            guard app.state == .runningForeground else {return nil}
            return autoreleasepool { try? self.capturedKeyboard(allowDigits:allowDigits) }
        }
        var first: KoreanGrid?
        for attempt in 0...1 {
            if attempt>0 {app.terminate()}
            app.launch()
            XCTAssertTrue(field.waitForExistence(timeout:8))
            try await Task.sleep(for:.seconds(1.55))
            first=capture(false)
            if first != nil { break }
        }
        let ready=try XCTUnwrap(first)
        XCTAssertTrue(ready.korean)
        XCTAssertTrue((field.value as? String ?? "").isEmpty)
        XCTAssertEqual(app.staticTexts["counts"].label,zero)
        XCTAssertEqual(app.buttons["send"].exists,chat)
        var n=0, pace=KoreanPace(), boundaries=0
        let diagnostics=SoriTypingSession()
        let probe=diagnostics.request()
        probe.line.route = .keyboard
        probe.line.characters=words.count
        let keyboard = KoreanTyping(active:{ app.state == .runningForeground },read:capture) { point, expected, kind in
            let start=ProcessInfo.processInfo.systemUptime
            guard let visible=capture(false), visible.korean, !visible.digits, visible.uppercase == expected.uppercase,
                  ready.aligned(with:visible), visible.aligned(with:expected),point.y>=visible.top-0.012,
                  point.y<1,point.x>0,point.x<1 else {return .changed}
            let row=(point.y-visible.top)/visible.pitch
            guard row<=3.2,(row<1.5 || (row<2.5 && point.x<0.85) || point.x==0.5) else {return .changed}
            guard app.state == .runningForeground else {return .changed}
            let dispatched=ProcessInfo.processInfo.systemUptime
            autoreleasepool { app.coordinate(withNormalizedOffset:CGVector(dx:point.x,dy:point.y)).tap() }
            // XCTest is slower than native touches. Exercise the real feedback
            // path here, not a synthetic fast acknowledgement.
            let end=ProcessInfo.processInfo.systemUptime
            let delay=pace.delayMS(kind,ready:start,dispatched:dispatched,acknowledged:end)
            probe.accepted(dispatched:dispatched,acknowledged:end,delay:delay,reset:pace.reset)
            if kind == .boundary { boundaries+=1; XCTAssertEqual(delay,85) }
            try await Task.sleep(for:.milliseconds(delay))
            n+=1
            return .sent
        }
        let result=try await keyboard.enter(XCTUnwrap(KoreanKeys(words)))
        try await Task.sleep(for:.milliseconds(420))
        let value=try XCTUnwrap(field.value as? String)
        let stats=app.staticTexts["counts"].label
        print("DRAFT mode=\(chat ? "chat" : "note") result=\(result) count=\(value.count) taps=\(n) exact=\(value==words) \(stats)")
        XCTAssertEqual(result,.sent)
        XCTAssertEqual(n,expected)
        XCTAssertGreaterThan(boundaries,0)
        XCTAssertEqual(value,words)
        XCTAssertEqual(stats,zero)
        probe.line.issue = nil
        let report=diagnostics.snapshot()
        let summary=try XCTUnwrap(report.completed.first)
        XCTAssertEqual(summary.taps,n)
        XCTAssertEqual(summary.boundary,boundaries)
        XCTAssertEqual(report.characters,value.count)
        XCTAssertGreaterThan(report.elapsedMS,0)
        XCTAssertNotNil(report.charactersPerSecond)
        XCTAssertFalse(report.summary.contains(words))
        print(report.summary)
    }
}

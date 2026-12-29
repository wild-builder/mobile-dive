import XCTest

@MainActor final class UI: XCTestCase {
    func open(_ args: String...) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = args
        if !args.contains("-AppleLanguages") {
            app.launchArguments += ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        }
        app.launch()
        // Active states intentionally hide Settings. Wait for the relevant
        // view rather than requiring a hidden control in their AX tree.
        if !args.contains("--test-preview") {
            XCTAssertTrue(app.buttons["flight.settings"].firstMatch.waitForExistence(timeout: 12))
        }
        return app
    }
    @discardableResult
    func button(_ app: XCUIApplication, _ name: String) -> XCUIElement {
        let element = app.buttons[name].firstMatch
        XCTAssertTrue(element.waitForExistence(timeout: 6), name)
        if !element.isHittable { app.swipeUp() }
        XCTAssertTrue(element.isHittable && element.isEnabled, name)
        return element
    }
    /// A row on the page behind Settings → Connection.
    func connection(_ app: XCUIApplication, _ name: String) -> XCUIElement {
        button(app, "flight.settings").tap()
        button(app, "settings.connection").tap()
        return button(app, name)
    }
    func visible(_ app: XCUIApplication, _ text: String, _ why: String = "") {
        XCTAssertTrue(app.staticTexts[text].firstMatch.waitForExistence(timeout: 8), why.isEmpty ? text : why)
    }
    func capture(_ app: XCUIApplication, _ name: String) {
        let image = XCTAttachment(data: app.screenshot().pngRepresentation, uniformTypeIdentifier: "public.png")
        image.name = "flight-" + name
        image.lifetime = .keepAlways
        add(image)
    }
    /// Coming back during a call is for answering. Only Stop ends it.
    func testAnsweringDuringCall() {
        let app = open("--test-paired", "--test-signed-in", "--test-preview", "asking")
        visible(app, "Allow this step?")
        XCTAssertTrue(app.staticTexts["flight.ask"].label.contains("Send “Running ten minutes late” to Sam"))
        button(app, "flight.deny")
        button(app, "flight.stop")
        capture(app, "asking")
        button(app, "flight.allow").tap()
        visible(app, "You said yes.")
        button(app, "flight.stop")
        app.terminate()

        let talk = open("--test-paired", "--test-signed-in", "--test-preview", "question")
        defer { talk.terminate() }
        visible(talk, "flight.said")
        XCTAssertTrue(talk.staticTexts["flight.said"].label.hasSuffix("Which one should I book?"))
        let field = talk.descendants(matching: .any)["flight.reply"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 6))
        XCTAssertFalse(talk.buttons["flight.send"].isEnabled)
        capture(talk, "question")
        field.tap()
        field.typeText("The later one")
        button(talk, "flight.send").tap()
        visible(talk, "You wrote: The later one")
        button(talk, "flight.stop").tap()
        button(talk, "flight.start")
    }

    func testPairingRecovery() {
        let app=open("--test-paired","--test-signed-in","--test-repair","--test-missing")
        defer {app.terminate()}
        // The check runs by itself when setup isn't finished.
        visible(app,"Pair this iPhone again")
        button(app,"flight.repair")
        capture(app,"reconnect")
        button(app,"flight.repair").tap()
        visible(app,"You’re all set")
        button(app,"flight.finish")
        XCTAssertFalse(app.buttons["flight.start"].exists)
    }
    /// A failure names itself, says what to do and offers a private report.
    func testFaultExplainsItself() {
        let app=open("--test-paired","--test-signed-in","--test-not-found")
        defer {app.terminate()}
        connection(app,"flight.guide").tap()
        button(app,"flight.verify").tap()
        visible(app,"Restart to bring back controls")
        XCTAssertTrue(app.descendants(matching:.any).matching(NSPredicate(format:"label BEGINSWITH %@","Step 1. Restart your iPhone")).firstMatch.waitForExistence(timeout:6))
        let details=button(app,"flight.fault.details")
        XCTAssertTrue(details.label.contains("MD-31"))
        XCTAssertGreaterThanOrEqual(details.frame.height,44)
        capture(app,"fault")
        details.tap()
        let report=app.staticTexts["flight.fault.report"].firstMatch
        XCTAssertTrue(report.waitForExistence(timeout:6))
        XCTAssertTrue(report.label.contains("greeting no-answer port 49152"))
        XCTAssertTrue(app.buttons["flight.fault.guide"].exists || app.links["flight.fault.guide"].exists)
        button(app,"flight.fault.share")
        button(app,"flight.fault.copy").tap()
        XCTAssertTrue(app.buttons["Copied"].firstMatch.waitForExistence(timeout:4))
        capture(app,"report")
        button(app,"flight.fault.done").tap()
        button(app,"flight.verify").tap()
        visible(app,"You’re all set")
        XCTAssertFalse(app.buttons["flight.fault.details"].exists)
    }
    func testGuestPairingAndAccountEntry() {
        let app = open()
        defer { app.terminate() }
        visible(app,"Your iPhone,\nby voice")
        XCTAssertFalse(app.buttons["flight.start"].exists)
        button(app,"flight.pair")
        capture(app,"guest")
        button(app,"flight.help").tap()
        button(app,"flight.done")
        capture(app,"help")
        button(app,"flight.done").tap()
        button(app,"flight.pair").tap()
        button(app,"flight.connect")
        visible(app,"Connect ChatGPT")
        visible(app,"Independent app. Sign-in may say Codex.")
        XCTAssertFalse(app.buttons["test.closeLogin"].exists)
        capture(app,"connect")
        XCTAssertFalse(app.staticTexts["OpenRouter"].exists,"The other ways are only for whoever asks")
        // The other two explain themselves before anything starts.
        button(app,"flight.options").tap()
        visible(app,"How they compare")
        capture(app,"options")
        button(app,"options.router").tap()
        button(app,"router.connect")
        capture(app,"openrouter")
        app.navigationBars["OpenRouter"].buttons.firstMatch.tap()
        button(app,"options.local").tap()
        button(app,"local.start")
        capture(app,"local")
        button(app,"local.start").tap()
        visible(app,"Fitting it to your iPhone")
        capture(app,"local-setup")
        button(app,"flight.connect.other").tap()
        visible(app,"Connect ChatGPT")
        button(app,"flight.connect").tap()
        button(app,"test.closeLogin").tap()
        button(app,"flight.connect")
        XCTAssertFalse(app.buttons["flight.start"].exists)
    }
    func testKeyboardChoice() {
        let app = open("--test-paired", "--test-signed-in")
        button(app, "flight.settings").tap()
        button(app, "flight.keyboard").tap()
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("Turkish")
        button(app, "Turkish Q (PC)")
        capture(app, "keyboard-search")
        button(app, "Turkish Q (PC)").tap()
        XCTAssertTrue(button(app, "flight.keyboard").label.contains("Turkish Q (PC)"))
        button(app, "flight.keyboard").tap()
        button(app, "On-screen keyboard").tap()
        XCTAssertTrue(button(app, "flight.keyboard").label.contains("On-screen keyboard"))
    }

    /// The choice, what it means and the model behind it have to agree.
    func testChoosingYourAI() {
        let app = open("--test-paired", "--test-signed-in")
        button(app, "flight.settings").tap()
        button(app, "settings.brain").tap()
        visible(app, "OpenAI hears you and sees your screen.")
        capture(app, "ai-skydive")
        button(app, "ai.mix").tap()
        visible(app, "Balanced")
        capture(app, "ai-mix")
        app.sliders["ai.tradeoff"].adjust(toNormalizedSliderPosition: 0)
        visible(app, "Fastest")
        app.sliders["ai.tradeoff"].adjust(toNormalizedSliderPosition: 1)
        visible(app, "Most careful")
        app.swipeUp()
        capture(app, "ai-mix-lower")
        button(app, "ai.hands").tap()
        visible(app, "Tested on an iPhone screen")
        capture(app, "ai-models")
        app.navigationBars["Sees and taps"].buttons.firstMatch.tap()
        button(app, "ai.advanced").tap()
        button(app, "ai.model.test").tap()
        let elapsed = 1.2.formatted(.number.precision(.fractionLength(1)))
        visible(app, "Hit the target in \(elapsed) s.")
        capture(app, "ai-advanced")
        // Half a sentence of JSON is left out rather than sent.
        let json = app.descendants(matching: .any)["ai.json"].firstMatch
        for _ in 0..<3 where !json.isHittable { app.swipeUp() }
        json.tap()
        json.typeText("{\"top_p\":")
        visible(app, "Not valid JSON yet, so it’s left out.")
        json.typeText("0.9}")
        XCTAssertTrue(app.staticTexts["Not valid JSON yet, so it’s left out."].waitForNonExistence(timeout: 4))
        app.swipeDown()
        app.swipeUp()
        capture(app, "ai-advanced-lower")
        app.navigationBars["Advanced"].buttons.firstMatch.tap()
        visible(app, "1 changed")
        app.navigationBars["Your AI"].buttons.firstMatch.tap()
        XCTAssertTrue(button(app, "settings.brain").label.contains("OpenRouter"))
        capture(app, "ai-settings")
    }
    func testForegroundTouch() {
        let app = open("--test-paired")
        defer { app.terminate() }
        button(app,"flight.settings").tap()
        capture(app,"settings")
        button(app,"settings.connection").tap()
        button(app,"flight.test").tap()
        button(app,"Test one tap")
        capture(app,"tap")
        button(app,"Test one tap").tap()
        visible(app,"No verified tap","A positive transport response is not an actual tap")
        button(app,"Test one tap").tap()
        visible(app,"Testing")
        button(app,"Cancel").tap()
        visible(app,"Test stopped")
        button(app,"Test one tap").tap()
        visible(app,"Testing")
        app.images["Local touch target"].firstMatch.tap()
        visible(app,"Touch verified","Only the actual event can confirm")
        capture(app,"target")
        app.navigationBars["Test one tap"].buttons.firstMatch.tap()
        // Setup checked the controls by itself when the app opened.
        button(app,"flight.connect")
    }
    func testCheckCannotStartSharing() {
        let app = open("--test-paired","--test-signed-in")
        defer { app.terminate() }
        if app.buttons["flight.skip"].exists { button(app,"flight.skip").tap() }
        connection(app,"flight.check").tap()
        visible(app,"Connection works")
        button(app,"flight.start")
        XCTAssertFalse(app.buttons["flight.stop"].exists)
        XCTAssertFalse(app.staticTexts["Share your screen"].exists)
    }
    func testErrorRecoveryAndSharingCancel() {
        let app = open("--test-paired","--test-signed-in","--test-error")
        defer { app.terminate() }
        if app.buttons["flight.skip"].exists { button(app,"flight.skip").tap() }
        if app.buttons["flight.dismiss"].exists {button(app,"flight.dismiss").tap()}
        visible(app,"Ready when you are")
        button(app,"flight.start")
        capture(app,"ready")
        button(app,"flight.start").tap()
        button(app, "Agree and continue").tap()
        visible(app,"Share your screen")
        capture(app,"sharing")
        let settings = app.buttons["flight.settings"].firstMatch
        XCTAssertTrue(!settings.exists || !settings.isHittable)
        button(app,"flight.stop").tap()
        button(app,"flight.start")
    }
    // Use real SwiftUI screens with the offline call double. No capture,
    // account, pairing or live actions on a physical phone.
    func testCellularShortcutReturn() {
        let app = open("--test-paired","--test-signed-in","--test-preview","ready",
                       "--test-cellular","--test-shortcut-return","-AppleLanguages","(ko)","-AppleLocale","ko_KR")
        defer { app.terminate() }
        button(app, "flight.start").tap()
        button(app, "동의하고 계속").tap()
        visible(app, "화면 공유를 승인해 주세요")
        button(app, "flight.stop").tap()
        button(app, "flight.start")
        button(app, "flight.settings").tap()
        button(app, "settings.connection").tap()
        let install = app.buttons["settings.installCellularShortcut"].firstMatch
        XCTAssertTrue(install.waitForExistence(timeout: 6))
        XCTAssertFalse(install.isEnabled)
        XCTAssertTrue(install.label.contains("단축어 연결 완료"))
        XCTAssertFalse(app.buttons["settings.saveCellularShortcut"].exists)
        capture(app, "shortcut-connected")
        button(app, "settings.reconnectCellularShortcut").tap()
        XCTAssertTrue(install.isEnabled)
        XCTAssertTrue(app.buttons["settings.saveCellularShortcut"].exists)
    }

    func testShortcutInstallMenu() {
        let app = open("--test-paired","--test-signed-in","--test-preview","ready","--test-cellular",
                       "-AppleLanguages","(ko)","-AppleLocale","ko_KR")
        defer { app.terminate() }
        let install = connection(app, "settings.installCellularShortcut")
        XCTAssertTrue(install.label.contains("단축어 설치하기"))
        install.tap()
        // A simulator may lack Shortcuts. Never send a fixture to another app.
        let blocked = NSPredicate(format: "hittable == false")
        let waiting = XCTNSPredicateExpectation(predicate: blocked, object: install)
        XCTAssertEqual(XCTWaiter.wait(for: [waiting], timeout: 6), .completed)
        capture(app, "shortcut-install")
        XCTAssertFalse(app.buttons["flight.stop"].exists)
    }

    func testMissingShortcutDoesNotShare() {
        let app = open("--test-paired","--test-signed-in","--test-preview","ready","--test-cellular")
        defer { app.terminate() }
        button(app, "flight.start").tap()
        button(app, "Agree and continue").tap()
        visible(app, "Check the cellular shortcut")
        XCTAssertFalse(app.buttons["flight.stop"].exists)
        button(app, "Start without shortcut").tap()
        visible(app, "Share your screen")
        button(app, "flight.stop").tap()
    }

    func testShortcutNameRecovery() {
        // A mock library configured with only the English name must reject the
        // first request. Nothing should run again until a second explicit tap.
        let app = open("--test-paired","--test-signed-in","--test-preview","ready",
                       "--test-cellular","--test-english-shortcut","--test-shortcut-return",
                       "-AppleLanguages","(ko)","-AppleLocale","ko_KR")
        defer { app.terminate() }
        button(app, "flight.start").tap()
        button(app, "동의하고 계속").tap()
        button(app, "단축어 이름 확인").tap()
        XCTAssertTrue(app.navigationBars["단축어 연결"].waitForExistence(timeout: 6))
        XCTAssertTrue(app.buttons["settings.installCellularShortcut"].firstMatch.isEnabled)
        XCTAssertTrue(app.descendants(matching: .any)["settings.checkShortcutName"].firstMatch.exists)
        capture(app, "shortcut-name")
        button(app, "settings.shortcutNameFormat").tap()
        button(app, "영문").tap()
        button(app, "flight.done").tap()
        button(app, "flight.start").tap()
        visible(app, "화면 공유를 승인해 주세요")
        button(app, "flight.stop").tap()
    }

    func testCellularSettings() {
        let app = open("--test-paired","--test-signed-in","--test-preview","ready","--test-cellular",
                       "-AppleLanguages","(ko)","-AppleLocale","ko_KR")
        defer { app.terminate() }
        button(app, "flight.settings").tap()
        button(app, "settings.connection").tap()
        let preference = app.switches["settings.automaticCellular"].firstMatch
        XCTAssertTrue(preference.waitForExistence(timeout: 6))
        XCTAssertEqual(preference.value as? String, "1")
        XCTAssertTrue(app.buttons["settings.installCellularShortcut"].firstMatch.isEnabled)
        XCTAssertTrue(app.buttons["settings.saveCellularShortcut"].firstMatch.exists)
        capture(app,"cellular-settings")
        preference.coordinate(withNormalizedOffset: CGVector(dx:0.9,dy:0.5)).tap()
        XCTAssertEqual(preference.value as? String, "0")
    }

    func testSharingConsentAndWithdrawal() {
        let app = open("--test-paired", "--test-signed-in", "--test-preview", "ready",
                       "-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR")
        defer { app.terminate() }
        button(app, "flight.start").tap()
        XCTAssertTrue(app.alerts.firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.alerts.firstMatch.staticTexts.allElementsBoundByIndex.contains { $0.label.contains("OpenAI") })
        capture(app, "sharing-consent")
        button(app, "취소").tap()
        XCTAssertFalse(app.buttons["flight.stop"].exists)
        button(app, "flight.start").tap()
        button(app, "동의하고 계속").tap()
        visible(app, "화면 공유를 승인해 주세요")
        button(app, "flight.stop").tap()
        button(app, "flight.start").tap()
        visible(app, "화면 공유를 승인해 주세요")
        button(app, "flight.stop").tap()
        button(app, "flight.settings").tap()
        button(app, "settings.privacy").tap()
        visible(app, "소리다이브 개인정보 처리방침")
        visible(app, "Wild Builder · 2026년 12월 29일")
        capture(app, "sharing-policy")
        button(app, "privacy.revoke").tap()
        XCTAssertFalse(app.buttons["privacy.revoke"].exists)
        app.navigationBars.firstMatch.buttons.firstMatch.tap()
        button(app, "flight.done").tap()
        button(app, "flight.start").tap()
        button(app, "취소").tap()
        XCTAssertFalse(app.buttons["flight.stop"].exists)
    }

    func testKoreanLaunchAndPrivacy() {
        let app = open("--test-paired", "--test-signed-in", "--test-preview", "ready",
                       "-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR")
        defer { app.terminate() }
        visible(app, "무엇을 도와드릴까요?")
        let notice = app.staticTexts["flight.privacy"].firstMatch
        XCTAssertTrue(notice.label.contains("OpenAI"))
        XCTAssertFalse(app.buttons["flight.share"].exists)
        let start = button(app, "flight.start")
        XCTAssertTrue(start.label.contains("통화 시작"))
        capture(app, "korean-ready")
        start.tap()
        button(app, "동의하고 계속").tap()
        visible(app, "화면 공유를 승인해 주세요")
        button(app, "flight.stop").tap()
        button(app, "flight.settings").tap()
        button(app, "settings.korean").tap()
        XCTAssertTrue(app.navigationBars["한글 자동 입력"].waitForExistence(timeout: 5))
        visible(app, "ChatGPT 대화 이어가기")
        capture(app, "korean-input")
    }

    func testKoreanInputHelp() {
        let app = open("--test-paired", "--test-signed-in", "--test-preview", "ready",
                       "--test-korean-issue", "-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR")
        defer { app.terminate() }
        button(app, "flight.settings").tap()
        button(app, "settings.korean").tap()
        visible(app, "다시 요청하기 전에 확인해 주세요")
        capture(app, "korean-interrupted")
        app.swipeUp()
        visible(app, "한글과 영문 함께 쓰기")
        visible(app, "입력할 수 있는 기호")
        capture(app, "korean-mixed")
    }

    func testKoreanReconnecting() {
        let app = open("--test-paired", "--test-signed-in", "--test-preview", "recovering",
                       "-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR")
        defer { app.terminate() }
        visible(app, "기기 제어를 다시 연결하고 있어요")
        visible(app, "제어가 멈춰도 화면과 음성 공유는 계속될 수 있어요.")
        XCTAssertFalse(app.buttons["flight.allow"].exists)
        XCTAssertFalse(app.buttons["flight.send"].exists)
        let stop = button(app, "flight.stop")
        XCTAssertTrue(stop.label.contains("통화 종료"))
        stop.tap()
        button(app, "flight.start")
    }
    func testActiveCaptureAndRetry() {
        let connecting = open("--test-paired", "--test-signed-in", "--test-preview", "shared")
        XCTAssertTrue(connecting.descendants(matching: .any)["flight.liveTime"].firstMatch.waitForExistence(timeout: 6))
        button(connecting, "flight.stop").tap()
        connecting.terminate()
        let retry = open("--test-paired", "--test-signed-in", "--test-preview", "fault-31-call")
        defer { retry.terminate() }
        button(retry, "flight.start")
        XCTAssertTrue(retry.staticTexts["flight.privacy"].label.contains("OpenAI"))
    }
}

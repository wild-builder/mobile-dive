// Modified by Wild Builder for sharing consent and Korean keyboard settings.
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

    func testCallStartStages() {
        for (key, stage, title) in [
            ("warming", 1, "연결을 준비하고 있어요"),
            ("start-front", 2, "현재 앱을 확인하고 있어요"),
            ("start-wait", 2, "iOS 응답을 기다리고 있어요"),
            ("start-restore", 2, "기기 제어를 복구하고 있어요"),
            ("start-picker", 3, "화면 공유를 준비하고 있어요"),
            ("start-call", 4, "통화를 연결하고 있어요")
        ] {
            let app = open("--test-paired", "--test-signed-in", "--test-preview", key,
                           "-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR")
            defer { app.terminate() }
            visible(app, title)
            let progress = app.descendants(matching: .any)["flight.startProgress"].firstMatch
            XCTAssertEqual(progress.value as? String, "총 4단계 중 \(stage)단계")
            XCTAssertFalse(app.buttons["flight.start"].exists)
            XCTAssertFalse(app.buttons["flight.mute"].exists)
            if key == "start-restore" {
                capture(app, key)
                let cancel = button(app, "flight.stop")
                XCTAssertEqual(cancel.label, "연결 취소")
                cancel.tap()
                button(app, "flight.start")
                XCTAssertFalse(progress.exists)
                XCTAssertFalse(app.buttons["flight.fault.details"].exists)
            }
        }
    }

    func testForegroundTimeoutAfterSetup() {
        let app = open("--test-paired", "--test-signed-in", "--test-preview", "fault-60-call",
                       "-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR")
        defer { app.terminate() }
        visible(app, "iPhone을 재시동해야 해요")
        XCTAssertTrue(button(app, "flight.fault.details").label.contains("MD-60"))
        XCTAssertFalse(app.buttons["flight.repair"].exists)
        XCTAssertFalse(app.buttons["flight.stop"].exists)
        button(app, "flight.start")
        capture(app, "start-fault")
        button(app, "flight.dismiss").tap()
        visible(app, "무엇을 도와드릴까요?")
    }

    func testMutePauseAndResume() {
        let app = open("--test-paired", "--test-signed-in", "--test-preview", "listening",
                       "-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR")
        defer { app.terminate() }
        visible(app, "통화가 연결됐어요")
        button(app, "flight.mute").tap()
        visible(app, "마이크 음소거")
        XCTAssertTrue(button(app, "flight.mute").label.contains("음소거 해제"))
        XCTAssertTrue(app.buttons["flight.send"].exists)
        capture(app, "muted")
        button(app, "flight.pause").tap()
        visible(app, "통화 일시 정지")
        XCTAssertFalse(app.buttons["flight.send"].exists)
        XCTAssertFalse(app.buttons["flight.mute"].exists)
        XCTAssertFalse(app.buttons["flight.allow"].exists)
        button(app, "flight.stop")
        capture(app, "hold-manual")
        button(app, "flight.resume").tap()
        visible(app, "마이크 음소거")
        button(app, "flight.mute").tap()
        visible(app, "통화가 연결됐어요")
        button(app, "flight.pause").tap()
        visible(app, "통화 일시 정지")
        button(app, "flight.stop").tap()
        button(app, "flight.start")
    }

    func testUnlockStatesAndPermission() {
        // The UI double presents fixed states. No lock event or real sharing panel.
        for (key, title) in [("hold-locked", "Paused while locked"),
                             ("hold-recovery", "Restoring the call"),
                             ("hold-sharing", "Screen sharing required")] {
            let app = open("--test-paired", "--test-signed-in", "--test-preview", key)
            defer { app.terminate() }
            visible(app, title)
            for blocked in ["flight.send", "flight.pause", "flight.allow", "flight.resume", "flight.mute"] {
                XCTAssertFalse(app.buttons[blocked].exists)
            }
            button(app, "flight.stop")
            capture(app, key)
            if key == "hold-sharing" {
                button(app, "flight.reshare").tap()
                visible(app, "Share your screen")
            } else {
                XCTAssertFalse(app.buttons["flight.reshare"].exists)
            }
            button(app, "flight.stop").tap()
            button(app, "flight.start")
        }
    }

    func testPauseTimeout() {
        let app = open("--test-paired", "--test-signed-in",
                       "-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR")
        button(app, "flight.settings").tap()
        let picker = button(app, "settings.pauseMinutes")
        XCTAssertTrue(picker.label.contains("5분") || (picker.value as? String) == "5분")
        picker.tap()
        button(app, "10분").tap()
        app.terminate()

        let again = open("--test-paired", "--test-signed-in", "--test-keep-settings")
        defer { again.terminate() }
        button(again, "flight.settings").tap()
        let saved = button(again, "settings.pauseMinutes")
        XCTAssertTrue(saved.label.contains("10 min") || (saved.value as? String) == "10 min")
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
        XCTAssertTrue(button(app, "flight.keyboard").label.contains("US"))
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

    func testTypingDiagnostics() {
        let app = open("--test-paired", "--test-signed-in", "--test-typing",
                       "-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR")
        button(app, "flight.settings").tap()
        button(app, "settings.typingDiagnostics").tap()
        visible(app, "typing.speed")
        XCTAssertTrue(app.staticTexts["typing.speed"].firstMatch.label.contains("7.92"))
        capture(app, "typing-diagnostics")
        _ = button(app, "typing.share")
        button(app, "typing.copy").tap()
        XCTAssertTrue(app.buttons["typing.copy"].firstMatch.label.contains("복사됨"))
        let request = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "화면 자판")).firstMatch
        XCTAssertTrue(request.waitForExistence(timeout: 5))
        if !request.isHittable { app.swipeUp() }
        request.tap()
        app.swipeUp()
        for title in ["감속 후 최고 속도 복귀", "최고 속도 최장 연속 타수"] {
            let metric = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", title)).firstMatch
            XCTAssertTrue(metric.waitForExistence(timeout: 4), title)
        }
        capture(app, "typing-details")
        app.terminate()

        let again = open("--test-paired", "--test-signed-in", "--test-keep-settings",
                         "-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR")
        defer { again.terminate() }
        button(again, "flight.settings").tap()
        button(again, "settings.typingDiagnostics").tap()
        visible(again, "typing.speed")
        button(again, "typing.clear").tap()
        let remove = again.sheets.buttons["진단 기록 삭제"].firstMatch
        XCTAssertTrue(remove.waitForExistence(timeout: 5))
        remove.tap()
        visible(again, "typing.empty")
        XCTAssertFalse(again.buttons["typing.copy"].exists)
        let save = again.switches["typing.save"].firstMatch
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        save.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        XCTAssertEqual(save.value as? String, "0")
    }

    func testTypingStorage() {
        let app = open("--test-paired", "--test-signed-in", "--test-typing",
                       "-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR")
        button(app, "flight.settings").tap()
        button(app, "settings.typingDiagnostics").tap()
        let save = app.switches["typing.save"].firstMatch
        XCTAssertTrue(save.waitForExistence(timeout: 6))
        if !save.isHittable { app.swipeUp() }
        save.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        let confirm = app.sheets.buttons["끄고 삭제"].firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.tap()
        visible(app, "typing.empty")
        XCTAssertEqual(save.value as? String, "0")
        XCTAssertFalse(app.buttons["typing.share"].exists)
        app.terminate()

        let again = open("--test-paired", "--test-signed-in", "--test-keep-settings")
        defer { again.terminate() }
        button(again, "flight.settings").tap()
        button(again, "settings.typingDiagnostics").tap()
        visible(again, "typing.empty")
        XCTAssertEqual(again.switches["typing.save"].firstMatch.value as? String, "0")
        XCTAssertFalse(again.buttons["typing.copy"].exists)
    }

    func testKoreanKeyboardPreferences() {
        let app = open("--test-paired", "--test-signed-in", "--test-explicit-us",
                       "-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR")
        button(app, "flight.settings").tap()
        XCTAssertTrue(button(app, "flight.keyboard").label.contains("US"))
        button(app, "flight.keyboard").tap()
        let paste = app.switches["keyboard.korean.paste"].firstMatch
        XCTAssertFalse(paste.exists)
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("Korean")
        button(app, "한국어 · 표준 두벌식").tap()
        XCTAssertTrue(paste.waitForExistence(timeout: 5))
        XCTAssertEqual(paste.value as? String, "0")
        paste.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        XCTAssertEqual(paste.value as? String, "1")
        app.terminate()

        let again = open("--test-paired", "--test-signed-in", "--test-keep-settings",
                         "-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR")
        defer { again.terminate() }
        button(again, "flight.settings").tap()
        XCTAssertTrue(button(again, "flight.keyboard").label.contains("한국어 · 표준 두벌식"))
        button(again, "flight.keyboard").tap()
        let optIn = again.switches["keyboard.korean.paste"].firstMatch
        XCTAssertTrue(optIn.waitForExistence(timeout: 5))
        XCTAssertEqual(optIn.value as? String, "1")
        button(again, "화면 키보드").tap()
        button(again, "flight.keyboard").tap()
        button(again, "한국어 · 표준 두벌식").tap()
        XCTAssertTrue(optIn.waitForExistence(timeout: 5))
        XCTAssertEqual(optIn.value as? String, "0")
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
        let check = connection(app, "flight.check")
        for name in ["settings.automaticCellular", "settings.installCellularShortcut", "settings.saveCellularShortcut"] {
            XCTAssertFalse(app.descendants(matching: .any)[name].exists, name)
        }
        check.tap()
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
        visible(app, "Wild Builder · 2027년 1월 1일")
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
        let keyboard = button(app, "flight.keyboard")
        XCTAssertTrue(keyboard.label.contains("키보드"))
        XCTAssertTrue(keyboard.label.contains("한국어 · 표준 두벌식"))
        keyboard.tap()
        XCTAssertTrue(app.navigationBars["키보드"].waitForExistence(timeout: 5))
        XCTAssertTrue(button(app, "한국어 · 표준 두벌식").isSelected)
        let paste = app.switches["keyboard.korean.paste"].firstMatch
        XCTAssertTrue(paste.waitForExistence(timeout: 5))
        XCTAssertEqual(paste.value as? String, "0")
        let onScreen = button(app, "화면 키보드")
        capture(app, "korean-keyboard")
        onScreen.tap()
        XCTAssertTrue(button(app, "flight.keyboard").label.contains("화면 키보드"))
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

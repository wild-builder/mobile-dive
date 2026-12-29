// Modified by Wild Builder for Korean input and its regression tests.
import AVFAudio
import AppIntents
import SwiftUI
import UIKit

/// A single owner-initiated path from local setup to live sharing. Opening a
/// sheet, closing Safari or returning from Settings never starts a session.
struct LiveView: View {
    @ObservedObject var model: FlightLive
    @ObservedObject var setup: FlightModel
    @Environment(\.scenePhase) private var scene
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var sheet: Panel?
    @State private var page: AuthorizationPage?
    @State private var afterSheet: SettingsStep?
    @State private var showTest = false
    @AppStorage("flight.completedSetup") private var completedSetup = false
    @AppStorage(SpeechChoice.speaks) private var speaks = false
    @State private var pendingCheck = false
    @State private var draft = ""
    @AppStorage("sori.appearance") private var appearance = "system"
    @AppStorage("sori.animations") private var animations = true
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @State private var ended = false
    @AppStorage(CellularShortcut.preferenceKey) private var automaticCellular = true
    private let cellular = CellularShortcut.shared
    @AppStorage(CellularShortcut.nameFormatKey) private var nameFormat = CellularShortcut.NameFormat.standard
    @State private var automaticCall = false
    @State private var showShortcutHelp = false
    private struct ConsentRequest {
        let sharing: SoriSharing
        let fromButton: Bool
    }
    @State private var pendingConsent: ConsentRequest?
    private var presentation: SoriCallPresentation {
        SoriCallPresentation(model, setup: setup, micDenied: micDenied)
    }
    @FocusState private var writing: Bool
    @State private var micDenied = AVAudioApplication.shared.recordPermission == .denied

    private enum Panel: Identifiable {
        case settings, help, options, router, mind, shortcutName
        var id: Self { self }
    }

    private var idle: Bool {
        model.phase == .idle && !model.signingIn && !setup.busy && !setup.pairing
    }
    private var shouldCheck: Bool {
        setup.paired && !model.signedIn && !model.readyForLogin
    }
    private var guided: Bool {
        guard !live else { return false }
        if model.supportStep != .idle { return true }
        guard model.phase == .idle || model.checking else { return false }
        return !completedSetup || !setup.paired || !model.signedIn || model.needsPairing || setup.repairSuggested
    }
    private var live: Bool { model.phase == .live }
    private var interrupted: Bool { idle && model.fault != nil }
    private var level: Double {
        model.level.isFinite ? max(0, min(1, Double(model.level))) : 0
    }
    private var paused: Bool { sheet != nil || page != nil || showTest || scene != .active }
    private var answer: String? {
        guard idle, setup.paired, model.signedIn, !interrupted, !micDenied,
            let text = model.lastAnswer, !text.isEmpty
        else { return nil }
        return text
    }
    /// What Skydive said last, while the call is open.
    private var said: String? {
        guard live, model.ask == nil, let text = model.lastAnswer, !text.isEmpty else { return nil }
        return text
    }
    private func send() {
        let words = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !words.isEmpty, model.reply(words) else { return }
        draft = ""
        writing = false
    }
    /// Set up, between calls, with nothing to fix.
    private var settled: Bool {
        idle && !interrupted && setup.paired && model.signedIn && !micDenied
    }
    // A retry can start sharing just like the main call button.
    private var canStartCall: Bool {
        guard idle, setup.paired, model.signedIn, !micDenied else { return false }
        return model.fault?.fix != .pair && model.fault?.fix != .appSettings
    }
    private var elapsed: String {
        String(format: "%d:%02d", model.activeSeconds / 60, model.activeSeconds % 60)
    }

    // In three parts, so that the compiler names a mistake instead of giving up.
    var body: some View {
        routed
            .alert(SoriBrand.text("화면과 음성을 공유할까요?", "Share your screen and voice?"),
                   isPresented: Binding(get: { pendingConsent != nil }, set: { if !$0 { pendingConsent = nil } }),
                   presenting: pendingConsent) { request in
                Button(SoriBrand.text("동의하고 계속", "Agree and continue")) {
                    pendingConsent = nil
                    guard !paused, !guided, canStartCall, UIApplication.shared.isProtectedDataAvailable,
                          request.sharing == SoriSharing.current(model.brain) else { return }
                    request.sharing.approve()
                    if request.fromButton { startFromButton() } else { model.start() }
                }
                Button(SoriBrand.text("취소", "Cancel"), role: .cancel) { pendingConsent = nil }
            } message: { request in
                Text(verbatim: request.sharing.notice)
            }
            .preferredColorScheme(SoriTheme.scheme(appearance))
            .onChange(of: model.phase) { before, after in
                if after == .idle { automaticCall = false }
                if after != .idle && cellular.state != .idle { cellular.reset() }
                if before == .live && after == .stopping { ended = true }
                if after != .idle && after != .stopping { ended = false }
                if after != .live { draft = ""; writing = false }
            }
            .task(id: ended && idle) {
                guard ended && idle else { return }
                do { try await Task.sleep(for: .seconds(2.4)) } catch { return }
                ended = false
            }
    }

    private var routed: some View {
        following
            .onChange(of: CallRequest.shared.asked != nil && scene == .active, initial: true) { _, waiting in
                if waiting, let action = CallRequest.shared.take() { Task { await pressed(action) } }
            }
            .task(id: cellular.state) {
                let state = cellular.state
                switch state {
                case .waiting(let id), .returning(let id), .checking(let id):
                    let check = state == .checking(id)
                    do { try await Task.sleep(for: .seconds(check ? 2 : 18)) } catch { return }
                    if state == cellular.state { cellular.failed(id) }
                default: break
                }
            }
            .onChange(of: cellular.state == .help && scene == .active) { _, visible in
                if visible { showShortcutHelp = true }
            }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.protectedDataWillBecomeUnavailableNotification)) { _ in
                cellular.reset()
                pendingConsent = nil
                showShortcutHelp = false
            }
            .alert(SoriBrand.text("단축어 연결을 확인해 주세요", "Check the cellular shortcut"), isPresented: $showShortcutHelp) {
                Button(SoriBrand.text("일반 연결", "Start without shortcut")) {
                    cellular.reset()
                    if canStartCall && !guided && !paused && consent(fromButton: false) { model.start() }
                }
                Button(SoriBrand.text("단축어 이름 확인", "Check shortcut name")) {
                    cellular.reset()
                    sheet = .shortcutName
                }
                Button("Cancel", role: .cancel) { cellular.reset() }
            } message: {
                Text(verbatim: SoriBrand.text(
                    "단축어가 응답하지 않았어요. 이미 추가했다면 이름 형식을 확인하세요. 셀룰러 데이터가 켜져 있는지도 확인해 주세요.",
                    "The shortcut didn’t respond. If you’ve added it already, check its name format. Make sure cellular data is on."))
            }
            .onChange(of: PhoneMind.shared.state) { model.mindChanged() }
            .onChange(of: model.supportStep) { _, step in
                if step == .offer { completedSetup = false }
            }
            .onChange(of: scene) { _, phase in
                if phase == .active { micDenied = AVAudioApplication.shared.recordPermission == .denied }
                // Loading takes up to 18 seconds, so it begins before the call does.
                if model.brain == .phone, idle {
                    if phase == .active { PhoneMind.shared.wake() } else if phase == .background { PhoneMind.shared.sleep() }
                }
            }
            .onChange(of: model.account.browserURL) { _, url in
                page = url.map { AuthorizationPage(url: $0) }
            }
            .sheet(
                item: $page,
                onDismiss: {
                    if model.account.browserURL != nil { model.cancelSignIn() }
                }
            ) { login in
                LoginSheet(url: login.url).ignoresSafeArea()
            }
    }

    private var home: some View {
        NavigationStack {
            VStack(spacing: 0) {
                header.padding(.horizontal, 22).padding(.top, 8)
                    .disabled(cellular.busy)
                if guided {
                    FlightGuide(
                        model: model, device: setup,
                        finish: {
                            pendingCheck = false
                            model.dismissError()
                            completedSetup = true
                        }, test: { showTest = true }, router: { sheet = .router }, more: { sheet = .options })
                } else {
                    // Without the room, the same page scrolls.
                    ViewThatFits(in: .vertical) {
                        stage(airy: true)
                        ScrollView { stage(airy: false) }
                            .scrollBounceBehavior(.basedOnSize).defaultScrollAnchor(sharing ? .top : .bottom, for: .alignment).fadesBelow()
                    }
                    .frame(maxWidth: 520, maxHeight: .infinity)
                    VStack(spacing: 16) {
                        if settled && !typeSize.isAccessibilitySize { readiness }
                        action
                        if !typeSize.isAccessibilitySize { disclosure }
                    }
                    .frame(maxWidth: 480)
                    .padding(.horizontal, 22).padding(.top, 14).padding(.bottom, 14)
                }
            }
            .foregroundStyle(FlightPalette.ink)
            .background { FlightPalette.ground.ignoresSafeArea() }
            .animation(reduced || !animations ? nil : .smooth(duration: 0.32), value: model.phase)
            .toolbar(.hidden, for: .navigationBar)
            // The touch probe requires its window's root controller to be free
            // of presented controllers. Push it only after the sheet is gone.
            .navigationDestination(isPresented: $showTest) {
                FlightView(model: setup)
                    .navigationTitle("Test one tap")
                    .navigationBarTitleDisplayMode(.inline)
                    .navigationBarBackButtonHidden(setup.busy || setup.pairing)
                    .toolbar(.visible, for: .navigationBar)
            }
        }
        .tint(FlightPalette.accent)
        .sheet(item: $sheet, onDismiss: finishSheet) { panel in
            Group {
                switch panel {
                case .settings:
                    SettingsPage(
                        paired: setup.paired, signedIn: model.signedIn, canSignIn: setup.paired && (model.readyForLogin || model.brain.own),
                        brain: model.brain, use: model.use,
                        go: { step in
                            afterSheet = step
                            sheet = nil
                        }, signOut: model.signOut, close: { sheet = nil }, withdraw: {
                            SoriSharing.revoke()
                            if model.brain != .phone && !model.checking && model.phase != .idle { model.stop() }
                        })
                case .shortcutName: ShortcutNameHelp { sheet = nil }
                case .help: HelpPage { sheet = nil }
                case .mind: OnPhonePage { sheet = nil }
                case .options:
                    MoreOptions(local: {
                        model.use(.phone)
                        sheet = nil
                    }, connect: connectRouter, paste: pasteKey, close: { sheet = nil })
                case .router: RouterPage(connect: connectRouter, paste: pasteKey, close: { sheet = nil })
                }
            }
        }
    }

    private func connectRouter() {
        afterSheet = .router
        sheet = nil
    }
    private func pasteKey(_ key: String) async -> String? {
        let trouble = await model.connect(key: key)
        if trouble == nil { sheet = nil }
        return trouble
    }

    /// The pairing and the check after it.
    private var following: some View {
        home
            .onChange(of: setup.paired) { _, paired in
                model.pairingChanged()
                pendingCheck = paired
                completedSetup = false
            }
            .onAppear {
                // Setup often ends in a restart. Pick it up where it stopped.
                if setup.paired && !completedSetup { pendingCheck = true }
            }
            .onChange(of: setup.pairingRevision) { _, _ in
                // A successful replacement keeps paired == true. It must still
                // invalidate the previous session and verify the new trust.
                model.pairingChanged()
                completedSetup = false
                pendingCheck = true
            }
            .onChange(of: model.needsPairing) { _, needed in
                if needed { completedSetup = false }
            }
            .task(id: pendingCheck && scene == .active && idle && sheet == nil && !showTest) {
                guard pendingCheck, setup.paired, scene == .active, idle, sheet == nil, !showTest else { return }
                // Returning from Settings can produce more than one activation.
                do { try await Task.sleep(for: .milliseconds(350)) } catch { return }
                guard pendingCheck, setup.paired, scene == .active, idle, sheet == nil, !showTest,
                    UIApplication.shared.isProtectedDataAvailable
                else { return }
                pendingCheck = false
                model.checkConnection()
            }
    }

    private var header: some View {
        HStack(spacing: 8) {
            HStack(spacing: 7) {
                SoriMark().frame(width: 26, height: 26).foregroundStyle(FlightPalette.accent)
                Text(verbatim: "SoriDive")
                    .font(.title3.weight(.bold)).tracking(-0.5)
                    .lineLimit(1).minimumScaleFactor(0.68).accessibilityAddTraits(.isHeader)
                    .accessibilityLabel(SoriBrand.name)
            }
            Spacer(minLength: 0)
            // Capture is already active while the AI service connects.
            if live || model.phase == .connecting {
                HStack(spacing: 7) {
                    Image(systemName: "rectangle.inset.filled.and.person.filled")
                    Text(SoriBrand.text("공유 중", "Sharing"))
                    if live { Text(verbatim: elapsed).monospacedDigit() }
                }
                .font(.subheadline.weight(.semibold)).foregroundStyle(FlightPalette.stop)
                .accessibilityElement(children: .combine)
                .accessibilityValue(live ? SoriBrand.text("마이크 입력 레벨 \(Int(level * 100))%", "Microphone input level \(Int(level * 100))%") : "")
                .accessibilityIdentifier("flight.liveTime")
            } else if idle {
                HStack(spacing: 2) {
                    tool("Help", "questionmark", id: "flight.help") { sheet = .help }
                    tool("Settings", "gearshape", id: "flight.settings") { sheet = .settings }
                    if canSkip {
                        tool("Close setup", "xmark", id: "flight.skip") {
                            pendingCheck = false
                            model.dismissError()
                            completedSetup = true
                        }
                    }
                }
                .padding(.horizontal, 3)
                .glassEffect(.regular, in: .capsule)
            }
        }
        .frame(minHeight: 44).dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    private var readiness: some View {
        HStack(spacing: 8) {
            Circle().fill(FlightPalette.good).frame(width: 7, height: 7)
                .padding(4).background(FlightPalette.good.opacity(0.10), in: Circle()).accessibilityHidden(true)
            let service = model.brain == .phone ? SoriBrand.text("기기 내 AI", "On-device AI") : model.brain.title
            Text(verbatim: SoriBrand.text("\(service) 연결 준비 완료", "\(service) ready"))
                .font(.subheadline.weight(.medium))
        }.foregroundStyle(FlightPalette.accent)
            .accessibilityIdentifier("flight.ready")
    }
    /// Setup was finished before, and only opened again.
    private var canSkip: Bool {
        guided && setup.paired && model.signedIn && model.supportStep != .offer && !model.needsPairing && !setup.repairSuggested
    }
    private func tool(_ name: LocalizedStringKey, _ icon: String, id: String, perform: @escaping () -> Void) -> some View {
        Button(action: perform) { Image(systemName: icon) }
            .buttonStyle(FlightIconButton()).accessibilityLabel(name).accessibilityIdentifier(id)
    }

    /// The panel covers the lower part of the screen, so its steps go on top.
    private var sharing: Bool { model.phase == .sharing || !model.todo.isEmpty }

    private var automaticSteps: [String] {
        let t = SoriBrand.text
        return [
            t("단축어가 데이터를 잠시 꺼요. 전환이 멈추면 제어 센터에서 셀룰러 데이터만 끄고 돌아오세요.", "If the shortcut stalls, turn off only cellular data in Control Center, then come back."),
            t("이 화면에서 기기 연결을 기다려 주세요.", "Keep SoriDive open while it connects."),
            t("데이터를 다시 켜요. 연결이 멈췄다면 제어 센터에서 셀룰러 데이터를 켜 주세요.", "Restoring data. If it stalls, turn cellular data on in Control Center.")
        ]
    }

    @ViewBuilder private func stage(airy: Bool) -> some View {
        let state = presentation
        VStack(spacing: 0) {
            if automaticCall && model.phase == .waking && model.todo.count == 3 {
                FlightTitle(title: SoriBrand.text("셀룰러로 연결하고 있어요", "Connecting on cellular"))
                    .padding(.bottom, 26)
                FlightSteps(steps: automaticSteps, now: model.todoNow)
                if airy { Spacer(minLength: 0) }
            } else if sharing {
                HStack(spacing: 12) {
                    if model.phase == .sharing && !typeSize.isAccessibilitySize {
                        SoriWave(mood: .sharing, paused: paused, symbol: "rectangle.on.rectangle")
                            .frame(width: 88, height: 70)
                    }
                    FlightTitle(title: state.headline)
                }.padding(.bottom, 26)
                FlightSteps(steps: model.todo.isEmpty ? SharePanel.steps : model.todo.map(SoriBrand.localized),
                            now: model.todo.isEmpty ? 0 : model.todoNow)
                if airy { Spacer(minLength: 0) }
            } else {
                if airy { Spacer(minLength: 8) }
                if !interrupted && !typeSize.isAccessibilitySize && !writing {
                    let compact = answer != nil || said != nil || model.ask != nil || !airy
                    SoriWave(mood: state.mood, level: level, paused: paused, symbol: state.symbol)
                        .frame(height: compact ? 140 : 258)
                        .padding(.horizontal, -24).padding(.bottom, compact ? 4 : 20)
                }
                message(state)
                if typeSize.isAccessibilitySize && canStartCall {
                    if settled { readiness.padding(.top, 18) }
                    disclosure.padding(.top, 12)
                }
                if airy { Spacer(minLength: 8) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 24).padding(.top, sharing ? 28 : 10).padding(.bottom, 12)
    }

    private func reset() {
        guard idle else { return }
        withAnimation(reduced || !animations ? nil : .smooth(duration: 0.32)) { model.clear() }
    }

    @ViewBuilder private func message(_ state: SoriCallPresentation) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            if let answer {
                HStack {
                    Text("Last reply").font(.headline).foregroundStyle(FlightPalette.detail)
                    Spacer()
                    Button("Clear", action: reset).buttonStyle(FlightTextButton(color: FlightPalette.accent))
                        .accessibilityIdentifier("flight.clear")
                }
                spoken(answer).accessibilityAction(named: "Clear answer", reset).accessibilityIdentifier("flight.answer")
            } else if let ask = model.ask, live {
                FlightTitle(title: state.headline)
                Text(verbatim: ask.text).font(.title3).lineSpacing(3).privacySensitive()
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("flight.ask")
            } else if let said, state.mood != .recovering {
                spoken(said).accessibilityIdentifier("flight.said")
            } else if interrupted, let fault = model.fault {
                FlightTitle(title: state.headline, words: state.detail)
                FaultSteps(fault: fault).padding(.top, 12)
                HStack(spacing: 18) {
                    FaultDetailsButton(fault: fault, report: model.report)
                    Button("Dismiss", action: model.dismissError)
                        .buttonStyle(FlightTextButton()).accessibilityIdentifier("flight.dismiss")
                }
            } else {
                VStack(spacing: 13) {
                    Text(verbatim: ended && settled ? SoriBrand.text("통화를 종료했어요", "Call ended") : state.headline)
                        .font(.title.weight(.bold)).tracking(-0.65)
                        .accessibilityAddTraits(.isHeader)
                    if !state.detail.isEmpty {
                        Text(verbatim: state.detail).font(.body).foregroundStyle(FlightPalette.detail).lineSpacing(3)
                    }
                    if settled && !model.checked && !ended && !typeSize.isAccessibilitySize {
                        Prompts(paused: paused || voiceOver || !animations)
                    }
                }
                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity)
            }
        }
    }

    /// Short answers are big. Long ones are for reading.
    private func spoken(_ words: String) -> some View {
        Text(verbatim: words)
            .font(words.count > 160 ? .body : words.count > 60 ? .title2.weight(.semibold) : .largeTitle.weight(.semibold))
            .tracking(words.count > 160 ? 0 : -0.6).lineSpacing(words.count > 160 ? 4 : 1)
            .textSelection(.enabled).privacySensitive()
            .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
    }

    private var answering: some View {
        let empty = draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return HStack(alignment: .bottom, spacing: 4) {
            TextField(SoriBrand.text("글로 답하기", "Reply to \(model.brain.name)"), text: $draft, axis: .vertical).lineLimit(1...4)
                .focused($writing).submitLabel(.send)
                .onChange(of: draft) { _, text in
                    if text.hasSuffix("\n") { send() }
                }
                .padding(.leading, 20).padding(.vertical, 17)
                .accessibilityIdentifier("flight.reply")
            Button(action: send) {
                Image(systemName: "arrow.up").font(.system(size: 16, weight: .bold))
                    .foregroundStyle(empty ? FlightPalette.detail : FlightPalette.ground)
                    .frame(width: 38, height: 38).background(empty ? FlightPalette.soft : FlightPalette.accent, in: Circle())
                    .frame(width: 58, height: 56).contentShape(Rectangle())
            }
            .disabled(empty)
            .accessibilityLabel("Send").accessibilityIdentifier("flight.send")
        }
        .flightCard(radius: 29)
    }

    @ViewBuilder private var action: some View {
        if live, model.ask != nil {
            let choices = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 10))
            choices {
                Button("Don’t Allow") { model.allow(false) }.buttonStyle(FlightButton(.quiet)).accessibilityIdentifier("flight.deny")
                Button("Allow") { model.allow(true) }.buttonStyle(FlightButton()).accessibilityIdentifier("flight.allow")
            }
            stopButton
        } else if live {
            if presentation.mood != .recovering { answering }
            stopButton
        } else if !idle {
            primary("Cancel", id: "stop", tone: .quiet) {
                if setup.pairing || setup.busy {
                    setup.stop()
                } else if model.signingIn {
                    model.cancelSignIn()
                } else {
                    model.stop()
                }
            }.disabled(model.phase == .stopping || model.supportStep == .installing)
        } else if interrupted, let fault = model.fault, fault.fix == .appSettings {
            primary("Open Settings", id: "settings.open", perform: AppSettings.open)
        } else if interrupted, let fault = model.fault, fault.fix == .pair {
            primary("Pair again", id: "repair", perform: setup.pair)
        } else if !model.signedIn {
            primary(model.brain.missing, id: "connect") { if model.brain == .phone { sheet = .mind } else { model.signIn() } }
        } else if micDenied {
            primary("Open Settings", id: "microphone", perform: AppSettings.open)
        } else {
            #if DEBUG
            if model.draftTest {
                Text("카카오톡 시험 · 터치 및 전송 차단").font(.footnote.bold())
            }
            #endif
            HStack(spacing: 12) {
                Button(action: startFromButton) {
                    if cellular.busy {
                        Text(verbatim: SoriBrand.text("연결 준비 중…", "Getting ready…"))
                    } else if typeSize.isAccessibilitySize {
                        Text(interrupted ? "Try again" : "Start call")
                    } else {
                        Label(interrupted ? "Try again" : "Start call", systemImage: interrupted ? "arrow.clockwise" : "waveform")
                    }
                }
                .buttonStyle(FlightButton()).accessibilityIdentifier("flight.start")
                .disabled(cellular.busy)
                if !interrupted { SpeakButton() }
            }
        }
    }
    private var stopButton: some View {
        Button(action: model.stop) {
            Label("End call", systemImage: "phone.down.fill")
        }
        .buttonStyle(FlightButton(.stop)).accessibilityIdentifier("flight.stop")
    }

    private func primary(_ name: String, id: String, tone: FlightButton.Tone = .primary, perform: @escaping () -> Void) -> some View {
        Button(SoriBrand.localized(name), action: perform).buttonStyle(FlightButton(tone)).accessibilityIdentifier("flight." + id)
    }
    @ViewBuilder private var disclosure: some View {
        if canStartCall {
            if let voiceNote { Text(voiceNote).font(.footnote).foregroundStyle(FlightPalette.detail) }
            Text(verbatim: who)
                .font(.footnote).foregroundStyle(FlightPalette.detail).lineSpacing(2).multilineTextAlignment(typeSize.isAccessibilitySize ? .leading : .center)
                .frame(maxWidth: .infinity, alignment: typeSize.isAccessibilitySize ? .leading : .center)
                .fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("flight.privacy")
        }
    }
    /// Who gets the screen and the voice.
    private var who: String {
        switch model.brain {
        case .skydive: SoriBrand.text("통화 중 전체 화면과 음성이 OpenAI에 공유됩니다.", "OpenAI receives your entire screen and voice during a call.")
        case .mix: SoriBrand.text("통화 중 전체 화면은 \(RouterSetup.saved.hands.maker)에, 음성은 ElevenLabs에 공유됩니다.", "\(RouterSetup.saved.hands.maker) gets your screen and ElevenLabs your voice during a call.")
        case .phone: SoriBrand.text("화면과 음성은 이 iPhone에서만 처리됩니다.", "Your screen and voice stay on this iPhone.")
        }
    }
    private var voiceNote: String? {
        if speaks, case .loading = BetterVoice.shared.state {
            return SoriBrand.text("음성 답변 준비 중… \(BetterVoice.shared.percent)%", "Getting the voice ready… \(BetterVoice.shared.percent)%")
        }
        return nil
    }

    private func consent(fromButton: Bool) -> Bool {
        guard pendingConsent == nil else { return false }
        let sharing = SoriSharing.current(model.brain)
        if sharing.permitted() { return true }
        pendingConsent = ConsentRequest(sharing: sharing, fromButton: fromButton)
        return false
    }

    /// Only the explicit in-app tap launches Shortcuts. Resuming the app,
    /// an incoming intent and a failed handoff never re-enter this method.
    private func startFromButton() {
        guard !paused, !guided, canStartCall, consent(fromButton: true), let id = cellular.begin() else { return }
        Task { @MainActor in
            let onCell = automaticCellular ? await CellularShortcut.cellularOnly() : false
            let ready = !paused && !guided && canStartCall && UIApplication.shared.isProtectedDataAvailable
                && SoriSharing.current(model.brain).permitted()
            switch cellular.route(id, enabled: automaticCellular, cellular: onCell, ready: ready, format: nameFormat) {
            case .ignore: return
            case .direct: model.start()
            case .shortcut:
                guard let url = CellularShortcut.url(for: nameFormat) else { cellular.failed(id); return }
                #if targetEnvironment(simulator)
                // No real shortcut or network changes in the simulator.
                let args = ProcessInfo.processInfo.arguments
                let expected = args.contains("--test-english-shortcut") ? "SoriDiveCellular"
                    : "소리다이브 외출 통화".decomposedStringWithCanonicalMapping
                let received = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first?.value
                if args.contains("--test-shortcut-return"), url.host == "run-shortcut",
                   received?.utf8.elementsEqual(expected.utf8) == true {
                    cellular.observedWiFiStep()
                    _ = try? await StartSkydive().perform()
                } else {
                    cellular.failed(id)
                }
                #else
                if !(await UIApplication.shared.open(url)) { cellular.failed(id) }
                #endif
            }
        }
    }

    /// Control Center, the Action button or Siri. Unfinished setup just stays on screen.
    private func pressed(_ action: CallRequest.Action) async {
        if case .cellular(let id) = action {
            // Scene activation can precede UIApplication becoming active.
            let app = UIApplication.shared
            for _ in 0..<20 where app.applicationState != .active {
                guard cellular.state == .returning(id) else { return }
                do { try await Task.sleep(for: .milliseconds(100)) } catch { return }
            }
            guard cellular.state == .returning(id) else { return }
            guard idle, !guided, !paused, canStartCall, app.isProtectedDataAvailable, app.applicationState == .active
                else { cellular.failed(id); return }
            guard cellular.accept(id) else { return }
            guard consent(fromButton: false) else { return }
            automaticCall = true
            model.start()
            if model.phase == .idle { automaticCall = false }
            return
        }
        if live {
            if action == .toggle { model.stop() }
            return
        }
        guard model.phase == .idle else { return }
        afterSheet = nil
        sheet = nil
        // A page may be closing, or the last call.
        for _ in 0..<50 where !(model.phase == .idle && UIApplication.shared.applicationState == .active) {
            do { try await Task.sleep(for: .milliseconds(100)) } catch { return }
        }
        guard !guided, idle, page == nil, !showTest, !paused, consent(fromButton: false) else { return }
        model.start()
    }

    private func finishSheet() {
        let action = afterSheet
        afterSheet = nil
        guard scene == .active, UIApplication.shared.isProtectedDataAvailable,
            idle, !showTest, page == nil
        else { return }
        switch action {
        // With the check done, the guide itself gets the AI ready.
        case .signIn: if model.brain == .phone { if !model.readyForLogin { sheet = .mind } } else if model.brain.routed { sheet = .router } else { model.signIn() }
        case .router: model.signIn(.mix)
        case .pair: setup.pair()
        case .guide:
            model.pairingChanged()
            completedSetup = false
        case .check: model.checkConnection()
        case .test: showTest = true
        case .forget: setup.forget()
        case nil: break
        }
    }
}

/// The steps in iOS's own sharing panel.
enum SharePanel {
    static let steps = ["Turn on **Microphone**.", "Choose **Share Entire Screen**.", "Tap outside the panel to close it."].map(SoriBrand.localized)
}

/// Something to say, one idea at a time.
private struct Prompts: View {
    let paused: Bool
    @State private var index = 0
    @Environment(\.accessibilityReduceMotion) private var reduced
    private static let samples = [
        SoriBrand.text("메모에 오늘 일정을 정리해 줘", "Make a note of today’s plans"),
        SoriBrand.text("쿠팡에서 무선 이어폰 찾아 줘", "Find wireless earbuds on Coupang"),
        SoriBrand.text("네이버에서 제주 날씨 알려 줘", "Look up the weather in Jeju")
    ]
    var body: some View {
        Text(verbatim: "“\(Self.samples[index])”")
            .font(.body).foregroundStyle(FlightPalette.detail).lineSpacing(2)
            .id(index).transition(.opacity)
            .frame(maxWidth: .infinity, minHeight: 48, alignment: .top)
            .task(id: paused || reduced) {
                guard !paused, !reduced else { return }
                while (try? await Task.sleep(for: .seconds(7))) != nil {
                    withAnimation(.easeInOut(duration: 0.45)) { index = (index + 1) % Self.samples.count }
                }
            }
    }
}

/// Replies out loud, beside the button that starts a call.
private struct SpeakButton: View {
    @AppStorage(SpeechChoice.speaks) private var speaks = false
    var body: some View {
        Button { speaks.toggle() } label: {
            Image(systemName: speaks ? "speaker.wave.2.fill" : "speaker.slash").contentTransition(.symbolEffect(.replace))
        }
        .buttonStyle(FlightIconButton(filled: true, size: 58))
        .sensoryFeedback(.selection, trigger: speaks)
        .task(id: speaks) { if speaks { BetterVoice.shared.get() } }
        .accessibilityLabel("Speak replies").accessibilityValue(speaks ? "On" : "Off").accessibilityAddTraits(.isToggle)
        .accessibilityIdentifier("flight.speak")
    }
}

enum Maker {
    static let x = URL(string: "https://x.com/pallavmac")!
    static let coffee = URL(string: "https://buymeacoffee.com/pallavag")!
    static let site = URL(string: "https://github.com/wild-builder/mobile-dive")!
}

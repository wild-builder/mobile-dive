// Modified by Wild Builder for the SoriDive interface and sharing consent.
import AVFAudio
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
    @State private var pendingConsent: SoriSharing?
    private var presentation: SoriCallPresentation {
        SoriCallPresentation(model, setup: setup, micDenied: micDenied)
    }
    @FocusState private var writing: Bool
    @State private var micDenied = AVAudioApplication.shared.recordPermission == .denied

    private enum Panel: Identifiable {
        case settings, help, options, router, mind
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
    private var held: Bool { live && model.callHold != .running }
    private var muted: Bool { live && model.microphoneMuted }
    private var interrupted: Bool { idle && model.fault != nil }
    private var level: Double {
        guard !held && !muted else { return 0 }
        return model.level.isFinite ? max(0, min(1, Double(model.level))) : 0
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
        guard live, !held, model.ask == nil, let text = model.lastAnswer, !text.isEmpty else { return nil }
        return text
    }
    private func send() {
        let words = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard live, !held, !words.isEmpty, model.reply(words) else { return }
        draft = ""
        writing = false
    }
    /// Set up, between calls, with nothing to fix.
    private var settled: Bool {
        idle && !interrupted && setup.paired && model.signedIn && !micDenied
    }
    // A retry can start sharing just like the main call button.
    private var showsCallDisclosure: Bool {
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
                   presenting: pendingConsent) { sharing in
                Button(SoriBrand.text("동의하고 계속", "Agree and continue")) {
                    pendingConsent = nil
                    guard canStart, sharing == SoriSharing.current(model.brain) else { return }
                    sharing.approve()
                    model.start()
                }
                Button(SoriBrand.text("취소", "Cancel"), role: .cancel) { pendingConsent = nil }
            } message: { sharing in
                Text(verbatim: sharing.notice)
            }
            .preferredColorScheme(SoriTheme.scheme(appearance))
            .onChange(of: model.phase) { before, after in
                if before == .live && after == .stopping { ended = true }
                if after != .idle && after != .stopping { ended = false }
                if after != .live { draft = ""; writing = false }
            }
            .onChange(of: held) { _, suspended in
                // A pending reply must never be sent to a resumed session.
                if suspended { draft = ""; writing = false }
            }
            .task(id: ended && idle) {
                guard ended && idle else { return }
                do { try await Task.sleep(for: .seconds(2.4)) } catch { return }
                ended = false
            }
    }

    private var routed: some View {
        following
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.protectedDataWillBecomeUnavailableNotification)) { _ in
                pendingConsent = nil
                draft = ""
                writing = false
            }
            .onChange(of: CallRequest.shared.asked != nil && scene == .active, initial: true) { _, waiting in
                if waiting, let action = CallRequest.shared.take() { Task { await pressed(action) } }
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
                if guided {
                    FlightGuide(
                        model: model, device: setup,
                        finish: {
                            pendingCheck = false
                            model.dismissError()
                            completedSetup = true
                        }, test: { showTest = true }, router: { sheet = .router }, more: { sheet = .options })
                } else {
                    if let step = presentation.startStep {
                        startProgress(step)
                            .padding(.horizontal, 24).padding(.top, 14)
                            .frame(maxWidth: 520)
                    }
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
                    if held {
                        Image(systemName: model.callHold == .locked ? "lock.fill" : "pause.circle.fill")
                        Text(verbatim: SoriBrand.text("대기 중", "On hold"))
                    } else {
                        Image(systemName: muted ? "mic.slash.fill" : "rectangle.inset.filled.and.person.filled")
                        Text(verbatim: SoriBrand.text("공유 중", "Sharing"))
                    }
                    if live { Text(verbatim: elapsed).monospacedDigit() }
                }
                .font(.subheadline.weight(.semibold)).foregroundStyle(held ? FlightPalette.warning : FlightPalette.stop)
                .lineLimit(1).minimumScaleFactor(0.72)
                .accessibilityElement(children: .combine)
                .accessibilityValue(microphoneStatus)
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

    private var microphoneStatus: String {
        if held { return SoriBrand.text("전송 일시 정지", "Transmission paused") }
        if muted { return SoriBrand.text("마이크 음소거", "Microphone muted") }
        guard live else { return "" }
        return SoriBrand.text("마이크 입력 레벨 \(Int(level * 100))%", "Microphone input level \(Int(level * 100))%")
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
    private var sharing: Bool { !held && (model.phase == .sharing || !model.todo.isEmpty) }

    private func startProgress(_ step: SoriCallPresentation.StartStep) -> some View {
        let total = SoriCallPresentation.StartStep.allCases.count
        return VStack(spacing: 9) {
            HStack(alignment: .firstTextBaseline) {
                Text(verbatim: step.name).font(.subheadline.weight(.semibold)).foregroundStyle(FlightPalette.accent)
                Spacer(minLength: 8)
                Text(verbatim: "\(step.rawValue) / \(total)").font(.subheadline.monospacedDigit()).foregroundStyle(FlightPalette.detail)
            }
            HStack(spacing: 5) {
                ForEach(1...total, id: \.self) { index in
                    Capsule().fill(index <= step.rawValue ? FlightPalette.accent : FlightPalette.line).frame(height: 4)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: step.name))
        .accessibilityValue(Text(verbatim: SoriBrand.text("총 \(total)단계 중 \(step.rawValue)단계", "Step \(step.rawValue) of \(total)")))
        .accessibilityIdentifier("flight.startProgress")
    }

    @ViewBuilder private func stage(airy: Bool) -> some View {
        let state = presentation
        VStack(spacing: 0) {
            if sharing {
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
                    SoriWave(mood: state.mood, level: level, paused: paused || held || muted, symbol: state.symbol)
                        .frame(height: compact ? 140 : 258)
                        .padding(.horizontal, -24).padding(.bottom, compact ? 4 : 20)
                }
                message(state)
                if typeSize.isAccessibilitySize && showsCallDisclosure {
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
            } else if let ask = model.ask, live, !held {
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
        if live {
            if held {
                resumeAction
            } else {
                if model.ask != nil {
                    let choices = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 10))
                    choices {
                        Button("Don’t Allow") { model.allow(false) }.buttonStyle(FlightButton(.quiet)).accessibilityIdentifier("flight.deny")
                        Button("Allow") { model.allow(true) }.buttonStyle(FlightButton()).accessibilityIdentifier("flight.allow")
                    }
                } else if presentation.mood != .recovering { answering }
                voiceControls
            }
            stopButton
        } else if !idle {
            primary(presentation.startStep == nil ? "Cancel" : "Cancel Start", id: "stop", tone: .quiet) {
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
            HStack(spacing: 12) {
                Button(action: startWithConsent) {
                    if typeSize.isAccessibilitySize {
                        Text(interrupted ? "Try again" : "Start call")
                    } else {
                        Label(interrupted ? "Try again" : "Start call", systemImage: interrupted ? "arrow.clockwise" : "waveform")
                    }
                }
                .buttonStyle(FlightButton()).accessibilityIdentifier("flight.start")
                if !interrupted { SpeakButton() }
            }
        }
    }
    @ViewBuilder private var voiceControls: some View {
        if model.canMuteCall || model.canPauseCall {
            let layout = typeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 10))
            layout {
                if model.canMuteCall {
                    // Match the rendered button even if an Activity command arrived mid-tap.
                    let requestedMute = !muted
                    Button {
                        model.setMicrophoneMuted(requestedMute)
                    } label: {
                        Label {
                            Text(verbatim: muted ? SoriBrand.text("음소거 해제", "Unmute") : SoriBrand.text("음소거", "Mute"))
                        } icon: {
                            Image(systemName: muted ? "mic.slash.fill" : "mic.fill")
                                .contentTransition(.symbolEffect(.replace))
                        }
                        .foregroundStyle(muted ? FlightPalette.stop : FlightPalette.ink)
                    }
                    .buttonStyle(FlightButton(.quiet))
                    .sensoryFeedback(.selection, trigger: muted)
                    .accessibilityValue(muted ? SoriBrand.text("마이크 음소거", "Microphone muted") : SoriBrand.text("마이크 켜짐", "Microphone on"))
                    .accessibilityHint(SoriBrand.text("음소거 중에도 화면 공유와 기기 조작은 계속됩니다.", "Screen sharing and phone control continue while muted."))
                    .accessibilityIdentifier("flight.mute")
                }
                if model.canPauseCall {
                    Button(action: model.pauseCall) {
                        Label(SoriBrand.text("일시 정지", "Pause"), systemImage: "pause.fill")
                    }
                    .buttonStyle(FlightButton(.quiet))
                    .accessibilityHint(SoriBrand.text("화면과 음성 전송, 기기 조작을 멈춥니다.", "Pause screen and voice transmission and phone control."))
                    .accessibilityIdentifier("flight.pause")
                }
            }
        }
    }

    @ViewBuilder private var resumeAction: some View {
        switch model.callHold {
        case .manual, .needsSharing:
            let displayed = model.callHold
            let approval = displayed == .needsSharing
            Button {
                guard model.callHold == displayed else { return }
                model.resumeCall()
            } label: {
                Label(approval ? SoriBrand.text("다시 승인하고 재개", "Approve sharing to resume") : SoriBrand.text("통화 재개", "Resume call"),
                      systemImage: approval ? "rectangle.on.rectangle" : "play.fill")
            }
            .buttonStyle(FlightButton())
            .accessibilityIdentifier(approval ? "flight.reshare" : "flight.resume")
        case .recovering:
            ProgressView().tint(FlightPalette.accent)
                .accessibilityLabel(SoriBrand.text("복구 중", "Recovering"))
        case .running, .locked:
            EmptyView()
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
        if showsCallDisclosure {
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

    private var canStart: Bool {
        !paused && !guided && idle && model.signedIn && UIApplication.shared.isProtectedDataAvailable
    }
    private func startWithConsent() {
        guard canStart, pendingConsent == nil else { return }
        let sharing = SoriSharing.current(model.brain)
        if sharing.permitted() { model.start() } else { pendingConsent = sharing }
    }

    /// Control Center, the Action button or Siri. Unfinished setup just stays on screen.
    private func pressed(_ action: CallRequest.Action) async {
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
        startWithConsent()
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

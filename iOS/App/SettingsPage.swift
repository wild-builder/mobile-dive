// Modified by Wild Builder for SoriDive settings and sharing consent withdrawal.
import AVFAudio
import SwiftUI
import UserNotifications

/// What to do once the page has closed. Setup needs the screen to itself.
enum SettingsStep { case signIn, router, pair, test, check, guide, forget }

/// How answers sound. Kept on this phone.
enum SpeechChoice {
    static let speaks = "flight.speaks", better = "flight.betterVoice", listens = "flight.listensWhileSpeaking"
    static var aloud: Bool { UserDefaults.standard.bool(forKey: speaks) }
    /// The microphone stays open while Mobile Dive speaks.
    static var open: Bool { UserDefaults.standard.object(forKey: listens) as? Bool ?? true }
}

struct SettingsPage: View {
    let paired: Bool
    let signedIn: Bool
    let canSignIn: Bool
    let brain: Brain
    let use: (Brain) -> Void
    let go: (SettingsStep) -> Void
    let signOut: () -> Void
    let close: () -> Void
    let withdraw: () -> Void
    @Environment(\.scenePhase) private var scene
    @State private var microphone = AVAudioApplication.shared.recordPermission
    @State private var alerts: UNAuthorizationStatus?
    @State private var leaving = false
    @AppStorage(SpeechChoice.speaks) private var speaks = false
    @AppStorage(SpeechChoice.listens) private var listens = true
    /// iOS hasn't asked yet, or hasn't said.
    private var unknown: Bool { alerts == nil || alerts == .notDetermined }
    private var muted: Bool { microphone == .denied }
    private var silent: Bool { !unknown && alerts != .authorized }

    @AppStorage(SoriHold.preference) private var pauseMinutes = 5
    @AppStorage("sori.appearance") private var appearance = "system"
    @AppStorage("sori.animations") private var animations = true

    var body: some View {
        FlightPage(title: "Settings", large: true, close: close) {
            pending
            account
            speech
            FlightSection(title: "Connection") {
                NavigationLink { ConnectionPage(paired: paired, go: go) } label: {
                    FlightRow(title: "iPhone and VPN", icon: "antenna.radiowaves.left.and.right") {
                        RowArrow(value: paired ? "Paired" : "Not paired")
                    }
                }
                .buttonStyle(RowButton()).accessibilityIdentifier("settings.connection")
                NavigationLink { SoriPrivacy(withdraw: withdraw) } label: {
                    FlightRow(title: "Privacy", icon: "hand.raised") { RowArrow() }
                }
                .buttonStyle(RowButton()).accessibilityIdentifier("settings.privacy")
            }
            FlightSection(title: "Quick start") {
                ForEach(StartWay.allCases) { way in
                    NavigationLink { StartWayPage(way: way) } label: { FlightRow(title: way.name, icon: way.icon) { RowArrow() } }
                        .buttonStyle(RowButton()).accessibilityIdentifier("flight.start." + way.rawValue)
                }
            }
            FlightSection(title: "Appearance") {
                FlightRow(title: "Theme", icon: "circle.lefthalf.filled") {
                    Picker("Theme", selection: $appearance) {
                        Text("System").tag("system")
                        Text("Light").tag("light")
                        Text("Dark").tag("dark")
                    }
                    .labelsHidden().pickerStyle(.menu).tint(FlightPalette.accent).accessibilityIdentifier("settings.appearance")
                }
                Switch(title: "Voice animation", icon: "waveform", on: $animations)
                    .accessibilityIdentifier("settings.animations")
            }
            FlightSection(title: "Help and about") {
                NavigationLink { GuideContents() } label: {
                    FlightRow(title: "Voice commands and help", icon: "questionmark.circle") { RowArrow() }
                }
                .buttonStyle(RowButton()).accessibilityIdentifier("settings.help")
                Outside(title: "Fix a problem", icon: "wrench.and.screwdriver", link: FlightFault.guide)
                NavigationLink { AboutSoriDive() } label: {
                    FlightRow(title: "About SoriDive", icon: "info.circle") { RowArrow(value: "\(Bundle.main.version)") }
                }
                .buttonStyle(RowButton()).accessibilityIdentifier("settings.about")
            }
        }
        .task(id: scene) {
            guard scene == .active else { return }
            microphone = AVAudioApplication.shared.recordPermission
            alerts = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
        }
    }

    @ViewBuilder private var pending: some View {
        if !paired || !signedIn || muted || silent {
            FlightSection(title: "To do") {
                if !paired { Fix(title: "Pair this iPhone", icon: "iphone", id: "settings.pair") { go(.pair) } }
                if !signedIn {
                    Fix(title: brain == .phone ? "Get the AI ready" : "Connect \(brain.account)",
                        icon: brain == .phone ? "iphone" : "person", id: "account") {
                        go(canSignIn ? .signIn : paired ? .guide : .pair)
                    }
                }
                if muted { Fix(title: "Turn on the microphone", icon: "mic", leaves: true, id: "settings.mic", action: AppSettings.open) }
                if silent {
                    Fix(title: "Turn on notifications", note: "Optional. Receive questions while using another app.",
                        icon: "bell", leaves: true, id: "notifications", action: AppSettings.notifications)
                }
            }
        }
    }

    private var account: some View {
        FlightSection(title: "AI and account") {
            NavigationLink { YourAIPage(brain: brain, use: use) } label: {
                FlightRow(title: "Your AI", icon: "sparkles") {
                    RowArrow(value: brain == .phone ? "Local" : "\(brain.title)")
                }
            }
            .buttonStyle(RowButton()).accessibilityIdentifier("settings.brain")
            if signedIn, brain != .phone {
                Button { leaving = true } label: {
                    FlightRow(title: "\(brain.account) account", icon: "person.crop.circle") {
                        Text("Sign out").font(.subheadline).foregroundStyle(FlightPalette.detail)
                    }
                }
                .buttonStyle(RowButton()).accessibilityIdentifier("flight.logout")
                .confirmationDialog("Sign out of \(brain.account)?", isPresented: $leaving, titleVisibility: .visible) {
                    Button("Sign out", role: .destructive, action: signOut)
                }
            }
        }
    }

    private var speech: some View {
        FlightSection(title: "Voice and input") {
            Switch(title: "Speak replies", icon: "speaker.wave.2", on: $speaks).accessibilityIdentifier("flight.speak")
            if speaks { Switch(title: "Listen while speaking", icon: "ear", on: $listens) }
            KeyboardChoice()
            NavigationLink { SoriTypingPage() } label: {
                FlightRow(title: "Korean typing diagnostics", icon: "gauge.with.dots.needle.50percent") { RowArrow() }
            }
            .buttonStyle(RowButton()).accessibilityIdentifier("settings.typingDiagnostics")
            if brain == .skydive {
                FlightRow(title: "Pause limit", note: "End the call if it stays paused this long.", icon: "timer") {
                    Picker("Pause limit", selection: $pauseMinutes) {
                        ForEach([1, 3, 5, 10], id: \.self) { minutes in
                            Text(verbatim: SoriBrand.text("\(minutes)분", "\(minutes) min")).tag(minutes)
                        }
                    }
                    .labelsHidden().pickerStyle(.menu).tint(FlightPalette.accent)
                    .accessibilityIdentifier("settings.pauseMinutes")
                }
            }
        }
        .task(id: speaks) { if speaks { BetterVoice.shared.get() } }
    }
}

private struct AboutSoriDive: View {
    var body: some View {
        ChoicePage(title: "About SoriDive") {
            VStack(spacing: 8) {
                SoriMark().frame(width: 50, height: 50).foregroundStyle(FlightPalette.accent)
                Text(verbatim: SoriBrand.name).font(.title.weight(.semibold))
                Text(verbatim: "Wild Builder · \(Bundle.main.version)").font(.subheadline).foregroundStyle(FlightPalette.detail)
            }
            .frame(maxWidth: .infinity).padding(.vertical, 8)
            FlightSection(footer: "SoriDive is an independent app from Wild Builder. It is not affiliated with Apple or OpenAI.") {
                ShareLink(item: Maker.site) {
                    FlightRow(title: "Share SoriDive", icon: "square.and.arrow.up") { RowArrow(leaves: true) }
                }
                .buttonStyle(RowButton()).accessibilityIdentifier("flight.share")
                Outside(title: "SoriDive on GitHub", icon: "chevron.left.forwardslash.chevron.right", link: Maker.site)

            }
            FlightSection(title: "Open source and credits", footer: "Based on Mobile Dive by PallavAg. See the original project and licenses for the work behind SoriDive.") {
                Outside(title: "Mobile Dive · PallavAg", icon: "chevron.left.forwardslash.chevron.right", link: URL(string: "https://github.com/PallavAg/mobile-dive")!)
                Outside(title: "Licenses and notices", icon: "doc.text", link: Maker.site.appendingPathComponent("blob/wild/NOTICE"))
                Outside(title: "@pallavmac on X", icon: "at", link: Maker.x).accessibilityIdentifier("flight.x")
                Outside(title: "Support the original author", icon: "cup.and.saucer", link: Maker.coffee).accessibilityIdentifier("flight.coffee")
            }
        }
    }
}

/// Something the owner still has to do, one tap away.
private struct Fix: View {
    let title: LocalizedStringKey
    var note: LocalizedStringKey?
    let icon: String
    var leaves = false
    let id: String
    let action: () -> Void
    var body: some View {
        Button(action: action) { FlightRow(title: title, note: note, icon: icon) { RowArrow(leaves: leaves) } }
            .buttonStyle(RowButton()).accessibilityIdentifier("flight." + id)
    }
}

/// The link between Mobile Dive and this iPhone, and what to try when it fails.
struct ConnectionPage: View {
    let paired: Bool
    let go: (SettingsStep) -> Void
    @State private var removing = false
    @AppStorage(ControlVPN.key) private var switchVPN = ControlVPN.defaultValue
    var body: some View {
        ChoicePage(title: "Connection") {
            FlightSection(footer: paired ? "Checks use a local VPN, which may disconnect yours." : nil) {
                if paired {
                    step("Check connection", "checkmark.circle", id: "check", .check)
                    step("Test one tap", "hand.tap", id: "test", .test)
                }
                step("Setup guide", "list.number", id: "guide", .guide)
            }
            FlightSection(footer: "For calls that start outside the app. Off, they fail while another VPN is on.") {
                Switch(title: "Replace another VPN", icon: "network", on: $switchVPN)
            }
            if paired {
                FlightSection(footer: "Pair again if iOS stops accepting this iPhone.") {
                    step("Pair again", "link", id: "settings.repair", .pair)
                    Button { removing = true } label: { FlightRow(title: "Remove pairing", icon: "trash").foregroundStyle(FlightPalette.stop) }
                        .buttonStyle(RowButton()).accessibilityIdentifier("flight.forget")
                        .confirmationDialog("Remove the pairing and local VPN?", isPresented: $removing, titleVisibility: .visible) {
                            Button("Remove pairing", role: .destructive) { go(.forget) }
                        } message: {
                            Text("To control this iPhone again, pair it in SoriDive.")
                        }
                }
            }
        }
    }
    private func step(_ title: LocalizedStringKey, _ icon: String, id: String, _ step: SettingsStep) -> some View {
        Button { go(step) } label: { FlightRow(title: title, icon: icon) { RowArrow() } }
            .buttonStyle(RowButton()).accessibilityIdentifier("flight." + id)
    }
}

private struct KeyboardChoice: View {
    @AppStorage(TypingLayout.preference) private var selected = TypingLayout.initialID
    var body: some View {
        NavigationLink { KeyboardPage(selected: $selected) } label: {
            FlightRow(title: "Keyboard", icon: "keyboard") { RowArrow(value: LocalizedStringKey(TypingLayout.selected(selected).displayName)) }
        }
        .buttonStyle(RowButton()).accessibilityIdentifier("flight.keyboard")
    }
}

private extension TypingLayout {
    var displayName: String {
        if id == Self.korean.id { return String(localized: "Korean · Standard 2-set") }
        return id == Self.screen.id ? String(localized: "On-screen keyboard") : name
    }
}

extension SoriInputIssue {
    var guidance: LocalizedStringKey {
        switch self {
        case .noKeyboard: "Tap the text field and make sure the keyboard is visible."
        case .wrongLayout: "Hold your iPhone upright and switch to the full-width Korean Standard keyboard."
        case .interrupted: "Typing stopped partway through. Check the draft before continuing."
        case .length: "This is too long for one request. Try a shorter sentence."
        case .characters: "The keyboard cannot type some of these characters. Check the symbols and try again."
        case .destination: "The active app changed or could not be verified. Check the text field."
        case .duplicate: "A repeated request was stopped. Check the draft."
        case .singleLine: "Use a single line of text without a line break."
        case .unconfirmed: "The result could not be verified. Check the draft before trying again."
        }
    }
}

struct KeyboardPage: View {
    @Binding var selected: String
    @AppStorage(TypingLayout.pastePreference) private var allowsPaste = false
    @State private var query = ""
    @State private var searching = false
    @Environment(\.dismiss) private var dismiss
    private var showKorean: Bool {
        query.isEmpty || "한국어 한글 표준 두벌식 Korean Standard 2-set ko-2set".localizedStandardContains(query)
    }
    private var found: [TypingLayout] {
        TypingLayout.layouts.filter { query.isEmpty || $0.name.localizedStandardContains(query) || $0.id.hasPrefix(query.lowercased()) }
    }
    var body: some View {
        List {
            if showKorean {
                Section {
                    choice(.korean)
                } header: {
                    Text("Skydive")
                } footer: {
                    if selected != TypingLayout.korean.id && TypingLayout.selected(selected).handlesHangul {
                        Text("With a US layout, Skydive types Korean on the full-width Korean Standard screen keyboard without pasting. Other text keeps your selected layout.")
                    } else {
                        Text("Use the full-width Korean Standard keyboard in portrait. Skydive combines Hangul and switches between Korean and English automatically.")
                    }
                }
                if TypingLayout.selected(selected).handlesHangul && query.isEmpty {
                    if let issue = SoriInputIssue.last {
                        Section("Last typing issue") {
                            Label(issue.guidance, systemImage: "exclamationmark.circle")
                                .font(.subheadline).foregroundStyle(FlightPalette.warning)
                                .listRowBackground(FlightPalette.surface)
                        }
                    }
                }
                if selected == TypingLayout.korean.id && query.isEmpty {
                    Section {
                        Toggle("Allow pasting for Korean text", isOn: $allowsPaste)
                            .tint(FlightPalette.accent)
                            .accessibilityIdentifier("keyboard.korean.paste")
                            .listRowBackground(FlightPalette.surface)
                    } footer: {
                        Text("Only in Notes, KakaoTalk and ChatGPT, for long lines or unsupported characters. This replaces your clipboard and may sync to other Apple devices. iOS may ask for permission.")
                    }
                }
            }
            if query.isEmpty {
                Section { choice(.screen) } footer: { Text("Taps the keys you see. Slower, but works in any language.") }
            }
            let matches = found
            if !matches.isEmpty {
                Section("Match your iPhone’s keyboard") { ForEach(matches) { choice($0) } }
            }
        }
        .listStyle(.insetGrouped).scrollContentBackground(.hidden).background { FlightPalette.ground.ignoresSafeArea() }
        .navigationTitle("Keyboard").navigationBarTitleDisplayMode(.inline)
        .searchable(text: $query, isPresented: $searching, prompt: "Find a layout")
    }
    private func choice(_ layout: TypingLayout) -> some View {
        Button {
            if layout.id == TypingLayout.korean.id {
                // Reveal the separate opt-in without leaving the page.
                selected = layout.id
                query = ""
                searching = false
            } else {
                allowsPaste = false
                selected = layout.id
                dismiss()
            }
        } label: {
            HStack {
                Text(verbatim: layout.displayName)
                Spacer()
                if layout.id == selected {
                    Image(systemName: "checkmark").font(.body.weight(.semibold))
                        .foregroundStyle(FlightPalette.accent).accessibilityHidden(true)
                }
            }
            .contentShape(Rectangle())
        }
        .listRowBackground(FlightPalette.surface).listRowSeparatorTint(FlightPalette.line)
        .accessibilityAddTraits(layout.id == selected ? .isSelected : [])
    }
}

struct Switch: View {
    let title: LocalizedStringKey
    var note: LocalizedStringKey?
    var icon: String?
    @Binding var on: Bool
    var body: some View {
        Toggle(isOn: $on) {
            FlightRow(title: title, note: note, icon: icon)
        }
        .tint(FlightPalette.accent)
        .padding(.trailing, 18)
        .frame(minHeight: 54)
    }
}

private struct Outside: View {
    let title: LocalizedStringKey
    let icon: String
    let link: URL
    var body: some View {
        Link(destination: link) { FlightRow(title: title, icon: icon) { RowArrow(leaves: true) } }.buttonStyle(RowButton())
    }
}

private extension Bundle {
    var version: String {
        let read = { (key: String) in self.object(forInfoDictionaryKey: key) as? String ?? "" }
        return "\(read("CFBundleShortVersionString")) (\(read("CFBundleVersion")))"
    }
}

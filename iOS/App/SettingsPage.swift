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
            NavigationLink { KoreanInputGuide() } label: {
                FlightRow(title: "Automatic Korean input", icon: "character.cursor.ibeam") { RowArrow() }
            }
            .buttonStyle(RowButton()).accessibilityIdentifier("settings.korean")
            KeyboardChoice()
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
                NavigationLink { SoriPrivacy() } label: {
                    FlightRow(title: "Privacy", icon: "hand.raised") { RowArrow() }
                }
                .buttonStyle(RowButton()).accessibilityIdentifier("settings.privacy")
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

private struct SoriPrivacy: View {
    var body: some View {
        ChoicePage(title: "Privacy") {
            FlightTitle(title: String(localized: "Who can see your screen?"),
                        words: String(localized: "Sharing includes other apps and notifications. End the call before opening anything private."))
            FlightSection {
                FlightRow(title: "Skydive", note: "OpenAI receives your screen and voice.", icon: "waveform")
                FlightRow(title: "OpenRouter", note: "ElevenLabs receives your voice. Your chosen model provider receives your screen.", icon: "network")
                FlightRow(title: "Local", note: "Your screen and voice stay on this iPhone.", icon: "iphone")
            }
            FlightSection {
                FlightRow(title: "Korean input", note: "Pasting replaces the clipboard and may sync with your other Apple devices.", icon: "doc.on.clipboard")
                FlightRow(title: "Diagnostics", note: "Review reports before copying or sharing them. Local AI reports can include what you said.", icon: "doc.text.magnifyingglass")
                Outside(title: "Mobile Dive privacy information", icon: "hand.raised", link: URL(string: "https://skydiveios.com/privacy")!)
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
    @AppStorage(CellularShortcut.preferenceKey) private var automaticCellular = true
    var body: some View {
        ChoicePage(title: "Connection") {
            FlightSection(footer: paired ? "Checks use a local VPN, which may disconnect yours." : nil) {
                if paired {
                    step("Check connection", "checkmark.circle", id: "check", .check)
                    step("Test one tap", "hand.tap", id: "test", .test)
                }
                step("Setup guide", "list.number", id: "guide", .guide)
            }
            FlightSection(footer: LocalizedStringKey(SoriBrand.text(
                "‘소리다이브 외출 통화’ 단축어를 한 번 추가하세요. ‘통화 시작’을 누르면 단축어 앱이 잠시 열릴 수 있어요. 필요할 때만 셀룰러 데이터를 껐다 켜요. 실행을 중단했다면 데이터가 켜져 있는지 확인하세요.",
                "Add the “소리다이브 외출 통화” shortcut once. When you tap Start call, Shortcuts may briefly open. It turns cellular data off and back on only when needed. If you interrupt it, check that data is on."
            ))) {
                Switch(title: LocalizedStringKey(SoriBrand.text("셀룰러 자동 연결", "Auto-connect on cellular")),
                       note: LocalizedStringKey(SoriBrand.text("Wi-Fi에서는 단축어를 건너뛰어요.", "Wi-Fi calls skip the shortcut.")),
                       icon: "cellularbars", on: $automaticCellular)
                    .accessibilityIdentifier("settings.automaticCellular")
                CellularShortcutExport()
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
    @AppStorage(TypingLayout.preference) private var selected = TypingLayout.defaultID
    var body: some View {
        NavigationLink { KeyboardPage(selected: $selected) } label: {
            FlightRow(title: "Keyboard", icon: "keyboard") { RowArrow(value: LocalizedStringKey(TypingLayout.selected(selected).displayName)) }
        }
        .buttonStyle(RowButton()).accessibilityIdentifier("flight.keyboard")
    }
}

private extension TypingLayout {
    var displayName: String {
        id == Self.screen.id ? String(localized: "On-screen keyboard") : name
    }
}

struct KeyboardPage: View {
    @Binding var selected: String
    @State private var query = ""
    @Environment(\.dismiss) private var dismiss
    private var found: [TypingLayout] {
        TypingLayout.layouts.filter { query.isEmpty || $0.name.localizedStandardContains(query) || $0.id.hasPrefix(query.lowercased()) }
    }
    var body: some View {
        List {
            if query.isEmpty {
                Section { choice(.screen) } footer: { Text("Taps keys visible on the screen. Skydive handles Korean separately.") }
            }
            Section("Match your iPhone’s keyboard") { ForEach(found) { choice($0) } }
        }
        .listStyle(.insetGrouped).scrollContentBackground(.hidden).background { FlightPalette.ground.ignoresSafeArea() }
        .navigationTitle("Keyboard").navigationBarTitleDisplayMode(.inline)
        .searchable(text: $query, prompt: "Find a layout")
    }
    private func choice(_ layout: TypingLayout) -> some View {
        Button {
            selected = layout.id
            dismiss()
        } label: {
            HStack {
                Text(verbatim: layout.displayName)
                Spacer()
                if layout.id == selected { Image(systemName: "checkmark").font(.body.weight(.semibold)) }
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

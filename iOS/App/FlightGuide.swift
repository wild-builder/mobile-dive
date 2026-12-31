// Modified by Wild Builder for SoriDive presentation and localization.
import SwiftUI
import UIKit

/// Each screen follows a real setup milestone. Only the owner can approve
/// pairing, the local VPN, installation or account access.
struct FlightGuide: View {
    @ObservedObject var model: FlightLive
    @ObservedObject var device: FlightModel
    let finish: () -> Void
    let test: () -> Void
    /// Opens the page about OpenRouter, once it was picked.
    let router: () -> Void
    /// Lists the ways to do without ChatGPT.
    let more: () -> Void
    private let mind = PhoneMind.shared
    @Environment(\.accessibilityReduceMotion) private var reduced
    @AppStorage("sori.animations") private var animations = true
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.scenePhase) private var scene
    @State private var showingDetails = false
    @State private var recheck = false
    private var busy: Bool { device.pairing || device.busy || model.phase != .idle || model.signingIn }
    private var repair: Bool { model.needsPairing || device.repairSuggested }
    /// The latest failure from pairing, the tap test or the connection check.
    private var fault: FlightFault? { busy ? nil : device.fault ?? model.fault }
    private var report: String { device.fault != nil ? device.report : model.report }
    private var offer: Bool { model.supportStep == .offer && !busy && fault == nil }
    private var verified: Bool { !repair && model.readyForLogin && !busy && fault == nil }
    private var complete: Bool { verified && model.signedIn }
    private var step: Int { !device.paired || device.pairing || repair ? 1 : (verified || model.signingIn ? 3 : 2) }
    private var fresh: Bool { !device.paired && !busy && fault == nil }

    /// One screen: what is going on, and what to do about it.
    private struct Page: Equatable {
        var title: String
        var words = ""
        var steps = [String]()
        var now: Int?
        var note = ""
    }
    private var page: Page {
        if device.pairing && device.listed {
            return Page(title: String(localized: "Approve in Settings"), steps: Pairing.steps, now: nil)
        }
        if device.pairing || device.busy { return Page(title: SoriBrand.localized(device.title), words: SoriBrand.localized(device.info)) }
        if let fault { return Page(title: SoriFault.title(fault), words: SoriFault.message(fault), steps: SoriFault.steps(fault)) }
        if repair && !busy {
            return Page(title: String(localized: "Pair this iPhone again"), words: String(localized: "iOS no longer accepts the saved pairing. You stay signed in."), steps: [String(localized: "Tap **Pair again**.")] + Pairing.steps)
        }
        if model.signingIn { return Page(title: String(localized: "Finish signing in"), words: String(localized: "Approve in the browser, then come back here.")) }
        if model.supportStep.busy { return Page(title: String(localized: "Preparing your iPhone"), words: String(localized: "Keep SoriDive open. This happens once.")) }
        if busy {
            if !model.todo.isEmpty {
                // The last step always turns the network on again.
                let online = model.todoNow == model.todo.count - 1
                return Page(title: online ? String(localized: "Go back online") : String(localized: "Go offline for a moment"), words: online ? "" : String(localized: "iOS can’t open its controls on cellular alone."), steps: model.todo.map(SoriBrand.localized), now: model.todoNow)
            }
            return Page(title: String(localized: "Checking your iPhone"), words: String(localized: "If iOS asks to add a VPN, tap Allow and enter your passcode."), note: SoriBrand.localized(model.status))
        }
        if fresh {
            return Page(title: device.title.isEmpty ? String(localized: "Your iPhone,\nby voice") : SoriBrand.localized(device.title),
                words: device.info.isEmpty ? String(localized: "Say what you need. Skydive opens apps, taps and types for you.") : SoriBrand.localized(device.info),
                steps: [String(localized: "**Pair.** Approve SoriDive in Settings."), String(localized: "**Check.** Make sure it can tap and type."), String(localized: "**Connect.** Sign in with ChatGPT.")], now: 0,
                note: String(localized: "You need Wi-Fi. The pairing stays on this iPhone."))
        }
        if offer {
            return Page(title: String(localized: "One small download"), words: String(localized: "Apple’s control files let Skydive tap, type and switch apps. iOS needs them once."),
                note: String(localized: "20.5 MB from GitHub or jsDelivr. Apple gets device details to approve them."))
        }
        if complete { return Page(title: String(localized: "You’re all set"), words: String(localized: "Start a call, share your screen and say what you need."), note: String(localized: "iOS asks for your screen and microphone every time.")) }
        if verified {
            if model.brain == .phone { return local }
            return model.brain.routed
                ? Page(title: String(localized: "Connect OpenRouter"), words: String(localized: "Your iPhone is ready. Connect the account that runs your own models."))
                : Page(title: String(localized: "Connect ChatGPT"), words: String(localized: "Your iPhone is ready. Use a ChatGPT account with Skydive access."),
                    note: String(localized: "Independent app. Sign-in may say Codex."))
        }
        return Page(title: String(localized: "Check your iPhone"), words: String(localized: "Make sure Skydive can tap and type here."),
            steps: [String(localized: "Tap **Check connection**."), String(localized: "If iOS asks to add a VPN, tap **Allow** and enter your passcode."), String(localized: "Keep SoriDive open until it’s done.")],
            note: String(localized: "The local VPN may disconnect yours. Setup may download 20.5 MB and send device details to Apple."))
    }

    /// Everything about getting the AI on this iPhone, on the page itself.
    private var local: Page {
        let wait = mind.held ? String(localized: "This happens once. You can use other apps meanwhile.") : String(localized: "This happens once. Keep SoriDive open.")
        return switch mind.state {
        case .downloading: Page(title: String(localized: "Downloading the AI"), words: wait)
        case .preparing: Page(title: String(localized: "Fitting it to your iPhone"), words: wait)
        case .failed(let why): Page(title: mind.jammed ? String(localized: "The AI didn’t open") : String(localized: "That didn’t work"), words: localFailure(why))
        default: PhoneMind.here
            ? Page(title: String(localized: "Set up the AI"), words: String(localized: "iOS fits it to this iPhone, once. It takes about \(PhoneMind.minutes) minutes."))
            : Page(title: String(localized: "Get the AI"), words: String(localized: "\(PhoneMind.size) GB from GitHub, best on Wi-Fi. Then about \(PhoneMind.minutes) minutes of setup, once."))
        }
    }
    private var fetching: Bool { verified && model.brain == .phone && !model.signedIn }

    var body: some View {
        let page = page
        VStack(spacing: 0) {
            SetupBar(step: step, finished: complete, alternative: model.brain.own).padding(.horizontal, 24).padding(.top, 14)
            Group {
                if fresh || complete {
                    // The first and the last page. Without the room they scroll.
                    ViewThatFits(in: .vertical) {
                        hero(page, waveHeight: 160)
                        hero(page, waveHeight: 104)
                        ScrollView { hero(page) }.scrollBounceBehavior(.basedOnSize).fadesBelow()
                    }
                    .frame(maxHeight: .infinity)
                } else {
                    ScrollView { details(page) }.scrollBounceBehavior(.basedOnSize).fadesBelow()
                }
            }
            .id(page.title)
            .transition(.opacity)
            VStack(spacing: 8) {
                if busy && !model.supportStep.busy && page.now == nil || device.listed { waiting(page) }
                mainButton
                smaller.buttonStyle(FlightTextButton())
                if !type.isAccessibilitySize { footer(page.note) }
            }
            .frame(maxWidth: 480).padding(.horizontal, 22).padding(.top, 10).padding(.bottom, 14)
        }
        .animation(reduced || !animations ? nil : .smooth(duration: 0.3), value: page.title)
        .sheet(
            isPresented: $showingDetails,
            onDismiss: {
                defer { recheck = false }
                if recheck && offer && scene == .active { model.checkConnection() }
            }
        ) {
            FlightPage(title: "The download", id: "flight.details.done", close: { showingDetails = false }) {
                FlightSection {
                    FlightRow(title: "What it is", note: "Apple’s Developer Disk Image. Use it only if you’re authorized to use Apple’s developer tools.", icon: "iphone")
                    FlightRow(title: "Where it comes from", note: "The doronz88 mirror on GitHub, or its copy on jsDelivr. Every file is checked against Xcode 27C47.", icon: "arrow.down")
                    FlightRow(title: "What Apple gets", note: "Device identifiers, to approve the files. Never your screen or microphone.", icon: "lock")
                    FlightRow(title: "Your own VPN", note: "It stays on until the download is done.", icon: "network")
                }
                Button("Check again") {
                    recheck = true
                    showingDetails = false
                }
                .buttonStyle(FlightButton(.quiet)).accessibilityIdentifier("flight.recheck")
            }
            .presentationDetents(type.isAccessibilitySize ? [.large] : [.fraction(0.7), .large])
        }
    }

    private func hero(_ page: Page, waveHeight: CGFloat? = nil) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if let waveHeight {
                Spacer(minLength: 20)
                SoriWave(paused: scene != .active || !animations, symbol: complete ? "checkmark" : nil)
                    .frame(maxWidth: .infinity).frame(height: waveHeight)
                Spacer(minLength: 0)
            }
            details(page)
        }
    }
    private func details(_ page: Page) -> some View {
        VStack(alignment: .leading, spacing: 23) {
            FlightTitle(title: page.title, words: page.words)
            if let progress = model.supportStep.progress { preparing(model.checked ? 1 : progress) }
            if fetching { MindProgress() }
            if !page.steps.isEmpty {
                FlightSteps(steps: page.steps, now: page.now)
                    .accessibilityIdentifier(fault == nil ? "flight.steps" : "flight.fault.steps")
            }
            if device.pairing && device.listed { Pairing.Help() }
            if type.isAccessibilitySize { footer(page.note) }
        }
        .frame(maxWidth: 520).frame(maxWidth: .infinity)
        .padding(.horizontal, 24).padding(.top, 26).padding(.bottom, 20)
    }
    private var setupStatus: String {
        switch model.supportStep {
        case .idle, .offer: ""
        case .checking: String(localized: "Looking at what’s installed")
        case .downloading(let part): String(localized: "Downloading, \(min(100, max(0, part)))%")
        case .connecting: String(localized: "Connecting to this iPhone")
        case .signing: String(localized: "Asking Apple to approve")
        case .installing: String(localized: "Installing")
        case .verifying: String(localized: "Checking that it works")
        }
    }

    private func preparing(_ value: Double) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            ProgressView(value: value).progressViewStyle(SetupTrack())
                .accessibilityLabel("Setup progress").accessibilityIdentifier("flight.preparation.progress")
                .animation(reduced || !animations ? nil : .easeOut(duration: 0.23), value: value)
            Text(setupStatus).font(.subheadline).foregroundStyle(FlightPalette.detail)
                .contentTransition(.opacity)
        }
    }
    private func waiting(_ page: Page) -> some View {
        HStack(spacing: 10) {
            ProgressView().tint(FlightPalette.detail)
            Text(device.listed ? String(localized: "Waiting for your approval") : page.note.isEmpty ? String(localized: "One moment") : page.note)
        }
        .font(.subheadline).foregroundStyle(FlightPalette.detail).padding(.bottom, 8).accessibilityElement(children: .combine)
    }
    @ViewBuilder private func footer(_ note: String) -> some View {
        if !note.isEmpty && !busy {
            Text(note).font(.footnote).foregroundStyle(FlightPalette.detail).lineSpacing(2)
                .multilineTextAlignment(type.isAccessibilitySize ? .leading : .center)
                .padding(.horizontal, type.isAccessibilitySize ? 0 : 12).padding(.top, 4).fixedSize(horizontal: false, vertical: true)
        }
    }
    @ViewBuilder private var smaller: some View {
        if let fault {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 22) { choices(fault) }
                VStack(spacing: 0) { choices(fault) }
            }
        } else if repair && !busy {
            Button("Check again", action: check).accessibilityIdentifier("flight.recheck")
        } else if complete {
            Button("Test one tap", action: test).accessibilityIdentifier("flight.guide.tap")
        } else if offer {
            Button("About this download") { showingDetails = true }.accessibilityIdentifier("flight.details")
        } else if verified || fault?.fix == .signIn {
            otherAccount
        }
    }
    @ViewBuilder private func choices(_ fault: FlightFault) -> some View {
        Group {
            if fault.fix == .appSettings {
                Button("Try again") { device.paired ? check() : device.pair() }.accessibilityIdentifier("flight.recheck")
            } else if device.paired && fault.fix != .retry && fault.fix != .prepare {
                Button("Check again", action: check).accessibilityIdentifier("flight.recheck")
            }
            FaultDetailsButton(fault: fault, report: report)
        }
        .lineLimit(1).fixedSize()
    }
    @ViewBuilder private var mainButton: some View {
        if busy {
            if model.supportStep == .installing || model.phase == .stopping {
                Color.clear.frame(height: 58).accessibilityHidden(true)
            } else {
                button("Cancel", "stop", .quiet) {
                    if device.pairing || device.busy {
                        device.stop()
                    } else if model.signingIn {
                        model.cancelSignIn()
                    } else {
                        model.stop()
                    }
                }
            }
        } else if let fault, fault.fix != .none {
            switch fault.fix {
            case .pair: button("Pair again", "repair", action: device.pair)
            case .appSettings: button("Open Settings", "settings.open", action: AppSettings.open)
            case .signIn: account
            case .prepare where model.supportStep == .offer:
                button("Try again", "prepare", action: model.prepareControls)
            default:
                if device.paired { button("Try again", "verify", action: check) }
                else { button("Pair this iPhone", "pair", action: device.pair) }
            }
        } else if repair {
            button("Pair again", "repair", action: device.pair)
        } else if !device.paired {
            button("Pair this iPhone", "pair", action: device.pair)
        } else if offer {
            button("Download and install", "prepare", action: model.prepareControls)
        } else if !verified {
            button("Check connection", "verify", action: check)
        } else if !model.signedIn {
            account
        } else {
            button("Done", "finish", action: finish)
        }
    }
    /// Any of the three is enough.
    @ViewBuilder private var account: some View {
        if model.brain == .phone {
            switch mind.state {
            case .downloading: button("Stop", "mind.stop", .quiet, action: mind.stop)
            case .preparing: EmptyView()
            case .failed: button(mind.jammed ? "Set up again" : "Try again", "connect", action: mind.prepare)
            default: button(PhoneMind.here ? "Set up" : "Download", "connect", action: mind.prepare)
            }
        }
        else if model.brain.routed { button("Connect OpenRouter", "connect", action: router) }
        else { button("Sign in with ChatGPT", "connect") { model.signIn() } }
    }
    @ViewBuilder private var otherAccount: some View {
        if model.brain.own {
            HStack(spacing: 22) {
                Button("Use ChatGPT instead") { model.use(.skydive) }.accessibilityIdentifier("flight.connect.other")
                if fetching, case .failed = mind.state { CopyButton() }
            }
        } else {
            Button("More options", action: more).buttonStyle(FlightButton(.quiet)).accessibilityIdentifier("flight.options")
        }
    }
    private func check() {
        device.repairSuggested = false
        device.dismissFault()
        model.checkConnection()
    }
    private func button(_ label: LocalizedStringKey, _ id: String, _ tone: FlightButton.Tone = .primary, action: @escaping () -> Void) -> some View {
        Button(label, action: action).buttonStyle(FlightButton(tone)).accessibilityIdentifier("flight." + id)
    }
}

/// Everything about approving SoriDive in Settings, for setup and Help.
enum Pairing {
    static let steps = [String(localized: "Open **Settings › Privacy & Security**."), String(localized: "At the bottom, tap **Developer Mode**."), String(localized: "Choose **SoriDive** and approve.")]
    static let missing = String(localized: "Wait 10 seconds with SoriDive open. Then close Settings from the app switcher and open it again.")
    static let restart = String(localized: "Restart, unlock and tap **Turn On**. Then open SoriDive and pair again.")

    struct Help: View {
        var body: some View {
            VStack(alignment: .leading, spacing: 18) {
                line("No Developer Mode?", missing)
                line("Asked to restart?", restart)
            }
            .padding(18).frame(maxWidth: .infinity, alignment: .leading).flightCard()
        }
        private func line(_ title: LocalizedStringKey, _ words: String) -> some View {
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.subheadline.weight(.semibold))
                Text(FlightSteps.styled(words)).font(.subheadline).foregroundStyle(FlightPalette.detail).lineSpacing(2)
            }
            .fixedSize(horizontal: false, vertical: true).accessibilityElement(children: .combine)
        }
    }
}

/// How much of setup is left, at a glance.
private struct SetupBar: View {
    let step: Int
    let finished: Bool
    let alternative: Bool

    private var milestone: LocalizedStringKey {
        if finished { return "Setup complete" }
        switch step {
        case 1: return "Device pairing"
        case 2: return "Control check"
        default: return alternative ? "AI setup" : "ChatGPT account"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(milestone).font(.subheadline.weight(.semibold)).foregroundStyle(FlightPalette.accent)
                Spacer(minLength: 0)
                if finished {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(FlightPalette.good)
                } else {
                    Text(verbatim: "\(step) / 3").font(.subheadline.monospacedDigit()).foregroundStyle(FlightPalette.detail)
                }
            }
            HStack(spacing: 5) {
                ForEach(1...3, id: \.self) { index in
                    Capsule().fill(finished || index <= step ? FlightPalette.accent : FlightPalette.line).frame(height: 4)
                }
            }
        }
        .accessibilityElement(children: .ignore).accessibilityLabel(Text(milestone))
        .accessibilityValue(finished ? Text(verbatim: "") : Text("Step \(step) of 3"))
    }
}

/// Keep a single native progress element. The track itself is decoration.
struct SetupTrack: ProgressViewStyle {
    func makeBody(configuration: Configuration) -> some View {
        Capsule().fill(FlightPalette.line)
            .overlay(alignment: .leading) {
                GeometryReader { track in
                    Capsule().fill(FlightPalette.accent).frame(width: track.size.width * (configuration.fractionCompleted ?? 0))
                }
            }
            .frame(height: 6)
    }
}

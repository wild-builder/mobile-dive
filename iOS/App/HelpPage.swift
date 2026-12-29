import SwiftUI

struct Suggestion: Identifiable {
    let words: String
    var id: String { words }
    static let all = [
        String(localized: "Open Notes and make a packing list"),
        String(localized: "Find a coffee shop near me"),
        String(localized: "Search Coupang for a folding umbrella"),
        String(localized: "Remind me to call Mom at six"),
    ].map(Suggestion.init)
}

/// Instructions match the per-app input routes in KoreanEntry.swift, not a keyboard preference.
struct KoreanInputGuide: View {
    private func advice(_ issue:SoriInputIssue) -> LocalizedStringKey {
        switch issue {
        case .singleLine:return "Use one line of complete Korean syllables, up to 4,096 UTF-8 bytes. Remove line breaks, tabs and separate Korean letters."
        case .waiting:return "This request stopped before typing. Wait for the screen to settle and check the field before asking again."
        case .keyboard:return "Focus the text field and wait for the full keyboard to appear before speaking again."
        case .layout:return "Use the standard Korean keyboard and English (US). Check that the globe switches between them."
        case .characters:return "Use complete Korean syllables and supported symbols. Emoji and separate Korean letters aren’t supported on this keyboard."
        case .length:return "Shorten the query to 32 characters and 80 keystrokes or fewer."
        case .destination:return "Check which app is open and focus the intended field again."
        case .interrupted:return "Some text may already be in the field. Check the draft before asking again."
        }
    }

    var body: some View {
        ChoicePage(title: "Automatic Korean input") {
            FlightTitle(title: String(localized: "Just ask in Korean"),
                        words: String(localized: "Skydive chooses how to enter Korean for each app. Say what you want to type in one request."))
            if let issue=SoriInputIssue.last {
                FlightSection(title: "Last input issue") {
                    FlightRow(title: "Check before trying again", note: advice(issue), icon: "exclamationmark.circle")
                        .accessibilityIdentifier("korean.issue")
                }
            }
            FlightSection(title: "Notes, KakaoTalk and ChatGPT", footer: "Pasting replaces the clipboard and may sync with your other Apple devices.") {
                FlightRow(title: "Paste the whole line", note: "One line per request, up to 4,096 UTF-8 bytes. iOS may ask you to allow pasting.", icon: "doc.on.clipboard")
                FlightRow(title: "Continue a ChatGPT conversation", note: "Name an existing chat. Mix Korean, English and symbols. Say whether to send or leave a draft.", icon: "bubble.left.and.bubble.right")
                FlightRow(title: "Keep an eye on drafts", note: "Ask for a draft only and watch the result. Regular calls can send messages.", icon: "bubble.left")
            }
            FlightSection(title: "Coupang, NAVER and other apps",
                          footer: "If the keyboard is not recognized, Skydive stops typing. It won’t use the clipboard instead.") {
                FlightRow(title: "Type on the Korean keyboard", note: "Use the standard full-width two-set keyboard with the iPhone upright.", icon: "keyboard")
                FlightRow(title: "Use short search terms", note: "Mix Korean, English, digits and symbols in up to 32 characters and 80 keystrokes.", icon: "magnifyingglass")
                FlightRow(title: "Mix Korean and English", note: "For USB 케이블 or 한글 Pro, make sure the globe switches between Korean and English (US).", icon: "globe")
                FlightRow(title: "Supported symbols", note: ".,?!-/:;()&@#%*+=", icon: "number")
            }
            Examples()
        }
        .accessibilityIdentifier("guide.korean")
    }
}

private struct Examples: View {
    var body: some View {
        FlightSection(title: "Try saying", inset: 18) {
            ForEach(Suggestion.all) { FlightRow(title: "“\($0.words)”") }
        }
    }
}

struct Topic: Identifiable {
    let question: LocalizedStringKey
    let title: String.LocalizationValue
    let id: String
    var words: String.LocalizationValue = ""
    var steps = [String]()
    var ways = [(icon: String, title: LocalizedStringKey, note: LocalizedStringKey)]()
    var note: LocalizedStringKey?

    static let talk = [
        Topic(question: "How do I answer a question?", title: "Answering Skydive", id: "answer", words: "Choose how to respond when Skydive asks for help.",
            ways: [("mic", "Say it", "Speak while the other app is on screen."),
                   ("bell", "Tap the notification", "Reply or decide whether to allow a step."),
                   ("keyboard", "Type in SoriDive", "The call stays connected when you return.")]),
        Topic(question: "What does OpenAI see?", title: "What OpenAI gets", id: "privacy",
            words: "Skydive receives your whole screen and your voice during a call, including notifications and other apps.",
            note: "End the call before opening private information. If the controls reconnect, sharing may continue."),
    ]
    static let setup = [
        Topic(question: "Where is Developer Mode?", title: "Approve SoriDive", id: "approve", words: "First tap Pair this iPhone in SoriDive.", steps: Pairing.steps),
        Topic(question: "Can I keep my VPN on?", title: "Your own VPN", id: "vpn",
            words: "The call may replace your VPN. After the call, reconnect it if it’s still off.",
            note: "Certain VPNs can also carry the local connection. See Fix a problem for details."),
        Topic(question: "Does it work on cellular?", title: "Starting on cellular", id: "cellular",
            words: "Yes. With cellular alone, follow the prompts to go offline briefly.",
            steps: [String(localized: "Turn on **Airplane Mode**."), String(localized: "Wait for SoriDive to connect."), String(localized: "Turn it **off** again.")]),
        Topic(question: "Which ChatGPT plan do I need?", title: "Skydive access", id: "plan",
            words: "Use a ChatGPT account with Skydive access. Availability and limits depend on your plan and region.",
            note: "More options includes OpenRouter and a free AI that runs on this iPhone."),
        Topic(question: "What gets downloaded?", title: "Downloads", id: "download",
            words: "Apple’s control files take 20.5 MB if needed. The optional voice for spoken replies takes 28 MB. Local AI has a separate download."),
    ]
}

struct TopicPage: View {
    let topic: Topic
    var body: some View {
        ChoicePage(title: "") {
            FlightTitle(title: String(localized: topic.title), words: String(localized: topic.words))
            if !topic.steps.isEmpty { FlightSteps(steps: topic.steps) }
            if topic.id == "approve" { Pairing.Help() }
            if !topic.ways.isEmpty {
                FlightSection {
                    ForEach(topic.ways, id: \.icon) { FlightRow(title: $0.title, note: $0.note, icon: $0.icon) }
                }
            }
            if let note = topic.note { Text(note).foregroundStyle(FlightPalette.detail).lineSpacing(3) }
        }
    }
}

/// Each way to start a call without opening the app.
enum StartWay: String, CaseIterable, Identifiable {
    case control, action, siri
    var id: Self { self }
    var name: LocalizedStringKey {
        switch self {
        case .action: "Action button"
        case .control: "Control Center"
        case .siri: "Siri and Shortcuts"
        }
    }
    var icon: String {
        switch self {
        case .action: "button.programmable"
        case .control: "switch.2"
        case .siri: "waveform"
        }
    }
    var title: String {
        switch self {
        case .action: String(localized: "Start with the Action button")
        case .control: String(localized: "Start from Control Center")
        case .siri: String(localized: "Start with Siri")
        }
    }
    var steps: [String] {
        switch self {
        case .action: [String(localized: "Open **Settings › Action Button**."), String(localized: "Swipe to **Controls**."), String(localized: "Choose **SoriDive**.")]
        case .control: [String(localized: "Open Control Center and tap **+**."), String(localized: "Tap **Add a Control**."), String(localized: "Choose **SoriDive**.")]
        case .siri: [String(localized: "Say **“Hey Siri, start SoriDive.”**"), String(localized: "Turn on **Microphone** and choose **Share Entire Screen**."), String(localized: "Start talking when the timer starts.")]
        }
    }
    var note: LocalizedStringKey {
        switch self {
        case .action: "Press the button to start a call in any app. Press again to end it."
        case .control: "Tap the control in any app to start a call. Tap again to end it."
        case .siri: "In Shortcuts, add SoriDive’s Start a Call action to a shortcut."
        }
    }
}

struct StartWayPage: View {
    let way: StartWay
    var body: some View {
        ChoicePage(title: "") {
            Image(systemName: way.icon).font(.system(size: 34, weight: .regular))
                .foregroundStyle(FlightPalette.accent).frame(height: 44).accessibilityHidden(true)
            FlightTitle(title: way.title)
            FlightSteps(steps: way.steps)
            Text(way.note).foregroundStyle(FlightPalette.detail).lineSpacing(3)
            Text(verbatim: SoriBrand.text(
                "외부 AI를 처음 쓰거나 동의를 철회한 경우 소리다이브 앱에서 통화 시작을 눌러 공유 대상을 먼저 확인하세요.",
                "Before first use of an external AI or after withdrawing consent, tap Start a Call in SoriDive to review who receives your data."))
                .font(.footnote).foregroundStyle(FlightPalette.detail).lineSpacing(3)
            Text("Finish setup first. Unlock your iPhone and approve screen and microphone sharing for every call.")
                .font(.footnote).foregroundStyle(FlightPalette.detail).lineSpacing(3)
        }
    }
}

struct HelpPage: View {
    let close: () -> Void
    var body: some View {
        FlightPage(title: "How it works", large: true, close: close) { GuideBody() }
    }
}

struct GuideContents: View {
    var body: some View {
        ChoicePage(title: "Voice commands and help") { GuideBody() }
    }
}

private struct GuideBody: View {
    var body: some View {
        FlightSteps(steps: [
            String(localized: "**Start.** Tap Start a Call, turn on Microphone and choose Share Entire Screen."),
            String(localized: "**Talk.** When the Home Screen appears, say what you need. Watch as the AI works."),
            String(localized: "**Stop.** Tap the sharing indicator at the top of the screen or return to SoriDive and end the call."),
        ])
        Examples()
        FlightSection {
            NavigationLink { KoreanInputGuide() } label: {
                FlightRow(title: "Automatic Korean input", icon: "character.cursor.ibeam") { RowArrow() }
            }
            .buttonStyle(RowButton()).accessibilityIdentifier("help.korean")
        }
        topics("During a call", Topic.talk)
        topics("Setup", Topic.setup)
        FlightSection(footer: "Each problem has a code such as MD-31. Look it up here.", inset: 18) {
            Link(destination: FlightFault.guide) { FlightRow(title: "Fix a problem") { RowArrow(leaves: true) } }.buttonStyle(RowButton())
        }
    }
    private func topics(_ title: LocalizedStringKey, _ list: [Topic]) -> some View {
        FlightSection(title: title, inset: 18) {
            ForEach(list) { topic in
                NavigationLink { TopicPage(topic: topic) } label: { FlightRow(title: topic.question) { RowArrow() } }
                    .buttonStyle(RowButton()).accessibilityIdentifier("help." + topic.id)
            }
        }
    }
}

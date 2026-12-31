import Foundation

/// Match the actual words, not just the code. Several distinct errors share
/// MD-21, MD-31 and MD-70, and must keep their own recovery instructions.
@main enum SoriFaultChecks {
    static func main() {
        let language = CommandLine.arguments.last!
        let korean = language == "ko"
        precondition(SoriBrand.korean == korean, "Test bundle did not select \(language)")

        let audio = FlightFault.session("iOS couldn’t activate call audio. (-378) Try again.")
        let http = FlightFault.account("Sign-in failed (HTTP 429). Try signing in again.")
        let disk = FlightFault.session("Free up 3 GB on this iPhone, then try again.")
        let cases = FlightFault.all + [
            .vpnOffline, .notFoundAfterRestart, .notFoundThroughVPN, .notFoundOffline,
            .service("Couldn’t reach OpenRouter.", by: "OpenRouter"),
            .session("Allow Microphone in Settings → Apps → \(SoriBrand.name)."),
            .session("Turn on Microphone in the sharing panel and try again."),
            .session("End any other screen sharing session and try again."),
            .account("OpenRouter didn’t accept the saved key. Connect it again.", at: "OpenRouter"),
            .refused(.init([:], status: 429)), .refused(.init([:], status: 400)),
            .refused(.init(["code": "session_expired"])),
            .opening(.init(last: .at(.dial, .timeout))), audio, http, disk
        ]
        for fault in cases {
            precondition(SoriFault.steps(fault).count == fault.steps.count)
            for value in [SoriFault.title(fault), SoriFault.message(fault)] + SoriFault.steps(fault) {
                let hasHangul = value.unicodeScalars.contains { (0xac00...0xd7a3).contains($0.value) }
                precondition(hasHangul == korean && !value.contains("Mobile Dive"),
                             "Unexpected \(language) UI for \(fault.label): \(value)")
            }
        }
        precondition(SoriFault.message(.vpnStart) != SoriFault.message(.vpnOffline))
        precondition(SoriFault.title(.notFoundOffline) != SoriFault.title(.notFoundThroughVPN))
        precondition(SoriFault.message(audio).contains("(-378)"))
        precondition(SoriFault.message(disk).contains("3"))
        precondition(SoriFault.message(http).contains("HTTP 429"))
        precondition(SoriFault.message(.session("Future error.")) == "Future error.")
        precondition(String(localized: "SoriDive") == SoriBrand.name)
        precondition(String(localized: "Start a Call") == (korean ? "통화 시작" : "Start a Call"))
        precondition(String(localized: "Stop Call") == (korean ? "통화 종료" : "Stop Call"))
        precondition(String(localized: "Allow") == (korean ? "허용" : "Allow"))
        precondition(String(localized: "Don’t Allow") == (korean ? "허용 안 함" : "Don’t Allow"))
        print("PASS \(cases.count) \(language) error variants and localized call controls")
    }
}

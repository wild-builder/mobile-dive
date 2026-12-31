// SoriDive · single-line Skydive input. No added command or remote paste flag.
import Foundation

struct KoreanLine: Sendable {
    let text: String
    let keys: KoreanKeys?
    static let keyboardLimit = 200

    private static func hangul(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.value {
        case 0xAC00...0xD7A3, 0x1100...0x11FF, 0x3130...0x318F,
             0xA960...0xA97F, 0xD7B0...0xD7FF, 0xFFA0...0xFFDC: return true
        default: return false
        }
    }

    static func candidate(_ gesture: Gesture) -> Bool {
        guard case .text(let raw) = gesture, raw.unicodeScalars.contains(where: hangul) else { return false }
        return TypingLayout.current.id == TypingLayout.korean.id
    }

    // Keep the literal command together before the 120-byte physical key split.
    // The full command is validated again by the local session at delivery.
    static func steps(_ gesture: Gesture, literal: Bool) -> [Gesture]? {
        guard candidate(gesture) else { return FlightPolicy.steps(for: gesture) }
        return literal ? [gesture] : nil
    }

    init?(_ raw: String) {
        guard raw.utf8.count <= 4096, !LaunchName.reserved(raw) else { return nil }
        let composed = HangulComposer.compose(raw)
        guard composed.utf8.count <= 4096, !LaunchName.reserved(composed),
              composed.unicodeScalars.contains(where: Self.hangul) else { return nil }
        for scalar in composed.unicodeScalars {
            guard !scalar.properties.isDefaultIgnorableCodePoint else { return nil }
            switch scalar.properties.generalCategory {
            case .control, .format, .lineSeparator, .paragraphSeparator, .privateUse, .unassigned: return nil
            default: break
            }
            // Do not paste uncertain or partial jamo as a "fix". Initials and
            // laughter may be literal and can also be entered on the keyboard.
            if Self.hangul(scalar), !(0xAC00...0xD7A3).contains(scalar.value),
               !"ㄱㄲㄴㄷㄸㄹㅁㅂㅃㅅㅆㅇㅈㅉㅊㅋㅌㅍㅎ".unicodeScalars.contains(scalar) { return nil }
        }
        text = composed
        keys = composed.count <= Self.keyboardLimit ? KoreanKeys(composed, allowLatin: true) : nil
    }

    var pasteCandidate: Bool { text.count > 32 || (keys?.keys.count ?? 81) > 80 }

    func canPaste(in bundle: String?, allowed: Bool) -> Bool {
        guard allowed, pasteCandidate, let bundle else { return false }
        return ["com.apple.mobilenotes", "com.iwilab.KakaoTalk", "com.openai.chat"].contains(bundle)
    }
}

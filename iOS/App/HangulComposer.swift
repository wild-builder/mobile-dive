import Foundation

/// Repair complete compatibility-jamo runs before planning any taps. NFC already
/// handles conjoining jamo. Avoid NFKC, which also rewrites unrelated symbols.
enum HangulComposer {
    private static let onsets = Array("ㄱㄲㄴㄷㄸㄹㅁㅂㅃㅅㅆㅇㅈㅉㅊㅋㅌㅍㅎ")
    private static let vowels = Array("ㅏㅐㅑㅒㅓㅔㅕㅖㅗㅘㅙㅚㅛㅜㅝㅞㅟㅠㅡㅢㅣ")
    private static let codas = Array("ㄱㄲㄳㄴㄵㄶㄷㄹㄺㄻㄼㄽㄾㄿㅀㅁㅂㅄㅅㅆㅇㅈㅊㅋㅌㅍㅎ")
    private static let pairs: [String: Character] = [
        "ㄱㄱ":"ㄲ", "ㄷㄷ":"ㄸ", "ㅂㅂ":"ㅃ", "ㅅㅅ":"ㅆ", "ㅈㅈ":"ㅉ",
        "ㅗㅏ":"ㅘ", "ㅗㅐ":"ㅙ", "ㅗㅣ":"ㅚ", "ㅜㅓ":"ㅝ", "ㅜㅔ":"ㅞ",
        "ㅜㅣ":"ㅟ", "ㅡㅣ":"ㅢ",
        "ㄱㅅ":"ㄳ", "ㄴㅈ":"ㄵ", "ㄴㅎ":"ㄶ", "ㄹㄱ":"ㄺ", "ㄹㅁ":"ㄻ",
        "ㄹㅂ":"ㄼ", "ㄹㅅ":"ㄽ", "ㄹㅌ":"ㄾ", "ㄹㅍ":"ㄿ", "ㄹㅎ":"ㅀ", "ㅂㅅ":"ㅄ"
    ]

    static func compose(_ raw: String) -> String {
        let text = raw.precomposedStringWithCanonicalMapping
        guard text.unicodeScalars.contains(where: { (0x3131...0x3163).contains($0.value) }) else { return text }
        var output = "", run = [Character]()
        func flush() {
            guard !run.isEmpty else { return }
            output += syllables(run) ?? String(run)
            run.removeAll(keepingCapacity: true)
        }
        for character in text {
            if character.unicodeScalars.count == 1, let scalar = character.unicodeScalars.first,
               (0x3131...0x3163).contains(scalar.value) {
                run.append(character)
            } else {
                flush()
                output.append(character)
            }
        }
        flush()
        return output
    }

    /// Count complete readings from each offset, stopping at two. For example
    /// ㅇㅏㄱㄱㅣ could mean 악기 or 아끼. Keep the entire run if it is ambiguous,
    /// incomplete, or an initials-only search. No recursive backtracking.
    private static func syllables(_ run: [Character]) -> String? {
        let end = run.count
        guard end >= 2, onsets.contains(run[0]) else { return nil }
        func matches(_ letters: [Character], at i: Int) -> [(index: Int, next: Int)] {
            guard i < end else { return [] }
            var result = [(Int, Int)]()
            if let j = letters.firstIndex(of: run[i]) { result.append((j, i + 1)) }
            if i + 1 < end, let pair = pairs[String(run[i...i+1])],
               let j = letters.firstIndex(of: pair) { result.append((j, i + 2)) }
            return result
        }

        var ways = [Int](repeating: 0, count: end + 1)
        var path = [(Unicode.Scalar, Int)?](repeating: nil, count: end)
        ways[end] = 1
        for start in (0..<end).reversed() {
            for first in matches(onsets, at: start) {
                for vowel in matches(vowels, at: first.next) {
                    let base = 0xAC00 + (first.index * 21 + vowel.index) * 28
                    // The first option leaves the next consonant for a new syllable.
                    var finals = matches(codas, at: vowel.next)
                    finals.append((-1, vowel.next))
                    for final in finals where ways[final.next] > 0 {
                        ways[start] = min(2, ways[start] + ways[final.next])
                        if let syllable = Unicode.Scalar(base + final.index + 1) {
                            path[start] = (syllable, final.next)
                        }
                    }
                }
            }
        }
        guard ways[0] == 1 else { return nil }
        var result = "", i = 0
        while i < end {
            guard let (syllable, next) = path[i] else { return nil }
            result.unicodeScalars.append(syllable)
            i = next
        }
        return result
    }
}

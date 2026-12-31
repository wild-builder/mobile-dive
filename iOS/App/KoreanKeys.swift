import Foundation

/// Physical positions on the Korean two-set keyboard. A capital denotes
/// one shifted key. Validate the entire command before the first tap.
struct KoreanKeys: Sendable {
    let keys: [Character]
    let latin: Set<Int>

    // Modern Hangul syllable order, Unicode §3.12.
    private static let onset = Array("rRseEfaqQtTdwWczxvg")
    private static let initials = Array("ㄱㄲㄴㄷㄸㄹㅁㅂㅃㅅㅆㅇㅈㅉㅊㅋㅌㅍㅎ")
    private static let vowel = [
        "k", "o", "i", "O", "j", "p", "u", "P", "h", "hk", "ho",
        "hl", "y", "n", "nj", "np", "nl", "b", "m", "ml", "l"
    ]
    private static let coda = [
        "", "r", "R", "rt", "s", "sw", "sg", "e", "f", "fr", "fa",
        "fq", "ft", "fx", "fv", "fg", "a", "q", "qt", "t", "T", "d",
        "w", "c", "z", "x", "v", "g"
    ]

    // Full-width Apple two-set keyboard. Keys that vary by locale (currency)
    // or smart punctuation settings (quotes and apostrophes) are excluded.
    // Columns are zero-based. Only the third row uses a five-key pitch.
    static let numeric: [Character: (row: Int, column: Int, symbols: Bool)] = {
        var map = [Character: (Int, Int, Bool)]()
        for (row, offset, labels, symbols) in [
            (0, 0, "1234567890", false), (1, 0, "-/:;()", false),
            (1, 7, "&@", false), (2, 0, ".,?!", false),
            (0, 4, "#%", true), (0, 7, "*+=", true)
        ] {
            for (i, character) in labels.enumerated() { map[character] = (row, offset + i, symbols) }
        }
        return map
    }()

    init?(_ text: String, allowLatin: Bool = false) {
        guard text.utf8.count <= 4096 else { return nil }
        var result = [Character]()
        var letters = Set<Int>()
        var hasHangul = false
        var afterInitial = false, afterSyllable = false
        for scalar in text.precomposedStringWithCanonicalMapping.unicodeScalars {
            switch scalar.value {
            case 0x20:
                result.append(" ")
            case 0x41...0x5A, 0x61...0x7A:
                guard allowLatin else { return nil }
                letters.insert(result.count)
                result.append(Character(scalar))
            case 0x3131...0x314E:
                // Isolated initials are useful for laughter and initial searches.
                // Never attach a literal consonant to an adjacent syllable.
                guard !afterSyllable, let index = Self.initials.firstIndex(of: Character(scalar)) else { return nil }
                hasHangul = true
                result.append(Self.onset[index])
            case 0xAC00...0xD7A3:
                guard !afterInitial else { return nil }
                hasHangul = true
                let index = Int(scalar.value) - 0xAC00
                let pair = index / Self.coda.count
                result.append(Self.onset[pair / Self.vowel.count])
                result.append(contentsOf: Self.vowel[pair % Self.vowel.count])
                result.append(contentsOf: Self.coda[index % Self.coda.count])
            default:
                let key = Character(scalar)
                guard Self.numeric[key] != nil else { return nil }
                result.append(key)
            }
            afterInitial = (0x3131...0x314E).contains(scalar.value)
            afterSyllable = (0xAC00...0xD7A3).contains(scalar.value)
        }
        guard hasHangul else { return nil }
        keys = result
        latin = letters
    }
}

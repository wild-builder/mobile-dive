import Foundation

/// Physical positions on the Korean two-set keyboard. A capital denotes
/// one shifted key. Validate the entire command before the first tap.
struct KoreanKeys: Sendable {
    let keys: [Character]

    // Modern Hangul syllable order, Unicode §3.12.
    private static let onset = Array("rRseEfaqQtTdwWczxvg")
    private static let vowel = [
        "k", "o", "i", "O", "j", "p", "u", "P", "h", "hk", "ho",
        "hl", "y", "n", "nj", "np", "nl", "b", "m", "ml", "l"
    ]
    private static let coda = [
        "", "r", "R", "rt", "s", "sw", "sg", "e", "f", "fr", "fa",
        "fq", "ft", "fx", "fv", "fg", "a", "q", "qt", "t", "T", "d",
        "w", "c", "z", "x", "v", "g"
    ]

    init?(_ text: String) {
        guard text.utf8.count <= 4096 else { return nil }
        var result = [Character]()
        var hasSyllable = false
        for scalar in text.precomposedStringWithCanonicalMapping.unicodeScalars {
            switch scalar.value {
            case 0x20:
                result.append(" ")
            case 0x30...0x39:
                result.append(Character(scalar))
            case 0xAC00...0xD7A3:
                hasSyllable = true
                let index = Int(scalar.value) - 0xAC00
                let pair = index / Self.coda.count
                result.append(Self.onset[pair / Self.vowel.count])
                result.append(contentsOf: Self.vowel[pair % Self.vowel.count])
                result.append(contentsOf: Self.coda[index % Self.coda.count])
            default:
                return nil
            }
        }
        guard hasSyllable else { return nil }
        keys = result
    }
}

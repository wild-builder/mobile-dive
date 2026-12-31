import CoreGraphics
import Foundation

/// Verify the English QWERTY keycaps independently of globe detection.
/// In particular, W excludes AZERTY, and Y and Z differ in descender
/// height (lowercase) or ink coverage (capitals). Require the matching
/// outlined or filled Shift arrow so an always-uppercase overlay stops.
enum KoreanLatin {
    typealias Glyph = (Int, Int) -> (w: Int, h: Int, count: Int)

    static func lowercase(_ glyph: Glyph, _ a: Int, _ b: Int, _ c: Int) -> Bool {
        let i = glyph(298, a), w = glyph(63, a), l = glyph(357, b), q = glyph(24, a)
        let y = glyph(220, a), z = glyph(82, c), shift = glyph(30, c)
        return i.w <= 6 && i.h >= 13 && w.w >= 14 && w.h >= 10 &&
            l.w <= 6 && l.h >= 13 && q.w >= 8 && q.h >= 14 &&
            z.h >= 9 && y.h >= z.h + 2 &&
            shift.w >= 15 && shift.h >= 13 && (45...145).contains(shift.count)
    }

    static func uppercase(_ glyph: Glyph, _ a: Int, _ b: Int, _ c: Int) -> Bool {
        let i = glyph(298, a), w = glyph(63, a), l = glyph(357, b), m = glyph(318, c), q = glyph(24, a)
        let y = glyph(220, a), z = glyph(82, c), shift = glyph(30, c)
        return i.w <= 6 && i.h >= 12 && w.w >= 15 && w.h >= 12 &&
            (7...13).contains(l.w) && l.h >= 12 && m.w >= 11 && m.h >= 12 &&
            q.w >= 10 && q.h >= 15 && abs(i.h - l.h) <= 3 &&
            y.h >= 12 && z.h >= 12 && y.count + 4 < z.count &&
            shift.w >= 15 && shift.h >= 13 && (153...290).contains(shift.count)
    }
}

extension KoreanGrid {
    var latinShift: CGPoint? {
        guard qwerty, !korean, !digits else { return nil }
        return CGPoint(x: 0.074, y: top + 2 * pitch)
    }

    /// A separate tap can change case. Re-read the keyboard after every
    /// Shift, as auto-capitalization and Caps Lock change the next key.
    func latinTap(_ key: Character) -> CGPoint? {
        guard qwerty, !korean, !digits, key.isASCII, key.isLetter,
              key.isUppercase == uppercase else { return nil }
        let base = Character(key.lowercased())
        guard let row = Self.rows.firstIndex(where: { $0.contains(base) }),
              let col = Array(Self.rows[row]).firstIndex(of: base) else { return nil }
        let x = 0.5 + (Double(col) - Double(Self.rows[row].count - 1) / 2) * 0.098
        return CGPoint(x: x, y: top + Double(row) * pitch)
    }
}

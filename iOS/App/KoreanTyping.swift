import Foundation
import CoreGraphics

/// A single request, planned in full before the first text key. Every layer
/// change must be visible before using coordinates on the destination layer.
@MainActor struct KoreanTyping {
    enum Result { case sent, noKeyboard, wrongLayout, interrupted }
    let active: () -> Bool
    let read: (_ allowDigits: Bool) -> KoreanGrid?
    let tap: (CGPoint, KoreanGrid) async throws -> Bool

    private func wait(_ seconds: Double = 0.90, digits: Bool = false,
                      where matches: (KoreanGrid) -> Bool) async throws -> KoreanGrid? {
        let end = ProcessInfo.processInfo.systemUptime + seconds
        repeat {
            try Task.checkCancellation()
            guard active() else { return nil }
            if let grid = read(digits), matches(grid) { return grid }
            try await Task.sleep(for: .milliseconds(55))
        } while ProcessInfo.processInfo.systemUptime < end
        return nil
    }

    private func language(_ korean: Bool, from grid: KoreanGrid) async throws -> KoreanGrid? {
        guard !grid.digits else { return nil }
        if grid.korean == korean { return grid }
        // Don't cycle through unknown keyboards. A single verified globe tap
        // must reveal the requested language.
        guard let globe = grid.globe, try await tap(globe, grid) else { return nil }
        return try await wait(1.35) { !$0.digits && $0.korean == korean && (korean || $0.qwerty) }
    }

    func enter(_ keys: KoreanKeys) async throws -> Result {
        guard let initial = try await wait(1.75, where: { !$0.digits }) else { return .noKeyboard }
        guard let base = try await language(true, from: initial) else { return .wrongLayout }
        let plan = base.sequence(for: keys)
        guard let first = plan.first else { return .wrongLayout }
        var latin = false
        // If English is needed, verify that it can be reached BEFORE typing
        // any Hangul. Don't leave a partial query on a Korean-only keyboard.
        if !keys.latin.isEmpty {
            guard let english = try await language(false, from: base),
                  english.globe != nil else { return .wrongLayout }
            latin = first.latin != nil
            if !latin {
                guard let back = try await language(true, from: english), base.matches(back)
                    else { return .wrongLayout }
            }
        }
        var issued = false
        for stroke in plan {
            let stopped:Result = issued ? .interrupted : .wrongLayout
            let wantLatin = stroke.latin != nil
            if latin != wantLatin {
                guard let current = try await wait(where: { !$0.digits && $0.korean == wantLatin }),
                      let next = try await language(!wantLatin, from: current),
                      wantLatin || base.matches(next) else { return stopped }
                latin = wantLatin
            }
            let grid: KoreanGrid
            let point: CGPoint
            if let letter = stroke.latin {
                guard var visible = try await wait(where: { !$0.korean && !$0.digits && $0.qwerty }) else { return stopped }
                if visible.uppercase != letter.isUppercase {
                    guard let shift = visible.latinShift, try await tap(shift, visible),
                          let changed = try await wait(where: {
                            !$0.korean && !$0.digits && $0.qwerty && $0.uppercase == letter.isUppercase
                          }) else { return stopped }
                    visible = changed
                }
                guard let key = visible.latinTap(letter) else { return stopped }
                point = key
                grid = visible
            } else {
                guard let visible = try await wait(digits: stroke.digits, where: {
                    $0.digits == stroke.digits && $0.symbols == stroke.symbols && base.matches($0)
                }) else { return stopped }
                point = stroke.point
                grid = visible
            }
            // A missing receipt after dispatch is ambiguous, including key one.
            guard point != .zero, try await tap(point, grid) else { return .interrupted }
            issued = true
            if stroke.changesLayer { try await Task.sleep(for: .milliseconds(145)) }
        }
        return .sent
    }
}

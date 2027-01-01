import Foundation
import CoreGraphics

/// Per-line timing for the two-set screen keyboard. This is extra time after
/// the device acknowledges a tap. A delay never authorizes the next tap.
struct KoreanPace {
    enum Key { case plain, boundary }
    enum Reset { case boundary, verification, receipt, nextKey }
    private(set) var reset: Reset?
    // Zero removes only the extra sleep. The receipt, fresh frame and
    // foreground / layout validation still gate every subsequent key.
    static let fastestMS = 0
    static let cautiousMS = 85
    private var consecutive = 0
    private var due: TimeInterval?

    // The gap beyond the requested sleep includes waiting for the next valid
    // picture. A 24 fps capture can take a whole frame even on a healthy phone.
    mutating func delayMS(_ key: Key, ready: TimeInterval, dispatched: TimeInterval,
                          acknowledged: TimeInterval) -> Int {
        let extra = due.map { ready - $0 } ?? 0
        // The foreground lookup and input queue precede the 20 ms key hold.
        // Measure them independently so a normal lookup plus a normal tap
        // still accelerates. A foreground retry alone costs at least 100 ms.
        let preflight = dispatched - ready
        let receipt = acknowledged - dispatched
        let delay: Int
        // Record the first applicable reason at the decision itself. A layer
        // boundary has a mandatory wait even if the receipt was also slow.
        if key == .boundary { reset = .boundary }
        else if !(0...0.090).contains(preflight) { reset = .verification }
        else if !(0...0.060).contains(receipt) { reset = .receipt }
        else if extra > 0.060 { reset = .nextKey }
        else { reset = nil }
        if reset != nil {
            consecutive = 0
            delay = Self.cautiousMS
        } else {
            consecutive = min(consecutive + 1, 5)
            switch consecutive {
            case 1...2: delay = 45
            case 3...4: delay = 25
            default: delay = Self.fastestMS
            }
        }
        due = acknowledged + Double(delay) / 1000
        return delay
    }
}

/// A single request, planned in full before the first text key. Every layer
/// change must be visible before using coordinates on the destination layer.
@MainActor struct KoreanTyping {
    enum Result { case sent, noKeyboard, wrongLayout, unissued, interrupted }
    /// .changed means the tap never reached the device. A missing receipt
    /// after dispatch is .uncertain and must never lead to another attempt.
    enum Tap { case sent, changed, uncertain }
    let active: () -> Bool
    let read: (_ allowDigits: Bool) -> KoreanGrid?
    let tap: (CGPoint, KoreanGrid, KoreanPace.Key) async throws -> Tap

    private func wait(_ seconds: Double = 0.90, digits: Bool = false,
                      where matches: (KoreanGrid) -> Bool) async throws -> KoreanGrid? {
        let started = ProcessInfo.processInfo.systemUptime
        let end = started + seconds
        repeat {
            try Task.checkCancellation()
            guard active() else { return nil }
            if let grid = read(digits), matches(grid) { return grid }
            // Poll more closely around the next frame, back off on a missing
            // keyboard. There is no tap until a fresh matching layout returns.
            let elapsed = ProcessInfo.processInfo.systemUptime - started
            try await Task.sleep(for: .milliseconds(elapsed < 0.065 ? 8 : 45))
        } while ProcessInfo.processInfo.systemUptime < end
        return nil
    }

    private func language(_ korean: Bool, from grid: KoreanGrid) async throws -> KoreanGrid? {
        guard !grid.digits else { return nil }
        guard grid.korean || grid.qwerty else { return nil }
        if grid.korean == korean { return grid }
        // Don't cycle through unknown keyboards. A single verified globe tap
        // must reveal the requested language.
        // During the transition iOS may draw the letter rows before the
        // globe. Wait for the control on this same layer instead of guessing
        // its position or treating the first partial frame as a failure.
        guard let ready = try await wait(where: {
            !$0.digits && $0.korean == grid.korean && ($0.korean || $0.qwerty) && $0.aligned(with:grid) && $0.globe != nil
        }), let globe = ready.globe, try await tap(globe, ready, .boundary) == .sent else { return nil }
        return try await wait(1.35) { !$0.digits && $0.korean == korean && (korean || $0.qwerty) }
    }

    func enter(_ keys: KoreanKeys) async throws -> Result {
        guard var initial = try await wait(1.75, digits: true, where: { !$0.digits || $0.letters != nil })
            else { return .noKeyboard }
        if initial.digits {
            guard let letters = initial.letters, try await tap(letters, initial, .boundary) == .sent,
                  let alphabet = try await wait(1.35, where: {
                      !$0.digits && ($0.korean || $0.qwerty) && $0.aligned(with:initial)
                  }) else { return .wrongLayout }
            initial = alphabet
        }
        guard var base = try await language(true, from: initial) else { return .wrongLayout }
        if !keys.latin.isEmpty && base.globe == nil {
            guard let ready = try await wait(where: { $0.korean && $0.globe != nil })
                else { return .wrongLayout }
            base = ready
        }
        let plan = base.sequence(for: keys)
        guard let first = plan.first else { return .wrongLayout }
        var latin = false
        // If English is needed, verify that it can be reached BEFORE typing
        // any Hangul. Don't leave a partial query on a Korean-only keyboard.
        // Starting on a verified English keyboard already demonstrated
        // English → Korean. Avoid two extra globe taps for a Korean prefix.
        let verifiedEnglish = !initial.korean && initial.qwerty && initial.globe != nil && base.globe != nil
        if !keys.latin.isEmpty && (!verifiedEnglish || first.latin != nil) {
            guard let layer = try await language(false, from: base),
                  let english = try await wait(where: {
                      !$0.korean && !$0.digits && $0.qwerty && $0.globe != nil && $0.aligned(with:layer)
                  }) else { return .wrongLayout }
            latin = first.latin != nil
            if !latin {
                guard let back = try await language(true, from: english), base.matches(back)
                    else { return .wrongLayout }
            }
        }
        var issued = false
        // The sequence lists Shift as a separate tap for previews. Here we
        // choose whether to press it from the actual keyboard before each key.
        for (index, stroke) in plan.enumerated() where !stroke.shift {
            try Task.checkCancellation()
            guard active() else { return issued ? .interrupted : .unissued }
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
                    guard let shift = visible.latinShift, try await tap(shift, visible, .boundary) == .sent,
                          let changed = try await wait(where: {
                            !$0.korean && !$0.digits && $0.qwerty && $0.uppercase == letter.isUppercase
                          }) else { return stopped }
                    visible = changed
                }
                guard let key = visible.latinTap(letter) else { return stopped }
                point = key
                grid = visible
            } else {
                guard var visible = try await wait(digits: stroke.digits, where: {
                    $0.digits == stroke.digits && $0.symbols == stroke.symbols && base.matches($0)
                }) else { return stopped }
                if visible.korean && !stroke.changesLayer && visible.uppercase != stroke.shifted {
                    let shift = CGPoint(x: 0.074, y: visible.top + 2 * visible.pitch)
                    guard try await tap(shift, visible, .boundary) == .sent,
                          let changed = try await wait(where: {
                              $0.korean && base.matches($0) && $0.uppercase == stroke.shifted
                          }) else { return stopped }
                    visible = changed
                }
                point = stroke.point
                grid = visible
            }
            // Never touch the right-hand Return/Search key or a point outside
            // the detected keyboard. Letter rows end well above that area.
            guard active(), point.x > 0, point.x < 1, point.y >= grid.top - 0.012,
                  point.y < 1, point.x < 0.7 || point.y < grid.top + 2.5 * grid.pitch else { return stopped }
            // Only accelerate between two plain Hangul/space positions.
            // Keep Shift, language, number/symbol layers and the last key slow.
            let plain = grid.korean && !grid.uppercase && !stroke.changesLayer &&
                !stroke.shifted && index + 1 < plan.count && plan[index + 1].plainHangul
            switch try await tap(point, grid, plain ? .plain : .boundary) {
            case .changed: return issued ? .interrupted : .unissued
            case .uncertain: return issued || stroke.insertsText ? .interrupted : .wrongLayout
            case .sent: if stroke.insertsText { issued = true }
            }
            if stroke.shifted {
                // A shifted Hangul key consumes Shift. The next frame can still
                // show its old keycaps while the keyboard redraws. Wait for the
                // normal plane instead of tapping Shift again on a stale frame.
                guard try await wait(1.35, where: {
                    $0.korean && !$0.uppercase && base.matches($0)
                }) != nil else { return .interrupted }
            }
            if stroke.changesLayer { try await Task.sleep(for: .milliseconds(145)) }
        }
        return .sent
    }
}

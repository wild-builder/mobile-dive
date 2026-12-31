// SoriDive · Wild Builder. Keep the MD codes, diagnostics and recovery logic
// untouched. Some MD codes have several different messages and instructions.
import Foundation

enum SoriFault {
    static func title(_ fault: FlightFault) -> String {
        SoriBrand.localized(fault.title)
    }

    static func steps(_ fault: FlightFault) -> [String] {
        fault.steps.map(SoriBrand.localized)
    }

    static func message(_ fault: FlightFault) -> String {
        let value = fault.message
        guard SoriBrand.korean else { return SoriBrand.localized(value) }
        // Preserve the diagnostic number for CaptureStep and the HTTP status
        // from sign-in. These are the only dynamic fields in those messages.
        if fault.code == 70 {
            let suffix = ") Try again."
            if value.hasSuffix(suffix), let start = value.range(of: " (", options: .backwards),
               let number = Int(value[start.upperBound...].dropLast(suffix.count)) {
                let summary = SoriBrand.localized(String(value[..<start.lowerBound]))
                return "\(summary) (\(number)) 다시 시도해 주세요."
            }
            if value == "Allow Microphone in Settings → Apps → \(SoriBrand.name)." {
                return "설정 › 앱 › \(SoriBrand.name)에서 마이크를 허용해 주세요."
            }
            if let gb = number(in: value, after: "Free up ", before: " GB on this iPhone, then try again.") {
                return "iPhone에 저장 공간을 \(gb)GB 더 확보한 후 다시 시도해 주세요."
            }
        }
        if fault.code == 74, let http = number(in: value, after: "Sign-in failed (HTTP ", before: "). Try signing in again.") {
            return "로그인하지 못했어요. (HTTP \(http)) 다시 로그인해 주세요."
        }
        return SoriBrand.localized(value)
    }

    private static func number(in value: String, after prefix: String, before suffix: String) -> Int? {
        guard value.hasPrefix(prefix), value.hasSuffix(suffix) else { return nil }
        return Int(value.dropFirst(prefix.count).dropLast(suffix.count))
    }
}

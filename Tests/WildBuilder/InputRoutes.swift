import Foundation

// Keep the host check independent of the iOS session and Keychain.
enum Gesture: Equatable { case text(String), open(String) }
enum FlightPolicy {
    static func steps(for input: Gesture) -> [Gesture]? { nil }
}

@main struct InputRoutes {
    static func main() {
        let full = String(repeating: "한", count: 1365) + "."
        precondition(full.utf8.count == 4096)
        precondition(KoreanLine.steps(for: .text(full)) == [.text(full)])
        let decomposed = "한글".decomposedStringWithCanonicalMapping
        precondition(Array(KoreanLine(.text(decomposed))!.text.utf8) == Array("한글".utf8))
        for invalid in [full + ".", "한\n글", "한\r글", "한\t글", "한글ㄱ", "ㄱㅏ", "한[[skydive:"] {
            precondition(KoreanLine(.text(invalid)) == nil)
        }
        precondition(KoreanLine(.open("카카오톡")) == nil)
        for app in ["com.apple.mobilenotes", "com.iwilab.KakaoTalk"] {
            guard case .clipboard? = KoreanEntry.choose(full, in: app) else {
                preconditionFailure("Expected single-line paste route")
            }
        }

        let characters = String(repeating: "가", count: 32)
        let eighty = String(repeating: "값", count: 20)
        precondition(KoreanEntry.alias("쿠팡")?.bundle == "com.coupang.Coupang")
        precondition(KoreanEntry.alias("네이버 쇼핑")?.bundle == "com.nhncorp.NaverSearch")
        for app: String? in ["com.coupang.Coupang", "com.nhncorp.NaverSearch", "unknown", nil] {
            for (query, count) in [(characters, 64), (eighty, 80), ("아이폰 18", 10)] {
                guard case .keyboard(let keys)? = KoreanEntry.choose(query, in: app) else {
                    preconditionFailure("Expected Korean keyboard route")
                }
                precondition(keys.keys.count == count)
            }
            for invalid in [characters + "가", eighty + "1", "사과!", full] {
                precondition(KoreanEntry.choose(invalid, in: app) == nil)
            }
        }
        print("Korean routing, NFC, single-line input and character, key and byte limits passed.")
    }
}

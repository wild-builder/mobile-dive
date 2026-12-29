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
        for app in ["com.apple.mobilenotes", "com.iwilab.KakaoTalk", "com.openai.chat"] {
            guard case .clipboard? = KoreanEntry.choose(full, in: app) else {
                preconditionFailure("Expected single-line paste route")
            }
        }

        let characters = String(repeating: "가", count: 32)
        let eighty = String(repeating: "값", count: 20)
        precondition(KoreanEntry.alias("쿠팡")?.bundle == "com.coupang.Coupang")
        precondition(KoreanEntry.alias("네이버 쇼핑")?.bundle == "com.nhncorp.NaverSearch")
        precondition(KoreanEntry.alias("챗 지피티")?.bundle == "com.openai.chat")
        precondition(KoreanEntry.alias("ChatGPT Plus") == nil)
        let mixed = "지난 기획안에서 API v2.0의 A/B, C++ & Swift #1, 15% 할인 조건을 표로 정리해 줘!"
        guard case .clipboard? = KoreanEntry.choose(mixed, in: "com.openai.chat") else {
            preconditionFailure("Expected a single paste in the official ChatGPT app")
        }
        for other in ["ChatGPT", "com.openai.chat.other", "com.openai.Chat", "com.apple.mobilesafari"] {
            precondition(KoreanEntry.choose(mixed, in: other) == nil)
        }
        for app: String? in ["com.coupang.Coupang", "com.nhncorp.NaverSearch", "com.apple.mobilenotes.clone", "com.iwilab.KakaoTalk.other", "unknown", nil] {
            for (query, count) in [(characters, 64), (eighty, 80), ("아이폰 18", 10)] {
                guard case .keyboard(let keys)? = KoreanEntry.choose(query, in: app) else {
                    preconditionFailure("Expected Korean keyboard route")
                }
                precondition(keys.keys.count == count)
            }
            for query in ["USB 케이블", "아이폰 18 Pro", "메모 App 검색", "할인 12.5%", "책 2+1-3/4", "USB-C 2.0 허브", "가.,?!-/:;()&@#%*+=나"] {
                guard case .keyboard(let keys)? = KoreanEntry.choose(query, in: app) else {
                    preconditionFailure("Expected a single keyboard plan including punctuation and letters")
                }
                let letters = keys.keys.enumerated().compactMap { keys.latin.contains($0.offset) ? $0.element : nil }
                precondition(String(letters) == query.filter { $0.isASCII && $0.isLetter })
            }
            for invalid in [characters + "가", eighty + "1", "사과🍎", full] {
                precondition(KoreanEntry.choose(invalid, in: app) == nil)
            }
        }
        print("Korean routing, NFC, single-line input and character, key and byte limits passed.")
    }
}

import Foundation

// Keep the isolated check independent of device state, preferences and Keychain.
enum Gesture: Equatable { case text(String), open(String) }
enum FlightPolicy {
    static func steps(for input: Gesture) -> [Gesture]? { nil }
}
struct TypingLayout {
    // The live US layout mappings are covered in KoreanSessionChecks.
    let handlesHangul: Bool
    static let korean = Self(handlesHangul: true)
    static var current = Self(handlesHangul: false)
}

@main struct InputRoutes {
    static func main() {
        let full = String(repeating: "한", count: 1365) + "."
        precondition(full.utf8.count == 4096)
        precondition(!KoreanLine.candidate(.text(full)))
        TypingLayout.current = .korean
        precondition(KoreanLine.candidate(.text(full)))
        precondition(KoreanLine.steps(.text(full), literal: true) == [.text(full)])
        precondition(KoreanLine.steps(.text(full), literal: false) == nil)
        precondition(!KoreanLine.candidate(.open("카카오톡")))
        precondition(!KoreanLine.candidate(.text("US keyboard")))
        for raw in ["한글".decomposedStringWithCanonicalMapping, "ㅎㅏㄴㄱㅡㄹ"] {
            precondition(KoreanLine(raw)!.text.utf8.elementsEqual("한글".utf8))
        }
        for invalid in [full + ".", "한\n글", "한\r글", "한\t글", "ㅏ", "ㅇㅏㄱㄱㅣ", "한[[skydive:", "한\u{200b}글"] {
            precondition(KoreanLine(invalid) == nil)
        }

        let characters = String(repeating: "가", count: 32)
        let eighty = String(repeating: "값", count: 20)
        let long = String(repeating: "한글", count: 100)
        let mixed = "지난 기획안에서 API v2.0의 A/B, C++ & Swift #1, 15% 할인 조건을 표로 정리해 줘!"
        // 32 characters / 80 strokes are opt-in routing thresholds in 79.
        // The default and non-allowlisted apps still need a full keyboard plan.
        for (query, count) in [(characters, 64), (characters + "가", 66),
                               (eighty, 80), (eighty + "1", 81),
                               (String(repeating: "값", count: 30), 120),
                               ("아이폰 18", 10), (long, 600)] {
            let line = KoreanLine(query)!
            precondition(line.keys!.keys.count == count)
            precondition(!line.canPaste(in: "com.apple.mobilenotes", allowed: false))
            precondition(!line.canPaste(in: "com.coupang.Coupang", allowed: true))
            precondition(!line.canPaste(in: "com.nhncorp.NaverSearch", allowed: true))
        }
        for query in ["USB 케이블", "아이폰 18 Pro", "메모 App 검색", "할인 12.5%", "책 2+1-3/4", "USB-C 2.0 허브", "가.,?!-/:;()&@#%*+=나", mixed] {
            let keys = KoreanLine(query)!.keys!
            let letters = keys.keys.enumerated().compactMap { keys.latin.contains($0.offset) ? $0.element : nil }
            precondition(String(letters) == query.filter { $0.isASCII && $0.isLetter })
        }
        for text in [long + "가", full, "사과🍎"] {
            precondition(KoreanLine(text)!.keys == nil)
        }
        for app in ["com.apple.mobilenotes", "com.iwilab.KakaoTalk", "com.openai.chat"] {
            for query in [characters, eighty, "아이폰 18 Pro", "ㅋㅋ", "ㄱㅅ"] {
                precondition(!KoreanLine(query)!.canPaste(in: app, allowed: true))
            }
            for query in [characters + "가", eighty + "1", mixed, long, long + "가", full, "사과🍎"] {
                let line = KoreanLine(query)!
                precondition(!line.canPaste(in: app, allowed: false))
                precondition(line.canPaste(in: app, allowed: true))
            }
        }
        for app: String? in ["ChatGPT", "com.openai.chat.other", "com.openai.Chat", "com.apple.mobilesafari",
                             "com.coupang.Coupang", "com.nhncorp.NaverSearch", "com.apple.mobilenotes.clone",
                             "com.iwilab.KakaoTalk.other", "unknown", nil] {
            for query in [mixed, full, "사과🍎"] {
                precondition(!KoreanLine(query)!.canPaste(in: app, allowed: true))
            }
        }
        print("Korean composition, 200-character keyboard, opt-in paste and single-line limits passed.")
    }
}

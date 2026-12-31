import Foundation

@main struct KoreanKeysTests {
    static func main() {
        for (raw, output) in [
            ("ㅎㅏㄴㄱㅡㄹ", "한글"), ("ㅇㅏㄴㄴㅕㅇ", "안녕"),
            ("ㄴㅏㅁㅜ", "나무"), ("ㄷㅏㄹㄱㅏ", "달가"), ("ㄱㅏㅂㅅ", "값"),
            ("ㄷㅏㄹㄱ", "닭"), ("ㅇㅣㄹㄱㄷㅏ", "읽다"), ("ㅇㅣㅅㅅㄷㅏ", "있다"),
            ("ㅅㅅㅏㅇㄲㅓㅍㅜㄹ", "쌍꺼풀"), ("ㄱㄱㅏ ㄷㄷㅗ ㅂㅂㅏ ㅈㅈㅏ", "까 또 빠 짜"),
            ("ㄱㅗㅏ ㅇㅗㅐ ㄴㅗㅣ ㅁㅜㅓ ㄱㅜㅔ ㄱㅜㅣ ㅇㅡㅣ", "과 왜 뇌 뭐 궤 귀 의"),
            (" ㅎㅏㄴㄱㅡㄹ USB-C 2.0 ① ㄱㅏㅂㅅ! ", " 한글 USB-C 2.0 ① 값! "),
            ("ㅎㅏㄴㄱㅡㄹ ㅋㅋ ㄱㅅ", "한글 ㅋㅋ ㄱㅅ"),
            (String(repeating: "ㅎㅏㄴㄱㅡㄹ", count: 100), String(repeating: "한글", count: 100))
        ] {
            let composed = HangulComposer.compose(raw)
            precondition(composed.utf8.elementsEqual(output.utf8), "Wrong output for \(raw)")
            precondition(HangulComposer.compose(composed) == output)
        }
        for literal in ["", "ㄱ", "ㅎㅎ", "ㅋㅋㅋ", "ㄱㅅ", "ㅏ", "ㄳ", "ㅏㄴ", "ㅎㅏㄴㅏㅏ",
                        "ㅇㅏㄱㄱㅣ", "gksrmf", "API 2.5%", "☀️", "한글 ㄱㅅ", "ＡＢＣ①"] {
            precondition(HangulComposer.compose(literal).utf8.elementsEqual(literal.utf8))
        }
        precondition(KoreanKeys(HangulComposer.compose("ㅎㅏㄴㄱㅡㄹ"))?.keys == Array("gksrmf"))
        precondition(KoreanKeys(HangulComposer.compose("ㅇㅏㄱㄱㅣ")) == nil)
        for (phrase, expected) in [
            ("쿠팡", "znvkd"), ("네이버 쇼핑", "spdlqj tyvld"),
            ("무선 이어폰", "antjs dldjvhs"), ("아이폰 18", "dkdlvhs 18"),
            (" 사과  값 ", " tkrhk  rkqt "),
            ("한글 12.5%", "gksrmf 12.5%"), ("한.,?!-/:;()&@#%*+=", "gks.,?!-/:;()&@#%*+="),
            ("쌍꺼풀", "TkdRjvnf"), ("읽다", "dlfrek"), ("닭", "ekfr"),
            ("얘 예", "dO dP"), ("있다", "dlTek"), ("힣", "glg"),
            ("ㅋㅋ ㄱㅅ ㅎㅎ", "zz rt gg"), ("한글 ㅋㅋ!", "gksrmf zz!"),
            ("ㄱㄲㄴㄷㄸㄹㅁㅂㅃㅅㅆㅇㅈㅉㅊㅋㅌㅍㅎ", "rRseEfaqQtTdwWczxvg")
        ] {
            precondition(KoreanKeys(phrase)?.keys == Array(expected))
            precondition(KoreanKeys(phrase.decomposedStringWithCanonicalMapping)?.keys == Array(expected))
        }
        for invalid in ["", "   ", "A", "1", "한글a", "한글~", "한글🍎", "한글\n",
                        "한글\r", "한글\t", "한글\0", "한글\u{200b}", "한글\u{a0}", "한글ㄱ", "ㅏ", "ㄴ안녕", "ㄳ", "ㄸㅗ",
                        "\u{1100}", "\u{1161}", "\u{11a8}", "ㄱㅏ", String(repeating: "한", count: 1366)] {
            precondition(KoreanKeys(invalid) == nil)
        }
        let mixed=KoreanKeys("가Rk2.5% 나",allowLatin:true)!
        precondition(mixed.keys==Array("rkRk2.5% sk") && mixed.latin==[2,3])
        precondition(KoreanKeys("API 2.5%",allowLatin:true)==nil)
        precondition(KoreanKeys("가R\n",allowLatin:true)==nil)
        // Compare every possible syllable with Foundation's decomposition,
        // independently mapping the resulting conjoining jamo by scalar.
        var jamo = [Unicode.Scalar: String]()
        func map(_ first: Int, _ codes: String) {
            for (index, code) in codes.split(separator: " ").enumerated() {
                jamo[Unicode.Scalar(first + index)!] = String(code)
            }
        }
        map(0x1100, "r R s e E f a q Q t T d w W c z x v g")
        map(0x1161, "k o i O j p u P h hk ho hl y n nj np nl b m ml l")
        map(0x11A8, "r R rt s sw sg e f fr fa fq ft fx fv fg a q qt t T d w c z x v g")
        let lead = Array("ㄱㄲㄴㄷㄸㄹㅁㅂㅃㅅㅆㅇㅈㅉㅊㅋㅌㅍㅎ")
        let mid = Array("ㅏㅐㅑㅒㅓㅔㅕㅖㅗㅘㅙㅚㅛㅜㅝㅞㅟㅠㅡㅢㅣ")
        let tail = Array("ㄱㄲㄳㄴㄵㄶㄷㄹㄺㄻㄼㄽㄾㄿㅀㅁㅂㅄㅅㅆㅇㅈㅊㅋㅌㅍㅎ")
        for value in 0xAC00...0xD7A3 {
            let syllable = String(Unicode.Scalar(value)!)
            let decomposed = syllable.decomposedStringWithCanonicalMapping
            let expected = decomposed.unicodeScalars.map { jamo[$0]! }.joined()
            precondition(KoreanKeys(syllable)?.keys == Array(expected))
            precondition(HangulComposer.compose(decomposed).utf8.elementsEqual(syllable.utf8))
            let parts = decomposed.unicodeScalars.map { Int($0.value) }
            var compat = String([lead[parts[0] - 0x1100], mid[parts[1] - 0x1161]])
            if parts.count == 3 { compat.append(tail[parts[2] - 0x11A8]) }
            precondition(HangulComposer.compose(compat).utf8.elementsEqual(syllable.utf8))
        }
        print("Korean composition, NFC and two-set positions passed for 11,172 syllables, search phrases and invalid inputs.")
    }
}

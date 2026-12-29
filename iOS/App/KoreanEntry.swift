import Foundation

/// Only Skydive's literal text commands can take this path. Validate the
/// entire line before the keyboard policy can split it into key batches.
struct KoreanLine {
    let text:String
    init?(_ input:Gesture) {
        guard case .text(let raw)=input,raw.utf8.count<=4096 else {return nil}
        let line=raw.precomposedStringWithCanonicalMapping
        guard line.utf8.count<=4096,!LaunchName.reserved(line),
              line.unicodeScalars.contains(where:{(0xAC00...0xD7A3).contains($0.value)}) else {return nil}
        for scalar in line.unicodeScalars {
            switch scalar.properties.generalCategory {
            case .control,.format,.lineSeparator,.paragraphSeparator,.privateUse,.unassigned:return nil
            default:break
            }
            switch scalar.value {
            case 0x1100...0x11FF,0x3130...0x318F,0xA960...0xA97F,0xD7B0...0xD7FF,0xFFA0...0xFFDC:return nil
            default:break
            }
        }
        text=line
    }
    static func steps(for input:Gesture)->[Gesture]? {
        if let line=KoreanLine(input) {return [.text(line.text)]}
        return FlightPolicy.steps(for:input)
    }
}

enum KoreanEntry {
    case clipboard
    case keyboard(KoreanKeys)
    static let chatGPT = "com.openai.chat"

    /// Never infer paste permission from an unknown app, a failed lookup,
    /// a long search string, or a keyboard failure. Match exact bundle IDs.
    static func choose(_ line:String,in bundle:String?)->Self? {
        if bundle=="com.apple.mobilenotes" || bundle=="com.iwilab.KakaoTalk" || bundle==chatGPT {
            return .clipboard
        }
        guard line.count<=32,let keys=KoreanKeys(line,allowLatin:true),keys.keys.count<=80 else {return nil}
        return .keyboard(keys)
    }

    static func limitExceeded(_ line:String)->Bool {
        line.count>32 || (KoreanKeys(line,allowLatin:true)?.keys.count ?? 0)>80
    }

    static func alias(_ raw:String)->(bundle:String,labels:[String])? {
        switch raw.lowercased().filter({!$0.isWhitespace}) {
        case "chatgpt","챗지피티","챗gpt","채팅지피티","챗쥐피티":
            return (chatGPT,["ChatGPT"])
        case "쿠팡","coupang":return ("com.coupang.Coupang",["쿠팡","Coupang"])
        case "네이버","naver","네이버쇼핑","navershopping":
            return ("com.nhncorp.NaverSearch",["네이버","NAVER"])
        default:return nil
        }
    }
}

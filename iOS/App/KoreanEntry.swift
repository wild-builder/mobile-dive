import Foundation

enum KoreanEntry {
    case clipboard
    case keyboard(KoreanKeys)

    /// Never infer paste permission from an unknown app, a failed lookup,
    /// a long search string, or a keyboard failure. Keep the previous route
    /// only for the two established document / draft destinations.
    static func choose(_ line:String,in bundle:String?)->Self? {
        if bundle=="com.apple.mobilenotes" || bundle=="com.iwilab.KakaoTalk" {
            return .clipboard
        }
        guard line.count<=32,let keys=KoreanKeys(line),keys.keys.count<=80 else {return nil}
        return .keyboard(keys)
    }

    static func alias(_ raw:String)->(bundle:String,labels:[String])? {
        switch raw.lowercased().filter({!$0.isWhitespace}) {
        case "쿠팡","coupang":return ("com.coupang.Coupang",["쿠팡","Coupang"])
        case "네이버","naver","네이버쇼핑","navershopping":
            return ("com.nhncorp.NaverSearch",["네이버","NAVER"])
        default:return nil
        }
    }
}

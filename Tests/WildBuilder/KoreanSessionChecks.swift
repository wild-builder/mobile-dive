import Foundation
import CoreGraphics

extension SessionChecks {
    // Synthetic key caps for deterministic checks of the real command handler.
    // ShoppingSimulator separately exercises UIKit's actual keyboard.
    static func board(_ layer:String)->CGImage {
        let ctx=CGContext(data:nil,width:400,height:870,bitsPerComponent:8,bytesPerRow:0,
                        space:CGColorSpaceCreateDeviceGray(),bitmapInfo:0)!
        func fill(_ x:Int,_ y:Int,_ width:Int,_ height:Int,_ gray:CGFloat) {
            ctx.setFillColor(gray:gray,alpha:1)
            ctx.fill(CGRect(x:x-width/2,y:870-y-height/2,width:width,height:height))
        }
        fill(200,435,400,870,0.13)
        fill(200,220,400,440,0.82)
        for (row,count) in [10,layer=="digits" ? 10:9,7].enumerated() {
            for key in 0..<count {
                let x=Int((200+(Double(key)-Double(count-1)*0.5)*39.2).rounded())
                let y=616+54*row
                fill(x,y,33,42,0.35)
                let vertical=row==1 && key==8
                let horizontal=layer=="ko" && row==2 && key==6
                fill(x,y,vertical ? 2:16,horizontal ? 2:16,1)
            }
        }
        fill(42,832,18,18,1)
        return ctx.makeImage()!
    }
    static func shoppingChecks(_ blank:CGImage) async throws {
        for (label,target) in [("쿠팡","com.coupang.Coupang"),("네이버 쇼핑","com.nhncorp.NaverSearch")] {
            let s=TestSession()
            s.frame=blank
            let opened=try await s.deliver(.open(label),id:s.ticket)
            precondition(opened && s.lastApp==target && s.switches==1)
        }
        precondition(KoreanEntry.alias("쿠팡이츠")==nil)
        guard case .clipboard=KoreanEntry.choose(String(repeating:"오늘",count:40),in:"com.apple.mobilenotes") else {
            preconditionFailure("Notes long text should still use paste")
        }
        let ko=board("ko"),english=board("english"),digits=board("digits")
        precondition(KoreanGrid.detect(ko)?.korean==true && KoreanGrid.detect(english)?.globe != nil)
        precondition(KoreanGrid.detect(digits)==nil && KoreanGrid.detect(digits,allowDigits:true)?.digits==true)
        precondition(KoreanGrid.detect(blank)==nil)
        for (app,words,count) in [("Coupang","무선 이어폰",13),("NAVER","주방 세제",10),("Other","아이폰 18",12)] {
            let s=TestSession(),driver=s.driver!
            driver.foreground=app
            s.frame=app=="NAVER" ? english:ko
            var numeric=false
            driver.onTap={x,y in
                if x<0.13 && y>0.93 {s.frame=ko}
                if x<0.10 && y>0.85 && y<0.92 {numeric.toggle();s.frame=numeric ? digits:ko}
                precondition(y<0.84 || x<0.70,"never touch Search/Return")
            }
            s.perform={try await s.deliver($0,id:s.ticket)}
            for id in ["query","query","replay"] {
                s.present()
                let action:[String:Any]=["op":"ready","command_id":id,"command":["type":"computer.text","text":words]]
                try await s.message(["type":"computer.commands","updates":[action]])
            }
            precondition(s.receipts["query"]?["status"] as? String=="succeeded")
            precondition(s.receipts["replay"]?["status"] as? String=="failed")
            precondition(s.inputCounts["keyboard"]==1 && driver.pasted.isEmpty && !numeric)
            precondition(driver.attempts==count+(app=="NAVER" ? 1:0))
        }
        for mode in ["blank","changed","timeout","uncertain","unsupported","too-long","lost-grid"] {
            let s=TestSession(),driver=s.driver!
            s.frame=mode=="blank" ? blank:ko
            driver.foreground="Coupang"
            if mode=="uncertain" {driver.result = .uncertain}
            driver.onTap={_,_ in
                if mode=="changed" {driver.top=55}
                if mode=="timeout" {s.now+=30}
                if mode=="lost-grid" {s.frame=blank}
            }
            let text=mode=="unsupported" ? "한글!" : mode=="too-long" ? String(repeating:"가",count:33):"주방 세제"
            let ok=try await s.deliver(.text(text),id:s.ticket)
            precondition(!ok && driver.pasted.isEmpty && driver.attempts<=1)
        }
        print("Shopping: Coupang and NAVER mock destinations, digits, globe, replay and interruption checks passed with zero paste calls")
    }
    static func chatChecks(_ fixture:CGImage) async throws {
        let prompt=String(repeating:"이 대화의 API v2.0 & Swift/C++ (#1) 변경을 QA@team 기준으로 정리해 줘! [비중 25%] ",count:6)
        func update(_ id:String,_ body:[String:Any])->[String:Any] {
            ["op":"ready","command_id":id,"command":body]
        }
        func session()->TestSession {
            let s=TestSession()
            s.frame=fixture
            s.driver!.foreground="chatgpt"
            s.perform={try await s.deliver($0,id:s.ticket)}
            s.present()
            return s
        }
        let text=update("prompt",["type":"computer.text","text":prompt.decomposedStringWithCanonicalMapping])
        let enter=update("return",["type":"computer.press","key":"enter"])
        func tap(_ id:String)->[String:Any] {update(id,["type":"computer.click","x":621,"y":891])}
        for label in ["ChatGPT","챗지피티","챗 GPT"] {
            let s=session()
            let opened=try await s.deliver(.open(label),id:s.ticket)
            precondition(opened && s.lastApp=="com.openai.chat")
            s.driver!.chatBundle="com.openai.chat.clone"
            let clone=try await s.deliver(.open(label),id:s.ticket)
            precondition(!clone)
        }
        for mode in ["wrong-bundle","switched","hidden","unresolved","draft-only-test"] {
            let s=session(),d=s.driver!
            if mode=="wrong-bundle" {d.chatBundle="com.openai.chat.clone"}
            if mode=="switched" {d.top=88}
            if mode=="hidden" {s.frame=sample([],light:false)}
            if mode=="unresolved" {d.foreground="Other"}
            if mode=="draft-only-test" {s.draftTest=true}
            try await s.message(["type":"computer.commands","updates":[text]])
            precondition(d.attempts==0 && d.pasted.isEmpty)
        }
        for mode in ["send","changed","stale","hidden","uncertain","enter","repeat","draft"] {
            let s=session(),d=s.driver!
            if mode=="uncertain" {d.result = .uncertain}
            var batch=[text,text]
            if mode != "draft" {batch += [enter,tap("premature")]}
            try await s.message(["type":"computer.commands","updates":batch])
            precondition(d.pasted.count==1 && d.pasted[0].utf8.elementsEqual(prompt.utf8) && d.attempts==0)
            precondition(s.receipts["prompt"]?["status"] as? String==(mode=="uncertain" ? "failed":"succeeded"))
            if mode=="draft" || mode=="uncertain" {continue}
            precondition(s.receipts["premature"]?["status"] as? String=="failed")
            s.present()
            s.sent=[(captured:mode=="stale" ? s.fenceAt-0.01:s.sentAt,at:s.sentAt)]
            if mode=="changed" {d.top=88}
            if mode=="hidden" {s.frame=sample([],light:false)}
            let next:[String:Any]
            switch mode {
            case "enter":next=update("next",["type":"computer.press","key":"enter"])
            case "repeat":next=update("next",["type":"computer.text","text":prompt])
            default:next=tap("next")
            }
            try await s.message(["type":"computer.commands","updates":[next,next,tap("extra")]])
            precondition(d.pasted.count==1 && d.attempts==(mode=="send" ? 1:0),mode)
            precondition(s.receipts["next"]?["status"] as? String==(mode=="send" ? "succeeded":"failed"),mode)
        }
        print("PASS ChatGPT aliases, mixed NFC prompt, draft, new-frame send tap, stale/hidden/changed app and replay guards")
    }
    static func pasteChecks(_ fixture:CGImage) async throws {
        func command(_ id:String,_ body:[String:Any])->[String:Any] {
            ["op":"ready","command_id":id,"command":body]
        }
        let korean="오늘은 퇴근길에 도서관에 들러서 지난주에 빌렸던 책을 반납하고 저녁에는 가족과 함께 공원을 산책할 예정입니다"
        for invalid in ["한글\n다음","한글\r","한글\t","한글\u{2028}","한글\u{202e}","한글\0","한글ㄱ","ㄱㅏ","한글\u{e000}",String(repeating:"가",count:1366)] {
            precondition(KoreanLine(.text(invalid))==nil && KoreanLine.steps(for:.text(invalid))==nil)
        }
        precondition(KoreanLine(.open("카카오톡"))==nil && KoreanLine(.text("plain text"))==nil)
        for words in [korean,String(repeating:korean+" 12:30 ABC. ",count:4),"  안녕하세요  "] {
            let ko=TestSession()
            ko.frame=fixture
            ko.perform={try await ko.deliver($0,id:ko.ticket)}
            let body=["type":"computer.text","text":words.decomposedStringWithCanonicalMapping]
            for key in ["first","first","again"] {
                ko.present()
                try await ko.message(["type":"computer.commands","updates":[command(key,body)]])
            }
            precondition(ko.receipts["first"]?["status"] as? String=="succeeded")
            precondition(ko.receipts["again"]?["status"] as? String=="failed")
            precondition(ko.driver!.pasted.count==1 && ko.driver!.pasted[0].utf8.elementsEqual(words.utf8))
            precondition(ko.driver!.attempts==0 && ko.inputCounts["paste"]==1 && ko.inputCounts["paste-chars"]==words.count)
        }
        for outcome in [TestDriver.Outcome.uncertain,.sent] {
            let draft=TestSession()
            draft.frame=fixture
            draft.draftTest=true
            draft.present()
            let spy=draft.driver!
            func attempt(_ input:Gesture,_ expected:Bool=false) async throws {
                let delivered=try await draft.deliver(input,id:draft.ticket)
                precondition(delivered==expected)
            }
            try await attempt(.text(korean))
            try await attempt(.open("메모"))
            try await attempt(.tap(0.2,0.3))
            try await attempt(.open("카카오톡"),true)
            try await attempt(.open("카카오톡"))
            try await attempt(.enter)
            try await attempt(.erase)
            try await attempt(.text("abc"))
            spy.foreground="메모"
            try await attempt(.text(korean))
            spy.foreground="카카오톡"
            spy.top=77
            try await attempt(.text(korean))
            spy.top=42
            spy.result=outcome
            try await attempt(.text(korean),outcome == .sent)
            try await attempt(.enter)
            try await attempt(.tap(0.8,0.5))
            draft.now+=30
            try await attempt(.text(korean+" 추가"))
            precondition(spy.attempts==1 && spy.pasted==[korean])
        }
        print("Korean paste, NFC, long lines, replay, focus and draft-only guard passed")
    }
}

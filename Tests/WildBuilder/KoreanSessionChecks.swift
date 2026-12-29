import Foundation
import CoreGraphics

extension SessionChecks {
    // Synthetic key caps for deterministic checks of the real command handler.
    // ShoppingSimulator separately exercises UIKit's actual keyboard.
    static func board(_ layer:String,letterKey:Bool=true)->CGImage {
        let ctx=CGContext(data:nil,width:400,height:870,bitsPerComponent:8,bytesPerRow:0,
                        space:CGColorSpaceCreateDeviceGray(),bitmapInfo:0)!
        func fill(_ x:Int,_ y:Int,_ width:Int,_ height:Int,_ gray:CGFloat) {
            ctx.setFillColor(gray:gray,alpha:1)
            ctx.fill(CGRect(x:x-width/2,y:870-y-height/2,width:width,height:height))
        }
        fill(200,435,400,870,0.13)
        fill(200,220,400,440,0.82)
        let numeric=layer=="digits" || layer=="symbols"
        for (row,count) in [10,numeric ? 10:9,numeric ? 5:7].enumerated() {
            for key in 0..<count {
                let pitch=numeric && row==2 ? 55.2:39.2
                let x=Int((200+(Double(key)-Double(count-1)*0.5)*pitch).rounded())
                let y=616+54*row
                fill(x,y,Int(pitch)-6,42,0.35)
                if numeric {
                    switch (row,key) {
                    case (0,9): fill(x,y,10,layer=="symbols" ? 6:16,1)
                    case (1,3): fill(x,y,layer=="symbols" ? 11:3,layer=="symbols" ? 4:14,1)
                    case (2,2): fill(x,y,9,16,1)
                    case (2,3): fill(x,y,3,16,1)
                    default: fill(x,y,11,16,1)
                    }
                    continue
                }
                let vertical=row==1 && key==8
                let horizontal=layer=="ko" && row==2 && key==6
                fill(x,y,vertical ? 2:16,horizontal ? 2:16,1)
            }
        }
        if numeric && letterKey {fill(30,778,18,12,1)}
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
            let text=mode=="unsupported" ? "한글🍎" : mode=="too-long" ? String(repeating:"가",count:33):"주방 세제"
            let ok=try await s.deliver(.text(text),id:s.ticket)
            precondition(!ok && driver.pasted.isEmpty && driver.attempts<=1)
        }
        print("Shopping: Coupang and NAVER mock destinations, digits, globe, replay and interruption checks passed with zero paste calls")
    }
    static func recoveryInputChecks(_ fixture:CGImage) async throws {
        let ko=board("ko"),digits=board("digits"),symbols=board("symbols")
        func search(_ frame:CGImage)->TestSession {
            let s=TestSession()
            s.driver!.foreground="Other"
            s.frame=frame
            return s
        }
        // A missing keyboard has written nothing. An explicit retry must work,
        // even when the next keyboard animation exceeds the old 850 ms limit.
        let retry=search(fixture)
        let absent=try await retry.deliver(.text("가"),id:retry.ticket)
        precondition(!absent && retry.lastKoreanLine==nil && SoriInputIssue.last == .keyboard)
        precondition(retry.driver!.attempts==0 && retry.driver!.pasted.isEmpty)
        let arrival=Task { @MainActor in
            try await Task.sleep(for:.milliseconds(1000))
            retry.frame=ko
        }
        let arrived=try await retry.deliver(.text("가"),id:retry.ticket)
        try await arrival.value
        precondition(arrived && SoriInputIssue.last==nil && retry.driver!.attempts==2)
        let duplicate=try await retry.deliver(.text("가"),id:retry.ticket)
        precondition(!duplicate && retry.driver!.attempts==2)

        // A missing tap receipt may mean the first Korean key was delivered.
        // Simulate a fresh screen after recovery, then replay the old packet
        // with a dependent edit and Return. None may reach the phone.
        let partial=search(ko),driver=partial.driver!
        partial.perform={try await partial.deliver($0,id:partial.ticket)}
        driver.result = .uncertain
        let edit:[String:Any]=["op":"ready","command_id":"ko-failed","command":["type":"computer.text","text":"가방"]]
        partial.present()
        try await partial.message(["type":"computer.commands","updates":[edit]])
        precondition(partial.touchRefreshes==1 && driver.attempts==1)
        driver.result = .sent
        partial.present()
        let follow:[String:Any]=["op":"ready","command_id":"ko-follow","command":["type":"computer.text","text":"새 글"]]
        let submit:[String:Any]=["op":"ready","command_id":"ko-submit","command":["type":"computer.press","key":"enter"]]
        try await partial.message(["type":"computer.commands","updates":[edit,follow,submit]])
        for id in ["ko-failed","ko-follow","ko-submit"] {
            precondition(partial.receipts[id]?["status"] as? String=="failed")
        }
        precondition(driver.attempts==1 && partial.touchRefreshes==1 && driver.pasted.isEmpty)
        print("Korean recovery: uncertain key, retry, dependent text and Return fail closed")

        // Receipt latency must not reduce the replay window. Even a lost
        // receipt for the first key means it could have reached the editor.
        for outcome in [TestDriver.Outcome.sent,.uncertain] {
            let s=search(ko),d=s.driver!
            d.result=outcome
            d.onTap={_,_ in if d.attempts==0 {s.now+=4}}
            let ok=try await s.deliver(.text("가"),id:s.ticket)
            precondition(ok==(outcome == .sent))
            precondition(s.touchRefreshes == (outcome == .uncertain ? 1 : 0))
            let attempts=d.attempts
            s.now+=17
            let replay=try await s.deliver(.text("가"),id:s.ticket)
            precondition(!replay && attempts==d.attempts && d.pasted.isEmpty)
            s.now+=4
            d.result = .sent
            let later=try await s.deliver(.text("가"),id:s.ticket)
            precondition(later && d.attempts==attempts+2)
        }
        let words=String(repeating:"오늘",count:20)
        for mode in ["localized","clone","blank","moved"] {
            let s=search(fixture),d=s.driver!
            d.foreground=mode=="localized" ? "Notes": "메모"
            d.exactID=mode=="clone" ? "com.apple.mobilenotes.other" : "com.apple.mobilenotes"
            if mode=="blank" {d.onLookup={s.frame=sample([],light:false)}}
            if mode=="moved" {d.onLookup={d.top=77}}
            let ok=try await s.deliver(.text(words),id:s.ticket)
            precondition(ok==(mode=="localized") && d.attempts==0 && d.pasted==(ok ? [words]:[]))
            if !ok {precondition(SoriInputIssue.last == (mode=="clone" ? .length : .destination))}
        }
        for mode in ["unsupported","wrong-language","stale"] {
            let s=search(ko),d=s.driver!
            let text=mode=="unsupported" ? "가🍎" : mode=="wrong-language" ? "가 Pro":"가"
            d.onTap={x,y in
                if mode=="wrong-language" {
                    precondition(x<0.13 && y>0.93,"only the globe before a verified transition")
                    s.frame=board("english")
                } else {s.lastFrameAt=0}
            }
            let ok=try await s.deliver(.text(text),id:s.ticket)
            precondition(!ok && d.pasted.isEmpty && d.attempts==(mode=="unsupported" ? 0:1))
            if mode=="stale" {
                precondition(SoriInputIssue.last == .interrupted)
                s.lastFrameAt=1e9
                let replay=try await s.deliver(.text(text),id:s.ticket)
                precondition(!replay && d.attempts==1)
            } else {
                precondition(s.lastKoreanLine==nil && SoriInputIssue.last == (mode=="unsupported" ? .characters : .layout))
            }
        }
        for app in ["Other","메모","카카오톡"] {
            let s=search(ko),d=s.driver!
            d.foreground=app
            var numeric=false
            d.onTap={x,y in
                precondition(y<0.84 || x<0.70,"do not tap Search/Return")
                if x<0.10 && y>0.85 && y<0.92 {numeric.toggle();s.frame=numeric ? digits:ko}
                if numeric && x<0.10 && y>0.80 && y<0.85 {s.frame=symbols}
            }
            s.perform={try await s.deliver($0,id:s.ticket)}
            s.present()
            let text="가 1.5%"
            let actions:[[String:Any]]=[
                ["op":"ready","command_id":"query","command":["type":"computer.text","text":text]],
                ["op":"ready","command_id":"return","command":["type":"computer.press","key":"enter"]],
                ["op":"ready","command_id":"touch","command":["type":"computer.click","x":621,"y":891]]
            ]
            try await s.message(["type":"computer.commands","updates":actions])
            precondition(s.receipts["query"]?["status"] as? String=="succeeded")
            for id in ["return","touch"] {precondition(s.receipts[id]?["status"] as? String=="failed")}
            precondition(!numeric && d.pasted==(app=="Other" ? []:[text]) && d.attempts==(app=="Other" ? 10:0))
        }
        print("PASS delayed keyboard, explicit retry, stale screen, exact destination, mixed preflight, symbol layers and same-packet guards")
    }
    static func zeroInputChecks(_ fixture:CGImage) async throws {
        let ko=board("ko")
        func search()->TestSession {
            let s=TestSession()
            s.frame=ko
            s.driver!.foreground="Other"
            return s
        }
        // The globe disappears briefly on a language change. A verified
        // English start only needs EN → KO and KO → EN for this request.
        let globe=CGPoint(x:0.105,y:0.955)
        var english=KoreanGrid(korean:false,top:0.7,pitch:0.062,globe:globe)
        english.qwerty=true
        var flips=0,typedKeys=0,delayed=0
        let typing=KoreanTyping(active:{true},read:{_ in
            if flips != 1 {return english}
            delayed+=1
            return KoreanGrid(korean:true,top:0.7,pitch:0.062,globe:delayed<=3 ? nil:globe)
        },tap:{ point,grid in
            if point==globe {
                precondition(grid.globe==globe && typedKeys==(flips==0 ? 0:2))
                flips+=1
            } else {
                precondition(delayed>3 && grid.korean==(typedKeys<2))
                typedKeys+=1
            }
            return .sent
        })
        let result=try await typing.enter(KoreanKeys("가a",allowLatin:true)!)
        precondition(result == .sent && flips==2 && typedKeys==3)
        // A late receipt is not the beginning of a tap. The keyboard image
        // may be delivered before the receipt and then remain completely idle.
        for fresh in [true,false] {
            let s=search(),d=s.driver!
            s.frame=fixture
            d.began=s.now
            d.onTap={_,_ in
                if d.attempts==0 {
                    s.now+=0.05
                    s.lastFrameAt=fresh ? s.now : d.began!-0.01
                    s.frame=ko
                    s.now+=0.10
                } else {s.lastFrameAt=1e9}
            }
            let clicked=try await s.deliver(.tap(0.5,0.25),id:s.ticket)
            precondition(clicked && s.lastFrameAt<s.tapped)
            d.began=nil
            let typed=try await s.deliver(.text("가"),id:s.ticket)
            precondition(typed==fresh && d.attempts==(fresh ? 3:1) && d.pasted.isEmpty)
        }
        for mode in ["once","before","missing","changed","shift","partial","ambiguous"] {
            let s=search(),d=s.driver!
            let text=mode=="shift" ? "까":"가"
            if mode=="once" {d.missing=[2]}
            if mode=="before" {d.missing=[1]}
            if mode=="missing" {d.missing=[2,3]}
            if mode=="changed" {d.result = .changed}
            if mode=="ambiguous" {d.result = .uncertain}
            if mode=="shift" || mode=="partial" {d.missing=[3,4]}
            let first=try await s.deliver(.text(text),id:s.ticket)
            let complete=mode=="once" || mode=="before"
            let mayHaveTyped=complete || mode=="partial" || mode=="ambiguous"
            precondition(first==complete && (s.lastKoreanLine != nil)==mayHaveTyped,mode)
            if complete {precondition(d.reads==4 && d.attempts==2)}
            if mode=="missing" {precondition(d.attempts==0 && SoriInputIssue.last == .waiting)}
            let count=d.attempts
            d.missing=[]
            d.result = .sent
            let next=try await s.deliver(.text(text),id:s.ticket)
            precondition(next == !mayHaveTyped && d.pasted.isEmpty,mode)
            precondition(d.attempts-count==(mayHaveTyped ? 0:mode=="shift" ? 3:2),mode)
        }
        for layer in ["digits","symbols","keypad","stuck"] {
            let s=search(),d=s.driver!
            let pad=layer=="keypad",stuck=layer=="stuck"
            s.frame=board(layer=="symbols" ? "symbols":"digits",letterKey:!pad)
            d.onTap={x,y in
                if d.attempts==0 {
                    precondition(x<0.1 && y>0.85 && y<0.92)
                    if !stuck {s.frame=ko}
                }
            }
            let typed=try await s.deliver(.text("가"),id:s.ticket)
            precondition(typed == (!pad && !stuck) && d.pasted.isEmpty)
            precondition(d.attempts==(pad ? 0:stuck ? 1:3))
            if pad || stuck {precondition(s.lastKoreanLine==nil)}
        }
        for (words,stale,issue) in [("한글\n",false,SoriInputIssue.singleLine),("한글",true,.waiting),("한글ㄱ",false,.singleLine)] {
            let s=search()
            s.perform={try await s.deliver($0,id:s.ticket)}
            s.present()
            if stale {s.sentAt=s.now-3}
            SoriInputIssue.last=nil
            let command:[String:Any]=["op":"ready","command_id":"blocked","command":["type":"computer.text","text":words]]
            try await s.message(["type":"computer.commands","updates":[command]])
            precondition(s.receipts["blocked"]?["status"] as? String=="failed")
            precondition(SoriInputIssue.last==issue && s.driver!.attempts==0 && s.driver!.pasted.isEmpty)
        }
        print("PASS no-input recovery, first-key uncertainty, delayed focus receipt, missing identity, number/symbol start and preflight guidance")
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
            // frameSent also raises the command arrival fence. A stale picture
            // predates the edit itself, even when delivered after rendering.
            guard let editTime=s.captureCutoff else {preconditionFailure("Missing draft fence")}
            s.present()
            precondition(s.fenceAt > editTime)
            s.sent=[(captured:mode=="stale" ? editTime-0.01:s.sentAt,at:s.sentAt)]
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

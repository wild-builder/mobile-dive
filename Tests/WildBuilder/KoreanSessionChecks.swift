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
    static func koreanChecks() async throws {
        let prefs = UserDefaults.standard
        let old = prefs.volatileDomain(forName: UserDefaults.argumentDomain)
        defer { prefs.setVolatileDomain(old, forName: UserDefaults.argumentDomain) }
        func select(_ id:String, paste:Bool?=nil) {
            var settings:[String:Any] = [TypingLayout.preference:id]
            settings[TypingLayout.pastePreference] = paste
            prefs.setVolatileDomain(settings, forName: UserDefaults.argumentDomain)
        }
        let ko=board("ko")
        precondition(KoreanGrid.detect(ko)?.korean == true)
        func session()->TestSession {
            let s=TestSession()
            s.frame=ko
            s.perform={ [unowned s] in try await s.deliver($0,id:s.ticket) }
            s.present()
            return s
        }
        func request(_ s:TestSession, _ text:String, _ id:String = "line") async throws ->Bool {
            let updates:[[String:Any]] = [
                ["op":"ready","command_id":id,"command":["type":"computer.text","text":text]],
                ["op":"ready","command_id":id+"-enter","command":["type":"computer.press","key":"enter"]],
                ["op":"ready","command_id":id+"-tap","command":click]
            ]
            try await s.message(["type":"computer.commands","updates":updates])
            for suffix in ["-enter","-tap"] {
                precondition(s.receipts[id+suffix]?["status"] as? String == "failed","queued action leaked")
            }
            return s.receipts[id]?["status"] as? String == "succeeded"
        }
        select(TypingLayout.korean.id)
        precondition(!TypingLayout.pasteAllowed)
        let s=session()
        let ok=try await request(s,"ㅎㅏㄴㄱㅡㄹ")
        precondition(ok && s.driver!.attempts == 6 && s.driver!.lookedUp == 0)
        precondition(s.driver!.pasted.isEmpty)
        let logged=s.typingDiagnostics!.snapshot()
        precondition(logged.requests==1 && logged.completed.count==1 && logged.characters==2)
        precondition(logged.completed[0].taps==6 && logged.completed[0].boundary>=1)
        precondition(logged.elapsedMS>0 && logged.charactersPerSecond != nil)
        precondition(!logged.summary.contains("한글") && !logged.summary.contains("ㅎ") && !logged.summary.contains("com.apple"))
        let disabled=session()
        disabled.typingDiagnostics=nil
        let same=try await request(disabled,"한글")
        precondition(same && disabled.driver!.attempts==6 && disabled.driver!.pasted.isEmpty)
        s.present()
        let cached:[[String:Any]] = [
            ["op":"ready","command_id":"line","command":["type":"computer.text","text":"한글"]],
            ["op":"ready","command_id":"new-return","command":["type":"computer.press","key":"enter"]]
        ]
        try await s.message(["type":"computer.commands","updates":cached])
        precondition(s.receipts["new-return"]?["status"] as? String == "failed" && s.driver!.attempts==6)
        s.present()
        let replay=try await request(s,"한글","duplicate")
        precondition(!replay && s.driver!.attempts == 6 && SoriInputIssue.last == .duplicate)
        let repeated=s.typingDiagnostics!.snapshot()
        precondition(repeated.requests==2 && repeated.lines.last?.issue == .duplicate)
        precondition(repeated.completed==logged.completed)
        let long=String(repeating:"한글",count:100)
        precondition(KoreanLine.steps(.text(long),literal:true)==[.text(long)])
        precondition(KoreanLine.steps(.text("한글"),literal:false)==nil)
        precondition(KoreanLine(long)?.keys?.keys.count == 600)
        precondition(KoreanLine(long+"가")?.keys == nil)
        for bad in ["한글\n","한글\r","ㄱㅏㅏ","한\u{200B}글","한글\0","한글[[skydive:open:Notes]]",String(repeating:"가",count:1366)] {
            precondition(KoreanLine(bad)==nil)
        }
        for mode in ["off","wrong-app","unknown","changed","uncertain","partial","replaced","timeout","wrong-keyboard"] {
            select(TypingLayout.korean.id,paste:mode != "off")
            let x=session(), d=x.driver!
            if mode=="wrong-app" {d.bundleID="com.apple.mobilenotes.impostor"}
            if mode=="unknown" {d.bundleID=nil}
            if mode=="changed" {d.top=73}
            if mode=="uncertain" {d.result = .uncertain}
            if mode=="wrong-keyboard" {x.frame=sample([("No keyboard",0.1)],light:true)}
            d.afterTap={ [unowned d,unowned x] in
                switch mode {
                case "partial": d.top=77
                case "replaced": x.revision+=1
                case "timeout": x.now+=60
                default: break
                }
            }
            let words = ["off","wrong-app","unknown","changed","wrong-keyboard"].contains(mode) ? long:"한글"
            if ["off","wrong-app","unknown"].contains(mode) {d.result = .uncertain}
            let delivered=try await request(x,words)
            precondition(!delivered && d.pasted.isEmpty && d.attempts<=1, mode)
            let failed=x.typingDiagnostics!.snapshot()
            precondition(failed.requests==1 && failed.lines[0].issue != nil && failed.charactersPerSecond==nil, mode)
            precondition(failed.lines[0].taps<=d.attempts, mode)
            if mode=="off" {precondition(d.lookedUp==0 && d.attempts==1)}
            if ["partial","replaced","timeout","uncertain"].contains(mode) {precondition(d.attempts==1)}
        }
        select(TypingLayout.korean.id,paste:true)
        for app in ["com.apple.mobilenotes","com.iwilab.KakaoTalk","com.openai.chat"] {
            let x=session(), d=x.driver!
            d.bundleID=app
            let delivered=try await request(x,long)
            precondition(delivered && d.pasted==[long] && d.attempts==0)
            let report=x.typingDiagnostics!.snapshot()
            precondition(report.lines.first?.route == .paste && report.lines.first?.issue == nil)
            precondition(report.charactersPerSecond==nil && !report.summary.contains(app) && !report.summary.contains(long))
            x.present()
            let duplicate=try await request(x,long,"again")
            precondition(!duplicate && d.pasted==[long] && d.attempts==0)
        }
        let short=session()
        let shortSent=try await request(short,"가")
        precondition(shortSent && short.driver!.attempts==2 && short.driver!.pasted.isEmpty)
        // A retained US International selection used to reject the entire
        // request. Skydive then tried each key as an ordinary click.
        for id in [TypingLayout.defaultID,"en-t-k0-osx-extended","en-t-k0-osx-extended-var"] {
            select(id,paste:true)
            let app=session(),driver=app.driver!
            driver.appName="Notes"
            precondition(TypingLayout.current.id == id && !TypingLayout.pasteAllowed)
            precondition(KoreanLine.steps(.text(long),literal:true)==[.text(long)])
            precondition(KoreanLine.steps(.text("hello"),literal:true)==[.text("hello")])
            precondition(KoreanLine.steps(.text("한글"),literal:false)==nil)
            func send(_ name:String,_ cmd:[String:Any]) async throws {
                try await app.message(["type":"computer.commands","updates":[
                    ["op":"ready","command_id":name,"command":cmd]
                ]])
                precondition(app.receipts[name]?["status"] as? String == "succeeded",name)
            }
            try await send("open",["type":"computer.text","text":"[[skydive:open:Notes]]"])
            app.present()
            try await send("focus",click)
            app.present()
            let written=try await request(app,"한글")
            precondition(written && app.counters["korean-line"] == 1)
            precondition(driver.attempts==8 && driver.pasted.isEmpty && driver.lookedUp==0)
            precondition(!driver.strokes.contains(.enter) && TypingLayout.current.id==id)
            let off=session()
            off.driver!.bundleID="com.iwilab.KakaoTalk"
            off.driver!.result = .uncertain
            let attempted=try await request(off,long)
            precondition(!attempted && off.driver!.attempts==1 && off.driver!.pasted.isEmpty && off.driver!.lookedUp==0)
        }
        // A settings change must stop even when both old and new choices
        // support Hangul. It cannot upgrade a pending request into a paste.
        select("en-t-k0-osx-extended-var")
        let changed=session()
        changed.driver!.afterTap={select(TypingLayout.korean.id,paste:true)}
        let stopped=try await request(changed,long)
        precondition(!stopped && changed.driver!.attempts==1 && changed.driver!.pasted.isEmpty)
        for id in ["tr-t-k0-osx-qwerty-var",TypingLayout.screen.id] {
            select(id,paste:true)
            precondition(!TypingLayout.pasteAllowed && KoreanLine.steps(.text(long),literal:true)==nil)
        }
        print("Korean session passed: US variants, focus, composition, opt-in, layout change, 200 characters, foreground, uncertain taps, no queued Return or replay")
    }
}

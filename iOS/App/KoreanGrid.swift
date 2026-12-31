import CoreGraphics
import Foundation

/// Full-width, portrait Apple two-set keyboard. Locate three staggered
/// rows in the current frame, rather than hard-coding the keyboard height.
struct KoreanGrid: Sendable {
    let korean:Bool
    let top:Double
    let pitch:Double
    let globe:CGPoint?
    var digits=false
    var symbols=false
    var letters:CGPoint?=nil
    // Also true on the Korean Shift layer (ㅃ, ㅉ, ㄸ, ㄲ, ㅆ, ㅒ, ㅖ).
    var uppercase=false
    var qwerty=false
    static let rows=["qwertyuiop","asdfghjkl","zxcvbnm"]
    private static let width=400

    static func detect(_ image:CGImage,allowDigits:Bool=false)->Self? {
        let w=width,h=image.height*w/image.width
        guard (680...960).contains(h) else {return nil}
        let cut=h/2
        var pixels=[UInt8](repeating:0,count:w*(h-cut))
        let drawn=pixels.withUnsafeMutableBytes { raw in
            guard let ctx=CGContext(data:raw.baseAddress,width:w,height:h-cut,bitsPerComponent:8,
                bytesPerRow:w,space:CGColorSpaceCreateDeviceGray(),bitmapInfo:0) else {return false}
            ctx.interpolationQuality = .low
            ctx.draw(image,in:CGRect(x:0,y:0,width:w,height:h))
            return true
        }
        guard drawn else {return nil}
        @inline(__always) func gray(_ x:Int,_ y:Int)->Int {Int(pixels[(y-cut)*w+x])}
        // A gap has two sides with similar contrast. Ignore the outermost
        // edges, which differ across iOS versions and accessibility settings.
        func run(_ row:Int,_ from:Int,_ to:Int)->[(Int,Int)] {
            let gaps:[[Int]]=[[82,121,161,200,239,279,318],[101,141,180,220,259,299],[102,141,180,220,259,298]]
            let xs=gaps[row]
            var start=0,intervals=[(Int,Int)]()
            for y in max(cut,from)...min(h-1,to) {
                var bright=0,dark=0
                for x in xs {
                    let a=gray(x-8,y),b=gray(x+8,y)
                    let c=gray(x,y)
                    if min(a,b)-c>=10 {bright+=1}
                    if c-max(a,b)>=10 {dark+=1}
                }
                if max(bright,dark)>=xs.count-2 {
                    if start==0 { start=y }
                } else if start>0 {
                    if (22...59).contains(y-start) {intervals.append(((y+start)/2,y-start))}
                    start=0
                }
            }
            return intervals
        }
        let candidates=run(0,cut+8,h-154)
        for (a,_) in candidates {
            func glyph(_ x:Int,_ y:Int)->(w:Int,h:Int,count:Int) {
                let back=(gray(x-12,y-13)+gray(x+12,y+13)+gray(x-12,y+13)+gray(x+12,y-13))/4
                var left=20,right = -20,low=20,high = -20,count=0
                for dy in -13...13 {
                    for dx in -12...12 where abs(gray(x+dx,y+dy)-back)>62 {
                        count+=1;left=min(left,dx);right=max(right,dx);low=min(low,dy);high=max(high,dy)
                    }
                }
                return (max(0,right-left+1),max(0,high-low+1),count)
            }
            // Two aligned rows alone also match a table or the wrong number
            // plane. Confirm the shared ? and ! keys and use 9, 0, ; versus
            // +, =, ~ to distinguish the two planes before allowing a tap.
            if allowDigits,let (b,_)=run(0,a+16,a+92).first,(43...66).contains(b-a) {
                let step=b-a,c=b+step
                guard Double(c)+1.6*Double(step)<Double(h) else {continue}
                let question=glyph(200,c),bang=glyph(255,c)
                guard (6...15).contains(question.w),question.h>=11,
                      (1...6).contains(bang.w),bang.h>=11 else {continue}
                let nine=glyph(337,a),zero=glyph(376,a),semi=glyph(141,b)
                let digits=nine.h>=13 && zero.h>=13 && semi.w<=7 && semi.h>=10
                let symbols=nine.w>=8 && nine.h>=8 && zero.w>=7 && (3...9).contains(zero.h) &&
                    semi.w>=7 && (2...8).contains(semi.h)
                guard digits || symbols else {continue}
                // Only the full number/symbol layer has a labelled return
                // to letters here. A dedicated number pad must never be tapped.
                let bottom=a+3*step
                let key=glyph(30,bottom)
                let letters:CGPoint? = key.w>=12 && key.h>=9 && key.count>=30
                    ? CGPoint(x:0.074,y:Double(bottom)/Double(h)) : nil
                return Self(korean:false,top:Double(a)/Double(h),pitch:Double(step)/Double(h),
                            globe:nil,digits:true,symbols:symbols,letters:letters)
            }
            guard let (b,_)=run(1,a+16,a+92).first,(43...66).contains(b-a),
                  let (c,_)=run(2,b+16,b+92).first,abs(c-b-(b-a))<=4 else {continue}
            let step=Double(c-a)/2
            guard Double(c)+step*1.6<Double(h) else {continue}
            // The ㅣ, ㅡ keys distinguish Korean from Latin, numeric and
            // other grids. Only inspect key caps. Nothing leaves this method.
            let i=glyph(357,b),m=glyph(318,c)
            let ko=i.h>=12 && i.w<=6 && m.w>=11 && m.h<=6 &&
                glyph(43,b).count>25 && glyph(82,c).count>26
            let latin=m.w>11 && m.h>9 && i.w<7 && i.h>10 && glyph(180,a).count>18 && glyph(43,b).count>25
            let capital=KoreanLatin.uppercase(glyph,a,b,c)
            guard ko || latin || capital else {continue}
            let arrow = glyph(30,c)
            let shifted = ko && arrow.w >= 15 && arrow.h >= 13 && (153...290).contains(arrow.count)
            let globeY=b+Int(3*step)
            var globe:CGPoint?
            if globeY+15<h {
                let symbol=glyph(42,globeY)
                if symbol.count>50 && symbol.w>=16 && symbol.h>=16 {
                    globe=CGPoint(x:0.105,y:Double(globeY)/Double(h))
                }
            }
            return Self(korean:ko,top:Double(a)/Double(h),pitch:step/Double(h),globe:globe,
                        uppercase:capital || shifted,qwerty:capital || (latin && KoreanLatin.lowercase(glyph,a,b,c)))
        }
        return nil
    }

    func matches(_ other:Self)->Bool {
        korean && (other.korean || other.digits) && aligned(with:other)
    }
    func aligned(with other:Self)->Bool {
        abs(top-other.top)<0.011 && abs(pitch-other.pitch)<0.006
    }
    struct Stroke {
        let point:CGPoint
        let digits:Bool
        let symbols:Bool
        let changesLayer:Bool
        var shift=false
        var shifted=false
        var insertsText:Bool { !changesLayer && !shift }
        var plainHangul:Bool { insertsText && !shifted && !digits && !symbols && latin == nil }
        // Dispatch through the separately verified English keyboard, never
        // through a Hangul position (the same letter may stand for a jamo).
        var latin:Character?=nil
    }
    func taps(for keys:KoreanKeys)->[CGPoint] {
        guard keys.latin.isEmpty else {return []}
        return sequence(for:keys).map(\.point)
    }
    func sequence(for keys:KoreanKeys)->[Stroke] {
        guard korean else {return []}
        var points=[Stroke](),numeric=false,secondary=false
        func add(_ x:Double,_ row:Int,switching:Bool=false,shift:Bool=false) {
            points.append(Stroke(point:CGPoint(x:x,y:top+Double(row)*pitch),digits:numeric,symbols:secondary,changesLayer:switching,shift:shift))
            guard switching else {return}
            if row==2 {secondary.toggle()}
            else {numeric.toggle();secondary=false}
        }
        for (i,key) in keys.keys.enumerated() {
            let number=KoreanKeys.numeric[key]
            if (number != nil) != numeric {add(0.074,3,switching:true)}
            if keys.latin.contains(i) {
                points.append(Stroke(point:.zero,digits:false,symbols:false,changesLayer:false,latin:key))
                continue
            }
            if let number {
                if number.symbols != secondary {add(0.074,2,switching:true)}
                let x=number.row==2 ? 0.5+(Double(number.column)-2)*0.138
                                    : 0.5+(Double(number.column)-4.5)*0.098
                add(x,number.row)
                continue
            }
            if key==" " {add(0.50,3);continue}
            let base=Character(key.lowercased())
            guard let row=Self.rows.firstIndex(where:{$0.contains(base)}),
                  let index=Array(Self.rows[row]).firstIndex(of:base) else {return []}
            if key.isUppercase {add(0.074,2,shift:true)}
            let x=0.5+(Double(index)-Double(Self.rows[row].count-1)/2)*0.098
            add(x,row)
            points[points.count-1].shifted = key.isUppercase
        }
        if numeric {add(0.074,3,switching:true)}
        return points
    }
}

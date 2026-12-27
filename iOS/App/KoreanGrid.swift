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
            if allowDigits,let (b,_)=run(0,a+16,a+92).first,(43...66).contains(b-a) {
                return Self(korean:false,top:Double(a)/Double(h),pitch:Double(b-a)/Double(h),globe:nil,digits:true)
            }
            guard let (b,_)=run(1,a+16,a+92).first,(43...66).contains(b-a),
                  let (c,_)=run(2,b+16,b+92).first,abs(c-b-(b-a))<=4 else {continue}
            let step=Double(c-a)/2
            guard Double(c)+step*1.6<Double(h) else {continue}
            // The ㅣ, ㅡ keys distinguish Korean from Latin, numeric and
            // other grids. Only inspect key caps. Nothing leaves this method.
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
            let i=glyph(357,b),m=glyph(318,c)
            let ko=i.h>=12 && i.w<=6 && m.w>=11 && m.h<=6 &&
                glyph(43,b).count>25 && glyph(82,c).count>26
            let latin=m.w>11 && m.h>9 && i.w<7 && i.h>10 && glyph(180,a).count>18 && glyph(43,b).count>25
            guard ko || latin else {continue}
            let globeY=b+Int(3*step)
            var globe:CGPoint?
            if !ko,globeY+15<h {
                let symbol=glyph(42,globeY)
                if symbol.count>50 && symbol.w>=16 && symbol.h>=16 {
                    globe=CGPoint(x:0.105,y:Double(globeY)/Double(h))
                }
            }
            return Self(korean:ko,top:Double(a)/Double(h),pitch:step/Double(h),globe:globe)
        }
        return nil
    }

    func matches(_ other:Self)->Bool {
        korean && (other.korean || other.digits) && abs(top-other.top)<0.011 && abs(pitch-other.pitch)<0.006
    }
    struct Stroke {
        let point:CGPoint
        let digits:Bool
        let changesLayer:Bool
    }
    func taps(for keys:KoreanKeys)->[CGPoint] {sequence(for:keys).map(\.point)}
    func sequence(for keys:KoreanKeys)->[Stroke] {
        guard korean else {return []}
        var points=[Stroke](),numeric=false
        func add(_ x:Double,_ row:Int,switching:Bool=false) {
            points.append(Stroke(point:CGPoint(x:x,y:top+Double(row)*pitch),digits:numeric,changesLayer:switching))
            if switching {numeric.toggle()}
        }
        for key in keys.keys {
            if key.isNumber != numeric {add(0.074,3,switching:true)}
            if let number=key.wholeNumberValue {
                add(0.5+(Double((number+9)%10)-4.5)*0.098,0)
                continue
            }
            if key==" " {add(0.50,3);continue}
            let base=Character(key.lowercased())
            guard let row=Self.rows.firstIndex(where:{$0.contains(base)}),
                  let index=Array(Self.rows[row]).firstIndex(of:base) else {return []}
            if key.isUppercase {add(0.074,2)}
            let x=0.5+(Double(index)-Double(Self.rows[row].count-1)/2)*0.098
            add(x,row)
        }
        if numeric {add(0.074,3,switching:true)}
        return points
    }
}

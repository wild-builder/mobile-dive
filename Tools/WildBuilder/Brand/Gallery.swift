// Renders the actual iOS appearances exported by Icon Composer on the same canvas.
import AppKit

let out = URL(fileURLWithPath: CommandLine.arguments[1])
let paper = color(0xF5F8FA), ink = color(0x14272F), teal = color(0x006D70)
func color(_ hex: Int) -> NSColor {
    func part(_ shift: Int) -> CGFloat { CGFloat((hex >> shift) & 255) / 255 }
    return NSColor(srgbRed: part(16), green: part(8), blue: part(0), alpha: 1)
}
func sheet(_ file: String, height: Int, art: () -> Void) throws {
    let canvas = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 1680, pixelsHigh: height,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
        bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: canvas)!
    NSGraphicsContext.current!.imageInterpolation = .high
    paper.setFill()
    NSRect(x: 0, y: 0, width: 1680, height: height).fill()
    art()
    NSGraphicsContext.restoreGraphicsState()
    try canvas.representation(using: .png, properties: [:])!.write(to: out.appendingPathComponent(file + ".png"))
}
func label(_ text: String, x: CGFloat, y: CGFloat, size: CGFloat, color: NSColor, bold: Bool = false) {
    let style: [NSAttributedString.Key: Any] = [
        .foregroundColor: color, .font: NSFont.systemFont(ofSize: size, weight: bold ? .semibold : .regular)]
    let s = NSAttributedString(string: text, attributes: style)
    s.draw(at: NSPoint(x: x - s.size().width / 2, y: y - s.size().height / 2))
}
func icon(_ name: String, x: CGFloat, y: CGFloat, size: CGFloat) {
    let image = NSImage(contentsOf: out.appendingPathComponent("Icons/" + name + ".png"))!
    image.draw(in: NSRect(x: x - size / 2, y: y - size / 2, width: size, height: size))
}
try sheet("Icon-Concepts", height: 896) {
    label("SoriDive", x: 840, y: 801, size: 52, color: ink, bold: true)
    label("소리다이브  ·  앱 아이콘 시안", x: 840, y: 741, size: 27, color: teal)
    let designs = [("WaveD-Default", "A    Wave D", "파도와 D"), ("Ripple", "B    Ripple", "퍼져 가는 소리"),
        ("Flow", "C    Flow S", "흐르는 S")]
    for (i, item) in designs.enumerated() {
        let x = CGFloat(340 + 500 * i)
        icon(item.0, x: x, y: 460, size: 376)
        label(item.1, x: x, y: 186, size: 37, color: ink, bold: true)
        label(item.2, x: x, y: 132, size: 27, color: teal)
    }
}
try sheet("Icon-Appearances", height: 992) {
    color(0x0A151C).setFill()
    NSRect(x: 0, y: 0, width: 1680, height: 496).fill()
    for dark in [false, true] {
        let items = dark ? ["Dark", "ClearDark", "TintedDark"] : ["Default", "ClearLight", "TintedLight"]
        let y: CGFloat = dark ? 283 : 779
        for (i, name) in items.enumerated() {
            let x = CGFloat(340 + 500 * i)
            icon("WaveD-" + name, x: x, y: y, size: 294)
            label(["기본", "투명", "색조"][i] + (dark ? "  ·  다크" : "  ·  라이트"),
                x: x, y: y - 197, size: 27, color: dark ? paper : ink)
        }
    }
}

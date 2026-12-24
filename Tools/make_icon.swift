// 雪の結晶を芯にして、電子がめぐる、原子のアプリアイコン (1024x1024 PNG) を描く。
// 使い方: swift Tools/make_icon.swift <出力先.png>
import AppKit

let size: CGFloat = 1024
let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "icon_1024.png"
let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size), pixelsHigh: Int(size),
                           bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                           colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
let ctx = NSGraphicsContext.current!.cgContext

func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor { CGColor(red: r, green: g, blue: b, alpha: a) }
let blue = rgb(0.40, 0.50, 0.66)

// 背景：上は白、下はほんのり青い雪の日の空
let bg = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                    colors: [rgb(1, 1, 1), rgb(0.86, 0.90, 0.96)] as CFArray, locations: [0, 1])!
ctx.drawLinearGradient(bg, start: CGPoint(x: 0, y: size), end: .zero, options: [])

// 小さな雪の粒
var seed: UInt64 = 7
func rnd() -> CGFloat {
    seed = seed &* 6364136223846793005 &+ 1442695040888963407
    return CGFloat(seed >> 33) / CGFloat(UInt32.max >> 1)
}
ctx.setFillColor(rgb(0.62, 0.68, 0.78, 0.35))
for _ in 0..<30 {
    let x = rnd() * size, y = rnd() * size, r = 6 + rnd() * 10
    if hypot(x - size / 2, y - size / 2) < 560 { continue }
    ctx.fillEllipse(in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
}

// 三本の軌道。奥の半分は結晶のうしろ、手前の半分は前に描く
let pale = rgb(0.66, 0.74, 0.85), core = CGPoint(x: 512, y: 512)
ctx.setLineCap(.round); ctx.setLineJoin(.round)
func at(_ k: Int, _ t: CGFloat) -> CGPoint {
    let x = cos(t) * 392, y = sin(t) * 392 * 0.36, a = CGFloat(k) * .pi / 3 + .pi / 6
    return CGPoint(x: core.x + x * cos(a) - y * sin(a), y: core.y + x * sin(a) + y * cos(a))
}
func orbit(_ k: Int, _ color: CGColor, _ w: CGFloat) {
    let p = CGMutablePath()
    for i in 0...160 { let q = at(k, CGFloat(i) / 160 * 2 * .pi); i == 0 ? p.move(to: q) : p.addLine(to: q) }
    p.closeSubpath(); ctx.addPath(p); ctx.setStrokeColor(color); ctx.setLineWidth(w); ctx.strokePath()
}
for k in 0..<3 { orbit(k, rgb(0.95, 0.97, 0.99), 40); orbit(k, k == 1 ? blue : pale, 20) }

// 芯は、雪の結晶
ctx.setFillColor(rgb(0.97, 0.98, 1)); ctx.fillEllipse(in: CGRect(x: core.x - 142, y: core.y - 142, width: 284, height: 284))
func point(_ d: CGFloat, _ a: CGFloat) -> CGPoint { CGPoint(x: core.x + cos(a) * d, y: core.y + sin(a) * d) }
ctx.setStrokeColor(blue)
let R: CGFloat = 122
ctx.setLineWidth(23)
for i in 0..<6 {
    let a = CGFloat(i) * .pi / 3 + .pi / 2, base = point(R * 0.56, a)
    ctx.move(to: core); ctx.addLine(to: point(R, a))
    for side in [-1.0, 1.0] as [CGFloat] { let b = a + side * .pi / 3; ctx.move(to: base); ctx.addLine(to: CGPoint(x: base.x + cos(b) * R * 0.32, y: base.y + sin(b) * R * 0.32)) }
}
ctx.strokePath()

// 電子。ひとつだけ、灯りの色
for (k, t, c, r) in [(0, 0.35, blue, 40), (2, 2.75, blue, 40), (1, 0.0, rgb(0.98, 0.72, 0.32), 56)] as [(Int, CGFloat, CGColor, CGFloat)] {
    let q = at(k, t)
    ctx.saveGState()
    if k == 1 { ctx.setShadow(offset: .zero, blur: 46, color: rgb(1, 0.72, 0.30, 0.8)) }
    ctx.setFillColor(c); ctx.fillEllipse(in: CGRect(x: q.x - r, y: q.y - r, width: r * 2, height: r * 2))
    ctx.restoreGState()
}

NSGraphicsContext.restoreGraphicsState()
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
print("wrote \(out)")

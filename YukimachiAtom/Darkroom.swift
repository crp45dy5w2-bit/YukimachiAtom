import AppKit

/// 撮った視野の下に、名前と温度をつけて、写真として残す
@MainActor
enum Darkroom {
    static let folder = FileManager.default.urls(for: .picturesDirectory, in: .userDomainMask)[0].appendingPathComponent("Yukimachi atom")

    static func print(_ shot: CGImage, name: String, note: String) throws -> URL {
        let w = CGFloat(shot.width), k = w / 1200, bar = 74 * k, h = CGFloat(shot.height)
        guard let c = CGContext(data: nil, width: shot.width, height: shot.height + Int(bar), bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { throw CocoaError(.fileWriteUnknown) }
        c.setFillColor(CGColor(gray: 0, alpha: 1)); c.fill(CGRect(x: 0, y: 0, width: w, height: bar))
        c.draw(shot, in: CGRect(x: 0, y: bar, width: w, height: h))
        c.setFillColor(CGColor(gray: 0.85, alpha: 1)); c.fill(CGRect(x: 0, y: bar - 1.2 * k, width: w, height: 1.2 * k))

        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: false)
        func text(_ s: String, _ size: CGFloat, x: CGFloat, y: CGFloat, right: Bool = false, gray: CGFloat = 1) {
            let a = NSAttributedString(string: s, attributes: [.font: NSFont(name: "HiraMinProN-W3", size: size * k) ?? .systemFont(ofSize: size * k), .foregroundColor: NSColor(white: gray, alpha: 1)])
            a.draw(at: CGPoint(x: right ? x - a.size().width : x, y: y))
        }
        let edge = 22 * k, date = Date().formatted(.dateTime.year().month(.twoDigits).day(.twoDigits).hour().minute())
        text(name, 21, x: edge, y: 34 * k)
        text(note, 12, x: edge, y: 13 * k, gray: 0.72)
        text("Yukimachi atom.　" + date, 12, x: w - edge, y: 13 * k, right: true, gray: 0.72)
        NSGraphicsContext.restoreGraphicsState()

        guard let out = c.makeImage(), let png = NSBitmapImageRep(cgImage: out).representation(using: .png, properties: [:]) else { throw CocoaError(.fileWriteUnknown) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd HH.mm.ss"
        // 同じ秒に撮っても、前の写真を上書きしない
        let base = f.string(from: Date()) + " " + name
        var url = folder.appendingPathComponent(base + ".png"), n = 2
        while FileManager.default.fileExists(atPath: url.path) { url = folder.appendingPathComponent("\(base) \(n).png"); n += 1 }
        try png.write(to: url, options: .withoutOverwriting)
        return url
    }
}

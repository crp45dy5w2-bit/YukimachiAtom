import MetalKit
import SwiftUI

/// 実験室の視野。見る場所と倍率を持ち、粒をつかむ手になる
final class ChamberView: MTKView {
    weak var store: LabStore?
    var panel: CGFloat = 0, covered = false
    /// 左の棚のはば。ここではなすと、かたづく
    static let shelf: CGFloat = 74
    private var center = CGPoint(x: 570, y: 450), zoom: CGFloat = 1
    private var link: CADisplayLink?, clock = 0.0, last = CACurrentMediaTime(), moved: CGFloat = 0, grip = Vec.zero

    init() {
        super.init(frame: .zero, device: Lens.shared.device)
        colorPixelFormat = .bgra8Unorm
        isPaused = true; enableSetNeedsDisplay = false; framebufferOnly = true
        setAccessibilityElement(true); setAccessibilityRole(.group); setAccessibilityLabel("実験室")
    }
    required init(coder: NSCoder) { fatalError() }
    /// 図鑑や計器の下になっているところは、さわれない
    override func hitTest(_ p: NSPoint) -> NSView? { covered || convert(p, from: superview).x > bounds.width - panel ? nil : super.hitTest(p) }
    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    /// 画面の書きかえに、ぴったり合わせて描く
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        link?.invalidate(); link = nil
        guard window != nil else { return }
        let l = displayLink(target: self, selector: #selector(refresh))
        l.add(to: .main, forMode: .common)
        link = l
    }
    @objc private func refresh() {
        guard let store, let w = window, w.occlusionState.contains(.visible) else { return }
        store.advance()
        draw()
    }
    override func setFrameSize(_ s: NSSize) { super.setFrameSize(s); settle(); DispatchQueue.main.async { [weak self] in self?.store?.lens.send() } }
    /// 部屋の広さは、いつも視野の形に合わせる
    func settle() {
        guard bounds.width > panel + 50, bounds.height > 50, let store else { return }
        store.lab.width = Lab.height * (bounds.width - panel) / bounds.height
        store.lab.left = Self.shelf / fit; store.lab.floor = 62 / fit
        clamp()
    }

    private var fit: CGFloat { max(0.1, bounds.height / Lab.height) }
    var scale: CGFloat { fit * zoom }
    private var middle: CGPoint { CGPoint(x: (bounds.width - panel) / 2, y: bounds.height / 2) }
    private func world(_ p: CGPoint) -> Vec { [center.x + (p.x - middle.x) / scale, center.y + (p.y - middle.y) / scale] }
    /// SwiftUI の座標（左上が原点）と行き来する
    func screen(_ v: Vec) -> CGPoint { CGPoint(x: middle.x + (v.x - center.x) * scale, y: bounds.height - (middle.y + (v.y - center.y) * scale)) }
    func place(_ p: CGPoint) -> Vec { world(CGPoint(x: p.x, y: bounds.height - p.y)) }
    var middleOfView: Vec { [center.x + ChamberView.shelf / 2 / scale, center.y] }

    private func clamp() {
        guard let store else { return }
        let w = (bounds.width - panel) / scale / 2, h = bounds.height / scale / 2, W = store.lab.width
        center.x = w * 2 >= W ? W / 2 : min(W - w, max(w, center.x))
        center.y = h * 2 >= Lab.height ? Lab.height / 2 : min(Lab.height - h, max(h, center.y))
    }
    func zoom(by k: CGFloat, at p: CGPoint? = nil) {
        let p = p ?? middle, before = world(p)
        zoom = min(12, max(1, zoom * k))
        let after = world(p)
        center.x += before.x - after.x; center.y += before.y - after.y
        clamp(); store?.lens.send()
    }
    func resetZoom() { zoom = 1; clamp(); store?.lens.send() }

    /// かならず draw() から呼ばれるようにする。ほかから描くと currentDrawable が次の1枚に替わらず、画面が止まって見える
    override func draw(_ dirtyRect: NSRect) {
        guard let store, bounds.width > 1, let drawable = currentDrawable, let buf = Lens.shared.queue.makeCommandBuffer() else { return }
        let now = CACurrentMediaTime(), dt = min(0.1, now - last)
        last = now
        if store.running { clock += dt }
        if let id = store.selectedID, zoom > 1.6, store.lab.held == nil, let q = store.lab.node(id) { let k = min(1, 3 * dt); center.x += (q.p.x - center.x) * k; center.y += (q.p.y - center.y) * k; clamp() }
        let px = drawableSize.width / bounds.width
        let (u, list) = scene(store, off: bounds.width / 2 - middle.x, size: bounds.size, pixels: px, mark: true)
        Lens.shared.render(buf, u, list, to: drawable.texture)
        buf.present(drawable)
        buf.commit()
    }
    private func scene(_ store: LabStore, off: CGFloat, size: CGSize, pixels: CGFloat, mark: Bool) -> (Lens.Uniforms, [Lens.Inst]) {
        let s = scale, l = store.lab
        var u = Lens.Uniforms()
        u.cam = [Float(center.x + off / s), Float(center.y), Float(2 * s / size.width), Float(2 * s / size.height)]
        u.misc = [Float(clock.truncatingRemainder(dividingBy: 3600)), Float(s * pixels), Float(l.heat), 1]
        u.room = [Float(l.width), Float(Lab.height), 0, 0]
        var chosen = Set<Int>()
        if mark, let id = store.selectedID { let m = l.members(id); if m.count == 1 { chosen = [id] } }
        return (u, Painter.scene(l, clock: clock, pixels: s * pixels, cloud: store.cloud, hands: true, selected: chosen, match: mark ? store.match : nil))
    }
    /// いまの視野を、計器をのぞいて写真に撮る
    func shoot() -> CGImage? {
        guard let store, bounds.width > panel + 50 else { return nil }
        let size = CGSize(width: bounds.width - panel, height: bounds.height), k = max(2, 2400 / size.width)
        let (u, list) = scene(store, off: 0, size: size, pixels: k, mark: false)
        return Lens.shared.develop(u, list, width: Int(size.width * k), height: Int(size.height * k))
    }

    // MARK: さわる

    private func at(_ e: NSEvent) -> CGPoint { convert(e.locationInWindow, from: nil) }
    private func hit(_ p: Vec) -> Int? {
        guard let l = store?.lab else { return nil }
        // 小さなものを先に。重なった原子は、中心が近いほうを
        return l.nodes.map { ($0.id, ($0.p - p).length, max($0.radius, 11 / scale)) }.filter { $0.1 < $0.2 }.min { $0.1 / $0.2 < $1.1 / $1.2 }?.0
    }
    private func bond(_ p: Vec) -> Int? {
        guard let l = store?.lab else { return nil }
        return l.bonds.indices.compactMap { k -> (Int, Double)? in guard let a = l.node(l.bonds[k].a), let b = l.node(l.bonds[k].b) else { return nil }; let t = a.radius / (a.radius + b.radius), d = (a.p + (b.p - a.p) * t - p).length; return d < 9 ? (k, d) : nil }.min { $0.1 < $1.1 }?.0
    }
    override func mouseDown(with e: NSEvent) {
        window?.makeFirstResponder(self); moved = 0
        guard let store else { return }
        let p = world(at(e))
        if e.clickCount == 2, let id = hit(p), let q = store.lab.node(id), q.kind == .core, q.charge != 0, store.lab.members(id).count == 1 { store.act { $0.fill(id) }; moved = 99; return }
        if let id = hit(p), let q = store.lab.node(id) { grip = q.p - p; pressed = id } else { pressed = nil }
    }
    private var pressed: Int?
    override func mouseDragged(with e: NSEvent) {
        moved += abs(e.deltaX) + abs(e.deltaY)
        guard moved > 3, let store else { return }
        if let id = pressed {
            if store.lab.held == nil {
                // ⌥ をおしながらなら、分子からもぎとる
                if e.modifierFlags.contains(.option), store.lab.members(id).count > 1 { store.act { $0.detach(id) } }
                store.grab(id, at: world(at(e)) + grip)
            }
            store.drag(to: world(at(e)) + grip, force: e.modifierFlags.contains(.option))
        } else if zoom > 1 { center.x -= e.deltaX / scale; center.y += e.deltaY / scale; clamp() }
    }
    override func mouseUp(with e: NSEvent) {
        guard let store else { return }
        defer { pressed = nil }
        if store.lab.held != nil { store.letGo(away: at(e).x < Self.shelf); return }
        guard moved <= 3 else { return }
        let p = world(at(e))
        if let k = bond(p) { store.act { $0.cycle(k) } }
        else if let id = pressed { store.select(store.selectedID == id ? nil : id) }
        else { store.select(nil) }
    }
    override func rightMouseDown(with e: NSEvent) {
        guard let store, store.lab.held == nil, let id = hit(world(at(e))), let q = store.lab.node(id) else { return }
        store.select(id)
        let m = NSMenu(), n = store.lab.members(id).count
        func item(_ t: String, _ f: @escaping () -> Void) { let i = Item(title: t, action: #selector(Item.go), keyEquivalent: ""); i.target = i; i.run = f; m.addItem(i) }
        if n > 1 {
            item("この原子を切りはなす") { store.act { $0.detach(id) } }
            item("分子をばらす") { store.act { $0.scatter(id) } }
            m.addItem(.separator())
        } else if q.kind == .core, q.z > 0 {
            if q.charge != 0 { item("電子をみたす") { store.act { $0.fill(id) } } }
            if q.n != Nuclide.best(q.z) { item("中性子をととのえる") { store.act { $0.balance(id) } } }
            m.addItem(.separator())
        }
        item("もうひとつ出す") { store.copy(id) }
        item("かたづける") { store.erase(id) }
        NSMenu.popUpContextMenu(m, with: e, for: self)
    }
    private final class Item: NSMenuItem { var run: (() -> Void)?; @objc func go() { run?() } }
    override func scrollWheel(with e: NSEvent) {
        if e.hasPreciseScrollingDeltas, !e.modifierFlags.contains(.command), zoom > 1 {
            center.x -= e.scrollingDeltaX / scale; center.y += e.scrollingDeltaY / scale
            clamp()
        } else { zoom(by: exp(e.scrollingDeltaY * (e.hasPreciseScrollingDeltas ? 0.01 : 0.08)), at: at(e)) }
    }
    override func magnify(with e: NSEvent) { zoom(by: 1 + e.magnification, at: at(e)) }
}

struct Chamber: NSViewRepresentable {
    let store: LabStore, panel: CGFloat, covered: Bool
    func makeNSView(context: Context) -> ChamberView {
        let v = ChamberView()
        v.store = store; v.panel = panel
        store.view = v
        return v
    }
    func updateNSView(_ v: ChamberView, context: Context) { v.covered = covered; if v.panel != panel { v.panel = panel; v.settle() } }
}

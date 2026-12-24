import AppKit

/// 「変わったよ」の合図。必要な計器だけが聞く
final class Signal: ObservableObject { func send() { objectWillChange.send() } }
/// つかんでいるものの上に出す、小さな案内
final class Hint: ObservableObject {
    struct Note: Equatable { var text: String, ok: Bool, x: Double, y: Double }
    @Published var note: Note?
}

/// 棚にならぶもの
enum Piece: Hashable { case up, down, electron, proton, neutron, atom(Int), molecule(Int) }

/// 実験室を動かして、画面へ伝える
@MainActor
final class LabStore: ObservableObject {
    static let speeds = [1, 3, 10]
    private(set) var lab: Lab
    weak var view: ChamberView?

    /// 数字の計器（1秒に4回）、倍率、実験のつまみ
    let pulse = Signal(), lens = Signal(), dial = Signal(), hint = Hint()
    @Published var running = true
    @Published var speed = 1
    @Published private(set) var selectedID: Int?
    @Published private(set) var toast: News?
    /// 新しいものが見つかったら、棚と図鑑をかきなおす
    @Published private(set) var discoveries = 0
    @Published private(set) var match: Match?
    /// 電子を、いるかもしれない場所の濃さで見る
    @Published var cloud = UserDefaults.standard.bool(forKey: "cloud") { didSet { UserDefaults.standard.set(cloud, forKey: "cloud") } }
    @Published var day = UserDefaults.standard.bool(forKey: "day") { didSet { UserDefaults.standard.set(day, forKey: "day") } }
    struct Photo: Equatable { let url: URL?, image: CGImage?, message: String }
    @Published private(set) var photo: Photo?
    private var photoUntil = Date.distantPast

    private var timer: Timer?, last = CACurrentMediaTime(), owed = 0.0, nextBeat = 0.0, nextSave = CACurrentMediaTime() + 60, newsSeen = 0, toastUntil = Date.distantPast
    /// 確認用（-demo 番号 をつけて開く）。見本の部屋を見せ、記録は読み書きしない
    static let demo: Int? = UserDefaults.standard.object(forKey: "demo").flatMap { Int("\($0)") }
    private static let file: URL = {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("YukimachiAtom")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("lab.json")
    }()

    init() {
        if let d = Self.demo { lab = Demo.make(d); Demo.shots() } else { lab = Self.load() ?? Demo.first() }
        lab.rewire()
        newsSeen = lab.news.last?.id ?? 0
        // 画面に合わせて view が advance を呼ぶ。窓が隠れているあいだは、これがかわりに進める
        let t = Timer(timeInterval: 0.1, repeats: true) { [weak self] _ in MainActor.assumeIsolated { if let self, CACurrentMediaTime() - self.last > 0.15 { self.advance() } } }
        t.tolerance = 0.03
        RunLoop.main.add(t, forMode: .common)
        timer = t
        NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.save(wait: true) } }
    }
    private static func load() -> Lab? {
        guard let data = try? Data(contentsOf: file) else { return nil }
        do { return try JSONDecoder().decode(Lab.self, from: data) } catch {
            // 読めない記録は、上書きせずによけておく
            NSLog("YukimachiAtom: load failed: \(error)")
            try? FileManager.default.moveItem(at: file, to: file.deletingLastPathComponent().appendingPathComponent("lab-\(Int(Date().timeIntervalSince1970)).json"))
            return nil
        }
    }
    private static let disk = DispatchQueue(label: "disk", qos: .utility)
    func save(wait: Bool = false) {
        guard Self.demo == nil else { return }
        do {
            let data = try JSONEncoder().encode(lab)
            let write = { do { try data.write(to: Self.file, options: .atomic) } catch { NSLog("YukimachiAtom: save failed: \(error)") } }
            if wait { Self.disk.sync(execute: write) } else { Self.disk.async(execute: write) }
        } catch { NSLog("YukimachiAtom: save failed: \(error)") }
    }

    // MARK: 時間

    func advance() {
        let now = CACurrentMediaTime(), passed = min(0.1, now - last), tick = 1.0 / 60
        last = now
        if running || lab.held != nil {
            owed += passed / tick * Double(running ? speed : 1)
            while owed >= 1 {
                lab.step(tick); owed -= 1
                // まにあわないときは、画面のなめらかさを先にする
                if CACurrentMediaTime() - now > 0.010 { owed = min(owed, 0.99); break }
            }
        }
        if let h = lab.held {
            if lab.node(h) == nil { letGo(drop: false) } else { look(h) }
        }
        listen()
        if now > nextBeat {
            nextBeat = now + 0.25
            if let id = selectedID, lab.node(id) == nil { selectedID = nil }
            if photo != nil, Date() > photoUntil { photo = nil }
            if toast != nil, Date() > toastUntil { toast = nil }
            pulse.send()
            if lab.cooling { dial.send() }
        }
        if now > nextSave { nextSave = now + 60; save() }
    }
    private func listen() {
        guard let l = lab.news.last, l.id > newsSeen else { return }
        let fresh = lab.news.filter { $0.id > newsSeen }
        newsSeen = l.id
        let top = fresh.last { $0.sort == .found } ?? l
        // 新しい発見は、ほかの知らせにすぐ消されないようにする
        if toast?.sort != .found || top.sort == .found || toastUntil.timeIntervalSinceNow < 2.5 { toast = top; toastUntil = Date().addingTimeInterval(top.sort == .found ? 6 : 4) }
        if fresh.contains(where: { $0.sort == .found }) { discoveries += 1; Bell.shared.play(.chime, pitch: discoveries) }
        else if fresh.contains(where: { $0.sort == .decay }) { Bell.shared.play(.pop) }
        else if fresh.contains(where: { $0.sort == .join }) { Bell.shared.play(l.text.contains("電子が") ? .tick : .bond, pitch: lab.held == nil ? .random(in: 0...6) : pitch) }
    }
    private var pitch = 0

    // MARK: つかむ

    private var forced = false
    func grab(_ id: Int, at p: Vec) { lab.held = id; lab.target = p; Bell.shared.play(.grab) }
    func drag(to p: Vec, force: Bool) { lab.target = p; forced = force }
    private func look(_ id: Int) {
        let m = lab.match(id, force: forced)
        if m != match { match = m }
        var ok = false; if let m, case .no = m.plan { ok = false } else { ok = m != nil }
        lab.approach = ok
        if let m, let v = view, let p = lab.node(id) { let q = v.screen(p.p), n = Hint.Note(text: words(m), ok: ok, x: q.x, y: q.y - (p.radius + 34) * v.scale); if n != hint.note { hint.note = n } }
        else if hint.note != nil { hint.note = nil }
    }
    /// 手をはなす。そばに相手がいれば、くっつく
    func letGo(drop: Bool = true, away: Bool = false) {
        defer { lab.held = nil; lab.approach = false; match = nil; hint.note = nil; forced = false }
        guard drop, let id = lab.held else { return }
        if away { keep(); lab.remove(Set(lab.members(id).map { lab.nodes[$0].id })); return }
        guard let m = lab.match(id, force: forced) else { return }
        if case .no(let why) = m.plan { lab.tell(why, .note); return }
        keep(); pitch += 1
        let sel = selectedID
        lab.join(m)
        if sel == m.b || sel == m.a { selectedID = lab.node(m.a) != nil ? m.a : m.b }
        pulse.send()
    }
    private func words(_ m: Match) -> String {
        switch m.plan {
        case .no(let s): return s
        case .quarks(let u, let d): return u + d < 3 ? "あと 1 つで三つ組" : u >= 2 ? "→ 陽子" : "→ 中性子"
        case .electron: let c = [m.a, m.b].compactMap(lab.node).first { $0.kind == .core }!; return c.e + 1 == c.z ? "→ \(El(c.z).name)の原子" : "電子 \(c.e + 1)個"
        case .fuse(let z, let n):
            let s = Lab.isotope(z, n)
            return "→ \(s)" + (Nuclide.wait(z, n) != nil ? "（不安定）" : "")
        case .bond(let order):
            let a = lab.members(m.a), b = lab.members(m.b)
            if a == b { return "輪にする" }
            let zs = (a + b).map { lab.nodes[$0].z }, at = Dictionary(uniqueKeysWithValues: (a + b).enumerated().map { ($1, $0) })
            var l = lab.bonds.compactMap { k -> (Int, Int)? in guard let x = lab.index(k.a).flatMap({ at[$0] }), let y = lab.index(k.b).flatMap({ at[$0] }) else { return nil }; return (x, y) }
            if let x = lab.index(m.a).flatMap({ at[$0] }), let y = lab.index(m.b).flatMap({ at[$0] }) { l.append((x, y)) }
            if let k = Molecule.bySignature[Chem.signature(zs, l)] { return "→ \(k.name)" }
            return "→ \(Chem.formula(zs))" + (order > 1 ? "（手が\(order)本）" : "")
        }
    }

    // MARK: 粒を出す

    @discardableResult
    func bring(_ p: Piece, at q: Vec) -> Int {
        keep()
        switch p {
        case .up: return lab.add(.quark, at: q, up: 1)
        case .down: return lab.add(.quark, at: q, down: 1)
        case .electron: return lab.add(.electron, at: q)
        case .proton: return lab.add(.core, at: q, z: 1)
        case .neutron: return lab.add(.core, at: q, n: 1)
        case .atom(let z): return lab.addAtom(z, at: q)
        case .molecule(let i): return lab.addMolecule(Molecule.all[i], at: q)
        }
    }
    /// あいているところを探して出す
    func drop(_ p: Piece) {
        let c = view?.middleOfView ?? [lab.width / 2, Lab.height / 2]
        var best = c, room = -1.0
        for k in 0..<60 { let q = c + Vec.polar(16 * sqrt(Double(k)) * 3, Double(k) * 2.4), near = lab.nodes.map { ($0.p - q).length - $0.radius }.min() ?? 999; if near > 62 { best = q; break }; if near > room { room = near; best = q } }
        let id = bring(p, at: best)
        if case .molecule = p { select(id) }
        Bell.shared.play(.tick, pitch: Int.random(in: 0...4)); pulse.send()
    }

    // MARK: もどす

    private struct Snap { let nodes: [Node], bonds: [Bond], heat: Double, sea: Int, cooling: Bool, natural: Bool }
    private var past: [Snap] = []
    func keep() { past.append(Snap(nodes: lab.nodes, bonds: lab.bonds, heat: lab.heat, sea: lab.sea, cooling: lab.cooling, natural: lab.natural)); if past.count > 60 { past.removeFirst() } }
    func undo() {
        guard lab.held == nil, let s = past.popLast() else { return }
        lab.nodes = s.nodes; lab.bonds = s.bonds; lab.heat = s.heat; lab.sea = s.sea; lab.cooling = s.cooling; lab.natural = s.natural
        lab.rays = []; lab.rewire()
        if let id = selectedID, lab.node(id) == nil { selectedID = nil }
        pulse.send(); dial.send()
    }

    // MARK: 手をくわえる

    func select(_ id: Int?) { selectedID = id; pulse.send() }
    func act(_ f: (Lab) -> Void) { keep(); f(lab); pulse.send() }
    func erase(_ id: Int) { act { l in l.remove(Set(l.members(id).map { l.nodes[$0].id })) }; if let s = selectedID, lab.node(s) == nil { selectedID = nil } }
    func copy(_ id: Int) {
        act { l in
            let m = l.members(id), ids = m.map { l.nodes[$0].id }, far = (m.map { l.nodes[$0].p.x }.max() ?? 0) - (m.map { l.nodes[$0].p.x }.min() ?? 0) + 90
            let right = (m.map { l.nodes[$0].p.x }.max() ?? 0) + far < l.width, by = Vec(right ? far : -far, 0)
            var to: [Int: Int] = [:]
            for i in m { let q = l.nodes[i]; to[q.id] = l.add(q.kind, at: q.p + by, up: q.up, down: q.down, z: q.z, n: q.n, e: q.e) }
            for b in l.bonds where ids.contains(b.a) && ids.contains(b.b) { l.bonds.append(Bond(a: to[b.a]!, b: to[b.b]!, order: b.order)) }
            l.rewire()
        }
    }
    func setHeat(_ v: Double) { lab.heat = v; lab.cooling = false; dial.send() }
    func setCooling(_ on: Bool) { lab.cooling = on && lab.heat > Lab.room; dial.send() }
    func setNatural(_ on: Bool) { lab.natural = on; dial.send() }
    func sow(_ s: Scene) { act { Demo.sow(s, in: $0) }; selectedID = nil; running = true; dial.send() }
    func tidy() { act { $0.remove(Set($0.nodes.map(\.id))); $0.sea = 0; $0.heat = Lab.room; $0.cooling = false }; selectedID = nil; dial.send() }
    func startOver() { lab = Demo.first(); newsSeen = lab.news.last?.id ?? 0; past = []; toast = nil; selectedID = nil; discoveries += 1; view?.settle(); save(); pulse.send(); dial.send() }
    func nextSpeed(_ d: Int = 1) { speed = Self.speeds[min(Self.speeds.count - 1, max(0, (Self.speeds.firstIndex(of: speed) ?? 0) + d))] }

    /// いまの視野を撮って、ピクチャに保存する
    func shoot() {
        guard let v = view, let shot = v.shoot() else { return }
        var name = "実験室", note = "温度 \(Self.degrees(lab.heat))　" + (cloud ? "電子雲で見たところ" : "軌道で見たところ")
        if let id = selectedID, let q = lab.node(id), q.kind == .core {
            let m = lab.members(id)
            if m.count > 1 { let r = lab.molecule(m); name = r.known.map { "\($0.name)　\($0.formula)" } ?? r.formula } else if q.z > 0 { name = Lab.isotope(q.z, q.n) }
            note = "原子 \(m.count)個　" + note
        }
        do { photo = Photo(url: try Darkroom.print(shot, name: name, note: note), image: shot, message: "撮影しました") }
        catch { NSLog("YukimachiAtom: photo failed: \(error)"); photo = Photo(url: nil, image: nil, message: "保存できませんでした") }
        photoUntil = Date().addingTimeInterval(6)
    }

    var elements: Int { El.all.filter { lab.found["e:\($0.z)"] != nil }.count }
    var molecules: Int { Molecule.all.filter { lab.found[$0.key] != nil }.count }

    static func degrees(_ h: Double) -> String {
        let k = pow(10, h)
        if h < 3.7 { return "\(Int(k - 273.15).formatted())℃" }
        if h < 4 { return "\(Int((k / 100).rounded()) * 100)℃" }
        func f(_ v: Double) -> String { v >= 10 ? "\(Int(v.rounded()))" : String(format: "%.1f", v).replacingOccurrences(of: ".0", with: "") }
        return h < 8 ? f(k / 1e4) + "万℃" : h < 12 ? f(k / 1e8) + "億℃" : f(k / 1e12) + "兆℃"
    }
    /// その温度の部屋で、何が起きているか
    static func world(_ h: Double) -> String {
        switch h {
        case ..<2.0: "すべてが、こおりつく"
        case ..<3.58: "分子でいられる"
        case ..<4.12: "分子がほどけて、原子になる"
        case ..<6.8: "電子がはがれて、プラズマになる"
        case ..<9.75: "星の中。芯どうしがくっつく"
        case ..<12.3: "原子核が、ばらばらになる"
        default: "陽子もとけて、クォークのスープ"
        }
    }
}

/// まとめてまく粒
enum Scene: CaseIterable {
    case bang, core, water, organic, salt, fission
    var name: String { ["ビッグバンの、はじめの3分", "星の芯で、炭素をつくる", "水素と酸素", "いのちの材料（炭素・水素・酸素・窒素）", "ナトリウムと塩素", "ウラン235と中性子"][Scene.allCases.firstIndex(of: self)!] }
    var icon: String { ["sparkles", "sun.max", "drop", "leaf", "cube", "atom"][Scene.allCases.firstIndex(of: self)!] }
}
enum Demo {
    /// はじめて開いたときの部屋。陽子ひとつぶんのクォークと、電子
    static func first() -> Lab {
        let l = Lab()
        l.add(.quark, at: [430, 500], up: 1); l.add(.quark, at: [560, 590], up: 1); l.add(.quark, at: [570, 430], down: 1); l.add(.electron, at: [760, 520])
        l.tell("粒をつかんで、くっつけてみよう", .note)
        return l
    }
    static func sow(_ s: Scene, in l: Lab) {
        l.remove(Set(l.nodes.map(\.id))); l.sea = 0; l.natural = true; l.cooling = false; l.heat = Lab.room
        func spot(_ m: Double = 60) -> Vec {
            var p = Vec.zero
            for _ in 0..<40 { p = [.random(in: (m + 90)...max(m + 91, l.width - m)), .random(in: (m + 75)...(Lab.height - m))]; if !l.nodes.contains(where: { ($0.p - p).length < $0.radius + m }) { break } }
            return p
        }
        switch s {
        case .bang:
            l.heat = 12.9; l.cooling = true
            for i in 0..<72 { l.add(.quark, at: spot(16), up: i < 45 ? 1 : 0, down: i < 45 ? 0 : 1) }
            for _ in 0..<21 { l.add(.electron, at: spot(16)) }
            l.tell("はじまりの熱いスープ。冷えると、何が生まれる？", .note)
        case .core:
            l.heat = 8.35
            for _ in 0..<26 { l.add(.core, at: spot(24), z: 2, n: 2) }
            for _ in 0..<30 { l.add(.electron, at: spot(16)) }
            l.tell("ヘリウムの芯が三つ、すぐに出会えたら炭素になる", .note)
        case .water: for i in 0..<21 { _ = l.addAtom(i < 14 ? 1 : 8, at: spot(46)) }
        case .organic: for (z, k) in [(6, 7), (1, 14), (8, 4), (7, 2)] { for _ in 0..<k { _ = l.addAtom(z, at: spot(44)) } }
        case .salt: for i in 0..<14 { _ = l.addAtom(i % 2 == 0 ? 11 : 17, at: spot(56)) }
        case .fission:
            for _ in 0..<7 { l.add(.core, at: spot(90), z: 92, n: 143, e: 92) }
            l.add(.core, at: [40, 450], n: 1, v: [420, 0])
            l.tell("中性子がひとつ、とびこんできた", .note)
        }
    }
    /// 確認用。-demo 番号 -shots 出力先 で、少し進めた部屋の絵を書き出す
    @MainActor static func shots() {
        #if SHOTS
        guard let to = UserDefaults.standard.string(forKey: "shots") else { return }
        for d in 1...9 { for cloud in [false, true] where !cloud || d < 4 {
            let l = make(d), n = d == 4 ? [30, 600, 1500, 3000] : d == 5 ? [900] : d == 9 ? [150, 400] : d > 5 ? [1500] : [80]
            l.left = 85; l.floor = 70
            var t = 0
            for k in n {
                while t < k { l.step(1.0 / 60); t += 1 }
                var u = Lens.Uniforms(); u.cam = [570, 450, 2.0 / 1140, 2.0 / 900]; u.misc = [Float(t) / 60, 1.4, Float(l.heat), 1]; u.room = [1140, 900, 0, 0]
                if let i = Lens.shared.develop(u, Painter.scene(l, clock: Double(t) / 60, pixels: 1.4, cloud: cloud, hands: true), width: 1596, height: 1260) { try? NSBitmapImageRep(cgImage: i).representation(using: .jpeg, properties: [.compressionFactor: 0.9])!.write(to: URL(fileURLWithPath: to + "/\(d)\(cloud ? "c" : "")-\(k).jpg")) }
            }
        } }
        #endif
    }
    static func make(_ d: Int) -> Lab {
        let l = first()
        func known(_ m: Int) { for z in [1, 2, 6, 7, 8, 11, 17, 26, 79] { l.found["e:\(z)"] = 0 }; for k in ["p", "n"] { l.found[k] = 0 }; for x in Molecule.all.prefix(m) { l.found[x.key] = 0 } }
        func mol(_ s: String, _ x: Double, _ y: Double) { l.addMolecule(Molecule.byName[s]!, at: [x, y]) }
        switch d {
        case 1: l.found["p"] = 0; l.found["n"] = 0; l.add(.core, at: [300, 250], z: 1); l.add(.core, at: [420, 230], n: 1); l.add(.quark, at: [820, 260], up: 1, down: 1); _ = l.addAtom(1, at: [900, 600]); l.add(.core, at: [600, 230], z: 2, n: 2)
        case 2: l.remove(Set(l.nodes.map(\.id))); known(30); mol("カフェイン", 420, 620); mol("水", 860, 700); mol("二酸化炭素", 850, 520); mol("ベンゼン", 420, 260); mol("塩化ナトリウム", 830, 330); mol("エタノール", 800, 170); _ = l.addAtom(6, at: [180, 420])
        case 3: l.remove(Set(l.nodes.map(\.id))); known(30); _ = l.addAtom(92, at: [350, 600]); _ = l.addAtom(79, at: [620, 640]); _ = l.addAtom(26, at: [860, 600]); _ = l.addAtom(10, at: [350, 300]); _ = l.addAtom(118, at: [620, 300]); _ = l.addAtom(8, at: [850, 300]); l.add(.core, at: [1000, 420], z: 26, n: 30)
        case 4...9: known(60); sow(Scene.allCases[d - 4], in: l)
        default: break
        }
        return l
    }
}

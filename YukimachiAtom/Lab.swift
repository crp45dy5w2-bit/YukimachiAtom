import Foundation

typealias Vec = SIMD2<Double>
extension SIMD2 where Scalar == Double {
    var length: Double { (x * x + y * y).squareRoot() }
    var angle: Double { atan2(y, x) }
    static func polar(_ r: Double, _ a: Double) -> Vec { [r * cos(a), r * sin(a)] }
}

/// 部屋にうかぶ粒。クォーク、電子、原子核（電子をまとえば原子）
struct Node: Codable, Identifiable {
    enum Kind: Int, Codable { case electron, quark, core }
    let id: Int
    var kind: Kind
    var p: Vec, v = Vec.zero
    /// クォークの数。三つそろうと、陽子か中性子になる
    var up = 0, down = 0
    var z = 0, n = 0, e = 0
    var age = 0.0
    /// 原子核がこわれるまでの、のこりと全体の秒数
    var fuse: Double?, span = 1.0
    /// 中性子をのみこんで、割れそう
    var split = false

    var bare: Bool { e == 0 }
    var charge: Int { z - e }
    /// 芯の大きさ。電子をまとうと、中に小さくおさまる
    var coreRadius: Double { let r = 10 * pow(Double(max(1, z + n)), 0.36); return bare ? r : min(r, 0.40 * El(max(1, z)).radius) }
    var radius: Double {
        switch kind {
        case .electron: 8
        case .quark: up + down == 1 ? 11 : 19
        case .core: bare ? coreRadius : El(z).radius
        }
    }
}
struct Bond: Codable { var a: Int, b: Int, order: Int }

/// くっつけると何になるか
enum Plan: Equatable {
    case quarks(Int, Int)               // できあがりの u と d の数
    case electron                       // 電子が原子に入る
    case fuse(z: Int, n: Int)
    case bond(order: Int)
    case no(String)
}
struct Match: Equatable { let a: Int, b: Int, plan: Plan }

/// 一瞬だけ見えるもの。記録には残さない
struct Flash { enum Kind { case ring, spark, burst }; let kind: Kind; let p: Vec, tint: SIMD3<Float>, size: Double; var age = 0.0; var life: Double }
struct Ray { enum Kind { case gamma, positron, neutrino, pion }; let kind: Kind; var p: Vec, v: Vec, age = 0.0 }
struct News: Identifiable { enum Sort { case found, note, join, decay }; let id: Int, text: String, sort: Sort, key: String? }

/// 実験室。粒と力と温度のきまり
final class Lab: Codable {
    static let height = 900.0
    var width = 1140.0
    /// 棚と道具の下にもぐらないための、左と下のかべ
    var left = 0.0, floor = 0.0
    var nodes: [Node] = [], bonds: [Bond] = []
    var found: [String: Double] = [:]
    var time = 0.0, nextID = 1
    /// 温度（K）の 10 を底とする対数
    var heat = Lab.room
    var cooling = false, natural = false
    /// 熱い部屋にとけている、描ききれない電子
    var sea = 0
    static let room = log10(293.0)

    enum CodingKeys: CodingKey { case nodes, bonds, found, time, nextID, heat, cooling, natural, sea }
    init() {}

    // ここから下は、記録しないもの
    var flashes: [Flash] = [], rays: [Ray] = [], news: [News] = []
    private var newsID = 0
    var held: Int?, target = Vec.zero
    private var place: [Int: Int] = [:]          // id → 番号
    private(set) var links: [[Int]] = []         // 番号 → つながっている結合の番号
    private(set) var group: [Int] = []           // 番号 → 分子の番号
    var dice = SystemRandomNumberGenerator()

    var kelvin: Double { pow(10, heat) }
    func index(_ id: Int) -> Int? { if let i = place[id], i < nodes.count, nodes[i].id == id { return i }; return nodes.firstIndex { $0.id == id } }
    func node(_ id: Int) -> Node? { index(id).map { nodes[$0] } }

    // MARK: つながり

    /// 結合や粒の数が変わったら、つながりを調べなおす
    func rewire() {
        place = Dictionary(uniqueKeysWithValues: nodes.enumerated().map { ($1.id, $0) })
        bonds.removeAll { place[$0.a] == nil || place[$0.b] == nil }
        links = [[Int]](repeating: [], count: nodes.count)
        for (k, b) in bonds.enumerated() { links[place[b.a]!].append(k); links[place[b.b]!].append(k) }
        group = [Int](repeating: -1, count: nodes.count)
        for i in nodes.indices where group[i] < 0 {
            var todo = [i]; group[i] = i
            while let j = todo.popLast() { for k in links[j] { let o = other(k, j); if group[o] < 0 { group[o] = i; todo.append(o) } } }
        }
    }
    private func other(_ k: Int, _ i: Int) -> Int { let b = bonds[k]; return nodes[i].id == b.a ? place[b.b]! : place[b.a]! }
    func members(_ id: Int) -> [Int] { guard let i = index(id), i < group.count else { return [] }; return group.indices.filter { group[$0] == group[i] } }
    func used(_ i: Int) -> Int { links[i].reduce(0) { $0 + bonds[$1].order } }
    /// あいている手
    func free(_ i: Int) -> Int {
        let q = nodes[i]
        guard q.kind == .core, q.z > 0, q.e > 0 else { return 0 }
        let u = used(i)
        if u == 0, q.charge != 0 { return abs(q.charge) <= 3 ? abs(q.charge) : 0 }
        return (Chem.hands(q.z).first { $0 >= u } ?? u) - u
    }
    /// 分子の見分け札
    func molecule(_ m: [Int]) -> (signature: String, formula: String, known: Molecule?) {
        let at = Dictionary(uniqueKeysWithValues: m.enumerated().map { ($1, $0) }), zs = m.map { nodes[$0].z }
        let l = bonds.compactMap { b -> (Int, Int)? in guard let x = place[b.a].flatMap({ at[$0] }), let y = place[b.b].flatMap({ at[$0] }) else { return nil }; return (x, y) }
        let s = Chem.signature(zs, l), k = Molecule.bySignature[s]
        return (s, k?.formula ?? Chem.formula(zs), k)
    }

    // MARK: 粒を出す

    @discardableResult
    func add(_ kind: Node.Kind, at p: Vec, up: Int = 0, down: Int = 0, z: Int = 0, n: Int = 0, e: Int = 0, v: Vec = .zero) -> Int {
        var q = Node(id: nextID, kind: kind, p: p, v: v)
        nextID += 1
        q.up = up; q.down = down; q.z = z; q.n = n; q.e = e
        arm(&q)
        nodes.append(q); rewire()
        return q.id
    }
    func addAtom(_ z: Int, at p: Vec) -> Int { add(.core, at: p, z: z, n: Nuclide.best(z), e: z) }
    @discardableResult
    func addMolecule(_ m: Molecule, at p: Vec) -> Int {
        let s = Self.shape(m), ids = m.zs.indices.map { addAtom(m.zs[$0], at: p + s[$0]) }
        for l in m.links { bonds.append(Bond(a: ids[l.a], b: ids[l.b], order: l.order)) }
        rewire()
        return ids[0]
    }
    func remove(_ ids: Set<Int>) { nodes.removeAll { ids.contains($0.id) }; rewire() }
    /// 分子の形。ばねが落ちつくまで、別の小さな部屋で動かしてみる
    private static var shapes: [Int: [Vec]] = [:]
    static func shape(_ m: Molecule) -> [Vec] {
        if let s = shapes[m.id] { return s }
        let l = Lab(); l.width = 4000; l.quiet = true
        let at = unfold(m.zs, m.links.map { ($0.a, $0.b) })
        for i in m.zs.indices { _ = l.addAtom(m.zs[i], at: at[i] + [2000, 450]) }
        for k in m.links { l.bonds.append(Bond(a: k.a + 1, b: k.b + 1, order: k.order)) }
        l.rewire()
        for _ in 0..<900 { l.move(1.0 / 120) }
        // 横長にそろえる
        let mid = l.nodes.reduce(Vec.zero) { $0 + $1.p } / Double(l.nodes.count)
        var xx = 0.0, yy = 0.0, xy = 0.0
        for q in l.nodes { let d = q.p - mid; xx += d.x * d.x; yy += d.y * d.y; xy += d.x * d.y }
        let t = -0.5 * atan2(2 * xy, xx - yy)
        let s = l.nodes.map { q -> Vec in let d = q.p - mid; return [d.x * cos(t) - d.y * sin(t), d.x * sin(t) + d.y * cos(t)] }
        shapes[m.id] = s
        return s
    }
    private var quiet = false
    /// からまずに、ひろげた形。何本の手でへだたっているかを、そのまま距離にする
    static func unfold(_ zs: [Int], _ links: [(Int, Int)]) -> [Vec] {
        let n = zs.count
        guard n > 1 else { return [.zero] }
        var far = [[Double]](repeating: [Double](repeating: 1e9, count: n), count: n)
        for i in 0..<n { far[i][i] = 0 }
        for (a, b) in links { let d = bondLength(zs[a], zs[b], 1); far[a][b] = d; far[b][a] = d }
        for k in 0..<n { for i in 0..<n { for j in 0..<n where far[i][k] + far[k][j] < far[i][j] { far[i][j] = far[i][k] + far[k][j] } } }
        var best: [Vec] = [], least = Double.infinity, seed: UInt64 = 7
        func roll() -> Double { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return Double(seed >> 33) / Double(UInt32.max >> 1) }
        for _ in 0..<14 {
            var x = (0..<n).map { _ in Vec(roll() - 0.5, roll() - 0.5) * 400 }
            for _ in 0..<160 { for i in 0..<n {
                var sum = Vec.zero, w = 0.0
                for j in 0..<n where j != i { let d = x[i] - x[j], r = max(0.01, d.length), k = 1 / (far[i][j] * far[i][j]); sum += (x[j] + d * (far[i][j] / r)) * k; w += k }
                x[i] = sum / w
            } }
            var bad = 0.0
            for i in 0..<n { for j in 0..<i { let e = (x[i] - x[j]).length / far[i][j] - 1; bad += e * e } }
            if bad < least { least = bad; best = x }
        }
        return best
    }
    /// ほどいた形へ、すうっと動かす行き先
    private var homes: [Int: Vec] = [:], homing = 0.0
    func tidy(_ id: Int) {
        let m = members(id), at = Dictionary(uniqueKeysWithValues: m.enumerated().map { ($1, $0) })
        guard m.count > 2 else { return }
        let l = bonds.compactMap { b -> (Int, Int)? in guard let x = place[b.a].flatMap({ at[$0] }), let y = place[b.b].flatMap({ at[$0] }) else { return nil }; return (x, y) }
        let goal = Lab.unfold(m.map { nodes[$0].z }, l), g = goal.reduce(.zero, +) / Double(m.count), c = m.reduce(Vec.zero) { $0 + nodes[$1].p } / Double(m.count)
        // いまの向きに、いちばん近い置きかた（裏返しもふくむ）
        var best: (Double, [Vec])?
        for flip in [1.0, -1] {
            let q = goal.map { Vec($0.x - g.x, ($0.y - g.y) * flip) }
            var re = 0.0, im = 0.0
            for (k, i) in m.enumerated() { let p = nodes[i].p - c; re += p.x * q[k].x + p.y * q[k].y; im += p.y * q[k].x - p.x * q[k].y }
            let t = atan2(im, re), score = hypot(re, im)
            if best == nil || score > best!.0 { best = (score, q.map { c + Vec($0.x * cos(t) - $0.y * sin(t), $0.x * sin(t) + $0.y * cos(t)) }) }
        }
        homes = Dictionary(uniqueKeysWithValues: zip(m.map { nodes[$0].id }, best!.1)); homing = 0.9
    }

    // MARK: くっつける

    /// 手でくっつけたときに何が起きるか。force なら、原子どうしでも核融合させる
    func plan(_ i: Int, _ j: Int, force: Bool) -> Plan? {
        let a = nodes[i], b = nodes[j]
        switch (a.kind, b.kind) {
        case (.quark, .quark):
            let u = a.up + b.up, d = a.down + b.down
            return u + d <= 3 ? .quarks(u, d) : nil
        case (.electron, .core), (.core, .electron):
            let (c, k) = a.kind == .core ? (a, i) : (b, j)
            if c.z == 0 { return nil }
            if !links[k].isEmpty { return nil }
            let extra: Int = switch El(c.z).family { case .halogen: 1; case .nonmetal: c.z == 1 ? 1 : c.z == 6 ? 0 : [7, 15].contains(c.z) ? 3 : 2; default: 0 }
            return c.e < c.z + extra ? .electron : .no("電子は、もういっぱい")
        case (.core, .core):
            let alone = links[i].isEmpty && links[j].isEmpty
            let stuck = !a.bare && !b.bare && Chem.hands(a.z).max() ?? 0 == 0 && Chem.hands(b.z).max() ?? 0 == 0
            if a.bare || b.bare || force || (stuck && alone) {
                guard alone else { return .no(a.bare || b.bare ? "分子の電子にはばまれて、芯まで届かない" : "分子のままでは、芯どうしは出会えない") }
                let z = a.z + b.z, n = a.n + b.n
                if z == 0 { return .no("中性子どうしだけでは、くっつかない") }
                if z > El.count { return .no("119番より先は、まだだれも見たことがない") }
                return .fuse(z: z, n: n)
            }
            return link(i, j)
        default: return nil
        }
    }
    /// 分子としての、つなぎかた
    private func link(_ i: Int, _ j: Int) -> Plan? {
        let a = nodes[i], b = nodes[j]
        if place[a.id] == nil { rewire() }
        if links[i].contains(where: { other($0, i) == j }) { return nil }
        let same = group[i] == group[j]
        func none(_ z: Int) -> Bool { (Chem.hands(z).max() ?? 0) == 0 }
        if none(a.z) || none(b.z) { return .no("\(El(none(a.z) ? a.z : b.z).name)は、だれとも手をつながない") }
        if Chem.isMetal(a.z), Chem.isMetal(b.z) { return .no("金属どうしは、小さな分子にならない") }
        if a.charge != 0 || b.charge != 0 {
            guard links[i].isEmpty, links[j].isEmpty, a.charge * b.charge < 0 else { return .no(a.charge * b.charge > 0 ? "同じ電気どうしは、しりぞけあう" : "電子の数がそろっていない") }
        }
        var fa = free(i), fb = free(j)
        if same { return fa > 0 && fb > 0 ? .bond(order: min(fa, fb, 3)) : nil }
        // 手があいていなければ、手をふやすか、二重の手をほどく
        if fa == 0 { fa = spare(i, with: b.z) }
        if fb == 0 { fb = spare(j, with: a.z) }
        if fa == 0 || fb == 0 { return .no("\(El(fa == 0 ? a.z : b.z).name)の手が、もうあいていない") }
        return .bond(order: min(fa, fb, 3))
    }
    private func spare(_ i: Int, with z: Int) -> Int {
        let q = nodes[i], u = used(i)
        if Chem.grows(q.z, with: z), let more = Chem.hands(q.z).first(where: { $0 > u }) { return more - u }
        return links[i].contains { bonds[$0].order > 1 } ? 1 : 0
    }

    /// つかんだもののそばで、いちばん近い相手
    func match(_ id: Int, force: Bool, reach: Double = 24) -> Match? {
        guard let h = index(id) else { return nil }
        let mine = group[h]
        var best: (Double, Match)?, no: (Double, Match)?
        for i in nodes.indices where group[i] == mine {
            if force, i != h { continue }
            for j in nodes.indices where j != i {
                let same = group[j] == mine
                if same && (i != h || force) { continue }
                let d = (nodes[i].p - nodes[j].p).length - nodes[i].radius - nodes[j].radius + (i == h ? 0 : 6)
                guard d < (same ? -4 : reach) else { continue }
                guard let p = plan(i, j, force: force) else { continue }
                let m = Match(a: nodes[i].id, b: nodes[j].id, plan: p)
                if case .no = p { if !same, no == nil || d < no!.0 { no = (d, m) } } else if best == nil || d < best!.0 { best = (d, m) }
            }
        }
        return best?.1 ?? no?.1
    }

    func join(_ m: Match) {
        guard let i = index(m.a), let j = index(m.b) else { return }
        let a = nodes[i], b = nodes[j], mid = (a.p + b.p) / 2, wa = Double(max(1, a.z + a.n)), wb = Double(max(1, b.z + b.n)), heavy = (a.p * wa + b.p * wb) / (wa + wb), v = (a.v * wa + b.v * wb) / (wa + wb)
        switch m.plan {
        case .no: return
        case .quarks(let u, let d):
            nodes[i].up = u; nodes[i].down = d; nodes[i].p = mid; nodes[i].v = v
            nodes.remove(at: j); rewire()
            if u + d == 3 { settle(m.a) } else { flash(.spark, mid, [1, 0.8, 0.9], 26) }
        case .electron:
            let (c, e) = a.kind == .core ? (i, j) : (j, i), id = nodes[c].id, where_ = nodes[e].p
            nodes[c].e += 1
            nodes.remove(at: e); rewire()
            flash(.spark, where_, [0.5, 0.8, 1], 24)
            if let q = node(id) { if q.charge == 0 { neutral(id) } else { tell("電子が入った（あと \(max(0, q.charge)) つで中性）", .join) } }
        case .fuse(let z, let n):
            let split = a.z + b.z == 92 && a.n + b.n == 144 && (a.z == 0 || b.z == 0) || a.z + b.z == 94 && a.n + b.n == 146 && (a.z == 0 || b.z == 0)
            nodes[i].z = z; nodes[i].n = n; nodes[i].e = min(a.e + b.e, z); nodes[i].p = heavy; nodes[i].v = v; nodes[i].split = split; nodes[i].age = 0
            arm(&nodes[i])
            nodes.remove(at: j); rewire()
            flash(.ring, heavy, [1, 0.86, 0.6], 60 + Double(nodes[index(m.a)!].coreRadius)); flash(.burst, heavy, [1, 0.8, 0.5], 40)
            if a.z > 0, b.z > 0 { rays.append(Ray(kind: .gamma, p: heavy, v: .polar(420, .random(in: 0...6.28)))) }
            fused(m.a, from: (a, b))
        case .bond(let order):
            for (k, o) in [(i, b), (j, a)] where free(k) == 0 && !(group[i] == group[j]) {
                // 手をふやせないなら、二重の手をひとつほどく
                let q = nodes[k], u = used(k)
                if Chem.grows(q.z, with: o.z), Chem.hands(q.z).contains(where: { $0 > u }) { continue }
                if let t = links[k].filter({ bonds[$0].order > 1 }).max(by: { bonds[$0].order < bonds[$1].order }) { bonds[t].order -= 1 }
            }
            nodes[i].e = a.z; nodes[j].e = b.z
            bonds.append(Bond(a: a.id, b: b.id, order: order)); rewire()
            relax(a.id)
            let c = (El(a.z).tint + El(b.z).tint) / 2
            flash(.ring, mid, c, 46); flash(.burst, mid, c, 26)
            built(a.id)
        }
    }
    /// 手があまった酸素などを、となりとつなぎなおす
    private func relax(_ id: Int) {
        for i in members(id) {
            guard free(i) > 0 else { continue }
            for k in links[i] {
                let o = other(k, i), more = min(free(i), 3 - bonds[k].order)
                guard more > 0 else { continue }
                let f = free(o)
                if f > 0 { bonds[k].order += min(more, f) }
                else if nodes[i].z == 8, Chem.grows(nodes[o].z, with: 8), let next = Chem.hands(nodes[o].z).first(where: { $0 > used(o) }) { bonds[k].order += min(more, next - used(o)) }
            }
        }
    }

    // MARK: できあがり

    private func settle(_ id: Int) {
        guard let i = index(id) else { return }
        let u = nodes[i].up, p = nodes[i].p
        nodes[i].kind = .core; nodes[i].up = 0; nodes[i].down = 0; nodes[i].age = 0; nodes[i].e = 0
        nodes[i].z = u >= 2 ? 1 : 0; nodes[i].n = u >= 2 ? 0 : 1; nodes[i].fuse = nil
        let proton = u >= 2, c: SIMD3<Float> = proton ? [1, 0.5, 0.4] : [0.55, 0.7, 1]
        flash(.ring, p, c, 60); flash(.burst, p, c, 34)
        if u == 3 || u == 0 {
            rays.append(Ray(kind: .pion, p: p, v: .polar(260, .random(in: 0...6.28))))
            // パイ粒子はやがて電子か陽電子になり、部屋ぜんたいの電気はかわらない
            if natural {
                if u == 3, let k = nodes.firstIndex(where: { $0.kind == .electron }) { flash(.burst, nodes[k].p, [1, 0.9, 0.6], 30); nodes.remove(at: k); rewire() }
                if u == 0 { add(.electron, at: p + [0, 60]) }
            }
            tell(u == 3 ? "デルタ粒子は一瞬でこわれ、陽子になった" : "デルタ粒子は一瞬でこわれ、中性子になった", .decay)
        }
        find(proton ? "p" : "n", proton ? "陽子ができた" : "中性子ができた")
    }
    private func fused(_ id: Int, from: (Node, Node)) {
        guard let q = node(id) else { return }
        if q.split { tell("中性子をのみこんだ\(El(q.z).name)が、ふるえている", .decay); return }
        let name = Self.isotope(q.z, q.n)
        if !q.bare, q.charge == 0 { neutral(id) }
        if from.0.z > 0, from.1.z > 0 || found["i:\(q.z)-\(q.n)"] == nil { tell(q.fuse == nil ? "\(name)の原子核ができた" : "\(name)の原子核ができた。不安定で、もうすぐこわれる", .join) }
        found["i:\(q.z)-\(q.n)"] = found["i:\(q.z)-\(q.n)"] ?? time
    }
    /// 電子がそろって、中性の原子になった
    private func neutral(_ id: Int) {
        guard let q = node(id), q.z > 0, q.charge == 0 else { return }
        flash(.ring, q.p, El(q.z).tint, El(q.z).radius * 2)
        if found["e:\(q.z)"] == nil { flash(.burst, q.p, El(q.z).tint, El(q.z).radius * 1.6) }
        found["i:\(q.z)-\(q.n)"] = found["i:\(q.z)-\(q.n)"] ?? time
        find("e:\(q.z)", "\(q.z)番の元素、\(El(q.z).name)ができた")
    }
    private func built(_ id: Int) {
        let m = members(id), r = molecule(m)
        if let k = r.known { if found[k.key] == nil { find(k.key, "\(k.name)ができた　\(k.formula)") } else { tell("\(k.name)　\(k.formula)", .join) } }
        else { tell("\(r.formula)" + (m.contains { free($0) > 0 } ? "　まだ手があまっている" : "　図鑑にのっていない分子"), .join) }
    }
    static func isotope(_ z: Int, _ n: Int) -> String {
        if z == 1 { return ["水素1", "重水素", "三重水素"][min(2, n)] }
        return "\(El(z).name)\(z + n)"
    }
    func find(_ key: String, _ text: String) {
        let new = found[key] == nil
        if new { found[key] = time }
        tell(text, new ? .found : .join, key)
    }
    func tell(_ t: String, _ s: News.Sort, _ key: String? = nil) {
        guard !quiet else { return }
        newsID += 1
        news.append(News(id: newsID, text: t, sort: s, key: key))
        if news.count > 40 { news.removeFirst(20) }
    }
    func flash(_ k: Flash.Kind, _ p: Vec, _ c: SIMD3<Float>, _ s: Double) {
        guard !quiet, flashes.count < 160 else { return }
        flashes.append(Flash(kind: k, p: p, tint: c, size: s, life: k == .ring ? 0.9 : k == .burst ? 0.7 : 0.35))
    }
    private func arm(_ q: inout Node) {
        guard q.kind == .core else { return }
        if q.split { q.fuse = 1.5; q.span = 1.5; return }
        q.fuse = Nuclide.wait(q.z, q.n); q.span = q.fuse ?? 1
    }

    // MARK: 手をくわえる

    /// 陽子・中性子・電子の数を、じかに変える
    func adjust(_ id: Int, z dz: Int = 0, n dn: Int = 0, e de: Int = 0) {
        guard let i = index(id), nodes[i].kind == .core, links[i].isEmpty else { return }
        let q = nodes[i], z = q.z + dz, n = q.n + dn, e = q.e + de
        guard z >= 0, n >= 0, z + n > 0, z <= El.count, n < 190, e >= 0, e <= z + 3, z > 0 || (n == 1 && e == 0) else { return }
        nodes[i].z = z; nodes[i].n = n; nodes[i].e = min(e, z + 3)
        if dz != 0 || dn != 0 { nodes[i].split = false; arm(&nodes[i]) }
        if z > 0, nodes[i].charge == 0 { neutral(id) }
    }
    func fill(_ id: Int) { if let i = index(id), nodes[i].kind == .core, nodes[i].z > 0, links[i].isEmpty, nodes[i].charge != 0 { nodes[i].e = nodes[i].z; neutral(id) } }
    func balance(_ id: Int) { if let q = node(id), q.kind == .core, q.z > 0 { adjust(id, n: Nuclide.best(q.z) - q.n) } }
    func hurry(_ id: Int) { if let i = index(id), let _ = Nuclide.decay(nodes[i].z, nodes[i].n), nodes[i].fuse == nil { nodes[i].fuse = 0.8; nodes[i].span = 0.8 } }

    /// 結合の手の数を 1 → 2 → 3 と変える。できなければ 1 にもどす
    func cycle(_ k: Int) {
        guard k < bonds.count, let i = place[bonds[k].a], let j = place[bonds[k].b] else { return }
        let old = bonds[k].order
        bonds[k].order = old < 3 && free(i) > 0 && free(j) > 0 ? old + 1 : 1
        if bonds[k].order != old { flash(.spark, (nodes[i].p + nodes[j].p) / 2, [1, 1, 1], 24); built(bonds[k].a) }
        else { tell("ここの手は、これ以上ふやせない", .note) }
    }
    func detach(_ id: Int) {
        guard let i = index(id), !links[i].isEmpty else { return }
        let c = nodes[i].p, to = links[i].map { nodes[other($0, i)].p }.reduce(Vec.zero, +) / Double(links[i].count), d = c - to
        bonds.removeAll { $0.a == id || $0.b == id }
        nodes[i].v += (d.length > 1 ? d / d.length : [0, 1]) * 160
        rewire(); flash(.burst, (c + to) / 2, [1, 0.9, 0.8], 24)
    }
    func scatter(_ id: Int) {
        let m = members(id), mid = m.reduce(Vec.zero) { $0 + nodes[$1].p } / Double(max(1, m.count)), ids = Set(m.map { nodes[$0].id })
        for i in m { let d = nodes[i].p - mid; nodes[i].v += (d.length > 1 ? d / d.length : Vec.polar(1, .random(in: 0...6.28))) * 190 }
        bonds.removeAll { ids.contains($0.a) }
        rewire(); flash(.ring, mid, [1, 0.9, 0.8], 90)
    }
    /// 手があまっている原子どうしで、輪をつくれるところ
    func ring(_ id: Int) -> (Int, Int)? {
        let open = members(id).filter { free($0) > 0 }
        var best: (Int, Int, Int)?
        for i in open {
            var far = [i: 0], todo = [i]
            while !todo.isEmpty { let q = todo.removeFirst(); for k in links[q] { let o = other(k, q); if far[o] == nil { far[o] = far[q]! + 1; todo.append(o) } } }
            for j in open where j > i { if let d = far[j], (2...6).contains(d) { let bad = [5: 0, 4: 1, 6: 2, 3: 3, 2: 4][d]!; if best == nil || bad < best!.2 { best = (i, j, bad) } } }
        }
        return best.map { ($0.0, $0.1) }
    }
    func close(_ id: Int) {
        guard let (i, j) = ring(id) else { return }
        bonds.append(Bond(a: nodes[i].id, b: nodes[j].id, order: min(free(i), free(j), 3)))
        let a = nodes[i].id
        rewire(); relax(a); tidy(a); flash(.ring, nodes[i].p, [1, 1, 1], 60); built(a)
    }
    /// うでを切らずに、水素でうめる
    func hydrogenate(_ id: Int) {
        for i in members(id) {
            let k = free(i), out = links[i].map { nodes[i].p - nodes[other($0, i)].p }.reduce(Vec.zero, +), base = out.length > 1 ? out.angle : 0
            for s in 0..<k {
                let h = addAtom(1, at: nodes[i].p + .polar(50, base + (Double(s) - Double(k - 1) / 2) * 1.3))
                bonds.append(Bond(a: nodes[i].id, b: h, order: 1)); rewire()
            }
        }
        tidy(id); flash(.ring, node(id)?.p ?? .zero, El(1).tint, 90); built(id)
    }

    // MARK: 時を進める

    func step(_ dt: Double) {
        time += dt
        if cooling { heat = max(Lab.room, heat - 0.22 * dt); if heat == Lab.room { cooling = false; tell("部屋の温度まで冷えた", .note) } }
        for i in flashes.indices { flashes[i].age += dt }
        flashes.removeAll { $0.age > $0.life }
        for i in rays.indices { rays[i].age += dt; rays[i].p += rays[i].v * dt }
        rays.removeAll { $0.age > 6 || $0.p.x < -80 || $0.p.y < -80 || $0.p.x > width + 80 || $0.p.y > Lab.height + 80 }
        burn(dt)
        decays(dt)
        let sub = 2
        for _ in 0..<sub { move(dt / Double(sub)) }
        if natural { meet(dt) }
    }

    private func gauss() -> Double { sqrt(-2 * log(Double.random(in: 1e-9...1))) * cos(.random(in: 0...(2 * .pi))) }
    private func chance(_ rate: Double, _ dt: Double) -> Bool { Double.random(in: 0...1) < 1 - exp(-rate * dt) }

    /// ばねと、しりぞけあう力と、熱のふるえ
    private func move(_ dt: Double) {
        let count = nodes.count
        guard count > 0 else { return }
        if links.count != count { rewire() }
        var f = [Vec](repeating: .zero, count: count)
        let radius = nodes.map(\.radius), hold = held.flatMap(index), mine = hold.map { group[$0] } ?? -1
        // 結合のばね
        for b in bonds {
            let i = place[b.a]!, j = place[b.b]!, d = nodes[j].p - nodes[i].p, r = max(1, d.length), u = d / r
            let rest = Lab.bondLength(nodes[i].z, nodes[j].z, b.order), s = 230 * (r - rest) + 9 * ((nodes[j].v - nodes[i].v) * u).sum()
            f[i] += u * s; f[j] -= u * s
        }
        // 角度のばね
        for i in nodes.indices where links[i].count > 1 {
            let c = nodes[i], arms = links[i].map { k -> (Int, Double, Double) in let o = other(k, i), d = nodes[o].p - c.p; return (o, d.angle, max(12, d.length)) }.sorted { $0.1 < $1.1 }, k = arms.count
            for s in 0..<k {
                let a = arms[s], b = arms[(s + 1) % k]
                var gap = b.1 - a.1; if gap <= 0 { gap += 2 * .pi }
                if k == 2, gap > .pi { continue }
                let want = k > 2 ? 2 * .pi / Double(k) : bend(i), t = 900 * (gap - want)
                let pa = Vec(-sin(a.1), cos(a.1)) * t * (50 / a.2), pb = Vec(-sin(b.1), cos(b.1)) * t * (50 / b.2)
                f[a.0] += pa; f[b.0] -= pb; f[i] += pb - pa
            }
        }
        // はなれている粒どうし
        for i in 0..<count {
            for j in (i + 1)..<max(i + 1, count) {
                let d = nodes[j].p - nodes[i].p, near = radius[i] + radius[j] + 8, r2 = d.x * d.x + d.y * d.y
                guard r2 < near * near else { continue }
                let r = max(0.5, r2.squareRoot()), u = r > 0.6 ? d / r : Vec.polar(1, Double(i) * 2.4)
                if group[i] == group[j] {
                    if links[i].contains(where: { let o = other($0, i); return o == j || links[o].contains { other($0, o) == j } }) { continue }
                    let s = 60 * (near * 0.94 - r); if s > 0 { f[i] -= u * s; f[j] += u * s }
                } else {
                    // つかんでいるものは、よけさせずに近づける
                    if mine >= 0, group[i] == mine || group[j] == mine { if approach { continue } }
                    let s = 70 * (near - r); f[i] -= u * s; f[j] += u * s
                }
            }
        }
        if natural { pullTogether(&f) }
        let fade = exp(-1.7 * dt), kick = sqrt(1 - fade * fade), hot = quiet ? 0 : 4 + 2.1 * pow(max(0, heat), 1.9)
        for i in nodes.indices {
            let q = nodes[i], light = q.kind == .core && !q.bare || q.z + q.n > 1 ? pow(Double(q.z + q.n), -0.16) : q.kind == .electron ? 1.5 : 1
            var v = (q.v + f[i] * dt) * fade
            if hot > 0 { v += Vec(gauss(), gauss()) * (hot * light * kick) }
            let s = v.length; if s > 1400 { v *= 1400 / s }
            nodes[i].v = v; nodes[i].p += v * dt; nodes[i].age += dt
            // かべ
            if group[i] == mine { continue }
            let r = radius[i]
            if nodes[i].p.x < left + r { nodes[i].p.x = left + r; nodes[i].v.x = abs(v.x) * 0.6 }
            if nodes[i].p.x > width - r { nodes[i].p.x = max(r, width - r); nodes[i].v.x = -abs(v.x) * 0.6 }
            if nodes[i].p.y < floor + r { nodes[i].p.y = floor + r; nodes[i].v.y = abs(v.y) * 0.6 }
            if nodes[i].p.y > Lab.height - r { nodes[i].p.y = Lab.height - r; nodes[i].v.y = -abs(v.y) * 0.6 }
        }
        if homing > 0 {
            homing -= dt
            for i in nodes.indices where hold == nil { if let g = homes[nodes[i].id] { nodes[i].p += (g - nodes[i].p) * min(1, dt * 9); nodes[i].v *= 0.9 } }
            if homing <= 0 { homes = [:] }
        }
        if let h = hold {
            let d = (target - nodes[h].p) * min(1, dt * 34)
            for i in nodes.indices where group[i] == mine { nodes[i].p += i == h ? d : d * 0.86 }
            nodes[h].v = d / dt * 0.25
        }
    }
    /// つかんでいるものが、いま相手に近づけるところか
    var approach = false
    static func bondLength(_ a: Int, _ b: Int, _ order: Int) -> Double { (El(a).radius + El(b).radius) * (Chem.ionic(a, b) ? 0.94 : 0.86) - 5 * Double(order - 1) }
    /// 手が二本のときの、開く角度
    private func bend(_ i: Int) -> Double {
        let z = nodes[i].z, o = links[i].map { bonds[$0].order }
        if [4, 12, 20, 30, 48, 80, 36, 54, 92].contains(z) { return .pi }
        if z == 6 || z == 7 || z == 14 || z == 22 { return o.contains(3) || o.filter { $0 == 2 }.count > 1 ? .pi : 2.09 }
        return z == 8 ? 1.86 : z == 16 || z == 34 ? (o.contains(2) ? 2.09 : 1.65) : 2.09
    }

    /// 自然のままのときの、引きあう力
    private func pullTogether(_ f: inout [Vec]) {
        if heat < 3.55 {
            // 手のあいている原子は、ゆっくり近づいていく
            let open = nodes.indices.filter { nodes[$0].charge == 0 && nodes[$0].id != held && free($0) > 0 }
            for i in open {
                var best = Double.infinity, to = Vec.zero
                for j in open where group[j] != group[i] && !(Chem.isMetal(nodes[i].z) && Chem.isMetal(nodes[j].z)) { let d = nodes[j].p - nodes[i].p, r = d.length; if r < best { best = r; to = d } }
                if best < .infinity, best > 1 { f[i] += to / best * 55 }
            }
        }
        for i in nodes.indices {
            let q = nodes[i]
            if q.kind == .quark, heat < 12.3 {
                // 強い力。離れても弱くならない
                var best = Double.infinity, to = Vec.zero
                for j in nodes.indices where j != i && nodes[j].kind == .quark { let d = nodes[j].p - q.p, r = d.length; if r < best { best = r; to = d } }
                if best < .infinity, best > 1 { f[i] += to / best * 420 }
            } else if q.kind == .electron, heat < 4.2 {
                var best = Double.infinity, to = Vec.zero
                for j in nodes.indices where nodes[j].kind == .core && nodes[j].charge > 0 { let d = nodes[j].p - q.p, r = d.length; if r < best { best = r; to = d } }
                if best < .infinity, best > 1 { f[i] += to / best * min(400, 30000 / best) }
            } else if q.kind == .core, q.z == 0, heat < 6.8 {
                // 中性子は、割れやすいウランにすいよせられる
                var best = Double.infinity, to = Vec.zero
                for j in nodes.indices where nodes[j].z == 92 && nodes[j].n == 143 { let d = nodes[j].p - q.p, r = d.length; if r < best { best = r; to = d } }
                if best < .infinity, best > 1 { f[i] += to / best * 300 }
            } else if q.kind == .core, q.z + q.n <= 3, heat < 9.9, heat > 6.8 {
                // 冷えるまでのわずかな時間に、芯どうしが出会えるように
                var best = Double.infinity, to = Vec.zero
                for j in nodes.indices where j != i && nodes[j].kind == .core && nodes[j].z + q.z > 0 && Nuclide.holds(nodes[j].z + q.z, nodes[j].n + q.n) && !(cooling && q.z * nodes[j].z > 0 && min(q.z + q.n, nodes[j].z + nodes[j].n) == 1) { let d = nodes[j].p - q.p, r = d.length; if r < best { best = r; to = d } }
                if best < .infinity, best > 1 { f[i] += to / best * 260 }
            }
        }
    }

    /// 熱でこわれる
    private func burn(_ dt: Double) {
        guard heat > 3.4 else { return }
        let t = kelvin, cap = 420
        // 結合がほどける
        let gone = bonds.indices.filter { t > 3800 * pow(Double(bonds[$0].order), 0.6) && chance(0.6 + 2 * (heat - 3.5), dt) }
        if !gone.isEmpty {
            for k in gone { if let i = place[bonds[k].a], let j = place[bonds[k].b] { flash(.spark, (nodes[i].p + nodes[j].p) / 2, [1, 0.7, 0.5], 24); let u = nodes[j].p - nodes[i].p; nodes[i].v -= u; nodes[j].v += u } }
            for k in gone.reversed() { bonds.remove(at: k) }
            rewire()
        }
        var fresh: [Node] = []
        func emit(_ k: Node.Kind, _ q: Node, up: Int = 0, down: Int = 0, z: Int = 0, n: Int = 0) {
            let a = Double.random(in: 0...(2 * .pi))
            var o = Node(id: nextID, kind: k, p: q.p + .polar(q.radius + 6, a), v: .polar(180, a))
            nextID += 1; o.up = up; o.down = down; o.z = z; o.n = n; fresh.append(o)
        }
        for i in nodes.indices where nodes[i].id != held {
            let q = nodes[i]
            if q.kind == .core, q.e > 0, links[i].isEmpty {
                // 外の電子からはがれる。芯に近い電子ほど、高い温度がいる
                let outer = q.z - q.e + 1
                if outer > 0, t > 13000 * pow(Double(outer), 1.4), chance(4 + Double(q.e), dt) {
                    nodes[i].e -= 1
                    if nodes.count + fresh.count < cap { emit(.electron, q) } else { sea += 1 }
                }
            }
            if q.kind == .core, heat > 9.75, q.z + q.n > 1, chance(1.5 + 4 * (heat - 9.75), dt) {
                let p = Double.random(in: 0...1) < Double(q.z) / Double(q.z + q.n)
                nodes[i].z -= p ? 1 : 0; nodes[i].n -= p ? 0 : 1; nodes[i].e = min(q.e, nodes[i].z)
                if nodes[i].z == 0, nodes[i].n > 1 { nodes[i].n -= 1; emit(.core, q, n: 1) }
                arm(&nodes[i]); emit(.core, q, z: p ? 1 : 0, n: p ? 0 : 1)
            } else if q.kind == .core, heat > 12.3, q.z + q.n == 1, chance(2.5, dt) {
                nodes[i].kind = .quark; nodes[i].e = 0; nodes[i].fuse = nil
                nodes[i].up = 1; nodes[i].down = 0; nodes[i].z = 0; nodes[i].n = 0
                if q.z == 1 { emit(.quark, q, up: 1); emit(.quark, q, down: 1) } else { emit(.quark, q, down: 1); emit(.quark, q, down: 1) }
                if found["soup"] == nil { find("soup", "陽子と中性子がとけて、クォークのスープになった") }
            } else if q.kind == .quark, q.up + q.down == 2, heat > 12.3, chance(3, dt) {
                if q.up > 0 { nodes[i].up -= 1; emit(.quark, q, up: 1) } else { nodes[i].down -= 1; emit(.quark, q, down: 1) }
            }
        }
        if !fresh.isEmpty { nodes += fresh; rewire() }
    }

    /// 自然のままに、出会ったものがくっつく
    private func meet(_ dt: Double) {
        let t = kelvin
        var done = Set<Int>(), joins: [Match] = []
        // 片方のクォークばかりが残ったときだけ、三つとも同じものがくっつく
        let ups = nodes.reduce(0) { $0 + $1.up }, downs = nodes.reduce(0) { $0 + $1.down }, lonely = ups == 0 || downs == 0
        for i in nodes.indices {
            let a = nodes[i]
            if a.id == held || done.contains(i) { continue }
            // とけていた電子をひろう
            if sea > 0, a.kind == .core, a.charge > 0, t < 11000, chance(1.5, dt) { sea -= 1; nodes[i].e += 1; neutral(a.id); continue }
            for j in (i + 1)..<max(i + 1, nodes.count) where !done.contains(j) {
                let b = nodes[j]
                guard b.id != held, group[i] != group[j], (a.p - b.p).length < a.radius + b.radius + 9 else { continue }
                var ok = false
                switch (a.kind, b.kind) {
                case (.quark, .quark):
                    guard heat < 12.3 else { continue }
                    let u = a.up + b.up, d = a.down + b.down
                    if u + d == 4 {
                        // 二つ組どうしがぶつかったら、ひとつゆずる
                        if chance(3, dt) { if b.up > 0, a.down > 0 || lonely { nodes[i].up += 1; nodes[j].up -= 1 } else if b.down > 0, a.up > 0 || lonely { nodes[i].down += 1; nodes[j].down -= 1 } else { continue }; done.insert(i); done.insert(j); joins.append(Match(a: a.id, b: -1, plan: .electron)) }
                        continue
                    }
                    ok = u + d <= 2 ? chance(12, dt) : u + d == 3 && (u == 3 || d == 3 ? lonely && chance(4, dt) : chance(14, dt))
                case (.electron, .core), (.core, .electron):
                    let c = a.kind == .core ? a : b
                    ok = c.charge > 0 && t < 11000 * pow(Double(c.charge), 1.4) && chance(10, dt)
                case (.core, .core):
                    if a.bare || b.bare || heat > 6.5 {
                        guard links[i].isEmpty, links[j].isEmpty, heat < 9.75, Nuclide.holds(a.z + b.z, a.n + b.n), a.z + b.z > 0 else { continue }
                        if a.z == 0 || b.z == 0 { ok = chance(6, dt) }
                        else { ok = t > 6e6 * pow(Double(a.z * b.z), 1.2) && a.z + b.z <= 28 && !(cooling && min(a.z + a.n, b.z + b.n) == 1) && chance(a.z * b.z <= 2 ? 6 : 1.6, dt) }
                    } else {
                        guard t < 3600, a.charge == 0, b.charge == 0, free(i) > 0, free(j) > 0, members(a.id).count + members(b.id).count <= 16 else { continue }
                        ok = chance(5, dt)
                    }
                default: continue
                }
                if ok, let p = plan(i, j, force: heat > 6.5) { if case .no = p { continue }; joins.append(Match(a: a.id, b: b.id, plan: p)); done.insert(i); done.insert(j); break }
            }
        }
        for m in joins { if m.b < 0 { if let i = index(m.a), nodes[i].up + nodes[i].down == 3 { settle(m.a) } } else { join(m) } }
    }

    /// 不安定な原子核がこわれる
    private func decays(_ dt: Double) {
        guard nodes.contains(where: { $0.fuse != nil }) else { return }
        for id in nodes.filter({ $0.fuse != nil && $0.id != held }).map(\.id) {
            guard let i = index(id), let f = nodes[i].fuse else { continue }
            if f > dt { nodes[i].fuse = f - dt; continue }
            burst(id)
        }
    }
    private func burst(_ id: Int) {
        guard let i = index(id) else { return }
        var q = nodes[i]
        guard let d = q.split ? .fission : Nuclide.decay(q.z, q.n) else { nodes[i].fuse = nil; return }
        let from = Self.isotope(max(1, q.z), q.n), was = q.charge == 0, a = Double.random(in: 0...(2 * .pi)), dir = Vec.polar(1, a)
        if !links[i].isEmpty { bonds.removeAll { $0.a == id || $0.b == id } }
        var born: [(z: Int, n: Int, e: Int, v: Vec)] = []
        switch d {
        case .betaMinus:
            q.z += 1; q.n -= 1
            if was { q.e = q.z }
            rays.append(Ray(kind: .neutrino, p: q.p, v: dir * 500)); flash(.spark, q.p + dir * 20, [0.5, 0.8, 1], 40)
        case .betaPlus:
            q.z -= 1; q.n += 1
            q.e = min(q.e, was ? q.z : q.e)
            rays.append(Ray(kind: .positron, p: q.p, v: dir * 260)); rays.append(Ray(kind: .neutrino, p: q.p, v: dir * -500))
        case .alpha: q.z -= 2; q.n -= 2; let e = was ? 2 : 0; q.e = max(0, q.e - e); born = [(2, 2, e, dir * 300)]
        case .neutron: q.n -= 1; born = [(0, 1, 0, dir * 240)]
        case .proton: q.z -= 1; q.e = min(q.e, q.z); born = [(1, 0, 0, dir * 240)]
        case .twins: q.z = 2; q.n = 2; q.e /= 2; born = [(2, 2, q.e, dir * 170)]; q.v -= dir * 170
        case .fission:
            let total = q.z + q.n, e = q.e
            q.z = 56; q.n = 85; q.e = min(e, 56); q.split = false
            let z = (total > 236 ? 94 : 92) - 56
            born = [(z, total - 141 - 3 - z, max(0, min(z, e - 56)), dir * 330)] + (0..<3).map { k in (0, 1, 0, Vec.polar(300, a + 1.6 + Double(k) * 1.5)) }
            q.v -= dir * 210
            flash(.ring, q.p, [1, 0.8, 0.5], 230)
        }
        q.age = 0
        arm(&q)
        if q.z == 0, q.n > 1 { let more = q.n - 1; q.n = 1; for k in 0..<more { born.append((0, 1, 0, .polar(200, Double(k) * 2.4))) } }
        nodes[i] = q
        for b in born { let r = q.radius + El(max(1, b.z)).radius * (b.e > 0 ? 1 : 0.5) + 6; add(.core, at: q.p + b.v / max(1, b.v.length) * r, z: b.z, n: b.n, e: b.e, v: b.v) }
        rewire()
        flash(.burst, q.p, [1, 0.75, 0.45], 46); flash(.ring, q.p, [1, 0.75, 0.45], 90)
        if q.z > 0 { found["i:\(q.z)-\(q.n)"] = found["i:\(q.z)-\(q.n)"] ?? time }
        switch d {
        case .fission: find("fission", "核分裂。\(El(56).name)とクリプトンと、中性子が三つ")
        case .twins: tell("ベリリウム8が、ヘリウムふたつにもどった", .decay)
        default: tell("\(from) → \(Self.isotope(max(1, q.z), q.n))", .decay)
        }
        if q.z > 0, q.charge == 0, found["e:\(q.z)"] == nil { neutral(id) }
        for b in born where b.z == 2 && b.e == 2 && found["e:2"] == nil { find("e:2", "2番の元素、ヘリウムができた") }
    }
}

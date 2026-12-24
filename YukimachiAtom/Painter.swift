import Foundation

/// 実験室のようすを、光の粒のならびに書きかえる
enum Painter {
    typealias I = Lens.Inst
    static let up: SIMD3<Float> = [1, 0.44, 0.34], down: SIMD3<Float> = [0.40, 0.60, 1], electron: SIMD3<Float> = [0.42, 0.80, 1]
    private static func seed(_ id: Int) -> Double { Double((id &* 2654435761) & 0xFFFF) / 65536 }

    static func scene(_ l: Lab, clock t: Double, pixels px: Double, cloud: Bool, hands: Bool, selected: Set<Int> = [], match: Match? = nil) -> [I] {
        var skin: [I] = [], beams: [I] = [], rings: [I] = [], cores: [I] = [], sparks: [I] = [], marks: [I] = []
        skin.reserveCapacity(l.nodes.count * 2); sparks.reserveCapacity(l.nodes.count * 12)
        // 結合で、外の電子をいくつ出しているか
        var lent = [Int](repeating: 0, count: l.nodes.count), gained = lent, given = Set<Int>(), spots = l.nodes.map(\.p)
        for i in l.nodes.indices { if let f = l.nodes[i].fuse, f < 2 { let k = (2 - f) * 1.3; spots[i] += [sin(t * 61 + Double(i)) * k, cos(t * 53 + Double(i) * 2) * k] } }

        for b in l.bonds {
            guard let i = l.index(b.a), let j = l.index(b.b) else { continue }
            let flip = Chem.isMetal(l.nodes[j].z), (m, x) = flip ? (j, i) : (i, j), ion = Chem.ionic(l.nodes[i].z, l.nodes[j].z)
            let p = spots[m], q = spots[x], d = q - p, r = max(1, d.length), dir = d / r, side = Vec(-dir.y, dir.x)
            let ca = El(l.nodes[m].z).tint, cb = El(l.nodes[x].z).tint, ra = l.nodes[m].radius, rb = l.nodes[x].radius
            let mid = p + dir * (r * ra / (ra + rb))
            lent[m] += b.order
            if ion { gained[x] += b.order; given.insert(m) } else { lent[x] += b.order }
            let half = r / 2 - min(ra, rb) * 0.30, c = (p + q) / 2
            if cloud {
                skin.append(I(.orb, mid, half: [r * 0.55, min(ra, rb) * 0.95], turn: dir.angle, tint: (ca + cb) / 2, alpha: ion ? 0.12 : 0.26 + 0.10 * Double(b.order), a: (min(ra, rb) * 0.52, 1, 0, 0)))
            } else {
                beams.append(I(.beam, c, half: [half, 20], turn: dir.angle, tint: ion ? [1, 0.90, 0.62] : (ca + cb) * 0.35 + 0.30, alpha: 0.9, a: (Double(b.order), ion ? 1 : 0, half, 0), seed: seed(b.a)))
                if !ion {
                    // 二人で分けあう電子の組
                    for k in 0..<b.order { for s in 0..<2 {
                        let o = (Double(k) - Double(b.order - 1) / 2) * 9, w = t * 2.6 + Double(k) * 1.9 + Double(s) * .pi + seed(b.b) * 6
                        sparks.append(orb(mid + dir * (9 * cos(w)) + side * (o + 3.2 * sin(w)), 2.7, electron, 1))
                    } }
                }
            }
        }

        for (i, q) in l.nodes.enumerated() {
            let p = spots[i], s = seed(q.id), fresh = max(0, 1 - q.age / 0.6)
            switch q.kind {
            case .electron:
                sparks.append(orb(p, 5.2, electron, 1.1))
                sparks.append(I(.wave, p, half: [22, 22], tint: electron, alpha: 0.32, a: ((t * 0.7 + s).truncatingRemainder(dividingBy: 1), 16, 0, 0)))
                marks.append(glyph(118 + 9, p + [8, 8], 9, electron, 0.8))
            case .quark:
                let a = t * 1.6 + s * 6
                if q.up + q.down == 1 { quark(&sparks, &marks, p, q.up == 1, s, t) } else {
                    let o = Vec.polar(12 + 1.5 * sin(t * 7), a)
                    beams.append(I(.string, p, half: [14, 9], turn: a, tint: [1, 0.72, 0.86], alpha: 1, a: (13, 0, 0, 0), seed: s))
                    quark(&sparks, &marks, p + o, q.up > 0, s, t); quark(&sparks, &marks, p - o, q.up == 2, s + 0.4, t)
                }
            case .core:
                nucleus(&cores, q, p, t, px, s)
                if !q.bare {
                    let el = El(q.z), R = el.radius, shells = Chem.shells(q.z, q.e)
                    if cloud {
                        skin.append(I(.cloud, p, half: [R * 1.55, R * 1.55], tint: el.tint, alpha: 1, a: (R, Double(Chem.shape(q.e)), Double(shells.count), l.links.indices.contains(i) && !l.links[i].isEmpty ? 0.6 : 1), seed: s))
                    } else {
                        skin.append(I(.membrane, p, half: [R + 26, R + 26], tint: el.tint, alpha: 1, a: (R, 1 + 1.6 * fresh, 0, 0), seed: s))
                        var counts = gained[i] > 0 ? Chem.shells(q.z, q.e + gained[i]) : shells, left = lent[i], at = counts.count - 1
                        while left > 0, at >= 0 { let d = min(left, counts[at]); counts[at] -= d; left -= d; at -= 1 }
                        // イオンになった金属は、いちばん外の殻ごとなくなる
                        if given.contains(i) { while counts.count > 1, counts.last == 0 { counts.removeLast() } }
                        let inner = q.coreRadius + 5, n = Double(max(counts.count, 1)), bright = q.z > 40 ? 0.55 : 0.8
                        for (k, c) in counts.enumerated() {
                            let r = inner + (R * 0.92 - inner) * (counts.count == 1 ? 1 : Double(k + 1) / n), turn = s * 6.3 + Double(k) * 2.1 + t * (k % 2 == 0 ? 0.16 : -0.12)
                            let m = 0.38 + 0.52 * abs(sin(s * 9 + Double(k) * 1.7 + t * 0.09)), a = Vec.polar(r, turn), b = Vec.polar(r * m, turn + .pi / 2)
                            rings.append(I(.ellipse, p, half: [r + 3, r + 3], tint: el.tint, alpha: 0.42 * bright, a: (a.x, a.y, b.x, b.y)))
                            let speed = 1.5 / sqrt(Double(k) + 1), depth = sqrt(1 - m * m)
                            guard c > 0 else { continue }
                            for j in 0..<c {
                                let w = 2 * .pi * Double(j) / Double(c) + t * speed + s * 5, z = sin(w) * depth
                                sparks.append(orb(p + a * cos(w) + b * sin(w), (q.z > 40 ? 1.7 : 2.4) * (1 + 0.25 * z), electron, 0.72 + 0.30 * z))
                            }
                        }
                    }
                    // 記号と、電気の数
                    let tuck = min(1, max(0.25, 1.4 - px * R / 420))
                    marks.append(glyph(q.z - 1, p + [0, -R * 0.62], min(17, R * 0.34), [0.94, 0.97, 1], 0.95 * tuck))
                    let c = lent[i] + gained[i] > 0 ? 0 : q.charge
                    if c != 0 { marks.append(glyph(118 + (c > 0 ? 4 + min(4, c) : 8 + min(3, -c)), p + .polar(R + 7, 0.8), 12, c > 0 ? [1, 0.72, 0.55] : [0.6, 0.85, 1], 1)) }
                    if hands { for a in openings(l, i, spots, t, s) { sparks.append(I(.hand, p + .polar(R + 4, a), half: [13, 13], turn: a, tint: el.tint, alpha: 1, a: (4, 0, 0, 0), seed: s)) } }
                } else if q.z > 1 {
                    marks.append(glyph(q.z - 1, p + [0, -q.radius - 13], 11, [1, 0.85, 0.75], 0.85))
                }
                if q.fuse != nil, hands { rings.append(I(.arc, p, half: [q.radius + 18, q.radius + 18], tint: [1, 0.58, 0.32], alpha: 1, a: (q.radius + 11, max(0, (q.fuse ?? 0) / q.span), 0, 0))) }
            }
            if selected.contains(q.id) { marks.append(I(.dash, p, half: [q.radius + 22, q.radius + 22], tint: [1, 1, 1], alpha: 0.9, a: (q.radius + 15, 0, 0, 0))) }
        }

        if let m = match, let i = l.index(m.a), let j = l.index(m.b) {
            var no = false; if case .no = m.plan { no = true }
            let a = spots[i], b = spots[j], d = b - a, c: SIMD3<Float> = no ? [0.6, 0.6, 0.66] : [1, 0.92, 0.70]
            sparks.append(I(.tether, (a + b) / 2, half: [d.length / 2 + 6, 9], turn: d.angle, tint: c, alpha: no ? 0.6 : 1.3, a: (d.length / 2, no ? 1 : 0, 0, 0)))
            for (p, r) in [(a, l.nodes[i].radius), (b, l.nodes[j].radius)] { sparks.append(I(.wave, p, half: [r + 30, r + 30], tint: c, alpha: no ? 0.25 : 0.7, a: ((t * 1.3).truncatingRemainder(dividingBy: 1) * 0.35 + 0.62, r + 16, 0, 0))) }
        }
        for f in l.flashes {
            let k = f.age / f.life
            switch f.kind {
            case .ring: sparks.append(I(.wave, f.p, half: [f.size * 1.6, f.size * 1.6], tint: f.tint, alpha: 1.5 * (1 - k), a: (1 - pow(1 - k, 3), f.size * 1.4, 0, 0)))
            case .burst: sparks.append(I(.burst, f.p, half: [f.size * 3, f.size * 3], tint: f.tint, alpha: 1.6 * (1 - k), a: (1 - pow(1 - k, 2.4), f.size * 2.8, 0, 0), seed: f.p.x * 0.013 + f.p.y * 0.007))
            case .spark: sparks.append(orb(f.p, f.size * (0.35 + 0.3 * k), f.tint, 1.6 * (1 - k)))
            }
        }
        for r in l.rays {
            let k = max(0, 1 - r.age / 6)
            switch r.kind {
            case .gamma: sparks.append(I(.photon, r.p, half: [44, 12], turn: r.v.angle, tint: [1, 0.92, 0.55], alpha: 1.3 * k))
            case .positron, .pion: sparks.append(orb(r.p, 4.6, r.kind == .pion ? [1, 0.6, 0.9] : [1, 0.72, 0.5], 1.2 * k))
            case .neutrino: sparks.append(orb(r.p, 2.4, [0.8, 0.86, 1], 0.6 * k))
            }
        }
        return skin + beams + rings + cores + sparks + marks
    }

    private static func orb(_ p: Vec, _ r: Double, _ c: SIMD3<Float>, _ a: Double) -> I { I(.orb, p, half: [r * 4, r * 4], tint: c, alpha: a, a: (r, 0, 0, 0)) }
    private static func glyph(_ k: Int, _ p: Vec, _ s: Double, _ c: SIMD3<Float>, _ a: Double) -> I { I(.glyph, p, half: [s, s], tint: c, alpha: a, a: (Double(k), 0, 0, 0)) }
    private static func quark(_ out: inout [I], _ marks: inout [I], _ p: Vec, _ u: Bool, _ s: Double, _ t: Double) {
        out.append(I(.quark, p, half: [30, 30], tint: u ? up : down, alpha: 1, a: (9.5, 0, 0, 0), seed: s))
        marks.append(glyph(u ? 118 : 119, p + [0, 0.5], 8, [1, 1, 1], 0.95))
    }

    /// 陽子と中性子のかたまり。ゆっくり回る球に、つめて並べる
    private static func nucleus(_ out: inout [I], _ q: Node, _ p: Vec, _ t: Double, _ px: Double, _ s: Double) {
        let a = q.z + q.n, R = q.coreRadius, r = a == 1 ? R : R / pow(Double(a), 1.0 / 3) * 1.02, warm: SIMD3<Float> = q.z == 0 ? [0.4, 0.55, 1] : [1, 0.50, 0.34]
        out.append(I(.orb, p, half: [R * 3.4, R * 3.4], tint: warm, alpha: q.bare ? 0.42 : 0.50, a: (R * 1.15, 1, 0, 0)))
        if a == 1 { out.append(I(.nucleon, p, half: [r * 1.12, r * 1.12], tint: warm, a: (r, q.z == 1 ? 1 : 0, 1, 0), seed: s)); return }
        if r * px < 1.1 { out.append(orb(p, R * 0.6, warm, 1.2)); return }
        let c = cos(t * 0.35 + s * 6), n = sin(t * 0.35 + s * 6), rise = 0.5
        var balls: [(z: Double, p: Vec, proton: Bool, i: Int)] = []
        balls.reserveCapacity(a)
        for i in 0..<a {
            let k = Double(i), d = a == 2 ? 0.62 : a < 5 ? 0.66 : pow((k + 0.5) / Double(a), 1.0 / 3) * 0.92
            var v: (Double, Double, Double)
            if a == 2 { v = (i == 0 ? d : -d, 0, 0) }
            else if a == 3 { v = (d * cos(k * 2.094), d * sin(k * 2.094), 0) }
            else if a == 4 { let b = [(1.0, 1.0, 1.0), (-1, -1, 1), (-1, 1, -1), (1, -1, -1)][i]; v = (b.0 * d * 0.577, b.1 * d * 0.577, b.2 * d * 0.577) }
            else { let y = 1 - 2 * (k * 0.618034 + 0.31).truncatingRemainder(dividingBy: 1), w = sqrt(1 - y * y), g = k * 2.39996 * 1.9; v = (d * w * cos(g), d * y, d * w * sin(g)) }
            v = (v.0 * c + v.2 * n, v.1, -v.0 * n + v.2 * c)
            v = (v.0, v.1 * cos(rise) - v.2 * sin(rise), v.1 * sin(rise) + v.2 * cos(rise))
            if a > 20, v.2 < -0.12 { continue }
            let hum = 0.03 * sin(t * 9 + k * 1.7)
            balls.append((v.2, p + Vec(v.0 + hum, v.1 - hum) * R, (i + 1) * q.z / a > i * q.z / a, i))
        }
        balls.sort { $0.z < $1.z }
        for b in balls { out.append(I(.nucleon, b.p, half: [r * 1.12, r * 1.12], tint: warm, a: (r, b.proton ? 1 : 0, 0.70 + 0.30 * b.z, 0), seed: Double(b.i) * 0.37 + s)) }
    }

    /// あいている手の向き。いちばん広いすきまから順に
    static func openings(_ l: Lab, _ i: Int, _ spots: [Vec], _ t: Double, _ s: Double) -> [Double] {
        guard i < l.links.count else { return [] }
        let k = l.nodes[i].charge == 0 ? l.free(i) : 0
        guard k > 0 else { return [] }
        var used = l.links[i].compactMap { b -> Double? in let id = l.bonds[b].a == l.nodes[i].id ? l.bonds[b].b : l.bonds[b].a; return l.index(id).map { (spots[$0] - spots[i]).angle } }
        if used.isEmpty { let a = s * 6.3 + t * 0.12; return (0..<k).map { a + 2 * .pi * Double($0) / Double(k) } }
        var out: [Double] = []
        for _ in 0..<k {
            let o = used.sorted(); var best = (0.0, 0.0)
            for (j, a) in o.enumerated() { let g = (j + 1 < o.count ? o[j + 1] : o[0] + 2 * .pi) - a; if g > best.0 + 1e-6 { best = (g, a + g / 2) } }
            out.append(best.1); used.append(atan2(sin(best.1), cos(best.1)))
        }
        return out
    }
}

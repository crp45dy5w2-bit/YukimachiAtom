import SwiftUI

/// 計器の列。動くところだけが、それぞれ描きなおされる
struct Gauges: View {
    @Environment(\.frost) private var frost
    let store: LabStore
    let open: (String) -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            Census(store: store)
            NuclideChart(store: store, pulse: store.pulse)
            thaw
            Subject(store: store, pulse: store.pulse, open: open).frame(minHeight: 196, alignment: .top)
            thaw
            Experiment(store: store, dial: store.dial)
            Spacer(minLength: 0)
        }
        .foregroundStyle(frost.main)
        .padding(.horizontal, 20).padding(.top, 20).padding(.bottom, 14)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(TownSky(store: store, dial: store.dial))
        .overlay(alignment: .leading) { Rectangle().fill(frost.snow.opacity(0.16)).frame(width: 1) }
    }
    /// 両はしが消える、うすい線
    private var thaw: some View { LinearGradient(colors: [.clear, frost.snow.opacity(0.22), .clear], startPoint: .leading, endPoint: .trailing).frame(height: 1) }
}
struct Title: View {
    let text: String
    @Environment(\.frost) private var frost
    var body: some View { Text(text).font(.mincho(12)).foregroundStyle(frost.sub) }
}

struct Census: View {
    @Environment(\.frost) private var frost
    @ObservedObject var store: LabStore
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text("元素").font(.mincho(12)).foregroundStyle(frost.sub)
                Text("\(store.elements)").font(.mincho(30))
                Text("/ \(El.count)").font(.mincho(12)).foregroundStyle(frost.sub)
                Spacer()
                Text("分子").font(.mincho(12)).foregroundStyle(frost.sub)
                Text("\(store.molecules)").font(.mincho(20))
                Text("/ \(Molecule.all.count)").font(.mincho(12)).foregroundStyle(frost.sub)
            }
            HStack {
                Title(text: "核図表（よこが中性子、たてが陽子）")
                Spacer()
                Button { store.day.toggle() } label: { Image(systemName: store.day ? "sun.max" : "moon.stars").font(.system(size: 13)).foregroundStyle(frost.sub).frame(width: 26, height: 22).contentShape(Rectangle()) }
                    .buttonStyle(.plain).focusable(false).help(store.day ? "夜にする" : "昼にする").accessibilityLabel(store.day ? "夜にする" : "昼にする").padding(.trailing, -5).padding(.vertical, -4)
            }
        }
    }
}

/// 安定な原子核の谷と、いま部屋にある原子核
struct NuclideChart: View {
    @Environment(\.frost) private var frost
    let store: LabStore
    @ObservedObject var pulse: Signal
    var body: some View {
        let l = store.lab, sel = store.selectedID.flatMap(l.node)
        Canvas { c, s in
            let w = s.width / 180, h = s.height / 120
            func box(_ z: Int, _ n: Int, _ k: Double = 1) -> CGRect { CGRect(x: Double(n) * w - (k - 1) / 2, y: s.height - Double(z + 1) * h - (k - 1) / 2, width: w + k - 1, height: h + k - 1) }
            for k in [20, 40, 60, 80, 100] { c.fill(Path(CGRect(x: 0, y: s.height - Double(k) * h, width: s.width, height: 0.5)), with: .color(frost.rail)) }
            var valley = Path()
            for z in 1...Nuclide.stable.count { for a in Nuclide.stable[z - 1] { valley.addRect(box(z, a - z, 1.4)) } }
            c.fill(valley, with: .color(frost.snow.opacity(frost.day ? 0.45 : 0.34)))
            var made = Path()
            for k in l.found.keys where k.hasPrefix("i:") { let p = k.dropFirst(2).split(separator: "-").compactMap { Int($0) }; if p.count == 2 { made.addRect(box(p[0], p[1], 2.2)) } }
            c.fill(made, with: .color(frost.lamp))
            for q in l.nodes where q.kind == .core { c.fill(Path(ellipseIn: box(q.z, q.n, 2.6)), with: .color(q.fuse != nil ? Ink.alert : frost.main)) }
            if let q = sel, q.kind == .core {
                let b = box(q.z, q.n)
                c.stroke(Path { p in p.move(to: CGPoint(x: b.midX, y: 0)); p.addLine(to: CGPoint(x: b.midX, y: s.height)); p.move(to: CGPoint(x: 0, y: b.midY)); p.addLine(to: CGPoint(x: s.width, y: b.midY)) }, with: .color(frost.lamp.opacity(0.5)), lineWidth: 0.6)
                c.stroke(Path(ellipseIn: b.insetBy(dx: -4, dy: -4)), with: .color(frost.lamp), lineWidth: 1)
            }
        }
        .frame(height: 96)
        .overlay(alignment: .topLeading) { if let q = sel, q.kind == .core, q.z > 0 { Text(Lab.isotope(q.z, q.n)).font(.mincho(11)).foregroundStyle(frost.main).padding(.leading, 2) } }
        .accessibilityElement().accessibilityLabel("核図表").accessibilityValue(sel.map { "陽子 \($0.z)、中性子 \($0.n)" } ?? "")
    }
}

/// 選んだ粒か、つぎの目あて
struct Subject: View {
    @Environment(\.frost) private var frost
    @ObservedObject var store: LabStore
    @ObservedObject var pulse: Signal
    let open: (String) -> Void
    var body: some View {
        if let id = store.selectedID, let q = store.lab.node(id) {
            let m = store.lab.members(id)
            if m.count > 1 { molecule(id, m) } else if q.kind == .core, q.z > 0 { atom(q) } else { bit(q) }
        } else { guide }
    }

    private func close(_ t: String, _ sub: String, key: String?) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 7) {
            Text(t).font(.mincho(17)).lineLimit(1).minimumScaleFactor(0.6)
            Text(sub).font(.mincho(12)).foregroundStyle(frost.sub).lineLimit(1).minimumScaleFactor(0.7)
            Spacer(minLength: 0)
            if let key { Button { open(key) } label: { Image(systemName: "book").font(.system(size: 11)).frame(width: 20, height: 20).contentShape(Rectangle()) }.buttonStyle(.plain).focusable(false).help("図鑑で見る").accessibilityLabel("図鑑で見る") }
            Button { store.select(nil) } label: { Image(systemName: "xmark").font(.system(size: 10)).frame(width: 20, height: 20).contentShape(Rectangle()) }.buttonStyle(.plain).focusable(false).accessibilityLabel("えらぶのをやめる")
        }
    }

    private func atom(_ q: Node) -> some View {
        let el = El(q.z), shells = Chem.shells(q.z, q.e), c = Color(el.tint)
        return VStack(alignment: .leading, spacing: 6) {
            close(q.bare ? "\(el.name)の原子核" : el.name, q.bare ? "" : Chem.raised(q.z + q.n) + el.symbol + Chem.charge(q.charge), key: "e:\(q.z)")
            Text(life(q)).font(.mincho(11.5)).foregroundStyle(q.fuse != nil ? Ink.alert : frost.sub).lineLimit(2).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 6) {
                stepper("陽子", q.z, Color(Painter.up)) { d in store.act { $0.adjust(q.id, z: d) } }
                stepper("中性子", q.n, Color(Painter.down)) { d in store.act { $0.adjust(q.id, n: d) } }
                stepper("電子", q.e, Color(Painter.electron)) { d in store.act { $0.adjust(q.id, e: d) } }
            }.padding(.vertical, 2)
            if shells.isEmpty { Text("電子をまとうと、原子になる。").font(.mincho(11.5)).foregroundStyle(frost.sub) }
            VStack(spacing: 2) { ForEach(Array(shells.enumerated()), id: \.offset) { i, n in FrostBar(label: Chem.shellNames[i] + "殻", value: Double(n) / Double(min(32, 2 * (i + 1) * (i + 1))), text: "\(n)個", color: c) } }
            HStack(spacing: 6) {
                if q.charge != 0 { pill("電子をみたす") { store.act { $0.fill(q.id) } } }
                if q.n != Nuclide.best(q.z) { pill("中性子をととのえる") { store.act { $0.balance(q.id) } } }
                if q.fuse == nil, Nuclide.decay(q.z, q.n) != nil { pill("こわれるまで待つ") { store.act { $0.hurry(q.id) } } }
            }.padding(.top, 2)
        }
    }
    private func life(_ q: Node) -> String {
        guard let d = q.split ? .fission : Nuclide.decay(q.z, q.n) else { return "安定な原子核。ずっとこのまま。" }
        let h = Nuclide.halfLife(q.z, q.n).map { "半減期 \($0)。" } ?? "不安定な原子核。"
        return h + d.text
    }
    private func stepper(_ n: String, _ v: Int, _ c: Color, _ f: @escaping (Int) -> Void) -> some View {
        VStack(spacing: 1) {
            Text(n).font(.mincho(10.5)).foregroundStyle(frost.sub)
            HStack(spacing: 0) {
                Button { f(-1) } label: { Image(systemName: "minus").font(.system(size: 9, weight: .semibold)).frame(width: 22, height: 22).contentShape(Rectangle()) }.accessibilityLabel("\(n)をへらす")
                Text("\(v)").font(.mincho(15)).foregroundStyle(frost.ink(c)).frame(maxWidth: .infinity).lineLimit(1).minimumScaleFactor(0.7)
                Button { f(1) } label: { Image(systemName: "plus").font(.system(size: 9, weight: .semibold)).frame(width: 22, height: 22).contentShape(Rectangle()) }.accessibilityLabel("\(n)をふやす")
            }.buttonStyle(.plain).buttonRepeatBehavior(.enabled).focusable(false)
        }
        .padding(.vertical, 3).background(frost.snow.opacity(0.08), in: RoundedRectangle(cornerRadius: 7))
    }

    private func molecule(_ id: Int, _ m: [Int]) -> some View {
        let l = store.lab, r = l.molecule(m), zs = m.map { l.nodes[$0].z }, left = m.reduce(0) { $0 + l.free($1) }
        let mass = Dictionary(grouping: zs, by: { $0 }).mapValues { Double($0.count) }.map { ($0.key, $0.value * (Double(El($0.key).info.weight.trimmingCharacters(in: CharacterSet(charactersIn: "[]"))) ?? 0)) }.sorted { $0.1 > $1.1 }, total = mass.reduce(0) { $0 + $1.1 }
        return VStack(alignment: .leading, spacing: 6) {
            close(r.known?.name ?? "名のない分子", r.formula, key: r.known?.key)
            if let k = r.known { Text(k.about).font(.mincho(11.5)).foregroundStyle(frost.sub).lineSpacing(2).lineLimit(3).fixedSize(horizontal: false, vertical: true) }
            else { Text(left > 0 ? "手が \(left) 本あまっている。光る輪に、つなげられる。" : "手はぜんぶつながっている。図鑑にはない分子。").font(.mincho(11.5)).foregroundStyle(frost.sub).fixedSize(horizontal: false, vertical: true) }
            Text("原子 \(m.count)個　分子量 \(String(format: "%.1f", total))").font(.mincho(12)).padding(.top, 1)
            VStack(spacing: 2) { ForEach(mass.prefix(4), id: \.0) { z, w in FrostBar(label: El(z).name, value: w / total, text: "\(Int((w / total * 100).rounded()))%", color: Color(El(z).tint)) } }
            HStack(spacing: 6) {
                if l.ring(id) != nil { pill("輪にする") { store.act { $0.close(id) } } }
                if left > 0, r.known == nil { pill("水素でうめる") { store.act { $0.hydrogenate(id) } }.disabled(l.found["e:1"] == nil) }
                pill("ばらす") { store.act { $0.scatter(id) } }
                pill("ととのえる") { store.act { $0.tidy(id) } }
            }.padding(.top, 2)
        }
    }
    private func bit(_ q: Node) -> some View {
        let (n, s, a): (String, String, String) = switch q.kind {
        case .electron: ("電子", "電気 −1", "原子のまわりにいて、原子どうしを結びつける。これ以上わけられない素粒子。")
        case .quark: q.up + q.down == 2 ? ("クォークふたつ", "", "あとひとつで三つ組になる。クォークは、ひとりではいられない。") : q.up > 0 ? ("アップクォーク", "電気 +2/3", "陽子の中に二つ、中性子の中に一つある。") : ("ダウンクォーク", "電気 −1/3", "陽子の中に一つ、中性子の中に二つある。")
        case .core: ("中性子", "電気 0", "陽子どうしをつなぎとめる、のりのような役目もする。ひとりだと、10分ほどで陽子に変わる。")
        }
        return VStack(alignment: .leading, spacing: 6) { close(n, s, key: nil); Text(a).font(.mincho(12)).foregroundStyle(frost.sub).lineSpacing(3).fixedSize(horizontal: false, vertical: true) }
    }
    private func pill(_ s: String, _ f: @escaping () -> Void) -> some View { Button(action: f) { Pill(text: s) }.buttonStyle(.plain).focusable(false) }

    // MARK: 案内

    private var guide: some View {
        let f = store.lab.found, now = Goal.all.firstIndex { f[$0.key] == nil }
        return VStack(alignment: .leading, spacing: 8) {
            Title(text: "つぎの目あて")
            if let now {
                let g = Goal.all[now]
                Text(g.name).font(.mincho(19))
                Text(g.how).font(.mincho(12)).foregroundStyle(frost.sub).lineSpacing(3.5).fixedSize(horizontal: false, vertical: true)
            } else { Text("すきなものを、すきなだけ").font(.mincho(17)); Text("図鑑には、まだ見ぬ元素と分子がのこっているかも。").font(.mincho(12)).foregroundStyle(frost.sub) }
            // できたぶんだけ、窓に灯りがともる
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(12), spacing: 9), count: 12), alignment: .leading, spacing: 8) {
                ForEach(Array(Goal.all.enumerated()), id: \.offset) { i, g in
                    let on = f[g.key] != nil
                    RoundedRectangle(cornerRadius: 1.5).fill(on ? frost.lamp : frost.darkPane).frame(width: 10, height: 12)
                        .overlay { Path { p in p.move(to: CGPoint(x: 5, y: 0)); p.addLine(to: CGPoint(x: 5, y: 12)); p.move(to: CGPoint(x: 0, y: 6)); p.addLine(to: CGPoint(x: 10, y: 6)) }.stroke((frost.day ? frost.sub : frost.skyTop).opacity(0.7), lineWidth: 1) }
                        .overlay(RoundedRectangle(cornerRadius: 1.5).stroke(i == now ? frost.lamp : frost.sub.opacity(0.7), lineWidth: 1)).shadow(color: on ? frost.lamp.opacity(0.7) : .clear, radius: 4)
                        .help(g.name).accessibilityLabel(g.name + (on ? "、できた" : ""))
                }
            }.padding(.top, 4)
        }
    }
}
struct Pill: View {
    @Environment(\.frost) private var frost
    @Environment(\.isEnabled) private var on
    let text: String
    var body: some View {
        Text(text).font(.mincho(11.5)).foregroundStyle(frost.main).lineLimit(1).fixedSize().padding(.horizontal, 9).padding(.vertical, 5)
            .background(frost.snow.opacity(0.09), in: RoundedRectangle(cornerRadius: 9)).overlay(RoundedRectangle(cornerRadius: 9).stroke(frost.snow.opacity(0.18))).contentShape(Rectangle()).opacity(on ? 1 : 0.45)
    }
}

/// 案内の道すじ
struct Goal {
    let key: String, name: String, how: String
    private static func mol(_ n: String, _ how: String) -> Goal { Goal(key: Molecule.byName[n]!.key, name: n, how: how) }
    static let all: [Goal] = [
        Goal(key: "p", name: "陽子", how: "アップクォーク 2 つと、ダウンクォーク 1 つ。つかんで、近づけて、はなすとくっつく。"),
        Goal(key: "e:1", name: "水素", how: "陽子に、電子をひとつ近づける。これで、いちばん軽い原子になる。"),
        Goal(key: "n", name: "中性子", how: "こんどは、アップ 1 つにダウン 2 つ。左の棚から、つまんで出せる。"),
        mol("水素分子", "水素の原子を、もうひとつの水素にくっつける。光る輪が、あいている手。"),
        Goal(key: "e:2", name: "ヘリウム", how: "陽子 2 つと中性子 2 つを、ひとつの芯にあつめて、電子を 2 つ。陽子と中性子を先につけると、うまくいく。"),
        Goal(key: "e:6", name: "炭素", how: "電子のないヘリウムの芯を 3 つ用意する。2 つつけたベリリウム8は、すぐこわれるので、いそいで 3 つめを。"),
        Goal(key: "e:8", name: "酸素", how: "炭素の芯に、ヘリウムの芯をもうひとつ。原子どうしの芯をくっつけたいときは、⌥ をおしながら。"),
        mol("水", "酸素の手は 2 本。水素を、ひとつずつ。"),
        mol("二酸化炭素", "炭素の両がわに、酸素をひとつずつ。"),
        mol("メタン", "炭素の手は 4 本。ぜんぶに水素を。"),
        Goal(key: "e:7", name: "窒素", how: "炭素か酸素の原子をえらんで、右の計器で陽子の数を変えてみる。7 つなら窒素。"),
        mol("アンモニア", "窒素の手は 3 本。"),
        mol("塩化ナトリウム", "ナトリウムは 11 番、塩素は 17 番。くっつけると、電子がひとつ、うつる。"),
        mol("エタノール", "炭素 2 つと酸素 1 つをつないで、あまった手を水素でうめる。足りなければ、もっと水素を。"),
        mol("ベンゼン", "炭素を 6 つつないで「輪にする」。それから、水素を 6 つ。"),
        Goal(key: "e:26", name: "鉄", how: "26 番。重い星の中で、さいごにできる元素。"),
        mol("ブドウ糖", "図鑑の絵を見ながら。炭素 6、水素 12、酸素 6。"),
        Goal(key: "e:79", name: "金", how: "79 番。むかしの錬金術師が、つくりたかったもの。"),
        Goal(key: "fission", name: "核分裂", how: "ウラン235（陽子 92、中性子 143）に、中性子をひとつ。"),
        Goal(key: "soup", name: "クォークのスープ", how: "陽子か中性子を置いて、部屋の温度を、いちばん上まで。"),
        mol("カフェイン", "炭素 8、水素 10、窒素 4、酸素 2。ここまで来たら、ひと休み。"),
        Goal(key: "e:113", name: "ニホニウム", how: "113 番。日本でつくられた元素。すぐにこわれる。"),
        Goal(key: "e:118", name: "オガネソン", how: "118 番。いまの周期表の、いちばん最後。"),
    ]
}

struct Experiment: View {
    @Environment(\.frost) private var frost
    let store: LabStore
    @ObservedObject var dial: Signal
    var body: some View {
        let l = store.lab
        VStack(alignment: .leading, spacing: 5) {
            HStack { Title(text: "実験"); Spacer(); Text(LabStore.world(l.heat)).font(.mincho(11.5)).foregroundStyle(l.heat > 3.58 ? frost.ink(Ink.alert) : frost.sub) }
            HStack(spacing: 8) {
                Text("温度").font(.mincho(12)).foregroundStyle(frost.sub).frame(width: 28, alignment: .leading)
                SnowSlider(label: "温度", value: Binding(get: { l.heat }, set: { store.setHeat(abs($0 - Lab.room) < 0.12 ? Lab.room : $0) }), range: 0.5...13)
                Text(LabStore.degrees(l.heat)).font(.mincho(12)).lineLimit(1).minimumScaleFactor(0.7).frame(width: 62, alignment: .trailing)
            }
            HStack(spacing: 14) {
                Toggle("自然にくっつく", isOn: Binding(get: { l.natural }, set: { store.setNatural($0) }))
                Toggle("ゆっくり冷ます", isOn: Binding(get: { l.cooling }, set: { store.setCooling($0) })).disabled(l.heat <= Lab.room).opacity(l.heat <= Lab.room ? 0.5 : 1)
            }.toggleStyle(WindowToggle()).font(.mincho(12)).foregroundStyle(frost.sub).padding(.vertical, 3)
            HStack(spacing: 8) {
                Menu { ForEach(Scene.allCases, id: \.self) { s in Button { store.sow(s) } label: { Label(s.name, systemImage: s.icon) } } } label: { Pill(text: "粒をまく") }
                    .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize().focusable(false)
                Button { store.tidy() } label: { Pill(text: "部屋をかたづける") }.buttonStyle(.plain).focusable(false)
            }.padding(.top, 2)
        }
    }
}
extension Color { init(_ c: SIMD3<Float>) { self.init(red: Double(c.x), green: Double(c.y), blue: Double(c.z)) } }

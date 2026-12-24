import SwiftUI

/// 図鑑。周期表と、分子の標本
struct BookView: View {
    @ObservedObject var store: LabStore
    @Binding var picked: String?
    @Binding var tab: Int
    let back: () -> Void
    @State private var word = ""

    var body: some View {
        if let p = picked { detail(p) } else {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 16) {
                    Text("図鑑").font(.ink(20, .medium)).foregroundStyle(Ink.main)
                    ForEach(Array(["元素 \(store.elements) / \(El.count)", "分子 \(store.molecules) / \(Molecule.all.count)"].enumerated()), id: \.offset) { i, t in
                        Button { tab = i } label: { Text(t).font(.ink(13, tab == i ? .medium : .regular)).foregroundStyle(tab == i ? Ink.main : Ink.sub).padding(.vertical, 5).overlay(alignment: .bottom) { Rectangle().fill(tab == i ? Ink.glow : .clear).frame(height: 1.5) }.contentShape(Rectangle()) }.buttonStyle(.plain).focusable(false).accessibilityAddTraits(tab == i ? .isSelected : [])
                    }
                    if tab == 1 { TextField("名前か式でさがす", text: $word).textFieldStyle(.plain).font(.ink(12)).padding(.horizontal, 9).padding(.vertical, 5).frame(width: 170).background(Ink.line.opacity(0.5), in: RoundedRectangle(cornerRadius: 6)) }
                    Spacer()
                    Button(action: back) { Label("実験室にもどる", systemImage: "xmark").font(.ink(12)).contentShape(Rectangle()) }.buttonStyle(.plain).focusable(false).foregroundStyle(Ink.main).help("esc")
                }
                if tab == 0 { ScrollView { PeriodicTable(found: store.lab.found) { picked = "e:\($0)" }.padding(1) } } else { molecules }
            }
        }
    }

    private var molecules: some View {
        let f = store.lab.found, w = word.trimmingCharacters(in: .whitespaces).lowercased()
        func flat(_ s: String) -> String { String(s.map { c in c.unicodeScalars.first.map { (0x2080...0x2089).contains($0.value) ? Character("\($0.value - 0x2080)") : c } ?? c }).lowercased() }
        let list = Molecule.all.filter { w.isEmpty || $0.name.lowercased().contains(w) || flat($0.formula).contains(w) }, groups = list.reduce(into: [String]()) { if $0.last != $1.group { $0.append($1.group) } }
        return ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                if list.isEmpty { Text("見つからなかった").font(.ink(13)).foregroundStyle(Ink.sub) }
                ForEach(groups, id: \.self) { g in
                    Text(g).font(.ink(13)).foregroundStyle(Ink.sub).padding(.top, 4)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 136), spacing: 10)], spacing: 10) {
                        ForEach(list.filter { $0.group == g }) { m in
                            let on = f[m.key] != nil
                            Button { picked = m.key } label: {
                                VStack(spacing: 3) {
                                    Group { if on, let i = Piece.molecule(m.id).picture(width: 260, height: 170) { Image(decorative: i, scale: 2).resizable().scaledToFit().blendMode(.screen) } else { Text("？").font(.mincho(26)).foregroundStyle(Ink.sub.opacity(0.5)) } }.frame(height: 84)
                                    Text(m.name).font(.ink(12)).lineLimit(1).minimumScaleFactor(0.65)
                                    Text(m.formula).font(.ink(10.5)).foregroundStyle(Ink.sub)
                                }
                                .foregroundStyle(on ? Ink.main : Ink.sub).padding(8).frame(maxWidth: .infinity).contentShape(Rectangle()).overlay(RoundedRectangle(cornerRadius: 6).stroke(on ? Ink.glow.opacity(0.35) : Ink.line))
                            }.buttonStyle(.plain).focusable(false).accessibilityLabel(m.name + (on ? "" : "、まだつくっていない"))
                        }
                    }
                }
            }.padding(1)
        }
    }

    @ViewBuilder private func detail(_ key: String) -> some View {
        let on = store.lab.found[key] != nil
        VStack(alignment: .leading, spacing: 16) {
            Button { picked = nil } label: { Label("図鑑にもどる", systemImage: "chevron.left").font(.ink(12)).contentShape(Rectangle()) }.buttonStyle(.plain).focusable(false).foregroundStyle(Ink.sub)
            if key.hasPrefix("e:"), let z = Int(key.dropFirst(2)) { element(El(z), on) }
            else if let m = Molecule.bySignature[String(key.dropFirst(2))] { molecule(m, on) }
            Spacer(minLength: 0)
        }.foregroundStyle(Ink.main).frame(maxWidth: .infinity, alignment: .leading)
    }
    private func plate(_ p: Piece, _ on: Bool, _ w: CGFloat, _ h: CGFloat) -> some View {
        Group { if let i = p.picture(width: Int(w * 2), height: Int(h * 2), cloud: store.cloud) { Image(decorative: i, scale: 2).resizable().scaledToFit().blendMode(.screen).saturation(on ? 1 : 0).opacity(on ? 1 : 0.4) } }
            .frame(width: w, height: h).overlay(RoundedRectangle(cornerRadius: 6).stroke(Ink.line))
    }
    private func element(_ e: El, _ on: Bool) -> some View {
        let n = Nuclide.best(e.z), s = Chem.shells(e.z, e.z), hands = Chem.hands(e.z)
        return HStack(alignment: .top, spacing: 26) {
            plate(.atom(e.z), on, 280, 280)
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline, spacing: 12) { Text(e.name).font(.mincho(27)); Text(e.symbol).font(.ink(20, .medium)).foregroundStyle(Color(e.tint)) }
                Text("\(e.z)番　\(e.family.rawValue)　原子量 \(e.info.weight)").font(.ink(12.5)).foregroundStyle(Ink.sub)
                Text(e.info.about).font(.ink(13.5)).lineSpacing(5).fixedSize(horizontal: false, vertical: true)
                row("つくりかた", "陽子 \(e.z)、中性子 \(n)、電子 \(e.z)")
                row("電子のならび", s.enumerated().map { "\(Chem.shellNames[$0])\($1)" }.joined(separator: "　"))
                row("手の数", hands.isEmpty ? "まだわからない" : hands == [0] ? "だれとも手をつながない" : hands.map(String.init).joined(separator: "・") + "本")
                row("安定なもの", e.z <= Nuclide.stable.count && !Nuclide.stable[e.z - 1].isEmpty ? Nuclide.stable[e.z - 1].sorted().map { "\(e.symbol)-\($0)" }.joined(separator: "　") : "ない。いつかはこわれる" + (Nuclide.halfLife(e.z, n).map { "（\(e.symbol)-\(e.z + n) の半減期 \($0)）" } ?? ""))
                if on { Button("部屋に出す") { store.drop(.atom(e.z)); back() }.focusable(false).padding(.top, 6) } else { Text("まだつくっていない").font(.ink(12)).foregroundStyle(Ink.sub).padding(.top, 6) }
            }.frame(maxWidth: 420, alignment: .leading)
        }
    }
    private func molecule(_ m: Molecule, _ on: Bool) -> some View {
        let n = Dictionary(grouping: m.zs, by: { $0 }).mapValues(\.count).sorted { $0.key < $1.key }
        return VStack(alignment: .leading, spacing: 18) {
            plate(.molecule(m.id), on, 520, 330)
            HStack(alignment: .firstTextBaseline, spacing: 12) { Text(m.name).font(.mincho(27)); Text(m.formula).font(.ink(18, .medium)).foregroundStyle(Ink.glow); Text("分子量 \(String(format: "%.1f", m.weight))").font(.ink(12.5)).foregroundStyle(Ink.sub) }
            Text(m.about).font(.ink(13.5)).lineSpacing(5).fixedSize(horizontal: false, vertical: true)
            row("つくりかた", n.map { "\(El($0.key).name) \($0.value)" }.joined(separator: "、"))
            if on { Button("部屋に出す") { store.drop(.molecule(m.id)); back() }.focusable(false) } else { Text("まだつくっていない。上の絵が設計図になる").font(.ink(12)).foregroundStyle(Ink.sub) }
        }.frame(maxWidth: 640, alignment: .leading)
    }
    private func row(_ a: String, _ b: String) -> some View { HStack(alignment: .firstTextBaseline, spacing: 10) { Text(a).font(.ink(12)).foregroundStyle(Ink.sub).frame(width: 78, alignment: .leading); Text(b).font(.ink(12.5)).fixedSize(horizontal: false, vertical: true) } }
}

/// 周期表。つくった元素に色がつく
struct PeriodicTable: View {
    let found: [String: Double]
    let pick: (Int) -> Void
    var body: some View {
        let grid = Dictionary(uniqueKeysWithValues: El.all.map { ($0.place.row * 18 + $0.place.column, $0) })
        VStack(spacing: 3) {
            ForEach(0..<9, id: \.self) { r in
                HStack(spacing: 3) {
                    ForEach(0..<18, id: \.self) { c in
                        if let e = grid[r * 18 + c] { cell(e) }
                        else if c == 2, r == 5 || r == 6 { Text(r == 5 ? "57–71" : "89–103").font(.ink(9)).foregroundStyle(Ink.sub).frame(maxWidth: .infinity).frame(height: 54) }
                        else { Color.clear.frame(maxWidth: .infinity).frame(height: 54) }
                    }
                }.padding(.top, r == 7 ? 8 : 0)
            }
        }
    }
    private func cell(_ e: El) -> some View {
        let on = found["e:\(e.z)"] != nil, tint = Color(e.tint)
        return Button { pick(e.z) } label: {
            VStack(spacing: 0) {
                Text("\(e.z)").font(.ink(8.5)).foregroundStyle(on ? Ink.sub : Ink.sub.opacity(0.6))
                Text(e.symbol).font(.system(size: 16, weight: .semibold)).foregroundStyle(on ? tint : Ink.sub.opacity(0.45))
                Text(e.name).font(.system(size: 8)).foregroundStyle(Ink.main.opacity(on ? 0.85 : 0.35)).lineLimit(1).minimumScaleFactor(0.5)
            }
            .padding(.horizontal, 1).frame(maxWidth: .infinity).frame(height: 54)
            .background(on ? tint.opacity(0.13) : .clear, in: RoundedRectangle(cornerRadius: 4))
            .overlay(RoundedRectangle(cornerRadius: 4).stroke(on ? tint.opacity(0.45) : Ink.line.opacity(0.6))).contentShape(Rectangle())
        }.buttonStyle(.plain).focusable(false).help(e.name).accessibilityLabel(e.name + (on ? "" : "、まだつくっていない"))
    }
}

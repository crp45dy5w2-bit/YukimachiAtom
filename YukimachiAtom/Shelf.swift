import SwiftUI

extension Piece {
    var name: String {
        switch self {
        case .up: "アップ"; case .down: "ダウン"; case .electron: "電子"; case .proton: "陽子"; case .neutron: "中性子"
        case .atom(let z): El(z).name
        case .molecule(let i): Molecule.all[i].name
        }
    }
    /// 棚や図鑑に出す写真
    @MainActor func picture(width: Int = 96, height: Int = 96, cloud: Bool = false) -> CGImage? {
        let c = Vec(1000, 450), key = "\(self)"
        return Lens.shared.portrait(key, width: width, height: height, cloud: cloud, margin: { switch self { case .atom: 4; case .molecule: 22; case .electron: 12; default: 8 } }()) { l in
            switch self {
            case .up: l.add(.quark, at: c, up: 1)
            case .down: l.add(.quark, at: c, down: 1)
            case .electron: l.add(.electron, at: c)
            case .proton: l.add(.core, at: c, z: 1)
            case .neutron: l.add(.core, at: c, n: 1)
            case .atom(let z): _ = l.addAtom(z, at: c)
            case .molecule(let i): l.addMolecule(Molecule.all[i], at: c)
            }
        }
    }
}

/// 左の棚。つまんで部屋へ出す。つくったものが、ふえていく
struct Shelf: View {
    @ObservedObject var store: LabStore
    var body: some View {
        let f = store.lab.found, atoms = El.all.filter { f["e:\($0.z)"] != nil }
        VStack(spacing: 2) {
            head("素粒子")
            ForEach([Piece.up, .down, .electron], id: \.self) { ShelfItem(store: store, piece: $0) }
            if f["p"] != nil || f["n"] != nil {
                head("芯のもと").padding(.top, 5)
                if f["p"] != nil { ShelfItem(store: store, piece: .proton) }
                if f["n"] != nil { ShelfItem(store: store, piece: .neutron) }
            }
            if !atoms.isEmpty {
                head("原子").padding(.top, 5)
                ScrollView(showsIndicators: false) { LazyVStack(spacing: 2) { ForEach(atoms, id: \.self) { ShelfItem(store: store, piece: .atom($0.z)) } } }
            }
            Spacer(minLength: 0)
        }
        .padding(.top, 44).padding(.bottom, 10).frame(width: ChamberView.shelf)
        .frame(maxHeight: .infinity).background(Color.black)
        .overlay(alignment: .trailing) { Rectangle().fill(Ink.line).frame(width: 1) }
        .animation(.easeOut(duration: 0.3), value: store.discoveries)
    }
    private func head(_ s: String) -> some View { Text(s).font(.ink(9.5)).foregroundStyle(Ink.sub) }
}
struct ShelfItem: View {
    let store: LabStore, piece: Piece
    @State private var out = false
    @State private var over = false
    var body: some View {
        VStack(spacing: 0) {
            if let i = piece.picture() { Image(decorative: i, scale: 2).resizable().frame(width: 46, height: 46).mask(RadialGradient(stops: [.init(color: .black, location: 0.9), .init(color: .clear, location: 1)], center: .center, startRadius: 0, endRadius: 24)).blendMode(.screen) }
            Text(piece.name).font(.ink(9.5)).foregroundStyle(Ink.main.opacity(0.9)).lineLimit(1).minimumScaleFactor(0.6).padding(.horizontal, 3).padding(.top, -2)
        }
        .frame(width: 66, height: 60).background(Ink.glow.opacity(over ? 0.10 : 0), in: RoundedRectangle(cornerRadius: 7)).contentShape(Rectangle())
        .onHover { over = $0 }
        .gesture(DragGesture(minimumDistance: 3, coordinateSpace: .global).onChanged { g in
            guard let v = store.view else { return }
            let p = v.place(g.location)
            if !out { out = true; store.grab(store.bring(piece, at: p), at: p) }
            store.drag(to: p, force: NSEvent.modifierFlags.contains(.option))
        }.onEnded { g in
            if out { store.letGo(away: g.location.x < ChamberView.shelf) }
            out = false
        })
        .onTapGesture { store.drop(piece) }
        .help("つまんで部屋へ。押すと、まん中に出る").accessibilityElement(children: .ignore).accessibilityLabel(piece.name + "を出す").accessibilityAddTraits(.isButton).accessibilityAction { store.drop(piece) }
    }
}

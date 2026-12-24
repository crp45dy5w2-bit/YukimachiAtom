import Foundation

/// 手の数、電子のならび、分子の見分けかた
enum Chem {
    /// 原子が使える手の数。二つめからは、酸素やハロゲンが相手のときだけ
    static func hands(_ z: Int) -> [Int] {
        switch z {
        case 7: return [3, 5]
        case 15, 33, 51: return [3, 5]
        case 16, 34, 52: return [2, 4, 6]
        case 17, 35, 53: return [1, 3, 5, 7]
        case 36, 54: return [0, 2, 4, 6]
        case 2, 10, 18, 86: return [0]
        case 23, 41, 73: return [5]
        case 24, 42, 74: return [6]
        case 25: return [2, 4, 7]
        case 26, 27: return [2, 3]
        case 28, 29, 30, 46, 48: return [2]
        case 47: return [1]
        case 50, 82, 78: return [2, 4]
        case 79, 81: return [1, 3]
        case 80: return [1, 2]
        case 90, 72, 40, 22: return [4]
        case 92, 94: return [4, 6]
        case 83: return [3]
        case 84: return [2, 4]
        case 76, 44: return [4, 8]
        case 75, 43: return [4, 7]
        case 77, 45: return [3]
        case 104...: return []
        default: break
        }
        let e = El(z)
        switch e.family {
        case .alkali: return [1]
        case .earth: return [2]
        case .lanthanide, .actinide: return [3]
        case .halogen: return [1]
        case .noble: return [0]
        default:
            let c = e.place.column
            return c == 2 ? [3] : c == 12 ? [3] : c == 13 ? [4] : c == 15 ? [2] : [1]
        }
    }
    /// 手をふやせる相手か
    static func grows(_ z: Int, with p: Int) -> Bool {
        switch z {
        case 7: p == 8
        case 17, 35, 53: p == 8 || p == 9
        case 36, 54: p == 8 || p == 9
        default: [8, 9, 17].contains(p) || (z == 80 && p == 80)
        }
    }
    static func isMetal(_ z: Int) -> Bool { switch El(z).family { case .nonmetal, .halogen, .noble, .metalloid: false; default: true } }
    /// 電気陰性度（電子を引きよせる強さ）
    static func pull(_ z: Int) -> Double {
        if let v = [1: 2.20, 3: 0.98, 4: 1.57, 5: 2.04, 6: 2.55, 7: 3.04, 8: 3.44, 9: 3.98, 11: 0.93, 12: 1.31, 13: 1.61, 14: 1.90, 15: 2.19, 16: 2.58, 17: 3.16, 19: 0.82, 20: 1.00, 22: 1.54, 26: 1.83, 29: 1.90, 30: 1.65, 34: 2.55, 35: 2.96, 47: 1.93, 50: 1.96, 53: 2.66, 79: 2.54, 80: 2.00, 82: 2.33, 92: 1.38][z] { return v }
        switch El(z).family { case .alkali: return 0.8; case .earth: return 1.0; case .lanthanide, .actinide: return 1.2; case .halogen: return 2.5; case .noble: return 2.8; case .metalloid: return 2.0; case .nonmetal: return 2.5; default: return 1.7 }
    }
    static func ionic(_ a: Int, _ b: Int) -> Bool { isMetal(a) != isMetal(b) && abs(pull(a) - pull(b)) >= 1.5 }

    // MARK: 電子のならび

    static let shellNames = ["K", "L", "M", "N", "O", "P", "Q"]
    private static let odd: [Int: [Int]] = [24: [2, 8, 13, 1], 29: [2, 8, 18, 1], 41: [2, 8, 18, 12, 1], 42: [2, 8, 18, 13, 1], 44: [2, 8, 18, 15, 1], 45: [2, 8, 18, 16, 1], 46: [2, 8, 18, 18], 47: [2, 8, 18, 18, 1], 57: [2, 8, 18, 18, 9, 2], 58: [2, 8, 18, 19, 9, 2], 64: [2, 8, 18, 25, 9, 2], 78: [2, 8, 18, 32, 17, 1], 79: [2, 8, 18, 32, 18, 1], 89: [2, 8, 18, 32, 18, 9, 2], 90: [2, 8, 18, 32, 18, 10, 2], 91: [2, 8, 18, 32, 20, 9, 2], 92: [2, 8, 18, 32, 21, 9, 2], 93: [2, 8, 18, 32, 22, 9, 2], 96: [2, 8, 18, 32, 25, 9, 2]]
    /// 電子が入っていく順番（主量子数と、軌道の形 s p d f）
    private static let order = [(1, 0), (2, 0), (2, 1), (3, 0), (3, 1), (4, 0), (3, 2), (4, 1), (5, 0), (4, 2), (5, 1), (6, 0), (4, 3), (5, 2), (6, 1), (7, 0), (5, 3), (6, 2), (7, 1)]
    private static let plain: [[Int]] = (0...El.count + 2).map { count in
        var s = [Int](repeating: 0, count: 7), left = count
        for (n, l) in order where left > 0 { let k = min(left, 4 * l + 2); s[n - 1] += k; left -= k }
        while s.last == 0, s.count > 1 { s.removeLast() }
        return s
    }
    /// 殻ごとの電子の数。足りないときは、外からぬける
    static func shells(_ z: Int, _ e: Int) -> [Int] {
        guard z > 0, e > 0 else { return [] }
        if e > z { return plain[min(e, El.count + 2)] }
        var s = odd[z] ?? plain[z], drop = z - e
        while drop > 0, let l = s.last { if l <= drop { drop -= l; s.removeLast() } else { s[s.count - 1] -= drop; drop = 0 } }
        return s
    }
    /// いちばん外の軌道の形。0 = s, 1 = p, 2 = d, 3 = f
    static func shape(_ e: Int) -> Int {
        var left = e
        for (_, l) in order { left -= 4 * l + 2; if left <= 0 { return l } }
        return 1
    }

    // MARK: 分子

    /// つながりだけで見分ける。結合の数え方がちがっても、同じ分子は同じ名札になる
    static func signature(_ zs: [Int], _ links: [(Int, Int)]) -> String {
        var next = [[Int]](repeating: [], count: zs.count)
        for (a, b) in links { next[a].append(b); next[b].append(a) }
        func mix(_ h: UInt64, _ v: UInt64) -> UInt64 { var z = (h ^ v) &* 0xBF58476D1CE4E5B9; z ^= z >> 29; z = z &* 0x94D049BB133111EB; return z ^ (z >> 32) }
        var c = zs.map { mix(0x9E3779B97F4A7C15, UInt64($0)) }
        for _ in 0..<min(zs.count, 24) { c = zs.indices.map { i in next[i].map { c[$0] }.sorted().reduce(mix(c[i], 77), mix) } }
        return String(c.sorted().reduce(mix(UInt64(zs.count), UInt64(links.count)), mix), radix: 36)
    }

    static func formula(_ zs: [Int]) -> String {
        var n: [Int: Int] = [:]
        for z in zs { n[z, default: 0] += 1 }
        let metals = n.keys.filter(isMetal).sorted { pull($0) < pull($1) }
        var rest = n.keys.filter { !isMetal($0) }.sorted { ($0 == 1 ? 2.1 : pull($0)) < ($1 == 1 ? 2.1 : pull($1)) }
        func part(_ z: Int, _ k: Int) -> String { El(z).symbol + (k > 1 ? digits(k) : "") }
        // 水酸化物は (OH) でまとめる
        if metals.count == 1, rest.sorted() == [1, 8], n[1] == n[8] { let k = n[8]!; return part(metals[0], n[metals[0]]!) + (k > 1 ? "(OH)" + digits(k) : "OH") }
        if metals.isEmpty, n[6] != nil, n[1] != nil {
            rest = [6, 1] + rest.filter { $0 != 6 && $0 != 1 }.sorted { El($0).symbol < El($1).symbol }
        } else if rest.count == 2, rest.contains(1), let o = rest.first(where: { $0 != 1 }), [5, 7, 14, 15, 33].contains(o) { rest = [o, 1] }
        return (metals + rest).map { part($0, n[$0]!) }.joined()
    }
    static func digits(_ n: Int) -> String { String(String(n).map { Character(UnicodeScalar(0x2080 + UInt32($0.wholeNumberValue!))!) }) }
    static func raised(_ n: Int) -> String { let d = Array("⁰¹²³⁴⁵⁶⁷⁸⁹"); return String(String(n).map { d[$0.wholeNumberValue!] }) }
    static func charge(_ q: Int) -> String { q == 0 ? "" : (abs(q) > 1 ? raised(abs(q)) : "") + (q > 0 ? "⁺" : "⁻") }
}

/// 図鑑の分子
struct Molecule: Identifiable {
    let id: Int, name: String, group: String, about: String, formula: String, zs: [Int], links: [(a: Int, b: Int, order: Int)], signature: String
    var weight: Double { zs.reduce(0) { $0 + (Double(El($1).info.weight.trimmingCharacters(in: CharacterSet(charactersIn: "[]"))) ?? 0) } }
    var key: String { "m:" + signature }
    static let bySignature = Dictionary(all.map { ($0.signature, $0) }, uniquingKeysWith: { a, _ in a })
    static let byName = Dictionary(uniqueKeysWithValues: all.map { ($0.name, $0) })

    /// SMILES という書き方を読む。角かっこの原子には、水素をおぎなわない
    static func read(_ s: String) -> (zs: [Int], links: [(a: Int, b: Int, order: Int)]) {
        var zs: [Int] = [], bare: [Bool] = [], links: [(a: Int, b: Int, order: Int)] = [], stack: [Int] = [], last: Int?, order = 1, rings: [Character: (Int, Int)] = [:]
        let c = Array(s); var i = 0
        func add(_ sym: String, _ b: Bool) {
            zs.append(El.bySymbol[sym]!.z); bare.append(b)
            if let l = last { links.append((l, zs.count - 1, order)) }
            last = zs.count - 1; order = 1
        }
        while i < c.count {
            switch c[i] {
            case "(": stack.append(last!)
            case ")": last = stack.removeLast()
            case "=": order = 2
            case "#": order = 3
            case ".": last = nil
            case "[": let e = c[i...].firstIndex(of: "]")!; add(String(c[(i + 1)..<e]), true); i = e
            case let d where d.isNumber:
                if let (a, o) = rings.removeValue(forKey: d) { links.append((a, last!, max(o, order))) } else { rings[d] = (last!, order) }
                order = 1
            default:
                if i + 1 < c.count, c[i + 1].isLowercase { add(String(c[i...(i + 1)]), false); i += 1 } else { add(String(c[i]), false) }
            }
            i += 1
        }
        for a in zs.indices where !bare[a] {
            let used = links.reduce(0) { $0 + ($1.a == a || $1.b == a ? $1.order : 0) }, room = (Chem.hands(zs[a]).first { $0 >= used } ?? used) - used
            for _ in 0..<room { zs.append(1); links.append((a, zs.count - 1, 1)) }
        }
        return (zs, links)
    }

    static let all: [Molecule] = {
        var out: [Molecule] = [], group = ""
        for l in table.split(separator: "\n") {
            if l.hasPrefix("#") { group = String(l.dropFirst(2)); continue }
            let f = l.split(separator: "|").map(String.init), m = read(f[1])
            out.append(Molecule(id: out.count, name: f[0], group: group, about: f[2], formula: f.count > 3 ? f[3] : Chem.formula(m.zs), zs: m.zs, links: m.links, signature: Chem.signature(m.zs, m.links.map { ($0.a, $0.b) })))
        }
        return out
    }()

    private static let table = """
# 空気と水
水素分子|[H][H]|宇宙でいちばん多い分子。燃えると水になる。
酸素分子|O=O|空気のおよそ 2 割。わたしたちの息と、火のもと。
窒素分子|N#N|空気のおよそ 8 割。三本の手でかたく結ばれていて、なかなか反応しない。
水|O|酸素の両どなりに水素がひとつずつ。折れ線の形が、水のふしぎな性質を生む。
オゾン|[O][O][O]|酸素が三つ。空の高いところで、太陽の紫外線をさえぎっている。
過酸化水素|OO|水より酸素がひとつ多い。消毒液のオキシドールは、これを水でうすめたもの。
二酸化炭素|O=C=O|息をはくと出る。植物はこれを吸って、体をつくる。
一酸化炭素|[C]=[O]|ものが不完全に燃えるとできる。においも色もない毒。
アンモニア|N|つんとするにおい。畑の肥料のもとになる。
# 燃えるもの
メタン|C|都市ガスの主成分。沼や、土星の衛星タイタンにもある。
エタン|CC|炭素がふたつ、一本の手でつながる。天然ガスの中にもある。
エチレン|C=C|くだものを熟させる気体。ポリエチレンのもと。
アセチレン|C#C|酸素といっしょに燃やすと、鉄を切れるほど熱い炎になる。
プロパン|CCC|ボンベで配られる家庭用のガス。
プロピレン|CC=C|ポリプロピレンのもと。食品の容器になる。
ブタン|CCCC|カセットコンロやライターの燃料。
イソブタン|CC(C)C|ブタンと同じ原子の数で、つながり方だけがちがう。冷蔵庫の中をめぐる。
ペンタン|CCCCC|炭素が五つ。体温くらいで沸とうする。
ヘキサン|CCCCCC|炭素が六つ。油をとかす液体。
シクロヘキサン|C1CCCCC1|炭素の輪。いすのような形に折れまがっている。
シクロプロパン|C1CC1|三角形の輪。手がむりに曲げられていて、こわれやすい。
ブタジエン|C=CC=C|合成ゴムのもと。
# かめのこ
ベンゼン|C1=CC=CC=C1|六角形の輪、いわゆる「かめのこ」。電子が輪ぜんたいに広がっている。
トルエン|CC1=CC=CC=C1|ベンゼンに炭素がひとつついたもの。塗料をとかす。
フェノール|OC1=CC=CC=C1|ベンゼンに OH がついたもの。世界ではじめての消毒に使われた。
アニリン|NC1=CC=CC=C1|合成染料の時代をひらいた分子。
スチレン|C=CC1=CC=CC=C1|たくさんつなげると、発泡スチロールのもとになる。
安息香酸|OC(=O)C1=CC=CC=C1|食べものをくさりにくくする。
ベンズアルデヒド|O=CC1=CC=CC=C1|杏仁豆腐の、あの香り。
サリチル酸|OC(=O)C1=CC=CC=C1O|ヤナギの樹皮から見つかった薬のなかま。
アスピリン|CC(=O)OC1=CC=CC=C1C(=O)O|サリチル酸に手をくわえた、百年以上使われている薬。
パラジクロロベンゼン|ClC1=CC=C(Cl)C=C1|タンスの防虫剤。
ナフタレン|C1=CC=C2C=CC=CC2=C1|かめのこがふたつ。これも防虫剤になる。
ピリジン|C1=CC=NC=C1|ベンゼンの炭素ひとつが、窒素に入れかわったもの。
フラン|C1=CC=CO1|酸素の入った五角形の輪。
バニリン|COC1=C(O)C=CC(C=O)=C1|バニラの香り。
カフェイン|CN1C=NC2=C1C(=O)N(C)C(=O)N2C|コーヒーやお茶の中で、目をさまさせる。
# アルコールと酸
メタノール|CO|アルコールランプの燃料。飲むと毒。
エタノール|CCO|お酒のアルコール。消毒にも使う。
イソプロパノール|CC(O)C|ふきとり用の消毒液に入っている。
エチレングリコール|OCCO|車の不凍液。冬でもこおらない。
グリセリン|OCC(O)CO|あまくて、とろりとした液体。肌をしっとりさせる。
ジメチルエーテル|COC|エタノールと同じ原子の数で、つながり方がちがう。スプレーのガス。
ジエチルエーテル|CCOCC|世界で早くに使われた麻酔。
ホルムアルデヒド|C=O|水にとかしたものがホルマリン。
アセトアルデヒド|CC=O|お酒を飲んだあと、体の中にできる。ふつか酔いのもと。
アセトン|CC(=O)C|マニキュアを落とす液。
ギ酸|OC=O|アリからとれたので、この名がついた。
酢酸|CC(=O)O|お酢のすっぱさ。
酢酸エチル|CC(=O)OCC|パイナップルのような香り。接着剤のにおいのもと。
酪酸メチル|CCCC(=O)OC|りんごのような香り。
シュウ酸|OC(=O)C(=O)O|ほうれん草のあくの成分。
乳酸|CC(O)C(=O)O|ヨーグルトのすっぱさ。
クエン酸|OC(=O)CC(O)(C(=O)O)CC(=O)O|レモンのすっぱさ。
炭酸|OC(=O)O|炭酸水の中に、少しだけできている。|H₂CO₃
# いのちのもと
シアン化水素|C#N|強い毒。でも、生命の材料は、これから生まれたのかもしれない。|HCN
尿素|NC(=O)N|はじめて、いのちのないものから人がつくった、いのちの分子。
グリシン|NCC(=O)O|いちばん小さなアミノ酸。彗星のちりからも見つかった。
アラニン|CC(N)C(=O)O|二番めに小さなアミノ酸。
セリン|NC(CO)C(=O)O|絹から見つかったアミノ酸。
システイン|NC(CS)C(=O)O|硫黄をもつアミノ酸。髪の毛をかたくする。
グルタミン酸|NC(CCC(=O)O)C(=O)O|こんぶのうま味のもと。
アデニン|C1=NC2=C(N1)C(=NC=N2)N|遺伝の文字の A。いん石からも見つかっている。
シトシン|NC1=NC(=O)NC=C1|遺伝の文字の C。
ウラシル|O=C1C=CNC(=O)N1|RNA の文字の U。
チミン|CC1=CNC(=O)NC1=O|DNA の文字の T。
グアニン|NC1=NC2=C(N=CN2)C(=O)N1|遺伝の文字の G。魚のうろこの銀色も、これ。
ブドウ糖|OCC1OC(O)C(O)C(O)C1O|体と脳のエネルギー。植物が光からつくる。
ビタミンC|OCC(O)C1OC(=O)C(O)=C1O|みかんやレモンにふくまれる。
ドーパミン|NCCC1=CC=C(O)C(O)=C1|うれしいとき、脳の中でやりとりされる。
セロトニン|NCCC1=CNC2=CC=C(O)C=C12|気持ちを落ちつける、脳の中の合図。
アドレナリン|CNCC(O)C1=CC=C(O)C(O)=C1|どきどきするとき、体をかけめぐる。
# 窒素と硫黄
一酸化窒素|[N]=[O]|かみなりの中でできる。血管をひろげる合図にもなる。
二酸化窒素|O=[N]=O|赤茶色の気体。|NO₂
亜酸化窒素|N(#[N])=O|歯医者さんの笑気ガス。|N₂O
硝酸|ON(=O)=O|金属をとかす強い酸。肥料のもとにもなる。
ヒドラジン|NN|ロケットや人工衛星の燃料。
メチルアミン|CN|魚のにおいのなかま。
アセトニトリル|CC#N|実験室でよく使う、ものをとかす液。
アセトアミド|CC(=O)N|宇宙の雲の中からも見つかっている。
硫化水素|S|火山や温泉の、たまごのくさったようなにおい。毒がある。
二酸化硫黄|O=S=O|火山の煙にふくまれる、つんとする気体。
三酸化硫黄|O=S(=O)=O|水にふれると、硫酸になる。
硫酸|OS(=O)(=O)O|とても強い酸。車のバッテリーの中にも入っている。
二硫化炭素|S=C=S|二酸化炭素の酸素が、硫黄に入れかわったもの。
メタンチオール|CS|都市ガスににおいをつけるなかま。
ジメチルスルフィド|CSC|海のにおい。プランクトンがつくる。
# 塩とハロゲン
塩化ナトリウム|[Na][Cl]|食塩。ナトリウムが電子をわたし、塩素が受けとる。
塩化カリウム|[K][Cl]|減塩しおに入っている。
塩化リチウム|[Li][Cl]|水分をよく吸う。炎に入れると赤くなる。
フッ化ナトリウム|[Na][F]|歯みがき粉の、歯をじょうぶにする成分。
ヨウ化カリウム|[K][I]|うがい薬の、ヨウ素をとかすために使う。
臭化銀|[Ag][Br]|昔の写真フィルムの、光を感じる粒。
塩化マグネシウム|[Cl][Mg][Cl]|豆腐をかためる「にがり」。
塩化カルシウム|[Cl][Ca][Cl]|冬の道にまく、雪をとかす薬。
フッ化カルシウム|[F][Ca][F]|蛍石。望遠鏡のレンズにもなる。
塩化水素|Cl|水にとけると塩酸。胃の中にもある。
フッ化水素|F|ガラスをとかす、とてもあぶない酸。
塩素分子|ClCl|黄緑色の気体。水道の水の消毒は、このなかま。
フッ素分子|FF|いちばんはげしい気体。
臭素分子|BrBr|赤茶色の、どろりとした液体。
ヨウ素分子|II|むらさき色の蒸気になる。
次亜塩素酸|OCl|水道水や漂白剤の中で、ばい菌をやっつける。
クロロホルム|ClC(Cl)Cl|昔、麻酔に使われた、あまいにおいの液体。
四塩化炭素|ClC(Cl)(Cl)Cl|昔、消火器に使われていた。
フロン12|FC(F)(Cl)Cl|昔の冷蔵庫のガス。オゾン層をこわすので、もうつくられない。
テトラフルオロエチレン|FC(F)=C(F)F|つなげると、フライパンのこげつかない膜になる。
二フッ化キセノン|F[Xe]F|だれとも結びつかないはずの貴ガスが、フッ素とだけは手をつなぐ。
六フッ化硫黄|FS(F)(F)(F)(F)F|空気よりずっと重い。吸うと声が低くなる。
六フッ化ウラン|F[U](F)(F)(F)(F)F|ウランを気体にしたもの。
# 石と金属
水酸化ナトリウム|[Na]O|せっけんをつくるときに使う、強いアルカリ。
水酸化カルシウム|O[Ca]O|消石灰。昔は校庭の白い線に使われた。
酸化マグネシウム|[Mg]=[O]|マグネシウムが、まぶしく燃えたあとの白い粉。
酸化カルシウム|[Ca]=[O]|生石灰。水をかけると熱くなり、駅弁をあたためる。
炭酸カルシウム|O=C1O[Ca]O1|貝がら、たまごのから、チョーク、大理石。
炭酸水素ナトリウム|O=C(O)O[Na]|重そう。ホットケーキをふくらませる。
二酸化ケイ素|O=[Si]=O|石英や砂のもと。ほんとうは、どこまでも網の目につながっている。
シラン|[Si]([H])([H])([H])[H]|空気にふれると、ひとりでに燃える。半導体をつくる気体。
二酸化チタン|O=[Ti]=O|白い絵の具や、日焼け止めの白さ。
酸化亜鉛|[Zn]=[O]|白い粉。日焼け止めや、赤ちゃんの肌の薬に。
酸化銅|[Cu]=[O]|古い十円玉の、黒ずみのもと。
硫化鉄|[Fe]=[S]|ゆでたまごの黄身のまわりが、黒っぽくなるのはこれ。
酸化鉄|O=[Fe]O[Fe]=O|赤さび。火星の赤い色も、このなかま。
酸化アルミニウム|O=[Al]O[Al]=O|ルビーやサファイアの正体。
酸化水銀|[Hg]=[O]|熱すると酸素を出す、赤い粉。酸素の発見に使われた。
酸化ウラン|O=[U]=O|原子力発電所の燃料。
リン酸|OP(=O)(O)O|コーラのすっぱさ。骨や DNA の骨組みにもなる。
ホスフィン|P|リンと水素。金星の空にあるかもしれないと、話題になった。
ホウ酸|OB(O)O|目をあらう薬や、ゴキブリ退治の団子に。|H₃BO₃
"""
}

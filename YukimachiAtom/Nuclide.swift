import Foundation

/// 原子核の性質。どれが安定で、不安定なものは何になるか
enum Nuclide {
    enum Decay: Equatable {
        case betaMinus, betaPlus, alpha, neutron, proton, twins, fission
        var text: String {
            switch self {
            case .betaMinus: "中性子がひとつ、陽子に変わる（ベータ崩壊）"
            case .betaPlus: "陽子がひとつ、中性子に変わる（ベータプラス崩壊など）"
            case .alpha: "ヘリウムの原子核をはき出す（アルファ崩壊）"
            case .neutron: "中性子がこぼれ落ちる"
            case .proton: "陽子がとび出す"
            case .twins: "ヘリウムの原子核ふたつに割れる"
            case .fission: "まっぷたつに割れる（核分裂）"
            }
        }
    }

    /// 安定な原子核の質量数。原子番号の順
    private static let table = """
    1 2|3 4|6 7|9|10 11|12 13|14 15|16 17 18|19|20 21 22|23|24 25 26|27|28 29 30|31|32 33 34 36|35 37|36 38 40|39 41|40 42 43 44 46 48|45|46 47 48 49 50|50 51|50 52 53 54|55|54 56 57 58|59|58 60 61 62 64|63 65|64 66 67 68 70|69 71|70 72 73 74 76|75|74 76 77 78 80 82|79 81|78 80 82 83 84 86|85 87|84 86 87 88|89|90 91 92 94 96|93|92 94 95 96 97 98 100||96 98 99 100 101 102 104|103|102 104 105 106 108 110|107 109|106 108 110 111 112 113 114 116|113 115|112 114 115 116 117 118 119 120 122 124|121 123|120 122 123 124 125 126 128 130|127|124 126 128 129 130 131 132 134 136|133|130 132 134 135 136 137 138|138 139|136 138 140 142|141|142 143 144 145 146 148 150||144 147 148 149 150 152 154|151 153|152 154 155 156 157 158 160|159|156 158 160 161 162 163 164|165|162 164 166 167 168 170|169|168 170 171 172 173 174 176|175 176|174 176 177 178 179 180|181|180 182 183 184 186|185 187|184 186 187 188 189 190 192|191 193|190 192 194 195 196 198|197|196 198 199 200 201 202 204|203 205|204 206 207 208|209
    """
    static let stable: [Set<Int>] = table.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: "|", omittingEmptySubsequences: false).map { Set($0.split(separator: " ").compactMap { Int($0) }) }
    /// もっとも多い（または、いちばん長もちする）質量数
    private static let common = [1, 4, 7, 9, 11, 12, 14, 16, 19, 20, 23, 24, 27, 28, 31, 32, 35, 40, 39, 40, 45, 48, 51, 52, 55, 56, 59, 58, 63, 64, 69, 74, 75, 80, 79, 84, 85, 88, 89, 90, 93, 98, 98, 102, 103, 106, 107, 114, 115, 120, 121, 130, 127, 132, 133, 138, 139, 140, 141, 142, 145, 152, 153, 158, 159, 164, 165, 166, 169, 174, 175, 180, 181, 184, 187, 192, 193, 195, 197, 202, 205, 208, 209, 209, 210, 222, 223, 226, 227, 232, 231, 238, 237, 244, 243, 247, 247, 251, 252, 257, 258, 259, 266, 267, 268, 269, 270, 269, 278, 281, 282, 285, 286, 289, 290, 293, 294, 294]
    static func best(_ z: Int) -> Int { common[z - 1] - z }

    /// 長もちするものや、名高いものの半減期。「記号の番号-質量数:半減期」
    private static let lives: [Int: String] = {
        let t = "1-3:12.3年 4-7:53日 4-8:1京分の1秒より短い 4-10:139万年 6-14:5700年 11-22:2.6年 13-26:72万年 14-32:およそ150年 17-36:30万年 18-39:268年 18-42:33年 19-40:12.5億年 20-41:10万年 22-44:60年 25-53:370万年 26-55:2.7年 26-60:260万年 27-60:5.3年 28-59:8万年 28-63:101年 34-79:33万年 36-81:23万年 36-85:10.7年 38-90:29年 40-93:160万年 41-92:3500万年 41-94:2万年 42-93:およそ4000年 43-97:420万年 43-98:420万年 43-99:21万年 46-107:650万年 50-126:23万年 53-129:1600万年 53-131:8日 55-135:およそ200万年 55-137:30年 61-145:17.7年 61-147:2.6年 62-146:およそ1億年 62-151:およそ90年 63-152:13.5年 63-154:8.6年 67-163:4570年 72-182:890万年 82-205:1700万年 82-210:22年 83-208:37万年 84-208:2.9年 84-209:およそ120年 84-210:138日 85-210:8時間 86-222:3.8日 87-223:22分 88-226:1600年 88-228:5.7年 89-227:21.8年 90-228:1.9年 90-229:7900年 90-230:7.5万年 90-232:140億年 91-231:3.3万年 92-232:69年 92-233:16万年 92-234:25万年 92-235:7億年 92-236:2300万年 92-238:45億年 93-236:15万年 93-237:214万年 94-238:88年 94-239:2.4万年 94-240:6560年 94-241:14年 94-242:37万年 94-244:8000万年 95-241:432年 95-243:7350年 96-243:29年 96-244:18年 96-245:およそ8000年 96-246:4700年 96-247:1560万年 96-248:35万年 97-247:1380年 98-249:351年 98-250:13年 98-251:900年 98-252:2.6年 99-252:1.3年 100-257:100日 118-294:0.0007秒ほど"
        return Dictionary(uniqueKeysWithValues: t.split(separator: " ").map { s in
            let p = s.split(separator: ":"), k = p[0].split(separator: "-").map { Int($0)! }
            return (key(k[0], k[1]), String(p[1]))
        })
    }()
    private static func key(_ z: Int, _ a: Int) -> Int { z * 1000 + a }
    static func halfLife(_ z: Int, _ n: Int) -> String? { lives[key(z, z + n)] }

    static func isStable(_ z: Int, _ n: Int) -> Bool { z >= 1 && z <= stable.count && stable[z - 1].contains(z + n) }
    /// 年の単位で長もちする。手をくださなければ、このアプリの中ではこわれない
    static func isLong(_ z: Int, _ n: Int) -> Bool { halfLife(z, n)?.hasSuffix("年") ?? false }

    /// 重い元素が鉛やビスマスへ向かう道すじ（ウラン・トリウム・アクチニウム・ネプツニウム系列）
    private static let paths: [Int: Decay] = {
        let alpha = "92-238 92-234 90-230 88-226 86-222 84-218 84-214 84-210 90-232 90-228 88-224 86-220 84-216 84-212 92-235 91-231 90-227 88-223 86-219 84-215 83-211 93-237 92-233 90-229 89-225 87-221 85-217 84-213 87-223 85-219 92-236 94-239 94-240 94-244 94-242 94-238 95-241 95-243 96-247 96-243 96-244 96-245 96-246 96-248 98-251 98-249 98-250 98-252 97-247 99-252 100-257 101-258 118-294"
        let minus = "90-234 91-234 82-214 83-214 82-210 83-210 88-228 89-228 82-212 83-212 90-231 89-227 82-211 81-207 91-233 88-225 83-213 82-209 94-241 81-209 81-210 81-208 83-215"
        var d: [Int: Decay] = [:]
        for (t, k) in [(alpha, Decay.alpha), (minus, .betaMinus)] { for s in t.split(separator: " ") { let p = s.split(separator: "-").map { Int($0)! }; d[key(p[0], p[1])] = k } }
        return d
    }()

    /// 同じ質量数で、いちばん落ちつく原子番号
    private static func valley(_ a: Int) -> Double { Double(a) / (1.98 + 0.0155 * pow(Double(a), 2.0 / 3)) }
    /// 液滴模型の結合エネルギー（MeV）。軽いものには使わない
    static func binding(_ z: Int, _ n: Int) -> Double {
        let a = Double(z + n), q = Double(z)
        guard a > 0 else { return 0 }
        let pair = z % 2 == 0 && n % 2 == 0 ? 1.0 : z % 2 == 1 && n % 2 == 1 ? -1 : 0
        return 15.8 * a - 18.3 * pow(a, 2.0 / 3) - 0.714 * q * (q - 1) / pow(a, 1.0 / 3) - 23.2 * pow(a - 2 * q, 2) / a + pair * 12 / sqrt(a)
    }

    /// つぎに起こる崩壊。安定なら nil
    static func decay(_ z: Int, _ n: Int) -> Decay? {
        let a = z + n
        guard z > 0 else { return n > 1 ? .neutron : nil }
        if isStable(z, n) { return nil }
        if n < 0 { return .proton }
        // 軽いものは、ほんとうに知られているものだけ
        switch z {
        case 1: return n == 2 ? .betaMinus : .neutron
        case 2: return n == 0 ? .betaPlus : n == 4 || n == 6 ? .betaMinus : .neutron
        case 3: return n < 3 ? .proton : n == 7 || n > 8 ? .neutron : .betaMinus
        case 4: return a == 8 ? .twins : n < 3 ? .proton : a == 7 ? .betaPlus : n == 9 || n > 10 ? .neutron : .betaMinus
        case 5: return n < 3 || n == 4 ? .proton : n == 3 ? .betaPlus : n == 11 || n > 12 ? .neutron : .betaMinus
        default: break
        }
        if let p = paths[key(z, a)] { return p }
        if a < 210 || z < 82 {
            if binding(z, n) < binding(z, n - 1) - 0.5 { return .neutron }
            if binding(z, n) < binding(z - 1, n) - 0.5 { return .proton }
        }
        if a <= 209, z <= 84 {
            // 同じ重さのなかまのうち、いちばん近い安定なものへ
            let goal = (max(1, z - 45)...min(83, z + 45)).filter { isStable($0, a - $0) }.min { abs($0 - z) < abs($1 - z) }
            if let goal { return goal > z ? .betaMinus : .betaPlus }
        }
        let off = Double(z) - valley(a)
        if off < -1.6 { return .betaMinus }
        if off > (z >= 104 ? 7 : 3) { return .betaPlus }
        return .alpha
    }

    /// こわれるまでの秒数（早送りした時間）。すぐにはこわれないなら nil
    static func wait(_ z: Int, _ n: Int) -> Double? {
        guard let d = decay(z, n), !isLong(z, n) else { return nil }
        switch d {
        case .neutron, .proton: return 1.2
        case .twins: return 7
        case .fission: return 1.5
        case .alpha: return z >= 104 ? 14 : 6
        case .betaMinus, .betaPlus:
            let off = abs(Double(z) - valley(z + n))
            return off > 4 ? 0.8 : off > 2 ? 2 : 6
        }
    }

    /// 核融合や中性子の吸収で、つくれるか
    static func holds(_ z: Int, _ n: Int) -> Bool {
        guard z >= 1, z <= El.count, n >= 0, n < 200 else { return false }
        let d = decay(z, n)
        return d != .neutron && (d != .proton || z == 5)
    }
}

/// GPU で動く絵の具。番号は Lens.Kind とそろえる
enum Shader {
    static let source = """
    #include <metal_stdlib>
    using namespace metal;
    struct U { float4 cam, misc, room; };
    struct I { float4 place, rot, tint, a; };
    static float hash(float2 p) { p = fract(p * float2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
    static float noise(float2 p) { float2 i = floor(p), f = fract(p); f = f * f * (3 - 2 * f);
        return mix(mix(hash(i), hash(i + float2(1, 0)), f.x), mix(hash(i + float2(0, 1)), hash(i + 1), f.x), f.y); }
    static float fbm(float2 p) { float s = 0, a = .5; for (int i = 0; i < 4; i++) { s += a * noise(p); p = p * 2.03 + 17.1; a *= .5; } return s; }

    struct F { float4 pos [[position]]; float2 uv; };
    vertex F full(uint i [[vertex_id]]) { float2 p = float2(i == 1 ? 3 : -1, i == 2 ? 3 : -1); return { float4(p, 0, 1), p }; }

    // 部屋。冷たいと藍色で静か、熱いほど赤く、さいごは白くわきたつ
    fragment float4 backFrag(F in [[stage_in]], constant U &u [[buffer(0)]]) {
        float2 w = u.cam.xy + in.uv / u.cam.zw; float t = u.misc.x, h = u.misc.z;
        float speed = .010 + .012 * max(h - 2.5, 0.), n = fbm(w / 210 + float2(t * speed, -t * speed * .7)), m = fbm(w / 75 + n * 2.4 + float2(-t * speed * 1.6, t * speed));
        float3 lo = float3(.0045, .0085, .024), hi = float3(.020, .040, .088);
        float k1 = smoothstep(3.3, 5., h), k2 = smoothstep(6., 8.2, h), k3 = smoothstep(9.2, 11., h), k4 = smoothstep(11.6, 12.7, h);
        lo = mix(lo, float3(.014, .006, .040), k1); hi = mix(hi, float3(.095, .035, .190), k1);
        lo = mix(lo, float3(.040, .006, .022), k2); hi = mix(hi, float3(.300, .050, .090), k2);
        lo = mix(lo, float3(.090, .022, .008), k3); hi = mix(hi, float3(.52, .19, .045), k3);
        lo = mix(lo, float3(.20, .075, .035), k4); hi = mix(hi, float3(.70, .42, .20), k4);
        float3 c = mix(lo, hi, smoothstep(.25, .85, m) * (.35 + .8 * n));
        // 真空のゆらぎ。小さな泡がうかんでは消える
        float2 g = w / 26; float2 id = floor(g); float r = hash(id), ph = fract(t * .10 * (.5 + r) + r * 7);
        float2 q = fract(g) - .5 - (float2(hash(id + 3.1), hash(id + 7.7)) - .5) * .6; c += hi * 2.6 * step(.80, r) * exp(-dot(q, q) * 160) * sin(ph * 3.14159);
        // 目盛りの十字
        float2 e = abs(fract(w / 100 + .5) - .5) * 100; float px = 1 / u.misc.y, line = max(.5, px * .6);
        float cross = (smoothstep(line + px, line, e.x) * step(e.y, 4.5) + smoothstep(line + px, line, e.y) * step(e.x, 4.5)); c += float3(.10, .14, .22) * min(cross, 1.) * .38 * (1 - .6 * k3);
        float2 o = max(max(-w, w - u.room.xy), 0); c *= .35 + .65 * exp(-length(o) / 40);
        c *= 1 - .45 * smoothstep(.55, 1.5, length(in.uv));
        return float4(c * u.misc.w, 1);
    }

    struct S { float4 pos [[position]]; float2 l; float px, t; float4 tint [[flat]], a [[flat]]; float seed [[flat]], size [[flat]]; int kind [[flat]]; };
    vertex S spriteVert(uint v [[vertex_id]], uint i [[instance_id]], constant U &u [[buffer(0)]], constant I *s [[buffer(1)]]) {
        I k = s[i]; float2 l = float2(v & 1 ? 1 : -1, v & 2 ? 1 : -1) * k.place.zw, w = k.place.xy + float2(l.x * k.rot.x - l.y * k.rot.y, l.x * k.rot.y + l.y * k.rot.x);
        return { float4((w - u.cam.xy) * u.cam.zw, 0, 1), l, u.misc.y, u.misc.x, k.tint, k.a, k.rot.w, k.place.w, int(k.rot.z + .5) };
    }
    static float strand(float2 l, float y, float w, float aa) { return smoothstep(w + aa, w - aa, abs(l.y - y)); }
    fragment float4 spriteFrag(S in [[stage_in]], texture2d<float> glyphs [[texture(0)]]) {
        float2 l = in.l; float r = length(l), t = in.t, aa = 1 / in.px; float3 c = in.tint.rgb, o = 0; float cover = 0, al = in.tint.a; float4 a = in.a;
        switch (in.kind) {
        case 0: { // 光の粒。a.y が 1 なら、芯のないぼんやりした光
            float k = r / a.x, edge = smoothstep(4., 3., k);
            if (a.y > .5) { float2 q = l / a.x; o = c * exp(-dot(q, q) * .62) * .55 * smoothstep(1., .75, k / 3.2); }
            else o = (c * (exp(-k * k * 1.3) * 1.1 + exp(-k * 1.7) * .22) + float3(1) * exp(-k * k * 5) * 1.1) * edge;
            cover = a.y > .5 ? 0 : exp(-k * k * 2.5) * .7; break; }
        case 1: { // 陽子と中性子
            float R = a.x, k = r / R; if (k > 1.1) discard_fragment();
            float on = smoothstep(R + aa * .7, R - aa * .7, r), z = sqrt(max(0., 1 - k * k)); float3 N = float3(l / R, z);
            float3 base = a.y > .5 ? float3(1, .34, .22) : float3(.30, .46, .92);
            float d = saturate(dot(N, normalize(float3(-.45, .62, .64)))), rim = pow(1 - z, 2.6);
            float grow = smoothstep(9., 22., R * in.px);
            float3 s = base * (.13 + .74 * d) + mix(base, float3(1), .5) * (rim * .50 + pow(d, 24.) * .55);
            if (grow > 0) { // 近づくと、中のクォークが見えてくる
                float3 in3 = base * (.10 + .16 * noise(l / R * 3 + t * .8)) + mix(base, float3(1), .35) * rim * .75;
                float w = t * 1.7 + in.seed * 20; float2 hub = .10 * float2(sin(w * .7), cos(w * .9));
                for (int i = 0; i < 3; i++) { float h = w + i * 2.0944 + .25 * sin(t * 2.3 + i * 2.), e = .50 + .07 * sin(t * 3.1 + i * 1.7); float2 q = float2(cos(h), sin(h)) * e, p = l / R; bool up = a.y > .5 ? i < 2 : i < 1;
                    float2 v = q - hub, g = p - hub; float s2 = saturate(dot(g, v) / dot(v, v)), wave = .05 * sin(s2 * 16 - t * 9) * sin(s2 * 3.14); float2 nn = normalize(float2(-v.y, v.x)); float dd = abs(dot(g - v * s2, nn) - wave) + length(g - v * s2 - nn * dot(g - v * s2, nn));
                    in3 += float3(1, .66, .84) * exp(-dd * dd * 900) * .55;
                    float f = distance(p, q); float3 qc = up ? float3(1, .46, .36) : float3(.42, .62, 1); in3 += qc * exp(-f * f * 60) * 1.2 + float3(1) * exp(-f * f * 420) * .9; }
                s = mix(s, in3, grow); }
            o = s * a.z * on; cover = on; break; }
        case 2: { // 原子のふち
            float h = atan2(l.y, l.x), R = a.x * (1 + .010 * sin(5 * h + t * 1.3 + in.seed * 20) + .008 * sin(3 * h - t * .9)), d = r - R, k = r / R, in1 = smoothstep(aa, -aa, d);
            float thin = noise(l / a.x * 3 + in.seed * 40 + t * .15);
            o = c * in1 * (.030 + .055 * thin + .30 * pow(k, 5.)) + mix(c, float3(1), .10) * exp(-pow(d / max(1.1, aa * .8), 2)) * .58 * a.y + c * (d > 0 ? exp(-d / 7) * smoothstep(26., 14., d) : 0.) * .13 * a.y;
            // 左上のつや
            float2 g = (l / a.x - float2(-.48, .56)); o += float3(1) * in1 * exp(-dot(g, g) * 26) * .09;
            cover = in1 * .42; break; }
        case 3: { // 電子の道
            float det = a.x * a.w - a.y * a.z; float2 q = float2(a.w * l.x - a.z * l.y, -a.y * l.x + a.x * l.y) / det; float f = length(q); if (f < .3) discard_fragment();
            float2 gq = q / f, g = float2(a.w * gq.x - a.y * gq.y, -a.z * gq.x + a.x * gq.y) / det; float d = abs(f - 1) / length(g), w = max(.42, aa * .55);
            o = c * smoothstep(w + aa, w - aa * .2, d) * (.55 + .45 * gq.y); break; }
        case 4: { // 結びつき。a.x が手の数、a.y が 1 ならイオンの引きあい
            float e = smoothstep(a.z, a.z - 9, abs(l.x)); int n = int(a.x + .5);
            if (a.y > .5) { float p = fract(l.x / 11 - t * .9), q = l.y / (5 + 3 * cos(l.x / a.z * 1.4)); o = c * e * (exp(-q * q) * .30 + smoothstep(.34, .22, length(float2((p - .5) * 1.7, l.y / 6.5))) * .55); }
            else for (int i = 0; i < n; i++) { float y = (i - (n - 1) * .5) * 9, d = l.y - y, flow = .72 + .28 * sin(l.x * .30 - t * 4 + i * 2.); o += (c * exp(-d * d / 9) * .55 + mix(c, float3(1), .6) * strand(l, y, .85, aa) * .75) * flow * e; }
            cover = 0; break; }
        case 5: { // 文字
            constexpr sampler smp(filter::linear); float2 q = l / in.size; if (max(abs(q.x), abs(q.y)) > .98) discard_fragment(); int i = int(a.x + .5); float2 uv = (float2(i % 16, i / 16) + float2(q.x, -q.y) * .5 + .5) / float2(16, 9);
            float g = glyphs.sample(smp, uv).r; o = c * g; cover = g; break; }
        case 6: { // 広がる輪
            float R = a.x * a.y, d = r - R; o = c * (exp(-d * d / 5) * .85 + (d < 0 ? exp(d / (4 + R * .16)) * .20 : 0.)) * smoothstep(1., .9, r / (a.y * 1.14)); break; }
        case 7: { // とびちる火花
            float s = 0; for (int i = 0; i < 16; i++) { float h = (i + hash(float2(i, in.seed)) * .8) * .3927, v = .35 + .65 * hash(float2(in.seed * 3, i)), R = a.x * a.y * v; float2 dir = float2(cos(h), sin(h)), q = l - dir * R; float along = dot(q, dir), side = length(q - dir * along); float len = 2 + 10 * (1 - a.x); s += exp(-side * side * .55) * exp(-pow(max(along > 0 ? along * 2.5 : -along, 0.) / len, 2) * 3); }
            o = (c + .25) * s * .8; break; }
        case 8: { // クォーク
            float R = a.x, k = r / R, on = smoothstep(R + aa, R - aa, r), z = sqrt(max(0., 1 - k * k)), h = atan2(l.y, l.x);
            float swirl = .5 + .5 * sin(h * 2 + k * 5 - t * 3.4 + in.seed * 12);
            o = c * on * (.26 + .42 * swirl * k + .60 * pow(1 - z, 2.)) + mix(c, float3(1), .4) * exp(-pow((r - R) / max(1., aa), 2)) * .65 + c * (k > 1 ? exp(-(k - 1) * 2.6) * .34 * smoothstep(3.1, 2.2, k) : 0.);
            cover = on * .85; break; }
        case 9: { // グルーオンのひも
            float e = smoothstep(1., .8, abs(l.x) / a.x), y = 3.4 * sin(l.x * .85 - t * 9); o = c * e * (exp(-pow(l.y - y, 2) * .9) + exp(-pow(l.y + y, 2) * .9)) * .8; break; }
        case 10: { // こわれるまでの時間
            float d = abs(r - a.x), h = fract(.25 - atan2(l.y, l.x) / 6.28318), on = smoothstep(a.y + .004, a.y - .004, h); o = c * smoothstep(1.3 + aa, 1.3 - aa, d) * mix(.16, 1.1, on); break; }
        case 11: { // えらんだ印
            float d = abs(r - a.x), h = atan2(l.y, l.x) + t * .35; o = c * smoothstep(.8 + aa, .8 - aa, d) * step(.35, fract(h * 12 / 6.28318)); break; }
        case 12: { // 電子雲。いるかもしれない場所の、濃さ
            float R = a.x, k = r / R, h = atan2(l.y, l.x) - in.seed * 6.28 - t * .10, ang = 1; int s = int(a.y + .5);
            if (s == 1) ang = pow(abs(cos(h)), 1.5); else if (s == 2) ang = pow(abs(cos(2 * h)), 1.3); else if (s == 3) ang = pow(abs(cos(3 * h)), 1.2);
            float outer = exp(-pow((k - (s == 0 ? .62 : .70)) / .27, 2)) * mix(1., ang, .88), inner = 0; int n = int(a.z + .5);
            for (int i = 1; i < n; i++) { float q = .16 + .46 * float(i) / float(n); inner += exp(-pow((k - q) / .055, 2)) * .34; }
            float d = (outer + inner + exp(-k * k * 14) * .5) * smoothstep(1.55, 1.1, k) * a.w;
            float2 g = in.pos.xy / 2.; float f = floor(t * 14); float dot_ = step(1 - saturate(d) * .20, hash(floor(g) + f * 1.37 + in.seed * 91));
            o = c * (d * .22 + d * d * .10) + mix(c, float3(1), .45) * dot_ * 1.05; break; }
        case 13: { float e = exp(-pow(l.x / 17, 2)), y = 6 * sin(l.x * .62 - t * 14); o = c * e * (exp(-pow(l.y - y, 2) * .5) + exp(-l.y * l.y / 40) * .25); break; }
        case 14: { float e = smoothstep(a.x, a.x - 6, abs(l.x)), p = fract(l.x / 12 - t * (a.y > .5 ? 0. : 1.8)); o = c * e * (smoothstep(1.4 + aa, 1.4 - aa, abs(l.y)) * smoothstep(.62, .5, abs(p - .5) * 2) + exp(-l.y * l.y / 14) * .22 * (1 - a.y)); break; }
        case 15: { // あいている手
            float s = .5 + .5 * sin(t * 3 + in.seed * 20), d = abs(r - 4.2); o = mix(c, float3(1), .45) * (smoothstep(.7 + aa, .7 - aa, d) * .9 + exp(-r * r * .35) * (.35 + .75 * s) + exp(-r * .42) * .12 * smoothstep(13., 9., r)); break; }
        }
        return float4(o * al, saturate(cover * min(al, 1.)));
    }

    // 光をにじませて、色をととのえる
    fragment float4 finish(F in [[stage_in]], constant float4 &p [[buffer(0)]], texture2d<float> tex [[texture(0)]]) {
        constexpr sampler smp(filter::linear, mip_filter::linear, address::clamp_to_edge);
        float2 v = in.uv * float2(.5, -.5) + .5; float3 c = tex.sample(smp, v, level(0)).rgb, b = 0; float2 px = 1 / float2(tex.get_width(), tex.get_height());
        for (int i = 2; i < 7; i++) { float2 o = px * exp2(float(i)) * .5; float l = i;
            b += (tex.sample(smp, v + o, level(l)).rgb + tex.sample(smp, v - o, level(l)).rgb + tex.sample(smp, v + float2(o.x, -o.y), level(l)).rgb + tex.sample(smp, v + float2(-o.x, o.y), level(l)).rgb) * .25; }
        c += b * (p.x > .5 ? .085 : .0);
        c = max(c, 0.) * 1.08; c = saturate((c * (2.51 * c + .20)) / (c * (2.43 * c + .66) + .19));
        c += (hash(floor(in.pos.xy) + fract(p.y) * 91) - .5) * .010 * p.x;
        return float4(c, 1);
    }
    """
}

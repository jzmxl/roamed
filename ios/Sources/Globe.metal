#include <metal_stdlib>
using namespace metal;

struct U { float4 cam, more, view, tilt, anim, color, extra; };
// cam: lon, lat, scale x, scale y | more: offset x, offset y, flatness 0-1, time | view: width, height, wrap, line width
// tilt: x, y, look, regions? | anim: country, lon, lat, radius | extra: progress, single pass?, depth nudge, route strength

static float mill(float p) { return 1.25 * log(tan(M_PI_4_F + 0.4 * p)); }
static float3 place(float2 ll, float h, constant U &u, thread float &dl) {
    dl = ll.x - u.cam.x + u.view.z;
    float a = ll.y, b = u.cam.y, k = 1 + h;
    float3 g = float3(cos(a) * sin(dl), cos(b) * sin(a) - sin(b) * cos(a) * cos(dl), sin(b) * sin(a) + cos(b) * cos(a) * cos(dl)) * k;
    float3 f = float3(dl, mill(clamp(a, -1.5533f, 1.5533f)) - mill(b) + h, 0);
    return mix(g, f, u.more.z);
}
static float4 clip(float3 p, constant U &u) { return float4(p.xy * u.cam.zw + u.more.xy, 0.5 - 0.2 * p.z + u.extra.z, 1); }
static bool cut(float dl, constant U &u) { return u.extra.y < 0.5 && abs(dl) > M_PI_F; }
static float hash(float2 p) { p = fract(p * float2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
static float noise(float2 p) { float2 i = floor(p), f = fract(p); f = f * f * (3 - 2 * f); return mix(mix(hash(i), hash(i + float2(1, 0)), f.x), mix(hash(i + float2(0, 1)), hash(i + 1), f.x), f.y); }
constexpr sampler smooth(filter::linear, mip_filter::linear, s_address::repeat, t_address::clamp_to_edge, max_anisotropy(4));

struct Land { float4 pos [[position]]; float2 ll; float3 n; float dl; uint state [[flat]]; };
struct Corner { short x, y; ushort r; };

vertex Land landVertex(uint i [[vertex_id]], constant U &u [[buffer(0)]], const device Corner *v [[buffer(1)]], const device uint *states [[buffer(2)]]) {
    Land o; Corner c = v[i]; o.ll = float2(c.x, c.y) / 32767 * float2(M_PI_F, M_PI_2_F);
    float3 p = place(o.ll, 0, u, o.dl); o.pos = clip(p, u); o.n = p; o.state = c.r == 65534 ? 0x80000000u : states[c.r]; return o;
}
vertex Land seaVertex(uint i [[vertex_id]], constant U &u [[buffer(0)]], const device float2 *v [[buffer(1)]]) {
    Land o; o.ll = v[i]; float3 p = place(o.ll, 0, u, o.dl); o.pos = clip(p, u); o.n = p; o.state = 0x80000000u; return o;
}
// Adds fine texture close up, where the satellite picture runs out of detail.
static float grain(float2 ll, float scale) { float a = smoothstep(1200.0f, 4200.0f, scale); return mix(0.5f, noise(ll * float2(900, 1400)) * 0.5f + noise(ll * float2(2600, 4100)) * 0.3f + noise(ll * float2(7000, 11000)) * 0.2f, a); }
static float hatch(float2 p, float every) { float x = fract((p.x + p.y) / every); return smoothstep(0.32, 0.42, abs(x - 0.5)); }

fragment float4 landFragment(Land in [[stage_in]], constant U &u [[buffer(0)]], texture2d<float> day [[texture(0)]], texture2d<float> lights [[texture(1)]], texture2d<float> relief [[texture(2)]]) {
    if (cut(in.dl, u)) discard_fragment();
    int look = int(u.tilt.z + 0.5); float flatness = u.more.z, px = u.color.w;
    float2 q = in.pos.xy / u.view.xy - 0.5;
    float3 n = normalize(mix(normalize(in.n + float3(0, 0, 1e-4)), normalize(float3(q.x * 1.3, -q.y * 1.3, 1)), flatness));
    float facing = mix(clamp(n.z, 0.0f, 1.0f), 1.0f, flatness), shade = 0.52 + 0.48 * smoothstep(0.0f, 0.55f, facing);
    float2 uv = float2(in.ll.x / (2 * M_PI_F) + 0.5, 0.5 - in.ll.y / M_PI_F);
    if (in.state & 0x80000000u) {
        if (look == 0) { float3 c = mix(float3(0.075, 0.17, 0.25), float3(0.125, 0.27, 0.37), smoothstep(-0.3f, 1.0f, dot(n, normalize(float3(-0.4, 0.5, 0.8))))); return float4(c * mix(0.8f, 1.0f, shade), 1); }
        if (look == 1) {
            float w = in.ll.y * 26 + sin(in.ll.x * 9) * 0.7, d = abs(fract(w) - 0.5) / max(fwidth(w), 1e-4f), w2 = in.ll.y * 26 - sin(in.ll.x * 9 + 1.4) * 0.7, d2 = abs(fract(w2) - 0.5) / max(fwidth(w2), 1e-4f);
            float line = (1 - smoothstep(0.4f, 1.3f, d)) + (1 - smoothstep(0.4f, 1.3f, d2));
            return float4(mix(float3(0.894, 0.851, 0.769), float3(0.70, 0.66, 0.60), 0.22 * min(line, 1.0f)) * (0.86 + 0.14 * shade), 1);
        }
        float3 c = mix(float3(0.045, 0.055, 0.115), float3(0.078, 0.095, 0.185), facing); return float4(c, 1);
    }
    uint s = in.state; int country = int((s >> 16) & 255); bool open = u.tilt.w > 0.5 ? (s & 2) : (s & 1);
    if (open && country == int(u.anim.x)) {
        float d = acos(clamp(sin(in.ll.y) * sin(u.anim.z) + cos(in.ll.y) * cos(u.anim.z) * cos(in.ll.x - u.anim.y), -1.0f, 1.0f));
        if (d > u.anim.w * (0.92 + 0.16 * noise(in.ll * 40))) open = false;
    }
    bool wish = s & 4, ready = !open && (s & 8), chosen = s & 128; int ink = int((s >> 4) & 7);
    float e = 1.0 / 2048, h = relief.sample(smooth, uv + float2(e, -e)).r - relief.sample(smooth, uv - float2(e, -e)).r;
    float2 sp = in.pos.xy / px; float3 c;
    if (look == 0) {
        if (open) { c = pow(day.sample(smooth, uv).rgb, float3(0.62f)) * 1.08; c *= 1 + (grain(in.ll, u.cam.z * u.view.x) - 0.5) * 0.34; c = mix(float3(dot(c, float3(0.3, 0.59, 0.11))), c, 1.18) * (0.62 + 0.38 * shade); }
        else {
            float3 l = normalize(float3(-0.35 + u.tilt.x, 0.45 + u.tilt.y, 0.8)); float k = dot(n, l), brush = noise(sp * float2(0.05, 1.1)) - 0.5;
            c = mix(float3(0.46, 0.32, 0.10), float3(0.87, 0.69, 0.31), smoothstep(-0.05f, 0.95f, k)) + h * 0.55 + brush * 0.045 + pow(max(k, 0.0f), 22.0f) * float3(0.30, 0.27, 0.18);
            if (ready) c = mix(c, float3(1.0, 0.93, 0.70), 0.42); else if (wish) c = mix(c, float3(0.13, 0.42, 0.45), hatch(sp, 9) * 0.75);
        }
    } else if (look == 1) {
        const float3 inks[6] = { float3(0.70, 0.23, 0.23), float3(0.18, 0.36, 0.55), float3(0.235, 0.478, 0.34), float3(0.48, 0.295, 0.55), float3(0.753, 0.416, 0.168), float3(0.16, 0.45, 0.47) };
        float3 paper = float3(0.984, 0.965, 0.925) + h * 0.35;
        c = open ? mix(inks[ink], paper, 0.10 + 0.13 * hatch(sp, 5)) + h * 0.25 : ready ? mix(paper, inks[ink], 0.30) : wish ? mix(paper, inks[ink], hatch(sp, 9) * 0.55) : paper;
        c *= 0.84 + 0.16 * shade;
    } else {
        float l = lights.sample(smooth, uv).r; l = smoothstep(0.10f, 0.75f, l);
        c = open ? float3(1.0, 0.69, 0.31) * (0.70 + h * 0.8) + float3(0.9, 0.85, 0.7) * l * 0.85 : float3(0.150, 0.172, 0.285) + h * 0.28 + float3(0.66, 0.64, 0.70) * l * 0.55;
        if (ready) c = mix(c, float3(1.0, 0.69, 0.31), 0.35); else if (wish && !open) c = mix(c, float3(0.435, 0.878, 0.824), hatch(sp, 9) * 0.6);
        c *= 0.55 + 0.45 * shade;
    }
    if (chosen) c = mix(c, look == 1 ? float3(0.17, 0.16, 0.2) : float3(1), 0.22);
    return float4(c, 1);
}

struct Line { float4 pos [[position]]; float d; float dl; float z; float t; float4 color; };
struct Edge { short ax, ay, bx, by; };
static Line stroke(float3 p, float3 q, float width, uint i, constant U &u) {
    float4 a = clip(p, u), b = clip(q, u); float2 s = u.view.xy * 0.5, dir = (b.xy - a.xy) * s; float len = length(dir); dir = len > 1e-4 ? dir / len : float2(1, 0);
    float side = (i & 1) ? 1 : -1, half_ = width * 0.5 + 0.75; float4 at = i < 2 ? a : b; float along = i < 2 ? -0.35 : 0.35;
    Line o; o.pos = at; o.pos.xy += (float2(-dir.y, dir.x) * side * half_ + dir * along) / s; o.d = side * half_; o.z = i < 2 ? p.z : q.z; o.t = 0; return o;
}
vertex Line lineVertex(uint i [[vertex_id]], uint k [[instance_id]], constant U &u [[buffer(0)]], const device Edge *v [[buffer(1)]]) {
    Edge e = v[k]; float2 m = float2(M_PI_F, M_PI_2_F) / 32767; float da, db; float3 p = place(float2(e.ax, e.ay) * m, 0, u, da), q = place(float2(e.bx, e.by) * m, 0, u, db);
    Line o = stroke(p, q, u.view.w, i, u); o.dl = da; o.color = u.color; return o;
}
fragment float4 lineFragment(Line in [[stage_in]], constant U &u [[buffer(0)]]) {
    if (cut(in.dl, u)) discard_fragment();
    float a = saturate(u.view.w * 0.5 + 0.5 - abs(in.d)) * mix(smoothstep(0.0f, 0.3f, in.z), 1.0f, u.more.z);
    return float4(in.color.rgb, in.color.a * a);
}
struct Hop { float2 a, b; float ha, hb, ta, tb; float4 color; };
vertex Line hopVertex(uint i [[vertex_id]], uint k [[instance_id]], constant U &u [[buffer(0)]], const device Hop *v [[buffer(1)]]) {
    Hop e = v[k]; float da, db; float3 p = place(e.a, e.ha, u, da), q = place(e.b, e.hb, u, db);
    Line o = stroke(p, q, u.view.w, i, u); o.dl = da; o.color = e.color; o.color.a *= u.extra.w; o.t = i < 2 ? e.ta : e.tb; return o;
}
fragment float4 hopFragment(Line in [[stage_in]], constant U &u [[buffer(0)]]) {
    if (cut(in.dl, u) || in.t > u.extra.x) discard_fragment();
    float a = saturate(u.view.w * 0.5 + 0.5 - abs(in.d)); return float4(in.color.rgb, in.color.a * a);
}
struct Dot { float4 pos [[position]]; float size [[point_size]]; float4 color; float kind [[flat]]; float wide [[flat]]; float dl; };
struct Drop { float4 at, color; };
vertex Dot dotVertex(uint i [[vertex_id]], constant U &u [[buffer(0)]], const device Drop *v [[buffer(1)]]) {
    Dot o; Drop d = v[i]; float3 p = place(d.at.xy, 0, u, o.dl); o.pos = clip(p, u); o.size = d.at.z * u.color.w; o.wide = o.size; o.color = d.color; o.kind = d.at.w; return o;
}
fragment float4 dotFragment(Dot in [[stage_in]], float2 c [[point_coord]], constant U &u [[buffer(0)]]) {
    if (cut(in.dl, u)) discard_fragment();
    float r = length(c - 0.5) * in.wide, R = in.wide * 0.5, a = saturate(R - r), ring = saturate(r - (R - 2.2 * u.color.w) + 0.5);
    if (in.kind > 1.5) { float g = saturate(1 - r / R); return float4(in.color.rgb, in.color.a * g * g); }
    float3 col = in.kind > 0.5 ? mix(float3(1), in.color.rgb, ring) : mix(in.color.rgb, float3(1), ring); return float4(col, a);
}

struct Sky { float4 pos [[position]]; };
vertex Sky skyVertex(uint i [[vertex_id]]) { Sky o; o.pos = float4(float2((i << 1) & 2, i & 2) * 2 - 1, 0.999, 1); return o; }
fragment float4 skyFragment(Sky in [[stage_in]], constant U &u [[buffer(0)]]) {
    float2 p = float2(in.pos.x / u.view.x * 2 - 1, 1 - in.pos.y / u.view.y * 2); p = (p - u.more.xy) / u.cam.zw; float r = length(p); int look = int(u.tilt.z + 0.5);
    float3 c = u.color.rgb; float g = exp(-max(r - 1, 0.0f) * 9) * (1 - u.more.z);
    if (look == 0) c += float3(0.16, 0.22, 0.24) * g * 0.55; else if (look == 1) c -= float3(0.10, 0.11, 0.13) * g * 0.6;
    else { c += float3(0.16, 0.48, 0.50) * g * 0.75; float2 k = floor(in.pos.xy / (u.color.w * 9)); float h = hash(k + 3.7); if (h > 0.985) { float d = length(in.pos.xy / (u.color.w * 9) - k - 0.5); c += (1 - smoothstep(0.0f, 0.14f, d)) * (h - 0.985) * 40 * float3(0.8, 0.85, 1); } }
    return float4(c, 1);
}

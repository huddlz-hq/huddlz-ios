/// What the graphics chip runs: the plaza's ground, its crowd and the things around them. Everyone in
/// the crowd shares one body, and each person is posed here from a few numbers, so hundreds of people
/// are one drawing.
///
/// This is text, compiled when the app starts, so building the app does not need Xcode's separate
/// Metal download. iOS keeps the result, so later launches skip the work.
nonisolated let plazaShaders = #"""
#include <metal_stdlib>
using namespace metal;

struct Corner { float4 position, normal; };
struct Person { float4 place, act, pose, coat, hair, skin, leg; };
struct Prop { float4x4 model; float4 color; };

struct Light {
    float4x4 view, shadow;
    float4 way, sun, sky, below, ground, shade;
    float4 glow[12];
};

struct Lit {
    float4 position [[position]];
    float3 world, normal, tint;
    float glow, lit;
};

struct Pictured {
    float4 position [[position]];
    float3 world;
    float2 at;
};

static float2 spin(float2 p, float a) {
    float c = cos(a), s = sin(a);
    return float2(c * p.x - s * p.y, s * p.x + c * p.y);
}

static Lit posed(Corner corner, Person who, constant Light &light) {
    float3 p = corner.position.xyz, n = corner.normal.xyz, tint = who.coat.rgb;
    float id = corner.position.w, side = corner.normal.w;
    float sit = who.pose.x, lie = who.pose.y, up = who.pose.z, nod = who.pose.w;
    float swing = sin(who.act.x) * who.act.y, style = who.hair.w;
    if (id < 0.5) { // coat, some with a flared hem
        p.xz *= 1 + clamp((19 - p.y) / 8, 0.0, 1.0) * who.coat.w;
    } else if (id > 2.5 && id < 4.5) { // arms and hands hang from the shoulder
        float a = who.act.z * 1.55 + side * swing * 0.8, b = -side * (who.act.w * 1.75 + 0.14);
        p.xy = spin(p.xy, a); n.xy = spin(n.xy, a);
        p.yz = spin(p.yz, b); n.yz = spin(n.yz, b);
        p += float3(0, 28, side * 8.2);
        if (id > 3.5) tint = who.skin.rgb;
    } else if (id > 4.5 && id < 6.5) { // legs and shoes hang from the hip
        float a = -side * swing * 0.85 + sit * 1.42;
        p.y *= 1 - 0.15 * sit;
        p.xy = spin(p.xy, a); n.xy = spin(n.xy, a);
        p += float3(0, 15, side * (3.6 + sit * 1.6));
        tint = id > 5.5 ? float3(who.leg.w) : who.leg.rgb;
    } else { // head and everything on it
        if (id < 1.5) tint = who.skin.rgb;
        else if (id < 2.5) { // hair: short, big, long, in a bun or under a cap
            tint = who.hair.rgb;
            bool big = style > 0.5 && style < 1.5;
            float3 c = float3(-1.1, 39.4, 0);
            p = c + (p - c) * (big ? 1.3 : 1.0);
            if (big) p.xy += float2(-3.3, 1.5);
            if (style > 1.5 && style < 2.5 && p.y < 39) { p.y = 39 + (p.y - 39) * 2.5; p.x -= 0.8; }
        }
        else if (id < 7.5) tint = float3(0.012, 0.008, 0.006);
        else if (id < 8.5) { tint = who.hair.rgb; if (style < 3.5) p = float3(0, 38, 0); }
        else if (id < 9.5) tint = float3(0.17, 0.012, 0.02);
        else { tint = who.hair.rgb; if (style < 2.5 || style > 3.5) p = float3(-1, 38, 0); }
        float2 neck = float2(0, 33);
        p.xy = neck + spin(p.xy - neck, nod); n.xy = spin(n.xy, nod);
    }
    p.y += abs(cos(who.act.x)) * who.act.y * 1.3 - sit * 10.6;
    p.xy = spin(p.xy, lie * 1.5); n.xy = spin(n.xy, lie * 1.5); p.y += lie * 4.5;
    p *= who.place.w; p.y += up;
    p.xz = spin(p.xz, who.place.z) + who.place.xy; n.xz = spin(n.xz, who.place.z);

    Lit out;
    out.world = p;
    out.normal = n;
    out.tint = tint;
    out.lit = 1;
    out.glow = 0;
    for (int k = 0; k < 12; k++) {
        float2 d = who.place.xy - light.glow[k].xy;
        out.glow += light.glow[k].z * exp(-dot(d, d) / 9000);
    }
    return out;
}

static Lit placed(Corner corner, Prop prop) {
    Lit out;
    float3x3 turn = float3x3(prop.model[0].xyz, prop.model[1].xyz, prop.model[2].xyz);
    out.world = (prop.model * float4(corner.position.xyz, 1)).xyz;
    for (int i = 0; i < 3; i++) turn[i] /= max(dot(turn[i], turn[i]), 1e-6);
    out.normal = turn * corner.normal.xyz;
    out.tint = prop.color.rgb;
    out.lit = prop.color.w;
    out.glow = 0;
    return out;
}

vertex Lit personVertex(uint v [[vertex_id]], uint i [[instance_id]], constant Corner *corners [[buffer(0)]],
                        constant Person *people [[buffer(1)]], constant Light &light [[buffer(2)]]) {
    Lit out = posed(corners[v], people[i], light);
    out.position = light.view * float4(out.world, 1);
    return out;
}

vertex Lit propVertex(uint v [[vertex_id]], uint i [[instance_id]], constant Corner *corners [[buffer(0)]],
                      constant Prop *props [[buffer(1)]], constant Light &light [[buffer(2)]]) {
    Lit out = placed(corners[v], props[i]);
    out.position = light.view * float4(out.world, 1);
    return out;
}

vertex float4 personShadow(uint v [[vertex_id]], uint i [[instance_id]], constant Corner *corners [[buffer(0)]],
                           constant Person *people [[buffer(1)]], constant Light &light [[buffer(2)]]) {
    return light.shadow * float4(posed(corners[v], people[i], light).world, 1);
}

vertex float4 propShadow(uint v [[vertex_id]], uint i [[instance_id]], constant Corner *corners [[buffer(0)]],
                         constant Prop *props [[buffer(1)]], constant Light &light [[buffer(2)]]) {
    return light.shadow * float4(placed(corners[v], props[i]).world, 1);
}

/// How much sun reaches a spot, with soft edges.
static float sunlight(float3 world, constant Light &light, depth2d<float> shadows) {
    constexpr sampler near(filter::nearest, address::clamp_to_edge);
    float4 p = light.shadow * float4(world, 1);
    float2 at = float2(p.x * 0.5 + 0.5, 0.5 - p.y * 0.5);
    if (any(at < 0.002) || any(at > 0.998)) return 1;
    float size = shadows.get_width(), depth = p.z - 0.0006, sum = 0;
    float2 texel = at * size - 0.5, base = floor(texel), f = texel - base;
    // A 3 by 3 blur, read four at a time.
    for (int y = -1; y <= 1; y += 2) {
        for (int x = -1; x <= 1; x += 2) {
            float4 open = step(depth, shadows.gather(near, (base + float2(x, y) + 1) / size));
            float2 wx = x < 0 ? float2(1 - f.x, 1) : float2(1, f.x);
            float2 wy = y < 0 ? float2(1 - f.y, 1) : float2(1, f.y);
            sum += dot(open, float4(wx.x * wy.y, wx.y * wy.y, wx.y * wy.x, wx.x * wy.x));
        }
    }
    return sum / 9;
}

static float3 shine(float3 tint, float3 normal, float3 world, float glow, constant Light &light, depth2d<float> shadows) {
    float3 n = normalize(normal);
    float facing = max(dot(n, light.way.xyz), 0.0);
    float3 sum = mix(light.below.rgb, light.sky.rgb, n.y * 0.5 + 0.5);
    if (facing > 0) sum += light.sun.rgb * facing * sunlight(world + n * 0.9, light, shadows);
    // Moonlight catches even dark hair and coats, so a night crowd stands out from the ground.
    float3 moonlight = light.sky.rgb * light.sky.a * (0.012 + 0.05 * max(n.y, 0.0));
    return tint * (sum + float3(1, 0.72, 0.38) * glow) + moonlight;
}

fragment float4 litFragment(Lit in [[stage_in]], constant Light &light [[buffer(2)]], depth2d<float> shadows [[texture(0)]]) {
    if (in.lit < 0.5) return float4(in.tint, 1);
    return float4(shine(in.tint, in.normal, in.world, in.glow, light, shadows), 1);
}

vertex Lit groundVertex(uint v [[vertex_id]], constant Light &light [[buffer(2)]]) {
    Lit out;
    out.world = float3((v & 1 ? 1 : -1) * 6000.0, -0.3, (v & 2 ? 1 : -1) * 6000.0);
    out.normal = float3(0, 1, 0);
    out.tint = light.ground.rgb;
    out.glow = 0;
    out.lit = 1;
    out.position = light.view * float4(out.world, 1);
    return out;
}

/// The ground keeps its own color, so it can meet the rest of the screen without a seam.
fragment float4 groundFragment(Lit in [[stage_in]], constant Light &light [[buffer(2)]], depth2d<float> shadows [[texture(0)]]) {
    float dark = (1 - sunlight(in.world + float3(0, 1.2, 0), light, shadows)) * light.shade.w;
    float3 mixed = mix(pow(light.ground.rgb, 1 / 2.2), pow(light.shade.rgb, 1 / 2.2), dark);
    return float4(dark > 0.001 ? pow(mixed, 2.2) : light.ground.rgb, 1);
}

vertex Pictured pictureVertex(uint v [[vertex_id]], constant float4x4 &model [[buffer(0)]], constant Light &light [[buffer(2)]]) {
    Pictured out;
    out.at = float2(v & 1, v >> 1);
    out.world = (model * float4(out.at.x - 0.5, 0, out.at.y - 0.5, 1)).xyz;
    out.position = light.view * float4(out.world, 1);
    return out;
}

/// `plain` pictures, such as speech bubbles, are not lit.
fragment float4 pictureFragment(Pictured in [[stage_in]], constant float &plain [[buffer(0)]], constant Light &light [[buffer(2)]],
                                depth2d<float> shadows [[texture(0)]], texture2d<float> picture [[texture(1)]]) {
    constexpr sampler soft(filter::linear, mip_filter::linear, max_anisotropy(4));
    float4 color = picture.sample(soft, in.at);
    if (plain > 0.5) return color;
    return float4(shine(color.rgb / max(color.a, 0.001), float3(0, 1, 0), in.world, 0, light, shadows) * color.a, color.a);
}

/// A pool of lamplight on the ground.
fragment float4 poolFragment(Pictured in [[stage_in]], constant float &on [[buffer(0)]]) {
    float d = max(0.0, 1 - length(in.at * 2 - 1));
    float grain = fract(sin(dot(in.position.xy, float2(12.9898, 78.233))) * 43758.5453) - 0.5;
    return float4(float3(0.8, 0.2, 0.06) * pow(d, 3.2) * on + grain / 400 * step(0.002, d) * on, 0);
}
"""#

#include <metal_stdlib>
using namespace metal;
#include "Shared.h"
#include "Look.h"
#include "Rig.h"

// MARK: helpers

static Sky skyOf(constant FrameInfo &f) {
    Sky s;
    s.top = f.skyTop.rgb;
    s.horizon = f.skyHorizon.rgb;
    s.ground = f.skyGround.rgb;
    s.sun = f.sun.rgb * f.sun.w;
    s.toSun = f.toSun.xyz;
    s.clouds = f.skyTop.w;
    s.night = f.toSun.w;
    s.seed = f.skyHorizon.w;
    return s;
}

/// The whole sky as a flat map, so shiny things can reflect it cheaply.
static float2 mapSky(float3 d) {
    return float2(atan2(d.x, -d.z) * 0.15915 + 0.5, acos(clamp(d.y, -1.0, 1.0)) * 0.31831);
}

constexpr sampler smoothly(filter::linear, mip_filter::linear, s_address::repeat, t_address::clamp_to_edge);
constexpr sampler clampLinear(filter::linear, address::clamp_to_edge);
constexpr sampler shadowSampler(filter::linear, address::clamp_to_edge, compare_func::less_equal);

static float3 mirrored(texture2d<float> sky, float3 d, float rough) {
    return sky.sample(smoothly, mapSky(d), level(rough * 6.0)).rgb;
}

static float sunReach(depth2d<float> shadows, float4 s) {
    float3 p = s.xyz;
    if (any(p.xy < 0.005) || any(p.xy > 0.995) || p.z > 1.0) { return 1.0; }
    float2 t = 1.0 / float2(shadows.get_width(), shadows.get_height());
    float sum = 0.0;
    sum += shadows.sample_compare(shadowSampler, p.xy + t * float2(-0.8, -0.4), p.z);
    sum += shadows.sample_compare(shadowSampler, p.xy + t * float2(0.5, -0.9), p.z);
    sum += shadows.sample_compare(shadowSampler, p.xy + t * float2(0.9, 0.5), p.z);
    sum += shadows.sample_compare(shadowSampler, p.xy + t * float2(-0.4, 0.9), p.z);
    float2 edge = min(p.xy, 1.0 - p.xy);
    return mix(1.0, sum * 0.25, smoothstep(0.005, 0.06, min(edge.x, edge.y)));
}

/// Street lamps, muzzle flashes and explosions.
static float3 lampLight(constant FrameInfo &f, float3 p, float3 n) {
    float3 sum = 0.0;
    for (int i = 0; i < 4; i++) {
        float4 a = f.lights[i * 2];
        float3 d = a.xyz - p;
        float l2 = dot(d, d), fall = saturate(1.0 - l2 / (a.w * a.w));
        sum += f.lights[i * 2 + 1].rgb * (fall * fall * saturate(dot(n, d) / sqrt(l2 + 0.01) * 0.7 + 0.3));
    }
    if (f.toSun.w > 0.0) {
        // Lamps stand every 24 metres on both sides and light the road from 6 metres up.
        float z = (fract((p.z - f.above.w) / 24.0) - 0.5) * 24.0;
        float2 reach = float2(z, abs(p.x) - 3.2);
        sum += f.toSun.w * float3(1.0, 0.72, 0.40) * 2.1 * exp(-dot(reach, reach) * 0.055) * saturate(n.y * 0.6 + 0.4);
    }
    return sum;
}

static float3 inFog(constant FrameInfo &f, float3 c, float3 p) {
    float3 d = p - f.eye.xyz;
    float l = length(d);
    // The air is clear around the squad, so droids stay sharp while they matter.
    float amount = 1.0 - exp(-pow(max(l - 26.0, 0.0) * f.skyGround.w, 1.5));
    float near = pow(saturate(dot(d / l, f.toSun.xyz)), 8.0);
    return mix(c, f.skyHorizon.rgb + f.sun.rgb * f.sun.w * near * 0.15, amount);
}

// MARK: models

struct ModelOut {
    float4 position [[position]];
    float3 world;
    float3 normal;
    float3 local;
    float3 localNormal;
    float4 shadow;
    half4 color;
    half4 surface;          // metal, rough, glow, flash
    float pattern [[flat]];
    float grain [[flat]];
    float2 wear [[flat]];   // frost, crumble
};

static Posed placed(Corner c, Instance i, Joints j, float time) {
    Posed o = pose(float3(c.x, c.y, c.z), float3(c.nx, c.ny, c.nz) / 127.0, c.limb, float2(c.pivotY, c.pivotZ), j.joints, j.more, i.pose.y, i.pose.z, i.pose.w, time);
    o.p.y *= i.tip.w;
    o.p = turnX(o.p, 0.0, 0.0, i.tip.x);
    o.n = turnX(o.n, 0.0, 0.0, i.tip.x);
    float c2 = cos(i.tip.y), s2 = sin(i.tip.y);
    o.p = float3(o.p.x * c2 - o.p.y * s2, o.p.x * s2 + o.p.y * c2, o.p.z);
    o.n = float3(o.n.x * c2 - o.n.y * s2, o.n.x * s2 + o.n.y * c2, o.n.z);
    o.p = turnY(o.p * i.place.w, i.pose.x) + i.place.xyz;
    o.n = turnY(o.n, i.pose.x);
    return o;
}

vertex ModelOut modelVertex(uint v [[vertex_id]], uint n [[instance_id]],
                            const device Corner *corners [[buffer(0)]], const device Instance *instances [[buffer(1)]],
                            constant Joints &joints [[buffer(2)]], constant FrameInfo &f [[buffer(3)]]) {
    Corner c = corners[v];
    Instance i = instances[n];
    Posed o = placed(c, i, joints, f.eye.w);
    ModelOut r;
    r.position = f.toScreen * float4(o.p, 1.0);
    r.world = o.p;
    r.normal = o.n;
    r.local = float3(c.x, c.y, c.z);
    r.localNormal = float3(c.nx, c.ny, c.nz) / 127.0;
    r.shadow = f.toShadow * float4(o.p + o.n * 0.03, 1.0);
    float3 color = float3(c.r, c.g, c.b) / 255.0;
    color *= color;
    if (c.mask == 1) { color *= i.tint.rgb; } else if (c.mask == 2) { color = i.skin.rgb; }
    r.color = half4(half3(color), 1.0);
    r.surface = half4(half(c.metal) / 255.0h, half(c.rough) / 255.0h, half(c.glow) / 255.0h, half(i.tint.w));
    r.pattern = float(c.pattern);
    r.grain = joints.more.w;
    r.wear = float2(i.skin.w, i.tip.z);
    return r;
}

fragment float4 modelFragment(ModelOut in [[stage_in]], constant FrameInfo &f [[buffer(0)]],
                              texture2d<float> sky [[texture(0)]], depth2d<float> shadows [[texture(1)]]) {
    if (in.wear.y > 0.0) {
        // A wreck falls apart into holes.
        float h = noise2(in.local.xy * 9.0 + in.local.z * 7.0);
        if (h < in.wear.y) { discard_fragment(); }
    }
    float3 n = normalize(in.normal), v = f.eye.xyz - in.world;
    float away = length(v);
    v /= away;
    Surface s;
    s.color = float3(in.color.rgb);
    s.metal = in.surface.x;
    s.rough = in.surface.y;
    s.glow = in.surface.z;
    // Fine detail fades out before it gets smaller than a pixel.
    float near = saturate(2.2 - length(fwidth(in.local)) * in.grain * 85.0);
    if (near > 0.0 || in.pattern > 1.5) { s = detail(s, in.pattern, in.local * in.grain, normalize(in.localNormal), f.eye.w, near); }
    s.color = mix(s.color, float3(0.62, 0.86, 1.0), in.wear.x * 0.75);
    s.rough = mix(s.rough, 0.12, in.wear.x * 0.7);

    float lit = sunReach(shadows, in.shadow);
    float3 c = sunlight(s, n, v, f.toSun.xyz, f.sun.rgb, lit);
    c += skylight(s, n, v, f.above.rgb, f.below.rgb, mirrored(sky, reflect(-v, n), s.rough)) * mix(0.62, 1.0, lit);
    c += (s.color * (1.0 - s.metal * 0.6)) * lampLight(f, in.world, n) * 0.4;
    // A thin bright edge keeps shapes readable in a crowd.
    c += pow(1.0 - saturate(dot(n, v)), 4.0) * 0.30 * f.skyHorizon.rgb * (0.4 + 0.6 * n.y);
    // A flash below zero dims windows by day.
    c += s.color * s.glow * (2.4 + 1.4 * f.toSun.w) * (1.0 + min(in.surface.w, 0.0h));
    float flash = max(float(in.surface.w), 0.0);
    c += float3(1.0, 0.86, 0.66) * flash * flash * 1.5;
    if (in.wear.y > 0.0) { c += float3(1.0, 0.36, 0.06) * 3.0 * smoothstep(0.10, 0.0, noise2(in.local.xy * 9.0 + in.local.z * 7.0) - in.wear.y); }
    return float4(inFog(f, c, in.world), 1.0);
}

struct ShadowOut { float4 position [[position]]; };

vertex ShadowOut shadowVertex(uint v [[vertex_id]], uint n [[instance_id]],
                              const device Corner *corners [[buffer(0)]], const device Instance *instances [[buffer(1)]],
                              constant Joints &joints [[buffer(2)]], constant FrameInfo &f [[buffer(3)]]) {
    Posed o = placed(corners[v], instances[n], joints, f.eye.w);
    float4 p = f.toShadow * float4(o.p, 1.0);
    ShadowOut r;
    r.position = float4(p.x * 2.0 - 1.0, 1.0 - p.y * 2.0, p.z, 1.0);
    return r;
}

// MARK: the road and what is under the bridge

struct GroundOut {
    float4 position [[position]];
    float3 world;
    float4 shadow;
};

vertex GroundOut groundVertex(uint v [[vertex_id]], constant float4 *shape [[buffer(0)]], constant FrameInfo &f [[buffer(3)]]) {
    // shape: left, right, near z, far z / height
    float4 s = shape[0];
    float2 q = float2(v & 1, v >> 1);
    float3 p = float3(mix(s.x, s.y, q.x), shape[1].x, mix(s.z, s.w, q.y));
    GroundOut r;
    r.world = p;
    r.position = f.toScreen * float4(p, 1.0);
    r.shadow = f.toShadow * float4(p, 1.0);
    return r;
}

fragment float4 deckFragment(GroundOut in [[stage_in]], constant FrameInfo &f [[buffer(0)]],
                             texture2d<float> sky [[texture(0)]], depth2d<float> shadows [[texture(1)]]) {
    float time = f.eye.w;
    int zone = int(f.below.w + 0.5);
    float2 p = float2(in.world.x, in.world.z - f.above.w);
    float inside = min(in.world.x - f.deck.w, f.water.w - in.world.x);
    float ragged = (noise2(p * 2.3) - 0.5) * 0.5 + (noise2(p * 7.0) - 0.5) * 0.16;
    bool isBroken = f.deck.w > -4.0 || f.water.w < 4.0;
    if (isBroken && inside + ragged < -0.15 && abs(in.world.x) < 4.8) { discard_fragment(); }

    float3 v = f.eye.xyz - in.world;
    float away = length(v);
    v /= away;
    float near = saturate(1.6 - away / 46.0);
    Surface s;
    s.color = f.deck.rgb;
    s.metal = 0.0;
    s.rough = 0.82;
    s.glow = 0.0;
    float3 light = 0.0;
    float3 n = float3(0.0, 1.0, 0.0);

    float grime = fog2(p * 0.55), grain = noise2(p * 24.0);
    s.color *= 0.80 + 0.34 * grime;
    s.color *= 1.0 + near * (grain - 0.5) * 0.16;

    if (zone == 2) {
        // Steel plates with a tread.
        float d = seam(p, float2(2.025, 3.0));
        s.color = mix(s.color * 0.62, s.color * float3(0.55, 0.50, 0.48), 0.5);
        s.metal = 0.75;
        s.rough = 0.42 + 0.25 * grime;
        s.color *= 1.0 - (1.0 - smoothstep(0.012, 0.03, d)) * 0.8;
        float2 t = fract(float2(p.x + p.y, p.x - p.y) * 2.6) - 0.5;
        float bump = (1.0 - smoothstep(0.05, 0.11, abs(t.x))) * step(abs(t.y), 0.34);
        n = normalize(float3(bump * near * 0.35 * sign(t.x), 1.0, bump * near * 0.2));
    } else if (zone == 3) {
        // Dark glass with lines of light under it.
        s.color = mix(float3(0.030, 0.022, 0.050), s.color * 0.22, 0.45);
        s.rough = 0.16 + 0.22 * grime;
        float2 cell = float2(1.35, 2.7);
        float d = seam(p, cell);
        float pulse = smoothstep(0.80, 1.0, sin(p.y * 0.35 + time * 2.4 + hash1(floor(p / cell)) * 6.3) * 0.5 + 0.5);
        light += mix(float3(0.10, 0.65, 1.0), float3(1.0, 0.22, 0.72), step(0.5, hash1(floor(p / cell) + 2.0))) * (1.0 - smoothstep(0.012, 0.035, d)) * (0.25 + 1.3 * pulse);
    } else if (zone == 5) {
        // Black stone with fire in the cracks.
        s.color = s.color * 0.16;
        s.rough = 0.35 + 0.4 * grime;
        float c1 = 1.0 - smoothstep(0.0, 0.022, abs(fog2(p * 0.9 + 4.0) - 0.47));
        light += float3(1.0, 0.22, 0.04) * c1 * (0.42 + 0.34 * sin(time * 1.5 + grime * 20.0));
        float d = seam(p, float2(1.35, 1.35));
        s.color *= 1.0 - (1.0 - smoothstep(0.010, 0.024, d)) * 0.7;
    } else {
        // Concrete or tarmac.
        if (zone == 4) { s.color *= 0.42; } else if (zone == 1) { s.color = mix(s.color * float3(0.44, 0.40, 0.37), float3(0.56, 0.38, 0.22), smoothstep(0.42, 0.70, grime) * 0.55); } else { s.color *= float3(0.40, 0.42, 0.45); }
        float crack = 1.0 - smoothstep(0.0, 0.008, abs(fog2(p * 0.8 + 9.0) - 0.5));
        s.color *= 1.0 - near * crack * 0.45;
        float joint = abs(fract(p.y / 12.0) - 0.5) * 12.0;
        s.color *= 1.0 - (1.0 - smoothstep(0.05, 0.09, 6.0 - joint)) * 0.6;
    }

    if (zone != 3) {
        // Paint: two dashed lines and a solid edge.
        float wear = smoothstep(0.30, 0.52, noise2(p * 5.0) * 0.6 + grime * 0.6);
        float dash = step(fract(p.y / 6.0), 0.52) * (1.0 - smoothstep(0.055, 0.075, abs(abs(p.x) - 1.35)));
        float edge = 1.0 - smoothstep(0.06, 0.08, abs(abs(p.x) - 3.86));
        float3 paint = zone == 5 ? float3(1.0, 0.42, 0.18) : float3(0.92, 0.90, 0.84);
        s.color = mix(s.color, paint, dash * wear * 0.85);
        s.color = mix(s.color, float3(0.95, 0.58, 0.10), edge * wear * 0.9);
        s.metal *= 1.0 - max(dash, edge);
    }

    float wet = f.up.w;
    if (wet > 0.0) {
        // Puddles with rings from the rain.
        float pool = smoothstep(0.42, 0.60, fog2(p * 0.42 + 2.0));
        float2 id = floor(p * 2.4), q = fract(p * 2.4) - 0.5;
        float age = fract(time * 1.3 + hash1(id) * 7.0);
        float r = length(q) - age * 0.5;
        float ring = exp(-r * r * 900.0) * (1.0 - age) * near;
        n = normalize(n + float3(q.x, 0.0, q.y) * ring * 2.2);
        s.rough = mix(s.rough, 0.06, pool * wet);
        s.color *= 1.0 - 0.38 * wet;
    }

    float lit = sunReach(shadows, in.shadow);
    float3 c = sunlight(s, n, v, f.toSun.xyz, f.sun.rgb, lit);
    c += skylight(s, n, v, f.above.rgb, f.below.rgb, mirrored(sky, reflect(-v, n), s.rough)) * mix(0.68, 1.0, lit);
    c += s.color * lampLight(f, in.world, n) * 0.62;
    c += light * (1.4 + 1.2 * f.toSun.w);
    // Glow along the broken edge.
    if (isBroken) { c += float3(1.0, 0.30, 0.06) * 2.2 * smoothstep(0.35, -0.1, inside + ragged) * step(abs(in.world.x), 4.8); }
    return float4(inFog(f, c, in.world), 1.0);
}

fragment float4 depthsFragment(GroundOut in [[stage_in]], constant FrameInfo &f [[buffer(0)]], texture2d<float> sky [[texture(0)]]) {
    float time = f.eye.w;
    int zone = int(f.below.w + 0.5);
    float2 p = float2(in.world.x, in.world.z - f.above.w * 0.999);
    float3 v = normalize(f.eye.xyz - in.world), c;
    float away = length(f.eye.xyz - in.world), near = saturate(1.5 - away / 90.0);
    if (zone == 0 || zone == 4) {
        // Water.
        float2 a = p * 0.16 + float2(time * 0.10, time * 0.06), b = p * 0.37 - float2(time * 0.08, -time * 0.05);
        float e = 0.25;
        float h = noise2(a) + 0.5 * noise2(b), hx = noise2(a + float2(e, 0.0)) + 0.5 * noise2(b + float2(e, 0.0)), hz = noise2(a + float2(0.0, e)) + 0.5 * noise2(b + float2(0.0, e));
        float strength = (zone == 4 ? 0.85 : 0.5) * (0.25 + 0.75 * near);
        float3 n = normalize(float3((h - hx) * strength, 1.0, (h - hz) * strength));
        float fresnel = 0.03 + 0.97 * pow(1.0 - saturate(dot(n, v)), 5.0);
        float3 r = reflect(-v, n);
        r.y = abs(r.y);
        c = mix(f.water.rgb * (0.55 + 0.5 * h) * f.above.rgb, mirrored(sky, r, 0.12), fresnel * 0.9);
        c += f.sun.rgb * pow(saturate(dot(r, f.toSun.xyz)), 320.0) * 5.0;
        c += smoothstep(1.02, 1.22, h) * near * 0.24 * f.above.rgb;
    } else if (zone == 5) {
        // Lava.
        float h = fog2(p * 0.10 + float2(time * 0.02, 0.0)), k = fog2(p * 0.24 - time * 0.03 + h * 2.0);
        float hot = smoothstep(0.42, 0.62, k);
        c = mix(float3(0.030, 0.010, 0.012), float3(1.0, 0.20, 0.03) * 1.15, hot * hot);
    } else if (zone == 3) {
        // A city far below.
        float2 cell = float2(4.0, 5.0), id = floor(p / cell), q = fract(p / cell);
        float road = step(0.80, max(q.x, q.y));
        float lamp1 = step(0.62, hash1(floor(p * 1.6))) * (1.0 - road);
        c = f.water.rgb * 0.30 * (0.5 + 0.7 * hash1(id)) * f.above.rgb;
        c += near * (lamp1 * mix(float3(0.2, 0.7, 1.0), float3(1.0, 0.3, 0.7), step(0.5, hash1(id))) * 0.35 + road * float3(1.0, 0.55, 0.25) * 0.5 * step(0.7, noise2(float2(p.x + p.y, time * 2.0) * 0.8)));
    } else {
        // Sand or cinders.
        float h = fog2(p * 0.07), k = noise2(float2(p.x * 0.5 + h * 9.0, p.y * 0.16) * 2.0);
        c = f.water.rgb * (0.66 + 0.42 * h + 0.14 * k) * (f.above.rgb * 0.45 + f.sun.rgb * 0.24);
        if (zone == 2) { c += float3(1.0, 0.34, 0.06) * smoothstep(0.62, 0.72, fog2(p * 0.16 + 5.0)) * 1.3; }
    }
    // The far edge melts into the sky, so there is no hard line.
    c = inFog(f, c, in.world);
    return float4(mix(c, f.skyHorizon.rgb, smoothstep(95.0, 225.0, away)), 1.0);
}

// MARK: sky

struct SkyOut {
    float4 position [[position]];
    float2 at;
};

vertex SkyOut fullVertex(uint v [[vertex_id]]) {
    float2 q = float2((v << 1) & 2, v & 2);
    SkyOut r;
    r.position = float4(q * 2.0 - 1.0, 1.0, 1.0);
    r.at = float2(q.x, 1.0 - q.y);
    return r;
}

fragment float4 skyFragment(SkyOut in [[stage_in]], constant FrameInfo &f [[buffer(0)]], constant float2 &tangent [[buffer(1)]]) {
    float2 q = float2(in.at.x * 2.0 - 1.0, 1.0 - in.at.y * 2.0) * tangent;
    float3 d = normalize(f.forward.xyz + f.right.xyz * q.x + f.up.xyz * q.y);
    return float4(skyColor(d, skyOf(f)), 1.0);
}

/// Draws the map of the sky that reflections use.
fragment float4 skyMapFragment(SkyOut in [[stage_in]], constant FrameInfo &f [[buffer(0)]]) {
    float a = (in.at.x - 0.5) * 6.28319, b = in.at.y * 3.14159;
    float3 d = float3(sin(a) * sin(b), cos(b), -cos(a) * sin(b));
    return float4(min(skyColor(d, skyOf(f)), 8.0), 1.0);
}

// MARK: lines, spots and panels

struct StreakOut {
    float4 position [[position]];
    float2 at;
    half4 color;
    half fade;
};

vertex StreakOut streakVertex(uint v [[vertex_id]], uint n [[instance_id]], const device Streak *streaks [[buffer(0)]], constant FrameInfo &f [[buffer(3)]]) {
    Streak s = streaks[n];
    float2 q = float2((v & 1) ? 1.0 : -1.0, float(v >> 1));
    float3 d = s.to.xyz - s.from.xyz;
    float l = max(length(d), 0.0001);
    float3 p = mix(s.from.xyz, s.to.xyz, q.y) + d / l * (q.y * 2.0 - 1.0) * s.from.w;
    float3 side = normalize(cross(d / l, f.eye.xyz - p));
    // Never thinner than a pixel and a half, or it would sparkle.
    float away = length(f.eye.xyz - p), thin = 1.5 * away / f.right.w;
    float w = max(s.from.w, thin);
    p += side * q.x * w * 1.6;
    StreakOut r;
    r.position = f.toScreen * float4(p, 1.0);
    r.at = float2(q.x * 1.6, q.y);
    r.color = half4(half3(s.color.rgb), half(s.color.w * min(1.0, s.from.w / thin * 1.6)));
    r.fade = half(s.to.w);
    return r;
}

fragment float4 streakFragment(StreakOut in [[stage_in]]) {
    float x = abs(in.at.x), core = 1.0 - smoothstep(0.25, 0.55, x), halo = exp(-x * x * 2.4);
    float along = mix(1.0, in.at.y * in.at.y, float(in.fade));
    float3 c = float3(in.color.rgb) * (halo * 1.3 + core * 2.6) + core * 1.1;
    // Part of it covers what is behind, so shots also show up against a bright road.
    return float4(c, halo * 0.35 + core * 0.55) * along * float(in.color.a);
}

struct SpotOut {
    float4 position [[position]];
    float2 at;
    half4 color;
};

vertex SpotOut spotVertex(uint v [[vertex_id]], uint n [[instance_id]], const device Spot *spots [[buffer(0)]], constant FrameInfo &f [[buffer(3)]]) {
    Spot s = spots[n];
    float2 q = float2((v & 1) ? 1.0 : -1.0, (v >> 1) ? 1.0 : -1.0);
    float3 p = s.place.xyz + (f.right.xyz * q.x + f.up.xyz * q.y) * s.place.w;
    SpotOut r;
    r.position = f.toScreen * float4(p, 1.0);
    r.at = q;
    r.color = half4(s.color);
    return r;
}

fragment half4 spotFragment(SpotOut in [[stage_in]]) {
    float d = dot(in.at, in.at);
    if (d > 1.0) { discard_fragment(); }
    float soft = (1.0 - d);
    return in.color * half(soft * soft);
}

/// Rain, embers or dust around the camera. Everything about a drop comes from its number.
vertex StreakOut weatherVertex(uint v [[vertex_id]], uint n [[instance_id]], constant float4 &kind [[buffer(0)]], constant FrameInfo &f [[buffer(3)]]) {
    float2 q = float2((v & 1) ? 1.0 : -1.0, float(v >> 1));
    float a = hash1(float2(n, 1.0)), b = hash1(float2(n, 2.0)), c = hash1(float2(n, 3.0)), time = f.eye.w;
    float3 p, d;
    float w, strength;
    float3 color;
    if (kind.x < 0.5) {
        p = float3((a - 0.5) * 26.0, 13.0 - fract(b + time * (1.5 + c * 0.4)) * 14.0, 9.0 - fract(c * 7.3 + f.above.w * 0.02) * 46.0);
        d = float3(0.05, -1.0, 0.12) * 0.55;
        w = 0.007; strength = 0.22; color = float3(0.65, 0.85, 0.95);
    } else {
        float t = fract(b + time * (0.05 + c * 0.05));
        p = float3((a - 0.5) * 22.0 + sin(time * 0.8 + n) * 0.5, -2.0 + t * 15.0, 8.0 - fract(c * 7.3 + f.above.w * 0.03) * 44.0);
        d = float3(0.0, 0.04, 0.0);
        w = 0.022 + 0.02 * a; strength = sin(t * 3.14159) * kind.w; color = kind.x < 1.5 ? float3(1.0, 0.42, 0.10) : float3(1.0, 0.86, 0.66);
    }
    float3 at = p + d * q.y;
    float3 side = normalize(cross(normalize(d), f.eye.xyz - at));
    float away = length(f.eye.xyz - at), thin = 1.2 * away / f.right.w;
    float ww = max(w, thin);
    StreakOut r;
    r.position = f.toScreen * float4(at + side * q.x * ww * 1.6 + (kind.x < 0.5 ? 0.0 : f.up.xyz * (q.y * 2.0 - 1.0) * ww * 1.6), 1.0);
    r.at = float2(q.x * 1.6, 1.0);
    r.color = half4(half3(color), half(strength * min(1.0, w / thin * 1.6)));
    r.fade = 0.0h;
    return r;
}

struct PanelOut {
    float4 position [[position]];
    float2 at;
    float2 uv;
    float4 color [[flat]];
    float3 numbers [[flat]];
    float2 size [[flat]];
    float away;
};

vertex PanelOut panelVertex(uint v [[vertex_id]], uint n [[instance_id]], const device Panel *panels [[buffer(0)]], constant FrameInfo &f [[buffer(3)]]) {
    Panel p = panels[n];
    float2 q = float2((v & 1) ? 1.0 : -1.0, (v >> 1) ? 1.0 : -1.0);
    float3 w = p.middle.xyz + p.across.xyz * q.x + p.along.xyz * q.y;
    PanelOut r;
    r.position = f.toScreen * float4(w, 1.0);
    r.at = q;
    r.uv = p.cut.xy + float2(q.x * 0.5 + 0.5, 0.5 - q.y * 0.5) * p.cut.zw;
    r.color = p.color;
    r.numbers = float3(p.middle.w, p.across.w, p.along.w);
    r.size = float2(length(p.across.xyz), length(p.along.xyz));
    r.away = length(w - f.eye.xyz);
    return r;
}

// Kinds of panel. Keep in step with PanelKind in Swift.
fragment float4 panelFragment(PanelOut in [[stage_in]], constant FrameInfo &f [[buffer(0)]], texture2d<float> letters [[texture(0)]]) {
    float time = f.eye.w;
    int kind = int(in.numbers.x + 0.5);
    float2 p = in.at * in.size;
    float4 c = in.color;
    if (kind == 0) {
        // A letter.
        float a = letters.sample(clampLinear, in.uv).r;
        a = smoothstep(0.5 - 0.5 * saturate(fwidth(a) * 1.4 + 0.02), 0.5 + 0.5 * saturate(fwidth(a) * 1.4 + 0.02), a) * c.a;
        return float4(c.rgb * a * (1.0 + in.numbers.y), a);
    }
    if (kind == 1) {
        // The soft shadow where something touches the road.
        float d = saturate(1.0 - dot(in.at, in.at));
        return float4(0.0, 0.0, 0.0, d * d * c.a);
    }
    if (kind == 2 || kind == 3) {
        // A danger area that fills up as its time runs out. y is how far along it is.
        float progress = saturate(in.numbers.y);
        float2 half1 = in.size;
        float edge = kind == 2 ? min(half1.x - abs(p.x), half1.y - abs(p.y)) : (1.0 - length(in.at)) * half1.x;
        if (edge < 0.0) { discard_fragment(); }
        float fill = kind == 2 ? step(in.at.y * 0.5 + 0.5, progress) : step(length(in.at), progress);
        float stripe = smoothstep(0.42, 0.58, abs(fract((p.x + p.y) * 0.9 - time * 0.9) - 0.5) * 2.0);
        float border = 1.0 - smoothstep(0.05, 0.10, edge);
        float beat = 0.75 + 0.25 * sin(time * (8.0 + progress * 18.0));
        float a = (0.16 + 0.20 * stripe + 0.30 * fill) * beat + border;
        a = saturate(a) * c.a;
        return float4(c.rgb * a * (1.0 + 1.6 * border + 0.5 * fill), a * 0.7);
    }
    if (kind == 4) {
        // A sign's glowing panel.
        float line = 0.88 + 0.12 * sin(p.y * 70.0 - time * 6.0);
        float2 d = in.size - abs(p);
        float border = 1.0 - smoothstep(0.02, 0.05, min(d.x, d.y));
        float shine = smoothstep(0.985, 1.0, sin(p.x * 0.8 + p.y * 1.6 - time * 1.7));
        float a = c.a * (0.90 + 0.1 * in.at.y) + border * 0.5;
        float3 rgb = c.rgb * (line * (0.72 + 0.14 * in.at.y) + border * 1.6 + shine * 0.5 + in.numbers.y * 1.2);
        return float4(rgb * a, saturate(a));
    }
    if (kind == 5) {
        // A ring that spreads out after a blast.
        float r = length(in.at), t = in.numbers.y;
        float ring = exp(-pow((r - t) * 9.0, 2.0)) * (1.0 - t);
        return float4(c.rgb * ring * 0.85, ring * 0.1);
    }
    if (kind == 6) {
        // A plain bar with round ends, for health. y is how full it is.
        float2 half1 = in.size;
        float2 q = float2(max(abs(p.x) - (half1.x - half1.y), 0.0), p.y);
        float d = half1.y - length(q);
        float a = smoothstep(0.0, 0.02, d);
        float full = step(in.at.x * 0.5 + 0.5, in.numbers.y);
        float3 rgb = mix(float3(0.02, 0.03, 0.04), c.rgb * 1.6, full * smoothstep(0.03, 0.05, d));
        return float4(rgb * a, a * mix(0.75, 1.0, full)) * c.a;
    }
    // The beam of a motion scan across the road.
    float sweep = exp(-pow((in.at.y - sin(time * 2.6)) * 7.0, 2.0));
    float a = c.a * (0.10 + 0.55 * sweep + 0.10 * step(0.94, fract(p.y * 1.4)) + 0.10 * step(0.94, fract(p.x * 1.4)));
    return float4(c.rgb * a * 1.5, a * 0.5);
}

// MARK: finishing the picture

fragment float4 shrinkFragment(SkyOut in [[stage_in]], texture2d<float> from [[texture(0)]], constant Finish &k [[buffer(0)]]) {
    float2 uv = in.at * k.used, t = k.texel;
    float3 a = from.sample(clampLinear, uv).rgb * 0.25;
    a += (from.sample(clampLinear, uv + t * float2(-1.0, -1.0)).rgb + from.sample(clampLinear, uv + t * float2(1.0, -1.0)).rgb
        + from.sample(clampLinear, uv + t * float2(-1.0, 1.0)).rgb + from.sample(clampLinear, uv + t * float2(1.0, 1.0)).rgb) * 0.1875;
    if (k.bloom > 0.0) {
        // First step: keep only what is brighter than paper.
        float top = max(a.r, max(a.g, a.b));
        a *= max(top - k.bloom, 0.0) / max(top, 0.001);
        a = min(a, 12.0);
    }
    return float4(a, 1.0);
}

fragment float4 growFragment(SkyOut in [[stage_in]], texture2d<float> from [[texture(0)]], constant Finish &k [[buffer(0)]]) {
    float2 uv = in.at, t = k.texel;
    float3 a = from.sample(clampLinear, uv).rgb * 4.0;
    a += (from.sample(clampLinear, uv + float2(t.x, 0.0)).rgb + from.sample(clampLinear, uv - float2(t.x, 0.0)).rgb
        + from.sample(clampLinear, uv + float2(0.0, t.y)).rgb + from.sample(clampLinear, uv - float2(0.0, t.y)).rgb) * 2.0;
    a += from.sample(clampLinear, uv + t).rgb + from.sample(clampLinear, uv - t).rgb
        + from.sample(clampLinear, uv + float2(t.x, -t.y)).rgb + from.sample(clampLinear, uv + float2(-t.x, t.y)).rgb;
    return float4(a / 16.0, 1.0);
}

fragment float4 finishFragment(SkyOut in [[stage_in]], texture2d<float> picture [[texture(0)]], texture2d<float> bloom [[texture(1)]], constant Finish &k [[buffer(0)]]) {
    float2 uv = min(in.at * k.used, k.used - k.texel * 0.75);
    float3 c = picture.sample(clampLinear, uv).rgb + bloom.sample(clampLinear, in.at).rgb * k.bloom;
    float2 q = in.at - 0.5;
    c *= 1.0 - dot(q, q) * k.shade;
    c = develop(c * 0.92);
    float grey = dot(c, float3(0.30, 0.59, 0.11));
    c = mix(float3(grey), c, 1.10);
    c *= mix(float3(1.0), float3(1.03, 1.0, 0.96), k.warmth);
    return float4(c * (1.0 - k.fade), 1.0);
}

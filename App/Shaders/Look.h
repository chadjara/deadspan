// The look of every surface: patterns, light and sky. Plain maths only, so the model
// preview page can turn this same file into WebGL code and show exactly what the game shows.
#ifndef LOOK_H
#define LOOK_H

// MARK: noise

static float hash1(float2 p) {
    float3 q = fract(float3(p.x, p.y, p.x) * 0.1031);
    q += dot(q, q.yzx + 33.33);
    return fract((q.x + q.y) * q.z);
}

static float noise2(float2 p) {
    float2 i = floor(p), f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash1(i), hash1(i + float2(1.0, 0.0)), f.x),
               mix(hash1(i + float2(0.0, 1.0)), hash1(i + float2(1.0, 1.0)), f.x), f.y);
}

static float fog2(float2 p) {
    float v = 0.0, a = 0.5;
    for (int i = 0; i < 5; i++) {
        v += a * noise2(p);
        p = float2(p.x * 1.6 - p.y * 1.2, p.x * 1.2 + p.y * 1.6) + 7.3;
        a *= 0.5;
    }
    return v;
}

// MARK: surfaces

struct Surface {
    float3 color;
    float metal;
    float rough;
    float glow;
};

/// Distance to the nearest line of a grid, 0 on the line.
static float seam(float2 p, float2 cell) {
    float2 q = abs(fract(p / cell) - 0.5) * cell;
    float2 d = cell * 0.5 - q;
    return min(d.x, d.y);
}

static float hexEdge(float2 p) {
    float2 s = float2(1.0, 1.7320508);
    float2 a = fract(p / s) * s - s * 0.5;
    float2 b = fract((p - s * 0.5) / s) * s - s * 0.5;
    float2 g = dot(a, a) < dot(b, b) ? a : b;
    g = abs(g);
    return 0.5 - max(dot(g, normalize(s)), g.x);
}

/// Circuit traces: long lines that step sideways, with current running along them.
static Surface traces(Surface s, float2 uv, float time, float near, float3 hue) {
    float row = floor(uv.y / 0.16), t = fract(uv.y / 0.16);
    float from = hash1(float2(row, 7.0)), to = hash1(float2(row + 1.0, 7.0));
    float u = uv.x + mix(from, to, clamp((t - 0.35) * 4.0, 0.0, 1.0)) * 0.16;
    float id = floor(u / 0.052), f = fract(u / 0.052) - 0.5;
    float h = hash1(float2(id, 21.0));
    float trace = (1.0 - smoothstep(0.05, 0.11, abs(f))) * step(0.42, h);
    float stop = fract(uv.y * 1.7 + h * 9.0);
    trace *= step(0.22, stop);
    float pad = (1.0 - smoothstep(0.20, 0.27, length(float2(f, (stop - 0.235) * 11.0)))) * step(0.42, h);
    float run = smoothstep(0.70, 1.0, sin(time * 2.6 - uv.y * 8.0 + h * 40.0) * 0.5 + 0.5);
    float light = near * max(trace * (0.25 + 0.75 * run), pad * 0.9);
    s.color = mix(s.color, hue, light);
    s.glow = max(s.glow, light * 0.6);
    return s;
}

/// Adds the fine detail that would cost too many triangles. `p` is the place on the model, `near` fades it out far away.
static Surface detail(Surface s, float pattern, float3 p, float3 n, float time, float near) {
    float3 a = abs(n);
    float2 uv = a.x > a.y && a.x > a.z ? p.zy : a.y > a.z ? p.xz : p.xy;

    if (pattern < 0.5) { return s; }
    if (pattern < 1.5) {
        // Armour plates of mixed sizes. Seams are dark with a light edge, and a few plates carry a slot.
        float2 cell = float2(0.38, 0.30);
        float row = floor(uv.y / cell.y);
        float2 q = float2(uv.x + hash1(float2(row, 3.0)) * 0.38, uv.y);
        float2 id = floor(q / cell);
        float pick = hash1(id + 5.0);
        if (pick < 0.30) { cell.x *= 0.5; } else if (pick < 0.55) { cell.y *= 0.5; } else if (pick < 0.68) { cell *= 0.5; }
        id = floor(q / cell) + 0.37;
        float d = seam(q, cell);
        float gap = 1.0 - smoothstep(0.0022, 0.0046, d);
        float edge = smoothstep(0.0046, 0.0070, d) * (1.0 - smoothstep(0.0070, 0.0140, d));
        float tone = hash1(id + 5.0);
        float2 f = (fract(q / cell) - 0.5) * cell;
        float slot = step(0.86, tone) * (1.0 - smoothstep(0.004, 0.006, abs(f.y))) * (1.0 - smoothstep(0.030, 0.033, abs(f.x)));
        slot = max(slot, step(0.93, hash1(id + 9.0)) * (1.0 - smoothstep(0.008, 0.010, length(f))));
        gap = max(gap, slot);
        s.color *= 1.0 - near * (gap * 0.74 + (tone - 0.5) * 0.13);
        s.color += near * edge * 0.05;
        s.rough = clamp(s.rough + near * (gap * 0.4 + (tone - 0.5) * 0.14), 0.05, 1.0);
        return s;
    }
    if (pattern < 2.5) {
        // Scratches, grime and rust.
        float n1 = fog2(uv * 7.0 + p.y * 2.0), n2 = noise2(uv * float2(60.0, 9.0));
        float rust = smoothstep(0.52, 0.70, n1) * (0.55 + 0.45 * noise2(uv * 34.0));
        s.color = mix(s.color, float3(0.20, 0.075, 0.03), rust * 0.85);
        s.color *= 0.86 + 0.22 * n2;
        s.metal = mix(s.metal, 0.1, rust);
        s.rough = mix(s.rough, 0.95, rust);
        return s;
    }
    if (pattern < 3.5) {
        // Cells of a hive, with light moving between them.
        float e = hexEdge(uv * 13.0);
        float gap = 1.0 - smoothstep(0.03, 0.08, e);
        float pulse = 0.5 + 0.5 * sin(time * 2.2 - p.y * 5.0 + noise2(uv * 4.0) * 6.0);
        s.color = mix(s.color, float3(0.55, 0.16, 1.0), near * gap * (0.25 + 0.75 * pulse));
        s.glow = max(s.glow, near * gap * (0.05 + 0.5 * pulse * pulse));
        s.rough = clamp(s.rough + gap * 0.3, 0.05, 1.0);
        return s;
    }
    if (pattern < 4.5) {
        return traces(s, uv, time, near, float3(1.0, 0.62, 0.16));
    }
    if (pattern < 5.5) {
        float stripe = smoothstep(0.47, 0.53, abs(fract((uv.x + uv.y) * 4.2) - 0.5) * 2.0);
        s.color = mix(s.color, float3(0.018, 0.018, 0.02), stripe);
        s.color *= 0.85 + 0.25 * noise2(uv * float2(40.0, 9.0));
        return s;
    }
    if (pattern < 6.5) {
        // Painted camouflage with panel seams on top.
        float2 q = floor(uv * 26.0) / 26.0;
        float c1 = noise2(q * 7.5 + 3.0), c2 = noise2(q * 9.5 + 19.0);
        s.color *= c1 > 0.58 ? 0.55 : c2 > 0.60 ? 1.38 : 1.0;
        float d = seam(uv, float2(0.27, 0.21));
        float gap = 1.0 - smoothstep(0.003, 0.0065, d);
        s.color *= 1.0 - near * gap * 0.7;
        s.rough = clamp(s.rough + gap * 0.3, 0.05, 1.0);
        return s;
    }
    if (pattern < 7.5) {
        // Server racks: rows of slots with blinking lights.
        float2 cell = float2(0.10, 0.042);
        float2 id = floor(uv / cell), f = fract(uv / cell);
        float slot = smoothstep(0.06, 0.12, f.y) * (1.0 - smoothstep(0.80, 0.88, f.y)) * smoothstep(0.02, 0.05, f.x) * (1.0 - smoothstep(0.95, 0.98, f.x));
        s.color = mix(s.color * 0.25, s.color, slot);
        float2 b = float2(fract(f.x * 5.0), f.y);
        float led = (1.0 - smoothstep(0.16, 0.26, length((b - 0.45) * float2(1.0, 0.9)))) * step(f.x, 0.6) * slot;
        float on = step(0.45, hash1(id * 3.1 + floor(f.x * 5.0) + floor(time * (1.0 + 5.0 * hash1(id + 8.0)))));
        float kind = hash1(id + floor(f.x * 5.0) * 7.0);
        float3 light = kind < 0.6 ? float3(0.2, 1.0, 0.75) : kind < 0.85 ? float3(0.25, 0.6, 1.0) : float3(1.0, 0.45, 0.1);
        s.color = mix(s.color, light, near * led * on);
        s.glow = max(s.glow, near * led * on * 0.85);
        return s;
    }
    if (pattern < 8.5) {
        // Sweeping scan lines, for screens and shields made of light.
        float line = 0.5 + 0.5 * sin(p.y * 90.0 - time * 9.0);
        float sweep = smoothstep(0.92, 1.0, sin(p.y * 3.0 - time * 3.2));
        s.glow *= 0.45 + 0.4 * line + 0.9 * sweep;
        return s;
    }
    if (pattern < 9.5) {
        return traces(s, uv, time, near, float3(0.10, 0.75, 1.0));
    }
    if (pattern < 10.5) {
        // Dark crust with something molten underneath.
        float n1 = fog2(uv * 3.2 + 4.0), n2 = fog2(uv * 6.5 + 17.0);
        float crack = 1.0 - smoothstep(0.0, 0.035, abs(n1 - 0.47));
        crack = max(crack, 0.6 * (1.0 - smoothstep(0.0, 0.022, abs(n2 - 0.50))));
        float heat = 0.55 + 0.45 * sin(time * 1.6 + n2 * 14.0);
        s.color = mix(s.color * (0.8 + 0.4 * n2), float3(1.0, 0.24 + 0.16 * heat, 0.03), near * crack);
        s.glow = max(s.glow, near * crack * (0.25 + 0.6 * heat));
        s.rough = mix(s.rough, 0.9, crack);
        return s;
    }
    // Broken picture: blocks that jump and flicker in red and cyan.
    float beat = floor(time * 7.0);
    float2 id = floor(uv * float2(5.0, 22.0) + float2(hash1(float2(floor(uv.y * 22.0), beat)) * 3.0, 0.0));
    float h = hash1(id + beat * 0.37);
    float on = step(0.86, h);
    float3 hue = h > 0.95 ? float3(1.0, 0.08, 0.16) : h > 0.90 ? float3(0.05, 0.85, 1.0) : float3(0.9, 0.95, 1.0);
    s.color = mix(s.color, hue, near * on);
    s.glow = max(s.glow, near * on * 0.7);
    return s;
}

// MARK: light

/// Sunlight on a surface, as the usual microfacet model. `lit` is 0 in shadow.
static float3 sunlight(Surface s, float3 n, float3 v, float3 l, float3 sun, float lit) {
    float nl = max(dot(n, l), 0.0);
    if (nl <= 0.0 || lit <= 0.0) { return float3(0.0, 0.0, 0.0); }
    float3 h = normalize(l + v);
    float nh = max(dot(n, h), 0.0), nv = max(dot(n, v), 0.0001), lh = max(dot(l, h), 0.0);
    float a = max(s.rough * s.rough, 0.02), a2 = a * a;
    float d = nh * nh * (a2 - 1.0) + 1.0;
    float shine = a2 / (3.14159 * d * d);
    float k = (s.rough + 1.0) * (s.rough + 1.0) * 0.125;
    float mask = 1.0 / ((nl * (1.0 - k) + k) * (nv * (1.0 - k) + k) * 4.0);
    float3 f0 = mix(float3(0.04, 0.04, 0.04), s.color, s.metal);
    float3 f = f0 + (1.0 - f0) * pow(1.0 - lh, 5.0);
    float3 diffuse = s.color * (1.0 - s.metal) * 0.31831;
    return (diffuse + min(shine * mask, 24.0) * f) * sun * nl * lit;
}

/// Light from the sky and ground around a surface. `mirror` is the sky in the mirror direction, blurred to match the roughness.
static float3 skylight(Surface s, float3 n, float3 v, float3 above, float3 below, float3 mirror) {
    float3 around = mix(below, above, n.y * 0.5 + 0.5);
    float nv = max(dot(n, v), 0.0);
    float3 f0 = mix(float3(0.04, 0.04, 0.04), s.color, s.metal);
    float smooth1 = 1.0 - s.rough;
    float3 f = f0 + (max(float3(smooth1, smooth1, smooth1), f0) - f0) * pow(1.0 - nv, 5.0);
    return s.color * (1.0 - s.metal) * around * 0.42 + mirror * f;
}

// MARK: sky

struct Sky {
    float3 top;
    float3 horizon;
    float3 ground;
    float3 sun;       // colour of the sun and the light near it
    float3 toSun;
    float clouds;     // 0 clear, 1 covered
    float night;      // 1 shows stars
    float seed;
};

static float3 skyColor(float3 d, Sky s) {
    float up = d.y;
    float3 c = mix(s.horizon, s.top, pow(clamp(up, 0.0, 1.0), 0.55));
    if (up < 0.0) { c = mix(s.horizon, s.ground, clamp(-up * 9.0, 0.0, 1.0)); }
    float near = max(dot(d, s.toSun), 0.0);
    c += s.sun * (pow(near, 7.0) * 0.16 + pow(near, 42.0) * 0.30);
    if (up > 0.0) {
        float2 uv = d.xz / (up + 0.16);
        float n = fog2(uv * 1.15 + s.seed);
        float cover = smoothstep(0.66 - s.clouds * 0.36, 0.86 - s.clouds * 0.20, n) * smoothstep(0.0, 0.14, up);
        float thick = fog2(uv * 1.15 + s.seed + s.toSun.xz * 0.22);
        float3 shade = mix(s.horizon * 1.06 + s.sun * 0.20, mix(s.horizon, s.top, 0.45) * 0.72, clamp((thick - 0.38) * 2.2, 0.0, 1.0));
        float2 g = d.xz / (up + 0.4) * 95.0;
        float star = step(0.9965, hash1(floor(g))) * (1.0 - smoothstep(0.1, 0.42, length(fract(g) - 0.5)));
        c += star * s.night * smoothstep(0.05, 0.4, up) * (0.4 + 1.2 * hash1(floor(g) + 3.0));
        c = mix(c, shade, cover * 0.9);
        c += s.sun * smoothstep(0.99925, 0.99965, near) * 14.0 * (1.0 - cover);
    }
    return c;
}

// MARK: picture

/// Keeps colour in bright areas while rolling them off like film does.
static float3 develop(float3 c) {
    c = max(c, float3(0.0, 0.0, 0.0));
    float3 a = c * (2.51 * c + 0.03), b = c * (2.43 * c + 0.59) + 0.14;
    return clamp(a / b, 0.0, 1.0);
}

#endif

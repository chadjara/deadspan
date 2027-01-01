// How the models move. The preview page uses this file too.
#ifndef RIG_H
#define RIG_H

struct Posed {
    float3 p;
    float3 n;
};

static float3 turnX(float3 p, float y, float z, float a) {
    float c = cos(a), s = sin(a), dy = p.y - y, dz = p.z - z;
    return float3(p.x, y + dy * c - dz * s, z + dy * s + dz * c);
}

static float3 turnY(float3 p, float a) {
    float c = cos(a), s = sin(a);
    return float3(p.x * c + p.z * s, p.y, p.z * c - p.x * s);
}

/// Poses one corner of a model. `joints` holds the hip and shoulder (y, z), `more` the neck (y, z) and how much the body bobs.
/// `swing` is how far the legs swing, and `raise` lifts the arms, both in radians.
static Posed pose(float3 p, float3 n, float limb, float2 pivot, float4 joints, float4 more, float phase, float swing, float raise, float time) {
    float3 o = float3(0.0, 0.0, 0.0);
    float stride = sin(phase);
    bool isLeg = limb > 0.5 && limb < 4.5;
    bool isArm = limb > 4.5 && limb < 8.5;
    if (isLeg) {
        float a = (limb < 1.5 || (limb > 2.5 && limb < 3.5)) ? phase : phase + 3.14159;
        if (limb > 2.5) {
            float knee = max(0.0, cos(a)) * swing * 1.25;
            p = turnX(p, pivot.x, pivot.y, knee);
            n = turnX(n, 0.0, 0.0, knee);
        }
        float hip = -sin(a) * swing;
        p = turnX(p, joints.x, joints.y, hip);
        n = turnX(n, 0.0, 0.0, hip);
    } else if (isArm) {
        float a = (limb < 5.5 || (limb > 6.5 && limb < 7.5)) ? phase : phase + 3.14159;
        if (limb > 6.5) {
            float elbow = -(0.5 + 0.5 * sin(a)) * swing * 0.5;
            p = turnX(p, pivot.x, pivot.y, elbow);
            n = turnX(n, 0.0, 0.0, elbow);
        }
        float lift = sin(a) * swing * 0.55 - raise;
        p = turnX(p, joints.z, joints.w, lift);
        n = turnX(n, 0.0, 0.0, lift);
    } else if (limb > 8.5 && limb < 9.5) {
        float nod = stride * 0.05 * more.z;
        p = turnX(p, more.x, more.y, nod);
        n = turnX(n, 0.0, 0.0, nod);
    } else if (limb > 9.5 && limb < 10.5) {
        // Turns like a wheel that faces forward.
        float a = time * 0.7, c = cos(a), s = sin(a), dy = p.y - pivot.x;
        p = float3(p.x * c - dy * s, pivot.x + p.x * s + dy * c, p.z);
        n = float3(n.x * c - n.y * s, n.x * s + n.y * c, n.z);
    } else if (limb > 10.5 && limb < 11.5) {
        // Turns around an upright axle.
        float a = time * 1.1;
        float3 q = turnY(float3(p.x, p.y, p.z - pivot.y), a);
        p = float3(q.x, q.y, q.z + pivot.y);
        n = turnY(n, a);
    } else if (limb > 11.5 && limb < 12.5) {
        float a = sin(time * 1.3 + p.y * 2.0) * 0.16;
        p = turnY(p, a) + float3(0.0, sin(time * 2.1 + p.y * 3.0) * 0.02 * more.z * 4.0, 0.0);
        n = turnY(n, a);
    } else if (limb > 12.5 && limb < 14.5) {
        float side = limb < 13.5 ? 1.0 : -1.0;
        float a = sin(time * 26.0 + phase) * 0.42 * side, c = cos(a), s = sin(a), dy = p.y - pivot.x;
        p = float3(p.x * c - dy * s, pivot.x + p.x * s + dy * c, p.z);
        n = float3(n.x * c - n.y * s, n.x * s + n.y * c, n.z);
    }
    if (!isLeg) {
        float sway = stride * 0.10 * swing;
        p = turnY(p, sway);
        n = turnY(n, sway);
    }
    p.y += abs(cos(phase)) * 0.055 * swing * more.z * joints.x;
    Posed r;
    r.p = p + o;
    r.n = n;
    return r;
}

#endif

// The memory layout that Swift and the shaders share.
#ifndef SHARED_H
#define SHARED_H

#include <simd/simd.h>

/// One corner of a model, 32 bytes, as written by Tools/models/build.js.
typedef struct {
    float x, y, z;
    signed char nx, ny, nz, pattern;
    unsigned char r, g, b, mask;
    unsigned char metal, rough, glow, limb;
    float pivotY, pivotZ;
} Corner;

/// The same for everything in a frame.
typedef struct {
    matrix_float4x4 toScreen;
    matrix_float4x4 toShadow;
    simd_float4 eye;        // xyz, w time
    simd_float4 toSun;      // xyz, w night
    simd_float4 sun;        // rgb, w how much colour the sky glow near the sun has
    simd_float4 skyTop;     // rgb, w clouds
    simd_float4 skyHorizon; // rgb, w seed
    simd_float4 skyGround;  // rgb, w fog per metre
    simd_float4 above;      // light from the sky, w how far the road has run
    simd_float4 below;      // light from the ground, w zone
    simd_float4 deck;       // rgb, w left edge of the road
    simd_float4 water;      // rgb, w right edge of the road
    simd_float4 right;      // the camera's right, w pixels per metre at 1 metre
    simd_float4 up;         // the camera's up, w rain
    simd_float4 forward;    // the camera's forward
    simd_float4 screen;     // width, height, 1/width, 1/height in pixels
    simd_float4 lights[8];  // pairs: xyz and reach, then rgb
} FrameInfo;

/// One copy of a model.
typedef struct {
    simd_float4 place;      // xyz, w size
    simd_float4 pose;       // yaw, step, swing, arm raise
    simd_float4 tint;       // rgb, w hit flash
    simd_float4 skin;       // rgb, w frost
    simd_float4 tip;        // pitch, roll, how far it has crumbled, squash
} Instance;

typedef struct {
    simd_float4 joints;
    simd_float4 more;
} Joints;

/// A glowing line between two points.
typedef struct {
    simd_float4 from;       // xyz, w width
    simd_float4 to;         // xyz, w fade toward the start, 0 to 1
    simd_float4 color;      // rgb, w strength
} Streak;

/// A soft round spot that faces the camera.
typedef struct {
    simd_float4 place;      // xyz, w size
    simd_float4 color;      // rgb already multiplied by alpha, w alpha
} Spot;

/// A flat picture in the world: paint on the road, a sign's panel, a shadow or a letter.
typedef struct {
    simd_float4 middle;     // xyz, w kind
    simd_float4 across;     // half its width as a vector, w a number for the kind
    simd_float4 along;      // half its height as a vector, w another number
    simd_float4 color;
    simd_float4 cut;        // where the letter is in the atlas: u, v, width, height
} Panel;

/// For drawing the finished picture.
typedef struct {
    simd_float2 used;       // the part of the texture that was drawn
    simd_float2 texel;
    float bloom;
    float shade;            // darkness at the corners
    float fade;             // 1 is black
    float warmth;
} Finish;

#endif

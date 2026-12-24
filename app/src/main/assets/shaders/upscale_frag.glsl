#version 300 es
precision mediump float;
precision highp int;

// Snapdragon Game Super Resolution 1 (github.com/SnapdragonStudios/snapdragon-gsr, sgsr/v1), adapted.
// Copyright (c) 2023-2025, Qualcomm Innovation Center, Inc. All rights reserved.
// SPDX-License-Identifier: BSD-3-Clause (full text in THIRD_PARTY_NOTICES)
//
// The last pass of a live frame when Settings › Performance's Sharper upscaling is on (core/viz/passes/UpscalePass):
// the finished picture, drawn at the render resolution, scaled to the window. A flat area takes the bilinear sample;
// where green, the channel nearest to brightness, shows an edge, a 12-texel Lanczos-like filter sharpens it.
// Changed from the original: the texels are named by index, so GL ES 3.0 reads the same ones with texelFetch, and
// MV_GATHER (GL ES 3.1, prepended by UpscalePass) reads them with textureGather as Qualcomm does.

in highp vec2 vUv;
out vec4 fragColor;

uniform mediump sampler2D uSrc;
uniform highp vec2 uStep;  // one texel of uSrc in uv

const float kEdgeThreshold = 8.0 / 255.0;
const float kEdgeSharpness = 2.0;
const float kMaxDelta = 23.0 / 255.0;

// The green of the four texels around the corner `at`, in textureGather's order: (-1, 0), (0, 0), (0, -1), (-1, -1).
#ifdef MV_GATHER
vec4 around(highp vec2 at) { return textureGather(uSrc, at * uStep, 1); }
vec2 rowBelow(highp vec2 at) { return around(at).wz; }
vec2 rowAbove(highp vec2 at) { return around(at).yx; }
#else
float green(ivec2 texel) { return texelFetch(uSrc, clamp(texel, ivec2(0), textureSize(uSrc, 0) - 1), 0).g; }
vec4 around(highp vec2 at) {
    ivec2 t = ivec2(at);
    return vec4(green(t + ivec2(-1, 0)), green(t), green(t + ivec2(0, -1)), green(t + ivec2(-1, -1)));
}
vec2 rowBelow(highp vec2 at) {
    ivec2 t = ivec2(at);
    return vec2(green(t + ivec2(-1, -1)), green(t + ivec2(0, -1)));
}
vec2 rowAbove(highp vec2 at) {
    ivec2 t = ivec2(at);
    return vec2(green(t), green(t + ivec2(-1, 0)));
}
#endif

float fastLanczos2(float x) {
    float wA = x - 4.0;
    float wB = x * wA - wA;
    wA *= wA;
    return wB * wA;
}

vec2 weightY(float dx, float dy, float c, float spread) {
    float x = (dx * dx + dy * dy) * 0.55 + clamp(abs(c) * spread, 0.0, 1.0);
    float w = fastLanczos2(x);
    return vec2(w, w * c);
}

void main() {
    vec3 color = textureLod(uSrc, vUv, 0.0).rgb;
    highp vec2 at = vUv / uStep + vec2(-0.5, 0.5);
    highp vec2 corner = floor(at);
    vec2 pl = at - corner;
    vec4 left = around(corner);
    float edge = abs(left.z - left.y) + abs(color.g - left.y) + abs(color.g - left.z);
    if (edge > kEdgeThreshold) {
        vec4 right = around(corner + vec2(2.0, 0.0));
        vec4 upDown = vec4(rowBelow(corner + vec2(1.0, -1.0)), rowAbove(corner + vec2(1.0, 1.0)));

        float mean = (left.y + left.z + right.x + right.w) * 0.25;
        left -= mean;
        right -= mean;
        upDown -= mean;
        float centre = color.g - mean;

        float sum = dot(abs(left) + abs(right) + abs(upDown), vec4(1.0));
        float spread = 2.181818 / max(sum, 0.001);

        vec2 y = weightY(pl.x, pl.y + 1.0, upDown.x, spread);
        y += weightY(pl.x - 1.0, pl.y + 1.0, upDown.y, spread);
        y += weightY(pl.x - 1.0, pl.y - 2.0, upDown.z, spread);
        y += weightY(pl.x, pl.y - 2.0, upDown.w, spread);
        y += weightY(pl.x + 1.0, pl.y - 1.0, left.x, spread);
        y += weightY(pl.x, pl.y - 1.0, left.y, spread);
        y += weightY(pl.x, pl.y, left.z, spread);
        y += weightY(pl.x + 1.0, pl.y, left.w, spread);
        y += weightY(pl.x - 1.0, pl.y - 1.0, right.x, spread);
        y += weightY(pl.x - 2.0, pl.y - 1.0, right.y, spread);
        y += weightY(pl.x - 2.0, pl.y, right.z, spread);
        y += weightY(pl.x - 1.0, pl.y, right.w, spread);

        float maxY = max(max(left.y, left.z), max(right.x, right.w));
        float minY = min(min(left.y, left.z), min(right.x, right.w));
        float finalY = clamp(kEdgeSharpness * y.y / y.x, minY, maxY);
        color = clamp(color + clamp(finalY - centre, -kMaxDelta, kMaxDelta), 0.0, 1.0);
    }
    fragColor = vec4(color, 1.0);
}

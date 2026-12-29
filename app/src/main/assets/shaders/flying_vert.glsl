#version 300 es
// The flying particles (core/viz/flying): one stretched quad an instance, its place worked out here from its number and
// the four running sums FlyPlan's Clock keeps. No buffer holds them.
//
// A particle sits in a box in front of the eye, drawn in perspective. The box moves toward the viewer and up; the wind (a
// flow with no sources, so it never clumps them for good) bends their paths; Burst shoves them out from a point inside
// the picture. Where one was a shutter's time ago gives its streak. Close ones are out of focus, far ones go behind what
// the picture draws bright.
precision highp float;
precision highp sampler2D;
uniform sampler2D uStyle;  // the finished picture
uniform vec2 uSize;        // the target, pixels
uniform vec3 uAt;          // travel, rise (box lengths), wind (radians)
uniform vec3 uRate;        // the same, a second
uniform vec2 uPush;        // Burst, and how fast it changes
uniform vec4 uLook;        // swirl, shutter seconds, size, mix
uniform float uCount;      // how many, not rounded
out vec2 vAt;              // across the capsule, in its radii
flat out float vLong;      // the capsule's half length, in its radii
flat out float vSoft;      // 0 in focus .. 1 a wide disc of light
flat out vec3 vColour;

const float NEAR = 0.22;
const float FAR = 6.4;
const float FOCUS = 2.4;
const float LENS = 1.6;    // 1 / tan(half the view's height)
const float STRANDS = 16.0;
const float STRANDED = 0.78;
const vec3 HEART = vec3(0.0, 0.0, 2.6);

vec4 hash4(float n) {
    vec4 p = fract(vec4(n) * vec4(0.1031, 0.1030, 0.0973, 0.1099));
    p += dot(p, p.wzxy + 33.33);
    return fract((p.xxyz + p.yzzw) * p.zywx);
}

vec3 flow(vec3 p, float t) {
    return vec3(sin(p.y * 1.1 + t) + cos(p.z * 0.9 - t * 0.7),
                sin(p.z * 1.0 + t * 0.8) + cos(p.x * 1.2 + t * 0.6),
                sin(p.x * 0.9 - t * 0.9) + cos(p.y * 1.3 + t * 0.5));
}

/** Where a particle that starts at `p` stands, with the wind at `t` and the burst at `push`. */
vec3 carried(vec3 p, float t, float push) {
    float swirl = uLook.x;
    p += flow(p, t) * (0.50 * swirl);
    p += flow(p * 2.3 + 4.0, t * 1.7) * (0.22 * swirl);
    vec3 out_ = p - HEART;
    float far2 = dot(out_, out_);
    p += out_ * inversesqrt(max(far2, 1e-4)) * (1.9 * push * exp(-far2 * 0.16));
    return p;
}

vec2 onScreen(vec3 p) { return p.xy * (LENS / max(p.z, 0.05)) * (0.5 * uSize.y); }

float edge(float x) { return smoothstep(0.0, 0.12, x) * (1.0 - smoothstep(0.88, 1.0, x)); }

void main() {
    vec4 seed = hash4(float(gl_InstanceID) + 1.0);
    vec4 more = hash4(float(gl_InstanceID) + 7001.0);
    float aspect = uSize.x / max(uSize.y, 1.0);
    // Wider than the view in the middle of the box, so its sides show only far away, where they fade.
    vec2 span = vec2(max(aspect, 0.6), 1.0) * (FAR * 0.9 / LENS);
    // Most fly in a few strands, which the wind bends into ribbons; the rest are loose dust between them.
    bool strand = more.w < STRANDED;
    if (strand) {
        vec4 lead = hash4(floor(seed.w * STRANDS) + 311.0);
        float away = seed.x * 6.2831853;
        seed.xy = 0.5 + (lead.xy - 0.5) * 0.76 + vec2(cos(away), sin(away)) * (0.034 * seed.y * seed.y);
    }
    vec3 unit = vec3(seed.x, fract(seed.y + uAt.y), fract(seed.z - uAt.x));
    vec3 start = vec3((unit.xy * 2.0 - 1.0) * span, mix(NEAR, FAR, unit.z));
    float shutter = uLook.y;
    vec3 before = start - vec3(0.0, uRate.y * 2.0 * span.y, -uRate.x * (FAR - NEAR)) * shutter;
    vec3 now = carried(start, uAt.z, uPush.x);
    vec3 was = carried(before, uAt.z - uRate.z * shutter, clamp(uPush.x - uPush.y * shutter, 0.0, 1.0));

    // The size: most are small, a few large. Out of focus it grows and thins out.
    float own = mix(0.0025, 0.016, uLook.z) * (0.4 + (strand ? 0.9 : 2.0) * more.x * more.x * more.x);
    float scale = LENS * 0.5 * uSize.y;
    float sharp = own * scale / max(now.z, NEAR);
    float blur = min(abs(1.0 / max(now.z, NEAR) - 1.0 / FOCUS) * 0.0075 * scale, uSize.y * 0.035);
    // Three radii wide in focus: a core and the glow round it (flying_frag).
    float wide = max(sharp * mix(3.0, 1.0, clamp(blur / sharp, 0.0, 1.0)) + blur, 1.5);
    float light = min(sharp * 3.0 / wide, 1.0);
    vSoft = clamp(blur / wide, 0.0, 1.0);

    vec2 head = onScreen(now);
    vec2 tail = onScreen(was);
    vec2 along = head - tail;
    float len = length(along);
    vec2 dir = len > 1e-3 ? along / len : vec2(1.0, 0.0);
    len = min(len, uSize.y * 0.22);
    vLong = 0.5 * len / wide;
    // The same light over a longer trace, so a burst moves the picture and does not flash it.
    light *= pow(1.0 + 0.9 * vLong, -0.85);

    vec2 uv = clamp(head / uSize + 0.5, 0.002, 0.998);
    vec3 under = textureLod(uStyle, uv, 0.0).rgb;
    // Its colour is the picture's strongest at five places: where it is, and four of its own. The colours are weighed by how
    // strong each is, so the choice never jumps, and a particle over black still has one of the picture's.
    vec4 sum = vec4(0.0);
    for (int i = 0; i < 5; i++) {
        vec4 at = hash4(floor(seed.w * STRANDS) * 5.0 + float(i) + 97.0);
        vec3 c = i == 0 ? under : textureLod(uStyle, 0.06 + 0.88 * fract(at.xy + more.yz * 0.12), 0.0).rgb;
        float top = max(c.r, max(c.g, c.b));
        float strong = top * (0.03 + top - min(c.r, min(c.g, c.b)));
        strong *= strong;
        sum += vec4(c / max(top, 1e-3), 1.0) * strong;
    }
    vec3 hue = (sum.rgb + vec3(0.62, 0.78, 1.0) * 2e-5) / (sum.a + 2e-5);
    hue /= max(max(hue.r, max(hue.g, hue.b)), 1e-3);
    // Behind the picture's bright parts when far, before them when close.
    float cover = smoothstep(0.10, 0.55, dot(under, vec3(0.2126, 0.7152, 0.0722)));
    light *= 1.0 - 0.85 * cover * smoothstep(1.4, 3.6, now.z);
    // The last fifth by number fades out, so more or fewer of them never blinks one on or off.
    light *= clamp((uCount - float(gl_InstanceID)) / (0.2 * uCount + 1.0), 0.0, 1.0);
    light *= edge(unit.z) * edge(unit.y) * smoothstep(NEAR * 0.6, NEAR * 2.2, now.z);
    vColour = hue * min(light * 1.6, 1.0) * uLook.w;

    vec2 corner = vec2(float(gl_VertexID & 1), float(gl_VertexID >> 1)) * 2.0 - 1.0;
    vAt = corner * vec2(vLong + 1.0, 1.0);
    vec2 centre = head - dir * (0.5 * len);
    vec2 px = centre + (dir * vAt.x + vec2(-dir.y, dir.x) * vAt.y) * wide;
    // One behind the eye, or with no light left, has no corners to draw.
    bool gone = now.z < NEAR * 0.6 || max(vColour.r, max(vColour.g, vColour.b)) < 0.004;
    gl_Position = gone ? vec4(2.0, 2.0, 2.0, 1.0) : vec4(px / (0.5 * uSize), 0.0, 1.0);
}

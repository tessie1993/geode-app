#version 300 es
// One step of the surface particles (core/viz/styles/burst/SurfaceParticles). A dot that has died looks at one birth
// point a step and is born there with a chance that follows the region's level there and the step's length, so as
// many are born a second at any frame rate, and none where nothing sounds. A live one runs down its speed through
// the air (drag), the air itself stirs in slow curls and rises a little, and the body turns it back.
//
// State A = position, age; state B = velocity, band * 32 + lifetime (a lifetime of 0 has never lived).
precision highp float;
precision highp int;
precision highp sampler2D;
precision highp sampler3D;
uniform sampler2D uState;
uniform sampler2D uMeta;
uniform sampler2D uBirthTex;    // BIRTH_SIDE square twice: position + band below, normal + push above
uniform sampler3D uBodyTex;     // the body's signed distance over -1..1
uniform vec2 uBodyRange;        // what 0 and 1 in it stand for
uniform float uLevels[8];
uniform float uReach;
uniform float uDt;
uniform uint uStepIndex;
uniform float uRate;            // births a second a dead dot has at a fully awake point
uniform float uThreshold;
uniform float uSpeed;
uniform float uLife;
uniform float uDrag;            // a second
uniform vec4 uStir;             // strength, frequency, the drifting noise's offset, its upward wind
layout(location = 0) out vec4 outA;
layout(location = 1) out vec4 outB;
const int BIRTH_SIDE = 64;

uint gSeed = 0u;
uint mixBits(uint x) {
    x ^= x >> 16;
    x *= 0x7feb352du;
    x ^= x >> 15;
    x *= 0x846ca68bu;
    return x ^ (x >> 16);
}
float rnd() {
    gSeed = mixBits(gSeed + 0x9e3779b9u);
    return float(gSeed >> 8) / 16777216.0;
}

// Two gradient noises at once, by their slopes alone. The curl of a grad b is grad a x grad b, which has no sources
// or sinks: the air only turns, dots neither pile up nor empty out. The lattice stands askew to the body (TILT), so
// none of its planes shows as a straight edge to a cloud.
const mat3 TILT = mat3(0.00, 0.80, 0.60, -0.80, 0.36, -0.48, -0.60, -0.48, 0.64);
vec3 curl(vec3 p, float drift) {
    vec3 q = TILT * p + vec3(drift, 0.31 * drift, 11.5);
    ivec3 cell = ivec3(floor(q));
    vec3 f = fract(q);
    vec3 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
    vec3 du = 30.0 * f * f * (f * (f - 2.0) + 1.0);
    vec3 a = vec3(0.0);
    vec3 b = vec3(0.0);
    for (int i = 0; i < 8; i++) {
        ivec3 c = ivec3(i & 1, (i >> 1) & 1, i >> 2);
        uvec3 k = uvec3((cell + c) & 255);
        uint h = mixBits(k.x | (k.y << 8) | (k.z << 16));
        vec3 ga = vec3(uvec3(h, h >> 5, h >> 10) & 31u) / 15.5 - 1.0;
        vec3 gb = vec3(uvec3(h >> 15, h >> 20, h >> 25) & 31u) / 15.5 - 1.0;
        vec3 on = vec3(c);
        vec3 w = mix(1.0 - u, u, on);
        vec3 dw = du * (2.0 * on - 1.0) * w.yzx * w.zxy;
        vec3 r = f - on;
        float all = w.x * w.y * w.z;
        a += all * ga + dw * dot(ga, r);
        b += all * gb + dw * dot(gb, r);
    }
    return cross(a, b) * TILT;
}

float body(vec3 p) {
    return uBodyRange.x + (uBodyRange.y - uBodyRange.x) * textureLod(uBodyTex, p * 0.5 + 0.5, 0.0).r;
}

void main() {
    ivec2 at = ivec2(gl_FragCoord.xy);
    vec4 a = texelFetch(uState, at, 0);
    vec4 b = texelFetch(uMeta, at, 0);
    uint name = uint(at.y) * 4096u + uint(at.x);
    gSeed = mixBits(name) ^ (uStepIndex * 0x9e3779b9u);
    float band = floor(b.w / 32.0);
    float ttl = b.w - 32.0 * band;
    vec3 pos = a.xyz;
    vec3 vel = b.xyz;
    float age = a.w + uDt;
    // What this dot is made of: heavy ones fly further and are stirred less.
    float grain = float(mixBits(name + 77u) >> 8) / 16777216.0;
    float dt = uDt;
    if (ttl <= 0.0 || age >= ttl) {
        int pick = int(rnd() * float(BIRTH_SIDE * BIRTH_SIDE));
        ivec2 cell = ivec2(pick % BIRTH_SIDE, pick / BIRTH_SIDE);
        vec4 place = texelFetch(uBirthTex, cell, 0);
        vec4 lean = texelFetch(uBirthTex, cell + ivec2(0, BIRTH_SIDE), 0);
        float level = uLevels[int(place.w + 0.5)];
        float awake = smoothstep(uThreshold, uThreshold + 0.42, level * lean.w);
        outA = vec4(0.0);
        outB = vec4(0.0);
        if (rnd() >= 1.0 - exp(-uRate * awake * uDt)) return;
        vec3 off = vec3(rnd(), rnd(), rnd()) * 2.0 - 1.0;
        vec3 dir = normalize(lean.xyz + off * 0.33);
        pos = place.xyz + lean.xyz * (level * lean.w * uReach + 0.012) + off * 0.006;
        float dash = rnd();
        vel = dir * uSpeed * (0.25 + 0.95 * dash * dash) * (0.45 + 0.55 * level);
        band = floor(place.w + 0.5);
        // Most fade near where they were born, a few drift on for the whole life.
        float stay = rnd();
        ttl = uLife * (0.22 + 0.78 * stay * stay);
        // Born at any moment of the step, not all at its end: no shells at a low frame rate.
        dt = uDt * rnd();
        age = dt;
    }
    vec3 wind = vec3(0.0, uStir.w, 0.0);
    wind += curl(pos * uStir.y, uStir.z) * (uStir.x * (1.25 - 0.5 * grain));
    // Away from the body, more the nearer: a cloud hangs round it, not on it.
    float r2 = dot(pos, pos);
    wind += pos * (0.030 / (0.2 + r2));
    // Exact for a steady wind over the step, so the path does not depend on how long the step is.
    float k = uDrag * (1.5 - grain);
    float keep = exp(-k * dt);
    pos += wind * dt + (vel - wind) * ((1.0 - keep) / k);
    vel = wind + (vel - wind) * keep;
    vec3 far = abs(pos);
    if (max(far.x, max(far.y, far.z)) < 0.97) {
        const float SKIN = 0.012;
        float d = body(pos);
        if (d < SKIN) {
            const float E = 0.035;
            vec3 n = vec3(body(pos + vec3(E, 0.0, 0.0)) - d, body(pos + vec3(0.0, E, 0.0)) - d, body(pos + vec3(0.0, 0.0, E)) - d);
            n = dot(n, n) > 1.0e-8 ? normalize(n) : vec3(0.0, 1.0, 0.0);
            pos += n * (SKIN - d);
            float in1 = dot(vel, n);
            if (in1 < 0.0) vel = (vel - n * in1) * 0.85 - n * (in1 * 0.45);
        }
    }
    outA = vec4(pos, age);
    outB = vec4(vel, band * 32.0 + ttl);
}

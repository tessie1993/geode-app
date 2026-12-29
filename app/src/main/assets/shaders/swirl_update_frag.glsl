#version 300 es
// One step of the chord swirl's pieces (core/viz/styles/swirl/SwirlParticles). Births go round the state like a hand
// round a clock: the pieces the hand passes are born where the ball's skin is dense, if their last life is over. A piece
// flies off along the normal, bent by noise, is braked by the air, and as it gets older the swirl takes it along.
//
// State A = position, age; state B = velocity, lifetime (0 has never lived).
precision highp float;
precision highp int;
precision highp sampler2D;
//#include lib_swirl
//#include lib_swirl_grid
uniform sampler2D uState;
uniform sampler2D uMeta;
uniform float uDt;
uniform uint uStepIndex;
uniform ivec3 uBirths;      // the first, how many, of how many pieces
uniform vec4 uLeave;        // speed, how much it varies, bend, the bend's detail
uniform vec2 uLives;        // lifetime, how much it varies
uniform vec4 uCarry;        // drag, pull, the age the pull starts at, the age it is whole at
uniform float uFlow;        // the swirl's speed, the sound's scale in it
layout(location = 0) out vec4 outA;
layout(location = 1) out vec4 outB;
uint gSeed = 0u;
float rnd() {
    gSeed = swirlBits(gSeed + 0x9e3779b9u);
    return float(gSeed >> 8) / 16777216.0;
}
void main() {
    ivec2 at = ivec2(gl_FragCoord.xy);
    vec4 a = texelFetch(uState, at, 0);
    vec4 b = texelFetch(uMeta, at, 0);
    vec3 pos = a.xyz;
    vec3 vel = b.xyz;
    float age = a.w + uDt;
    float ttl = b.w;
    float dt = uDt;
    if (ttl <= 0.0 || age >= ttl) {
        outA = vec4(0.0);
        outB = vec4(0.0);
        int name = at.y * textureSize(uState, 0).x + at.x;
        int place = (name - uBirths.x + uBirths.z) % uBirths.z;
        if (place >= uBirths.y) return;
        gSeed = swirlBits(uint(name)) ^ (uStepIndex * 0x9e3779b9u);
        // Scattered by density: a place is taken as often as it is dense. One that finds none is not born.
        vec3 dir = vec3(0.0);
        float dense = 0.0;
        for (int i = 0; i < 8; i++) {
            float z = rnd() * 2.0 - 1.0;
            float turn = rnd() * 6.2831853;
            dir = vec3(sqrt(max(1.0 - z * z, 0.0)) * vec2(cos(turn), sin(turn)), z);
            dense = swirlDensity(dir);
            if (rnd() < dense) break;
            dense = 0.0;
        }
        if (dense <= 0.0) return;
        pos = uSource.xyz + dir * uSource.w;
        vec3 astray = vec3(swirlNoise(pos * uLeave.w + uPatchAt).w, swirlNoise(pos * uLeave.w + uPatchAt.yzx + 31.7).w,
                           swirlNoise(pos * uLeave.w + uPatchAt.zxy + 73.1).w);
        vel = normalize(dir + astray * uLeave.z) * (uLeave.x * dense * (1.0 - uLeave.y * rnd()));
        ttl = uLives.x * (1.0 - uLives.y * rnd());
        // Born all through the step, not all at its end: no shells.
        dt = uDt * (float(place) + rnd()) / float(uBirths.y);
        age = dt;
    }
    float pull = uCarry.y * smoothstep(uCarry.z, uCarry.w, age);
    float k = max(uCarry.x + pull, 1.0e-3);
    vec3 wind = swirlAt(pos) * (uFlow * pull / k);
    // Exact for a steady wind over the step.
    float keep = exp(-k * dt);
    pos += wind * dt + (vel - wind) * ((1.0 - keep) / k);
    vel = wind + (vel - wind) * keep;
    outA = vec4(pos, age);
    outB = vec4(vel, ttl);
}

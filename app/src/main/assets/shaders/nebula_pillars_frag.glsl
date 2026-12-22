#version 300 es
#define VIEW_OWNS_SHAPE
precision highp float;
precision highp sampler2D;

in vec2 vUv;
out vec4 fragColor;

//#include lib_scene_uniforms
//#include lib_scene_motion
//#include lib_camera
//#include lib_palette
//#include lib_scene_grade
//#include lib_nebula

// Nebula Pillars: three towering columns of cold dust rising out of the
// bottom of the frame, lit from behind by a young star cluster hidden beyond
// them. Their bodies are dark; their edges and heads blaze where starlight
// gets through the thin dust and scatters toward us; their light-facing skins
// glow with the ionisation front that is slowly eating them; behind them the
// cluster lights a wall of emission gas.
//
// Volume-marched. Each pillar is a tapered, leaning, lumpy capsule with a
// bulbous head, eroded by four octaves of 3D noise into a soft-edged column of
// dust. The camera is fixed on the group (camAround, spin 0): the rig's look
// and dolly still apply, but nothing orbits. Light is faked with ONE extra
// density tap toward the cluster (nebLightTap) and a strong forward-scattering
// phase (nebPhase), which is what makes a backlit edge glow while the core
// stays black. Empty space is skipped by the capsules' own distance, so most
// of the budget is spent inside the dust.
//
// ---- the nursery --------------------------------------------------------------
//
// Each pillar's head hides a PROTOSTAR firing a pair of jets, their knots
// running out on the beat. EMBERS boil off the lit heads and rise on their own
// buoyancy. A young CLUSTER of twelve stars, one per pitch class, orbits above,
// where the light comes from. A kick sends an IONISATION WAVE down the columns
// from the top; a snare throws a METEOR across the foreground. Far behind stand
// further, fainter ranks of pillars. The eye sways slowly on the clock, so the
// near columns slide against the far ones.
//
// ---- audio ------------------------------------------------------------------
//
// Bass (sndShaped(SND_LOW) with the bass band region) FEEDS THE IONISATION FRONT:
// the lit skins of the pillars - their heads and light-facing edges - glow
// hotter on the low end, so a bass line makes the tops of the columns
// smoulder while the dark bodies hold still. The cluster's light follows
// SND_INTENSITY mildly. The key turns the emission gas behind and the front's hue.
// The hats twinkle the background stars.
//
// ---- macros -----------------------------------------------------------------
//
// Speed scales the slow erosion drift and the twinkle. Complexity:
// uMorph adds a noise octave to the dust (nebVolOctaves, at most four).
// Chaos: uWarp/uTurbulence swirl the dust through nebWarp3; uTwist via
// view(). Colour: front, gas and dust tint are pal(). Energy: uIntensity
// scales the bass feed. Space: the rig (camAround, spin 0). Knobs (lib_nebula's
// roles, offsets from 0.5 so off is the tuned look): k0 PULSE the emission, k1
// TEXTURE the columns' width, k2 FLOW added to Warp's swirl, k3 TONE the
// palette position, k4 BUILD the gas wall's glow, k5 SPACE the reach of the
// eye.

#define PL_CAM_R 3.6
#define PL_BASE -2.3
#define PL_SIGMA 10.0

const vec3 PL_LIGHT = vec3(0.35, 1.3, 3.6);
const vec3 PL_CENTRE = vec3(0.0, -0.7, 0.1);

float gT;
float gOct;
/** k1 TEXTURE's factor on the columns' width. */
float gWidth;

/** A tapered, leaning capsule with a swollen head. Negative inside, roughly a distance. */
float column(vec3 p, vec3 base, float h, float r0, float r1, float lean) {
    float y = clamp(p.y - base.y, 0.0, h);
    float k = y / h;
    vec3 axisPt = vec3(base.x + lean * k * k, base.y + y, base.z);
    float rad = (mix(r0, r1, k) * (1.0 + 0.12 * sin(p.y * 3.1 + base.x * 5.0)) + 0.08 * smoothstep(0.72, 1.0, k)) * gWidth;
    return length(p - axisPt) - rad;
}

float shapeDist(vec3 p) {
    float a = column(p, vec3(-0.72, PL_BASE, 0.25), 2.25, 0.36, 0.15, 0.10);
    float b = column(p, vec3(0.02, PL_BASE, -0.1), 3.15, 0.30, 0.13, -0.16);
    float c = column(p, vec3(0.68, PL_BASE, 0.35), 2.5, 0.22, 0.11, 0.12);
    return min(a, min(b, c));
}

/** What the field holds at a point (lib_nebula_field): the dust density 0..1, and the capsules' distance (for skipping empty space). */
struct NebHit {
    float dens;
    float sd;
};

NebHit nebMap(vec3 p, float oct) {
    NebHit h;
    h.sd = shapeDist(p);
    h.dens = 0.0;
    if (h.sd > 0.32) return h;
    vec3 q = nebWarp3(p, gT) * 2.4 + vec3(0.0, 0.0, -gT * 0.02);
    float n = nebFbm3(q, oct);
    float d = h.sd + (n - 0.5) * 0.5;
    h.dens = 1.0 - smoothstep(-0.12, 0.06, d);
    return h;
}

//#include lib_nebula_field

void main() {
    vec2 uv = view();
    nebSetup();
    gT = nebTime();
    float e = nebEnergy();
    float swell = clamp(SND_INTENSITY, 0.0, 1.5);
    float bass = clamp(0.6 * sndShaped(SND_LOW) + 0.4 * sndSpectrum(0.23), 0.0, 1.3) * e;
    float hats = clamp(SND_HAT_ENV, 0.0, 1.0);
    float kPulse = nebKnob(0);
    float kTexture = nebKnob(1);
    float kFlow = nebKnob(2);
    float kTone = nebKnob(3);
    float kBuild = nebKnob(4);
    float kSpace = nebKnob(5);
    float key = nebKeyShift(0.12) + 0.6 * kTone;
    gOct = nebVolOctaves(3.0);
    gWidth = 1.0 + 0.25 * kTexture;
    gNebFlow = kFlow;

    NebSong m = nebSong();
    key += 0.16 * (m.sect - 0.5);
    vec3 ro;
    vec3 rd;
    camAround(uv, PL_CAM_R * (1.0 + 0.15 * kSpace), 0.0, ro, rd);
    // A slow sway about the group, by the clock: the parallax.
    mat2 sway = nebRot(0.3 * sin(gT * 0.11));
    ro.xz = sway * ro.xz;
    rd.xz = sway * rd.xz;
    float waveY = 1.5 - 3.8 * (1.0 - m.kick);

    vec3 lightCol = mix(vec3(1.0, 0.93, 0.82), nebEmission(0.12 + key, 0.6), 0.3) * (0.85 + 0.25 * swell);
    vec3 front = nebEmission(0.08 + key, 0.35);
    vec3 dustAmb = mix(vec3(0.05, 0.035, 0.03), pal(0.6 + key) * 0.04, 0.4);

    vec4 acc = vec4(0.0, 0.0, 0.0, 1.0);
    // The bounding sphere, widened by growSlack while a grow control is on (lib_grow: a twin, children, a
    // layer opened); as it was at rest.
    vec2 tb = nebSphere(ro, rd, PL_CENTRE, 2.3 + growSlack(2.3, 1.0, 0.2));
    if (tb.y > 0.0) {
        float tt = tb.x + nebDither() * 0.04;
        for (int i = 0; i < NEB_VOL_MAX; i++) {
            if (float(i) >= uSteps) break;
            if (tt > tb.y) break;
            vec3 p = ro + rd * tt;
            NebHit at = nebField(p, gOct);
            float sd = at.sd;
            float dens = at.dens;
            float dt = nebVolDt(tt - tb.x, 0.025, 0.012);
            if (dens > 0.002) {
                vec3 L = normalize(PL_LIGHT - p);
                float dl = nebField(p + L * 0.25, 2.0).dens;
                float lit = nebLightTap(dl, 5.0);
                float ph = nebPhase(dot(rd, L), 0.55);
                float skin = smoothstep(0.03, 0.35, dens) * (1.0 - smoothstep(0.35, 0.9, dens));
                vec3 emit = dustAmb + lightCol * lit * (0.04 + 0.03 * ph);
                emit += front * lit * skin * (0.25 + 0.7 * bass);
                emit += front * skin * m.kick * nebFront(p.y, waveY, 0.14) * 0.9;
                nebVolStep(acc, emit, dens * PL_SIGMA, dt);
                if (acc.a < NEB_TRANS_MIN) break;
            } else {
                dt = max(dt, (sd - 0.32) * 0.8);
            }
            tt += dt;
        }
    }

    // Behind the pillars: the cluster and the gas wall it lights.
    vec3 Lc = normalize(PL_LIGHT - PL_CENTRE);
    float cosL = max(dot(rd, Lc), 0.0);
    vec2 sky = nebSky(rd);
    float wall = nebFbm2(sky * 2.0 + vec2(3.3, 1.1), 3.0);
    vec3 bg = nebEmission(0.5 + key, 0.1) * (0.05 + 0.4 * pow(cosL, 6.0)) * (0.5 + 0.9 * wall) * (1.0 + kBuild);
    bg += lightCol * (pow(cosL, 400.0) * 2.0 + pow(cosL, 40.0) * 0.25);
    bg += nebStars(sky, 6.0, 2, vec2(0.0), 1.0, 0.2, hats, gT);

    // Further ranks of columns, silhouettes against the wall: two depths.
    // (No rank reaches above 0.6 of the sky.)
    for (int i = 0; i < 2; i++) {
        if (sky.y > 0.6) break;
        float fi = float(i);
        float x = sky.x * (3.0 + 2.0 * fi) + 0.3 * sin(gT * 0.11) * (1.0 - 0.6 * fi) + 3.7 * fi;
        float h = nebValue2(vec2(x * 1.3, 4.0 + fi * 9.0));
        float top = -1.05 + 0.3 * fi + 1.2 * h * h * h + 0.12 * nebValue2(vec2(x * 7.0, sky.y * 9.0));
        float inside = 1.0 - smoothstep(-0.015, 0.02, sky.y - top);
        float rim = nebFront(sky.y - top, 0.0, 0.025);
        bg = mix(bg, mix(bg * 0.25, dustAmb * 1.5, 0.5), inside * (0.85 - 0.3 * fi));
        bg += front * rim * (0.06 + 0.1 * m.kick) * (1.0 - 0.4 * fi);
    }

    vec3 col = (acc.rgb + acc.a * bg) * (1.0 + 0.5 * kPulse);
    float shine = 0.3 + 0.7 * acc.a;
    // The protostars in the heads and their jets.
    for (int i = 0; i < 3; i++) {
        float fi = float(i);
        vec3 head = i == 0 ? vec3(-0.62, PL_BASE + 2.25, 0.25) : (i == 1 ? vec3(-0.14, PL_BASE + 3.15, -0.1) : vec3(0.8, PL_BASE + 2.5, 0.35));
        head.z -= 0.2 * gWidth;
        float th;
        if (nebRayPoint(ro, rd, head, th) > 0.95) continue;
        float a = fi * 2.3 + 0.7 + 0.15 * sin(gT * 0.3 + fi);
        vec3 axis = normalize(vec3(cos(a), 0.45 * sin(a * 1.7), 0.25));
        vec3 jet = nebEmission(0.45 + 0.12 * fi + key, 0.4);
        float len = 0.35 + 0.25 * m.build + 0.35 * m.surge;
        float run = fract(m.beats * 0.5 + fi / 3.0);
        for (int j = 0; j < 2; j++) {
            vec3 d = j == 0 ? axis : -axis;
            col += jet * nebStreak(ro, rd, head, head + d * len, 0.012) * 0.8;
            col += jet * nebPoint(ro, rd, head + d * len * run, 0.016) * (1.0 - run);
        }
        col += mix(jet, vec3(1.0), 0.5) * nebPoint(ro, rd, head, 0.02 + 0.012 * m.kick);
    }
    // Embers rising off the heads.
    float tn;
    // The embers all rise inside this ball.
    int embers = nebRayPoint(ro, rd, vec3(0.05, 0.4, 0.1), tn) < 1.9 ? 8 : 0;
    for (int i = 0; i < 10; i++) {
        if (i >= embers) break;
        float fi = float(i);
        float run = gT * (0.09 + 0.04 * nebHash1(fi)) + fi * 0.137;
        float age = fract(run);
        float seed = floor(run) * 11.0 + fi * 7.0;
        vec3 at = vec3(-0.9 + 1.9 * nebHash1(seed), -0.6 + 1.0 * nebHash1(seed + 1.0), -0.3 + 0.8 * nebHash1(seed + 2.0));
        at.y += 0.5 * age + 0.9 * age * age;
        at.x += 0.12 * sin(age * 9.0 + seed);
        col += shine * front * nebPoint(ro, rd, at, 0.008) * sin(3.14159 * age) * (0.7 + 1.2 * m.hat);
    }
    // The young cluster: twelve stars, one per pitch class, circling the light.
    float tq;
    // Their orbits lie inside this ball.
    int young = nebRayPoint(ro, rd, vec3(0.1, 1.15, 0.6), tq) < 1.45 ? 12 : 0;
    for (int i = 0; i < 12; i++) {
        if (i >= young) break;
        float fi = float(i);
        float r = 0.45 + 0.07 * fi;
        vec3 at = vec3(0.1, 1.15, 0.6) + nebOrbit(r, 1.0 + 0.4 * sin(fi * 1.7), fi * 0.9, gT * 0.25 / (0.5 + r) + fi * 2.4);
        float ts;
        if (nebRayPoint(ro, rd, at, ts) > 0.16) continue;
        float note = sndChroma(fi);
        col += shine * mix(nebEmission(fi / 12.0 + key, 0.2), vec3(1.0), 0.3) * nebPoint(ro, rd, at, 0.008 + 0.022 * note) * (0.3 + note * note);
    }
    // The meteor on the snare, across the foreground.
    if (m.snare > 0.02) {
        float seed = mod(floor(SND_HIT_TIME), 512.0);
        float side = nebHash1(seed) < 0.5 ? -1.0 : 1.0;
        vec3 vel = vec3(-side * 3.0, -1.0 - nebHash1(seed + 1.0), 0.0);
        vec3 head = vec3(side * 1.5, 0.2 + 1.2 * nebHash1(seed + 2.0), -1.2) + vel * (1.0 - m.snare);
        col += shine * nebComet(ro, rd, head, -normalize(vel) * 0.7, 0.012, vec3(1.0, 0.8, 0.55)) * m.snare;
    }
    col *= 0.75 + 0.25 * (1.0 - smoothstep(0.4, 2.2, length(uv)));
    fragColor = vec4(grade(col), 1.0);
}

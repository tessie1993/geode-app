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

// Nebula Storm: a vast swirling storm of gas, a thick disk of cloud wound
// into three spiral bands around a clear eye, seen from above and to the
// side. The cloud churns; its tops catch a distant light; and inside it,
// lightning: on a snare a bolt fires somewhere in the cloud and lights the
// gas around it from within.
//
// Volume-marched, from a fixed vantage (camAround, spin 0). The storm's body
// is a flattened disk, tipped toward the camera, thickened along three log-spiral bands - cos(3 theta +
// k ln r - phase), a whole number of arms so the atan seam cancels - and
// eroded by 3D noise that is itself stirred by a slow time-varying swirl.
// The bands' phase advances, so they sweep round through the churning
// cloud: the storm turns, the frame does not. Lighting is one density tap
// toward the light (nebLightTap).
//
// ---- in the storm -------------------------------------------------------------
//
// A newborn star sits in the EYE, its two jets driving up and down through the
// storm (longer in a build, full on a drop). ROCKS ride the winds round it, the
// inner ones fastest, solid and lit by it. A kick strikes a forked DISCHARGE
// down from high above into the cloud tops; snares still fire inside. Hats
// crackle as sparks in the bands. Each section winds the cloud into two, three
// or four arms.
//
// ---- audio ------------------------------------------------------------------
//
// Snares (SND_SNARE_ENV) FIRE LIGHTNING INSIDE THE CLOUD: each onset counter value
// (floor(SND_HIT_TIME)) hashes a new position and direction in the storm, and on the
// snare a short bolt there lights the gas around it - a glow that is strong
// only within a few tenths of a unit of the bolt, so it is a flash in the
// cloud, never a flash of the frame. Bass (sndShaped(SND_LOW)) thickens the spiral
// bands. The key turns the cloud's hue. The cloud tops' light follows (0.5 * (SND_BASS_PRESENCE + SND_MID_PRESENCE))
// gently. The hats twinkle the stars.
//
// ---- macros -----------------------------------------------------------------
//
// Speed scales the bands' sweep and the churn. Complexity: uMorph
// adds a noise octave (nebVolOctaves, at most four). Chaos: uWarp/uTurbulence
// swirl the cloud further through nebWarp3; uTwist via view(). Colour: cloud,
// lit tops and lightning are pal(). Energy: uIntensity scales the bolt and the
// band thickening. Space: the rig (camAround, spin 0). Knobs (lib_nebula's
// roles, offsets from 0.5 so off is the tuned look): k0 PULSE the emission, k1
// TEXTURE the disk's thickness, k2 FLOW added to Warp's swirl, k3 TONE the
// palette position, k4 BUILD the cloud tops' glow, k5 SPACE the reach of the
// eye.

#define ST_CAM_R 3.4
#define ST_SIGMA 7.0

const vec3 ST_LIGHT = vec3(-0.3, 0.9, -0.3);
/** cos/sin of the 0.6 rad tip, as nebRot(0.6). */
const mat2 ST_TILT = mat2(0.8253356, 0.5646425, -0.5646425, 0.8253356);

float gT;
float gBand;
/** Whole number of spiral arms this section (a whole number keeps the atan seam shut). */
float gArms;
/** k1 TEXTURE on the disk's thickness. */
float gThick;
vec3 gBoltA;
vec3 gBoltB;

/** World to storm frame: the disk is tipped toward the camera so we look down onto its spiral. */
vec3 stormFrame(vec3 p) {
    p.yz = ST_TILT * p.yz;
    return p;
}

float nebDensity(vec3 p, float oct) {
    p = stormFrame(p);
    float rad = length(p.xz);
    float radial = smoothstep(0.14, 0.34, rad) * (1.0 - smoothstep(1.0, 1.6, rad));
    if (radial <= 0.0) return 0.0;
    float eyeD = (rad - 0.36) / 0.1;
    float taper = 1.0 - 0.4 * smoothstep(0.6, 1.5, rad);
    float wall = 0.16 * exp(-eyeD * eyeD);
    if (abs(p.y) >= max(((0.3 + 0.1 * gBand) * taper + wall) * gThick, 0.02)) return 0.0;
    float th = atan(p.z, p.x);
    float band = cos(gArms * th + 3.2 * log(max(rad, 0.05)) - gT * 0.12);
    float h = (0.2 + 0.1 * band * (1.0 + gBand)) * taper + wall;
    h *= gThick;
    float vert = 1.0 - smoothstep(0.0, max(h, 0.02), abs(p.y));
    float shape = vert * radial * (0.65 + 0.35 * band);
    if (shape < 0.01) return 0.0;
    vec3 q = nebWarp3(p, gT) * 2.2;
    q += 0.35 * vec3(sin(q.y * 1.7 + gT * 0.21), sin(q.z * 1.3 - gT * 0.17), sin(q.x * 1.5 + gT * 0.19));
    float n = nebFbm3(q, oct);
    return smoothstep(0.3, 0.7, n + 0.35 * (shape - 0.5));
}

/** What the field holds at a point (lib_nebula_field): the density alone. */
struct NebHit {
    float dens;
};

NebHit nebMap(vec3 p, float oct) {
    NebHit h;
    h.dens = nebDensity(p, oct);
    return h;
}

//#include lib_nebula_field

/** Distance from p to the bolt segment. */
float boltDist(vec3 p) {
    p = stormFrame(p);
    vec3 ab = gBoltB - gBoltA;
    float k = clamp(dot(p - gBoltA, ab) / dot(ab, ab), 0.0, 1.0);
    return length(p - gBoltA - ab * k);
}

/** The storm's lightning colour. */
vec3 boltCol0(float key) {
    return mix(nebEmission(0.78 + key, 0.6), vec3(1.0), 0.45);
}

void main() {
    vec2 uv = view();
    nebSetup();
    gT = nebTime();
    float e = nebEnergy();
    float swell = clamp((0.5 * (SND_BASS_PRESENCE + SND_MID_PRESENCE)), 0.0, 1.5);
    float snare = clamp(SND_SNARE_ENV * e, 0.0, 1.0);
    float hats = clamp(SND_HAT_ENV, 0.0, 1.0);
    gBand = 0.6 * clamp(sndShaped(SND_LOW), 0.0, 1.3) * e;
    float oct = nebVolOctaves(3.0);
    float kPulse = nebKnob(0);
    float kTexture = nebKnob(1);
    float kFlow = nebKnob(2);
    float kTone = nebKnob(3);
    float kBuild = nebKnob(4);
    float kSpace = nebKnob(5);
    gNebFlow = kFlow;
    float key = nebKeyShift(0.12) + 0.6 * kTone;
    gThick = 1.0 + 0.4 * kTexture;

    // Where this onset's bolt is: a hashed point in the cloud and a direction.
    float seed = mod(floor(SND_HIT_TIME), 512.0);
    float a = NEB_TAU * nebHash1(seed);
    float rr = 0.45 + 0.7 * nebHash1(seed + 3.1);
    vec3 centre = vec3(cos(a) * rr, 0.08 * (nebHash1(seed + 5.7) - 0.5), sin(a) * rr);
    float b = NEB_TAU * nebHash1(seed + 9.3);
    vec3 bdir = normalize(vec3(cos(b), 0.5 * (nebHash1(seed + 1.9) - 0.5), sin(b)));
    gBoltA = centre - bdir * 0.22;
    gBoltB = centre + bdir * 0.22;

    NebSong m = nebSong();
    gArms = 2.0 + floor(m.sect * 2.99);
    key += 0.16 * (m.sect - 0.5);

    vec3 ro;
    vec3 rd;
    camAround(uv, ST_CAM_R * (1.0 + 0.15 * kSpace), 0.0, ro, rd);
    vec3 L = normalize(ST_LIGHT);

    vec3 body = nebEmission(0.62 + key, 0.0);
    vec3 eyeCol = nebEmission(0.08 + key, 0.55);
    vec3 tops = mix(nebEmission(0.12 + key, 0.4), vec3(1.0), 0.3) * (0.85 + 0.2 * swell);
    vec3 boltCol = boltCol0(key);

    // The rocks on the wind, in the storm's own frame: solid, lit from the eye.
    float tHit = 1e5;
    vec3 world = vec3(0.0);
    vec3 sro = stormFrame(ro);
    vec3 srd = stormFrame(rd);
    for (int i = 0; i < 5; i++) {
        float fi = float(i);
        float r = 0.55 + 0.24 * fi;
        float a = gT * 0.35 / (r * sqrt(r)) + 2.4 * fi;
        vec3 at = vec3(cos(a) * r, 0.34 * sin(a * 2.0 + fi), sin(a) * r);
        float size = 0.025 + 0.045 * nebHash1(fi + 4.0);
        float th = nebBall(sro, srd, at, size);
        if (th < 0.0 || th > tHit) continue;
        tHit = th;
        vec3 n = normalize(sro + srd * th - at);
        float grit = nebValue3(n * 4.0 + fi * 9.0);
        world = vec3(0.3, 0.22, 0.18) * (0.3 + 1.6 * grit) * (0.45 + max(dot(n, normalize(-at)), 0.0))
              + boltCol0(key) * 0.35 * pow(1.0 - max(dot(n, -srd), 0.0), 3.0) * (0.5 + 2.0 * m.snare);
    }

    vec4 acc = vec4(0.0, 0.0, 0.0, 1.0);
    // The bounding sphere, widened by growSlack while a grow control is on (lib_grow: a twin, children, a
    // layer opened); as it was at rest.
    float slack = growSlack(1.65, 1.0, 0.2);
    vec2 tb = nebSphere(ro, rd, vec3(0.0), 1.65 + slack);
    if (slack == 0.0) {
        // At rest the disk lies inside a slab of its tallest cloud top: march only the ray's stretch of it.
        float top = max((0.46 + 0.1 * gBand) * gThick, 0.02);
        float oy = stormFrame(ro).y;
        float dy = stormFrame(rd).y;
        if (abs(dy) > 1e-4) {
            float ta = (-top - oy) / dy;
            float tc = (top - oy) / dy;
            tb = vec2(max(tb.x, min(ta, tc)), min(tb.y, max(ta, tc)));
        } else if (abs(oy) >= top) {
            tb.y = -1.0;
        }
    }
    if (tb.y > 0.0) {
        float tt = tb.x + nebDither() * 0.035;
        for (int i = 0; i < NEB_VOL_MAX; i++) {
            if (float(i) >= uSteps) break;
            if (tt > min(tb.y, tHit)) break;
            vec3 p = ro + rd * tt;
            float dt = nebVolDt(tt - tb.x, 0.022, 0.012);
            float dens = nebField(p, oct).dens;
            if (dens > 0.002) {
                float lit = nebLightTap(nebField(p + L * 0.2, 2.0).dens, 4.0);
                vec3 emit = body * 0.1 + tops * lit * 0.34 * (1.0 + kBuild);
                // The eye's star lights the wall round it.
                emit += eyeCol * exp(-dot(p, p) * 3.5) * (0.35 + 0.3 * m.kick);
                float bd = boltDist(p);
                emit += boltCol * snare * (exp(-bd * bd * 30.0) * 0.8 + exp(-bd * bd * 900.0) * 1.5);
                nebVolStep(acc, emit, dens * ST_SIGMA, dt);
                if (acc.a < NEB_TRANS_MIN) break;
            }
            tt += dt;
        }
    }

    vec3 bg = pal(0.68 + key) * 0.015 + nebStars(nebSky(rd), 6.0, 2, vec2(0.0), 1.0, 0.2, hats, gT);
    vec3 col = (acc.rgb + acc.a * (tHit < 1e5 ? world : bg)) * (1.0 + 0.5 * kPulse);
    float shine = 0.35 + 0.65 * acc.a;
    // The star in the eye and its jets.
    vec3 up = vec3(0.0, ST_TILT[0][0], ST_TILT[0][1]);
    col += shine * eyeCol * nebPoint(ro, rd, vec3(0.0), 0.05 + 0.025 * m.kick) * 1.5;
    float len = 0.5 + 0.45 * m.build + 0.9 * m.surge;
    for (int j = 0; j < 2; j++) {
        vec3 d = up * (j == 0 ? 1.0 : -1.0);
        col += shine * eyeCol * nebStreak(ro, rd, d * 0.05, d * len, 0.035) * (0.6 + 0.6 * m.surge);
        float run = fract(m.beats * 0.5 + 0.5 * float(j));
        col += shine * eyeCol * nebPoint(ro, rd, d * len * run, 0.03) * (1.0 - run);
    }
    // The kick's discharge: four crooked legs from high above down to the tops.
    if (m.kick > 0.03) {
        float s2 = mod(floor(SND_HIT_TIME), 512.0) + 77.0;
        float a = NEB_TAU * nebHash1(s2);
        vec3 foot = vec3(cos(a), 0.0, sin(a)) * (0.5 + 0.7 * nebHash1(s2 + 1.0));
        foot.yz = foot.yz * ST_TILT;
        vec3 from = foot + up * 1.2;
        vec3 zap = mix(boltCol, vec3(1.0), 0.4) * m.kick * m.kick;
        for (int i = 1; i <= 4; i++) {
            float k = float(i) / 4.0;
            vec3 to = mix(foot + up * 1.2, foot, k) + nebDir(s2 + float(i) * 3.0) * 0.17 * sin(NEB_PI * k);
            col += zap * nebStreak(ro, rd, from, to, 0.012) * 1.4;
            col += zap * nebStreak(ro, rd, to, from, 0.012) * 1.4;
            from = to;
        }
        col += zap * nebPoint(ro, rd, foot, 0.07);
    }
    // Sparks crackling in the bands, on the hats.
    for (int i = 0; i < 6; i++) {
        float fi = float(i);
        float run = gT * 0.7 + fi * 0.29;
        float seed = floor(run) * 7.0 + fi * 13.0;
        float r = 0.5 + 0.8 * nebHash1(seed);
        float a = NEB_TAU * nebHash1(seed + 1.0) + fract(run) * 0.6;
        vec3 at = vec3(cos(a) * r, 0.2 + 0.25 * nebHash1(seed + 2.0), sin(a) * r);
        at.yz = at.yz * ST_TILT;
        col += shine * boltCol * nebPoint(ro, rd, at, 0.008) * sin(NEB_PI * fract(run)) * (0.25 + 1.5 * m.hat);
    }
    col *= 0.75 + 0.25 * (1.0 - smoothstep(0.4, 2.2, length(uv)));
    fragColor = vec4(grade(col), 1.0);
}

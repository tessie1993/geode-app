#version 300 es
precision highp float;
precision highp sampler2D;

in vec2 vUv;
out vec4 fragColor;

// The shape controls are spent on the sea itself (lib_neon), not on the rays.
#define VIEW_OWNS_SHAPE
//#include lib_scene_uniforms
//#include lib_scene_motion
//#include lib_camera
//#include lib_palette
//#include lib_scene_grade
//#include lib_neon
//#include lib_sdf3
//#include lib_shell

// Neon Chrome Sea: low flight over a sea of liquid chrome under a violet sky.
// A kaleidoscopic neon mandala hangs over the horizon like a portal, neon
// ribbons hang in the sky, and the swell mirrors all of it with a thin-film
// oil-slick sheen (orange-green-purple) on every slope. In the sea stand neon
// obelisks, chrome droplets leap out of it, and a ringed planet, far peaks and
// shooting stars fill the sky.
//
// ---- the world's cast, and what each one hears ------------------------------
//
// All closed form: the bar clock (SND_BAR_COUNT + SND_BAR_PHASE), the
// envelopes and the eye's position; nothing is kept between frames.
//
//   kick wave   the kick drops a stone ahead of the eye: a lit ring wave runs
//               out across the swell, bending its reflections, as SND_KICK_ENV
//               falls.
//   droplets    OC_DROPS chrome balls on ballistic arcs, locked to the bar
//               clock, each with its own EQ band for height; they squash on
//               landing and leave spreading rings. The stereo width spreads
//               them, the build-up holds them aloft, the drop throws them high.
//   obelisks    OC_STONES towers, each as tall as its EQ band, with a light
//               ring climbing on the beat. A new section rearranges them.
//   ribbons     each lit by its own note of the key (sndChroma).
//   portal      three beads orbit it on the bar clock, the snare pushes them out.
//   sky         a ringed planet whose place and tilt follow the section id, its
//               moons on the bar clock; one shooting star a beat, lit by the
//               hats; neon peaks on the horizon.
//
// ---- what moves it -----------------------------------------------------------
//
// The style was drawn around six looks (crest glow, ripple, swell, hue,
// portal, altitude); each is now driven by the shared controls (lib_neon) or
// the sound, so Customize, the macros, the director and the DNA all reach it:
//
// - crest glow: SND_KICK_ENV lights the neon contour lines across the swell
//   and the crests from within; SND_HAT_ENV glints on the crests.
// - ripple (Morph, neonForm): more and sharper small waves on the swell.
// - swell (Warp, neonFlow, plus the bass weight): the height of the big
//   waves. The waves travel on SND_BASS_TIME as well as their own drift, so
//   a heavy passage rolls the sea faster, never backwards.
// - Turbulence (neonChaos) chops the sea: the small waves climb.
// - hue: the key (neonKeyTurn) turns the ramp; SND_CHORD_HUE turns the film.
// - portal: SND_BUILD_UP grows and opens the mandala; the drop
//   (SND_HELD_SURGE) throws it wide.
// - altitude: in silence (neonQuiet) the eye rises for a calm, wide view;
//   the drop brings it down to skim the water.
// - Intensity (neonGlow) is the neon's emission.
//
// ---- shape inputs (lib_shell) ------------------------------------------------
//
// The sea's own constants are normalized inputs, mapped to their range in one
// place (the top of main) and read from globals. 0.5 is the look as tuned: the
// knobs rest there exactly while Note & key is off. Music reaches these only
// through the knobs (the reaction matrix); none reads the sound.
//
//   input       driver           lo .. rest .. hi
//   sGeo        k1 TEXTURE       the waves the march sees 6 .. 11 .. 16 (whole; the normals keep all 30)
//   sIso        k1 TEXTURE       contour lines per unit of swell 4 .. 7 .. 11
//   sDrag       k2 FLOW          how far a wave drags the next one 0.15 .. 0.38 .. 0.6
//   sWedges     k3 TONE          the mandala's mirrored wedges 8 .. 12 .. 16 (whole, even)
//   sMoonY      k3 TONE          the portal's height 0.08 .. 0.16 .. 0.28
//   sAmp        k4 BUILD         the swell's base height 0.3 .. 0.45 .. 0.65
//   sFog        k5 SPACE         the haze's density 0.03 .. 0.02 .. 0.012
//
// The wave frequencies stay: each z wavenumber is rounded to OC_KZ, and a
// slid frequency would jump at every rounding. The sea goes through
// its shell wrapper as a height pattern and the mandala through its shell wrapper as a
// colour pattern, so the shell's spawn, fractal, front and back hooks reach both.
//
// Provenance: written from scratch for BeatRealms from general techniques - a sum
// of exp(sin) waves (sharp crests, broad troughs) where each wave's slope drags
// the sample point for the next one ("domain drag", which bunches small waves
// on the big crests); a heightfield march with a slope-bounded step and a
// linear refine; Schlick's Fresnel; a cosine thin-film interference tint on
// the view angle; and a kaleidoscopic polar fold for the mandala. No code was
// taken from any published shader.
//
// The cast is analytic (ray-box, ray-sphere), drawn in front of the march's
// hit and again along the reflected ray, so the chrome mirrors it.
//
// Every wave's z wavenumber is rounded to a whole multiple of 2pi/64, so the
// sea tiles along z with period 64 and the rig's 8192 travel wrap is invisible
// (the eye's z is rebased into one tile, exact in highp). The sky is at
// infinity and has no parallax to wrap.

/** Steps per ray: the compile-time ceiling. uSteps is the runtime budget. */
#define OC_MAX_STEPS 110
#define OC_GEO_WAVES 11
#define OC_NRM_WAVES 30
#define OC_SEA_Y -2.4
#define OC_FAR 90.0
/** 2pi / 64: the z wavenumber unit that keeps the sea periodic over the travel wrap. */
#define OC_KZ 0.09817477
/** The leaping droplets and the obelisks: the cast's fixed loop bounds. */
#define OC_DROPS 4
#define OC_STONES 4

/** The bar clock, in bars. */
float gBar;
/** The kick wave: its centre, its front's radius and its height (0: none). */
vec2 gRingAt;
float gRingR;
float gRingA;
/** Droplets: centre and radius, the vertical squash, and each landing ring's age 0..1. */
vec4 gDrop[OC_DROPS];
float gSquash[OC_DROPS];
float gLand[OC_DROPS];
/** Obelisks: foot centre (xz), half width, top (y). */
vec4 gStone[OC_STONES];

float gAmp;
float gTime;
float gFalloff;
float gTone;
float gPortal;
/** Shape inputs (see the header). */
int sGeo;
float sIso;
float sDrag;
float sWedges;
float sMoonY;
float sFog;
/** The wave count the next ocSeaField() call sums. */
int gCount;

/**
 * Exp-sine waves with domain drag. Returns height 0..1 (before gAmp). Each
 * wave turns its direction by a fixed irrational angle so no two align.
 */
float ocWaves(vec2 p, int count) {
    float freq = 0.55;
    float amp = 1.0;
    float speed = 1.6;
    float ang = 0.3;
    float sumH = 0.0;
    float sumA = 0.0;
    for (int i = 0; i < OC_NRM_WAVES; i++) {
        if (i >= count) break;
        vec2 k = vec2(sin(ang), cos(ang)) * freq;
        k.y = floor(k.y / OC_KZ + 0.5) * OC_KZ;
        float x = dot(k, p) + gTime * speed;
        float w = exp(sin(x) - 1.0);
        float dw = w * cos(x);
        sumH += w * amp;
        sumA += amp;
        // Drag: pull the sample point along the wave's slope, so later, smaller
        // waves ride and crowd the crests of the earlier, bigger ones.
        p -= normalize(k + 1e-4) * dw * amp * sDrag;
        freq *= 1.19;
        amp *= gFalloff;
        speed *= 1.06;
        ang += 2.39996;
    }
    return sumH / sumA;
}

/** The swell as a 2D pattern (its shell wrapper): gCount waves, height 0..1. */
float ocSeaField(vec2 p) {
    return ocWaves(p, gCount);
}

/** The ground pattern ocSeaField through lib_shell's hooks: exactly ocSeaField(uv) at rest, and ocSeaField read once, in a loop the compiler cannot unroll. */
float ocSeaFieldGrownW(vec2 uv) {
    shellStart2(SHELL_SPAWN, SHELL_FRACTAL, SHELL_FRONT, SHELL_BACK);
    float r = float(0.0);
    for (int i = SHELL_FROM; i < SHELL_PASSES(6); i++) {
        if (!shellPass2(i)) continue;
        float v = ocSeaField(shellAt2(uv, i, SHELL_GROUND2));
        r = i == 0 ? v : shellBlend2(r, v, shellWeight2(i));
    }
    return r;
}

/**
 * The kick's ring wave at p: a short wave packet on the circle of radius gRingR.
 * It bends the normals only, not the marched surface: the shading and the
 * reflections carry it, and the march costs what it did.
 */
float ocRing(vec2 p) {
    float x = length(p - gRingAt) - gRingR;
    return gRingA * exp(-x * x * 0.35) * cos(x * 2.2);
}

float ocHeight(vec2 p, int count) {
    gCount = count;
    return OC_SEA_Y + gAmp * ocSeaFieldGrownW(p);
}

vec3 ocNormal(vec2 p, float eps) {
    float h = ocHeight(p, OC_NRM_WAVES) + ocRing(p);
    float hx = ocHeight(p + vec2(eps, 0.0), OC_NRM_WAVES) + ocRing(p + vec2(eps, 0.0));
    float hz = ocHeight(p + vec2(0.0, eps), OC_NRM_WAVES) + ocRing(p + vec2(0.0, eps));
    return normalize(vec3(h - hx, eps, h - hz));
}

float ocNoise2(vec2 p) {
    vec2 f = floor(p);
    vec2 t = p - f;
    t = t * t * (3.0 - 2.0 * t);
    ivec3 i = ivec3(ivec2(f), 7);
    float a = hashCell(i);
    float b = hashCell(i + ivec3(1, 0, 0));
    float c = hashCell(i + ivec3(0, 1, 0));
    float d = hashCell(i + ivec3(1, 1, 0));
    return mix(mix(a, b, t.x), mix(c, d, t.x), t.y);
}

float ocFbm2(vec2 p) {
    float s = 0.0;
    float a = 0.5;
    for (int i = 0; i < 5; i++) {
        s += a * ocNoise2(p);
        p = mat2(1.6, 1.2, -1.2, 1.6) * p + 3.1;
        a *= 0.5;
    }
    return s / 0.96875;
}

vec3 gMoonDir;

vec3 neon(float t) {
    vec3 c = 0.5 + 0.5 * cos(6.2831853 * (t + gTone + vec3(0.60, 0.78, 0.98)));
    c = c * c * c * vec3(1.1, 1.0, 1.35) + vec3(0.02, 0.0, 0.06);
    return neonPal(c, t + gTone);
}

/** The neon mandala: rings, petals and spokes folded into 12 mirrored wedges. */
vec3 ocMandala(vec2 p) {
    float r = length(p);
    float a = atan(p.y, p.x);
    float seg = 6.2831853 / sWedges;
    float fa = abs(mod(a + uTime * 0.05, seg) - 0.5 * seg);
    vec2 q = vec2(cos(fa), sin(fa)) * r;
    float lr = log(max(r, 1e-4));
    vec3 col = vec3(0.0);
    // Rings flowing outward.
    float ring = abs(fract(lr * 3.0 - uTime * 0.15) - 0.5);
    col += neon(0.1 + lr * 0.3) * exp(-ring * 30.0) * 0.8;
    // Petals: curves r = R (1 + cos(k fa)) at a few radii.
    for (int i = 0; i < 4; i++) {
        float fi = float(i);
        float R = 0.08 * pow(1.75, fi);
        float petal = R * (1.0 + 0.55 * cos(fa * (4.0 + 2.0 * fi) * 1.0 + uTime * 0.1 * (fi - 1.5)));
        float d = abs(r - petal) / R;
        col += neon(0.25 * fi + 0.4) * exp(-d * 24.0) * 1.2;
        float d2 = abs(q.y - q.x * tan(0.2 + 0.1 * fi)) / max(r, 1e-3);
        col += neon(0.25 * fi + 0.7) * exp(-d2 * 160.0) * smoothstep(R * 0.5, R, r) * (1.0 - smoothstep(R * 1.2, R * 2.2, r)) * 0.3;
    }
    col += neon(0.55) * exp(-r * 18.0) * 1.5;
    return col * (1.0 - smoothstep(0.45, 0.75, r));
}

/** The pattern ocMandala through lib_shell's hooks: exactly ocMandala(uv) at rest, and ocMandala read once, in a loop the compiler cannot unroll. */
vec3 ocMandalaGrown(vec2 uv) {
    shellStart2(SHELL_SPAWN, SHELL_FRACTAL, SHELL_FRONT, SHELL_BACK);
    vec3 r = vec3(0.0);
    for (int i = SHELL_FROM; i < SHELL_PASSES(6); i++) {
        if (!shellPass2(i)) continue;
        vec3 v = ocMandala(shellAt2(uv, i, SHELL_ROUND2));
        r = i == 0 ? v : shellBlend2(r, v, shellWeight2(i));
    }
    return r;
}

vec3 ocSky(vec3 d) {
    float up = max(d.y, 0.0);
    vec3 col = mix(vec3(0.07, 0.02, 0.16), vec3(0.008, 0.004, 0.03), pow(up, 0.5));
    col += vec3(0.10, 0.02, 0.18) * exp(-up * 9.0);
    // Neon ribbons hanging in the sky: bright folded curtains.
    float ax = atan(d.x, d.z);
    for (int i = 0; i < 3; i++) {
        float fi = float(i);
        float y = 0.18 + 0.12 * fi + 0.05 * sin(ax * (3.0 + fi) + uTime * 0.2 + fi * 2.0) + 0.03 * sin(ax * 11.0 - uTime * 0.3);
        float dy = d.y - y;
        float band = exp(-dy * dy * 1600.0) + 0.25 * exp(-max(-dy, 0.0) * 30.0) * step(dy, 0.0) * smoothstep(0.0, 0.1, d.y);
        // Root, fifth and third of the key: each curtain swells with its own note.
        float note = sndChroma(SND_KEY_ROOT + (i == 0 ? 0.0 : i == 1 ? 7.0 : 4.0));
        col += neon(0.2 * fi + ax * 0.15) * band * (0.35 - 0.08 * fi) * (0.6 + 0.9 * note);
    }
    // The portal over the horizon.
    vec3 tangent = normalize(cross(gMoonDir, vec3(0.0, 1.0, 0.0)));
    vec3 bitan = cross(tangent, gMoonDir);
    float md = dot(d, gMoonDir);
    if (md > 0.0) {
        vec2 mp = vec2(dot(d, tangent), dot(d, bitan)) / md / (gPortal * 0.7);
        col += ocMandalaGrown(mp) * (0.6 + 0.8 * gPortal) * smoothstep(0.015, 0.12, d.y);
    }
    col += neon(0.55) * pow(max(md, 0.0), 30.0) * 0.25 * gPortal;
    // Three beads orbiting the portal, a turn every four bars; the snare shoves the orbit out.
    if (md > 0.7) {
        vec2 mp = vec2(dot(d, tangent), dot(d, bitan)) / md / (gPortal * 0.7);
        float orbit = 0.66 + 0.1 * sndShaped(SND_SNARE_ENV);
        for (int i = 0; i < 3; i++) {
            float a = 6.2831853 * (0.25 * gBar + float(i) / 3.0);
            vec2 b = orbit * vec2(cos(a), 0.55 * sin(a));
            vec2 q = mp - b;
            col += neon(0.15 + 0.33 * float(i)) * (exp(-dot(q, q) * 1500.0) * 1.6 + exp(-dot(q, q) * 160.0) * 0.3);
        }
    }
    // The ringed planet: the section picks its side, height and tilt; two moons ride the bar clock.
    float sec = floor(SND_SECTION_ID + 0.5);
    float side = mod(sec, 2.0) < 0.5 ? -1.0 : 1.0;
    vec3 pd = normalize(vec3(side * (0.42 + 0.14 * hash11(sec + 3.0)), 0.27 + 0.16 * hash11(sec + 9.0), 1.0));
    float pf = dot(d, pd);
    if (pf > 0.9) {
        vec3 px = normalize(cross(pd, vec3(0.0, 1.0, 0.0)));
        vec3 py = cross(px, pd);
        vec2 q = vec2(dot(d, px), dot(d, py)) / pf / 0.085;
        float tilt = 0.6 * (hash11(sec + 17.0) - 0.5);
        q = mat2(cos(tilt), -sin(tilt), sin(tilt), cos(tilt)) * q;
        float r = length(q);
        float disc = 1.0 - smoothstep(0.96, 1.02, r);
        float shade = clamp(dot(vec3(q, sqrt(max(1.0 - r * r, 0.0))), vec3(-0.6, 0.5, 0.62)), 0.0, 1.0);
        vec3 body = neon(0.35 + 0.05 * sin(q.y * 9.0)) * (0.08 + 0.75 * shade);
        col = mix(col, body, disc);
        float rr = length(q * vec2(1.0, 3.6));
        float ring = smoothstep(1.3, 1.4, rr) * (1.0 - smoothstep(2.0, 2.15, rr)) * (q.y < 0.0 || r > 1.0 ? 1.0 : 0.0);
        col = mix(col, neon(0.7 + rr * 0.2) * 0.8, ring * (0.45 + 0.3 * sin(rr * 30.0)));
        for (int i = 0; i < 2; i++) {
            float fi = float(i);
            float a = 6.2831853 * (gBar / (3.0 + 2.0 * fi) + 0.4 * fi);
            vec2 m = q - vec2(cos(a), 0.32 * sin(a)) * (2.6 + 0.8 * fi);
            float behind = sin(a) > 0.0 ? 1.0 - disc : 1.0;
            col += vec3(0.8, 0.85, 1.0) * (1.0 - smoothstep(0.12, 0.2, length(m))) * behind * 0.7;
        }
    }
    // One shooting star a beat, falling as the beat runs; the hats light it.
    float beat = floor(SND_BEAT_COUNT);
    float bp = clamp(SND_BEAT_PHASE, 0.0, 1.0);
    if (d.z > 0.3 && d.y > 0.05) {
        vec2 sp = d.xy / d.z;
        vec2 a = vec2(hash11(beat * 7.13) * 1.8 - 0.9, 0.42 + 0.4 * hash11(beat * 3.71));
        vec2 v = vec2(hash11(beat * 1.37) < 0.5 ? -0.55 : 0.55, -0.28);
        vec2 head = a + v * bp;
        vec2 tail = head - v * 0.3 * bp;
        vec2 ab = head - tail;
        float h = clamp(dot(sp - tail, ab) / max(dot(ab, ab), 1e-5), 0.0, 1.0);
        float dist = length(sp - tail - ab * h);
        col += vec3(0.75, 0.85, 1.0) * exp(-dist * 320.0) * h * (1.0 - bp) * (0.25 + 1.5 * neonSparkle());
    }
    // Neon peaks standing on the far shore, clear of the portal's mouth.
    if (d.y < 0.14) {
        float x = ax * 7.0;
        float i = floor(x);
        float peak = mix(hash11(i + 40.0), hash11(i + 41.0), x - i);
        float x3 = x * 3.0;
        peak += 0.3 * mix(hash11(floor(x3) + 90.0), hash11(floor(x3) + 91.0), fract(x3));
        float top = 0.085 * peak * smoothstep(0.12, 0.6, abs(ax));
        if (d.y < top) col = mix(vec3(0.02, 0.004, 0.05), neon(0.55) * 0.12, smoothstep(top - 0.05, 0.0, d.y));
        col += neon(0.15 + 0.2 * peak) * exp(-abs(d.y - top) * 500.0) * step(0.004, top) * 0.55;
    }
    // Faint stars.
    if (d.y > 0.0) {
        vec3 p = d * 220.0;
        vec3 c = floor(p);
        float h = hash13(c);
        if (h > 0.95) {
            vec3 q = p - c - 0.5;
            col += vec3(0.7, 0.8, 1.0) * (h - 0.95) * 20.0 * exp(-dot(q, q) * 30.0) * 0.4;
        }
    }
    return col;
}

/** Places the droplets and the obelisks for this frame (eye already rebased). */
void ocStage(vec3 ro, float build, float surge) {
    float sec = floor(SND_SECTION_ID + 0.5);
    float spread = 1.0 + 0.9 * clamp(SND_STEREO_WIDTH, 0.0, 1.0);
    // One read of each band, shared by a droplet and an obelisk.
    vec4 bands = clamp(0.5 * vec4(sndEq(0.08), sndEq(0.35), sndEq(0.62), sndEq(0.9)), 0.0, 1.2);
    for (int i = 0; i < OC_DROPS; i++) {
        float fi = float(i);
        float h = hash11(fi * 5.31 + sec * 0.77 + 1.0);
        // A leap every one or two bars; gravity's parabola over it.
        float phase = fract(gBar * (i < 2 ? 1.0 : 0.5) + h);
        float arc = 4.0 * phase * (1.0 - phase);
        float band = bands[i];
        float high = (1.2 + 2.2 * band) * (1.0 - 0.7 * build) * (1.0 + 0.9 * surge);
        float r = 0.26 + 0.2 * hash11(fi + 2.0);
        float x = (fi - 1.5) * 1.6 * spread + 0.6 * (h - 0.5);
        float z = 7.0 + 6.0 * hash11(fi * 2.9 + sec) + 1.5 * (phase - 0.5);
        float y = OC_SEA_Y + gAmp * 0.55 + high * arc + 2.4 * build + r * 0.5;
        float near = smoothstep(0.12, 0.0, min(phase, 1.0 - phase)) * (1.0 - build);
        gSquash[i] = 1.0 - 0.45 * near;
        gDrop[i] = vec4(ro.x + x, y, ro.z + z, r * (1.0 + 0.25 * near));
        gLand[i] = phase;
    }
    for (int i = 0; i < OC_STONES; i++) {
        float fi = float(i);
        float h = hash11(fi * 3.17 + sec * 2.3 + 5.0);
        // Ahead of the eye by 3..67: the 64 period closes the travel wrap.
        float zr = mod(fi * (64.0 / float(OC_STONES)) + 5.0 * h - ro.z, 64.0) + 3.0;
        float side = mod(fi, 2.0) < 0.5 ? -1.0 : 1.0;
        float x = side * (4.6 + 7.0 * hash11(fi + sec * 1.7));
        float band = bands[i];
        float tall = (2.0 + 2.0 * h + 2.6 * band + 1.5 * surge) * smoothstep(67.0, 52.0, zr);
        gStone[i] = vec4(x, ro.z + zr, 0.35 + 0.35 * hash11(fi + 11.0), OC_SEA_Y + tall);
    }
}

/** A cheap surround for the cast's own chrome. */
vec3 ocEnv(vec3 d) {
    vec3 col = mix(vec3(0.09, 0.02, 0.17), vec3(0.01, 0.005, 0.05), clamp(d.y * 1.4, 0.0, 1.0));
    col += neon(0.55) * pow(max(dot(d, gMoonDir), 0.0), 8.0) * 0.9 * gPortal;
    col += neon(0.2) * exp(-abs(d.y - 0.12) * 18.0) * 0.45;
    if (d.y < 0.0) col = mix(col, neon(0.85) * 0.14, clamp(-d.y * 3.0, 0.0, 1.0));
    return col;
}

/**
 * The nearest of the cast along ro + rd * t, closer than tMax: rgb its
 * colour, a its distance (tMax when nothing is hit).
 */
vec4 ocCast(vec3 ro, vec3 rd, float tMax) {
    float best = tMax;
    int drop = -1;
    int stone = -1;
    for (int i = 0; i < OC_DROPS; i++) {
        vec3 k = vec3(1.0, 1.0 / gSquash[i], 1.0);
        vec3 o = (ro - gDrop[i].xyz) * k;
        vec3 v = rd * k;
        float a = dot(v, v);
        float b = dot(o, v);
        float disc = b * b - a * (dot(o, o) - gDrop[i].w * gDrop[i].w);
        if (disc <= 0.0) continue;
        float t = (-b - sqrt(disc)) / a;
        if (t > 0.05 && t < best) {
            best = t;
            drop = i;
        }
    }
    vec3 inv = 1.0 / (rd + vec3(equal(rd, vec3(0.0))) * 1e-5);
    for (int i = 0; i < OC_STONES; i++) {
        vec4 s = gStone[i];
        float y0 = OC_SEA_Y - 1.0;
        vec3 c = vec3(s.x, 0.5 * (s.w + y0), s.y);
        vec3 half_ = vec3(s.z, 0.5 * (s.w - y0), s.z);
        vec3 t0 = (c - half_ - ro) * inv;
        vec3 t1 = (c + half_ - ro) * inv;
        vec3 lo = min(t0, t1);
        vec3 hi = max(t0, t1);
        float tn = max(lo.x, max(lo.y, lo.z));
        float tf = min(hi.x, min(hi.y, hi.z));
        if (tn < tf && tn > 0.05 && tn < best) {
            best = tn;
            stone = i;
            drop = -1;
        }
    }
    if (stone >= 0) {
        vec4 s = gStone[stone];
        vec3 q = ro + rd * best - vec3(s.x, 0.0, s.y);
        float fi = float(stone);
        float ex = s.z - abs(q.x);
        float ez = s.z - abs(q.z);
        float et = s.w - q.y;
        // Lit where two faces meet.
        float second = max(min(ex, ez), min(max(ex, ez), et));
        float aa = best * 0.004 + 0.015;
        float edge = 1.0 - smoothstep(aa, aa * 2.5, second);
        vec3 n = vec3(0.0, 1.0, 0.0);
        if (et > 0.002) n = ex < ez ? vec3(sign(q.x), 0.0, 0.0) : vec3(0.0, 0.0, sign(q.z));
        vec3 col = ocEnv(reflect(rd, n)) * 0.6 + vec3(0.012, 0.004, 0.025);
        vec3 lamp = neon(0.12 + 0.13 * fi);
        col += lamp * edge * 1.2 * neonGlow();
        // A light ring climbing the stone once a beat, and slit windows up its faces.
        float up = (q.y - OC_SEA_Y) / max(s.w - OC_SEA_Y, 0.1);
        float climb = up - fract(SND_BEAT_PHASE + 0.17 * fi);
        col += lamp * exp(-climb * climb * 180.0) * 0.8;
        col += lamp * step(0.72, fract(q.y * 2.0)) * step(min(ex, ez), s.z * 0.45) * (1.0 - edge) * 0.14;
        col = mix(col, vec3(0.07, 0.015, 0.14), 1.0 - exp(-best * sFog * 0.8));
        return vec4(col, best);
    }
    if (drop >= 0) {
        vec3 n = normalize((ro + rd * best - gDrop[drop].xyz) * vec3(1.0, 1.0 / (gSquash[drop] * gSquash[drop]), 1.0));
        float cosV = max(dot(n, -rd), 0.0);
        vec3 irid = 0.5 + 0.5 * cos(6.2831853 * (cosV * 0.9 + gTone + 0.19 * float(drop) + vec3(0.0, 0.33, 0.67)));
        vec3 col = ocEnv(reflect(rd, n)) * mix(vec3(1.0), irid * 1.8, 0.6) * 1.4;
        col += irid * pow(1.0 - cosV, 2.0) * 0.8 * neonGlow();
        col += vec3(1.0, 0.95, 1.0) * pow(max(dot(n, normalize(vec3(-0.4, 0.7, -0.3))), 0.0), 50.0);
        return vec4(col, best);
    }
    return vec4(0.0, 0.0, 0.0, tMax);
}

/** What ocSky holds just over the horizon (gradient and portal glow), without summing the whole sky again. */
vec3 ocHaze(vec3 d) {
    vec3 col = mix(vec3(0.07, 0.02, 0.16), vec3(0.008, 0.004, 0.03), 0.122) + vec3(0.087, 0.0175, 0.157);
    return col + neon(0.55) * pow(max(dot(d, gMoonDir), 0.0), 30.0) * 0.25 * gPortal;
}

void main() {
    // ---- shape inputs: each normalized input mapped to its range, here only (see the header).
    sGeo = int(floor(shellMap(shellKnob(1), 6.0, float(OC_GEO_WAVES), 16.0) + 0.5));
    sIso = shellMap(shellKnob(1), 4.0, 7.0, 11.0);
    sDrag = shellMap(shellKnob(2), 0.15, 0.38, 0.6);
    sWedges = 2.0 * floor(shellMap(shellKnob(3), 4.0, 6.0, 8.0) + 0.5);
    sMoonY = shellMap(shellKnob(3), 0.08, 0.16, 0.28);
    float sAmp = shellMap(shellKnob(4), 0.3, 0.45, 0.65);
    sFog = shellMap(shellKnob(5), 0.03, 0.02, 0.012);

    vec2 uv = view();
    vec3 ro;
    vec3 rd;
    camFly(uv, ro, rd);
    ro.z = mod(ro.z, 64.0);
    // The ground's grow hooks (lib_shell's its shell wrapper) open round the eye where it stands on it.
    shellSetup2(ro.xz, 5.0);

    // The six looks the sea was drawn around, each 0..1 with 0.5 as tuned,
    // now driven: see "what moves it" above.
    float surge = neonSurge();
    float quiet = neonQuiet();
    float glow = neonGlow();
    float kPulse = clamp(0.1 + 0.9 * neonKick() + 0.4 * surge, 0.0, 1.0) * (1.0 - 0.7 * quiet);
    float kTex = clamp(mix(0.5, 1.0, neonForm()) + 0.35 * neonChaos(), 0.0, 1.0);
    float kFlow = clamp(0.5 + 0.5 * neonFlow() + 0.4 * (neonWeight() - 0.5), 0.0, 1.0);
    float kBuild = clamp(0.4 + 0.6 * neonBuild() + 0.6 * surge, 0.0, 1.0);
    float kSpace = clamp(0.5 + 0.45 * quiet - 0.4 * surge, 0.0, 1.0);

    // Note & key reactions' style knobs ride on top (lib_neon).
    kPulse = clamp(kPulse + neonKnob(0), 0.0, 1.0);
    kTex = clamp(kTex + neonKnob(1), 0.0, 1.0);
    kFlow = clamp(kFlow + neonKnob(2), 0.0, 1.0);
    kBuild = clamp(kBuild + neonKnob(4), 0.0, 1.5);
    kSpace = clamp(kSpace + neonKnob(5), 0.0, 1.0);

    gTime = uTime * 0.45 + SND_BASS_TIME * 0.6;
    gAmp = sAmp * (0.7 + 1.1 * kFlow);
    gFalloff = mix(0.66, 0.78, kTex);
    gTone = 0.3 + neonKeyTurn() + 0.6 * neonKnob(3);
    gPortal = mix(0.55, 1.15, kBuild);
    gMoonDir = normalize(vec3(0.0, sMoonY, 1.0));

    ro.y = max(ro.y + 0.4 + 1.6 * kSpace, ocHeight(ro.xz, sGeo) + 0.6);
    // Look down a touch as the eye climbs, so the sea keeps the frame.
    rd = normalize(rd + vec3(0.0, -0.12 * kSpace, 0.0));
    gBar = floor(SND_BAR_COUNT) + clamp(SND_BAR_PHASE, 0.0, 1.0);
    float kick = sndShaped(clamp(SND_KICK_ENV, 0.0, 1.0)) * (1.0 - quiet);
    gRingAt = ro.xz + vec2(0.0, 11.0);
    gRingR = 0.6 + 15.0 * (1.0 - clamp(kick, 0.0, 1.0));
    gRingA = 0.5 * smoothstep(0.02, 0.5, kick);
    ocStage(ro, neonBuild(), surge);
    float top = OC_SEA_Y + gAmp;

    vec3 col;
    float seaT = OC_FAR;
    if (rd.y >= -0.0005) {
        col = ocSky(rd);
        seaT = 1.0e4;
    } else {
        float t = max((ro.y - top) / -rd.y, 0.0);
        float tPrev = t;
        float gPrev = 1.0;
        bool hit = false;
        for (int i = 0; i < OC_MAX_STEPS; i++) {
            if (float(i) >= uSteps) break;
            vec3 p = ro + rd * t;
            float g = p.y - ocHeight(p.xz, sGeo);
            if (g < 0.0) {
                t = mix(tPrev, t, gPrev / (gPrev - g));
                hit = true;
                break;
            }
            if (t > OC_FAR) break;
            tPrev = t;
            gPrev = g;
            t += max(g / (0.9 + abs(rd.y)) * 0.9, 0.006 * t + 0.01);
        }
        if (!hit) t = min(t, OC_FAR);
        vec3 p = ro + rd * t;
        seaT = hit ? t : 1.0e4;

        float eps = 0.015 + 0.012 * t;
        vec3 n = ocNormal(p.xz, eps);
        n = normalize(mix(n, vec3(0.0, 1.0, 0.0), smoothstep(3.0, 35.0, t) * 0.88));

        float cosV = max(dot(n, -rd), 0.0);
        float fres = 0.55 + 0.45 * pow(max(1.0 - cosV, 0.0), 5.0);
        vec3 refl = reflect(rd, n);
        refl.y = abs(refl.y);
        vec3 env = ocSky(refl);
        // The cast, mirrored.
        if (t < 24.0) {
            vec4 mirrored = ocCast(p, refl, 30.0);
            if (mirrored.a < 30.0) env = mirrored.rgb;
        }

        float hRel = (p.y - OC_SEA_Y) / max(gAmp, 1e-3);
        // Thin film: interference colour from the view angle and a film
        // thickness that varies with the swell, so slopes band into
        // orange-green-purple like oil on chrome.
        float film = 1.2 + 1.6 * hRel + 0.6 * sin(p.x * 0.7 + p.z * 0.4);
        vec3 irid = 0.5 + 0.5 * cos(6.2831853 * (film * (0.4 + cosV) + gTone + 0.3 * SND_CHORD_HUE + vec3(0.0, 0.33, 0.67)));
        vec3 chrome = env * fres * mix(vec3(1.0), irid * 1.4, 0.55);
        chrome += irid * vec3(0.05, 0.02, 0.09) * (0.5 + hRel);

        // Neon contour lines running along the swell: the pulse lights them.
        float iso = hRel * sIso - gTime * 0.3;
        float isoW = fwidth(iso);
        float isoLine = 1.0 - smoothstep(0.0, max(isoW * 1.5, 0.02), abs(fract(iso) - 0.5) * 2.0 - 0.0) ;
        isoLine *= (1.0 - smoothstep(10.0, 40.0, t)) * (1.0 - smoothstep(0.1, 0.35, isoW));
        chrome += neon(0.3 + hRel * 0.4) * isoLine * (0.08 + 0.9 * kPulse) * 0.6 * glow;
        // Crests glow from within, and glint on the hats.
        chrome += neon(0.5) * smoothstep(0.75, 1.0, hRel) * (0.05 + 0.25 * kPulse) * glow;
        float glint = pow(max(dot(refl, normalize(vec3(0.2, 0.3, 1.0))), 0.0), 60.0) * step(0.85, hRel);
        chrome += vec3(1.0, 0.95, 1.0) * glint * neonSparkle() * 2.0;
        // The kick wave's crest carries light, and every landing leaves a spreading ring.
        float crest = length(p.xz - gRingAt) - gRingR;
        chrome += neon(0.15) * exp(-crest * crest * 4.0) * gRingA * 1.1 * glow;
        for (int i = 0; i < OC_DROPS; i++) {
            float age = gLand[i];
            float x = length(p.xz - gDrop[i].xz) - (0.3 + 3.2 * age);
            float fade = (1.0 - age) * (1.0 - age) * (1.0 - neonBuild());
            chrome += neon(0.2 + 0.17 * float(i)) * exp(-x * x * 22.0) * fade * 0.7 * glow;
        }
        col = chrome;

        // Violet haze toward the horizon.
        float fog = 1.0 - exp(-t * sFog);
        col = mix(col, ocHaze(normalize(vec3(rd.x, 0.015, rd.z))) * 0.8 + vec3(0.04, 0.0, 0.08), fog * 0.8);
    }

    vec4 cast_ = ocCast(ro, rd, min(seaT, OC_FAR));
    if (cast_.a < min(seaT, OC_FAR)) col = cast_.rgb;

    fragColor = vec4(neonFinish(col, 1.5), 1.0);
}

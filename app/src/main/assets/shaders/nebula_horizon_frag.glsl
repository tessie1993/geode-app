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

// Nebula Horizon: the hole in the record.
//
// Shapes: a warped disc of ring patterns round a wormhole, lensed into itself.
// A great engraved disc, cut like a record and inlaid like a clock, plays round a hole in space. Light bends round
// the hole (every ray is walked along its own geodesic), so the far half of the disc stands up over the hole and
// its underside hangs below, and the striped sky is drawn into rings. The hole does not end: it is the mouth of
// a wormhole. A ray that falls in comes out of a second mouth, turned about, in another universe with other
// inks, another sky and a disc of its own, and goes on bending there. So the dark middle is a window.
// One liquid pattern, warp fed by warp, lies over the whole frame, both skies and the disc: bands run from the sky across the
// outline of a form and bend over it. How far the forms sink into it, and how far it is mirrored, turns with the
// bars; a beat sends one ring out through all of it, bass drives the bands on, hats light the threads between.
// The eye travels all the while: round, in and out, up and down.
//
// Music: each ring of the disc is an instrument - one is cut with the waveform, one is the spectrum standing as
// teeth, one the twelve notes as pearls, the rest turn like gears against each other on the beat; kick - a wave
// runs out through the disc; snare - the mouth flinches; mids - the disc warps, inner rings tipping one way and
// outer the other; build - bar by bar the disc warps into a gyroscope, and the mouth opens; drop - the mouth
// swallows the eye, and you stand in the other universe at the middle of its disc until it lets you go.
// Knobs: 0 PULSE "Record ripple", 1 TEXTURE "Groove depth", 2 FLOW "Gear twist", 3 TONE "Ink colours",
// 4 BUILD "Warp the disc", 5 SPACE "Lean over it".
// Complexity winds the warp, Chaos and Warp ruffle the disc, Energy the height of the ripple.
// Cost: at most 72 steps of a few dozen operations; the disc's pattern is read only where a ray crosses it.

#define HZ_STEPS 72
#define HZ_IN 1.75
#define HZ_RINGS 9.0

float gKey;
float gT;
float gBeats;
float gWarpA;
float gTwistW;
float gWave;
float gFront;
float gRuff;
float gRelief;
float gFlowK;
float gHat;
float gSpin;
/** The middle of the second world's disc, and how large it is cut. */
vec2 gMid;
float gCut;
/** How far the second world's disc lies under its mouth's middle. */
float gFloor;
float gOut;
float gNotes[12];

/** The inks of universe s (0 or 1). */
vec3 hzCol(float t, float s) {
    vec3 c = nebRich(pal(gKey + t + 0.30 * s), 0.4);
    return c;
}

/** The disc's height over its plane at p (its own frame), universe s: a warp that turns with radius, and waves. */
float hzHeight(vec2 p, float r, float s) {
    float a = gTwistW * r - gT * 0.35 + 2.0 * s;
    float h = gWarpA * smoothstep(1.2, 3.5, r) * (p.x * cos(a) + p.y * sin(a)) * 0.55;
    float w = (r - gFront) / 0.5;
    h += gWave * exp(-w * w);
    if (s > 0.5) {
        // The second world's is a floor of slow rings of swell, rising into a bowl.
        float q = length(p - gMid);
        h = 0.2 * h - gFloor + 0.16 * sin(q * 1.3 - gBeats * 1.5708) * smoothstep(1.0, 5.0, q) + 0.010 * q * q * (1.0 - smoothstep(20.0, 60.0, q));
    }
    h += gRuff * sin(r * 5.0 - gT * 1.5) * sin(4.0 * (p.x * 0.7 + p.y)) * 0.2;
    return h;
}

/** Soft step over a pixel's width w. */
float hzStep(float e, float w) {
    return smoothstep(-w, w, e);
}

/** The engraving at disc point p: colour, and in `bump` the lie of the relief (radial, along the ring). */
vec3 hzDisc(vec2 p, float r, float s, float foot, float footR, out vec2 bump) {
    float x = (r - HZ_IN) / (gOut - HZ_IN) * HZ_RINGS;
    float ring = clamp(floor(x), 0.0, HZ_RINGS - 1.0);
    float f = x - ring;
    float wide = (gOut - HZ_IN) / HZ_RINGS;
    float kind = mod(ring + 2.0 * s, 6.0);
    float dir = mod(ring, 2.0) < 0.5 ? 1.0 : -1.0;
    // Gears: each ring steps with the beat, the inner ones quicker.
    float b = gBeats * 0.25 * dir;
    float tick = floor(b) + smoothstep(0.0, 0.5, fract(b));
    float a = atan(p.y, p.x) + gSpin + (gT * 0.05 * dir + tick * NEB_TAU / 12.0) * (1.0 + gFlowK);
    float u = a / NEB_TAU;
    float fw = footR / wide;
    vec3 ivory = mix(vec3(1.0, 0.95, 0.88), hzCol(-0.05, s), 0.08);
    vec3 lacquer = hzCol(0.22 + 0.05 * ring - (0.27 + 0.03 * ring) * s, s) * (0.45 + 0.2 * s) + vec3(0.02, 0.0, 0.05);
    vec3 gold = mix(vec3(1.0, 0.74, 0.34), hzCol(0.1, s), 0.15);
    vec3 ink = hzCol(-0.14 + 0.05 * ring, s);
    vec3 col = ink;
    bump = vec2(0.0);
    float m = f - 0.5;
    if (kind < 0.5) {
        // The groove: the waveform, cut three times over.
        float n = abs(fract(u * 3.0) * 2.0 - 1.0);
        float y = 0.27 * sndWave(0.02 + 0.96 * n) * smoothstep(0.0, 0.12, n) * smoothstep(1.0, 0.88, n);
        float d = abs(m - y);
        float g = 1.0 - smoothstep(0.045, 0.06 + fw, d);
        float fine = 0.5 + 0.5 * cos(f * NEB_TAU * 12.0);
        col = mix(lacquer * (1.0 + 0.8 * fine * (1.0 - smoothstep(0.03, 0.1, fw))), gold * 1.2, g);
        bump.x = -sign(m - y) * g;
    } else if (kind < 1.5) {
        // Teeth: the spectrum, forty-eight to a third of the way round.
        float c = u * 96.0;
        float cell = floor(c);
        float k = abs(mod(cell, 48.0) - 23.5) / 24.0;
        float v = 0.08 + 0.86 * clamp(sndSpectrum(0.06 + 0.84 * k), 0.0, 1.0);
        float side = abs(fract(c) - 0.5);
        float aw = foot * 96.0 / (NEB_TAU * r);
        float in1 = (1.0 - smoothstep(0.34 - aw, 0.34 + aw, side)) * (1.0 - hzStep(f - v, fw + 0.01));
        col = mix(lacquer, mix(ink, ivory, f), in1);
        bump = vec2(0.0, (fract(c) - 0.5) * 2.0) * in1;
    } else if (kind < 2.5) {
        // Pearls: the twelve notes, twice round, each as large as it is loud.
        float c = u * 24.0;
        float cell = floor(c);
        float note = gNotes[int(mod(cell, 12.0))];
        vec2 q = vec2(m * wide, (fract(c) - 0.5) * NEB_TAU * r / 24.0);
        float R = wide * (0.17 + 0.27 * note);
        float d = length(q);
        float in1 = 1.0 - hzStep(d - R, foot + 0.004);
        float halo = 1.0 - hzStep(abs(d - R - 0.05) - 0.012, foot);
        vec3 bed = mix(ivory, ink, 0.25);
        vec3 pearl = hzCol(mod(cell, 12.0) / 12.0, s) * (0.7 + 0.9 * note);
        col = mix(mix(bed, gold, halo), pearl, in1);
        bump = q / max(R, 0.01) * in1;
    } else if (kind < 3.5) {
        // Scales, three rows deep, overlapping.
        float n = 36.0;
        float row = floor(f * 3.0);
        float c = u * n + 0.5 * mod(row, 2.0);
        vec2 q = vec2(fract(f * 3.0), (fract(c) - 0.5) * 2.0);
        float d = length(q - vec2(-0.15, 0.0));
        float aw = fw * 3.0 + 0.02;
        float in1 = 1.0 - hzStep(d - 0.98, aw);
        float edge = 1.0 - hzStep(abs(d - 0.98) - 0.07, aw);
        col = mix(ink.gbr * 0.6, mix(hzCol(0.42 + 0.05 * row, s), ivory, 0.35 * q.x), in1);
        col = mix(col, gold, edge);
        bump = vec2(q.x, q.y) * in1 * 0.7;
    } else if (kind < 4.5) {
        // Checks, sheared into a whirl.
        float c = u * 30.0 + f * 1.5;
        float aw = foot * 30.0 / (NEB_TAU * r) + fw;
        float sx = hzStep(abs(fract(c) - 0.5) - 0.25, aw) * 2.0 - 1.0;
        float sy = hzStep(abs(fract(f * 2.0) - 0.5) - 0.25, 2.0 * aw) * 2.0 - 1.0;
        col = mix(lacquer, ivory, 0.5 + 0.5 * sx * sy);
    } else {
        // Chevrons running with the bar.
        float c = u * 40.0 + abs(m) * 2.4 - gBeats * 0.5 * dir;
        float aw = foot * 40.0 / (NEB_TAU * r) + 2.4 * fw;
        float in1 = hzStep(abs(fract(c) - 0.5) - 0.25, aw);
        col = mix(ink, ivory, in1);
        bump = vec2(0.0, sign(fract(c) - 0.5)) * in1 * 0.6;
    }
    // Every ring sits in a gilt channel.
    float rim = min(f, 1.0 - f);
    float gilt = 1.0 - hzStep(rim - 0.07, fw + 0.01);
    col = mix(col, gold, gilt);
    bump = mix(bump, vec2(f < 0.5 ? -1.0 : 1.0, 0.0), gilt);
    // Too fine for the pixel: the ring's mean.
    col = mix(col, mix(ivory, ink, 0.55) * 0.85, smoothstep(0.35, 1.1, max(fw, foot * 0.6)));
    bump *= 1.0 - smoothstep(0.15, 0.6, fw);
    return col;
}

/** How far the forms are given over to the flow, and how far the flow is mirrored: both come and go with the song. */
float gMelt1;
float gMirror;
float gRush;
/** Where the beat's ring starts in the flow, how far out it is by now, how strong; how bright the threads are. */
vec3 gAim = vec3(0.0, 1.0, 0.0);
vec2 gRing;
float gLine;

/**
 * The flow: one liquid pattern in every direction, warp fed by warp, that covers world and forms alike. A form
 * asks for it along the ray pushed by its normal, not at all at its outline, so the bands run on across the edge
 * and bend over what is there.
 */
vec3 hzFlow(vec3 d, float s0) {
    // Wound round the pole like cream in a cup.
    d.xz = nebRot(3.4 * d.y + 0.08 * gT) * d.xz;
    d.x = mix(d.x, sqrt(d.x * d.x + 0.01), gMirror);
    vec3 q = d * 3.0;
    float x0 = length(d - gAim) - gRing.x;
    q += gRing.y * exp(-22.0 * x0 * x0);
    float a = 0.80;
    float f = 1.15;
    for (int i = 0; i < 4; i++) {
        float fi = float(i);
        q += a * sin(q.yzx * f + gT * vec3(0.23, -0.19, 0.16) * (1.0 + 0.4 * fi) + vec3(1.7, 0.6, 2.9) * fi);
        a *= 0.66;
        f *= 1.5;
    }
    float v = q.x + 0.7 * q.y + 0.4 * q.z;
    float w = q.y - q.z;
    // Broad bands of two inks that wander along the palette, thin lines riding in them, a bright thread between.
    float s = sin(v * 2.2 + gRush);
    float turn = 0.10 * sin(0.11 * gT);
    vec3 one = hzCol(0.04 + 0.11 * sin(0.7 * w) + turn, s0);
    vec3 two = hzCol(0.27 + 0.10 * sin(0.6 * v + 1.0) - turn, s0) * 0.50;
    vec3 hot = mix(hzCol(0.52 + 0.2 * sin(0.5 * w + 2.0), s0), vec3(1.0, 0.92, 0.82), 0.35);
    vec3 col = mix(two, one * 1.05, smoothstep(-0.22, 0.22, s));
    float fine = sin(v * 11.0 + 2.0 * w);
    col *= 0.86 + 0.22 * smoothstep(-0.4, 0.4, fine);
    return col + hot * (exp(-14.0 * abs(s)) * gLine + 0.16 * smoothstep(0.75, 1.0, fine));
}

/** Universe s's sky along d (soft 1 where the lens packs it too fine to draw): broad stripes, so the bending shows; one runs round the poles, the other along them. */
vec3 hzSky(vec3 d, float s, float soft) {
    d = growBackdrop(d, 0.3);
    vec3 v = d;
    if (s > 0.5) v = d.yzx;
    float lat = asin(clamp(v.y, -1.0, 1.0));
    float lon = atan(v.x, v.z);
    float fw = 2.4 / max(uResolution.y, 1.0);
    float h = 0.5 + 0.5 * v.y;
    vec3 low = mix(hzCol(0.13 - 0.38 * s, s), vec3(1.0, 0.86, 0.76), 0.35 + 0.3 * s);
    vec3 high = hzCol(0.29 - 0.09 * s, s) * (0.34 + 0.3 * s) + vec3(0.0, 0.0, 0.05);
    vec3 col = mix(low, high, smoothstep(0.34, 0.80, s > 0.5 ? 0.5 + 0.5 * d.y : 0.5 + 0.9 * abs(v.y)));
    col = mix(col, hzFlow(v, s), 0.80);
    // Broad stripes twisted toward the pole, a tone apart.
    float c = (lon + 0.9 * sin(lat * 2.0 + gT * 0.07)) * 12.0 / NEB_TAU;
    float aw = fw * 12.0 / (NEB_TAU * max(cos(lat), 0.05)) + 0.01;
    float st = hzStep(abs(fract(c) - 0.5) - 0.25, min(aw * 2.0, 0.5));
    col *= 1.0 - 0.24 * mix(st, 0.5, soft);
    // Stars, one to a cell here and there, eight-pointed.
    vec2 g = vec2(c * 2.0, lat * 4.0);
    vec2 id = floor(g);
    vec2 q = g - id - 0.5 - 0.5 * (nebHash22(id + 40.0) - 0.5);
    q.x *= cos(lat);
    float a = atan(q.y, q.x);
    float star = length(q) * (1.0 + 0.45 * cos(4.0 * a));
    float sz = (0.02 + 0.07 * nebHash(id) * nebHash(id)) * (1.0 + 0.8 * gHat);
    col += vec3(1.0, 0.95, 0.85) * (1.0 - smoothstep(sz, sz + 0.02 + 3.0 * aw, star)) * 0.9 * (1.0 - soft);
    return col;
}

// The climb, x: 0 to 1 through a build, a step further with every bar of it and never at rest (the engine's own
// build-up is full within a second); let go over the drop's first moments. y: the bars counted, each eased in
// over its first half: what a new bar turns over is a wave of this, so it runs on through any section.
vec2 hzClimb(NebSong m) {
    float ph = clamp(SND_BAR_PHASE, 0.0, 1.0);
    float ease = smoothstep(0.0, 0.55, ph);
    float swell = smoothstep(0.1, 0.95, m.build);
    float up = 0.2 * swell;
    if (abs(SND_SECTION_STATE - 2.0) < 0.5) {
        float x = SND_SECTION_BARS + mix(ph, ease, 0.6);
        // A build that comes to nothing sinks with the engine's reading, which is 0.25 where it is given up.
        up += 0.8 * (1.0 - exp(-0.42 * x)) * smoothstep(0.25, 0.45, m.build);
    } else if (abs(SND_SECTION_STATE - 3.0) < 0.5) {
        up = max(up, 0.86 * exp(-6.0 * (SND_SECTION_BARS + ph)));
    }
    return vec2(up, floor(m.bars) + ease);
}

void main() {
    vec2 uv = growBirths2(view());
    NebIn k = nebSetup();
    NebSong m = nebSong();
    vec2 climb = hzClimb(m);
    gT = nebTime();
    gBeats = m.beats;
    gHat = m.hat;
    float e = nebEnergy();
    float chaos = nebChaos();
    float asp = uResolution.x / max(uResolution.y, 1.0);
    float walk = floor(m.bars / 8.0) + smoothstep(0.86, 1.0, fract(m.bars / 8.0));
    gKey = nebKeyShift(0.1) + 0.6 * nebKnob(3) + 0.06 * sin(1.7 * walk) + (0.04 + 0.13 * climb.x) * sin(1.6 * climb.y);
    for (int i = 0; i < 12; i++) gNotes[i] = clamp(sndChroma(float(i)) * uSoundDrive, 0.0, 1.0);

    float drop = 0.0;
    if (abs(SND_SECTION_STATE - 3.0) < 0.5) {
        float bars = SND_SECTION_BARS + clamp(SND_BAR_PHASE, 0.0, 1.0);
        drop = smoothstep(0.0, 0.9, bars) * (1.0 - smoothstep(4.0, 8.0, bars));
    }
    gMelt1 = clamp(0.30 + 0.24 * sin(1.45 * climb.y + 0.5) + 0.22 * climb.x + 0.12 * drop, 0.0, 0.75);
    gMirror = clamp(0.5 + 0.9 * sin(0.8 * climb.y + 0.4) + drop, 0.0, 1.0);
    float since = fract(m.beats);
    gRing = vec2(1.7 * since, 0.55 * smoothstep(0.0, 0.1, since) * (1.0 - since) * (0.35 + 0.65 * e + 0.5 * m.kick));
    gLine = 0.40 + 0.75 * m.hat;
    gRush = 0.55 * gT + 1.1 * clamp(sndShaped(SND_LOW), 0.0, 1.0) + 0.6 * m.kick;
    float build = climb.x;
    float hold = 0.35 + 0.65 * build;

    gOut = 5.2 + 0.8 * uSpawn + 0.4 * uFrontLayer;
    gWarpA = (0.10 + 0.22 * clamp(sndShaped(SND_MIDDLE), 0.0, 1.0) + 0.55 * build + (0.16 + 0.32 * hold) * (0.5 + 0.5 * sin(2.4 * climb.y)) + 1.0 * nebKnob(4)) * (1.0 - 0.8 * drop);
    gTwistW = 0.7 + 0.8 * k.detail + 0.6 * build + 0.55 * hold * sin(1.6 * climb.y) + 1.6 * nebKnob(2);
    gFront = HZ_IN + (1.0 - m.kick) * (gOut - HZ_IN);
    gWave = 0.45 * m.kick * (0.5 + 0.5 * e) * max(1.0 + 3.6 * nebKnob(0), 0.0);
    gRuff = 0.55 * chaos + 0.4 * uFractal + 0.30 * build * (0.5 - 0.5 * cos(1.9 * climb.y));
    gRelief = 0.55 * exp(2.6 * nebKnob(1)) + 0.3 * clamp(sndShaped(SND_LOW), 0.0, 1.0);
    gFlowK = nebKnob(2);
    gFloor = 0.75 + 2.8 * drop;

    // The rig turns the disc under the eye rather than the eye round it, so the tilt on the screen stays as set.
    float away = mix(13.0, 9.0, clamp((asp - 0.45) * 1.7, 0.0, 1.0)) * (1.0 - 0.2 * uCamDolly) * exp(-0.8 * nebKnob(5)) * (0.92 + 0.17 * sin(gT * 0.62));
    vec3 rd = camRayDir(uv);
    vec3 ro = vec3(0.0, 0.0, -away);
    gSpin = uCamTravel * CAM_SPIN_UNIT * 8.0;
    growSetup(ro, 5.0, true);
    gGrowBasis = uCamBasis;
    float lean = 0.56 + 0.34 * sin(gT * 0.52 + 1.7);
    mat2 tip = nebRot(lean);
    ro.yz = tip * ro.yz;
    rd.yz = tip * rd.yz;
    // The disc's own tilt on the screen.
    mat2 roll = nebRot(0.10 + 0.45 * sin(gT * 0.43 + 1.6));
    ro.xy = roll * ro.xy;
    rd.xy = roll * rd.xy;

    // The mouth, a little over the hole's own radius until the drop takes it out past the eye's place.
    float eye = length(ro);
    float mouth = 1.06 + 0.10 * sin(gT * 0.3) + 0.85 * build + 0.22 * hold * sin(2.1 * climb.y) + 0.10 * m.snare + 1.2 * max(nebKnob(5), 0.0);
    mouth = exp(mix(log(mouth), log(eye * 0.985), drop));
    float seen = clamp(0.35 + 0.65 * build + 0.75 * drop + 0.25 * m.kick, 0.0, 1.0);
    // Bending fades as the mouth opens: a wide mouth is a shallow one.
    float pull = 1.5 * (1.0 - smoothstep(1.6, 4.5, mouth));

    float px1 = 2.0 / (max(uCamFocal, 0.1) * max(uResolution.y, 1.0));
    // The second mouth is set so that what is straight ahead comes out level, over that world's disc.
    vec3 n0 = ro / eye;
    vec3 n1 = normalize(vec3(n0.x, -0.10 - 0.16 * drop, n0.z));
    vec3 ax = cross(n0, n1);
    float ca = dot(n0, n1);
    mat3 skew = mat3(0.0, ax.z, -ax.y, -ax.z, 0.0, ax.x, ax.y, -ax.x, 0.0);
    mat3 turn = mat3(1.0) + skew + skew * skew / (1.0 + ca);
    gMid = normalize(n1.xz) * mix(0.0, mouth + 6.0, drop);
    gCut = mix(1.0, 0.62, drop);
    float s = 0.0;
    vec3 p = ro;
    vec3 v = rd;
    vec3 col = vec3(0.0);
    float clear = 1.0;
    float gone = 0.0;
    float ringGlow = 0.0;
    float soft = 0.0;
    float n = min(uSteps * 0.75, float(HZ_STEPS));
    float r = eye;
    float f0 = p.y - hzHeight(p.xz, length(p.xz), s);
    vec3 hv = cross(p, v);
    float h2 = dot(hv, hv);
    bool done = false;
    // Three pearls on the disc's rim, one to the beat.
    vec3 moon[4];
    for (int i = 0; i < 2; i++) {
        float fi = float(i);
        float a = (gT * 0.22 + fi * 0.5 * NEB_TAU) * (1.0 - 0.3 * fi);
        moon[i] = vec3(cos(a), 0.12 * sin(a * 2.0 + fi) + 0.16 + 0.2 * m.kick * fi, sin(a)) * (gOut + 0.5 + 0.7 * fi);
        vec3 side = normalize(vec3(n1.z, 0.0, -n1.x));
        // A great ball bounces over the label of that disc on the beat, a small one runs round it.
        float hop = abs(sin(NEB_PI * fract(gBeats)));
        moon[i + 2] = normalize(vec3(n1.x, 0.0, n1.z)) * (mouth + 6.0) + vec3(0.0, 1.25 + 1.1 * hop * (1.0 - fi) + 0.6 * fi - gFloor, 0.0);
        moon[i + 2] += fi * 3.0 * (side * cos(gT * 0.8) + cross(side, vec3(0.0, 1.0, 0.0)) * sin(gT * 0.8));
    }
    for (int i = 0; i < HZ_STEPS; i++) {
        if (float(i) >= n) break;
        // Shorter near the hole, and near the disc's plane where its warp could be stepped over.
        float dt = clamp(0.17 * r, 0.07, 1.1 + 0.9 * s);
        if (s < 0.5) dt = min(dt, max(0.35 * abs(p.y) + 0.35, 0.3 * (r - gOut)));
        vec3 q = p + v * dt;
        float r1 = length(q);
        // Into the mouth: out of the other one, turned about its surface.
        if (r1 < mouth && dot(p, v) < 0.0) {
            if (s > 0.5 || r < mouth) {
                done = true;
                break;
            }
            float b = dot(p, v);
            float t = max(-b - sqrt(max(b * b - r * r + mouth * mouth, 0.0)), 0.0);
            p += v * t;
            vec3 nn = normalize(p);
            float graze = 1.0 - clamp(-dot(nn, v) / length(v), 0.0, 1.0);
            ringGlow = graze * graze * graze;
            soft = smoothstep(0.30, 0.62, graze) * (1.0 - drop);
            v -= 2.0 * dot(v, nn) * nn;
            p = nn * mouth * 1.002;
            p = turn * p;
            v = turn * v;
            hv = cross(p, v);
            h2 = dot(hv, hv);
            s = 1.0;
            col += clear * ringGlow * mix(vec3(1.0, 0.85, 0.55), hzCol(0.1, 0.0), 0.4) * (0.7 + 0.6 * m.kick);
            clear *= mix(seen, 0.3, ringGlow);
            // Never out under that world's floor.
            p.y = max(p.y, hzHeight(p.xz, length(p.xz), s) + 0.25);
            r = length(p);
            f0 = p.y - hzHeight(p.xz, length(p.xz), s);
            gone += t;
            continue;
        }
        // Each world's two moons.
        {
            for (int j = 0; j < 2; j++) {
                vec3 o = moon[j + (s > 0.5 ? 2 : 0)] - p;
                float t = clamp(dot(o, v) / dot(v, v), 0.0, dt);
                vec3 w = v * t - o;
                float R = (0.36 - 0.12 * float(j)) * (1.0 + (1.9 - 0.8 * float(j)) * s);
                float ww = dot(w, w);
                if (ww < R * R) {
                    vec3 mn = normalize(w - normalize(v) * sqrt(max(R * R - ww, 0.0)));
                    vec3 L = normalize(vec3(-0.4, 0.7, s > 0.5 ? 0.5 : -0.5));
                    float band = sin(mn.y * 9.0 + 2.0 * sin(mn.x * 3.0 + gT));
                    vec3 c = mix(hzCol(0.3 + 0.3 * float(j), s), vec3(1.0, 0.94, 0.86), smoothstep(-0.1, 0.1, band));
                    c *= 0.25 + 0.9 * clamp(dot(mn, L), 0.0, 1.0);
                    c += vec3(1.0) * pow(clamp(dot(reflect(normalize(v), mn), L), 0.0, 1.0), 40.0) * 0.6;
                    col += clear * c;
                    clear = 0.0;
                }
            }
        }
        float rho = length(q.xz);
        float f1 = q.y - hzHeight(q.xz, rho, s);
        if (f0 * f1 < 0.0 && (s > 0.5 || min(rho, length(p.xz)) < gOut + 0.3)) {
            float t = f0 / (f0 - f1);
            vec3 c = mix(p, q, t);
            float rc = length(c.xz);
            float hc = c.y - hzHeight(c.xz, rc, s);
            t = clamp(t + (hc * f0 > 0.0 ? 1.0 : -1.0) * abs(hc) / max(abs(f0 - f1), 1.0e-4), 0.0, 1.0);
            c = mix(p, q, t);
            rc = length(c.xz);
            float inner = s > 0.5 ? 0.0 : HZ_IN;
            // The other world's disc runs on for ever once you stand in it.
            float outer = s > 0.5 ? 60.0 : gOut;
            if (rc > inner && rc < outer) {
                vec2 e2 = vec2(0.03, 0.0);
                float h0 = hzHeight(c.xz, rc, s);
                vec2 dh = vec2(hzHeight(c.xz + e2.xy, length(c.xz + e2.xy), s) - h0, hzHeight(c.xz + e2.yx, length(c.xz + e2.yx), s) - h0) / 0.03;
                vec3 nor = normalize(vec3(-dh.x, 1.0, -dh.y));
                vec3 vd = normalize(v);
                float face = abs(dot(nor, vd));
                // The hole is a strong lens: the more a ray has turned, the more disc a pixel holds.
                float bent = s > 0.5 ? (0.5 + 2.5 * soft) * (1.0 - drop) : 1.0 - dot(vd, rd);
                float foot = px1 * (gone + dt * t) * (0.8 + 5.0 * bent * bent + 2.0 * bent) / max(sqrt(face), 0.2);
                vec2 along = normalize(vd.xz + 1.0e-5);
                float toward = abs(dot(along, c.xz / rc));
                float footR = foot * mix(1.0, 1.0 / max(sqrt(face), 0.1), toward * toward);
                vec2 bump;
                // Past the ninth ring the pattern begins again.
                vec2 cut = s > 0.5 ? (c.xz - gMid) * gCut : c.xz;
                rc = max(length(cut), 1.0e-3);
                float rr = rc < gOut ? rc : HZ_IN + mod(rc - HZ_IN, gOut - HZ_IN);
                rr = max(rr, HZ_IN);
                float scale = s > 0.5 ? gCut : 1.0;
                foot *= scale;
                toward = abs(dot(along, cut / rc));
                footR = foot * mix(1.0, 1.0 / max(sqrt(face), 0.1), toward * toward);
                vec3 ink = hzDisc(cut * (rr / rc), rr, s, foot * rr / rc, footR, bump);
                vec2 er = cut / rc;
                if (rc < HZ_IN) {
                    // The label: a whirl of the sky's own stripes.
                    float wh = atan(cut.y, cut.x) * 6.0 / NEB_TAU + 1.6 * rc - gBeats * 0.25;
                    float sp = hzStep(abs(fract(wh) - 0.5) - 0.25, 0.02 + foot / rc);
                    ink = mix(hzCol(-0.1, s), vec3(1.0, 0.94, 0.86), sp);
                    bump = vec2(0.0);
                }
                ink = mix(ink, hzFlow(vd + 0.6 * nor * dot(nor, vd), s) * 1.15, 0.5 * gMelt1);
                nor = normalize(nor + gRelief * vec3(er.x * bump.x - er.y * bump.y, 0.0, er.y * bump.x + er.x * bump.y));
                if (dot(nor, vd) > 0.0) nor = -nor;
                vec3 L = normalize(vec3(-0.4, 0.75, s > 0.5 ? 0.5 : -0.5));
                vec3 in1 = normalize(-c + vec3(0.0, 0.8 * sign(-vd.y), 0.0));
                float lit = clamp(dot(nor, L) * (nor.y < 0.0 ? -0.4 : 1.0), 0.0, 1.0);
                float core = (1.0 - s) * clamp(dot(nor, in1), 0.0, 1.0) * 3.0 / (1.0 + 0.35 * rc * rc);
                vec3 shine = reflect(vd, nor);
                vec3 lamp = mix(vec3(1.0, 0.85, 0.6), hzCol(0.12, s), 0.4);
                vec3 lc = ink * (0.5 + 0.7 * lit + lamp * core * (1.0 + 0.6 * m.kick));
                lc += lamp * pow(clamp(dot(shine, L), 0.0, 1.0), 26.0) * 0.6;
                lc += lamp * exp(-pow((rc - gFront) / 0.35, 2.0)) * m.kick * 0.35;
                float haze = 1.0 - exp(-max(gone - 14.0, 0.0) * 0.05 * s);
                lc = mix(lc, mix(hzCol(0.02, s), vec3(1.0, 0.88, 0.75), 0.4), haze);
                float cover = smoothstep(inner, inner + 0.03 + foot, rc) * (1.0 - smoothstep(outer - 0.03 - foot, outer, rc));
                col += clear * cover * lc;
                clear *= 1.0 - cover;
            }
        }
        if (clear < 0.02) break;
        // Gravity: the bend of a light ray round a mass whose horizon is at 1.
        v -= pull * h2 * q / (r1 * r1 * r1 * r1 * r1) * dt;
        p = q;
        gone += dt;
        r = r1;
        f0 = f1;
        if (r > max(gOut + 2.0, eye + 0.5) && dot(p, v) > 0.0 && (s < 0.5 || r > 34.0 || (v.y > 0.05 && gone > away + 16.0))) break;
    }
    if (clear > 0.02 && !done) col += clear * hzSky(normalize(v), s, soft);
    col = col / (1.0 + 0.2 * col);
    fragColor = vec4(grade(col), 1.0);
}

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
//#include lib_neon

// Lucid Ink: marbled paper, still wet, rolled into a shell that has no middle and no outside, and we are between its turns.
//
// Fractal family: a logarithmic spiral that is the same at every size, and suminagashi, ink rings floated within rings.
//
// THE INK. A drop let fall on a bath shoves all the ink before it aside and loses none: what was at a distance d lies now
// at the root of d*d + r*r. A comb drawn through carries every thread along by how near it passes. Both can be undone, so the
// paper asks, newest stroke first, where each of its points came from (ikMarble), and at last which of the first stripes that was.
// A needle drawn from the middle of a drop outward makes a flower of it.
// Combed one way the rings are feathers, combed back they are chevrons, and drawn through in waves they are shells.
// THE PAPER is one endless sheet on a spiral: every turn is the last one again, larger, the floor under us is the wall
// of a roll and the roll before us goes on inward for ever. It is slit to long strips whose gilt edges wave and lift. It can be drawn out along its axis to a horn.
//
// ---- audio ------------------------------------------------------------------
//
//   beat       a drop falls: rings open in the ink and shove the feathers aside; the fifth oldest closes again
//   kick       a billow runs through the sheet, turn after turn
//   bass       the paper swells and sinks, like a chest
//   snare      the comb is jerked through
//   mids       the bath turns, threads bend to swirls
//   notes      each ink is a note and shines wet while it sounds
//   hats       glint on the gold lines
//   build      bar by bar another comb: stripes, feathers, chevrons, shells; the roll winds tighter
//   drop       the sheet is drawn out into a horn and we look down the inside of it, a shell of shells
//   section    another set of inks, another way to lean
//
// ---- the six knobs ----------------------------------------------------------
//
//   PULSE Billow, TEXTURE Fine combs, FLOW Swirl, TONE Inks, BUILD Combing, SPACE Winding
//
// Complexity (Morph) combs too, Warp and Turbulence stir the bath, Fractal adds threads, Spawn makes the drops larger,
// Front layer thickens the gold, Back layer clears the air.
//
// The maps are Lu and Jaffer's mathematical marbling, written afresh; no code was taken from any published shader.

#define IK_TAU 6.2831853
#define IK_STEPS 80
#define IK_DROPS 6

vec3 gInk[24];
float gTime;
float gPitch;       // b of the spiral r = exp(b * angle)
float gPhase;
float gHorn;
float gBillow;
float gSwell;
float gRing;
float gRingK;
vec4 gDrop[IK_DROPS];   // where, how large (squared), which ink
vec4 gComb;             // how far each of the four combs has been drawn
float gTeeth;
float gSwirl;
float gStripe;
float gRings;           // how close the rings of a drop lie
float gSlit;
float gCurl;
float gRim;

vec3 ikInk(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float s = 24.0 * fract(t);
    vec3 x = s - vec3(0.0, 4.0, 8.0), y = s - vec3(12.0, 16.0, 20.0);
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x.x - k), 0.0), b = max(1.0 - abs(x.y - k), 0.0), c = max(1.0 - abs(x.z - k), 0.0);
    vec4 d = max(1.0 - abs(y.x - k), 0.0), e = max(1.0 - abs(y.y - k), 0.0), g = max(1.0 - abs(y.z - k), 0.0);
    a.x += max(s - 23.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b
        + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c + mat4x3(gInk[12], gInk[13], gInk[14], gInk[15]) * d
        + mat4x3(gInk[16], gInk[17], gInk[18], gInk[19]) * e + mat4x3(gInk[20], gInk[21], gInk[22], gInk[23]) * g;
}
float ikHash(float n) { return fract(sin(n * 127.1 + 3.7) * 4375.5453); }

/** The sheet: how far p is from it. at: the angle along it, all turns counted, and the way along the axis, both without size. */
float ikSheet(vec3 p, out vec2 at) {
    float r = max(length(p.xy), 1e-4);
    float a = atan(p.y, p.x);
    float l = log(r);
    float z = p.z / r;
    float along = log(z + sqrt(z * z + 1.0));
    float ring = 0.5 * a / IK_TAU + 0.0;
    float f = l - gPitch * a - gPhase + gHorn * p.z;
    f += gSwell * sin(2.0 * a + 1.3 * along + 0.6 * gTime) + gBillow * sin(5.0 * a - 2.1 * along - 0.9 * gTime);
    // The kick's billow goes along the axis, both ways from where we are.
    float k = abs(p.z) - gRing;
    f += gRingK * 0.10 * exp(-6.0 * k * k);
    float per = IK_TAU * gPitch;
    float n = floor(f / per + 0.5);
    f -= n * per;
    at = vec2(a + IK_TAU * n, along);
    // The sheet is slit into long strips with waving edges, and the edges lift.
    float strip = (along + 0.17 * at.x) / 1.25;
    strip = abs(strip - floor(strip + 0.5)) * 1.25;
    float cut = gSlit * (1.0 + 0.75 * cos(5.0 * at.x)) * (0.75 + 0.25 * cos(0.7 * at.x + 1.0));
    float rim = 0.625 - cut - strip;
    f -= gCurl * exp(-6.5 * max(rim, 0.0));
    gRim = rim;
    float grad = sqrt((1.0 + gPitch * gPitch + 0.3) / (r * r) + gHorn * gHorn);
    return max(abs(f) / grad - r * (0.006 + 0.007 * smoothstep(0.0, 0.10, rim)), -0.6 * rim * r);
}

/** Undo the strokes, newest first. x: how far through its stripe or ring, y: which ink. */
vec2 ikMarble(vec2 q) {
    // The last comb, fine teeth, drawn along the sheet; its handle wavers, so the threads end in shells.
    q.y += gComb.w * 0.34 * sin(IK_TAU * q.x * 0.55 + 0.7 * sin(1.1 * q.y));
    float c = abs(fract(q.y * gTeeth) - 0.5) * 2.0;
    q.x += gComb.z * 0.62 * (exp(-3.2 * c) - 0.3);
    // The one before it, coarse, teeth by turns to and fro.
    float e = q.x * 1.35 + 0.1 * sin(2.0 * q.y);
    c = abs(fract(e) - 0.5) * 2.0;
    q.y += gComb.y * 0.75 * (exp(-2.4 * c) - 0.0907) * (1.0 - 2.0 * mod(floor(e), 2.0));
    // The bath is stirred.
    q += gSwirl * vec2(sin(1.7 * q.y + 0.4 * gTime), sin(1.5 * q.x - 0.3 * gTime));
    q += 0.5 * gSwirl * vec2(sin(3.1 * q.y - 0.5 * gTime + 1.0), sin(3.4 * q.x + 0.4 * gTime + 2.0));
    // Drops, the newest first; each falls in its own row of places, far enough apart to leave the others alone.
    for (int i = 0; i < IK_DROPS; i++) {
        vec4 d = gDrop[i];
        vec2 v = q - d.xy;
        vec2 cell = floor(v / 2.6 + 0.5);
        v -= 2.6 * cell;
        float r2 = dot(v, v);
        if (r2 < d.z) {
            // A needle has been drawn through the rings from the middle outward: they are flowers.
            float petals = 7.0 + 2.0 * mod(d.w, 3.0);
            float s = sqrt(r2);
            return vec2(s * gRings * (1.0 + 0.17 * cos(petals * atan(v.y, v.x) + 4.0 * s + d.w)) + 0.35, d.w + 0.5 * mod(cell.x + cell.y, 2.0));
        }
        float fade = smoothstep(1.69, 0.7, r2);
        q += v * (sqrt(max(1.0 - d.z * fade / max(r2, 1e-6), 0.0)) - 1.0);
    }
    // The first comb of all, through plain stripes.
    c = abs(fract(q.x * 0.9) - 0.5) * 2.0;
    q.y += gComb.x * 0.55 * (exp(-2.0 * c) - 0.4);
    return vec2(q.y * gStripe, 0.0);
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    float live = 1.0 - neonQuiet();
    float kick = min(neonKick(), 1.0) * live;
    float snare = min(sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)), 1.0) * live;
    float hat = min(0.75 * neonSparkle() + 0.35 * sndLevel(SND_TREBLE_ATT), 1.2) * live;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2);
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2);
    vec3 clock = uSoundTimeSped;
    float climb = SND_CLIMB;
    float drop = SND_IN_DROP;
    float sect = SND_SECTION_GLIDE;
    float tight = 1.0 - exp(-0.40 * climb);
    float pulse = 2.0 * k0;
    gTime = 0.6 * clock.x + 0.6 * clock.y;

    float tone = 0.9 * (k3 - 0.5) + 0.02 + 0.09 * sect + 0.035 * climb - 0.10 * drop + 0.008 * clock.y;
    for (int i = 0; i < 24; i++) {
        float x = float(i) / 24.0;
        float t = tone + 0.06 * sin(3.0 * IK_TAU * x) + 0.14 * smoothstep(0.29, 0.37, x) * smoothstep(1.0, 0.94, x) - 0.29 * smoothstep(0.62, 0.70, x) * smoothstep(1.0, 0.94, x);
        vec3 c = 0.5 + 0.5 * cos(IK_TAU * (vec3(0.0, 0.33, 0.67) + t));
        gInk[i] = neonPal(mix(c, c * c * 1.4, 0.6), t);
    }

    // The drops: one to a beat, opening as it falls, and the oldest closing.
    float beat = SND_BEAT_COUNT;
    float ph = clamp(SND_BEAT_PHASE, 0.0, 1.0);
    for (int i = 0; i < IK_DROPS; i++) {
        float n = beat - float(i);
        float age = float(i) + ph;
        float grown = 1.0 - exp(-3.0 * age);
        float size = grown * grown * smoothstep(float(IK_DROPS), float(IK_DROPS) - 1.6, age);
        float r = (0.42 + 0.30 * ikHash(n)) * (1.0 + 0.4 * uSpawn);
        gDrop[i] = vec4(2.6 * vec2(ikHash(n + 0.3), ikHash(n + 0.7)), r * r * size, 1.0 + mod(n * 5.0, 12.0));
    }
    float want = 3.1 * k4 + 1.2 * neonForm() + 0.42 * climb - 0.6 + 0.9 * drop + 0.6 * sin(0.33 * gTime);
    gComb = smoothstep(vec4(0.0, 0.8, 1.6, 2.4), vec4(1.2, 2.0, 2.8, 3.6), vec4(want)) * vec4(1.0, 0.85, 0.8, 0.8) * (1.0 + 0.22 * snare * min(pulse, 1.0));
    gTeeth = floor(mix(2.0, 7.0, k1) + 2.0 * uFractal + 0.5);
    gStripe = 3.0 * exp2((k1 < 0.5 ? 2.8 : 1.3) * (k1 - 0.5));
    gRings = 5.1 * exp2((k1 < 0.5 ? 2.2 : 1.6) * (k1 - 0.5));
    gSwirl = 0.05 + 0.62 * k2 * k2 + 0.07 * mids + 0.10 * neonFlow() + 0.10 * neonChaos();

    // The spiral, and where we are in it: always half way between two turns.
    gPitch = mix(0.44, 0.09, sqrt(k5) * 0.35 + 0.65 * k5) * (1.0 - 0.28 * tight) * (1.0 + 0.10 * sin(0.21 * gTime));
    gHorn = 0.24 + 0.44 * drop + 0.08 * sin(0.17 * gTime);
    gSwell = gPitch * (0.10 + 0.9 * k0 + 0.8 * pulse * (bass - 0.4));
    gBillow = gPitch * 0.22 * (0.4 + k2);
    gSlit = mix(0.10, 0.17, tight) + 0.05 * drop + 0.04 * snare * min(pulse, 1.0);
    gCurl = gPitch * (0.9 + 0.5 * sin(0.27 * gTime) + 0.6 * drop) * mix(0.5, 1.5, k2);
    gRing = 5.0 * (1.0 - kick);
    gRingK = pulse * smoothstep(0.02, 0.35, kick) * gPitch * 4.8;
    float th = -0.24 * gTime - 0.8 * sect;
    gPhase = -gPitch * (th + 0.5 * IK_TAU);
    vec3 rad = vec3(cos(th), sin(th), 0.0), tan_ = vec3(-sin(th), cos(th), 0.0);
    vec3 ro = rad;
    // Along the turn, the roll on one side and the great wall on the other; in the drop down the axis.
    float lean = 0.30 * sin(0.29 * gTime) + 0.35;
    vec3 fw = normalize(-rad * (0.62 + 0.22 * sin(0.23 * gTime)) + tan_ * (0.35 + 0.3 * sin(0.31 * gTime + 2.9)) + vec3(0.0, 0.0, 0.45 + lean));
    fw = normalize(mix(fw, normalize(vec3(0.0, 0.0, 1.0) - (0.42 + 0.30 * sin(0.80 * gTime)) * rad + 0.45 * sin(0.95 * gTime + 1.0) * tan_), smoothstep(0.0, 1.0, drop)));
    vec3 top = normalize(mix(vec3(0.0, 0.0, 1.0), -rad, 0.55 + 0.3 * sin(0.19 * gTime)));
    top = mix(top, tan_ * cos(0.55 * gTime + 1.9) + rad * sin(0.55 * gTime + 1.9), drop);
    vec3 rt = normalize(cross(fw, top));
    vec3 up = cross(rt, fw);
    float narrow = clamp(uSceneView.x, 0.42, 1.0);
    float focal = uCamFocal * mix(0.62, 0.55, drop) * mix(0.8, 1.0, narrow) * (1.0 + 0.2 * uCamDolly);
    vec3 rd = uCamBasis * vec3(uv, focal);
    rd = normalize(rt * rd.x + up * rd.y + fw * rd.z);
    float px = 1.4 / (uResolution.y * max(focal, 0.2));
    float pitch = mix(0.5, clamp(SND_PITCH_HEIGHT * 1.5, 0.0, 1.0), clamp(SND_PITCH_CONFIDENCE, 0.0, 1.0));

    float t = 0.02;
    bool hit = false;
    int tap = 0;
    float used = 0.0;
    vec3 n = vec3(0.0);
    vec2 at = vec2(0.0), on = vec2(0.0);
    float rimAt = 1.0, gapWas = 9.0, pass = 1.0;
    float most = clamp(uSteps * 0.8, 36.0, float(IK_STEPS));
    for (int i = min(int(uLife), 0); i < IK_STEPS + 4; i++) {
        vec3 o = vec3(0.0);
        if (hit) o = 0.5773 * (2.0 * vec3(float(((tap + 3) >> 1) & 1), float((tap >> 1) & 1), float(tap & 1)) - 1.0);
        float d = ikSheet(ro + rd * t + o * max(0.8 * px * t, 0.0006), at);
        if (hit) { n += o * d; if (++tap == 4) break; continue; }
        on = at;
        rimAt = gRim;
        used = float(i);
        if (d < px * t * 0.7 || float(i) >= most || t > 40.0) { hit = true; continue; }
        // Past an edge by a pixel or two: a soft dark seam in place of steps.
        float gap = d / (px * t);
        if (gap > gapWas && gapWas < 2.4) pass = min(pass, 0.45 + 0.55 * smoothstep(0.7, 2.4, gapWas));
        gapWas = gap;
        t += d * 0.8;
    }
    n = normalize(n + 1e-6);
    vec3 p = ro + rd * t;
    float r = max(length(p.xy), 1e-3);

    // The ink there, and a little beside it both ways: how steep it is.
    // Larger in the drop, spread out from where we are, so that no change of size makes it slide.
    float SCALE = mix(1.7, 0.95, drop);
    vec2 q = vec2(1.7 * th + SCALE * (on.x - th), SCALE * on.y);
    float foot = max(1.35 * px * t / r * SCALE / max(-dot(n, rd), 0.25), 0.0015);
    vec2 near[5];
    for (int i = 0; i < 5; i++) {
        float s = foot * (1.0 - 2.0 * float(i & 1));
        near[i] = ikMarble(q + (i == 4 ? vec2(0.0) : (i < 2 ? vec2(s, 0.0) : vec2(0.0, s))));
    }
    // An island of another drop's ink too thin to be drawn is left out: what lies on most sides of it goes on over it.
    vec2 m = near[4];
    float most_ = 0.0;
    for (int i = 4; i >= 0; i--) {
        float same = i == 4 ? 0.5 : 0.0;
        for (int j = 0; j < 5; j++) same += abs(near[i].y - near[j].y) < 0.01 ? 1.0 : 0.0;
        if (same > most_) { most_ = same; m = near[i]; }
    }
    vec2 slope = vec2(0.0);
    float strange = 0.0;
    for (int i = 0; i < 4; i++) {
        if (abs(near[i].y - m.y) > 0.01) { strange += 1.0; continue; }
        float dv = (near[i].x - m.x) * (1.0 - 2.0 * float(i & 1));
        if (i < 2) { if (abs(dv) > abs(slope.x)) slope.x = dv; } else if (abs(dv) > abs(slope.y)) slope.y = dv;
    }
    float wide = clamp(length(slope), 1e-3, 1.0);
    float band = floor(m.x);
    float f = fract(m.x);
    float seen = smoothstep(0.36, 0.08, wide) * (1.0 - 0.25 * max(strange - 1.0, 0.0));
    // An ink stands a little proud of the next, with a round shoulder, and gold runs where two meet.
    float edge = min(f, 1.0 - f);
    float who = ikHash(mod(band, 64.0) + 17.0 * m.y);
    who = who < 0.84 ? 0.62 * who : 0.82;
    float note = sndChroma(mod(band * 5.0 + m.y * 7.0, 12.0)) * live;
    note *= note;
    vec3 ink = ikInk(who);
    float depth = mix(0.18, 1.0, fract(band * 0.5 + 0.25 + m.y * 0.5) > 0.5 ? 1.0 : 0.35);
    vec3 plain = ikInk(0.10) * 0.45;
    vec3 base = mix(plain, ink * depth, seen);
    // Threads within an ink, thin as hair.
    float hair = smoothstep(0.35, 0.1, abs(fract(f * 4.0) - 0.5)) * smoothstep(0.10, 0.03, wide);
    base = mix(base, ikInk(who + 0.12) * depth * 0.55, hair * 0.6 * min(2.0 * k1, 1.0));
    // The deckled edge of the paper is gilt, with a thin rule of gold beside it.
    float fine_ = px * t / r;
    float gilt = smoothstep(0.022, 0.012, rimAt) * smoothstep(0.03, 0.008, fine_);
    float inner = smoothstep(0.007, 0.002, abs(rimAt - 0.040)) * smoothstep(0.006, 0.002, fine_);
    float line = smoothstep(0.045 * (1.0 + uFrontLayer) + 0.7 * wide, 0.015, edge) * seen;

    // The slope of the ink's shoulder, carried onto the paper: along the turn and along the axis.
    vec3 ta = normalize(vec3(-p.y, p.x, 0.0)), tz = vec3(0.0, 0.0, 1.0);
    vec2 g = slope / wide * (f < 0.5 ? 1.0 : -1.0) * smoothstep(0.30, 0.02, edge) * smoothstep(0.35, 0.07, wide);
    if (dot(n, rd) > 0.0) n = -n;
    n = normalize(n - 0.55 * (g.x * ta + g.y * tz));
    vec3 key = normalize(-0.4 * rt + (0.4 + 0.8 * pitch) * up - 0.7 * fw);
    float ndv = clamp(-dot(n, rd), 0.0, 1.0);
    float turned = smoothstep(0.0, 0.25, ndv);        // at the very outline a normal says nothing
    float lit = max(dot(n, key), 0.0) * (0.3 + 0.7 * turned);
    vec3 look = reflect(rd, n);
    float ao = clamp(1.2 - used / 70.0, 0.25, 1.0);
    vec3 col = base * (0.10 + 1.05 * lit);
    col += ink * note * seen * (0.10 + 0.9 * k0) * smoothstep(0.0, 0.3, edge);
    float sky = 1.9 * look.x + 1.5 * look.y + 1.2 * look.z + 0.25 * gTime;
    vec3 env = ikInk(0.4 + 0.2 * sky) * (0.5 + 0.5 * sin(4.5 * sky));
    col += env * (0.07 + 0.55 * pow(1.0 - ndv, 3.0)) * turned;
    // Metal is mostly what it mirrors: dark, dark, then a blaze.
    float shine = 0.5 + 0.5 * sin(5.0 * look.y + 3.0 * look.x - 4.0 * look.z + 3.0 * on.x);
    vec3 gold = mix(vec3(0.42, 0.13, 0.05), vec3(1.0, 0.72, 0.34), smoothstep(0.1, 0.85, shine)) * (0.12 + 0.75 * lit + 0.55 * shine * shine) + env * 0.22;
    col = mix(col, gold, max(line * 0.9, max(gilt, inner)));
    col += mix(ink, vec3(1.0, 0.95, 0.88), 0.6) * pow(max(dot(look, key), 0.0), 36.0) * (0.35 + 1.1 * hat) * (0.35 + 0.65 * seen) * turned;
    float ring = abs(p.z) - gRing;
    col += gold * gRingK * 0.18 * exp(-6.0 * ring * ring);
    col *= ao * pass;
    float mist = 1.0 - exp(-0.030 * t * t * (1.0 - 0.4 * uBackLayer));
    col = mix(col, ikInk(0.5 + 0.1 * rd.z) * 0.14, mist * 0.85);
    col *= 1.0 - 0.16 * smoothstep(0.7, 2.0, length(uv));
    col /= 1.0 + 0.35 * max(col.r, max(col.g, col.b));
    fragColor = vec4(neonFinish(col, 1.9 * neonGlow()), 1.0);
}

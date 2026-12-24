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

// Nebula Flight: after the star of stars.
//
// Fractals: a star whose every blade ends in a star, twice over, flying down a box-fold canyon.
// You are led. Ahead of you turns a folded star: six blades, on the end of each a smaller star of six, on each of
// those a smaller one again, all painted with a pattern turned inside out. It goes from needles to broad petals,
// twists into a galaxy, and folds shut like a bud. It leads through a canyon that was never carved by water: two
// cliffs of one fractal, a slab folded, turned and doubled again and again, whose turning drifts with the miles,
// so that terraces go over into feathers, organ pipes and lace as you pass, and the whole cleft rolls slowly
// about you. Beyond its mouth burns a sun with a Julia set for a corona, over an abyss of cloud.
// One liquid pattern, warp fed by warp, lies over the whole frame, sky, cliffs and star: bands run from the sky across the
// outline of a form and bend over it. How far the forms sink into it, and how far it is mirrored, turns with the
// bars; a beat sends one ring out through all of it, bass drives the bands on, hats light the threads between.
// The eye travels all the while: round, in and out, up and down.
//
// Music: kick - the star leaps out; snare - it is knocked round; bass - the cliffs draw a breath, fold by fold; mids - the turn
// between the folds; notes - each generation of ledges lights on its own; hats - dust in the air flashes;
// spectrum - the blades' veins; build - bar by bar it folds, opens and winds further each
// time, and the cleft turns to another shape; drop - it
// opens to its full breadth and the cliffs fall back; phrase - another turn.
// Knobs: 0 PULSE "Star pulse", 1 TEXTURE "Cliff carving", 2 FLOW "Canyon roll", 3 TONE "Dawn to neon",
// 4 BUILD "Needle to petal", 5 SPACE "Canyon width".
// Complexity turns the folds, Chaos and Warp make the road wind, Energy the depth of the breath.
// Cost: at most 84 steps, four folds a step and four blades inside the star's own ball.

#define FL_STEPS 84
/** The cliffs mirror along the way in this length, but their turning drifts over 512, which divides the rig's wrap. */
#define FL_LEN 8.0

float gKey;
float gT;
float gZ;
float gWide;
float gRoll;
float gRoad;
float gTurnA;
float gTurnB;
float gCarve;
float gBreath;
float gBeat;
float gBank;
float gFold;
float gSix;
float gLeaf;
/** How far the star is wound into a galaxy, in turns of the angle by the distance. */
float gWhirl;
vec3 gLead;
float gDeep;
/** 3 inside the Fractal control's smaller copy, 1 elsewhere: how much sooner the ledges get too small to draw. */
float gSmall = 1.0;
/** How loud note i of the octave sounds, 0..1. */
float flNote(float i) {
    return clamp(sndChroma(i) * uSoundDrive, 0.0, 1.0);
}

/** From the last read. 0 cliff, 1 blade, 2 core, 3 streamer. */
float gMat;
vec4 gTrap;

/** The road's bend at distance z ahead. */
vec2 flRoad(float z) {
    float a = NEB_TAU * (z + gZ) / 512.0;
    return gRoad * vec2(1.5 * sin(9.0 * a) + 0.8 * sin(23.0 * a), 0.7 * sin(14.0 * a));
}

float flCliff(vec3 p, vec2 road) {
    float w = NEB_TAU * (p.z + gZ) / 512.0;
    p.xy -= road;
    p.xy = nebRot(gRoll + 0.35 * sin(5.0 * w)) * p.xy;
    // One side stands lower than the other and further on, so the two are not twins.
    float side = p.x > 0.0 ? 1.0 : -1.0;
    float room = abs(p.x);
    float z = p.z + gZ + side * 2.6;
    vec3 q = vec3(room - gWide - 1.9, p.y + 0.5 * side, abs(mod(z, 2.0 * FL_LEN) - FL_LEN) - 0.5 * FL_LEN);
    float s = 1.0;
    float a = gTurnA + 0.35 * sin(3.0 * w + side) + 0.2 * side;
    float b = gTurnB + 0.30 * sin(7.0 * w + 2.0);
    mat2 ra = nebRot(a);
    mat2 rb = nebRot(b);
    float d = 1.0e3;
    vec4 trap = vec4(1.0e3, 1.0e3, 0.0, 0.0);
    vec3 off = vec3(1.0, 1.9, 2.0) + vec3(0.12, 0.2, 0.0) * gBreath;
    for (int i = 0; i < 4; i++) {
        q = abs(q) - off;
        q.xy = ra * q.xy;
        q.yz = rb * q.yz;
        if (q.x < q.y) q.xy = q.yx;
        // Each generation leaves a slab, thinner than the last.
        vec3 e = abs(q) - vec3(0.95 - 0.12 * float(i), 0.13, 1.35);
        float slab = (length(max(e, 0.0)) + min(max(e.x, max(e.y, e.z)), 0.0) - 0.05) * s;
        if (slab < d) {
            d = slab;
            trap.z = float(i);
        }
        trap.x = min(trap.x, abs(q.y));
        trap.y = min(trap.y, length(q.xz));
        q *= gCarve;
        s /= gCarve;
        off *= 0.93;
        if (s < gDeep * gSmall * max(p.z, 1.0)) break;
    }
    trap.w = side;
    gTrap = trap;
    // The way is always clear.
    float clear = 0.75 * gWide + 0.25 - room;
    return max(d, clear) * 0.62;
}

/** One blade: from the middle out along x, long and wide, its end bent back out of the plane by the cup. */
float flBladeAt(vec3 q, float len, float wide, float cup, inout vec4 at) {
    float u = clamp(q.x / len, 0.0, 1.0);
    float th = q.y / wide;
    float w = wide * (0.10 + 0.95 * sin(NEB_PI * pow(u, 0.62)));
    float z = q.z + cup * q.x * (0.4 + 0.6 * q.x / len) + 0.22 * th * th * wide;
    at = vec4(u, th, 0.0, (w - abs(q.y)) / wide);
    return max(max(abs(q.y) - w, max(-q.x, q.x - len)), abs(z) - 0.012);
}

/** Into the sector nearest, of n round z. */
vec3 flSector(vec3 q, float n, float turn) {
    float seg = NEB_TAU / n;
    float a = atan(q.y, q.x) + turn;
    a = mod(a + 0.5 * seg, seg) - 0.5 * seg;
    return vec3(length(q.xy) * vec2(cos(a), sin(a)), q.z);
}

float flStar(vec3 p) {
    vec3 q = p - gLead;
    float r = length(q);
    float most = 1.45 * gLeaf * (1.0 + 0.55 * gFold) + 0.05;
    if (r > most + 0.3) return r - most;
    // It lies a little aslant, and rocks.
    q.xz = nebRot(0.35 * sin(gT * 0.41)) * q.xz;
    q.yz = nebRot(0.35 * cos(gT * 0.33)) * q.yz;
    // The core: a cut stone, between octahedron and ball.
    vec3 b = abs(q);
    float d = mix(r - 0.13, (b.x + b.y + b.z - 0.21) * 0.577, 0.5 + 0.5 * sin(gT * 0.5));
    gMat = 2.0;
    gTrap = vec4(q.z, atan(q.y, q.x), 0.0, 0.0);
    float turn = gBank + gT * 0.17 + gWhirl * r;
    float cup = 0.30 * sin(gBeat * 0.5) + 0.25 + 1.25 * gFold;
    float len = 0.86 * gLeaf;
    float wide = len * mix(0.13, 0.40, gSix);
    float s = 1.0;
    vec4 at;
    float best = 1.0e3;
    vec4 kept = vec4(0.0);
    vec3 c = q;
    for (int i = 0; i < 3; i++) {
        float fi = float(i);
        c = flSector(c, i == 0 ? 6.0 : 5.0, i == 0 ? turn : gWhirl * 0.8 + fi * 0.5 + 0.22 * gT * (2.0 * fi - 3.0));
        float e = flBladeAt(c, len, wide, cup, at) * s;
        if (e < best) {
            best = e;
            kept = vec4(at.xy, fi, at.w);
        }
        // On to its end, where a smaller star sits.
        c.x -= 0.92 * len;
        c.z += cup * 0.92 * len * 0.95;
        c *= 2.35;
        s /= 2.35;
    }
    // A second star behind, of thin blades, turning the other way.
    c = flSector(q - vec3(0.0, 0.0, 0.10), 9.0, -0.6 * turn - 0.21 * gT);
    float e = flBladeAt(c, len * (1.35 - 0.5 * gSix), 0.07 * len, 0.5 * cup, at);
    if (e < best) {
        best = e;
        kept = vec4(at.xy, 3.0, at.w);
    }
    best *= 0.55 / (1.0 + 0.35 * abs(gWhirl));
    if (best < d) {
        d = best;
        gMat = 1.0;
        gTrap = kept;
    }
    return d;
}

float flMap(vec3 p, vec2 road) {
    float d = flStar(p);
    float mat = gMat;
    vec4 trap = gTrap;
    // Two streamers run back from it toward the eye.
    float back = gLead.z - 0.45 - p.z;
    if (back > -0.3 && d > 0.02) {
        vec2 c = p.xy - gLead.xy;
        c.y += 0.12 * back - 0.10 * back * sin(2.2 * back - gBeat * 0.5);
        c.x = abs(c.x - 0.10 * back * sin(1.7 * back - gT * 1.3)) - 0.05 - 0.13 * back;
        float turn = 3.0 * back - gT;
        c = nebRot(turn) * c;
        vec2 e = abs(c) - vec2(0.05, 0.006) * smoothstep(2.6, 0.6, back);
        float f = max(length(max(e, 0.0)) + min(max(e.x, e.y), 0.0), max(-back, back - 2.3)) * 0.6;
        if (f < d) {
            d = f;
            mat = 3.0;
            trap = vec4(back, c.x, 0.0, 0.0);
        }
    }
    float e = flCliff(p, road);
    if (e < d) {
        d = e;
        mat = 0.0;
        trap = gTrap;
    }
    gMat = mat;
    gTrap = trap;
    return d;
}

float flField(vec3 p) {
    bool idle = growIdle() && !(uLife > 0.0);
    float k = idle ? 1.0 : growOpen(p, 0.18);
    vec3 q = idle ? p : growOpened(p, k);
    float d = 1.0e3;
    float first = 1.0e3;
    vec4 trap = vec4(0.0);
    float mat = 0.0;
    for (int i = min(int(uSpawn), 0), n = growPasses(); i < n; i++) {
        if (i == 1 && !(uSpawn > 0.0)) continue;
        if (i == 2 && !(uFractal > 0.0)) continue;
        if (i > 2 && !growBorn(i - 3)) continue;
        vec3 at = i == 0 ? q : (i == 1 ? q - vec3(1.1, 0.8, 1.6) * uSpawn : (i == 2 ? growChildSpace(q, 3.0, 2.0) : growBirthAt(i - 3, p)));
        gSmall = i == 2 ? 3.0 : 1.0;
        float e = flMap(at, flRoad(at.z));
        if (i == 0) first = e;
        // At rest the map alone, read once.
        if (idle) {
            d = e;
            break;
        }
        if (i == 2) e = growFractalChild(e / 3.0, first, growFractalReach(0.25));
        if (i < 3) e *= k;
        if (i > 2) e = growBirthDist(e);
        if (e < d) {
            d = e;
            trap = gTrap;
            mat = gMat;
        }
    }
    if (!idle) {
        gTrap = trap;
        gMat = mat;
    }
    return d;
}

/** What the last walk met. */
bool gHit;
float gFar;
vec3 gNor;
float gShut;

/**
 * Along the ray to the first thing, and then, in the same loop, the reads about the hit: four for its slope,
 * one along that for how shut in the place is. One loop, so the field stands once in the
 * program and compiles fast. A pixel is px.x + px.y t wide.
 */
void flWalk(vec3 ro, vec3 rd, float t, float far, float n, vec2 px) {
    gHit = false;
    gNor = vec3(1.0e-7);
    gShut = 1.0;
    float mat = 0.0;
    vec4 trap = vec4(0.0);
    vec3 p = ro;
    float h = 0.0;
    int k = -1;
    for (int i = 0; i < FL_STEPS + 5; i++) {
        vec3 c = vec3(k < 2 ? 1.0 : -1.0, k == 0 || k == 2 ? 1.0 : -1.0, k == 0 || k == 3 ? 1.0 : -1.0);
        if (k < 0) {
            if (float(i) >= n || t > far) break;
            p = ro + rd * t;
        }
        if (k == 4) gNor = normalize(gNor);
        float d = flField(k < 0 ? p : p + (k < 4 ? h * c : gNor * 0.22));
        if (k < 0) {
            float w = px.x + px.y * t;
            if (d < 0.7 * w + 0.0008) {
                gHit = true;
                mat = gMat;
                trap = gTrap;
                h = clamp(w, 0.0025, 0.08);
                k = 0;
            } else {
                t += d;
            }
            continue;
        }
        if (k < 4) gNor += c * d;
        else gShut = clamp(d / 0.13, 0.0, 1.0);
        k++;
        if (k == 5) break;
    }
    gFar = t;
    gMat = mat;
    gTrap = trap;
}

/** The palette from gKey on, mixed once a pixel; read back and forth, so it never jumps at the end of its span. */
vec3 gInk[14];

// Fixed reads and weights, no computed index: this is copied in at every call, and an index makes the first draw slow.
vec3 flCol(float t) {
    float x = 12.0 * (1.0 - abs(mod(t, 2.0) - 1.0));
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * max(1.0 - abs(x - k), 0.0)
        + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * max(1.0 - abs(x - 4.0 - k), 0.0)
        + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * max(1.0 - abs(x - 8.0 - k), 0.0)
        + gInk[12] * max(x - 11.0, 0.0);
}

/** How far the forms are given over to the flow, and how far the flow is mirrored: both come and go with the song. */
float gMelt1;
float gMirror;
float gRush;
/** Where the beat's ring starts in the flow, how far out it is by now, how strong; how bright the threads are. */
vec3 gAim = vec3(0.0, 0.0, 1.0);
vec2 gRing;
float gLine;

/**
 * The flow: one liquid pattern in every direction, warp fed by warp, that covers world and forms alike. A form
 * asks for it along the ray pushed by its normal, not at all at its outline, so the bands run on across the edge
 * and bend over what is there.
 */
vec3 flFlow(vec3 d) {
    // Round the way ahead and inward without end.
    float r = length(d.xy);
    float zoom = log(r + 0.10);
    vec2 u = nebRot(1.2 * zoom + 0.10 * gT) * d.xy / (r + 0.10);
    // Six-fold where it is mirrored.
    vec2 six = vec2(u.x * u.x * u.x - 3.0 * u.x * u.y * u.y, 3.0 * u.x * u.x * u.y - u.y * u.y * u.y);
    vec3 q = vec3(mix(u, abs(six), gMirror) * 1.7, 2.6 * zoom + 0.45 * gT);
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
    float s = sin(v * 2.5 + gRush);
    float turn = 0.10 * sin(0.11 * gT);
    vec3 one = flCol(0.04 + 0.11 * sin(0.7 * w) + turn);
    vec3 two = flCol(0.27 + 0.10 * sin(0.6 * v + 1.0) - turn) * 0.50;
    vec3 hot = mix(flCol(0.52 + 0.2 * sin(0.5 * w + 2.0)), vec3(1.0, 0.92, 0.82), 0.35);
    vec3 col = mix(two, one * 1.05, smoothstep(-0.22, 0.22, s));
    float fine = sin(v * 12.5 + 2.0 * w);
    col *= 0.86 + 0.22 * smoothstep(-0.4, 0.4, fine);
    return col + hot * (exp(-14.0 * abs(s)) * gLine + 0.16 * smoothstep(0.75, 1.0, fine));
}

/** The bright end of the canyon: a sun whose corona is a Julia set, over ribbed air and an abyss of cloud. */
vec3 flSky(vec3 rd, float hats) {
    vec3 dawn = mix(flCol(0.02), vec3(1.0, 0.88, 0.70), 0.55);
    vec3 high = mix(flCol(0.46), vec3(0.75, 0.9, 1.0), 0.2) * 0.62;
    vec3 low = mix(flCol(0.18), flCol(0.30), 0.5) * 0.45;
    float h = rd.y;
    vec3 col = mix(dawn, h > 0.0 ? high : low, smoothstep(0.0, h > 0.0 ? 0.6 : 0.45, abs(h)));
    float f = nebFbm2(vec2(rd.x * 2.2 + 0.03 * gT, h * 7.0) + 1.3 * nebFbm2(rd.xy * 2.0, 2.0), 4.0);
    col = mix(col, dawn * 1.08, smoothstep(0.45, 0.75, f) * 0.6 * exp(-abs(h) * 2.5));
    col = mix(col, flFlow(rd), 0.75);
    // The corona: z to z squared plus c, c wandering round the edge of the set.
    vec2 z = (rd.xy - vec2(0.0, 0.05)) * 2.5;
    float r0 = length(z);
    z = nebRot(0.05 * gT) * z;
    float ca = 0.11 * gT + 2.3;
    vec2 c = 0.7885 * vec2(cos(ca), sin(ca)) * (0.97 + 0.03 * sin(gT * 0.4));
    float n = 0.0;
    float line = 1.0e3;
    float mag = 1.0;
    for (int i = 0; i < 14; i++) {
        mag *= 2.0 * length(z);
        z = vec2(z.x * z.x - z.y * z.y, 2.0 * z.x * z.y) + c;
        line = min(line, abs(z.x * z.y));
        float r2 = dot(z, z);
        if (r2 > 16.0) {
            n += 1.0 - log2(max(log2(r2) * 0.25, 1.0e-3));
            break;
        }
        n += 1.0;
    }
    float show = smoothstep(1.25, 0.35, r0);
    vec3 hue = flCol(0.05 + 0.075 * n);
    col = mix(col, hue * 0.95, show * smoothstep(1.5, 6.0, n) * 0.75);
    col += dawn * exp(-line * 14.0) * show * 0.35;
    col += dawn * (0.35 * exp(-r0 * r0 * 9.0));
    col += nebStars(nebSky(rd), 7.0, 2, vec2(0.0), 1.0, 0.35, hats, gT) * smoothstep(0.25, 0.6, abs(h)) * 0.7;
    return col;
}

/** The blades' painting: mirrored, turned inside out and mirrored again. x the lines, y the tone. */
vec2 flPaint(vec2 q, float px) {
    vec2 z = q;
    float mag = 1.0;
    float line = 1.0e3;
    float tone = 0.0;
    vec2 off = vec2(0.62 + 0.10 * sin(gT * 0.17), 0.44 + 0.08 * cos(gT * 0.21));
    for (int i = 0; i < 6; i++) {
        z = abs(z);
        // The painting is folded, not the blade.
        float k = 1.15 / clamp(dot(z, z), 0.18, 1.0);
        z = z * k - off;
        mag *= k;
        if (mag * px > 0.7) break;
        line = min(line, min(abs(z.x), abs(z.y)) / mag);
        tone += exp(-3.0 * abs(length(z) - 0.4));
    }
    return vec2(1.0 - smoothstep(0.004, 0.006 + px, line), tone * 0.28);
}

// The climb, x: 0 to 1 through a build, a step further with every bar of it and never at rest (the engine's own
// build-up is full within a second); let go over the drop's first moments. y: the bars counted, each eased in
// over its first half: what a new bar turns over is a wave of this, so it runs on through any section.
vec2 flClimb(NebSong m) {
    float ph = clamp(SND_BAR_PHASE, 0.0, 1.0);
    float ease = smoothstep(0.0, 0.55, ph);
    float swell = smoothstep(0.1, 0.95, m.build);
    float up = 0.2 * swell;
    up = up * (1.0 - SND_IN_DROP) + 0.8 * (1.0 - exp(-0.42 * SND_CLIMB));
    return vec2(up, floor(m.bars) + ease);
}

void main() {
    vec2 uv = view();
    NebIn k = nebSetup();
    NebSong m = nebSong();
    vec2 climb = flClimb(m);
    gT = nebTime();
    float chaos = nebChaos();
    float e = nebEnergy();
    float walk = floor(m.bars / 8.0) + smoothstep(0.80, 1.0, fract(m.bars / 8.0));
    gKey = nebKeyShift(0.1) + 0.35 * nebKnob(3) + 0.07 * sin(1.9 * walk) + (0.05 + 0.13 * climb.x) * sin(1.6 * climb.y);
    for (int i = min(int(uSpawn), 0); i < 14; i++) gInk[i] = nebRich(pal(gKey + float(i) / 12.0), 0.4);

    float drop = SND_IN_DROP;
    // It is thrown a little past where it settles.
    if (abs(SND_SECTION_STATE - 3.0) < 0.5) {
        float bars = SND_SECTION_BARS + clamp(SND_BAR_PHASE, 0.0, 1.0);
        drop += 0.3 * exp(-4.5 * 0.7 * bars) * sin(6.0 * bars);
    }
    gMelt1 = clamp(0.30 + 0.24 * sin(1.45 * climb.y + 0.5) + 0.22 * climb.x + 0.12 * drop, 0.0, 0.75);
    gMirror = clamp(0.5 + 0.9 * sin(0.8 * climb.y + 0.4) + drop, 0.0, 1.0);
    float since = fract(m.beats);
    gRing = vec2(1.7 * since, 0.55 * smoothstep(0.0, 0.1, since) * (1.0 - since) * (0.35 + 0.65 * e + 0.5 * m.kick));
    gLine = 0.40 + 0.75 * m.hat;
    gRush = 0.55 * gT + 1.1 * clamp(sndShaped(SND_LOW), 0.0, 1.0) + 0.6 * m.kick;
    float build = climb.x * (1.0 - clamp(drop, 0.0, 1.0));
    float hold = 0.35 + 0.65 * build;

    gZ = mod(uCamPos.z * 1.5, 512.0);
    gWide = (1.25 + 0.2 * sin(gT * 0.15) - 0.30 * build + 0.22 * hold * sin(2.2 * climb.y) + 1.1 * drop) * exp(1.7 * nebKnob(5));
    gRoll = 0.25 * sin(gT * 0.11) + 2.4 * nebKnob(2) + 0.5 * drop * sin(gT * 0.25) + 0.45 * hold * sin(1.4 * climb.y);
    gRoad = (0.5 + 1.3 * chaos) * (1.0 + 1.2 * nebKnob(2));
    float mids = clamp(sndShaped(SND_MIDDLE), 0.0, 1.0);
    gTurnA = 0.35 + 0.45 * sin(1.3 * walk + gT * 0.06) + 0.32 * hold * sin(1.9 * climb.y) + 0.12 * mids + 0.9 * k.detail;
    gTurnB = 0.20 + 0.30 * cos(0.9 * walk + gT * 0.05) + 0.30 * hold * sin(1.3 * climb.y + 0.9);
    gCarve = 2.05 + 0.9 * nebKnob(1) + 0.16 * build * sin(2.6 * climb.y);
    gBreath = clamp(sndShaped(SND_LOW), 0.0, 1.0) * (0.5 + 0.5 * e) * 1.6;
    gBeat = NEB_PI * (floor(m.beats) + smoothstep(0.0, 0.7, fract(m.beats))) * 1.0 + gT * 0.8;
    gBeat += 1.2 * m.kick * (1.0 + 2.0 * nebKnob(0));
    gBank = 0.25 * sin(gT * 0.33) + 0.35 * m.snare * (SND_SNARE_TOGGLE > 0.5 ? 1.0 : -1.0);
    gFold = clamp(build * (0.52 + 0.46 * cos(2.5 * climb.y)), 0.0, 1.0);
    gSix = clamp(0.45 + 0.35 * sin(climb.y * 1.15 - 1.2) + 2.4 * nebKnob(4) + drop + 0.35 * build, 0.0, 1.0);
    gWhirl = 0.35 * sin(gT * 0.31) + 0.75 * hold * sin(1.55 * climb.y + 0.4) + 0.5 * k.detail;
    gLeaf = (0.95 + 0.14 * m.kick * (1.0 + 2.0 * nebKnob(0)) + 0.40 * drop) * (1.0 - 0.15 * build);

    float asp = uResolution.x / max(uResolution.y, 1.0);
    float wide = clamp((asp - 0.45) / 0.55, 0.0, 1.0);
    vec3 rd = camRayDir(uv);
    rd.xy = nebRot(0.34 * sin(gT * 0.36) - 0.3 * gBank) * rd.xy;
    vec3 ro = vec3(flRoad(0.0), 0.0);
    // The eye swings from one side of the star to the other, over it and under.
    ro.xy += vec2(0.42 * sin(gT * 0.43), 0.34 * sin(gT * 0.61 + 1.0)) * min(gWide, 1.4);
    // The star flies the same road, a little ahead, and strays across it.
    float ahead = mix(4.4, 3.1, wide) + 1.0 * sin(gT * 0.52 + 0.7) + 0.5 * drop;
    gLead = vec3(flRoad(ahead), ahead);
    gLead.xy += vec2(mix(0.10, 0.35, wide) * sin(gT * 0.31), 0.10 * sin(gT * 0.43));
    // Look where the star goes.
    vec3 f = normalize(vec3(mix(ro.xy, gLead.xy, 0.8) - vec2(0.0, 0.15), ahead) - vec3(ro.xy, 0.0));
    vec3 r = normalize(vec3(f.z, 0.0, -f.x));
    rd = r * rd.x + cross(f, r) * rd.y + f * rd.z;
    growSetup(ro, 3.0, false);
    gGrowBasis = uCamBasis;

    float px1 = 2.0 / (max(uCamFocal, 0.1) * max(uResolution.y, 1.0));
    gDeep = 1.6 * px1;
    vec3 sky = flSky(rd, m.hat);
    vec3 dawn = mix(flCol(0.02), vec3(1.0, 0.88, 0.70), 0.55);
    vec3 col = sky;
    float t = 0.15 + 0.1 * nebDither();
    float farT = 34.0;
    float n = min(uSteps, float(FL_STEPS));
    flWalk(ro, rd, t, farT, n, vec2(0.0, px1));
    bool hit = gHit;
    t = gFar;
    if (hit) {
        vec3 p = ro + rd * t;
        float mat = gMat;
        vec4 trap = gTrap;
        float px = px1 * t;
        vec3 nor = gNor;
        float occ = gShut;
        vec3 L = normalize(vec3(0.15, 0.35, 0.92));
        vec3 over = normalize(vec3(-0.5, 0.8, -0.35));
        float ndv = clamp(dot(nor, -rd), 0.0, 1.0);
        vec3 base;
        vec3 lit = vec3(0.0);
        float shine = 0.25;
        float thin = 0.0;
        if (mat < 0.5) {
            float gen = trap.z;
            float seam = 1.0 - smoothstep(0.0, 0.05 + 2.0 * px, trap.x);
            float strata = nebFbm2(vec2(p.y * 5.0 + trap.x * 3.0, trap.y * 2.0 + trap.w), 3.0);
            base = mix(flCol(0.92 - 0.10 * gen + 0.03 * p.z), flCol(0.22 + 0.10 * gen), smoothstep(0.1, 0.9, trap.y * 0.7 + 0.4 * (strata - 0.5)) * 0.75) * 1.15;
            base = mix(base, vec3(1.0, 0.90, 0.78), 0.35 * smoothstep(0.45, 0.7, strata));
            base = mix(base, base * 0.35, smoothstep(0.86, 1.0, sin(trap.x * 60.0)) * (1.0 - smoothstep(0.004, 0.02, px)));
            // Film over the stone.
            base = mix(base, flCol(1.1 * ndv + 0.06 * p.z), 0.22 + 0.4 * max(nebKnob(3), -0.4));
            base = mix(base, flFlow(rd + 0.8 * nor * ndv) * 1.25, 0.15 + gMelt1);
            float note = flNote(floor(mod(gen * 5.0 + floor(trap.y * 2.0), 12.0)));
            lit = base * 0.10 + flCol(0.50 + 0.10 * gen + 0.04 * p.z) * seam * (0.05 + 0.95 * note) * (1.0 + 1.6 * nebKnob(3));
        } else if (mat < 1.5) {
            float u = trap.x;
            vec2 paint = flPaint(vec2(u * 1.5 - 0.7, trap.y * 0.75) + 0.3 * trap.z, px * 1.6);
            float vein = abs(fract((trap.y / (0.25 + u)) * 3.5 + 0.5) - 0.5) * (0.25 + u);
            float loud = clamp(sndSpectrum(0.05 + 0.8 * u), 0.0, 1.0);
            base = mix(flCol(0.0 + 0.30 * paint.y + 0.15 * trap.z), flCol(0.36 + 0.35 * paint.y), smoothstep(0.15, 0.85, u + 0.25 * sin(3.0 * paint.y)));
            base = mix(base, vec3(1.0, 0.94, 0.82), paint.x * 0.4);
            base = mix(base, flFlow(rd + 0.5 * nor * ndv) * 1.2, 0.6 * gMelt1);
            float rim = smoothstep(0.10, 0.05, trap.w);
            base = mix(base, vec3(0.05, 0.01, 0.09), rim * 0.85);
            base = mix(base, vec3(1.0, 0.78, 0.4), smoothstep(0.03, 0.02, trap.w));
            lit = flCol(0.10 + 0.6 * u) * smoothstep(0.05, 0.0, vein) * (0.1 + 1.4 * loud) + base * 0.22;
            shine = 0.4;
            thin = 1.0;
        } else if (mat < 2.5) {
            base = mix(vec3(1.0, 0.80, 0.45), flCol(0.62), 0.5 + 0.5 * sin(trap.x * 42.0 + 2.0 * trap.y));
            lit = flCol(0.05) * (0.25 + 0.6 * m.kick);
            shine = 0.6;
        } else {
            base = mix(flCol(0.15 * trap.x), vec3(1.0, 0.9, 0.75), smoothstep(0.03, 0.045, abs(trap.y)));
            lit = base * 0.35;
            thin = 0.6;
        }
        vec3 up = mix(flCol(0.22) * 0.35, flCol(0.46) * 0.5 + 0.12, 0.5 + 0.5 * nor.y);
        float key = clamp(dot(nor, over), 0.0, 1.0);
        float sun = clamp(dot(nor, L), 0.0, 1.0);
        col = base * (vec3(1.0, 0.95, 0.9) * key * 0.65 + dawn * sun * 1.1 + up * 0.9 + 0.06) * (0.18 + 0.82 * occ);
        col += base * dawn * clamp(-dot(nor, L) * sign(dot(nor, -rd)), 0.0, 1.0) * thin * 0.8;
        col += dawn * pow(1.0 - ndv, 3.0) * 0.5 * occ;
        col += vec3(1.0, 0.96, 0.9) * pow(clamp(dot(reflect(rd, nor), over), 0.0, 1.0), 26.0) * shine * occ;
        col += lit;
        float haze = 1.0 - exp(-0.0032 * t * t);
        col = mix(col, mix(sky, dawn, 0.25), haze);
    }
    // Dust in the air, hung along the way.
    for (int i = 0; i < 5; i++) {
        float seed;
        vec3 c = nebAlong(floor(uCamPos.z * 0.5) + float(i), 2.0, vec2(1.0, 0.9), 3.0, seed);
        c.z -= uCamPos.z;
        c.xy += flRoad(c.z);
        float tt;
        float dist = nebRayPoint(ro, rd, c, tt);
        if (tt > 0.3 && (!hit || tt < t)) col += mix(flCol(seed), vec3(1.0, 0.9, 0.7), 0.4) * (0.15 + 1.4 * m.hat) * 0.0004 / (0.0005 + dist * dist) * nebAlongFade(tt, 11.0);
    }
    col = col / (1.0 + 0.2 * col);
    fragColor = vec4(grade(col), 1.0);
}

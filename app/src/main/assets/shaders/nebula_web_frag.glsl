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

// Nebula Web: the lace that hangs in silk.
//
// Fractal: a gyroid pierced by a finer gyroid, pierced by a finer one; a minimal surface at three sizes.
// In a cave of banded stone, open here and there to a pearl light, a drop of mirror lace hangs on silk over a
// still pool. You look through its curtains into curtains, and every wall mirrors the rest. The same field, larger,
// has eaten out the cave. Round the lace goes a jewel of frames in frames, each sliding between octahedron and cube,
// and behind it stands a spun sheet, webs in the gaps of webs. When the lace swells you pass through its wall and
// are inside.
// One liquid pattern, warp fed by warp, lies over the whole frame, rock, pool and lace: bands run from the sky across the
// outline of a form and bend over it. How far the forms sink into it, and how far it is mirrored, turns with the
// bars; a beat sends one ring out through all of it, bass drives the bands on, hats light the threads between.
// The eye travels all the while: round, in and out, up and down.
//
// Music: kick - the lace beats; snare - the frames of the jewel turn a notch; bass - the silk swings; mids - the lace opens
// and closes; notes - each depth of the lace glows; hats - dew flashes; spectrum - the rings of the spun sheet;
// build - bar by bar the lace grows finer and changes its cut, and the silk pulls taut; drop - it bursts into lace and swells
// over you until there is nothing else, then lets you out; phrase - the field slides on through the lace.
// Knobs: 0 PULSE "Lace pulse", 1 TEXTURE "Lace holes", 2 FLOW "Silk sway", 3 TONE "Pearl to oil",
// 4 BUILD "Inner shells", 5 SPACE "Lace size".
// Complexity slides the lace, Chaos and Warp make it run like wax, Energy the depth of the beat.
// Cost: at most 64 steps seen and 28 mirrored, once; three gyroids in the lace, two in the cave.

#define WB_STEPS 64
#define WB_POOL (-1.75)

float gKey;
float gT;
float gR;
float gFreq;
float gSheet;
float gHole;
float gCure;
float gSlide;
float gMelt;
float gSway;
/** The six threads' ways out of the lace, and how each hangs and swings at its middle. */
vec3 gThread[6];
vec3 gHang[6];
float gStep;
float gNear;
vec3 gEye;
vec3 gJewel;
mat3 gTurnJ;
mat3 gStand;
mat3 gMixA;
mat3 gMixB;
/** How loud note i of the octave sounds, 0..1. */
float wbNote(float i) {
    return clamp(sndChroma(i) * uSoundDrive, 0.0, 1.0);
}

/** From the last read. 0 lace, 1 cave, 2 silk, 3 jewel. */
float gMat;
vec4 gTrap;

mat3 wbTurn(vec3 a, float r) {
    float c = cos(r);
    float s = sin(r);
    vec3 k = a * (1.0 - c);
    return mat3(k.x * a + vec3(c, s * a.z, -s * a.y), k.y * a + vec3(-s * a.z, c, s * a.x), k.z * a + vec3(s * a.y, -s * a.x, c));
}

float wbGyroid(vec3 p) {
    return dot(sin(p), cos(p.yzx));
}

float wbLace(vec3 p) {
    float r = length(p);
    // A drop, drawn up to its thread and heavy below, with a slow swell going round it.
    float R = gR * (1.0 + 0.10 * sin(2.0 * p.y / max(gR, 0.3) + 0.6 * gT) + 0.05 * sin(3.0 * p.x / max(gR, 0.3) - 0.5 * gT));
    float ball = r - R;
    if (ball > 0.35) return ball * 0.8;
    vec3 q = p;
    if (gMelt > 0.0) q += gMelt * 0.10 * sin(p.yzx * 3.0 + vec3(0.7, 0.9, 0.8) * gT);
    q = q * gFreq + vec3(0.0, gSlide, 0.4 * gSlide);
    float a = wbGyroid(q);
    float b = 0.0;
    float c = 0.0;
    // A curtain, then, near it, what the finer fields leave of it.
    float d = (abs(a) - gSheet) / (1.5 * gFreq);
    if (d < 0.08) {
        b = wbGyroid(gMixA * q * 2.3);
        c = wbGyroid(gMixB * q * 5.1);
        d = max(d, (b - gHole) / (3.6 * gFreq));
        d = max(d, (c - gHole - 0.25) / (8.0 * gFreq));
    }
    // Cured, its holes fill part of the way back toward one bare drop.
    d = max(mix(d, ball - 0.02, 0.3 * gCure), ball);
    gTrap = vec4(a, b, c, r / max(R, 0.1));
    return d * 0.85;
}

float wbCave(vec3 p) {
    float r = length(p * vec3(1.0, 0.92, 1.0));
    float room = 5.0 - r;
    if (room > 1.25) return (room - 1.1) * 0.8 + 0.02;
    vec3 q = p * 1.15 + vec3(1.0, 0.05 * gT, 2.0);
    float a = wbGyroid(q);
    float b = wbGyroid(gMixA * q * 2.7);
    gTrap = vec4(a, b, r, 0.0);
    // The rock stands in where the field is high; past it there are ways out.
    float d = room - 0.55 * a - 0.17 * b;
    return max(d, r - 6.4) * 0.6;
}

float wbSilk(vec3 p) {
    float d = 1.0e3;
    for (int i = min(int(uSpawn), 0); i < 6; i++) {
        float fi = float(i);
        // Fixed reads and weights, no computed index: this runs at every step.
        vec3 one = vec3(i == 0, i == 1, i == 2);
        vec3 two = vec3(i == 3, i == 4, i == 5);
        vec3 v = mat3(gThread[0], gThread[1], gThread[2]) * one + mat3(gThread[3], gThread[4], gThread[5]) * two;
        vec3 hang = mat3(gHang[0], gHang[1], gHang[2]) * one + mat3(gHang[3], gHang[4], gHang[5]) * two;
        float u = clamp(dot(p, v), 0.6 * gR, 5.0);
        float w = sin(NEB_PI * clamp((u - gR * 0.6) / (4.4 - 0.6 * gR), 0.0, 1.0));
        float r = length(p - v * u - w * hang);
        if (r > 0.25) {
            d = min(d, r - 0.08);
            continue;
        }
        // Dew, in uneven drops.
        float x = u * (1.3 + 0.3 * fi) + 0.35 * sin(u * 4.0) - 0.10 * gT;
        float drop1 = pow(0.5 + 0.5 * cos(NEB_TAU * x), 9.0);
        float e = r - 0.008 - 0.002 * fi * step(3.5, fi) - 0.034 * drop1 * (0.55 + 0.45 * sin(floor(x + 0.5) * 2.3));
        // A thread that crosses before the eye thins away to nothing.
        e += 0.06 * smoothstep(1.9, 0.9, length(p - gEye));
        if (e < d) {
            d = e;
            gTrap = vec4(fi, drop1, u, 0.0);
        }
    }
    return d * 0.85;
}

/** The jewel: a cut stone in three frames, one in another, each its own way between octahedron and cube. */
float wbJewel(vec3 p) {
    vec3 q = p - gJewel;
    float r = length(q);
    if (r > 0.42) return r - 0.32;
    q = gStand * q / 0.62;
    vec3 a = abs(q);
    // The stone.
    float d = max(max(a.x, max(a.y, a.z)) - 0.085, (a.x + a.y + a.z - 0.15) * 0.577);
    gTrap = vec4(q.xy, d, 0.0);
    float s = 0.27;
    for (int i = 0; i < 3; i++) {
        float fi = float(i);
        a = abs(q);
        float hi = max(a.x, max(a.y, a.z));
        float lo = min(a.x, min(a.y, a.z));
        float mid = a.x + a.y + a.z - hi - lo;
        float t = s * 0.085;
        // An octahedron's edges lie where one of the three is nothing, a cube's where two are at their most.
        float oct = max(abs((hi + mid + lo - s) * 0.577) - t, lo - t);
        float cube = max(abs(hi - 0.62 * s) - t, 0.62 * s - 1.6 * t - mid);
        float e = mix(oct, cube, 0.5 + 0.5 * sin(gT * 0.5 + 2.1 * fi)) * 0.7;
        if (e < d) {
            d = e;
            gTrap = vec4(q.x / s + 0.5 * q.y / s, fi, d, 1.0);
        }
        q = gTurnJ * q;
        s *= 1.32;
    }
    return d * 0.62;
}

float wbMap(vec3 p) {
    float d = wbLace(p);
    vec4 trap = gTrap;
    gMat = 0.0;
    float e = wbCave(p);
    // The lace runs into the rock like wax where they come near.
    float h = max(0.20 - abs(d - e), 0.0) / 0.20;
    if (e < d) {
        gMat = 1.0;
        trap = gTrap;
    }
    d = min(d, e) - h * h * 0.05;
    e = wbSilk(p);
    if (e < d) {
        d = e;
        gMat = 2.0;
        trap = gTrap;
    }
    e = wbJewel(p);
    if (e < d) {
        d = e;
        gMat = 3.0;
        trap = gTrap;
    }
    gTrap = trap;
    // Room for the eye when the lace comes over it.
    return max(d, gNear - length(p - gEye));
}

float wbField(vec3 p) {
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
        vec3 at = i == 0 ? q : (i == 1 ? q - growSpawnShift(vec3(0.0, 0.0, 1.0), 1.0) : (i == 2 ? growChildSpace(q, 3.0, 2.0) : growBirthIn(i - 3, p, vec3(0.0), 1.5 * length(gEye), true)));
        float e = wbMap(at);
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
void wbWalk(vec3 ro, vec3 rd, float t, float far, float n, vec2 px) {
    gHit = false;
    gNor = vec3(1.0e-7);
    gShut = 1.0;
    float mat = 0.0;
    vec4 trap = vec4(0.0);
    vec3 p = ro;
    float h = 0.0;
    int k = -1;
    for (int i = 0; i < WB_STEPS + 5; i++) {
        vec3 c = vec3(k < 2 ? 1.0 : -1.0, k == 0 || k == 2 ? 1.0 : -1.0, k == 0 || k == 3 ? 1.0 : -1.0);
        if (k < 0) {
            if (float(i) >= n || t > far) break;
            p = ro + rd * t;
        }
        if (k == 4) gNor = normalize(gNor);
        float d = wbField(k < 0 ? p : p + (k < 4 ? h * c : gNor * 0.12));
        if (k < 0) {
            float w = px.x + px.y * t;
            if (d < 0.9 * w + 0.0008) {
                gHit = true;
                mat = gMat;
                trap = gTrap;
                h = clamp(w, 0.0018, 0.05);
                k = 0;
            } else {
                t += d;
            }
            continue;
        }
        if (k < 4) gNor += c * d;
        else gShut = clamp(d / 0.08, 0.0, 1.0);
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
vec3 wbCol(float t) {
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
vec3 wbFlow(vec3 d) {
    vec3 q = mix(d, sqrt(d * d + 0.01), gMirror) * 3.2;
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
    vec3 one = wbCol(0.04 + 0.11 * sin(0.7 * w) + turn);
    vec3 two = wbCol(0.27 + 0.10 * sin(0.6 * v + 1.0) - turn) * 0.50;
    vec3 hot = mix(wbCol(0.52 + 0.2 * sin(0.5 * w + 2.0)), vec3(1.0, 0.92, 0.82), 0.35);
    vec3 col = mix(two, one * 1.05, smoothstep(-0.22, 0.22, s));
    float fine = sin(v * 11.0 + 2.0 * w);
    col *= 0.86 + 0.22 * smoothstep(-0.4, 0.4, fine);
    return col + hot * (exp(-14.0 * abs(s)) * gLine + 0.16 * smoothstep(0.75, 1.0, fine));
}

/** The light outside the cave: pearl, in slow marbled veils. */
vec3 wbOut(vec3 rd) {
    vec3 pearl = mix(vec3(1.0, 0.94, 0.88), wbCol(0.08), 0.25);
    float f = nebFbm2(rd.xy * 2.5 + rd.z + 1.5 * nebFbm2(rd.yz * 2.0 + 0.05 * gT, 2.0), 3.0);
    vec3 far = mix(pearl, wbCol(0.45 + 0.6 * f) * 0.9, 0.25 + 0.5 * smoothstep(0.35, 0.7, f));
    return mix(far, wbFlow(rd) * 1.3, 0.6);
}

// The climb, x: 0 to 1 through a build, a step further with every bar of it and never at rest (the engine's own
// build-up is full within a second); let go over the drop's first moments. y: the bars counted, each eased in
// over its first half: what a new bar turns over is a wave of this, so it runs on through any section.
vec2 wbClimb(NebSong m) {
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
    vec2 climb = wbClimb(m);
    gT = nebTime();
    float e = nebEnergy();
    gMelt = nebChaos();
    float walk = floor(m.bars / 8.0) + smoothstep(0.80, 1.0, fract(m.bars / 8.0));
    gKey = nebKeyShift(0.1) + 0.35 * nebKnob(3) + 0.08 * sin(2.3 * walk) + (0.05 + 0.13 * climb.x) * sin(1.6 * climb.y);
    for (int i = min(int(uSpawn), 0); i < 14; i++) gInk[i] = nebRich(pal(gKey + float(i) / 12.0), 0.4);

    float drop = SND_IN_DROP;
    gMelt1 = clamp(0.30 + 0.24 * sin(1.45 * climb.y + 0.5) + 0.22 * climb.x + 0.12 * drop, 0.0, 0.75);
    gMirror = clamp(0.5 + 0.9 * sin(0.8 * climb.y + 0.4) + drop, 0.0, 1.0);
    float since = fract(m.beats);
    gRing = vec2(1.7 * since, 0.55 * smoothstep(0.0, 0.1, since) * (1.0 - since) * (0.35 + 0.65 * e + 0.5 * m.kick));
    gLine = 0.40 + 0.75 * m.hat;
    gRush = 0.55 * gT + 1.1 * clamp(sndShaped(SND_LOW), 0.0, 1.0) + 0.6 * m.kick;
    float build = climb.x * (1.0 - drop);
    float hold = 0.35 + 0.65 * build;

    float asp = uResolution.x / max(uResolution.y, 1.0);
    float wide = clamp((asp - 0.45) / 0.55, 0.0, 1.0);
    // Two knocks to a beat, a strong one and a weak.
    float bf = fract(m.beats);
    float knock = exp(-9.0 * bf) + 0.55 * exp(-9.0 * fract(bf + 0.72));
    float beat = (0.35 * knock + 0.65 * m.kick) * (0.4 + 0.6 * e) * (1.0 + 2.0 * nebKnob(0));
    gR = (0.92 + 0.05 * sin(gT * 0.3) + 0.10 * hold * sin(2.4 * climb.y) + 0.06 * build) * (1.0 + 0.7 * nebKnob(5)) * (1.0 + 0.15 * beat * (1.0 - drop));
    gR = mix(gR, 4.1, drop * drop);
    gFreq = (4.3 + 0.5 * sin(gT * 0.13) + 1.7 * build + 0.8 * hold * sin(1.7 * climb.y)) * (1.0 + 0.9 * nebKnob(4));
    gFreq = mix(gFreq, 1.7 * (1.0 + 0.5 * nebKnob(4)), smoothstep(0.0, 0.8, drop));
    float mids = clamp(sndShaped(SND_MIDDLE), 0.0, 1.0);
    gHole = clamp(0.42 + 0.25 * sin(gT * 0.21 + walk) - 0.30 * build + 0.32 * hold * sin(2.1 * climb.y + 1.0) - 0.45 * mids - 1.1 * nebKnob(1), -0.45, 1.4);
    gSheet = 0.26 + 0.08 * sin(gT * 0.17) + 0.10 * hold * sin(1.3 * climb.y) - 0.15 * nebKnob(1);
    gCure = smoothstep(0.35, 1.0, build);
    gSlide = 0.35 * gT + 2.5 * walk + 4.0 * k.detail;
    gSway = (0.3 + 1.5 * clamp(sndShaped(SND_LOW), 0.0, 1.0)) * exp(3.0 * nebKnob(2)) * (1.0 - build);
    for (int i = 0; i < 6; i++) {
        // No two alike: thick or thin, slack or taut.
        float fi = float(i);
        vec3 v = i == 0 ? vec3(0.03, 0.9995, 0.02) : normalize(vec3(sin(fi * 2.4), 0.75 * sin(fi * 1.7 + 0.6), cos(fi * 2.4)));
        vec3 off = vec3(0.10 * gSway * sin(gT * (2.0 + 0.7 * fi)), -0.16 * fi * (1.0 - gCure) - 0.06 * gSway * cos(gT * 3.1 + fi), 0.08 * gSway * cos(gT * (1.7 + 0.5 * fi)));
        gThread[i] = v;
        // Square to the thread, so that the nearest place on it is the one level with p.
        gHang[i] = off - v * dot(off, v);
    }
    gStep = NEB_PI * (floor(m.beats) + smoothstep(0.0, 0.35, bf)) + 0.6 * m.snare;
    gMixA = wbTurn(vec3(0.577), 0.9 + 0.05 * gT + 0.5 * sin(1.1 * climb.y));
    gMixB = wbTurn(vec3(0.267, 0.802, 0.535), 2.1 - 0.04 * gT);

    // The eye goes round the lace.
    float yaw = 0.20 * gT + 0.3 * sin(gT * 0.12);
    float tip = 0.12 + 0.30 * sin(gT * 0.41);
    vec3 rd = camRayDir(nebRot(0.24 * sin(gT * 0.26)) * uv);
    float away = mix(3.75, 3.1, wide) * (0.90 + 0.14 * sin(gT * 0.5));
    vec3 ro = vec3(0.0, 0.0, -away);
    mat2 rt = nebRot(tip);
    ro.yz = rt * ro.yz;
    rd.yz = rt * rd.yz;
    mat2 ry = nebRot(yaw);
    ro.xz = ry * ro.xz;
    rd.xz = ry * rd.xz;
    ro.y = max(ro.y, WB_POOL + 0.3);
    gEye = ro;
    gNear = 0.55;
    growSetup(ro, 3.0, false);
    // Life's births are the lace again, set round it on the screen's own axes.
    gGrowBasis = mat3(ry[0].x, 0.0, ry[0].y, 0.0, 1.0, 0.0, ry[1].x, 0.0, ry[1].y) * mat3(1.0, 0.0, 0.0, 0.0, rt[0].x, rt[0].y, 0.0, rt[1].x, rt[1].y) * uCamBasis;

    gAim = -normalize(ro);
    // The jewel goes slowly round the lace, on the side toward the eye, and stands off when the lace outgrows it.
    float wa = yaw - NEB_PI * 0.5 + 1.25 * sin(gT * 0.29 + 1.0);
    float wh = 0.45 + 0.5 * sin(gT * 0.21);
    gJewel = vec3(cos(wa) * cos(wh), sin(wh), sin(wa) * cos(wh)) * min(gR + 0.24, 1.55);
    gStand = wbTurn(vec3(0.267, 0.802, 0.535), 0.25 * gStep + 0.3 * gT);
    gTurnJ = wbTurn(vec3(0.577), 0.35 * gT + 0.25 * gStep);

    float px1 = 2.0 / (max(uCamFocal, 0.1) * max(uResolution.y, 1.0));
    vec3 col = vec3(0.0);
    vec3 thr = vec3(1.0);
    float gone = 0.0;
    float spread = 1.0;
    float n = min(uSteps * 0.44, float(WB_STEPS));
    vec3 lamp = vec3(1.6, 2.9, 0.8);
    vec3 warm = mix(vec3(1.0, 0.90, 0.76), wbCol(0.05), 0.25);
    vec3 gilt = mix(vec3(1.0, 0.76, 0.36), wbCol(0.05), 0.2);
    // The spun sheet stands behind the lace, wherever the eye goes.
    vec3 sn = normalize(vec3(-ro.x, 0.25, -ro.z));
    vec3 sc = normalize(vec3(-ro.x, 0.0, -ro.z)) * 1.7 + vec3(0.0, 0.45, 0.0);
    for (int leg = 0; leg < 2; leg++) {
        float t = leg == 0 ? 0.15 + 0.1 * nebDither() : 0.03;
        float pool = rd.y < -0.001 ? (WB_POOL - ro.y) / rd.y : 1.0e4;
        float far = min(pool, 11.0);
        wbWalk(ro, rd, t, far, n, px1 * vec2(gone, spread));
        bool hit = gHit;
        t = gFar;
        n *= 0.45;
        // The sheet: spokes, a sagging spiral, and in its gaps a finer web, and a finer.
        float ts = dot(sc - ro, sn) / dot(rd, sn);
        if (ts > 0.0 && ts < min(t, far) && drop < 0.9) {
            vec3 s = ro + rd * ts - sc;
            vec3 ex = normalize(cross(vec3(0.0, 1.0, 0.0), sn));
            vec2 c = vec2(dot(s, ex), dot(s, cross(sn, ex)));
            c += 0.03 * gSway * sin(c.yx * 3.0 + gT * vec2(2.1, 1.7));
            float r = length(c);
            float a = atan(c.y, c.x) + 0.12 * sin(3.0 * atan(c.y, c.x));
            float wpx = px1 * (gone + spread * ts);
            float silk = 0.0;
            float num = 17.0;
            float rings = 7.0;
            float level = 1.0;
            for (int i = 0; i < 3; i++) {
                float f = abs(fract(a * num / NEB_TAU + 0.5) - 0.5) * NEB_TAU / num * r;
                float g = abs(fract(a * num / NEB_TAU) - 0.5) * 2.0;
                float x = r * rings * (1.0 + 0.10 * (1.0 - g * g)) + (i == 0 ? a / NEB_TAU : 0.0);
                float ring = abs(fract(x) - 0.5) / rings;
                float loud = clamp(sndSpectrum(0.04 + 0.11 * floor(x) / level), 0.0, 1.0);
                float w = 0.007 / level + 0.5 * wpx;
                float dim = clamp(0.014 / level / w, 0.0, 1.0) / level;
                silk += dim * (exp(-f * f / (w * w)) + (0.6 + 1.5 * loud) * exp(-ring * ring / (w * w)));
                num *= 3.0;
                rings *= 3.0;
                level *= 1.9;
            }
            float worn = nebFbm2(c * 1.8 + 4.0, 2.0);
            silk *= smoothstep(1.75, 1.45, r + 0.9 * (worn - 0.5)) * (1.0 - drop);
            vec3 hue = mix(vec3(0.95, 0.95, 1.0), wbCol(0.35 + 0.5 * r - 0.05 * gT), 0.55);
            col += thr * hue * min(silk, 1.6) * 0.55;
        }
        if (!hit) {
            if (pool < 11.0) {
                // The pool, and back up out of it.
                vec3 p = ro + rd * pool;
                float rr = length(p.xz);
                vec2 chop = vec2(nebValue2(p.xz * 3.0 + 0.4 * gT), nebValue2(p.zx * 3.0 - 0.35 * gT)) - 0.5;
                float x = rr - 3.0 * bf;
                vec2 bend = 0.07 * chop + 0.06 * p.xz / max(rr, 0.1) * cos(10.0 * x) * exp(-2.0 * x * x) * (1.0 - bf);
                float fres = 0.50 + 0.50 * pow(1.0 - clamp(-rd.y, 0.0, 1.0), 3.0);
                col += thr * wbFlow(normalize(rd + vec3(bend.x, 0.0, bend.y))) * 0.45 * (1.0 - fres);
                thr *= fres * mix(vec3(0.95), wbCol(0.5), 0.25);
                gone += spread * pool;
                ro = p + vec3(0.0, 0.004, 0.0);
                rd = reflect(rd, normalize(vec3(bend.x, 1.0, bend.y)));
                rd.y = abs(rd.y);
                continue;
            }
            col += thr * wbOut(rd);
            thr = vec3(0.0);
            break;
        }
        gone += spread * t;
        vec3 p = ro + rd * t;
        float mat = gMat;
        vec4 trap = gTrap;
        float px = px1 * gone;
        vec3 nor = gNor;
        float ndv = clamp(dot(nor, -rd), 0.0, 1.0);
        vec3 toL = lamp - p;
        float l2 = dot(toL, toL);
        vec3 L = toL / sqrt(l2);
        float key = clamp(dot(nor, L), 0.0, 1.0);
        float core = clamp(-dot(nor, normalize(p)), 0.0, 1.0) / (0.4 + dot(p, p));
        vec3 heart = mix(wbCol(0.0), warm, 0.4);
        vec3 ref = reflect(rd, nor);
        if (mat < 0.5) {
            // Mirror, with a film on it whose hue walks with the angle; its cut edges are gilt.
            float edge = smoothstep(gHole - 0.35, gHole - 0.05, trap.y) + smoothstep(gHole - 0.15, gHole + 0.15, trap.z) * 0.6;
            edge = clamp(edge, 0.0, 1.0) * (1.0 - gCure);
            float oil = 0.35 + 0.65 * (nebKnob(3) + 0.5);
            vec3 film = wbCol(1.15 * ndv + 0.35 * trap.w + 0.18 * trap.x + 0.04 * gT);
            film = mix(film, wbFlow(rd + 0.9 * nor * ndv) * 1.2, gMelt1);
            float depth = clamp(trap.w, 0.0, 1.0);
            float note = wbNote(floor(mod(floor(depth * 9.0) * 5.0, 12.0)));
            col += thr * edge * gilt * (0.20 + 0.75 * key);
            col += thr * film * (0.16 * key + 0.10 + 0.8 * note * note);
            col += thr * heart * core * (0.45 + 0.9 * beat);
            col += thr * vec3(1.0, 0.96, 0.9) * pow(clamp(dot(ref, L), 0.0, 1.0), 40.0) * 0.8;
            float fres = pow(1.0 - ndv, 4.0);
            thr *= mix(mix(vec3(0.92), film * 1.1, 0.75 * oil), vec3(1.0), fres) * (1.0 - 0.75 * edge) * 0.86;
            // Too fine on the screen to hold a picture.
            float small = smoothstep(0.012, 0.05, px * gFreq * 0.25);
            if (leg == 1 || small > 0.95) {
                col += thr * mix(wbCol(0.3) * 0.35, wbOut(ref), clamp(0.5 + 0.6 * ref.y, 0.0, 1.0));
                thr = vec3(0.0);
                break;
            }
            ro = p + nor * clamp(2.0 * px, 0.006, 0.06);
            rd = ref;
            spread = 3.0;
            continue;
        }
        vec3 base;
        vec3 lit = vec3(0.0);
        float shine = 0.25;
        if (mat < 1.5) {
            // Rock, banded like agate by the field that ate it, crystal where the finer field crests.
            float band = 3.0 * trap.x + 0.8 * trap.y + 0.7 * nebFbm3(p * 1.6, 3.0);
            float fine = 1.0 - smoothstep(0.01, 0.06, px);
            base = mix(wbCol(0.12 + 0.16 * band), wbCol(0.55 + 0.10 * band) * 0.6, smoothstep(-0.3, 0.3, sin(band * 6.0)));
            base = mix(base, vec3(1.0, 0.92, 0.82), smoothstep(0.75, 0.95, sin(band * 19.0)) * 0.6 * fine);
            float druse = smoothstep(0.55, 1.0, trap.y);
            lit = wbCol(0.7 + 0.2 * trap.y) * druse * (0.12 + 0.7 * wbNote(floor(mod(floor(band * 2.0) + 24.0, 12.0))));
            base = mix(base * 0.75, wbFlow(rd + 0.8 * nor * ndv) * 1.2, 0.25 + gMelt1);
            lit += base * 0.22;
        } else if (mat < 2.5) {
            base = mix(vec3(0.95, 0.93, 0.90), wbCol(0.15 * trap.x), 0.45);
            lit = base * 0.35 + wbCol(0.2 * trap.x + 0.3) * trap.y * (0.1 + 1.5 * m.hat);
            shine = 0.9;
        } else {
            if (trap.w > 0.5) {
                base = mix(gilt, wbCol(0.10 + 0.22 * trap.y) * 1.1, 0.35 + 0.45 * smoothstep(-0.2, 0.2, sin(trap.x * 16.0)));
                lit = base * (0.22 + 0.5 * wbNote(floor(mod(trap.y * 4.0 + 1.0, 12.0))));
            } else {
                // The stone is painted, both sides alike.
                vec2 z = abs(trap.xy + vec2(0.0, 0.20)) * 9.0;
                float ln = 1.0e3;
                for (int i = 0; i < 4; i++) {
                    z = abs(z) / clamp(dot(z, z), 0.2, 1.0) - vec2(0.75, 0.55);
                    ln = min(ln, length(z));
                }
                base = mix(wbCol(0.02 + 0.5 * ln), gilt, smoothstep(0.25, 0.1, ln));
                lit = base * 0.25;
            }
            shine = 0.9;
        }
        float occ = 0.3 + 0.7 * gShut;
        vec3 c = base * (warm * key * 8.5 / (2.0 + l2) + mix(wbCol(0.42) * 0.20, wbCol(0.12) * 0.30, 0.5 + 0.5 * nor.y) + 0.10) * occ;
        c += base * heart * clamp(dot(nor, -normalize(p)), 0.0, 1.0) * (0.55 + 0.7 * beat) / (0.6 + 0.35 * dot(p, p));
        c += lit + vec3(1.0, 0.96, 0.9) * pow(clamp(dot(ref, L), 0.0, 1.0), 30.0) * shine;
        c += wbCol(0.5) * pow(1.0 - ndv, 3.0) * 0.25;
        c = mix(c, mix(warm, wbCol(0.20), 0.6) * 0.50, 1.0 - exp(-0.0075 * gone * gone / spread));
        col += thr * c;
        thr = vec3(0.0);
        break;
    }
    col += thr * wbOut(rd) * 0.5;
    col = col / (1.0 + 0.22 * col);
    fragColor = vec4(grade(col), 1.0);
}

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

// Nebula Pillars: the plaited towers.
//
// Fractal: a rope whose strands are ropes, four deep.
// Two colossal columns stand in a sea of cloud under a ringed world. Each is a rope, and each strand of the rope
// is a rope, and each strand of that: a fractal made of nothing but plaiting. Overhead the strands let go of one
// another, first the thickest, then the finer ones, so the rope opens into limbs, branches and twigs; underfoot
// they let go into roots. One is grown, its strands round and winding. The other is built, its strands square
// and turned in notches, so that it stacks up into towers of towers. A tide climbs both, and below it each takes
// the other's nature. A root has crossed between them, and from it hangs a lamp over a fall of light.
// One liquid pattern, warp fed by warp, lies over the whole frame, sky, cloud sea and bark: bands run from the sky across the
// outline of a form and bend over it. How far the forms sink into it, and how far it is mirrored, turns with the
// bars; a beat sends one ring out through all of it, bass drives the bands on, hats light the threads between.
// The eye travels all the while: round, in and out, up and down.
//
// Music: kick - a swelling climbs the plaits; snare - the built one turns a notch; bass - sap burns in the
// grooves; notes - the twigs' ends light, each strand its own note; hats - motes in the branches; mids - the
// plaits loosen; spectrum - the rings of the world behind; build - bar by bar the two lean in
// and wind round each other, opening and shutting, stone by turns and bark; drop - they spring apart and every strand opens at once; phrase - the tide turns.
// Knobs: 0 PULSE "Climbing swell", 1 TEXTURE "Strand gaps", 2 FLOW "Plait twist", 3 TONE "Bark to neon",
// 4 BUILD "Round to square", 5 SPACE "Branch spread".
// Complexity winds the pair, Chaos and Warp sway them, Energy the size of the swelling.
// Cost: at most 64 steps inside the pair's own cylinder; a strand's own circle ends the descent early.

#define PL_STEPS 64
#define PL_SEA (-2.25)

float gKey;
float gT;
float gSep;
float gTwine;
float gSway;
float gSwell;
float gClimb;
float gNotch;
float gOpen;
float gSlack;
float gTwist;
float gSquare;
float gTide;
float gNeon;
/** How loud note i of the octave sounds, 0..1. */
float plNote(float i) {
    return clamp(sndChroma(i) * uSoundDrive, 0.0, 1.0);
}

/** From the last read. x: groove of the thick strands 0..1, y: of the finer, z: the strand's number, w: other nature. */
vec4 gTrap;
/** 0 the grown one, 1 the built one, 2 the root that crossed, 3 the lamp. */
float gMat;
vec2 gLocal;

float plMin(float a, float b, float k) {
    float h = max(k - abs(a - b), 0.0) / k;
    return min(a, b) - h * h * k * 0.25;
}

/** Where a rope's middle stands at height y; way is -1 for the grown, 1 for the built. */
vec2 plAxis(float y, float way) {
    float a = gTwine * (y + 0.6) + 0.12 * gSway * sin(0.8 * y + gT * 0.2);
    float s = gSep * (1.0 + 0.10 * sin(1.1 * y + way + gT * 0.15) * gSway);
    return way * s * vec2(cos(a), sin(a));
}

/** Which nature rules at height y: 0 its own, 1 the other's. */
float plTide(float y, float turn) {
    return smoothstep(0.45, -0.45, y - gTide - 0.22 * sin(2.0 * turn + 3.0 * y));
}

/** One rope. Every pass turns into the nearest strand of the rope and goes on inside it. */
float plRope(vec3 p, float way) {
    vec2 c = p.xz - plAxis(p.y, way);
    float y = p.y;
    float built = way * 0.5 + 0.5;
    float r = length(c);
    float up = max(y - 0.35, 0.0);
    float down = max(-0.95 - y, 0.0);
    float R = mix(0.52, 0.48, built) - 0.05 * up + 0.10 * down;
    float reach = R + 1.1 * gOpen * (0.75 * up + 0.10 * up * up) + 0.9 * down;
    if (r > reach + 1.3) return (r - reach) * 0.6;
    float th = atan(c.y, c.x);
    float other = plTide(y, th);
    float sq = clamp(mix(other, 1.0 - other, built) + 2.0 * gSquare, 0.0, 1.0);
    R *= 1.0 + 0.36 * gSwell * exp(-7.0 * (y - gClimb) * (y - gClimb));
    // The notches: a turn that comes in steps, for the square strands.
    float st = y * 1.7;
    float stepped = (floor(st) + smoothstep(0.80, 1.0, fract(st))) / 1.7;
    float id = built * 3.0;
    float hide = 0.0;
    vec2 groove = vec2(1.0);
    float d = 0.0;
    float slope = 1.0;
    for (int i = 0; i < 4; i++) {
        float fi = float(i);
        float n = i == 0 ? mix(3.0, 4.0, built) : (i == 1 ? 3.0 - built : (i == 2 ? 2.0 + 2.0 * built : 3.0));
        // The winding dies out where the strands have let go, or far branches would whirl.
        float at = 0.45 + 0.42 * fi;
        float yy = y > at ? at + 0.5 * (1.0 - exp(-2.0 * (y - at))) : y;
        float wind = (i == 1 ? -1.0 : 1.0) * (1.1 + 0.9 * fi) * gTwist;
        float seg = NEB_TAU / n;
        float a = (i == 0 ? th : atan(c.y, c.x)) + wind * mix(yy, stepped, sq * 0.8 * step(y, at)) + 2.4 * fi + (fi < 1.5 ? gNotch * built * (1.0 - 2.0 * mod(fi, 2.0)) : 0.0);
        float s = floor(a / seg + 0.5);
        a -= s * seg;
        id = id * n + mod(s, n) + 1.0;
        float sn = sin(0.5 * seg);
        // How far the strand stands off: touching its neighbours, then letting go.
        float off = R / (1.0 + sn);
        float let = max(y - at, 0.0) * gOpen * (0.62 - 0.08 * fi) * exp2(-0.35 * fi) + down * 0.42 * exp2(-0.6 * fi);
        c = length(c) * vec2(cos(a), sin(a));
        c.x -= off + let;
        if (i < 2) groove[i] = 1.0 - smoothstep(0.55, 1.0, abs(a) * 2.0 / seg);
        R *= sn / (1.0 + sn) * (1.0 - 0.10 * gSlack);
        slope += off * abs(wind) * 0.55;
        d = length(c) - R;
        if (d > 1.6 * R + 0.03 && i < 3) return max(d, 0.0) * 0.62;
    }
    vec2 b = abs(c);
    float box = max(b.x, b.y) - 0.86 * R;
    d = mix(d, box, sq);
    // Every twig stops at its own height, in a bud.
    float h = nebHash1(mod(id, 811.0));
    float top = 1.75 + 0.75 * gOpen + 0.7 * h;
    float bud = length(vec3(c, y - top)) - 0.035 - 0.05 * clamp(gOpen, 0.0, 1.0);
    d = min(max(d, y - top), bud);
    gTrap = vec4(groove, h, other);
    gLocal = c / max(R, 1.0e-3);
    return d * 0.92 / slope;
}

float plMap(vec3 p) {
    p.xz += gSway * 0.05 * sin(p.y * vec2(1.3, 1.7) + gT * vec2(0.6, 0.5));
    float d = plRope(p, -1.0);
    vec4 trap = gTrap;
    vec2 loc = gLocal;
    gMat = 0.0;
    float e = plRope(p, 1.0);
    if (e < d) {
        trap = gTrap;
        loc = gLocal;
        gMat = 1.0;
    }
    d = plMin(d, e, 0.10);
    // Neither the crossing root nor the lamp reaches this high or this low.
    float level = max(p.y - 0.40, -1.05 - p.y);
    if (level > 0.30) {
        gTrap = trap;
        gLocal = loc;
        return min(d, level);
    }
    // The root that crossed.
    vec2 along = normalize(-plAxis(-0.1, -1.0));
    float x = dot(p.xz, along);
    float z = dot(p.xz, vec2(-along.y, along.x));
    float u = clamp(x / gSep, -1.0, 1.0);
    vec2 o = vec2(p.y + 0.02 - 0.22 * u + 0.30 * (1.0 - u * u) - 0.05 * sin(9.0 * u), z - 0.12 * sin(5.0 * u));
    float turn = atan(o.y, o.x);
    e = max(length(o) - 0.05 - 0.06 * u * u - 0.018 * abs(cos(1.5 * turn + 9.0 * x)), abs(x) - gSep) * 0.6;
    if (e < d) {
        gMat = 2.0;
        trap = vec4(abs(cos(1.5 * turn + 9.0 * x)), 1.0, 0.5, 0.0);
    }
    d = plMin(d, e, 0.16);
    // The lamp: a gourd of glass on a chain.
    vec3 l = vec3(x + 0.05 * sin(gT * 0.9), p.y + 0.80, z);
    float a = atan(l.z, l.x);
    float bulb = length(l * vec3(1.0, 0.80 + 0.6 * max(l.y, 0.0), 1.0)) - 0.15 - 0.015 * abs(cos(4.0 * a + 6.0 * l.y));
    float chain = max(length(l.xz) - 0.012, abs(l.y - 0.28) - 0.28);
    e = min(bulb, chain) * 0.8;
    if (e < d) {
        d = e;
        gMat = 3.0;
        trap = vec4(a, l.y, 0.0, 0.0);
    }
    gTrap = trap;
    gLocal = loc;
    return d;
}

float plField(vec3 p) {
    bool idle = growIdle() && !(uLife > 0.0);
    float k = idle ? 1.0 : growOpen(p, 0.18);
    vec3 q = idle ? p : growOpened(p, k);
    float d = 1.0e3;
    float first = 1.0e3;
    vec4 trap = vec4(0.0);
    vec3 keep = vec3(0.0);
    for (int i = min(int(uSpawn), 0), n = growPasses(); i < n; i++) {
        if (i == 1 && !(uSpawn > 0.0)) continue;
        if (i == 2 && !(uFractal > 0.0)) continue;
        if (i > 2 && !growBorn(i - 3)) continue;
        vec3 at = i == 0 ? q : (i == 1 ? q - vec3(1.4, 0.0, 2.6) * uSpawn : (i == 2 ? growChildSpace(q, 3.0, 2.0) : growBirthIn(i - 3, p, vec3(0.0), 5.0, true)));
        float e = plMap(at);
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
            keep = vec3(gLocal, gMat);
        }
    }
    if (!idle) {
        gTrap = trap;
        gLocal = keep.xy;
        gMat = keep.z;
    }
    return d;
}

/** What the last walk met. */
bool gHit;
float gFar;
vec3 gNor;
float gShut;
float gSun;

/**
 * Along the ray to the first thing, and then, in the same loop, the reads about the hit: four for its slope,
 * one along that for how shut in the place is, one toward the light. One loop, so the field stands once in the
 * program and compiles fast. A pixel is px.x + px.y t wide.
 */
void plWalk(vec3 ro, vec3 rd, float t, float far, float n, vec2 px, vec3 L) {
    gHit = false;
    gNor = vec3(1.0e-7);
    gShut = 1.0;
    gSun = 1.0;
    float mat = 0.0;
    vec4 trap = vec4(0.0);
    vec2 loc = vec2(0.0);
    vec3 p = ro;
    float h = 0.0;
    int k = -1;
    for (int i = 0; i < PL_STEPS + 6; i++) {
        vec3 c = vec3(k < 2 ? 1.0 : -1.0, k == 0 || k == 2 ? 1.0 : -1.0, k == 0 || k == 3 ? 1.0 : -1.0);
        if (k < 0) {
            if (float(i) >= n || t > far) break;
            p = ro + rd * t;
        }
        if (k == 4) gNor = normalize(gNor);
        float d = plField(k < 0 ? p : p + (k < 4 ? h * c : (k == 4 ? gNor * 0.16 : L * 0.35)));
        if (k < 0) {
            float w = px.x + px.y * t;
            if (d < 0.9 * w + 0.0006) {
                gHit = true;
                mat = gMat;
                trap = gTrap;
                loc = gLocal;
                h = clamp(w, 0.002, 0.05);
                k = 0;
            } else {
                t += d;
            }
            continue;
        }
        if (k < 4) gNor += c * d;
        else if (k == 4) gShut = clamp(d / 0.07, 0.0, 1.0);
        else gSun = clamp(d / 0.08, 0.0, 1.0);
        k++;
        if (k == 6) break;
    }
    gFar = t;
    gMat = mat;
    gTrap = trap;
    gLocal = loc;
}

/** The palette from gKey on, mixed once a pixel; read back and forth, so it never jumps at the end of its span. */
vec3 gInk[14];

// Fixed reads and weights, no computed index: this is copied in at every call, and an index makes the first draw slow.
vec3 plCol(float t) {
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
vec3 plFlow(vec3 d) {
    // Drawn out upward, like grain in wood.
    d.x = mix(d.x, sqrt(d.x * d.x + 0.004), gMirror);
    vec3 q = vec3(d.x * 5.2, d.y * 1.5 - 0.10 * gT, d.z * 5.2);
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
    float s = sin(v * 2.4 + gRush);
    float turn = 0.10 * sin(0.11 * gT);
    vec3 one = plCol(0.04 + 0.11 * sin(0.7 * w) + turn);
    vec3 two = plCol(0.27 + 0.10 * sin(0.6 * v + 1.0) - turn) * 0.50;
    vec3 hot = mix(plCol(0.52 + 0.2 * sin(0.5 * w + 2.0)), vec3(1.0, 0.92, 0.82), 0.35);
    vec3 col = mix(two, one * 1.05, smoothstep(-0.22, 0.22, s));
    float fine = sin(v * 12.0 + 2.0 * w);
    col *= 0.86 + 0.22 * smoothstep(-0.4, 0.4, fine);
    return col + hot * (exp(-14.0 * abs(s)) * gLine + 0.16 * smoothstep(0.75, 1.0, fine));
}

/**
 * Behind them: a rosette folded out of itself, warped cloud, far peaks, and a banded world in its rings.
 * rd is in the eye's frame, rw in the world's.
 */
vec3 plSky(vec3 rd, vec3 rw, float hats) {
    float el = rw.y;
    vec3 dawn = mix(plCol(0.03), vec3(1.0, 0.84, 0.62), 0.5);
    vec3 night = plCol(0.30) * 0.22 + vec3(0.0, 0.0, 0.05);
    vec2 c = vec2(rd.x + 0.05, rd.y - 0.17);
    float r = length(c);
    vec2 round1 = normalize(rw.xz + 1.0e-4);
    vec2 s = rw.xz * 1.4 + vec2(0.0, el * 2.2);
    // Cloud bent by cloud; what bends it tints it.
    vec2 q = vec2(nebFbm2(s + vec2(0.02 * gT, 0.0), 2.0), nebFbm2(s * 1.1 + vec2(5.2, 1.3), 2.0));
    float f = nebFbm2(s + 2.6 * q + vec2(0.0, 0.03 * gT), 2.0);
    vec3 col = mix(dawn, night, smoothstep(-0.10, 0.50, el + 0.35 * (q.x - 0.5)));
    col = mix(col, plCol(0.16) * 0.8, smoothstep(0.35, 0.75, f) * 0.7);
    col = mix(col, plFlow(rw), 0.72);
    // The rosette: seven mirrors, then fold and turn inside out, six times. Its traps are its lines.
    float seg = NEB_TAU / 7.0;
    float a = atan(c.y, c.x) + 0.05 * gT + 0.4 * r;
    a = abs(mod(a, seg) - 0.5 * seg);
    vec2 z = r * vec2(cos(a), sin(a)) * 2.6 + 0.25 * (q - 0.5);
    float line = 1.0e3;
    float ball = 1.0e3;
    vec2 off = vec2(0.72 + 0.10 * sin(gT * 0.13), 0.38 + 0.10 * cos(gT * 0.11));
    float mag = 2.6;
    for (int i = 0; i < 6; i++) {
        z = abs(z);
        float k = 1.0 / clamp(dot(z, z), 0.12, 1.0);
        z = z * k * 1.12 - off;
        mag *= k * 1.12;
        line = min(line, abs(z.x) / mag);
        ball = min(ball, dot(z, z));
    }
    float wire = exp(-line * 260.0);
    vec3 hue = plCol(0.25 + 0.5 * sqrt(ball) + 0.03 * gT);
    float show = smoothstep(-0.05, 0.25, el) * smoothstep(1.1, 0.25, r);
    col = mix(col, hue * 0.75, smoothstep(0.5, 0.0, ball) * 0.55 * show);
    col += mix(hue, vec3(1.0, 0.92, 0.8), 0.4) * wire * 0.65 * show;
    col += nebStars(nebSky(rw), 7.0, 2, vec2(0.0), 1.0, 0.35, hats, gT) * smoothstep(0.0, 0.4, el) * (1.0 - smoothstep(0.4, 0.7, f));
    // The world.
    float R = 0.21;
    vec2 tilt = nebRot(0.42) * c;
    float rr = length(tilt * vec2(1.0, 4.2)) / R;
    float band = (rr - 1.25) / 1.15;
    float ring = 0.0;
    if (band > 0.0 && band < 1.0) {
        float k = band * 16.0;
        float loud = clamp(sndSpectrum(0.03 + 0.8 * floor(k) / 16.0), 0.0, 1.0);
        ring = smoothstep(0.5, 0.36, abs(fract(k) - 0.5)) * (0.25 + 0.75 * loud) * (tilt.y < 0.0 || r > R ? 1.0 : 0.0);
    }
    if (r < R) {
        vec3 n = vec3(c / R, sqrt(max(1.0 - r * r / (R * R), 0.0)));
        vec2 m = nebRot(0.42) * n.xy;
        float lon = atan(m.x, n.z) + gT * 0.05;
        float wob = nebFbm2(vec2(lon * 2.0, m.y * 7.0), 3.0);
        float belts = sin(m.y * 17.0 + 5.0 * wob);
        vec3 w = mix(plCol(0.08), plCol(0.62), 0.5 + 0.5 * belts);
        w = mix(w, vec3(1.0, 0.93, 0.85), smoothstep(0.55, 0.8, wob) * 0.6);
        w *= 0.10 + clamp(dot(n, normalize(vec3(-0.7, 0.35, 0.45))), 0.0, 1.0);
        col = mix(col, w, smoothstep(R, R - 0.004, r));
    }
    col = mix(col, mix(plCol(0.55 + 0.4 * band), vec3(1.0, 0.95, 0.9), 0.35), ring * 0.85);
    // Far peaks, two ranges.
    for (int i = 0; i < 2; i++) {
        float fi = float(i);

        float h = 0.17 * nebRidged2(round1 * (2.0 + 1.6 * fi) + 7.0 * fi, 3.0) - 0.10 - 0.07 * fi;
        vec3 rock = mix(dawn * 0.75, plCol(0.34) * 0.35, 0.35 + 0.4 * fi);
        col = mix(col, mix(rock, dawn, clamp((h - el) * 5.0, 0.0, 0.75)), smoothstep(0.0, 0.004, h - el));
    }
    return col;
}

// The climb, x: 0 to 1 through a build, a step further with every bar of it and never at rest (the engine's own
// build-up is full within a second); let go over the drop's first moments. y: the bars counted, each eased in
// over its first half: what a new bar turns over is a wave of this, so it runs on through any section.
vec2 plClimb(NebSong m) {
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
    vec2 climb = plClimb(m);
    gT = nebTime();
    float chaos = nebChaos();
    float e = nebEnergy();
    float walk = floor(m.bars / 8.0) + smoothstep(0.80, 1.0, fract(m.bars / 8.0));
    gKey = nebKeyShift(0.1) + 0.35 * nebKnob(3) + 0.06 * sin(2.1 * walk) + (0.05 + 0.13 * climb.x) * sin(1.6 * climb.y);
    for (int i = min(int(uSpawn), 0); i < 14; i++) gInk[i] = nebRich(pal(gKey + float(i) / 12.0), 0.4);
    gNeon = nebKnob(3) + 0.5;

    float drop = SND_IN_DROP;
    // It is thrown a little past where it settles.
    if (abs(SND_SECTION_STATE - 3.0) < 0.5) {
        float bars = SND_SECTION_BARS + clamp(SND_BAR_PHASE, 0.0, 1.0);
        drop += 0.3 * exp(-4.0 * 0.7 * bars) * sin(6.0 * bars);
    }
    gMelt1 = clamp(0.30 + 0.24 * sin(1.45 * climb.y + 0.5) + 0.22 * climb.x + 0.12 * drop, 0.0, 0.75);
    gMirror = clamp(0.5 + 0.9 * sin(0.8 * climb.y + 0.4) + drop, 0.0, 1.0);
    float since = fract(m.beats);
    gRing = vec2(1.7 * since, 0.55 * smoothstep(0.0, 0.1, since) * (1.0 - since) * (0.35 + 0.65 * e + 0.5 * m.kick));
    gLine = 0.40 + 0.75 * m.hat;
    gRush = 0.55 * gT + 1.1 * clamp(sndShaped(SND_LOW), 0.0, 1.0) + 0.6 * m.kick;
    float build = climb.x;
    float hold = 0.35 + 0.65 * build;

    float asp = uResolution.x / max(uResolution.y, 1.0);
    float wide = clamp((asp - 0.45) / 0.55, 0.0, 1.0);
    gSep = mix(0.92, 1.30, wide) * (1.0 - 0.30 * build + 0.16 * hold * sin(2.4 * climb.y)) * (1.0 + 0.12 * drop);
    gTwine = 0.30 * sin(gT * 0.11) + 1.3 * build + 0.55 * hold * sin(1.5 * climb.y) - 0.45 * drop + 0.9 * k.detail;
    gSway = 1.0 + 2.5 * chaos;
    gSwell = (0.35 + 0.65 * m.kick) * (0.5 + 0.5 * e) * (1.0 + 1.99 * nebKnob(0)) * (1.0 + max(nebKnob(0), 0.0));
    gClimb = -2.4 + 5.2 * fract(m.beats * 0.5);
    gNotch = mod(0.7854 * (floor(m.beats * 0.5 + 0.5) + smoothstep(0.0, 0.35, fract(m.beats * 0.5 + 0.5))), NEB_TAU) + 0.08 * m.snare;
    gOpen = clamp(0.62 + 0.18 * sin(gT * 0.21) - 0.18 * build + 0.36 * hold * sin(2.1 * climb.y + 0.8) + 0.55 * drop + 0.05 * m.kick, 0.04, 1.6) * (1.0 + 1.5 * nebKnob(5));
    gSlack = clamp(0.4 + 0.8 * clamp(sndShaped(SND_MIDDLE), 0.0, 1.0) + 0.7 * build * sin(2.7 * climb.y) + 5.0 * nebKnob(1), -0.8, 3.6);
    gTwist = (1.0 + 0.35 * sin(gT * 0.13 + walk)) * (1.0 + 1.7 * nebKnob(2)) * (1.0 + 0.5 * build + 0.35 * hold * sin(1.8 * climb.y));
    gSquare = 1.3 * nebKnob(4) + 0.45 * hold * sin(1.35 * climb.y + 0.4);
    gTide = -2.9 + 5.6 * (0.5 - 0.5 * cos(0.85 * climb.y + gT * 0.09)) + 0.3 * sin(gT * 0.4);

    // The eye circles them slowly, rises and sinks.
    vec3 rd0 = camRayDir(nebRot(0.22 * sin(gT * 0.44 + 0.4)) * uv);
    float away = mix(6.2, 4.7, wide) * (1.0 - 0.10 * build + 0.05 * drop) * (1.0 + 0.20 * sin(gT * 0.61 + 1.0));
    mat2 ry = nebRot(0.35 + gT * 0.16);
    mat2 rp = nebRot(0.21 * sin(gT * 0.55) - 0.02 - 0.10 * drop);
    vec3 ro = vec3(0.0, 0.15 + 0.7 * sin(gT * 0.29), -away);
    vec3 rd = rd0;
    ro.yz = rp * ro.yz;
    rd.yz = rp * rd.yz;
    ro.xz = ry * ro.xz;
    rd.xz = ry * rd.xz;
    growSetup(ro, 3.0, false);
    // Life's births are the pair again, set round it on the screen's own axes.
    gGrowBasis = mat3(ry[0].x, 0.0, ry[0].y, 0.0, 1.0, 0.0, ry[1].x, 0.0, ry[1].y) * mat3(1.0, 0.0, 0.0, 0.0, rp[0].x, rp[0].y, 0.0, rp[1].x, rp[1].y) * uCamBasis;
    gAim = -normalize(ro);
    vec3 L = normalize(vec3(-0.75, 0.42, -0.30));
    L.xz = ry * L.xz;

    vec3 dawn = mix(plCol(0.03), vec3(1.0, 0.84, 0.62), 0.5);
    float px1 = 2.0 / (max(uCamFocal, 0.1) * max(uResolution.y, 1.0));
    // Only the pair's own cylinder is marched.
    float wideR = 2.3 + 0.9 * gOpen + growSlack(1.7, 1.0, 0.25);
    float qa = dot(rd.xz, rd.xz);
    float qb = dot(ro.xz, rd.xz);
    float qc = dot(ro.xz, ro.xz) - wideR * wideR;
    float dd = qb * qb - qa * qc;
    float sea = rd.y < -0.001 ? (PL_SEA - ro.y) / rd.y : 1.0e3;
    float t = 1.0;
    float far = 0.0;
    if (dd > 0.0) {
        t = max((-qb - sqrt(dd)) / qa, 0.2);
        far = min((-qb + sqrt(dd)) / qa, sea + 0.05);
    }
    float n = min(uSteps * 0.52, float(PL_STEPS));
    plWalk(ro, rd, t, far, n, vec2(0.0, px1), L);
    bool hit = gHit;
    t = gFar;
    vec3 col;
    if (hit) {
        vec3 p = ro + rd * t;
        float mat = gMat;
        vec4 trap = gTrap;
        vec2 loc = gLocal;
        float px = px1 * t;
        vec3 nor = gNor;
        float occ = gShut;
        float shade = gSun;
        vec3 gilt = mix(vec3(1.0, 0.74, 0.36), plCol(0.04), 0.2);
        float fine = 1.0 - smoothstep(0.006, 0.03, px);
        vec3 base;
        vec3 lit = vec3(0.0);
        float shine = 0.5;
        if (mat < 2.5) {
            float other = mat > 1.5 ? 0.0 : mix(trap.w, 1.0 - trap.w, step(0.5, mat));
            // Bark: colour runs with the strand's number and slides up it; lines wind along each strand.
            float lane = atan(loc.y, loc.x);
            float wind = sin(3.0 * lane + 24.0 * p.y);
            float scale1 = sin(46.0 * p.y + 9.0 * trap.z);
            vec3 bark = mix(plCol(0.40 + 0.22 * trap.z) * 0.55, plCol(0.10 + 0.25 * trap.z), 0.5 + 0.5 * sin(1.7 * p.y + 5.0 * trap.z - 0.3 * gT));
            bark = mix(bark, bark.gbr * 0.8, smoothstep(0.3, 0.9, wind) * 0.6 * fine);
            // Cut stone: pale, banded, inlaid.
            vec3 stone = mix(vec3(0.95, 0.80, 0.62), plCol(0.62 + 0.5 * trap.z + 0.1 * p.y), 0.55 + 0.25 * sin(7.0 * p.y + 6.0 * trap.z));
            stone = mix(stone, plCol(0.48) * 0.55, smoothstep(0.55, 0.85, scale1) * 0.8 * fine);
            stone = mix(stone, gilt, smoothstep(0.82, 0.95, max(abs(loc.x), abs(loc.y))) * 0.7 * fine);
            base = mix(bark, stone, other);
            // Film colours that turn with the look, stronger toward neon.
            float ndv0 = clamp(dot(nor, -rd), 0.0, 1.0);
            base = mix(base, plCol(1.1 * ndv0 + 0.4 * trap.z + 0.15 * p.y), 0.32 + 0.6 * nebKnob(3));
            base = mix(base, plFlow(rd + 0.8 * nor * ndv0) * 1.25, gMelt1);
            float sap = 0.5 + 0.5 * sin(5.0 * p.y - gT * 3.0 + 4.0 * trap.z);
            float low = clamp(sndShaped(SND_LOW), 0.0, 1.0);
            lit = plCol(0.02) * trap.x * (0.10 + 1.1 * sap * low) + plCol(0.52) * trap.y * (0.05 + 0.5 * (1.0 - sap) * low);
            lit *= 0.3 + 1.4 * gNeon;
            // Twigs light toward their ends.
            float note = plNote(floor(mod(floor(trap.z * 97.0), 12.0)));
            float tip = smoothstep(0.9, 2.4, p.y);
            lit += plCol(0.9 * trap.z) * tip * (0.06 + 0.9 * note);
            // A gilt seam where one nature meets the other.
            lit += gilt * (1.0 - smoothstep(0.05, 0.25, abs(trap.w - 0.5))) * 0.55 * step(mat, 1.5);
            shine = mix(0.45, 0.8, other);
        } else {
            float rib = smoothstep(0.55, 0.95, abs(cos(4.0 * trap.x + 6.0 * trap.y)));
            base = gilt * 0.7;
            if (trap.y < 0.13) lit = mix(vec3(1.0, 0.85, 0.55), plCol(0.02), 0.35) * (0.35 + 0.9 * rib);
        }
        float key = clamp(dot(nor, L), 0.0, 1.0) * shade;
        float ndv = clamp(dot(nor, -rd), 0.0, 1.0);
        vec3 up = mix(plCol(0.16) * 0.35 + dawn * 0.25, plCol(0.42) * 0.55, 0.5 + 0.5 * nor.y);
        col = base * (dawn * key * 1.15 + up * (0.25 + 0.75 * occ) + 0.05) * (0.35 + 0.65 * occ);
        // The lamp's light on what stands about it.
        vec3 toL = vec3(0.0, -0.80, 0.0) - p;
        float l2 = dot(toL, toL);
        col += base * vec3(1.0, 0.72, 0.38) * clamp(dot(nor, toL) / sqrt(l2), 0.0, 1.0) * 0.55 / (0.25 + l2);
        col += lit;
        col += mix(dawn, vec3(1.0), 0.3) * pow(clamp(dot(reflect(rd, nor), L), 0.0, 1.0), mix(12.0, 50.0, shine)) * shine * shade;
        col += mix(dawn, plCol(0.5), 0.4) * pow(1.0 - ndv, 3.0) * (0.25 + 0.6 * shine) * (0.3 + 0.7 * occ);
        // They go down into the cloud.
        float mist = smoothstep(PL_SEA + 1.35, PL_SEA + 0.1, p.y + 0.35 * nebFbm2(p.xz * 1.5 + p.y + gT * 0.1, 3.0) - 0.18);
        col = mix(col, mix(dawn, plCol(0.16), 0.25) * 0.95, mist * 0.92);
        col = mix(col, dawn * 0.8, clamp(0.02 * (t - 3.0), 0.0, 0.3));
    } else {
        col = plSky(rd0, rd, m.hat);
        if (sea < 60.0) {
            // The sea of cloud, heaped and lit from the side.
            vec2 w = (ro + rd * sea).xz * 0.8 + 0.05 * gT;
            vec2 b = w + 1.2 * nebFbm2(w * 0.7 + 3.0, 2.0);
            float a = nebFbm2(b, 3.0);
            float side = clamp(0.45 + 6.0 * (a - nebFbm2(b + 0.16 * L.xz, 2.0)), 0.0, 1.0);
            vec3 cl = mix(plCol(0.30) * 0.4, mix(dawn, vec3(1.0), 0.15), 0.25 + 0.75 * side);
            cl = mix(cl, plCol(0.14) * 0.7, smoothstep(0.5, 0.25, a) * 0.6);
            // The grain of the sky runs down over the heaps.
            cl = mix(cl, plFlow(rd + vec3(0.0, 0.25 * (a - 0.5), 0.0)) * (0.55 + 0.75 * side), 0.62);
            col = mix(cl, mix(dawn * 0.9, col, 0.6), 1.0 - exp(-0.0022 * sea * sea));
        }
    }
    // The fall of light under the lamp: a thin sheet that frays, its face to the eye.
    float tf = -qb / max(qa, 1.0e-4);
    float yf = ro.y + rd.y * tf;
    if (tf > 0.0 && (!hit || tf < t) && yf < -0.92 && yf > PL_SEA - 0.3) {
        float x = dot((ro + rd * tf).xz, normalize(vec2(rd.z, -rd.x)));
        float run = -0.92 - yf;
        float wd = 0.05 + 0.13 * run;
        float str = nebFbm2(vec2(x / wd * 2.5, yf * 1.3 + gT * 1.6), 3.0);
        col += mix(vec3(1.0, 0.85, 0.6), plCol(0.5), smoothstep(0.0, 1.4, run)) * exp(-x * x / (wd * wd)) * smoothstep(0.0, 0.1, run) * smoothstep(PL_SEA - 0.3, PL_SEA + 0.3, yf) * smoothstep(0.35, 0.75, str) * 0.9;
    }
    // Motes in the branches.
    for (int i = 0; i < 7; i++) {
        float fi = float(i);
        float a = gT * (0.25 + 0.05 * fi) + fi * 2.4;
        vec3 c = vec3(cos(a) * (0.9 + 0.2 * fi), 1.2 + 0.4 * sin(gT * 0.6 + fi * 1.7) + 0.14 * fi, sin(a) * (0.9 + 0.2 * fi));
        float tt;
        float dist = nebRayPoint(ro, rd, c, tt);
        if (tt > 0.0 && (!hit || tt < t)) col += mix(plCol(0.12 * fi), vec3(1.0, 0.9, 0.7), 0.4) * (0.25 + 1.6 * m.hat) * 0.00035 / (0.0004 + dist * dist);
    }
    col = col / (1.0 + 0.2 * col);
    fragColor = vec4(grade(col), 1.0);
}

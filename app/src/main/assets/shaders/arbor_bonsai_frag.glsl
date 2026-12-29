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
//#include lib_sdf3
//#include lib_arbor

// Arbor Bonsai: a hanging tree, balanced branch from branch, in a room whose walls are never still.
//
// FRACTAL: two, one hung in the other. The tree is a mobile: an arm on a thread, and from each end another arm on a
// thread, smaller by a fixed ratio, down to the last. Its pads are filled Julia sets cut out of enamelled sheet, each
// with a constant of its own that walks round the rim of the Mandelbrot set's heart, so that every pad is always in one
// piece and never the same piece: clover, rabbit, dragon, lace. The room is one more Julia set, drawn over walls, floor
// and ceiling, its orbits inlaid in light and its level lines flowing.
//
// ---- audio ------------------------------------------------------------------
//
//   bass      the pads grow and the whole tree sinks a little on its thread
//   kick      a knock on the top arm: it dips, then the next below it, later and less; a glint runs out along the arms
//             and a ring over the walls
//   snare     the last arms kick up the other way
//   hats      the beads and threads glint
//   notes     every pad has a pitch class; its inlay lights when that note sounds
//   verse     the eye drifts round the tree at its own height, and its shadow crosses the room
//   build     a stage to a bar: the eye sinks to look up through the tree, the threads begin to fly out, the pads change
//   drop      the tree shuts to a point and bursts open as a wheel of eight, lying flat overhead, whose arms open and
//             close like a fan; ceiling and floor fold into the same eight mirrors
//   section   another side, another set of pads, another key of colour
//
// ---- the six knobs ----------------------------------------------------------
//
//   PULSE    Knock        how hard the music pushes the tree
//   TEXTURE  Branches     few arms with smooth pads .. many arms with torn, lacy pads
//   FLOW     Sway         hanging still .. arms swinging far round
//   TONE     Enamel       round the colours
//   BUILD    Pad size     bare wires and coins .. great overlapping plates
//   SPACE    Room         a close room and short threads .. a hall and long ones
//
// Complexity (Morph) and Fractal hang another round of arms, Warp and Turbulence bend the walls, Spawn draws a second
// inlay on the pads, Front layer swells the pads, Back layer brightens the room, Detail the steps.
//
// Written from the geometry; no code was taken from any published shader.

#define BO_TAU 6.2831853
#define BO_ARMS 6
#define BO_STEPS 118
#define BO_SAG 0.20

vec3 gInk[12];
float gMt;
float gTurn[BO_ARMS];    // how far each round of arms has turned on its thread
float gRock[BO_ARMS];    // and how far it dips to one side
float gArms;
float gFling;            // threads hang .. threads fly out
float gPad;              // size of the plates
float gRho;              // how torn their edges are
float gRatio;
float gLines;            // how close the enamel's bands run
float gThread;
float gLeft;             // the shorter arm: .66 in a balanced mobile, as long as the other in the drop
float gRight;
float gWild;             // each arm turned its own way .. all alike
float gTheta;
float gSize;             // it shuts to a point as the drop comes, and bursts open
float gWheel;            // 0 one mobile .. 1 the wheel of eight it bursts into; only ever changed while shut
float gWipe;
vec3 gRoom;
vec2 gRoomC;
// what boMap met
float gMat;     // 0 thread, 1 arm, 2 plate, 3 bead
vec2 gLoc;
vec2 gC;
float gPath;
float gRound;
float gGuard;

mat2 boRot(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }

vec3 boInk(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    vec3 x = vec3(0.0, 4.0, 8.0) - fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x.x + k), 0.0), b = max(1.0 - abs(x.y + k), 0.0), c = max(1.0 - abs(x.z + k), 0.0);
    a.x += max(-x.z - 3.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}

float boHash(float n) { return fract(sin(n * 12.9898) * 43758.5453); }

/** A point on the rim of the Mandelbrot set's heart (r 1), just inside it or just out: a Julia set in one lacy piece. */
vec2 boSeed(float a, float r) {
    return r * (0.5 * vec2(cos(a), sin(a)) - 0.25 * vec2(cos(2.0 * a), sin(2.0 * a)));
}

/** Distance to the filled Julia set of c, a little short of the truth; 0 inside. */
float boJulia(vec2 z, vec2 c) {
    float dz = 1.0;
    float r2 = dot(z, z);
    for (int i = 0; i < 16; i++) {
        dz *= 4.0 * r2;
        z = vec2(z.x * z.x - z.y * z.y, 2.0 * z.x * z.y) + c;
        r2 = dot(z, z);
        if (r2 > 60.0) break;
    }
    if (r2 < 4.0) return 0.0;
    return 0.25 * sqrt(r2 / dz) * log(r2);
}

/** The plane folded into one of eight mirrors about its middle. */
vec2 boFold(vec2 q, float turn) {
    float w = BO_TAU / 8.0;
    float a = (abs(q.x) + abs(q.y) > 1e-6 ? atan(q.y, q.x) : 0.0) + turn;
    a = abs(mod(a + 0.5 * w, w) - 0.5 * w);
    return length(q) * vec2(cos(a), sin(a));
}

float boMap(vec3 p) {
    float s = 1.0 / gSize;
    p = vec3(p.x, p.y + 1.6, p.z) / gSize;
    p.y -= 1.6;
    if (gWheel > 0.5) p.xz = boFold(p.xz, 0.10 * gMt);
    float d = 1e3;
    float path = 1.0;
    gGuard = 1e3;
    if (gWheel > 0.5) {
        // The wheel's hub: one plate of eight mirrored bays.
        vec2 q = p.xz * 1.15 + vec2(0.06, 0.0);
        float away = length(q) - 1.45;
        float y = abs(p.y + 1.86);
        vec2 c = boSeed(gTheta + 2.0, gRho);
        float g = away;
        if (away < 0.25 && y < 0.3) g = max(boJulia(q, c), away);
        d = (length(vec2(max(g / 1.15, 0.0), max(y - 0.014, 0.0))) - 0.010) / s;
        gMat = 2.0; gRound = 0.0; gPath = 1.0; gLoc = q; gC = c;
    }
    for (int i = 0; i < BO_ARMS; i++) {
        float fi = float(i);
        // The thread, and what it lets down.
        vec3 v = i == 0 ? vec3(0.0, -1.6, 0.0) : gThread * mix(vec3(0.0, -1.0, 0.0), vec3(1.0, -0.12, 0.0), gFling);
        float h = clamp(dot(p, v) / dot(v, v), 0.0, 1.0);
        float e = (length(p - h * v) - 0.0045 * s) / s;
        if (e < d) { d = e; gMat = 0.0; gRound = fi; gPath = path; gLoc = vec2(h, 0.0); }
        p -= v;
        bool last = fi + 1.0 >= gArms;
        p.xz = boRot(gTurn[i] + 1.3 * path * gWild) * p.xz;
        p.xy = boRot(gRock[i] * (mod(path, 2.0) < 0.5 ? 1.0 : -1.0)) * p.xy;
        float x = clamp(p.x, -gLeft, gRight);
        e = (length(p - vec3(x, -BO_SAG * x * x, 0.0)) - (0.046 - 0.020 * abs(x))) / s;
        if (e < d) { d = e; gMat = 1.0; gRound = fi; gPath = path; gLoc = vec2(x, 0.0); }
        e = (length(p) - 0.085) / s;
        if (e < d) { d = e; gMat = 3.0; gRound = fi; gPath = path; gLoc = vec2(0.0); }
        // On to the arm's nearer end.
        float left = p.x < 0.0 ? 1.0 : 0.0;
        gGuard = min(gGuard, abs(p.x) / s);
        float arm = left > 0.5 ? gLeft : gRight;
        p.x = abs(p.x) - arm;
        p.y += BO_SAG * arm * arm;
        path = path * 2.0 + left;
        if ((left > 0.5 && i > 0) || last) {
            // A plate hangs here: a filled Julia set cut out of sheet, on its own short thread.
            float r = boHash(path);
            float size = gPad * (last ? 0.72 : 0.60);
            v = 0.16 * mix(vec3(0.0, -1.0, 0.0), vec3(1.0, -0.12, 0.0), gFling);
            h = clamp(dot(p, v) / dot(v, v), 0.0, 1.0);
            e = (length(p - h * v) - 0.0045 * s) / s;
            if (e < d) { d = e; gMat = 0.0; gRound = fi; gPath = path; gLoc = vec2(h, 0.0); }
            p -= v * (1.0 + 4.6 * size);
            p.xz = boRot(gTurn[i] * 0.7 + 6.0 * r * gWild) * p.xz;
            p.yz = boRot(mix(0.35 + 0.8 * (r - 0.3), 1.5, gFling) + 0.25 * gRock[i]) * p.yz;
            vec2 q = p.xy / size * 1.25;
            float away = length(q) - 1.45;
            float g = away;
            vec2 c = boSeed(gTheta + 6.2831 * r, gRho);
            if (away < 0.25 && abs(p.z) < 0.3 * size) g = max(boJulia(q, c), away);
            g *= size / 1.25;
            vec2 b = vec2(max(g, 0.0), max(abs(p.z) - 0.012, 0.0));
            e = (length(b) - 0.010) / s;
            if (e < d) { d = e; gMat = 2.0; gRound = fi; gPath = path; gLoc = q; gC = c; }
            break;
        }
        p /= gRatio;
        s /= gRatio;
    }
    return d;
}

/** Where a ray from inside the room meets its walls: distance, and which. */
vec4 boWall(vec3 o, vec3 d) {
    vec3 k = (sign(d) * gRoom - o) / (abs(d) + 1e-5) * vec3(1.0);
    k = (gRoom - sign(d) * o) / max(abs(d), vec3(1e-5));
    float t = min(k.x, min(k.y, k.z));
    vec3 n = -sign(d) * step(k, vec3(t));
    return vec4(n, t);
}

/** The room's walls: one Julia set over all of them, its stalks inlaid in light, its bands flowing. */
vec3 boRoom(vec3 p, vec3 n, float px) {
    vec2 q = abs(n.x) > 0.5 ? p.zy : (abs(n.y) > 0.5 ? p.xz : p.xy);
    float wall = abs(n.x) > 0.5 ? 0.0 : (abs(n.y) > 0.5 ? 1.0 : 2.0);
    q += (0.16 + 0.25 * clamp(uWarp + uTurbulence, 0.0, 2.0)) * sin(q.yx * 1.7 + vec2(0.31, -0.27) * gMt + p.yz) + 0.08 * sin(q.yx * 3.9 - 0.4 * gMt);
    q *= 0.40;
    // The drop: floor and ceiling fold into the same eight mirrors, from the middle out.
    if (gWipe > 0.0) q = mix(q, boFold(q, 0.0), smoothstep(0.0, 0.25, 3.0 * gWipe - length(q)));
    q = boRot(0.05 * gMt * (wall - 1.0) + wall) * q + vec2(0.35, 0.1) * gWipe;
    vec2 z = q;
    float dz = 0.4;
    float stalk = 9.0, band = 0.0, trap = 9.0;
    float n_ = 0.0;
    for (int i = 0; i < 12; i++) {
        dz *= 2.0 * length(z) + 1e-3;
        z = vec2(z.x * z.x - z.y * z.y, 2.0 * z.x * z.y) + gRoomC;
        float r2 = dot(z, z);
        float e = min(abs(z.x), abs(z.y));
        e = e / dz + 0.03 * max(3.0 - float(i), 0.0);
        if (e < stalk) { stalk = e; band = float(i); }
        trap = min(trap, abs(sqrt(r2) - 0.5));
        n_ += 1.0;
        if (r2 > 30.0) { n_ -= log2(log2(r2) * 0.5) - 1.0; break; }
    }
    float s = 1.4 * n_ - 0.35 * gMt + 3.0 * trap;
    float e = abs(fract(s) - 0.5) * 2.0;
    vec3 c = (1.0 + 0.8 * uBackLayer) * boInk(0.55 + 0.05 * floor(s) + 0.10 * wall) * (0.09 + 0.48 * e * e);
    float w = px + 0.004;
    c += boInk(0.95 + 0.07 * band + 0.10 * wall) * smoothstep(w * 3.0, 0.4 * w, stalk) * 0.55 * smoothstep(3.0, 6.5, n_);
    c += boInk(0.75 + 0.05 * band) * 0.16 * exp(-26.0 * stalk) * smoothstep(3.0, 6.5, n_);
    // The stalks belong to the set: they die away outside it.
    return c;
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = uKnob[0], k1 = uKnob[1], k2 = uKnob[2], k3 = uKnob[3], k4 = uKnob[4], k5 = uKnob[5];
    float live = clamp(SND_PRESENCE, 0.0, 1.0);
    float pulse = 2.0 * k0;
    float kick = sndShaped(clamp(SND_KICK_ENV, 0.0, 1.0)) * live;
    float snare = sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)) * live;
    float hat = max(sndShaped(clamp(SND_HAT_ENV, 0.0, 1.0)), 0.7 * sndLevel(SND_TREBLE_ATT) - 0.3) * live;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2);
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2);
    float drop = SND_IN_DROP;
    float climb = SND_CLIMB;
    float place = SND_SECTION_GLIDE;
    float ph = clamp(SND_BAR_PHASE, 0.0, 1.0);
    float bars = SND_BAR_COUNT + ph * ph * (3.0 - 2.0 * ph);
    gMt = 0.6 * uSoundTimeSped.y + 0.4 * uSoundTimeSped.x;

    float tone = 0.35 + 0.8 * (k3 - 0.5) + 0.012 * gMt + 0.23 * place + 0.05 * climb;
    for (int i = 0; i < 12; i++) {
        float t = float(i) / 12.0 + tone;
        vec3 c = 0.5 + 0.5 * cos(BO_TAU * (vec3(0.0, 0.28, 0.60) + t));
        gInk[i] = mix(mix(c, c * c, 0.6), pal(t), mix(0.35, 0.85, clamp(uPalLutMix, 0.0, 1.0)));
    }
    gWheel = step(0.5, drop);
    gArms = 4.0 + floor(2.4 * k1 + 0.8 * gWheel + clamp(uMorph + uFractal, 0.0, 1.0));
    gFling = clamp(0.10 * climb + drop, 0.0, 1.0);
    gPad = mix(0.70, 1.50, k4) * (1.0 + 0.16 * (bass - 0.5) * pulse) * (1.0 + 0.3 * uFrontLayer) * (1.0 + 0.35 * gWheel);
    gRho = 0.985 + (k1 < 0.5 ? 0.22 : 0.055) * (k1 - 0.5) + 0.02 * sin(0.5 * bars);
    gLines = 2.5 + 5.0 * k1;
    gRatio = 0.74 + 0.06 * gWheel;
    gThread = mix(0.30, 0.75, k5) * (1.0 - 0.45 * gWheel);
    gTheta = 0.16 * gMt + 0.8 * place + 0.35 * climb;
    float shut = abs(2.0 * drop - 1.0);
    gSize = mix(0.03, 1.0, shut * shut * (3.0 - 2.0 * shut));
    gLeft = mix(0.66, 0.42, gWheel);
    gRight = mix(1.0, 0.62, gWheel);
    gWild = gWheel > 0.5 ? 0.0 : 1.0;
    gWipe = drop;
    gRoom = vec3(3.6, 2.9, 4.4) * mix(0.85, 1.4, k5);
    gRoomC = boSeed(0.11 * gMt + 1.0 + place, 1.02 + 0.03 * sin(0.4 * bars) + 0.10 * min(k1 - 0.5, 0.0));
    for (int i = 0; i < BO_ARMS; i++) {
        float fi = float(i);
        gTurn[i] = (i % 2 == 0 ? 1.0 : -1.0) * (0.22 + 0.05 * fi) * gMt + (0.3 + 0.9 * k2) * sin(0.6 * bars - 0.7 * fi) * (gWheel > 0.5 ? 0.3 : 1.0);
        // In the drop every arm of a round stands at one angle, and the angle opens and closes: the whole thing folds like a fan.
        if (gWheel > 0.5) gTurn[i] = i == 0 ? 0.25 * sin(0.7854 * bars) : (i % 2 == 0 ? -1.0 : 1.0) * (0.55 + 0.45 * sin(0.7854 * bars - 0.6 * fi));
        // The kick tips the arms, the first most and first, the last least and last.
        gRock[i] = (0.05 + 0.18 * k2) * sin(0.9 * gMt - 0.9 * fi) + 0.16 * pulse * (kick * exp(-0.35 * fi) - 0.5 * snare * fi * 0.25);
    }

    float yaw = 0.10 * gMt + place + 0.9 * sin(0.6 * bars);
    float tip = 0.12 + 0.28 * sin(0.55 * bars + 0.4);
    tip = mix(tip, -0.75, smoothstep(0.0, 4.0, climb));
    tip = mix(tip, -1.30 + 0.15 * sin(0.5 * bars), drop);
    float narrow = mix(1.35, 1.0, smoothstep(0.45, 1.0, clamp(uSceneView.x, 0.4, 1.0)));
    float far = (2.35 + 0.45 * sin(0.7 * bars + 1.0)) * narrow * (1.0 - 0.2 * uCamDolly);
    far = mix(far, 2.7, drop);
    vec3 at = vec3(0.0, -0.25, 0.0);
    vec3 bk = vec3(cos(tip) * sin(yaw), sin(tip), -cos(tip) * cos(yaw));
    vec3 ro = at + far * bk;
    ro = clamp(ro, -gRoom + 0.2, gRoom - 0.2);
    vec3 fw = normalize(at - ro);
    vec3 rt = normalize(cross(vec3(0.0, 1.0, 0.0), fw));
    vec3 rd = mat3(rt, cross(fw, rt), fw) * (uCamBasis * normalize(vec3(uv, uCamFocal * 0.85)));
    float px = 1.4 / (uResolution.y * uCamFocal * 0.85);
    vec3 lampAt = vec3(1.9 * cos(0.13 * gMt), 1.9, 1.9 * sin(0.13 * gMt)) - 1.2 * fw;
    vec3 hang = vec3(0.0, 2.35 + 0.05 * bass * pulse, 0.0);

    vec4 wall = boWall(ro, rd);
    vec3 o = ro, d = rd;
    float t = max(0.05, length(ro - at) - 3.0), end = wall.w;
    int mode = 0;           // 0 on the way, 1 to 4 the slope, 5 from the wall to the lamp
    vec3 n = vec3(0.0), hp = ro;
    float mat = -1.0, path = 0.0, round_ = 0.0;
    vec2 loc = vec2(0.0), seed = vec2(0.0);
    float lit = 1.0, used = 0.0;
    int most = int(min(uSteps, 100.0)) - 14;
    for (int i = 0; i < BO_STEPS; i++) {
        vec3 e = vec3(0.0);
        if (mode > 0 && mode < 5) e = 0.5773 * (2.0 * vec3(float((mode >> 1) & 1), float(((mode - 1) >> 1) & 1), float((mode - 1) & 1)) - 1.0);
        vec3 p = mode > 0 && mode < 5 ? hp + e * max(px * t, 0.0015) : o + d * t;
        float m = boMap(p - hang);
        if (mode > 0 && mode < 5) {
            n += e * m;
            mode++;
            if (mode == 5) break;
            continue;
        }
        float go = min(m * 0.85, gGuard + 0.05);
        if (mode == 0) {
            if (m < px * t * 0.7 + 0.0004) {
                mode = 1; hp = p; mat = gMat; loc = gLoc; seed = gC; path = gPath; round_ = gRound;
                continue;
            }
            t += go;
            used += 1.0;
            if (t > end || int(used) > most) {
                // The wall, and from there to the lamp: what hangs between throws its shadow.
                o = ro + rd * end + wall.xyz * 0.01;
                d = lampAt - o;
                end = length(d);
                d /= end;
                t = max(0.05, dot(at - o, d) - 2.2);
                used = 0.0;
                mode = 6;
            }
        } else {
            lit = min(lit, 14.0 * m / t);
            if (m < 0.003) { lit = 0.0; break; }
            t += clamp(go, 0.02, 0.5);
            used += 1.0;
            if (t > end || used > 34.0 || t > dot(at - o, d) + 2.2) break;
        }
    }
    bool hit = mode > 0 && mode < 6;
    vec3 col = vec3(0.0);
    vec3 look = rd, from = ro;
    float mirror = 1.0;
    if (hit) {
        n = normalize(n + 1e-6);
        if (dot(n, rd) > 0.0) n = -n;
        vec3 l = normalize(lampAt - hp);
        float key = max(dot(n, l), 0.0);
        float ndv = clamp(-dot(n, rd), 0.0, 1.0);
        float spec = pow(max(dot(reflect(rd, n), l), 0.0), 40.0);
        float note = sndChroma(mod(path * 5.0, 12.0));
        float hue = 0.11 * round_ + 0.21 * boHash(path);
        if (mat > 1.5 && mat < 2.5) {
            // Enamel: the set's own orbits drawn on it.
            vec2 z = loc;
            float trap = 9.0, stalk = 9.0, dz = 1.0, turn = 0.0;
            for (int i = 0; i < 12; i++) {
                dz *= 2.0 * length(z) + 1e-3;
                z = vec2(z.x * z.x - z.y * z.y, 2.0 * z.x * z.y) + seed;
                float r2 = dot(z, z);
                if (r2 < trap) { trap = r2; turn = float(i); }
                stalk = min(stalk, min(abs(z.x), abs(z.y)) / dz);
                if (r2 > 30.0) break;
            }
            float s = gLines * sqrt(trap) - 0.25 * gMt;
            float b = abs(fract(s) - 0.5) * 2.0;
            col = mix(boInk(0.02 + hue + 0.06 * turn), boInk(0.18 + hue + 0.06 * turn), b) * (0.26 + 0.75 * key + 0.35 * b * b);
            float w = px * t * 2.5;
            col += boInk(0.45 + hue) * smoothstep(0.02 + w, 0.0, stalk) * (0.35 + 1.0 * note);
            if (uSpawn > 0.0) col += boInk(0.55 + hue) * uSpawn * 0.6 * smoothstep(0.80, 1.0, abs(fract(2.0 * s + 0.25) - 0.5) * 2.0);
            col += boInk(0.32 + hue) * smoothstep(0.75, 1.0, b) * (0.2 + 0.7 * note);
            float rim = smoothstep(0.6, 0.2, abs(dot(n, rd))) * 0.3;
            col += boInk(0.6 + hue) * rim;
            col += vec3(1.0, 0.95, 0.88) * spec * 0.6;
            mirror = 0.12 + 0.6 * pow(1.0 - ndv, 4.0);
        } else if (mat > 0.5) {
            vec3 metal = mat > 2.5 ? boInk(0.12 + hue) : mix(boInk(0.10), vec3(1.0, 0.60, 0.20), 0.7);
            col = metal * (0.16 + 0.8 * key) + metal * spec * 2.0 + metal * pow(1.0 - ndv, 3.0) * 0.6;
            col += boInk(0.4 + hue) * (mat > 2.5 ? 0.25 + 1.2 * hat : 0.8 * exp(-30.0 * sqr(abs(loc.x) - 1.1 * (1.0 - kick))) * kick * pulse);
            mirror = 0.55;
        } else {
            col = boInk(0.15) * (0.4 + 0.8 * hat);
            mirror = 0.0;
        }
        look = reflect(rd, n);
        from = hp;
        wall = boWall(from, look);
    }
    if (mirror > 0.0) {
        vec3 w = from + look * wall.w;
        float r = length(w - at);
        vec3 c = boRoom(w, wall.xyz, px * (wall.w + (hit ? 4.0 : 0.0)));
        vec3 l = lampAt - w;
        float dist = length(l);
        float key = max(dot(wall.xyz, l / dist), 0.0);
        c *= 0.22 + (hit ? 1.0 : clamp(lit, 0.0, 1.0)) * (0.35 + 5.0 * key / (1.0 + 0.45 * dist * dist));
        // Corners, and the kick running out over the walls.
        vec3 g = (gRoom - abs(w)) + abs(wall.xyz) * 9.0;
        c *= 1.0 - 0.55 * exp(-2.2 * min(g.x, min(g.y, g.z)));
        float ring = r - 1.5 - 5.0 * (1.0 - kick);
        c *= 1.0 + 1.6 * kick * pulse * exp(-3.0 * ring * ring);
        col += c * mirror;
    }

    col *= 0.5 + 0.5 * clamp(uIntensity, 0.0, 2.0);
    col = max(mix(vec3(dot(col, vec3(0.299, 0.587, 0.114))), col, 1.2), 0.0);
    col = 1.0 - exp(-1.9 * col);
    col = mix(col, col * col * (3.0 - 2.0 * col), 0.6);
    fragColor = vec4(grade(col), 1.0);
}

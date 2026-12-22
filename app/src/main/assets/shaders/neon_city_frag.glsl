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

// Neon City: a city with no ground. Towns hang in an endless cubic lattice, joined by avenues that run up, across
// and away, and every one has streets on all six of its sides: three downs at once, each with its own colour of
// light. (Escher's Cubic Space Division, with the lamps on.)
//
// THE TOWNS ARE CLOCKWORK. Each is a puzzle cube of twenty-six blocks and a burning heart. On every beat one layer
// of it takes a quarter turn, towers, windows, traffic and all, and locks home. Between times the cubes swell round
// into little planets with towers standing out all over, and draw square again. In the build-up they close, round
// off and the whole lattice is wrung like a towel; the drop lets it spring back, and every town flies apart into
// its blocks round the light it was built on, and closes and bursts again bar by bar.
//
// HOW. A town is one block repeated by rounding, its layer turned first and the ball-to-cube warp before that. A
// block's faces are one grid of towers read on the face the point looks at. How tall a tower is, and its lights,
// depend only on its ring on the town's face, which a quarter turn leaves as it was: so a layer that has locked can
// be forgotten, and nothing has to be remembered from beat to beat. The step never crosses a turning layer's cut
// or a street unseen. All lengths divide 1024 along the way, so the rig's wrap is invisible.
//
// ---- audio ------------------------------------------------------------------
//
//   beat         one layer of every town turns and locks; which one is drawn anew each beat
//   spectrum     the towers: each ring of a face is a band, lows in the middle, highs at the rim; they grow with it
//                and light from the street up, as a meter
//   kick         the blocks are knocked apart and drawn back
//   snare        a front of lit windows runs out through the lattice from the eye
//   hats         sparks on the avenues
//   treble       how fast the traffic shines
//   mids         the haze between the towns
//   chroma       each town is tuned to a note: its heart burns as that note sounds
//   build        cubes round to planets, the lattice twists
//   drop         the twist springs out, the towns burst open
//   section      the colours of the three gravities change places
//
// ---- controls ---------------------------------------------------------------
//
// Speed runs the clocks. Morph (neonForm) rounds the towns, Warp (neonFlow) twists the lattice, Turbulence
// (neonChaos) sets the towers at odds, Intensity (neonGlow) the light. PULSE how far the kick knocks, TEXTURE the
// windows' size, FLOW the twist, TONE the colours, BUILD the towers' height, SPACE the haze. Spawn hangs small
// towns in the gaps, Fractal raises a second tower on each, Front layer opens the near towns, Back layer the far
// ones; Life is lib_grow's births over the picture.
//
// Written from scratch; no code was taken from any published shader.

#define NC_TAU 6.2831853
#define NC_RATE(k) (NC_TAU * float(k) / 7100.0)
#define NC_STEPS 110
#define NC_FAR 58.0
/** From town to town; 1024 is a whole number of them. */
#define NC_L 8.0
#define NC_BLOCK 0.94
#define NC_LOTS 3.0

float gGap;      // how far the blocks stand apart
float gRound;    // 0 cubes .. 1 planets
float gTurn;     // the turning layer's angle
float gAxisPick;
float gBeat;
float gTwist;
float gTall;
float gRoof;     // no tower stands higher
float gJag;
float gSecond;
float gFlow;
float gTone;
float gWin;
float gFog;
float gFront;    // the snare's front, world units out
float gFrontA;
float gKick;
vec3 gEye;
vec4 gBandsA;
vec4 gBandsB;
vec3 gDown[3];   // the light of each gravity

// What map() was nearest to.
int gWhat;       // 0 a tower or block, 1 an avenue, 2 a heart
int gAxis;       // the gravity it stands in
vec3 gQ;         // its place: across, up, along
vec3 gH;         // its half size
vec2 gRing;      // its rings on the town's face
vec3 gCell;

float hash3(vec3 p) {
    p = fract(p * 0.1031);
    p += dot(p, p.zyx + 31.32);
    return fract((p.x + p.y) * p.z);
}

mat2 turn(float a) {
    float c = cos(a);
    float s = sin(a);
    return mat2(c, -s, s, c);
}

float box(vec3 p, vec3 b) {
    vec3 q = abs(p) - b;
    return length(max(q, 0.0)) + min(max(q.x, max(q.y, q.z)), 0.0);
}

float bandOf(float r) {
    int i = int(clamp(r, 0.0, 4.0));
    return i < 4 ? gBandsA[i] : gBandsB.x;
}

/** A town at p, round its own middle. */
float town(vec3 p, vec3 cell, float gap) {
    float m = max(abs(p.x), max(abs(p.y), abs(p.z)));
    float r = length(p);
    float reach = 1.5 * NC_BLOCK + gap + gRoof;
    // Out of its reach whichever way it is turned: a ball, or while nothing turns the cube itself.
    float far_ = mix(gTurn > 0.0 ? r - 1.42 * reach : m - reach, r - reach, gRound);
    if (far_ > 0.35) return far_;
    // A planet is a cube seen through this: the ball of radius r is drawn out to the cube of half side r.
    float k = 1.0;
    if (gRound > 0.0) {
        float f = r / max(m, 1e-3);
        p *= mix(1.0, f, gRound);
        k = 1.0 / (1.0 + 0.55 * gRound);
    }
    float pitch = NC_BLOCK + gap;
    float cut = 1e3;
    // This beat's layer: an axis and one of its three slices.
    float pick = floor(9.0 * hash3(vec3(gAxisPick, dot(cell, vec3(1.0, 3.0, 7.0)), 5.0)));
    int ax = int(mod(pick, 3.0));
    float slice = floor(pick / 3.0) - 1.0;
    if (gTurn > 0.0) {
        float at = ax == 0 ? p.x : (ax == 1 ? p.y : p.z);
        float lay = clamp(floor(at / pitch + 0.5), -1.0, 1.0);
        cut = abs(abs(at) - 0.5 * pitch) + 0.06;
        if (lay == slice) {
            float a = slice < 0.0 ? -gTurn : gTurn;
            if (ax == 0) p.yz *= turn(a);
            else if (ax == 1) p.zx *= turn(a);
            else p.xy *= turn(a);
        }
    }
    vec3 id = clamp(floor(p / pitch + 0.5), -1.0, 1.0);
    vec3 q = p - id * pitch;
    float d;
    if (dot(id, id) < 0.5) {
        // The heart, where a middle block would be.
        d = r - 0.34 - 0.12 * gap;
        gWhat = 2;
        // Never past the way out into a block.
        d = min(d, max(0.5 * pitch - max(abs(q.x), max(abs(q.y), abs(q.z))) + 0.03, 0.03));
        return min(d, cut) * k;
    }
    gWhat = 0;
    // The face the point looks at, and the streets on it.
    vec3 a = abs(q);
    float up;
    vec2 uv;
    vec2 on;
    if (a.x > a.y && a.x > a.z) { gAxis = 0; up = a.x; uv = q.yz; on = id.yz; }
    else if (a.y > a.z) { gAxis = 1; up = a.y; uv = q.zx; on = id.zx; }
    else { gAxis = 2; up = a.z; uv = q.xy; on = id.xy; }
    const float hb = 0.5 * NC_BLOCK;
    const float lot = NC_BLOCK / NC_LOTS;
    vec2 g = clamp(floor(uv / lot + 0.5), -1.0, 1.0);
    vec2 f = uv - g * lot;
    float out_ = gAxis == 0 ? id.x * q.x : (gAxis == 1 ? id.y * q.y : id.z * q.z);
    d = 1e3;
    if (up - hb - gRoof > 0.25) {
        d = up - hb - gRoof;
        gQ = vec3(f.x, up - hb, f.y);
        gH = vec3(0.0);
    } else {
        // The tower on this lot, and the one over the nearest street.
        // At the block's edge there is none beyond, and the nearest unread one is back inward.
        vec2 way = vec2(f.x < 0.0 ? -1.0 : 1.0, f.y < 0.0 ? -1.0 : 1.0);
        vec2 edge = step(vec2(1.5), abs(g + way));
        vec2 room = 0.5 * lot + abs(f) * (2.0 * edge - 1.0);
        way *= 1.0 - 2.0 * edge;
        vec2 to = room.x < room.y ? vec2(way.x, 0.0) : vec2(0.0, way.y);
        for (int i = min(int(uLife), 0); i < 2; i++) {
            vec2 gi = g + float(i) * to;
            vec2 fi = f - float(i) * to * lot;
            vec2 ring = abs(on * NC_LOTS + gi);
            ring = vec2(max(ring.x, ring.y), min(ring.x, ring.y));
            float h0 = hash3(vec3(ring, 3.0 + floor(gJag * 4.0)));
            float tall = (0.10 + 0.34 * h0 * h0 + 0.62 * bandOf(ring.x)) * gTall;
            // A tower on an inner face only has the room the gap leaves it.
            if (out_ <= 0.0) tall = min(tall, 0.42 * gap);
            if (ring.x > 4.5) tall = 0.0;
            float wide = lot * (0.31 + 0.11 * h0);
            vec3 halfOf = vec3(wide, 0.5 * tall, wide);
            vec3 t = vec3(fi.x, up - hb - halfOf.y, fi.y);
            float e = box(t, halfOf);
            if (e < d) { d = e; gQ = t; gH = halfOf; gRing = ring; }
            if (gSecond > 0.0 && tall > 0.12) {
                // Fractal: four thinner ones on the roof.
                vec3 s = vec3(abs(fi.x) - 0.5 * wide, up - hb - tall - 0.18 * gSecond, abs(fi.y) - 0.5 * wide);
                vec3 sh = vec3(0.30 * wide, 0.18 * gSecond, 0.30 * wide);
                e = box(s, sh);
                if (e < d) { d = e; gQ = s; gH = sh; gRing = ring; }
            }
        }
        // Past that stand towers these two know nothing of,
        d = min(d, min(max(room.x, room.y), min(room.x, room.y) + lot) + 0.035);
    }
    // and past the gap the next block's.
    vec2 beyond = 1e3 * step(vec2(1.5), abs(on + sign(uv)));
    vec2 b2 = 0.5 * pitch - abs(uv) + beyond;
    cut = min(cut, max(min(b2.x, b2.y), 0.0) + 0.5 * gap + 0.035);
    if (out_ <= 0.0) cut = min(cut, max(0.5 * pitch - up, 0.0) + 0.08 * gap + 0.03);
    float slab = box(q, vec3(hb - 0.012)) - 0.012;
    if (slab < d) {
        d = slab;
        gQ = vec3(f.x, up - hb, f.y);
        gH = vec3(0.0);
    }
    return min(d, cut) * k;
}

/** The avenues along one axis at p: a beam with a lit rail let into each side. w is the place along it. */
float avenues(vec3 p) {
    vec3 a = abs(p);
    float dx = max(a.y, a.z);
    float dy = max(a.z, a.x);
    float dz = max(a.x, a.y);
    int ax = dx < dy ? (dx < dz ? 0 : 2) : (dy < dz ? 1 : 2);
    vec3 q = ax == 0 ? p.yxz : (ax == 1 ? p.zyx : p.xzy);
    // A groove down the middle of each side, and the rail lies in it.
    vec2 b = abs(q.xz);
    float beam = max(b.x, b.y) - 0.15;
    float d = max(beam, -max(min(b.x, b.y) - 0.05, 0.115 - max(b.x, b.y)));
    gAxis = ax;
    gQ = q;
    gH = vec3(0.15);
    return d * 0.9;
}

float map(vec3 p) {
    float clear = 0.55 - length(p - gEye);
    float k = 1.0;
    if (gTwist != 0.0) {
        float s = length(p.xy);
        p.xy *= turn(gTwist * (p.z - gEye.z));
        k = 1.0 / (1.0 + abs(gTwist) * s);
    }
    vec3 cell = floor(p / NC_L + 0.5);
    vec3 q = p - cell * NC_L;
    cell.z = mod(cell.z, 1024.0 / NC_L);
    float depth = smoothstep(4.0, 24.0, length(p - gEye));
    float gap = max(gGap + 0.35 * mix(uFrontLayer, uBackLayer, depth), 0.0);
    float d = town(q, cell, gap);
    int what = gWhat;
    int axis = gAxis;
    vec3 gq = gQ;
    vec3 gh = gH;
    float e = avenues(q);
    // The avenues stop at the edge of town.
    float m = max(abs(q.x), max(abs(q.y), abs(q.z)));
    e = max(e, 1.5 * NC_BLOCK + gap - 0.02 - mix(m, length(q), gRound));
    if (e < d) {
        d = e;
        gWhat = 1;
    } else {
        gWhat = what;
        gAxis = axis;
        gQ = gq;
        gH = gh;
    }
    if (uSpawn > 0.0) {
        // Spawn: a small closed town in the middle of every gap.
        vec3 c = floor(p / NC_L) + 0.5;
        vec3 s = p - c * NC_L;
        float b = box(s, vec3(0.75 * uSpawn));
        if (b < d) {
            d = b;
            gWhat = 0;
            gAxis = abs(s.x) > abs(s.y) && abs(s.x) > abs(s.z) ? 0 : (abs(s.y) > abs(s.z) ? 1 : 2);
            vec3 l = gAxis == 0 ? s.yxz : (gAxis == 1 ? s : s.xzy);
            l.xz = mod(l.xz + 0.15, 0.30) - 0.15;
            gQ = vec3(l.x, abs(l.y) - 0.75 * uSpawn + 0.001, l.z);
            gH = vec3(0.13, 0.001, 0.13);
            gRing = vec2(2.0, 1.0);
        }
    }
    gCell = cell;
    return max(d * k, clear);
}

/** The dark between: each gravity has its own dusk, and the way ahead glows. */
vec3 sky(vec3 d) {
    vec3 w = d * d;
    vec3 c = 0.035 * (gDown[0] * w.x + gDown[1] * w.y + gDown[2] * w.z) + vec3(0.010, 0.008, 0.030);
    float ahead = max(d.z, 0.0);
    c += gDown[1] * 0.07 * pow(ahead, 8.0) + mix(gDown[0], vec3(1.0, 0.8, 0.6), 0.4) * 0.55 * pow(ahead, 90.0);
    vec3 g = d * 90.0;
    vec3 i = floor(g);
    float h = hash3(i);
    vec3 f = g - i - 0.5;
    c += vec3(0.8, 0.9, 1.0) * step(0.975, h) * exp(-dot(f, f) * 26.0) * (0.4 + 0.6 * SND_HAT_ENV);
    return c;
}

void main() {
    // Life's births (lib_grow) over the picture; uv itself at Life 0.
    vec2 uv = growBirths2(view());
    float quiet = neonQuiet();
    gKick = neonKick() * (1.0 - quiet);
    float snare = sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0));
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2);
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2);
    float build = neonBuild();
    float state = floor(SND_SECTION_STATE + 0.5);
    float bars = SND_SECTION_BARS + clamp(SND_BAR_PHASE, 0.0, 1.0);
    float sec = floor(SND_SECTION_ID + 0.5);
    bool dropped = state == 3.0;

    // The beat turns a layer: quick off, a touch past, home.
    float bp = clamp(SND_BEAT_PHASE, 0.0, 1.0);
    gAxisPick = mod(SND_BEAT_COUNT, 512.0);
    float s = smoothstep(0.0, 0.62, bp);
    gTurn = 0.25 * NC_TAU * (s + 0.10 * sin(s * 3.14159265) * s);
    if (s >= 1.0 || SND_BEAT_COUNT < 0.5) gTurn = 0.0;

    // Open and shut.
    float burst = 0.0;
    if (dropped) {
        float beatIn = clamp(SND_BAR_PHASE, 0.0, 1.0);
        float first = 1.0 - exp(-6.0 * bars) * cos(9.0 * bars);
        float again = 0.40 + 0.60 * (1.0 - smoothstep(0.55, 1.0, beatIn)) * smoothstep(0.0, 0.10, beatIn);
        burst = bars < 1.0 ? first * mix(1.0, again, smoothstep(0.5, 1.0, bars)) : again;
        burst *= 1.0 - 0.6 * smoothstep(12.0, 16.0, bars);
    }
    burst = max(burst, 0.6 * neonSurge());
    gGap = 0.05 + 0.80 * burst + (0.16 + 0.2 * neonKnob(0)) * gKick * (1.0 - 0.5 * burst) + 0.05 * bass;
    gGap *= 1.0 - 0.7 * smoothstep(0.3, 1.0, build);

    float slow = 0.5 - 0.5 * cos(uTime * NC_RATE(426) + 2.4);
    gRound = clamp(smoothstep(0.30, 0.75, slow) + neonForm(), 0.0, 1.0);
    gRound = mix(gRound, 1.0, smoothstep(0.3, 0.9, build));
    if (dropped) gRound *= smoothstep(0.0, 2.0, abs(bars - 1.0));
    gTall = (0.80 + 0.8 * neonKnob(4)) * (1.0 + 0.10 * bass);
    gJag = neonChaos();
    gSecond = clamp(uFractal, 0.0, 1.0);
    gTwist = 0.05 * (neonFlow() + 2.0 * neonKnob(2)) + 0.012 * sin(uTime * NC_RATE(240)) + 0.070 * build * build;
    if (dropped) gTwist += 0.070 * exp(-2.2 * bars) * cos(5.0 * bars);
    gWin = 1.0 / (1.0 + neonKnob(1));
    gFlow = fract(uTime * 1420.0 / 7100.0);
    gFog = 0.052 * (1.0 - 0.7 * neonKnob(5)) * (0.85 + 0.35 * mids);
    gFront = 2.0 + 46.0 * (1.0 - min(snare, 1.0));
    gFrontA = smoothstep(0.02, 0.4, snare);
    gBandsA = min(vec4(sndSpectrum(0.10), sndSpectrum(0.26), sndSpectrum(0.44), sndSpectrum(0.62)), 1.0);
    gBandsB = min(vec4(sndSpectrum(0.80)), 1.0);
    gBandsA *= gBandsA;
    gBandsB *= gBandsB;
    float loud = max(max(gBandsA.x, gBandsA.y), max(max(gBandsA.z, gBandsA.w), gBandsB.x));
    gRoof = (0.44 + 0.62 * loud) * gTall + 0.36 * gSecond;

    // Three lamps, one to a gravity; a section passes them on.
    gTone = neonKnob(3) + neonKeyTurn();
    vec3[4] lamp = vec3[4](vec3(1.0, 0.50, 0.10), vec3(0.05, 0.85, 0.95), vec3(0.98, 0.12, 0.45), vec3(0.35, 0.95, 0.35));
    for (int i = 0; i < 3; i++) {
        vec3 c = lamp[int(mod(float(i) + sec, 4.0))];
        c = neonPal(c, 0.33 * float(i) + gTone + 0.21 * sec);
        // Lamps, not paint: whatever palette tints them stays a full colour.
        gDown[i] = max(mix(vec3(dot(c, vec3(0.299, 0.587, 0.114))), c, 1.55), 0.0);
    }

    // The eye goes along beside a column of towns, slowly round it, and looks in and ahead.
    vec3 ro;
    float about = uTime * NC_RATE(142) + 0.9;
    float tall_ = 1.0 - clamp(uSceneView.x, 0.45, 1.0);
    float off = (0.5 * NC_L + 0.2 * sin(uTime * NC_RATE(500)) - 0.4 * uCamDolly) / pow(pow(abs(cos(about)), 6.0) + pow(abs(sin(about)), 6.0), 1.0 / 6.0);
    vec3 side = vec3(cos(about), sin(about), 0.0);
    ro = side * off + vec3(clamp(uCamPos.xy, -1.5, 1.5) * 0.3, mod(uCamPos.z, 1024.0));
    // The view leans toward the column; its own up is the way out, so every wall is a floor in turn.
    vec3 fw = normalize(vec3(-side.xy * (0.50 - 0.06 * tall_), 1.0));
    vec3 rt = normalize(cross(side, fw));
    mat3 m = mat3(rt, cross(fw, rt), fw);
    vec3 rd = normalize(m * (uCamBasis * vec3(uv, uCamFocal)));
    gEye = ro;

    float px = 2.0 / (uResolution.y * max(uCamFocal, 0.2));
    float t = 0.5;
    float d = 1.0;
    bool hit = false;
    float steps = min(uSteps * 1.1, float(NC_STEPS));
    for (int i = 0; i < NC_STEPS; i++) {
        if (float(i) >= steps) break;
        d = map(ro + rd * t);
        if (d < 0.0009 * t + 0.0004) {
            hit = true;
            break;
        }
        t += d;
        if (t > NC_FAR) break;
    }
    // Out of steps among the towers: their dark mass, not a surface.
    bool lost = !hit && t < NC_FAR && d < 0.03 * t;
    hit = hit || lost;
    vec3 back = sky(rd);
    vec3 col = back;
    if (hit) {
        vec3 p = ro + rd * t;
        map(p);
        int what = gWhat;
        int axis = gAxis;
        vec3 q = gQ;
        vec3 h = gH;
        vec2 ring = gRing;
        vec3 cell = gCell;
        float e = 0.0009 * t + 0.0006;
        vec3 n = vec3(0.0);
        for (int i = min(int(uLife), 0); i < 4; i++) {
            vec3 k = 0.5773 * (2.0 * vec3(float(((i + 3) >> 1) & 1), float((i >> 1) & 1), float(i & 1)) - 1.0);
            n += k * map(p + k * e);
        }
        n = normalize(n);
        float tp = t * px;
        float far_ = smoothstep(0.015, 0.06, tp);
        vec3 lampCol = gDown[axis];
        vec3 lamp2 = gDown[(axis + 1) % 3];
        float fres = pow(1.0 - max(dot(n, -rd), 0.0), 4.0);
        float id = dot(cell, vec3(5.0, 3.0, 7.0));
        float note = sndChroma(mod(id, 12.0));
        float glow = neonGlow();
        // The town's heart, and how much of it gets out.
        vec3 heartCol = mix(vec3(1.0, 0.82, 0.55), lampCol, 0.25);
        float heat = (0.35 + 0.9 * note) * (0.25 + 1.6 * smoothstep(0.05, 0.6, gGap)) * glow;
        // This point in its town, with the twist taken off.
        vec3 w = p;
        w.xy *= turn(gTwist * (p.z - gEye.z));
        w -= floor(w / NC_L + 0.5) * NC_L;
        if (what == 2) {
            col = heartCol * (1.3 + 1.2 * note) * glow;
        } else if (what == 1) {
            // An avenue: dark steel, a bright rail down each side, and the traffic.
            float along = q.y;
            float mid = min(abs(q.x), abs(q.z));
            float rail = 1.0 - smoothstep(0.012, 0.012 + 1.5 * tp, mid);
            float run = fract(along * 0.5 + (mod(cell.x + cell.y + cell.z, 2.0) < 0.5 ? 1.0 : -1.0) * 3.0 * gFlow + 0.3 * float(axis));
            float cars = smoothstep(0.86, 0.90, run) * (1.0 - smoothstep(0.985, 1.0, run)) + 0.6 * smoothstep(0.42, 0.44, run) * (1.0 - smoothstep(0.50, 0.52, run));
            float spark = SND_HAT_ENV * step(0.90, hash3(vec3(floor(along * 8.0), id, floor(SND_ONSET_COUNT))));
            col = lampCol * 0.05 + 0.25 * fres * back + 0.03 * vec3(0.4, 0.5, 0.9);
            col += mix(rail, 0.12, far_) * (lampCol * (0.35 + 0.25 * mids) + (mix(lamp2, vec3(1.0), 0.45) * cars * (1.6 + sndLevel(SND_TREBLE_ATT)) + vec3(1.0) * spark * 1.5)) * glow;
        } else {
            float y = q.y + h.y;            // up from the street
            float tall = 2.0 * h.y;
            float top = smoothstep(0.5, 0.8, h.y > 0.0 ? 1.0 - smoothstep(0.0, 0.012 + tp, h.y - q.y) : 0.0);
            float band = bandOf(ring.x);
            vec3 glass = mix(vec3(0.020, 0.024, 0.070), lampCol * 0.10, 0.45);
            col = glass * (0.6 + 0.8 * max(dot(n, normalize(vec3(0.4, 0.7, -0.6))), 0.0));
            col += fres * (0.25 * lampCol + 0.6 * back);
            if (h.y > 0.0) {
                float ex = h.x - abs(q.x);
                float ez = h.z - abs(q.z);
                float et = h.y - q.y;
                float second = max(min(ex, ez), min(max(ex, ez), et));
                float line = lost ? 0.0 : 1.0 - smoothstep(0.006, 0.006 + 1.4 * tp, second);
                float fade = 1.0 - 0.8 * far_;
                if (et > 0.004 + tp * 0.3) {
                    // Windows: floors light from the street up as the band rises; a snare turns a whole front white.
                    float acr = ex < ez ? q.z : q.x;
                    vec2 wq = vec2(acr * 26.0, y * 30.0) * gWin;
                    vec2 wi = floor(wq);
                    vec2 wf = abs(fract(wq) - 0.5);
                    float aw = 26.0 * tp * gWin;
                    float pane = (1.0 - smoothstep(0.30 - aw, 0.30 + aw, wf.x)) * (1.0 - smoothstep(0.26 - aw, 0.26 + aw, wf.y));
                    pane = mix(pane, 0.30, smoothstep(0.35, 1.0, aw));
                    float r = hash3(vec3(wi, ring.x * 7.0 + ring.y + 11.0 * float(axis)));
                    float level = y / max(1.0 * gTall, 0.01);
                    float lit = step(level, 0.10 + 1.1 * band) * step(r, 0.80) + step(r, 0.16);
                    float dist = length(p - gEye);
                    float front = gFrontA * exp(-0.12 * (dist - gFront) * (dist - gFront));
                    vec3 winCol = mix(lampCol, vec3(1.0, 0.92, 0.80), 0.35 + 0.35 * step(0.6, r));
                    col += pane * (winCol * min(lit, 1.0) * 0.95 + mix(lamp2, vec3(0.9, 0.97, 1.0), 0.6) * front * step(r, 0.9) * 0.75) * glow;
                } else {
                    // A roof: a garden of light, a different one to each ring.
                    vec2 g = abs(q.xz) / h.x;
                    float kind = mod(ring.x * 2.0 + ring.y + float(axis), 4.0);
                    float R = 0.24 + 0.45 * band;
                    float sh = kind < 0.5 ? length(g) - R : (kind < 1.5 ? abs(length(g) - R) - 0.09 : (kind < 2.5 ? max(min(g.x, g.y) - 0.09, max(g.x, g.y) - 0.3 - R) : abs(max(g.x, g.y) - R) - 0.08));
                    float on = 1.0 - smoothstep(0.0, 0.05 + 2.0 * tp / h.x, sh);
                    col += mix(lampCol * 0.05, lamp2 * (0.35 + 1.0 * band), on * fade) * glow;
                }
                col += line * fade * mix(lampCol, vec3(1.0), 0.08) * (0.55 + 0.9 * band) * glow;
            } else {
                // The street: a line of light down the middle of each, moving.
                vec2 g = 0.5 * NC_BLOCK / NC_LOTS - abs(q.xz);
                float lane = 1.0 - smoothstep(0.004, 0.004 + 1.2 * tp, min(g.x, g.y));
                col += lane * lamp2 * 0.55 * (1.0 - 0.7 * far_) * glow;
            }
            // The light of the heart on what stands near it.
            col += heartCol * heat * smoothstep(3.2, 0.8, sqrt(dot(w, w))) * 0.28;
        }
        col = mix(back + 0.05 * mix(gDown[1], gDown[2], 0.5) * mids, col, exp(-t * gFog));
    }
    // Hearts shining through the cracks: the glow about each town the ray goes near, before what it hits.
    if (gGap > 0.06) {
        for (int i = 0; i < 6; i++) {
            float z = (floor(ro.z / NC_L) + float(i)) * NC_L;
            vec3 c = vec3(0.0, 0.0, z) - ro;
            float a = dot(c, rd);
            if (a < 0.0 || a > t + 1.6) continue;
            float miss = dot(c, c) - a * a;
            float note = sndChroma(mod(7.0 * mod(z / NC_L, 1024.0 / NC_L), 12.0));
            col += vec3(1.0, 0.72, 0.42) * smoothstep(0.06, 0.6, gGap) * ((0.10 + 0.22 * note) * exp(-miss * 0.9) + 0.5 * exp(-miss * 9.0)) * exp(-a * gFog) * neonGlow();
        }
    }
    fragColor = vec4(neonFinish(col, 1.35), 1.0);
}

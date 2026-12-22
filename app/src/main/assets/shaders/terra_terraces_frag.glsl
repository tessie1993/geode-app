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
//#include lib_terra

// Terrain Terraces: THE ENDLESS STEPWELL. One staircase of floating neon blocks, wound round an axis and
// copied smaller and smaller into its own middle for ever. Orbs of light jump down it, a step a beat, and
// the flight never stops going in, so nobody ever arrives. Then the well turns inside out: the floor comes
// up through itself and the same steps are a spire climbing to a point, with a second spire hanging tip to
// tip above it.
//
// THE SPACE. A cone y = S * rho in log-polar cells. With K = STEPS / tau, one cell is one step of the stair:
//   u = K log(rho) + theta / tau - shift   which turn of the spiral (its whole part, the row)
//   v = STEPS (theta / tau + 1/2)          which step of the turn
// theta in u is what makes the rows one spiral and not rings: going once round lands one row further in.
// `shift` is the flight: a shift of 1 is a scale by exp(1 / K), which maps the world onto itself, so the
// zoom has no end and no reset. Inside a cell the block is measured in the cell's own straight frame (local
// radius, arc and height over the cell's size), so its top is level, not tilted with the cone: terraces.
// S > 0 is a well, 0 a disc, S < 0 a spire, and that one number is the big morph. The mirror half
// is the same field upside down, far overhead until the drop lowers it.
//
// THE BLOCKS are never one thing: a phase that runs along the stair and along time turns block into
// crystal, chalice, gate and pearl and back (blockForm), each a neighbour of the next, as in a
// metamorphosis print; the phase is the row's, so a turn of the stair is always changing into the one below.
//
// ---- audio ------------------------------------------------------------------
//
//   the beat     every orb jumps one step and lights the step it lands on; the steps behind it fade
//   kick         a wave runs up the well from the middle and throws the blocks off their places
//   snare        alternate blocks spin a quarter turn (their symmetry, so the start is seamless)
//   hats         glints on the edges
//   notes        each step of a turn is a pitch class, its inlay lit while that note sounds
//   mid          the light in the river under the blocks
//   phrases      every block moves on to its next form in the phrase's first beats
//   build up     the well deepens and its blocks come loose, rising and shrinking
//   drop         the world turns inside out into two spires, tip to tip
//   breakdown    it eases back
// Brightness follows SND_INTENSITY only.
//
// ---- macros -----------------------------------------------------------------
//
// Speed: the flight's own share and every slow phase. Complexity (uMorph) carves a second, smaller block
// out of each. Chaos (uWarp, uTurbulence, uTwist) wrings the shaft round its axis and staggers the steps.
// Energy (uIntensity) scales the jumps. Colour is terraPal() in a night palette. Space is the rig.
// Knobs: PULSE the emission, TEXTURE the block width, FLOW Chaos's share, TONE the palette, BUILD the
// height of the steps, SPACE the reach. Grow: Spawn brings the hanging spire down without a drop, Fractal
// deepens the carving, the layers widen the near or the far steps, a birth is a glass bubble.
//
// The field reads one cell only, so a step never goes further than that cell's wall and a margin smaller
// than the gap between blocks.

#define ST_MAX_STEPS 110
#define ST_FAR 34.0
/** Steps in one turn. */
#define ST_STEPS 14.0
#define ST_K (ST_STEPS / TERRA_TAU)
/** Orbs stand this many steps apart. */
#define ST_ORB_GAP 11.0

float gSlope;       // S
float gHang;        // the height the tip of the hanging spire is at; far up while there is none
float gShiftF;      // the flight's shift, fraction and whole
float gShiftI;
float gLoose;       // 0..1, how far the blocks have come loose
float gKick;
float gKickAt;      // the row the kick's wave has reached
float gSnare;
float gFormAt;      // the metamorphosis phase
float gWring;
float gWide;
float gCarve;
float gTall;
float gClock;
mat3 gLook = mat3(1.0);

/** What the last field read was looking at. */
struct Cell {
    vec3 q;         // the point in the block's frame, top of the block at y = 0
    float row;      // the row, counted with the flight
    float j;        // the step in the turn
    float n;        // the step along the whole stair, local count
    float rnd;
    float size;     // world units per cell
    float form;     // the metamorphosis phase
    float up;       // 1, or -1 in the hanging half
};
Cell gCell;
/** The distance to a real surface there; stairMap's return may be shorter, a cell's wall. */
float gSolid;

float cellRand(float row, float j) {
    return terraHash3(vec3(mod(row, 256.0), j, 7.0));
}

/** The top of a step over the cone, in cells. */
float stepTop(float iLocal, float row, float j, float rnd) {
    float wave = 0.22 * sin(TERRA_TAU * (row / 8.0 + 2.0 * j / ST_STEPS) - gClock * 0.7);
    float d = (iLocal - gKickAt) * 0.75;
    float jump = gKick * exp(-d * d) * (0.35 + 0.65 * rnd);
    return gTall * (wave + 0.28 * (rnd - 0.5)) + 0.95 * jump + gLoose * (0.15 + 0.85 * rnd) * 0.9;
}

/** One of the five forms, about its own centre: half-size about 0.4, half-height 0.5. */
float oneForm(float k, vec3 p) {
    if (k < 0.5) {
        vec3 b = abs(p) - vec3(0.33, 0.44, 0.33);
        return length(max(b, 0.0)) + min(max(b.x, max(b.y, b.z)), 0.0) - 0.06;
    }
    if (k < 1.5) {
        vec3 a = abs(p);
        return max((a.x + a.z + 0.62 * a.y - 0.5) * 0.645, max(a.x, a.z) - 0.34) - 0.03;
    }
    if (k < 2.5) {
        // The chalice: a four-lobed cup, hollow, on a waist.
        float r2 = dot(p.xz, p.xz);
        float r = sqrt(r2);
        float c4 = 1.0 - 8.0 * p.x * p.x * p.z * p.z / max(r2 * r2, 1e-6);
        float w = 0.24 + 0.16 * smoothstep(-0.35, 0.45, p.y) + 0.07 * (0.5 - 0.5 * smoothstep(-0.5, -0.3, p.y));
        float d = max(r - w * (1.0 + 0.16 * c4), abs(p.y) - 0.47);
        d = max(d, 0.3 - length(p - vec3(0.0, 0.52, 0.0)));
        return d * 0.72;
    }
    if (k < 3.5) {
        // The gate, across the stair, so the orbs' path runs through it.
        vec2 a = vec2(length(p.xy - vec2(0.0, 0.02)) - 0.32, p.z);
        return max(abs(a.x), abs(a.y) - 0.05) - 0.09;
    }
    return length(p) - 0.4;
}

float blockForm(float phase, vec3 p) {
    float k = floor(phase);
    float f = smoothstep(0.3, 0.8, phase - k);
    float d = oneForm(mod(k, 5.0), p);
    if (f > 0.0) d = mix(d, oneForm(mod(k + 1.0, 5.0), p), f);
    return d;
}

float stairMap(vec3 p) {
    float rho = max(length(p.xz), 1e-4);
    float slope = gSlope;
    float up = 1.0;
    if (slope < 0.0 && p.y > 0.5 * gHang) {
        p.y = gHang - p.y;
        up = -1.0;
    }
    float c = p.y / rho;
    float cone = 1.0 / sqrt(1.0 + slope * slope);
    float over = (c - slope) * ST_K;
    float bound = 1.0 + 0.6 * abs(slope) + 0.6 * gKick + gLoose;
    // Well over every step: the distance to the cone that holds them.
    if (over > bound + 0.4) {
        gSolid = (over - bound) * rho * cone / ST_K;
        return gSolid;
    }

    float lr = log(rho);
    float th = atan(p.z, p.x * up) / TERRA_TAU + gWring * sin(1.7 * lr + gClock * 0.4);
    th = fract(th + 0.5) - 0.5;
    float u = ST_K * lr + th - gShiftF;
    float v = ST_STEPS * (th + 0.5);
    float i = floor(u);
    float j = min(floor(v), ST_STEPS - 1.0);
    float thc = (j + 0.5) / ST_STEPS - 0.5;
    float rc = exp((i + 0.5 - thc + gShiftF) / ST_K);
    float size = rc / ST_K;
    float row = i - gShiftI;
    float rnd = cellRand(row, j);
    float top = stepTop(i, row, j, rnd);
    float rr = rho / rc;
    vec3 q = vec3((rr - 1.0) * ST_K, (p.y / rc - slope) * ST_K - top, (v - j - 0.5) * rr);

    float phase = gFormAt + row * 0.625 + 0.4 * rnd;
    vec3 b = q + vec3(0.0, 0.5, 0.0);
    // The snare's quarter turn: every form but the gate has it as a symmetry.
    float notGate = smoothstep(0.8, 1.0, abs(mod(phase, 5.0) - 3.0));
    float dir = mod(row + j, 2.0) < 0.5 ? notGate : 0.0;
    float a = dir * gSnare * 1.5707963 + gLoose * sin(gClock + 6.0 * rnd) * 0.6;
    float cs = cos(a);
    float sn = sin(a);
    b.xz = mat2(cs, -sn, sn, cs) * b.xz;
    float shrink = gWide * (1.0 - 0.22 * abs(sin(2.0 * a))) * (1.0 - 0.28 * gLoose * rnd);
    b /= shrink;
    float d = blockForm(phase, b);
    if (gCarve > 0.001) {
        // Complexity and Fractal: a smaller block cut out of every face.
        vec3 e = abs(b) - 0.21;
        float cut = max(min(max(e.x, e.y), min(max(e.y, e.z), max(e.x, e.z))), -0.5);
        d = max(d, (gCarve * notGate - 1.0) * 0.16 - cut);
    }
    d *= shrink;
    vec2 w = 0.5 - abs(vec2(u - i, v - j) - 0.5);
    float wall = min(w.x, w.y);
    gCell = Cell(q, row, j, j - ST_STEPS * i, rnd, size, phase, up);
    gSolid = d * size;
    return min(gSolid, (wall + 0.05) * size);
}

/** Where a ray first meets the river, the cone y = m rho some way under the steps; 1e4 if it never does. */
float riverHit(vec3 ro, vec3 rd, float m) {
    float mm = m * m;
    float a = rd.y * rd.y - mm * dot(rd.xz, rd.xz);
    float b = ro.y * rd.y - mm * dot(ro.xz, rd.xz);
    float c = ro.y * ro.y - mm * dot(ro.xz, ro.xz);
    float h = b * b - a * c;
    if (h < 0.0) return 1e4;
    h = sqrt(h);
    a = abs(a) < 1e-5 ? 1e-5 : a;
    vec2 t = vec2(-b - h, -b + h) / a;
    // The other nappe of the cone is no surface.
    if (t.x < 0.0 || (ro.y + rd.y * t.x) * m < 0.0) t.x = 1e4;
    if (t.y < 0.0 || (ro.y + rd.y * t.y) * m < 0.0) t.y = 1e4;
    return min(t.x, t.y);
}

vec3 stairNormal(vec3 p, float e) {
    vec2 k = vec2(1.0, -1.0);
    vec3 n = vec3(0.0);
    for (int i = min(int(uSpawn), 0); i < 4; i++) {
        vec3 s = i == 0 ? k.xyy : (i == 1 ? k.yyx : (i == 2 ? k.yxy : k.xxx));
        stairMap(p + s * e);
        n += s * gSolid;
    }
    return normalize(n);
}

/** The night palette: violet, magenta, coral, gold and a cold cyan, with the user's own ramp mixed in. */
vec3 neon(float t) {
    // Six stops round a loop, in an order that never passes through green, and where on the user's palette each
    // one sits (its nearest colour on the default ramp).
    const vec4 S[6] = vec4[6](vec4(0.34, 0.10, 1.0, 0.25), vec4(1.0, 0.08, 0.60, 0.13), vec4(1.0, 0.72, 0.18, -0.08),
                              vec4(1.0, 0.30, 0.24, 0.03), vec4(0.50, 0.16, 1.0, 0.24), vec4(0.04, 0.82, 1.0, 0.45));
    float x = fract(t) * 6.0;
    int i = min(int(x), 5);
    vec4 c = mix(S[i], S[(i + 1) % 6], smoothstep(0.0, 1.0, x - float(i)));
    return mix(c.rgb, terraPal(c.w), 0.4);
}

/** The middle of step n of the stair (local count, may be between two), `lift` cells over the cone. */
vec3 stairPoint(float n, float lift) {
    float rc = exp((1.0 - (n + 0.5) / ST_STEPS + gShiftF) / ST_K);
    float a = TERRA_TAU * ((n + 0.5) / ST_STEPS - 0.5 - gWring * sin(1.7 * log(rc) + gClock * 0.4));
    return rc * vec3(cos(a), gSlope + lift / ST_K, sin(a));
}

float topOfStep(float n) {
    float i = -floor(n / ST_STEPS);
    float j = n + ST_STEPS * i;
    float row = i - gShiftI;
    return stepTop(i, row, j, cellRand(row, j));
}

vec3 heaven(vec3 rd, float hue) {
    float h = rd.y * 0.5 + 0.5;
    vec3 c = mix(vec3(0.30, 0.05, 0.33), vec3(0.03, 0.02, 0.12), smoothstep(0.35, 0.95, h));
    c = mix(c, vec3(0.02, 0.10, 0.19), 1.0 - smoothstep(0.05, 0.45, h));
    vec2 q = rd.xy / (1.2 + abs(rd.z)) * 3.0;
    q += 0.8 * vec2(sin(q.y * 1.7 + gClock * 0.13), cos(q.x * 1.3 - gClock * 0.11));
    float f = terraNoise(q * 1.3 + 40.0);
    float veil = smoothstep(0.35, 0.95, f + 0.25 * sin(q.x * 2.0 + 5.0 * f));
    c += neon(hue + 0.5 + 0.3 * f) * veil * 0.22;
    // Round the heart (it is always dead ahead of the eye) a slow mandala: petals on a log spiral, like the stair.
    vec2 e = (rd * gLook).xy;
    float lr = log(max(length(e), 0.02));
    float a = atan(e.y, e.x);
    float bloom = abs(sin(4.0 * a + 1.6 * sin(3.2 * lr - gClock * 0.35)) * cos(5.0 * lr + 3.0 * a - gClock * 0.5));
    c += neon(hue + 0.12 * lr + 0.55) * (exp(-bloom * 14.0) * 0.55 + 0.10 * (1.0 - bloom)) * smoothstep(-3.0, -1.2, lr) * (1.0 - smoothstep(-0.6, 0.4, lr));
    c += vec3(0.8, 0.9, 1.0) * terraStars(rd, 0.012);
    return c;
}

void main() {
    vec2 uv = view();
    terraSetup();
    gClock = terraTime();
    float energy = terraEnergy();
    float drive = clamp(uSoundDrive, 0.0, 1.5);
    float swell = clamp(SND_INTENSITY * uSoundDrive, 0.0, 1.5);
    float mid = clamp(SND_MID_PRESENCE * drive * energy, 0.0, 1.2);
    float hat = clamp(SND_HAT_ENV * drive * energy, 0.0, 1.0);
    float kick = clamp(SND_KICK_ENV * drive, 0.0, 1.0);

    // ---- the pose of the world ----
    // A build carries straight into its drop: the drop's first bar starts from the build's pose, and the
    // section after it from the drop's.
    float state = floor(SND_SECTION_STATE + 0.5);
    float build = state == 3.0 ? 1.0 - gSong.drop : gSong.build;
    build = smoothstep(0.0, 0.65, build);
    float drop = max(state == 4.0 ? 1.0 - gSong.calm : gSong.drop, clamp(uSpawn, 0.0, 1.0));
    float rest = 0.42 + 0.48 * cos(gClock * 0.05 + 4.9);
    float pose = mix(mix(rest, 1.12, build), -1.45, drop);
    gSlope = pose * terraAt(gTerraIn.relief, 1.0, 0.12);
    gHang = 16.0 * (1.0 - smoothstep(0.5, 1.0, drop));

    gKick = kick * min(energy, 1.4);
    gKickAt = mix(-7.0, 3.5, 1.0 - clamp(kick / 0.65, 0.0, 1.0));
    // Saturated, so that a hit starts from a whole quarter turn, which looks like no turn at all.
    gSnare = smoothstep(0.0, 0.55, SND_SNARE_ENV) * step(0.01, drive);
    gLoose = clamp(0.85 * build + 0.25 * drop, 0.0, 1.0);
    float phrase = SND_PHRASE_INDEX + smoothstep(0.0, 0.08, SND_PHRASE_PHASE);
    gFormAt = 20.0 + gClock * 0.09 + phrase + 1.5 * build + 2.0 * drop;
    gWring = 0.03 * gTerraWarp + 0.05 * gTerraTwist + 0.05 * build;
    gWide = 1.0 + 0.12 * (gTerraWidth - 1.0);
    gCarve = clamp(gTerraGrain + uFractal, 0.0, 1.0);
    gTall = terraAt(gTerraIn.relief, 1.0, 0.5) * (1.0 + 0.3 * gTerraWarp);
    float shift = uCamTravel * 0.25 + gClock * 0.05 + uSoundTimeSped.y * 0.06;
    gShiftI = floor(shift);
    gShiftF = shift - gShiftI;

    // ---- the eye ----
    vec3 ro;
    vec3 rd;
    camFly(uv - vec2(0.0, mix(0.12, 0.3, drop)), ro, rd);
    vec2 bob = vec2(uCamPos.x, uCamPos.y) * 0.08;
    float tilt = mix(mix(0.80, 1.08, clamp(pose, 0.0, 1.0)), 0.1, smoothstep(0.1, -1.2, pose));
    tilt += 0.05 * sin(gClock * 0.17) + bob.y;
    float yaw = gClock * 0.04 + bob.x;
    float far = mix(2.0, 2.5, drop) * (1.0 - 0.18 * uCamDolly) * (1.0 - 0.1 * uFrontLayer);
    vec3 fw = -vec3(cos(tilt) * cos(yaw), sin(tilt), cos(tilt) * sin(yaw));
    ro = -fw * far;
    vec3 rt = normalize(cross(vec3(0.0, 1.0, 0.0), fw));
    mat3 look = mat3(rt, cross(fw, rt), fw);
    gLook = look;
    rd = look * rd;
    growEye(ro);

    float hue = 0.06 * gSong.bars / 8.0 + 0.35 * drop;
    vec3 sky = heaven(rd, hue);
    vec3 heart = mix(vec3(1.0, 0.72, 0.38), neon(hue + 0.1), 0.35);

    // ---- the river, met in one step, and the march over it ----
    float bed = gSlope - 1.75 / ST_K;
    if (abs(bed) < 0.01) bed = 0.01;
    float bedUp = 1.0;
    float bedT = riverHit(ro, rd, bed);
    if (gSlope < 0.0) {
        float t2 = riverHit(vec3(ro.x, gHang - ro.y, ro.z), vec3(rd.x, -rd.y, rd.z), bed);
        if (t2 < bedT) {
            bedT = t2;
            bedUp = -1.0;
        }
    }
    float end = min(bedT, ST_FAR);
    float t = 0.02;
    float hitT = -1.0;
    float last = 1.0;
    float used = 0.0;
    float pix = 1.0 / (uCamFocal * uResolution.y * 0.5);
    for (int i = 0; i < ST_MAX_STEPS; i++) {
        if (float(i) >= uSteps) break;
        used = float(i);
        float d = stairMap(ro + rd * t);
        if (gSolid < t * pix * 0.8) {
            hitT = t;
            break;
        }
        last = gSolid;
        t += max(d * 0.92, t * pix * 0.7);
        if (t > end) break;
    }
    // Out of budget beside a step: the step, if the ray was as good as on it.
    if (hitT < 0.0 && t < end && last < t * pix * 6.0) hitT = t;
    bool river = hitT < 0.0 && bedT < ST_FAR;
    if (river) hitT = bedT;

    vec3 col = sky;
    if (hitT > 0.0) {
        vec3 p = ro + rd * hitT;
        stairMap(p);
        Cell c = gCell;
        vec3 n;
        if (river) {
            vec2 out2 = p.xz / max(length(p.xz), 1e-4);
            n = normalize(vec3(-bed * out2.x, bedUp, -bed * out2.y));
            c.size = length(p.xz) / ST_K;
        } else {
            n = stairNormal(p, max(hitT * pix, 0.006 * c.size));
        }
        vec3 nu = vec3(n.x, n.y * c.up, n.z);
        float hueC = hue + c.row / 8.0 + 0.16 * c.rnd;
        vec3 tint = neon(hueC);
        vec3 other = neon(hueC + 0.42);
        vec3 cold = mix(neon(hueC + 0.72), vec3(0.22, 0.14, 0.95), 0.45);
        vec3 toHeart = -normalize(p);
        float glow = max(dot(n, toHeart), 0.0);
        float away = max(dot(n, -rd), 0.0);
        if (river) {
            // The river under the steps, running in along the spiral.
            vec2 rq = vec2(atan(p.z, p.x), ST_K * log(max(length(p.xz), 1e-4)) * 3.0);
            float flow = rq.y * 0.4 + rq.x * (6.0 / TERRA_TAU) + 0.6 * sin(3.0 * rq.x - gClock * 0.4 + 0.7 * rq.y) + gClock * 0.45;
            float line = abs(fract(flow) - 0.5) * 2.0;
            float thread = exp(-line * line * 60.0) + 0.35 * exp(-line * line * 6.0);
            col = vec3(0.035, 0.015, 0.11) + other * 0.05 + neon(hue + 0.8 + 0.04 * rq.y) * thread * (0.28 + 0.55 * mid);
            col += heart * glow * 0.15;
        } else {
            float topness = smoothstep(0.6, 0.95, nu.y);
            float depth = clamp(-c.q.y, 0.0, 1.0);
            // Sides: dark glass, lit from the heart, the colour draining down them.
            vec3 side = mix(cold * 0.75, vec3(0.05, 0.02, 0.16), smoothstep(0.0, 0.9, depth));
            // Lines of light run up the glass, one a beat.
            float band = abs(fract(depth * 1.5 - 0.25 * (SND_BEAT_COUNT + SND_BEAT_PHASE) + c.rnd) - 0.5);
            side += tint * exp(-band * band * 260.0) * 0.45;
            side += heart * glow * glow * 0.55 * (1.0 - 0.5 * depth);
            side += other * pow(1.0 - away, 3.0) * 0.6;
            side += heaven(reflect(rd, n), hue) * (0.25 + 0.75 * pow(1.0 - away, 2.0)) * 0.8;
            side += pow(max(dot(reflect(rd, n), toHeart), 0.0), 24.0) * heart * 0.8;
            // Tops: an inlay of nested outlines running inwards.
            float sq = mix(max(abs(c.q.x), abs(c.q.z)), length(c.q.xz), 0.5 + 0.5 * sin(c.form * 2.5));
            float rings = 0.5 + 0.5 * cos(TERRA_TAU * (sq * 5.0 + gClock * 0.35 + c.rnd));
            float note = sndChroma(mod(c.j * 7.0, 12.0));
            vec3 face = mix(tint, other, smoothstep(0.35, 0.65, rings));
            face = face * (0.42 + 0.4 * note + 0.25 * max(nu.y, 0.0)) + heart * glow * 0.3;
            col = mix(side, face, topness);
            // Edges: the rounded rim, where the normal belongs to no face.
            vec3 an = abs(n);
            float edge = 1.0 - smoothstep(0.80, 0.96, max(an.y, length(an.xz)));
            col += mix(tint, vec3(1.0), 0.45) * edge * (0.55 + 0.6 * hat) * gTerraEmit;
            // Pearls that are eyes: they follow the viewer, and blink one by one.
            float pearl = 1.0 - smoothstep(0.25, 0.45, abs(mod(c.form, 5.0) - 4.1));
            if (pearl > 0.0 && c.rnd > 0.45) {
                vec3 at = c.q + vec3(0.0, 0.5, 0.0);
                vec3 gaze = normalize(vec3(dot(ro - p, normalize(vec3(p.x, 0.0, p.z))), (ro.y - p.y) * c.up, dot(ro - p, normalize(vec3(-p.z, 0.0, p.x)))) + vec3(0.5 * sin(gClock * 0.9 + 9.0 * c.rnd), 0.0, 0.5 * cos(gClock * 0.7 + 5.0 * c.rnd)));
                float a = acos(clamp(dot(normalize(at), gaze), -1.0, 1.0));
                float blink = smoothstep(0.90, 0.97, abs(fract(gClock * 0.21 + c.rnd * 7.0) * 2.0 - 1.0));
                float ray = 0.5 + 0.5 * sin(a * 60.0 - gClock * 3.0);
                vec3 iris = mix(tint, other, ray) * 1.1;
                vec3 eye = mix(mix(vec3(0.96, 0.90, 0.98), tint, 0.15 + 0.7 * (1.0 - away)) * (0.45 + 0.55 * away) + heart * glow * 0.3, iris, 1.0 - smoothstep(0.60, 0.64, a));
                eye *= smoothstep(0.24, 0.29, a + 0.1 * (0.5 - hat));
                eye += smoothstep(0.985, 0.995, dot(n, normalize(vec3(-rd.x, 1.0, -rd.z))));
                col = mix(col, eye, pearl * (1.0 - blink));
            }
            // The orbs' trail: the step under an orb, and those it has left.
            float behind = mod(floor(SND_BEAT_COUNT) - ST_STEPS * gShiftI - c.n, ST_ORB_GAP);
            float lit = exp(-0.75 * (behind + SND_BEAT_PHASE)) * (c.up > 0.0 ? 1.0 : 0.5);
            col += mix(heart, vec3(1.0, 0.95, 0.85), 0.3) * lit * (0.2 + 0.8 * topness) * 0.6 * gTerraEmit;
        }
        col *= mix(1.0, terraStepAO(used), 0.5);
        // Down in the middle the steps are finer than a pixel: they are light by then.
        float fine = smoothstep(6.0, 1.5, c.size / (hitT * pix));
        col = mix(col, heart * 1.1, fine);
        float fog = 1.0 - exp(-max(hitT - 1.5, 0.0) * 0.10 / gTerraReach * (1.0 - 0.3 * uBackLayer));
        col = mix(col, sky, fog);
    } else {
        hitT = 1e4;
    }

    // ---- the orbs ----
    float beat = floor(SND_BEAT_COUNT);
    float ph = clamp(SND_BEAT_PHASE, 0.0, 1.0);
    float first = mod(beat - ST_STEPS * gShiftI, ST_ORB_GAP) - 2.0 * ST_STEPS;
    float go = smoothstep(0.0, 1.0, ph);
    for (int k = 0; k < 9; k++) {
        float n = first + ST_ORB_GAP * float(k);
        float lift = mix(topOfStep(n), topOfStep(n + 1.0), go) + 0.24 + 4.0 * ph * (1.0 - ph) * 0.9 * min(energy, 1.3);
        vec3 at = stairPoint(n + go, lift);
        float r = 0.2 * length(at.xz) / ST_K;
        float s = terraSphere(ro, rd, at, r);
        vec3 oc = mix(heart, vec3(1.0), 0.4);
        if (s > 0.0 && s < hitT) {
            vec3 m = normalize(ro + rd * s - at);
            col = oc * (0.75 + 0.35 * m.y) + neon(hue + 0.6) * pow(1.0 - max(dot(m, -rd), 0.0), 2.0);
        }
        col += oc * terraDot(ro, rd, at, 2.6 * r, hitT + r) * 0.38;
    }

    // The heart: the light everything falls towards.
    col += heart * (terraDot(ro, rd, vec3(0.0), 0.10 + 0.03 * mid, 1e4) * 0.8 + terraDot(ro, rd, vec3(0.0), 0.45, 1e4) * 0.16);

    // Life: a birth is a glass bubble with the sky in it.
    if (uLife > 0.0) {
        for (int b = 0; b < 3; b++) {
            if (!growBorn(b)) continue;
            vec3 at = look * (uBirths[2 * b].xyz * 0.5 + vec3(0.0, 0.0, 1.4));
            float s = terraSphere(ro, rd, ro + at, 0.45 * growBirthScale(uBirths[2 * b], uBirths[2 * b + 1]));
            if (s > 0.0 && s < hitT) {
                vec3 m = normalize(ro + rd * s - ro - at);
                col = mix(col, heaven(reflect(rd, m), hue + 0.3) + neon(hue + m.y * 0.4) * 0.5, 0.25 + 0.6 * pow(1.0 - abs(dot(m, rd)), 2.0));
            }
        }
    }

    col *= 0.86 + 0.18 * swell;
    col *= 0.80 + 0.20 * (1.0 - smoothstep(0.5, 2.2, length(uv)));
    fragColor = vec4(grade(col), 1.0);
}

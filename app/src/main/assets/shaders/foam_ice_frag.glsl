#version 300 es
#define VIEW_OWNS_SHAPE
/*
 * Ice: a crystal of shells within shells, hanging in a vault of frozen foam whose walls are cracking.
 *
 * Family: Weaire and Phelan's foam, the packing of two kinds of cell that clathrate ice grows in, found as the
 * nearest of eight sites and the exact wall between them. The vault is built of those cells, some broken into
 * finer ones; the cracks are the walls of finer and finer foams seen down through the ice and across the sky. The
 * crystal has the mirrors of the icosahedron: each shell is 1.6 times the next, without end, and its faces pass
 * from flat, through a ball, to a pyramid on every one.
 *
 * Music: the bass swells the crystal and opens the cells; a kick sends a flash of cracking outward from it through
 * vault and sky; the snare throws the windows wide and lights the finest cracks; hats are the glints; notes choose
 * which cells and which size of crack shine; the mids stir the cracks. In a build every bar shatters the outer
 * shell further and brings the inner ones up. At the drop the vault breaks away and the crystal, all spikes, fills
 * the sight, five-fold, open to its heart.
 *
 * Knobs: PULSE how hard the ice is struck, TEXTURE from a few great cracks to crazed ice, FLOW drift and twist,
 * TONE the hues, BUILD from smooth crystal in open air to spiked crystal in a crowded vault, SPACE size and nearness.
 */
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

#define IC_TAU 6.2831853
#define IC_STEPS 68
#define IC_LAYERS 4
#define IC_STEP 0.470004    /* log of how much larger each shell of the crystal is than the next, 1.6 */

vec3 gInk[12];
float gT;
float gPair;     // the clathrate has a cell at 0, one at 1/2, and a pair on each axis, this far off; they slide, and every cell changes its faces
float gGap;      // the clear air between two cells
float gFill;     // how much of space is frozen
float gSplit;    // how many cells are broken into finer ones
float gSize;     // cells to a unit
float gZoom;     // how far the shells of the crystal have grown
float gStar;     // 1 flat faces, -1 a pyramid on every face
float gOpen;     // how wide its windows stand
float gMelt;     // 1 when the vault has shattered away
float gTwist;
vec3 gEye;
vec3 gHeart;     // where the crystal hangs
float gBig;      // and how large it is
mat3 gPose;
float gSpin;

float gNear;     // the size of a pixel where the ray is
vec3 gWay;       // which way the ray runs, in the foam's own space, per unit of the world
vec3 gRay;       // and in the world
float gStep;     // of the last field(): how far the ray may go; more than the distance, where it only crosses a cell
float gIn;       // of the last icWalls(): how far to where the walls are gGone away on every side, and to the next cell
float gOut;
vec3 gLeg;       // of the last icCell(): the way from the cell's centre
vec3 gA, gB;     // and from the two lone cells nearest to p, for icSite()
float gName;     // of the last icFoam(): the cell's own number, 0..1
vec4 gCell;      // of the last field(): the cell's own number, its note, shell, how deep the finer cells go

mat2 icRot(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }
float icHash(vec3 p) { p = fract(p * vec3(0.1031, 0.1130, 0.0973)); p += dot(p, p.yzx + 33.33); return fract((p.x + p.y) * p.z); }

vec3 icInk(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    vec3 x = vec3(0.0, 4.0, 8.0) - fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x.x + k), 0.0), b = max(1.0 - abs(x.y + k), 0.0), c = max(1.0 - abs(x.z + k), 0.0);
    a.x += max(-x.z - 3.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}

/** Weaire and Phelan's foam, one lattice step to a unit: finds the cell p lies in, and returns its centre. */
vec3 icCell(vec3 p) {
    gA = p - floor(p + 0.5);
    gB = p - 0.5 - floor(p);
    // Of each pair the nearer one is on our side.
    vec3 g = abs(gA) - gPair, aa = gA * gA, bb = gB * gB, gg = g * g;
    float best = aa.x + aa.y + aa.z, l = bb.x + bb.y + bb.z;
    vec3 on = step(0.0, gA), side = 2.0 * on - 1.0;
    gLeg = gA;
    float at = 0.0;
    if (l < best) { best = l; gLeg = gB; at = 1.0; }
    l = gg.x + aa.y + bb.z;
    if (l < best) { best = l; gLeg = vec3(g.x * side.x, gA.y, gB.z); at = 3.0 - on.x; }
    l = bb.x + gg.y + aa.z;
    if (l < best) { best = l; gLeg = vec3(gB.x, g.y * side.y, gA.z); at = 5.0 - on.y; }
    l = aa.x + bb.y + gg.z;
    if (l < best) { best = l; gLeg = vec3(gA.x, gB.y, g.z * side.z); at = 7.0 - on.z; }
    vec3 c = p - gLeg;
    gName = icHash(floor(c + 0.01) * 3.0 + vec3(at, 5.0, 9.0));
    return c;
}

/** The way to p from the nearest copy of cell i. */
vec3 icSite(int i) {
    if (i < 2) return i == 0 ? gA : gB;
    vec3 d = i < 4 ? vec3(gA.xy, gB.z) : i < 6 ? vec3(gB.x, gA.yz) : vec3(gA.x, gB.y, gA.z);
    float u = (i & 1) == 0 ? gPair : -gPair;
    vec3 k = i < 4 ? vec3(1.0, 0.0, 0.0) : i < 6 ? vec3(0.0, 1.0, 0.0) : vec3(0.0, 0.0, 1.0);
    d -= u * k;
    return d - k * floor(d + 0.5);
}

/**
 * How far p is from the nearest wall of the cell just found. The cell is cut by planes, so for a ray that runs along `way`
 * its end is known at once (gOut), and where it is first `gap` away from every wall (gIn, beyond gOut if nowhere).
 */
float icWalls(vec3 way, float gap) {
    float wall = 9.0, best = dot(gLeg, gLeg);
    vec3 pace = 1.0 / max(abs(way), 1e-4), ahead = sign(way);
    float in_ = 0.0, far = 9.0, end = 9.0, slow = inversesqrt(dot(way, way));
    for (int i = 0; i < 8; i++) {
        vec3 d = icSite(i);
        vec3 e = gLeg - d;
        float l = dot(e, e);
        if (l < 1e-6) continue;
        l = inversesqrt(l);
        float w = (dot(d, d) - best) * 0.5 * l;
        // A little rounding, so that every edge catches the light.
        float h = max(0.016 - abs(w - wall), 0.0);
        wall = min(w, wall) - h * h * 15.0;
        float a = dot(way, e) * l;
        // When the ray has gone so far, another copy of that neighbour is the nearer one.
        vec3 f = (0.5 - d * ahead) * pace;
        float turn = min(f.x, min(f.y, f.z));
        float at = a > 1e-4 ? w / a : 9.0;
        end = min(end, at < turn ? at : turn + max(w - a * turn, 0.0) * slow);
        if (a > 1e-4) far = min(far, (w - gap) / a);
        else if (w < gap) in_ = max(in_, (gap - w) / max(-a, 1e-4));
    }
    gIn = in_ < far ? in_ : 9.0;
    gOut = end;
    return wall;
}

/** The same distance alone, where no ray runs on. */
float icWall() {
    float wall = 9.0, best = dot(gLeg, gLeg);
    for (int i = 0; i < 8; i++) {
        vec3 d = icSite(i);
        vec3 e = gLeg - d;
        float l = dot(e, e);
        if (l < 1e-6) continue;
        float w = (dot(d, d) - best) * 0.5 * inversesqrt(l);
        float h = max(0.016 - abs(w - wall), 0.0);
        wall = min(w, wall) - h * h * 15.0;
    }
    return wall;
}

/** The mirrors of the icosahedron: every direction folded into one of its hundred and twenty corners. */
const vec3 IC_MIRROR = vec3(-0.5, -0.809017, 0.309017);
const vec3 IC_FIVE = vec3(0.525731, 0.0, 0.850651);
const vec3 IC_THREE = vec3(0.0, 0.356822, 0.934172);
vec3 icFold(vec3 p) {
    for (int i = 0; i < 3; i++) {
        p = abs(p);
        p -= 2.0 * min(dot(p, IC_MIRROR), 0.0) * IC_MIRROR;
    }
    return abs(p);
}

/** How far along the ray the sphere of radius r about the crystal's heart is next crossed, from q; 99 if never. */
float icBall(vec3 q, float r) {
    float b = dot(q, gRay), c = dot(q, q) - r * r, h = b * b - c;
    if (h < 0.0 || (c > 0.0 && b > 0.0)) return 99.0;
    return c > 0.0 ? -b - sqrt(h) : -b + sqrt(h);
}

/** Distance to the ice: the vault of cells all round, and the crystal hanging in it. */
float field(vec3 p) {
    float s = 1.0, shell = 0.0, bound, cut = -9.0, frame = 9.0;
    vec3 q = p - gHeart, from = q;
    float r = length(q) + 1e-5;
    bool core = r < gBig * 1.05;
    float f = gSize;
    if (core) {
        // Shell inside shell without end, turning against each other.
        shell = floor(log(r) / IC_STEP - gZoom);
        s = exp(IC_STEP * (shell + gZoom));
        bound = min(min(icBall(from, s), icBall(from, 1.6 * s)), icBall(from, gBig * 1.05)) + 0.004 * s;
        float gone = smoothstep(0.54, 0.625, s / gBig);     // the outermost shell shatters away
        if (gone >= 1.0) {
            gStep = bound;
            return 1.0;
        }
        q = gPose * q / s;
        q.xy *= icRot((mod(shell, 2.0) < 0.5 ? 1.0 : -1.0) * gSpin);
        q = vec3(IC_FIVE.z * q.x + IC_FIVE.x * q.z, q.y, IC_FIVE.z * q.z - IC_FIVE.x * q.x);
        q = icFold(q);
        // Its faces: from the icosahedron's own, through a ball, to pyramids standing on every one of them.
        float side = dot(q, vec3(0.0, gStar * IC_THREE.y, IC_THREE.z));
        float skin = side / 1.10 - 1.0;
        float win = length(q - IC_FIVE * dot(q, IC_FIVE)) - gOpen;
        float w3 = length(q - IC_THREE * dot(q, IC_THREE)) - 0.70 * gOpen;
        float rim = min(abs(win), abs(w3));
        win = min(win, w3);
        cut = max(abs(skin) - 0.045, -win);
        frame = length(vec2(rim, skin)) - 0.032;
        cut += 0.25 * gone;
        frame += 0.25 * gone;
        f = 2.6;
        // Away from its skin the grain of the crystal does not matter yet.
        float off = min(cut, frame);
        if (off > 0.05) {
            gStep = min(off * s, bound);
            return off * s;
        }
    } else {
        q = p;
        q.xy *= icRot(gTwist * q.z);
        bound = icBall(from, gBig * 1.05) + 0.004;
        // Is anything frozen near by? If not, leap: no cell needs to be looked for.
        vec3 w = p * 1.25 + vec3(0.0, 0.0, 0.10 * gT);
        w += 0.5 * sin(w.zxy * 1.3 + 0.11 * gT);
        float ice = dot(sin(w), cos(w.yzx)) * 0.9 + 1.9 * (gFill - 0.5) + 0.05;
        vec3 e = p - gEye, way = gHeart - gEye;
        float k = clamp(dot(e, way) / dot(way, way), 0.0, 1.0);
        float clear = 2.2 * (length(e - way * k) - 0.8 - 0.75 * gBig * k);
        float leap = max(-0.43 - clear + 0.75 * gMelt, (-0.43 - ice + 0.75 * gMelt) * 0.7) / 2.2 - 0.72 / f;
        if (leap > 0.06) {
            gStep = min(leap, bound);
            return leap;
        }
    }
    vec3 lift = core ? vec3(0.13, 0.21, 0.07) * shell : vec3(0.0);
    vec3 at = q * f + lift, mid = icCell(at);
    float h = fract(gName + 0.618 * shell);
    float d, fine = 0.0, far = 0.0;
    if (core) {
        d = max(cut, (0.8 * gGap - icWall()) / f);
        if (frame < d) { d = frame; fine = 3.0; }
    } else {
        // Where it is frozen, and a clear way from the eye to the crystal.
        vec3 o = mid / f;
        o.xy *= icRot(-gTwist * o.z);
        vec3 w = o * 1.25 + vec3(0.0, 0.0, 0.10 * gT);
        w += 0.5 * sin(w.zxy * 1.3 + 0.11 * gT);
        float ice = dot(sin(w), cos(w.yzx)) * 0.9 + 1.9 * (gFill - 0.5) + 0.05;
        vec3 e = o - gEye, way = gHeart - gEye;
        float k = clamp(dot(e, way) / dot(way, way), 0.0, 1.0);
        float clear = 2.2 * (length(e - way * k) - 0.8 - 0.75 * gBig * k);
        ice = min(ice, clear) - 0.75 * gMelt;
        float gap = gGap + 0.32 * (1.0 - smoothstep(-0.25, 0.30, ice + 0.35 * (h - 0.5)));
        float wall = icWalls(gWay * f, gap);
        float end = gOut;
        d = gap > 0.30 ? wall + 0.02 : gap - wall;
        // An open cell is crossed in one step; in a frozen one we go to its face, or past it.
        far = gap > 0.30 ? end : min(gIn, end);
        if (h < gSplit && gap <= 0.30 && gNear * f < 0.007) {
            // This one has broken into cells of its own.
            vec3 q2 = q * f * 2.6 + 3.0 * h;
            icCell(q2);
            float h2 = gName;
            float in_ = 0.02 + 0.30 * step(h2, 0.40);
            float w2 = icWalls(gWay * f * 2.6, in_);
            d = min(max(d, (in_ > 0.28 ? w2 + 0.01 : in_ - w2) / 2.6), wall + 0.02);
            far = min(max(gap - wall > 0.0 ? far : 0.0, in_ > 0.28 ? gOut : min(gIn, gOut)), end);
            fine = 1.0 + h2;
        }
        d /= f;
        far = 0.97 * far + 0.002;
    }
    gCell = vec4(h, floor(h * 11.99), core ? shell : 1e3, fine);
    d *= s;
    gStep = min(max(d, far), max(bound, 0.5 * gNear));
    return d;
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = uKnob[0], k1 = uKnob[1], k2 = uKnob[2], k3 = uKnob[3], k4 = uKnob[4], k5 = uKnob[5];
    float live = 1.0 - neonQuiet();
    float pulse = 2.0 * k0;
    float kick = min(neonKick(), 1.0) * live;
    float snare = sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)) * live;
    float hat = max(neonSparkle(), 0.6 * sndLevel(SND_TREBLE_ATT) - 0.2) * live;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2);
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2);
    float state = floor(SND_SECTION_STATE + 0.5);
    float phase = clamp(SND_BAR_PHASE, 0.0, 1.0);
    float bars = SND_SECTION_BARS + phase;
    float sec = floor(SND_SECTION_ID + 0.5);
    float into = smoothstep(0.0, 0.42, phase);
    float climb = SND_CLIMB;
    float drop = SND_IN_DROP;

    gT = uSoundTimeSped.x * 0.6 + uSoundTimeSped.y * 0.6;
    float tone = 0.7 * (k3 - 0.5) + 0.47 + 0.05 * sin(0.11 * gT) + 0.07 * mod(sec, 3.0);
    for (int i = 0; i < 12; i++) {
        float t = float(i) / 12.0 + tone;
        vec3 c = 0.5 + 0.5 * cos(IC_TAU * (t - vec3(0.04, 0.26, 0.55)));
        gInk[i] = neonPal(c * c * 1.35, t);
    }
    float u = 0.25 + 0.05 * sin(0.21 * gT) + 0.07 * neonForm();
    gPair = u;
    gGap = 0.022 + 0.035 * bass * k0 + 0.03 * snare * k0 + 0.01 * climb;
    gFill = -0.12 + 0.90 * k4 + 0.02 * climb + 0.1 * uSpawn;
    gSplit = 0.04 + 0.80 * k1 + 0.05 * min(climb, 6.0) + 0.2 * uFractal;
    gSize = 0.95 * exp2(1.8 * (0.5 - k5));
    gMelt = 0.9 * smoothstep(0.0, 0.7, drop);
    gStar = clamp(mix(cos(0.37 * gT + SND_SECTION_GLIDE), -1.0, drop) + 2.2 * (0.5 - k4), -1.35, 1.0);
    gOpen = 0.42 + 0.02 * sin(0.29 * gT) + 0.03 * (bass - 0.6) * pulse + 0.03 * snare * pulse;
    gZoom = 0.10 * gT + 0.5 * climb;
    gSpin = 0.17 * gT + 0.4 * neonForm();
    gTwist = 0.25 * neonFlow() + 0.35 * (k2 - 0.5) + 0.06 * sin(0.13 * gT);

    float narrow = clamp(uSceneView.x, 0.45, 1.0);
    float go = 0.30 * gT * (0.6 + 0.8 * k2) + climb * 0.4;
    vec3 ro = vec3(0.7 * sin(0.31 * go), 0.5 * sin(0.43 * go + 1.0), go + 5.0 * SND_SECTION_GLIDE);
    vec3 fw = normalize(vec3(0.75 * sin(0.21 * gT + SND_SECTION_GLIDE), 0.45 * sin(0.17 * gT), 1.0));
    gEye = ro;
    vec3 sd = normalize(cross(fw, vec3(0.1, 1.0, 0.05)));
    vec3 rd = normalize(mat3(sd, cross(sd, fw), fw) * (uCamBasis * vec3(icRot(0.3 * sin(0.15 * gT)) * uv, 1.05)));

    // The crystal hangs ahead, never quite in the middle; at the drop it has grown until it fills the sight.
    float grown = clamp(0.07 * climb, 0.0, 0.32);
    gBig = mix(1.20 + 0.85 * k5 + grown + 0.16 * (bass - 0.6) * pulse, 2.75 + 0.35 * k5 + 0.2 * (bass - 0.6) * pulse, drop);
    gZoom += log(gBig) / IC_STEP;
    vec2 off = vec2(0.36 * narrow * sin(0.37 * gT + 0.5), 0.30 * cos(0.29 * gT)) * (1.0 - 0.8 * drop);
    gHeart = ro + (fw + sd * off.x + cross(sd, fw) * off.y) * mix(2.5, 3.5, drop) / mix(narrow, 1.0, 0.5);
    vec3 eyeward = normalize(ro - gHeart);
    vec3 ex = normalize(cross(vec3(0.1, 1.0, 0.05), eyeward));
    gPose = transpose(mat3(ex, cross(eyeward, ex), eyeward));
    vec2 lean = vec2(0.15 * sin(0.23 * gT), 0.13 * cos(0.19 * gT)) * (1.0 - 0.4 * drop);
    float cx = cos(lean.x), sx = sin(lean.x), cy = cos(lean.y), sy = sin(lean.y);
    gPose = mat3(cx, 0.0, -sx, 0.0, 1.0, 0.0, sx, 0.0, cx) * mat3(1.0, 0.0, 0.0, 0.0, cy, sy, 0.0, -sy, cy) * gPose;

    float px = 1.0 / (uResolution.y * 1.05);
    float t = 0.05, d = 0.0, rim = 0.0;
    vec3 n = vec3(0.0), hit = vec3(0.0);
    vec4 cell = vec4(0.0);
    int tap = -1;
    int most = int(min(uSteps, float(IC_STEPS)));
    for (int i = 0; i < IC_STEPS + 4; i++) {
        vec3 e = tap < 0 ? vec3(0.0) : 0.5773 * (2.0 * vec3(float(((tap + 3) >> 1) & 1), float((tap >> 1) & 1), float(tap & 1)) - 1.0);
        gNear = px * t;
        if (tap < 0) {
            gRay = rd;
            // The ray as the twisted foam sees it.
            vec3 x = ro + rd * t;
            float a = gTwist * x.z;
            gWay.z = rd.z;
            vec2 y = x.xy * icRot(a);
            gWay.xy = rd.xy * icRot(a) + gTwist * rd.z * vec2(-y.y, y.x);
        }
        d = field(tap < 0 ? ro + rd * t : hit + e * max(px * t, 1e-3));
        if (tap >= 0) {
            n += e * d;
            if (++tap > 3) break;
            continue;
        }
        if (d < 1.2 * px * t) { hit = ro + rd * t; cell = gCell; tap = 0; continue; }
        t += gStep * 0.95;
        if (t > 6.4 || i > most) break;
    }
    bool on = tap > 3;
    float note = sndChroma(cell.y);
    bool core = on && cell.z < 900.0;
    float hue = core ? 0.08 * sin(6.0 * cell.x) + 0.17 * cell.z + 0.10 : 0.10 * sin(6.0 * cell.x);
    vec3 col = vec3(0.0);
    vec3 key = normalize(vec3(-0.45, 0.8, -0.35));
    float ndv = 1.0, fr = 0.0;
    vec3 look = rd, air = rd * 2.2 + vec3(0.03, 0.02, 0.05) * gT, from = air;
    float fog = on ? exp(-0.075 * t * t * (core ? 0.2 : 1.0)) : 0.0;
    float scale = 1.0, span = 0.0;
    if (on) {
        n = normalize(n + 1e-6);
        ndv = clamp(dot(n, -rd), 0.0, 1.0);
        fr = pow(1.0 - ndv, 4.0);
        look = refract(rd, n, 0.75);
        from = hit;
        scale = gSize * 2.2;
        if (core) scale = 4.0 * exp(-IC_STEP * (cell.z + gZoom));
        span = 0.10 / scale;
        vec3 r = reflect(rd, n);
        float lam = 0.5 + 0.5 * dot(n, key);
        float sp = pow(max(dot(r, key), 0.0), 50.0) + 0.5 * pow(max(dot(r, normalize(vec3(0.7, -0.1, -0.5))), 0.0), 30.0);
        float aur = 0.5 + 0.5 * sin(4.0 * r.x + 3.0 * sin(3.0 * r.y + 0.3 * gT) + 2.0 * r.z);
        col = icInk(hue) * (0.03 + 0.22 * lam * lam) + icInk(hue + 0.35 * aur) * (0.10 + 0.9 * fr) * aur * aur;
        col += sp * (0.5 + 0.9 * hat) + icInk(hue + 0.45) * note * 0.12;
        if (core && cell.w > 2.5) col = icInk(hue + 0.40) * (0.35 + 0.9 * lam * lam + 0.6 * note) + 1.3 * sp + 0.6 * fr;
    }
    col *= fog;
    // The cracks: walls of finer and finer foams, seen one behind another down through the ice; or far off, over the whole sky.
    float wave = mix(1.0 + 2.0 * length(uv), 0.8 * length(hit - gHeart), smoothstep(0.0, 0.35, fog)) - 5.0 * (1.0 - kick);
    wave = exp(-2.0 * wave * wave) * smoothstep(0.02, 0.3, kick) * pulse;
    float stir = 0.10 + 0.25 * k2 + 0.12 * mids + 0.3 * neonChaos();
    for (int i = 0; i < IC_LAYERS; i++) {
        float f = float(i);
        // Far ice fades into the sky: one size of crack after another is the sky's.
        bool sky = !on || fog < 0.30 + 0.12 * f;
        float size = (sky ? 1.0 : scale) * exp2(f * (0.25 + 1.1 * k1));
        vec3 q = (sky ? air : from + look * span * f) * size;
        q += stir * sin(q.yzx * 1.7 + f + 0.15 * gT) + 0.5 * stir * sin(q.zxy * 4.1);
        q = q * 0.7 + f * 0.37;
        icCell(q);
        float wall = icWall();
        float p = 1.6 * px * (sky ? 2.2 : t) * size / max(sky ? 1.0 : ndv, 0.25);
        float w = 0.004 + 0.003 * f;
        float line = (1.0 - smoothstep(w, w + 1.3 * p, wall)) * smoothstep(0.35, 0.08, p) + 0.16 * exp(-wall / (6.0 * w));
        float lit = 0.18 + 0.9 * sndChroma(mod(f * 5.0 + cell.y, 12.0)) + mix(1.2, 2.0, smoothstep(0.0, 0.35, fog)) * wave + 0.6 * snare * pulse * step(3.0, f);
        float part = smoothstep(0.55, 0.15, gName);       // not every wall has cracked
        vec3 k = icInk((sky ? 0.02 : hue) + 0.07 * f + 0.03) * line * lit * (0.35 + 0.65 * part);
        col += k * (sky ? (0.40 + 0.35 * uBackLayer) * (1.0 - fog) : 0.75 * (1.0 - fr) * fog) * exp(-0.12 * f);
    }
    if (on) col *= 1.0 + 0.4 * uFrontLayer * exp(-t);
    float a = 0.5 + 0.5 * sin(3.0 * rd.x + 2.0 * sin(2.5 * rd.y + 0.3 * gT) + 2.0 * rd.z + 0.2 * gT);
    col += icInk(0.04 + 0.26 * a) * (0.04 + 0.14 * a * a * a) * (1.0 - fog);
    // The heart of the shells burns.
    vec3 to = ro - gHeart;
    float b = dot(to, rd);
    float c = sqrt(max(dot(to, to) - b * b, 0.0)) / gBig;
    if (!on || t > -b) col += icInk(0.48 + 0.05 * sin(0.2 * gT)) * (0.007 / (c * c + 0.006)) * (0.5 + 0.8 * bass * k0 + 0.8 * kick * k0);
    fragColor = vec4(neonFinish(col, 1.25), 1.0);
}

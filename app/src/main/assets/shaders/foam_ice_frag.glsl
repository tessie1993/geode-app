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
vec3 gSite[8];   // the eight cells of the clathrate; they slide, and every cell changes its faces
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
float gName;     // of the last icFoam(): the cell's own number, 0..1
vec4 gCell;      // of the last field(): the cell's own number, its note, shell, how deep the finer cells go

mat2 icRot(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }
float icHash(vec3 p) { p = fract(p * vec3(0.1031, 0.1130, 0.0973)); p += dot(p, p.yzx + 33.33); return fract((p.x + p.y) * p.z); }

vec3 icInk(float t) {
    t = fract(t) * 12.0;
    int i = int(t);
    return mix(gInk[i % 12], gInk[(i + 1) % 12], t - float(i));
}

/** Weaire and Phelan's foam at p, one lattice step to a unit. x: distance to the nearest wall, yzw: the cell's centre. */
vec4 icFoam(vec3 p) {
    vec3 v[8];
    float best = 9.0;
    int at = 0;
    for (int i = 0; i < 8; i++) {
        vec3 d = p - gSite[i];
        d -= floor(d + 0.5);
        v[i] = d;
        float l = dot(d, d);
        if (l < best) { best = l; at = i; }
    }
    float wall = 9.0;
    vec3 m = v[at];
    for (int i = 0; i < 8; i++) {
        if (i == at) continue;
        float w = (dot(v[i], v[i]) - best) / (2.0 * length(v[i] - m));
        // A little rounding, so that every edge catches the light.
        float h = max(0.016 - abs(w - wall), 0.0);
        wall = min(w, wall) - h * h * 15.0;
    }
    gName = icHash(floor(p - m - gSite[at] + 0.5) * 3.0 + vec3(float(at), 5.0, 9.0));
    return vec4(wall, p - m);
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

/** Distance to the ice: the vault of cells all round, and the crystal hanging in it. */
float field(vec3 p) {
    float s = 1.0, shell = 0.0, bound, cut = -9.0, frame = 9.0;
    vec3 q = p - gHeart;
    float r = length(q) + 1e-5;
    bool core = r < gBig * 1.05;
    float f = gSize;
    if (core) {
        // Shell inside shell without end, turning against each other.
        shell = floor(log(r) / IC_STEP - gZoom);
        s = exp(IC_STEP * (shell + gZoom));
        q = gPose * q / s;
        r /= s;
        bound = min(min(r - 1.0, 1.6 - r), gBig * 1.05 / s - r);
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
        float gone = smoothstep(0.54, 0.625, s / gBig);     // the outermost shell shatters away
        cut += 0.25 * gone;
        frame += 0.25 * gone;
        f = 2.6;
    } else {
        q = p;
        q.xy *= icRot(gTwist * q.z);
        bound = r - gBig * 1.05;
    }
    vec3 lift = core ? vec3(0.13, 0.21, 0.07) * shell : vec3(0.0);
    vec4 c = icFoam(q * f + lift);
    float h = fract(gName + 0.618 * shell);
    float d, fine = 0.0;
    if (core) {
        d = max(cut, (0.8 * gGap - c.x) / f);
        if (frame < d) { d = frame; fine = 3.0; }
    } else {
        // Where it is frozen, and a clear way from the eye to the crystal.
        vec3 o = c.yzw / f;
        o.xy *= icRot(-gTwist * o.z);
        vec3 w = o * 1.25 + vec3(0.0, 0.0, 0.10 * gT);
        w += 0.5 * sin(w.zxy * 1.3 + 0.11 * gT);
        float ice = dot(sin(w), cos(w.yzx)) * 0.9 + 1.9 * (gFill - 0.5) + 0.05;
        vec3 e = o - gEye, way = gHeart - gEye;
        float k = clamp(dot(e, way) / dot(way, way), 0.0, 1.0);
        float clear = 2.2 * (length(e - way * k) - 0.8 - 0.75 * gBig * k);
        // Far from any frozen cell the ray may leap.
        float leap = max(-0.43 - clear + 0.75 * gMelt, (-0.43 - ice + 0.75 * gMelt) * 0.7) / 2.2 - 0.72 / f;
        ice = min(ice, clear) - 0.75 * gMelt;
        float gap = gGap + 0.32 * (1.0 - smoothstep(-0.25, 0.30, ice + 0.35 * (h - 0.5)));
        d = gap > 0.30 ? c.x + 0.02 : gap - c.x;
        if (h < gSplit && gap <= 0.30 && gNear * f < 0.007) {
            // This one has broken into cells of its own.
            vec4 c2 = icFoam(q * f * 2.6 + 3.0 * h);
            float h2 = gName;
            float in_ = 0.02 + 0.30 * step(h2, 0.40);
            d = min(max(d, (in_ > 0.28 ? c2.x + 0.01 : in_ - c2.x) / 2.6), c.x + 0.02);
            fine = 1.0 + h2;
        }
        d /= f;
        if (gap > 0.30) d = max(d, 0.9 * leap);
    }
    gCell = vec4(h, floor(h * 11.99), core ? shell : 1e3, fine);
    return min(d * s, max((bound + (core ? 0.045 : 0.06)) * s, 3.0 * gNear));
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
    float climb = state == 2.0 ? SND_SECTION_BARS + into : (state == 3.0 ? 5.0 * (1.0 - smoothstep(0.0, 0.5, bars)) : 0.0);
    float drop = state == 3.0 ? smoothstep(0.0, 0.7, bars) * (1.0 - smoothstep(14.0, 18.0, bars)) : 0.0;

    gT = uSoundTimeSped.x * 0.6 + uSoundTimeSped.y * 0.6;
    float tone = 0.7 * (k3 - 0.5) + 0.47 + 0.05 * sin(0.11 * gT) + 0.07 * mod(sec, 3.0);
    for (int i = 0; i < 12; i++) {
        float t = float(i) / 12.0 + tone;
        vec3 c = 0.5 + 0.5 * cos(IC_TAU * (t - vec3(0.04, 0.26, 0.55)));
        gInk[i] = neonPal(c * c * 1.35, t);
    }
    float u = 0.25 + 0.05 * sin(0.21 * gT) + 0.07 * neonForm();
    gSite[0] = vec3(0.0);
    gSite[1] = vec3(0.5);
    gSite[2] = vec3(u, 0.0, 0.5);
    gSite[3] = vec3(1.0 - u, 0.0, 0.5);
    gSite[4] = vec3(0.5, u, 0.0);
    gSite[5] = vec3(0.5, 1.0 - u, 0.0);
    gSite[6] = vec3(0.0, 0.5, u);
    gSite[7] = vec3(0.0, 0.5, 1.0 - u);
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
        d = field(tap < 0 ? ro + rd * t : hit + e * max(px * t, 1e-3));
        if (tap >= 0) {
            n += e * d;
            if (++tap > 3) break;
            continue;
        }
        if (d < 1.2 * px * t) { hit = ro + rd * t; cell = gCell; tap = 0; continue; }
        t += d * 0.95;
        if (t > 11.0 || i > most) break;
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
        ndv = max(dot(n, -rd), 0.0);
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
    float wave = (on ? 0.8 * length(hit - gHeart) : 1.0 + 2.0 * length(uv)) - 5.0 * (1.0 - kick);
    wave = exp(-2.0 * wave * wave) * smoothstep(0.02, 0.3, kick) * pulse;
    float stir = 0.10 + 0.25 * k2 + 0.12 * mids + 0.3 * neonChaos();
    for (int i = 0; i < IC_LAYERS; i++) {
        float f = float(i);
        // Far ice fades into the sky: one size of crack after another is the sky's.
        bool sky = !on || fog < 0.30 + 0.12 * f;
        float size = (sky ? 1.0 : scale) * exp2(f * (0.25 + 1.1 * k1));
        vec3 q = (sky ? air : from + look * span * f) * size;
        q += stir * sin(q.yzx * 1.7 + f + 0.15 * gT) + 0.5 * stir * sin(q.zxy * 4.1);
        vec4 c = icFoam(q * 0.7 + f * 0.37);
        float p = 1.6 * px * (sky ? 2.2 : t) * size / max(sky ? 1.0 : ndv, 0.25);
        float w = 0.004 + 0.003 * f;
        float line = (1.0 - smoothstep(w, w + 1.3 * p, c.x)) * smoothstep(0.35, 0.08, p) + 0.16 * exp(-c.x / (6.0 * w));
        float lit = 0.18 + 0.9 * sndChroma(mod(f * 5.0 + cell.y, 12.0)) + (on ? 2.0 : 1.2) * wave + 0.6 * snare * pulse * step(3.0, f);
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

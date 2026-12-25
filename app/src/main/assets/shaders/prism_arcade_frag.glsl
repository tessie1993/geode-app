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

// Prism Arcade: a hall of crystal columns that split into columns, and those into columns, and close overhead in a fan
// vault; and the hall itself bends, until in the drop it has rolled up into a wheel.
//
// Fractal family: a fold fractal of the plan, grown by height. Every column stands in the middle of a square of the plan;
// the plan is folded by the mirrors of an eight sided star about it, moved out by one arm and folded again, three times
// over. The arms are nothing at the foot and grow with height, each a little later than the last, so one shaft becomes
// a cluster, the cluster four or eight shafts, and each of those the same again, up to the vault, where the shafts open
// and meet along the borders of their cells. Which way an arm points inside the fold makes it four branches or eight,
// and there is no step between the two. The stone is clear: the light goes on through it, bent, to what stands behind.
//
// The floor is a dark mirror, and the vault is painted on it in light, each colour focused a little higher than the last.
//
// Music: a kick runs up the shafts from foot to vault as a band of light, and swells them as it goes by; the bass is their
// girth; the snare flashes along the edges where the shafts part; the mids wind the arms of the fold; every column has its
// note and burns with it; the hats are the edges, the treble parts the colours on the floor; the pitch is how high the clear
// light stands. In the build the hall bends down on both sides, further with every bar, the splitting runs down the shafts
// toward the floor, and on the drop the two ends meet: the floor is gone, the columns are the spokes of a wheel, and the way
// goes down its axle.
//
// Morph turns the arms, Formula makes the shafts from eight sided to starred, Warp winds them, Turbulence ripples the
// faces, Spawn and Fractal bring the splitting down and out, Front layer is the girth, Back layer the height of the vault,
// Soft shadows the dark between the shafts, Escape colour how far the hue goes from shaft to shaft within shaft.
// The knobs: 0 PULSE how hard it answers; 1 TEXTURE how far the splitting goes; 2 FLOW the winding and the way through;
// 3 TONE the hues and how clear the stone is; 4 BUILD slender to stout; 5 SPACE how far the hall is bent.
//
// Cost: one loop of at most 104 looks at a plan of three folds, normals and floor paint in the same loop. Own code.

#define AR_TAU 6.2831853
#define AR_STEPS 104
#define AR_INKS 8
#define AR_CELL 2.6
#define AR_AXLE 3.3104     // half the wheel: eight cells round it

vec3 gInk[AR_INKS];
float gKick;
float gKickLit;     // its light: softer in the wheel, where every shaft is in view at once
float gKickAt;     // how high the kick has run, 0 foot to 1 vault
float gPulse;
float gBeats;
float gBars;
float gTone;

float gHigh;       // the vault's height
float gBow;        // how far the hall is bent, one over the radius
float gRound;      // the radius at which a column has its own breadth; whole cells go round once the wheel is shut
float gLean;       // and wound along its length
vec2 gArm0;
vec2 gArm1;
vec2 gArm2;
vec3 gFrom;        // how high each splitting begins
float gWind;
float gGirth;
float gStar;
float gTip;        // in the wheel the feet are cut to points: how high
float gGround;
float gNet;        // how fine it is
float gLace;       // how much tracery the faces carry
bool gFlat;        // look at the plan as it is, without the bend

// What the last look saw.
vec2 gId;
float gRise;
float gEdge;
float gTrap;
vec2 gPlan;
float gKin;       // which of two neighbour branches

mat2 turn(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 8.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0);
    a.x += max(x - 7.0, 0.0);
    a = a * a * (3.0 - 2.0 * a);
    b = b * b * (3.0 - 2.0 * b);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b;
}

/** The mirrors of a square and its diagonals: the point comes back in the wedge between them. */
vec2 fold8(vec2 q) {
    q = abs(q);
    return q.x < q.y ? q.yx : q;
}

float stone(vec3 p) {
    float squeeze = 1.0;
    if (!gFlat) {
        // The hall bent about a line under it (or over it): what is near that line is drawn together.
        float R = 1.0 / gBow;
        vec2 v = vec2(p.x, p.y - AR_AXLE + R);
        float r = length(v);
        p.x = atan(v.x, v.y) * gRound + gLean * p.z;
        p.y = r - R + AR_AXLE;
        squeeze = clamp(r / gRound, 0.02, 1.0);
    }
    float h = p.y / gHigh;
    vec2 c = floor(p.xz / AR_CELL);
    vec2 q = p.xz - AR_CELL * (c + 0.5);
    float up = clamp(h, 0.0, 1.0);
    // How far each arm has grown at this height.
    vec3 grow = clamp((up - gFrom) / vec3(0.62, 0.46, 0.34), 0.0, 1.0);
    grow = grow * (2.0 - grow);
    float bell = up * (1.0 - up);
    gKin = (q.x > 0.0 != q.y > 0.0) != (abs(q.x) > abs(q.y)) ? 1.0 : 0.0;
    q = fold8(q) - gArm0 * grow.x;
    float trap = dot(q, q);
    q = fold8(turn(gWind * bell * 4.0) * q) - gArm1 * grow.y;
    float near_ = min(trap, dot(q, q));
    q = fold8(turn(-1.7 * gWind * bell * 4.0) * q) - gArm2 * grow.z;
    q = fold8(q);
    // Stout at the foot, slender where it has split, and open at the vault.
    float foot = max(0.0, 1.0 - up * 7.0);
    float fan = max(0.0, (up - 0.76) / 0.24);
    float run = gKickAt - up;
    float r = gGirth * (1.0 - 0.55 * grow.x - 0.23 * grow.y - 0.08 * grow.z + 0.55 * foot * foot);
    r += 0.30 * fan * fan * fan + 0.014 * gKickLit * gPulse * exp(-40.0 * run * run);
    r = mix(r, r * smoothstep(gTip, gTip + 0.34, up) - 0.02 * step(up, gTip), step(0.001, gTip));
    float side = (q.x + q.y) * 0.7071068;
    float d8 = max(q.x, side);
    float d4 = mix(d8, 0.84 * q.x + 0.55 * q.y * 0.5, gStar);
    float d = (d4 - r) * mix(0.72, 0.60, up);
    d = min(d, (gHigh - p.y) * 0.8);
    gId = c;
    gRise = h;
    gEdge = min(min(abs(q.x - side), q.y), (q.x - q.y) * 0.7071);
    gTrap = near_;
    gPlan = q;
    return min(d * squeeze, p.y - gGround);
}

/** Tracery let into the faces: a lozenge net, and in every lozenge a finer one, turned. In: the place, how wide a pixel is there. */
float net(vec2 v, float wide) {
    float lit = 0.0;
    float part = 1.0;
    for (int i = 0; i < 3; i++) {
        vec2 f = abs(fract(v) - 0.5);
        float l = min(abs(f.x + f.y - 0.5) * 0.7071, 0.8 * abs(max(f.x, f.y) - 0.21));
        float w = 0.030 + wide;
        lit = max(lit, smoothstep(w, 0.35 * w, l) * part * clamp(0.05 / w, 0.0, 1.0));
        v = 2.0 * turn(0.7854) * v + 0.25;
        wide *= 2.0;
        part *= 0.62;
    }
    return lit;
}

void main() {
    vec2 uv = growBirths2(view());
    float awake = 1.0 - neonQuiet();
    float k0 = clamp(uKnob[0], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    gPulse = 2.0 * k0 * (0.4 + 1.2 * k0);
    gKick = min(neonKick(), 1.0) * awake;
    float snare = sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)) * awake;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2);
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2);
    float hats = neonSparkle() * (1.0 - 0.45 * SND_IN_DROP);
    float treb = clamp(sndLevel(SND_TREBLE_ATT), 0.0, 1.2);
    vec3 clock = uSoundTimeSped;
    float beat = clamp(SND_BEAT_PHASE, 0.0, 1.0);
    gBeats = mod(SND_BEAT_COUNT, 256.0) + beat;
    float into = clamp(SND_BAR_PHASE, 0.0, 1.0);
    into = mix(into, smoothstep(0.0, 1.0, into), 0.35);
    gBars = SND_BAR_COUNT + into;
    float climb = SND_CLIMB;
    float drop = SND_IN_DROP;
    float c0 = smoothstep(0.0, 1.0, climb), c1 = smoothstep(1.0, 2.0, climb), c2 = smoothstep(2.0, 3.0, climb), c3 = smoothstep(3.0, 4.0, climb);
    // The section glides, and here it sets out as softly as it comes to rest.
    float sect = SND_SECTION_GLIDE;
    sect = floor(sect) + smoothstep(0.0, 1.0, fract(sect));

    gTone = 0.9 * neonKnob(3) + 0.13 * sect + 0.012 * gBars + 0.18 * drop + 0.05 * SND_CHORD_HUE;
    for (int i = 0; i < AR_INKS; i++) {
        float t = float(i) / float(AR_INKS);
        vec3 own = clamp(vec3(0.50, 0.32, 0.55) + vec3(0.55, 0.42, 0.48) * cos(AR_TAU * (t + vec3(0.95, 0.42, 0.68))), 0.0, 1.0);
        own = mix(own, own * own, 0.4);
        gInk[i] = neonPal(own, t);
    }

    // The plan. The arms swing inside the fold: on a mirror there are four branches, between two of them eight.
    float swing = 0.39 + 0.39 * sin(0.50 * gBars + 1.7 * neonForm() * 1.8 + 0.35 * sect);
    float swing2 = 0.39 + 0.39 * sin(0.73 * gBars + 2.0 + 2.2 * neonForm());
    float fine = clamp(0.15 + 1.7 * uKnob[1] + 0.35 * uFractal, 0.0, 1.9);
    gArm0 = 0.80 * vec2(cos(swing), sin(swing));
    gArm1 = 0.34 * min(fine, 1.45) * vec2(cos(swing2), sin(swing2));
    gArm2 = 0.17 * smoothstep(0.35, 1.2, fine) * vec2(cos(0.785 - swing), sin(0.785 - swing));
    float low = clamp(0.45 * c1 + 0.35 * c2 + 0.6 * uSpawn, 0.0, 1.0);
    gFrom = mix(vec3(0.14, 0.40, 0.62), vec3(-0.12, 0.10, 0.36), low * (1.0 - drop)) + 0.06 * sin(0.4 * gBars) * vec3(1.0, 0.5, 0.0) + drop * vec3(0.22, 0.16, 0.08);
    gWind = (0.10 + 0.9 * k2) * (0.42 * sin(0.31 * clock.y) + 0.025 * mids) + 0.9 * neonFlow();
    gGirth = 0.25 * exp2(2.3 * neonKnob(4)) * (0.98 + 0.09 * bass * gPulse) * (1.0 + 0.5 * uFrontLayer);
    gNet = 3.2 * exp2(1.6 * neonKnob(1));
    gLace = smoothstep(0.0, 0.7, uKnob[1]);
    gStar = clamp(uFormula, 0.0, 1.0);
    gHigh = 3.7 * (1.0 + 0.25 * uBackLayer);
    gKickAt = 1.25 * (1.0 - gKick) * sqrt(1.0 - gKick);
    gKickLit = gKick * gKick * mix(0.85, 0.42, drop);

    // The bend: a hill that breathes; then every bar of the build further down; then the wheel.
    float bend = 0.045 + 0.035 * sin(0.45 * gBars) + 0.42 * neonKnob(5) + 0.045 * c0 + 0.03 * c1 + 0.03 * c2 + 0.03 * c3;
    gBow = mix(clamp(bend, 0.004, 0.24), 1.0 / AR_AXLE, smoothstep(0.0, 1.0, drop));
    gRound = mix(1.0 / gBow, AR_AXLE, smoothstep(0.25, 0.8, drop));
    gLean = drop * (0.22 + 0.16 * sin(0.35 * gBars + 1.0));
    gTip = 0.36 * drop;
    gGround = -2.0 * smoothstep(0.3, 1.0, drop);
    gFlat = false;

    // The way: down the nave, leaning from side to side round the columns, the eye rising to the vault and back.
    float go = (0.55 + 0.6 * k2) * 1.05 * clock.x + 1.1 * gBars;
    float sway = 0.42 * sin(0.47 * go * 0.5) * (1.0 - drop);
    vec3 ro = vec3(sway, mix(1.05 + 0.40 * sin(0.8 * gBars), 0.0, drop), go);
    ro.xy += drop * 0.22 * vec2(sin(0.6 * gBars), cos(0.7 * gBars));
    float yaw = 0.42 * sin(0.61 * gBars + 0.5) * (1.0 - 0.75 * drop) + 0.2 * cos(0.235 * go) * (1.0 - drop);
    float pitch = mix(0.27 + 0.34 * sin(1.5 * gBars - 2.9), 0.10 * sin(0.8 * gBars), drop);
    float roll = -0.22 * cos(0.235 * go) * (1.0 - drop) + drop * 0.24 * gBars;
    vec3 fw = vec3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch));
    vec3 rt = normalize(cross(vec3(0.0, 1.0, 0.0), fw));
    vec3 up = cross(fw, rt);
    float focal = uCamFocal * mix(0.62, 0.60, drop) * exp2(-0.6 * neonKnob(5)) * (1.0 + 0.15 * uCamDolly);
    vec3 look = uCamBasis * vec3(turn(roll) * uv, focal);
    vec3 rd = normalize(mat3(rt, up, fw) * look);
    float px = 2.0 / (uResolution.y * focal);
    float high = mix(0.5, clamp(SND_PITCH_HEIGHT, 0.0, 1.0), clamp(SND_PITCH_CONFIDENCE, 0.0, 1.0));
    vec3 lamp = normalize(vec3(0.5, 0.35 + 0.8 * high, 0.6));

    int most = int(clamp(uSteps * 1.08, 48.0, float(AR_STEPS)));
    vec3 col = vec3(0.0);
    vec3 thr = vec3(1.0);
    float t = 0.05, gone = 0.0, inside = 1.0;
    int mode = 0, tap = 0, met = 0;
    vec3 n = vec3(0.0), at = ro, paint = vec3(0.0), a = vec3(0.0);
    vec4 seen = vec4(0.0);
    vec2 id = vec2(0.0);
    float clear_ = clamp(0.55 + 0.7 * neonKnob(3), 0.15, 0.9);
    for (int i = 0; i < AR_STEPS; i++) {
        if (i >= most) break;
        vec3 e = vec3(0.0);
        vec3 p = ro + rd * t;
        if (mode == 1) {
            e = 0.5773 * (2.0 * vec3(float(((tap + 3) >> 1) & 1), float((tap >> 1) & 1), float(tap & 1)) - 1.0);
            p = at + e * (0.7 * px * gone + 0.0006);
        } else if (mode == 2) p = vec3(at.x, gHigh * (0.60 + (0.02 + 0.05 * treb) * float(tap) + 0.07 * high), at.z);
        gFlat = mode == 2;
        float d = stone(p);
        if (mode == 0) {
            d *= inside;
            float far = gone + t;
            if (d > 0.7 * px * far + 0.0002 && far < 30.0) {
                // Light stands in the air about the shafts, most where the kick is.
                if (inside > 0.0) {
                    float run = gKickAt - gRise;
                    col += thr * ink(gTone + 0.30 * gRise + 0.1) * min(d, 0.25) * exp(-7.0 * d - 0.10 * far) * (0.16 + 0.6 * gKickLit * gPulse * exp(-30.0 * run * run)) * 0.8;
                }
                t += d + (inside < 0.0 ? 0.004 : 0.0);
                continue;
            }
            gone = far;
            at = p;
            seen = vec4(gRise, gEdge, gTrap, gRise * gHigh - gGround);
            id = gId;
            a = vec3(gPlan, gKin);
            tap = 0;
            n = vec3(0.0);
            mode = 1;
            if (far >= 30.0) break;
            if (seen.w < 0.004 + px * far) {
                // The floor: its place in the unbent plan is where the vault's light falls.
                float R = 1.0 / gBow;
                vec2 v = vec2(p.x, p.y - AR_AXLE + R);
                n = vec3(normalize(v), 0.0);
                at = vec3(atan(v.x, v.y) * gRound, 0.0, p.z);
                a = p;
                paint = vec3(0.0);
                mode = 2;
            }
            continue;
        }
        if (mode == 1) {
            n += e * d;
            if (++tap < 4) continue;
            n = unitOr(n, -rd);
            float ndv = clamp(-dot(n, rd), 0.0, 1.0);
            float fog = exp(-0.105 * gone);
            float run = gKickAt - seen.x;
            float band = exp(-46.0 * run * run) * gKickLit * gPulse;
            float note = sndChroma(mod(id.x * 5.0 + id.y * 7.0, 12.0));
            note *= note * awake;
            bool vault = seen.x > 0.985;
            float trap = sqrt(seen.z);
            float tone = gTone + 0.26 * seen.x + 0.22 * a.z * smoothstep(0.15, 0.5, seen.x) + (0.25 + 0.5 * uEscapeColor) * trap + 0.07 * mod(id.y, 3.0);
            vec3 own = ink(tone);
            float key = max(dot(n, lamp), 0.0);
            float rim = pow(1.0 - ndv, 3.0);
            // Edges: of every facet, and rings that climb the shafts.
            float w = px * gone;
            float edge = smoothstep(0.010 + 1.6 * w, 0.003 + 0.5 * w, seen.y) * clamp(0.012 / w, 0.0, 1.0);
            float ring = abs(fract(seen.x * 9.0 - 0.5 * gBeats) - 0.5) * 2.0;
            ring = smoothstep(0.90, 0.985, ring) * smoothstep(0.02, 0.10, seen.y + 0.03);
            // The colours part where the light leaves at a slant.
            vec3 r = reflect(rd, n);
            // What the faces mirror: a dark air hung with a few folded sheets of light, a rainbow along their hems.
            float sheet = 3.4 * r.y + 1.6 * sin(2.6 * r.x + 0.21 * clock.y) + 1.3 * r.z + 1.2 * a.y;
            float hem = sin(sheet);
            vec3 rain = smoothstep(vec3(0.60, 0.68, 0.76), vec3(0.90, 0.95, 1.0), vec3(hem));
            float dark = mix(1.0, smoothstep(-0.05, 0.75, trap * 1.4 + 0.25 * seen.x), clamp(uShadow, 0.0, 1.0));
            vec3 c = own * own * (0.03 + mix(0.62, 0.40, smoothstep(0.3, 0.8, seen.x)) * key * key + 0.14 * rim) * dark;
            c += rain * mix(vec3(1.0), ink(tone + 0.3) * 1.5, 0.6) * (0.10 + 0.55 * rim) * dark;
            c += mix(own, vec3(1.0), 0.35) * edge * (0.46 + 0.36 * hats + 0.6 * band + 0.36 * snare * gPulse * smoothstep(0.3, 0.6, seen.x));
            c += ink(tone + 0.4) * ring * (0.12 + 0.35 * mids) * dark;
            c += ink(tone + 0.12) * (band * 0.7 * (0.3 + 0.7 * ndv) + note * 0.32 * (0.4 + 0.6 * dark));
            float lace = net(vec2(gNet * a.y, gNet * gHigh * seen.x - 0.25 * clock.x + 0.5 * a.z), gNet * w) * smoothstep(0.12, 0.45, seen.x);
            c = c * (1.0 - 0.72 * lace * gLace) + ink(tone + 0.42) * lace * gLace * (0.34 + 0.28 * hats + 0.9 * band) * (0.35 + 0.65 * dark);
            if (vault) {
                // Between the fans the vault is open work: stars in a dark web.
                float star = length(a.xy);
                c = own * (0.10 + 0.8 * exp(-9.0 * star)) + ink(tone + 0.45) * smoothstep(0.75, 0.95, abs(fract(star * 11.0 - 0.25 * gBeats) - 0.5) * 2.0) * 0.7;
                c += ink(tone + 0.1) * band * 1.5;
            }
            float part = inside > 0.0 ? 1.0 : 0.45;
            col += thr * c * fog * part;
            if (++met > 3 || vault) { thr *= 0.0; break; }
            // On through the stone, bent, a little of its colour kept.
            float f = 0.05 + 0.95 * pow(1.0 - ndv, 5.0);
            thr *= mix(own * 0.9, vec3(0.92), clear_) * (1.0 - f) * mix(0.55, 0.92, clear_);
            vec3 nd = refract(rd, n, inside > 0.0 ? 1.0 / 1.22 : 1.22);
            if (dot(nd, nd) < 0.5) nd = r; else inside = -inside;
            rd = nd;
            ro = at + rd * 0.004;
            t = 0.004;
            mode = 0;
            if (max(thr.x, max(thr.y, thr.z)) < 0.05) break;
            continue;
        }
        // The floor: three looks at the vault, one colour each, and each focused a little higher.
        float line_ = exp(-26.0 * abs(d)) + 0.35 * smoothstep(0.02, -0.10, d);
        paint[tap] += line_;
        if (++tap < 3) continue;
        float fog = exp(-0.105 * gone);
        float out_ = length(a.xz - vec2(0.0, go)) - 7.2 * gKickAt;
        float wave = exp(-1.4 * out_ * out_) * gKickLit * gPulse;
        vec3 own = ink(gTone + 0.55 + 0.08 * length(at.xz - vec2(0.0, go)));
        vec3 c = paint * mix(vec3(1.0), own * 1.6, 0.45) * (0.42 + 1.4 * wave);
        c += own * own * 0.10;
        col += thr * c * fog;
        // And it is a mirror.
        float f = 0.22 + 0.7 * pow(1.0 - clamp(-dot(n, rd), 0.0, 1.0), 4.0);
        thr *= f * mix(vec3(0.9), own, 0.4);
        n = normalize(n + 0.05 * neonChaos() * vec3(sin(9.0 * a.z), 0.0, sin(9.0 * a.x)) + 0.03 * wave * vec3(1.0, 0.0, 1.0));
        ro = a + n * 0.012;
        rd = reflect(rd, n);
        t = 0.02;
        met++;
        mode = 0;
        if (max(thr.x, max(thr.y, thr.z)) < 0.06) break;
    }
    // What is far is lost in coloured air.
    float lost = 1.0 - exp(-0.105 * min(gone + (mode == 0 ? t : 0.0), 30.0));
    float air = 0.5 + 0.5 * sin(3.0 * rd.y + 2.0 * rd.x + 0.4 * clock.y);
    col += thr * mix(ink(gTone + 0.62), ink(gTone + 0.2), air) * 0.20 * lost * lost;
    if (mode == 0 && gone + t < 29.0) {
        // A ray that crept along the shafts till its looks ran out: it is close to one, so it takes its colour.
        vec3 own = ink(gTone + 0.26 * gRise + 0.22 * gKin + 0.4 * sqrt(gTrap));
        col += thr * own * own * 0.55 * exp(-0.14 * (gone + t)) * smoothstep(0.0, 0.05, gEdge);
    }
    // Deep shade stays deep and saturated; only light is light.
    float grey = dot(col, vec3(0.3, 0.5, 0.2));
    col = max(mix(vec3(grey), col, 1.12 + 0.2 * drop), 0.0);
    col = col * col * 1.6 / (col + 0.45 + 0.25 * drop);
    fragColor = vec4(neonFinish(col, 1.25), 1.0);
}

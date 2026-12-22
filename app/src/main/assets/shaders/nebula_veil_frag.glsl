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

// Nebula Veil: the Veiled One.
//
// Something sits under a veil, and the veil is all that gives it a shape. Silk is drawn over a sleeping face
// (smooth unions wide enough to be cloth), over a lamp held in two hidden hands, and over a branching crown whose
// gold tines have worn through; then it falls to the ground and runs out as a train. The folds are one fractal: a
// pleat that parts in two, and in two again, the further it runs, as real curtains do (veFold). What sleeps there
// is never settled. The face lengthens into a beast's, rounds into a mask, shuts into a bud.
//
// The silk is worked in lace, a folded and inverted plane (veLace), and through the lace you see what it is full
// of: not a body but a nebula, the same fold in space, marched a few steps behind the cloth (veInside). Two sails
// of the same silk stand behind it, a horned moon behind those, the rags of an old supernova across the sky, and
// black lace hangs near the eye like the curtains of a box.
//
// Music: kick - the lamp beats and a billow runs from the crown down to the train; snare - the head tips to the
// other side; bass - the folds deepen; mids - the lace opens; notes - carry the sleeper from one face to the next;
// hats and highs - beads flash in the lace; spectrum - the tips of the crown and the moon's thorns; build - every bar the
// silk is drawn tighter and wound further round, the lace burns through a hand higher from the hem, somebody else
// looks out, the moon waxes and the eye comes a step nearer; drop - it is thrown open: the
// sails spread, the crown branches wide and the lace burns away from the nebula; section - other silk.
// Knobs: 0 PULSE "Billow", 1 TEXTURE "Lace", 2 FLOW "Wind in the silk", 3 TONE "Bride to widow",
// 4 BUILD "Crown", 5 SPACE "Come closer".
// Complexity adds finer lace, Chaos and Warp make the silk writhe, Energy the size of the billow. Spawn brings two
// attendants up behind, Fractal branches the crown once more, Front layer parts the curtains, Back the sky.
// Cost: at most 84 steps of one head, one crown of 4 folds and one fold of cloth; lace and nebula once a pixel.

#define VE_STEPS 84
#define VE_FAR 17.0

float gT;
float gKey;
vec3 gWho;       // sleeper, beast, bud
float gTaut;     // the build: 0 loose .. 1 sucked tight
float gOpen;     // the drop: 0 .. 1 thrown open
float gKick;
float gBeat;     // where the billow is, down the cloth
float gBass;
float gMidAmt;
float gCrown;    // 0 .. 1
float gBranch;   // branching angle
float gWind;
float gLaceAmt;
float gNight;    // 0 bride .. 1 widow
float gFoldAmp;
float gClimb;    // the build, in bars
float gWring;    // how far the folds are wound round
float gFire;     // how high up the cloth the lace has burnt through
float gFloor;
float gYaw;
float gBlow;     // how far the wind carries the cloth aside
float gTines;    // fold iterations of the crown
mat2 gTip;
mat2 gTurn;
mat2 gLimb;
mat2 gLimb2;

// what the last veFigure() found
float gGold;     // 1 the crown, 0 silk
float gFoldAt;   // the fold's height there, 0 valley .. 1 ridge
float gAlong;    // the way down the cloth
float gFace;     // 1 where the cloth is drawn over the face
float gTipAt;    // how near a tine's end

float veMin(float a, float b, float k) {
    float h = max(k - abs(a - b), 0.0) / k;
    return min(a, b) - h * h * k * 0.25;
}

/** y above 0 and 0 below it, round the corner by k. */
float veUp(float y, float k) {
    return 0.5 * (y + sqrt(y * y + k * k));
}

float veEgg(vec3 p, vec3 r) {
    float k = length(p / r);
    return (k - 1.0) * min(r.x, min(r.y, r.z)) * (0.6 + 0.4 * k);
}

float veRod(vec3 p, vec3 a, vec3 b, float r) {
    vec3 ab = b - a;
    vec3 ap = p - a;
    return length(ap - ab * clamp(dot(ap, ab) / dot(ab, ab), 0.0, 1.0)) - r;
}

/**
 * The pleats at angle a, s down the cloth: 0 in a valley .. 1 on a ridge. A pleat parts in two each time s
 * doubles, and carries its next two generations on its back.
 */
float veFold(float a, float s) {
    a += (0.05 + 0.10 * gWind) * sin(3.0 * a + 1.3 * s - 0.9 * gT) + gWring * s;
    a += 0.05 * sin(5.0 * a - 2.1 * s + 0.6 * gT);
    float l = log2(1.0 + 0.9 * max(s, 0.0));
    float i = floor(l);
    float f = smoothstep(0.15, 0.85, l - i);
    float n = 4.0 * exp2(i);
    vec4 w = sqrt(0.02 + 0.98 * (0.5 + 0.5 * cos(a * n * vec4(1.0, 2.0, 4.0, 8.0))));
    float big = mix(w.x, w.y, f);
    float mid = mix(w.y, w.z, f);
    float small = mix(w.z, w.w, f);
    return 0.58 * big + 0.28 * mid + 0.14 * small;
}

/** The figure and the cloth on it. */
float veFigure(vec3 p) {
    // ---- the head, in its own turn ----
    vec3 h = p - vec3(0.0, 0.95, 0.0);
    h.xz = gTurn * h.xz;
    h.xy = gTip * h.xy;
    vec3 m = vec3(sqrt(h.x * h.x + 0.0009), h.yz);
    float beast = gWho.y;
    float bud = gWho.z;
    float face = gWho.x + beast;
    float d = veEgg(m - vec3(0.0, 0.16, -0.06), vec3(0.55, 0.60 + 0.22 * bud, 0.60));
    if (length(h - vec3(0.0, -0.1, 0.25)) < 1.75) {
        float chin = veEgg(m - vec3(0.0, -0.24 + 0.04 * beast, 0.12 + 0.10 * beast), vec3(0.37 - 0.05 * beast, 0.52, 0.42));
        d = veMin(d, chin, 0.22);
        // Brow, lids, cheek, nose and lips; the beast's grow long.
        float brow = veRod(m, vec3(0.0, 0.10, 0.56), vec3(0.34, 0.17 + 0.10 * beast, 0.38), 0.055);
        d = veMin(d, brow + 0.10 * bud, 0.10);
        float pit = length(m - vec3(0.215 + 0.05 * beast, 0.0, 0.62)) - 0.13 * face;
        d = -veMin(-d, pit, 0.12);
        float lid = length((m - vec3(0.205 + 0.05 * beast, -0.015, 0.455)) * vec3(0.85, 1.15, 1.0)) - 0.105 * face;
        d = veMin(d, lid, 0.035);
        float cheek = length(m - vec3(0.27, -0.20, 0.33)) - 0.15;
        d = veMin(d, cheek + 0.10 * bud, 0.16);
        float nose = veRod(m, vec3(0.0, 0.10, 0.53), vec3(0.0, -0.18 - 0.16 * beast, 0.66 + 0.40 * beast), 0.038 + 0.060 * beast);
        d = veMin(d, nose + 0.16 * bud, 0.07 + 0.10 * beast);
        float wing = length(m - vec3(0.055 + 0.03 * beast, -0.20 - 0.13 * beast, 0.60 + 0.42 * beast)) - 0.042;
        d = veMin(d, wing + 0.16 * bud, 0.05);
        vec3 lip = m - vec3(0.0, -0.375 - 0.10 * beast, 0.50 + 0.36 * beast);
        float lips = min(veEgg(lip - vec3(0.0, 0.028, 0.0), vec3(0.135, 0.034, 0.07)), veEgg(lip + vec3(0.0, 0.034, 0.0), vec3(0.105, 0.040, 0.07)));
        d = veMin(d, lips + 0.14 * bud, 0.035);
        // The bud: petals lapped round the head.
        float pa = atan(h.x, h.z);
        float pe = abs(sin(2.5 * pa + 2.2 * h.y)) + 0.5 * abs(sin(5.0 * pa - 3.4 * h.y));
        d -= 0.075 * bud * pe * smoothstep(-0.7, 0.1, h.y);
    }

    // ---- the crown: a limb that parts in two at every joint ----
    vec3 q = vec3(m.x - 0.20, h.y - 0.56, h.z + 0.02);
    float top = length(vec3(m.x, h.y - 1.0, h.z)) - 1.45;
    float gold = 9.0;
    float ends = 9.0;
    float tent = 9.0;
    if (gCrown > 0.01) {
        if (top < 1.2) {
            q.xy = gLimb2 * q.xy;
            float s = 1.0;
            float len = 0.70 * gCrown;
            float seed = 1.0;
            for (int i = 0; i < 6; i++) {
                float on = clamp(gTines - float(i), 0.0, 1.0);
                if (on <= 0.0) break;
                float L = len * on;
                float t = clamp(q.y / max(L, 1e-3), 0.0, 1.0);
                // The limb bows, and thins to its end.
                vec3 c = q;
                c.x -= 0.10 * L * sin(NEB_PI * t);
                c.y -= t * L;
                float rod = (length(c) - 0.055 * (1.0 - 0.42 * t)) / s;
                if (i < 2) tent = min(tent, rod);
                gold = veMin(gold, rod, 0.03 / s);
                q.y -= L;
                ends = min(ends, length(q) / s);
                // Next joint: the pair on one side, turned about the limb so that it fills space.
                q.x = abs(q.x);
                q.xy = gLimb * q.xy;
                q.xz = mat2(0.62, 0.785, -0.785, 0.62) * q.xz;
                q *= 1.42;
                s *= 1.42;
            }
            // Beads at the tips, and between the pair a hoop on a stem.
            gold = min(gold, ends - 0.026);
            vec3 o = vec3(m.x, h.y - 1.02 - 0.34 * gCrown, h.z + 0.04);
            float hoop = length(vec2(length(o.xy) - 0.17 * gCrown, o.z)) - 0.020;
            hoop = min(hoop, veRod(o, vec3(0.0, -0.17 * gCrown, 0.0), vec3(0.0, -0.55, 0.0), 0.026));
            hoop = min(hoop, length(o) - 0.055 * gCrown);
            gold = min(gold, hoop);
        } else {
            gold = top;
            tent = top;
        }
        d = veMin(d, tent - 0.02, 0.34);
    }

    // ---- shoulders, hands, lamp, and the fall of the cloth ----
    // The wind takes it below the shoulders, more the lower it hangs, in waves that run down it.
    float loose = smoothstep(0.1, -2.3, p.y);
    p.x += gBlow * loose * (0.75 + 0.30 * sin(2.6 * p.y + 2.1 * gT));
    p.z += 0.55 * gBlow * loose * sin(3.1 * p.y + 1.7 * gT);
    float ax = sqrt(p.x * p.x + 0.0025);
    // Cloth cannot turn in under what holds it up: below the shoulders, the hands and the lamp it falls straight.
    float body = veEgg(vec3(ax, veUp(p.y + 0.62, 0.25), p.z + 0.05), vec3(0.92, 0.50, 0.50));
    float arm = veRod(vec3(ax, -0.64 + veUp(p.y + 0.64, 0.40), p.z), vec3(0.72, -0.55, 0.10), vec3(0.20, -0.72, 0.72), 0.13);
    body = veMin(body, arm, 0.25);
    float lamp = length(vec3(p.x, veUp(p.y + 0.56, 0.12), p.z - 0.80)) - 0.21 * (1.0 + 0.16 * gKick);
    body = veMin(body, lamp, 0.16);
    d = veMin(d, body, 0.42);
    float r = length(p.xz);
    float drop = 0.5 * (-0.75 - p.y + sqrt((p.y + 0.75) * (p.y + 0.75) + 0.12));
    // It hangs from the back of the head past the shoulders, so there is no neck, only the fall.
    float fall = clamp((1.45 - p.y) / 2.1, 0.0, 1.0);
    float hang = length(p.xz + vec2(0.0, 0.16)) - mix(0.40, 0.92, fall * fall * (3.0 - 2.0 * fall)) - 0.30 * drop + gTaut * (0.16 * drop + 0.10 * fall);
    hang = -veMin(-hang * 0.92, 1.30 - p.y, 0.35);
    d = veMin(d, hang, 0.38);
    float floor_ = p.y - gFloor;
    d = veMin(d, floor_, 1.1);

    // ---- the folds ----
    float a = r > 1e-4 ? atan(p.x, p.z) : 0.0;
    float s = max(1.9 - p.y, 0.0) * 0.8 + 0.9 * max(r - 0.9, 0.0);
    gAlong = s;
    float front = smoothstep(0.05, 0.75, h.z / max(length(h), 0.2)) * smoothstep(-0.85, -0.45, h.y) * smoothstep(0.75, 0.45, h.y);
    gFace = front;
    float away = 1.0 - 0.93 * front;
    away *= smoothstep(0.02, 0.40, lamp) * 0.85 + 0.15;
    float f = 0.5;
    if (d < 0.6) f = veFold(a, s);
    gFoldAt = f;
    float amp = gFoldAmp * away * min(0.05 + 0.10 * s, 0.32) * (1.0 - 0.75 * gTaut);
    float wave = gKick * exp(-pow((s - gBeat) * 1.3, 2.0));
    d -= amp * (f - 0.5) + 0.16 * wave * (1.0 - 0.92 * front) * smoothstep(0.0, 0.5, s);
    // The train goes on rolling out to where the eye loses it.
    d -= 0.10 * gWind * sin(1.6 * r - 1.2 * gT + 2.0 * sin(2.0 * a)) * smoothstep(1.3, 3.0, r);

    gGold = 0.0;
    gTipAt = ends;
    if (gold < d) {
        gGold = 1.0;
        d = gold;
    }
    return d;
}

/** The figure, and Spawn's two attendants behind it. */
float veMap(vec3 p) {
    float d = 1e3;
    vec4 keep = vec4(0.0);
    float tip = 9.0;
    for (int i = min(int(uSpawn), 0); i < 2; i++) {
        if (i < 0 || (i == 1 && !(uSpawn > 0.0))) continue;
        float k = i == 0 ? 1.0 : 0.62 * min(uSpawn, 1.0) + 0.02;
        vec3 q = i == 0 ? p : vec3(abs(p.x) - mix(1.25, 2.2, clamp(uSceneView.x - 0.4, 0.0, 1.0)), p.y - gFloor, p.z + 1.3) / k + vec3(0.0, gFloor, 0.0);
        float e = veFigure(q) * k;
        if (e < d) {
            d = e;
            keep = vec4(gGold, gFoldAt, gAlong, gFace);
            tip = gTipAt;
        }
    }
    gGold = keep.x;
    gFoldAt = keep.y;
    gAlong = keep.z;
    gFace = keep.w;
    gTipAt = tip;
    return d;
}

/**
 * The lace: the plane folded over and turned inside out, over and over. x: how much thread covers u, y: a colour
 * for it, z: how near a bead. px: the size of a pixel in u.
 */
vec3 veLace(vec2 u, float px, float oct) {
    // The one constant wanders over the cloth and with the time: leaves here, wheels there, one becoming the other.
    vec2 c = vec2(0.58, 0.55) + 0.09 * vec2(sin(0.41 * u.y + 0.17 * gT), sin(0.37 * u.x + 0.23 * u.y - 0.13 * gT));
    vec2 p = 1.0 - abs(mod(u, 4.0) - 2.0);
    float dr = 1.0;
    float cover = 0.0;
    float hue = 0.0;
    float bead = 9.0;
    for (int i = 0; i < 6; i++) {
        float on = clamp(oct - float(i), 0.0, 1.0);
        if (on <= 0.0) break;
        float k = 1.0 / clamp(dot(p, p), 0.10, 1.0);
        p = abs(p) * k - c;
        dr *= k;
        float r = length(p);
        // The first threads are cords, the last hairs; one too fine for the pixel is left out, not left to shimmer.
        float wide = 0.008 + 0.024 / (1.0 + dr);
        float seen = on * smoothstep(0.55, 0.15, px * dr);
        float t = (1.0 - smoothstep(wide - px, wide + px, abs(r - 0.5) / dr)) * seen;
        if (t > cover) hue = float(i) * 0.13 + 0.1 * atan(p.y, p.x);
        cover = max(cover, t);
        bead = min(bead, (r - 0.10) / dr + 0.05 * (1.0 - seen) + (i < 1 ? 0.05 : 0.0));
    }
    return vec3(cover, hue, 1.0 - smoothstep(-px, px, bead));
}

vec3 veInk(float t) {
    return clamp(pal(t + gKey), 0.0, 1.0);
}

/** What it is full of: the fold of the lace in space, a few steps behind the cloth. */
vec3 veInside(vec3 ro, vec3 rd) {
    vec3 acc = vec3(0.0);
    vec3 off = vec3(0.0, -0.03 * gT, 0.02 * gT);
    float melt = 0.06 * sin(0.17 * gT) + 0.05 * gMidAmt;
    for (int j = 0; j < 9; j++) {
        float t = 0.05 + 0.13 * float(j);
        vec3 p = ro + rd * t;
        float lampD = length(p - vec3(0.0, -0.56, 0.75));
        p = p * 0.62 + off + vec3(0.31, 0.17, 0.43);
        p = 1.0 - abs(mod(p, 4.0) - 2.0);
        float was = 0.0;
        float a = 0.0;
        for (int i = 0; i < 7; i++) {
            p = abs(p) / clamp(dot(p, p), 0.05, 4.0) - (0.56 + melt);
            float l = length(p);
            a += abs(l - was);
            was = l;
        }
        a = a * a * a * 0.0011;
        float fade = 1.0 - float(j) / 9.0;
        acc += (veInk(0.52 - 0.085 * float(j) + 0.10 * was) * a + 0.02 * a * a) * fade;
        acc += mix(vec3(1.0, 0.72, 0.38), veInk(0.02), 0.3) * 0.030 * (1.0 + 1.8 * gKick) / (0.05 + lampD * lampD) * fade;
    }
    return acc * 0.70;
}

/** The night: rags of an old explosion, stars, a horned moon with the spectrum for its thorns. */
vec3 veSky(vec2 q) {
    q = growBackdrop2(q, 0.22);
    vec2 w = q * 0.8 + vec2(0.02 * gT, 0.0);
    float n1 = nebFbm2(w * 1.6 + 3.0, 3.0);
    w += 0.9 * vec2(n1, nebFbm2(w * 1.6 + 9.0, 2.0)) - 0.45;
    w = nebRot(0.6) * w;
    float r1 = nebRidged2(w * vec2(1.0, 2.6), 4.0);
    float r2 = nebRidged2(w * vec2(1.6, 3.4) + 7.0, 3.0);
    float where = smoothstep(0.35, 0.75, n1);
    vec3 col = mix(veInk(0.36), veInk(0.20), 0.5 + 0.9 * q.y) * vec3(0.16, 0.10, 0.20) + 0.008;
    col += veInk(0.45) * (0.10 + 0.9 * where) * pow(r1, 7.0) * 0.95;
    col += veInk(0.05) * (0.10 + 0.9 * where) * pow(r2, 6.0) * 0.75;
    col += veInk(0.24) * 0.20 * n1 * n1;
    col += nebStars(q, 9.0, 2, vec2(0.0), 0.8, 0.30, 0.5, gT) * (1.0 - 0.6 * where);
    // The moon.
    vec2 mo = q - vec2(0.05 * sin(0.21 * gT), 0.36);
    float wax = 1.0 - exp(-0.28 * gClimb) + gOpen;
    float R = 0.29 + 0.10 * wax;
    float px = 2.0 / uResolution.y;
    mo = nebRot(0.5 + 0.12 * sin(0.2 * gT)) * mo;
    float r = length(mo);
    float cut = length(mo - vec2(0.075 + 0.02 * sin(0.33 * gT) + 0.42 * wax, 0.05 + 0.16 * wax)) - R * 0.93;
    float an = atan(mo.y, mo.x);
    float side = 0.5 + 0.5 * cos(an - 3.75);
    // Thorns on the outer limb.
    float ti = an * 36.0 / NEB_TAU;
    float th = abs(fract(ti) - 0.5) * 2.0;
    float tall = (0.02 + 0.13 * sndSpectrum(0.08 + 0.7 * side)) * smoothstep(0.35, 0.9, side) * (0.6 + 0.4 * mod(floor(ti), 2.0));
    float moon = r - R - tall * pow(1.0 - th, 1.5);
    float lit = (1.0 - smoothstep(-px, px, moon)) * smoothstep(-px, px, cut);
    float mare = nebFbm2(mo * 13.0, 3.0);
    vec3 mc = mix(vec3(1.0, 0.95, 0.84), veInk(0.10), 0.25) * (0.62 + 0.55 * mare);
    // Engraved: rings that follow the horns.
    float ring = abs(fract(cut * 52.0) - 0.5);
    mc *= 0.78 + 0.22 * smoothstep(0.08, 0.16, ring);
    col = mix(col, mc, lit);
    col += mc * 0.16 * exp(-max(max(moon, -cut), 0.0) * 11.0) * (1.0 - lit);
    return col;
}

/** Silk where light goes through and round it. n the normal, v toward the eye, back how much light is behind. */
vec3 veSilk(vec3 n, vec3 v, float fold, float along, float back) {
    float nv = clamp(dot(n, v), 0.0, 1.0);
    vec3 L = normalize(vec3(0.55, 0.75, 0.35));
    vec3 K = normalize(vec3(-0.75, 0.15, 0.55));
    float dif = 0.45 + 0.55 * dot(n, L);
    dif = max(dif, 0.0);
    dif *= dif * 1.15;
    float low = max(dot(n, K), 0.0);
    // Shot silk: warp and weft are two colours, and which one shows turns with the cloth.
    float film = 0.10 * fold + 0.16 * nv + 0.05 * sin(along * 0.9);
    vec3 one = mix(mix(vec3(1.0, 0.93, 0.90), veInk(film - 0.06), 0.42), veInk(0.20 + film) * 0.16, gNight);
    vec3 two = mix(mix(vec3(0.78, 0.76, 1.0), veInk(0.24 + film), 0.60), veInk(0.40 + film) * 0.34, gNight);
    vec3 c = mix(two, one, smoothstep(0.25, 0.85, nv)) * (0.10 + 0.80 * dif);
    c += two * veInk(0.40) * 0.40 * low;
    float sheen = pow(1.0 - nv, 3.0);
    c += mix(veInk(0.46), veInk(0.10), 0.5 + 0.5 * n.x) * sheen * (0.55 + 0.55 * gNight);
    vec3 hv = normalize(L + v);
    c += (0.12 + 0.30 * gNight) * pow(max(dot(n, hv), 0.0), 26.0);
    c *= 0.35 + 0.65 * smoothstep(0.05, 0.75, fold);
    c += back * one * veInk(0.05) * 0.5;
    return c;
}

/** A patch of lace to be drawn: where, how big a pixel is there, how many generations; then what veLace said. */
struct VeWork {
    vec2 u;
    float px;
    float oct;
    vec3 is;
};

/**
 * One of the two sails of silk behind it, a fan of pleats that part as they run out: q the ray's crossing of its
 * plane, mirrored. Its silk and cover; at: how far out, the pleat's height, the hem, and the lace it wants.
 */
vec4 veSail(vec2 q, float px, out vec3 at, inout VeWork lace) {
    q -= vec2(0.30, -0.10);
    float r = length(q);
    float a = r > 1e-4 ? atan(q.y, q.x) : 0.0;
    float lo = mix(0.70 + 0.30 * sin(0.47 * gT), 0.05, gOpen) + 0.40 * gTaut + 0.06 * sin(0.5 * gT + 1.4 * r) * gWind;
    float hi = mix(1.42, 1.50, gOpen) + 0.05 * sin(0.4 * gT - 1.1 * r) * gWind;
    float f = (a - lo) / max(hi - lo, 0.05);
    float reach = (2.45 + 1.0 * gOpen - 0.5 * gTaut) * (0.74 + 0.30 * sin(NEB_PI * clamp(f * 0.8 + 0.25, 0.0, 1.0)));
    float hem = r - reach - 0.07 * abs(sin(f * 7.0 * NEB_PI)) - 0.03 * abs(sin(f * 28.0 * NEB_PI + 0.6));
    float edge = max(max(-f, f - 1.0) * (hi - lo) * r, hem);
    at = vec3(0.0);
    float cover = 1.0 - smoothstep(-px, px, edge);
    if (cover <= 0.0) return vec4(0.0);
    float w = f * NEB_TAU * 1.75 + 0.35 * sin(2.2 * r - 1.1 * gT) * (0.3 + 0.4 * gWind);
    vec2 fold = vec2(0.0);
    for (int i = min(int(uSpawn), 0); i < 2; i++) fold = vec2(veFold((w + 0.05 * float(i)) * 0.5, 1.2 + 1.6 * r), fold.x);
    float slope = (fold.x - fold.y) * 9.0;
    vec3 n = normalize(vec3(-slope * vec2(-sin(a), cos(a)), 1.0));
    float out_ = r / max(reach, 0.1);
    vec3 c = veSilk(n, vec3(0.0, 0.0, 1.0), fold.y, 2.0 + r, 0.5) * (0.55 + 0.75 * out_);
    at = vec3(out_, fold.y, smoothstep(-0.055, -0.040, hem));
    lace = VeWork(vec2(f * 4.0, r * 1.9 - 0.05 * gT), px * 2.2, 3.4 + 1.4 * gNebIn.detail, vec3(0.0));
    return vec4(c, cover);
}

/** The sail with its lace worked in and its hem of gold. */
vec4 veSailed(vec4 sail, vec3 at, vec3 lace) {
    float work = smoothstep(0.30, 0.85, at.x) * clamp(1.2 * gLaceAmt, 0.0, 1.0);
    vec3 thread = mix(vec3(1.0, 0.84, 0.55), veInk(0.12 + 0.22 * sin(7.0 * lace.y + 3.0 * at.x)), 0.55);
    vec3 c = mix(sail.rgb, thread * (0.55 + 0.45 * at.y), lace.x * work * 0.85);
    c = mix(c, vec3(1.0, 0.78, 0.40) * (0.5 + 0.5 * at.y), at.z);
    return vec4(c, sail.a * max(mix(0.90, lace.x, work * 0.75), at.z));
}

/** Black lace drawn back at either side of the eye: x its hem, y the cloth, and the lace it wants. */
vec2 veCurtain(vec2 uv, float px, inout VeWork lace) {
    float asp = uSceneView.x;
    float part = 1.0 + 0.8 * uFrontLayer + 0.6 * gOpen - 0.9 * gTaut;
    float up = uv.y + 0.25;
    float wide = (0.24 - 0.085 * part) * (0.45 + 0.9 * up * up) * min(asp, 1.2) + 0.03;
    float x = asp - abs(uv.x) + 0.015 * gWind * sin(uv.y * 5.0 + gT + uv.x);
    float edge = x - wide - 0.018 * abs(sin(uv.y * 21.0));
    if (edge > px) return vec2(0.0);
    float fold = 0.5 + 0.5 * cos(x / wide * 14.0 + 1.5 * sin(uv.y * 2.0));
    lace = VeWork(vec2(x, uv.y) * 6.0 + 1.3, px * 6.0, 4.0, vec3(0.0));
    return (1.0 - smoothstep(-px, px, edge)) * vec2(smoothstep(-0.020, -0.014, edge), 0.45 + 0.4 * fold);
}

/**
 * How far a build has climbed, in bars: each bar pushes it one up in the bar's first third and then holds, so it
 * mounts for as long as the build lasts (SND_BUILD_UP alone is full within a second), and a bar clock that is set
 * right in mid bar moves nothing.
 */
float veClimb() {
    if (abs(SND_SECTION_STATE - 2.0) > 0.5) return 0.0;
    return SND_SECTION_BARS + smoothstep(0.0, 0.34, SND_BAR_PHASE);
}

/** The eye, carried round the subject: turned by yaw, raised by pitch, drawn in by k, its gaze lifted to `at`. */
void veCarry(inout vec3 ro, inout vec3 rd, float yaw, float pitch, float k, float roll, vec3 at) {
    // The rig's own full circle is undone first.
    mat2 un = nebRot(uCamTravel * CAM_SPIN_UNIT * CAM_AROUND_GAIN);
    ro.xz = -(un * ro.xz);
    rd.xz = -(un * rd.xz);
    rd.xy = nebRot(roll) * rd.xy;
    mat2 up = nebRot(-pitch);
    ro.yz = up * ro.yz * k;
    ro.x *= k;
    rd.yz = up * rd.yz;
    mat2 round_ = nebRot(yaw);
    ro.xz = round_ * ro.xz;
    rd.xz = round_ * rd.xz;
    ro += at;
}

void main() {
    vec2 uv = view();
    NebIn in0 = nebSetup();
    NebSong m = nebSong();
    float en = nebEnergy();
    gT = nebTime();
    float x = SND_SECTION_BARS + SND_BAR_PHASE;
    float st = floor(SND_SECTION_STATE + 0.5);
    gClimb = veClimb();
    // Before the build is called there is only a tightening; then every bar adds to it.
    gTaut = gClimb > 0.0 || st == 2.0 ? 0.25 + 0.75 * (1.0 - exp(-0.42 * gClimb)) : 0.27 * m.build * m.build * (3.0 - 2.0 * m.build) * step(st, 1.5);
    float held = 0.0;
    gOpen = 0.0;
    if (st == 3.0) {
        gTaut = 0.9 * (1.0 - smoothstep(0.0, 0.25, x));
        held = 1.0 - smoothstep(0.0, 0.6, x);
        gOpen = smoothstep(0.0, 0.8, x) * (1.0 - 0.55 * smoothstep(6.0, 14.0, x));
    } else if (st > 3.5) {
        gOpen = 0.45 * (1.0 - smoothstep(0.0, 1.0, x));
    }
    gBass = clamp(1.3 * sndSpectrum(0.16), 0.0, 1.3) * en;
    float high = clamp(sndShaped(SND_HIGH), 0.0, 1.3);
    gMidAmt = clamp(sndShaped(SND_MIDDLE), 0.0, 1.3);
    gKick = m.kick * en * 2.0 * in0.pulse;
    gBeat = fract(m.beats) * 5.0 - 0.3;
    gKey = nebKeyShift(0.08) + 0.22 * (m.sect - 0.13);
    gNight = smoothstep(0.0, 1.0, in0.tone * 1.0 - 0.08 + 0.10 * gOpen);
    float chaos = nebChaos();
    gWring = 0.9 * (1.0 - exp(-0.16 * gClimb)) + 0.50 * held;
    gFire = 0.95 * gClimb + 4.75 * held;
    gFloor = -2.35 - 0.55 * gTaut;
    gWind = 0.05 + 0.7 * in0.flow + 2.6 * in0.flow * in0.flow * in0.flow + 1.2 * chaos + 0.5 * gOpen;
    gBlow = (1.35 * in0.flow * in0.flow * in0.flow + 0.5 * chaos) * (1.0 - 0.6 * gTaut) + 0.10 * gOpen;
    gFoldAmp = (0.45 + 1.1 * in0.flow) * (0.85 + 0.45 * gBass) * (1.0 + 0.5 * chaos);
    gLaceAmt = clamp(1.6 * in0.texture * (0.75 + 0.35 * gMidAmt) * (1.0 - 0.25 * gTaut) + 0.7 * gOpen * in0.texture, 0.0, 1.5);

    // ---- who sleeps ----
    float go = 0.080 * gT + 0.035 * SND_NOTE_TIME + 0.29 * gClimb + 1.45 * held;
    gWho = 0.5 + 0.5 * cos(NEB_TAU * (go - vec3(0.0, 0.36, 0.68)));
    gWho = gWho * gWho * gWho + 1e-3;
    // Thrown open, there is somebody there.
    gWho.z *= 1.0 - 0.85 * gOpen;
    gWho.x += 0.15;
    gWho /= gWho.x + gWho.y + gWho.z;
    gCrown = clamp(2.0 * in0.build, 0.0, 1.0) * (0.72 + 0.12 * gWho.y + 0.10 * gMidAmt + 0.7 * max(in0.build - 0.5, 0.0)) * (1.0 - 0.12 * gTaut + 0.22 * gOpen);
    gTines = clamp(1.5 + 4.6 * in0.build, 1.0, 5.0) + clamp(uFractal, 0.0, 1.0);
    gBranch = 0.42 + 0.22 * sin(0.23 * gT) + 0.25 * gOpen - 0.25 * gTaut + 0.15 * (in0.build - 0.5);
    gLimb = nebRot(gBranch);
    gLimb2 = nebRot(0.42 + 0.25 * gOpen - 0.22 * gTaut + 0.08 * sin(0.31 * gT));
    float tip = 0.10 * sin(0.37 * gT) + 0.26 * m.snare * en * (mod(floor(m.beats * 0.5), 2.0) < 0.5 ? 1.0 : -1.0);
    gTip = nebRot(tip);
    gTurn = nebRot(0.45 * sin(0.21 * gT) * (1.0 - 0.8 * gOpen));

    vec3 ro;
    vec3 rd;
    float near = mix(7.4, 3.3, in0.space);
    camAround(growBirths2(uv), near, CAM_SPIN_UNIT, ro, rd);
    // The eye walks to and fro before it, near and far, up and down. In a build it closes on the face, a step a bar,
    // from one side and then the other; the drop throws it back and low, to look up at the sails.
    float step_ = gTaut * (1.0 - gOpen);
    gYaw = 0.70 * sin(0.55 * gT + 0.6) * (1.0 - 0.7 * gTaut) + 0.40 * gTaut * sin(1.55 * gClimb + 1.467 * held) + 0.10 * gOpen * sin(0.4 * gT);
    float pitch = 0.10 + 0.13 * sin(0.37 * gT) - 0.20 * step_ - 0.20 * gOpen;
    float dolly = 1.0 + 0.24 * sin(0.60 * gT + 2.2) * (1.0 - gTaut) - 0.42 * step_ + 0.12 * gOpen;
    float roll = 0.05 * sin(0.29 * gT) + 0.10 * step_ * sin(1.55 * gClimb + 1.0 + 1.467 * held);
    vec3 look = vec3(0.0, 0.20 + 0.70 * max(in0.space - 0.5, 0.0) + 0.55 * step_ + 0.15 * gOpen, 0.0);
    veCarry(ro, rd, gYaw, pitch, dolly, roll, look);
    ro.y = max(ro.y, gFloor + 0.9);

    float px = 1.0 / (uCamFocal * uResolution.y);
    float t = 0.8;
    float hit = 0.0;
    float glow = 0.0;
    vec2 close = vec2(9.0, 0.0);
    // One loop with one call of the map, first to walk the ray and then, five times, to feel round where it
    // stopped: the field is long, and every further call of it would be compiled again.
    int feel = -1;
    float gold = 0.0;
    float fold = 0.0;
    float along = 0.0;
    float face = 0.0;
    float ends = 9.0;
    vec3 n = vec3(0.0);
    int steps = int(min(uSteps * 0.875, float(VE_STEPS)));
    for (int i = 0; i < VE_STEPS + 6; i++) {
        vec3 k = vec3(0.0);
        if (feel > 0) k = 0.5773 * (2.0 * vec3(float(((feel + 2) >> 1) & 1), float(((feel - 1) >> 1) & 1), float((feel - 1) & 1)) - 1.0);
        float d = veMap(ro + rd * t + k * max(0.0025, px * t));
        if (feel >= 0) {
            if (feel == 0) {
                gold = gGold;
                fold = gFoldAt;
                along = gAlong;
                face = gFace;
                ends = gTipAt;
            }
            n += k * d;
            feel++;
            if (feel > 4) break;
            continue;
        }
        glow += 0.004 / (0.01 + gTipAt * gTipAt * 14.0) * min(d, 0.2);
        if (d < px * t) {
            hit = 1.0;
            feel = 0;
            continue;
        }
        if (d < close.x * t) close = vec2(d / t, t);
        t += d * 0.62;
        if (t > VE_FAR || i >= steps) {
            // An edge just missed is still drawn, as much of it as the pixel holds.
            if (close.x > 2.0 * px) break;
            hit = 1.0 - close.x / (2.0 * px);
            t = close.y;
            feel = 0;
        }
    }
    n = normalize(n + vec3(0.0, 1e-5, 0.0));
    vec3 p = ro + rd * t;

    // ---- all the lace there is to draw, drawn in one place ----
    VeWork work[4];
    for (int i = 0; i < 4; i++) work[i] = VeWork(vec2(0.0), 1.0, 0.0, vec3(0.0));
    vec4 sail[2];
    vec3 sailAt[2];
    for (int i = min(int(uSpawn), 0); i < 2; i++) {
        if (i < 0) continue;
        // The sails' plane, leaning away to either side.
        float side = i == 0 ? 1.0 : -1.0;
        vec3 pn = normalize(vec3(-0.28 * side, 0.0, 1.0));
        float ts = (-0.75 * pn.z - dot(ro, pn)) / min(dot(rd, pn), -0.05);
        vec3 ps = ro + rd * ts;
        sail[i] = veSail(vec2(ps.x * side, ps.y), px * ts, sailAt[i], work[i]);
    }
    vec2 drape = veCurtain(uv, 2.0 / uResolution.y, work[2]);
    float ang = length(p.xz) > 1e-4 ? atan(p.x, p.z) : 0.0;
    vec2 u = vec2(ang * (12.0 / NEB_TAU), along * 1.45);
    if (hit > 0.0 && gold < 0.5) {
        // The lace lies on the cloth: round it by angle, down it by length.
        float grain = px * t * 2.3 / max(dot(n, -rd), 0.15) / clamp(length(p.xz), 0.4, 3.0);
        work[3] = VeWork(u + vec2(0.0, -0.04 * gT), grain, 3.2 + 1.2 * in0.texture + 1.6 * in0.detail + uFractal, vec3(0.0));
    }
    for (int i = min(int(uSpawn), 0); i < 4; i++) {
        if (i < 0 || work[i].oct <= 0.0) continue;
        work[i].is = veLace(work[i].u, work[i].px, work[i].oct);
    }

    // The sky turns most of the way with the eye, so that the moon keeps to its shoulder.
    vec3 far = rd;
    far.xz = nebRot(-0.80 * gYaw) * far.xz;
    vec3 col = veSky(far.xy / max(-far.z, 0.15));
    for (int i = 0; i < 2; i++) {
        vec4 c = veSailed(sail[i], sailAt[i], work[i].is);
        col = mix(col, c.rgb, c.a);
    }
    if (hit > 0.0) {
        vec3 body;
        if (gold > 0.5) {
            vec3 r = reflect(rd, n);
            float env = smoothstep(-0.3, 0.9, r.y + 0.3 * sin(5.0 * r.x + 2.0 * r.y));
            vec3 g = mix(vec3(1.0, 0.70, 0.30), veInk(0.08), 0.35);
            body = g * (0.30 + 1.0 * env * env) + vec3(1.0, 0.9, 0.7) * pow(max(dot(r, normalize(vec3(0.5, 0.8, 0.3))), 0.0), 24.0);
            float bead = 1.0 - smoothstep(0.03, 0.05, ends);
            float band = sndSpectrum(0.10 + 0.25 * abs(p.x) + 0.12 * max(p.y - 1.4, 0.0));
            body = mix(body, veInk(0.5 + 0.3 * p.x) * (0.5 + 1.8 * band) + 0.25, bead);
        } else {
            float lampD = length(p - vec3(0.0, -0.56, 0.90));
            float back = 0.35 * exp(-lampD * 1.7) * (1.0 + 2.2 * gKick);
            body = veSilk(n, -rd, mix(fold, 0.8, face), along, back);
            vec3 lace = work[3].is;
            // Where it is worked: round the brow, on the breast, in bands down the fall. The holes are the gaps in it.
            float where = 0.45 + 0.55 * sin(along * 2.3 + 0.9 * sin(ang * 3.0 + 0.4 * along) - 0.15 * gT);
            where = clamp((where + 0.4 * gOpen) * (1.0 - 0.93 * face) * (1.0 - 0.75 * smoothstep(1.3, 2.8, length(p.xz))), 0.0, 1.0);
            float open = smoothstep(0.40, 0.95, where * gLaceAmt + 0.12 * gLaceAmt);
            // In a build it burns through from the hem, a hand higher every bar, with a bright edge.
            float burn = along - 5.0 + gFire + 0.35 * sin(3.0 * ang + 2.0 * sin(5.0 * ang + gT));
            float lit = smoothstep(0.0, 0.5, burn) * (1.0 - 0.9 * face) * step(0.001, gFire) * min(2.0 * gLaceAmt, 1.0);
            where = max(where, lit);
            open = max(open, lit);
            vec3 in1 = veInside(p, normalize(rd - 0.25 * n));
            in1 /= 1.0 + 0.9 * max(dot(in1, vec3(0.3333)) - 0.55, 0.0);
            float hole = open * (1.0 - lace.x);
            // Even whole cloth is thin where it is drawn tight and seen square on.
            float thin = (0.05 + 0.18 * gNight) * (1.0 - 0.6 * face) * pow(max(dot(n, -rd), 0.0), 3.0);
            body = mix(body, in1, clamp(max(hole * 0.94, thin), 0.0, 1.0));
            vec3 thread = mix(vec3(1.0, 0.84, 0.55), veInk(0.10 + 0.20 * sin(7.0 * lace.y + along)), 0.45);
            thread *= (0.40 + 0.6 * max(dot(n, normalize(vec3(0.4, 0.8, 0.5))), 0.0)) * (0.8 + 0.8 * gNight);
            body = mix(body, thread, lace.x * smoothstep(0.02, 0.25, gLaceAmt * where) * 0.85);
            body += lace.z * open * (0.10 + 0.45 * high + 2.0 * m.hat * step(0.5, nebHash(floor(u * 2.0) + floor(m.beats * 4.0)))) * vec3(1.0, 0.95, 0.85);
            float wave = gKick * exp(-pow((along - gBeat) * 1.3, 2.0));
            body += veInk(0.02) * 0.16 * wave * fold;
            float ember = exp(-burn * burn * 160.0) * step(0.001, gFire) * (1.0 - face) * min(2.0 * gLaceAmt, 1.0);
            body = mix(body, mix(vec3(1.0, 0.72, 0.30), veInk(0.05), smoothstep(0.04, -0.10, burn)) * 0.95, 0.9 * ember);
            // The train sinks into the night.
            body *= 1.0 - 0.75 * smoothstep(3.0, 9.0, length(p.xz));
        }
        col = mix(col, body, hit * (1.0 - smoothstep(7.0, 15.0, t)));
    }
    col += veInk(0.10) * min(glow, 0.5) * 0.35;
    float thread = max(work[2].is.x * step(0.001, drape.y), drape.x);
    vec3 black = veInk(0.30) * 0.05;
    col = mix(col, col * 0.30 + black, drape.y);
    col = mix(col, black + veInk(0.12) * 0.22 * (0.4 + 0.6 * gKick), thread);
    col *= 1.0 - 0.22 * smoothstep(0.8, 2.1, length(uv));
    fragColor = vec4(grade(col), 1.0);
}

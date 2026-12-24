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
//#include lib_opal

// Opal Drop: a drop of opal about to fall, and the fire inside it.
//
// Fractal family: Markus and Lyapunov's. Take the sum that makes populations grow and crash, x -> r x (1 - x), but let the
// rate r go through a word of three letters, A B C, over and over. Every point of space gives a value to each letter, and
// is fire where the numbers settle, a dark clear film where they run wild. The fire comes out as swallows that swoop through
// one another and fray into copies of themselves; the threads on them are the places the numbers settle to soonest.
//
// Inside the drop hang shells within shells, each a sheet cut from that space and mirrored by the hundred and twenty mirrors of
// the twenty-faced solid, so the swallows close into stars. New shells well up from the heart, turn against one another and
// go out through the skin. The word is not fixed: one letter after another turns into the next word's, and the stars melt.
//
// The drop hangs on a thread, others round it. A thread draws itself up into drops, what is left between them into smaller
// ones, and again. Below lies a pool that throws a peak up to meet the drop, and mirrors a sky that is the same fractal.
//
// ---- audio ------------------------------------------------------------------
//
//   bass       the weight of the drop, the swell on the pool, the relief on the shells; its clock carries them round
//   kick       a ring runs out over the pool from under the drop, and a swell through the shells inside
//   snare      the neck of the drop thickens and springs back
//   mids       the swallows bend
//   hats       the threads on the stars burn
//   build      the word turns over faster, bar by bar, more shells well up, and the drops grow heavy
//   drop       it swallows us: the drop grows past the eye, the shells sweep by, and every star is mirrored again within itself
//   section    another word, another key of colour
//
// ---- the six knobs ----------------------------------------------------------
//
//   PULSE    Ripples       how far kick, bass and snare shake pool and drop
//   TEXTURE  Fire Grain    a few broad stars .. a lace of fine ones
//   FLOW     Marbling      strict clean stars .. stars stirred like marbled paper
//   TONE     Cloud         clear and dark .. milky, in other hues
//   BUILD    Weight        thin threads with beads, clear shells .. heavy drops full of fire
//   SPACE    Nearness      far off over a wide pool .. close to the drop
//
// Complexity (Morph) runs on through the words, Warp and Turbulence bend the stars and stir the pool, Fractal makes the fire
// burn brighter, Front layer makes the drop larger, Back layer opens the sky, Life hangs small worlds in it.
//
// Written from the mathematics; no code was taken from any published shader.

#define DR_TAU 6.2831853
#define DR_STEPS 90
#define DR_SHELLS 4
#define DR_SEEN 5       // how many sheets a look goes through
#define DR_FAR 0.42      // from shell to shell, on the logarithm of the size
#define DR_LONG 15      // how often the letters are gone through before the point is judged
#define DR_DEEP 20
#define DR_POOL -1.75

/** Five words of twelve letters, 0 1 2 for A B C. */
const int DR_WORD[60] = int[60](
    1, 1, 1, 1, 0, 0, 0, 0, 2, 2, 1, 0,
    0, 0, 1, 0, 1, 2, 0, 1, 2, 2, 0, 1,
    0, 1, 0, 2, 1, 2, 0, 1, 0, 2, 1, 2,
    1, 1, 1, 1, 1, 1, 0, 0, 0, 0, 0, 2,
    2, 2, 0, 0, 1, 1, 2, 2, 0, 0, 1, 1);

vec3 gInk[12];
float gT;
vec3 gWord[12];    // the letters now: each a share of A, B and C
float gBig;        // the great drop
vec3 gEye;
float gNeck;
float gBead;
float gRing;
float gRingK;
float gFloor;
float gWave;
float gBend;
float gGrain;      // how much of the letters' space the drop holds
vec3 gPlace;       // and which part
// what drLyap found
float gTrap;
float gLast;
// what drMap met
float gWhat;       // 0 pool, 1 drop

mat2 drRot(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }
vec3 drInk(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    vec3 x = vec3(0.0, 4.0, 8.0) - fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x.x + k), 0.0), b = max(1.0 - abs(x.y + k), 0.0), c = max(1.0 - abs(x.z + k), 0.0);
    a.x += max(-x.z - 3.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}
float drSmin(float a, float b, float k) {
    float h = max(k - abs(a - b), 0.0) / k;
    return min(a, b) - h * h * k * 0.25;
}

/** Markus and Lyapunov's number at a place in the space of three growth rates: below 0 the numbers settle, above they run wild. */
float drLyap(vec3 p, int many, float mean) {
    p += gBend * sin(p.yzx * 1.7 + vec3(0.0, 2.0, 4.0));
    vec3 r = mean + 0.70 * sin(p);
    float x = 0.5, s = 1.0;
    gTrap = 1.0;
    for (int i = 0, j = 0; i < many; i++, j = j == 11 ? 0 : j + 1) {
        float q = dot(gWord[j], r);
        x = q * x * (1.0 - x);
        float e = abs(x - 0.5);
        s *= max(2.0 * q * e, 0.03);
        if (i > 2) gTrap = min(gTrap, e);
    }
    gLast = x;
    return log(s) / float(many);
}

/** The mirrors of the twenty-faced solid: a hundred and twenty copies of one small patch, so that whatever swoops in it is a star. */
vec3 drFold(vec3 p) {
    const vec3 m = vec3(-0.5, -0.809017, 0.309017);
    for (int i = 0; i < 4; i++) {
        p = abs(p);
        p -= 2.0 * min(dot(p, m), 0.0) * m;
    }
    return abs(p);
}

/** The drop on its thread, more threads round it with drops on them and smaller drops between, and the pool. */
float drMap(vec3 p) {
    float r = length(p.xz);
    float w = r - gRing;
    float h = gFloor + gWave * cos(5.0 * r - 1.6 * gT) / (1.0 + 0.6 * r) + gRingK * 0.35 * exp(-5.0 * w * w);
    h += 0.55 * gBead * exp(-9.0 * r * r);
    float d = (p.y - h) * 0.6;
    gWhat = 0.0;
    // The thread draws itself up into drops, and what is left between them again into smaller ones.
    float e = 1e3;
    for (int i = 0; i < 6; i++) {
        float fi = float(i);
        float a = 1.05 * fi + 0.4;
        vec2 c = i == 0 ? vec2(0.0) : (2.5 + 0.6 * mod(fi * 1.7, 2.0)) * vec2(cos(a), sin(a));
        float l = length(p.xz - c);
        if (l > 0.7 + min(e, d) * 1.8) continue;
        float y = 1.15 * (p.y + 0.35 * gT * (0.6 + 0.13 * fi)) + 1.9 * fi;
        float b1 = 0.5 + 0.5 * cos(y * 2.0), b2 = 0.5 - 0.5 * cos(y * 4.0), b3 = 0.5 - 0.5 * cos(y * 8.0);
        float u = 0.022 + gBead * (0.30 * b1 * b1 * b1 * b1 + 0.10 * b2 * b2 * b2 * (1.0 - b1) + 0.05 * b3 * b3 * (1.0 - b1) * (1.0 - b2));
        if (i == 0) {
            u = mix(0.03 + gNeck * exp(-1.6 * max(p.y - 0.6 * gBig, 0.0)), u, smoothstep(0.7, 2.6, p.y));
            float ball = length(p * vec3(1.0, 0.94, 1.0)) - gBig;
            float thread = max(l - u, -p.y);
            e = drSmin(ball, thread * 0.7, 0.55 * gBig);
        } else {
            u *= 0.75 * smoothstep(0.8, 2.6, length(gEye.xz - c));
            e = min(e, (l - u) * 0.55);
        }
    }
    if (e < d) gWhat = 1.0;
    return drSmin(d, e, 0.16);
}

/** The colour of a place in letter space seen flat, for what lies far off. */
vec3 drFar(float l, float hue) {
    float tame = smoothstep(0.02, -0.06, l);
    float f = fract(-l * 7.0);
    vec3 c = drInk(hue - 0.9 * l + 0.2 * gLast) * (0.10 + 0.45 * f * f) * tame;
    c += drInk(hue + 0.45) * 0.55 * smoothstep(0.05, 0.0, gTrap) * tame;
    c += drInk(hue + 0.6 + 0.8 * l) * (0.10 + 0.25 * gLast * gLast) * (1.0 - tame);
    return c;
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = uKnob[0], k1 = uKnob[1], k2 = uKnob[2], k3 = uKnob[3], k4 = uKnob[4], k5 = uKnob[5];
    float live = 1.0 - neonQuiet();
    float pulse = 2.0 * k0;
    float kick = min(neonKick(), 1.0) * live;
    float snare = sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)) * live;
    float hat = neonSparkle() * live;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2);
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2);
    float climb = SND_CLIMB, drop = SND_IN_DROP;
    gT = uSoundTimeSped.x * 0.7 + uSoundTimeSped.y * 0.5;
    float tone = 0.7 * (k3 - 0.5) + 0.015 * gT + 0.17 * SND_SECTION_GLIDE + 0.05 * climb;
    for (int i = 0; i < 12; i++) {
        float t = float(i) / 12.0 + tone;
        vec3 c = 0.54 + 0.46 * cos(DR_TAU * (vec3(0.50, 0.78, 0.02) + t));
        gInk[i] = neonPal(mix(c, c * c * 1.3, 0.6), t);
    }
    // One letter after another turns into the next word's.
    float st = 0.11 * gT + SND_SECTION_GLIDE + 0.45 * climb + 1.5 * neonForm();
    int one = int(floor(st)) % 5, two = (one + 1) % 5;
    for (int i = 0; i < 12; i++) {
        float m = smoothstep(0.0, 1.0, clamp(fract(st) * 13.0 - float(i), 0.0, 1.0));
        ivec3 a = ivec3(DR_WORD[12 * one + i]), b = ivec3(DR_WORD[12 * two + i]);
        gWord[i] = mix(vec3(equal(a, ivec3(0, 1, 2))), vec3(equal(b, ivec3(0, 1, 2))), m);
    }
    float px = 1.0 / (uResolution.y * uCamFocal);
    gBig = mix(0.70, 1.28, k4) * (1.0 + 0.15 * uFrontLayer) * (1.0 + 0.10 * pulse * (bass - 0.5)) + 7.0 * drop * drop;
    gFloor = DR_POOL - 12.0 * drop;
    gNeck = 0.25 + 0.2 * snare * pulse;
    gBead = mix(0.3, 1.5, k4) * (1.0 + 0.16 * climb);
    gRing = mix(0.0, 5.0, 1.0 - kick);
    gRingK = pulse * smoothstep(0.02, 0.3, kick);
    gWave = 0.05 + 0.07 * bass * pulse + 0.04 * neonChaos();
    gBend = 0.04 + 0.9 * k2 * k2 + 0.15 * mids + 0.25 * neonFlow() + 0.15 * neonChaos();
    gGrain = (1.0 + 1.7 * k1 + 2.4 * k1 * k1) * mix(1.0, 1.25, drop);
    gPlace = vec3(0.13, 0.11, 0.09) * gT + vec3(0.6, 1.9, 0.3);

    float narrow = clamp(uSceneView.x, 0.4, 1.0);
    float dist = 3.9 * mix(1.3, 1.0, smoothstep(0.45, 1.0, narrow)) * (1.0 - 0.3 * uCamDolly) * mix(1.3, 0.7, k5) * (1.0 + 0.26 * sin(0.53 * gT + 1.0));
    dist = mix(dist, mix(5.6, 2.8, k5), drop);
    float yaw = 0.27 * gT, tip = 0.30 + 0.50 * sin(0.62 * gT + 2.6);
    vec3 fw = -vec3(cos(tip) * sin(yaw), sin(tip), cos(tip) * cos(yaw));
    vec3 rt = normalize(cross(vec3(0.0, 1.0, 0.0), fw));
    mat3 pose = mat3(rt, cross(fw, rt), fw) * uCamBasis;
    // The look wanders off the drop and back, to the threads and the pool.
    vec3 look = (rt * 0.75 * sin(0.47 * gT) - vec3(0.0, 0.45 * (0.5 + 0.5 * sin(0.36 * gT)), 0.0)) * (1.0 - drop) * narrow
        + (rt * sin(0.31 * gT + 1.0) + vec3(0.0, 0.6 * cos(0.27 * gT), 0.0)) * 2.4 * drop;
    vec3 ro = look - fw * dist, rd = normalize(pose * vec3(uv, uCamFocal));
    ro.y = max(ro.y, gFloor + 0.5);
    gEye = ro;

    // Outside: to the drop, or off the pool and then to the drop.
    vec3 col = vec3(0.0), through = vec3(1.0), P = ro, n = vec3(0.0);
    float t = 0.02, way = 0.0, eps = 0.001;
    int tap = -1, bounce = 0;
    bool in_ = drop > 0.0 && length(ro * vec3(1.0, 0.94, 1.0)) < gBig;
    int most = int(min(uSteps, float(DR_STEPS)));
    for (int i = 0; i < DR_STEPS + 8; i++) {
        if (in_) break;
        vec3 o = tap < 0 ? vec3(0.0) : 0.5773 * (2.0 * vec3(float(((tap + 3) >> 1) & 1), float((tap >> 1) & 1), float(tap & 1)) - 1.0);
        float d = drMap(tap < 0 ? ro + rd * t : P + o * eps);
        if (tap < 0) {
            if (d < px * (way + t) * 1.2) { P = ro + rd * t; tap = 0; n = vec3(0.0); eps = max(px * (way + t), 0.002); continue; }
            if (i > most || t > 16.0) break;
            t += d * 0.85;
        } else {
            n += o * d;
            if (++tap < 4) continue;
            n = normalize(n);
            tap = -1;
            float fr = pow(1.0 - max(-dot(n, rd), 0.0), 4.0);
            way += t;
            vec3 r = reflect(rd, n);
            float sun = pow(max(dot(r, normalize(vec3(0.5, 0.7, 0.4))), 0.0), 60.0);
            if (gWhat < 0.5 && bounce == 0) {
                col += through * (sun * 0.8 + drInk(0.5 + 0.05 * way) * 0.05);
                through *= mix(drInk(0.55) * 0.55, vec3(1.0), 0.25 + 0.75 * fr);
                ro = P + n * 0.01; rd = r; t = 0.02; bounce = 1;
                continue;
            }
            if (gWhat < 0.5) break;
            // The skin thins away as it comes over us.
            float skn = 1.0 - smoothstep(0.02, 0.25, drop);
            col += through * skn * (sun * 1.2 + drInk(0.15 + 0.5 * n.y + 0.4 * fr) * (0.03 + 0.9 * fr));
            through *= 1.0 - 0.8 * fr * skn;
            ro = P; rd = normalize(refract(rd, n, mix(0.98, 0.78, skn)));
            in_ = length(P * vec3(1.0, 0.94, 1.0)) < 1.12 * gBig;
            break;
        }
    }
    // Inside hang shells within shells, each a sheet of the letters' space, mirrored into stars. They well up out of the heart
    // and turn against one another. A look goes in through one after another, and out again behind.
    float ph = 0.13 * gT + 0.5 * climb + 1.3 * drop;
    float grown = fract(ph), born = floor(ph);
    float cloud = pow(max(k3 - 0.35, 0.0) / 0.65, 2.0);
    float heave = 0.3 + pulse * (0.4 + 0.6 * bass);    // the bass drives the relief up out of the shells
    float stir = 0.015 + 0.26 * k2 * k2 * k2;
    float share = mix(0.14, -0.13, k4) - 0.04 * drop;
    float b = dot(ro, rd), c0 = dot(ro, ro);
    vec3 sun = normalize(vec3(0.5, 0.7, 0.4));
    // Those the eye is within are met from inside only.
    int k = 0, dir = 1, met = 0;
    for (int i = 0; i < 2 * DR_SHELLS && in_; i++) {
        if (met >= DR_SEEN) break;
        if (dir > 0 && k >= DR_SHELLS) { dir = -1; k = DR_SHELLS - 1; }
        if (k < 0) break;
        float age = float(k) + 1.0 - grown;
        // A kick runs out through them from the heart, and each swells as it passes.
        float at = age - 3.6 * kick;
        float R = gBig * 0.98 * exp(-DR_FAR * (age - 0.24 * gRingK * exp(-4.0 * at * at)));
        float h = b * b - c0 + R * R;
        if (h <= 0.0) { if (dir > 0) { dir = -1; k--; } else k--; continue; }
        float s = dir > 0 ? -b - sqrt(h) : -b + sqrt(h);
        int here = k;
        k += dir;
        if (s < 0.0) continue;
        float there = smoothstep(0.0, 0.18, age) * smoothstep(float(DR_SHELLS), float(DR_SHELLS) - 0.7, age + 0.3 * drop);
        there *= mix(1.0, smoothstep(0.03, 0.20, s / gBig), smoothstep(0.0, 0.3, drop));
        if (there < 0.01) continue;
        met++;
        float id = born - float(here) + 40.0;
        vec3 N = (ro + rd * s) / R;
        float graze = abs(dot(N, rd));
        // Four places within the pixel: their mean is what is seen, and their differences the slope of the relief.
        vec3 ta = normalize(cross(N, rd) + 1e-5), tb = cross(N, ta);
        float foot = px * (way + s) / R;
        float ea = max(0.35 * foot, 0.0015), eb = max(0.35 * foot / max(graze, 0.12), 0.0015);
        float turn = (mod(id, 2.0) < 1.0 ? 0.21 : -0.17) * gT + 1.7 * id;
        mat2 m1 = drRot(turn), m2 = drRot(0.9 * id + 0.11 * gT + 0.55);
        // Each looks at its own neighbourhood of the shore between calm and wild, and never drifts far from it.
        vec3 side = vec3(mod(id, 2.0) < 1.0 ? 1.0 : -1.0, mod(id, 3.0) < 1.0 ? 1.0 : -1.0, mod(id, 3.0) < 2.0 ? -1.0 : 1.0);
        vec3 place = 0.65 * sin(vec3(0.31, 0.23, 0.27) * gT + 2.4 * id + vec3(0.0, 2.0, 4.0));
        vec4 l4 = vec4(0.0);
        float calm = 0.0, tr = 0.0;
        for (int j = 0; j < 4; j++) {
            vec3 q = N + ta * ((j & 1) == 0 ? -ea : ea) + tb * (j < 2 ? -eb : eb);
            q.xz = m1 * q.xz;
            q.xy = m2 * q.xy;
            // Stirred first, so that no two halves are ever quite each other's mirror image.
            q += stir * sin(3.1 * q.yzx + vec3(1.0, 2.7, 4.4) + 1.9 * id + 0.2 * gT);
            q = drFold(q);
            // Once we are inside, every patch is mirrored again within itself, many small stars instead of a few great ones.
            vec3 again = 0.9 * abs(mod(5.2 * q + vec3(0.3, 0.7, 0.1), 2.0) - 1.0) + 0.45 * q;
            l4[j] = drLyap(mix(q, again, drop) * gGrain * 2.2 * side + place, DR_DEEP, 3.21);
            calm += 0.25 * gLast;
            tr += 0.25 * smoothstep(0.03, 0.0, gTrap);
        }
        float l = dot(l4, vec4(0.25));
        vec2 slope = vec2(l4.y + l4.w - l4.x - l4.z, l4.z + l4.w - l4.x - l4.y);
        float rough = max(max(l4.x, l4.y), max(l4.z, l4.w)) - min(min(l4.x, l4.y), min(l4.z, l4.w));
        slope /= 4.0 * vec2(ea, eb);
        // The deepest hollows are filled up level, or each would be a ring in a ring.
        float bed = mix(1.0, 0.22, drop);
        slope *= exp(min(l, 0.0) / bed);
        slope *= 0.9 * heave / (1.0 + length(slope) * 0.5);
        float wide = 0.03 + 0.6 * rough;
        float stone = smoothstep(wide, -wide, l + share) * there;
        float fine = smoothstep(0.9, 0.25, rough);
        vec3 n2 = normalize(-sign(dot(N, rd)) * N + (ta * slope.x + tb * slope.y) * fine);
        float deep = bed * (1.0 - exp(-max(-l - share, 0.0) / bed));
        float lit = clamp(0.5 + 0.5 * dot(n2, sun), 0.0, 1.0);
        float look = max(dot(n2, -rd), 0.0);
        float own = 0.42 * mod(id, 2.0) + 0.07 * id;    // two keys of colour by turns, both slowly wandering
        // Fire: the colour turns with the look and with how calm the place is, through two or three neighbours.
        float hue = own + 0.20 * look + mix(0.30, 0.55, drop) * sqrt(deep) + 0.12 * calm;
        vec3 f = drInk(hue);
        f *= f * (mix(0.10, 0.03, drop) + 1.35 * lit * lit * mix(1.0, lit * lit, 0.8 * drop)) * (0.75 + 0.35 * uFractal + 0.5 * smoothstep(0.0, 0.5, deep));
        f += drInk(hue + 0.10) * exp(-14.0 * deep) * 0.55 * fine;
        f = mix(f, drInk(hue + 0.24) * (0.8 + 0.9 * hat), tr * fine * mix(0.65, 0.12, drop));
        f = max(mix(vec3(dot(f, vec3(0.3, 0.55, 0.15))), f, 1.25), 0.0);
        f += pow(max(dot(reflect(rd, n2), sun), 0.0), 30.0) * 0.45 * fine;
        // Where the numbers run wild the sheet is only a dark, smooth film.
        vec3 film = drInk(own + 0.5 + 0.25 * graze) * (0.02 + 0.16 * pow(1.0 - graze, 2.0)) * there + drInk(own + 0.12) * 0.012 * there;
        vec3 mist = mix(vec3(0.9, 0.92, 1.0), drInk(own + 0.2), 0.5) * cloud * 0.22 * there;
        float dim = exp(-0.55 * float(met - 1));
        col += through * (f * stone * mix(1.0, dim, mix(0.3, 0.8, drop)) + (film + mist) * (1.0 - stone));
        through *= (1.0 - 0.96 * stone) * (1.0 - 0.25 * cloud * there) * mix(1.0, 0.92, there);
    }
    if (met > 0) col += through * drInk(0.07 * born + 0.1) * 0.05 * (1.0 + 2.0 * pow(max(-dot(normalize(ro), rd), 0.0), 6.0));
    else {
        // Outside, or only a thread: one look at the same space far off.
        float l = drLyap(rd * 2.6 * (1.0 - 0.3 * uBackLayer) + gPlace, DR_LONG, 3.28);
        col += through * drFar(l, 0.55) * smoothstep(-0.35, 0.25, rd.y + 0.35);
    }
    col = max(mix(vec3(dot(col, vec3(0.3, 0.55, 0.15))), col, 1.2), 0.0);
    fragColor = vec4(neonFinish(col, 1.35), 1.0);
}

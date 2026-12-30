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
//#include lib_rig

// Rod Tunnel: a flight down the inside of a tower that is built of straight rods and nothing else. Two sets of rods lean
// against each other, one to the left and one to the right, and though every one is straight, together they make a waist.
// The rods are tubes of glass with three threads of light twisted in them. Round the tower stands a wider one, in haze.
//
// Fractal family: the ruled hyperboloid (Shukhov's lattice towers), at several sizes: storey on storey, tower round tower,
// a small tower in every gap between great ones, threads of threads in every rod; and the panes between the rods are cut by
// the same two sets of lines again, three times as close, and three times again.
//
// ---- audio ------------------------------------------------------------------
//
//   bass       twists the ends of the towers against each other: the waist we fly through opens and closes
//   kick       a wave of light runs away from us down the tunnel
//   snare      the knots light where rods of the two sets cross
//   hats       the rings between the storeys
//   notes      every rod has a note; when it sounds, light runs along inside it
//   beat       a glint runs along every rod, from ring to ring
//   mids       turn the towers one against the other
//   treble     the finest lines in the panes
//   pitch      how high the lamp stands
//   bands      a neon tube is wedged across every storey, each lit by its own band
//   lows       slack cables hang from ring to ring and swing with the bass; a bead of light runs along
//   hats       sparks fly off the rings
//   build      each bar the towers are wound tighter, till the waist is nearly shut
//   drop       it springs open, and it was one of countless: we fly over a field of open towers whose rings touch, a small one
//              in every gap, each standing as high as its band is loud, a thread of light down its middle; other colours
//
// Morph makes neighbouring storeys differ, Warp slants the lines in the sky, Turbulence sets the storeys askew, Spawn cuts
// the panes closer, Fractal brings out the strands of the rods, Front layer thickens rods, Back layer lights the sky.
// Knobs: PULSE how hard the bass twists; TEXTURE plain bars to rods of rods and laced panes; FLOW the speed of flight; TONE
// the hues; BUILD the waist, from straight barrel to hourglass; SPACE a narrow shaft to a wide one.
//
// Cost: nothing is marched. A ray meets each hyperboloid by a quadratic, and the nearest rod there as a line. Own code.

#define RT_TAU 6.2831853
#define RT_HITS 14
#define RT_STOREYS 8

vec3 gInk[12];
vec3 gLamp;
float gPx;
float gRough;
float gStrand;
float gRodW;
float gTone;
float gT;
float gOther;
float gAccent;
float gAwake;
float gFront;
float gRingOn;
float gSnare;
float gHat;
float gTreb;
vec3 gHaze;
float gBeat;

vec4 gHit[RT_HITS];         // light, and how much it covers
float gAt[RT_HITS];
int gHits;

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    vec3 x = vec3(0.0, 4.0, 8.0) - fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x.x + k), 0.0), b = max(1.0 - abs(x.y + k), 0.0), c = max(1.0 - abs(x.z + k), 0.0);
    a.x += max(-x.z - 3.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}

float hash1(float n) { return fract(sin(n * 12.9898) * 43758.547); }

/** Puts a hit in its place among the others, the nearest first. */
void put(float t, vec4 c) {
    if (c.a <= 0.003) return;
    int i = min(gHits, RT_HITS - 1);
    if (gHits == RT_HITS && t > gAt[i]) return;
    for (int k = 0; k < RT_HITS; k++) {
        if (i == 0 || gAt[i - 1] <= t) break;
        gAt[i] = gAt[i - 1];
        gHit[i] = gHit[i - 1];
        i--;
    }
    gAt[i] = t;
    gHit[i] = c;
    gHits = min(gHits + 1, RT_HITS);
}

/** A round bar: x from -1 to 1 across it; side is the way across, out_ the way to the eye. */
vec3 bar(float x, vec3 side, vec3 out_, vec3 rd, vec3 dye) {
    vec3 n = side * x + out_ * sqrt(max(1.0 - x * x, 0.0));
    vec3 e = reflect(rd, n);
    float shine = pow(max(dot(e, gLamp), 0.0), 22.0);
    float sheen = smoothstep(0.2, 0.95, 0.5 + 0.5 * sin(4.0 * e.y + 3.0 * e.x + 2.0 * e.z));
    return dye * (0.10 + 0.75 * max(dot(n, gLamp), 0.0) + 0.50 * sheen) + (0.4 + 0.6 * dye) * shine;
}

/**
 * One rod: a tube of glass, and in it three threads of light twisted round one another, each a twist of two.
 * P a point on it, D its way; w how thick; id its own number; run how far the glints have come.
 */
vec4 rod(vec3 ro, vec3 rd, vec3 P, vec3 D, float w, float id, float lit, float run, vec3 dye, vec3 dye2, float zEnd, out float t) {
    vec3 c = cross(rd, D);
    float s2 = max(dot(c, c), 1.0e-5), s = sqrt(s2);
    vec3 m = P - ro;
    float d = dot(m, c) / s;
    float cg = dot(rd, D);
    float mr = dot(m, rd), md = dot(m, D);
    t = (mr - md * cg) / s2;
    float l = t * cg - md;                          // how far along the rod from P
    if (t < 0.03) return vec4(0.0);
    float px = gPx * t;
    float ends = smoothstep(zEnd + 0.4 * w, zEnd - 0.1 * w, abs(l * D.z));
    if (ends <= 0.0) return vec4(0.0);
    float cover = smoothstep(w + px, max(w - px, 0.0), abs(d)) * min(1.0, w / px) * ends;
    float glow = exp(-abs(d) / w * 1.6) * ends;
    // A glint runs along every rod, one to a storey.
    float g = fract(0.5 * l * D.z / zEnd - run) - 0.5;
    float glint = exp(-g * g * 160.0) + 0.35 * exp(-abs(g) * 9.0);
    vec4 sum = vec4(0.0);
    if (cover > 0.0) {
        vec3 side = c / s;
        vec3 toEye = normalize(cross(D, side));
        if (dot(toEye, rd) > 0.0) toEye = -toEye;
        float x = clamp(-d / w, -1.0, 1.0), h = sqrt(max(1.0 - x * x, 0.0));
        vec3 n = side * x + toEye * h;
        vec3 e = reflect(rd, n);
        float rim = 1.0 - h;
        float shine = pow(max(dot(e, gLamp), 0.0), 30.0);
        float sky_ = smoothstep(0.35, 0.95, 0.5 + 0.5 * sin(3.0 * e.y + 4.0 * e.x + 2.0 * e.z));
        // The tube.
        vec3 tube = dye * (0.05 + 0.30 * max(dot(n, gLamp), 0.0) + 0.55 * rim * rim + 0.30 * sky_) + (0.5 + 0.5 * dye) * shine;
        // The threads, as far as they can be told apart.
        float turn = 0.66 / w;
        float open_ = gStrand * (1.0 - smoothstep(0.12, 0.40, px / w)) * (1.0 - smoothstep(0.35, 1.0, turn * px / s));
        vec3 inner = dye * 0.45 * h;
        if (open_ > 0.0) {
            vec3 lines = vec3(0.0);
            float fine = gRough * (1.0 - smoothstep(0.03, 0.10, px / w));
            for (int k = 0; k < 3; k++) {
                float ph = turn * l + 2.0943951 * float(k) + 0.6 * gT + 6.0 * id;
                for (int e2 = 0; e2 < 2; e2++) {
                    float ph2 = 3.0 * ph + 3.1415927 * float(e2);
                    float y = w * (0.56 * sin(ph) + 0.17 * fine * sin(ph2));
                    float slope = w * turn * (0.56 * cos(ph) + 0.51 * fine * cos(ph2));
                    float far = abs(d - y) * inversesqrt(1.0 + slope * slope);
                    float wide = 0.065 * w;
                    float on = smoothstep(wide + px, max(wide - px, 0.0), far) * min(1.0, wide / px) + 0.22 * exp(-far / (0.13 * w));
                    lines += mix(dye, dye2, k == 2 ? 0.75 : 0.0) * on * (0.65 + 0.35 * cos(ph));
                }
            }
            inner = mix(inner, lines * 1.1, open_);
        }
        sum = vec4(tube + inner * (0.55 + 0.45 * lit), mix(0.92, 0.45 + 0.55 * rim, 0.7 * open_)) * cover;
        sum.rgb += (dye + 0.45) * glint * h * h * cover * (0.35 + 0.75 * gBeat);
    }
    sum.rgb += dye * glow * (0.10 * lit + 0.22 * glint * (0.3 + gBeat));
    return sum;
}

/** The panes and the sky: two sets of lines, and in them two sets three times as close. */
float laces(vec2 g, vec2 fw, float deep) {
    float sum = 0.0, gain = 1.0;
    for (int i = 0; i < 3; i++) {
        vec2 h = abs(fract(g + 0.5) - 0.5);
        vec2 wide = max(fw, vec2(0.022 + 0.012 * float(i)));
        vec2 on = smoothstep(wide * 1.6, wide * 0.4, h) * min(vec2(0.03) / wide + 0.25, 1.0) * (1.0 - smoothstep(0.25, 0.6, fw));
        sum += gain * (on.x + on.y);
        gain *= 0.62 * deep;
        g *= 3.0;
        fw *= 3.0;
    }
    return sum;
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    gAwake = 1.0 - neonQuiet();
    float kick = min(neonKick(), 1.0) * gAwake;
    gSnare = min(sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)), 1.0) * gAwake;
    gHat = min(neonSparkle(), 1.0) * gAwake;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2);
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2);
    gTreb = clamp(sndLevel(SND_TREBLE_ATT), 0.0, 1.2);
    float into = clamp(SND_BAR_PHASE, 0.0, 1.0);
    into = mix(into, smoothstep(0.0, 1.0, into), 0.6);
    float bars = SND_BAR_COUNT + into;
    float climb = min(SND_CLIMB, 5.0);
    float drop = SND_IN_DROP;
    float sect = SND_SECTION_GLIDE;
    float pace = 0.3 + 1.4 * k2;
    float dive = drop * drop * (3.0 - 2.0 * drop);
    gT = 0.5 * (uSoundTimeSped.x + uSoundTimeSped.y) * pace;

    for (int i = 0; i < 12; i++) {
        float t = float(i) / 12.0;
        vec3 c = 0.5 + 0.5 * cos(RT_TAU * (vec3(0.0, 0.33, 0.62) + t));
        gInk[i] = neonPal(mix(c, c * c * 1.4, 0.8), t);
    }
    gTone = 0.50 * (k3 - 0.5) + 0.006 * bars + 0.04 * sect + 0.44 - 0.24 * dive;
    gOther = 0.46 + 0.14 * dive;
    gAccent = 0.68;
    gRough = k1;
    gBeat = k0 * (0.5 + 1.0 * bass) + 0.15;
    gStrand = clamp(1.7 * k1 + 0.15 + 0.6 * uFractal, 0.0, 1.0);
    gFront = 26.0 * (1.0 - sqrt(kick));
    gRingOn = smoothstep(0.0, 0.25, kick) * (1.0 - 0.75 * smoothstep(0.55, 1.0, kick)) * (0.4 + 1.2 * k0);

    // ---- the eye: on the axis of the tower, then out between the rods ----
    float wide = exp2(0.6 * (k5 - 0.5));
    float travel = 1.55 * bars * pace;
    float wind = 0.62 + 0.75 * (k4 - 0.5) + 0.8 * (bass - 0.35) * k0 * k0 - 0.03 + 0.10 * climb + 0.24 * sin(1.25 * bars + 0.8) * (1.0 - SND_IN_BUILD);
    // The eye keeps clear of the waist.
    vec3 inside = vec3(0.24 * cos(clamp(wind, 0.0, 1.3)) * wide * vec2(cos(0.8 * bars), sin(0.63 * bars)) * (1.0 - 0.15 * climb), 0.0);
    // At the drop: over a field of open mouths, as high as two of them are wide.
    float S = 1.15 * wide;
    vec3 outside = vec3(1.5 * bars * pace, 0.55 * bars * pace + 0.6 * sin(0.7 * bars), -2.9 - 0.8 * sin(2.4 * bars));
    vec3 ro = inside + vec3(0.0, 1.2 * S * dive, 0.0);
    vec3 aimIn = normalize(vec3(0.46 * sin(0.9 * bars + 0.6), 0.40 * sin(0.7 * bars + 2.0), 1.0));
    vec3 fw = normalize(mix(aimIn, normalize(vec3(cos(1.3 * bars), sin(1.3 * bars), 1.25 + 0.65 * sin(1.5 * bars + 1.0))), smoothstep(0.0, 0.8, dive)) + vec3(0.0, 0.0, 1.0e-3));
    float roll = 0.30 * bars * pace;
    vec3 up0 = normalize(mix(vec3(cos(roll), sin(roll), 0.0), vec3(0.30 * sin(0.5 * bars), 0.30 * cos(0.6 * bars), -1.0), smoothstep(0.1, 0.9, dive)));
    vec3 rt = normalize(cross(up0, fw)), up = cross(fw, rt);
    float focal = exp2(1.1 * (0.5 - k5)) * uCamFocal * mix(0.62, 0.72, dive) * (1.0 + 0.10 * uCamDolly) * mix(1.0, clamp(uSceneView.x, 0.6, 1.0), dive);
    vec3 look = uCamBasis * vec3(uv, focal);
    vec3 rd = normalize(rt * look.x + up * look.y + fw * look.z);
    gPx = 1.4 / uResolution.y / focal;
    float high = mix(0.5, clamp(SND_PITCH_HEIGHT, 0.0, 1.0), clamp(SND_PITCH_CONFIDENCE, 0.0, 1.0));
    gLamp = normalize(-0.8 * fw + 0.7 * rt * sin(0.6 * bars) + up * (0.1 + 1.0 * high));

    // ---- the towers ----
    gHits = 0;
    float wall = 1.0e3;
    gHaze = (ink(gTone + 0.04) * 0.16 + ink(gTone + gAccent) * 0.07) * (1.0 + 0.6 * dive);
    // The field is a plan of squares, a tower sunk into each, and a small one where four squares meet; the ray goes from
    // square to square, in the one plan (xy) and in the other (zw), which is shifted by half a square.
    vec4 shift = vec4(0.0, 0.0, S, S);
    vec2 into2 = vec2(rd.x < 0.0 ? -1.0 : 1.0, rd.y < 0.0 ? -1.0 : 1.0), inv2 = 1.0 / max(abs(rd.xy), vec2(1.0e-5));
    // Straight on to the square over which the ray comes down to the mouths.
    float down = rd.z > 0.02 ? max((-outside.z - 0.8) / rd.z, 0.0) : 1.0e3;
    vec4 cell_ = floor((outside.xyxy + rd.xyxy * min(down, 50.0) - shift) / (2.0 * S) + 0.5);
    vec4 next2 = (S + (cell_ * 2.0 * S + shift - outside.xyxy) * into2.xyxy) * inv2.xyxy;
    int storeys = uSteps < 50.0 ? 5 : RT_STOREYS;
    float run = 2.0 * bars;
    for (int q = 0; q < 18; q++) {
        // 0 and 1: the towers round us, one in the other. From 2: the field, tower beside tower, their rings touching.
        bool hall = q > 1;
        float there = hall ? smoothstep(0.22, 0.70, dive) : 1.0 - smoothstep(0.02, 0.42, dive);
        if (there <= 0.0 || (hall && down > 50.0)) continue;
        int rank = hall ? 0 : q;
        vec3 o = ro, d = rd;
        float Re, H, N, w, dim, own = 0.0, sunk = 0.0, turnOf = 0.0, spin = rank == 1 ? -1.0 : 1.0;
        if (hall) {
            bool small = (q & 1) == 0;
            vec2 at2 = small ? cell_.zw : cell_.xy, n2 = small ? next2.zw : next2.xy;
            o = outside;
            o.xy -= at2 * 2.0 * S + (small ? S : 0.0);
            own = hash1(at2.x * 3.1 + at2.y * 17.7 + (small ? 5.0 : 0.0));
            spin = mod(at2.x + at2.y, 2.0) < 0.5 ? 1.0 : -1.0;
            // On to the next square.
            if (n2.x < n2.y) { at2.x += into2.x; n2.x += 2.0 * S * inv2.x; } else { at2.y += into2.y; n2.y += 2.0 * S * inv2.y; }
            if (small) { cell_.zw = at2; next2.zw = n2; } else { cell_.xy = at2; next2.xy = n2; }
            Re = S * (small ? 0.385 : 0.965);
            H = Re * 1.3;
            N = small ? 6.0 : 10.0;
            w = (small ? 0.026 : 0.046) * wide;
            dim = 1.55;
            turnOf = 6.0 * own;
            // Every tower stands as high as its band is loud.
            sunk = H - 0.75 * smoothstep(0.05, 0.75, sndSpectrum(0.05 + 0.8 * own)) * k0;
            o.z -= sunk;
        } else {
            Re = wide * (rank == 0 ? 1.0 : 1.75 + 0.7 * k5);
            H = wide * 1.35;
            N = rank == 0 ? 10.0 : 15.0;
            w = wide * (rank == 0 ? 0.050 : 0.050) * (1.0 - 0.30 * smoothstep(0.9, 1.3, wind));
            dim = rank == 0 ? 1.15 : 0.24;
            o.z += travel;
        }
        w *= 1.0 + 0.5 * uFrontLayer;
        // The stretch of the ray that lies within the tower's widest girth.
        float A = dot(d.xy, d.xy), B = dot(o.xy, d.xy), C = dot(o.xy, o.xy);
        float girth = Re + 2.5 * w;
        float disc = B * B - A * (C - girth * girth);
        if (disc <= 0.0) continue;
        if (hall) {
            // A thread of light stands in the middle of every tower.
            float ta = max(-B / max(A, 1.0e-6), 0.02), off = length(o.xy + d.xy * ta), px = gPx * ta;
            float band = sndSpectrum(0.06 + 0.8 * own), z = o.z + d.z * ta + H;
            float line = smoothstep(0.018 + px, 0.0, off) + 0.10 * exp(-off * 7.0) / (0.12 + off);
            float beads = 0.55 + 0.45 * sin(5.0 * z - 3.0 * run * spin);
            line *= (0.15 + 1.3 * band) * beads * there * exp(-0.07 * ta) * smoothstep(0.0, 0.8, z) * (1.0 - smoothstep(9.0, 17.0, ta));
            put(ta, vec4((ink(gTone + gAccent) + 0.25) * line, min(0.02 + line, 0.8)));
        }
        float root = sqrt(disc), t0 = max((-B - root) / max(A, 1.0e-6), 0.0), t1 = min((-B + root) / max(A, 1.0e-6), 60.0);
        float way = d.z >= 0.0 ? 1.0 : -1.0;
        float j = floor((o.z + d.z * t0) / (2.0 * H) + 0.5);
        if (hall) j = max(j, -1.0);
        for (int e = 0; e < RT_STOREYS; e++) {
            if (e >= (hall ? 4 : storeys) || t1 <= t0 || t0 > wall) break;
            float zc = j * 2.0 * H;
            float leave = abs(d.z) < 1.0e-5 ? 1.0e3 : (zc + way * H - o.z) / d.z;
            // The storeys are all wound alike, so that a rod of one set ends where one of the other set begins.
            float psi = hall ? 1.02 + 0.5 * (k4 - 0.5) + 0.20 * sin(1.1 * bars + 6.0 * own) + 0.5 * (bass - 0.35) * k0
                             : wind + 0.30 * neonForm() * sin(1.7 * j + 0.35 * gT);
            psi = clamp(psi, 0.05, 1.30);
            float a = Re * cos(psi), s = Re * sin(psi) / H;
            float phase = (0.10 * gT + 0.16 * bars + 0.12 * sin(1.6 * bars)) * spin + turnOf + neonChaos() * 0.6 * sin(5.0 * j + 0.5 * gT);
            float flip = mod(j, 2.0) > 0.5 ? -1.0 : 1.0;
            float oz = o.z - zc;
            float qa = A - s * s * d.z * d.z, qb = B - s * s * oz * d.z, qc = C - s * s * oz * oz - a * a;
            float qd = qb * qb - qa * qc;
            float was = -1.0e3;
            vec2 done = vec2(-99.0);
            // A ray that just slips past the waist still meets the rods there.
            if (!(hall && j < 0.0) && qd > -0.03 * Re * Re * abs(qa)) {
                float sq = sqrt(max(qd, 0.0));
                float inv = 1.0 / (abs(qa) < 1.0e-5 ? 1.0e-5 : qa);
                float ta = (-qb - sq) * inv, tb = (-qb + sq) * inv;
                for (int side = 0; side < 2; side++) {
                    float t = side == 0 ? min(ta, tb) : max(ta, tb);
                    float z = oz + d.z * t;
                    if (t < 0.02 || t > wall || abs(z) > H + 3.0 * w || abs(t - was) < 0.5 * w) continue;
                    was = t;
                    vec3 p = vec3(o.xy + d.xy * t, z);
                    float th = atan(p.y, p.x) - phase, lean = atan(s * z / a);
                    float fog = hall ? exp(-0.07 * max(t - 2.0, 0.0) - 0.22 * max(o.z + d.z * t + H, 0.0)) * (1.0 - smoothstep(9.0, 17.0, t)) : exp(-0.13 * t / wide) * (1.0 - smoothstep(0.35, 0.9, t * abs(d.z) / (2.0 * float(storeys) * H)));
                    float gone = t - gFront;
                    float wave = exp(-0.12 * gone * gone) * gRingOn * 0.75;
                    vec2 g = vec2(th - lean, th + lean) * N / RT_TAU;
                    float base = gTone + 0.04 * float(rank) + 0.10 * (own - 0.5) * dive;
                    vec3 dyeA = ink(base), dyeB = ink(base + gOther), dyeC = ink(base + gAccent);
                    for (int k = 0; k < 2; k++) {
                        float f = k == 0 ? 1.0 : -1.0;
                        float gk = k == 0 ? g.x : g.y;
                        // Of the rods nearest on the wall, the one that the ray passes closest.
                        float n = 0.0, best = 1.0e3;
                        vec2 cs = vec2(1.0, 0.0);
                        for (int c3 = -1; c3 < 2; c3++) {
                            float n3 = floor(gk + 0.5) + float(c3), an = n3 / N * RT_TAU + phase;
                            vec2 cs3 = vec2(cos(an), sin(an));
                            vec3 D3 = vec3(-f * s * cs3.y, f * s * cs3.x, 1.0), m3 = vec3(a * cs3, zc) - o, x3 = cross(d, D3);
                            float d3 = abs(dot(m3, x3)) * inversesqrt(max(dot(x3, x3), 1.0e-6));
                            if (d3 < best) { best = d3; n = n3; cs = cs3; }
                        }
                        if (abs(n - (k == 0 ? done.x : done.y)) < 0.5) continue;
                        if (k == 0) done.x = n; else done.y = n;
                        if (best > 4.0 * w) continue;
                        vec3 P = vec3(a * cs, zc);
                        vec3 D = normalize(vec3(-f * s * cs.y, f * s * cs.x, 1.0));
                        float id = hash1(mod(n, N) + 31.0 * float(k) + 7.0 * float(q));
                        float note = sndChroma(floor(id * 12.0)) * gAwake;
                        float tr;
                        bool first = f * flip > 0.0;
                        vec4 c = rod(o, d, P, D, w, id, (0.25 + 1.5 * k0) * 1.4 * note * note + 0.9 * wave + 0.25, run + n / N * 2.0, first ? dyeA : dyeB, dyeC, H, tr);
                        c.rgb *= dim * (1.0 + 1.6 * wave) * (side == 0 || !hall ? 1.0 : 0.75);
                        c = vec4(c.rgb * fog + gHaze * c.a * (1.0 - fog), c.a);
                        c *= there * smoothstep(0.06, 0.40, tr) * smoothstep(0.0, 0.05, fog);
                        put(tr, c);
                        if (c.a > 0.97) wall = min(wall, tr + 2.0 * w);
                    }
                    // The panes between the rods sound, and are laced by the same lines, closer.
                    float slant = max(abs(dot(d, normalize(vec3(p.xy, -s * s * z)))), 0.08);
                    vec2 fine = vec2(gPx * t / slant * N / (RT_TAU * length(p.xy)));
                    float close_ = 1.0 + floor(uSpawn * 2.0 + 0.001);
                    float lace = laces(g * close_, fine * close_, 0.4 + 1.2 * k1);
                    vec2 cell = floor(g);
                    float pid = hash1(mod(cell.x, N) * 3.0 + mod(cell.y, N) * 7.0 + 13.0 * j);
                    float sound = sndChroma(floor(pid * 12.0)) * gAwake;
                    sound *= sound;
                    vec2 mid = abs(fract(g) - 0.5) * 2.0;
                    float heart = 1.0 - max(mid.x, mid.y);
                    vec3 pane = ink(base - 0.08 + 0.06 * pid) * (lace * (0.03 + 0.12 * gTreb) + sound * 0.55 * heart + 0.02 + 0.30 * wave * lace);
                    float knot = exp(-15.0 * dot(1.0 - mid, 1.0 - mid));
                    pane += (dyeC + 0.3) * knot * gSnare * 1.1;
                    float inS = smoothstep(H, H - 0.6 * w, abs(z)) * there * fog * (rank == 0 ? 1.0 : dim) * smoothstep(0.1, 0.6, t);
                    if (hall) {
                        // In the field the panes are dark glass, and one does not see through them: every tower is a well.
                        float deep = max(z + H, 0.0) + max(j, 0.0) * 2.0 * H;
                        vec3 wellN = normalize(vec3(p.xy, -s * s * z));
                        if (dot(wellN, d) > 0.0) wellN = -wellN;
                        pane += ink(base + 0.10 * pid) * (0.06 + 0.30 * max(dot(wellN, gLamp), 0.0) + 0.25 * sound) * (0.4 + 0.6 * heart) + ink(gTone + gAccent) * 0.10 * smoothstep(0.5, 3.0, deep);
                        // Where it is seen edge on, at the waist, one looks past it.
                        float solid = smoothstep(0.03, 0.16, abs(dot(wellN, d))) * (1.0 - smoothstep(9.0, 17.0, t)) * there;
                        put(t + 1.0e-3, vec4(pane * fog + gHaze * (1.0 - fog), 0.97) * solid * smoothstep(H, H - 0.6 * w, abs(z)));
                        if (solid > 0.97 && abs(z) < H - 0.6 * w) wall = min(wall, t + 3.0 * w);
                    } else put(t + 1.0e-3, vec4(pane, 0.10 + 0.25 * sound * heart) * inS);
                }
            }
            // The ring between this storey and the next: a tube of metal, with a bead where the rods meet it.
            if (leave > 0.02 && leave < wall) {
                vec3 m = vec3(0.0, 0.0, zc + way * H) - o;
                float t = clamp(leave, t0, t1 + 1.0);
                vec3 near = vec3(0.0);
                for (int i = 0; i < 3; i++) {
                    vec3 v = d * t - m;
                    near = vec3(v.xy * Re * inversesqrt(max(dot(v.xy, v.xy), 1.0e-6)), 0.0);
                    t = dot(m + near, d);
                }
                float a2 = atan(near.y, near.x);
                vec2 foot = abs(fract((a2 - phase + vec2(-psi, psi)) * N / RT_TAU + 0.5) - 0.5);
                float arc = min(foot.x, foot.y) * RT_TAU / N * Re;      // the way along the ring to the nearest rod's foot
                float px = gPx * t, bead = sqrt(max(1.0 - arc * arc / ((hall ? 2.2 : 3.6) * w * w), 0.0));
                float wr = max(0.75 * w, (hall ? 1.5 : 1.9) * w * bead);
                vec3 v = d * t - m - near;
                float dist = length(v);
                float on = smoothstep(wr + px, max(wr - px, 0.0), dist) * min(1.0, wr / px);
                if (t > 0.03) {
                    float fog = hall ? exp(-0.07 * max(t - 2.0, 0.0) - 0.22 * max(o.z + d.z * t + H, 0.0)) * (1.0 - smoothstep(9.0, 17.0, t)) : exp(-0.13 * t / wide) * (1.0 - smoothstep(0.35, 0.9, t * abs(d.z) / (2.0 * float(storeys) * H)));
                    vec3 dye = ink(gTone + gAccent + 0.05 * float(rank));
                    vec3 T = normalize(vec3(-near.y, near.x, 0.0)), sd = normalize(cross(T, d));
                    float x = clamp(dot(v, sd) / wr, -1.0, 1.0);
                    vec3 oe = normalize(cross(sd, T));
                    if (dot(oe, d) > 0.0) oe = -oe;
                    vec3 n = normalize(sd * x + oe * sqrt(max(1.0 - x * x, 0.0)));
                    vec3 e2 = reflect(d, n);
                    float key = max(dot(n, gLamp), 0.0), shine = pow(max(dot(e2, gLamp), 0.0), 36.0);
                    float band = smoothstep(-0.15, 0.10, e2.y + 0.3 * e2.x) * smoothstep(0.75, 0.15, e2.y + 0.3 * e2.x);
                    vec3 steel = mix(dye, vec3(0.55, 0.62, 0.80), 0.55);
                    vec3 c = steel * (0.02 + 0.14 * key * key + 0.42 * band) + dye * 0.35 * x * x * x * x + (0.6 + 0.4 * dye) * shine * 1.2;
                    c += (dye + 0.35) * smoothstep(0.2, 0.9, bead) * (0.05 + 1.1 * gHat) * (1.0 - x * x);
                    float gone = t - gFront;
                    c *= dim * (1.0 + 1.0 * exp(-0.12 * gone * gone) * gRingOn);
                    c = c * fog + gHaze * (1.0 - fog);
                    float halo = 0.10 * exp(-max(dist - wr, 0.0) / wr) * (0.3 + gHat) * dim * fog;
                    put(t, vec4(c * on + dye * halo, on) * there * smoothstep(0.06, 0.40, t) * smoothstep(0.0, 0.05, fog));
                }
            }
            if (leave >= t1) break;
            t0 = max(leave, t0);
            j += way;
        }
    }

    // ---- what is strung through the tower: tubes and cables, storey by storey, and sparks off the rings ----
    float strung = 1.0 - smoothstep(0.02, 0.42, dive);
    if (strung > 0.0) {
        vec3 o = ro + vec3(0.0, 0.0, travel);
        float H = wide * 1.35, first = floor(o.z / (2.0 * H) + 0.5), low = 0.35 + 0.9 * bass * k0;
        // From the storey just behind: its cables still reach on ahead of us.
        for (int e = -1; e < 3; e++) {
            float j = first + float(e), h1 = rigHash(j), h2 = rigHash(j + 40.0), zr = (2.0 * j + 1.0) * H;
            float fade = strung * smoothstep(3.0, 1.9, float(e) + 1.0 - (o.z / (2.0 * H) + 0.5 - first)), at;
            if (fade <= 0.0) continue;
            // The tube: a chord across the ring, clear of the middle where we fly.
            float a = RT_TAU * h1 + 0.10 * gT, c = cos(a), s = sin(a);
            vec3 m = 0.62 * wide * vec3(c, s, 0.0), l = 0.72 * wide * vec3(-s, c, 0.0);
            float band = clamp(sndSpectrum(0.06 + 0.8 * h2), 0.0, 1.0);
            vec3 dye = ink(gTone + gAccent + 0.12 * h2);
            vec3 tube = rigTube(o, rd, 1.0e3, vec3(0.0, 0.0, zr) + m - l, vec3(0.0, 0.0, zr + 0.5 * H) + m + l, 0.026 * wide, gPx, dye, 0.06 + 0.94 * smoothstep(0.05, 0.70, band), at);
            put(at, vec4(tube * fade, min(0.9, 0.8 * max(tube.r, max(tube.g, tube.b))) * fade));
            // Two cables from this ring to the next.
            for (int k = 0; k < 2; k++) {
                float b = a + 1.9 + 1.7 * float(k), b2 = b + 0.9 * (h2 - 0.5);
                vec3 from_ = vec3(0.97 * wide * vec2(cos(b), sin(b)), zr), to_ = vec3(0.97 * wide * vec2(cos(b2), sin(b2)), zr + 2.0 * H);
                float sway = sin(0.9 * gT + 6.0 * h1 + 2.0 * float(k));
                vec3 sag = 0.42 * wide * low * vec3(-cos(b) + 0.35 * sway * sin(b), -sin(b) - 0.35 * sway * cos(b), 0.0);
                vec4 cab = rigCable(o, rd, 1.0e3, from_, to_, sag, 0.014 * wide, gPx, ink(gTone + gOther + 0.1 * float(k)), fract(0.5 * bars + h2 + 0.5 * float(k)), at);
                put(at, vec4(cab.rgb, max(cab.a, min(0.6, max(cab.r, max(cab.g, cab.b))))) * fade);
            }
        }
        // The sparks go over to the next ring before we reach this one, and rest while they do.
        float past = o.z / H - 2.0 * first - 0.4;
        vec3 ring_ = vec3(0.0, 0.0, (2.0 * first + (past > 0.0 ? 3.0 : 1.0)) * H);
        vec3 fly = rigSparks(o, rd, 1.0e3, ring_, 0.35 * wide, 0.65 * wide, 0.9 * uSoundTimeSped.z, gPx, ink(gTone + gAccent), gHat * (0.4 + 1.2 * k0) * strung * smoothstep(0.0, 0.3, abs(past)));
        put(max(dot(ring_ - o, rd), 0.1), vec4(fly, 0.02 * step(0.01, max(fly.r, max(fly.g, fly.b)))));
    }

    // ---- the sky: the inside of a tower too wide to see the end of ----
    vec3 sd = rd;
    float ro2 = length(sd.xy) + 1.0e-4;
    float hz = sd.z / ro2, rise = log(abs(hz) + sqrt(hz * hz + 1.0)) * sign(hz);
    float th = atan(sd.y, sd.x) + 0.04 * bars;
    float bent = rise * 1.6 + 0.4 * neonFlow() * sin(2.0 * th + 0.4 * gT) + 0.25 * sin(3.0 * th + rise - 0.3 * gT) * 0.5;
    vec2 g = vec2(th * 12.0 / RT_TAU + bent, th * 12.0 / RT_TAU - bent) + vec2(0.12, -0.12) * gT;
    float fs = gPx * 12.0 / RT_TAU / ro2;
    vec2 cell = floor(g);
    float cid = hash1(mod(cell.x, 12.0) * 3.0 + mod(cell.y, 12.0) * 5.0);
    float band = sndSpectrum(0.06 + 0.8 * cid);
    vec2 mid = abs(fract(g) - 0.5) * 2.0;
    float heart = 1.0 - max(mid.x, mid.y);
    float swell = 0.5 + 0.5 * sin(3.0 * th + 1.5 * rise - 0.35 * gT);
    float end = (0.55 * exp(-11.0 * ro2) + 0.08 * exp(-3.0 * ro2)) * (1.0 - dive);
    vec3 sky = ink(gTone + gOther + 0.10 * swell) * (0.02 + 0.03 * swell + 0.12 * heart * band);
    // Rods over and under one another, in them rods three times as close, and so on.
    float left = 1.0, dim = 0.62;
    vec2 g2 = g;
    for (int i = 0; i < 3; i++) {
        float p2 = fs * pow(3.0, float(i)), keep = 1.0 - smoothstep(0.10, 0.35, p2);
        // Too fine to be seen one by one: their mean.
        sky += left * (1.0 - keep) * dim * 0.16 * mix(ink(gTone + 0.02), ink(gTone + gOther), 0.5 + 0.3 * sin(3.0 * rise));
        left *= mix(0.4, 1.0, keep);
        if (keep <= 0.0) break;
        vec2 h = (fract(g2 + 0.5) - 0.5) / 0.13, on = smoothstep(vec2(1.0 + p2 / 0.13), vec2(1.0 - p2 / 0.13), abs(h)) * keep;
        vec2 id = floor(g2 + 0.5);
        bool over = mod(id.x + id.y, 2.0) < 0.5;
        for (int k = 0; k < 2; k++) {
            bool one = (k == 0) == over;
            float x = one ? h.x : h.y, c = one ? on.x : on.y;
            float n = one ? id.x : id.y;
            float lit = sqrt(max(1.0 - x * x, 0.0)) * (0.35 + 0.65 * smoothstep(-1.0, 0.8, x)) + 0.8 * pow(max(1.0 - abs(x - 0.35) * 1.6, 0.0), 4.0);
            float loud = sndSpectrum(0.06 + 0.8 * hash1(mod(n, 12.0 * pow(3.0, float(i))) + (one ? 3.0 : 50.0)));
            sky += left * c * dim * ink(gTone + (one ? 0.02 : gOther) + 0.05 * swell) * lit * (0.10 + 0.30 * swell + 0.7 * loud) * 0.8;
            left *= 1.0 - 0.94 * c;
        }
        dim *= 0.45 + 0.6 * k1;
        g2 *= 3.0;
    }

    if (dive > 0.0 && rd.z < 0.26) {
        // Over the edge of the field stand more towers, storey on storey, before a glow of light.
        float up_ = 0.25 - sd.z / ro2, az = atan(sd.y, sd.x) / RT_TAU;
        vec3 far = ink(gTone + 0.05) * 0.05 + ink(gTone + gAccent) * (0.20 * exp(-max(up_, 0.0) * 5.0) + 0.05 * exp(-max(up_, 0.0) * 1.6)) * (0.6 + 0.6 * bass);
        far += sky * 0.30;
        for (int i = 1; i >= 0; i--) {
            float m = i == 0 ? 17.0 : 31.0, a3 = az * m + 0.37 * float(i), id = mod(floor(a3), m);
            float x = (fract(a3) - 0.5) * RT_TAU / m, own = hash1(id + 40.0 * float(i));
            float tall = (i == 0 ? 0.30 : 0.42) + 0.30 * own + 0.35 * smoothstep(0.05, 0.75, sndSpectrum(0.05 + 0.8 * own)) * k0;
            float hs = tall / 3.0, st = floor(up_ / hs), v = fract(up_ / hs) * 2.0 - 1.0;
            float w2 = 0.40 * RT_TAU / m * (1.0 - 0.17 * st) * sqrt(0.30 + 0.70 * v * v);
            float px = gPx * 1.5, y = x / w2;
            if (st < 0.0 || st > 2.0 || abs(y) > 1.0) continue;
            float lean = atan(1.53 * v), u = asin(clamp(y, -0.999, 0.999)), c2 = sqrt(1.0 - y * y);
            float n = 9.0 / RT_TAU, fine = max(px * n / (w2 * max(c2, 0.15)), 0.05);
            vec4 g4 = vec4(u - lean, u + lean, 3.1415927 - u - lean, 3.1415927 - u + lean) * n + 0.1 * gT;
            vec4 h4 = smoothstep(vec4(fine * 1.6), vec4(fine * 0.3), abs(fract(g4 + 0.5) - 0.5)) * min(1.0, 0.10 / fine);
            float ring = smoothstep(0.10, 0.03, 1.0 - abs(v)) + smoothstep(2.0 * px / w2 + 0.05, 0.0, 1.0 - abs(y));
            float haze = i == 0 ? 1.0 : 0.55;
            far *= 1.0 - 0.65 * haze;
            far += haze * (ink(gTone + 0.03) * (h4.x + 0.35 * h4.z) + ink(gTone + gOther) * (h4.y + 0.35 * h4.w) + ink(gTone + gAccent) * ring * 0.8) * (0.50 + 0.35 * exp(-up_ * 3.0));
        }
        sky = mix(sky, far, dive * smoothstep(0.26, 0.17, rd.z));
    }
    sky += ink(gTone) * 0.03;
    float sw = 30.0 * (1.0 - sqrt(kick)) - 12.0;
    sky *= 1.0 + 1.2 * gRingOn * exp(-0.5 * (abs(rise) * 6.0 - sw) * (abs(rise) * 6.0 - sw));
    sky *= (1.0 + 0.8 * uBackLayer) * mix(0.34, 0.75, dive);

    vec3 col = vec3(0.0);
    float thr = 1.0;
    for (int i = 0; i < RT_HITS; i++) {
        if (i >= gHits || thr < 0.01) break;
        col += thr * gHit[i].rgb;
        thr *= 1.0 - clamp(gHit[i].a, 0.0, 1.0);
    }
    col += thr * sky;
    // The far end of the tunnel is light, and it lies over what stands before it.
    col += ink(gTone + gAccent) * end * (0.5 + 0.7 * bass);
    fragColor = vec4(neonFinish(col, 1.2), 1.0);
}

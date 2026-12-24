#version 300 es
#define VIEW_OWNS_SHAPE
precision highp float;
precision highp int;
precision highp sampler2D;

in vec2 vUv;
out vec4 fragColor;

//#include lib_scene_uniforms
//#include lib_scene_motion
//#include lib_camera
//#include lib_palette
//#include lib_scene_grade

// Kaleido: cut glass tumbling in oil between curved mirrors, whose images shrink without end into a glittering rim.
//
// Fractal family: a group of mirrors (inversions in circles). Two straight mirrors stand at an angle, a third is an arc
// that bulges in between them, a fourth is a round bead in the middle. A point is thrown from mirror to mirror until it
// lies between them all (fold()); every throw is one image of an image. Where the arc meets the rim at a right angle the
// images fill the round window; where the bead touches the arc they are Apollonius' packing. Nothing asks that the angles
// divide a turn: the mirrors open and close like those of a real kaleidoscope, and the images grow out of the seams.
//
// The window is laid on a ball and we look from inside it, so the rim is a circle, a horizon or a wall by turns.
//
// THE GLASS is solid: every piece is cut by planes (cut()), a ray goes in by one facet and out by another, and between
// crossed polarisers the way between them is its colour, as with mica. A piece lies, slides, tips over and falls to its
// next place with a small swing, one after the other, on the beat.
//
// THE DROP: the bead swells until it touches the arc. Each image breaks up into a packing of round windows, the pieces
// stretch to needles, and we fly along the mirrors.
//
// ---- audio ------------------------------------------------------------------
//
//   beats      each lets some pieces go: they tip, fall and settle
//   bass       bends the mirrors
//   kick       a front of light that runs from image to image out to the rim
//   snare      lights the edges of the mirrors
//   mids       turn the polariser: all colours of the glass move on
//   hats       the cut edges glint
//   notes      each lights the pieces that belong to it
//   build      one mirror more to the turn with every bar, and the bead opens
//   drop       the packing
//
// ---- controls ---------------------------------------------------------------
//
//   PULSE Tumble, TEXTURE Cane work, FLOW Turning, TONE Polariser, BUILD Mirrors, SPACE Window
//
// Speed runs light and oil. Morph turns chips into needles, Warp and Turbulence stir the oil, Spawn adds glass, Fractal
// opens the bead, Front layer brings bubbles, Back layer the light behind.
//
// Written from the geometry; no code was taken from any published shader.

#define KL_TAU 6.2831853
#define KL_PI 3.1415927
#define KL_INKS 16
#define KL_BACK 5
#define KL_PIECES 14

vec3 gInk[KL_INKS];

vec3 ink(float x) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float u = fract(x) * 16.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(u - k), 0.0), b = max(1.0 - abs(u - 4.0 - k), 0.0), c = max(1.0 - abs(u - 8.0 - k), 0.0), d = max(1.0 - abs(u - 12.0 - k), 0.0);
    a.x += max(u - 15.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c + mat4x3(gInk[12], gInk[13], gInk[14], gInk[15]) * d;
}

mat2 rot(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }
vec3 hash3(float n) { return fract(sin(vec3(n, n + 17.3, n + 41.7) * vec3(12.9898, 39.346, 73.156)) * 43758.5453); }

/** From one resting place to the next: slow to let go, then a fall that swings past and settles. s 0..1 */
float fall(float s) {
    s = clamp(s, 0.0, 1.0);
    return 1.0 - exp(-5.0 * s) * (cos(7.5 * s) + 0.667 * sin(7.5 * s)) * (1.0 - s * s * s);
}

mat3 turn(vec3 a, float t) {
    float c = cos(t), s = sin(t);
    vec3 b = a * (1.0 - c);
    return mat3(a.x * b + vec3(c, s * a.z, -s * a.y), a.y * b + vec3(-s * a.z, c, s * a.x), a.z * b + vec3(s * a.y, -s * a.x, c));
}

/** The light behind the cell: gas folded by its own swirl. rgb. */
vec3 lamp(vec2 p, float t, float foot) {
    vec2 q = p * 1.5;
    float w = 0.0, amp = 1.0, sum = 0.0;
    for (int i = 0; i < 5; i++) {
        q = rot(1.1) * q * 1.4 + vec2(0.3 * t, -0.2 * t) * amp;
        q += (0.60 + 0.5 * uWarp + 0.4 * uTurbulence) * sin(q.yx * 1.2 + vec2(t * 0.7, 1.7 - t * 0.5) + 1.4 * w);
        w += amp * sin(q.x + 0.6 * q.y);
        sum += amp;
        amp *= mix(0.62, 0.3, smoothstep(0.03, 0.2, foot));
    }
    w /= sum;
    float v = 0.5 + 0.5 * sin(w * 5.0 + 0.5 * p.x);
    float vein = 1.0 - smoothstep(0.0, 0.16 + 3.0 * foot, abs(sin(w * 9.0 - 0.6 * t)));
    vec3 c = mix(ink(0.02 + 0.14 * w), ink(0.46 + 0.14 * w), smoothstep(0.30, 0.90, v)) * (0.16 + 0.84 * v * v);
    return c + ink(0.28 + 0.2 * w) * vein * vein * (0.12 + 0.45 * v);
}

/** A slice of flower cane: petals round a heart, and in each petal a smaller flower. x what colour, y how light, z 0 clear 1 glass */
vec3 cane(vec2 p, float foot, float fine) {
    vec3 o = vec3(0.0);
    float grow = 1.0;
    for (int i = 0; i < 2; i++) {
        float n = i == 0 ? 7.0 : 5.0, r = length(p), a = atan(p.y, p.x + 1e-5);
        float edge = 0.62 + 0.22 * cos(n * a), k = foot * grow;
        float petal = smoothstep(0.03 + k, -0.03 - k, r - edge);
        float vein = smoothstep(0.05 + k, 0.0, abs(r - edge * 0.72)) + smoothstep(0.05 + k, 0.0, abs(r - edge));
        float w = (i == 0 ? 1.0 : fine) * smoothstep(0.35, 0.10, k);
        o = mix(o, vec3(0.30 * float(i) + 0.25 * r, 0.35 + 0.65 * vein, 1.0), petal * w * (i == 0 ? 0.75 : 0.9));
        // Into the petal next to the point.
        float s = KL_TAU / n, c = floor(a / s + 0.5) * s;
        p = (rot(c) * p - vec2(0.52, 0.0)) * 5.0;
        grow *= 5.0;
    }
    return o;
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    float live = clamp(SND_PRESENCE, 0.0, 1.0), pump = 2.0 * k0;
    float kick = min(sndShaped(clamp(SND_KICK_ENV, 0.0, 1.0)), 1.0) * live;
    float snare = min(sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)), 1.0) * live;
    float hat = clamp(0.6 * sndShaped(SND_HAT_ENV) + 0.4 * sndLevel(SND_TREBLE_ATT), 0.0, 1.2) * live;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.3) * live, mt = uSoundTimeSped.y;
    float bars = SND_BAR_COUNT + mix(clamp(SND_BAR_PHASE, 0.0, 1.0), smoothstep(0.0, 1.0, SND_BAR_PHASE), 0.45);
    float beats = SND_BEAT_COUNT + clamp(SND_BEAT_PHASE, 0.0, 1.0);
    float drop = SND_IN_DROP, held = SND_IN_BUILD, sect = SND_SECTION_GLIDE;
    float climb = min(SND_CLIMB, 5.0), stage = floor(climb) + smoothstep(0.0, 0.6, fract(climb));

    float tone = 1.80 + 0.60 * (k3 - 0.5) + 0.17 * sect + 0.035 * bars + 0.02 * climb * held - 0.22 * drop;
    for (int i = 0; i < KL_INKS; i++) {
        float x = float(i) / float(KL_INKS);
        float t = tone + 0.16 * sin(KL_TAU * x) + mix(0.44, 0.51, drop) * smoothstep(0.30, 0.45, x) * smoothstep(0.88, 0.74, x);
        vec3 c = 0.5 + 0.5 * cos(KL_TAU * (vec3(0.0, 0.31, 0.63) + t));
        c = mix(c, c * c * (3.0 - 2.0 * c), 0.8);
        gInk[i] = mix(c, pal(t), mix(0.2, 0.85, clamp(uPalLutMix, 0.0, 1.0)));
    }

    // ---- the mirrors ------------------------------------------------------------------------------------------------
    float few = 0.5 + 0.5 * cos(KL_PI * sect);
    float n = mix(4.0, 5.0, few) + stage * held + 4.0 * (k4 - 0.5);
    n = max(mix(n, 4.0 + 3.0 * max(k4 - 0.5, 0.0), drop), 2.5);
    float al = KL_PI / n, sa = sin(al), ca = cos(al);
    // How the arc leans: at 1 it touches its neighbour on the rim.
    float lean = clamp(0.93 + 0.05 * sin(0.7 * bars) + 0.05 * (bass - 0.5) * pump, 0.0, 1.0);
    lean = mix(max(lean, sa + 0.12), 0.94, drop);
    float root = 1.0 / sqrt(lean * lean - sa * sa);
    vec2 arc = vec2(lean * root, 0.0);
    float ar = sa * root, near = arc.x - ar;
    float bead = near * clamp(0.13 * held * climb + 0.45 * uFractal + 0.18 * (0.5 + 0.5 * sin(0.9 * bars)) + 0.15 * (k4 - 0.5), 0.0, 0.8);
    bead = max(mix(bead, near * (0.74 + 0.08 * sin(0.8 * bars)), drop), 0.004);
    float reach = arc.x * ca - sqrt(max(arc.x * arc.x * ca * ca - 1.0, 0.0));

    // ---- where we look from -------------------------------------------------------------------------------------------
    float sway = mix(0.4, 1.6, k2);
    float focal = uCamFocal * mix(0.8, 1.0, clamp(uSceneView.x, 0.45, 1.0)) * (1.0 + 0.15 * uCamDolly);
    vec3 rd = normalize(uCamBasis * vec3(uv, focal));
    float px = 1.0 / (uResolution.y * max(focal, 0.2));
    float wide = exp2(1.75 + 2.2 * (0.5 - k5) + 0.45 * sin(0.55 * bars + 1.0) - 0.10 * climb * held + 0.25 * drop);
    float lookx = 0.42 * sway * sin(0.61 * bars), looky = 0.42 * sway * cos(0.47 * bars + 0.6);
    rd.xz = rot(lookx) * rd.xz;
    rd.yz = rot(looky + 0.12 * drop) * rd.yz;
    vec2 num = wide * (rot(1.15 + 0.35 * sin(0.37 * bars)) * rd.xy);
    float den = 1.0 + rd.z, big = dot(num, num), sc;
    vec2 z;
    float out_ = step(den * den, big);
    // The far side of the ball is the near side again, seen in the rim.
    z = out_ > 0.5 ? num * den / max(big, 1e-6) : num / max(den, 1e-4);
    sc = wide * (out_ > 0.5 ? den * den / max(big, 1e-6) : 1.0) / max(den, 1e-4) * px;
    // A walk through the mirrors' own space: the window stays, all in it moves.
    vec2 at = (0.30 * sway + 0.10 * drop) * vec2(cos(0.83 * bars), sin(0.67 * bars));
    vec2 dn = vec2(1.0 + dot(at, z), at.x * z.y - at.y * z.x);
    float dd = dot(dn, dn);
    vec2 up = z + at;
    sc *= (1.0 - dot(at, at)) / dd;
    z = vec2(dot(up, dn), up.y * dn.x - up.x * dn.y) / dd;
    z = rot(0.11 * bars + 0.3) * z;
    // The whole window hangs askew, so that no mirror line stands upright.

    float rim = 1.0 - dot(z, z);
    float deep = log((2.0 - min(rim, 1.0)) / max(rim, 1e-4));

    // ---- from mirror to mirror ------------------------------------------------------------------------------------------
    vec2 tilt = 0.9 * uv;
    float hops = 0.0;
    int most = int(clamp(uSteps * 0.17, 6.0, 16.0));
    for (int i = 0; i < 16; i++) {
        if (i >= most) break;
        float a = atan(z.y, z.x + 1e-7), r = length(z), s = 2.0 * al;
        float b = abs(a), c = floor(b / s + 0.5) * s, f = b - c, g = abs(f), go = a - g * sign(a) * sign(f + 1e-9);
        // Turned back by go, and over if it lay on the far side.
        float flip = sign(a) * sign(f + 1e-9);
        if (a != g) {
            hops += min(floor(b / al + 1.0), 2.0) * 0.5;
            tilt = rot(go) * tilt;
            tilt.y *= flip;
        }
        z = r * vec2(cos(g), sin(g));
        vec2 e = z - arc;
        float m = dot(e, e);
        if (m < ar * ar) {
            float k = ar * ar / m;
            z = arc + e * k;
            tilt -= 2.0 * e * dot(tilt, e) / m;
            sc *= k;
            hops += 1.0;
        } else if (r < bead || r > 1.0) {
            // The bead, or the rim itself, which is a mirror for what the bead throws out.
            float k = (r > 1.0 ? 1.0 : bead * bead) / max(r * r, 1e-8);
            tilt -= 2.0 * z * dot(tilt, z) / max(r * r, 1e-8);
            z *= k;
            sc *= k;
            hops += 1.0;
        } else {
            break;
        }
    }

    // ---- the cell between them --------------------------------------------------------------------------------------
    float mid_ = 0.5 * (bead + reach), size = max(0.62 * (reach - bead), 0.08);
    vec2 heart = mid_ * vec2(cos(mix(0.62, 0.75, drop) * al), sin(mix(0.62, 0.75, drop) * al));
    size = mix(size, 0.72 * (reach - bead), drop);
    vec2 q0 = (z - heart) / size;
    float foot0 = sc / size;
    vec2 behind = rot(0.7) * q0 * 2.1 + vec2(0.35 * sin(0.4 * bars), 0.35 * cos(0.5 * bars)) + tilt * 0.25;
    behind = abs(mod(behind + 1.1, 4.4) - 2.2) - 1.1;
    vec2 lay = z / size;
    float front = 7.0 * (1.0 - sqrt(kick)), ring = deep - front;
    float wave = pump * smoothstep(0.02, 0.5, kick) * smoothstep(7.0, 4.0, front) * exp(-1.6 * ring * ring);
    float polar = 0.12 * mt + 0.10 * clamp(sndLevel(SND_MID_ATT), 0.0, 1.3) * live;
    float dim = 1.0 / (1.0 + 0.10 * hops), blur = smoothstep(0.06, 0.45, foot0);

    // The pieces, back to front: what each takes away of the light and what it adds.
    vec3 thr = vec3(1.0), add = vec3(0.0);
    vec2 bend = vec2(0.0);
    vec3 dir = normalize(vec3(tilt * 0.35, 1.0));
    float needle = clamp(0.85 * drop + 0.8 * uMorph, 0.0, 1.0);
    float swing = mix(0.35, 1.35, k0);
    for (int i = min(int(uSteps), 0); i < KL_PIECES; i++) {
        // First the next generation: the same glass, smaller, between straight mirrors of its own behind the oil.
        bool back = i < KL_BACK;
        float fi = float(i), foot = back ? 2.1 * foot0 : foot0;
        vec2 q = back ? behind : q0;
        vec3 h = hash3(fi * 3.7 + 2.0), h2 = hash3(fi * 5.1 + 9.0);
        float every = 3.0 + float(i % 3), u = (beats + fi * 1.0) / every, k = floor(u), done = fall(fract(u) * every / 2.8);
        vec3 a = hash3(k * 7.0 + fi * 31.0), b = hash3(k * 7.0 + 7.0 + fi * 31.0);
        float layer = back ? 0.35 : (fi - float(KL_BACK)) / float(KL_PIECES - KL_BACK - 1), large = mix(0.62, 0.30, layer) * (0.85 + 0.35 * h.x) * (1.0 + 0.12 * uSpawn);
        vec2 from = (a.xy - 0.5) * 1.9, to = (b.xy - 0.5) * 1.9;
        // They fall in an arc, not along a line.
        vec2 pos = mix(from, to, done) + swing * 0.35 * sin(KL_PI * clamp(done, 0.0, 1.0)) * vec2(to.y - from.y, from.x - to.x);
        pos += 0.10 * vec2(sin(0.5 * bars + 6.0 * h.x), cos(0.6 * bars + 6.0 * h.y));
        vec2 o2 = q - pos;
        // Its cut: a thick chip, a brilliant or a rod.
        float kind = float(i % 3);
        vec3 cutk = kind < 0.5 ? vec3(0.90, 0.24, 0.55) : (kind < 1.5 ? vec3(0.26, 1.15, 0.35) : vec3(0.62, 0.55, 0.95));
        cutk = mix(cutk, vec3(0.15, 1.75, 0.22), needle * (kind < 0.5 ? 0.75 : 1.0));
        if (dot(o2, o2) > large * large * (cutk.x * cutk.x + cutk.y * cutk.y) * 1.5) continue;
        vec3 axis = normalize(h2 - 0.5 + vec3(0.02, 0.0, 0.01));
        mat3 m = turn(axis, KL_TAU * h.z + (k + done) * (1.2 + 1.4 * h.y) * mix(0.6, 1.2, k0) + 0.15 * bars);
        vec3 o = m * (vec3(o2, 0.0) - dir * 3.0) / large, d = m * dir;
        // In by the last facet it meets, out by the first it leaves.
        float t0 = -1e3, t1 = 1e3, near0 = -1e3, near1 = 1e3;
        vec3 n0 = vec3(0.0), n1 = vec3(0.0);
        for (int j = 0; j < 20; j++) {
            vec3 pn;
            float r;
            if (j < 18) {
                float w = KL_TAU / 6.0 * (float(j % 6) + 0.22 * sin(float(j % 6) * 2.4 + 6.0 * h.x));
                int row = j / 6;
                float up_ = row == 0 ? 0.0 : (row == 1 ? cutk.z : -cutk.z);
                pn = normalize(vec3(cos(w), sin(w), up_));
                r = row == 0 ? cutk.x : (cutk.x * 0.86 + abs(up_) * cutk.y * 0.80) / sqrt(1.0 + up_ * up_);
            } else {
                pn = vec3(0.0, 0.0, j == 18 ? 1.0 : -1.0);
                r = cutk.y;
            }
            float dn_ = dot(pn, d), t = (r - dot(pn, o)) / (abs(dn_) < 1e-4 ? 1e-4 : dn_);
            if (dn_ < 0.0) {
                if (t > t0) {
                    near0 = t0;
                    t0 = t;
                    n0 = pn;
                } else {
                    near0 = max(near0, t);
                }
            } else {
                if (t < t1) {
                    near1 = t1;
                    t1 = t;
                    n1 = pn;
                } else {
                    near1 = min(near1, t);
                }
            }
        }
        float f = foot / large, way = t1 - t0;
        float in_ = smoothstep(0.0, 0.02 + 2.5 * f, way) * (1.0 - 0.9 * smoothstep(0.06, 0.45, foot));
        if (in_ <= 0.0) continue;
        // What grows in it: flowers across a chip, threads wound along a rod.
        vec3 p0 = o + d * t0, pm = o + d * mix(t0, t1, 0.5);
        vec3 work = kind < 0.5 ? cane(pm.xy / cutk.x * 1.05, 1.2 * f / cutk.x, k1) : vec3(0.0);
        if (kind > 0.5) {
            float th = atan(pm.y, pm.x + 1e-5) + pm.z * mix(3.0, 7.0, k1) * (h.y > 0.5 ? 1.0 : -1.0);
            float band_ = 0.5 + 0.5 * cos(3.0 * th), fine = 0.5 + 0.5 * cos(12.0 * th);
            float w = smoothstep(0.25, 0.05, f / max(length(pm.xy), 0.05));
            work = vec3(0.35 + 0.2 * band_, 0.3 + 0.9 * fine * k1, smoothstep(0.55, 0.85, band_) * w * 0.8);
        }
        work.z = min(work.z * 1.7 * k1, 1.0);
        float note = sndChroma(mod(fi * 5.0, 12.0));
        note *= note * live * pump;
        // Between crossed polarisers the colour is the thickness, and the strain that the cutting left: rings along the edges.
        float strain = dot(pm.xy, pm.xy) / (cutk.x * cutk.x);
        float grey = way * mix(0.35, 0.60, h.y) + polar + 0.11 * fi + 0.25 * dot(n0, n1) + (kind < 0.5 ? 0.62 : 0.30 + 0.35 * drop) * strain * strain;
        vec3 stain = ink(grey);
        vec3 take = mix(vec3(1.0), 0.03 + 1.20 * stain * stain, clamp(0.55 + 0.35 * way, 0.0, 0.94));
        vec3 back0 = n0 * m, back1 = n1 * m;
        bend += (back0.xy + back1.xy) * 0.30 * in_;
        // The facets: each has its own light from the side, brighter at a grazing look.
        float fre = 0.06 + 0.94 * pow(1.0 - clamp(-dot(n0, d), 0.0, 1.0), 4.0);
        vec3 mir = reflect(dir, back0);
        float win = smoothstep(0.55, 0.98, dot(mir, normalize(vec3(-0.5, 0.75, -0.55)))) + 0.7 * smoothstep(0.7, 1.0, dot(mir, normalize(vec3(0.8, -0.3, -0.5))));
        float seam = exp(-pow((t0 - near0) / (0.020 + 1.6 * f), 2.0)) + 0.5 * exp(-pow((near1 - t1) / (0.020 + 1.6 * f), 2.0));
        float lip = smoothstep(0.16 + 3.0 * f, 0.0, way);
        vec3 own = stain * (0.10 + 0.55 * note + 0.8 * wave) + ink(grey + 0.4) * fre * 0.5;
        own += (0.35 * win + seam * (0.22 + 0.55 * hat)) * mix(vec3(1.0), ink(grey + 0.15), 0.55);
        own += stain * lip * 0.30;
        // A light in the heart of the stone, stronger once the packing opens.
        own += ink(0.52 + 0.08 * fi) * exp(-3.0 * dot(pm.xy, pm.xy) / (cutk.x * cutk.x)) * (0.10 + 0.42 * drop);
        if (back) own *= 0.55;
        vec3 paint = mix(0.6, 1.7, k1) * ink(0.10 * fi + work.x + 0.5) * work.y * (0.55 + 0.8 * note + 0.6 * wave);
        thr *= mix(vec3(1.0), take * (1.0 - 0.7 * work.z), in_);
        add = mix(add, add * take * (1.0 - 0.75 * work.z) + own * (1.0 - 0.5 * work.z) + paint * work.z, in_);
    }
    vec3 bk = growBackdrop(vec3(lay * mix(1.1, 1.8, drop) + bend, 0.0), 0.10);
    vec3 light = lamp(bk.xy + vec2(0.0, 0.07 * hops), mt * 0.5, foot0) * (0.9 + 0.7 * uBackLayer) + ink(0.50 + 0.12 * sin(1.3 * bk.x + bars)) * drop * 0.07;
    // Behind the oil a floor of flower canes, each turned its own way.
    vec2 fl = (rot(0.6) * bk.xy + 0.06 * bars) * 1.7, fc = floor(fl) + 0.5;
    vec3 fh = hash3(dot(fc, vec2(7.0, 57.0)));
    float open_ = 0.75 + 0.25 * sin(KL_TAU * fh.z + 0.9 * bars);
    vec3 bloom = cane(rot(KL_TAU * fh.x + (fh.y - 0.5) * bars) * (fl - fc) * 2.0 / open_, 4.0 * foot0, 1.0);
    light = mix(light, ink(0.44 + bloom.x + 0.3 * fh.z + 0.07 * hops) * bloom.y * (0.85 + 0.4 * wave), bloom.z * min(1.5 * k1, 1.0));
    vec3 col = light * thr * 1.15 + add;

    // Bubbles in the oil, before the glass.
    vec2 bp = q0 * 1.3 + vec2(0.10 * sin(2.0 * q0.y + mt), -0.22 * mt) + tilt * 0.12, bc = floor(bp) + 0.5;
    vec3 bh = hash3(dot(bc, vec2(13.0, 71.0)));
    vec2 bo = bp - bc - 0.45 * (bh.xy - 0.5);
    float br = (0.05 + 0.13 * bh.z * bh.z) * (0.75 + 0.6 * uFrontLayer), bd = length(bo) / br, bf = 1.3 * foot0 / br;
    float ball = smoothstep(1.0 + bf, 1.0 - bf, bd) * smoothstep(0.7, 0.2, bf) * smoothstep(0.35, 0.55, bh.z + 0.4 * uFrontLayer);
    float glint = smoothstep(0.35 + bf, 0.10, length(bo / br - vec2(-0.35, 0.40)));
    col = mix(col, col * (0.45 + 0.9 * (1.0 - bd * bd)) + ink(0.2 * bh.x + 0.5) * smoothstep(0.55, 1.0, bd) * 0.55 + glint * (0.4 + 0.5 * hat), ball * 0.85);

    // ---- the mirrors' edges and the rim ---------------------------------------------------------------------------------
    float e0 = abs(z.y), e1 = abs(dot(z, vec2(sa, -ca))), e2 = abs(length(z - arc) - ar), e3 = abs(length(z) - bead);
    float edge = min(e2, e3);
    float lines = smoothstep(2.2, 0.4, edge / max(sc, 1e-5)) * smoothstep(0.35, 0.05, foot0);
    float halo = exp(-edge / (0.02 * size + sc)) * smoothstep(0.35, 0.05, foot0);
    float soft_ = smoothstep(1.8, 0.2, min(e0, e1) / max(sc, 1e-5)) * smoothstep(0.2, 0.03, foot0);
    col += ink(0.55 + 0.06 * hops) * (lines * (0.35 + 1.1 * snare) + halo * (0.08 + 0.35 * snare) + 0.12 * soft_);
    vec3 dust = ink(0.25 + 0.03 * deep) * 0.55 + ink(0.6) * 0.25;
    col = mix(col * dim, dust * (0.55 + 0.5 * bass), blur);
    col += ink(0.48 + 0.04 * deep) * wave * 0.30;

    col *= 1.0 - 0.22 * smoothstep(0.8, 2.1, length(uv));
    col = max(col, 0.0) * 1.45;
    col *= mix(1.0, smoothstep(0.0, 0.5, max(col.r, max(col.g, col.b))), 0.45);
    col = col / (1.0 + 0.5 * max(col.r, max(col.g, col.b)));
    fragColor = vec4(grade(col * 1.22), 1.0);
}

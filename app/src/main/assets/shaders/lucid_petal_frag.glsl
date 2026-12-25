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

// Lucid Petal: a flower of three petals with only one side, turning through itself, with the same flower inside it and round it.
//
// Fractal family: Boy's surface, nested in itself without end, its skin ruled with lines within lines.
//
// Boy's surface is a skin without an inside or an outside that closes up by passing through itself three ways. Apery found
// it as a family of ellipses, one for every angle u, and one number (al) bends that family: at 0 it is Steiner's Roman
// surface, a tight knot of four lobes; at 1 it is Boy's surface; past the root of two its three petals open through infinity
// and come back from the other side. Every member is the zero set of one polynomial of degree six, so no light is marched here:
// along a line of sight the polynomial is written out (peAlong) and all its zeros are found between those of its slopes
// (peZeros), which gives every sheet of glass exactly, however thin. At each the angle u and the place v on its ellipse are
// worked out backwards (peWhere) and the rulings are drawn in them. Copies of the flower grow out of its heart for ever.
//
// ---- audio ------------------------------------------------------------------
//
//   bass       the petals swell
//   kick       a ring runs over the skin from the pole outward
//   snare      each flower is thrown round against the one inside it and springs back
//   mids       wind the rulings into spirals
//   notes      twelve great rulings on every petal, each lit by its own note
//   hats       the finest rulings glint
//   pitch      the height of the light
//   build      with every bar the petals open wider, and another size of ruling comes out
//   drop       the petals open through infinity: we are inside, and the sheets sweep past on every side
//   section    another key of colour, another way in
//
// ---- the six knobs ----------------------------------------------------------
//
//   PULSE    Swell        how far the music pushes the petals
//   TEXTURE  Rulings      clear glass .. lines within lines within lines
//   FLOW     Spiral       rulings wound one way .. straight .. wound the other way
//   TONE     Nectar       turns the hues
//   BUILD    Opening      a tight knot .. petals flung wide open
//   SPACE    Depth        near the heart .. far outside the flower
//
// Morph and Turbulence unsettle the bending, Warp waves the rulings, Fractal draws more of them, Spawn thickens the glass,
// Front layer enlarges the flower, Back layer lights the outermost one.
//
// Written from scratch; the parametrisation is F. Apery's (1986), the polynomial was worked out from it for this file.
// No code was taken from any published shader.

#define PE_PI 3.14159265
#define PE_TAU 6.2831853
/** How much larger each flower is than the one inside it. */
#define PE_LN 1.15
#define PE_FLOWERS 3
#define PE_SHEETS 9

vec3 gInk[12];
float gTime;

vec3 peInk(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    vec3 x = vec3(0.0, 4.0, 8.0) - fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x.x + k), 0.0), b = max(1.0 - abs(x.y + k), 0.0), c = max(1.0 - abs(x.z + k), 0.0);
    a.x += max(-x.z - 3.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}

mat2 peRot(float a) {
    float c = cos(a), s = sin(a);
    return mat2(c, -s, s, c);
}

/** Boy's surface bent by al, at the angle u and the place v on that ellipse. */
vec3 peSkin(float u, float v, float al) {
    float c2 = cos(v), s2 = sin(2.0 * v);
    c2 *= c2;
    float w = 2.0 - al * 1.4142136 * sin(3.0 * u) * s2;
    w = abs(w) < 1e-3 ? 1e-3 : w;
    return vec3(1.4142136 * c2 * cos(2.0 * u) + cos(u) * s2, 1.4142136 * c2 * sin(2.0 * u) - sin(u) * s2, 3.0 * c2) / w;
}

/** The product of two cubics, added to p. */
void peCubes(vec4 a, vec4 b, inout float p[7]) {
    p[0] += a.x * b.x;
    p[1] += a.x * b.y + a.y * b.x;
    p[2] += a.x * b.z + a.y * b.y + a.z * b.x;
    p[3] += a.x * b.w + a.y * b.z + a.z * b.y + a.w * b.x;
    p[4] += a.y * b.w + a.z * b.z + a.w * b.y;
    p[5] += a.z * b.w + a.w * b.z;
    p[6] += a.w * b.w;
}

vec4 peUp(vec3 a, vec2 b) {
    return vec4(a.x * b.x, a.x * b.y + a.y * b.x, a.y * b.y + a.z * b.x, a.z * b.y);
}

/** The polynomial of the surface along o + d t: p[k] belongs to t to the k. */
void peAlong(vec3 o, vec3 d, float al, out float p[7]) {
    float a2 = al * al;
    vec2 x = vec2(o.x, d.x), y = vec2(o.y, d.y), z = vec2(o.z, d.z);
    vec3 xx = vec3(x.x * x.x, 2.0 * x.x * x.y, x.y * x.y);
    vec3 yy = vec3(y.x * y.x, 2.0 * y.x * y.y, y.y * y.y);
    vec3 zz = vec3(z.x * z.x, 2.0 * z.x * z.y, z.y * z.y);
    vec3 q = xx + yy;
    vec4 T = peUp(xx - 3.0 * yy, x), U = peUp(3.0 * xx - yy, y);
    vec4 qz = peUp(q, z), z3 = peUp(zz, z);
    vec4 z2 = vec4(zz, 0.0);
    vec2 h = vec2(1.0 - z.x, -z.y);
    vec4 h3 = peUp(vec3(h.x * h.x, 2.0 * h.x * h.y, h.y * h.y), h);
    for (int i = 0; i < 7; i++) p[i] = 0.0;
    peCubes(z3, h3 * -0.3333333, p);
    peCubes(T, 0.7071068 * (a2 - 1.0) * z2 + 0.4714045 * z3 - 2.1213203 * a2 * qz, p);
    peCubes(U, 1.4142136 * al * z2 - (0.7071068 * al + 0.2357023 * al * a2) * z3 + 1.0606602 * al * (a2 - 1.0) * qz, p);
    // What is left is q times this, of the fourth degree.
    vec4 r = 0.5 * z2 + 0.5 * (a2 - 1.0) * z3 - 0.75 * a2 * qz;
    float r4 = 0.0;
    vec3 f = -0.5 * a2 * zz + (0.25 + a2) * q;
    r += vec4(f.x * zz.x, f.x * zz.y + f.y * zz.x, f.x * zz.z + f.y * zz.y + f.z * zz.x, f.y * zz.z + f.z * zz.y);
    r4 += f.z * zz.z;
    f = 1.125 * a2 * q;
    r += vec4(f.x * q.x, f.x * q.y + f.y * q.x, f.x * q.z + f.y * q.y + f.z * q.x, f.y * q.z + f.z * q.y);
    r4 += f.z * q.z;
    p[0] += q.x * r.x;
    p[1] += q.x * r.y + q.y * r.x;
    p[2] += q.x * r.z + q.y * r.y + q.z * r.x;
    p[3] += q.x * r.w + q.y * r.z + q.z * r.y;
    p[4] += q.x * r4 + q.y * r.w + q.z * r.z;
    p[5] += q.y * r4 + q.z * r.w;
    p[6] += q.z * r4;
}

/** The same polynomial at a point x. */
float peAt(vec3 x, float al) {
    float a2 = al * al, z = x.z, zz = z * z, q = dot(x.xy, x.xy), h = 1.0 - z;
    float T = x.x * (q - 4.0 * x.y * x.y), U = x.y * (4.0 * x.x * x.x - q);
    return -0.3333333 * zz * z * h * h * h
        + T * z * (0.7071068 * (a2 - 1.0) * z + 0.4714045 * zz - 2.1213203 * a2 * q)
        + U * z * (1.4142136 * al * z - (0.7071068 * al + 0.2357023 * al * a2) * zz + 1.0606602 * al * (a2 - 1.0) * q)
        + q * (0.5 * zz * (1.0 + (a2 - 1.0) * z - a2 * zz) + q * z * ((0.25 + a2) * z - 0.75 * a2) + 1.125 * a2 * q * q);
}

/** All zeros of p between -1 and 1, in order; where one is missing it is 9. The last step is measured on o + e t itself. */
void peZeros(float p[7], vec3 o, vec3 e, float al, out float r[6]) {
    float c[7];
    for (int i = 0; i < 7; i++) c[i] = 0.0;
    for (int i = 0; i < 6; i++) r[i] = 1.0;
    c[0] = p[6];
    for (int d = 1; d <= 6; d++) {
        // From the slope of a slope one step back up: the zeros of each lie between those of the next.
        float j = float(7 - d);
        for (int k = d; k > 0; k--) c[k] = c[k - 1] * j / float(k);
        c[0] = p[6 - d];
        float lo0 = -1.0;
        float f0 = 0.0;
        if (d == 6) f0 = peAt(o - e, al);
        else for (int k = d; k >= 0; k--) f0 = f0 * lo0 + c[k];
        for (int i = 0; i < d; i++) {
            float lo = lo0, hi = i == d - 1 ? 1.0 : r[i];
            float f1 = 0.0;
            if (d == 6 && i < 5) {
                // Where two sheets are close, all hangs on this place between them: closer, on the spot.
                f1 = peAt(o + e * hi, al);
                if ((f1 > 0.0) == (f0 > 0.0)) {
                    float a = peAt(o + e * (hi - 0.004), al), g = peAt(o + e * (hi + 0.004), al);
                    float bow = a + g - 2.0 * f1;
                    hi = clamp(hi - 0.002 * clamp((g - a) / (abs(bow) < 1e-12 ? 1e-12 : bow), -10.0, 10.0), lo, i < 4 ? max(r[i + 1], lo) : 1.0);
                    f1 = peAt(o + e * hi, al);
                }
            }
            else if (d == 6) f1 = peAt(o + e * hi, al);
            else for (int k = d; k >= 0; k--) f1 = f1 * hi + c[k];
            lo0 = hi;
            bool up = f1 > 0.0;
            bool has = (f0 > 0.0) != up;
            float x = abs(f0) < abs(f1) ? lo : hi;
            if (has) {
                x = 0.5 * (lo + hi);
                for (int n = 0; n < (d == 6 ? 22 : 16); n++) {
                    float f = 0.0, s = 0.0;
                    for (int k = d; k >= 0; k--) { s = s * x + f; f = f * x + c[k]; }
                    if (d == 6) f = peAt(o + e * x, al);
                    if ((f > 0.0) == up) hi = x; else lo = x;
                    float to = x - f / (abs(s) < 1e-20 ? 1e-20 : s);
                    if (!(to > lo && to < hi)) to = 0.5 * (lo + hi);
                    float by = abs(to - x);
                    x = to;
                    // A step this small leaves an error of about its square.
                    if (by < (d == 6 ? 5e-5 : d == 5 ? 4e-4 : 2e-3)) break;
                }
            } else if (d == 6) x = 9.0;
            r[i] = x;
            f0 = f1;
        }
    }
}

/** The u and v of a point x of the surface. */
vec2 peWhere(vec3 x, float al) {
    float k = 0.4714045;
    // tan(u) solves a cubic; of its three answers one is on this sheet.
    // Of six directions to count u from, the one is taken in which no tangent can run away.
    float a = 0.0, b = 0.0, c = 0.0, d = 0.0, turned = 0.0;
    for (int i = 0; i < 6; i++) {
        float cf = i == 0 ? 1.0 : i == 1 ? 0.8660254 : i == 2 ? 0.5 : i == 3 ? 0.0 : i == 4 ? -0.5 : -0.8660254;
        float sf = i == 0 ? 0.0 : i == 1 || i == 5 ? 0.5 : i == 3 ? 1.0 : 0.8660254;
        vec2 e = vec2(x.x * cf - x.y * sf, x.x * sf + x.y * cf);
        vec2 g = k * x.z * (i == 0 ? vec2(1.0, 0.0) : i == 1 ? vec2(0.0, 1.0) : i == 2 ? vec2(-1.0, 0.0)
               : i == 3 ? vec2(0.0, -1.0) : i == 4 ? vec2(1.0, 0.0) : vec2(0.0, 1.0));
        if (abs(e.x + g.x) > abs(a)) {
            a = e.x + g.x;
            b = e.y + 3.0 * g.y;
            c = e.x - 3.0 * g.x;
            d = e.y - g.y;
            turned = float(i) * PE_PI / 6.0;
        }
    }
    a = abs(a) < 1e-6 ? 1e-6 : a;
    b /= 3.0 * a; c /= a; d /= a;
    float P = c / 3.0 - b * b;
    float Q = b * b * b - 0.5 * b * c + 0.5 * d;
    float D = Q * Q + P * P * P;
    vec3 m;
    if (D > 0.0) {
        float s = sqrt(D);
        float g = -Q - (Q > 0.0 ? s : -s);
        g = sign(g) * pow(max(abs(g), 1e-20), 1.0 / 3.0);
        g -= P / g;
        // Where the other two are about to meet they are kept, or rounding would lose them.
        m = vec3(g, -0.5 * g, -0.5 * g) - b;
    } else {
        float s = sqrt(-P);
        float an = acos(clamp(-Q / max(s * s * s, 1e-20), -1.0, 1.0)) / 3.0;
        m = 2.0 * s * cos(an + vec3(0.0, PE_TAU / 3.0, 2.0 * PE_TAU / 3.0)) - b;
    }
    vec2 best = vec2(0.0);
    float least = 1e9;
    for (int i = 0; i < 3; i++) {
        float t = i == 0 ? m.x : i == 1 ? m.y : m.z;
        float u = turned + atan(t), cu = cos(u), su = sin(u);
        // One step closer, for what the cubic rounded away.
        {
            float s = x.x * cu - x.y * su - 3.0 * k * x.z * cu * (4.0 * cu * cu - 3.0);
            u -= clamp((x.x * su + x.y * cu - k * x.z * su * (3.0 - 4.0 * su * su)) / (abs(s) < 1e-3 ? 1e-3 : s), -0.05, 0.05);
            cu = cos(u);
            su = sin(u);
        }
        if (D > 0.0 && (i == 1 || D > 0.01 * Q * Q)) i = 3;
        float s3 = su * (3.0 - 4.0 * su * su), c3 = cu * (4.0 * cu * cu - 3.0);
        float B = x.x * cu - x.y * su - k * x.z * c3;
        float w = 2.0 / (1.0 + al * 1.4142136 * s3 * B);
        float s2 = w * B, c2 = x.z * w / 3.0;
        vec2 at = vec2(u, 0.5 * atan(s2, 2.0 * c2 - 1.0));
        vec3 e = peSkin(at.x, at.y, al) - x;
        if (dot(e, e) < least) { least = dot(e, e); best = at; }
    }
    return best;
}

/** The light all this hangs in, by direction: one field folded through itself, drawn in contours. */
vec3 peSky(vec3 d, float wide) {
    vec3 w = d * 2.4;
    w += 0.8 * sin(w.yzx * 1.5 + vec3(0.0, 2.0, 4.0) + 0.19 * gTime);
    w += 0.5 * sin(w.zxy * 2.6 + vec3(1.0, 5.0, 3.0) - 0.16 * gTime);
    float v = 1.3 * (w.x + w.y - w.z);
    float e = abs(fract(v) - 0.5) * 2.0;
    float u = w.y - 0.7 * w.x;
    float fine = abs(fract(5.0 * v + 1.6 * sin(2.5 * u)) - 0.5) * 2.0;
    return peInk(0.50 + 0.06 * v + 0.05 * u) * (0.02 + 0.26 * e * e) * mix(0.45 + 1.1 * fine * fine, 1.0, smoothstep(0.03, 0.10, wide)) + peInk(0.15 + 0.04 * v) * smoothstep(0.90 - wide, 1.0, e) * 0.30;
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    float live = 1.0 - neonQuiet();
    float kick = min(neonKick(), 1.0) * live;
    float snare = min(sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)), 1.0) * live;
    float hat = min(neonSparkle(), 1.0) * live;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2);
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2);
    vec3 clock = uSoundTimeSped;
    float into = smoothstep(0.0, 1.0, clamp(SND_BAR_PHASE, 0.0, 1.0));
    float barsIn = mod(SND_BAR_COUNT, 600.0) + into;
    float climb = SND_CLIMB;
    float tight = 1.0 - exp(-0.35 * climb);
    float drop = smoothstep(0.0, 1.0, SND_IN_DROP);
    float sect = SND_SECTION_GLIDE;
    float pulse = 2.0 * k0;
    gTime = clock.x + 0.5 * clock.y;

    float tone = 0.70 * (k3 - 0.5) + 0.10 + 0.19 * sect + 0.055 * climb + 0.52 * drop + 0.006 * clock.y;
    for (int i = 0; i < 12; i++) {
        float x = float(i) / 12.0;
        float t = tone + 0.14 * sin(PE_TAU * x) + 0.45 * smoothstep(0.30, 0.45, x) * smoothstep(0.85, 0.68, x);
        vec3 c = 0.5 + 0.5 * cos(PE_TAU * (vec3(0.0, 0.32, 0.65) + t));
        gInk[i] = neonPal(mix(c, c * c * 1.35, 0.65), t);
    }

    // Where we look from.
    float walk = PE_TAU * 71.0 / 600.0 * barsIn + 1.7 * sect;
    float round_ = 0.17 * clock.x + 0.10 * clock.y + walk;
    float height = 0.25 + 0.85 * sin(PE_TAU * 103.0 / 600.0 * barsIn + 0.4);
    // Once it is wide open we look into it from above, down the line about which its three petals are alike.
    height = mix(height, 1.28 + 0.16 * sin(0.27 * gTime), drop);
    float dist = mix(1.7, 5.4, k5) + 0.5 * sin(0.5 * clock.x + 1.0) + 0.3 * tight;
    dist = mix(dist, mix(1.2, 4.6, k5) + 0.45 * sin(0.4 * clock.y), drop) * (1.0 - 0.25 * uCamDolly);
    vec3 ro = dist * vec3(cos(round_) * cos(height), sin(round_) * cos(height), sin(height));
    vec3 aim = 0.35 * vec3(sin(0.31 * gTime), cos(0.27 * gTime), 0.6 * sin(0.23 * gTime));
    vec3 fw = normalize(aim - ro);
    vec3 rt = normalize(cross(fw, vec3(0.0, 0.0, 1.0)) + 1e-4);
    vec3 up = cross(rt, fw);
    float bank = 0.13 * gTime + 0.2 * uCamPos.x;
    vec3 r2 = cos(bank) * rt + sin(bank) * up;
    up = cross(r2, fw);
    float narrow = clamp(uSceneView.x, 0.42, 1.0);
    float focal = uCamFocal * mix(1.0, 0.72, drop) * mix(0.72, 1.0, narrow);
    vec3 rd = normalize(mat3(r2, up, fw) * (uCamBasis * vec3(uv, focal)));
    float px = 1.3 / (uResolution.y * max(focal, 0.2));
    float high = mix(0.5, clamp(SND_PITCH_HEIGHT, 0.0, 1.0), clamp(SND_PITCH_CONFIDENCE, 0.0, 1.0));
    vec3 key = normalize(-0.6 * fw + 0.6 * r2 + (0.2 + 1.2 * high) * up);

    // The flowers, each grown out of the one inside it.
    float grow = 0.10 * clock.y + 0.035 * clock.x + 0.10 * climb + 0.4 * drop;
    float whole = floor(grow), age = grow - whole;
    float loose = 0.25 * neonForm() + 0.25 * neonChaos();
    float zero[18];
    float bent[PE_FLOWERS], size[PE_FLOWERS], seen[PE_FLOWERS], name[PE_FLOWERS];
    vec3 from[PE_FLOWERS], dir[PE_FLOWERS];
    mat3 turn[PE_FLOWERS];
    int next[PE_FLOWERS];
    for (int i = min(int(uLife), 0); i < PE_FLOWERS; i++) {
        float x = float(i) + age;
        float id = float(i) - whole;
        name[i] = id;
        next[i] = i * 6;
        float s = mix(0.30, 0.22, max(drop, min(climb, 1.0))) * (1.0 + 0.3 * uFrontLayer) * exp(PE_LN * x) * (1.0 + 0.20 * pulse * (bass - 0.3) / (1.0 + x));
        size[i] = s;
        seen[i] = smoothstep(0.0, 0.5, x) * smoothstep(3.0, 1.7, x);
        // Bent back and forth through the knot; the build lets it out, the drop beyond.
        float al = (0.98 + loose) * sin(0.26 * gTime + 1.9 * id);
        al = mix(al, 1.05 + 0.10 * sin(0.3 * gTime + id), smoothstep(0.0, 2.0, climb));
        al = mix(al, 1.36 + 0.17 * sin(0.33 * gTime + 1.9 * id), drop);
        al *= mix(0.25, 1.0, smoothstep(0.0, 0.5, k4));
        al = mix(al, 1.32 + 0.40 * drop + 0.08 * sin(0.3 * gTime + id), 1.8 * max(k4 - 0.5, 0.0));
        bent[i] = al;
        float knock = pulse * 0.35 * snare * (mod(id, 2.0) < 0.5 ? 1.0 : -1.0);
        mat2 a = peRot(0.19 * gTime * (mod(id, 2.0) < 0.5 ? 1.0 : -1.0) + 2.1 * id + knock);
        mat2 b = peRot((0.8 * sin(0.21 * gTime + 1.3 * id) + 1.1 * sin(2.0 * id)) * (1.0 - 0.75 * drop));
        mat3 m = mat3(a[0], 0.0, a[1], 0.0, 0.0, 0.0, 1.0) * mat3(1.0, 0.0, 0.0, 0.0, b[0], 0.0, b[1]);
        turn[i] = m;
        vec3 o = ro * m / s, d = rd * m / s;
        // Measured from where the sight comes nearest the heart, and in lengths of what is looked at.
        float reach = mix(3.2, 6.5, smoothstep(1.0, 1.35, abs(al)));
        float dd = dot(d, d);
        float mid = -dot(o, d) / dd;
        vec3 near = o + d * mid;
        float l = sqrt(max(reach * reach - dot(near, near), 1e-4) / dd);
        for (int j = 0; j < 6; j++) zero[i * 6 + j] = 1e6;
        from[i] = o;
        dir[i] = d;
        if (seen[i] < 0.02 || dot(near, near) > reach * reach) continue;
        float p[7], r[6];
        near.z += 1.0;
        peAlong(near, d * l, al, p);
        peZeros(p, near, d * l, al, r);
        int put = 0;
        for (int j = 0; j < 6; j++) if (r[j] < 8.0) zero[i * 6 + put++] = mid + l * r[j];
    }

    float ringAt = 5.0 * (1.0 - kick), ringK = pulse * smoothstep(0.02, 0.35, kick);
    float wind = 1.5 * (k2 - 0.5) + 0.25 * sin(0.21 * gTime) + 0.25 * pulse * (mids - 0.4);
    vec3 col = vec3(0.0);
    float through = 1.0;
    int most = int(clamp(uSteps * 0.075, 4.0, float(PE_SHEETS)));
    for (int sheet = min(int(uLife), 0); sheet < most; sheet++) {
        // The nearest sheet that is left, of any flower.
        float t = 1e5;
        int w = -1;
        for (int i = 0; i < PE_FLOWERS; i++) {
            for (int j = 0; j < 6; j++) {
                if (next[i] >= i * 6 + 6 || zero[next[i]] > 0.04) break;
                next[i]++;
            }
            if (next[i] < i * 6 + 6 && zero[next[i]] < t) { t = zero[next[i]]; w = i; }
        }
        if (w < 0) break;
        int own_ = next[w]++;
        // How near the next sheet of the same flower is: nought where it passes through itself or turns from us.
        float gap = 1e3;
        if (own_ % 6 > 0) gap = t - zero[own_ - 1];
        if (own_ % 6 < 5) gap = min(gap, zero[own_ + 1] - t);
        gap /= size[w];
        float al = bent[w];
        // One step closer, measured on the spot, for what the long polynomial rounded away.
        vec3 x = from[w] + vec3(0.0, 0.0, 1.0) + dir[w] * t, dx = dir[w] * size[w] * 0.004;
        float f1 = peAt(x + dx, al), f0 = peAt(x - dx, al), rise = f1 - f0;
        x -= dx * clamp(2.0 * peAt(x, al) / (abs(rise) < 1e-9 ? 1e-9 : rise), -5.0, 5.0);
        vec2 at = peWhere(x, al);
        x.z -= 1.0;
        vec3 su = (peSkin(at.x + 0.002, at.y, al) - peSkin(at.x - 0.002, at.y, al)) / 0.004;
        vec3 sv = (peSkin(at.x, at.y + 0.002, al) - peSkin(at.x, at.y - 0.002, al)) / 0.004;
        vec3 n = normalize(turn[w] * cross(su, sv) + 1e-9);
        if (dot(n, rd) > 0.0) n = -n;
        float c1 = clamp(-dot(n, rd), 0.0, 1.0);
        float foot = px * t / size[w] / max(c1, 0.12);
        // Around the pole the ellipses fan out; V and W count rings there as evenly as u counts rulings.
        float cv = max(abs(cos(at.y)), 1e-3);
        float V = log(cv);
        float W = log((1.0 + abs(sin(at.y))) / cv);
        float U = at.x + wind * V + 0.10 * neonFlow() * sin(3.0 * V + gTime);
        // How many rulings there are to a length. Where a petal runs off to infinity they part, and smaller ones step in.
        float area = max(length(cross(su, sv)), 1e-4);
        float dv = 12.0 / PE_PI * length(su) / (area * cv);
        float du = 12.0 / PE_PI * length(sv) / area + abs(wind) * dv;
        float dense = max(du, dv), fine = foot * dense;
        float a = U * 12.0 / PE_PI, b = -W * 12.0 / PE_PI + 0.35 * gTime;
        float note = sndChroma(mod(floor(a + 0.5) * 5.0, 12.0)) * live;
        float line = 0.0, tint = 0.0, lit2 = 0.0, scale = 0.0;
        float f = 1.0;
        float levels = 1.5 + 2.5 * k1 + tight + uFractal + clamp(-0.91 * log(0.25 * dense), 0.0, 3.0);
        for (int j = 0; j < 7; j++) {
            float on = clamp(levels - float(j), 0.0, 1.0) * smoothstep(0.40, 0.08, fine * f);
            if (on <= 0.0) break;
            float e = 0.5 - abs(fract(a * f) - 0.5);
            // Between two rulings, arches stand on arches.
            float arch = fract(0.7 * b * f + 0.5 * mod(floor(a * f), 2.0) + 1.3 * sqrt(e * (1.0 - e)));
            float wide = 0.040 + 0.015 * float(j), thin = min(wide, 0.024 * du * f);
            float soft = foot * du * f + 0.1 * thin;
            // Thinner than a pixel, a line is fainter and not broader.
            float l = smoothstep(thin + soft, thin - soft, e) * min(1.0, 2.0 * thin / soft);
            wide = min(wide, 0.035 * dense * f);
            soft = fine * f + 0.01;
            l = max(l, (j == 0 ? 0.75 - 0.75 * drop : 0.75) * min(1.0, 2.0 * wide / soft) * smoothstep(1.0 - 2.0 * wide - soft, 1.0 - 2.0 * wide + soft, arch));
            line = max(line, on * l * pow(0.84, float(j)));
            lit2 = max(lit2, on * l * (j == 0 ? 0.0 : 1.0));
            scale += on * (arch - 0.5) * pow(0.7, float(j));
            tint += on * (mod(floor(a * f), 2.0) - 0.5) * pow(0.6, float(j));
            f *= 3.0;
        }
        line *= smoothstep(0.0, 0.25, k1);
        tint *= smoothstep(0.0, 0.5, k1);
        scale *= smoothstep(0.0, 0.5, k1);
        float seam = 0.85 * smoothstep(0.022 + min(2.0 * foot, 0.03), 0.0, gap * max(c1, 0.3)) + 0.15 * exp(-16.0 * gap);
        float ring = ringK * exp(-3.0 * (-V * 2.0 - ringAt) * (-V * 2.0 - ringAt));
        float hue = 0.03 + 0.17 * name[w] + 0.34 * abs(sin(at.y)) + 0.05 * length(x);
        float fr = pow(1.0 - c1, 3.0);
        float lit = abs(dot(n, key));
        vec3 own = peInk(hue + 0.25 * fr);
        vec3 glass = mix(own, peInk(hue + 0.42), clamp(0.5 + tint, 0.0, 1.0) * 0.75);
        vec3 back = reflect(rd, n);
        vec3 c = glass * glass * (0.06 + 0.95 * lit * lit * lit) * (1.0 + 0.9 * scale);
        c += peSky(back, 0.10) * (0.35 + 0.7 * fr);
        c += mix(peInk(hue + 0.30), vec3(1.0), 0.25) * seam * 0.9;
        c += peInk(hue + 0.55) * line * (0.35 + 0.6 * lit + 1.2 * note * note + 0.8 * hat * lit2 + mix(1.2, 0.5, drop) * ring);
        c += mix(own, vec3(1.0, 0.95, 0.9), 0.6) * pow(max(dot(back, key), 0.0), 90.0) * (0.5 + 0.5 * hat);
        c += own * ring * lit2 * 0.5;
        float solid = clamp(0.58 + 0.2 * uSpawn + 0.40 * tint + 0.45 * line + 0.5 * fr + 0.6 * seam, 0.12, 0.97) * seen[w];
        float reach = mix(3.2, 6.5, smoothstep(1.0, 1.35, abs(al)));
        solid = mix(solid, min(1.0, 1.5 * solid), drop);
        solid *= smoothstep(reach, 0.8 * reach, length(x));
        // What brushes past the lens clears away.
        solid *= smoothstep(0.15, 1.3, t);
        c *= mix(1.1, 0.36, smoothstep(0.8, 2.0, float(w) + age) * (1.0 - 0.6 * uBackLayer));
        col += through * solid * c;
        through *= 1.0 - solid;
        if (through < 0.07) break;
    }
    col += through * peSky(rd, 0.04) * 0.8;
    col *= 1.0 - 0.18 * smoothstep(0.7, 2.0, length(uv));
    col /= 1.0 + 0.40 * max(col.r, max(col.g, col.b));
    fragColor = vec4(neonFinish(col, 1.8 * neonGlow()), 1.0);
}

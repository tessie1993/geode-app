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
//#include lib_neon
//#include lib_loom

// Loom Sail: great taut saddles on crooked masts, with a fleet of them behind over moving water.
//
// Fractal family: hyperbolic paraboloids hung within one another. Four spars that do not lie in one plane, and threads
// from each to the one across from it, make a saddle that is all straight lines. The middle of it is left open, and in
// the opening a smaller saddle hangs from the middles of the four sides, bent the other way and standing out of the
// cloth; that one is open too, and holds a smaller one. The same rule stacks them: each sail stands on the head of the
// one below, a share smaller and a turn further round the mast.
// Every sail is met exactly, by solving for the ray and the thread that cross; nothing is searched for.
//
// THE DROP takes the rigs apart. Every sail swings out into a star of sails, and that star hangs in a greater star and
// holds a smaller one in its heart.
//
// ---- audio ------------------------------------------------------------------
//
//   bass       is the wind: it fills the sails, and pushes the inner ones out of the cloth
//   kick       a gust that climbs from sail to sail, and a ring over the water
//   snare      a shake runs up the free edge of every sail
//   mids       the rigs turn
//   notes      light the sails, one note to a sail
//   hats       glint on the spars and along the threads
//   build      every bar another sail is set above the last, the sails swell, and the fleet closes in on every side
//   drop       the rigs fly apart into star within star
//
// ---- controls ---------------------------------------------------------------
//
//   PULSE Wind, TEXTURE Openings, FLOW Swing, TONE Dye, BUILD Sails, SPACE Distance
//
// Speed runs the clocks. Morph leans the frames towards the star, Warp and Turbulence ruffle the sails, Formula twists
// the frames, Spawn and Fractal push the smaller saddles out, Front layer thickens the cloth, Back layer lights the sky,
// Soft shadows darkens the cloth along its mast, Detail sets more sails at the head.
//
// Written from the geometry; no code was taken from any published shader.

#define SL_TAU 6.2831853
#define SL_INKS 16
#define SL_KEEP 8
#define SL_HERO 9
#define SL_ALL 43

vec3 gInk[SL_INKS];
float gT;
float gPx;
float gFill;
float gGust;
float gGustOn;
float gUp;
float gBroad;
float gNear;       // how far the fleet has closed in on the great mast
float gRelief;
float gShake;
float gShakeOn;
float gCloth;
float gSet;        // how many sails the great mast carries
float gTurn;
float gLean;
float gRho;        // each sail to the one below it
float gBase;       // how far the ray has come already, where it is seen in the water
float gDim;
float gStitch;
float gHat;
float gPump;
float gLive;
float gStar;
float gSwing;
vec3 gSun;

vec4 gCol[SL_KEEP];
float gAt[SL_KEEP];

vec3 ink(float t) {
    t = fract(t) * float(SL_INKS);
    int i = int(t);
    return mix(gInk[i % SL_INKS], gInk[(i + 1) % SL_INKS], t - float(i));
}
mat2 rot(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }

/** Keeps the nearest few things the ray meets, in order. */
void keep(float t, vec4 c) {
    if (c.a < 0.004) return;
    for (int i = 0; i < SL_KEEP; i++) {
        if (t < gAt[i]) {
            float a = gAt[i]; vec4 b = gCol[i];
            gAt[i] = t; gCol[i] = c;
            t = a; c = b;
        }
    }
}

/** A thread of a family that is `x` across, one at every whole number; f is the pixel in the same measure. */
float thread(float x, float wide, float f) {
    float d = 0.5 - abs(fract(x) - 0.5);
    float line = smoothstep(wide + f, max(wide - f, 0.0), d) * min(1.0, (2.0 * wide) / f);
    return mix(line, 2.0 * wide, smoothstep(0.25, 0.6, f));
}

/** The colour of the cloth at a place on it: `h` in from the hem, `in_` out from the opening. */
vec4 cloth(vec3 rd, vec3 n, vec3 tu, vec3 tv, vec2 uv, float h, float in_, float id, float gen, vec2 foot, float gust) {
    // The two families of straight threads the saddle is made of are ribs in the cloth, and each bends the light its way.
    float many = (id > 23.5 ? 2.4 : 1.0) * (gen == 0.0 ? 44.0 : (gen == 1.0 ? 26.0 : 14.0));
    vec2 x = uv * many, fine = smoothstep(vec2(0.45), vec2(0.12), foot * many);
    vec2 rib = sin(SL_TAU * x) * fine;
    vec3 flat_ = n;
    n = normalize(n + 0.42 * rib.x * tu + 0.14 * rib.y * tv);
    float ndr = dot(flat_, rd), side = ndr > 0.0 ? 1.0 : 0.0, ndv = abs(ndr);
    vec3 nf = side > 0.5 ? -n : n, bf = side > 0.5 ? -flat_ : flat_;
    float turned = dot(flat_, vec3(0.45, 0.80, -0.40));
    float hue = 0.02 + 0.045 * id + (gen == 1.0 ? 0.42 : 0.12 * gen) + 0.05 * side + 0.11 * turned + 0.10 * uEscapeColor * gen;
    float e = max(foot.x, foot.y), b = clamp(h / max(h + in_, 1e-3), 0.0, 1.0), belly = sqrt(max(4.0 * b * (1.0 - b), 0.0));
    // Light from before lies on it; light from behind comes through it, and glows round the sun.
    float front = max(dot(nf, gSun), 0.0), back = max(-dot(nf, gSun), 0.0) + 0.9 * pow(max(dot(rd, gSun), 0.0), 5.0);
    float shade = mix(1.0, 0.30 + 0.70 * smoothstep(-0.05, 0.45, uv.x) * smoothstep(-0.25, 0.35, uv.y), uShadow);
    float who = sndChroma(mod(id * 5.0 + 4.0 * gen, 12.0)); who *= who * gLive * gPump;
    vec3 dye = ink(hue), deep = ink(hue + 0.09), other = ink(hue + 0.40);
    vec3 col = dye * (0.03 + 1.0 * front * front + 0.10 * ndv) * (0.18 + 0.82 * belly) * shade;
    col += deep * back * back * (0.14 + 0.66 * belly);
    col += dye * (0.5 * who + 0.6 * gust) * (0.3 + 0.7 * belly);
    vec3 hv = normalize(gSun - rd);
    float gl = max(dot(nf, hv), 0.0), wide = max(dot(bf, hv), 0.0);
    col += (mix(dye, vec3(1.0, 0.94, 0.85), 0.55) * 0.75 * pow(gl, 34.0) + other * 0.45 * pow(wide, 6.0) * (0.6 + 0.4 * rib.x)) * shade;
    // Along the crest of a rib runs a line of its own light, where the thread lies across the way to the sun.
    vec2 crest = smoothstep(vec2(0.30), vec2(0.0), abs(fract(x + 0.25) - 0.5)) * fine;
    float su = 1.0 - pow(dot(tv, hv), 2.0), sv = 1.0 - pow(dot(tu, hv), 2.0);
    col += other * (0.05 + 0.9 * pow(su, 14.0) * (0.35 + 0.5 * gHat) + 0.5 * who) * crest.x * shade;
    col += ink(hue + 0.18) * (0.03 + 0.8 * pow(sv, 14.0) * (0.35 + 0.5 * gHat)) * crest.y * shade;
    float a = clamp(gCloth * (0.80 + 0.17 * (1.0 - ndv)), 0.0, 0.98);
    // The hems, ropes that take the pull of the whole cloth.
    float r1 = (h - 0.010) / (0.010 + e), r2 = (in_ - 0.008) / (0.008 + e);
    float hem = clamp(exp(-r1 * r1 * 1.5) + exp(-r2 * r2 * 1.5), 0.0, 1.0) * min(1.0, 0.024 / e);
    col = mix(col, mix(ink(hue + 0.46), vec3(1.0, 0.93, 0.8), 0.25) * (0.30 + 0.7 * front + 0.6 * back + 0.5 * gHat + 0.6 * who), hem);
    a = max(a, hem);
    return vec4(col * a, a);
}

/** Sail `one` of ship `w`, `n` in the whole fleet: its four corners, in the rig and in the star. */
void corners(int w, float one, float n, float set, out vec3 A, out vec3 B, out vec3 C, out vec3 D) {
    float fw = float(w), gust = gGustOn * exp(-0.8 * (one - gGust) * (one - gGust));
    float hand = mod(n, 2.0) > 0.5 ? -1.0 : 1.0;
    // Its free side stands a quarter turn and more round from its foot: that is what bends it.
    float fly = hand * (1.80 + 0.25 * sin(1.7 * n + 0.6 * gT) + 0.35 * gLean - 0.45 * gFill);
    if (gStar < 0.999) {
        float ro_ = 2.39996 * fw + 0.4, far = w == 0 ? 0.0 : (3.6 + 1.5 * fw) * gNear, sc = (w == 0 ? 1.55 : 1.55 + 0.17 * fw) * mix(gBroad, 1.0, 0.5);
        vec3 foot = vec3(far * cos(ro_), -1.55, far * sin(ro_));
        float g = pow(gRho, one), y = 1.12 * (1.0 - g) / (1.0 - gRho);
        float th = gTurn * (mod(fw, 2.0) > 0.5 ? -1.0 : 1.0) + one * 2.25 + 1.3 * fw;
        // The head of the mast bends with the wind, and the small sails up there lag behind.
        vec2 bend = vec2(0.030, 0.020) * y * y * (gFill + 0.4 * sin(0.5 * gT - 0.35 * one + fw));
        vec3 at = vec3(bend.x, y, bend.y);
        float out_ = (1.62 + 0.22 * gust) * (0.12 + 0.88 * set) * mix(0.8, 1.2, gUp) * gBroad;
        A = at + vec3(0.0, 0.08 * g, 0.0);
        D = at + vec3(0.0, 1.50 * g * (0.5 + 0.5 * set), 0.0) + vec3(bend.x, 0.0, bend.y) * 0.5 * g;
        B = at + g * vec3(out_ * cos(th), 0.12 + 0.35 * gFill + 0.20 * gust, out_ * sin(th));
        C = at + g * vec3(0.92 * out_ * cos(th + fly), 1.42 - 0.20 * gFill, 0.92 * out_ * sin(th + fly));
        A = foot + sc * A; B = foot + sc * B; C = foot + sc * C; D = foot + sc * D;
    }
    if (gStar < 0.001) return;
    // Star within star: three of them, each about three times the one inside it, their sails spread as evenly as seeds.
    float shell = n < 14.0 ? 1.0 : (n < 24.0 ? 0.0 : 2.0), many = n < 14.0 ? 14.0 : (n < 24.0 ? 10.0 : 15.0), k = n - (n < 14.0 ? 0.0 : (n < 24.0 ? 14.0 : 24.0));
    float dz = 1.0 - 2.0 * (k + 0.5) / many, az = 2.39996 * k + gSwing * gT * (shell == 1.0 ? 1.0 : -0.6), dr = sqrt(1.0 - dz * dz);
    vec3 d = vec3(dr * cos(az), dz, dr * sin(az));
    vec3 e = normalize(cross(d, vec3(0.31, 0.90, -0.30))), f = cross(d, e);
    float tw = 2.0 * k + 0.35 * sin(0.8 * gT + k), big = shell == 2.0 ? 3.1 : (shell == 1.0 ? 1.0 : 0.36), wide = mix(0.60, 1.30, gUp) * (1.0 + 0.15 * gFill);
    vec3 e1 = e * cos(tw) + f * sin(tw), e2 = e * cos(tw + fly) + f * sin(tw + fly);
    float len = 1.75 + 0.20 * sin(2.0 * k) + 0.3 * gFill + 0.12 * gust;
    vec3 a2 = 0.42 * d, d2 = len * d, b2 = d * 0.62 + e1 * 0.95 * wide, c2 = d * len * 0.96 + e2 * 1.05 * wide;
    A = mix(A, big * a2, gStar); B = mix(B, big * b2, gStar); C = mix(C, big * c2, gStar); D = mix(D, big * d2, gStar);
}

/** A round spar from a to b, seen from ro; thick in the middle. */
void spar(vec3 ro, vec3 rd, vec3 a, vec3 b, float thick, float hue) {
    vec3 ab = b - a, ao = ro - a;
    float bb = dot(ab, ab), bd = dot(ab, rd), ad = dot(ao, rd), aab = dot(ao, ab);
    float h = clamp((aab - bd * ad) / max(bb - bd * bd, 1e-4), 0.0, 1.0);
    float t = max(h * bd - ad, 0.0);
    vec3 off = ao + rd * t - ab * h;
    float rr = thick * (0.55 + 0.45 * (1.0 - abs(2.0 * h - 1.0))), d = length(off), f = gPx * t;
    float on = smoothstep(rr + f, max(rr - f, 0.0), d) * min(1.0, 2.0 * rr / f) * smoothstep(0.2, 0.8, t);
    if (on < 0.004) return;
    vec3 n = normalize(off - rd * sqrt(max(rr * rr - d * d, 0.0)) + 1e-5);
    float shine = pow(max(dot(reflect(rd, n), gSun), 0.0), 18.0);
    vec3 c = ink(hue) * (0.14 + 0.8 * max(dot(n, gSun), 0.0) + 0.3 * max(-dot(n, rd), 0.0));
    c += mix(ink(0.45), vec3(1.0, 0.95, 0.85), 0.6) * shine * (0.5 + 1.2 * gHat);
    keep(gBase + t - 1.2 * rr, vec4(c, 1.0) * on * gDim);
}

/** One sail with the two that hang within it: saddles, each met where the ray and one of its threads cross. */
void sail(int w, float one, float n, float set, vec3 ro, vec3 rd) {
    vec3 A, B, C, D;
    corners(w, one, n, set, A, B, C, D);
    vec3 mid = 0.25 * (A + B + C + D), m = mid - ro;
    float R2 = max(max(dot(A - mid, A - mid), dot(B - mid, B - mid)), max(dot(C - mid, C - mid), dot(D - mid, D - mid)));
    float along = dot(m, rd);
    if (dot(m, m) - along * along > R2 * 1.1 || along < -sqrt(R2)) return;
    float size = length(D - A) + length(B - A);
    for (int i = 0; i < 3; i++) spar(ro, rd, i == 1 ? D : A, i == 0 ? B : (i == 1 ? C : D), (i == 2 ? 0.0060 : 0.0036) * (n > 23.5 ? 0.5 : 1.0) * size, 0.62 + 0.05 * one);
    float gust = gGustOn * exp(-0.8 * (one - gGust) * (one - gGust)), haze = mix(exp(-0.055 * max(along, 0.0)), 1.0, 0.75 * gStar);
    // The sails of the greatest star keep out of the eye.
    float shy = n > 23.5 ? 0.9 * gStar : 0.0;
    float band = mix(0.52, 0.205, gStitch);
    for (int gen = 0; gen < 3; gen++) {
        float fg = float(gen);
        vec3 a0 = A - ro, eu = B - A, ev = D - A, tw = C - B - ev;
        // The thread at u runs from a0 + u eu along ev + u tw: it crosses the ray where the three are in one plane.
        vec3 da = cross(rd, ev), dt = cross(rd, tw);
        float c0 = dot(da, a0), c1 = dot(dt, a0) + dot(da, eu), c2 = dot(dt, eu);
        float disc = c1 * c1 - 4.0 * c0 * c2;
        float q = -0.5 * (c1 + (c1 < 0.0 ? -1.0 : 1.0) * sqrt(max(disc, 0.0)));
        for (int r = 0; r < 2; r++) {
            if (disc < 0.0) break;
            float u = r == 0 ? c0 / q : q / (abs(c2) < 1e-9 ? 1e-9 : c2);
            if (!(u >= 0.0 && u <= 1.0)) continue;
            vec3 b0 = a0 + u * eu, g = ev + u * tw, pn = cross(rd, g);
            float n2 = dot(pn, pn), v = dot(cross(b0, rd), pn) / n2, th = dot(cross(b0, g), pn) / n2;
            if (v < 0.0 || v > 1.0 || th < 0.06) continue;
            // The free edge shakes: a wave that starts at its foot and runs up it.
            float near_ = u * u * (gen == 0 ? 1.0 : 0.4), wave = gShakeOn * near_ * exp(-9.0 * (v - gShake) * (v - gShake));
            float flog = wave * sin(26.0 * v - 20.0 * gShake + n);
            vec2 bow = vec2(v * (1.0 - v), u * (1.0 - u));
            float h = min(min(u, 1.0 - u - 0.55 * bow.x - 0.05 * wave - 0.05 * flog), min(v - 0.38 * bow.y, 1.0 - v - 0.38 * bow.y));
            vec3 pu = eu + v * tw, no = normalize(cross(pu, g));
            float face = max(abs(dot(no, rd)), 0.08), lu = length(pu), lg = length(g);
            vec3 tu = pu / lu, tv = g / lg;
            vec2 foot = gPx * th / vec2(lu, lg) * vec2(length(vec2(1.0, dot(tu, rd) / face)), length(vec2(1.0, dot(tv, rd) / face)));
            float fo = max(foot.x, foot.y);
            // The opening is a round-cornered one, so that the cloth is broad at the corners, where it is pulled.
            vec2 o2 = (vec2(u, v) - 0.5) * (vec2(u, v) - 0.5);
            float in_ = band - 0.5 + sqrt(length(o2));
            if (h < -fo || in_ < -fo) continue;
            // The belly the wind gives it, as light sees it, and the ripples that run over it.
            float rip = (0.05 + 0.22 * uWarp + 0.18 * uTurbulence) * cos(13.0 * u + 6.0 * v - 2.0 * gT + n);
            no = normalize(no + (0.9 + 1.5 * gFill) * ((u - 0.5) * tu + (v - 0.5) * tv) + rip * tu + 0.9 * flog * tv);
            vec4 c = cloth(rd, no, tu, tv, vec2(u, v), max(h, 0.0), max(in_, 0.0), n, fg, foot, gust);
            keep(gBase + th, c * gDim * smoothstep(-fo, fo, h) * smoothstep(-fo, fo, in_) * haze * smoothstep(0.25 + shy, 1.0 + 2.0 * shy, th));
        }
        // In the opening hangs the next, from the middles of its four sides, bent the other way and out of the cloth.
        if (gStitch < 0.02 || size * pow(0.42, fg + 1.0) < 14.0 * gPx * (along + gBase)) break;
        vec3 up = normalize(cross(eu + 0.5 * tw, ev + 0.5 * tw)) * size * 0.5 * gRelief * pow(0.55, fg) * (1.0 + 0.5 * gust);
        float lo = band, hi = 1.0 - band;
        vec3 m0 = A + 0.5 * eu + lo * (ev + 0.5 * tw), m2 = A + 0.5 * eu + hi * (ev + 0.5 * tw);
        vec3 m1 = A + hi * (eu + 0.5 * tw) + 0.5 * ev, m3 = A + lo * (eu + 0.5 * tw) + 0.5 * ev;
        A = m0 + up; B = m1 - up; C = m2 + up; D = m3 - up;
        // Where the ray misses the ball round the smaller one, it misses all that hangs in it.
        vec3 cm = 0.25 * (A + B + C + D) - ro;
        float cr = max(max(dot(A - ro - cm, A - ro - cm), dot(B - ro - cm, B - ro - cm)), max(dot(C - ro - cm, C - ro - cm), dot(D - ro - cm, D - ro - cm))), ca = dot(cm, rd);
        if (dot(cm, cm) - ca * ca > 1.1 * cr) break;
    }
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    gLive = clamp(SND_PRESENCE, 0.0, 1.0); gPump = 2.0 * k0;
    float kick = min(sndShaped(clamp(SND_KICK_ENV, 0.0, 1.0)), 1.0) * gLive;
    float snare = min(sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)), 1.0) * gLive;
    gHat = clamp(0.6 * sndShaped(SND_HAT_ENV) + 0.4 * sndLevel(SND_TREBLE_ATT), 0.0, 1.2) * gLive;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.3) * gLive;
    float bt = uSoundTimeSped.x, mt = uSoundTimeSped.y;
    float bars = SND_BAR_COUNT + mix(clamp(SND_BAR_PHASE, 0.0, 1.0), smoothstep(0.0, 1.0, SND_BAR_PHASE), 0.45);
    float held = SND_IN_BUILD, climb = SND_CLIMB, open_ = SND_IN_DROP, sect = SND_SECTION_GLIDE;
    gT = mt + 0.5 * bt;

    float tone = 0.98 + 0.8 * (k3 - 0.5) + 0.12 * sect + 0.018 * bars + 0.07 * open_;
    for (int i = 0; i < SL_INKS; i++) {
        float x = float(i) / float(SL_INKS);
        float t = tone + 0.12 * sin(SL_TAU * x) + 0.48 * smoothstep(0.30, 0.45, x) * smoothstep(0.88, 0.74, x);
        vec3 c = 0.5 + 0.5 * cos(SL_TAU * (vec3(0.0, 0.31, 0.64) + t));
        c = mix(c, c * c * (3.0 - 2.0 * c), 0.8);
        gInk[i] = mix(c, pal(t), mix(0.2, 0.85, clamp(uPalLutMix, 0.0, 1.0)));
    }

    float tight = min(climb, 5.0) * held;
    gStar = clamp(smoothstep(0.0, 1.0, open_) + 0.3 * uMorph * (1.0 - open_), 0.0, 1.0);
    gFill = 0.30 * k0 - 0.10 + 0.70 * k0 * bass + 0.05 * sin(0.7 * gT);
    gUp = k4; gBroad = 1.0 + 0.07 * tight; gNear = 1.0 - 0.115 * tight;
    gRelief = 0.17 + 0.16 * gFill + 0.12 * uSpawn + 0.12 * uFractal;
    // One sail more with every bar of the build.
    gSet = mix(2.0, 5.0, k4) + 0.4 * sin(0.6 * bars) + 0.9 * tight;
    gShake = mix(1.7, -0.7, sqrt(snare));
    gShakeOn = gPump * smoothstep(0.02, 0.35, snare);
    gCloth = 1.0 + 0.8 * uFrontLayer;
    gStitch = smoothstep(0.1, 0.6, k1);
    gGust = mix(9.0, -2.5, sqrt(kick));
    gGustOn = gPump * smoothstep(0.02, 0.4, kick);

    // The eye goes round the mast; at the drop it draws in to the star and turns about it the other way.
    float round_ = 0.30 * bars + 0.6 + 0.8 * sin(0.21 * bars), size_ = exp2(1.3 * (k5 - 0.5)) * (1.0 - 0.2 * uCamDolly);
    float dist = mix(2.65 - 0.20 * tight, 2.75, open_) * size_;
    float high = mix(-0.55 + 0.25 * sin(0.37 * bars + 0.5) + 0.50 * tight, 0.9 * sin(0.5 * bars), open_);
    vec3 ro = vec3(dist * cos(round_), high, dist * sin(round_));
    float aside = 0.75 - 0.16 * min(tight, 4.0);
    vec3 at = mix(vec3(aside * sin(round_ + 0.4), -0.05 + 0.15 * sin(0.5 * bars) + 0.58 * tight, -aside * cos(round_ + 0.4)), vec3(0.0), open_);
    vec3 fw = normalize(at - ro);
    float roll = 0.22 * sin(0.43 * bars) + 0.5 * open_;
    vec3 rt = normalize(cross(vec3(sin(roll) * fw.z, cos(roll), -sin(roll) * fw.x), fw));
    vec3 up = cross(fw, rt);
    float focal = uCamFocal * mix(0.78, 0.86, open_) * mix(0.8, 1.0, clamp(uSceneView.x, 0.45, 1.0));
    vec3 rd = normalize(mat3(rt, up, fw) * (uCamBasis * vec3(uv, focal)));
    gPx = 1.4 / (uResolution.y * max(focal, 0.2));
    gSun = normalize(vec3(cos(round_ + 2.5), 0.45, sin(round_ + 2.5)));

    for (int i = 0; i < SL_KEEP; i++) { gAt[i] = 1e4; gCol[i] = vec4(0.0); }
    // Sky and water are one flow of dye: the water is the sky bent by saddles, great ones with small ones on them.
    float flat_ = 1.0 - open_;
    vec3 look = rd;
    float sea = 0.0, seaT = 1e4, crest = 0.0;
    if (rd.y < -0.004 && flat_ > 0.01) {
        seaT = (-1.55 - ro.y) / rd.y;
        vec2 q = ro.xz + rd.xz * seaT, w = q, gr = vec2(0.0);
        float far = exp(-0.07 * seaT), amp = 0.34, fr = 0.9, hh = 0.0;
        for (int i = 0; i < 4; i++) {
            vec2 ph = fr * w + vec2(0.5, -0.4) * gT * (1.0 + 0.4 * float(i));
            vec2 s1 = sin(ph), c1 = cos(ph);
            float see = smoothstep(0.5, 0.1, gPx * seaT * fr / max(-rd.y, 0.05));
            hh += amp * s1.x * s1.y * see;
            gr += amp * fr * vec2(c1.x * s1.y, s1.x * c1.y) * see;
            w = rot(0.9) * w + 1.3; fr *= 1.9; amp *= 0.5;
        }
        float rq = length(q);
        float ring = gGustOn * exp(-3.0 * pow(rq - 1.0 - 4.0 * (1.0 - sqrt(kick)), 2.0));
        gr += 0.16 * ring * q / max(rq, 0.1);
        look = reflect(rd, normalize(vec3(-gr.x, 1.6, -gr.y)));
        look.y = abs(look.y);
        crest = thread(5.0 * hh + 0.3 * gT, 0.07, clamp(5.0 * length(gr) * gPx * seaT / max(-rd.y, 0.05), 0.02, 1.0)) * far * smoothstep(8.0, 2.5, seaT) + 0.45 * ring;
        sea = flat_;
    }
    // The rigs turn about their masts.
    gTurn = (0.12 + 0.45 * k2) * sin(0.45 * mt) + 0.35 * bars * k2;
    gLean = 0.5 * k2 * sin(0.3 * bars) + 1.5 * uFormula;
    gSwing = mix(0.04, 0.46, k2);
    gRho = 0.90;
    // First what stands before us, then what the water shows of it.
    vec2 flatRd = normalize(rd.xz + 1e-5);
    for (int i = 0; i < SL_ALL; i++) {
        bool below = i > 38;
        if (below && sea < 0.02) break;
        int w = i < SL_HERO || below ? 0 : 1 + (i - SL_HERO) / 3, one = below ? i - 39 : (i < SL_HERO ? i : (i - SL_HERO) % 3);
        float n = below ? float(one) : float(i), set = w == 0 ? smoothstep(0.0, 1.0, gSet - float(one)) : 1.0;
        set = max(set, gStar);
        if (set < 0.02 || (uSteps < 72.0 && w > 6)) continue;
        if (w > 0 && gStar < 0.001) {
            // A ship is passed by at once where the ray goes wide of its mast, or over its head.
            float fw_ = float(w), aim = 2.39996 * fw_ + 0.4, far = (3.6 + 1.5 * fw_) * gNear;
            vec2 q = far * vec2(cos(aim), sin(aim)) - ro.xz;
            float size_ = gBroad * gBroad * (1.55 + 0.17 * fw_), way = dot(q, flatRd), climbs = rd.y / max(length(rd.xz), 1e-3);
            if (abs(q.x * flatRd.y - q.y * flatRd.x) > 2.2 * size_ || way < -4.0) continue;
            if (ro.y + min(climbs * max(way - 2.2 * size_, 0.0), climbs * (way + 2.2 * size_)) > 3.8 * size_ - 1.55) continue;
        }
        gBase = below ? seaT : 0.0;
        gDim = below ? sea * 0.9 * smoothstep(8.0, 3.5, seaT) : smoothstep(0.0, 0.25, set);
        sail(w, float(one), n, set, below ? ro + rd * seaT : ro, below ? look : rd);
    }

    vec3 s = growBackdrop(look, 0.3);
    vec2 g = 1.5 * s.xz / (0.45 + abs(s.y));
    g += 0.55 * sin(1.6 * g.yx + vec2(0.31, -0.23) * gT);
    g += 0.33 * sin(3.0 * g.yx + vec2(-0.4, 0.27) * gT + vec2(0.0, 1.7));
    g += 0.16 * sin(6.5 * g.yx + vec2(0.3, 0.2) * gT);
    float fl = 0.5 + 0.5 * sin(1.9 * g.x + 1.4 * g.y);
    vec3 back = mix(ink(0.52 + 0.16 * fl), ink(0.95), 0.25 * fl) * (0.05 + 0.30 * fl * fl);
    back += ink(0.68) * (1.0 - 0.5 * sea) * smoothstep(0.78, 1.0, abs(fract(2.5 * fl + 0.2 * g.x) - 0.5) * 2.0) * 0.20;
    // Mackerel cloud: the same flow combed fine by the wind.
    float comb = abs(fract(9.0 * fl + 1.7 * g.y) - 0.5) * 2.0, thin = 0.5 + 0.5 * sin(1.3 * g.y - 0.9 * g.x + 2.0);
    back += ink(0.60 + 0.12 * thin) * thin * thin * (1.0 - 0.75 * sea) * (0.10 * comb + 0.30 * smoothstep(0.75, 1.0, comb));
    float glow = max(dot(look, gSun), 0.0);
    back += ink(0.02) * (0.22 * pow(glow, 4.0) + 0.25 * pow(glow, 30.0) * (0.85 + 0.15 * cos(60.0 * acos(min(glow, 1.0)) - 0.8 * gT)) + 0.9 * pow(glow, 160.0));
    back *= 1.5 + 0.8 * uBackLayer;
    back = mix(back, back * 0.75 + ink(0.45) * crest * 0.45, sea);

    vec3 col = vec3(0.0);
    float through = 1.0;
    for (int i = 0; i < SL_KEEP; i++) {
        if (gAt[i] > 9e3) break;
        vec4 c = gCol[i];
        col += through * c.rgb;
        through *= 1.0 - clamp(c.a, 0.0, 1.0);
    }
    col += through * back;

    col *= 0.6 + 0.4 * clamp(uIntensity, 0.0, 2.0);
    col = max(col, 0.0) * 1.55;
    col = col / (1.0 + 0.55 * max(col.r, max(col.g, col.b)));
    fragColor = vec4(grade(col * 1.2), 1.0);
}

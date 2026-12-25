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

// Prism Jewel: five solids of coloured glass standing in one another, and in their common heart the next five.
//
// Fractal family: the great compounds, nested without end. Five cubes turned about a fivefold axis a fifth of a turn
// apart share one centre; cut their corners and they are five tetrahedra, five octahedra, five cuboctahedra. They
// slide through one another, coming to rest in the perfect compound and leaving it again. What all five share, their
// core, is lit, and holds the same compound at half the size, and that one another. On the glass, and on the sky, is
// drawn where the five cut each other, at every size at once: a stellation. A ray meets every solid exactly, no march.
//
// ---- audio ------------------------------------------------------------------
//
//   bass       the lit core swells
//   kick       the five are pushed apart and fall back; a shell of light runs out over glass and sky
//   snare      the corners are cut away
//   mids       the solids slide
//   notes      each of the five is a voice and brightens with its notes
//   hats       the edges glint
//   build      all five close into one, then one more slides out with every bar
//   drop       we fall in: compound inside compound opens round the eye
//   section    other solids, other hues
//
// ---- the six knobs ----------------------------------------------------------
//
//   PULSE    Burst        how far the kick throws the five apart
//   TEXTURE  Stellation   plain panes .. panes and sky cut into stars within stars
//   FLOW     Slide        solids at rest in the perfect compound .. always sliding, the sky stirred
//   TONE     Glass        clear, edges only .. deep coloured glass; turns the hues
//   BUILD    Cut          cubes, sharp tetrahedra, round cuboctahedra
//   SPACE    Closeness    a jewel in a wide sky .. inside the glass
//
// Formula and Morph go on through the solids, Warp and Turbulence stir the sky and bend the panes, Spawn adds loose
// stones, Fractal another scale of the stellation, Front layer the size of the outer five, Back layer the sky's
// scale, Shadow the depth of the glass, Escape colour the hues of the stars.
//
// Written from scratch; no code was taken from any published shader.

#define PJ_TAU 6.2831853
#define PJ_FIVE 5
#define PJ_LEVELS 4
#define PJ_LOOSE 7
#define PJ_ALL (PJ_FIVE * PJ_LEVELS + PJ_LOOSE)

vec3 gInk[12];
vec2 gTurn[PJ_FIVE];   // cos and sin of where each of the five stands about the fivefold axis
float gDetail;
float gScroll;
vec3 gTilt;       // leans the shells over, so that none closes on itself in the sky
float gRing;
float gRingK;

mat2 pjRot(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }

vec3 pjInk(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    vec3 x = vec3(0.0, 4.0, 8.0) - fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x.x + k), 0.0), b = max(1.0 - abs(x.y + k), 0.0), c = max(1.0 - abs(x.z + k), 0.0);
    a.x += max(-x.z - 3.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}

/** a brought into one turn, and toward nought by k: a thing that settles takes the short way. */
float pjSettle(float a, float k) { return (a - PJ_TAU * floor(a / PJ_TAU + 0.5)) * (1.0 - k); }

mat3 pjEuler(vec3 a) {
    vec3 c = cos(a), s = sin(a);
    return mat3(c.y * c.z, c.y * s.z, -s.y, s.x * s.y * c.z - c.x * s.z, s.x * s.y * s.z + c.x * c.z, s.x * c.y,
                c.x * s.y * c.z + s.x * s.z, c.x * s.y * s.z - s.x * c.z, c.x * c.y);
}

/** Into the frame whose third axis is the fivefold one, turned to stand with one of the five; then on the cube's axes. */
vec3 pjTo(vec3 p, vec2 cs) {
    vec2 q = vec2(cs.x * p.x + cs.y * p.y, cs.x * p.y - cs.y * p.x);
    return vec3(q.x, 0.850651 * q.y + 0.525731 * p.z, 0.850651 * p.z - 0.525731 * q.y);
}

/** And back. */
vec3 pjFrom(vec3 v, vec2 cs) {
    vec3 q = vec3(v.x, 0.850651 * v.y - 0.525731 * v.z, 0.525731 * v.y + 0.850651 * v.z);
    return vec3(cs.x * q.x - cs.y * q.y, cs.x * q.y + cs.y * q.x, q.z);
}

/** The four corner planes of the cube's axes. */
vec4 pjCorners(vec3 v) {
    return vec4(v.x + v.y + v.z, v.x - v.y - v.z, -v.x + v.y - v.z, -v.x - v.y + v.z) * 0.57735;
}

/** The solids: x where one set of four corners is cut, y the other set, z the size. 1.75 is uncut. */
vec3 pjForm(float k) {
    k = mod(k, 5.0);
    if (k < 0.5) return vec3(0.60, 1.75, 1.08);  // tetrahedra
    if (k < 1.5) return vec3(1.75, 1.75, 0.86);  // cubes
    if (k < 2.5) return vec3(0.60, 0.60, 1.55);  // octahedra
    if (k < 3.5) return vec3(1.75, 0.60, 1.08);  // tetrahedra, the other hand
    return vec3(1.155, 1.155, 1.05);             // cuboctahedra
}

/**
 * The stellation at p: how the five solids, at every power of two of their size, cut the place up. Out: x the lines, y
 * the count of solids it lies in the odd shells of, 0..5, z the ridges, w how far through its shells it is.
 */
vec4 pjStars(vec3 p, vec2 cut, float detail, float px) {
    float lines = 0.0;
    float odd = 0.0;
    float ridge = 0.0;
    float deep = 0.0;
    float r = max(length(p), 1e-4);
    float fine = px * detail / r * 1.5;
    for (int j = 0; j < PJ_FIVE; j++) {
        vec3 v = pjTo(p, gTurn[j]);
        vec4 c = pjCorners(v);
        vec3 a = abs(v);
        vec4 b = max(c / cut.x, -c / cut.y);
        float m1 = max(a.x, max(a.y, a.z));
        float m2 = a.x + a.y + a.z - m1 - min(a.x, min(a.y, a.z));
        float t1 = max(max(b.x, b.y), max(b.z, b.w));
        float g = max(m1, t1);
        float l = log2(g) * detail - gScroll + dot(p, gTilt);
        float f = abs(fract(l) - 0.5) * 2.0;
        deep += 0.2 * fract(l);
        float w = 0.035 + 3.0 * fine;
        lines += smoothstep(1.0 - w, 1.0 - 0.25 * w, f) * smoothstep(0.7, 0.2, w);
        odd += smoothstep(0.5 - w, 0.5 + w, abs(fract(0.5 * l) - 0.5) * 2.0);
        float e = min(abs(m1 - max(m2, t1)), abs(t1 - m1) + 0.02) / r;
        float we = 0.010 + 1.5 * px / r;
        ridge += 0.010 / we * smoothstep(we, 0.2 * we, e);
    }
    return vec4(lines, odd, ridge, deep);
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = uKnob[0], k1 = uKnob[1], k2 = uKnob[2], k3 = uKnob[3], k4 = uKnob[4], k5 = uKnob[5];
    float live = 1.0 - neonQuiet();
    float pulse = 2.0 * k0;
    float kick = min(neonKick(), 1.0) * live;
    float snare = min(sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)), 1.0) * live;
    float hat = clamp(max(neonSparkle(), 0.6 * sndLevel(SND_TREBLE_ATT) - 0.2), 0.0, 1.0) * live;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2);
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2);
    float climb = SND_CLIMB;
    float drop = SND_IN_DROP;
    vec3 clock = uSoundTimeSped;
    float t = 0.6 * clock.x + 0.4 * clock.y;
    float phase = clamp(SND_BAR_PHASE, 0.0, 1.0);
    float bar = mod(SND_BAR_COUNT, 600.0) + smoothstep(0.0, 0.6, phase);

    // Five voices, five hues: three neighbours, and two across from them.
    float tone = 0.9 * (k3 - 0.5) + 0.011 * t + 0.23 * SND_SECTION_GLIDE - 0.04 * climb + 0.12 * SND_CHORD_HUE + 0.35 * drop;
    for (int i = 0; i < 12; i++) {
        float x = float(i) / 12.0;
        float h = tone + 0.30 * x * smoothstep(1.0, 0.86, x) + 0.28 * smoothstep(0.50, 0.62, x) * smoothstep(1.0, 0.86, x);
        h += 0.095 * sin(PJ_TAU * (h - 0.10));
        vec3 c = 0.5 + 0.5 * cos(PJ_TAU * (vec3(0.80, 0.15, 0.45) + h));
        gInk[i] = neonPal(mix(c, c * c * 1.35, 0.7), h);
    }

    // Where the five stand: at rest a fifth of a turn apart, sliding on to the next rest; in a build one after another.
    float go = 0.5 * bar + 0.10 * mids + 1.6 * (k2 - 0.5) * sin(0.6 * t);
    float rest = floor(go) + smoothstep((0.30 - 0.3 * k2) * (1.0 - drop), 1.0 - 0.55 * drop, fract(go));
    // One, two, three, four fifths apart and back: every rest is a perfect compound.
    rest = 4.0 - abs(mod(rest, 6.0) - 3.0);
    for (int j = 0; j < PJ_FIVE; j++) {
        float fj = float(j);
        float out_ = 0.0;
        for (int i = 1; i <= j; i++) out_ += smoothstep(0.0, 1.0, climb - float(i) + 0.7);
        float a = PJ_TAU / 5.0 * mix(fj * rest, out_, SND_IN_BUILD);
        gTurn[j] = vec2(cos(a), sin(a));
    }
    float fg = 0.25 * bar + 1.3 * SND_SECTION_GLIDE + 5.0 * neonForm() + 2.0 * uFormula + 3.0 * (k4 - 0.5) + 1.0 + drop;
    float f0 = floor(fg);
    vec3 form = mix(pjForm(f0), pjForm(f0 + 1.0), smoothstep(0.25, 0.75, fg - f0));
    form.xy *= 1.0 - 0.16 * snare;

    gDetail = 1.0 + 1.6 * k1 + 1.2 * clamp(uFractal, 0.0, 1.0);
    gScroll = 0.32 * t + 0.6 * pulse * kick;
    gRing = 3.4 * (1.0 - kick);
    gRingK = pulse * smoothstep(0.02, 0.35, kick);

    // The endless nest: half a level to the bar, each compound twice the next.
    float z = 0.5 * bar + 0.05 * t;
    float fz = fract(z);
    float id0 = floor(z);
    float narrow = clamp(uSceneView.x, 0.42, 1.0);
    float dist = mix(5.2, 2.6, k5) * mix(1.4, 1.0, smoothstep(0.42, 1.0, narrow)) * (1.0 + 0.14 * sin(0.5 * t)) * (1.0 - 0.3 * uCamDolly);
    dist = mix(dist, mix(2.4, 1.0, k5), drop);
    float way = 0.33 * t + 1.3 * SND_SECTION_GLIDE + 0.3 * clamp(uCamPos.x, -1.0, 1.0);
    // In the drop the eye comes to rest on the fivefold axis, and every nest turns its star to it.
    way = pjSettle(way, drop) + 0.16 * drop * sin(0.8 * t);
    float lift = 0.55 * sin(0.41 * t + 0.7) * (1.0 - 0.75 * drop);
    vec3 fw = -vec3(sin(way) * cos(lift), sin(lift), cos(way) * cos(lift));
    vec3 rt = normalize(cross(vec3(0.15 * sin(0.3 * t), 1.0, 0.0), fw));
    vec3 upv = cross(fw, rt);
    vec2 aside = vec2(0.26 * narrow * sin(0.47 * t + 1.0), 0.16 * cos(0.39 * t)) * (1.0 - drop);
    float focal = uCamFocal * mix(1.0, 0.72, drop);
    vec3 ro = -fw * dist;
    vec3 rd = normalize(mat3(rt, upv, fw) * (uCamBasis * vec3(uv - aside, focal)));
    float px = 1.0 / (uResolution.y * focal);
    vec3 key = normalize(rt * 0.7 + upv * 0.8 - fw * 0.5);

    vec3 col = vec3(0.0);
    float through = 1.0;
    vec3 o = ro;
    vec3 d = rd;
    // What the eye meets first, for the panes' own drawing.
    float tn = 1e4;
    vec3 nn = vec3(0.0);
    vec3 at = vec3(0.0);
    float who = 0.0;
    float atPx = 1.0;
    float atFade = 0.0;
    float coreIn = -1e4;
    float coreOut = 1e4;
    float lvIn = 1e4;
    vec3 lvN = vec3(0.0);
    float glow = 0.0;
    float deep = mix(0.5, 1.0, clamp(uShadow, 0.0, 1.0));

    // Detail: how many nests deep.
    int nests = int(clamp(uSteps / 32.0, 2.0, float(PJ_LEVELS)));
    for (int s = 0; s < PJ_ALL; s++) {
        int L = s / PJ_FIVE;
        int j = s - L * PJ_FIVE;
        bool loose = s >= PJ_FIVE * PJ_LEVELS;
        if (!loose && L >= nests) continue;
        float fade = 1.0;
        float size;
        vec3 c = vec3(0.0);
        vec2 cs;
        vec3 fm = form;
        mat3 turn;
        if (loose) {
            float n = float(s - PJ_FIVE * PJ_LEVELS);
            fade = clamp(4.0 + 3.0 * clamp(uSpawn, 0.0, 1.0) - n, 0.0, 1.0) * (1.0 - drop);
            if (fade <= 0.0) break;
            j = int(mod(n * 2.0, 5.0));
            float a = 2.4 * n + (0.25 + 0.05 * n) * t;
            float R = 2.6 + 0.5 * sin(1.7 * n + 0.3 * t) + 0.5 * pulse * kick;
            c = vec3(R * cos(a), 1.1 * sin(1.3 * a + n), R * sin(a));
            size = (0.17 + 0.05 * n * (1.0 - 0.12 * n)) * fade * (1.0 + 0.6 * uFrontLayer);
            turn = pjEuler(vec3(a, 1.3 * a, n));
            cs = vec2(1.0, 0.0);
            fm = pjForm(n * 2.0);
        } else {
            float lv = float(L);
            size = exp2(fz - lv) * (0.98 + 0.22 * k0 * (bass - 0.45)) * form.z * (L == 0 ? 1.0 + 0.4 * uFrontLayer : 1.0);
            if (L == 0) fade = smoothstep(1.0, 0.45, fz);
            if (L == nests - 1) fade = smoothstep(0.0, 0.5, fz);
            float id = id0 + lv;
            // Each nest tumbles its own way, and keeps it as it grows.
            turn = pjEuler(vec3(pjSettle(0.23 * t * (mod(id, 2.0) < 0.5 ? 1.0 : -1.0) + 2.4 * mod(id, 5.0), drop), pjSettle(0.31 * t * (mod(id, 3.0) < 0.5 ? -1.0 : 1.0), drop), 0.0));
            turn = turn * pjEuler(vec3(0.0, 0.0, (mod(id, 2.0) < 0.5 ? 0.35 : -0.35) * t));
            cs = gTurn[j];
            // The kick pushes the five apart, each its own way.
            c = turn * vec3(cs, 0.0) * (0.16 * pulse * kick + 0.22 * neonChaos()) * size;
        }
        float fj = float(j);
        vec3 lo = (o - c) * turn / size;
        vec3 ld = d * turn / size;
        vec3 vo = pjTo(lo, cs);
        vec3 vd = pjTo(ld, cs);
        vec4 co = pjCorners(vo);
        vec4 cd = pjCorners(vd);
        // Three pairs of faces, four of corners.
        vec3 ia = 1.0 / (abs(vd) + 1e-6) ;
        vec3 ma = -vo * sign(vd) * ia;
        vec3 n3 = ma - ia;
        vec3 f3 = ma + ia;
        vec4 ib = 1.0 / (abs(cd) + 1e-6);
        vec4 up = step(0.0, cd);
        vec4 n4 = (-co * sign(cd) - mix(vec4(fm.x), vec4(fm.y), up)) * ib;
        vec4 f4 = (-co * sign(cd) + mix(vec4(fm.y), vec4(fm.x), up)) * ib;
        float a_ = max(max(n3.x, max(n3.y, n3.z)), max(max(n4.x, n4.y), max(n4.z, n4.w)));
        float b_ = min(min(f3.x, min(f3.y, f3.z)), min(min(f4.x, f4.y), min(f4.z, f4.w)));
        if (!loose && j == 0) { coreIn = -1e4; coreOut = 1e4; lvIn = 1e4; }
        coreIn = max(coreIn, a_);
        coreOut = min(coreOut, b_);
        if (a_ < b_ && b_ > 0.01) {
            float note = sndChroma(mod(fj * 5.0 + 2.0, 12.0)) * live * (0.4 + 1.2 * k0);
            vec3 own = pjInk(0.12 * fj + 0.04 * float(L) + (fj > 2.5 ? 0.24 : 0.0));
            float w = 0.016 + 1.3 * px * max(a_, 0.3) / size;
            // Its two walls on the ray: how near an edge each is met, and how it is turned.
            for (int e = 0; e < 2; e++) {
                float te = e == 0 ? a_ : b_;
                if (te < 0.02) continue;
                vec3 v = vo + vd * te;
                vec4 q = co + cd * te;
                vec3 r3 = 1.0 - abs(v);
                vec4 r4 = min(fm.x - q, fm.y + q);
                // The face itself is the smallest of the seven, the edge the next.
                float m1 = min(min(r3.x, min(r3.y, r3.z)), min(min(r4.x, r4.y), min(r4.z, r4.w)));
                vec3 k3_ = vec3(lessThan(r3, vec3(m1 + 1e-4)));
                vec4 k4_ = vec4(lessThan(r4, vec4(m1 + 1e-4)));
                r3 += k3_ * 9.0;
                r4 += k4_ * 9.0;
                float m2 = min(min(r3.x, min(r3.y, r3.z)), min(min(r4.x, r4.y), min(r4.z, r4.w)));
                if (dot(k3_, vec3(1.0)) + dot(k4_, vec4(1.0)) > 1.5) m2 = m1;
                vec3 nv = k3_ * sign(v);
                vec4 sq = k4_ * mix(vec4(1.0), vec4(-1.0), step(fm.y + q, fm.x - q));
                nv += 0.57735 * vec3(sq.x + sq.y - sq.z - sq.w, sq.x - sq.y + sq.z - sq.w, sq.x - sq.y - sq.z + sq.w);
                vec3 n = turn * pjFrom(normalize(nv + 1e-5), cs);
                float edge = 0.016 / w * smoothstep(w, 0.25 * w, m2);
                float halo = exp(-14.0 * m2);
                float lit = max(dot(n, key), 0.0);
                float face = e == 0 ? 1.0 : 0.38;
                vec3 light = own * (0.015 + 0.16 * lit * lit * lit + 0.35 * note * note) * mix(0.15, 1.6, k3) * (0.35 + 1.3 * halo);
                light += mix(own, vec3(1.0, 0.96, 0.9), 0.35) * edge * (0.85 + 1.1 * hat);
                light += own * halo * halo * (0.30 + 0.5 * note);
                col += through * fade * face * light;
                if (e == 0 && te < tn && (loose || L < 2) && fade > 0.05) {
                    tn = te; nn = n; at = loose ? v : (lo + ld * te); who = 0.12 * fj + (fj > 2.5 ? 0.24 : 0.0); atPx = px * te / size; atFade = fade * (loose ? 0.4 : 1.0);
                }
                if (e == 0 && te < lvIn) { lvIn = te; lvN = n; }
            }
        }
        if (!loose && j == PJ_FIVE - 1) {
            // What all five share is lit from within; the ray is bent as it goes in.
            float long_ = (coreOut - max(coreIn, 0.0)) / size;
            if (long_ > 0.0) {
                float g = 1.0 - exp(-0.55 * long_ * (0.6 + 1.0 * bass));
                col += through * fade * pjInk(0.62 + 0.05 * float(L)) * g * mix(0.2, 0.5, k3) * (1.0 - 0.75 * drop);
                through *= 1.0 - 0.45 * fade * g * deep;
            }
            if (lvIn < 1e3 && lvIn > 0.02) {
                through *= 1.0 - 0.40 * fade * deep * mix(0.6, 1.3, k3);
                vec3 p = o + d * lvIn;
                vec3 b = refract(d, lvN, 1.0 / 1.22);
                if (dot(b, b) > 0.5) d = normalize(mix(d, b, fade * 0.8));
                o = p - d * lvIn;
            }
        }
    }

    // The heart of hearts: a spark, its size the bass.
    vec3 off = o - d * dot(o, d);
    float near_ = dot(off, off) / (0.02 + 0.05 * bass);
    col += (0.25 + 0.75 * through) * mix(pjInk(0.62), vec3(1.0, 0.93, 0.85), exp(-near_)) * (0.9 / (1.0 + near_ * near_) + 0.25 / (1.0 + near_)) * (1.0 - 0.6 * drop);

    // The panes' stellation, the sky through the glass and the sky in the glass: one drawing, three places.
    float fres = tn < 1e3 ? 0.10 + 0.90 * pow(1.0 - clamp(-dot(nn, rd), 0.0, 1.0), 4.0) : 0.0;
    float stir = 0.08 + 0.75 * k2 * k2 + 0.5 * neonFlow() + 0.3 * neonChaos();
    for (int i = 0; i < 3; i++) {
        if (i > 0 && tn > 1e3) break;
        bool pane = i == 1;
        vec3 dir = i == 2 ? reflect(rd, nn) : d;
        vec3 p;
        float see;
        float fine;
        if (pane) { p = at; see = atFade * mix(0.1, 1.0, k1); fine = atPx; }
        else {
            vec3 w = dir * 2.2;
            for (int k = 0; k < 3; k++) w += stir * sin(w.yzx * (1.4 + 0.3 * float(k)) + vec3(0.0, 2.1, 4.2) + vec3(0.19, -0.15, 0.11) * t);
            p = w * (1.0 - 0.4 * uBackLayer);
            see = i == 0 ? through : fres * atFade;
            fine = px * 2.4 * (i == 0 ? 1.0 : 2.0);
        }
        gTilt = pane ? vec3(0.0) : vec3(0.75, 0.62, -0.55);
        vec4 f = pjStars(p, pane ? form.xy : vec2(1.0, 1.0), pane ? gDetail : 1.7 * gDetail, fine);
        float r = length(p);
        float ring = gRingK * exp(-6.0 * (r - gRing) * (r - gRing));
        if (!pane) ring = gRingK * exp(-3.0 * sqr(length(p.xy) - 0.7 * gRing));
        float hue = pane ? who : 0.05;
        hue += (0.085 + 0.10 * uEscapeColor) * f.y;
        float parity = (0.5 - 0.5 * cos(3.14159 * f.y)) * (0.35 + 1.3 * f.w * f.w * 2.0);
        vec3 c = pjInk(hue) * (pane ? 0.02 + 0.42 * parity * parity : 0.05 + 0.10 * f.w + 0.36 * parity) * (1.0 + 2.0 * ring);
        c += pjInk(hue + 0.55) * min(f.x, 1.5) * (pane ? 0.75 : 0.42) * (1.0 + 2.5 * ring);
        c += pjInk(hue + 0.30) * min(f.z, 1.5) * (pane ? 0.0 : 0.22);
        if (i == 2) c *= 1.8;
        col += see * c * mix(0.6, 1.2, k1);
    }
    col = max(mix(vec3(dot(col, vec3(0.299, 0.587, 0.114))), col, 1.3), 0.0);
    col *= 1.45 * neonGlow();
    float top = max(max(col.r, col.g), max(col.b, 1e-4));
    col *= (1.0 - exp(-top)) / top;
    fragColor = vec4(grade(col), 1.0);
}

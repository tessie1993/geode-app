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

// Prism Crown: a solid of coloured glass that grows its stars one after another, shell on shell, with the same stars in its
// heart, and all of it standing inside a greater one of its own kind.
//
// Fractal family: Schlaefli's stellations. Let the faces of a solid run on past its edges until they meet again: that is
// its first star; let them run on, and there is the next. Here nothing is drawn but the planes themselves, ten pairs of them.
// The number of planes one stands beyond is the number of the shell one is in, and every crossing of a plane is a piece of
// glass between two shells. A ray is therefore answered exactly, plane after plane in the order it meets them, without a
// march. In the last room of all, which is beyond no plane, the figure stands again, smaller and turned; and what is
// seen all round is the same figure again, so great that we are inside its first room.
//
// The planes lean: from the ten pairs of the icosahedron, over the dodecahedron and the octahedron together, to the rhombic
// solids, and every star of the one melts into a star of the next.
//
// Music: each pair of planes is a note, and all its panes in all shells light when it sounds; the kick is a sphere of light
// that runs out from the heart through every shell and on over the great one; the snare tips the planes toward the next
// solid; the bass draws the first room wide; the mids stir the marbling and turn the figures against each other; the hats are the leads
// between the panes; the pitch is the height of the light. The build lets out one more shell with every bar, and on the drop
// we are drawn into the heart, and crown after crown open out of the heart and pass over us, one to every two bars.
//
// Morph and Formula lean the planes on toward the next solid, Warp and Turbulence stir the marbling in the panes, Spawn
// lets out more shells, Fractal the figure within the heart, Front layer is the size of the figure, Back layer that of the
// great one, Soft shadows the smoke in the glass, Escape colour how far the hue goes from shell to shell.
// The knobs: 0 PULSE how hard it answers; 1 TEXTURE clear panes, or panes full of marbling and lines; 2 FLOW how fast all
// turns; 3 TONE the hues and how deep the glass is; 4 BUILD how many shells are out; 5 SPACE how near we stand.
//
// Cost: no march. At most 26 panes to a ray, ten planes looked at twice for each. Own code from the mathematics.

#define CR_TAU 6.2831853
#define CR_N 10
#define CR_WALK 34
#define CR_INKS 8

vec3 gInk[CR_INKS];
vec3 gN[CR_N];
float gH[CR_N];
float gSwim;
float gStir;

mat2 turn(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }

mat3 euler(vec3 a) {
    vec3 c = cos(a), s = sin(a);
    return mat3(c.y * c.z, c.y * s.z, -s.y,
                s.x * s.y * c.z - c.x * s.z, s.x * s.y * s.z + c.x * c.z, s.x * c.y,
                c.x * s.y * c.z + s.x * s.z, c.x * s.y * s.z - s.x * c.z, c.x * c.y);
}

vec3 ink(float t) {
    float x = fract(t) * float(CR_INKS);
    int i = int(x);
    x = fract(x);
    return mix(gInk[i & 7], gInk[(i + 1) & 7], x * x * (3.0 - 2.0 * x));
}

/** The marbling, one liquid through all the glass there is: x its level, y a second, slower one. */
vec2 marble(vec3 p) {
    vec3 q = p;
    for (int i = 0; i < 3; i++) q += gStir * sin(q.yzx * (1.3 + 0.55 * float(i)) + vec3(0.0, 2.1, 4.2) + gSwim * (i == 1 ? -1.0 : 1.0));
    return vec2(0.5 * (q.x + q.y - 0.8 * q.z), 0.5 + 0.5 * sin(1.7 * q.z + q.x));
}

void main() {
    vec2 uv = growBirths2(view());
    float awake = 1.0 - neonQuiet();
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    float pulse = 2.0 * k0 * (0.4 + 1.2 * k0);
    float kick = min(neonKick(), 1.0) * awake;
    float snare = sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)) * awake;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2);
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2);
    float treb = clamp(sndLevel(SND_TREBLE_ATT), 0.0, 1.2);
    float hats = neonSparkle();
    vec3 clock = uSoundTimeSped;
    float into = clamp(SND_BAR_PHASE, 0.0, 1.0);
    into = mix(into, smoothstep(0.0, 1.0, into), 0.35);
    float bars = SND_BAR_COUNT + into;
    float beats = mod(SND_BEAT_COUNT, 256.0) + clamp(SND_BEAT_PHASE, 0.0, 1.0);
    float climb = SND_CLIMB;
    float drop = SND_IN_DROP;
    float sect = SND_SECTION_GLIDE;

    float tone = 0.9 * (k3 - 0.5) + 0.17 * sect + 0.014 * bars + 0.30 * drop + 0.05 * SND_CHORD_HUE;
    for (int i = 0; i < CR_INKS; i++) {
        float t = float(i) / float(CR_INKS);
        vec3 own = clamp(vec3(0.54, 0.33, 0.55) + vec3(0.52, 0.44, 0.52) * cos(CR_TAU * (t + vec3(0.0, 0.50, 0.27))), 0.0, 1.0);
        own = mix(own, own * own, 0.4);
        gInk[i] = neonPal(own, t);
    }

    // The planes: four pairs that face the corners of a cube, six that lean from one solid to the next.
    float lean = 0.5 + 0.5 * sin(0.78 * bars + 0.5 * sect + 2.6 * neonForm() + 0.07 * snare * pulse);
    lean = mix(lean, 1.0 - lean, clamp(uFormula, 0.0, 1.0));
    float x = mix(2.618, 1.05, smoothstep(0.05, 0.95, lean));
    // Where the six lean over, the four stand off, so that they cut only the stars.
    float off = 0.16 * sin(CR_TAU * 0.5 * lean) + 0.05 * sin(0.27 * bars);
    for (int i = 0; i < CR_N; i++) {
        vec3 v;
        if (i < 4) v = vec3(1.0, (i & 1) == 0 ? 1.0 : -1.0, (i & 2) == 0 ? 1.0 : -1.0);
        else {
            v = vec3(0.0, i < 7 ? 1.0 : -1.0, x);
            int c = (i - 4) % 3;
            v = c == 0 ? v : (c == 1 ? v.yzx : v.zxy);
        }
        gN[i] = normalize(v);
        gH[i] = i < 4 ? 1.0 + off : 1.0 - 0.5 * off;
    }

    // Three figures, one in another: the great one, the crown, the heart.
    vec3 size = vec3(4.6 * (1.0 + 0.35 * uBackLayer), 0.62 * (1.0 + 0.4 * uFrontLayer) * (1.0 + 0.09 * bass * pulse), 0.0);
    size.y *= mix(1.0, 1.55, drop);
    size.z = size.y * mix(0.20, 0.30, clamp(uFractal, 0.0, 1.0)) * (1.0 - 0.45 * drop) * (1.0 + 0.30 * kick * pulse);
    float pace = 0.35 + 1.3 * k2;
    vec3 a0 = vec3(0.05 * clock.y, 0.07 * clock.x, 0.04 * clock.y) * pace;
    vec3 a1 = vec3(0.42 + 0.20 * sin(0.33 * bars), 0.21 * clock.y * pace + 0.125 * bars, 0.25 * sin(0.27 * bars));
    vec3 a2 = vec3(-0.33 * clock.y * pace, 0.27 * clock.x * pace, 0.4 * sin(0.5 * bars));
    // In the drop all three grow without end, each into the place of the next, and pass over us: a star every two bars.
    // It hangs before us for a while, then comes quickly, on a bar.
    float grown_ = 0.5 * bars + 0.72;
    float gone_ = floor(grown_);
    float part = grown_ - gone_;
    vec3 age = part + vec3(2.0, 1.0, 0.0);
    vec3 which = gone_ - vec3(2.0, 1.0, 0.0);
    vec3 big = exp2(3.0 * (age - 1.0 + 0.111 * sin(CR_TAU * (part - 0.72))) - 2.57) * (1.0 + 0.05 * bass * pulse);
    size = exp2(mix(log2(size), log2(big), drop));
    vec3 there = mix(vec3(1.0), smoothstep(vec3(0.0), vec3(0.25), age) * smoothstep(vec3(3.0), vec3(2.2), age), drop);
    vec3 step_ = vec3(1.9, 2.4, 1.1);
    vec3 roam = vec3(0.10, 0.16, 0.07) * clock.y * pace;
    mat3 f0 = euler(mix(a0, mod(which.x, 64.0) * step_ + roam, drop));
    mat3 f1 = euler(mix(a1, mod(which.y, 64.0) * step_ + roam, drop));
    mat3 f2 = euler(mix(a2, mod(which.z, 64.0) * step_ + roam, drop));
    vec3 tint = mix(vec3(0.42, 0.0, 0.58), 0.37 * which, drop);

    // How far out the shells are: one more to every bar of the build.
    float out_ = 2.4 + 3.6 * (k4 - 0.5) + 1.3 * sin(1.1 * bars + 2.2) * (1.0 - 0.6 * clamp(climb, 0.0, 1.0)) + 0.8 * clamp(climb, 0.0, 5.0) + 2.0 * uSpawn + 1.5 * drop;
    out_ = clamp(out_, 0.4, 7.5);
    float ring = (1.0 - kick) * 5.5;
    float ringOn = kick * pulse;
    gSwim = 0.30 * clock.y + 0.12 * clock.x;
    gStir = 0.35 + 0.45 * k2 + 0.4 * neonFlow() + 0.3 * neonChaos() + 0.03 * mids;

    // The eye: round the crown, above it and below, and in the drop within its first room.
    float way = 0.30 * bars + 0.8 * sect + 0.06 * clock.y;
    float lift = 0.35 + 0.55 * sin(0.47 * bars + 0.4);
    float narrow = clamp(uSceneView.x, 0.42, 1.0);
    float dist = mix(3.9, 2.1, k5) * mix(1.35, 1.0, smoothstep(0.42, 1.0, narrow)) * (1.0 + 0.26 * sin(1.3 * bars + 0.6)) * (1.0 + 0.04 * climb);
    vec3 dir = vec3(sin(way) * cos(lift), sin(lift), cos(way) * cos(lift));
    vec3 ro = dir * mix(dist, 1.02, smoothstep(0.0, 1.0, drop)) * (1.0 - 0.15 * uCamDolly);
    vec3 fw = normalize(-dir + (0.18 + 0.10 * (1.0 - drop)) * vec3(sin(0.7 * bars), cos(0.5 * bars), 0.0));
    vec3 rt = normalize(cross(vec3(0.15 * sin(0.4 * bars), 1.0, 0.0), fw));
    vec3 up = cross(fw, rt);
    float focal = uCamFocal * mix(0.80, 0.50, drop);
    vec3 rd = normalize(mat3(rt, up, fw) * (uCamBasis * vec3(turn(0.25 * drop * bars) * uv, focal)));
    float px = 2.0 / (uResolution.y * focal);
    float high = mix(0.5, clamp(SND_PITCH_HEIGHT, 0.0, 1.0), clamp(SND_PITCH_CONFIDENCE, 0.0, 1.0));
    vec3 lamp = normalize(rt * 0.55 + up * (0.4 + 0.6 * high) - fw * 0.5);

    // Every figure sees the ray in its own frame, so for all three the planes are met once here.
    vec2 ab[CR_N * 3];
    vec2 room[3];
    for (int k = 0; k < 3; k++) {
        mat3 f = k == 0 ? f0 : (k == 1 ? f1 : f2);
        float s = k == 0 ? size.x : (k == 1 ? size.y : size.z);
        vec3 o = ro * f, d = rd * f;
        float tn = 0.0, tf = 1.0e4;
        for (int i = 0; i < CR_N; i++) {
            float a = dot(d, gN[i]), b = dot(o, gN[i]);
            a = abs(a) < 1.0e-5 ? 1.0e-5 : a;
            ab[k * CR_N + i] = vec2(a, b);
            float h = gH[i] * s / abs(a), m = -b / a;
            tn = max(tn, m - h);
            tf = min(tf, m + h);
        }
        room[k] = vec2(tn, tf);
    }
    float end0 = room[0].y;
    vec2 in1 = room[1].x < room[1].y ? room[1] : vec2(end0);

    vec3 col = vec3(0.0);
    vec3 thr = vec3(1.0);
    float t = 0.0;
    int leg = 0;        // before the crown's first room, in it, after it, and beyond the great one's
    int panes = int(clamp(uSteps * 0.27, 10.0, 26.0));
    float depth = mix(0.30, 0.72, k3);
    for (int w = 0; w < CR_WALK; w++) {
        if (panes <= 0 || leg > 3) break;
        int k = leg == 1 ? 2 : (leg == 3 ? 0 : 1);
        float end = leg == 0 ? in1.x : (leg == 1 ? in1.y : (leg == 2 ? end0 : 1.0e4));
        float s = k == 0 ? size.x : (k == 1 ? size.y : size.z);
        int base = k * CR_N;
        // The next plane on the way.
        float tn = 1.0e5;
        int hit = -1;
        for (int i = 0; i < CR_N; i++) {
            vec2 l = ab[base + i];
            float h = gH[i] * s / abs(l.x), m = -l.y / l.x;
            float e = m - h > t + 3.0e-5 * s ? m - h : m + h;
            if (e > t + 3.0e-5 * s && e < tn) { tn = e; hit = i; }
        }
        if (hit < 0 || tn > end) {
            // The door into the first room is itself a pane, and it is drawn on the way in.
            t = max(t, end - 2.0e-4 * s);
            leg++;
            continue;
        }
        t = tn;
        // How many planes this place is beyond, and how near the next lead is.
        float beyond = 0.0;
        float near1 = 1.0e3, near2 = 1.0e3;
        for (int j = 0; j < CR_N; j++) {
            if (j == hit) continue;
            vec2 l = ab[base + j];
            float v = abs(l.x * t + l.y) - gH[j] * s;
            beyond += step(0.0, v);
            float c = dot(gN[hit], gN[j]);
            float e = abs(v) / sqrt(max(1.0 - c * c, 0.02));
            if (e < near1) { near2 = near1; near1 = e; } else near2 = min(near2, e);
        }
        float far = t;
        // The shell is let out from its foot: a pane reaches as far as the light has got.
        float r = length(ro + rd * t) / s;
        float shown = out_;
        if (k == 0) shown = 2.6 + 0.4 * climb + 1.2 * k4;
        if (k == 2) shown = 1.6 + 2.0 * uFractal + 0.8 * sin(0.8 * bars + 2.0);
        float old = k == 0 ? age.x : (k == 1 ? age.y : age.z);
        shown = mix(shown, 1.4 + 2.8 * smoothstep(0.0, 1.5, old) + 2.0 * (k4 - 0.5), drop);
        float here = clamp(shown - beyond + 1.0, 0.0, 1.0);
        // A shell on its way out is cut by a sphere that opens.
        float grow = here * here * (3.0 - 2.0 * here) * (1.6 + 0.9 * beyond) - (r - 1.0);
        if (here <= 0.0 || grow < 0.0) continue;
        panes--;
        vec3 at = ro + rd * t;
        vec2 l0 = ab[base + hit];
        mat3 f = k == 0 ? f0 : (k == 1 ? f1 : f2);
        vec3 n = f * gN[hit] * -sign(l0.x);
        float ndv = max(abs(l0.x), 0.02);
        float wide = px * far / s;
        near1 /= s;
        near2 /= s;
        float fog = exp(-0.055 * far);
        float side = sign(l0.x * t + l0.y);
        float note = sndChroma(mod(float(hit) * 7.0 + (side > 0.0 ? 0.0 : 5.0), 12.0));
        note *= note * awake;
        float hue = tone + (0.05 + 0.12 * uEscapeColor) * beyond + 0.13 * float(hit % 3) + (k == 0 ? tint.x : (k == 1 ? tint.y : tint.z));
        vec2 mb = marble((k == 0 ? mix(3.0, 1.3, drop) : 1.3) * at / s + 7.0 * (k == 0 ? tint.x : (k == 1 ? tint.y : tint.z)));
        vec3 own = ink(hue + 0.10 * mb.x * k1);
        // Lines in the glass that keep to the leads, with the marbling running through them.
        float level = near1 * mix(3.0, 13.0, k1) + 0.9 * mb.x * k1;
        float lw = wide * mix(3.0, 13.0, k1);
        float line_ = smoothstep(0.80, 0.97, abs(fract(level) - 0.5) * 2.0) * smoothstep(0.35, 0.08, lw) * smoothstep(0.0, 0.3, k1);
        float lw0 = min(0.010, 3.0 * wide);
        float lead = smoothstep(lw0 + 1.5 * wide, 0.4 * lw0 + 0.4 * wide, near1) * clamp(0.018 / (wide + 0.002), 0.0, 1.0);
        float glowE = exp(-14.0 * near1) + 0.5 * exp(-14.0 * near2);
        float rim = pow(1.0 - ndv, 3.0);
        float key = max(dot(n, lamp), 0.0);
        vec3 rr = reflect(rd, n);
        float sheet = 3.4 * rr.y + 1.7 * sin(2.4 * rr.x + 0.21 * clock.y) + 1.4 * rr.z;
        vec3 rain = smoothstep(vec3(0.74) - (0.04 + 0.10 * treb) * vec3(1.0, 0.0, -1.0), vec3(1.0), vec3(sin(sheet)));
        float ringD = (k == 2 ? r * size.z / size.y : r * s / size.y) - ring;
        float band = exp(-2.2 * ringD * ringD) * ringOn;
        float cutRim = exp(-28.0 * grow) * step(here, 0.999);
        // The marbling lies in bands, each a little darker toward its hem.
        float bandM = fract(1.4 * mb.x + 0.13 * float(hit));
        float vein = smoothstep(0.90, 0.99, bandM) + 0.6 * smoothstep(0.10, 0.02, bandM);
        vec3 c = own * own * (0.05 + 0.40 * key * key + (0.10 + 0.30 * k1) * mb.y * bandM * bandM);
        c += ink(hue + 0.46) * vein * k1 * (k == 0 ? 0.7 : 0.4) * smoothstep(0.25, 0.04, 5.0 * wide);
        c += rain * mix(vec3(1.0), own * 1.5, 0.5) * (0.12 + 0.6 * rim);
        c += ink(hue + 0.32) * line_ * (0.30 + 0.5 * mb.y);
        c += own * glowE * (0.14 + 0.35 * note) * (1.0 - 0.5 * drop);
        c += mix(own, vec3(1.0), 0.45) * lead * (0.75 + 1.0 * hats + 0.6 * band);
        c += ink(hue + 0.12) * (note * 0.42 * (0.3 + 0.7 * mb.y) + band * 0.60 + cutRim * 0.9);
        // How much of what is behind comes through, and in what colour.
        float solid = clamp(mix(0.24, 0.46, depth) + 0.5 * rim + 0.55 * lead + 0.25 * line_ + (k == 0 ? 0.30 * (1.0 - drop) : 0.0), 0.0, 0.97);
        solid = mix(solid, 1.0, 0.0) * mix(0.75, 1.0, clamp(uShadow, 0.0, 1.0));
        float soft = smoothstep(0.0, 0.10, grow) * smoothstep(0.02 + 0.10 * drop, 0.3 + 0.9 * drop, far) * (k == 0 ? there.x : (k == 1 ? there.y : there.z));
        col += thr * c * fog * soft * (k == 0 ? 0.75 + 0.25 * drop : 1.0);
        thr *= mix(vec3(1.0), (1.0 - solid) * mix(vec3(1.0), own * 1.25 + 0.12, depth), soft);
        if (max(thr.x, max(thr.y, thr.z)) < 0.03) break;
    }
    // Past the last pane the marbling goes on by itself.
    vec2 mb = marble(2.0 * rd + 1.0);
    float vein = smoothstep(0.75, 0.98, abs(fract(2.2 * mb.x ) - 0.5) * 2.0);
    col += thr * (ink(tone + 0.62 + 0.1 * mb.x) * (0.05 + 0.10 * mb.y) + ink(tone + 0.2) * vein * 0.25);
    float grey = dot(col, vec3(0.3, 0.5, 0.2));
    col = max(mix(vec3(grey), col, 1.12), 0.0);
    col = col * col * 1.6 / (col + 0.5 + 0.2 * drop);
    fragColor = vec4(neonFinish(col, 1.35), 1.0);
}

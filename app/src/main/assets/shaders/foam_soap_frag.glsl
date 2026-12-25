#version 300 es
#define VIEW_OWNS_SHAPE
/*
 * Soap: soap films stretched inside soap films, wires where they end, turning slowly for ever.
 *
 * Family: nested minimal surfaces. Five shells sit one inside the other, each 0.6 the size of the last. Each
 * holds a film that melts between Scherk's tower, Enneper's ruffle and Costa's three sheets, and shows the
 * light bands of its own thickness. Behind hangs one vast draining film with froth, circles in the gaps
 * between circles, where it has run thin.
 *
 * Music: the bass swells the shells; a kick sends a thick wave out from the heart through every film and across
 * the vast one; the snare turns the shells against each other; hats are the glints; notes light the wires and
 * the froth; the mids open the handles of the sheets. In a build every bar bears a new shell at the heart and
 * wrings the films tighter. At the drop all shells turn to face the eye as one great flower of film.
 *
 * Knobs: PULSE how hard the films swell and are struck, TEXTURE how thick the film is and how many bands it
 * carries, FLOW how far the films are wrung and stirred, TONE hue and from clear film to dyed film, BUILD how
 * many wings the films have, SPACE from a small jewel to being inside it.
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

#define FS_TAU 6.2831853
#define FS_STEPS 64
#define FS_FILMS 6

/** Films within films: how many shells are drawn at once. */
#define FS_SHELLS 5
/** Each shell so much smaller than the last. */
#define FS_IN 0.60
#define fsShell(k) pow(FS_IN, float(k))

vec3 gInk[12];
float gT;
vec3 gKind[FS_SHELLS];   // each shell's film: Scherk's tower, Enneper's ruffle, Costa's three sheets
vec4 gHow[FS_SHELLS];    // wings, wringing, how far it has risen, handle
mat3 gTurn[FS_SHELLS];
float gRose;     // how far all the shells have turned to face us as one rosette
vec3 gMany;      // and of how many petals: this section's and the next's, and how far from one to the other
float gFreq;     // storeys of the tower
float gFine;     // a ripple on the film
float gThick;
float gWild;
float gTint;     // from clear rainbow film to dyed film
float gSpin;     // how open the froth behind is
vec2 gWave;

mat2 fsRot(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }

vec3 fsInk(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    vec3 x = vec3(0.0, 4.0, 8.0) - fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x.x + k), 0.0), b = max(1.0 - abs(x.y + k), 0.0), c = max(1.0 - abs(x.z + k), 0.0);
    a.x += max(-x.z - 3.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}

/** The colours of a film so thick, in half waves of red: two mirrored lights that beat against each other. */
vec3 fsFilm(float d) {
    d = abs(d);
    vec3 s = sin(3.14159265 * d * vec3(1.0, 1.21, 1.46));
    vec3 c = mix(vec3(0.5), s * s, exp(-0.10 * d));
    c = c * c * (3.0 - 2.0 * c);
    return mix(c, fsInk(0.23 * d) * (0.25 + 0.9 * dot(c, vec3(0.33))), gTint);
}

/** The film of shell k at p, in that shell's own size: 0 on it. */
float field(vec3 p, int k) {
    vec4 how = gHow[k];
    vec3 kind = gKind[k];
    float r = length(p.xy) + 1e-4;
    // Swirled round its axis and heavier on one side, a film never has a left that mirrors its right.
    float a = atan(p.y, p.x) + (0.75 - 0.35 * gRose) * r;
    float wave = mix(sin(how.x * a + how.y * p.z) * (0.85 + 0.45 * sin(a + 0.6 * p.z + how.z)), mix(sin(gMany.x * a + 0.6 * how.y * p.z), sin(gMany.y * a + 0.6 * how.y * p.z), gMany.z), gRose);
    float g = r * r * (0.55 + 0.45 * r);
    float scherk = (sin(gFreq * p.z - how.z) - g * wave) / (1.0 + g);
    float e = min(r, 2.2);
    float enneper = (p.z + 0.22 * p.x - 0.27 * e * e * wave - 0.10 * e * e * cos(3.4 * r - how.z)) / (0.6 + 0.35 * e);
    const float ca = 0.62;
    float cat = length(p.xy - vec2(0.22, 0.12)) - ca * cosh(min(abs(p.z) * 1.45, 3.0));
    float costa = (p.z * cat - how.w * wave * exp(-3.0 * (r - ca) * (r - ca) - 4.0 * p.z * p.z)) / (0.35 + 0.8 * abs(cat) + 0.7 * abs(p.z));
    float f = kind.x * scherk + kind.y * enneper + kind.z * costa * 1.6;
    return f + gFine * sin(7.0 * p.x + 2.0 * p.z) * sin(7.0 * p.y - gT) * sin(6.0 * p.z);
}

/** The flowing thickness: warp fed by warp. */
vec3 fsFlow(vec3 w) {
    w += 0.12 * uFractal * sin(w.yzx * 6.0 + gT);
    for (int i = 0; i < 3; i++) w += (0.45 + 0.35 * gWild) * sin(w.yzx * 1.6 + vec3(0.0, 2.1, 4.2) + vec3(0.23, -0.19, 0.16) * gT * (1.0 + 0.4 * float(i)));
    return w;
}

/** Froth: bubbles in the gaps between bubbles, for ever. The colour of the walls that cross here. */
vec3 fsFroth(vec3 p, float px) {
    float s = 1.0;
    vec3 c = vec3(0.0);
    for (int i = 0; i < 5; i++) {
        p = 2.0 * fract(0.5 * p + 0.5) - 1.0;
        float k = gSpin / max(dot(p, p), 0.05);
        p *= k;
        s *= k;
        float seen = smoothstep(0.30, 0.04, px * s);
        float e = abs(length(p) - 1.09 * gSpin) / s;
        float w = 0.0016 / sqrt(s) + 0.5 * px;
        c += fsInk(0.11 * float(i) + 0.1) * (1.0 - smoothstep(w, w + 1.2 * px, e) + 0.16 * exp(-e / (6.0 * w))) * seen * (0.35 + 0.9 * sndChroma(float(i * 7 % 12)));
    }
    return c;
}

/** Behind it all one vast film, hanging and draining: black where it is thinnest, ringed where it is thick. */
vec3 fsSky(vec3 d, vec2 uv) {
    vec3 w = fsFlow(d * 2.3 * (1.0 - 0.4 * uBackLayer));
    float r = length(uv);
    float k = (r - gWave.x) * 4.0;
    float th = 1.2 + 0.8 * w.x + 0.5 * w.y - 0.6 * d.y + gWave.y * k * exp(-k * k);
    th += 0.22 * sin(4.0 * w.z + 3.0 * w.x) * sin(3.0 * w.y);
    // Thick at the foot, it is ringed with the orders of colour; thin at the top, it goes black before it breaks.
    float s = 1.1 + th * 1.25;
    vec3 c = fsFilm(s);
    c = mix(c, c * c, 0.4);
    float lo = min(c.r, min(c.g, c.b));
    c = max(c - 0.8 * lo, 0.0);
    float thin = smoothstep(-0.2, 1.6, s);
    c *= (0.10 + 0.55 * thin) * (0.55 + 0.45 * sin(2.0 * w.z + w.x));
    // Every order of colour ends in a thread.
    float px = fwidth(s) * 2.0 + 0.01;
    float e = abs(fract(s) - 0.5) * 2.0;
    c += fsInk(0.55 + 0.05 * floor(s)) * smoothstep(1.0 - px - 0.07, 1.0 - 0.3 * px, e) * 0.6 * smoothstep(0.7, 0.2, px) * thin;
    // Where the film runs thin, froth has gathered.
    vec3 q = d * (1.1 + 0.5 * uSpawn) + 0.10 * w + vec3(0.03 * gT, 0.02 * gT, 0.35 + 0.12 * sin(0.21 * gT));
    float bare = 1.0 - smoothstep(0.10, 0.45, max(c.r, max(c.g, c.b)));
    c += (fsInk(0.62 + 0.1 * w.x) * 0.10 + (0.50 + 0.35 * uFractal + gWave.y * exp(-k * k)) * fsFroth(q, length(fwidth(q)))) * (0.22 + 0.78 * bare);
    return c;
}

/** Light on a film of thickness th: rgb its colour, a how much it hides. */
vec4 fsLit(vec3 n, vec3 d, float th, float hat) {
    float ndv = min(abs(dot(n, d)), 1.0);
    float fr = pow(1.0 - ndv, 3.0);
    vec3 r = reflect(d, n);
    float sp = pow(max(dot(r, normalize(vec3(-0.5, 0.8, -0.6))), 0.0), 60.0) + 0.6 * pow(max(dot(r, normalize(vec3(0.7, 0.2, -0.5))), 0.0), 90.0);
    vec3 c = fsFilm(th * (0.55 + 0.45 * ndv));
    // The film keeps the strongest of its colours: a film is never grey.
    float lo = min(c.r, min(c.g, c.b));
    c = max(c - 0.75 * lo, 0.0) * 1.25;
    float s = th * (0.55 + 0.45 * ndv);
    c += fsInk(0.12 * floor(s) + 0.4) * smoothstep(0.86, 1.0, abs(fract(s) - 0.5) * 2.0) * 0.5;
    c = c * (0.40 + 0.70 * fr + 0.45 * smoothstep(-0.2, 1.0, r.y)) + sp * (0.6 + 0.9 * hat);
    return vec4(c, 0.52 + 0.42 * fr);
}

float fsHash(float n) { return fract(sin(n * 12.9898 + 4.1) * 43758.547); }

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
    float climb = SND_CLIMB;
    float drop = SND_IN_DROP;

    gT = uSoundTimeSped.x * 0.6 + uSoundTimeSped.y * 0.6;
    float tone = 0.8 * (k3 - 0.5) + 0.012 * gT + 0.19 * SND_SECTION_GLIDE;
    for (int i = 0; i < 12; i++) {
        float t = float(i) / 12.0 + tone;
        vec3 c = 0.5 + 0.5 * cos(FS_TAU * (vec3(0.0, 0.35, 0.65) + t));
        gInk[i] = neonPal(mix(c, c * c * 1.3, 0.6), t);
    }
    gRose = drop;
    float petals = floor(SND_SECTION_GLIDE);
    gMany = vec3(5.0 + mod(vec2(petals, petals + 1.0), 4.0), SND_SECTION_GLIDE - petals);
    gFreq = 3.1;
    gFine = 0.10 * max(k1 - 0.5, 0.0) * 2.0 + 0.06 * neonChaos();
    gWild = k2 + neonFlow();
    gThick = 1.0 + 3.2 * k1;
    gTint = 0.10 + 0.75 * k3;
    gSpin = 1.05 + 0.25 * k2 + 0.06 * sin(0.17 * gT) + 0.05 * min(climb, 5.0);
    gWave = vec2(1.9 * (1.0 - kick), 0.9 * pulse * smoothstep(0.02, 0.35, kick));

    // The shells grow, the outermost thins away, and a new one is born at the heart: one a bar in a build or a drop.
    float grown = 0.10 * gT + (state >= 2.0 && state <= 3.0 ? SND_SECTION_BARS + into : 0.0);
    float turn_ = floor(grown);
    float frac_ = grown - turn_;
    float R0 = 2.0 * (1.0 + 0.26 * (bass - 0.6) * pulse + 0.10 * kick * pulse) * exp2(1.4 * (k5 - 0.5)) * (1.0 + 0.2 * uFrontLayer) + 1.5 * drop;
    for (int k = 0; k < FS_SHELLS; k++) {
        float id = mod(float(k) - turn_, 64.0);
        float h1 = fsHash(id + 7.0 * sec), h2 = fsHash(id + 45.0);
        float m = 0.13 * gT + 2.094 * id + 2.5 * neonForm();
        vec3 kd = pow(0.5 + 0.5 * cos(m - vec3(0.0, 2.094, 4.189)), vec3(3.0));
        gKind[k] = kd / dot(kd, vec3(1.0));
        float side = mod(id, 2.0) < 0.5 ? 1.0 : -1.0;
        gHow[k] = vec4(2.0 + floor(h1 * 2.0 + 5.0 * k4 * (0.4 + 0.6 * h2) + uSpawn * h2), side * (1.6 * (k2 - 0.3) + 0.7 * sin(0.3 * gT + id) + 0.45 * climb), side * 0.7 * gT, 0.35 + 0.4 * mids);
        float a = side * (0.25 * gT + 0.5 * snare * pulse * 0.4) + 6.0 * h1;
        float b = (1.2 + 0.9 * sin(0.17 * gT + 5.0 * h2)) * (1.0 - drop) + 0.35 * drop * sin(0.4 * gT + 0.7 * id);
        mat3 rx = mat3(1.0, 0.0, 0.0, 0.0, cos(b), sin(b), 0.0, -sin(b), cos(b));
        mat3 rz = mat3(cos(a), sin(a), 0.0, -sin(a), cos(a), 0.0, 0.0, 0.0, 1.0);
        gTurn[k] = rz * rx;
    }

    float narrow = clamp(uSceneView.x, 0.45, 1.0);
    vec3 ro = vec3(vec2(0.95 * narrow, 0.7) * sin(vec2(0.23, 0.31) * gT + vec2(0.0, 1.0)) * (1.0 - drop), -(4.6 + 0.6 * sin(0.3 * gT)) / mix(narrow, 1.0, 0.35));
    vec3 rd = normalize(uCamBasis * vec3(uv, uCamFocal));
    vec3 col = vec3(0.0);
    float through = 1.0;
    float px = 1.0 / (uResolution.y * uCamFocal);

    float b = dot(ro, rd);
    float c2 = dot(ro, ro) - b * b;      // how near the ray comes to the heart, squared
    float big = R0 * pow(FS_IN, -frac_);
    float t = 0.0;
    if (c2 < big * big) {
        float h = sqrt(big * big - c2);
        t = max(-b - h, 0.05);
        float r = length(ro + rd * (t + 0.001));
        int k = int(clamp(floor(log(r / big) / log(FS_IN)), 0.0, float(FS_SHELLS - 1)));
        float R = big * fsShell(k);
        float was = 0.0;
        float tw = t;
        bool fresh = true;
        int films = 0;
        int most = int(min(uSteps, float(FS_STEPS)));
        for (int i = 0; i < FS_STEPS; i++) {
            if (i >= most) break;
            // Where this shell ends for the ray: at the next one in, or out through its own skin.
            float in2 = FS_IN * FS_IN * R * R - c2;
            float stop = -b + sqrt(max(R * R - c2, 0.0));
            bool inward = false;
            if (k < FS_SHELLS - 1 && in2 > 0.0 && -b - sqrt(in2) > t - 1e-4 && !fresh) { stop = -b - sqrt(in2); inward = true; }
            if (k < FS_SHELLS - 1 && in2 > 0.0 && fresh && t < -b) { stop = -b - sqrt(in2); inward = true; }
            bool last = t >= stop - 1e-4;
            if (last) t = stop;
            float scale = 2.0 / R;
            vec3 o = gTurn[k] * ro * scale;
            vec3 d = gTurn[k] * rd * scale;
            float f = field(o + d * t, k);
            bool cross_ = !fresh && f * was < 0.0;
            bool end = fresh || last;
            if (cross_ || end) {
                float th = cross_ ? mix(tw, t, was / (was - f)) : t;
                vec3 p = o + d * th;
                vec3 n = vec3(0.0);
                for (int j = min(int(uLife), 0); j < 4; j++) {
                    vec3 e = 0.5773 * (2.0 * vec3(float(((j + 3) >> 1) & 1), float((j >> 1) & 1), float(j & 1)) - 1.0);
                    n += e * field(p + e * 0.004, k);
                }
                float g = length(n) / 0.004 * 0.75 + 1e-4;
                n = normalize(n) * gTurn[k];
                float fade = (k == 0 ? 1.0 - smoothstep(0.55, 1.0, frac_) : 1.0) * smoothstep(0.25, 1.7, t);
                float id = mod(float(k) - turn_, 12.0);
                float note = sndChroma(mod(id * 7.0, 12.0));
                if (cross_ && films < FS_FILMS) {
                    films++;
                    vec3 w = fsFlow(p * 0.9 + id);
                    float dd = gThick + 0.7 * w.x + 0.5 * w.z + 0.3 * p.z + 0.4 * id;
                    float run = log2(max(length(p) / scale, 0.01)) - mix(2.0, -4.0, kick);
                    dd += gWave.y * exp(-2.0 * run * run);
                    vec4 c = fsLit(n, rd, dd, hat);
                    col += through * c.rgb * fade * (0.75 + 0.6 * note);
                    through *= 1.0 - c.a * fade;
                }
                if (end) {
                    // The wires run where a film ends.
                    float e = abs(f) / (g * scale);
                    float wr = 0.013 * R * (fresh && !inward ? 1.0 : 0.8) * (1.0 + kick * pulse * 0.5);
                    float near_ = smoothstep(0.8, 2.8, t);
                    float on = smoothstep(wr + px * t, max(wr - px * t, 0.0), e) * fade * near_;
                    vec3 c = mix(vec3(1.0, 0.78, 0.45), fsInk(0.12 * id), 0.5) * (0.25 + 1.1 * sqrt(max(1.0 - e * e / (wr * wr), 0.0)));
                    col += through * (c * on + fsInk(0.12 * id) * exp(-e / (4.0 * wr)) * fade * near_ * (0.10 + 0.55 * note));
                    through *= 1.0 - on;
                }
                if (through < 0.03) break;
            }
            was = f;
            tw = t;
            fresh = false;
            if (last) {
                k += inward ? 1 : -1;
                if (k < 0) break;
                R = big * fsShell(k);
                fresh = true;
                t += 1e-3 * R;
            } else t = min(t + max(abs(f) * 0.35 / scale, R / 17.0), stop);
        }
    }
    col += fsSky(rd, uv) * through;
    fragColor = vec4(neonFinish(col, 1.15), 1.0);
}

#version 300 es
#define VIEW_OWNS_SHAPE
/*
 * Fall: falling for ever through a sponge of cells, each cell opening on a smaller one of the same kind.
 *
 * Family: a Kleinian group, made of mirrors and mirror balls only. The struts are the edges where two mirrors
 * meet and the filigree hangs on the mirror ball between one cell and the next, so cages sit inside cages at
 * every size and in every corner. A screw thread twists the well so that nothing in it is symmetrical for long.
 *
 * Music: the song's own clock is the fall; the bass pulls the eye down and tightens the balls; a kick runs a
 * swelling up out of the depths, cell by cell, and out over the sky; the snare rolls the eye; hats are the
 * glints; notes light the threads of the cell that carries them. A build drops one whole cell a bar and opens
 * the filigree. At the drop the well is bent until its other end comes into view: two wells, one pouring into
 * the other.
 *
 * Knobs: PULSE how hard the music pulls, TEXTURE how fine the filigree is, FLOW how fast the fall and how tight
 * the screw, TONE the hues, BUILD from thin wire cages to full coils, SPACE how far apart the cells lie.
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

#define FL_TAU 6.2831853
#define FL_STEPS 80
#define FL_FOLDS 7

vec3 gInk[12];
float gT;
float gFall;     // how many cells deep, falling for ever
float gOpen;     // half the log depth of one cell
vec4 gBall;      // the mirror ball that makes cells within cells: centre, squared radius
vec3 gBend;      // bends the endless well until its far end comes round into view
float gBar;      // how thick the struts are
float gPane;     // how much the panes have closed
float gLace;
vec2 gWave;
float gTurn;
float gRing;
float gStir;
float gSide;     // which side of the well, so that the two sides are never dyed alike
float gFine;     // how near the last field() came to the size of a pixel

vec4 gSeen;      // of the last field(): cell depth, fold count, strut or pane, along

mat2 flRot(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }

vec3 flInk(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    vec3 x = vec3(0.0, 4.0, 8.0) - fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x.x + k), 0.0), b = max(1.0 - abs(x.y + k), 0.0), c = max(1.0 - abs(x.z + k), 0.0);
    a.x += max(-x.z - 3.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}

/** Distance to the sponge. Every fold is a mirror or a mirror ball, so angles are kept and struts stay round. */
float field(vec3 p, float px) {
    // Bend: with gBend 0 the well has one end; as it grows the other end comes in from far away.
    float pp = dot(p, p);
    float s = 1.0 / max(1.0 - 2.0 * dot(gBend, p) + dot(gBend, gBend) * pp, 0.02);
    p = (p - gBend * pp) * s;
    // Depth: a mirror ball at each cell's skin, taken all at once.
    float r = length(p) + 1e-6;
    // A screw thread down the well: nothing in it has a left that mirrors its right.
    float l = log(r);
    p.xz *= flRot(gTurn * l);
    p.xy *= flRot(0.7 * gTurn * l + 0.4);
    gSide = dot(p, vec3(0.6, 0.5, -0.62)) / r;
    l = l / (2.0 * gOpen) + gFall;
    float cell = floor(l + 0.5);
    float f = l - cell;
    if (mod(cell, 2.0) > 0.5) f = -f;
    float to = exp(2.0 * gOpen * f);
    s *= to / r;
    p *= to / r;
    p += gStir * sin(p.yzx * 5.0 + vec3(gT, 0.0, 2.0));
    float lo = exp(-gOpen), hi = exp(gOpen);
    float n = 0.0;
    for (int i = 0; i < FL_FOLDS; i++) {
        p = abs(p);
        if (p.x < p.y) p.xy = p.yx;
        if (p.y < p.z) p.yz = p.zy;
        if (p.x < p.y) p.xy = p.yx;
        vec3 q = p - gBall.xyz;
        float k = gBall.w / max(dot(q, q), 1e-4);
        bool in_ = k > 1.0;
        if (in_) { p = gBall.xyz + q * k; s *= k; n += 1.0; }
        r = dot(p, p);
        k = 1.0;
        if (r < lo * lo) k = lo * lo / r;
        if (r > hi * hi) k = hi * hi / r;
        if (k == 1.0 && !in_) break;
        if (s * px > 0.05) break;
        p *= k;
        s *= k;
    }
    // The chamber's five walls, and the edges where two of them meet.
    r = length(p);
    float a = p.z;
    float b = (p.y - p.z) * 0.7071;
    float c = (p.x - p.y) * 0.7071;
    float d = length(p - gBall.xyz) - sqrt(gBall.w);
    float e = min(r - lo, hi - r);
    float ring = exp(-9.0 * pow(cell - f - gWave.x, 2.0)) * gWave.y;
    float w = gBar * (0.55 + 0.45 * r) * (1.0 + ring);
    float b1 = length(vec2(d, a)), b2 = length(vec2(d, e)), b3 = length(vec2(e, c)), b4 = length(vec2(d, b)) + 0.5 * w;
    float bar = min(min(b1, b2), min(b3, b4)) - w;
    // Panes of filigree hang between the struts, on the skin between one cell and the next.
    float web = abs(sin(gLace * a) + sin(gLace * b) + sin(gLace * d + gT));
    float pane = max(abs(e) - 0.15 * w, (web - 0.30 * gPane) / gLace);
    float fine = s * px;
    pane = max(pane, d - 0.30 * gPane) + 4.0 * max(fine - 0.009, 0.0);
    float o = min(bar, pane);
    float along = b1 < min(b2, min(b3, b4)) ? atan(d, a) : (b2 < min(b3, b4) ? atan(d, e) : (b3 < b4 ? atan(e, c) : atan(d, b)));
    gSeen = vec4(cell - f, n, bar < pane ? 0.0 : 1.0, bar < pane ? along : web);
    gFine = fine;
    gRing = ring;
    return o / s;
}

vec3 flSky(vec3 d, vec2 uv) {
    vec3 w = d * 2.0 + 0.3 * uBackLayer;
    for (int i = 0; i < 3; i++) w += 0.6 * sin(w.yzx * 1.7 + vec3(0.0, 2.0, 4.0) + 0.2 * gT);
    float k = (length(uv) - 0.3 * gWave.x) * 4.0;
    float m = 0.5 + 0.5 * sin(w.x + w.y + 1.5 * sin(w.z));
    vec3 c = flInk(0.55 + 0.10 * w.x) * (0.03 + 0.10 * m * m);
    float th = w.z * 1.5 + w.y;
    float e = abs(fract(th) - 0.5) * 2.0;
    float px = fwidth(th) * 2.0;
    c += flInk(0.3 + 0.07 * floor(th)) * smoothstep(1.0 - 0.10 - px, 1.0 - 0.3 * px, e) * (0.35 + gWave.y * exp(-k * k));
    return c;
}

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
    float into = smoothstep(0.0, 0.42, phase);
    float climb = SND_CLIMB;
    float drop = SND_IN_DROP;

    gT = uSoundTimeSped.x * 0.6 + uSoundTimeSped.y * 0.6;
    float tone = 0.8 * (k3 - 0.5) + 0.012 * gT + 0.19 * SND_SECTION_GLIDE;
    for (int i = 0; i < 12; i++) {
        float t = float(i) / 12.0 + tone;
        vec3 c = 0.5 + 0.5 * cos(FL_TAU * (vec3(0.0, 0.35, 0.65) + t));
        gInk[i] = neonPal(mix(c, c * c * 1.3, 0.6), t);
    }
    float m1 = sin(0.13 * gT + 1.7 * SND_SECTION_GLIDE), m2 = sin(0.17 * gT + 2.0 + 0.9 * SND_SECTION_GLIDE);
    gFall = -(0.16 * gT * (0.6 + 0.8 * k2) + (state >= 2.0 && state <= 3.0 ? SND_SECTION_BARS + into : 0.0));
    gOpen = 0.42 + 0.22 * (k5 - 0.5) + 0.05 * m1;
    vec3 ax = normalize(vec3(1.0, 0.30 + 0.17 * m2 + 0.45 * neonForm(), 0.16 + 0.14 * m1 + 0.10 * climb * (1.0 - drop)));
    float rad = 0.35 + 0.03 * m1 + 0.06 * (bass - 0.6) * pulse + 0.16 * (k4 - 0.5) + 0.04 * uSpawn;
    gBall = vec4(ax * sqrt(1.0 + rad * rad * 0.7), rad * rad);
    gBar = 0.035 * (1.0 - 0.35 * drop) * (0.7 + 0.8 * k4) * (1.0 + 0.5 * uFrontLayer) * (1.0 + 0.5 * kick * pulse);
    gStir = 0.05 * neonChaos();
    gPane = 0.5 + k4 + 0.15 * climb;
    gLace = 22.0 * exp2(2.6 * (k1 - 0.5)) + 8.0 * uFractal;
    gTurn = 0.55 + 0.9 * (k2 - 0.2) + 0.4 * neonFlow() + 0.2 * m2;
    gWave = vec2(-5.0 + 7.0 * (1.0 - kick), 0.9 * pulse * smoothstep(0.02, 0.35, kick));

    // The eye stays one length from the bottom of the well; the well itself pours past it.
    float yaw = 0.21 * gT + 2.0 * SND_SECTION_GLIDE, pitch = 0.5 + 0.35 * sin(0.16 * gT);
    vec3 ro = vec3(cos(yaw) * cos(pitch), sin(pitch), sin(yaw) * cos(pitch)) * (1.0 - 0.30 * (bass - 0.6) * pulse);
    vec3 at = 0.25 * vec3(sin(0.3 * gT), cos(0.23 * gT), sin(0.19 * gT + 1.0));
    vec3 fw = normalize(at - ro);
    vec3 sd = normalize(cross(fw, vec3(0.13, 1.0, 0.07)));
    // At the drop the eye stands off to one side, and the well turns out to have two ends: what falls in at one pours out at the other.
    float narrow = clamp(uSceneView.x, 0.45, 1.0);
    float wide = 1.9 + 0.25 * sin(0.2 * gT);
    vec3 way = sd * cos(0.5 * gT) + cross(sd, fw) * sin(0.5 * gT);
    gBend = way * drop / wide;
    vec3 off = way * wide * 0.5 - fw * 1.9 / mix(narrow, 1.0, 0.3);
    ro = mix(ro, off, drop);
    fw = normalize(mix(at - ro, fw, drop));
    sd = normalize(cross(fw, vec3(0.13, 1.0, 0.07)));
    mat3 cam = mat3(sd, cross(sd, fw), fw);
    vec2 q = flRot(0.4 * sin(0.21 * gT) + 0.25 * snare * pulse) * uv;
    vec3 rd = normalize(cam * (uCamBasis * vec3(q, 1.05)));

    vec3 col = vec3(0.0), glow = vec3(0.0);
    float px = 0.8 / (uResolution.y * 1.05);
    float t = 0.02 + 0.9 * drop, d = 0.0;
    vec3 n = vec3(0.0), hit = vec3(0.0);
    vec4 seen = vec4(0.0);
    float rung = 0.0, side = 0.0, small = 0.0, crowd = 0.0;
    int tap = -1;
    int most = int(min(uSteps, float(FL_STEPS)));
    for (int i = 0; i < FL_STEPS + 4; i++) {
        vec3 e = tap < 0 ? vec3(0.0) : 0.5773 * (2.0 * vec3(float(((tap + 3) >> 1) & 1), float((tap >> 1) & 1), float(tap & 1)) - 1.0);
        vec3 p = tap < 0 ? ro + rd * t : hit + e * max(px * t, 2e-4);
        d = field(p, px * t);
        if (tap >= 0) {
            n += e * d;
            if (++tap > 3) break;
            continue;
        }
        // A clear way for the eye.
        d = max(d + 0.16 * (1.0 - smoothstep(0.1, 1.1, t - 0.9 * drop)), 0.16 + 0.9 * drop - t);
        glow += flInk(0.09 * gSeen.x + 0.05 * gSeen.y) * 0.013 / (1.0 + 70.0 * d) * (0.3 + sndChroma(mod(gSeen.x * 7.0, 12.0)));
        if (d < px * t) { hit = p; seen = gSeen; rung = gRing; side = gSide; small = smoothstep(0.003, 0.020, gFine); crowd = float(i) / float(most); tap = 0; continue; }
        t += d * 0.75;
        if (t > 14.0 || i > most) break;
    }
    if (tap > 3) {
        n = normalize(n + 1e-6);
        float ndv = max(dot(n, -rd), 0.0);
        vec3 r = reflect(rd, n);
        vec3 key = normalize(vec3(0.4, 0.8, -0.3));
        float id = floor(seen.x + 0.5);
        float note = sndChroma(mod(id * 7.0, 12.0));
        float pane = seen.z;
        float hue = 0.10 * seen.x + 0.05 * seen.y * (1.0 - small) + 0.13 * side;
        float lam = 0.5 + 0.5 * dot(n, key);
        float deep = exp(-0.30 * pow(max(t - 1.1 * drop, 0.0), 2.0)) * (1.0 - 0.92 * small);
        // Struts: dark lacquer with a light thread wound along each; panes: glass with a lit rim.
        float th = seen.w * 4.0 / FL_TAU + 0.35 * seen.x;
        float line = smoothstep(0.80, 0.97, abs(fract(th) - 0.5) * 2.0) * (1.0 - small);
        vec3 body = flInk(hue) * flInk(hue + 0.04) * 1.4 * (0.05 + 0.65 * lam * lam * lam);
        vec3 film = flInk(hue + 0.22 + 0.30 * ndv);
        col = body + film * pow(1.0 - ndv, 2.0) * 1.7 + film * line * 1.3 * (0.25 + 0.9 * note);
        col = mix(col, flInk(hue + 0.12) * (0.05 + 0.25 * lam) + film * smoothstep(0.12 * gPane, 0.28 * gPane, seen.w) * (0.6 + 1.0 * note), pane);
        float sp = pow(max(dot(r, key), 0.0), 30.0) + 0.6 * pow(max(dot(r, normalize(vec3(-0.7, 0.1, 0.5))), 0.0), 50.0);
        col += sp * (0.35 + 0.8 * hat) * mix(vec3(1.0), film, 0.4);
        col += flInk(hue + 0.4) * rung * 0.8;
        col *= 1.15 - 0.75 * crowd;
        vec3 mist = flInk(0.10 * seen.x + 0.08) * (0.03 + 0.05 * lam) + flInk(hue + 0.3) * rung * 0.35;
        col = mix(mist, col, deep);
    } else col = flSky(rd, uv);
    col += glow;
    fragColor = vec4(neonFinish(col, 1.5), 1.0);
}

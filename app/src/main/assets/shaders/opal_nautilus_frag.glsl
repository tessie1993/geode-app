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

// Opal Nautilus: a shell that is every shell, built of lit rooms, over a floor of its own fossils.
//
// Fractal family: the logarithmic spiral, in Raup's shell space, with the folded sutures of ammonites.
//
// THE SHELL is one tube wound on a spiral that is the same at every size. Four numbers say what it is: how fast it
// widens, how fat it is, how far it slides down its axis, how it is ribbed. They never rest, so the flat nautilus draws
// out into a turret, thickens to a conch, uncoils to a ram's horn, and is always one shell. It goes on growing at the
// lip: the rooms are born there small and wander out for ever, yet nothing gets bigger, since the spiral has no size.
// THE ROOMS are cut off by walls whose edge is folded, and the folds are folded (naFold): where they meet the skin they
// draw an ammonite's sutures. Every other pane between two sutures is open, so one looks through fractal windows into
// room behind room, strung on a thread of light. THE FLOOR is polished stone full of the same shells, sawn through.
//
// ---- audio ------------------------------------------------------------------
//
//   spectrum   the rooms: the lows light the great ones at the lip, the highs the small ones at the heart
//   bass       the tube fattens
//   kick       a swelling runs from the heart along the coil to the lip, and on over the floor
//   snare      the walls fold deeper
//   mids       growth: how fast the rooms wander out
//   hats       the rims of the windows glint
//   pitch      the height of the light
//   build      another shell to every bar, taller and more thorned, and the eye climbs round it
//   drop       we go in at the lip and fly down inside the tube, through wall after folded wall
//   section    another shell, other hues
//
// ---- the six knobs ----------------------------------------------------------
//
//   PULSE    Swell         how much bass and kick move the tube
//   TEXTURE  Sutures       plain curved walls .. walls folded within folds
//   FLOW     Growth lines  smooth .. waved and wrung
//   TONE     Mother of pearl   turns the hues, from dark horn to bright nacre
//   BUILD    Coil          loose thin horn .. fat shell with closed coils
//   SPACE    Turret        flat as a plate .. a tall tower; draws the eye nearer
//
// Complexity (Morph) moves on through the shells, Warp and Turbulence wring them, Fractal folds the sutures again,
// Spawn opens more windows, Front layer the thorns, Back layer the size of the fossils.
//
// Written from scratch from Raup's four numbers; no code was taken from any published shader.

#define NA_TAU 6.2831853
#define NA_STEPS 96

vec3 gInk[12];
float gW;         // widening: the log of the growth in one turn
float gDown;      // slide along the axis
float gFat;       // the tube, against its distance from the axis
float gRib;       // ribs, and thorns on them
float gThorn;
float gRooms;     // rooms to a turn
float gInside;    // 0 the shell from without .. 1 the tube from within
float gGrow;      // how far the rooms have wandered
float gFold;      // how deep the walls fold
float gFold3;
float gOpen;      // how wide the windows
float gHole;      // the way through the walls
float gLip;       // where the shell ends, in turns
float gRing;      // the kick, in turns from the lip
float gRingK;
float gWring;
float gTime;
vec3 gEye;
float gClear;
float gFloor;
float gScale;
// what naMap() met
float gRoom;      // the room's number, and in its fraction where in it
float gAcross;    // from the thread to the skin, 0..1
float gPart;      // 0 skin, 1 wall between rooms, 2 the thread
float gTurnAt;    // turns from the lip
float gRim;       // how near the edge of a window

mat2 naRot(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }

vec3 naInk(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    vec3 x = vec3(0.0, 4.0, 8.0) - fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x.x + k), 0.0), b = max(1.0 - abs(x.y + k), 0.0), c = max(1.0 - abs(x.z + k), 0.0);
    a.x += max(-x.z - 3.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}

/** A wall's edge round the tube: a wave that bends the wave that bends the next. */
float naFold(float a) {
    float f = 0.5 * sin(4.0 * a);
    f += 0.30 * sin(9.0 * a + 3.4 * f);
    f += gFold3 * sin(23.0 * a + 5.0 * f);
    return f;
}

float naMap(vec3 p) {
    vec3 q = p / gScale;
    q.xz = naRot(gWring * sin(1.3 * q.y + 0.4 * gTime)) * q.xz;
    float r = max(length(q.xz), 1e-4);
    float th = atan(q.z, q.x) / NA_TAU;
    float size = length(vec2(r, q.y)) / sqrt(1.0 + gDown * gDown);
    float k0 = floor(log(size) / gW - th + 0.5);
    float best = 1e3;
    float k = k0;
    float s = 1.0;
    float top = floor(gLip - th);
    float past = 1e3;
    // The nearest turn of the coil, by its plain round tube.
    for (int i = -1; i <= 1; i++) {
        float ki = k0 + float(i);
        if (ki > top) { past = abs(fract(th - gLip + 0.5) - 0.5) * NA_TAU * r; ki = top; }
        float si = exp(gW * (th + ki));
        float d = length(vec2(r - si, q.y + gDown * si)) - gFat * si;
        if (d < best) { best = d; k = ki; s = si; }
    }
    float turn = th + k;
    vec2 u = vec2(r - s, q.y + gDown * s) / s;
    float a = atan(u.y, u.x);
    float across = length(u) / gFat;
    gTurnAt = turn - gLip;
    float wave = turn - gRing;
    float swell = 1.0 + 0.16 * (1.0 - gInside) * gRingK * exp(-9.0 * wave * wave);
    // Ribs, and a thorn on every rib along the shoulder.
    float rib = 0.5 + 0.5 * cos(NA_TAU * (3.0 * gRooms * turn + 3.0 * gGrow));
    float crown = 0.5 + 0.5 * cos(a - 0.7);
    float thorn = 0.5 + 0.5 * cos(NA_TAU * (gRooms * turn + gGrow) + 1.5);
    float skin = swell * (1.0 + gRib * (rib - 0.5) + gThorn * pow(thorn, 6.0) * pow(crown, 14.0));
    across /= skin;
    // Which room, with its walls bellied and folded toward the skin.
    float near_ = smoothstep(0.25, 1.0, across);
    float room = gRooms * turn + gGrow + 0.35 * across * across + gFold * near_ * naFold(a);
    float f = fract(room);
    float n = floor(room);
    float len = NA_TAU * s / gRooms;
    float edge = min(f, 1.0 - f) * len;
    float body = gFat * s * skin;
    float dSkin = abs(across - 1.0) * body - 0.030 * body;
    // Every other pane is a window.
    float pane = mod(n, 2.0) < 0.5 ? 1.0 : 0.0;
    float win = min(f, 1.0 - f) * len - (0.5 - 0.5 * gOpen * pane) * len;
    // Three lights to a window, stepped from room to room, with ribs of shell between.
    float light = (0.42 - abs(fract(0.4775 * a + 0.25 * n) - 0.5)) * 2.0 * body;
    win = min(win, light);
    gRim = win / len;
    dSkin = max(dSkin, min(win, 0.09 * len));
    // The way through a wall is a flower of five round leaves, turned a little from wall to wall.
    float leaf = 1.0 + 0.16 * gInside * cos(5.0 * a + 1.3 * floor(room + 0.5));
    float dWall = max(max(edge - mix(0.018, 0.060, gInside) * len, (across - 1.0) * body), (gHole * leaf - across) * body * 0.8);
    float dThread = across * body - 0.045 * body * (1.0 - 2.0 * gInside) * (1.0 + 0.8 * exp(-60.0 * (f - 0.5) * (f - 0.5)));
    float d = min(dSkin, dWall);
    gPart = dSkin < dWall ? 0.0 : 1.0;
    dThread = mix(dThread, 1.0, step(0.55, gHole));
    if (dThread < d) { d = dThread; gPart = 2.0; }
    gRoom = room;
    gAcross = across;
    d = min(d * 0.55, max(past, 0.05 * r + 0.03)) * gScale;
    return max(d, gClear - length(p - gEye));
}

/** The one flowing field: growth lines, warp fed by warp. */
vec2 naFlow(vec2 q) {
    q += 0.55 * sin(q.yx * 1.3 + vec2(0.0, 1.9) + 0.21 * gTime);
    q += 0.38 * sin(q.yx * 2.3 + vec2(2.7, 0.4) - 0.17 * gTime);
    return q;
}

/** A shell sawn through and polished: q in its own space, rim at 1. x light, y hue, z line. */
vec3 naFossil(vec2 q, float px, float h) {
    float r = max(length(q), 1e-3);
    float w = mix(0.55, 1.0, h);
    float th = atan(q.y, q.x) / NA_TAU;
    float l = log(r) / w - th;
    float k = floor(l + 0.5);
    float s = exp(w * (th + k));
    float u = (r - s) / s / (0.5 * (exp(0.5 * w) - exp(-0.5 * w)));
    float turn = th + k;
    float room = 9.0 * turn - 0.5 * gGrow + 0.5 * u * u + 0.22 * sin(9.0 * u) * abs(u);
    float f = fract(room);
    float len = NA_TAU * s / 9.0;
    float e = min(f, 1.0 - f) * len;
    float wide = 1.4 * px;
    float line_ = smoothstep(wide + 0.018 * s + 0.004, 0.3 * wide, e);
    line_ = max(line_, smoothstep(wide + 0.05 * s, 0.3 * wide, (1.0 - abs(u)) * s * 0.4));
    float fade = smoothstep(0.02, 0.10, r);
    return vec3((0.25 + 0.75 * (1.0 - u * u)) * fade, 0.13 * floor(room) + 0.2 * u, line_ * fade);
}

/** Floor and sky are one stone: fossils of two sizes in marble. */
vec3 naStone(vec2 q, float px, float glow) {
    vec2 w = naFlow(q * 0.8);
    float v = 0.9 * w.x + 0.6 * w.y;
    float e = fract(v);
    float soft = clamp(4.0 * px, 0.02, 0.5);
    vec3 c = naInk(0.58 + 0.05 * floor(v)) * (0.03 + 0.34 * e * e);
    c += naInk(0.12 + 0.05 * floor(v)) * 0.55 * smoothstep(1.0 - 2.0 * soft - 0.04, 1.0 - 0.3 * soft, e) * smoothstep(0.5, 0.15, soft);
    float comb = abs(fract(5.0 * v + 0.7 * w.y) - 0.5) * 2.0;
    c *= mix(0.6 + 0.6 * smoothstep(0.2, 0.9, comb), 0.9, smoothstep(0.01, 0.06, px));
    q += 0.10 * (w - q * 0.8);
    float unit = 1.5 * (1.0 + 0.5 * uBackLayer);
    for (int i = 0; i < 2; i++) {
        vec2 g = q / unit;
        g.x += 0.5 * mod(floor(g.y), 2.0);
        vec2 cell = floor(g);
        float h = fract(sin(dot(cell, vec2(41.3, 289.1)) + 7.0 * float(i)) * 4375.85);
        float h2 = fract(h * 57.3);
        float R = mix(0.30, 0.47, h);
        vec2 o = fract(g) - 0.5 - (0.5 - R) * vec2(sin(40.0 * h), cos(70.0 * h));
        float rr = length(o) / R;
        if (rr < 1.0 && (i == 0 || h2 > 0.25)) {
            o = naRot(NA_TAU * h2 + 0.05 * gTime * (h - 0.5)) * o;
            if (h2 > 0.5) o.x = -o.x;
            float ppx = px / (unit * R);
            vec3 s = naFossil(o / R, ppx, h2);
            float cut = smoothstep(1.0, 1.0 - 0.03 - 2.0 * ppx, rr);
            vec3 own = naInk(0.05 + 0.25 * h + 0.35 * s.y);
            vec3 m = own * s.x * s.x * (0.12 + 0.5 * glow) + mix(own, vec3(1.0, 0.92, 0.8), 0.4) * s.z * (0.45 + 1.0 * glow) * smoothstep(0.35, 0.05, ppx * 6.0);
            c = mix(c, m, cut);
            break;
        }
        unit *= 0.43;
        q += 3.1;
    }
    return c;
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
    vec3 clock = uSoundTimeSped;
    float into = smoothstep(0.0, 0.9, clamp(SND_BAR_PHASE, 0.0, 1.0));
    float barsIn = mod(SND_BAR_COUNT, 600.0) + into;
    float climb = SND_CLIMB;
    float tight = 1.0 - exp(-0.4 * climb);
    float drop = SND_IN_DROP;
    float sect = SND_SECTION_GLIDE;
    gTime = clock.x + 0.6 * clock.y;

    float tone = 0.62 * (k3 - 0.5) + 0.46 + 0.15 * sect + 0.05 * climb + 0.006 * clock.y + 0.08 * SND_CHORD_HUE;
    for (int i = 0; i < 12; i++) {
        float x = float(i) / 12.0;
        float t = tone + 0.16 * sin(NA_TAU * x) + 0.47 * smoothstep(0.32, 0.46, x) * smoothstep(0.82, 0.66, x);
        vec3 c = 0.5 + 0.5 * cos(NA_TAU * (vec3(0.0, 0.31, 0.62) + t));
        gInk[i] = neonPal(mix(c, c * c * 1.35, 0.65), t);
    }

    // Which shell: four numbers, each on its way round, a stage to a bar.
    float m = 0.62 * barsIn + 1.7 * sect + 4.0 * neonForm();
    vec4 w = pow(vec4(0.5) + 0.5 * cos(m * 1.5707963 - vec4(0.0, 1.5707963, 3.1415927, 4.712389)), vec4(1.5));
    w /= dot(w, vec4(1.0));
    //                     nautilus ram's horn turret conch
    gW = dot(w, vec4(1.05, 0.52, 0.42, 0.85)) * mix(1.25, 0.85, k4);
    gFat = dot(w, vec4(0.47, 0.22, 0.27, 0.42)) * mix(0.62, 1.18, k4);
    gDown = max(dot(w, vec4(0.10, 0.25, 2.3, 1.15)) + 3.4 * (k5 - 0.5) * abs(k5 - 0.5) * 2.0, 0.0);
    gRib = dot(w, vec4(0.03, 0.16, 0.10, 0.08));
    gThorn = dot(w, vec4(0.05, 0.35, 0.22, 0.70)) * (1.0 + 1.0 * uFrontLayer) * (0.6 + 0.8 * tight);
    gDown *= 1.0 - 0.75 * drop;
    gFat = mix(gFat, 0.40, 0.8 * drop);
    gW = mix(gW, 0.95, 0.8 * drop);
    gThorn *= 1.0 - drop;
    float pulse = 2.0 * k0;
    gFat *= 1.0 + 0.16 * pulse * (bass - 0.4);
    gInside = smoothstep(0.1, 0.9, drop);
    gRooms = 7.0 + (11.0 + 9.0 * (k4 - 0.5)) * gInside;
    gGrow = -(0.42 * clock.y + 0.20 * clock.x + 1.5 * drop);
    gFold = (mix(0.0, 0.46, k1) + 0.16 * snare) * (1.0 + 0.4 * tight);
    gFold3 = 0.02 + 0.10 * k1 + 0.14 * clamp(uFractal, 0.0, 1.0);
    gOpen = (0.62 + 0.24 * clamp(uSpawn, 0.0, 1.0) + 0.12 * tight) * (1.0 - gInside);
    gHole = mix(0.16, 0.66, drop);
    gLip = 0.0;
    gRingK = pulse * smoothstep(0.02, 0.3, kick);
    gRing = mix(0.9, -2.6, kick);
    gWring = 0.05 + 0.5 * k2 * k2 + 0.35 * neonFlow() + 0.2 * neonChaos();
    gScale = 1.35 / (1.0 + 0.34 * gDown);

    // The eye goes round the shell, and in the drop in at the lip and along the tube.
    float narrow = clamp(uSceneView.x, 0.42, 1.0);
    float far = mix(3.3, 2.1, k5) * mix(1.4, 1.0, smoothstep(0.42, 1.0, narrow)) * (1.0 + 0.14 * sin(0.47 * clock.x)) * (1.0 - 0.26 * tight) * (1.0 - 0.25 * uCamDolly);
    float way = 0.46 * clock.x + 1.1 * sect + 0.9 + 0.3 * clamp(uCamPos.x, -1.5, 1.5);
    float lift = 0.62 + 0.36 * sin(0.36 * clock.x + 0.6);
    vec3 mid = vec3(0.0, -0.50 * gDown * gScale, 0.0);
    vec3 out_ = mid + far * vec3(sin(way) * cos(lift), sin(lift), cos(way) * cos(lift));
    vec3 lipAt = gScale * exp(gW * -0.06) * vec3(cos(-0.06 * NA_TAU), -gDown, sin(-0.06 * NA_TAU));
    vec3 ahead = gScale * exp(gW * -0.22) * vec3(cos(-0.22 * NA_TAU), -gDown, sin(-0.22 * NA_TAU));
    float in_ = smoothstep(0.0, 1.0, drop);
    gLip = 0.75 * smoothstep(0.55, 1.0, drop);
    vec3 before = lipAt + vec3(0.3, 0.7, 1.6) * (1.0 - in_);
    vec3 ro = mix(out_, before, smoothstep(0.0, 0.8, in_));
    vec3 ta = mix(mid, ahead, smoothstep(0.0, 0.7, in_)) + 0.10 * gScale * drop * vec3(sin(0.8 * clock.y), cos(0.6 * clock.x), 0.0);
    vec3 fw = normalize(ta - ro);
    vec3 rt = normalize(cross(vec3(0.25 * sin(0.23 * clock.x), 1.0, 0.0), fw));
    vec3 up = cross(fw, rt);
    float focal = uCamFocal * mix(1.0, mix(0.78, 0.40, k5), drop);
    vec3 rd = normalize(mat3(rt, up, fw) * (uCamBasis * vec3(uv, focal)));
    float px = 1.3 / (uResolution.y * max(focal, 0.2));
    gEye = ro;
    gClear = mix(0.5, 0.05, drop);
    gFloor = mid.y - 1.25 - 0.3 * gDown * gScale;
    float high = mix(0.5, clamp(SND_PITCH_HEIGHT, 0.0, 1.0), clamp(SND_PITCH_CONFIDENCE, 0.0, 1.0));
    vec3 key = normalize(0.7 * rt + (0.35 + 1.0 * high) * vec3(0.0, 1.0, 0.0) - 0.5 * fw);

    float reach = 2.0 * gScale * max(1.0 + gFat, 0.5 + 0.55 * gDown) * 0.80;
    vec3 oc = ro - mid;
    float b = dot(oc, rd);
    float hh = b * b - dot(oc, oc) + reach * reach;
    float t = max(-b - sqrt(max(hh, 0.0)), 0.02);
    float end = hh > 0.0 ? -b + sqrt(hh) : 0.0;
    float ground = rd.y < -1e-3 ? (gFloor - ro.y) / rd.y : 1e3;
    end = min(end, ground);
    bool hit = false;
    int tap = 0;
    int used = 0;
    float part = 0.0, room = 0.0, across = 0.0, turnAt = 0.0, rim = 0.0;
    vec3 n = vec3(0.0);
    vec3 thread = vec3(0.0);
    int most = int(clamp(uSteps * 0.92, 40.0, float(NA_STEPS)));
    for (int i = min(int(uLife), 0); i < NA_STEPS + 4; i++) {
        vec3 o = vec3(0.0);
        if (hit) o = 0.5773 * (2.0 * vec3(float(((tap + 3) >> 1) & 1), float((tap >> 1) & 1), float(tap & 1)) - 1.0);
        float d = naMap(ro + rd * t + o * max(px * t, 0.0015));
        if (hit) {
            n += o * d;
            if (++tap == 4) break;
            continue;
        }
        used = i;
        // The rooms glow from their thread, each with its own band of the spectrum.
        if (gAcross < 1.0) {
            float lamp = sndSpectrum(clamp(0.06 - 0.22 * gTurnAt, 0.02, 0.9)) * live;
            thread += naInk(0.10 + 0.09 * floor(gRoom)) * (0.10 + 1.5 * lamp) * d / (gScale * (0.02 + gAcross * gAcross * 0.5)) * 0.22 * exp(gW * max(-gTurnAt, 0.0) * 0.8);
        }
        if (d < px * t) { hit = true; part = gPart; room = gRoom; across = gAcross; turnAt = gTurnAt; rim = gRim; continue; }
        if (i >= most || t > end) break;
        t += d;
    }

    vec3 col;
    float floorRing = 0.0;
    if (hit) {
        vec3 p = ro + rd * t;
        n = unitOr(n, -rd);
        if (dot(n, rd) > 0.0) n = -n;
        float c1 = clamp(-dot(n, rd), 0.0, 1.0);
        float fr = pow(1.0 - c1, 3.0);
        vec3 back = reflect(rd, n);
        float lit = max(dot(n, key), 0.0);
        float sky = 0.5 + 0.5 * n.y;
        float ao = clamp(1.25 - float(used) / 62.0, 0.18, 1.0);
        float id = floor(room);
        float f = fract(room);
        // Mother of pearl: the hue runs with the slant and with the growth lines.
        float grown = 0.30 * c1 + 0.16 * turnAt + 0.06 * sin(NA_TAU * 2.0 * f + 2.0 * back.y);
        vec3 pearl = naInk(0.04 + grown) * (0.35 + 0.35 * k3) + vec3(0.12, 0.11, 0.10) * k3;
        vec3 deep = naInk(0.48 + 0.10 * id + 0.3 * across);
        float lamp = sndSpectrum(clamp(0.06 - 0.22 * turnAt, 0.02, 0.9)) * live;
        vec3 base = part < 0.5 ? pearl : deep;
        col = base * (0.05 + 0.80 * lit + 0.14 * sky) * ao * (0.75 - 0.25 * drop);
        // Growth lines, finer and finer.
        float g = fract(6.0 * f);
        float seen = smoothstep(0.35, 0.06, px * t * gRooms * 6.0 / (NA_TAU * gScale * exp(gW * turnAt)));
        col *= mix(1.0, 0.55 + 0.75 * smoothstep(0.0, 0.5, g) * smoothstep(1.0, 0.8, g), seen * min(1.5 * k1 + 0.2, 1.0) * (part < 0.5 ? 1.0 : 0.5));
        // Within, every skin is opal: a film whose colour runs with the slant, and flakes that flash as one goes by.
        float deepIn = clamp(-2.4 * (turnAt + gLip) - 0.30, 0.0, 1.0);
        if (gInside > 0.0) {
            vec2 cell = vec2(room * 5.0, 3.0 * across + 2.0 * sin(3.0 * f + 9.0 * back.x));
            vec2 ci = floor(cell);
            vec2 cf = abs(fract(cell) - 0.5);
            float flake = fract(sin(dot(ci, vec2(41.3, 289.1))) * 4375.85);
            vec3 film = 0.5 + 0.5 * cos(NA_TAU * (vec3(0.0, 0.34, 0.67) + 1.1 * c1 + 0.45 * across + 1.6 * turnAt + 0.35 * back.y + 0.05 * gTime));
            film = mix(film, naInk(0.04 + 0.7 * c1 + 0.14 * id), 0.35);
            vec3 flash_ = 0.5 + 0.5 * cos(NA_TAU * (vec3(0.0, 0.33, 0.66) + flake + 0.8 * c1));
            float on = pow(0.5 + 0.5 * cos(NA_TAU * (flake + 1.5 * c1 + 0.8 * back.y)), 5.0) * smoothstep(0.5, 0.30, max(cf.x, cf.y));
            // The light stands at the far end, so near rooms are dusk and far ones day.
            float day = 0.95 * deepIn * deepIn;
            // The film lies in bands with night between them, so the dark flows along the tube.
            float band = 0.5 + 0.5 * sin(NA_TAU * (1.6 * across + 1.3 * c1 + 0.5 * f) + 2.0 * back.y);
            band = mix(0.06, 1.0, band * band);
            vec3 pearl2 = film * film * (0.13 + 0.62 * lit + day) * band * ao + flash_ * flash_ * on * (0.24 + 0.4 * day + 0.6 * lamp);
            col = mix(col, pearl2, gInside);
        }
        // The walls are written over: the suture again, thinner and thinner, between two sutures, and finer room by room.
        float w2 = px * t * gRooms / (NA_TAU * gScale * exp(gW * turnAt));
        float lv = 5.0 * deepIn * gInside;
        for (int i = 0; i < 2; i++) {
            float many = i == 0 ? 4.0 : 16.0;
            many *= mix(1.0, 0.5 * exp2(floor(0.5 * lv)), gInside);
            float l2 = abs(fract(many * f + (i == 0 ? 0.0 : 3.0 * across)) - 0.5) / many;
            float th2 = 0.05 / many + 0.8 * w2;
            col += naInk(0.60 + 0.12 * id + 0.35 * float(i)) * smoothstep(th2, 0.3 * th2, l2) * smoothstep(0.35, 0.08, w2 * many) * (0.42 + 0.23 * drop) * min(2.0 * k1, 1.3) * (0.5 + 1.2 * lamp);
        }
        // The edge of a window burns with the room behind it.
        // The suture itself is inlaid, a line where a wall stands behind the skin.
        float edge = part < 0.5 ? smoothstep(-0.045, -0.005, rim) + 0.9 * smoothstep(0.035, 0.008, min(f, 1.0 - f)) : smoothstep(0.93, 1.0, across) + smoothstep(gHole + 0.05, gHole, across);
        vec3 fire = naInk(0.14 + 0.09 * id);
        float cords = 0.45 + 0.75 * smoothstep(0.2, 0.8, abs(fract(24.0 * across + 0.3 * gTime) - 0.5) * 2.0);
        col += mix(fire, vec3(1.0, 0.9, 0.75), 0.2) * edge * (0.25 + 0.6 * lamp + 0.8 * hat) * mix(1.0, 0.45 * cords, drop);
        if (part > 0.5) col += fire * (0.06 + 0.8 * lamp * lamp) * (1.0 - 0.6 * across);
        if (part > 1.5) col = mix(fire, vec3(1.0, 0.9, 0.75), 0.4) * (0.7 + 1.4 * lamp);
        float wv = turnAt - gRing;
        col += fire * gRingK * exp(-mix(24.0, 90.0, gInside) * wv * wv) * mix(0.28, 0.14, gInside);
        col += mix(naInk(0.5 + 0.3 * back.y), vec3(1.0), 0.25) * (fr * mix(0.35, 0.10, gInside) + 0.7 * pow(max(dot(back, key), 0.0), 40.0));
        col += mix(naInk(0.12), vec3(1.0, 0.93, 0.82), 0.25) * gInside * deepIn * deepIn * deepIn * (0.22 + 0.35 * bass);
    } else {
        // The stone: under foot flat, overhead drawn up into a dome round the axis.
        bool low = rd.y < -1e-3;
        vec3 p = ro + rd * min(ground, 60.0);
        vec2 q;
        float tt;
        float dim;
        if (low) {
            q = p.xz;
            tt = ground;
            dim = 0.15 + 0.85 * exp(-0.10 * ground);
        } else {
            q = 5.5 * rd.xz / (1.0 + rd.y) + 7.0;
            tt = 4.5;
            dim = 0.05 + 0.85 * smoothstep(0.0, 0.40, rd.y);
        }
        float ppx = low ? px * tt / max(-rd.y, 0.05) : px * 5.5;
        float r = length(p.xz);
        float out2 = low ? r - 5.0 * (1.0 - kick) - 0.8 : length(uv) - 2.0 * (1.0 - kick);
        floorRing = gRingK * exp(-3.0 * out2 * out2);
        col = naStone(q, ppx, 0.25 + 0.9 * floorRing + 0.4 * sndSpectrum(clamp(0.1 * r, 0.02, 0.8)) * live) * dim;
        col += naInk(0.10) * floorRing * 0.16;
        if (low) col *= mix(0.25, 1.0, smoothstep(0.2, 2.2, r));
        // Floor and sky sink into one haze: neither stone reaches the line where they would meet, only veils that cross it.
        col *= smoothstep(0.015, 0.34, abs(rd.y));
        vec2 veil = rd.xz * 3.0 + vec2(0.0, 2.2 * rd.y);
        veil = naFlow(veil + 1.2 * rd.y);
        float drift = 0.5 + 0.5 * sin(1.7 * veil.x + 2.3 * veil.y + 5.0 * rd.y);
        col += naInk(0.54 + 0.16 * drift + 0.35 * rd.y) * (0.05 + 0.20 * drift * drift) * exp(-14.0 * rd.y * rd.y);
        col *= 1.0 - 0.45 * drop;
    }
    col += thread * 0.05 * (1.0 - gInside);
    col *= 1.0 - 0.18 * smoothstep(0.7, 2.0, length(uv));
    col /= 1.0 + 0.45 * max(col.r, max(col.g, col.b));
    fragColor = vec4(neonFinish(col, 1.3 * neonGlow()), 1.0);
}

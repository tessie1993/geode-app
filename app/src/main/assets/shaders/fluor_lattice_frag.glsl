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
//#include lib_strata
//#include lib_fluor

// Fluor Lattice: the 240 roots of E8 as beads of light, in the round: ring within ring, and figure behind figure.
//
// Family: the E8 root system. One turn of eight-dimensional space carries its roots round in eight rings of thirty,
// another in rings of twenty-four, a third in rings of twenty; the tables below are worked out from the roots. In each
// the nearest roots all stand the same distance apart, so joining them makes a web of even triangles, petals and stars.
// Each such turn moves in four planes at once, so every ring has four sizes. The figure rests in one plane, then turns to the next: the
// threads let go, the rings swell and shrink through one another and through the middle, and fall into order again.
// Thirty threads between two rings rule a hyperboloid, which a ray meets exactly, so nothing here is searched for.
//
// ---- audio ------------------------------------------------------------------
//
//   bass         its clock rolls the web between dome, bowl and ripple; its level deepens it
//   kick         a wave runs from the middle to the rim, lifting and lighting beads, threads and films
//   snare        every bead swells and settles
//   mids         turn each figure, neighbours the opposite way
//   hats         sparks run along the threads
//   notes        each ring is a note, and its beads and films burn when it sounds
//   build        bar by bar the next nearest roots are joined as well, and the web grows deeper
//   drop         the turn opens the figures into one hall of rings and the eye dives through it, beads, threads and films
//                going by on every side; then they gather into discs again, one behind another
//   section      the hues
//
// ---- controls ---------------------------------------------------------------
//
//   PULSE Wave, TEXTURE Threads, FLOW Exchange, TONE Gas, BUILD Films, SPACE Depth
//
// Speed runs the clocks. Morph holds the rings part way through each other, Warp and Turbulence stir the air behind,
// Formula lays the web flat, Spawn joins the next nearest roots, Fractal shows figures further down, Front layer swells
// the beads, Back layer lights the air, Soft shadows give the beads a dark side, Escape colour spreads the hues from
// ring to ring, Detail how many figures are drawn.
//
// Written from the root system itself; no code was taken from any published shader.

#define LA_TAU 6.2831853
#define LA_INKS 12
#define LA_RINGS 10
#define LA_JOINS 16

/** Per figure: how many to a ring, how many rings. */
const vec2 LA_FOLD[3] = vec2[3](vec2(30.0, 8.0), vec2(24.0, 9.0), vec2(20.0, 10.0));
/** Per ring: its size; how far round its first bead stands, in steps; how far a double ring's two sets stand to either side; the ring it changes places with. */
const vec4 LA_RING[30] = vec4[30](
    vec4(0.2382, 0.0, 0.0, 5.0), vec4(0.3855, 0.0, 0.0, 2.0), vec4(0.4739, 0.5, 0.0, 7.0), vec4(0.5729, 0.5, 0.0, 1.0), vec4(0.7043, 0.0, 0.0, 6.0),
    vec4(0.7667, 0.5, 0.0, 4.0), vec4(0.9270, 0.5, 0.0, 0.0), vec4(1.1396, 0.0, 0.0, 3.0), vec4(0.0), vec4(0.0),
    vec4(0.2488, 0.0, 0.0, 3.0), vec4(0.3029, 0.5, 0.0, 7.0), vec4(0.4597, 0.5, 0.0, 6.0), vec4(0.4806, 0.0, 0.0, 0.0), vec4(0.6006, 0.0, 0.0, 8.0),
    vec4(0.7071, 0.0, 0.325, 5.0), vec4(0.8881, 0.5, 0.0, 2.0), vec4(0.9530, 0.5, 0.0, 1.0), vec4(1.1603, 0.0, 0.0, 4.0), vec4(0.0),
    vec4(0.2032, 0.0, 0.0, 8.0), vec4(0.3287, 0.0, 0.0, 5.0), vec4(0.3621, 0.5, 0.0, 1.0), vec4(0.5257, 0.0, 0.381, 7.0), vec4(0.5858, 0.5, 0.0, 0.0),
    vec4(0.6494, 0.5, 0.0, 9.0), vec4(0.7152, 0.0, 0.0, 4.0), vec4(0.8507, 0.0, 0.381, 3.0), vec4(1.0507, 0.5, 0.0, 6.0), vec4(1.1572, 0.0, 0.0, 2.0));
/** The nearest roots, all equally far apart, as ring, ring, steps between (either way round); then four sorts of the next nearest. */
const vec3 LA_JOIN[48] = vec3[48](
    vec3(6.0, 7.0, 0.5), vec3(4.0, 6.0, 0.5), vec3(2.0, 4.0, 0.5), vec3(0.0, 2.0, 0.5), vec3(3.0, 5.0, 1.0), vec3(5.0, 6.0, 1.0), vec3(1.0, 3.0, 1.5), vec3(3.0, 4.0, 1.5),
    vec3(4.0, 5.0, 1.5), vec3(2.0, 3.0, 2.0), vec3(1.0, 2.0, 2.5), vec3(0.0, 1.0, 3.0), vec3(5.0, 7.0, 0.5), vec3(3.0, 6.0, 1.0), vec3(1.0, 5.0, 0.5), vec3(2.0, 5.0, 2.0),
    vec3(7.0, 8.0, 0.5), vec3(6.0, 7.0, 1.0), vec3(7.0, 5.0, 0.175), vec3(6.0, 5.0, 0.825), vec3(4.0, 5.0, 1.325), vec3(3.0, 5.0, 0.675), vec3(2.0, 5.0, 0.175), vec3(2.0, 4.0, 1.5),
    vec3(1.0, 2.0, 2.0), vec3(0.0, 1.0, 3.5), vec3(0.0, 2.0, 1.5), vec3(0.0, 3.0, 1.0), vec3(6.0, 8.0, 0.5), vec3(4.0, 6.0, 0.5), vec3(1.0, 4.0, 0.5), vec3(3.0, 4.0, 2.0),
    vec3(8.0, 9.0, 0.5), vec3(8.0, 7.0, 0.119), vec3(6.0, 7.0, 0.619), vec3(5.0, 7.0, 0.119), vec3(5.0, 3.0, 0.881), vec3(6.0, 3.0, 0.381), vec3(4.0, 3.0, 1.119), vec3(4.0, 5.0, 1.0),
    vec3(2.0, 3.0, 0.881), vec3(1.0, 3.0, 0.381), vec3(0.0, 2.0, 1.5), vec3(0.0, 1.0, 2.0), vec3(9.0, 7.0, 0.381), vec3(1.0, 5.0, 0.5), vec3(4.0, 6.0, 1.5), vec3(0.0, 1.0, 4.0));

vec3 gInk[LA_INKS];

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0), c = max(1.0 - abs(x - 8.0 - k), 0.0);
    a.x += max(x - 11.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}
float wrap(float a) { return a - floor(a + 0.5); }

void main() {
    vec2 uv = growBirths2(view());
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    float live = clamp(SND_PRESENCE, 0.0, 1.0);
    float kick = min(sndShaped(clamp(SND_KICK_ENV, 0.0, 1.0)), 1.0) * live;
    float snare = min(sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)), 1.0) * live;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2) * live;
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2) * live;
    float hat = clamp(0.6 * sndShaped(SND_HAT_ENV) + 0.4 * sndLevel(SND_TREBLE_ATT), 0.0, 1.2) * live;
    float bt = uSoundTimeSped.x, mt = uSoundTimeSped.y, tt = uSoundTimeSped.z;
    float bars = SND_BAR_COUNT + SND_BAR_PHASE;
    float climb = SND_CLIMB * SND_IN_BUILD, drop = smoothstep(0.0, 1.0, SND_IN_DROP);
    float pump = 2.0 * k0;

    float tone = 0.02 + 0.8 * (k3 - 0.5) + 0.17 * SND_SECTION_GLIDE + 0.025 * bars + 0.16 * drop;
    for (int i = 0; i < LA_INKS; i++) {
        float t = float(i) / float(LA_INKS);
        vec3 c = 0.5 + 0.5 * cos(LA_TAU * (vec3(0.0, 0.33, 0.67) + t + tone));
        c = mix(c, c * c * (3.0 - 2.0 * c), 0.75);
        c = mix(c, vec3(c.r * 0.9, c.g * 0.72, c.b + 0.30 * c.g), smoothstep(0.0, 0.7, c.g - max(c.r, c.b)));
        gInk[i] = mix(c, pal(t + tone), mix(0.25, 0.85, clamp(uPalLutMix, 0.0, 1.0)));
    }

    // It rests before one figure, then goes down through its middle to the next.
    float gap = mix(mix(2.2, 3.4, k5), 1.35, drop);
    // The drop: in its first bars the turn through eight dimensions opens the figures into one long hall of rings, and
    // the eye dives down it; then they gather into discs again. Every third figure is alike, so three more or fewer do not show.
    float since = mod(SND_SECTION_BARS + SND_BAR_PHASE, 4.0);
    float open_ = drop * smoothstep(0.04, 0.42, since) * smoothstep(1.85, 1.05, since);
    float fall = (bars + 4.0) / 6.0 + 3.0 * drop * smoothstep(0.02, 1.9, since);
    float first = floor(fall), f = fract(fall), through = 0.5 - 0.5 * cos(LA_TAU * f);
    f -= mix(0.92, 0.30, drop) * sin(LA_TAU * f) / LA_TAU;
    through *= through;
    float way = 0.33 * bars;
    float lean = (0.62 + 0.20 * sin(0.9 * way + 1.0)) * (1.0 - mix(0.85, 0.4, drop) * through) * (1.0 - 0.2 * drop);
    float narrow = mix(1.42, 1.0, smoothstep(0.45, 1.0, uSceneView.x));
    float dist = mix(1.75, 2.55, k5) * narrow * (1.0 + 0.12 * sin(0.8 * way)) * (1.0 - 0.12 * uCamDolly) * mix(1.0, 0.86, drop);
    vec3 ro = dist * vec3(sin(lean) * sin(way), cos(lean), sin(lean) * cos(way));
    ro = mix(ro, vec3(0.30 * sin(1.7 * way), 0.62, 0.30 * cos(1.7 * way)), open_);
    vec3 at = vec3(0.10 * sin(1.3 * way), 0.0, 0.10 * cos(1.1 * way)) - vec3(0.0, 0.8 * through + 1.2 * drop, 0.0);
    at = mix(at, vec3(0.38 * cos(2.3 * way), -1.3, 0.38 * sin(2.3 * way)), open_);
    vec3 fw = normalize(at - ro);
    float roll = 0.30 * way;
    vec3 rt = normalize(cross(vec3(sin(roll), 0.05, cos(roll)), fw));
    vec3 up = cross(fw, rt);
    float focal = uCamFocal * mix(mix(0.95, 0.70, drop), 0.52, open_);
    vec3 rd = normalize(mat3(rt, up, fw) * (uCamBasis * vec3(uv, focal)));
    if (abs(rd.y) < 1e-3) rd.y = rd.y < 0.0 ? -1e-3 : 1e-3;
    float px = 2.0 / (uResolution.y * max(focal, 0.2));

    // Under all of it runs one slow current, combed into lines that part and close.
    vec3 w = rd * 1.6;
    for (int i = 0; i < 4; i++) w += (0.42 + 0.25 * (uWarp + uTurbulence)) * sin(w.yzx * (1.4 + 0.6 * float(i)) + vec3(0.17 * mt, 1.9 - 0.12 * bt, 0.11 * tt));
    float air = 0.5 + 0.5 * sin(2.0 * w.x + w.y), comb = abs(fract(1.6 * w.y + 0.9 * w.z) - 0.5) * 2.0, comb2 = abs(fract(4.8 * w.y + 2.7 * w.z) - 0.5) * 2.0;
    vec3 col = ink(0.60 + 0.12 * air) * (0.04 + 0.17 * air * air) * (0.35 + 0.65 * smoothstep(0.1, 0.7, comb2)) + ink(0.76 + 0.05 * w.x) * smoothstep(0.80, 1.0, comb) * (0.07 + 0.20 * air);
    col *= 1.0 + 0.8 * uBackLayer;
    // At the far end of the hall there is light.
    col += open_ * (ink(0.85 + 0.1 * air) * exp(-9.0 * (1.0 + rd.y)) * (0.35 + 0.5 * comb) + ink(0.7) * 0.5 * exp(-60.0 * (1.0 + rd.y)));

    float shown = clamp(floor(uSteps / 32.0) + floor(uFractal + 0.5) + step(0.001, drop), 3.0, 5.0);
    float ring = 1.5 * (1.0 - sqrt(kick));
    float ringOn = pump * smoothstep(0.0, 0.30, kick) * smoothstep(1.0, 0.7, kick);
    float wire = 0.0042 * (k1 < 0.5 ? mix(0.35, 1.1, 2.0 * k1) : mix(1.1, 2.6, 2.0 * k1 - 1.0));
    float more = clamp(0.35 * climb + uSpawn + 1.2 * max(k1 - 0.5, 0.0), 0.0, 1.0);
    float tall = (0.30 + 0.05 * climb + 0.10 * pump * (bass - 0.4)) * (1.0 - 0.9 * uFormula) * mix(1.0, 0.7, drop);
    float mist = mix(mix(0.12, 0.65, drop), 0.34, open_);
    float funnel = 0.95 * drop * mix(0.6, 1.4, k5) * (1.0 - 0.9 * uFormula);
    vec3 key = normalize(rt * 0.6 + up * 0.7 - fw * 0.6);

    // From the far figure to the near one, each laid over what is behind it.
    // Furthest of all, two small ones drift round behind.
    for (int n = 6; n >= 0; n--) {
        bool stray = n > 4;
        if (!stray && float(n) >= shown) continue;
        float id = stray ? float(n) - 4.0 : mod(first + float(n), 3.0);
        float deep = (1.0 - float(n) + f) * gap;
        vec3 o = ro - vec3(0.10 * sin(2.1 * id), deep, 0.10 * cos(1.7 * id)) * vec3(vec2(clamp(float(n) - 1.0 - f, 0.0, 1.0), 1.0), clamp(float(n) - 1.0 - f, 0.0, 1.0));
        float away = dist * (1.0 - open_);
        if (stray) {
            float a = 0.13 * mt + 0.05 * bars + 3.4 * float(n), L = 5.4 + 0.7 * sin(0.7 * a);
            away = L - 0.8;
            o = -(fw + (rt * cos(a) * min(uSceneView.x, 1.0) + up * sin(a)) * 0.86 / focal) * L;
        }
        float span = 1.35 * open_;
        if (o.y < 0.05 - span) continue;
        float on = stray ? 0.75 * (1.0 - open_) : smoothstep(0.10, 0.9 - 0.4 * open_, o.y + span) * smoothstep(shown - 1.0, shown - 1.5, float(n) - f);
        if (on < 0.01) continue;
        float ra = dot(rd.xz, rd.xz), rb = dot(o.xz, rd.xz), rc = dot(o.xz, o.xz);
        if (rc * ra - rb * rb > mix(2.1, 4.2, open_) * ra) continue;               // the ray goes by outside it
        int kind = int(id + 0.5);
        float N = LA_FOLD[kind].x, step_ = LA_TAU / N;
        int rings = int(LA_FOLD[kind].y);
        float spin = ((id > 0.5 && id < 1.5 ? 1.0 : -1.0) * (0.10 * mt + 0.04 * bars) + 0.7 * id) / step_;

        // The exchange: rest, and a turn to the next plane. Half way the threads change hands.
        float q = bars / 3.0 + 0.37 * id + 0.15;
        float e = smoothstep(0.60 - 1.2 * max(k2 - 0.5, 0.0), 0.98, fract(q)) * mix(0.0, 2.0, min(k2, 0.5)) + 0.30 * uMorph;
        e = clamp(mix(e, smoothstep(0.08, 0.75, since), stray ? 0.0 : drop), 0.0, 1.0);
        float ca = cos(1.5707963 * e), sa = sin(1.5707963 * e), tied = max(smoothstep(0.36, 0.05, e), smoothstep(0.64, 0.95, e));
        tied = max(tied, 0.12 * open_);
        float R[LA_RINGS]; float H[LA_RINGS]; float P[LA_RINGS]; float D[LA_RINGS]; float B[LA_RINGS]; float K[LA_RINGS];
        for (int r = 0; r < rings; r++) {
            vec4 a = LA_RING[kind * 10 + r];
            int to = int(a.w);
            vec4 b = LA_RING[kind * 10 + to];
            float flip = (r % 3 == 1) ? -1.0 : 1.0;           // some of them pass through the middle
            float size = ca * a.x + sa * flip * b.x;
            int at_ = e > 0.5 ? to : r;
            float s = abs(size) - ring, shock = ringOn * exp(-26.0 * s * s);
            float soft = sqrt(size * size + 0.012);
            // A ring that went through the middle has made half a turn, which leaves it as it was.
            R[at_] = (size + 0.55 * open_ * size / soft) * (e > 0.5 ? flip : 1.0);
            P[at_] = mix(a.y, b.y, e);
            D[at_] = a.z == b.z ? a.z : mix(a.z, b.z, e);
            float roller = 0.33 * bt + 1.3 * id;
            H[at_] = tall * cos(2.6 * abs(size) - roller) - (funnel + 0.45 * open_) * (1.16 - soft) + 0.55 * sin(LA_TAU * e) * (float(r) / float(rings) - 0.5) + 0.10 * shock;
            B[at_] = shock;
            float n0 = sndChroma(mod(float(r) * 5.0 + 2.0 * id, 12.0)), n1 = sndChroma(mod(float(to) * 5.0 + 2.0 * id, 12.0));
            float note = mix(n0, n1, e);
            K[at_] = note * note * live;
        }

        float base = 0.33 * id, spread = 0.22 + 0.5 * uEscapeColor * 0.6;
        float dim = on * exp(-0.17 * max(o.y - 1.2, 0.0)) * (1.0 + 0.5 * open_);
        vec3 glass = vec3(0.0), wires = vec3(0.0);
        float top = 0.0, cover = 0.0;
        for (int j = 0; j < LA_JOINS; j++) {
            float have = (j < 12 ? 1.0 : 0.45 * clamp(more * 4.0 - float(j - 12), 0.0, 1.0)) * tied;
            if (have <= 0.0) continue;
            vec3 J = LA_JOIN[kind * 16 + j];
            int a = int(J.x), b = int(J.y);
            float ri = R[a], rj = R[b], dh = H[b] - H[a];
            dh = dh < 0.0 ? min(dh, -0.012) : max(dh, 0.012);
            float cd = cos(J.z * step_), sd = sin(J.z * step_);
            float qa = ri * ri + rj * rj - 2.0 * ri * rj * cd, qb = 2.0 * ri * (rj * cd - ri);
            float u0 = (o.y - H[a]) / dh, u1 = rd.y / dh;
            float A2 = dot(rd.xz, rd.xz) - qa * u1 * u1, B2 = dot(o.xz, rd.xz) - qa * u0 * u1 - 0.5 * qb * u1, C2 = dot(o.xz, o.xz) - qa * u0 * u0 - qb * u0 - ri * ri;
            float disc = B2 * B2 - A2 * C2;
            if (disc < 0.0) continue;
            if (abs(A2) < 1e-5) A2 = 1e-5;
            float sq = sqrt(disc);
            for (int s = 0; s < 2; s++) {
                float t = (-B2 + (s == 0 ? -sq : sq)) / A2, u = u0 + t * u1;
                if (t < 0.03 || u < 0.0 || u > 1.0) continue;
                vec3 p = o + rd * t;
                float rho = length(p.xz) + 1e-5;
                vec2 er = p.xz / rho, T = vec2(-er.y, er.x);
                vec2 cc = vec2(mix(ri, rj * cd, u), u * rj * sd);
                float cl = length(cc) + 1e-5;
                vec2 Lh = vec2(rj * cd - ri, rj * sd);
                float Lr = dot(Lh, cc) / cl, Lt = (cc.x * Lh.y - cc.y * Lh.x) / cl;
                float th = atan(p.z, p.x) / step_ + spin - P[a], pc = atan(cc.y, cc.x) / step_;
                float shock = mix(B[a], B[b], u), note = mix(K[a], K[b], u), wpx = 0.8 * px * t;
                float w0 = wire * (j < 12 ? 1.0 : 0.6) * (1.0 + shock), wd = max(w0, wpx), cell = 0.0, k = 0.0, edge = 1.0;
                for (int m = 0; m < 2; m++) {
                    float sg = m == 0 ? 1.0 : -1.0, raw = th - sg * pc, dl = wrap(raw);
                    cell += floor(raw);
                    vec3 L = vec3(Lr * er.x + sg * Lt * T.x, dh, Lr * er.y + sg * Lt * T.y), nn = cross(rd, L);
                    float d = rho * step_ * abs(dl) * abs(T.x * nn.x + T.y * nn.z) / (length(nn) + 1e-5);
                    float core = smoothstep(wd + wpx, wd * 0.3, d) * (w0 / wd);
                    float run = fract(u * sg + 0.32 * tt + 0.381966 * floor(raw + 0.5));
                    k = max(k, core * (0.42 + smoothstep(0.85, 1.0, run) * (0.2 + 1.6 * hat)) + 0.05 * exp(-d / 0.012));
                    edge = min(edge, abs(dl));
                }
                float hue = base + spread * rho, fog = exp(-mist * max(t - away, 0.0));
                k *= fog;
                k *= have * (1.0 + 1.5 * shock + 1.2 * pump * note);
                if (k > top) { top = k; wires = mix(ink(hue + 0.10), vec3(1.0), 0.12) * k; }
                // Films: every other triangle or kite between two rings is glazed, richer toward its edges.
                if (j < 12 && j % 2 == 0) {
                    float pane = mix(0.45, mod(cell, 2.0), smoothstep(0.35, 0.10, wpx / (rho * step_)));
                    float inner = 0.35 + 0.65 * exp(-9.0 * edge) + 0.35 * smoothstep(0.10, 0.02, abs(edge - 0.17));
                    glass += fog * ink(hue + 0.36 + 0.10 * float(j % 4)) * pane * inner * have * mix(0.03, 0.75, k4) * (1.0 + 1.4 * shock + 1.6 * pump * note);
                    cover = max(cover, pane * have);
                }
            }
        }

        // The roots: beads with a body, lit from one side, and their glow; and the faint circle each ring runs on.
        vec3 bead = vec3(0.0), glow = vec3(0.0);
        float nearest = 1e4, solid = 0.0;
        for (int r = 0; r < rings; r++) {
            float t = (H[r] - o.y) / rd.y;
            if (t < 0.03) continue;
            vec3 p = o + rd * t;
            float th = atan(p.z, p.x) / step_ + spin - P[r] + (R[r] < 0.0 ? 0.5 * N : 0.0);
            float dl = wrap(th);
            if (D[r] > 0.0) { float d1 = wrap(th - D[r]), d2 = wrap(th + D[r]); dl = abs(d1) < abs(d2) ? d1 : d2; }
            float c = cos(dl * step_), s = sin(dl * step_), rr = abs(R[r]), rho = length(p.xz) + 1e-5;
            vec2 er = p.xz / rho;
            vec3 v = vec3((er.x * c + er.y * s) * rr, H[r], (er.y * c - er.x * s) * rr) - o;
            float along = dot(v, rd);
            if (along < 0.02) continue;
            vec3 off = rd * along - v;
            float d = length(off), wpx = px * along;
            float big = min(0.031 * (1.0 + 0.5 * uFrontLayer + 0.45 * pump * snare + 0.8 * B[r] + 0.5 * pump * K[r]), 0.36 * rr * step_);
            float hue = base + spread * rr + 0.55, fog = exp(-mist * max(t - away, 0.0)), lit = (0.55 + 1.5 * pump * K[r] + 1.3 * B[r]) * fog;
            float g = d / big;
            glow += ink(hue) * (0.36 * exp(-1.5 * max(g - 0.8, 0.0)) + 0.05 * exp(-0.35 * g)) * lit;
            glow += ink(base + spread * rr + 0.1) * 0.16 * smoothstep(0.002 + 1.5 * px * t, 0.0, abs(rho - rr) * min(abs(rd.y) * 1.5, 1.0));
            float body = smoothstep(1.0 + wpx / big, 1.0 - wpx / big, g);
            if (body > 0.0 && along < nearest) {
                vec3 nn = off / big - rd * sqrt(max(1.0 - g * g, 0.0));
                float day = dot(nn, key);
                vec3 dye = ink(hue);
                // Close to, a bead is cut like the figure it belongs to: petals within rings of petals.
                float near = smoothstep(14.0, 40.0, big / wpx);
                if (near > 0.0) {
                    vec2 m = vec2(dot(nn, rt), dot(nn, up));
                    float ang = atan(m.y, m.x), ln = 1.7 * log(max(1.0 - sqrt(max(1.0 - g * g, 0.0)), 0.03)) + 0.4 * bt;
                    float petal = abs(sin(5.0 * ang + 1.5708 * floor(ln))) - fract(ln);
                    float seam = min(abs(petal), 2.0 * min(fract(ln), 1.0 - fract(ln)));
                    dye = mix(dye, mix(ink(hue + 0.12), ink(hue - 0.12), step(0.0, petal)) * 0.75 + ink(hue + 0.5) * 1.1 * smoothstep(0.16, 0.04, seam), near);
                }
                vec3 c0 = dye * (0.16 + 0.9 * max(day, 0.0)) * (1.0 - 0.5 * uShadow * smoothstep(0.2, -0.8, day)) + dye * dye * lit * 0.5
                    + vec3(1.0) * pow(max(dot(reflect(rd, nn), key), 0.0), 24.0) * 0.8 + ink(hue + 0.3) * pow(1.0 - clamp(dot(nn, -rd), 0.0, 1.0), 3.0) * 0.8;
                bead = mix(bead, c0 * (0.25 + 0.75 * fog), body); solid = max(solid, body); nearest = along;
            }
        }
        // Over what is behind: films tint it, beads hide it.
        col *= 1.0 - dim * 0.55 * min(cover, 1.0);
        col += dim * (glass * (1.0 - 0.6 * min(top, 1.0)) + wires + glow);
        col = mix(col, bead * (0.35 + 0.65 * dim), solid * on);
    }

    col *= 0.6 + 0.4 * clamp(uIntensity, 0.0, 2.0);
    col = max(col, 0.0) * 1.35;
    col = col / (1.0 + 0.55 * max(col.r, max(col.g, col.b)));
    fragColor = vec4(grade(col * 1.25), 1.0);
}

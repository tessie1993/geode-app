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
//#include lib_sdf3
//#include lib_arbor

// Arbor Synapse: a net of living veins in a net of living veins, and a lamp at the heart of all of them.
//
// FRACTAL: a transport net in the way of leaves and slime moulds, nested twice over. Each globe wears a net whose every
// mesh holds a finer net of its own, turned its own way, and that one's meshes finer nets again. And the globes stand
// one inside the next, each the last times a fixed number, always growing, so that the globe you look at becomes the
// room you stand in. The net is laid on a globe by Mercator's map, which keeps every angle and draws meshes together
// without end toward the poles. Forks wander, meshes trade neighbours, and what a vein carries, and so its girth, moves
// over from one way to another.
//
// ---- audio ------------------------------------------------------------------
//
//   bass      presses the globes from lens to spindle, and feeds the lamp
//   kick      a charge leaves the lamp and lights globe after globe on its way out
//   snare     the wandering net pulls itself straight, to a honeycomb, and lets go
//   hats      the forks spark
//   notes     every globe, and every size of vein on it, has a pitch class, and burns along its ridge when it sounds;
//             each mesh is a pane of glass with a pitch of its own
//   mids      the veins swell
//   verse     outside: a globe of nets hangs before you, and the eye goes round it
//   build     the eye goes in through one globe after another, a stage to a bar
//   drop      you are at the lamp, looking to the pole; the net is a strict honeycomb and the view folds to a rose of six
//   section   another side, another key of colour
//
// ---- the six knobs ----------------------------------------------------------
//
//   PULSE    Charge       how far the music moves globes, veins and lamp
//   TEXTURE  Finer veins  bare great veins .. nets in nets in nets
//   FLOW     Rerouting    a regular honeycomb .. a net that wanders and tears
//   TONE     Glow hue     round the colours
//   BUILD    Vein weight  hairlines .. heavy limbs and thick glass
//   SPACE    Distance     right up against a globe .. far enough to see all of it
//
// Complexity (Morph) and Fractal add rounds, Warp and Turbulence loosen the net, Spawn sends more charges, Front layer
// thickens the near globes, Back layer lights the far ones, Detail the number of globes.
//
// Written from scratch; no code was taken from any published shader.

#define SY_TAU 6.2831853
#define SY_IN 4
#define SY_OUT 4
#define SY_GROW 1.72

vec3 gInk[12];
float gMt;
float gJit;     // how far the net's meshes stray from a honeycomb
float gRound;   // rounds of veins, a fraction fades the last in
float gVein;    // how thick the veins are
float gPulse;   // where the charges are

mat2 syRot(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }

vec3 syInk(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    vec3 x = vec3(0.0, 4.0, 8.0) - fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x.x + k), 0.0), b = max(1.0 - abs(x.y + k), 0.0), c = max(1.0 - abs(x.z + k), 0.0);
    a.x += max(-x.z - 3.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}

vec3 syHash(vec2 c) {
    vec3 p = fract(vec3(c.xyx) * vec3(0.1031, 0.1030, 0.0973) + 0.37);
    p += dot(p, p.yxz + 33.33);
    return fract((p.xxy + p.yzz) * p.zyx);
}

/** What one round of the net knows of a point. */
struct SyMesh {
    vec2 at;     // the point from the middle of its mesh
    vec2 id;     // which mesh
    vec2 n;      // across the nearest vein
    float d;     // to the middle of that vein
    float s;     // along it
    float key;   // that vein's own number, the same from both sides
    float load;  // how much it carries: this shifts from one way to another
    float knot;  // to the nearest fork
    float apart; // from where the next vein is as near: 0 there
};

/** The meshes of a net round q. `wrap` is the step that comes back to the same mesh, once round the globe; 0 for none. */
SyMesh syNet(vec2 q, vec2 wrap, float seed) {
    vec2 c = floor(q);
    vec2 f = q - c;
    float d1 = 9.0, d2 = 9.0, d3 = 9.0, d4 = 9.0;
    vec2 r1 = vec2(0.0), r2 = vec2(0.0), r3 = vec2(0.0), r4 = vec2(0.0), i1 = vec2(0.0);
    float h1 = 0.0, h2 = 0.0, h3 = 0.0;
    for (int j = 0; j < 9; j++) {
        vec2 g = vec2(float(j % 3) - 1.0, float(j / 3) - 1.0);
        vec2 id = c + g;
        if (wrap.x > 0.0) id -= floor(id.x / wrap.x) * wrap;
        vec3 h = syHash(id + seed);
        vec2 r = g + 0.5 + vec2(0.25 * (mod(id.y, 2.0) - 0.5), 0.0) + gJit * 0.42 * sin(SY_TAU * h.xy + (0.5 + h.z) * 0.8 * gMt) - f;
        float d = dot(r, r);
        if (d < d1) { d4 = d3; r4 = r3; d3 = d2; r3 = r2; h3 = h2; d2 = d1; r2 = r1; h2 = h1; d1 = d; r1 = r; i1 = id; h1 = h.z; }
        else if (d < d2) { d4 = d3; r4 = r3; d3 = d2; r3 = r2; h3 = h2; d2 = d; r2 = r; h2 = h.z; }
        else if (d < d3) { d4 = d3; r4 = r3; d3 = d; r3 = r; h3 = h.z; }
        else if (d < d4) { d4 = d; r4 = r; }
    }
    SyMesh m;
    vec2 e = r2 - r1;
    float l = max(length(e), 1e-3);
    m.n = e / l;
    m.d = (d2 - d1) / (2.0 * l);
    m.s = dot(-0.5 * (r1 + r2), vec2(-m.n.y, m.n.x));
    // Round a fork the next vein runs into this one: no crease.
    vec2 e3 = r3 - r1;
    float l3 = max(length(e3), 1e-3);
    float o = (d3 - d1) / (2.0 * l3);
    float k = clamp(0.5 + 0.5 * (o - m.d) / 0.12, 0.0, 1.0);
    m.key = fract(h1 + h2);
    // The loads of the three veins of a fork run together there, the same seen from any of its meshes.
    vec3 keys = fract(vec3(h1 + h2, h1 + h3, h2 + h3));
    vec3 loads = 0.5 + 0.5 * sin(SY_TAU * keys + 0.35 * gMt * (0.6 + keys));
    vec4 far = sqrt(vec4(d1, d2, d3, d4));
    vec3 part = vec3(1.0, smoothstep(vec2(0.32), vec2(0.0), far.zz - far.yx) * smoothstep(0.0, 0.15, far.w - far.z));
    m.load = dot(loads, part) / (part.x + part.y + part.z);
    m.d = mix(o, m.d, k) - 0.12 * k * (1.0 - k);
    m.n = mix(e3 / l3, m.n, k);
    // And where four meshes all but meet, the one after that.
    e3 = r4 - r1;
    l3 = max(length(e3), 1e-3);
    o = (d4 - d1) / (2.0 * l3);
    k = clamp(0.5 + 0.5 * (o - m.d) / 0.12, 0.0, 1.0);
    m.d = mix(o, m.d, k) - 0.12 * k * (1.0 - k);
    m.n = normalize(mix(e3 / l3, m.n, k) + 1e-5);
    if (h1 > h2) m.s = -m.s;
    m.at = -r1;
    m.id = i1;
    m.knot = far.z - far.x;
    m.apart = far.z - far.y;
    return m;
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = uKnob[0], k1 = uKnob[1], k2 = uKnob[2], k3 = uKnob[3], k4 = uKnob[4], k5 = uKnob[5];
    float live = clamp(SND_PRESENCE, 0.0, 1.0);
    float pulse = 2.0 * k0;
    float kick = sndShaped(clamp(SND_KICK_ENV, 0.0, 1.0)) * live;
    float snare = sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)) * live;
    float hat = max(sndShaped(clamp(SND_HAT_ENV, 0.0, 1.0)), 0.7 * sndLevel(SND_TREBLE_ATT) - 0.3) * live;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2);
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2);
    float drop = SND_IN_DROP;
    float climb = SND_CLIMB;
    float place = SND_SECTION_GLIDE;
    float ph = clamp(SND_BAR_PHASE, 0.0, 1.0);
    float bars = SND_BAR_COUNT + ph * ph * (3.0 - 2.0 * ph);
    gMt = 0.6 * uSoundTimeSped.y + 0.4 * uSoundTimeSped.x;

    float tone = 0.25 + 0.8 * (k3 - 0.5) + 0.012 * gMt + 0.19 * place + 0.05 * climb;
    for (int i = 0; i < 12; i++) {
        float t = float(i) / 12.0 + tone;
        vec3 c = 0.5 + 0.5 * cos(SY_TAU * (vec3(0.0, 0.33, 0.62) + t));
        gInk[i] = mix(mix(c, c * c, 0.7), pal(t), mix(0.35, 0.85, clamp(uPalLutMix, 0.0, 1.0)));
    }
    gJit = clamp(0.55 + 0.7 * k2 + 0.3 * clamp(uWarp + uTurbulence, 0.0, 2.0) - 0.5 * snare * pulse, 0.05, 1.1) * (1.0 - 0.85 * smoothstep(0.1, 0.9, drop));
    gRound = 1.9 + 1.6 * k1 + 0.6 * clamp(uMorph + uFractal, 0.0, 1.0);
    gRound = mix(gRound, 0.7 + 0.35 * gRound, drop);
    gVein = (0.04 + 0.13 * k4) * (1.0 - 0.3 * drop) * (1.0 + 0.35 * (mids - 0.5) * pulse);
    gPulse = 0.9 * gMt;

    // Shells within shells, each SY_GROW times the last, always growing; the eye stands among them.
    float swell = 0.11 * gMt + 0.25 * climb;
    float phase = fract(swell);
    float born = floor(swell);
    float far = mix(2.7 + 0.6 * sin(0.7 * bars), 1.0, smoothstep(0.0, 4.0, climb));
    far = mix(far, 0.10, smoothstep(0.0, 1.0, drop)) * mix(0.75, 1.35, k5) * mix(1.25, 1.0, smoothstep(0.45, 1.0, clamp(uSceneView.x, 0.4, 1.0)));
    far *= 1.0 - 0.2 * uCamDolly;
    float yaw = 0.16 * gMt + place + 0.5 * sin(0.45 * bars);
    float tip = 0.55 * sin(0.5 * bars + 0.7) + 0.35;
    tip = mix(tip, 1.5 + 0.22 * sin(0.5 * bars), drop);
    // The drop: the view folds into a rose of six about the way ahead.
    // It opens from the middle, behind a ring that runs outward.
    float fold_ = smoothstep(0.0, 0.22, 2.6 * smoothstep(0.1, 1.0, drop) - length(uv));
    if (fold_ > 0.0) {
        float a = atan(uv.y, uv.x + 1e-6) + 0.12 * gMt;
        float sector = SY_TAU / 6.0;
        float b = mod(a, sector) - 0.5 * sector;
        b = sqrt(b * b + 0.0004) - 0.25 * sector;
        uv = mix(uv, length(uv) * vec2(cos(b + 0.6), sin(b + 0.6)), fold_);
    }
    vec3 rd = uCamBasis * normalize(vec3(uv, uCamFocal * mix(1.0, 0.55, drop)));
    vec3 ro = vec3(0.25 * sin(0.4 * bars) * (1.0 - drop), 0.15 * cos(0.33 * bars) * (1.0 - drop), -far);
    rd.yz = syRot(tip) * rd.yz;
    ro.yz = syRot(tip) * ro.yz;
    rd.xz = syRot(yaw) * rd.xz;
    ro.xz = syRot(yaw) * ro.xz;
    // The bass presses the globes: lens .. ball .. spindle.
    float press = 1.0 + 0.22 * (bass - 0.5) * pulse + 0.18 * sin(0.3 * bars);
    ro.y *= press;
    rd.y *= press;
    float rl = length(rd);
    rd /= rl;
    float px = 1.4 * rl / (uResolution.y * uCamFocal);

    float D2 = dot(ro, ro);
    float B = dot(ro, rd);
    vec3 col = vec3(0.0);
    float thru = 1.0;
    float base = 0.30 * pow(SY_GROW, phase);
    float front = 5.0 * (1.0 - kick);
    int all = SY_IN + SY_OUT;
    for (int j = 0; j < 2 * (SY_IN + SY_OUT); j++) {
        if (thru < 0.03) break;
        if (float(j) > uSteps / 6.0) break;
        // First the near sides, from the greatest shell in; then the far sides, from the smallest out.
        bool nearSide = j < all;
        int k = nearSide ? all - 1 - j : j - all;
        float fk = float(k);
        float R = base * pow(SY_GROW, fk);
        float h = B * B - D2 + R * R;
        if (h <= 0.0) continue;
        h = sqrt(h);
        float t = nearSide ? -B - h : -B + h;
        if (t < 0.02) continue;
        float id = fk - born;
        vec3 p = (ro + rd * t) / R;
        // Its own turn, and the plane of its net: Mercator's map, which keeps every angle, wound by whole numbers.
        float a0 = 1.7 * id;
        vec3 q = p;
        q.xy = syRot(0.35 * sin(a0) * (1.0 - drop)) * q.xy;
        q.xz = syRot(a0 + 0.10 * gMt * (mod(id, 2.0) < 1.0 ? 1.0 : -1.0)) * q.xz;
        float lat = clamp(q.y, -0.99999, 0.99999);
        float ring = sqrt(1.0 - lat * lat);
        vec2 w = vec2(abs(q.x) + abs(q.z) > 1e-6 ? atan(q.z, q.x) : 0.0, 0.5 * log((1.0 + lat) / (1.0 - lat)));
        vec2 turn = vec2(7.0 + floor(mod(id * 1.618, 1.0) * 4.0), 2.0 + mod(id, 3.0));
        vec2 u = vec2(w.x * turn.x - w.y * turn.y, w.x * turn.y + w.y * turn.x) / SY_TAU;
        float scale = length(turn) / SY_TAU / max(ring, 1e-3) / R;   // meshes to a unit of the world, here
        float ndv = min(abs(dot(rd, p)), 1.0);
        float fine = px * t * scale / max(sqrt(ndv), 0.3);
        float air = smoothstep(0.06, 0.36, t) * smoothstep(0.0, 1.0, float(all) - 0.2 - fk - phase) * smoothstep(-0.2, 0.8, fk + phase);
        float hue = 0.17 * id;
        float hit = exp(-2.2 * (fk + phase - front) * (fk + phase - front)) * kick * pulse;
        // Up, as the net's plane sees it: the light falls from there.
        vec2 lamp = vec2(0.35, ring);
        lamp = normalize(vec2(lamp.x * turn.x - lamp.y * turn.y, lamp.x * turn.y + lamp.y * turn.x));
        vec2 wrap = turn;
        float size = 1.0;
        vec3 film = vec3(0.0);
        float haze = 0.0;
        for (int i = 0; i < 3; i++) {
            float fi = float(i);
            float grown = clamp(gRound - fi, 0.0, 1.0) * smoothstep(0.45, 0.15, fine * size);
            if (grown <= 0.0) break;
            SyMesh m = syNet(u, wrap, 7.0 * id + 31.0 * fi);
            float lw = fine * size;
            // A vein's girth follows what it carries.
            float load = m.load;
            float knot = smoothstep(0.30, 0.0, m.knot);
            float v = gVein * (0.35 + 1.1 * load * load + 0.8 * knot) * (i == 0 ? 1.0 : 0.75) * (1.0 + 0.6 * uFrontLayer * smoothstep(3.0, 0.5, t));
            float a = smoothstep(v + lw, v - lw, m.d) * grown * air;
            if (a > 0.003) {
                float x = clamp(m.d / v, 0.0, 1.0) * 0.98;
                float dome = sqrt(max(1.0 - x * x, 0.0));
                // The tube's own roundness, and a lamp at the heart of all the shells.
                float side = -x * dot(m.n, lamp);
                float lit = max(0.55 * dome + 0.75 * side, 0.0);
                float way = m.s * 0.55 - gPulse * (0.6 + 0.5 * m.key) + m.key * 7.0;
                vec2 go = fract(vec2(way, way + 0.5));
                go = exp(-6.0 * go) * smoothstep(0.0, 0.10, go);
                float charge = 1.5 * (go.x + clamp(uSpawn, 0.0, 1.0) * go.y) * (1.0 - knot) * smoothstep(0.0, 0.18, m.apart);
                float note = sndChroma(mod(id * 5.0 + fi * 4.0, 12.0));
                vec3 ink = syInk(hue + 0.10 * fi + 0.12 * load);
                vec3 c = ink * (0.08 + 0.75 * lit);
                c += syInk(hue + 0.38 + 0.1 * fi) * pow(dome, 6.0) * (0.35 + 1.3 * note);
                c += (syInk(hue + 0.52) + 0.25) * charge * dome * dome * (0.9 + 1.4 * load + 2.0 * hit);
                c += vec3(1.0, 0.95, 0.85) * pow(max(dome * 0.72 + 0.69 * side, 0.0), 18.0) * 0.45;
                c += syInk(hue + 0.55) * knot * dome * (0.25 + 1.1 * hat);
                c += ink * pow(1.0 - ndv, 3.0) * 0.4 + syInk(hue + 0.75) * pow(1.0 - dome, 3.0) * 0.35;
                c *= exp(-0.22 * (1.0 - 0.7 * uBackLayer) * t) * (0.65 + 0.8 * hit);
                col += thru * a * c;
                thru *= 1.0 - a;
            }
            haze = max(haze, exp(-max(m.d - v, 0.0) * 7.0) * grown * (0.6 - 0.2 * fi));
            vec3 hm = syHash(m.id + 7.0 * id + 31.0 * fi);
            film = mix(film, syInk(hue + 0.55 + 0.22 * hm.x) * (0.25 + 0.75 * sndChroma(floor(hm.y * 12.0))), i == 0 ? 1.0 : 0.4);
            // The next net lives in this mesh alone, turned its own way.
            mat2 own = syRot(SY_TAU * hm.z + 0.15 * gMt * (hm.x - 0.5));
            lamp = own * lamp;
            u = own * m.at * 2.7 + 17.0 * hm.xy;
            wrap = vec2(0.0);
            size *= 2.7;
        }
        // The film in the meshes: thin stained glass, brightest by its veins.
        float a = air * (0.10 + 0.25 * haze + 0.35 * pow(1.0 - ndv, 3.0)) * mix(0.4, 1.3, k4);
        col += thru * a * film * (0.35 + 0.8 * haze + 0.8 * hit) * exp(-0.22 * t);
        thru *= 1.0 - 0.7 * a;
    }
    // Past the last shell.
    vec3 w = rd * 2.2;
    for (int i = 0; i < 3; i++) w += 0.5 * sin(w.yzx * 1.6 + vec3(0.0, 2.1, 4.2) + 0.15 * gMt);
    float v = w.x + w.y;
    col += thru * (syInk(0.55 + 0.08 * w.z) * (0.05 + 0.20 * abs(fract(1.5 * v) - 0.5)) );
    // The lamp in the heart.
    float near_ = D2 - B * B;
    if (B < 0.0 || D2 < 0.1) col += (syInk(0.1) + 0.3) * (1.0 - 0.6 * smoothstep(1.0, 4.0, climb)) * (0.010 + 0.02 * bass * pulse + 0.03 * kick * pulse) / (near_ + 0.012) * 0.5 * (1.0 - 0.9 * drop) * smoothstep(0.0, 2.5, far);

    col *= 0.5 + 0.5 * clamp(uIntensity, 0.0, 2.0);
    col = max(mix(vec3(dot(col, vec3(0.299, 0.587, 0.114))), col, 1.2), 0.0);
    col = 1.0 - exp(-2.0 * col);
    col = mix(col, col * col * (3.0 - 2.0 * col), 0.6);
    fragColor = vec4(grade(col), 1.0);
}

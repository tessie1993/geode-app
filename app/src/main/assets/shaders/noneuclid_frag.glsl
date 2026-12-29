#version 300 es
#define VIEW_OWNS_SHAPE
precision highp float;
precision highp int;
precision highp sampler2D;

in vec2 vUv;
out vec4 fragColor;

//#include lib_scene_uniforms
//#include lib_scene_motion
//#include lib_palette
//#include lib_scene_grade
//#include lib_neon

// Noneuclid: a flight through two of Thurston's odd geometries, where straight light spirals and every room is sheared by
// the way you came to it.
//
// Fractal family: a lattice of a solvable Lie group. Space is a stack of planes, and going up by z changes a plane by the
// matrix exp(zM). With M a shear this is Nil (light winds round one axis like a screw), with M a stretch one way and a squeeze
// the other it is Sol (light is drawn toward one axis and driven from the other), and every M between the two is a space as
// well, so the picture glides from one to the other. Rays are true geodesics: they turn by the group's own law. On the
// lattice stand flakes of octahedra (a smaller one on each of six points, and again), joined by wound beams, needles above and
// below them, and in the middle of each room a ring of rings that we fly through.
//
// Music: the bass bends the space; the kick is a wavefront, the set of all places equally far from us, and its shape is the odd
// ball of that geometry; notes light the flakes that bear their name; the mids wind the beams; the snare turns the small
// flakes in their sockets; the highs draw the glints; each bar of the build twists the stack further; the drop is Sol, with
// open rings where the flakes were.
//
// Morph turns the flakes' generations, Formula rounds them, Warp sways the backdrop, Turbulence unsettles the rooms, Spawn
// widens the rings, Fractal adds a generation, Front layer is the size of the ornaments, Back layer the light of the far haze.
// The knobs: 0 PULSE how hard the music lights and swells it; 1 TEXTURE how fine the ornaments are; 2 FLOW how widely we swing;
// 3 TONE the hues; 4 BUILD how heavy the ornaments are; 5 SPACE how bent the space is, from flat to extreme.
//
// Cost: one march of at most 90 steps, one call site of the field. Own code; the geometry after Coulon, Matsumoto, Segerman
// and Trettel, "Ray-marching Thurston geometries" (the idea only).

#define NE_TAU 6.2831853
#define NE_INKS 12
#define NE_STEPS 96

vec3 gInk[NE_INKS + 1];
mat2 gM, gMt, gUp, gDown;       // the law of the space, its transpose, one storey up and one down
float gDet;                     // minus the determinant of M: above 0 it stretches, 0 it shears, below 0 it turns
mat3 gFold;
float gSize, gBody, gFine, gRound, gOpen, gWind, gRingR, gThin, gTurn, gEye, gCone, gPuff, gCurl, gSweep, gBeam, gWire;
float gTone, gAwake;

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0), c = max(1.0 - abs(x - 8.0 - k), 0.0);
    a.x += max(x - 11.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}

/** exp(tM) for a matrix without trace. */
mat2 lift(float t) {
    float x = gDet * t * t;
    float c = 1.0 + x * (0.5 + x * (0.0416667 + x * 0.00138889));
    float s = t * (1.0 + x * (0.1666667 + x * (0.0083333 + x * 0.00019841)));
    return mat2(c + s * gM[0].x, s * gM[0].y, s * gM[1].x, c + s * gM[1].y);
}

float chance(vec3 n) { return fract(sin(dot(n, vec3(12.71, 31.17, 7.47)) + 1.3) * 4375.5453); }

struct Spot { float kind; float gen; vec2 node; float trap; float along; vec2 round; };

/** The ornaments: q in the plane's own lattice, z the height above the nearest storey. */
float field(vec2 q, float z, out Spot s) {
    mat2 toHere = lift(-z);
    vec2 m = floor(q + 0.5), r = q - m;
    vec2 side = vec2(r.x < 0.0 ? -0.5 : 0.5, r.y < 0.0 ? -0.5 : 0.5);
    s.node = m + side;
    s.gen = 0.0;
    s.trap = 1.0;
    s.along = 0.0;
    s.round = vec2(0.0);
    vec3 w = vec3(toHere * (r - side), z);
    // Beams along both ways of the lattice, each four wires wound round nothing.
    vec2 ax = toHere[0], ay = toHere[1];
    float a = abs(w.x * ax.y - w.y * ax.x) * inversesqrt(dot(ax, ax));
    float b = abs(w.x * ay.y - w.y * ay.x) * inversesqrt(dot(ay, ay));
    bool alongX = a < b;
    vec2 beam = vec2(min(a, b), z);
    float at = (alongX ? r.x : r.y) * NE_TAU, turn = at + gWind * sin(at);
    float cs = cos(turn), sn = sin(turn);
    vec2 u = abs(vec2(cs * beam.x - sn * beam.y, sn * beam.x + cs * beam.y));
    float wide = gThin * (1.0 + 0.5 * cos(at));
    float d = (length(u - 0.7071 * wide) - 0.30 * gThin * gBeam) * 0.8;
    s.kind = 1.0;
    s.along = at;
    // Needles above and below each node, cut to four edges and twisted; they end where the storeys meet.
    float up = abs(z) * 2.0, nt = z * (9.0 + 6.0 * gOpen);
    vec2 nw = abs(mat2(cos(nt), sin(nt), -sin(nt), cos(nt)) * w.xy);
    float needle = (max(nw.x, nw.y) * 0.35 + 0.55 * (nw.x + nw.y) - 0.036 * (0.5 + 0.5 * gBody) * (1.0 - up)) * 0.72;
    if (needle < d) { d = needle; s.kind = 2.0; s.trap = up; s.gen = min(nw.x, nw.y) / max(max(nw.x, nw.y), 1.0e-4); }
    // The gate in the middle of the room: a rosette of three wires that wave over and under one another, and inside it the
    // same rosette smaller, four deep; each turns against the next.
    vec2 c = toHere * r;
    float cl = max(length(c), 0.02), deep = log(cl / gRingR) * 2.2, near = clamp(floor(deep + 0.5), -3.0, 0.0), ac = atan(c.y, c.x);
    for (int i = 0; i < 2; i++) {
        float nest = i == 0 ? near : clamp(near + (deep > near ? 1.0 : -1.0), -3.0, 0.0);
        float rn = gRingR * exp(nest / 2.2), odd = mod(nest, 2.0) < 0.5 ? 1.0 : -1.0;
        float an = (ac + odd * gTurn) * 6.0, sweep = 0.19 * rn * gSweep;
        vec3 ph = an + vec3(0.0, 2.0943951, 4.1887902);
        vec3 dr = (cl - rn) - sweep * (cos(ph) - gCurl * cos(5.0 * ph)), dz = z + gCone * (nest + 1.0) * gRingR - sweep * (mix(0.22 * sin(2.0 * ph), 0.85 * sin(ph), gPuff) + gCurl * sin(5.0 * ph));
        vec3 g2 = dr * dr / (1.0 + 1.29 * sin(ph) * sin(ph)) + dz * dz;
        float nearest = min(g2.x, min(g2.y, g2.z));
        float gate = (sqrt(nearest) - (0.0042 + 0.012 * rn) * gWire) * (0.8 - 0.9 * gCurl);
        if (gate < d) { d = gate; s.kind = 3.0; s.gen = -nest; s.along = an; vec3 pick = nearest == g2.x ? vec3(1.0, 0.0, 0.0) : (nearest == g2.y ? vec3(0.0, 1.0, 0.0) : vec3(0.0, 0.0, 1.0)); s.trap = 0.5 * pick.y + pick.z; s.round = vec2(dot(pick, dr), dot(pick, dz)); }
    }
    // The flake: an octahedron with a smaller one on every point, and so on down.
    float reach = 2.05 * gSize, far = length(w) - reach;
    if (far > 0.10) return min(d, far);
    vec3 p = w / gSize;
    float g = 1.0, flake = 1.0e3, best = 0.0, trap = 1.0;
    for (int i = 0; i < 4; i++) {
        float on = clamp(min(gFine - float(i), 1.6 - 9.0 * gEye * g / gSize), 0.0, 1.0);
        if (on <= 0.0) break;
        p = abs(p);
        if (p.x < p.y) p.xy = p.yx;
        if (p.x < p.z) p.xz = p.zx;
        if (p.y < p.z) p.yz = p.zy;
        float octa = (p.x + p.y + p.z - 1.0) * 0.57735;
        float dode = (p.x + p.y - 0.95) * 0.70711;
        float solid = mix(mix(octa, dode, 0.35 * gRound), length(p) - 0.74, 0.6 * gRound);
        // Opened: hollowed from its faces, till its edges stand alone.
        float e = mix(solid, max(solid, 0.62 - 0.9 * (p.y + 0.6 * p.z) - 0.25 * p.x), gOpen) / g + (1.0 - on) * 0.12 / g;
        if (e < flake) { flake = e; best = float(i); trap = p.z * 6.0; }
        p.x -= 1.30;
        p = gFold * p * 2.15;
        g *= 2.15;
    }
    flake *= gSize * 0.92;
    if (flake < d) { d = flake; s.kind = 0.0; s.gen = best; s.trap = trap; }
    return d;
}

/** The far haze, by the way the light is going when it gets there. */
vec3 haze(vec3 d, float px) {
    vec3 a = d * 2.1;
    a += (0.6 + 0.6 * neonFlow()) * sin(a.yzx * 1.7 + vec3(0.11, 0.13, 0.09) * uSoundTimeSped.x);
    a += 0.45 * sin(a.zxy * 2.9 - vec3(0.12, 0.10, 0.14) * uSoundTimeSped.y + 1.0);
    float v = sin(a.x + 0.8 * a.y) + sin(1.3 * a.z - 0.7 * a.x);
    float x = abs(fract(1.1 * v) - 0.5) * 2.0;
    vec3 c = ink(gTone + 0.50 + 0.08 * v) * (0.05 + 0.22 * x * x);
    c += ink(gTone + 0.66 + 0.06 * v) * 0.5 * smoothstep(0.88 - px * 8.0, 0.99, x);
    return c * (0.55 + 0.45 * sin(a.y * 1.3 + a.z)) * (0.8 + 0.7 * uBackLayer);
}

void main() {
    vec2 uv = growBirths2(view());
    gAwake = 1.0 - neonQuiet();
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0), k3 = clamp(uKnob[3], 0.0, 1.0);
    float k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    float pulse = 2.0 * k0;
    float kick = min(neonKick(), 1.0) * gAwake;
    float snare = sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)) * gAwake * pulse;
    float bass = clamp(sndLevel(SND_BASS_ATT) - 0.5, -0.5, 0.8) * gAwake * pulse;
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.3) * gAwake;
    float highs = clamp(sndLevel(SND_TREBLE_ATT), 0.0, 1.3) * gAwake * pulse;
    float hats = min(neonSparkle(), 1.0) * gAwake * pulse;
    float into = clamp(SND_BAR_PHASE, 0.0, 1.0);
    into = mix(into, smoothstep(0.0, 1.0, into), 0.35);
    float bars = SND_BAR_COUNT + into;
    float climb = SND_CLIMB, sect = SND_SECTION_GLIDE;
    float drop = smoothstep(0.0, 1.0, SND_IN_DROP);

    vec3 dawn[NE_INKS] = vec3[NE_INKS](
        vec3(0.00, 0.52, 0.70), vec3(0.02, 0.26, 0.86), vec3(0.16, 0.10, 0.88), vec3(0.46, 0.06, 0.90),
        vec3(0.86, 0.05, 0.78), vec3(1.00, 0.08, 0.44), vec3(1.00, 0.22, 0.16), vec3(1.00, 0.46, 0.06),
        vec3(1.00, 0.74, 0.20), vec3(0.62, 0.86, 0.46), vec3(0.06, 0.80, 0.60), vec3(0.00, 0.68, 0.70));
    for (int i = 0; i < NE_INKS; i++) gInk[i] = neonPal(dawn[i], float(i) / float(NE_INKS));
    gInk[NE_INKS] = gInk[0];
    gTone = 0.02 + (k3 - 0.5) + 0.03 * bars + 0.07 * sect + 0.05 * SND_CHORD_HUE + 0.52 * drop;

    // The law of the space. Nil in the verse, a little turning with the sections, Sol at the drop.
    float bent = (0.05 + 1.5 * k5 + 0.8 * k5 * k5) * (0.80 + 0.10 * sin(0.7 * bars) + 0.07 * climb + 0.22 * bass);
    vec4 nil = vec4(0.0, 1.0, -0.22 - 0.25 * sin(0.45 * bars), 0.0);
    vec4 sol = 0.43041 * vec4(1.0, 2.0, 2.0, -1.0);
    float glide = clamp(drop + 0.12 * climb * (1.0 - drop), 0.0, 1.0);
    vec4 m = mix(nil, sol, glide) * bent;                      // a b / c -a
    gM = mat2(m.x, m.z, m.y, m.w);
    gMt = transpose(gM);
    gDet = m.x * m.x + m.y * m.z;
    gUp = lift(-1.0);
    gDown = lift(1.0);

    float form = 0.30 * sin(0.8 * bars) + 0.10 * sect + 0.9 * neonForm() + 0.35 * snare + 0.10 * climb;
    float ca = cos(form), sa = sin(form), cb = cos(0.6 * form + 0.4 * drop), sb = sin(0.6 * form + 0.4 * drop);
    gFold = mat3(ca, sa, 0.0, -sa, ca, 0.0, 0.0, 0.0, 1.0) * mat3(1.0, 0.0, 0.0, 0.0, cb, sb, 0.0, -sb, cb);
    gBody = 0.25 + 1.5 * k4;
    gSize = 0.165 * (0.72 + 0.6 * k4) * (1.0 + 0.4 * uFrontLayer) * (1.0 + 0.08 * bass);
    gFine = clamp(1.6 + 3.4 * k1 + uFractal, 1.0, 4.0);
    gRound = clamp(uFormula + 0.16 + 0.16 * sin(0.52 * bars + 1.0), 0.0, 1.0);
    gOpen = clamp(0.20 + 0.45 * drop, 0.0, 1.0);
    gWind = 0.6 * mids;
    gCone = 0.16 * sin(0.61 * bars + 0.4) * (1.0 - drop) + 0.05 * climb * (1.0 - drop) - 0.20 * drop;
    gPuff = clamp(0.25 + 0.25 * sin(0.4 * bars) + 0.55 * drop + 0.6 * bass, 0.0, 1.1);
    gCurl = 0.012 + 0.22 * max(k1 - 0.5, 0.0);
    gSweep = 1.0 + 0.20 * pulse * (mids - 0.5) + 0.25 * drop;
    gTurn = 0.10 * uSoundTimeSped.y + 0.25 * bars;
    gThin = 0.026 * (0.6 + 0.8 * k4);
    gRingR = 0.34 * (1.0 + 0.10 * uSpawn + 0.04 * bass);

    // The flight: up the stack through one ring after another, swinging out in the rooms between.
    float way = 0.62 * bars + 0.04 * uSoundTimeSped.y + 0.5;
    float storey = floor(way + 0.5), z = way - storey;
    float swing = 0.5 + 0.5 * cos(NE_TAU * z + 3.14159);       // 0 in a ring, 1 half-way
    vec2 v0 = (0.25 + 0.5 * k2) * 0.50 * swing * vec2(cos(0.9 * bars), sin(0.7 * bars + 1.0)) + 0.05 * neonChaos() * sin(vec2(2.1, 1.7) * bars);
    vec2 q = lift(z) * v0;
    float narrow = clamp(uSceneView.x, 0.42, 1.0);
    float yaw = (0.4 + 1.2 * k2) * (0.55 * sin(0.36 * bars + 0.9 * sect) + 0.25 * sin(0.83 * bars)), pitch = (0.4 + 1.2 * k2) * 0.42 * sin(0.47 * bars + 1.3);
    float roll = 0.35 * sin(0.31 * bars) + 0.4 * sect;
    vec3 fw = vec3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch));
    vec3 rt = normalize(cross(vec3(sin(roll), cos(roll), 0.0), fw));
    float focal = (1.40 - 0.70 * k5) * mix(0.75, 1.0, smoothstep(0.42, 1.0, narrow));
    vec3 rd = normalize(mat3(rt, cross(fw, rt), fw) * vec3(uv, focal));
    float px = 2.0 / (uResolution.y * focal);

    vec3 u = rd;
    float most = clamp(uSteps * 0.86, 40.0, float(NE_STEPS)), t = 0.0, d = 1.0, last = 1.0;
    float front = 0.4 + 7.0 * (1.0 - sqrt(clamp(kick, 0.0, 1.0)));
    float ringOn = kick * min(pulse, 1.5) * smoothstep(0.0, 0.10, kick);
    vec3 light = vec3(0.0), n = vec3(0.0);
    Spot s, at;
    bool hit = false;
    int tap = -1;
    vec2 qh = q;
    float zh = z;
    for (float i = 0.0; i < most + 5.0; i++) {
        vec3 e = vec3(0.0);
        if (tap >= 0) {
            e = 0.5773 * vec3(tap == 0 || tap == 1 ? 1.0 : -1.0, tap == 0 || tap == 2 ? 1.0 : -1.0, tap == 0 || tap == 3 ? 1.0 : -1.0);
            q = qh + lift(zh) * (e.xy * last);
            z = zh + e.z * last;
        }
        gEye = px * t;
        gBeam = smoothstep(0.03, 0.34, t);          // what we come near draws thin and lets us by
        gWire = (0.20 + 0.85 * gBody) * gBeam;
        d = field(q, z, s);
        if (tap >= 0) {
            n += e * d;
            if (++tap > 3) break;
            continue;
        }
        if (d < 0.0009 + 0.6 * px * t) {
            hit = true;
            at = s;
            tap = 0;
            qh = q; zh = z;
            last = 0.0012 + 0.6 * px * t;
            continue;
        }
        // The light that stands round the wires.
        float fog = exp(-0.30 * t), near = min(d, 0.12) * fog;
        light += ink(gTone + 0.10 * storey + 0.30 * s.kind) * near * exp(-d * 22.0) * (0.7 + 0.6 * mids);
        float w = t - front;
        light += ink(gTone + 0.36) * ringOn * min(d, 0.12) * exp(-7.0 * w * w) * exp(-d * 9.0) * 1.8;
        if (t > 5.5 || i >= most) break;
        // One step of the geodesic: half a step to feel the turn, then the whole.
        float ds = min(d * 0.80 + 0.0005, 0.26);
        vec2 h = u.xy, hm = h + 0.5 * ds * u.z * (gMt * h);
        float um = u.z - 0.5 * ds * dot(h, gM * h);
        q += ds * (lift(z + 0.5 * ds * u.z) * hm);
        z += ds * um;
        u = normalize(vec3(h + ds * um * (gMt * hm), u.z - ds * dot(hm, gM * hm)));
        t += ds;
        if (z > 0.5) { z -= 1.0; storey += 1.0; q = gUp * q; }
        else if (z < -0.5) { z += 1.0; storey -= 1.0; q = gDown * q; }
    }
    vec3 far = haze(u, px);
    vec3 col = far;
    if (hit) {
        n = normalize(n + 1.0e-9);
        float own = chance(vec3(at.node, storey)), note = sndChroma(floor(own * 11.99));
        note *= note * gAwake * min(pulse, 1.5);
        float facing = clamp(-dot(n, u), 0.0, 1.0), rim = pow(1.0 - facing, 3.0);
        vec3 lamp = normalize(vec3(0.5, 0.7, -0.4));
        float lit = max(dot(n, lamp), 0.0);
        float hue = gTone + 0.055 * storey + (at.kind < 0.5 ? 0.12 * (own - 0.5) : 0.0);
        vec3 mat = vec3(0.0), glow = vec3(0.0);
        if (at.kind < 0.5) {
            float gen = at.gen;
            mat = ink(hue + 0.07 * gen);
            // Triangles in triangles, cut into every face; a note runs through them from the rim in.
            float edge = exp(-at.trap * at.trap * 14.0), cut = 0.5 - abs(fract(at.trap * 1.6 + 0.15) - 0.5);
            float seen = clamp(gSize / (exp2(1.1 * gen) * px * t) * 0.03 - 0.5, 0.0, 1.0);
            float line = smoothstep(0.17, 0.05, cut) * seen;
            mat *= 0.45 + 0.55 * smoothstep(0.0, 1.2, at.trap);
            glow = ink(hue + 0.10 + 0.10 * gen) * (edge * (0.5 + 0.6 * hats) + line * (0.35 + 1.6 * note) + 0.30 * note);
        } else if (at.kind < 1.5) {
            mat = ink(hue + 0.44) * 0.7;
            float run = 0.5 + 0.5 * cos(at.along * 2.0 - 8.0 * gTurn);
            glow = ink(hue + 0.52) * (0.10 + (0.3 + 0.8 * mids) * run * run * run);
        } else if (at.kind < 2.5) {
            mat = ink(hue + 0.16 + 0.25 * at.trap);
            glow = mat * (0.05 + 0.8 * note) + ink(hue + 0.30) * smoothstep(0.25, 0.0, at.gen) * (0.5 + 0.5 * hats);
        } else {
            mat = ink(hue + 0.46 + 0.07 * at.gen + 0.20 * at.trap);
            // Each wire is itself twisted of strands, and light runs along them, one way on this ring, the other on the next.
            float round_ = atan(at.round.y, at.round.x), run = 0.5 + 0.5 * cos(at.along - 24.0 * gTurn + 2.0 * at.trap);
            float seen = clamp(1.35 - 230.0 * px * t * exp(at.gen / 2.2), 0.0, 1.0) * smoothstep(0.0, 0.5, k1 + 0.1);
            float bar = 0.5 + 0.5 * sin(7.0 * at.along + 4.0 * round_);
            mat *= mix(0.80, 0.25 + 0.85 * sqrt(bar), seen);
            glow = mat * (0.18 + 0.5 * hats + (0.2 + 1.3 * pulse * mids) * pow(run, 6.0)) + ink(hue + 0.30) * smoothstep(0.90, 0.99, bar) * seen * (0.22 + 1.4 * mids * run * run * run);
        }
        vec3 away = reflect(u, n);
        float film = 0.5 + 0.5 * sin(7.0 * facing + 5.0 * dot(away, vec3(0.3, 0.5, 0.8)));
        col = mat * (0.05 + 0.75 * lit + 0.12 * facing) * (0.30 + 0.80 * film);
        col += ink(hue + 0.25 + 0.25 * film) * rim * (0.55 + 0.4 * highs);
        col += haze(away, 0.1) * (0.18 + 0.8 * rim);
        col += mix(mat, vec3(1.0), 0.55) * pow(max(dot(away, lamp), 0.0), 36.0) * (0.7 + 0.9 * hats);
        col += glow;
        float w = t - front;
        col += ink(gTone + 0.36) * ringOn * exp(-7.0 * w * w) * (0.25 + 0.9 * rim);
        // What is thinner than a pixel melts into the haze instead of sparkling.
        float thick = at.kind > 2.5 ? 0.0042 + 0.012 * gRingR * exp(-at.gen / 2.2) : (at.kind > 0.5 ? 0.010 : 0.35 * gSize * exp2(-1.1 * at.gen));
        float whole = clamp(1.7 * thick / (px * t) - 0.15, 0.0, 1.0) * exp(-(0.10 + 0.08 * drop) * t * t);
        col = mix(far * 0.8 + mat * 0.10, col, whole);
    }
    col += light * 0.35;
    float grey = dot(col, vec3(0.3, 0.5, 0.2));
    col = max(mix(vec3(grey), col, 1.20), 0.0);
    col = col * col * 1.7 / (col + 0.36);
    col = col / (1.0 + 0.30 * max(col.r, max(col.g, col.b)));
    fragColor = vec4(neonFinish(col, 1.2), 1.0);
}

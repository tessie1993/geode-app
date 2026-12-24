#version 300 es
#define VIEW_OWNS_SHAPE
precision highp float;
precision highp sampler2D;

in vec2 vUv;
out vec4 fragColor;

//#include lib_scene_uniforms
//#include lib_scene_motion
//#include lib_palette
//#include lib_scene_grade
//#include lib_neon

// Vanishing: vaulted halls that shrink to a point which, when we get there, is the next hall. In every hall hangs a triangle
// of beams that cannot be, and it joins from one place only: we are there on the bar, then the way on tears it open and leads
// through it. On the drop the beams link up into endless stairs, four round each other, and the view bends right round.
//
// Fractal family: a space that is its own small copy. Everything is repeated, four times smaller each time, about the
// vanishing point, and side by side in every direction, so all halls run to the same point. Three round bores through the
// stone make the vaults and arches; the inlay on them is one curved tiling whose pieces hold the same tiling again. The
// triangle is three beams at right angles whose end lies behind its beginning, seen from the place they were built for
// (Reutersvard drew it first, L. and R. Penrose after him), and each of its lenses holds another. The picture is a
// stereographic one, five-point perspective.
//
// Music: bass - the light in the beams; mids - the light in the halls beside ours; kick - a ring of light runs out of the
// vanishing point; snare - ribs and edges flash; notes - the lenses light up, one of twelve each; hats - the finest inlay
// glints; pitch - how high the lamp hangs; build - faster from hall to hall, wider view; drop - the stairs.
//
// Knobs: 0 PULSE how hard the beat drives it; 1 TEXTURE plain stone and enamel .. lenses and inlay at every size; 2 FLOW how far
// we stray from the one place; 3 TONE the hues, dim .. glowing ribs; 4 BUILD thin .. thick beams; 5 SPACE long lens .. all round.
// Morph twists the beams, Turbulence and Warp shake and bend the view, Fractal adds finer inlay, Spawn lights the inlay, Front
// layer the beams' size, Back layer the arches'. Written from scratch.

#define VA_TAU 6.2831853
#define VA_STEPS 110
#define VA_INKS 12
#define VA_LOG4 1.3862944
#define VA_ROOM 0.60
#define VA_WALL 0.12

vec3 gInk[VA_INKS];
float gGone;            // rooms passed
vec3 gP[5];             // the corners of the beams' chain, in a room's own measure
mat3 gBeam[4];          // each beam's own axes
float gLen[4], gLo[4], gHi[4];
float gMany[4];         // how many lenses it has room for
vec3 gCutA, gCutB;
float gThick, gLatt, gArch, gSpiral;

// What the last map() found.
vec3 gN;
float gEdge;            // how near the closest rib or bevel is
float gUnit;            // the size of the hall we are in
float gPart;            // 0 vault, 1 ring between two bays, 2 beam
float gHue, gName, gIn, gAside;
bool gFull;             // look closely: where on the surface, not only how far
vec2 gUv;               // where on the surface

mat2 turn(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0), c = max(1.0 - abs(x - 8.0 - k), 0.0);
    a.x += max(x - 11.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}

/** A curved tiling of interlocking pieces, and the same again inside each: x its joints, y which of two kinds, z the joints inside, w their kinds. */
vec4 inlay(vec2 g, float wide, float levels) {
    vec4 found = vec4(0.0);
    float frame = 1.0;
    vec2 h = g;
    for (int i = 0; i < 3; i++) {
        float keep = smoothstep(0.30, 0.08, wide) * clamp(levels - float(i), 0.0, 1.0) * frame;
        if (keep <= 0.0) break;
        h += 0.12 * sin(VA_TAU * h.yx + vec2(0.0, 1.5708));
        vec2 e = 0.5 - abs(fract(h) - 0.5);
        float near = min(e.x, e.y), w = 1.6 * wide;
        float joint = smoothstep(0.034 + w, 0.034 - 0.5 * w, near);
        if (i == 0) { found.x = joint * keep; found.y = mod(floor(h.x) + floor(h.y), 2.0) * keep; }
        if (i == 1) { found.z = max(found.z, joint * keep); found.w = mod(floor(h.x) + floor(h.y), 2.0) * keep; }
        if (i == 2) found.z = max(found.z, 0.6 * joint * keep);
        // The next pieces lie inside this one, within a border of their own.
        if (i == 0) found.z = smoothstep(0.018 + w, 0.018 - 0.5 * w, abs(near - 0.12)) * keep;
        frame *= smoothstep(0.12 - w, 0.12 + w, near);
        h *= 3.0;
        wide *= 3.0;
    }
    return found;
}

/** The triangle that cannot be, drawn flat: x which of its three beams (or -1), y how near a line is. */
vec2 tribar(vec2 p, float r, float w) {
    vec3 d = vec3(p.y, dot(p, vec2(0.8660254, -0.5)), dot(p, vec2(-0.8660254, -0.5)));
    float most = max(d.x, max(d.y, d.z)), least = min(d.x, min(d.y, d.z));
    float outside = max(most - r, -least - 2.0 * r + w), inside = r - 2.0 * w - most;
    if (max(outside, inside) > 0.0) return vec2(-1.0, max(outside, inside));
    vec3 outer = step(r - w, d);
    float which, line = min(-outside, -inside);
    if (outer.x + outer.y + outer.z > 0.5) which = outer.x > 0.5 && outer.z < 0.5 ? 0.0 : (outer.y > 0.5 && outer.x < 0.5 ? 1.0 : 2.0);
    else which = d.x >= d.y && d.x >= d.z ? 1.0 : (d.y >= d.z ? 2.0 : 0.0);
    vec3 l = abs(d - (r - w));
    line = min(line, min(l.x, min(l.y, l.z)));
    return vec2(which, line);
}

/** The rim of a lens, round or a rounded triangle by turns: how far outside, and which way is out. */
float rimOf(vec2 p, float kind, out vec2 way) {
    float l = length(p) + 1.0e-5, wide = min(gLatt, 1.0);
    way = p / l;
    if (kind < 0.5) return l - 0.70 * wide;
    float a = p.y, b = 0.8660254 * abs(p.x) - 0.5 * p.y;
    way = normalize(0.7 * (a > b ? vec2(0.0, 1.0) : vec2(p.x < 0.0 ? -0.8660254 : 0.8660254, -0.5)) + 0.3 * way);
    return 0.7 * max(a, b) + 0.3 * l - 0.43 * wide;
}

float map(vec3 p, float fine) {
    gUv = vec2(0.0);
    float deep = max(p.z, 1.0e-3);
    float l = log(deep) / VA_LOG4 + gGone;
    float k = floor(l);
    float c = exp(VA_LOG4 * (k - gGone));
    vec3 q = p / c;
    // Hall beside hall, all running to the same point.
    float pitch_ = 2.0 * (VA_ROOM + VA_WALL) * q.z;
    vec2 id = floor(q.xy / pitch_ + 0.5);
    q.xy -= id * pitch_;
    gUnit = c;
    gAside = length(id);
    gName = mod(id.x * 3.0 + id.y * 5.0 + floor(2.0 * l) * 7.0, 12.0);

    // The vaults: one round bore along the hall, and in each of its two bays one from either side.
    float a = fract(2.0 * l) * 2.0 - 1.0, ha = 0.25 * VA_LOG4 * q.z, along = a * ha;
    float rho = length(q.xy);
    vec2 o2 = q.xy / max(rho, 1.0e-4);
    float R = VA_ROOM * q.z;
    float round_ = gFull || rho > 0.8 * R ? atan(q.y, q.x) / VA_TAU : 0.0;
    // A ledge winds up the wall.
    float wind = fract(round_ + 2.0 * l) - 0.5;
    float ledge = smoothstep(0.13, 0.07, abs(wind));
    vec2 arch = vec2(0.255, 0.43) * q.z * gArch;
    vec2 ux = vec2(along, q.y) / arch, uy = vec2(along, q.x) / arch;
    float lx = length(ux), ly = length(uy);
    float b0 = (R - 0.045 * q.z * ledge - rho) * 0.85, b1 = (1.0 - lx) * arch.x, b2 = (1.0 - ly) * arch.x;
    float d = max(b0, max(b1, b2));
    float second = max(min(b0, max(b1, b2)), min(b1, b2));
    // Ribs stand out where two bores meet.
    gEdge = d - second;
    float rib = gEdge / (0.017 * q.z);
    d -= 0.008 * q.z * exp(-rib * rib);
    gPart = 0.0;
    gIn = 0.0;
    gHue = 0.0;
    if (b0 >= max(b1, b2)) {
        gN = normalize(vec3(-o2, VA_ROOM));
        gUv = vec2(round_ * 8.0, 5.0 * l);
        gIn = ledge;
    } else if (b1 > b2) {
        gN = -normalize(vec3(0.0, ux.y / arch.y, ux.x / arch.x));
        if (gFull) gUv = vec2(atan(ux.y, ux.x) / VA_TAU * 8.0, 2.4 * abs(q.x) / q.z);
        gHue = 1.0;
    } else {
        gN = -normalize(vec3(uy.y / arch.y, 0.0, uy.x / arch.x));
        if (gFull) gUv = vec2(atan(uy.y, uy.x) / VA_TAU * 8.0, 2.4 * abs(q.y) / q.z);
        gHue = 1.0;
    }
    // A ring of twisted cord between bay and bay.
    vec2 r = vec2((1.0 - abs(a)) * ha, rho - R);
    float lr = length(r);
    float ring = lr - 0.050 * q.z;
    if (ring < d) {
        d = ring;
        gN = normalize(vec3(o2 * r.y, -sign(a) * r.x));
        gPart = 1.0;
        if (gFull) gUv = vec2(round_ * 48.0 + 2.0 * atan(r.y, r.x * sign(a)) / VA_TAU, 0.0);
        gEdge = 1.0;
    }

    // The beams. Only our own halls hold them; on the drop there are four stairs, a quarter turn apart, and the nearest counts.
    float grow = mix((5.0 - q.z) * 0.45, q.z * 0.42, gSpiral);
    float h = gThick * max(grow, 0.05);
    float quarter = 0.0;
    if (gSpiral > 0.01) {
        float at = VA_TAU * (1.0 - fract(l) + 0.125);
        quarter = floor((atan(q.y, q.x) - at) / (0.25 * VA_TAU) + 0.5);
        q.xy = turn(quarter * 0.25 * VA_TAU) * q.xy;
        if (mod(quarter, 4.0) > 0.5) h *= smoothstep(0.0, 0.8, gSpiral);
    }
    int beams = gAside > 0.5 ? 0 : 4;
    for (int i = 0; i < beams; i++) {
        // Too far along the hall to be the nearest thing.
        if (max(q.z - gP[i].z, gP[i + 1].z - q.z) - 2.0 * h > d) continue;
        vec3 o = q - gP[i];
        vec3 m = o * gBeam[i];
        float lo = gLo[i], hi = gHi[i], bevel = 0.30 * h;
        // The two loose ends are cut along the line of sight from the one place, so there no cut can be seen.
        vec2 end = vec2(i > 0 ? -m.x : -dot(o, gCutA), i < 3 ? m.x - gLen[i] : dot(q - gP[4], gCutB)) - vec2(lo, hi);
        if (max(max(end.x, end.y), max(abs(m.y), abs(m.z)) - h) > d) continue;
        bool first = end.x > end.y;
        float tip = max(end.x, end.y);
        bool loose = (first ? lo : hi) <= 0.0;
        vec3 w = vec3(loose ? -1.0 : tip + bevel, abs(m.yz) - h + bevel);
        float inside = min(max(w.x, max(w.y, w.z)), 0.0);
        w = max(w, 0.0);
        float box = length(w) + inside - bevel;
        if (loose) box = max(box, tip);
        if (box < d) {
            vec3 sg = vec3(first ? -1.0 : 1.0, sign(m.yz));
            vec3 n = loose && tip >= box ? vec3(sg.x, 0.0, 0.0) : normalize(w + vec3(1.0e-5)) * sg;
            bool flat_ = abs(m.y) > abs(m.z);
            float whole = gLen[i] + lo + hi, count = gMany[i];
            float x = (m.x + lo) / whole * 2.0 * count;
            float name = floor(0.5 * x);
            // No lens at the knees, where beam meets beam.
            float cell = whole / count, at = (name + 0.5) * cell;
            bool knee = at - 0.4 * cell < max(2.1 * lo, 0.2 * cell) || whole - at - 0.4 * cell < max(2.1 * hi, 0.2 * cell);
            x = mod(x, 2.0) - 1.0;
            float y = (flat_ ? m.z : m.y) / h, body = box, in_ = knee ? -1.0 : 0.0;
            // Lenses ground into each face, with a pane of enamel at the bottom.
            float open_ = knee ? 0.0 : smoothstep(3.0, 7.0, h * c / fine);
            if (open_ * gLatt > 0.02 && box < 0.4 * h) {
                vec2 g;
                float lens = (rimOf(vec2(x, y), mod(name + float(i), 2.0), g) + 0.45 * (1.0 - open_)) * h;
                float pane = max(abs(m.y), abs(m.z)) - 0.80 * h;
                float cut_ = min(-lens, pane);
                if (cut_ > body) {
                    if (pane <= -lens) {
                        n = flat_ ? vec3(0.0, sg.y, 0.0) : vec3(0.0, 0.0, sg.z);
                        in_ = 1.0;
                    } else {
                        n = -(flat_ ? vec3(g.x, 0.0, g.y) : vec3(g.x, g.y, 0.0));
                        in_ = 0.5;
                    }
                    body = cut_;
                }
            }
            if (body < d) {
                d = body;
                gN = gBeam[i] * n;
                gN.xy = gN.xy * turn(quarter * 0.25 * VA_TAU);
                gEdge = (1.0 - max(abs(y), 0.0)) * h;
                gHue = mod(float(i) + (flat_ ? 1.0 : 2.0), 3.0);
                gIn = in_;
                gUv = vec2(x, y);
                gName = mod(name * 5.0 + float(i) * 3.0, 12.0);
                gPart = 2.0;
            }
        }
    }
    gEdge *= c;
    // A hall aside leans towards the point: its measure is stretched, and so are the ways its walls face.
    gN = normalize(gN - vec3(0.0, 0.0, 2.0 * (VA_ROOM + VA_WALL) * dot(id, gN.xy)));
    float lean = 1.0 / (1.0 + 0.75 * gAside);
    // Never step far into the next hall before it is looked at.
    return min(d, min(q.z - mix(0.91, 0.985, gSpiral), max(b0, 0.0) + 0.45 * q.z)) * c * lean;
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    float live = 1.0 - neonQuiet();
    float pulse = 2.0 * k0;
    float kick = min(neonKick(), 1.0) * live;
    float snare = sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)) * live;
    float hat = sndShaped(clamp(SND_HAT_ENV, 0.0, 1.0)) * live;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2) * live;
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2) * live;
    float treb = clamp(sndLevel(SND_TREBLE_ATT), 0.0, 1.2) * live;
    float ph = clamp(SND_BAR_PHASE, 0.0, 1.0);
    float bars = SND_BAR_COUNT + mix(ph, smoothstep(0.0, 1.0, ph), 0.5);
    vec3 clock = uSoundTimeSped;
    float climb = clamp(SND_CLIMB, 0.0, 1.0);
    float drop = smoothstep(0.0, 1.0, SND_IN_DROP);
    float high = mix(0.5, clamp(SND_PITCH_HEIGHT, 0.0, 1.0), clamp(SND_PITCH_CONFIDENCE, 0.0, 1.0));

    // Three hues, one for each way a face can look, and a pale one for the edges.
    float tone = 0.26 + 0.004 * clock.y - 0.11 * SND_SECTION_GLIDE + 0.8 * (k3 - 0.5) + 0.03 * climb;
    for (int i = 0; i < VA_INKS; i++) {
        float x = float(i) / float(VA_INKS);
        float warm = smoothstep(0.36, 0.52, x) * smoothstep(0.98, 0.84, x);
        float pale = smoothstep(0.70, 0.80, x) * smoothstep(0.96, 0.84, x);
        float t1 = tone + 0.10 * sin(VA_TAU * x), t2 = tone + 0.62 + 0.9 * (x - 0.56);
        vec3 a = 0.5 + 0.5 * cos(VA_TAU * (vec3(0.0, 0.33, 0.67) + t1));
        vec3 b = 0.5 + 0.5 * cos(VA_TAU * (vec3(0.0, 0.33, 0.67) + t2));
        a = neonPal(mix(a, a * a * 1.2, 0.7), t1);
        b = neonPal(mix(b, b * b * 1.2, 0.6), t2);
        gInk[i] = mix(mix(a, b, warm), mix(b, vec3(1.0, 0.96, 0.88), 0.55), pale);
    }

    // The way: one room every two bars. We slow down at the one place, five measures before the point, then rush on.
    float road = 0.5 * bars + 0.06 * clock.x + 0.4 * climb;
    float leg = fract(road);
    gGone = 0.161 - floor(road) - leg + 0.80 * sin(VA_TAU * leg) / VA_TAU * (1.0 - 0.7 * drop);
    // How far the eye still is from the point, in the measure of the room it is in: 5 on the one place, then 1.25.
    float here = 1.25 * exp(VA_LOG4 * (1.0 - fract(0.161 - gGone + 1.0e-4)));
    float off = 1.0 - pow(abs(cos(0.5 * VA_TAU * leg)), 1.5);
    float stray = mix(0.25, 1.75, k2);

    // The triangle: a screw of beams that grows from the one place, so from there its end hides behind its beginning.
    float sigma = 1.375;
    float size = 0.67 * (1.0 + 0.3 * uFrontLayer);
    gSpiral = drop;
    vec3 tri[5];
    for (int i = 0; i < 5; i++) {
        float n = float(i) - 1.0;
        float a = VA_TAU / 3.0 * n + 0.35 * bars, m = pow(sigma, n - 1.0);
        vec3 c0 = m * vec3(size * cos(a), size * sin(a), 2.2);
        tri[i] = c0;
    }
    tri[0] = 0.5 * (tri[0] + tri[1]);
    tri[4] = 0.5 * (tri[3] + tri[4]);
    for (int i = 0; i < 5; i++) {
        vec3 t = vec3(tri[i].xy, 5.0 - tri[i].z);
        // The staircase: four beams a room, a quarter turn and a step down each.
        float n = float(i), z = 4.0 * exp(-0.25 * VA_LOG4 * n);
        float a = VA_TAU * 0.25 * n + 0.125 * VA_TAU;
        vec3 st = vec3(0.45 * z * vec2(cos(a), sin(a)), z);
        gP[i] = mix(t, st, drop);
    }
    float corner = mix(VA_TAU / 3.0, 0.25 * VA_TAU, drop);
    for (int i = 0; i < 4; i++) {
        vec3 v = gP[i + 1] - gP[i];
        gLen[i] = length(v);
        vec3 ax = v / gLen[i], nx = ax;
        nx.xy = nx.xy * turn(-corner);
        vec3 ay = normalize(nx - ax * dot(nx, ax)), az = cross(ax, ay);
        float tw = 0.785 * neonForm();
        gBeam[i] = mat3(ax, cos(tw) * ay + sin(tw) * az, cos(tw) * az - sin(tw) * ay);
    }
    vec3 sa = normalize(gP[0] - vec3(0.0, 0.0, 5.0)), sb = normalize(gP[4] - vec3(0.0, 0.0, 5.0));
    gCutA = normalize(mix(normalize(gBeam[0][0] - sa * dot(gBeam[0][0], sa)), gBeam[0][0], drop));
    gCutB = normalize(mix(normalize(gBeam[3][0] - sb * dot(gBeam[3][0], sb)), gBeam[3][0], drop));
    gThick = mix(0.155, 0.165, drop) * mix(0.45, 1.35, k4) * (1.0 + 0.10 * (bass - 0.5) * pulse);
    for (int i = 0; i < 4; i++) {
        vec2 z = vec2(gP[i].z, gP[i + 1].z);
        vec2 hs = gThick * mix((5.0 - z) * 0.45, z * 0.42, drop);
        gLo[i] = hs.x * (i > 0 ? 1.0 : drop);
        gHi[i] = hs.y * (i < 3 ? 1.0 : drop);
        gMany[i] = max(floor((gLen[i] + gLo[i] + gHi[i]) / (hs.x + hs.y) + 0.5), 1.0);
    }
    gLatt = clamp(3.4 * k1 + 0.6 * uFractal, 0.0, 2.0);
    gArch = 1.0 + 0.10 * uBackLayer;
    float levels = clamp(3.2 * k1 + 0.4 + uFractal, 0.0, 3.0);

    // The eye: exactly on the place on the bar, beside it in between.
    // Never so far aside that it would run into a beam: the triangle's opening narrows towards the place.
    float aside = mix(0.052 * stray * (5.0 - here) / here * smoothstep(1.25, 2.2, here), 0.10 * stray, drop);
    vec3 ro = vec3(vec2(sin(0.9 * bars), cos(0.9 * bars)) * aside, 1.0);
    float narrow = clamp(uSceneView.x, 0.42, 1.0);
    float lens = mix(0.27, 0.66, off) * mix(0.55, 1.5, k5) * (1.0 + 0.25 * climb);
    lens = mix(lens, 1.25 * mix(0.6, 1.4, k5), drop) * mix(1.25, 1.0, smoothstep(0.42, 1.0, narrow));
    float bend = 1.0 + 0.5 * neonFlow() * sin(3.0 * atan(uv.y, uv.x) + 0.3 * clock.y) + 0.25 * neonChaos() * sin(7.0 * length(uv) - 0.7 * clock.y);
    vec2 s2 = uv * lens * bend;
    float rr = dot(s2, s2);
    // Stereographic: the whole sphere of view laid flat; -z leads to the vanishing point.
    vec3 rd = vec3(2.0 * s2, rr - 1.0) / (1.0 + rr);
    float px = 2.0 * lens / uResolution.y * 2.0 / (1.0 + rr);
    float tip = mix(0.30 * off * sin(0.6 * bars), 1.0 * sin(0.55 * bars), drop), yaw = mix(0.35 * off * cos(0.5 * bars), 0.9 * cos(0.42 * bars), drop);
    rd.yz = turn(tip) * rd.yz;
    rd.xz = turn(yaw) * rd.xz;
    rd.xy = turn(0.35 * sin(0.4 * bars) + drop * 0.25 * bars) * rd.xy;

    float most = clamp(uSteps * 0.75, 50.0, float(VA_STEPS));
    float t = 0.02, d = 0.0, fine = 0.0;
    gAside = 0.0;
    bool found = false;
    gFull = false;
    vec3 p = ro;
    float glow = 0.0;
    for (int i = 0; i < VA_STEPS; i++) {
        if ((float(i) > most && !gFull) || t > 9.0 || gAside > 3.5) break;
        p = ro + rd * t;
        if (p.z < 0.016) break;
        fine = px * t;
        d = map(p, fine);
        if (d < 0.8 * fine + 0.0002) {
            found = true;
            if (gFull) break;
            gFull = true;
            continue;
        }
        glow += (gPart > 1.5 ? 1.0 : 0.25) * exp(-9.0 * d / gUnit / 1.5) * min(d / gUnit, 0.3);
        t += 0.95 * d;
    }

    // The hues that stay the same all over the picture.
    vec3 cool = mix(gInk[1], gInk[2], 0.3), mint = mix(gInk[3], gInk[4], 0.6), dusk = mix(gInk[5], gInk[6], 0.5);
    vec3 gold = mix(gInk[6], gInk[7], 0.24), red_ = mix(gInk[7], gInk[8], 0.7), pale = mix(gInk[9], gInk[10], 0.2);
    float point = acos(clamp(-rd.z, -1.0, 1.0));
    float hush = 0.55 + 0.45 * sin(8.0 * atan(rd.y, rd.x) + 0.4 * clock.y);
    vec3 far_ = cool * 0.06 + gold * exp(-5.0 * point) * (0.35 + 0.35 * hush) + pale * exp(-16.0 * point) * 0.9;
    // To the side the halls go on for ever: a calm glow of the vault's own hue.
    float beside = smoothstep(1.0, 3.0, length(p.xy) / max(p.z, 1.0e-3)) * (1.0 - smoothstep(0.0, 0.5, rd.z));
    vec3 day = cool * (0.20 + 0.25 * mids) + gold * 0.05;
    far_ = mix(far_, day, beside);
    vec3 col = far_;
    if (found) {
        float deep = max(p.z, 1.0e-3);
        // Light runs out of the vanishing point, a room at a time.
        float run = log(deep) + 4.5 * sqrt(max(kick, 0.0)) - 1.2;
        float hot = exp(-2.2 * run * run) * smoothstep(0.0, 0.3, kick) * pulse;
        vec3 lamp = normalize(vec3(0.5 * sin(0.4 * clock.y), 1.6 * high - 0.2, 0.75));
        float lit = 0.5 + 0.5 * dot(gN, lamp);
        float facing = clamp(-dot(gN, rd), 0.0, 1.0);
        float note = sndChroma(gName);
        note *= note * live;
        vec3 c;
        // What the polish mirrors: the point's light, and bands of the hall.
        vec3 back = reflect(rd, gN);
        float gleam = pow(max(-back.z, 0.0), 12.0) + 0.6 * pow(max(dot(back, lamp), 0.0), 24.0);
        float sky = 0.5 + 0.5 * sin(6.0 * back.y + 3.0 * back.x + 0.3 * clock.y);
        float rim = pow(1.0 - facing, 3.0);
        float clear = smoothstep(1.5, 9.0, 0.05 * gUnit / fine);
        // The inlay: large on the vaults, and close by a finer one in the enamel of the beams.
        float foot = fine / max(gEdge / max(1.0 - abs(gUv.y), 1.0e-3), 1.0e-4);
        float wide = gPart > 1.5 ? 2.6 * foot : fine * 1.9 / deep * (gHue > 0.5 ? 1.4 : 1.1) / max(facing, 0.25);
        vec4 cut_ = inlay(gPart > 1.5 ? 2.6 * gUv + 0.37 * gName : gUv, wide, levels);
        // One hue for whatever is hit.
        float hue;
        if (gPart > 1.5) hue = (gHue < 0.5 ? 0.64 : (gHue < 1.5 ? 0.54 : 0.10)) + 0.03 * sin(5.0 * log(deep) + 0.5 * clock.y);
        else hue = (gHue > 0.5 ? 0.12 : 0.02) + 0.05 * sin(1.7 * log(deep) + 0.3 * clock.y) + 0.13 * cut_.y;
        vec3 own = ink(hue);
        if (gPart > 1.5) {
            // A hue for each way a face looks: that is what makes the eye believe the triangle.
            float dark = gHue < 0.5 ? 0.85 : (gHue < 1.5 ? 0.42 : 0.75);
            vec3 body = own * (0.10 + 0.70 * dark * (0.35 + 0.65 * lit));
            vec2 out_;
            float lens = gIn < -0.5 ? 1.0 : rimOf(gUv, mod(gName, 2.0), out_);
            if (gIn > 0.75) {
                // The pane: a smaller triangle of the same kind, lit from behind.
                vec2 b = tribar(gUv + vec2(0.0, 0.03), 0.31, 0.115);
                float line = smoothstep(1.6 * foot + 0.02, 0.0, b.y) * step(-0.5, b.x);
                float fade = smoothstep(0.25, 0.06, foot);
                vec3 lightIn = gold * (0.05 + 0.08 * bass + 0.55 * note) + cool * 0.10;
                vec3 small = b.x < -0.5 ? lightIn * (1.0 + 1.6 * exp(-12.0 * b.y)) : (b.x < 0.5 ? red_ : (b.x < 1.5 ? gold : cool)) * (b.x < 0.5 ? 0.9 : (b.x < 1.5 ? 0.5 : 0.8)) * (0.6 + 0.4 * bass + 0.6 * note);
                small += pale * line * (0.35 + 0.5 * hat) * fade;
                small *= 1.0 + 0.5 * smoothstep(0.016, 0.005, foot) * (cut_.y + 0.5 * cut_.w - 0.8 * cut_.x - 0.5 * cut_.z);
                c = mix(mint * 0.12 + 0.6 * lightIn, small, fade) + gold * exp(14.0 * min(lens, 0.0)) * 0.30;
            } else {
                // Enamel, with a line of metal round every lens and along the bevels, and a stud between lens and lens.
                float wide = 1.3 * foot;
                float metal = smoothstep(0.035 + wide, 0.035 - wide, abs(lens - 0.09)) + smoothstep(0.025 + wide, 0.025 - wide, abs(abs(gUv.y) - 0.84));
                vec2 s3 = vec2(1.0 - abs(gUv.x), abs(gUv.y));
                metal += smoothstep(0.03 + wide, 0.03 - wide, abs(length(s3) - 0.16)) + smoothstep(0.03 + wide, 0.03 - wide, abs(length(s3 - vec2(0.0, 0.60)) - 0.12));
                metal = clamp(metal, 0.0, 1.0) * smoothstep(0.30, 0.08, foot) * min(gLatt, 1.0);
                // Engraved rings under the enamel, light gathering in them.
                // At the knees they are triangles in triangles.
                float way = gIn < -0.5 ? max(gUv.y, 0.8660254 * abs(gUv.x) - 0.5 * gUv.y) * 1.3 : lens + 0.70;
                float ringed = 0.5 + 0.5 * sin(34.0 * way - 1.2 * clock.x);
                ringed = mix(0.5, ringed, smoothstep(0.10, 0.02, foot) * min(gLatt, 1.0));
                float near_ = smoothstep(0.016, 0.005, foot);
                c = body * mix(0.62 + 0.62 * ringed, 0.45 + 0.35 * ringed + 0.45 * cut_.y + 0.25 * cut_.w, near_);
                c += near_ * (pale * cut_.x * 0.35 * (0.4 + 0.6 * sky) + cool * cut_.z * (0.25 + 0.4 * hat));
                c += gold * exp(-9.0 * max(lens, 0.0)) * (0.10 + 0.22 * bass) * min(gLatt, 1.0);
                c = mix(c, pale * (0.16 + 0.55 * sky) + pale * gleam, 0.85 * metal);
            }
            c += own * rim * (0.10 + 0.25 * sky) + pale * gleam * 0.55 * (gIn > 0.75 ? 0.4 : 1.0);
            float edge = exp(-gEdge / (0.10 * gUnit * gThick)) * clear;
            c += red_ * edge * (0.10 + 0.25 * k3 + 0.7 * snare * pulse);
        } else if (gPart > 0.5) {
            // Twisted cord of metal.
            float strand = abs(fract(gUv.x) - 0.5) * 2.0;
            strand = mix(0.5, strand, clear);
            c = mix(cool, gold, strand) * (0.10 + 0.45 * strand * (0.4 + 0.6 * lit)) + pale * gleam * strand * 0.6;
            c += gold * hot * strand * 0.6;
        } else {
            c = own * (0.03 + (0.14 + 0.26 * cut_.y) * lit * lit + 0.08 * sky * rim + 0.04 * facing);
            c *= 0.75 + 0.75 * cut_.w;
            // The stairs along the ledge.
            if (gIn > 0.0 && gHue < 0.5) {
                float tread = fract(gUv.x * 7.0);
                c = mix(c, dusk * (0.10 + 0.50 * mix(0.5, tread * tread, smoothstep(0.35, 0.10, 7.0 * wide)) * (0.5 + 0.5 * lit)), 0.85 * gIn);
                cut_ *= 1.0 - gIn;
            }
            c += gold * cut_.x * (0.12 + 0.18 * k3 + 0.35 * uSpawn + 0.8 * note + 0.5 * hot) * (0.6 + 0.4 * mids);
            c += mint * cut_.z * (0.10 + 0.6 * hat + 0.3 * treb);
            // Ribs.
            float rib = gEdge / (0.017 * deep);
            float line = exp(-rib * rib) * clear;
            float cord = exp(-90.0 * (rib - 1.5) * (rib - 1.5)) * clear;
            c = mix(c, gold * (0.14 + 0.50 * lit * lit + 0.6 * snare * pulse) * (0.4 + 0.8 * k3), 0.85 * line);
            c += pale * (exp(-9.0 * rib * rib) * 0.35 * clear + 0.25 * cord) * (0.5 + 0.8 * lit) + gold * exp(-0.5 * rib) * 0.05;
            c += red_ * gleam * 0.10;
            c *= 1.0 + 0.5 * drop;
        }
        c *= 1.0 + 1.6 * hot;
        c += gold * hot * 0.12;
        float fog = 1.0 - exp(-0.26 * t) * smoothstep(0.012, 0.10, deep);
        // The halls beside ours run out into light.
        c = mix(c, day, beside * (1.0 - exp(-0.4 * max(length(p.xy) / deep - 1.4, 0.0))));
        col = mix(c, far_, fog);
    }
    col += gold * glow * 0.10 * (0.6 + 0.6 * bass);
    col *= neonGlow();
    fragColor = vec4(neonFinish(col / (1.0 + 0.3 * max(col.r, max(col.g, col.b))), 1.35), 1.0);
}

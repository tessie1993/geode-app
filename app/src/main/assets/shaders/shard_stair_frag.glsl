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
//#include lib_shade

// Shard Stair: a lantern of thin curved terraces, one at every fraction and more between, lit from inside; on the drop, the
// winding stair within it.
//
// Fractal family: the devil's staircase of the circle map. Two rhythms that feel each other lock at every fraction p/q, the
// simple ones widest; so the stair has a tread at 1/2, 1/3, 2/3, 1/4 .. and between any two of them another, at the fraction whose
// top and bottom are their sums. How strongly the rhythms are coupled is how much of the slope is steps. Drawn against the
// coupling, each tread is a tongue that opens from a point (Arnold): those are the curtains in the sky and the inlay in the
// treads. A terrace p/q is a thin shell with q soft lobes, and turns by its own fraction.
//
// Music: bass - the coupling, so the whole mountain re-terraces, and the light inside breathes; kick - the light runs out from the
// core through all the terraces; snare - the terraces slip round; notes - each fraction has one and glows with it; mids - the
// light in the air; treble and hats - the rims glint; pitch - the lamp; build - finer steps every bar, and the lantern that hangs
// above comes down upon ours; drop - it opens and we fall down the winding stair within; section - the hues.
//
// Knobs: 0 PULSE how far the beat moves the steps and lights them; 1 TEXTURE a few great terraces .. steps within steps within
// steps; 2 FLOW how fast the terraces turn and the light swims; 3 TONE the hues, dark lacquer or lit shell; 4 BUILD thin rims ..
// broad terraces; 5 SPACE at the brink .. far off. Morph adds to the coupling, Warp makes the lobes, Formula curls the
// terraces up, Turbulence stirs the light, Spawn and Fractal add steps, Front layer the size, Back layer the tongues in
// the sky, Soft shadows the dark between the treads. Written from scratch.

#define SS_TAU 6.2831853
#define SS_STEPS 96
#define SS_INKS 12
#define SS_DEPTH 6
#define SS_ROUND 3.0    // so many whole numbers to a turn of the winding stair

vec3 gInk[SS_INKS];
float gK;           // the coupling, 0 a smooth slope .. 1 nothing but steps
float gDepth;       // how many times the gaps between steps are filled with steps
float gUnit;        // one whole number of the stair, in world units
float gTop;         // the number the summit stands at
float gLobes;       // how far the lobes of a terrace stand out
float gCurl;        // how much the terraces turn up toward their rims
float gSpin;        // the terraces turn, each by its fraction
float gWell;        // 0 the mountain, 1 the well
float gFall;        // how far down it we are
float gGrown;       // how far its steps have come out of the wall
float gBeyond;      // farther out than the eye goes
float gRise;        // one turn of the well, in world units
float gBore;        // its open middle
float gOuter;       // its wall
float gFlow, gStir;
float gWhole;       // how wide the whole numbers' own steps are
float gMeet;        // the height of the plane the hanging lantern mirrors the standing one in

// What the last map() found: the step's fraction p/q, how near its rim, how far out it reaches, what it is, how far from the core.
float gP, gQ, gRim, gReach, gWhat, gCore;   // what: 0 terrace, 1 the wall of the well, 2 the core, 3 a step of the well
float gAt;

mat2 turn(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0), c = max(1.0 - abs(x - 8.0 - k), 0.0);
    a.x += max(x - 11.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}

/** How much of the gap it stands in a step takes, by how deep in the tree of fractions it is. */
float share(float k, float level) { return clamp(k * (0.66 - 0.05 * level) * pow(max(k, 0.05), 1.2 * level), 0.0, 0.8); }

float sides(float q) { return q < 1.5 ? 6.0 : (q < 2.5 ? 4.0 : q); }

/** One terrace: a thin shell at height p/q, out to where its span of the stair begins; its rim thins to an edge. */
void terrace(vec3 p, float r, float th, float pq, float q, float a) {
    float n = sides(q);
    float x = th + gSpin * (mod(q, 2.0) < 0.5 ? 1.0 : -1.0) / (0.6 + 0.4 * q) + 1.3 * pq;
    float R = max((gTop - a) * gUnit, 0.02);
    R *= 1.0 + gLobes * 0.16 / sqrt(n) * cos(n * x);
    float thick = 0.050 * gUnit / (1.0 + 0.45 * q) * (0.25 + 0.75 * smoothstep(0.0, 0.5, R - r));
    vec2 e = vec2(r - R, abs(p.y - pq * gUnit) - thick);
    float d = min(max(e.x, e.y), 0.0) + length(max(e, 0.0));
    if (d < gAt) { gAt = d; gP = pq; gQ = q; gRim = -e.x; gReach = R; gWhat = 0.0; }
}

/** One step of the winding stair: a thin blade between two bearings; the lower its denominator the further it stands out. */
void blade(vec3 p, float r, float th, float pq, float q, float a, float b) {
    float arc = max(r, 0.3) * SS_TAU;
    float x = max(a - th, th - b) * arc / SS_ROUND;
    float in_ = mix(gBeyond, mix(gOuter - 0.25, gBore * 0.62, pow(q, -0.38)), gGrown) - r;
    // Its inner end is cut to a pointed arch.
    float wide = 0.5 * (b - a) * arc / SS_ROUND;
    float u = min(abs(th - 0.5 * (a + b)) / max(0.5 * (b - a), 1.0e-4), 1.6);
    float side = max(x, (in_ + wide * u * (0.45 + 0.75 * u)) * 0.55);
    float thick = 0.075 / (1.0 + 0.3 * q) * (0.3 + 0.7 * smoothstep(0.0, 0.4, -side));
    vec2 e = vec2(side, abs(p.y - pq * gRise / SS_ROUND) - thick);
    float d = min(max(e.x, e.y), 0.0) + length(max(e, 0.0));
    if (d < gAt) { gAt = d; gP = pq; gQ = q; gRim = -side; gReach = gOuter; gWhat = 3.0; }
}

/** All the steps near p: one at every fraction p/q, and between any two of them more. */
void stair(vec3 p, bool well) {
    float r = length(p.xz);
    float th = atan(p.z, p.x);
    float across, up;
    if (!well) {
        if (p.y > gMeet) th = 1.0 - th;
        p.y = gMeet - abs(p.y - gMeet);
        // The terraces are curved, all together, so that none meets another.
        float w = r / gUnit;
        p.y -= gCurl * gUnit * (0.16 * w * w / (1.0 + 0.3 * w) - 0.10 + 0.045 * w * sin(3.0 * th + gSpin));
        across = gTop - w;
        up = min(p.y / gUnit, gTop - 0.02);
        gCore = r - gUnit * (0.05 + 0.34 * max(gTop - up, 0.0) / (1.0 + 0.25 * max(gTop - up, 0.0)));
        if (gCore * 0.8 < gAt) { gAt = gCore * 0.8; gWhat = 2.0; gRim = 1.0; gQ = 1.0; gP = up; }
        // On the slope the two agree; above it the one counts, under the terraces the other.
        across = min(across, up + 1.0);
    } else {
        p.y -= gCurl * 0.10 * (r - gBore) * (r - gBore) / gOuter;
        th /= SS_TAU;
        th += floor(p.y / gRise - th + 0.5);
        th *= SS_ROUND;
        across = th;
        up = across;
    }
    float n = floor(min(up, gTop + 100.0 * float(well)));
    float w0 = 0.5 * share(gK, 0.0) * gWhole;
    if (well) { blade(p, r, th, n, 1.0, n - w0, n + w0); blade(p, r, th, n + 1.0, 1.0, n + 1.0 - w0, n + 1.0 + w0); }
    else { terrace(p, r, th, n, 1.0, n - w0); if (n + 1.0 < gTop) terrace(p, r, th, n + 1.0, 1.0, n + 1.0 - w0); }
    // Down the tree of fractions, toward the one we are at.
    vec2 lo = vec2(n, 1.0), hi = vec2(n + 1.0, 1.0);
    float a = n + w0, b = n + 1.0 - w0;
    for (int i = 0; i < SS_DEPTH; i++) {
        float on = clamp(gDepth - float(i), 0.0, 1.0);
        if (on <= 0.0) break;
        vec2 m = lo + hi;
        float pq = m.x / m.y;
        float half_ = 0.5 * (b - a) * share(gK, float(i));
        float c = 0.5 * (a + b);
        // A new step grows out of the core.
        if (well) blade(p, r, th, pq, m.y, c - half_ * on, c + half_ * on);
        else if (pq < gTop) terrace(p, r, th, pq, m.y, mix(mix(c, gTop, 0.5), c - half_, on));
        if (well ? across < c : up < pq) { hi = m; b = c - half_; }
        else { lo = m; a = c + half_; }
    }
}

float map(vec3 p) {
    float r = length(p.xz);
    gAt = 1.0e3;
    gRim = 1.0;
    // The lantern opens from its middle while the steps of the well come out of its wall.
    if (gWell < 0.6) {
        stair(p, false);
        float open_ = 4.2 * smoothstep(0.0, 0.32, gWell) - r;
        gAt = max(gAt + 2.0 * gWell * gWell, open_);
    }
    if (gWell > 0.0) {
        float before = gAt;
        stair(p + vec3(0.0, gFall, 0.0), true);
        float wall = gOuter + 9.0 * (1.0 - gGrown) - r;
        if (wall < gAt) { gAt = wall; gWhat = 1.0; gRim = 1.0; }
        // Another turn of the stair may be nearer than what we looked at.
        gAt = min(gAt, 0.30 * gRise);
    }
    return gAt * 0.72;
}

/** The tongues: at each fraction p/q a wedge of light, that opens as the coupling k grows. x how near a brim, y its q, z within. */
vec3 tongues(float x, float k) {
    float n = floor(x + 0.5);
    float w0 = 0.5 * share(k, 0.0) * gWhole;
    float near_ = abs(abs(x - n) - w0);
    if (abs(x - n) < w0) return vec3(near_, 1.0, 1.0);
    n = floor(x);
    vec2 lo = vec2(n, 1.0), hi = vec2(n + 1.0, 1.0);
    float a = n + w0, b = n + 1.0 - w0;
    float q = 1.0;
    for (int i = 0; i < 5; i++) {
        vec2 m = lo + hi;
        float half_ = 0.5 * (b - a) * share(k, float(i));
        float c = 0.5 * (a + b);
        float e = abs(x - c) - half_;
        near_ = min(near_, abs(e));
        if (e < 0.0) return vec3(near_, m.y, 1.0);
        if (x < c) { hi = m; b = c - half_; } else { lo = m; a = c + half_; }
        q = m.y;
    }
    return vec3(near_, q, 0.0);
}

vec3 flow(vec3 d) {
    vec3 w = d * 1.5;
    for (int i = 0; i < 3; i++) w += gStir * sin(w.yzx * (1.3 + 0.5 * float(i)) + vec3(0.0, 2.1, 4.2) + gFlow * (i == 1 ? -1.0 : 1.0));
    float v = 0.33 * (w.x + w.y - 0.8 * w.z);
    float m = 0.5 + 0.5 * sin(2.7 * w.y + 1.9 * w.x);
    return vec3(v, m * m, w.z);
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
    float bars = SND_BAR_COUNT + smoothstep(0.0, 1.0, clamp(SND_BAR_PHASE, 0.0, 1.0));
    vec3 clock = uSoundTimeSped;
    float climb = SND_CLIMB;
    float drop = SND_IN_DROP;
    float glide = SND_SECTION_GLIDE;

    // Warm shell and lamplight against a cool dusk: neighbours in hue, and one far off for the air.
    float tone = 0.89 + 0.006 * clock.y + 0.21 * glide + 0.6 * (k3 - 0.5) - 0.03 * climb;
    for (int i = 0; i < SS_INKS; i++) {
        float x = float(i) / float(SS_INKS);
        float t = tone + 0.09 * sin(SS_TAU * x) + 0.42 * smoothstep(0.32, 0.45, x) * smoothstep(0.75, 0.62, x);
        vec3 c = 0.5 + 0.5 * cos(SS_TAU * (vec3(0.0, 0.34, 0.65) + t));
        c = mix(c, vec3(dot(c, vec3(0.33))), 0.16);
        gInk[i] = neonPal(mix(c, c * c * 1.3, 0.6), t);
    }

    gK = clamp(mix(0.66 + 0.24 * sin(0.8 * bars + 0.4), 0.66 + 0.12 * sin(1.6 * bars), drop) + 0.04 * climb + 0.14 * (bass - 0.5) * pulse + 0.7 * (k4 - 0.5) + 0.2 * neonForm(), 0.12, 0.99);
    gDepth = clamp(3.0 + 0.55 * climb + 3.0 * (k1 - 0.5) + 1.2 * drop + uFractal + uSpawn, 1.0, 6.0);
    gUnit = 1.9 * (1.0 + 0.2 * uFrontLayer);
    gTop = 1.62 + 0.42 * sin(0.5 * bars);
    gWhole = mix(0.55, 0.34, drop);
    gLobes = clamp(0.75 + 0.5 * sin(0.6 * bars + 1.0) + 0.5 * neonFlow(), 0.0, 1.4);
    gCurl = 0.9 + 1.2 * drop + 0.5 * sin(0.7 * bars + 2.0) + 0.8 * clamp(uFormula, 0.0, 1.0);
    gSpin = 0.30 * clock.y + 1.6 * (k2 - 0.5) * sin(0.6 * bars) + 0.5 * snare * pulse;
    gWell = smoothstep(0.0, 1.0, drop);
    gGrown = smoothstep(0.02, 0.65, gWell);
    gRise = 2.9;
    gBore = 1.5;
    gMeet = (gTop + 0.30 - 0.17 * climb + 0.20 * sin(0.7 * bars)) * gUnit;
    gOuter = 4.4;
    gFlow = 0.35 * clock.y + 0.12 * clock.x;
    gStir = 0.30 + 0.55 * k2 + 0.12 * mids + 0.3 * neonChaos();

    float narrow = clamp(uSceneView.x, 0.42, 1.0);
    float way = 0.30 * clock.x + 0.5 * bars;
    float lift = 0.30 + 0.32 * sin(1.3 * bars + 0.5);
    // As the hanging lantern comes down the eye stays under its slope.
    lift = mix(lift, 0.06 + 0.14 * sin(1.3 * bars + 0.5), smoothstep(0.8, 2.4, climb));
    float dist = mix(2.8, 6.8, k5) * mix(1.3, 1.0, smoothstep(0.42, 1.0, narrow)) * (1.0 + 0.15 * sin(0.7 * bars)) * (1.0 - 0.25 * uCamDolly);
    gBeyond = max(gOuter, dist) + 0.4;
    vec3 ta = vec3(0.0, (gTop - 0.80 + 0.22 * sin(0.8 * bars) + 0.10 * climb) * gUnit, 0.0);
    vec3 ro = ta + dist * vec3(cos(way) * cos(lift), sin(lift), sin(way) * cos(lift));
    // In the well we go down its middle, looking down.
    gFall = -1.3 * clock.x - 1.1 * bars;
    vec3 roW = vec3(0.30 * cos(way), 0.0, 0.30 * sin(way));
    vec3 taW = roW + vec3(0.75 * cos(way * 1.3), -1.0, 0.75 * sin(way * 1.3));
    ro = mix(ro, roW, gWell);
    ta = mix(ta, taW, gWell);
    vec3 fw = normalize(ta - ro);
    float roll = 0.3 * sin(0.45 * bars);
    vec3 rt = normalize(cross(mix(vec3(sin(roll), cos(roll), 0.0), vec3(cos(way), 0.2, sin(way)), gWell), fw));
    vec3 up = cross(fw, rt);
    vec3 rd = normalize(mat3(rt, up, fw) * (uCamBasis * vec3(uv, uCamFocal * mix(1.0, 0.7, drop))));
    float gPx = 2.0 / (uResolution.y * uCamFocal);
    float high = mix(0.5, clamp(SND_PITCH_HEIGHT, 0.0, 1.0), clamp(SND_PITCH_CONFIDENCE, 0.0, 1.0));

    float t = 0.02, reach = 24.0, used = 0.0;
    float most = clamp(uSteps * 0.95, 32.0, float(SS_STEPS));
    vec3 at = vec3(0.0), n = vec3(0.0);
    vec4 what = vec4(0.0), more = vec4(0.0);
    int tap = 0;
    bool met = false;
    float halo = 0.0;
    for (int i = 0; i < SS_STEPS + 4; i++) {
        vec3 tet = 0.5773 * (2.0 * vec3(float(((tap + 3) >> 1) & 1), float((tap >> 1) & 1), float(tap & 1)) - 1.0);
        vec3 p = met ? at + tet * (0.6 * gPx * t + 0.0008) : ro + rd * t;
        float d = map(p);
        if (!met) {
            if (d < (used > most ? 0.02 : 0.4 * gPx) * t) {
                met = true;
                at = p;
                what = vec4(gP, gQ, gRim, gReach);
                more = vec4(gWhat, gCore, 0.0, 0.0);
                continue;
            }
            // The air round the core is lit.
            if (gWell < 0.6) halo += min(d, 0.4) * exp(-3.2 * max(gCore, 0.0));
            t += d;
            used += 1.0;
            if (t > reach || used > most + 1.0) break;
        } else {
            n += tet * d;
            if (++tap > 3) break;
        }
    }
    if (met) n = normalize(n + 1.0e-9);
    vec3 look = met ? reflect(rd, n) : rd;
    vec3 f = flow(look);
    float px = gPx * t;
    float r = length(at.xz);
    float ring_ = angleOf(at.xz) / SS_TAU;
    float deep = at.y + (gWell > 0.5 ? gFall : 0.0);
    bool flat_ = met && abs(n.y) > 0.45;
    // The tongues of light: curtains in the sky, inlay in the terraces, slits in the core and in the wall of the well.
    vec2 q = vec2(atan(look.z, look.x) / SS_TAU * 2.0 + 0.05 * clock.y, clamp(1.05 + 0.4 * uBackLayer - 0.9 * abs(look.y) + 0.10 * f.y, 0.0, 1.0));
    float fine = 0.004;
    if (met) {
        if (more.x > 0.5 && more.x < 1.5) { q = vec2(ring_ * 3.0 + 0.35 * deep, 0.55 + 0.40 * sin(deep * 1.1 + SS_TAU * ring_)); fine = 0.7 * px; }
        else if (more.x > 1.5 && more.x < 2.5) { q = vec2(ring_ * 6.0 + 0.4 * at.y, 0.80); fine = 2.0 * px; }
        else {
            float many = max(sides(what.y), 3.0) * (more.x > 2.5 ? 2.0 : 1.0) + 6.0 * step(2.5, more.x);
            q = vec2(ring_ * many + 0.06 * clock.y, clamp(1.0 - 1.1 * max(what.z, 0.0) / gUnit, 0.05, 1.0));
            fine = 1.5 * px * many / (SS_TAU * max(r, 0.1));
        }
    }
    vec3 g = tongues(q.x, q.y * min(gK * 1.1, 0.98));
    float edge = smoothstep(2.5 * fine + 0.004, 0.3 * fine, g.x) * smoothstep(0.10, 0.02, fine);
    float contour = abs(fract(4.0 * f.x + 0.3 * f.z) - 0.5) * 2.0;
    vec3 dusk = ink(0.52 + 0.10 * f.x) * (0.03 + 0.22 * f.y * f.y) * (0.5 + 0.5 * contour) + ink(0.10 * f.x) * smoothstep(0.93, 0.995, contour) * (0.05 + 0.22 * f.y);
    float run = 0.0, hot = 0.0;
    float amber = 0.55 + 0.55 * bass + 0.25 * mids;
    vec3 lampHue = mix(ink(0.97), vec3(1.0, 0.86, 0.62), 0.45);
    vec3 col = dusk + ink(0.50 + 0.03 * g.y) * (g.z * (0.05 + 0.20 * f.y) * (0.25 + 0.9 * exp(-22.0 * g.x)) + 0.25 * edge) * (1.0 - 0.5 * drop);
    if (met) {
        float ndv = clamp(-dot(n, rd), 0.0, 1.0);
        float fr = 0.05 + 0.95 * pow(1.0 - ndv, 4.0);
        vec3 lamp = normalize(vec3(0.7 * sin(0.4 * bars), 0.6 + high, 0.6));
        float key = 0.5 + 0.5 * dot(n, lamp);
        float hue = 0.03 * what.y + (more.x > 2.5 ? 0.16 : 0.05) * fract(what.x * 5.0) + shadeEscape(0.06 * what.y);
        float note = sndChroma(mod(floor(what.x * 12.0 + 0.5), 12.0));
        note *= note * live;
        vec3 body = ink(hue);
        bool wall = more.x > 0.5 && more.x < 1.5;
        bool core = more.x > 1.5 && more.x < 2.5;
        bool step_ = more.x > 2.5;
        run = (wall || step_ ? abs(at.y) * 0.35 + 0.3 * r : 0.8 * max(more.y, 0.0)) - 3.4 * (1.0 - sqrt(kick)) + 0.2;
        hot = exp(-5.0 * run * run) * smoothstep(0.0, 0.35, kick) * pulse;
        // Lamplight: from the core outward between the terraces, or from far down the well.
        float spill = step_ ? 0.80 * exp(-0.10 * t) * smoothstep(gOuter * 0.85, 0.5, r) + 0.30 * smoothstep(-2.0, -14.0, at.y) : exp(-1.25 * max(more.y, 0.0));
        if (wall) {
            col = dusk * 0.5 + ink(0.50 + 0.03 * g.y) * (g.z * 0.10 + 0.55 * edge * (0.6 + 0.6 * hot)) + lampHue * (0.35 * smoothstep(-1.0, -16.0, at.y));
        } else if (core) {
            col = lampHue * (0.35 + 0.5 * amber + 0.8 * hot) * (0.25 + 0.75 * ndv) * (0.55 + 0.45 * g.z) + ink(0.05) * edge * 0.4;
        } else {
            // A shell: dark lacquer above, with its star inlaid, and lit through where it is thin.
            float thin = exp(-3.5 * max(what.z, 0.0));
            col = body * (0.02 + 0.08 * k3 + 0.17 * key * key * key) + dusk * fr * mix(2.2, 1.0, k3);
            col += lampHue * body * spill * spill * amber * (0.55 + 0.75 * step(n.y, 0.0)) + body * thin * (0.14 + 0.36 * spill);
            if (flat_) {
                col += ink(0.50 + 0.03 * g.y) * (g.z * 0.05 + 0.20 * edge) * (0.5 + 1.2 * note);
                float rings = abs(fract(6.0 * sqrt(max(what.z, 0.0) / gUnit) - 0.0) - 0.5) / 6.0 * 2.0 * sqrt(max(what.z, 0.001) * gUnit);
                col += ink(hue + 0.06) * smoothstep(1.8 * px + 0.003, 0.4 * px, rings) * (0.22 + 0.7 * note + 0.8 * hot) * smoothstep(0.02, 0.10, what.z);
            }
            col += lampHue * hot * 0.40;
            float shade = smoothstep(0.0, step_ ? 0.35 : 0.9, what.z) * (1.0 - min(spill, 1.0));
            col *= 1.0 - 0.65 * clamp(uShadow, 0.0, 1.0) * shade * (1.0 - 0.6 * key);
            float rim = smoothstep(2.6 * px + 0.012, 0.8 * px, what.z);
            col += mix(ink(hue + 0.02), vec3(1.0, 0.92, 0.78), 0.45) * rim * (0.60 + 0.25 * treb + 0.6 * hat + 1.4 * hot) / (1.0 + 0.06 * what.y);
        }
        col = mix(dusk * 0.35 + lampHue * 0.20 * drop * smoothstep(0.3, 1.0, -rd.y), col, exp(-mix(0.006, 0.007, drop) * t * t));
    } else {
        col = mix(col, lampHue * (0.16 + 0.95 * exp(-130.0 * (1.0 + rd.y))) * (0.8 + 0.4 * f.y) * (0.6 + 0.5 * amber), drop * smoothstep(0.5, 1.0, -rd.y));
    }
    col += lampHue * halo * 0.16 * amber;
    col *= neonGlow();
    fragColor = vec4(neonFinish(col / (1.0 + 0.3 * max(col.r, max(col.g, col.b))), 1.35), 1.0);
}

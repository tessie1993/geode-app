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

// Lucid Mirror: you stand between three mirrors that meet in a point, and what grows in that point becomes a whole world.
//
// Fractal family: the spherical triangle groups of the solids, by real reflection, and the hyperbolic gasket they turn into.
//
// Three mirrors lean on each other at a half, a third and a p-th of a half turn. At p = 3, 4 and 5 their images close up
// without a seam into a ball of 24, 48 or 120 rooms: tetrahedron, octahedron, icosahedron. Nothing is folded by a formula:
// the light runs from mirror to mirror (at most MI_BOUNCES times), so between those numbers the images split and heal at
// their seams as in a kaleidoscope that is being turned. Then the mirrors themselves may bulge: every image holds smaller images,
// and the ball breaks up into a froth of worlds, each with all the others in it.
// In the corner grows one unfinished thing (miMap), a knot of petals on one side only. The mirrors complete it.
//
// ---- audio ------------------------------------------------------------------
//
//   bass       the bloom in the corner swells
//   kick       a ring runs outward along the mirrors, and out from the bloom's middle
//   snare      one mirror is knocked and swings back: every seam opens for a moment
//   mids       turn the petals in the bloom
//   notes      light the medallions that are set in the mirrors
//   hats       the edges where two mirrors meet, which the treble keeps alight
//   pitch      the height of the light
//   build      with every bar the mirrors close: tetrahedron, octahedron, icosahedron
//   drop       the mirrors bulge into balls and the one world is a froth of worlds
//   section    where between the mirrors we stand, another key of colour
//
// ---- the six knobs ----------------------------------------------------------
//
//   PULSE    Swing        how far the music pushes bloom and mirrors
//   TEXTURE  Ornament     bare glass .. mirrors set with medallions within medallions
//   FLOW     Winding      petals straight .. wound into a spiral
//   TONE     Tint         turns the hues
//   BUILD    Bloom        a smooth round bud .. a burst of long petals
//   SPACE    Bulge        close in among the petals .. flat mirrors .. mirrors swollen to balls
//
// Morph and Turbulence loosen the petals, Warp bends the light outside, Fractal adds ridges, Spawn a second ring of petals,
// Front layer enlarges the bloom, Back layer opens the light outside.
//
// Written from scratch from the geometry of mirrors; no code was taken from any published shader.

#define MI_TAU 6.2831853
#define MI_BOUNCES 13
#define MI_STEPS 104

vec3 gInk[12];
vec3 gLean[3];    // the three mirrors, by the way they face
float gBulge;
vec3 gGrow_;      // where in the corner the petals point
vec3 gAlso;
vec3 gSide;       // and which way their blades lie
float gSize;
float gLong;
float gWind;
float gRidge;
float gTwin;
float gLoose;
float gTime;
float gRing;
float gRingK;
float gHigh;      // what miMap() met: how far out along a petal
float gVein;      // and how far to its side

vec3 miInk(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    vec3 x = vec3(0.0, 4.0, 8.0) - fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x.x + k), 0.0), b = max(1.0 - abs(x.y + k), 0.0), c = max(1.0 - abs(x.z + k), 0.0);
    a.x += max(-x.z - 3.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}

float miMap(vec3 p) {
    float r = max(length(p), 1e-3);
    // Wound about the line it grows along, the further out the more.
    float a = gWind * (r - 0.6);
    float c = cos(a), s = sin(a);
    p = p * c + cross(gGrow_, p) * s + gGrow_ * dot(gGrow_, p) * (1.0 - c);
    vec3 d = p / r;
    float one = 1.0 - dot(d, gGrow_);
    float two = 1.0 - dot(d, gAlso);
    float ring = gRingK * exp(-22.0 * (r - gRing) * (r - gRing));
    float rib = sin(46.0 * sqrt(one + 0.002) - 3.0 * r - gTime) * 0.5 + 0.5 * sin(63.0 * sqrt(two + 0.002) + 0.7 * gTime);
    // Let loose, it is a berry, knobbed all over alike.
    if (gLoose > 0.0) {
        vec3 g = sin(23.0 * d + vec3(0.0, 1.0, 2.0) + 0.5 * gTime);
        rib = mix(rib, 1.6 * g.x * g.y + 1.6 * g.y * g.z, gLoose);
    }
    float base = gSize * (0.62 + 0.4 * gRidge * rib + 0.10 * ring);
    float best = (r - base) * 0.70;
    gHigh = 0.0;
    gVein = 0.0;
    if (gLong < 0.02) return best;
    // Two blades, broad one way and thin the other, that narrow to a point.
    vec2 b1 = vec2(dot(d, gSide), dot(cross(d, gGrow_), gSide));
    vec3 other = cross(gAlso, gSide);
    vec2 b2 = vec2(dot(d, other), dot(d, gSide) - dot(gAlso, gSide));
    for (int i = 0; i < 2; i++) {
        vec2 b = i == 0 ? b1 : b2;
        vec2 k = i == 0 ? vec2(2.3, 5.5) : vec2(3.0, 7.0);
        float tall = gSize * gLong * (i == 0 ? 1.0 : gTwin);
        float up = max((r - base) / tall, 0.0);
        float l = length(b * k);
        // A furrow down the middle and ribs across, so that it is a leaf and not a stick.
        float narrow = 1.0 - pow(up, 0.71) + 0.5 * gRidge * rib;
        float slope = max(length(b * k * k) / max(l, 1e-3), 1.0);
        float h = (l - narrow) * r / slope;
        // The blade stands only on its own side of the middle.
        h = max(h, (i == 0 ? one : two) * r - 0.75 * r);
        h *= 0.72;
        if (h < best) { best = h; gHigh = up; gVein = b.x * k.x / max(narrow, 0.15); }
    }
    return best;
}

/** The light outside the mirrors, by direction: one field folded through itself, drawn in contours. */
vec3 miSky(vec3 d, float rough, float shift) {
    vec3 w = d * 2.2 * (1.0 - 0.3 * uBackLayer);
    float k = 0.55 + 0.5 * neonFlow();
    w += k * sin(w.yzx * 1.6 + vec3(0.0, 2.0, 4.0) + 0.21 * gTime);
    w += k * 0.7 * sin(w.zxy * 2.3 + vec3(1.0, 5.0, 3.0) - 0.17 * gTime);
    float v = w.x + 0.8 * w.y - 0.7 * w.z;
    float u = w.y - 0.6 * w.x;
    float e = abs(fract(v) - 0.5) * 2.0;
    float px = clamp(fwidth(v) * 2.2, 0.03, 1.0);
    vec3 c = miInk(shift + 0.50 + 0.07 * v + 0.05 * u) * (0.012 + 0.17 * e * e);
    if (rough > 0.5) return c;
    float fine = abs(fract(4.0 * v + 1.5 * sin(3.0 * u)) - 0.5) * 2.0;
    c *= 0.55 + 0.45 * mix(fine, 0.5, smoothstep(0.10, 0.4, px));
    c += miInk(shift + 0.12 + 0.05 * u) * smoothstep(1.0 - px - 0.05, 1.0, e) * 0.40 * smoothstep(1.0, 0.3, px);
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
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2);
    float treble = clamp(sndLevel(SND_TREBLE_ATT), 0.0, 1.2) * live;
    vec3 clock = uSoundTimeSped;
    float into = smoothstep(0.0, 1.0, clamp(SND_BAR_PHASE, 0.0, 1.0));
    float barsIn = mod(SND_BAR_COUNT, 600.0) + into;
    float climb = SND_CLIMB;
    float drop = smoothstep(0.0, 1.0, SND_IN_DROP);
    float sect = SND_SECTION_GLIDE;
    float pulse = 2.0 * k0;
    gTime = clock.x + 0.5 * clock.y;

    float tone = 0.70 * (k3 - 0.5) + 0.40 + 0.19 * sect + 0.055 * climb + 0.24 * drop + 0.006 * clock.y;
    for (int i = 0; i < 12; i++) {
        float x = float(i) / 12.0;
        float t = tone + 0.14 * sin(MI_TAU * x) + 0.45 * smoothstep(0.30, 0.45, x) * smoothstep(0.85, 0.68, x);
        vec3 c = 0.5 + 0.5 * cos(MI_TAU * (vec3(0.0, 0.32, 0.65) + t));
        gInk[i] = neonPal(mix(c, c * c * 1.35, 0.65), t);
    }

    // How the mirrors lean: 3, 4, 5, resting on each and gliding between.
    float rung = 1.5 + 0.9 * sin(MI_TAU * 47.0 / 600.0 * barsIn + 0.2);
    rung = mix(rung, min(climb, 2.0), smoothstep(0.0, 1.0, climb));
    rung = mix(rung, 2.0, drop);
    float p = 3.0 + floor(rung) + smoothstep(0.0, 1.0, fract(rung));
    float q = cos(0.5 * MI_TAU / p);
    float knock = 0.03 * pulse * snare;
    gLean[0] = vec3(1.0, 0.0, 0.0);
    gLean[1] = vec3(0.0, 1.0, 0.0);
    gLean[2] = normalize(vec3(-0.5 + knock, -q, sqrt(max(0.75 - q * q, 0.01))));
    gBulge = 1.1 * max(k5 - 0.5, 0.0) + (1.0 + 0.35 * sin(0.37 * clock.y)) * drop;
    gBulge = clamp(gBulge, -0.40, 1.6);
    vec3 corner0 = normalize(cross(gLean[1], gLean[2]));
    vec3 corner1 = normalize(cross(gLean[2], gLean[0]));
    vec3 corner2 = vec3(0.0, 0.0, 1.0);

    float loose = 0.3 * neonForm() + 0.3 * neonChaos();
    vec3 way = vec3(1.0) + (0.85 + loose) * sin(vec3(0.31, 0.23, 0.27) * gTime + vec3(0.0, 2.1, 4.2));
    gGrow_ = normalize(way.x * corner0 + way.y * corner1 + way.z * corner2);
    way = vec3(1.0) + (0.85 + loose) * sin(vec3(0.21, 0.29, 0.25) * gTime + vec3(3.0, 5.1, 1.2));
    gAlso = normalize(way.x * corner0 + way.y * corner1 + way.z * corner2);
    // Let loose, the petals stand exactly where the mirrors meet, and close into stars.
    gGrow_ = normalize(mix(gGrow_, corner0 + 0.10 * corner2, 0.96 * drop));
    gAlso = normalize(mix(gAlso, corner1, 0.96 * drop));
    gSide = normalize(cross(gGrow_, vec3(sin(0.23 * gTime), cos(0.23 * gTime), 0.4)));
    gSize = (1.0 + 0.3 * uFrontLayer) * (1.05 + 0.34 * pulse * (bass - 0.2)) * mix(1.0, mix(0.55, 0.95, k4), drop);
    gLong = (mix(0.08, 1.40, k4) + 0.18 * sin(0.4 * gTime)) * (1.0 - drop);
    gLoose = drop;
    gTwin = 0.55 + 0.45 * uSpawn;
    gWind = 5.0 * (k2 - 0.5) + 0.4 + 0.8 * k2 * sin(0.37 * gTime) + 0.8 * k2 * pulse * (mids - 0.4);
    gRidge = 0.035 + 0.05 * k1 + 0.03 * uFractal;
    gRing = 4.5 * (1.0 - kick);
    gRingK = pulse * smoothstep(0.02, 0.35, kick);

    // Where we stand between them.
    float walk = MI_TAU * 83.0 / 600.0 * barsIn + 1.9 * sect;
    way = vec3(1.0) + mix(0.80, 0.45, drop) * vec3(sin(walk), sin(walk + 2.0944), sin(walk + 4.1888));
    vec3 stand = normalize(way.x * corner0 + way.y * corner1 + way.z * corner2);
    float dist = 3.0 + 0.55 * sin(0.47 * clock.x + 1.0) - 0.04 * min(climb, 5.0);
    dist = mix(dist, 1.9 + 0.35 * sin(0.45 * clock.y), drop) * (1.0 - 0.25 * uCamDolly) * mix(0.62, 1.0, min(2.0 * k5, 1.0));
    vec3 ro = stand * dist;
    vec3 fw = -stand;
    vec3 rt = normalize(cross(vec3(0.3, 1.0, 0.2), fw));
    vec3 up = cross(fw, rt);
    float bank = 0.19 * gTime + 0.2 * uCamPos.x;
    vec3 r2 = cos(bank) * rt + sin(bank) * up;
    up = cross(fw, r2);
    float narrow = clamp(uSceneView.x, 0.42, 1.0);
    float focal = uCamFocal * mix(0.92, 0.72, drop) * mix(0.72, 1.0, narrow);
    vec3 rd = normalize(mat3(r2, up, fw) * (uCamBasis * vec3(uv, focal)));
    float px = 1.3 / (uResolution.y * max(focal, 0.2));
    float high = mix(0.5, clamp(SND_PITCH_HEIGHT, 0.0, 1.0), clamp(SND_PITCH_CONFIDENCE, 0.0, 1.0));

    float reach = gSize * (0.80 + 1.12 * gLong + 0.3 * pulse * kick) + 0.05;
    vec3 x = ro, d = rd;
    float t = 0.0, end = 0.0, out_ = 0.0, gone = 0.0, bounce = 0.0;
    int which = -1;
    bool fresh = true, hit = false;
    float glow = 0.0;
    float high_ = 0.0;
    vec3 col = vec3(0.0);
    float through = 1.0;
    int most = int(clamp(uSteps * 0.94, 44.0, float(MI_STEPS)));
    for (int i = min(int(uLife), 0); i < MI_STEPS; i++) {
        // Out of steps along an edge: it is the edge.
        if (i >= most) { hit = t < out_; high_ = gHigh; break; }
        if (fresh) {
            // The next mirror on the way.
            fresh = false;
            end = 1e3;
            which = -1;
            for (int j = 0; j < 3; j++) {
                float A = gBulge * 0.5, B = dot(gLean[j], d) + gBulge * dot(x, d), C = max(dot(gLean[j], x) + A * dot(x, x), 0.0);
                float D = B * B - 4.0 * A * C;
                if (D < 0.0) continue;
                float den = sqrt(D) - B;
                if (den < 1e-4) continue;
                float h = 2.0 * C / den;
                if (h < end) { end = h; which = j; }
            }
            float b = dot(x, d), c = dot(x, x) - reach * reach;
            float D = b * b - c;
            t = end;
            out_ = -1.0;
            if (D > 0.0 && sqrt(D) - b > 0.0) {
                t = max(-b - sqrt(D), 0.0);
                out_ = min(end, sqrt(D) - b);
            }
        }
        if (t < out_) {
            float h = miMap(x + d * t);
            glow += through * 0.006 / (0.02 + h);
            if (h < px * (gone + t)) { hit = true; high_ = gHigh; break; }
            t += h;
            continue;
        }
        if (which < 0) {
            // Out in the open: or, once the mirrors have swollen, on to a great ball round it all that throws the light back.
            if (drop < 0.02 || bounce > float(MI_BOUNCES)) break;
            float b = dot(x, d);
            float far = sqrt(max(b * b - dot(x, x) + 14.0, 0.0)) - b;
            x += d * far;
            gone += far;
            vec3 w = x * 0.9 + 0.5 * sin(1.7 * x.yzx + 0.3 * gTime);
            float v = 1.4 * (w.x + w.y - w.z);
            float e = abs(fract(v) - 0.5) * 2.0;
            float wide = clamp(px * gone * 3.0, 0.03, 0.6);
            col += through * (miInk(0.52 + 0.055 * bounce + 0.06 * v) * (0.008 + 0.075 * e * e)
                 + miInk(0.16 + 0.055 * bounce) * smoothstep(0.93 - wide, 1.0, e) * 0.16) * drop;
            through *= 0.72 * drop;
            d = reflect(d, x / 3.742);
            bounce += 1.0;
            fresh = true;
            continue;
        }
        x += d * end;
        gone += end;
        vec3 n = normalize((which == 0 ? gLean[0] : which == 1 ? gLean[1] : gLean[2]) + gBulge * x);
        // What is set in the glass: a chain of medallions from the corner out, each holding smaller ones, and the leads.
        vec3 f = vec3(dot(gLean[0], x), dot(gLean[1], x), dot(gLean[2], x)) + 0.5 * gBulge * dot(x, x);
        vec2 e = max(which == 0 ? f.yz : which == 1 ? f.zx : f.xy, 0.0);
        float r = max(length(x), 1e-3);
        e /= r;
        float wide = px * gone / r / max(abs(dot(n, d)), 0.12);
        float edge = min(e.x, e.y);
        float lead = 0.012 / (1.0 + 0.35 * r * r) + 0.6 * wide;
        float shift = 0.055 * bounce;
        float ring = gRingK * exp(-6.0 * (r - gRing) * (r - gRing));
        col += through * miInk(0.14 + shift + 0.10 * log2(r)) * (smoothstep(lead, 0.3 * lead, edge) + 0.05 * exp(-edge * 26.0)) * smoothstep(0.30, 0.05, wide) * (0.35 + 0.35 * treble + 0.7 * hat + 1.2 * ring) * exp(-0.10 * bounce);
        float across = e.x / max(e.x + e.y, 1e-4) - 0.5;
        float span = (e.x + e.y);
        float along = log(r) / max(span, 0.12) - 0.22 * clock.y;
        vec2 cell = vec2(fract(along) - 0.5, across);
        float name = floor(along);
        float set = 0.0, tone_ = 0.0;
        float scale = 1.0;
        for (int j = 0; j < 3; j++) {
            float l = length(cell);
            float w = 0.035 + 0.8 * wide / max(span, 0.12) * scale;
            set = max(set, smoothstep(w, 0.3 * w, abs(l - 0.40)) * smoothstep(0.5, 0.15, w));
            if (l > 0.38) break;
            // Seven smaller ones in the round.
            float a = floor(atan(cell.y, cell.x) / (MI_TAU / 6.0) + 0.5 + 0.08 * gTime) - 0.08 * gTime;
            float an = a * MI_TAU / 6.0;
            vec2 to = l < 0.133 ? vec2(0.0) : 0.262 * vec2(cos(an), sin(an));
            cell = (cell - to) * 3.05;
            scale *= 3.05;
            tone_ += 0.13;
        }
        float note = sndChroma(mod(name * 5.0, 12.0)) * live;
        float put = set * exp(-0.16 * bounce) * smoothstep(3.8, 1.8, r) * smoothstep(mix(0.70, 0.45, drop) * reach, mix(1.20, 0.85, drop) * reach, r) * smoothstep(0.10, 0.02, wide) * smoothstep(0.02, 0.5, k1 + 0.05) * (0.3 + 0.7 * k1);
        col += through * miInk(0.34 + shift + tone_ + 0.03 * name) * put * (0.16 + 0.9 * note * note + 0.8 * ring);
        // A swollen mirror shows as the ball it is.
        float rim = pow(1.0 - min(abs(dot(n, d)), 1.0), 3.0) * clamp(gBulge, 0.0, 1.0);
        col += through * miInk(0.58 + shift + 0.12 * r) * rim * 0.55;
        through *= mix(0.78, 0.88, drop) * (1.0 - 0.35 * put);
        d = reflect(d, n);
        x += n * 1e-4;
        bounce += 1.0;
        fresh = true;
        if (bounce > float(MI_BOUNCES)) break;
    }
    float shift = 0.055 * bounce;
    vec3 n = vec3(0.0), look = d;
    vec3 at = x + d * t;
    float air = 1.0;
    if (hit) {
        for (int i = min(int(uLife), 0); i < 5; i++) {
            vec3 o = i < 4 ? 0.5773 * (2.0 * vec3(float(((i + 3) >> 1) & 1), float((i >> 1) & 1), float(i & 1)) - 1.0) : n;
            float h = miMap(at + o * (i < 4 ? max(0.6 * px * (gone + t), 0.001) : 0.12));
            if (i < 4) n += o * h;
            else air = clamp(h / 0.05, 0.0, 1.0);
            if (i == 3) n = normalize(n + 1e-6);
        }
        look = reflect(d, n);
    }
    vec3 light = miSky(look, hit ? 1.0 : 0.0, shift);
    if (hit) {
        vec3 key = normalize(stand + (0.2 + 0.9 * high) * corner0 + 0.35 * up);
        float c1 = clamp(-dot(n, d), 0.0, 1.0);
        float fr = pow(1.0 - c1, 4.0);
        float lit = max(dot(n, key), 0.0);
        float r = length(at);
        // Veins run along the petals and gather at the point.
        float bands = mix(7.0, 0.5, smoothstep(0.0, 0.2, high_)) * (r - 0.20 * gTime) + 1.3 * gVein;
        float fine = px * (gone + t) * 9.0;
        float line = abs(fract(bands * mix(0.6, 2.0, k1)) - 0.5) * 2.0;
        float inlay = smoothstep(0.55 - fine, 0.68 + fine, line) * smoothstep(0.0, 0.4, k1) * smoothstep(0.6, 0.2, fine);
        vec3 own = miInk(0.04 + shift + 0.18 * r + 0.10 * high_);
        vec3 c = mix(own, miInk(0.55 + shift + 0.12 * r), inlay * 0.8) * (0.06 + 1.10 * lit * (0.4 + 0.6 * lit) + 0.10 * (0.5 + 0.5 * dot(n, stand)));
        c += light * (1.0 + 3.0 * fr);
        c += mix(own, vec3(1.0, 0.95, 0.9), 0.6) * pow(max(dot(look, key), 0.0), 40.0) * (0.9 + 0.6 * hat);
        c += own * gRingK * exp(-40.0 * (r - gRing) * (r - gRing)) * 0.22;
        light = c * (0.25 + 0.75 * air);
    }
    col += light * through;
    col += miInk(0.36) * glow * 0.10 * (0.4 + bass * k0);
    col *= 1.0 - 0.18 * smoothstep(0.7, 2.0, length(uv));
    col /= 1.0 + 0.40 * max(col.r, max(col.g, col.b));
    fragColor = vec4(neonFinish(col, 1.8 * neonGlow()), 1.0);
}

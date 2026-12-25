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
//#include lib_dive

// Dive Cycle: five worlds, each set like a jewel on the last, and a dive from one to the next that never ends: a ring of
// ropes, a star of spikes, a lattice, a flower, a knot, and on the knot a ring again.
//
// Fractal family: a cycle of likenesses (a graph-directed iterated system). One turn, move and shrink carries every
// world to the seat of the next; done over and over they give worlds on worlds on worlds, and one ray sees six of them.
// The flight is the same likeness done little by little: it circles in to each world on an arc, slows as it comes and
// gathers speed as it leaves, and nothing is ever cut or faded. Seen far ahead a world is shut, a bud, a cord, a plain
// ball; it opens as the flight arrives. The skins carry squares in turned squares, down to the pixel; the waves behind
// double in length again and again.
//
// ---- audio ------------------------------------------------------------------
//
//   bass         thickens ropes, struts and spikes, and opens the petals; its clock helps carry the flight
//   kick         a ring swells every surface it passes, running out from the world the flight is making for
//   snare        gives each world a notch of turn on the one it sits on
//   hats         light the inlaid lines and the glow
//   notes        each lights the world that has its number
//   mids         make the ropes, the knot's strands and the inlay crawl
//   build        bar by bar the other seats sprout: seven stars round the ring, five rings round the knot
//   drop         they are all full grown, and their children too; the flight stands back and falls a whole world further
//   bars         carry the flight and its swaying
//   section      the colours
//
// ---- controls ---------------------------------------------------------------
//
//   PULSE Swell, TEXTURE Inlay, FLOW Swoop, TONE Enamel, BUILD Girth, SPACE World step
//
// Speed runs the clocks. Morph opens the petals, Warp and Turbulence bend the waves behind, Spawn brings the worlds
// nearer in size, Fractal grows the other seats, Front layer adds glow, Back layer lights what lies behind, Detail the
// search along the ray.
//
// Written from the geometry; no code was taken from any published shader.

#define CY_TAU 6.2831853
#define CY_STEPS 84
#define CY_INKS 16
#define CY_DEEP 6

vec3 gInk[CY_INKS];
mat3 gOutTurn;      // out to the world two before the one the flight is at
vec3 gOutMove;
float gSmall;       // each world is this many times smaller than the last
float gHere;        // the number of the world the flight is at
float gSprout;      // how large the worlds on the other seats have grown
float gThick;
float gBloom;
float gCrawl;
float gNotch;
float gRing;
float gRingOn;
vec3 gFocus;
float gScale;
float gRib;
float gAway;        // how far past the world it is at, 0..1

float oKind;
float oDeep;
float oSize;
vec2 oAt;
vec3 oIn;

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile and to draw.
    float s = 16.0 * fract(t);
    vec4 x = s - vec4(0.0, 4.0, 8.0, 12.0);
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x.x - k), 0.0), b = max(1.0 - abs(x.y - k), 0.0), c = max(1.0 - abs(x.z - k), 0.0), d = max(1.0 - abs(x.w - k), 0.0);
    a.x += max(s - 15.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b
        + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c + mat4x3(gInk[12], gInk[13], gInk[14], gInk[15]) * d;
}
mat2 rot(float a) { float c = cos(a), s = sin(a); return mat2(c, s, -s, c); }
/** The turn by `a` about the unit axis u. */
mat3 about(vec3 u, float a) {
    float c = cos(a), s = sin(a);
    vec3 v = (1.0 - c) * u;
    return mat3(v.x * u + vec3(c, s * u.z, -s * u.y), v.y * u + vec3(-s * u.z, c, s * u.x), v.z * u + vec3(s * u.y, -s * u.x, c));
}

/**
 * Where on world `kind` the next one sits (and the angle it stands at), how it leans there, and how many seats there are
 * round it. Ring, star, lattice, flower, knot: each is a jewel set on the last. Written out rather than kept in a list:
 * a list read by a number that is worked out costs more than the rest of the way down.
 */
float seatOn(float kind, out vec4 seat, out mat3 lean) {
    if (kind < 0.5) { seat = vec4(0.0, 1.1, 0.2, 1.570787); lean = mat3(1.0, 0.0, 0.0, 0.0, 0.496988, -0.867757, 0.0, 0.867757, 0.496988); return 7.0; }
    if (kind < 1.5) { seat = vec4(0.0, 0.56, 0.9, 1.570778); lean = mat3(1.0, 0.0, 0.0, 0.0, 0.944497, -0.328521, 0.0, 0.328521, 0.944497); return 2.0; }
    if (kind < 2.5) { seat = vec4(0.92, 0.0, 0.36, 0.0); lean = mat3(0.680329, 0.000044, -0.732907, 0.000044, 1.0, 0.0001, 0.732907, -0.0001, 0.680329); return 4.0; }
    if (kind < 3.5) { seat = vec4(0.0, 0.0, 0.34, 0.0); lean = mat3(1.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0); return 1.0; }
    seat = vec4(-0.86, 0.72, 0.06, 2.444566); lean = mat3(0.45592, 0.455437, 0.764666, 0.455437, 0.618763, -0.640085, -0.764666, 0.640085, 0.074683); return 5.0;
}

/** One of the five worlds, about one unit in radius, shut (0) far ahead and open (1) when the flight is there. foot: a pixel, in its own units. round_: the angle q stands at. uv: along and across its parts. */
float world(vec3 q, float round_, float kind, float open, float foot, out vec2 uv) {
    float d = 1e3;
    // Relief finer than a pixel or two melts into its mean.
    float plait = smoothstep(0.05, 0.015, foot);
    if (kind < 0.5) {
        // The ring: a torus wound of six ropes.
        float rho = length(q.xy), a = round_;
        vec2 m = vec2(rho - 0.78, q.z);
        float l = length(m), b = atan(m.y, m.x) + 3.0 * a + gCrawl + gNotch;
        float w = CY_TAU / 6.0, c = b - w * floor(b / w + 0.5);
        d = length(vec2(l * cos(c) - 0.05 - 0.13 * open, l * sin(c))) - 0.072 * gThick;
        uv = vec2(a * 6.0 + 2.0 * c, atan(l * sin(c), l * cos(c) - 0.05 - 0.13 * open));
        // And three wound the other way, outside them.
        b = b - 6.0 * a + 0.5; w = CY_TAU / 3.0;
        c = b - w * floor(b / w + 0.5);
        float e = length(vec2(l * cos(c) - 0.05 - 0.235 * open, l * sin(c))) - 0.026 * gThick;
        if (e < d) { d = e; uv = vec2(a * 30.0, 3.0); }
        d = min(d, l - 0.07) * 0.72;
    } else if (kind < 1.5) {
        // The star: spikes on the twelve points of an icosahedron, and spikes on the spikes.
        q.xy = rot(0.5 * gNotch) * q.xy;
        const vec3 N = vec3(-0.80901699, -0.5, 0.30901699), V = vec3(0.0, 0.52573111, 0.85065081);
        float s = 1.0;
        for (int i = 0; i < 2; i++) {
            q = abs(q);
            for (int k = 0; k < 4; k++) { q -= 2.0 * min(dot(q, N), 0.0) * N; q = vec3(abs(q.xy), q.z); }
            // Five-sided, with edges, as a crystal grows.
            float h = dot(q, V), r = dot(q, vec3(0.0, -0.85065081, 0.52573111));
            h += 0.40 * (1.0 - open);
            float e = max(r - 0.19 * gThick * (1.04 - h), -h) * 0.95;
            e = min(e, dot(q, vec3(0.35682209, 0.0, 0.93417236)) - 0.29) * s;
            if (e < d) { d = e; uv = vec2(h * 6.0, r * 8.0 + float(i) * 3.0); }
            q = (q - V * (0.62 + 0.06 * sin(gCrawl))) * 2.6;
            s /= 2.6;
        }
        d *= 0.8;
    } else if (kind < 2.5) {
        // The lattice: a scaffold cut to an octahedron, knots at its crossings.
        q.xy = rot(0.25 * gNotch) * q.xy;
        const float C = 0.36;
        float shut = 0.6 + 0.4 * open;
        q /= shut;
        vec3 id = floor(q / C + 0.5), r = q - C * id, a = abs(id), go = sign(r);
        float sum = a.x + a.y + a.z;
        if (sum > 3.5) return max((dot(abs(q), vec3(1.0)) - 3.0 * C - 0.13) * 0.57735, 0.05) * shut;
        // A strut runs on only where there is another crossing for it to reach.
        vec3 on = vec3(abs(id.x + go.x) - a.x, abs(id.y + go.y) - a.y, abs(id.z + go.z) - a.z) + sum;
        float all_ = length(r);
        vec3 bar = vec3(on.x > 3.5 ? all_ : length(r.yz), on.y > 3.5 ? all_ : length(r.xz), on.z > 3.5 ? all_ : length(r.xy));
        float e = min(bar.x, min(bar.y, bar.z)) - (0.030 + 0.012 * plait * cos(abs(r.x + r.y + r.z) * 52.0)) * gThick;
        float knot = (dot(abs(r), vec3(1.0)) - 0.125 * (1.0 + 0.3 * sin(gCrawl * 2.0 + dot(id, vec3(1.7, 2.3, 1.1))))) * 0.57735;
        uv = vec2((r.x + r.y + r.z) * 30.0, knot < e ? 9.0 : 0.0);
        d = min(e, knot) * 0.90 * shut;
    } else if (kind < 3.5) {
        // The flower: four whorls of petals, cupped; all four at once.
        const vec4 F = vec4(0.0, 1.0, 2.0, 3.0), LEN = 0.30 + 0.13 * F, W = CY_TAU / (5.0 + F);
        float rho = length(q.xy);
        vec4 a = round_ + F * 0.61 + 0.15 * gNotch;
        a -= W * floor(a / W + 0.5);
        vec4 up = 0.62 - 0.24 * F - 0.28 * gBloom + (0.85 - 0.12 * F) * (1.0 - open), cu = cos(up), su = sin(up);
        vec4 x = rho * cos(a), y = rho * sin(a), z = q.z + 0.16 + 0.05 * F;
        vec4 v = cu * x + su * z - LEN;
        z = cu * z - su * x - 0.55 * v * v - 0.9 * y * y * (1.0 - 0.4 * gBloom) + 0.04;
        vec4 l = v / LEN, wide = 0.62 * LEN * (1.0 + 0.35 * l), m = y / wide;
        vec4 e = max((sqrt(l * l + m * m) - 1.0) * 0.55 * wide, abs(z) - 0.016 * gThick) * 0.62;
        d = min(min(e.x, e.y), min(e.z, e.w));
        uv = e.x <= d ? vec2(l.x, m.x * 3.0) : (e.y <= d ? vec2(l.y, m.y * 3.0 + 10.0) : (e.z <= d ? vec2(l.z, m.z * 3.0 + 20.0) : vec2(l.w, m.w * 3.0 + 30.0)));
    } else {
        // The knot: two strands that are one, five times round.
        float rho = length(q.xy), a = round_ + 0.2 * gNotch;
        for (int i = 0; i < 2; i++) {
            float b = (a + CY_TAU * float(i)) * 2.5 + gCrawl;
            vec2 c = vec2(rho - 0.68 - (0.06 + 0.21 * open) * cos(b), q.z - (0.06 + 0.21 * open) * sin(b));
            float e = length(c) - 0.150 * gThick;
            // Its skin is a plait.
            float g = atan(c.y, c.x);
            e += 0.022 * plait * abs(sin(1.5 * g + 9.0 * a + CY_TAU * 4.5 * float(i)));
            if (e < d) { d = e; uv = vec2(a * 9.0 + 1.5 * g, g); }
        }
        d *= 0.62;
    }
    return d;
}

float map(vec3 p, float foot) {
    // Out to the world two before this one, then down again, seat by seat.
    vec3 q = gOutTurn * p + gOutMove;
    float size = gSmall * gSmall;
    float best = 1e3;
    float far = log(length(p - gFocus) / gScale + 1e-3);
    float swell = 0.05 * gRingOn * exp(-5.0 * (far - gRing) * (far - gRing));
    for (int i = 0; i < CY_DEEP; i++) {
        float n = gHere + float(i - 2), kind = mod(n, 5.0);
        float r = length(q), round_ = atan(q.y, q.x);
        // Nothing of this world or of those on it is farther out than this.
        float hull = (r - 1.6) * size;
        if (hull > min(best, 0.0) && hull > 0.15 * size) { best = min(best, hull); break; }
        if (hull > best) break;
        if (r > 1.35) best = min(best, (r - 1.15) * size);
        else {
            vec2 uv = vec2(0.0);
            float d = (world(q, round_, kind, smoothstep(-1.15, 0.15, gAway - float(i - 2)) + (kind > 2.5 && kind < 3.5 ? 1.1 * smoothstep(0.1, 1.3, gAway - float(i - 2)) : 0.0), foot / size, uv) - swell) * size;
            if (d < best) { best = d; oKind = kind; oDeep = n; oSize = size; oAt = uv; oIn = q; }
        }
        // Down to the nearest seat.
        vec4 c;
        mat3 lean;
        float seats = seatOn(kind, c, lean);
        float w = CY_TAU / seats, a = round_ - c.w;
        float s = floor(a / w + 0.5);
        float grown = 1.0;
        if (seats > 1.5 && abs(mod(s + 0.5, seats) - 0.5) > 0.25) {
            grown = gSprout;
            if (grown < 0.03) {
                best = min(best, max(length(q - c.xyz) - 1.6 / gSmall, 0.02) * size);
                break;
            }
            q.xy = rot(-s * w) * q.xy;
        }
        q = (q - c.xyz) * lean * (gSmall / grown);
        size *= grown / gSmall;
        // Too small to be seen.
        if (size < 1.2 * foot) { best = min(best, max(length(q) - 1.0, 0.0) * size + foot); break; }
    }
    return best;
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    float live = clamp(SND_PRESENCE, 0.0, 1.0);
    float kick = min(sndShaped(clamp(SND_KICK_ENV, 0.0, 1.0)), 1.0) * live;
    float snare = min(sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)), 1.0) * live;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2) * live;
    float hat = clamp(0.6 * sndShaped(SND_HAT_ENV) + 0.4 * sndLevel(SND_TREBLE_ATT), 0.0, 1.2) * live;
    float bt = uSoundTimeSped.x, mt = uSoundTimeSped.y;
    float bars = SND_BAR_COUNT + SND_BAR_PHASE;
    float held = SND_IN_BUILD, climb = SND_CLIMB, open_ = SND_IN_DROP;
    float sect = SND_SECTION_GLIDE;
    float pump = 2.0 * k0;

    float tone = 0.68 + 0.7 * (k3 - 0.5) + 0.13 * sect + 0.02 * bars + 0.41 * open_;
    for (int i = 0; i < CY_INKS; i++) {
        float t = float(i) / float(CY_INKS);
        vec3 c = 0.5 + 0.5 * cos(CY_TAU * (vec3(0.0, 0.32, 0.64) + t + tone));
        c = mix(c, c * c * (3.0 - 2.0 * c), 0.8);
        gInk[i] = mix(c, pal(t + tone), mix(0.25, 0.85, clamp(uPalLutMix, 0.0, 1.0)));
    }

    gSmall = mix(4.2, 2.5, k5) - 0.2 * uSpawn;
    gThick = (1.0 + 0.35 * pump * (bass - 0.45)) * mix(0.55, 1.5, k4);
    gBloom = 0.5 * sin(0.21 * bt) + 0.5 * pump * (bass - 0.4) + uMorph;
    gCrawl = 0.55 * mt + 2.0 * (k2 - 0.5);
    gNotch = 0.5 * pump * snare;
    gRing = mix(1.6, -2.6, kick);
    gRingOn = pump * smoothstep(0.02, 0.35, kick);
    gRib = 2.0 * k1;
    gSprout = clamp(max(0.95 * open_, 0.24 * climb * held) + 0.8 * uFractal, 0.0, 1.0) * mix(0.75, 1.0, k4);

    // The dive: one likeness carries each world on to the next, turned, moved and made smaller; the flight is that
    // likeness done little by little, so it comes to every world on an arc and there is no first one or last.
    float Z = 0.50 * bars + 0.20 * bt + 0.15 * uCamDolly + 0.9 * open_;
    gHere = floor(Z);
    float f = Z - gHere;
    f -= 0.55 * sin(CY_TAU * f) / CY_TAU;
    gHere = mod(gHere, 5.0) + 5.0;
    // Out to the world two before this one; from there map() goes down again, seat by seat.
    vec4 seat;
    mat3 lean;
    gOutTurn = mat3(1.0);
    gOutMove = vec3(0.0);
    for (int i = 1; i <= 2; i++) {
        seatOn(mod(gHere - float(i), 5.0), seat, lean);
        gOutTurn = lean * gOutTurn * (1.0 / gSmall);
        gOutMove = seat.xyz + lean * gOutMove / gSmall;
    }
    seatOn(mod(gHere, 5.0), seat, lean);
    gAway = f;
    float sc = pow(gSmall, -f);
    mat3 part = about(normalize(vec3(lean[1].z + 1e-6, -lean[0].z, 0.0)), acos(clamp(lean[2].z, -1.0, 1.0)) * f);
    mat3 rest = mat3(1.0) - lean * (1.0 / gSmall);
    vec3 still = inverse(rest) * seat.xyz;

    float sway = 0.6 * bars;
    float narrow = smoothstep(0.45, 1.0, uSceneView.x);
    vec3 eye = normalize(vec3(1.1 * k2 * sin(sway), 0.40 + 0.70 * k2 * cos(0.8 * sway), 1.0)) * mix(2.9, 2.35, narrow) * (1.0 + 0.22 * open_) * mix(0.85, 1.1, k5);
    vec3 at = vec3(0.28 * sin(0.7 * sway + 1.0), 0.18 * cos(0.9 * sway), 0.1);
    vec3 fw = normalize(at - eye);
    float roll = 0.8 * k2 * sin(0.5 * sway + 0.6);
    vec3 rt = normalize(cross(vec3(sin(roll), cos(roll), 0.0), fw));
    vec3 up = cross(fw, rt);
    float focal = uCamFocal * 0.95;
    vec3 rd = part * normalize(mat3(rt, up, fw) * (uCamBasis * vec3(uv, focal)));
    vec3 ro = still + sc * (part * (eye - still));
    float px = 2.0 / (uResolution.y * max(focal, 0.2));
    gFocus = mix(still - sc * (part * still), seat.xyz, f);
    gScale = sc;

    float most = clamp(uSteps * 0.7, 40.0, float(CY_STEPS));
    float t = 0.15 * sc, hitT = -1.0, used = 0.0, eps = 0.001, air = 1.0, halo = 0.0;
    vec3 nrm = vec3(0.0), p = ro, base = ro, inn = vec3(0.0);
    vec2 loc = vec2(0.0);
    float kind = 0.0, deep = 0.0, wide = 1.0;
    int tap = -1;
    for (int i = 0; i < CY_STEPS + 5; i++) {
        vec3 kx = vec3(0.0);
        if (tap >= 0) {
            kx = vec3(tap == 0 || tap == 3 ? 1.0 : -1.0, tap == 2 || tap == 3 ? 1.0 : -1.0, tap == 1 || tap == 3 ? 1.0 : -1.0);
            p = tap == 4 ? base + nrm * 0.10 * oSize : base + kx * eps;
        } else p = ro + rd * t;
        float d = map(p, px * t);
        if (tap >= 0) {
            // The fifth look is for the open air over the place.
            if (tap == 4) { air = clamp(d / (0.10 * oSize), 0.0, 1.0); break; }
            nrm += kx * d;
            if (++tap > 3) { nrm = unitOr(nrm, -rd); oSize = wide; }
            continue;
        }
        used += 1.0;
        halo += exp(-max(d, 0.0) / (0.05 * sc)) * 0.03;
        // The longer the search has gone on, the sooner it is content: a grazed edge is a surface, not a hole.
        if (d < px * t * (0.6 + 0.12 * max(used - 28.0, 0.0))) {
            hitT = t; base = p; tap = 0; eps = 1.5 * px * t; wide = oSize;
            loc = oAt; kind = oKind; deep = oDeep; inn = oIn;
            continue;
        }
        t += d;
        if (t > 40.0 * sc || used > most) break;
    }

    // What lies behind: waves whose lengths double and double again, so they never come round to the same place.
    vec3 v = transpose(part) * rd;
    if (hitT > 0.0) { v = transpose(part) * reflect(rd, nrm); }
    v += 0.25 * sin(2.0 * v.yzx + vec3(0.3 * mt, 1.0, 0.2 * mt));
    float lp = 0.0, aa = 0.5;
    vec2 g = vec2(atan(v.y, v.x) * 5.0 / CY_TAU * 2.0, 3.2 * asin(clamp(v.z / length(v), -1.0, 1.0)) + 0.6 * Z);
    float cell = 0.0;
    for (int i = 0; i < 4; i++) {
        vec2 w = abs(fract(g) - 0.5);
        cell += aa * (w.x + w.y);
        lp = max(lp, aa * smoothstep(0.06 + 0.02 * float(i), 0.0, abs(w.x + w.y - 0.5)));
        g = g * 2.0 + vec2(0.25 + 0.1 * (uWarp + uTurbulence) * sin(g.y), 0.15 * mt);
        aa *= 0.62;
    }
    float hueHere = 0.13 * (mod(gHere, 5.0) + f);
    vec3 sky = ink(0.55 + 0.25 * cell) * (0.10 + 0.40 * cell * cell) * (1.0 + 0.7 * uBackLayer);
    sky += ink(0.40) * lp * 0.45;

    vec3 col = sky;
    if (hitT > 0.0) {
        vec3 key = part * normalize(vec3(0.5, 0.8, 0.6));
        float ndl = max(dot(nrm, key), 0.0), ndv = clamp(dot(nrm, -rd), 0.0, 1.0);
        float who = sndChroma(mod(deep * 5.0, 12.0)); who = who * who * live;
        float far = log(length(base - gFocus) / gScale + 1e-3);
        float ring = gRingOn * exp(-5.0 * (far - gRing) * (far - gRing));
        float hue = 0.13 * kind;
        float ao = 0.22 + 0.78 * air;
        // Ribs finer and finer along every part.
        float foot = px * hitT / wide / max(ndv, 0.2);
        // What is thinner than a pixel or two throws back the mean of the sky.
        float crisp = smoothstep(0.045, 0.008, foot);
        sky = mix(ink(0.68) * 0.22, sky, crisp);
        vec2 e = loc * vec2(0.5, 0.32) * (kind < 2.5 || kind > 3.5 ? vec2(1.0) : vec2(3.0, 1.2));
        if (kind > 2.5 && kind < 3.5) e.y = 1.7 * (loc.y - 10.0 * floor(loc.y * 0.1 + 0.5)) / (1.6 + loc.x);
        if (kind > 1.5 && kind < 2.5) e = vec2(inn.x + inn.y, inn.z + inn.x) * 5.5;
        float line = 0.0, tile = 0.0, aa2 = 1.0, fr = 5.0;
        for (int i = 0; i < 4; i++) {
            float on = aa2 * smoothstep(0.22, 0.05, foot * fr);
            vec2 w = abs(fract(e) - 0.5);
            float m = w.x + w.y;
            line += on * smoothstep(0.05 + 1.5 * foot * fr, 0.0, abs(m - 0.5));
            tile += on * (m > 0.5 ? 1.0 : -1.0) * smoothstep(0.0, 0.08, abs(m - 0.5));
            e = rot(0.7853982) * e * 2.8284271 + 0.12 * sin(e.yx * 3.0 + 0.3 * mt);
            fr *= 2.83; aa2 *= 0.72;
        }
        vec3 body = mix(ink(hue), ink(hue + 0.10), 0.5 + 0.5 * sin(2.0 * loc.y));
        vec3 trim = ink(hue + 0.42);
        if (kind > 0.5 && kind < 1.5) body = mix(ink(hue + 0.08), ink(hue - 0.06), clamp(length(inn), 0.0, 1.0));
        if (kind > 1.5 && kind < 2.5 && loc.y > 8.0) body = ink(hue + 0.45) * 1.3;
        if (kind > 2.5 && kind < 3.5) body = mix(ink(hue + 0.30), ink(hue - 0.05), smoothstep(-0.8, 0.9, loc.x));
        body = mix(body, ink(hue + 0.22), clamp(0.5 + 0.30 * tile, 0.0, 1.0) * min(0.9 * k1 + 0.15, 1.0) * 0.75) * (1.0 + 0.16 * gRib * clamp(tile, -1.5, 1.5));
        col = body * (0.10 + 0.80 * ndl) * ao;
        float fres = pow(1.0 - ndv, 3.0) * mix(0.3, 1.0, crisp);
        col += sky * (0.35 + 1.2 * k3) * (0.35 + 1.3 * fres) * mix(body, vec3(1.0), 0.4) * 1.4;
        col += vec3(1.0, 0.95, 0.85) * pow(max(dot(reflect(rd, nrm), key), 0.0), 36.0) * 0.6 * crisp;
        col += trim * line * gRib * (0.18 + 0.5 * hat) * ao;
        col += body * (0.5 * who * pump + 0.9 * ring);
        col += ink(hue + 0.2) * fres * 0.35;
        // Larger worlds stand farther off, in the colour of the air.
        float haze = 1.0 - exp(-0.045 * hitT / sc);
        col = mix(col, sky + ink(0.55) * 0.10, haze);
    }
    col += ink(hueHere + 0.08) * min(halo, 1.0) * (0.22 + 0.25 * hat) * (1.0 + 0.6 * uFrontLayer);

    col *= 0.6 + 0.4 * clamp(uIntensity, 0.0, 2.0);
    col = max(col, 0.0) * 1.35;
    col = col / (1.0 + 0.55 * max(col.r, max(col.g, col.b)));
    fragColor = vec4(grade(col * 1.25), 1.0);
}

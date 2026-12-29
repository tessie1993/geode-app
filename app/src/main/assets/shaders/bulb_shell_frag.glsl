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
//#include lib_bulb

// Bulb Shell: lanterns within lanterns, opening one after another round a light.
//
// Fractal family: the Mandelbulb, taken apart into its escape surfaces.
//
// Every shell is the surface where a bulb's orbits have reached a certain distance after so many turns: one turn gives
// a round with a few lobes, two give a crown, three a rosette of florets. They stand one inside the other, each half
// the size of the last, thin as paper. Each lobe of each turn has a window cut in it, so round every great window
// stand smaller ones and round those smaller still, and a star is cut in either pole. The shells grow outward for
// ever: born as a spark at the lamp, opening as they come, let go when they pass us. What the windows let through is
// worked out exactly along the way from the lamp: it lies as lace on the next shell, on the floor and on the dome.
//
// ---- audio ------------------------------------------------------------------
//
//   bars      every second bar a new shell is born and all move out one place
//   bass      the space between the shells
//   kick      a swelling that runs from the lamp out through shell after shell
//   snare     every other shell opens while its neighbours close
//   mids      the number of petals round each lobe, a real number that glides
//   spectrum  the threads inlaid in the shells: highs in the small ones, lows in the great
//   hats      glints on glaze and window edges
//   build     the shells wind against each other and open wider with every bar
//   drop      we stand on the axis and look straight in, rose within rose, with every lantern thrown open
//   section   other petals, another key of colour
//
// ---- the six knobs ----------------------------------------------------------
//
//   PULSE    Heartbeat    still lanterns .. shells that swell and part with the drums
//   TEXTURE  Windows      one great window to a lobe .. lace of smaller and smaller ones
//   FLOW     Opening      shut lanterns .. open cages
//   TONE     Glaze        turns the colours of glaze and light
//   BUILD    Shells       few, far apart .. many, close together
//   SPACE    Way in       the whole nest in its room .. inside it, near the lamp
//
// Complexity (Morph) cuts one more size of window, Warp and Turbulence bend the nest, Soft shadows deepens the lace of
// shadow. Spawn, Fractal, Life and the layers are the family's (lib_bulb_field). Written from scratch.

#define BH_STEPS 92
/** The bulb's power round its axis: a whole number, so nothing tears. */
#define TAU_ 6.2831853
#define BH_AROUND 6.0
#define BH_OUT 4.7
#define BH_FLOOR -1.75
#define BH_DOME 7.0

float gT;
vec3 gEye;
mat3 gLean;      // the lantern's axis, tipped toward us
float gPx;       // a pixel's width where the ray is
float gFlow;     // shells grown since the song began
float gGap;      // from one shell to the next, in the logarithm of the radius
float gPow;      // the bulb's power for the polar angle and the radius
float gOpen;     // how far the shells have opened
float gThick;
float gKickAt;   // where the kick's swelling is, in shells from the outermost
float gKickK;
float gTwist;
float gFine;
float gLace;
float gStir;     // Warp and Turbulence
float gSnap;
vec3 gInk[12];

// what bulbMap met last
float gId;
float gPos;
float gPix;
float gRim;      // how near the edge of a window

vec3 bhInk(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    vec3 x = vec3(0.0, 4.0, 8.0) - fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x.x + k), 0.0), b = max(1.0 - abs(x.y + k), 0.0), c = max(1.0 - abs(x.z + k), 0.0);
    a.x += max(-x.z - 3.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}

mat2 bhRot(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }

/** The radius of the shell that stands pos places in from the outermost. */
float bhRadius(float pos) {
    float k = pos - gKickAt;
    return BH_OUT * exp(-gGap * pos) * (1.0 + gKickK * exp(-1.4 * k * k));
}

/**
 * Shell id at point q (in its own size): the escape surface of so many turns of the bulb. x the distance to it,
 * y the distance into its windows (above 0 is open air), z which size of window that is, w an orbit trap.
 */
vec4 bhShell(vec3 q, float id, float pos) {
    float odd = mod(id, 2.0) * 2.0 - 1.0;
    q.xz = bhRot(odd * (0.20 * gT + gTwist) + id * 1.7) * q.xz;
    float turns = clamp(0.5 + 0.42 * pos, 1.0, 2.6);
    float n0 = floor(turns);
    float part = turns - n0;
    part = part * part * (3.0 - 2.0 * part);
    // Closed deep inside, a cage of straps further out.
    float open_ = clamp(1.24 - 0.22 * gLace - 0.20 * pos + gOpen + gSnap * odd, 0.0, 1.15);
    vec3 z = q;
    float dr = 1.0;
    float trap = 1e3;
    float a = 0.0;
    float b = 0.0;
    float win = -1.0;
    float which = 0.0;
    // And one at either pole, a way straight in.
    float star = q.x * q.x * q.x * q.x * q.x * q.x - q.z * q.z * q.z * q.z * q.z * q.z - 15.0 * q.x * q.x * q.z * q.z * (q.x * q.x - q.z * q.z);
    float rim = max(dot(q.xz, q.xz), 1e-4);
    star /= rim * rim * rim;
    win = abs(q.y) / max(length(q), 1e-4) - mix(0.985, 0.76, open_) - (0.11 * odd * star + 0.03 * star * star) * smoothstep(0.0, 0.25, rim);
    win *= 0.7;
    for (int i = 0; i < 5; i++) {
        float r = max(length(z), 1e-5);
        float f = float(i);
        if (f == n0) a = b = (r - 2.0) / dr;
        if (f == n0 + 1.0) b = (r - 2.0) / dr;
        if (i > 0) {
            // Every lobe of every turn has its window: great ones, and round them smaller, and round those smaller.
            float born = clamp(gFine - f + 1.0, 0.0, 1.0) * smoothstep(1.0, 3.0, 0.7 / (dr * max(gPix, 1e-6)));
            if (born <= 0.0 && f > n0) break;
            float edge = mix(1.05, mix(0.80, 0.02, open_) + (0.30 - 0.28 * gLace) * f, born);
            float h = (z.x / r - edge) * 1.7 * r / dr;
            if (h > win) { win = h; which = f; }
        }
        if (r > 900.0) break;
        float rn = pow(r, gPow - 1.0);
        dr = max(gPow, BH_AROUND) * rn * dr + 1.0;
        float th = acos(clamp(z.y / r, -1.0, 1.0)) * gPow;
        float az = atan(z.z, z.x + 1e-9) * BH_AROUND;
        float sn = sin(th);
        z = rn * r * vec3(sn * cos(az), cos(th), sn * sin(az)) + q;
        trap = min(trap, abs(z.y));
    }
    return vec4(mix(a, b, part), win, which, trap);
}

/** The lantern at p: the nearest of its shells. */
BulbHit bulbMap(vec3 p) {
    vec3 at = p - gEye;
    p = gLean * p;
    if (gStir > 0.001) p += gStir * sin(p.yzx * 2.6 + vec3(0.7, -0.5, 0.6) * gT);
    float r = max(length(p), 1e-4);
    float u = -log(r / BH_OUT) / gGap + gFlow;
    float id = floor(u + 0.5);
    float pos = id - gFlow;
    float size = bhRadius(pos) / 1.12;
    gPix = gPx / size;
    vec4 s = bhShell(p / size, id, pos);
    float d = max(abs(s.x) - gThick, s.y) * size * 0.8 / (1.0 + 2.6 * gStir);
    // No farther than the next shell's own ground.
    float lo = bhRadius(pos + 0.5);
    float hi = bhRadius(pos - 0.5);
    d = min(d, min(abs(r - lo), abs(hi - r)) + 0.05 * r);
    // The outermost is let go, and nothing closes on the eye.
    d = max(d, 1.0 - length(at));
    if (pos < 0.3) d = max(d, (0.3 - pos) * 0.4);
    return BulbHit(d, vec4(s.y * size, s.w, pos, id), s.z);
}

//#include lib_bulb_field

/** How much of the light at the middle comes out along w past the shell pos places in; soft by e. */
float bhLet(vec3 w, float pos, float e) {
    float id = floor(pos + gFlow + 0.5);
    pos = id - gFlow;
    gPix = e * 0.3;
    return smoothstep(-e, e, bhShell(gLean * w * 1.12, id, pos).y);
}

void main() {
    vec2 uv = view();
    float k0 = uKnob[0], k1 = uKnob[1], k2 = uKnob[2], k3 = uKnob[3], k4 = uKnob[4], k5 = uKnob[5];
    float live = clamp(SND_PRESENCE, 0.0, 1.0);
    float kick = sndShaped(clamp(SND_KICK_ENV, 0.0, 1.0)) * live;
    float snare = sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)) * live;
    float hat = sndShaped(clamp(SND_HAT_ENV, 0.0, 1.0)) * live;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.3);
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.3);
    float drop = SND_IN_DROP;
    float climb = SND_CLIMB;
    float build = climb / sqrt(climb * climb + 6.0);
    float bar = SND_BAR_COUNT + smoothstep(0.0, 1.0, SND_BAR_PHASE);
    float sect = SND_SECTION_GLIDE;
    gT = uSoundTimeSped.x * 0.6 + uSoundTimeSped.y * 0.5;

    gFlow = 0.5 * bar;
    gGap = 0.50 + 0.09 * (bass - 0.5) * k0 + 0.24 * (0.5 - k4);
    gPow = 5.0 + 0.9 * sin(0.21 * gT + 1.7 * sect) + 0.08 * (mids - 0.5) + 1.6 * drop;
    gOpen = 0.08 * sin(bar * 0.9) + 0.40 * build + 0.30 * drop + 0.7 * (k2 - 0.5);
    gThick = 0.018 + 0.02 * k4;
    gKickAt = mix(-1.0, 6.0, kick);
    gKickK = 0.36 * k0 * smoothstep(0.02, 0.3, kick);
    gTwist = 0.5 * climb;
    gFine = 1.2 + 3.0 * k1 + clamp(uMorph, 0.0, 1.0);
    gLace = k1;
    gStir = 0.10 * clamp(uWarp, 0.0, 1.0) + 0.07 * clamp(uTurbulence / 1.5, 0.0, 1.0);
    gSnap = 0.09 * snare;

    float tone = 0.9 * (k3 - 0.5) + 0.013 * gT + 0.21 * sect + 0.05 * climb;
    for (int i = 0; i < 12; i++) {
        float t = float(i) / 12.0 + tone;
        gInk[i] = bulbRamp(t, vec3(0.55, 0.42, 0.46), vec3(0.47, 0.42, 0.46), vec3(1.0), vec3(0.02, 0.18, 0.52));
        gInk[i] = max(mix(vec3(dot(gInk[i], vec3(0.3, 0.6, 0.1))), gInk[i], 1.35), 0.0);
    }

    float focal = uCamFocal * mix(0.85, 0.62, drop);
    float yaw = 0.18 * gT;
    float tip = 0.22 + 0.24 * sin(bar * 0.7) - 0.1 * drop;
    float dist = 3.3 + 0.5 * sin(bar * 0.55) - 0.6 * build - 1.5 * drop - 1.6 * (k5 - 0.5);
    vec3 fwd = -vec3(sin(yaw) * cos(tip), sin(tip), cos(yaw) * cos(tip));
    mat3 V = bulbFrame(fwd, vec3(0.2 * sin(bar * 0.45), 1.0, 0.0)) * uCamBasis;
    vec3 ro = -fwd * dist;
    vec3 rd = normalize(V * vec3(uv, focal));
    float px = 1.0 / (uResolution.y * focal);
    gEye = ro;
    // The axis points at us but for a slow nod: rose within rose; on the drop we look straight in.
    float nod = (0.55 + 0.35 * sin(bar * 0.8 + 0.5)) * (1.0 - 0.75 * drop);
    vec3 ay = normalize(-fwd + nod * (V[1] * cos(bar * 0.5) + V[0] * sin(bar * 0.5)));
    vec3 ax = normalize(cross(ay, V[1] + 0.01));
    gLean = transpose(mat3(ax, ay, cross(ax, ay)));
    gPx = 0.0;
    growSetup(ro, 1.5 * dist, true);

    float tFloor = rd.y < -1e-3 ? (BH_FLOOR - ro.y) / rd.y : 1e3;
    float b = dot(ro, rd);
    float tDome = -b + sqrt(b * b - dot(ro, ro) + BH_DOME * BH_DOME);
    float end = min(tFloor, tDome);

    float t = 0.02;
    bool hit = false;
    vec3 n = vec3(0.0);
    vec3 p = ro;
    vec3 o = vec3(0.0);
    BulbHit got = BulbHit(1.0, vec4(0.0), 1.0);
    float used = 0.0;
    float e = 0.001;
    int mode = 0;
    int most = int(min(uSteps, float(BH_STEPS)));
    for (int i = 0; i < BH_STEPS + 5; i++) {
        gPx = px * t;
        BulbHit h = bulbField(p + o);
        if (mode == 0) {
            if (h.d < px * t * 1.1) {
                got = h;
                hit = true;
                mode = 1;
                e = max(px * t * 1.3, 5e-4);
            } else {
                t += h.d;
                used += 1.0;
                p = ro + rd * t;
                if (t > end || i >= most || dot(p, p) < 0.02) break;
                continue;
            }
        } else {
            n += o * h.d;
            mode++;
            if (mode == 5) break;
        }
        o = e * (2.0 * vec3(float(((mode + 2) >> 1) & 1), float(((mode - 1) >> 1) & 1), float((mode - 1) & 1)) - 1.0);
    }

    vec3 col = vec3(0.0);
    vec3 warm = mix(bhInk(0.10), vec3(1.0, 0.92, 0.78), 0.55);
    vec3 end_ = hit ? p : ro + rd * end;
    vec3 way = normalize(end_);
    float let_ = bhLet(way, hit ? got.trap.z + 1.0 : 2.0, 0.012);
    float l2 = bhLet(way, hit ? got.trap.z + 2.0 : 3.0, 0.03);
    if (hit) {
        n = unitOr(n, -rd);
        float pos = got.trap.z;
        float r = length(p) * 0.6;
        vec3 w = normalize(p);
        float hue = 0.02 + 0.075 * got.trap.z + 0.04 * mod(got.trap.w, 2.0) + shadeEscape(0.3 * clamp(got.trap.y, 0.0, 1.0));
        float inside = dot(n, -w);
        float face = dot(n, rd);
        // The shells further in stand in the light.
        float lit = clamp(inside, 0.0, 1.0) * (1.0 - clamp(0.45 + 0.55 * uShadow, 0.0, 1.0) * (1.0 - let_ * (0.4 + 0.6 * l2)));
        float glow = 1.0 / (0.45 + r * r * 0.8);
        float fine = clamp(0.25 * got.trap.y * 2.0, 0.0, 1.0);
        vec3 paper = mix(bhInk(hue), bhInk(hue + 0.16), fine);
        // Inlay: threads that run along every window, one inside the other, and the finest where no window fits.
        float edge = -got.trap.x / max(r * 1.7, 0.05);
        float rows = edge * mix(9.0, 62.0, k1);
        float rw = fwidth(rows);
        float thread = smoothstep(0.70 - rw, 0.92 + rw, abs(fract(rows) - 0.5) * 2.0) * smoothstep(0.8, 0.25, rw) * exp(-edge * 5.0);
        float scale_ = 0.5 + 0.5 * cos(TAU_ * got.trap.y * 5.0);
        paper *= 0.35 + 0.65 * mix(scale_, 0.5, smoothstep(0.2, 0.7, fwidth(got.trap.y * 5.0)));
        // Lit from within: the inner side takes the light, the outer lets it through.
        col = paper * (0.10 + lit) * (0.35 + 0.95 * glow);
        col += mix(bhInk(hue + 0.45), warm, 0.25) * thread * (0.30 + 0.5 * glow) * (0.6 + 0.8 * sndSpectrum(clamp(0.75 - 0.10 * pos, 0.05, 0.9)));
        float out_ = clamp(-inside, 0.0, 1.0);
        // Outside: a dark glaze that the room's far light only skims, the lamp shining through where it is thin.
        vec3 key = normalize(V * vec3(-0.5, 0.8, -0.6));
        float skim = max(dot(n, key), 0.0);
        col += paper * paper * (0.16 + 0.75 * skim * skim) * (0.5 + 0.5 * out_);
        col += paper * paper * out_ * 0.35 * glow;
        col += vec3(1.0, 0.95, 0.9) * pow(max(dot(reflect(rd, n), key), 0.0), 40.0) * (0.25 + 0.35 * hat);
        float rim = exp(-abs(got.trap.x) * 60.0);
        col += mix(bhInk(hue + 0.4), warm, 0.2) * rim * (0.40 + 0.4 * hat) * (0.5 + glow);
        col += bhInk(hue + 0.55) * pow(max(1.0 - abs(face), 0.0), 3.0) * 0.5;
    } else {
        // The room: what comes through every window falls on floor and dome.
        float r = length(end_);
        vec3 w = way;
        float fall = 5.0 / (1.0 + 0.35 * r * r);
        vec3 wall = mix(bhInk(0.62), bhInk(0.80), 0.5 + 0.5 * sin(2.0 * w.y + 3.0 * w.x));
        col = wall * wall * 0.34 + mix(bhInk(0.06), bhInk(0.24), l2) * (0.10 + 0.90 * let_) * (0.25 + 0.75 * l2) * fall * 0.6;
    }
    // Shafts in the air, and the light itself.
    float jit = fract(52.9829189 * fract(dot(gl_FragCoord.xy, vec2(0.06711056, 0.00583715))));
    float last = hit ? t : min(end, 2.0 * dist);
    vec3 air = vec3(0.0);
    for (int i = 0; i < 6; i++) {
        float s = last * (float(i) + jit) / 6.0;
        vec3 q = ro + rd * s;
        float r = length(q);
        float in_ = -log(r / BH_OUT) / gGap;
        float let_ = bhLet(q / r, max(ceil(in_ + gFlow) - gFlow, 0.0), 0.06);
        air += bhInk(0.08 + 0.10 * in_) * let_ / (0.35 + r * r);
    }
    col += air * last / 6.0 * 0.10;
    float near_ = length(cross(ro, rd));
    if (!hit || t > dist) col += warm * 0.03 / (0.01 + near_ * near_);
    col = max(mix(vec3(dot(col, vec3(0.3, 0.6, 0.1))), col, 1.18), 0.0) * 1.02;
    float top = max(max(col.r, col.g), col.b);
    col = col / (1.0 + 0.36 * top);
    col *= 1.0 - 0.22 * smoothstep(0.8, 2.0, length(uv));
    fragColor = vec4(grade(col), 1.0);
}

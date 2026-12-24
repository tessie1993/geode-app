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
//#include lib_truchet

// Truchet Knot: a knot with soap films stretched across it, turning like the pages of a book whose spine is tied.
//
// Shape family: Lissajous braids closed into knots, as the zeros of a complex function on the 3-sphere. Three strands
// move on a Lissajous figure while they go round; how often they change places on the way round is the knot: the figure
// of eight, the Borromean rings, the Turk's heads. The function that vanishes on the knot has a phase everywhere else,
// and all the places of one phase make a film that hangs on the whole knot and nowhere ends in the air: a Seifert
// surface. There is one for every phase, so the films can turn about the knot through each other's places for ever.
//
// Everything lies on a sphere in four dimensions and is drawn from one pole. Turning that sphere carries the knot
// through infinity: it opens, passes round us, and closes again behind.
//
// The room is a cube, its walls inlaid with knots drawn on a square lattice, in relief: tiles that cross and tiles that
// turn, and in the crossings of the great ones the small ones again.
//
// ---- audio ------------------------------------------------------------------
//
//   bass       thickens the cord
//   kick       a swelling runs along the cord both ways and a ring goes out over the walls
//   mids       the Lissajous figure opens and flattens, and the knot with it
//   snare      swings the films round the knot, and the next one swings them back
//   notes      twelve stretches of cord, a note each
//   spectrum   the bands in the films, lows at the cord, highs in the middle of the film
//   hats       glint along the plies
//   build      every bar one more crossing and one more film
//   drop       the sphere turns over: we stand inside the knot, its films all round us
//   section    the colours, the way the knot lies
//
// ---- controls ---------------------------------------------------------------
//
//   PULSE Swelling, TEXTURE Film bands, FLOW Page turning, TONE Soap colours, BUILD Crossings, SPACE Inside out
//
// Morph flattens the knot, Warp bends space round it, Turbulence shakes the films, Twist wrings the view, Spawn adds
// films, Fractal adds the third size of tile to the walls, Front layer the cord's thickness, Back layer the room.
//
// After M. R. Dennis and B. Bode's work on knotted fields (the mathematics only); the code was written from scratch.

#define TK_TAU 6.2831853
#define TK_STEPS 96
#define TK_INKS 12

vec3 gInk[TK_INKS];
float gT;
vec4 gFig;       // the Lissajous figure: wide, high, high at twice the rate, lean
float gKnot;     // how many places the strands move on, a whole number or on its way to the next
float gCord;
vec4 gTurn4;     // cos, sin of the sphere's two turns
mat3 gPose;
float gBend;
float gWaveAt, gWaveUp;
float gEyeClear;
vec3 gEye;
// what field() met
vec2 gF;
float gPhi;

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0), c = max(1.0 - abs(x - 8.0 - k), 0.0);
    a.x += max(x - 11.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}

mat2 turn(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }
vec2 mul(vec2 a, vec2 b) { return vec2(a.x * b.x - a.y * b.y, a.x * b.y + a.y * b.x); }

/** The function that is 0 on the knot, left in gF; returns the distance to the knot, and in y the size of things here. */
vec2 field(vec3 p) {
    p = gPose * p;
    p += gBend * sin(1.3 * p.yzx + vec3(0.4, -0.3, 0.35) * gT);
    float r2 = dot(p, p), k = 1.0 / (1.0 + r2);
    vec2 u = vec2(r2 - 1.0, 2.0 * p.z) * k, v = 2.0 * p.xy * k;
    // The sphere's own turning.
    vec2 q = vec2(gTurn4.x * u.x - gTurn4.y * v.x, gTurn4.y * u.x + gTurn4.x * v.x);
    u.x = q.x; v.x = q.y;
    q = vec2(gTurn4.z * u.y - gTurn4.w * v.y, gTurn4.w * u.y + gTurn4.z * v.y);
    u.y = q.x; v.y = q.y;
    float lv = length(v);
    float phi = atan(v.y, v.x + 1.0e-9);
    float reach = lv * lv;
    vec2 f = vec2(0.0), df = vec2(0.0);
    float whole = floor(gKnot), part = smoothstep(0.15, 0.85, fract(gKnot));
    for (int m = 0; m < 2; m++) {
        float share = m == 0 ? 1.0 - part : part;
        if (share < 0.001) continue;
        vec2 a = vec2(1.0, 0.0), b = vec2(0.0);
        for (int j = 0; j < 3; j++) {
            float al = ((whole + float(m)) * phi + TK_TAU * float(j)) / 3.0;
            float c = cos(al), s = sin(al);
            vec2 e = u - reach * vec2(gFig.x * c, gFig.y * s + gFig.z * 2.0 * s * c + gFig.w * c);
            b = mul(b, e) + a;
            a = mul(a, e);
        }
        f += share * a;
        df += share * b;
    }
    gF = f;
    gPhi = phi;
    float l = length(f);
    float d = min(l / max(length(df), 1.0e-3), 0.85 * pow(l, 0.3333));
    return vec2(d, 0.5 * (1.0 + r2));
}

/** The walls: a knot on squared paper. x: height of the cord there, 0 none; y: across it, -1..1; z: along it. */
vec4 paper(vec2 q, float px) {
    vec4 best = vec4(0.0);
    float size = 1.0;
    int most = uFractal > 0.01 ? 3 : 2;
    for (int i = 0; i < most; i++) {
        vec2 c = floor(q / size), v = q / size - c - 0.5;
        float h = truchetHash3(vec3(c, 5.0 + float(i)));
        float odd = mod(c.x + c.y, 2.0);
        float w = 0.17, x, y, up = 0.0;
        if (h < 0.42) {
            // A crossing: over by the colour of the square.
            if (odd > 0.5) v = v.yx;
            bool on = abs(v.y) < w;
            x = on ? v.y : v.x;
            y = on ? v.x : v.y;
            up = on ? 1.0 : (abs(v.y) < w + 0.08 ? -1.0 : 0.0);
        } else {
            if (h > 0.71) v.x = -v.x;
            vec2 e = v.x + v.y > 0.0 ? 0.5 - v : 0.5 + v;
            x = length(e) - 0.5;
            y = atan(e.y, e.x) / 1.5707963;
        }
        float a = abs(x) / w;
        float e = px / size / w;
        float in_ = smoothstep(1.0 + e, 1.0 - e, a);
        if (in_ > 0.01) {
            float relief = sqrt(max(1.0 - a * a, 0.0));
            if (best.x < in_ * (0.6 + 0.4 * relief)) best = vec4(in_ * (0.6 + 0.4 * relief) * (up < 0.0 ? 0.35 : 1.0), x / w, y, float(i) + 1.0);
            if (i == 0) break;
        }
        size *= 0.3333333;
    }
    return best;
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    float pulse = 2.0 * k0 * clamp(SND_PRESENCE, 0.0, 1.0);
    float kick = sndShaped(clamp(SND_KICK_ENV, 0.0, 1.0));
    float hat = sndShaped(clamp(SND_HAT_ENV, 0.0, 1.0));
    float bass = clamp(SND_BASS_ATT - 1.0, -1.0, 1.0) * uSoundDrive;
    float mids = clamp(SND_MID_ATT - 1.0, -1.0, 1.5) * uSoundDrive;
    float treb = clamp(SND_TREBLE_ATT - 1.0, -1.0, 1.5) * uSoundDrive;
    float bars = SND_BAR_COUNT + mix(clamp(SND_BAR_PHASE, 0.0, 1.0), smoothstep(0.0, 1.0, SND_BAR_PHASE), 0.4);
    float drop = SND_IN_DROP;
    float climb = SND_IN_BUILD * (1.0 - exp(-0.4 * SND_CLIMB));
    float part = SND_SECTION_GLIDE;
    float hue = 0.55 + 0.03 * bars + 0.21 * part + 0.30 * drop + 0.7 * (k3 - 0.5);
    for (int i = 0; i < TK_INKS; i++) gInk[i] = pal(float(i) / float(TK_INKS));

    gT = uSoundTimeSped.y;
    gKnot = clamp(2.0 + 8.0 * max(k4 - 0.5, 0.0) - 5.0 * max(0.5 - k4, 0.0) + min(SND_CLIMB, 3.0) * SND_IN_BUILD + 3.0 * drop, 1.0, 8.0);
    float flat_ = 0.05 * mids * pulse + 0.25 * uMorph;
    gFig = vec4(0.52 + 0.06 * sin(0.7 * bars), 0.10 * sin(0.5 * bars + 1.0), 0.30 * (1.0 - flat_) + 0.05 * sin(0.9 * bars + 2.0), 0.10 * sin(0.63 * bars));
    gCord = (0.086 + 0.009 * bass * pulse + 0.03 * uFrontLayer) * (1.0 - 0.10 * climb);
    float over = 0.22 * sin(0.6 * bars + 0.5) + 1.05 * drop + 1.9 * (k5 - 0.5);
    float roll = 0.16 * sin(0.47 * bars + 2.0) + 0.5 * drop * sin(0.35 * bars);
    gTurn4 = vec4(cos(over), sin(over), cos(roll), sin(roll));
    gBend = 0.03 + 0.12 * uWarp;
    // The toggle glides on every kick: the ring waits until it settles, then swells at the middle and runs out.
    float settled = smoothstep(0.55, 1.0, abs(2.0 * SND_KICK_TOGGLE - 1.0));
    gWaveAt = max(0.62 - kick, 0.0) * 5.6;
    gWaveUp = 0.34 * pulse * smoothstep(0.0, 0.3, kick) * settled * settled;

    // ---- the eye ----
    float a = 0.42 * bars + part, b = 0.62 * sin(0.8 * bars + 0.7);
    gPose = mat3(cos(a), sin(a), 0.0, -sin(a), cos(a), 0.0, 0.0, 0.0, 1.0) * mat3(1.0, 0.0, 0.0, 0.0, cos(b), sin(b), 0.0, -sin(b), cos(b));
    float dist = (4.1 + 0.7 * sin(0.9 * bars + 1.0) - 0.5 * climb) * (1.0 - 0.3 * uCamDolly) / pow(clamp(uSceneView.x, 0.3, 1.0), 0.6);
    dist = mix(dist, 2.1, drop);
    float yaw = 0.7 * sin(0.36 * bars);
    vec3 ro = dist * vec3(sin(yaw), 0.25 * sin(0.5 * bars), -cos(yaw));
    gEye = ro;
    vec3 fw = normalize(-ro);
    vec3 rt = normalize(cross(vec3(0.0, 1.0, 0.0), fw));
    mat3 cam = mat3(rt, cross(fw, rt), fw);
    uv = turn(0.2 * sin(0.41 * bars)) * uv;
    vec3 rd = normalize(cam * (uCamBasis * vec3(uv, uCamFocal)));
    float pixel = 1.0 / (uCamFocal * uResolution.y * 0.5);

    // ---- the films: phases, how many, how bright ----
    float page = 0.22 * gT + 0.5 * bars + 0.24 * SND_SNARE_TOGGLE * pulse + 5.0 * (k2 - 0.5) * sin(0.4 * bars) + 0.1 * uTurbulence * sin(5.0 * gT);
    float films = clamp(1.0 + 2.2 * climb + 0.7 * drop + 3.0 * uSpawn + 0.4 + 0.4 * sin(0.7 * bars), 1.0, 4.0);

    float n = min(uSteps, float(TK_STEPS)), used = 0.0;
    float t = 0.15;
    bool hit = false;
    vec3 at = vec3(0.0), nor = vec3(0.0);
    vec3 film = vec3(0.0);
    float through = 1.0;
    float was = -1.0, wasPh = 0.0, wasT = 0.0;
    vec2 wasAt = vec2(0.0);
    float cordPh = 0.0, cordPhi = 0.0;
    float glow = 0.0;
    int tap = -1;
    for (int i = 0; i < TK_STEPS + 4; i++) {
        vec3 kk = tap == 0 ? vec3(1.0, -1.0, -1.0) : tap == 1 ? vec3(-1.0, -1.0, 1.0) : tap == 2 ? vec3(-1.0, 1.0, -1.0) : vec3(1.0);
        float eps = max(0.8 * pixel * t, 0.0015);
        if (tap < 0 && (t > 9.0 || used > n)) break;
        vec3 p = tap < 0 ? ro + rd * t : at + kk * eps;
        vec2 e = field(p);
        float ph = atan(gF.y, gF.x);
        float w = abs(gPhi) - gWaveAt;
        float fat = gCord * (1.0 + gWaveUp * exp(-3.0 * w * w));
        // Three plies: the phase runs once round the cord.
        float near_ = smoothstep(2.0, 1.2, e.x / fat);
        fat *= 1.0 - 0.16 * near_ * (0.5 - 0.5 * cos(3.0 * ph + 9.0 * gPhi));
        float d = (e.x - fat) * e.y;
        if (tap >= 0) {
            nor += kk * d;
            if (++tap > 3) break;
            continue;
        }
        // Has the ray gone through a film since the last step?
        float x = (ph - page) / (TK_TAU / 4.0);
        float cell = floor(x);
        if (was > -0.5 && through > 0.03) {
            float dp = ph - wasPh;
            dp -= TK_TAU * floor(dp / TK_TAU + 0.5);
            float to = (wasPh + dp - page) / (TK_TAU / 4.0), from = (wasPh - page) / (TK_TAU / 4.0);
            float edge = dp > 0.0 ? floor(to) : floor(from);
            if (floor(to) != floor(from) && abs(dp) < 2.2) {
                float which = mod(edge, 4.0);
                // Films 0, 2, 1, 3 come in that order.
                float order = which < 0.5 ? 0.0 : which < 1.5 ? 2.0 : which < 2.5 ? 1.0 : 3.0;
                float on = clamp(films - order, 0.0, 1.0);
                float s = clamp((edge - from) / (to - from), 0.0, 1.0);
                float l = exp(mix(wasAt.x, log(length(gF) + 1.0e-5), s));
                float dq = gPhi - wasAt.y;
                dq = wasAt.y + s * (dq - TK_TAU * floor(dq / TK_TAU + 0.5));
                // How square the ray meets it, from how fast the phase went by.
                float face = clamp(abs(dp) / max(t - wasT, 1.0e-3) * e.x * e.y, 0.0, 1.0);
                float thin = 1.0 - face;
                float depth = log(l + 0.02);
                float bands = 2.0 + 1.0 + 14.0 * k1 * k1;
                float v = depth * bands * 0.35 + 0.8 * thin + 0.12 * sin(3.0 * dq + gT);
                float lines = 0.5 + 0.5 * cos(TK_TAU * v);
                float band = min(sndSpectrum(clamp(0.55 + 0.16 * depth, 0.04, 0.95)), 1.0);
                float note = sndChroma(mod(order * 5.0 + 2.0, 12.0));
                vec3 c = ink(hue + 0.18 * order + 0.24 * v / bands + 0.30 * thin * thin);
                c = mix(c, ink(hue + 0.18 * order + 0.42), smoothstep(0.72, 0.97, lines) * 0.8);
                float rim = smoothstep(0.75, 1.0, thin);
                float thread = lines * lines * lines;
                float light = 0.035 + 0.30 * thread + 0.5 * band * band * thread + 0.50 * rim * rim + 0.12 * note * note;
                float fade = on * smoothstep(9.0, 3.0, wasT);
                film += through * fade * c * light;
                through *= 1.0 - fade * (0.10 + 0.12 * thread + 0.40 * rim);
            }
        }
        was = 1.0;
        wasPh = ph;
        wasT = t;
        wasAt = vec2(log(length(gF) + 1.0e-5), gPhi);
        if (d < 0.7 * pixel * t + 0.0005) {
            hit = true;
            at = p;
            cordPh = ph;
            cordPhi = gPhi;
            tap = 0;
            continue;
        }
        used += 1.0;
        glow += exp(-9.0 * max(d, 0.0) / e.y) * 0.012;
        t += min(d * 0.62, 0.17 * e.y);
    }

    // ---- the room ----
    float roomTurn = 0.13 * bars;
    mat3 room = mat3(cos(roomTurn), 0.0, sin(roomTurn), 0.0, 1.0, 0.0, -sin(roomTurn), 0.0, cos(roomTurn));
    float tilt = 0.6 + 0.3 * sin(0.21 * bars);
    room = room * mat3(1.0, 0.0, 0.0, 0.0, cos(tilt), sin(tilt), 0.0, -sin(tilt), cos(tilt));
    vec3 o = room * ro, dd = room * rd;
    dd = normalize(dd + 0.10 * sin(3.0 * dd.yzx + vec3(0.3, -0.2, 0.25) * gT));
    float half_ = 6.5 * (1.0 + 0.4 * uBackLayer);
    vec3 far = (half_ * (step(0.0, dd) * 2.0 - 1.0) - o) / (dd + 1.0e-5 * (step(0.0, dd) * 2.0 - 1.0));
    float tw = min(far.x, min(far.y, far.z));
    vec3 wp = o + dd * tw;
    vec2 wq = far.x == tw ? wp.yz : far.y == tw ? wp.zx : wp.xy;
    float side = far.x == tw ? 0.0 : far.y == tw ? 0.09 : 0.18;
    float px = pixel * tw * 0.6 / max(abs(far.x == tw ? dd.x : far.y == tw ? dd.y : dd.z), 0.15);
    vec4 pat = paper(wq * 0.62 + 0.5, px * 0.62);
    float wr = length(wp) - half_ * (1.0 + 0.75 * (1.0 - kick));
    float ring = exp(-1.2 * wr * wr) * gWaveUp;
    float stream = 0.5 + 0.5 * sin(0.9 * wp.x + 1.7 * sin(0.7 * wp.y + 0.3 * gT) + 1.1 * wp.z + 0.2 * gT);
    vec3 wall = ink(hue + 0.5 + side + 0.15 * stream) * (0.04 + 0.10 * stream);
    float roundness = clamp(0.55 - 0.55 * pat.y, 0.0, 1.0);
    vec3 cordC = ink(hue + 0.38 + side + 0.12 * pat.w + 0.08 * stream) * (0.05 + 0.42 * roundness * roundness);
    cordC += ink(hue + 0.75 + side) * smoothstep(0.30, 0.05, abs(pat.y + 0.35)) * 0.16;
    cordC += ink(hue + 0.12) * (1.6 * ring + 0.10) * smoothstep(0.55, 0.95, abs(pat.y));
    wall = mix(wall, cordC, smoothstep(0.0, 0.5, pat.x)) * (0.55 + 0.45 * pat.x);
    vec3 cn = abs(wp) / half_;
    float corner = max(min(cn.x, cn.y), max(min(cn.y, cn.z), min(cn.x, cn.z)));
    wall *= 1.0 - 0.75 * smoothstep(0.70, 1.0, corner);
    vec3 col = wall;

    if (hit) {
        nor = normalize(nor + 1.0e-9);
        float occ = clamp(1.2 - 0.9 * used / n, 0.15, 1.0);
        vec3 key = normalize(-0.5 * rt + 0.75 * cam[1] - 0.45 * fw);
        float dif = clamp(0.5 + 0.5 * dot(nor, key), 0.0, 1.0);
        dif *= dif;
        float lay = 3.0 * cordPh + 9.0 * cordPhi;
        float ply = 0.5 + 0.5 * cos(lay);
        float yarn = 0.5 + 0.5 * cos(5.0 * lay - 24.0 * cordPhi);
        float seat = 12.0 * fract(cordPhi / TK_TAU), s0 = floor(seat);
        float note = mix(sndChroma(mod(s0 * 7.0, 12.0)), sndChroma(mod((s0 + 1.0) * 7.0, 12.0)), smoothstep(0.0, 1.0, seat - s0));
        float h = hue + 0.52 + 0.10 * sin(cordPhi) + 0.08 * ply;
        vec3 base = ink(h);
        base = mix(vec3(dot(base, vec3(0.33))), base, 1.5) * (0.35 + 0.5 * ply) * (0.65 + 0.35 * yarn);
        base = max(base, 0.0);
        vec3 ref = reflect(rd, nor);
        float fres = pow(1.0 - clamp(-dot(nor, rd), 0.0, 1.0), 3.0);
        col = base * (0.10 + 0.95 * dif) * occ;
        col += base * note * note * 0.45;
        col += mix(ink(h + 0.2), vec3(1.0, 0.97, 0.9), 0.6) * pow(clamp(dot(ref, key), 0.0, 1.0), 26.0) * (0.6 + 0.4 * hat) * occ;
        col += ink(hue + 0.2) * fres * 0.4;
        float w = abs(cordPhi) - gWaveAt;
        col += ink(hue + 0.95) * 1.1 * gWaveUp * exp(-5.0 * w * w);
    }
    film = film / (1.0 + 0.45 * film);
    film = max(mix(vec3(dot(film, vec3(0.33))), film, 1.35), 0.0);
    col = col * through + film;
    col += ink(hue + 0.5) * glow * (0.5 + 0.5 * max(treb, 0.0) * pulse);

    col *= 1.0 - 0.5 * dot(vUv - 0.5, vUv - 0.5);
    col = max(mix(vec3(dot(col, vec3(0.3, 0.6, 0.1))), col, 1.18), 0.0) * 1.7;
    col = col / (1.0 + 0.55 * col);
    fragColor = vec4(grade(col), 1.0);
}

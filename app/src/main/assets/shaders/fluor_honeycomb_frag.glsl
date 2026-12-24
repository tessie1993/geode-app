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
//#include lib_strata
//#include lib_fluor

// Fluor Honeycomb: twelve-sided rooms in curved space, every edge a line of light and more rooms at every door than fit.
//
// Family: the hyperbolic honeycombs of dodecahedra. In the first, {5,3,4}, every corner of a room is a true right angle
// and eight rooms meet there; let the rooms swell and their corners sharpen, through {5,3,5} to {5,3,6}, whose corners
// lie at infinity, and past it the corners open. Space is the upper sheet of a hyperboloid: a point is (X, w) with w * w = 1 + X.X, and a wall
// is a plane through the origin. A ray lives in one room; where it goes out by a door it is mirrored in that wall and
// goes on in the same room, so a thousand rooms cost no more than one.
//
// ---- audio ------------------------------------------------------------------
//
//   bass         swells every room at once
//   kick         a shell of light runs outward from the eye, through door after door
//   snare        the tracery in the doors draws in and springs open
//   mids         turn the lamps on their axes
//   hats         sparks run along the lines on the frames
//   notes        each pair of facing doors is a note, and its tracery burns when it sounds
//   build        bar by bar: tracery grows into the doors, then a finer one in it, then the corners draw out to points
//   drop         a fall through the doors, room after room, while the corners run off to infinity and open on light
//   section      the hues
//
// ---- controls ---------------------------------------------------------------
//
//   PULSE Shell, TEXTURE Tracery, FLOW Lamps, TONE Glow, BUILD Frames, SPACE Rooms
//
// Speed runs the clocks. Morph sharpens the corners, Warp and Turbulence twist the frames, Formula turns the tracery
// from rings to stars, Spawn and Fractal bring in the finest work, Front layer lights the lines, Back layer the far
// rooms, Soft shadows darken the hollows, Escape colour spreads the hues from room to room, Detail the search.
//
// Written from the geometry of the hyperboloid; no code was taken from any published shader.

#define HC_TAU 6.2831853
#define HC_STEPS 110
#define HC_INKS 12
#define HC_DOORS 16

/** The six lines through the middles of facing doors. */
const vec3 HC_AXIS[6] = vec3[6](vec3(0.0, 1.0, 0.0), vec3(0.8944272, 0.4472136, 0.0), vec3(0.2763932, 0.4472136, 0.8506508),
    vec3(-0.7236068, 0.4472136, 0.5257311), vec3(-0.7236068, 0.4472136, -0.5257311), vec3(0.2763932, 0.4472136, -0.8506508));

vec3 gInk[HC_INKS];
float gSh, gCh;             // of the distance from the middle of a room to its doors
float gFrame, gRoll;        // the flat of a frame, and the round moulding on it
float gRing, gGrow, gFine, gStar, gGates;
float gTwist;
float gCage;
mat3 gSpin, gSpin2;

float oWall, oEdge, oCorner, oKind, oLine, oCage, oDeep;
int oAxis;
float oSide;

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0), c = max(1.0 - abs(x - 8.0 - k), 0.0);
    a.x += max(x - 11.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}
float arsinh(float x) { return log(x + sqrt(x * x + 1.0)); }
mat3 turn(vec3 k, float a) {
    float c = cos(a), s = sin(a);
    vec3 u = k * (1.0 - c);
    return mat3(u.x * k + vec3(c, s * k.z, -s * k.y), u.y * k + vec3(-s * k.z, c, s * k.x), u.z * k + vec3(s * k.y, -s * k.x, c));
}
float smin(float a, float b, float k) { float h = max(k - abs(a - b), 0.0) / k; return min(a, b) - 0.25 * h * h * k; }

/** The three largest of the six, by size: which doors are nearest. */
vec3 nearest(vec3 X) {
    vec3 m = vec3(-1.0);
    for (int i = 0; i < 6; i++) {
        float s = dot(HC_AXIS[i], X), v = abs(s);
        if (v > m.x) { m = vec3(v, m.xy); oAxis = i; oSide = s < 0.0 ? -1.0 : 1.0; }
        else if (v > m.y) m = vec3(m.x, v, m.y);
        else if (v > m.z) m.z = v;
    }
    return m;
}

/** The distance to what stands in a room, for a point (X, w) of the hyperboloid. */
float room(vec3 X, float w) {
    vec3 m = nearest(X);
    float a = arsinh(gSh * w - gCh * m.x), b = arsinh(gSh * w - gCh * m.y), c = arsinh(gSh * w - gCh * m.z);
    float wall = abs(a);
    oWall = a; oEdge = b; oCorner = c;
    // The frames: a flat round every door, and where two flats meet a round moulding with collars on it.
    float flat_ = max(wall - 0.030, b - gFrame) - 0.006;
    float along = c + gTwist * (b - wall);
    float collar = 0.5 + 0.5 * cos(34.0 * along);
    float mould = length(vec2(wall, b)) - gRoll * (1.0 + 0.16 * collar * collar * collar);
    float boss = length(vec3(wall, b, c)) - 2.0 * gRoll * (1.0 + 0.05 * cos(9.0 * atan(b - wall, c + 0.01)));
    float d = smin(smin(flat_, mould, 0.03), boss, 0.06);
    oKind = d == flat_ ? 0.0 : mould < flat_ + 0.01 ? 1.0 : 0.0;
    // Tracery in the plane of the door: bars from its corners, a five-sided ring, a chain of roundels, and a scalloped fringe.
    float u = c - b, wide = 0.013;
    float ringAt = gFrame + gRing;
    float star = max(0.62 * u - wide, b - ringAt);
    float hoop = abs(b - ringAt) - wide;
    vec2 cell = vec2(b - 0.5 * (gFrame + ringAt), 0.62 * (u - 0.17 * floor(u / 0.17 + 0.5)));
    cell = mix(cell, vec2(cell.x * 0.75 + abs(cell.y) * 0.9, 0.0), gStar);
    float round_ = abs(length(cell) - 0.36 * gRing) - 0.55 * wide;
    round_ = max(round_, max(gFrame - b, b - ringAt));
    float scal = abs(b - ringAt - 0.030 - 0.030 * abs(cos(26.0 * u))) - 0.28 * wide;
    float web = min(star, hoop);
    web = min(web, round_ + 0.05 * (1.0 - gGrow));
    web = min(web, scal + 0.05 * (1.0 - gFine));
    // In the drop, gate within gate stands in every door, as far in as leaves room to fall through.
    float gate = b - ringAt - 0.15 * clamp(floor((b - ringAt) / 0.15 + 0.5), 1.0, 2.0);
    web = min(web, abs(gate) - 0.6 * wide + 0.05 * (1.0 - gGates));
    oLine = web;
    web = max(web * 0.75, wall - 0.012 - 0.010 * smoothstep(0.0, -wide, web));
    if (web < d) { d = web; oKind = 2.0; }
    // The lamp in the middle: two cages of the same twelve sides, one within the other, turning opposite ways.
    float r = length(X), far_ = arsinh(r) - 1.35 * gCage;
    if (far_ > 0.10) d = min(d, far_);
    else {
        vec3 q = gSpin * X;
        vec3 k = vec3(-1.0);
        for (int i = 0; i < 6; i++) { float v = abs(dot(HC_AXIS[i], q)); if (v > k.x) k = vec3(v, k.xy); else if (v > k.y) k.y = v; }
        float cage = max(abs(k.x - gCage) - 0.07 * gCage, 0.75 * (k.x - k.y) - 0.10 * gCage);
        float big = k.x - k.y, bigIn = (k.x - gCage) / (0.07 * gCage);
        q = gSpin2 * X; k = vec3(-1.0);
        for (int i = 0; i < 6; i++) { float v = abs(dot(HC_AXIS[i], q)); if (v > k.x) k = vec3(v, k.xy); else if (v > k.y) k.y = v; }
        float cage2 = max(abs(k.x - 0.55 * gCage) - 0.05 * gCage, 0.75 * (k.x - k.y) - 0.07 * gCage);
        float core = r - 0.24 * gCage;
        cage = min(cage, min(cage2, core));
        if (cage < d) { d = cage; oDeep = cage < cage2 - 1e-5 ? bigIn : (k.x - 0.55 * gCage) / (0.05 * gCage); oCage = cage < cage2 - 1e-5 ? big : 1.8 * (k.x - k.y); oKind = core < cage2 + 1e-4 && core <= cage + 1e-4 ? 4.0 : 3.0;}
    }
    return d;
}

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
    float climb = SND_CLIMB, drop = smoothstep(0.0, 1.0, SND_IN_DROP);
    float pump = 2.0 * k0;

    float tone = 0.70 + 0.8 * (k3 - 0.5) + 0.17 * SND_SECTION_GLIDE * (1.0 - 0.6 * drop) + 0.020 * bars + 0.15 * drop;
    for (int i = 0; i < HC_INKS; i++) {
        float t = float(i) / float(HC_INKS);
        vec3 c = 0.5 + 0.5 * cos(HC_TAU * (vec3(0.0, 0.33, 0.67) + t + tone));
        c = mix(c, c * c * (3.0 - 2.0 * c), 0.8);
        c = mix(c, vec3(c.r * 0.9, c.g * 0.75, c.b + 0.25 * c.g), smoothstep(0.0, 0.7, c.g - max(c.r, c.b)));
        gInk[i] = mix(c, pal(t + tone), mix(0.25, 0.85, clamp(uPalLutMix, 0.0, 1.0)));
    }

    // 0.8085 makes the corners right angles, 0.994 sets five rooms round an edge, 1.084 sends the corners to infinity, and
    // past that they stand open.
    float sharp = clamp(0.30 * smoothstep(1.8, 3.6, climb) * (1.0 - drop) + 0.92 * drop + 0.6 * uMorph + 0.8 * (k5 - 0.5), -0.25, 1.0);
    float rho = 0.8085 + 0.39 * sharp + 0.030 * pump * (bass - 0.4);
    gSh = sinh(rho); gCh = cosh(rho);
    float size = rho / 0.8085;
    gFrame = mix(0.05, 0.19, k4) * size;
    gRoll = mix(0.020, 0.066, k4) * size;
    gFrame *= 1.0 - 0.45 * drop;
    float grow = smoothstep(-0.2, 1.2, climb), deep = clamp(uSpawn + uFractal, 0.0, 1.0);
    grow = max(grow, drop);
    gRing = (0.07 + 0.09 * grow + 0.06 * k1) * size * (1.0 - 0.25 * pump * 0.5 * snare);
    gGrow = clamp(grow * 1.2 * smoothstep(0.0, 0.35, k1) + 0.8 * max(k1 - 0.5, 0.0), 0.0, 1.0);
    gFine = clamp(max(smoothstep(0.8, 2.2, climb), drop) * smoothstep(0.1, 0.5, k1) + 1.6 * max(k1 - 0.5, 0.0) + deep, 0.0, 1.0);
    gStar = clamp(uFormula + drop, 0.0, 1.0);
    gGates = drop;
    gFine *= 1.0 - 0.9 * drop;
    gTwist = 0.8 * (uWarp + uTurbulence);
    gCage = 0.20 * size * (1.0 - 0.35 * drop) * (0.65 + 0.7 * k2);
    float spin = mix(0.0, 0.8, k2) * sin(0.21 * mt) + 0.42 * mt + 0.20 * bars;
    vec3 pole = normalize(vec3(0.5, 0.8, 0.3 + 0.5 * k2));
    gSpin = turn(pole, spin); gSpin2 = turn(normalize(vec3(0.7, -0.3, 0.6)), -1.4 * spin);

    // The eye goes from door to door along one axis and round each lamp on the way. A room further on is the same room turned
    // by half, so it never has to leave the first; in the drop four more rooms go by in every bar.
    float ph = SND_BAR_PHASE, along_ = 0.27 * bars + 0.12 + 4.0 * drop * (ph - 0.45 * sin(HC_TAU * ph) / HC_TAU);
    float k = floor(along_), f = 2.0 * (along_ - k) - 1.0, hand = 1.0 - 2.0 * mod(k, 2.0);
    float round_ = cos(1.5707963 * f); round_ = mix(round_ * round_, 0.45 + 0.55 * round_ * round_, drop);
    float swing = 0.37 * bars + 0.4;
    vec3 X = 0.42 * round_ * (1.0 - 0.15 * drop) * size * vec3(cos(swing), 0.0, sin(swing));
    float gaze = (0.75 + 0.45 * sin(0.83 * bars + 1.3)) * (1.0 - 0.62 * drop) + 0.05;
    float side = 0.9 * swing + 2.2 + 0.5 * sin(0.7 * bars);
    vec3 look = vec3(sin(gaze) * cos(side), cos(gaze), sin(gaze) * sin(side));
    float lean = 0.42 * bars + 0.5 * sin(0.6 * bars);
    vec3 head_ = vec3(cos(lean), 0.0, sin(lean));
    // Into the turned room.
    vec3 flip = vec3(hand, 1.0, hand);
    X *= flip; look *= flip; head_ *= flip;
    float w = sqrt(1.0 + dot(X, X));
    // Three directions at right angles in the curved space beside the lamp, then all of it slid along the axis.
    float ww = w * w;
    vec3 fw = look / sqrt(dot(look, look) - dot(look, X) * dot(look, X) / ww);
    vec3 up = head_ - fw * (dot(head_, fw) - dot(head_, X) * dot(fw, X) / ww);
    up /= sqrt(dot(up, up) - dot(up, X) * dot(up, X) / ww);
    vec3 low = cross(fw - X * dot(fw, X) / ww, up - X * dot(up, X) / ww);
    vec3 rt = low / sqrt(dot(low, low) - dot(low, X) * dot(low, X) / ww);
    float cs = cosh(f * rho), sn = sinh(f * rho);
    fw.y = fw.y * cs + dot(fw, X) / w * sn; up.y = up.y * cs + dot(up, X) / w * sn; rt.y = rt.y * cs + dot(rt, X) / w * sn;
    X.y = w * sn; w *= cs;
    float focal = uCamFocal * mix(0.72, 0.50, drop);
    vec3 rd = normalize(uCamBasis * vec3(uv, focal));
    vec3 V = rt * rd.x + up * rd.y + fw * rd.z;
    float px = 2.0 / (uResolution.y * max(focal, 0.2));

    int most = int(clamp(uSteps, 50.0, float(HC_STEPS)));
    int bits = k - 2.0 * floor(0.5 * k) > 0.5 ? 1 : 0, doors = 0;
    float gone = 0.0, hit = 0.0, sWall = 0.0, sEdge = 0.0, sCorner = 0.0, sKind = 0.0, sLine = 0.0, sCage = 0.0, sDeep = 0.0;
    int sAxis = 0;
    vec3 col = vec3(0.0), haze = vec3(0.0);
    float ring = 5.5 * (1.0 - sqrt(kick)), ringOn = pump * smoothstep(0.0, 0.30, kick) * smoothstep(1.0, 0.75, kick);
    for (int i = 0; i < HC_STEPS; i++) {
        if (i >= most) break;
        float d = room(X, w);
        if (oWall < 0.0) {
            if (++doors > HC_DOORS) break;
            // Mirrored in the wall it went out by.
            vec3 N = HC_AXIS[oAxis] * (oSide * gCh);
            float Vw = dot(X, V) / w, gx = gSh * w - dot(N, X), gv = gSh * Vw - dot(N, V);
            X += 2.0 * gx * N; V += 2.0 * gv * N;
            w = sqrt(1.0 + dot(X, X));
            float vx = dot(V, X) / w;
            V /= sqrt(max(dot(V, V) - vx * vx, 1e-6));
            bits ^= 1 << oAxis;
            continue;
        }
        float fine = px * sinh(min(gone, 6.0));
        if (d < 0.6 * fine + 0.0004) {
            hit = 1.0; sWall = oWall; sEdge = oEdge; sCorner = oCorner; sKind = oKind; sLine = oLine; sAxis = oAxis; sCage = oCage; sDeep = oDeep;
            break;
        }
        // Light hangs about the lines and the lamps.
        float s = min(0.80 * d, 0.35), off = length(vec2(oWall, oEdge));
        haze += ink(0.55 + 0.07 * float(oAxis) + 0.13 * float(bits & 1)) * s * exp(-0.42 * gone) * (0.16 * exp(-9.0 * off) + 0.10 * exp(-6.0 * arsinh(length(X))) );
        float ch = cosh(s), sh = sinh(s), Vw = dot(X, V) / w;
        vec3 X2 = X * ch + V * sh;
        V = V * ch + X * sh;
        X = X2; w = w * ch + Vw * sh;
        gone += s;
        if (gone > 5.0 + 1.4 * drop) break;
    }

    // Each door crossed turns the hue, whatever way round the ray came.
    float hue = 0.0;
    for (int i = 0; i < 6; i++) if (((bits >> i) & 1) == 1) hue += 0.05 + 0.028 * float(i);
    hue *= 0.5 + 0.8 * uEscapeColor;
    // The furthest rooms melt into one soft light.
    float melt = smoothstep(2.0 + 1.3 * drop, 4.2 + 1.7 * drop, gone);
    // In the drop the depth has its own colours: blue near by, then violet, then gold.
    hue -= drop * 0.155 * clamp(gone - 0.9, 0.0, 3.0);
    vec3 deepest = ink(0.62 - 0.24 * drop + mix(0.4 * hue * (1.0 - melt), hue - 0.25 * smoothstep(2.4, 4.4, gone), drop)) * (0.05 + (0.20 + 0.25 * drop) * melt + 0.10 * uBackLayer);
    // Where nothing stands, light comes in through the open corners.
    // Seen end on, the three walls there make triangles within triangles.
    float mid_ = clamp(3.0 * oWall / max(oWall + oEdge + oCorner, 1e-5), 0.0, 1.0), nest = abs(fract(5.0 * mid_ - 0.25 * tt) - 0.5) * 2.0;
    col = mix(deepest, ink(0.88 + hue) * (0.10 + 0.5 * mid_ * mid_ + 0.55 * smoothstep(0.55, 1.0, nest)) + vec3(0.9, 0.95, 1.0) * mid_ * mid_ * mid_ * mid_ * 0.8,
        drop * smoothstep(2.8, 4.6, gone) * exp(-0.16 * float(doors * doors)));
    if (hit > 0.5) {
        float e = max(0.0012, 0.7 * px * sinh(min(gone, 6.0)));
        vec3 g = vec3(0.0);
        for (int i = 0; i < 4; i++) {
            vec3 q = vec3(i == 0 || i == 3 ? 1.0 : -1.0, i == 2 || i == 3 ? 1.0 : -1.0, i == 1 || i == 3 ? 1.0 : -1.0), Y = X + q * e;
            g += q * room(Y, sqrt(1.0 + dot(Y, Y)));
        }
        // The slope as a direction of the curved space, and its size there.
        float gX = dot(g, X), gl = 1.0 / sqrt(max(dot(g, g) + gX * gX, 1e-9));
        vec3 N = (g + X * gX) * gl;
        g *= gl;
        float ndv = clamp(-dot(g, V), 0.0, 1.0), r = max(length(X), 1e-3);
        vec3 L = -X * w / r;
        float lamp = arsinh(r), lit = max(dot(g, L), 0.0) * exp(-0.9 * lamp) * 1.6 + 0.35 * ndv;
        vec3 R = V + 2.0 * ndv * N;
        float shine = pow(max(dot(R, L) - dot(R, X) * dot(L, X) / (w * w), 0.0), 24.0);
        float fine = px * sinh(min(gone, 6.0)), note = sndChroma(mod(2.0 * float(sAxis) + float(bits & 1), 12.0));
        note = note * note * live * pump;
        float shock = ringOn * exp(-3.0 * (gone - ring) * (gone - ring));
        float hollow = mix(1.0, smoothstep(0.0, 0.05, abs(sWall)) * 0.6 + 0.4, uShadow);
        if (sKind < 1.5) {
            // Frames: dark, with three sizes of line let into them.
            float ang = atan(sEdge, abs(sWall)) / 1.5707963, m = sEdge / gFrame;
            float t1 = smoothstep(0.035 + fine / gFrame, 0.0, abs(m - 0.80));
            float dash = abs(fract(sCorner / 0.095) - 0.5) * 2.0;
            float t2 = smoothstep(0.10 + fine * 22.0, 0.0, abs(length(vec2((m - 0.60) * gFrame, 0.0475 * dash)) - 0.024) / 0.024) * smoothstep(0.05, 0.02, fine);
            float t3 = smoothstep(0.55, 0.95, abs(fract(sCorner / 0.0119) - 0.5) * 2.0) * smoothstep(0.86, 0.90, m) * smoothstep(0.006, 0.002, fine);
            float run = smoothstep(0.80, 1.0, fract(1.2 * sCorner - 0.35 * tt + 0.17 * float(sAxis)));
            vec3 body = ink(0.05 + hue);
            col = body * body * (0.015 + 0.42 * lit) * hollow;
            if (sKind > 0.5) {
                float collar = 0.5 + 0.5 * cos(34.0 * sCorner), inlay = smoothstep(0.30, 0.0, abs(ang - 0.5));
                col = mix(col, ink(0.12 + hue) * (0.04 + 0.55 * lit), 0.6);
                col += ink(0.50 + hue) * (0.45 + 0.55 * collar) * inlay * (1.15 + 0.8 * uFrontLayer);
            }
            col += ink(0.42 + hue) * t1 * (0.95 + 1.6 * run * hat + 0.6 * uFrontLayer) + ink(0.30 + hue) * t2 * 0.60 + ink(0.18 + hue) * t3 * 0.35;
        } else if (sKind < 2.5) {
            vec3 body = ink(0.28 + hue);
            float edge = smoothstep(0.9, 0.2, ndv);
            float thread = exp(-pow((sLine + 0.0085) / (0.0040 + 0.6 * fine), 2.0)) * smoothstep(0.03, 0.006, fine);
            col = body * body * (0.05 + 0.30 * lit + 0.30 * edge) + ink(0.40 + hue) * thread * (0.75 + 0.6 * uFrontLayer) + mix(body, ink(0.40 + hue), 0.5) * note * (0.20 + 0.8 * edge + 2.0 * thread);
        } else if (sKind < 3.5) {
            // The bars of the cages: dark in the middle, lit along both their edges.
            vec3 body = ink(0.80 + hue);
            float rim = smoothstep(0.60, 1.0, abs(sCage) / (0.133 * gCage)) * smoothstep(0.35, 1.0, abs(sDeep)), grain = 0.5 + 0.5 * cos(sCage / gCage * 160.0);
            col = body * body * (0.05 + 0.35 * ndv) * (0.6 + 0.4 * grain) + mix(ink(0.95 + hue), vec3(1.0), 0.1) * rim * 1.1 + body * pow(1.0 - ndv, 3.0) * 0.5;
        } else col = mix(ink(0.90 + hue), vec3(1.0), 0.35) * (0.9 + 0.6 * kick * pump);
        col += vec3(1.0, 0.95, 0.9) * shine * 0.5;
        col += ink(0.70 + hue) * shock * (0.35 + 0.6 * ndv);
        col = mix(deepest, col, exp(-0.42 * max(gone - 0.6, 0.0) * mix(1.0, 0.42, drop)) * (1.0 - melt));
    }
    col += haze * (1.6 + 0.8 * uBackLayer) * (1.0 + 0.5 * ringOn);

    col *= 0.6 + 0.4 * clamp(uIntensity, 0.0, 2.0);
    col = max(col, 0.0) * 1.35;
    col = col / (1.0 + 0.55 * max(col.r, max(col.g, col.b)));
    fragColor = vec4(grade(col * 1.25), 1.0);
}

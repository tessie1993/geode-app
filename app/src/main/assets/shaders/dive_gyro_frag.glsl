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

// Dive Gyro: a dive into a gyroscope whose hub is a smaller gyroscope, whose hub is a smaller one, without end.
//
// Fractal family: a self-similar chain of turns. Every ring hangs in the one outside it by an axle a part-turn
// round from the last, and is the same step smaller; the way it hangs is the product of all the tilts outside it, so one ring
// leaning carries everything within. The flight falls toward the middle for ever: a ring grows, the eye goes through
// it, and the frame leans over (as the pilot leans) to go through the next one squarely. The tilts swing at whole
// ratios 1 : 2 : 3 : 4 and so fall into step and out again. On the rims hang links, and in each link a smaller link.
// The sky is a ball of great circles folded over one another and hung in the same gimbals; the metal mirrors it.
//
// ---- audio ------------------------------------------------------------------
//
//   bass         widens the hoops and swells the links; its clock drives the fall and spins the rims
//   kick         a ring of light bursts from the hub outward, each hoop thickening as it passes
//   snare        knocks every gimbal a notch over
//   hats         light the graduations, the rails and the glow
//   notes        each lights the hoops that have its number
//   mids         swing the gimbals and the sky
//   build        bar by bar another hoop comes out of every hoop on either side, until each is a globe of parallels
//   drop         the hoops close again and their links grow until they are laced: garlands of chain within garlands
//   section      the colours
//
// ---- controls ---------------------------------------------------------------
//
//   PULSE Shock, TEXTURE Engraving, FLOW Precession, TONE Enamel, BUILD Hoops, SPACE Distance
//
// Speed runs the clocks. Morph tilts every gimbal, Warp and Turbulence bend the sky, Spawn sets the rings closer,
// Fractal takes hoops out of the hoops, Front layer adds glow, Back layer lights the sky, Detail the search.
//
// Written from the geometry; no code was taken from any published shader.

#define GY_TAU 6.2831853
#define GY_STEPS 88
#define GY_RINGS 10
#define GY_INKS 16

vec3 gInk[GY_INKS];
vec2 gTilt[GY_RINGS + 1];   // cos and sin of each ring's tilt in the one round it
vec2 gAxle[4];
float gSpun[GY_RINGS];      // how far each has spun about its own axis
float gFirst;               // the number of the outermost ring drawn
float gOuter;               // and its size
float gStep;                // each ring is this much smaller
mat3 gFrame;                // from the flight's own frame to the outermost ring's
float gFan;                 // how many hoops have come out of each on either side
float gSpread;
float gLink;                // how large the links on the rim are
float gBand;
float gTeeth;
float gRing;
float gRingOn;
vec3 gEye;

float oRing;
float oPart;
vec3 oAt;

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 16.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0), c = max(1.0 - abs(x - 8.0 - k), 0.0), d = max(1.0 - abs(x - 12.0 - k), 0.0);
    a.x += max(x - 15.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c + mat4x3(gInk[12], gInk[13], gInk[14], gInk[15]) * d;
}
mat2 turn(vec2 cs) { return mat2(cs.x, cs.y, -cs.y, cs.x); }
mat2 rot(float a) { return turn(vec2(cos(a), sin(a))); }
float odd(float j) { return mod(j, 2.0); }

/** Where on ring j - 1 the axle of ring j sits, turned from its own: the four add up to nothing, so the flight never rolls over. */
float axle(float j) {
    float k = mod(j, 4.0);
    return k < 0.5 ? 1.95 : (k < 1.5 ? -1.20 : (k < 2.5 ? 1.20 : -1.95));
}

/** Into the next ring's frame, a gimbal within a gimbal: round to its axle, then tilted about it. */
vec3 hang(vec3 q, vec2 cs, float j) {
    vec2 a = gAxle[int(mod(j, 4.0))];
    q.xy = turn(a) * q.xy;
    q.yz = turn(vec2(cs.x, -cs.y)) * q.yz;
    return q;
}
/** And out again, all of the way or some of it. */
vec3 unhang(vec3 q, float tilt, float j, float some) {
    q.yz = rot(tilt * some) * q.yz;
    q.xy = rot(-axle(j) * some) * q.xy;
    return q;
}

float map(vec3 p, float foot) {
    float rp = length(p);
    vec3 q = gFrame * p;
    float R = gOuter, best = 1e3;
    // What comes close to the eye goes thin, so nothing is ever cut open.
    float slim = smoothstep(0.12, 0.75, length(p - gEye));
    float ringAt = gRingOn * exp(-9.0 * pow(log(rp + 1e-3) - gRing, 2.0));
    for (int i = 0; i < GY_RINGS; i++) {
        float j = gFirst + float(i);
        q = hang(q, gTilt[i], j);
        // A ring lies in a shell of its own: most of them need no look.
        float reach = 0.10 + 1.15 * gLink;
        if (rp - R * (1.0 + reach) > best) break;
        float shell = max(rp - R * (1.0 + reach), R * (1.0 - reach) - rp);
        if (shell > max(0.12 * R, 0.0)) best = min(best, shell);
        else if (shell < best) {
            vec3 u = q / R;
            float kind = mod(j, 3.0);
            float rho = length(u.xy);
            // Hoops that come out of the ring on either side of it, up and down the ball it belongs to.
            if (gFan > 0.01) {
                // The outermost pair is still on its way out, so the nearest is looked for among whole ones and that one.
                float x = atan(u.z, rho) / gSpread, whole = floor(gFan);
                float k = abs(x) > 0.5 * (whole + gFan) ? gFan : min(floor(abs(x) + 0.5), whole);
                k = x < 0.0 ? -k : k;
                vec2 c = rot(-k * gSpread) * vec2(rho, u.z);
                u.xy *= c.x / max(rho, 1e-4);
                rho = c.x; u.z = c.y;
            }
            float hull = length(vec2(rho - 1.0, u.z)) - reach;
            if (hull > 0.05) { best = min(best, hull * R); R /= gStep; continue; }
            float a = atan(u.y, u.x) + gSpun[i];
            float n = 12.0 + 4.0 * kind;
            // The hoop, cut into teeth.
            float te = a * n * (2.0 + 0.5 * kind) / GY_TAU;
            // What is finer than a pixel or two melts into its mean, here and in the colours.
            float seen = foot / (R * rho);
            float tooth = mix(0.65, smoothstep(0.06, 0.38, abs(fract(te) - 0.5)), smoothstep(0.14, 0.05, seen * n * (2.0 + 0.5 * kind) / GY_TAU));
            vec2 c = vec2(rho - 1.0 - 0.018 * gTeeth * tooth * (kind - 0.8), u.z);
            float w = gBand * (kind < 0.5 ? 1.5 : (kind < 1.5 ? 0.8 : 1.0));
            vec2 bx = abs(c) - vec2(0.016 + 0.010 * ringAt, w * slim);
            float d = length(max(bx, 0.0)) + min(max(bx.x, bx.y), 0.0) - 0.006;
            // Rails on its edges.
            float rail = length(vec2(c.x, abs(c.y) - w * slim)) - 0.015 * slim;
            float part = rail < d ? 1.0 : 0.0;
            d = min(d, rail);
            // Links hung on the rim, each through its neighbours when they are large enough.
            float cell = GY_TAU / n;
            float at = a / cell, base = floor(at + 0.5), side = at > base ? 1.0 : -1.0;
            vec3 l = vec3(0.0);
            float show = smoothstep(5.0, 13.0, gLink * R / foot);
            d -= 0.30 * gLink * (1.0 - show);
            for (int s = 0; s < 2 && show > 0.02; s++) {
                float id = base + float(s) * side;
                float al = a - id * cell;
                vec3 v = vec3(rho * cos(al) - 1.0, rho * sin(al), u.z);
                float lean = 0.75 * (odd(id) < 0.5 ? 1.0 : -1.0) * smoothstep(0.10, 0.16, gLink) + 0.4 * gSpun[i];
                v.xz = rot(lean) * v.xz;
                float big = show * gLink * (1.0 + 0.14 * ringAt);
                float rv = length(v.xy);
                float e = length(vec2(rv - big, v.z)) - (0.12 * big + 0.004) * slim;
                // And a smaller link in the link.
                v.xz = rot(0.9 + 1.3 * gSpun[i]) * v.xz;
                e = min(e, length(vec2(length(v.xy) - 0.62 * big, v.z)) - 0.075 * big * slim);
                if (e < d) { d = e; part = 2.0; l = v / big; }
            }
            d *= R * 0.8;
            if (d < best) { best = d; oRing = j; oPart = part; oAt = part > 1.5 ? l : vec3(a, c); }
        }
        R /= gStep;
    }
    return max(best, 0.10 - length(p - gEye));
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
    float bt = uSoundTimeSped.x, mt = uSoundTimeSped.y;
    float bars = SND_BAR_COUNT + SND_BAR_PHASE;
    float held = SND_IN_BUILD, climb = SND_CLIMB, open_ = SND_IN_DROP;
    float sect = SND_SECTION_GLIDE;
    float pump = 2.0 * k0;

    float tone = -0.27 + 0.7 * (k3 - 0.5) + 0.13 * sect + 0.03 * bars - 0.022 * climb * held + 0.22 * open_;
    for (int i = 0; i < GY_INKS; i++) {
        float t = float(i) / float(GY_INKS);
        vec3 c = 0.5 + 0.5 * cos(GY_TAU * (vec3(0.0, 0.28, 0.60) + t + tone));
        c = mix(c, c * c * (3.0 - 2.0 * c), 0.8);
        gInk[i] = mix(c, pal(t + tone), mix(0.25, 0.85, clamp(uPalLutMix, 0.0, 1.0)));
    }

    // The dive: every ring grows, passes round the eye and is gone, and the next one stands in its place.
    gStep = mix(1.75, 1.36, k4) - 0.05 * uSpawn;
    float Z = 0.72 * bars + 0.30 * bt + 0.25 * uCamDolly;
    float m = floor(Z), f = Z - m;
    gFirst = m - 2.0;
    gOuter = pow(gStep, f + 2.0);
    float swing = 1.0 - 0.12 * smoothstep(0.0, 3.0, climb) * held - 0.25 * open_;
    for (int i = 0; i < 4; i++) gAxle[i] = vec2(cos(axle(float(i))), sin(axle(float(i))));
    float th[GY_RINGS + 1];
    for (int i = 0; i <= GY_RINGS; i++) {
        float j = gFirst + float(i);
        float r = 1.0 + mod(j, 4.0);        // whole ratios: they come round to one plane together
        float s = odd(floor(j * 0.5)) < 0.5 ? 1.0 : -1.0;
        th[i] = s * (swing * (0.6 + 0.8 * k2) * (0.78 + 0.50 * sin(0.16 * mt * r + 0.35 * bars + 0.9 * j)) + 0.16 * pump * snare + 0.5 * uMorph);
        gTilt[i] = vec2(cos(th[i]), sin(th[i]));
        if (i < GY_RINGS) gSpun[i] = s * (0.21 * bt + 0.10 * bars) * r * 0.6 * (0.5 + k2);
    }
    // The flight's own frame leans from the ring it has just come through to the next, so it threads each one.
    float e = smoothstep(0.12, 1.0, f);
    vec3 X = vec3(1.0, 0.0, 0.0), Y = vec3(0.0, 1.0, 0.0), W = vec3(0.0, 0.0, 1.0);
    for (int c = 0; c < 3; c++) {
        vec3 v = c == 0 ? X : (c == 1 ? Y : W);
        v = unhang(v, th[3], m + 1.0, e);
        v = unhang(v, th[2], m, 1.0);
        v = unhang(v, th[1], m - 1.0, 1.0);
        v = unhang(v, th[0], m - 2.0, 1.0);
        if (c == 0) X = v; else if (c == 1) Y = v; else W = v;
    }
    gFrame = mat3(X, Y, W);

    gFan = 0.55 * climb * held + 1.5 * uFractal;
    gSpread = 0.27;
    gLink = mix(0.055, 0.105, k1) + 0.02 * pump * bass + 0.24 * open_;
    gBand = (0.075 + 0.05 * pump * (bass - 0.4)) * mix(0.4, 1.6, k4) * (1.0 - 0.72 * open_) * (1.0 - 0.45 * clamp(gFan, 0.0, 1.0));
    gTeeth = 2.0 * k1;
    gRing = mix(1.1, -2.6, kick);
    gRingOn = pump * smoothstep(0.02, 0.35, kick);

    float sway = 0.55 * bars;
    float back = mix(1.10, 1.75, k5) * mix(1.18, 1.0, smoothstep(0.45, 1.0, uSceneView.x)) * (1.0 + 0.25 * open_);
    vec3 ro = vec3(0.30 * sin(sway), 0.24 * cos(0.7 * sway), -1.0);
    ro = normalize(ro) * back;
    vec3 at = vec3(0.32 * sin(0.8 * sway + 2.0), 0.22 * sin(0.6 * sway), 0.0) * (1.0 - 0.5 * open_);
    vec3 fw = normalize(at - ro);
    float roll = 0.35 * sin(0.45 * bars);
    vec3 rt = normalize(cross(vec3(sin(roll), cos(roll), 0.0), fw));
    vec3 up = cross(fw, rt);
    float focal = uCamFocal * mix(0.95, 0.6, k5);
    vec3 rd = normalize(mat3(rt, up, fw) * (uCamBasis * vec3(uv, focal)));
    float px = 2.0 / (uResolution.y * max(focal, 0.2));
    gEye = ro;

    float most = clamp(uSteps * 0.62, 40.0, float(GY_STEPS));
    float t = 0.1, hitT = -1.0, used = 0.0, eps = 0.001, air = 1.0, halo = 0.0, haloHue = 0.0;
    vec3 nrm = vec3(0.0), p = ro, base = ro, loc = vec3(0.0);
    float ringJ = 0.0, part = 0.0;
    int tap = -1;
    for (int i = 0; i < GY_STEPS + 6; i++) {
        vec3 kx = vec3(0.0);
        if (tap >= 0) {
            kx = vec3(tap == 0 || tap == 3 ? 1.0 : -1.0, tap == 2 || tap == 3 ? 1.0 : -1.0, tap == 1 || tap == 3 ? 1.0 : -1.0);
            p = tap == 4 ? base + nrm * 0.07 * length(base) : base + kx * eps;
        } else p = ro + rd * t;
        float d = map(p, px * t);
        if (tap >= 0) {
            // The fifth look is for the open air over the place.
            if (tap == 4) { air = clamp(d / (0.07 * length(base)), 0.0, 1.0); break; }
            nrm += kx * d;
            if (++tap > 3) nrm = normalize(nrm);
            continue;
        }
        used += 1.0;
        float rp = length(p);
        float g = exp(-max(d, 0.0) / (0.035 * rp + 0.002)) * 0.05;
        halo += g;
        haloHue += g * oRing;
        // The longer the search has gone on, the sooner it is content: a grazed edge is a surface, not a hole.
        if (d < px * t * (0.5 + 0.12 * max(used - 26.0, 0.0)) + 0.0002) {
            hitT = t; base = p; tap = 0; eps = 1.6 * px * t + 0.0002;
            loc = oAt; ringJ = oRing; part = oPart;
            continue;
        }
        t += d;
        if (t > 6.5 || used > most) break;
    }

    // The sky is a ball of great circles folded over one another, hung in the same gimbals.
    vec3 look = rd;
    if (hitT > 0.0) { look = reflect(rd, nrm); }
    vec3 v = gFrame * look;
    v += 0.10 * (1.0 + uWarp + uTurbulence) * sin(3.0 * v.yzx + vec3(0.4 * mt, 1.0 - 0.3 * mt, 2.0));
    float near1 = 1.0, near2 = 1.0, par = 0.0, amp = 1.0;
    for (int i = 0; i < 6; i++) {
        v = hang(v, gTilt[i + 3], gFirst + float(i) + 3.0);
        float z = abs(v.z) * amp;
        if (i < 3) near1 = min(near1, z); else near2 = min(near2, z);
        par += v.z > 0.0 ? 1.0 : 0.0;
        v = abs(v) - vec3(0.28, 0.24, 0.12);
        v *= 1.25; amp /= 1.25;
    }
    float flow = sin(3.0 * v.x + 0.5 * mt) + sin(3.7 * v.y - 0.4 * mt) + sin(2.9 * v.z);
    float bands = 0.5 + 0.5 * sin(4.0 * flow + 2.0 * length(v));
    float blur = hitT > 0.0 ? px * hitT / length(base) / max(dot(nrm, -rd) * sign(dot(nrm, -rd)), 0.2) : 0.0;
    // A thin round thing throws back the whole sky within a pixel or two: what it shows is its mean.
    if (hitT > 0.0) blur = max(blur, 0.35 * px * hitT / length(base) / (part > 1.5 ? 0.12 * gLink : (part > 0.5 ? 0.015 : 0.25)));
    float soft = hitT > 0.0 ? 0.03 + 3.0 * blur : px * 1.5, crisp = smoothstep(0.10, 0.02, blur);
    bands = mix(0.6, bands, crisp);
    vec3 sky = ink(0.54 + 0.05 * flow * crisp + 0.02 * par * crisp) * (0.17 + 0.34 * bands * bands) * (1.0 + 0.7 * uBackLayer);
    float lace = abs(fract(1.2 * flow + 1.5 * length(v)) - 0.5);
    sky *= mix(0.85, 0.55 + 0.45 * smoothstep(0.03, 0.10 + 6.0 * soft, lace), crisp);
    sky += ink(0.42 + 0.04 * par) * (smoothstep(0.005 + soft, 0.0, near1) * 0.75 * crisp + 0.20 * exp(-26.0 * near1));
    sky += ink(0.66) * (smoothstep(0.004 + soft, 0.0, near2) * 0.45 * crisp + 0.10 * exp(-30.0 * near2));
    // The hub, which is always a smaller gyroscope: only its light comes out.
    float mid = length(cross(rd, -normalize(ro)));
    // It shines in points, as a cut stone does.
    vec2 hs = vec2(dot(rd, rt), dot(rd, up)) - vec2(dot(normalize(-ro), rt), dot(normalize(-ro), up));
    float ha = atan(hs.y, hs.x) + 0.15 * mt;
    float rays = pow(abs(cos(2.5 * ha)), 24.0) + 0.6 * pow(abs(cos(5.0 * ha + 0.6)), 40.0);
    float star = rays * exp(-9.0 * mid) * (1.0 + 0.6 * kick * pump) + exp(-20.0 * mid);
    vec3 hub = ink(0.10) * (exp(-26.0 * mid) * 1.2 + exp(-4.0 * mid) * 0.34) * (dot(rd, ro) < 0.0 ? 1.0 : 0.0) * (0.7 + 0.5 * kick * pump);

    vec3 col;
    if (hitT > 0.0) {
        float rp = length(base);
        vec3 toHub = -base / rp;
        float hl = dot(nrm, toHub);
        float key = max(dot(nrm, normalize(vec3(0.5, 0.7, -0.6))), 0.0);
        float who = sndChroma(mod(ringJ * 5.0, 12.0)); who = who * who * live;
        float ringAt = gRingOn * exp(-9.0 * pow(log(rp + 1e-3) - gRing, 2.0));
        float hue = 0.01 + 0.035 * mod(ringJ, 4.0);
        float wide = px * hitT / rp / max(dot(nrm, -rd), 0.2);
        vec3 metal = part > 1.5 ? ink(0.50 + 0.5 * hue + (0.02 - 0.49) * open_) : (part > 0.5 ? 0.7 * ink(0.86 + 0.12 * held) : ink(hue));
        float cut = 0.0;
        if (part < 0.5) {
            // Enamel between two rails, ruled as an instrument is: degrees, and degrees of degrees.
            float n = 12.0 + 4.0 * mod(ringJ, 3.0);
            float a = loc.x / GY_TAU * n;
            float zed = loc.z / max(gBand, 0.01);
            float w = wide * n / GY_TAU;
            float l1 = smoothstep(0.03 + 1.5 * w, 0.0, 0.5 - abs(fract(a) - 0.5)) * smoothstep(0.25, 0.05, w);
            float l2 = smoothstep(0.08 + 7.0 * w, 0.0, 0.5 - abs(fract(a * 5.0) - 0.5)) * smoothstep(0.30, 0.40, zed) * smoothstep(0.05, 0.012, w) * 0.6;
            float wave = abs(zed + 0.35 - 0.5 * sin(GY_TAU * a) * sin(GY_TAU * a * 0.5));
            float l3 = smoothstep(0.10 + w * 5.0, 0.0, wave) * smoothstep(0.15, 0.03, w);
            cut = max(max(l1, l2), l3 * min(2.0 * k1, 1.0));
            float saw = abs(fract(a * 0.5) - 0.5) * 2.0;
            metal = mix(metal, 0.30 * metal, 1.4 * mix(0.5, smoothstep(0.5 - 0.1 - w, 0.5 + 0.1 + w, saw), smoothstep(0.35, 0.1, w)) * k1);
        }
        if (part > 1.5) {
            // Links are twisted from two cords.
            float a = atan(loc.y, loc.x), b = atan(loc.z, length(loc.xy) - 0.9);
            float cord = sin(2.0 * a + 2.0 * b);
            float fine = smoothstep(0.35, 0.08, wide * 3.0 / max(gLink, 0.03));
            metal = mix(mix(metal, ink(0.54 + 0.5 * hue - 0.6 * open_), 0.5), mix(ink(0.58 + 0.5 * hue - 0.72 * open_), metal, smoothstep(-0.25, 0.25, cord)), fine);
            cut = 0.8 * fine * smoothstep(0.16, 0.0, abs(cord)) * 0.6;
        }
        // The build is the calmest in colour: dark metal, one cool family of links, gold only on the rails.
        metal *= mix(vec3(1.0), part > 1.5 ? vec3(0.60) : vec3(0.70), held);
        float fres = pow(1.0 - max(dot(nrm, -rd), 0.0), 4.0) * smoothstep(0.30, 0.05, blur);
        float ao = 0.25 + 0.75 * air;
        col = metal * metal * (0.04 + 0.42 * key + 0.42 * max(hl, 0.0)) * ao;
        col += sky * (0.9 + 1.6 * k3) * mix(metal, vec3(1.0), 0.05 + 0.6 * fres) * 1.1;
        col += ink(0.10) * max(hl, 0.0) * 0.25;
        col += vec3(1.0, 0.95, 0.85) * pow(max(dot(look, normalize(vec3(0.5, 0.7, -0.6))), 0.0), 30.0) * 0.6 * smoothstep(0.06, 0.012, blur);
        col += mix(ink(0.10), vec3(1.0, 0.9, 0.7), 0.2) * cut * (0.26 + 0.7 * hat) * ao;
        if (part > 0.5 && part < 1.5) col += ink(0.86 + 0.12 * held) * (0.12 + 0.6 * hat) * smoothstep(0.03, 0.006, wide);
        col += metal * (0.35 * who * pump + 0.45 * ringAt);
        col = mix(hub + sky * 0.5, col, smoothstep(0.03, 0.22, rp));
    } else col = sky + hub;
    halo = min(halo, 1.0);
    col += ink(0.10) * halo * (0.20 + 0.25 * hat + 0.3 * gRingOn * 0.5) * (1.0 + 0.5 * uFrontLayer);
    if (hitT > 0.0) col += hub * 0.25;
    col += mix(ink(0.08), vec3(1.0, 0.92, 0.75), 0.4) * star * 0.9;

    col *= 0.6 + 0.4 * clamp(uIntensity, 0.0, 2.0);
    col = max(col, 0.0) * 1.35;
    col = col / (1.0 + 0.55 * max(col.r, max(col.g, col.b)));
    fragColor = vec4(grade(col * 1.25), 1.0);
}

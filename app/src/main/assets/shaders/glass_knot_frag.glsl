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
#define GLASS_ENVS (GLASS_ENV_BIT_FRACTAL)
//#include lib_glass

// Glass Knot: a knot blown in glass, and the soap that hangs on it.
//
// Family: algebraic knots. On the three-sphere in the plane of two complex numbers z and w, the zeros of
// f = z^p + w^q are the (p, q) torus knot, and the places where f has one given phase are a surface whose whole edge
// is the knot: a soap film. All the phases together are the pages of an open book bound along the knot, and they fill
// space, so the films run out past the edge of the frame. Turn the phase and the pages turn.
//
// RETYING: one f glides into the next, and on the way strands meet, join and part (knField).
// STRAND WITHIN STRAND: f*f - c z z w is zero on two threads wound about the old one, and the same again on four:
// iterated torus knots, a rope of ropes. c grows with the build and the rope opens.
// KNOTS ON THE KNOT: small torus knots are tied round the rope and slide along it (knGlass).
// All of it hangs in a sphere of four directions, and that sphere can be turned: then the knot goes through infinity
// and comes back round the eye.
// The glass is blown with two sleeves of canes, one in the other; the look is bent into it and finds them there.
//
// ---- audio ------------------------------------------------------------------
//
//   bass       thickness of the glass; and it carries the turn through the fourth direction
//   kick       a bulge runs along the strands, and a ring over the films
//   snare      the pages snap on by half a page
//   notes      each page is a note, and glows; the hues turn with the harmony
//   mids       swirl the soap
//   treble     fine rainbow lines in the films; hats run beads of light along the two threads
//   pitch      the height of the light
//   build      bar by bar: another knot, the rope opens to two, to four, the films close in
//   drop       a cable, six cords laid round a core, tied five times round and seen along its axis; its hole holds
//              the same knot smaller, that one's the next, and the look sinks through them
//   section    other knots, other hues
//
// ---- controls ---------------------------------------------------------------
//
//   PULSE    Heartbeat     how far the beat swells the glass, drives the bulge along it and rocks the eye in the drop
//   TEXTURE  Strands       one smooth rope of glass .. ropes of ropes with twisted canes in them
//   FLOW     Sway          still strands and even films .. strands that sway, films stirred to marbling
//   TONE     Film          clear air between the strands .. thick bright soap; turns the hues
//   BUILD    Knot          runs on through the knots, simple to hard; in the drop winds them against each other
//   SPACE    Turn-over     the knot far and whole .. turned through the fourth direction round the eye; the eye far .. close
//
// Speed runs the clocks. Complexity (Morph) goes on through the knots, Warp and Turbulence stir the soap, Intensity the
// light. Spawn adds pages, Fractal opens the rope, Front layer the glass's thickness, Back layer how far the films
// reach; Detail (steps) how far a look is followed.
//
// Written from the mathematics (Milnor's fibration); no code was taken from any published shader.

#define KN_INKS 12
#define KN_STEPS 112
#define KN_NEST 2.25    // each knot of the drop is e^this times the next, which sits in its hole

vec3 gInk[KN_INKS];
ivec4 gTie;       // p, q of the knot, and of the one it is turning into
float gRetie;
int gTieQ;        // the drop's own knot: five times one way, this many times the other
float gDrop;
float gZoom;      // how far the look has sunk through the knots of the drop
float gNest;      // which of them, and how large it is
float gScale;
float gCable;     // how far the cords of the cable lie from its core
float gRound;     // the angle round the strand
float gCord;      // which cord it is
float gBend;      // how far the strands sway
float gWind;      // how the knots of the drop are wound against each other
float gSplit;     // how far the rope opens, once and twice
float gSplit2;
mat2 gOver;       // the turn through the fourth direction
mat2 gOver2;
float gGlass;     // thickness
float gRun;       // the bulge
float gRunOn;
float gSwim;
float gStir;
vec3 gKey;

// What knField found.
vec2 gF;          // the value of f
vec4 gS;          // the place on the three-sphere: z, w
float gBig;       // how many times larger things are drawn there
float gMid;       // the way to the middle of the nearest strand
float gFat;       // the glass's thickness there
vec2 gRope;       // the way to the middle of the whole rope, and the angle round it
float gTied;      // 1 where the small knot is nearer than the strand
float gLoop;      // the size of the small knots
float gSlide;
float gRopeFat;   // how thick the rope is with its strands apart
mat2 gFlow;       // the turn that carries the strands through the middle and out round the rim

vec3 knInk(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0), c = max(1.0 - abs(x - 8.0 - k), 0.0);
    a.x += max(x - 11.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}

vec2 knMul(vec2 a, vec2 b) { return vec2(a.x * b.x - a.y * b.y, a.x * b.y + a.y * b.x); }

/** The place on the three-sphere, turned. */
vec4 knSphere(vec3 p) {
    float r2 = dot(p, p);
    vec4 s = vec4(2.0 * p, r2 - 1.0) / (1.0 + r2);
    s.xw = gOver * s.xw;
    s.yz = gOver2 * s.yz;
    s.zw = gFlow * s.zw;
    return s;
}

/** The way to the glass from p, about; the gradient of f is worked out along with it. */
float knField(vec3 p) {
    float r2 = dot(p, p);
    float k = 2.0 / (1.0 + r2);
    gBig = min(1.0 / k, 1.9);
    vec4 s = knSphere(p);
    gS = s;
    // Powers, each a little more than one long on the middle torus, so that no knot outweighs another.
    vec2 z = s.xy * 1.4142, w = s.zw * 1.4142;
    vec2 a = vec2(1.0, 0.0), b = a;
    vec2 f1 = vec2(0.0), f2 = f1, z1 = f1, w1 = f1, z2 = f1, w2 = f1, f3 = f1, w3 = f1, z3 = f1;
    for (int i = 1; i <= 5; i++) {
        float n = float(i) * 1.4142;
        if (i == gTie.x) z1 = a * n;
        if (i == gTie.y) w1 = b * n;
        if (i == gTie.z) z2 = a * n;
        if (i == gTie.w) w2 = b * n;
        if (i == 5) z3 = a * n;
        if (i == gTieQ) w3 = b * n;
        a = knMul(a, z);
        b = knMul(b, w);
        if (i == gTie.x) f1 += a;
        if (i == gTie.y) f1 += b;
        if (i == gTie.z) f2 += a;
        if (i == gTie.w) f2 += b;
        if (i == 5) f3 += a;
        if (i == gTieQ) f3 += b;
    }
    vec2 f = mix(f1, f2, gRetie), fz = mix(z1, z2, gRetie), fw = mix(w1, w2, gRetie);
    f = mix(f, f3, gDrop);
    fz = mix(fz, z3, gDrop);
    fw = mix(fw, w3, gDrop);
    gRope = vec2(length(f) / max(sqrt(dot(fz, fz) + dot(fw, fw)) * k, 1e-5), atan(f.y, f.x));
    // Two strands for one: f f - c z z w.
    if (gSplit > 0.001) {
        vec2 zz = knMul(z, z);
        fz = 2.0 * knMul(f, fz) - gSplit * 2.8284 * knMul(z, w);
        fw = 2.0 * knMul(f, fw) - gSplit * 1.4142 * zz;
        f = knMul(f, f) - gSplit * knMul(zz, w);
        if (gSplit2 > 0.0005) {
            vec2 ww = knMul(w, w);
            fz = 2.0 * knMul(f, fz) - gSplit2 * 1.4142 * ww;
            fw = 2.0 * knMul(f, fw) - gSplit2 * 2.8284 * knMul(z, w);
            f = knMul(f, f) - gSplit2 * knMul(z, ww);
        }
    }
    gF = f;
    float g = sqrt(dot(fz, fz) + dot(fw, fw));
    return length(f) / max(g * k, 1e-5);
}

/** The way to the surface of the glass, below 0 inside: the strands, and the small knots tied round the rope. */
float knGlass(vec3 p, float t) {
    float there = 1.0;
    gNest = 0.0;
    gScale = 1.0;
    p += gBend * sin(p.yzx * 1.25 + vec3(0.0, 2.0, 4.0) + 1.4 * gSwim);
    if (gDrop > 0.0) {
        p.xy = glassRot(gWind * log(max(length(p), 0.05))) * p.xy;
        gNest = clamp(floor(log(max(length(p), 1e-4)) / KN_NEST - gZoom + 0.5), ceil(-2.3 - gZoom), floor(1.3 - gZoom));
        gScale = exp(KN_NEST * (gNest + gZoom));
        there = abs(gNest + gZoom) < 0.5 ? 1.0 : gDrop;
        p /= gScale;
    }
    gMid = knField(p);
    float along = atan(gS.y, gS.x) / GLASS_TAU;
    float b = fract(along * (gDrop > 0.5 ? 5.0 : 1.0) - gRun) - 0.5;
    float fade = smoothstep(0.2, 1.4, t) * there;
    float swell = 1.0 + gRunOn * exp(-60.0 * b * b);
    gFat = gGlass * gBig * fade * (swell + 0.07 * sin(GLASS_TAU * along * 9.0 + 2.0 * gSwim));
    gRound = atan(gF.y, gF.x);
    gCord = 0.0;
    if (gCable > 0.0) {
        // Six cords laid round a core, in the plane across the rope.
        float lay = gRope.y + GLASS_TAU * 5.0 * along - 0.8 * gSwim;
        float who = floor(lay / GLASS_TAU * 6.0 + 0.5);
        float a = lay - who * GLASS_TAU / 6.0;
        vec2 e = gRope.x * vec2(cos(a), sin(a)) - vec2(gCable * gBig * fade, 0.0);
        gFat = mix(gFat, 0.47 * gCable * gBig * fade * swell, smoothstep(0.0, 0.05, gCable) * min(gDrop * 2.0, 1.0));
        if (dot(e, e) < gMid * gMid) {
            gMid = length(e);
            gRound = atan(e.y, e.x) + a;
            gCord = 1.0 + mod(who, 6.0);
        }
    }
    float d = gMid - gFat;
    gTied = 0.0;
    // A small knot: two strands three times round a ring that the rope goes through.
    float R = 0.105 * gBig * fade * gLoop * swell * smoothstep(0.42, 0.62, length(gS.xy)) + 1e-3;
    float x = (fract(along * 6.0 - gSlide) - 0.5) / 6.0 * GLASS_TAU * 1.05 * gBig;
    vec2 m = vec2(gRope.x - (R * 1.25 + gRopeFat * gBig), x);
    float len = length(m);
    if (len < 2.4 * R) {
        float a = atan(m.y, m.x) - 1.5 * gRope.y;
        a -= GLASS_PI * floor(a / GLASS_PI + 0.5);
        float e = length(len * vec2(cos(a), sin(a)) - vec2(0.80 * R, 0.0)) - 0.42 * R;
        if (e < d) { d = e; gTied = 1.0; }
    } else {
        d = min(d, len - 1.9 * R);
    }
    gMid *= gScale;
    gFat *= gScale;
    return d * gScale / (1.0 + 1.1 * gBend + 0.45 * abs(gWind) * gDrop);
}

/** The soap's liquid over the three-sphere: x a height, yz the way it was led. */
vec3 knSwirl(vec4 s) {
    vec3 w = s.xyz * 1.7 + s.w * vec3(0.6, -0.8, 0.5);
    w += gStir * sin(w.yzx * 2.1 + vec3(0.0, 2.0, 4.0) + gSwim);
    w += gStir * sin(w.zxy * 2.9 + vec3(1.0, 5.0, 3.0) - 0.8 * gSwim);
    w += 0.7 * gStir * sin(w.yzx * 4.7 + 0.6 * gSwim);
    return w;
}

/** Behind the last page, and in the glass: marbled bands, a thread at each border, and the lights. */
vec3 knBack(vec3 d) {
    vec3 w = knSwirl(vec4(d, 0.0));
    float v = 1.3 * (w.x + w.y - 0.7 * w.z) + 0.15 * gSwim;
    float f = fract(v);
    float id = floor(v);
    vec3 c = knInk(0.13 * id) * (0.03 + 0.34 * f * f * f);
    c *= 0.55 + 0.45 * sin(26.0 * v + 5.0 * w.z);
    c += knInk(0.13 * id + 0.5) * 0.45 * smoothstep(0.92, 0.99, f);
    float k = max(dot(d, gKey), 0.0);
    float bar = smoothstep(-0.2, 0.2, sin(30.0 * dot(d, vec3(0.5, 0.7, -0.5))));
    c += vec3(1.0, 0.95, 0.88) * (1.8 * smoothstep(0.930, 0.955, k) * (0.35 + 0.65 * bar));
    c += knInk(0.55) * (0.25 * pow(k, 5.0) + 0.5 * f * pow(max(-dot(d, normalize(vec3(gKey.x, -0.3, gKey.z))), 0.0), 9.0));
    return c;
}

void knTie(float k, out ivec2 t) {
    int i = int(mod(k, 7.0));
    t = i == 0 ? ivec2(2, 3) : (i == 1 ? ivec2(3, 2) : (i == 2 ? ivec2(3, 4) : (i == 3 ? ivec2(5, 2) : (i == 4 ? ivec2(4, 3) : (i == 5 ? ivec2(2, 5) : ivec2(3, 5))))));
}

void main() {
    vec2 uv = growBirths2(view());
    glassSetup();
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    float here = clamp(SND_PRESENCE, 0.0, 1.0);
    float kick = min(sndShaped(clamp(SND_KICK_ENV, 0.0, 1.0)), 1.0) * here;
    float snare = clamp(SND_SNARE_ENV, 0.0, 1.0);
    float hat = clamp(SND_HAT_ENV, 0.0, 1.0) * here;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2);
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2);
    float treb = clamp(sndLevel(SND_TREBLE_ATT), 0.0, 1.2);
    vec3 clock = uSoundTimeSped;

    float state = floor(SND_SECTION_STATE + 0.5);
    float sec = floor(SND_SECTION_ID + 0.5);
    float phase = clamp(SND_BAR_PHASE, 0.0, 1.0);
    float into = smoothstep(0.0, 0.42, phase);
    float bars = SND_SECTION_BARS + phase;
    float build = SND_CLIMB;
    float tight = 1.0 - exp(-0.40 * build);
    float drop = SND_IN_DROP;

    float tone = 0.19 + 0.8 * (k3 - 0.5) + 0.19 * SND_SECTION_GLIDE - 0.04 * build + 0.84 * drop + 0.007 * clock.y + 0.12 * SND_CHORD_HUE;
    for (int i = 0; i < KN_INKS; i++) {
        float a = float(i) / float(KN_INKS);
        float t = tone + 0.17 * sin(GLASS_TAU * a) + (i >= 5 && i <= 8 ? 0.72 : 0.0);
        vec3 c = 0.5 + 0.5 * cos(GLASS_TAU * (vec3(0.0, 0.34, 0.62) + t));
        c = mix(c, c * c * 1.4, 0.7);
        gInk[i] = mix(c, pal(t), mix(0.25, 0.85, clamp(uPalLutMix, 0.0, 1.0)));
    }

    // Which knot: on by the song's own bars, so it is never cut.
    float g = 5.0 * k4 + 6.0 * clamp(uMorph, 0.0, 1.0) + mod(SND_BAR_COUNT, 700.0) + 0.5;
    ivec2 t0, t1;
    knTie(floor(g), t0);
    knTie(floor(g) + 1.0, t1);
    gTie = ivec4(t0, t1);
    gRetie = smoothstep(0.0, 1.0, clamp((into - 0.5) * 1.0 + 0.5, 0.0, 1.0));
    float rope = 1.6 * k1 * k1 + 0.6 * clamp(uFractal, 0.0, 1.0);
    gSplit = 0.30 * rope * (0.55 + 0.45 * sin(0.37 * clock.x)) + 0.34 * smoothstep(1.0, 2.0, build);
    gSplit *= smoothstep(0.0, 0.15, k1 + build) * (1.0 - drop);
    gSplit2 = 0.05 * smoothstep(0.55, 1.0, k1) + 0.06 * smoothstep(3.0, 4.0, build) + 0.03 * clamp(uFractal, 0.0, 1.0);

    gSwim = 0.30 * clock.y;
    gStir = 0.02 + 0.92 * k2 * k2 + 0.08 * mids + 0.25 * clamp(uWarp, 0.0, 1.5) + 0.15 * clamp(uTurbulence, 0.0, 1.5);
    gGlass = 0.092 * (1.0 - 0.18 * tight) * (1.0 + 0.22 * clamp(uFrontLayer, -1.0, 1.0)) * (1.0 - 0.45 * sin(GLASS_PI * gRetie) * (1.0 - drop)) * clamp(1.0 + 1.2 * k0 * (bass - 0.45), 0.4, 1.35) * (1.0 - 0.38 * smoothstep(0.02, 0.2, gSplit)) * (1.0 - 0.35 * smoothstep(0.0, 0.03, gSplit2)) * (1.0 - 0.42 * drop);
    gSplit2 *= 1.0 - drop;
    gGlass = mix(gGlass, mix(0.052, 0.050, k1) * clamp(1.0 + 0.8 * k0 * (bass - 0.45), 0.6, 1.4) * (1.0 + 0.22 * clamp(uFrontLayer, -1.0, 1.0)), drop);
    gRopeFat = mix(gGlass * (1.0 + 1.1 * smoothstep(0.02, 0.3, gSplit) + 0.8 * smoothstep(0.0, 0.05, gSplit2)), 0.115, drop);
    gCable = mix(0.0, 0.17, k1) * drop;
    gLoop = (0.75 + 0.5 * k1) * (1.0 - 0.35 * drop);
    gSlide = 0.10 * clock.x;
    gDrop = drop;
    gBend = 0.02 + 0.42 * k2 * k2 + 0.06 * clamp(uWarp, 0.0, 1.5);
    gWind = 2.2 * (k4 - 0.5) * drop;
    gZoom = 0.22 * bars;
    gZoom = mix(floor(gZoom + 0.5), gZoom, drop);
    if (drop <= 0.0) gZoom = 0.0;
    gTieQ = 3 + int(mod(sec, 2.0));
    gFlow = glassRot(1.1 * bars * drop);
    gRun = 1.0 - kick + 0.25 * mod(SND_BEAT_COUNT, 4.0);
    gRunOn = 1.9 * k0 * smoothstep(0.0, 0.2, kick);
    float over = 0.35 * sin(0.17 * clock.x) + 1.35 * smoothstep(0.45, 1.0, k5) ;
    over *= 1.0 - drop;
    gOver = glassRot(over);
    float tip = 0.21 * clock.x + 1.3 * SND_SECTION_GLIDE;
    gOver2 = glassRot(mix(tip, GLASS_PI * floor(tip / GLASS_PI + 0.5), drop));

    // The pages: how many, and how far turned.
    float pages = 3.0 + 2.0 * step(0.5, clamp(uSpawn, 0.0, 1.0));
    float slip = SND_SNARE_TOGGLE > 0.5 ? 1.0 - smoothstep(0.0, 1.0, snare) : smoothstep(0.0, 1.0, snare);
    float turned = 0.23 * clock.x + 0.5 * slip;

    // The eye.
    float high = mix(0.5, clamp(SND_PITCH_HEIGHT, 0.0, 1.0), clamp(SND_PITCH_CONFIDENCE, 0.0, 1.0));
    float narrow = clamp(uSceneView.x, 0.42, 1.0);
    float way = 0.31 * clock.x + 1.1 * SND_SECTION_GLIDE + 0.25 * clamp(uCamPos.x, -1.5, 1.5);
    float lift = mix(0.75 + 0.55 * sin(0.37 * clock.x + 0.3), 1.45 + 0.09 * sin(0.7 * clock.x), drop);
    float dist = mix(6.9, 4.0, k5) * mix(1.40, 1.0, smoothstep(0.42, 1.0, narrow)) * (1.0 + 0.22 * (1.0 - tight) * sin(0.8 * clock.x + 0.8)) * (1.0 - 0.22 * tight * (1.0 - tight) + 0.08 * tight);
    dist = mix(dist, mix(5.2, 2.3, k5) * (1.0 - 0.30 * k0 * (bass - 0.45)), drop) * (1.0 - 0.22 * uCamDolly);
    vec3 ro = dist * vec3(sin(way) * cos(lift), sin(lift), cos(way) * cos(lift));
    ro = ro.xzy;
    vec3 fw = normalize(-ro);
    vec3 rt = normalize(cross(normalize(vec3(0.3 * sin(0.3 * clock.x), 0.35, 1.0)), fw));
    vec3 up = cross(fw, rt);
    vec2 aside = vec2(0.30 * narrow * sin(0.6 * clock.x + 1.0), 0.18 * cos(0.5 * clock.x)) * (1.0 - tight) * (1.0 - drop);
    float focal = uCamFocal * mix(1.0, 0.70, drop);
    vec3 rd = normalize(mat3(rt, up, fw) * (uCamBasis * vec3(uv - aside, focal)));
    float px = 2.0 / (uResolution.y * max(focal, 0.2));
    gKey = normalize(rt * 0.6 + up * (0.2 + 1.0 * high) - fw * 0.6);

    vec3 col = vec3(0.0);
    vec3 thr = vec3(1.0);
    float far = (dist + 7.0) * (1.0 + 0.4 * clamp(uBackLayer, -1.0, 1.0));
    float soap = mix(0.25, 1.35, k3) * (0.95 - 0.45 * tight) * (1.0 - 0.80 * drop);
    int most = int(clamp(uSteps * (1.1 + 0.25 * drop), 36.0, float(KN_STEPS)));
    float t = 0.3;
    float was = 0.0;
    float tWas = 0.0;
    float dWas = 1.0;
    float nestWas = 0.0;
    float hitNest = 0.0;
    float inside = 0.0;
    vec2 thread = vec2(1e3);
    vec2 bead = vec2(0.0);
    bool lost = false;
    // One loop for the look and for the four samples of a normal, so the field is written out once.
    int tap = -1;
    vec3 n = vec3(0.0);
    vec3 at = vec3(0.0);
    float eps = 0.0;
    float hitR = 0.0;
    float hitT = 0.0;
    float hitTied = 0.0;
    float hitCord = 0.0;
    float spin = 1.0;
    vec4 hitS = vec4(0.0);
    vec2 hitF = vec2(0.0);
    for (int i = 0; i < KN_STEPS + 16; i++) {
        vec3 q = ro + rd * t;
        vec3 o = vec3(0.0);
        if (tap >= 0) {
            o = 0.5773 * (2.0 * vec3(float(((tap + 3) >> 1) & 1), float((tap >> 1) & 1), float(tap & 1)) - 1.0);
            q = at + o * eps;
        }
        float d = knGlass(q, tap >= 0 ? hitT : t);
        if (tap >= 0) {
            n += o * d;
            tap++;
            if (tap < 4) continue;
            tap = -1;
            n = unitOr(n, -rd);
            // The glass: what it throws back, what it lets by, and the canes wound in it.
            float c = clamp(-dot(n, rd), 0.0, 1.0);
            float fr = 0.04 + 0.96 * pow(1.0 - c, 5.0);
            float along = atan(hitS.y, hitS.x) / GLASS_TAU;
            float round_ = hitF.x;
            float round2 = atan(hitS.w, hitS.z) / GLASS_TAU;
            float fine = px * t / hitR;
            vec3 own = knInk(0.56 + 0.11 * sin(GLASS_TAU * along + 0.3 * gSwim) + 0.06 * sin(GLASS_TAU * along * 3.0) + 0.33 * hitTied + 0.21 * hitNest + 0.09 * hitCord);
            vec3 two = knInk(0.08 + 0.14 * sin(GLASS_TAU * along) + 0.30 * hitTied + 0.21 * hitNest + 0.09 * hitCord);
            // The look bent into the glass meets two sleeves of canes, one round the other, each in front and behind.
            float st = sqrt(max(1.0 - c * c, 0.0)) / 1.45;
            float bent = asin(st);
            vec3 body = own * own * 0.05 + own * 0.10 * c;
            float shade = 1.0;
            for (int j = 0; j < 4; j++) {
                float rho = j == 0 || j == 3 ? 0.86 : 0.45;
                float s_ = st / rho;
                if (s_ > 0.995) continue;
                float turn = asin(s_);
                turn = j < 2 ? turn - bent : GLASS_PI - turn - bent;
                float a = round_ + spin * turn / GLASS_TAU;
                float many = rho > 0.6 ? 6.0 : 3.0;
                float wind = rho > 0.6 ? 3.0 * along + 4.0 * round2 : -2.0 * along - 3.0 * round2;
                float v = abs(fract(many * a + wind - 0.3 * gSwim * (rho > 0.6 ? 1.0 : -1.0)) - 0.5) * 2.0;
                float half_ = rho > 0.6 ? mix(0.10, 0.46, k1) : 0.62;
                float soft = clamp(many * fine * 0.7 / max(sqrt(1.0 - s_ * s_), 0.2), 0.03, 0.6);
                float on = smoothstep(half_ + soft, half_ - soft, v);
                float lit = sqrt(max(1.0 - v * v / (half_ * half_ + 0.02), 0.0));
                vec3 cane = rho > 0.6 ? mix(two, vec3(1.0, 0.94, 0.84), 0.30) : own;
                body += shade * on * cane * (0.22 + 0.95 * lit * lit) * (j < 2 ? 1.0 : 0.45);
                shade *= 1.0 - 0.85 * on;
            }
            vec3 mirror = reflect(rd, n);
            vec3 back = knBack(normalize(mirror)) * fr * 1.6;
            float lamp = max(dot(mirror, gKey), 0.0);
            float lamp2 = max(dot(mirror, normalize(-gKey + 0.8 * vec3(gKey.y, -gKey.x, gKey.z))), 0.0);
            float push = fract(along * (gDrop > 0.5 ? 5.0 : 1.0) - gRun) - 0.5;
            body *= 1.0 + 0.8 * gRunOn * exp(-60.0 * push * push);
            body /= 1.0 + 0.40 * max(body.x, max(body.y, body.z));
            // The lamp seen on the glass, and once more through it on the far wall.
            vec3 spark = vec3(1.0, 0.98, 0.93) * (1.6 * smoothstep(0.960, 0.985, lamp) * smoothstep(0.35, 0.10, abs(dot(mirror, normalize(cross(gKey, vec3(0.3, 0.9, 0.2)))) * 3.0)) + 0.35 * smoothstep(0.90, 0.96, lamp2));
            spark += own * 1.1 * smoothstep(0.86, 0.97, max(dot(normalize(refract(rd, n, 0.69) - 0.9 * n), -gKey), 0.0));
            col += thr * (back + body + spark + mix(own, vec3(1.0), 0.25) * 0.75 * smoothstep(0.62, 0.95, 1.0 - c));
            thr *= own * 0.55 * shade * (1.0 - fr) * smoothstep(0.0, 0.5, c);
            inside = 1.0;
            t += max(1.5 * hitR * c, 0.02);
            if (max(thr.x, max(thr.y, thr.z)) < 0.05) { lost = true; break; }
            continue;
        }
        if (i >= most || t > far) break;
        // The two threads the knot is wound on: the axis and the ring.
        vec2 th = vec2(length(gS.xy), length(gS.zw)) * gBig;
        if (th.x < thread.x) { thread.x = th.x; bead.x = atan(gS.w, gS.z); }
        if (th.y < thread.y) { thread.y = th.y; bead.y = atan(gS.y, gS.x); }
        float R = gFat;
        float phase_ = atan(gF.y, gF.x) / GLASS_TAU * pages - turned;
        if (tWas > 0.0) {
            float step_ = phase_ - was;
            step_ -= pages * floor(step_ / pages + 0.5);
            float a = floor(was), b = floor(was + step_);
            if (a != b && abs(step_) < 1.4 && nestWas == gNest) {
                // Through a page. Its slope to the look comes from how fast the phase went by.
                float edge = max(a, b);
                float part = clamp((edge - was) / step_, 0.0, 1.0);
                float ts = mix(tWas, t, part);
                float dm = mix(dWas, gMid, part);
                float c = clamp(abs(step_) * GLASS_TAU / pages * dm / max(t - tWas, 1e-3), 0.0, 1.0);
                float who = mod(edge + floor(turned + 0.0), pages);
                vec3 w = knSwirl(knSphere(ro + rd * ts));
                float v = 1.1 * (w.x + w.y - 0.7 * w.z);
                float nearK = dm / max(R, 1e-3);
                float ring = abs(fract(1.5 * log2(max(nearK, 0.2)) - 0.35 * gSwim) - 0.5) * 2.0;
                float fine = px * ts / max(dm, 1e-3);
                float haze = exp(-0.055 * ts) * smoothstep(far, 0.65 * far, ts) * smoothstep(0.2, 1.2, ts);
                vec3 film = glassFilm(150.0 + 1300.0 * abs(fract(0.45 * v + 0.55 * log2(max(nearK, 0.2)) - 0.10 * gSwim) - 0.5), max(c, 0.35), 1.33);
                float note = sndChroma(mod(who * 4.0 + floor(2.0 * v), 12.0));
                note *= note * note;
                vec3 own = knInk(0.13 * who + 0.10 * sin(1.7 * v));
                float band = abs(fract(2.0 * v) - 0.5) * 2.0;
                float line_ = smoothstep(0.86, 0.98, band) * smoothstep(0.5, 0.1, fine * 8.0);
                float comb = 0.55 + 0.45 * sin(24.0 * v + 3.0 * w.z) * smoothstep(0.10, 0.02, fine * 2.0);
                float fr = 0.10 + 0.90 * pow(1.0 - c, 3.0);
                vec3 g_ = mix(own, film * film * (0.45 + own), 0.80) * (0.05 + 0.16 * comb * band + 0.40 * fr * fr);
                g_ += own * line_ * (0.30 + 0.35 * treb);
                g_ += knInk(0.13 * who + 0.45) * smoothstep(0.90, 1.0, ring) * smoothstep(0.4, 0.05, fine * 3.0) * 0.45;
                g_ += own * note * 0.32 * band * band * comb;
                g_ += own * exp(-4.0 * max(nearK - 1.0, 0.0)) * 0.30;
                float wave = (log2(max(nearK, 1.0)) - 4.0 * (1.0 - kick)) * 1.6;
                g_ += own * exp(-wave * wave) * min(gRunOn, 1.1) * 0.22 * band;
                col += thr * g_ * soap * haze;
                thr *= 1.0 - clamp(haze * soap * (0.10 + 0.50 * fr + 0.20 * band * comb), 0.0, 0.85);
            }
        }
        float tilt = tWas > 0.0 ? was : phase_;
        was = phase_;
        tWas = t;
        dWas = gMid;
        nestWas = gNest;
        if (inside > 0.5) {
            if (d > 0.004) inside = 0.0;
            t += max(0.6 * abs(d), 0.03);
            continue;
        }
        if (d < px * t) {
            at = q;
            hitR = R;
            hitS = gS;
            hitTied = gTied;
            hitCord = gCord;
            hitNest = gNest * gDrop;
            hitF.x = (gTied > 0.5 ? 1.5 * gRope.y + atan(gS.w, gS.z) : gRound) / GLASS_TAU;
            spin = sign(phase_ - tilt + 1e-5);
            hitT = t;
            eps = max(0.10 * R, px * t);
            tap = 0;
            n = vec3(0.0);
            continue;
        }
        t += clamp(0.85 * d, 0.012 + 0.012 * drop, mix(0.70, 0.10 + 0.25 * length(q), drop));
    }
    if (!lost) col += thr * knBack(rd);
    // The threads: fine lights with beads running on them.
    for (int i = 0; i < 2; i++) {
        float d = i == 0 ? thread.x : thread.y;
        float b = fract((i == 0 ? bead.x : bead.y) / GLASS_TAU * 5.0 - 0.8 * gSwim * (i == 0 ? 1.0 : -1.0));
        float run = exp(-14.0 * min(b, 1.0 - b));
        float wide = 0.012 + 0.05 * run * (0.3 + hat);
        col += (1.0 - 0.8 * drop) * max(thr, 0.25) * mix(knInk(0.55 + 0.2 * float(i)), vec3(1.0), 0.35) * wide / (d + wide) * exp(-6.0 * d) * (0.35 + 1.2 * run * (0.4 + hat));
    }

    col *= 0.6 + 0.4 * clamp(uIntensity, 0.0, 2.0);
    col *= 1.0 - 0.18 * smoothstep(0.7, 2.0, length(uv));
    col = max(mix(vec3(dot(col, vec3(0.299, 0.587, 0.114))), col, 1.18), 0.0);
    col = mix(col, col * col * 1.6, 0.25);
    col = 1.0 - exp(-(col + 0.08 * dot(col, col)) * 1.55);
    fragColor = vec4(grade(col), 1.0);
}

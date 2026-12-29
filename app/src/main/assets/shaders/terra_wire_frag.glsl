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
//#include lib_terra

// Terrain Wire: the unwinding solid.
//
// Shape and family: a hollow solid of one wound ribbon (ball, octahedron, cube, ring, star) round a kaleidoscopic-fold
// (KIFS) jewel.
//
// It hangs over a raked country and never stays one thing: its outline passes from solid to solid, always with some of
// the next one in it, wringing about its own axis. It is a skin of wound ribbon, a band to a note from top to bottom,
// engraved with wires. Inside it something grows, a jewel of folded space: mirrored, sorted, turned, enlarged, again
// and again, with a ring drawn at every depth. The same fold cut flat from a plate is the great halo behind it and the
// inlay in the ground, and a plainer one is the sky, a leaded dome that never stops turning through itself.
//
// Wound tight it is a solid; as the band narrows and its turns tip open like louvres the light of the jewel comes
// through, and unwound it stands off as loose coils in the shape of a star. It can also divide into two solids that grow
// through each other, and close again.
//
// ---- audio ------------------------------------------------------------------
//
//   melody   a note lights its own turn of the ribbon, and its own turns of the groove in the ground (chroma)
//   kick     a swell runs down the ribbon from the top and on out through the ground, the jewel jumps
//   snare    the turns are jolted open
//   hats     sparks at the finest rings of the halo
//   loudness the jewel's own light
//   mid      the fold leans, so jewel, halo, inlay and sky all reshape with the chords; the liquid swirls harder
//   build    bar by bar: the turns narrow and tip open, a second solid pushes out and is swallowed, the fold goes a
//            level deeper, the points of the star come out, the jewel swells, the eye closes in
//   drop     the ribbon lets go, the star stands out, the halo grows out past the frame, and the solid divides in two
//   section  nothing: every change here is a movement, never a cut
//   bars     the solid changes shape and the eye goes round it; over sixty-four of them the light travels round the
//            palette
//
// Bass and treble are not read: StyleBandReads.inc lists this style so.
//
// ---- the style knobs --------------------------------------------------------
//
//   0 PULSE    Heartbeat      how hard the beat runs through ribbon, jewel and ground
//   1 TEXTURE  Filigree       how many times space is folded: a few bold rings to fine lace
//   2 FLOW     Unwinding      the ribbon from a closed skin to loose flying coils
//   3 TONE     Clay to chrome pale clay, through pearl, to rainbow chrome
//   4 BUILD    Twin shape     one solid, or two that grow through each other
//   5 SPACE    Closeness      a far solid in a wide land, or one that fills the sky
//
// Speed is in uTime. Complexity (uMorph) and Fractal add folds. Chaos (uWarp, uTurbulence, uTwist) melts and wrings
// the solid and the land. Energy (uIntensity) scales the reactions. Spawn, the layers and Life are lib_terra's grow on
// the land; Spawn also sprouts the halo.
//
// Dome, ribbon and ground are all dipped in one liquid pattern (twLiquid) that runs on across their edges, so the solid
// comes up out of it and goes back.
//
// Kaleidoscopic folds and orbit traps are public technique; the code is this file's own.

#define TW_STEPS 96
#define TW_FAR 26.0
/** Height of one turn of the ribbon. */
#define TW_PITCH 0.195

float gKick;
float gSnare;
float gHat;
float gLoud;
float gMid;
float gHue;
float gAlong;    // the song's own way, never jumping
float gChrome;   // 0 clay, .5 pearl, 1 chrome
float gGauge;    // the rings' thickness
float gFolds;    // fold count, fractional
float gLoose;    // 0 wound .. 1 unwound
float gSplit;    // half the way between the two solids
float gBloom;    // the halo's radius
vec4 gShape;     // weights of ball, octahedron, cube, ring
float gStar;     // how far the points are drawn out
mat3 gSpin;
vec2 gWheel;     // cos, sin of the halo's turn
float gHaloK;    // the fold's scale in the halo
float gCore;     // the jewel's size inside the solid
float gLand0;    // the ground's own level
bool gGrown;
mat3 gFold;      // the turn between folds
vec3 gShift;
float gWring;    // how far it is wrung about its axis

// ---- what the last map() found
float gMat;      // 0 ground, 1 ribbon, 2 jewel
float gTurn;     // which turn of the ribbon, and how far across it, -.5...5
float gTrap;     // orbit trap of the fold
vec3 gAt;      // the solid's own space

float twSmin(float a, float b, float k) {
    float h = max(k - abs(a - b), 0.0) / k;
    return min(a, b) - h * h * k * 0.25;
}

float terraMap(vec2 xz) {
    vec2 q = terraChaos(terraWrap(xz)) * TERRA_FREQ;
    float n = terraNoise(q * 2.0);
    return 1.5 * n * n + 0.25 * terraNoise(q * 6.0 + 9.0);
}

//#include lib_terra_field

/**
 * The solid the ribbon is wound on, one field with its own dials: ball, octahedron, cube and ring (gShape), drawn out
 * into a six-pointed star as gStar rises. p is about unit size.
 */
float twSolid(vec3 p) {
    vec3 a = sqrt(p * p + 0.0009);
    float ball = length(p) - 0.80;
    float octa = (a.x + a.y + a.z - 1.22) * 0.577;
    float cube = length(max(a - 0.47, 0.0)) + min(max(a.x, max(a.y, a.z)) - 0.47, 0.0) - 0.13;
    float ring = length(vec2(length(p.xy) - 0.66, p.z)) - 0.32;
    float d = ball * gShape.x + octa * gShape.y + cube * gShape.z + ring * gShape.w;
    // Needles along the axes: one is enough, the point sorted onto it.
    float m = max(a.x, max(a.y, a.z));
    float side = sqrt(max(dot(a, a) - m * m, 0.0));
    float lng = 0.75 + 1.05 * gStar;
    float spike = (side - 0.40 * max(1.0 - m / lng, 0.0)) * 0.88;
    return twSmin(d, max(spike, m - lng), 0.22);
}

/** Folded space: distance to the rings drawn at each depth of it. gTrap: how near the orbit came to the middle. */
float twFold(vec3 z, float folds) {
    float s = 1.0;
    float d = 1e3;
    float trap = 1e3;
    for (int i = 0; i < 8; i++) {
        float on = clamp(folds - float(i), 0.0, 1.0);
        if (on <= 0.0) break;
        z = abs(z);
        z.xy = z.x < z.y ? z.yx : z.xy;
        z.xz = z.x < z.z ? z.zx : z.xz;
        z.yz = z.y < z.z ? z.zy : z.yz;
        z = gFold * z;
        z = z * 1.9 - gShift;
        s *= 1.9;
        float ring = length(vec2(length(z.xy) - 0.72, z.z)) - 0.122 * gGauge * on;
        float bead = length(z - vec3(0.72, 0.0, 0.0)) - 0.24 * gGauge * on;
        d = min(d, min(ring, bead) / s + (1.0 - on) * 0.05);
        trap = min(trap, dot(z, z) + 0.12 * float(i));
    }
    gTrap = trap;
    return d;
}

float twMap(vec3 p) {
    // The solid's space: hung over the middle of the ground, turned, wrung and melted, then opened down the middle.
    vec3 q = gSpin * (p - vec3(0.0, 0.20, 0.0));
    float a = (gWring + gTerraTwist * 0.9) * q.y;
    float ca = cos(a);
    float sa = sin(a);
    q.xz = vec2(ca * q.x - sa * q.z, sa * q.x + ca * q.z);
    float melt = gTerraWarp * 0.07;
    q += melt * vec3(sin(q.y * 5.0 + terraTime()), sin(q.x * 4.0 + q.z * 3.0 - terraTime() * 0.8), sin(q.y * 4.0 - terraTime() * 0.7));
    float part = gSplit;
    // Two of it, grown through each other: each turns to its own side as they part.
    float sx = sqrt(q.x * q.x + 0.0009 + 0.02 * part) - part;
    float tl = 0.9 * part;
    float ct = cos(tl);
    float st = sin(tl);
    vec3 h = vec3(sx, ct * q.y - st * q.z, st * q.y + ct * q.z);

    float d = 1e3;
    // What the fold is asked for here: 1 the jewel, 2 the halo. They never meet, so it is run once.
    float job = 0.0;
    vec3 z = vec3(0.0);
    float clip = 0.0;
    gMat = 1.0;
    float bound = length(max(abs(h) - vec3(0.98 + 0.85 * gStar), 0.0));
    if (bound > 0.45) {
        d = bound - 0.25;
    } else {
        float solid = twSolid(h);
        // The ribbon: turn s of it here, w across it. The winding goes round the solid's own upright axis.
        float ang = atan(h.x, -h.z) / TERRA_TAU;
        float s = (1.24 - h.y) / TW_PITCH + ang + terraTime() * 0.05;
        float turn = floor(s);
        float w = s - turn - 0.5;
        // Loose turns stand off the solid, each its own way, and tip like louvres.
        float wave = sin(s * 1.9 + terraTime() * 0.9) * 0.5 + 0.5;
        float beat = terraShock(s * TW_PITCH, gKick, 3.2, 3.0);
        float loose = gLoose;
        float off = loose * (0.04 + 0.24 * wave) + 0.07 * beat;
        float tip = (0.10 * loose + 0.06 * gSnare) * w;
        float wide = mix(0.40, 0.055, smoothstep(0.0, 1.0, loose)) - 0.06 * gSnare * (1.0 - min(gLoose, 1.0));
        float shell = abs(solid - off - tip) - 0.016;
        float band = (abs(w) - wide) * TW_PITCH;
        vec2 e = vec2(shell, band);
        d = min(max(e.x, e.y), 0.0) + length(max(e, 0.0)) - 0.006;
        d *= mix(0.72, 0.56, gStar);
        gTurn = turn + 0.5 + w * 0.98;
        gAt = h;

        // Inside it.
        float inn = max(solid + 0.05, length(h) - gCore);
        if (inn < d) {
            job = 1.0;
            z = h * 1.10;
            clip = inn;
        }
    }
    // The halo: the same fold, a slice of it, behind.
    vec3 c = p - vec3(0.0, 0.26, 0.95);
    c.z += 0.10 * dot(c.xy, c.xy);
    // It turns slowly, so it is a wheel and has no upright.
    c.xy = mat2(gWheel.x, gWheel.y, -gWheel.y, gWheel.x) * c.xy;
    float r = length(c.xy);
    float slab = max(abs(c.z) - 0.10, max(r - gBloom, 0.30 - r)) * 0.9;
    if (slab < d && job < 0.5) {
        if (slab < 0.10) {
            job = 2.0;
            z = vec3(c.xy * gHaloK, 0.0);
        } else {
            d = slab + 0.03;
            gMat = 2.0;
        }
    }
    if (job > 0.5) {
        float l = twFold(z, job < 1.5 ? gFolds - 1.1 : gFolds);
        float j;
        if (job < 1.5) {
            j = max(l / 1.10, clip) * 0.8;
        } else {
            // Cut from a plate: the fold in the plane, stood up in relief.
            l = l / gHaloK + 0.004;
            vec2 e = vec2(l, abs(c.z) - 0.05 - 0.03 * sin(l * 60.0));
            j = max(min(max(e.x, e.y), 0.0) + length(max(e, 0.0)) - 0.008, r - gBloom) * 0.8;
        }
        if (j < d) {
            d = j;
            gMat = 2.0;
        }
    }
    // The land, drawn up into the neck.
    // Never higher than this, kick and neck and all, so well over it nothing is asked of it.
    float over = p.y - (gLand0 + 1.09 * gTerraRelief + 0.62 + 0.10 * gKick);
    if (p.y < 0.6 && (gGrown || over * 0.70 < d + 0.13)) {
        vec2 xz = p.xz + uCamPos.xz;
        float rr = dot(p.xz, p.xz);
        float land = gGrown ? terraField(xz) : gTerraRelief * terraMap(xz);
        float l = length(p.xz - vec2(0.0, 0.16));
        land = gLand0 + land * 0.62 * smoothstep(0.3, 3.0, l) + 0.62 * exp(-l * l * 2.2);
        land += 0.10 * terraShock(l, gKick, 7.0, 1.2);
        // Raked: one groove, wound out from the neck.
        float g = (p.y - land) * 0.70;
        if (g < 0.05) {
            float sp = l / 0.16 - atan(p.x, -p.z) / TERRA_TAU;
            g -= 0.018 * (0.5 + 0.5 * cos(sp * TERRA_TAU)) * smoothstep(9.0, 3.0, l);
        }
        if (g < d + 0.10) {
            float m = twSmin(d, g, 0.10);
            if (g < d) gMat = 0.0;
            d = m;
        }
    }
    return d;
}

vec3 twNormal(vec3 p, float e) {
    vec3 n = vec3(0.0);
    for (int i = min(int(uSpawn), 0); i < 4; i++) {
        vec3 k = 0.5773 * (2.0 * vec3(float(((i + 3) >> 1) & 1), float((i >> 1) & 1), float(i & 1)) - 1.0);
        n += k * twMap(p + k * e);
    }
    return normalize(n);
}

// ---- colour -----------------------------------------------------------------

vec3 twInk(float t) {
    vec3 c = clamp(terraPal(gHue + t), 0.0, 1.0);
    return mix(c, c * c, 0.5);
}

/**
 * The one liquid everything here is dipped in: a warp fed by a warp, in bands. p is the place on the screen, bent by
 * whatever surface is there; the bend dies at a silhouette, so the bands run on from the subject into the world
 * behind it. a is how much of the light it lets by, light bands to dark. Mirrored for a while, then not.
 */
vec4 twLiquid(vec2 p) {
    float t = terraTime() * 0.55;
    float fold = smoothstep(0.1, 0.8, sin(gAlong * 0.8 + 0.6));
    p.x = mix(p.x, sqrt(p.x * p.x + 0.01), fold);
    vec2 q = p * 1.5 + 0.60 * sin(p.yx * vec2(2.6, 2.1) + vec2(t * 0.7, -t * 0.5));
    q += (0.45 + 0.35 * gMid) * sin(q.yx * vec2(2.3, 3.1) + vec2(-t * 0.6, t * 0.8) + 1.7);
    q += 0.22 * sin(q.yx * 4.7 + t);
    float v = sin(q.x * 1.9 + t * 0.4) + sin(q.y * 2.3 - t * 0.5) + 0.8 * sin(length(q) * 2.6 - t - 1.8 * gKick);
    float fine = 0.5 + 0.5 * cos(v * 11.0);
    float broad = 0.5 + 0.5 * cos(v * 2.4 + 1.0);
    vec3 c = twInk(0.20 + 0.17 * v + 0.10 * broad);
    float a = (0.30 + 0.70 * broad) * (0.45 + 0.55 * smoothstep(0.15, 0.75, fine));
    // An oil sheen in the dark seams.
    c += twInk(0.62 + 0.17 * v) * pow(1.0 - fine, 6.0) * 0.5;
    return vec4(c, a);
}

/** The dome: a flat fold, five mirrors deep, leaded where its orbit passes the axes. */
vec3 twSky(vec3 rd, float sharp) {
    vec2 v = rd.xy / (1.25 + rd.z) * 2.6;
    v.y -= 0.12;
    float t = terraTime() * 0.05;
    float a = 0.62 + 0.22 * sin(t * 1.7) + 0.10 * gMid;
    float ca = cos(a);
    float sa = sin(a);
    float s = 1.0;
    float trap = 9.0;
    float lead = 0.0;
    float hue = 0.0;
    float px = 5.0 / max(uResolution.y, 1.0);
    for (int i = 0; i < 6; i++) {
        v = abs(v);
        v = mat2(ca, sa, -sa, ca) * v - vec2(0.62 + 0.10 * sin(t * 2.3), 0.28);
        v *= 1.45;
        s *= 1.45;
        float w = 0.022;
        float l = min(abs(v.x), abs(v.y)) ;
        lead = max(lead, (1.0 - smoothstep(w, w + 1.5 * s * px + 0.012, l)) * min(1.0, w / (s * px)) * (1.0 - 0.13 * float(i)));
        float r = length(v);
        trap = min(trap, r);
        hue += 0.16 * exp(-r * r);
    }
    float glow = exp(-1.6 * trap);
    vec3 c = twInk(0.14 + 0.85 * hue + 0.10 * rd.y) * (0.14 + 0.85 * glow);
    c += twInk(0.50 + hue * 1.7) * lead * 0.42 * sharp;
    // Light behind the solid.
    float b = max(dot(rd, normalize(vec3(0.0, 0.10, 1.0))), 0.0);
    c *= 0.45 + 0.75 * b * b * b;
    c += twInk(0.05) * 0.16 * pow(b, 14.0) * gTerraGlow * (1.0 + 0.6 * gLoud);
    return c;
}

void main() {
    vec2 uv = view();
    terraSetup();
    float t = terraTime();
    float en = min(terraEnergy(), 1.5);
    float pulse = 2.0 * terraKnobN(0) * (0.4 + 1.2 * terraKnobN(0));
    gKick = min(clamp(sndShaped(SND_KICK_ENV) * en, 0.0, 1.0) * pulse, 2.0);
    gSnare = min(clamp(sndShaped(SND_SNARE_ENV) * en, 0.0, 1.0) * pulse, 1.6);
    gHat = clamp(sndShaped(SND_HAT_ENV) * en, 0.0, 1.0);
    gLoud = clamp(0.6 * sndShaped(SND_LEVEL) + 0.4 * SND_INTENSITY, 0.0, 1.2);
    gMid = clamp(0.5 * sndLevel(SND_MID_ATT) + 0.5 * SND_MID_PRESENCE, 0.0, 1.2);
    gGrown = !growIdle() || uLife > 0.0;

    // The build is climbed by its bars, not by SND_BUILD_UP, which is full within a second: climb rises for as long as
    // the build lasts and never quite ends, and the drop starts from about where any build leaves it. What the world
    // and the eye do over the whole song turns on gSong.bars (along), which runs on through every change of section.
    float bars = SND_SECTION_BARS + SND_BAR_PHASE;
    float state = floor(SND_SECTION_STATE + 0.5);
    float climb = 1.0 - exp(-SND_CLIMB / 2.6);
    // Half of it plain time: the bar clock hurries when the tempo tracker catches up, and the eye must not.
    float along = 0.45 * gSong.bars + 0.28 * terraTime();
    gAlong = along;
    float open = SND_IN_DROP;
    float build = min(climb + 0.88 * open, 1.0);
    float idle = 0.5 + 0.5 * sin(t * 0.21 - 0.9);
    float knobFlow = 2.0 * terraKnobN(2) - 1.0;
    gLoose = clamp(0.30 + 0.16 * idle * idle + 0.26 * build * (1.0 - open) + 0.40 * open * (0.85 + 0.15 * sin(t * 0.5)) + (knobFlow < 0.0 ? knobFlow : knobFlow * 0.9), 0.0, 1.15);
    float knobTwin = 2.0 * terraKnobN(4) - 1.0;
    gSplit = 0.40 * smoothstep(0.35, 1.0, sin(t * 0.13 + 2.2)) * (1.0 - min(build * 3.0, 1.0));
    // A second one pushes out in the middle of the build and is swallowed again.
    gSplit += SND_IN_BUILD * 0.42 * smoothstep(0.30, 0.52, climb) * (1.0 - smoothstep(0.62, 0.80, climb));
    gSplit += 0.40 * open * (state == 3.0 ? smoothstep(1.0, 3.5, bars) : 1.0);
    gSplit = mix(gSplit * (1.0 + min(knobTwin, 0.0)), 0.74, max(knobTwin, 0.0));
    gStar = clamp(0.10 * idle + 0.80 * smoothstep(0.55, 0.95, build) * (1.0 - open) + open * (0.75 + 0.25 * sin(along * 1.1)) + 0.08 * gKick, 0.0, 1.05);
    gCore = 0.80 + 0.10 * gLoud + 1.1 * build + 0.05 * gKick;
    gBloom = mix(1.45 + 0.15 * idle, 2.45, open) - 0.12 * build * (1.0 - open) + 0.06 * gKick + 0.4 * clamp(uSpawn, 0.0, 1.0);
    gHaloK = mix(0.50, 0.34, open) * (1.0 - 0.04 * gKick);
    gFolds = clamp(4.2 + 1.7 * (terraKnobN(1) - 0.5) * 2.0 + 1.2 * clamp(uMorph, 0.0, 1.0) + 1.1 * smoothstep(0.4, 0.8, build) * (1.0 - open) + 0.8 * clamp(uFractal, 0.0, 1.0), 2.5, 6.6);
    // More folds want finer rings, or the lace closes up.
    gGauge = mix(1.05, 0.20, smoothstep(2.5, 6.6, gFolds));
    gChrome = terraKnobN(3);
    gHue = 0.04 * sin(t * 0.041) + 0.34 * gSong.evolve;

    float b1 = 0.32 + 0.20 * sin(t * 0.17) + 0.10 * (gMid - 0.4) + 0.16 * sin(along * 0.7);
    float b2 = 0.22 * sin(t * 0.113 + 1.0);
    vec2 r1 = normalize(vec2(cos(b1), sin(b1)));
    vec2 r2 = normalize(vec2(cos(b2), sin(b2)));
    gFold = mat3(r1.x, r1.y, 0.0, -r1.y, r1.x, 0.0, 0.0, 0.0, 1.0) * mat3(1.0, 0.0, 0.0, 0.0, r2.x, r2.y, 0.0, -r2.y, r2.x);
    gShift = vec3(0.92 + 0.10 * sin(t * 0.13), 0.42 + 0.12 * sin(t * 0.19 + 2.0), 0.10);
    gWring = 0.9 * sin(along * 0.37 + 0.4) + 0.5 * build * (1.0 - open);
    float s1 = along * 0.33;
    float s2 = 0.50 * sin(along * 0.61) + 0.25 * open;
    vec2 u1 = normalize(vec2(cos(s1), sin(s1)));
    vec2 u2 = normalize(vec2(cos(s2), sin(s2)));
    gSpin = mat3(1.0, 0.0, 0.0, 0.0, u2.x, u2.y, 0.0, -u2.y, u2.x) * mat3(u1.x, 0.0, -u1.y, 0.0, 1.0, 0.0, u1.y, 0.0, u1.x);
    // Shape to shape: each in turn has the most weight, and there is always some of the next one in it.
    float turnBy = along * 0.62 + 0.3;
    gShape = pow(max(0.5 + 0.5 * cos(turnBy - vec4(0.0, 1.5708, 3.1416, 4.7124)), 0.0) + 1e-4, vec4(5.0));
    gShape /= dot(gShape, vec4(1.0));
    gWheel = vec2(cos(0.5 + along * 0.23), sin(0.5 + along * 0.23));
    gLand0 = -1.95;

    float narrow = smoothstep(0.45, 1.0, min(uSceneView.x, 1.0));
    float far = mix(4.7, 3.55, narrow) * exp(-0.62 * (2.0 * terraKnobN(5) - 1.0)) * (1.0 - 0.30 * build * (1.0 - open) + 0.14 * open + 0.10 * sin(along * 0.47 + 1.0) * (1.0 - build) + 0.35 * max(knobTwin, 0.0));
    vec3 ro;
    vec3 rd;
    camFly(uv, ro, rd);
    // The eye goes round it: one shoulder to the other, up over it and down by the raked ground.
    float az = 0.95 * sin(along * 0.55 - 1.2) * (1.0 - 0.72 * open) + 0.12 * sin(t * 0.11);
    float ca = cos(az);
    float sa = sin(az);
    ro = vec3(-sa * far, 0.20 + 0.75 * sin(along * 0.41 + 0.5) - 0.25 * (far / 4.0 - 1.0), -ca * far);
    rd.xz = vec2(ca * rd.x + sa * rd.z, -sa * rd.x + ca * rd.z);
    float tip = (ro.y + 0.12) / far;
    rd.y -= tip * 0.8;
    rd = normalize(rd);
    growEye(vec3(uCamPos.x, ro.y, uCamPos.z));

    float tt = 0.05;
    float hitT = -1.0;
    float used = 0.0;
    vec3 halo = vec3(0.0);
    float last = 1.0;
    for (int i = 0; i < TW_STEPS; i++) {
        if (float(i) >= uSteps || tt > TW_FAR) break;
        used = float(i);
        vec3 p = ro + rd * tt;
        float d = twMap(p);
        if (hitT > 0.0) break;
        last = d;
        if (d < 0.0012 * tt + 0.0004) {
            hitT = tt;
            continue;
        }
        if (gMat > 1.5) halo += twInk(0.92 - 0.22 * gTrap) * exp(-d * 20.0) * min(d, 0.05);
        tt += max(d, 0.002 * tt);
        if (p.y > 3.0 && rd.y > 0.0) { tt = TW_FAR + 1.0; }
    }
    if (hitT < 0.0 && tt < TW_FAR && last < 0.03 * tt) hitT = tt;
    vec3 p = ro + rd * hitT;
    float mat = gMat;
    float turn = gTurn;
    float trap = gTrap;
    vec3 f = gAt;
    vec3 n = vec3(0.0);
    if (hitT > 0.0) n = twNormal(p, 0.0007 * hitT + 0.0008);
    float ndv = clamp(dot(n, -rd), 0.0, 1.0);
    vec3 rf = reflect(rd, n);

    // The liquid and the dome, each read here for what is behind and once more for what is hit: bent by the form,
    // unbent at its edge, and in its mirror.
    vec4 back = vec4(0.0);
    vec4 wet = vec4(0.0);
    vec3 dome = vec3(0.0);
    vec3 env = vec3(0.0);
    for (int i = min(int(uSpawn), 0); i < (hitT > 0.0 ? 2 : 1); i++) {
        vec4 q = twLiquid(i < 1 ? uv : uv + (mat > 0.5 ? 0.55 : 0.30) * n.xy * ndv * ndv);
        vec3 c = twSky(i < 1 ? rd : rf, i < 1 ? 1.0 : 0.6);
        if (i < 1) {
            back = q;
            dome = c;
        } else {
            wet = q;
            env = c * 1.8;
        }
    }
    // The dome is leaded glass over the liquid: its lines stay, its panes are the liquid's.
    vec3 sky = dome * (0.55 + 0.6 * back.a) + back.rgb * back.a * 0.42;
    vec3 col = sky;
    if (hitT > 0.0) {
        float fre = pow(1.0 - ndv, 4.0);
        vec3 l = normalize(vec3(-0.55, 0.75, -0.62));
        float dif = clamp(0.30 + 0.70 * dot(n, l), 0.0, 1.0);
        // Strip lights round the horizon of the mirror world.
        env += clamp(terraPal(0.3 + rf.y * 0.8 + 0.3 * rf.x + 0.03 * t), 0.0, 1.0) * pow(0.5 + 0.5 * cos(rf.y * 11.0 + 2.0 * rf.x), 3.0) * 0.85;
        float spec = pow(max(dot(rf, l), 0.0), 36.0);
        float ao = terraStepAO(used);
        // The jewel is a lamp: it lights whatever faces the middle of the solid.
        vec3 toCore = vec3(0.0, 0.20, 0.0) - p;
        float dl = length(toCore);
        float inner = max(dot(n, toCore / dl), 0.0) / (0.25 + dl * dl * 2.0) * (0.5 + gLoud);
        vec3 lamp = twInk(0.93) * 1.6 + 0.25;
        vec3 emit = vec3(0.0);
        vec3 film = 0.5 + 0.5 * cos(TERRA_TAU * (vec3(0.0, 0.33, 0.67) + 1.3 * ndv + 0.35 * p.y + 0.2 * p.x + 0.05 * t));
        vec3 base;
        float shine;
        if (mat > 1.5) {
            // Jewel and halo: orbit-trap inks, gilt at the finest rings.
            float k = clamp(trap, 0.0, 2.0);
            base = mix(twInk(0.90 - 0.36 * k + 0.5 * dl), twInk(0.20 + 0.5 * k + 0.3 * dl), smoothstep(0.2, 0.8, k));
            base = mix(base, twInk(0.55 + 0.42 * length(p.xy) - 0.04 * t), 0.75 * (0.5 + 0.5 * sin(k * 19.0 + length(p.xy) * 5.0 - 0.6 * t)));
            base = mix(base, wet.rgb * 1.3 * wet.a, 0.30);
            shine = 0.55;
            float core = smoothstep(0.75, 0.15, dl);
            emit = base * (0.30 + 1.6 * core * (0.4 + gLoud)) + (twInk(0.86) + 0.3) * gHat * smoothstep(0.30, 0.05, k) * 0.8;
            emit += base * 0.8 * gKick * terraShock(length(p.xy - vec2(0.0, 0.2)), gKick, 3.0, 2.0);
        } else if (mat > 0.5) {
            // The ribbon: engraved wires along it, its note, and the jewel's light at its rims.
            float w = fract(turn) - 0.5;
            float n12 = mod(floor(turn), 12.0);
            float note = sndChroma(n12);
            vec3 clay = mix(vec3(0.95, 0.86, 0.78), twInk(0.08 + 0.055 * n12) + 0.10, 0.10 + 0.40 * smoothstep(0.0, 0.45, gChrome));
            vec3 pearl = mix(clay, 0.35 + 0.75 * film, 0.50);
            base = mix(clay, pearl, smoothstep(0.0, 0.5, gChrome));
            base = mix(base, film * 0.55 + 0.12, smoothstep(0.5, 1.0, gChrome) * 0.8);
            base = mix(base, wet.rgb * (0.35 + 1.1 * wet.a), 0.62 * smoothstep(0.0, 0.40, gChrome) * smoothstep(1.15, 0.7, gChrome));
            shine = mix(0.10, 1.0, gChrome);
            float px = hitT * 0.0025 / TW_PITCH / (ndv + 0.25);
            float wire = abs(fract(w * 9.0) - 0.5);
            float cut = (1.0 - smoothstep(0.10, 0.16 + 9.0 * px, wire)) * smoothstep(0.11, 0.04, px);
            base *= 1.0 - 0.45 * cut;
            // Runes between the wires, denser toward the middle.
            emit = (twInk(0.05 + 0.0833 * n12) + 0.06) * note * note * (0.25 * smoothstep(1.0, 0.5, gChrome) + 0.12 + mix(0.7, 1.5, min(gChrome * 2.0, 1.0)) * cut + 1.4 * smoothstep(0.36, 0.46, abs(w)));
            // The jewel's light spills over the edges of every turn.
            emit += (twInk(0.88) + 0.2) * smoothstep(0.30, 0.02, abs(length(f) - 0.5)) * 0.10 * (gLoud + gSnare);
        } else {
            float ll = length(p.xz - vec2(0.0, 0.16));
            float sp = ll / 0.16 - atan(p.x, -p.z) / TERRA_TAU;
            float px = hitT * 0.0022 / 0.16 / (ndv + 0.12);
            float g = abs(fract(sp) - 0.5) * 2.0;
            float line = smoothstep(0.80 - px, 0.98, 1.0 - g) * smoothstep(0.8, 0.2, px);
            float turnN = floor(sp);
            float note = sndChroma(mod(turnN, 12.0));
            base = mix(twInk(0.34) * 0.25, twInk(0.20) * 0.45, clamp((p.y - gLand0) * 0.9, 0.0, 1.0)) + 0.01;
            base = mix(base, wet.rgb * wet.a * 0.75, 0.75);
            shine = 0.35;
            // Between the grooves the ground is inlaid with the fold, laid out round the neck.
            vec2 z2 = p.xz - vec2(0.0, 0.16);
            float in_ = 1.0;
            if (ll < 5.5) in_ = twFold(vec3(z2 * 0.42, 0.0), gFolds) / 0.42;
            float tr = clamp(gTrap, 0.0, 2.0);
            float fine = hitT * 0.0022 / (ndv + 0.12);
            float inlay = (1.0 - smoothstep(0.0, 0.010 + fine, in_)) / (1.0 + 9.0 * fine) * smoothstep(5.5, 1.5, ll);
            base = mix(base, twInk(0.90 - 0.36 * tr) * 0.8, 0.75 * inlay);
            float run = pow(0.5 + 0.5 * cos(sp * TERRA_TAU / 12.0 - t * 1.6), 8.0);
            emit = twInk(0.90 - 0.36 * tr) * inlay * (0.22 + 0.5 * gLoud * exp(-ll * 0.5) + 0.8 * terraShock(ll, gKick, 7.0, 1.2));
            emit += twInk(0.52 + 0.03 * ll) * line * (0.16 + 0.9 * note * note + 0.5 * run);
            emit += (twInk(0.48) + 0.1) * terraShock(ll, gKick, 7.0, 1.2) * 0.5;
        }
        col = base * (dif * vec3(1.0, 0.95, 0.90) * 1.30 + 0.20 * twInk(0.40) + 0.10);
        col += base * lamp * inner * 2.2;
        col = mix(col, env * mix(vec3(1.0), base * 1.6, 0.6), clamp(shine * (0.22 + 0.75 * fre + 0.6 * smoothstep(0.6, 1.0, shine)), 0.0, 0.92));
        col += spec * shine * 0.9 + twInk(0.45) * fre * 0.35;
        col *= mix(1.0, ao, 0.8);
        col += emit;
        float haze = 1.0 - exp(-pow(hitT * 0.060 / gTerraReach, 2.2));
        col = mix(col, sky, haze);
    }
    col += halo * (1.6 + 1.6 * gLoud) * gTerraGlow;

    col *= 0.94 + 0.08 * clamp(SND_LEVEL, 0.0, 1.5);
    col *= 0.78 + 0.22 * (1.0 - smoothstep(0.6, 2.2, length(uv)));
    col = col * (1.0 + 0.10 * col) / (1.0 + 0.32 * col);
    fragColor = vec4(grade(col), 1.0);
}

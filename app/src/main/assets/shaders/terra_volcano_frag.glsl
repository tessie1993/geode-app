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

// Terrain Volcano: THE FURNACE TEMPLE. Inside the mountain stands a temple nobody built, and over its lake of
// lava turns a cut stone of black glass and fire that has no fixed shape: octahedron, cube, dodecahedron and rhombic
// dodecahedron pass into one another, and through their faces one sees the fractal they are cut from. One looks in
// from a passage in the wall: the passage's own carving near by, the stone in the middle over its altar, the apse
// with its lava falls behind it, and over the broken roof a snowflake standing before the sun.
//
// THE FRACTALS are two, and unlike each other on purpose. The stone is a quaternion Julia set, z -> z*z + c in four
// dimensions, seen in a slice, behind the mirrors of a polyhedron (mirror()) and cut to that polyhedron's faces (solid()).
// Constant, slice, mirrors and solid all glide, so it flows from form to form. At c = 0 the set is a plain ball, so a
// build can close it to a smooth crystal and the drop break it open.
// The temple is a limit set in the Kleinian way: a box fold and a sphere inversion, over and over, which leaves
// columns, domes and tracery at every scale; the hall is cut out of it, and its fold is what the space knobs bend.
//
// THE MARCH is one loop. A ray that meets the lake is turned round and goes on, so the reflection costs only the
// steps it takes. The stone is only computed inside a ball round it, the temple's folds drop out with distance.
//
// ---- audio ------------------------------------------------------------------
//
//   kick      a ring of heat runs out from the stone over the lake and up the temple's seams; the body swells
//   snare     the crust splits: for a moment more fire than glass shows; lightning in the smoke
//   bass      the lake's level and glow, and the falls' weight
//   mid       turns the set behind its mirrors, so singing makes the facets run
//   spectrum  the seams of the temple light band by band from the floor to the roof
//   hats      sparks
//   phrase    the stone goes on to its next solid and its next set
//   build up  it closes to a smooth crystal; then with every bar it becomes another solid, opened further, the lava
//             climbs over the altar, the carving grows out of the apse and the fire turns from orange to plasma
//   bar       the viewer moves on round the hall, now high, now low, now nearer
//   drop      it breaks open: the full fractal, larger than before, and every fall pours
//
// ---- controls ---------------------------------------------------------------
//
//   k0 PULSE    Heartbeat      how hard the kick swells the stone and sends its ring of heat out
//   k1 TEXTURE  Carving        from smooth melted rock to the finest temple tracery
//   k2 FLOW     Tumbling       from a stone that holds its form to one that twists and never settles
//   k3 TONE     Fire Colour    from cold blue sulphur fire through orange to violet plasma
//   k4 BUILD    Crystal Bloom  from a closed smooth crystal to the fractal fully unfolded
//   k5 SPACE    Hall Size      from a tight chapel round it to a cathedral with the stone far off
// Complexity (uMorph) folds the temple finer; Chaos (uWarp, uTurbulence, uTwist) bends and wrings the stone; Energy
// (uIntensity) scales every reaction; Spawn opens it; Fractal inlays its skin again; Front and Back layer move
// the passage and the apse; a birth is a bubble of lava. Detail sets steps and folds.

float gClock;
float gLake;       // the lava's level: it climbs in a build
vec4 gC;           // the set's constant
float gSlice;
float gBody;       // its size
mat3 gPose;
mat3 gInner;       // how the set stands inside its mirrors
vec4 gSolid;
float gCut;        // how far out the solid's faces lie
float gFacet;      // how strong the mirrors are
float gWring;
vec3 gFold;        // the temple's box
float gInv;
float gScale;
int gFolds;
float gHall;
float gNear;       // half the passage's width
float gTall;
vec2 gAim;         // from the middle to the viewer
float gRough;
float gProud;      // how far the apse's carving grows out of the wall
/** What the last map() was nearest to: 0 temple, 1 the stone. And their traps. */
float gKind;
vec4 gTrap;

/** Which solid the body is cut to: octahedron, cube, dodecahedron, rhombic dodecahedron, weighed by gSolid. */
float solid(vec3 p) {
    vec3 a = abs(p);
    float d = 0.0;
    if (gSolid.x > 0.0) d += gSolid.x * dot(a, vec3(0.57735)) * 1.12;
    if (gSolid.y > 0.0) d += gSolid.y * max(a.x, max(a.y, a.z)) * 1.18;
    if (gSolid.z > 0.0) d += gSolid.z * max(dot(a.xy, vec2(0.85065, 0.52573)), max(dot(a.yz, vec2(0.85065, 0.52573)), dot(a.zx, vec2(0.85065, 0.52573))));
    if (gSolid.w > 0.0) d += gSolid.w * max(a.x + a.y, max(a.y + a.z, a.z + a.x)) * 0.70711 * 1.04;
    return d;
}

/** A mirror that fades in: at m = 0 it is not there, on the way it presses space flat, which never lengthens a step. */
vec3 mirror(vec3 p, vec3 n, float m) {
    return p - 2.0 * m * min(dot(p, n), 0.0) * n;
}

/** The body: distance to a Julia set of the quaternions, seen in one slice. */
float stone(vec3 p) {
    vec3 q = gPose * p / gBody;
    float cutTo = solid(q) - gCut;
    float a = gWring * q.y;
    float ca = cos(a);
    float sa = sin(a);
    q.xz = mat2(ca, -sa, sa, ca) * q.xz;
    // The mirrors of the cube, and of the icosahedron beyond them: the set takes on the solid's own symmetry.
    q = mirror(q, vec3(1.0, 0.0, 0.0), gFacet);
    q = mirror(q, vec3(0.0, 1.0, 0.0), gFacet);
    q = mirror(q, vec3(0.0, 0.0, 1.0), gFacet);
    q = mirror(q, vec3(-0.5, -0.809017, 0.309017), gFacet * gSolid.z);
    q = mirror(q, vec3(0.70711, -0.70711, 0.0), gFacet * (1.0 - gSolid.z));
    q = mirror(q, vec3(0.0, 0.70711, -0.70711), gFacet * (1.0 - gSolid.z));
    q = gInner * q;
    vec4 z = vec4(q, gSlice);
    float r2 = dot(z, z);
    float dz = 1.0;
    vec4 trap = vec4(1e3);
    for (int i = 0; i < 9; i++) {
        dz *= 4.0 * r2;
        z = vec4(z.x * z.x - dot(z.yzw, z.yzw), 2.0 * z.x * z.yzw) + gC;
        r2 = dot(z, z);
        if (i < 5) trap = min(trap, vec4(abs(z.x), abs(z.y + 0.1), r2, abs(z.z - z.w)));
        if (r2 > 24.0) break;
    }
    gTrap = trap;
    // Where the solid's face cuts through the set one sees its inside, as a stone is cut.
    return max(0.25 * log(max(r2, 1.0001)) * sqrt(r2 / max(dz, 1e-6)), cutTo * 0.84) * gBody;
}

/** The temple before the hall is cut from it: box fold, sphere inversion, turned inside out by a negative scale. */
float temple(vec3 p, int folds) {
    vec3 c = p;
    float dr = 1.0;
    vec4 trap = vec4(1e3);
    for (int i = 0; i < 9; i++) {
        if (i >= folds) break;
        p = 2.0 * clamp(p, -gFold, gFold) - p;
        float r2 = max(dot(p, p), 1e-4);
        trap = min(trap, vec4(abs(p), r2));
        float k = clamp(gInv / r2, 1.0, 4.0 * gInv);
        p = p * k * gScale + c;
        dr = dr * k * abs(gScale) + 1.0;
    }
    gTrap = trap;
    return (length(p) - 2.0) / dr;
}

float smax(float a, float b, float k) {
    float h = max(k - abs(a - b), 0.0) / k;
    return max(a, b) + h * h * k * 0.25;
}

float map(vec3 p, float t) {
    // The hall: a tall drum with a passage towards the viewer, an altar left standing in its middle.
    float r = length(p.xz);
    float hall = r - gHall - 0.25 * p.y * smoothstep(0.0, 3.0, p.y);
    vec2 e = vec2(dot(p.xz, gAim.yx * vec2(1.0, -1.0)), dot(p.xz, gAim));
    float pass = max(length(vec2(e.x, max(p.y - 0.55 * gTall, 0.0))) - gNear, -e.y);
    float mound = r - 0.34 - 0.55 * smoothstep(-0.95, -1.75, p.y);
    float room = min(hall, pass);
    room = max(room, -max(mound, p.y + 1.02));
    float rock = -room;
    float d = rock;
    vec4 trap = vec4(1.0);
    if (rock < 0.95) {
        // Only near the cut face is the carving worth its folds.
        int n = gFolds - (t > 5.0 ? 2 : (t > 2.5 ? 1 : 0));
        // Seven bays round the hall, mirrored at their piers, and the piers wind up the wall: nothing in it stands upright.
        float bay = TERRA_TAU / 7.0;
        float way = atan(p.x, -p.z) + 0.24 * p.y;
        way = abs(mod(way + 0.5 * bay, bay) - 0.5 * bay);
        float carve = temple(vec3(r * sin(way), p.y, r * cos(way)) * 0.62, n) / 0.74;
        trap = gTrap;
        // Tracery stands free before a wall that its own traps carve in relief.
        d = min(smax(rock - 0.15 - gProud * smoothstep(0.3, -1.0, e.y), carve, 0.05), rock + 0.42 - gRough * min(0.55 * (trap.x + trap.y) + 0.4 * trap.z, 1.0));
    }
    // The roof is broken open.
    d = max(d, p.y - gTall - 0.5 * sin(p.x * 1.7 + 0.6) * cos(p.z * 1.3) - 0.18 * sin(p.x * 5.0 + p.z * 3.0) + 0.45 * min(trap.y, 0.8) - 0.15);
    gKind = 0.0;
    float ball = length(p) - gBody * 1.55;
    if (ball < d) {
        float b = ball > 0.25 ? ball : stone(p);
        if (ball > 0.25) gTrap = vec4(1.0);
        if (b < d) {
            d = b;
            gKind = 1.0;
            trap = gTrap;
        }
    }
    gTrap = trap;
    return d;
}

/** The fire's colours by heat, 0..1: the tone knob turns the wheel under them. */
vec3 gFireA;
vec3 gFireB;
vec3 fire(float h) {
    vec3 c = mix(gFireA * 0.35, gFireA, smoothstep(0.0, 0.45, h));
    c = mix(c, gFireB, smoothstep(0.35, 0.9, h));
    return mix(c, vec3(1.0, 0.97, 0.88), 0.8 * smoothstep(0.9, 1.3, h)) * (0.25 + 1.35 * h);
}

/** Thin film on black glass. */
vec3 film(float x) {
    return 0.5 + 0.5 * cos(TERRA_TAU * (x + vec3(0.0, 0.33, 0.67)));
}

/** Gold wire let into the facets: mirrors, a step and a turn, five times. The distance to the nearest wire. */
float inlay(vec3 q) {
    float sc = 1.0;
    float d = 1e3;
    for (int i = 0; i < 5; i++) {
        q = abs(q) - vec3(0.52, 0.40, 0.30);
        q.xy = mat2(0.8, 0.6, -0.6, 0.8) * q.xy;
        q.yz = mat2(0.9211, 0.3894, -0.3894, 0.9211) * q.yz;
        d = min(d, min(abs(q.x), abs(q.z)) / sc);
        q *= 1.75;
        sc *= 1.75;
    }
    return d;
}

void main() {
    vec2 uv = view();
    terraSetup();
    gClock = terraTime();
    float energy = min(terraEnergy(), 1.6);
    float drive = clamp(uSoundDrive, 0.0, 1.5) * energy;
    float kPulse = terraKnobN(0);
    float kCarve = terraKnobN(1);
    float kRest = terraKnobN(2);
    float kTone = terraKnobN(3);
    float kHatch = terraKnobN(4);
    float kHall = terraKnobN(5);
    float beatK = kPulse * kPulse * 4.0;
    float kick = clamp(SND_KICK_ENV * drive, 0.0, 1.2);
    float snare = clamp(SND_SNARE_ENV * drive, 0.0, 1.0);
    float hat = clamp(SND_HAT_ENV * drive, 0.0, 1.0);
    float bass = clamp(SND_BASS_PRESENCE * drive, 0.0, 1.2);
    float mid = clamp(SND_MID_PRESENCE * drive, 0.0, 1.2);

    float state = floor(SND_SECTION_STATE + 0.5);
    float into = SND_SECTION_BARS + SND_BAR_PHASE;
    // Bars, each eased in over its first part: the tracker may correct the phase later in a bar and must not be seen to.
    float turnIn = smoothstep(0.0, 0.42, SND_BAR_PHASE);
    float bars = mod(SND_BAR_COUNT, 256.0) + turnIn;
    // The build's own bars; past eight they go back down, so a long build never stands still.
    float climb = state == 2.0 ? SND_SECTION_BARS + turnIn : 0.0;
    float stage = 8.0 - abs(mod(climb, 16.0) - 8.0);
    float shut = 0.35 * smoothstep(0.2, 0.77, gSong.build) + (state == 2.0 ? 0.62 * (1.0 - exp(-1.2 * climb)) : 0.0);
    if (state == 3.0) shut = 1.0 - smoothstep(0.0, 0.35, into);
    float swell = state == 3.0 ? 5.0 * shut : stage;     // what mounted in the build runs out in the drop's first moments
    float drop = state == 3.0 ? smoothstep(0.0, 1.0, into) : (state == 4.0 ? 1.0 - gSong.calm : 0.0);

    gLake = -1.55 + 0.085 * swell + 0.04 * bass;

    // ---- the stone ----
    // Four sets it goes between, all with a body and not dust, one to a solid.
    vec4 K[4] = vec4[4](vec4(-0.20, 0.60, 0.20, 0.20), vec4(-1.0, 0.20, 0.03, 0.0), vec4(-0.162, 0.163, 0.560, -0.399), vec4(-0.08, 0.05, -0.80, -0.025));
    float ph = SND_PHRASE_INDEX + smoothstep(0.0, 0.5, SND_PHRASE_PHASE) + 0.05 * gClock + climb;
    int k0 = int(mod(floor(ph), 4.0));
    float f = fract(ph);
    f = f * f * (3.0 - 2.0 * f);
    vec4 c = mix(K[k0], K[(k0 + 1) & 3], f);
    gSolid = vec4(0.0);
    gSolid[k0] = 1.0 - f;
    gSolid[(k0 + 1) & 3] += f;
    // Half way between two kinds it would be nearly a ball: it keeps its size of constant instead.
    c *= mix(length(K[k0]), length(K[(k0 + 1) & 3]), f) / max(length(c), 0.2);
    float writhe = kRest * kRest * 4.0;
    c += (0.045 * min(writhe, 1.0) + 0.022 * max(writhe - 1.0, 0.0)) * (0.7 + 1.2 * mid) * vec4(sin(gClock * 0.41), sin(gClock * 0.53 + 1.0), sin(gClock * 0.37 + 2.0), sin(gClock * 0.29 + 4.0));
    c += 0.10 * uWarp * vec4(sin(gClock * 0.9), cos(gClock * 0.7), sin(gClock * 1.1), 0.0);
    float hatch = clamp((0.86 + 0.14 * drop) * (1.0 - shut) + shut * min(0.16 * stage, 0.85) + 1.7 * min(kHatch - 0.5, 0.0) + 0.24 * max(kHatch - 0.5, 0.0) + 0.12 * uSpawn, 0.0, 1.12);
    gC = c * hatch;
    gSlice = 0.10 * sin(gClock * 0.23) * writhe + 0.07 * kick * beatK * hatch;
    gBody = (0.80 + 0.10 * bass + 0.34 * drop + 0.50 * max(kHatch - 0.5, 0.0) - 0.12 * shut + 0.045 * swell) * (1.0 + 0.055 * kick * beatK);
    gWring = 0.9 * uTwist + 0.35 * uTurbulence * sin(gClock * 0.6) + 3.4 * max(kRest - 0.5, 0.0) * sin(gClock * 0.33 + 0.9);
    float a = gClock * 0.24 + 0.4 * sin(gClock * 0.1);
    float b = 0.5 * sin(gClock * 0.17) + 0.6 + 0.5 * swell;
    float ca = cos(a);
    float sa = sin(a);
    float cb = cos(b);
    float sb = sin(b);
    gPose = mat3(ca, 0.0, -sa, 0.0, 1.0, 0.0, sa, 0.0, ca) * mat3(cb, sb, 0.0, -sb, cb, 0.0, 0.0, 0.0, 1.0);

    // Its mirrors never leave, they only weaken; its faces close in when it is shut and ride out in the drop.
    gFacet = 0.86 + 0.14 * sin(gClock * 0.19 + 1.0);
    gCut = mix(1.02 + 0.16 * sin(gClock * 0.31) + 0.10 * mid, 0.80 + 0.05 * stage * (1.0 - 0.06 * stage), shut) + 0.22 * drop + 0.30 * (kHatch - 0.5);
    float g = 0.17 * gClock * (0.4 + 1.2 * kRest) + 0.7 * mid;
    float cg = cos(g);
    float sg = sin(g);
    gInner = mat3(cg, sg, 0.0, -sg, cg, 0.0, 0.0, 0.0, 1.0) * mat3(1.0, 0.0, 0.0, 0.0, 0.8, 0.6, 0.0, -0.6, 0.8);

    // ---- the temple ----
    float melt = sin(gClock * 0.071);
    gFold = vec3(1.0 + 0.05 * melt, 1.0 + 0.06 * sin(gClock * 0.053 + 2.0), 1.0);
    gInv = 1.0 + 0.08 * sin(gClock * 0.043 + 1.0) + 0.10 * uMorph;
    gRough = mix(0.0, 0.22, smoothstep(0.0, 0.5, kCarve));
    // In a build the carving grows out of the walls towards the crystal.
    gProud = 0.55 * shut * (1.0 - 0.45 * kick);
    gScale = -1.88 + 0.07 * sin(gClock * 0.061) - 0.10 * uMorph + 0.07 * shut;
    gFolds = clamp(int(2.0 + 6.0 * kCarve + 1.5 * uMorph), 2, uSteps < 60.0 ? 5 : 8);
    float wide = mix(0.62, 1.75, kHall);
    gHall = (2.55 - 0.30 * shut + 0.35 * drop) * wide * (1.0 + 0.25 * uBackLayer);
    gTall = 2.35 * mix(0.75, 1.5, kHall);

    // ---- the eye, in the passage ----
    vec3 ro;
    vec3 rd;
    camFly(uv, ro, rd);
    float tall = clamp(uResolution.y / max(uResolution.x, 1.0), 1.0, 2.2);
    // Round the hall once in sixteen bars, a step to a bar; the passage goes with it, so the walls are never the same.
    float yaw = TERRA_TAU / 16.0 * bars + 0.24 * sin(gClock * 0.33) + 0.05 * uCamPos.x;
    float crane = 0.22 * sin(gClock * 0.29) + 0.62 * sin(1.1780972 * bars + 0.4);
    crane = mix(crane, -0.35 + 0.3 * sin(gClock * 0.29), drop * 0.7);
    float back = (2.6 + 0.75 * tall) * mix(0.80, 1.55, kHall) * (1.0 + 0.06 * drop - 0.028 * swell + 0.13 * sin(1.5707963 * bars + 0.5)) * (1.0 - 0.2 * uCamDolly);
    gAim = vec2(sin(yaw), cos(yaw));
    // The passage is as wide as the frame is where it opens, so its carving stands at both edges.
    gNear = max(uSceneView.x / uCamFocal * (back - gHall), 0.30) * (0.90 - 0.16 * shut - 0.35 * uFrontLayer) + 0.17;
    vec3 eye = vec3(sin(yaw) * back, 0.34 + crane + 0.06 * uCamPos.y, cos(yaw) * back);
    vec3 fw = normalize(vec3(0.0, 0.10, 0.0) - eye);
    float roll = 0.05 * sin(gClock * 0.17) + 0.09 * sin(0.7853982 * bars * 3.0);
    vec3 rt = normalize(cross(vec3(sin(roll) * cos(yaw), cos(roll), -sin(roll) * sin(yaw)), fw));
    mat3 look = mat3(rt, cross(fw, rt), fw);
    rd = look * rd;
    ro = eye;
    growEye(ro);
    float pix = 1.0 / (uCamFocal * uResolution.y * 0.5);

    // ---- the fire: a build burns hotter bar by bar, from its own colour to plasma ----
    kTone = clamp(kTone + 0.085 * swell, 0.0, 1.0);
    vec3 orange = vec3(1.0, 0.17, 0.02);
    vec3 gold = vec3(1.0, 0.52, 0.07);
    gFireA = kTone < 0.5 ? mix(vec3(0.03, 0.22, 1.0), orange, smoothstep(0.05, 0.45, kTone)) : mix(orange, vec3(0.75, 0.06, 1.0), smoothstep(0.55, 0.95, kTone));
    gFireB = kTone < 0.5 ? mix(vec3(0.20, 0.95, 1.0), gold, smoothstep(0.05, 0.45, kTone)) : mix(gold, vec3(1.0, 0.45, 0.85), smoothstep(0.55, 0.95, kTone));
    gFireA = mix(gFireA, terraPal(0.0), 0.16);
    gFireB = mix(gFireB, terraPal(0.12), 0.16);
    float heat = 0.80 + 0.25 * bass - 0.35 * shut + 0.09 * swell + 0.25 * drop;
    // The kick's ring, how far out it has come.
    float ring = (1.0 - clamp(SND_KICK_ENV, 0.0, 1.0)) * 5.5;
    float ringOn = kick * beatK;

    vec3 col = vec3(0.0);
    vec3 carry = vec3(1.0);
    float t = 0.02;
    float gone = 0.0;       // the way before the last turn
    float halo = 1e3;
    float left = 1.0;
    int most = int(clamp(uSteps * 1.15, 40.0, 150.0));
    int used = 0;
    bool hit = false;
    bool turned = false;
    vec3 p = ro;
    vec4 trap = vec4(1.0);
    float kind = 0.0;
    float far = 16.0;
    for (int i = 0; i < 150; i++) {
        if (i >= most) break;
        used = i;
        p = ro + rd * t;
        float lake = rd.y < 0.0 ? (gLake - ro.y) / rd.y : 1e4;
        float d = map(p, t + gone);
        if (gKind > 0.5) halo = min(halo, d);
        float eps = pix * (t + gone) * 0.9 + 0.0004;
        if (d < eps) {
            hit = true;
            trap = gTrap;
            kind = gKind;
            break;
        }
        t += d * 0.88;
        if (t > lake) {
            if (turned) break;
            // ---- the lake: plates of black glass on fire, and what they mirror ----
            vec3 s = ro + rd * lake;
            float way = lake + gone;
            float px = way * pix / max(-rd.y, 0.06);
            vec2 q = s.xz * 1.3 + 0.25 * vec2(sin(gClock * 0.11 + s.z), cos(gClock * 0.09 + s.x));
            vec2 cell = floor(q);
            float d1 = 8.0;
            float d2 = 8.0;
            for (int j = 0; j < 9; j++) {
                vec2 g = vec2(float(j % 3) - 1.0, float(j / 3) - 1.0);
                float h = terraHash(cell + g + 60.0);
                vec2 o = g + 0.5 + 0.38 * sin(gClock * 0.35 + TERRA_TAU * vec2(h, fract(h * 37.0))) - (q - cell);
                float dd = dot(o, o);
                if (dd < d1) { d2 = d1; d1 = dd; } else if (dd < d2) d2 = dd;
            }
            float seam = sqrt(d2) - sqrt(d1);
            float r = length(s.xz);
            float wave = exp(-abs(r - ring) * 5.0) * ringOn;
            float gap = 0.055 + 0.07 * bass + 0.16 * wave + 0.10 * exp(-r * 1.4) * (1.0 + drop);
            float hot = 1.0 - smoothstep(gap * 0.4, gap + 1.4 * px, seam);
            float glow = exp(-seam * 7.0);
            float grain = terraNoise(q * 7.0 + 3.0) * 0.6 + terraNoise(q * 19.0) * 0.4;
            vec3 n = normalize(vec3(0.05 * sin(q.x * 9.0 + 5.0 * grain) + 0.22 * wave * s.x / max(r, 0.1), 1.0, 0.05 * cos(q.y * 8.0 + 4.0 * grain) + 0.22 * wave * s.z / max(r, 0.1)));
            float fr = 0.10 + 0.90 * pow(1.0 - clamp(dot(-rd, n), 0.0, 1.0), 4.0);
            vec3 here = fire(clamp(hot * (0.55 + 0.45 * grain) * heat + 0.25 * wave, 0.0, 1.1)) * hot;
            here += gFireA * glow * (0.16 + 0.5 * wave) * heat;
            here += film(0.7 * grain + 0.25 * r + 0.3 * seam) * 0.030 * (1.0 - hot);
            here += fire(0.6) * exp(-r * r * 1.1) * 0.35 * (1.0 - hot);
            float fog = exp(-way * 0.075 / gTerraReach);
            col += carry * mix(gFireA * 0.10, here, fog);
            carry *= fr * (1.0 - hot) * fog;
            if (max(carry.r, max(carry.g, carry.b)) < 0.03) {
                left = 0.0;
                break;
            }
            ro = s + n * 0.01;
            rd = reflect(rd, n);
            rd.y = abs(rd.y) + 0.01;
            gone = way;
            t = 0.03;
            turned = true;
            halo = 1e3;
        }
        if (t > far) break;
        // Over the roof and going up: nothing more to meet.
        if (p.y > gTall + 0.9 && rd.y > 0.0) break;
    }

    if (left > 0.0) {
        float way = t + gone;
        vec3 here = vec3(0.0);
        if (hit) {
            float e = max(pix * way, 0.0007);
            vec3 n = vec3(0.0);
            for (int i = 0; i < 4; i++) {
                vec3 s = vec3((((i + 3) >> 1) & 1), ((i >> 1) & 1), (i & 1)) * 2.0 - 1.0;
                n += s * map(p + s * e, way);
            }
            n = normalize(n + 1e-6);
            float ao = clamp(1.0 - float(used) / float(most) * 0.85, 0.0, 1.0);
            ao = ao * ao * 0.8 + 0.2;
            float edge = pow(1.0 - clamp(dot(n, -rd), 0.0, 1.0), 3.0);
            vec3 rf = reflect(rd, n);
            // The lake lights everything from below, the stone from the middle, the eclipse from above.
            float up = clamp(p.y - gLake, 0.0, 6.0);
            float below = (0.5 - 0.5 * n.y) * exp(-up * 0.55);
            float r = length(p);
            float wave = exp(-abs(r - ring) * 4.0) * ringOn;
            if (kind > 0.5) {
                // Black glass over fire: where the orbit came near a plane the crust is thin.
                float thin = min(trap.x, trap.y * 0.8);
                float split = 0.009 + 0.07 * snare + 0.022 * kick * beatK + 0.010 * bass + 0.012 * shut + 0.004 * drop;
                float vein = 1.0 - smoothstep(split * 0.25, split, thin);
                float deep = smoothstep(0.22, 0.0, trap.z);
                vec3 skin = film(0.9 * sqrt(trap.z) + 0.35 * trap.w + 0.5 * edge + 0.02 * gClock);
                skin = mix(skin, terraPal(trap.w + 0.3 * trap.z), 0.35);
                float key = max(dot(n, normalize(vec3(0.35, 0.9, 0.45))), 0.0);
                float spec = pow(max(dot(rf, normalize(vec3(0.3, 0.95, 0.3))), 0.0), 40.0);
                skin = mix(skin * skin, vec3(0.10, 0.45, 0.95) * skin, 0.45) * 1.35;
                here = skin * (0.07 + 0.50 * key * ao + 1.3 * edge) * vec3(0.75, 0.80, 1.0);
                // Engraved contours of the orbit, two pitches, drifting: the set's own shape drawn on every facet.
                float vq = sqrt(trap.z) + 0.6 * trap.w;
                float fine = smoothstep(0.012, 0.003, e);
                float line = abs(fract(vq * 7.0 - 0.10 * gClock) - 0.5) * 2.0;
                float hair = abs(fract(vq * 29.0 + 0.16 * gClock) - 0.5) * 2.0;
                here *= 0.62 + 0.55 * smoothstep(0.15, 0.55, line) + 0.22 * hair * fine;
                here += film(vq * 1.6 + 0.35 * dot(n, vec3(0.6, 0.7, 0.4)) - 0.04 * gClock) * smoothstep(0.16, 0.0, line) * (0.30 + 0.5 * hat);
                float wire = inlay(gPose * p / gBody * 1.25) * gBody;
                here = mix(here, mix(here, vec3(1.0, 0.62, 0.22), 0.7) * (0.35 + 0.9 * key + 1.2 * spec + 0.8 * edge) + film(vq + 0.5) * 0.10, (1.0 - smoothstep(0.004, 0.004 + 1.6 * e, wire)) * smoothstep(0.014, 0.004, e) * 0.9);
                // On open fire the wires stand dark, like leading in a window.
                here *= 1.0 - 0.35 * vein * (1.0 - smoothstep(0.006, 0.006 + 2.0 * e, wire)) * smoothstep(0.014, 0.004, e);
                here *= 0.75 + 0.25 * smoothstep(0.0, 0.05, wire);
                here += gFireA * below * 0.7;
                here += vec3(0.8, 0.9, 1.0) * spec * 0.8;
                float flow = terraNoise(vec2(trap.w * 9.0 - gClock * 0.6, trap.z * 7.0 + 3.0));
                here = mix(here, fire((0.18 + 0.75 * flow) * (0.35 + 0.65 * vein) * heat + 0.35 * deep * flow) * (0.30 + 0.85 * smoothstep(0.10, 0.65, line)) * (1.0 - 0.6 * (1.0 - smoothstep(0.006, 0.006 + 2.0 * e, wire))), clamp(vein * 0.95 + 0.22 * deep, 0.0, 1.0));
                if (uFractal > 0.0) {
                    float again = 0.5 + 0.5 * sin(60.0 * thin + 18.0 * trap.w);
                    here = mix(here, here * 0.35 + film(trap.w * 3.0) * 0.8 * again, 0.8 * clamp(uFractal, 0.0, 1.0) * smoothstep(0.02, 0.004, e));
                }
            } else {
                // The temple: basalt and gold leaf, seams that light band by band with height.
                float close = smoothstep(gHall - 0.2, gHall + 0.7, length(p.xz)) * step(0.0, dot(p.xz, gAim));
                float leaf = smoothstep(0.30, 0.06, trap.y);
                // Not on the hall's own mirror, which would draw one straight line down everything.
                float seam = smoothstep(0.045, 0.0, min(trap.x + 0.2, trap.z)) * (1.0 - 0.85 * close);
                vec3 rock = mix(vec3(0.050, 0.075, 0.150), terraPal(0.55 + 0.4 * trap.y) * 0.36, 0.35);
                rock = mix(rock, 0.30 * film(0.55 * trap.x - 0.45 * trap.z + 0.5 * trap.y + 0.22 * p.y + 0.55), 0.55);
                rock = mix(rock, vec3(0.95, 0.60, 0.22), leaf * 0.65);
                float band = clamp(sndSpectrum(clamp(0.05 + up / (gTall + 1.5) * 0.85, 0.0, 1.0)) * energy, 0.0, 1.2);
                vec3 toStone = -p / max(r, 0.01);
                float lamp = max(dot(n, toStone), 0.0) * (1.6 - 0.9 * shut) / (0.4 + 0.42 * r * r) * (1.0 - 0.80 * close);
                here = rock * ao * (gFireB * lamp * 1.9 + gFireA * below * 2.3 * heat * (1.0 - 0.6 * close) + vec3(0.30, 0.50, 1.10) * (0.30 + 0.78 * max(n.y, 0.0)) * smoothstep(-1.2, 2.2, p.y) * 3.2);
                here += rock * pow(max(dot(rf, toStone), 0.0), 12.0) * gFireB * 1.6 / (0.5 + 0.3 * r * r);
                here += fire(0.35 + 0.5 * band) * seam * (0.08 + 0.80 * band * band + 0.9 * wave) * 0.9;
                here += film(0.4 * trap.w + 0.1 * way) * edge * 0.10;
                // The falls: two, of unlike width, down the apse; and one thin one by the passage.
                float side = atan(p.x, -p.z);
                float jag = 0.05 * sin(p.y * 3.0 + 1.0) + 0.03 * terraNoise(vec2(p.y * 4.0 + gClock * 2.5, 3.0));
                float w1 = 1.0 - smoothstep(0.05 + 0.05 * bass + 0.03 * drop, 0.11 + 0.06 * bass + 0.04 * drop, abs(side + 0.50 + jag));
                float w2 = 1.0 - smoothstep(0.02 + 0.03 * drop, 0.06 + 0.03 * drop, abs(side - 0.66 - jag));
                float fall = max(w1, w2) * smoothstep(gTall * 0.9, gTall * 0.3, p.y) * (1.0 - 0.75 * shut) * smoothstep(0.8, 1.6, length(p.xz));
                float run = terraNoise(vec2(side * 26.0, p.y * 1.3 + gClock * 2.2)) * 0.6 + terraNoise(vec2(side * 60.0, p.y * 3.0 + gClock * 4.0)) * 0.4;
                here = mix(here, fire(0.12 + 0.75 * run), fall * smoothstep(0.15, 0.5, run + 0.35 * fall));
            }
            float fog = exp(-max(way - 2.5, 0.0) * 0.075 / gTerraReach);
            here = mix(gFireA * 0.05 * heat + vec3(0.040, 0.018, 0.075), here, fog);
        } else {
            // ---- over the roof: smoke lit from under, an eclipse, lightning ----
            vec3 s = rd;
            float h = clamp(s.y, 0.0, 1.0);
            vec2 q = s.xz / (0.35 + h) * 1.4;
            float puff = terraNoise(q * 1.7 + vec2(0.0, 0.10 * gClock));
            puff = terraNoise(q * 3.1 + 1.8 * puff + vec2(0.05 * gClock, 9.0)) * 0.6 + puff * 0.4;
            float fine = terraNoise(q * 9.0 + 3.0 * puff);
            here = mix(vec3(0.020, 0.018, 0.060), vec3(0.16, 0.05, 0.20), puff);
            here += gFireA * smoothstep(0.35, 0.85, puff) * (0.10 + 0.22 * bass) * (0.6 + 0.6 * fine);
            here += terraPal(0.3 + 0.5 * puff) * 0.10 * smoothstep(0.7, 0.3, puff);
            here += vec3(0.8, 0.85, 1.0) * terraStars(s, 0.012) * smoothstep(0.6, 0.3, puff);
            vec3 sunAt = normalize(-fw * vec3(-1.0, 0.0, -1.0) + vec3(0.0, 0.62, 0.0) + rt * 0.10);
            float m = length(s - sunAt);
            // What stands before the sun is a snowflake (Koch), slowly turning, its points folded in and out.
            vec2 e = vec2(dot(s - sunAt, rt), s.y - sunAt.y);
            float turn = atan(e.y, e.x) + 0.11 * gClock;
            float third = TERRA_TAU / 6.0;
            turn = mod(turn + 0.5 * third, third) - 0.5 * third;
            float size = 0.082;
            e = vec2(m * sin(turn), m * cos(turn) - size) / (1.1547 * size);
            float sc = 1.1547 * size;
            float bend = 0.45 + 0.07 * sin(gClock * 0.23) - 0.10 * bass;
            for (int i = 0; i < 4; i++) {
                e = vec2(3.0 * abs(e.x) - 0.5, 3.0 * e.y);
                sc /= 3.0;
                vec2 v = vec2(-cos(bend), sin(bend));
                e -= 2.0 * max(dot(e, v), 0.0) * v;
                e.x -= 0.5;
            }
            float disc = e.y * sc;
            float ray = 0.6 + 0.4 * sin(atan(dot(s - sunAt, rt), s.y - sunAt.y) * 9.0 + 2.0 * puff + gClock * 0.2);
            here *= smoothstep(-0.004, 0.004, disc);
            here += (gFireB + 0.4) * (exp(-abs(disc) * 90.0) * 0.9 + step(0.0, disc) * exp(-max(m - 1.25 * size, 0.0) * 9.0) * 0.40 * ray) * (0.8 + 0.4 * drop);
            // Lightning, one stroke at a time.
            float x = dot(s, rt) - 0.32 * (SND_SNARE_TOGGLE > 0.5 ? 1.0 : -1.0) - 0.10 * (terraNoise(vec2(s.y * 9.0, floor(gSong.beats))) - 0.5) - 0.05 * (terraNoise(vec2(s.y * 31.0, floor(gSong.beats) + 7.0)) - 0.5);
            here += vec3(0.75, 0.80, 1.0) * snare * (exp(-abs(x) * 260.0) * 1.2 + exp(-abs(x) * 14.0) * 0.16) * smoothstep(0.75, 0.35, s.y);
        }
        col += carry * here;
    }
    // The stone's own light in the air round it.
    col += carry * gFireA * exp(-halo * 7.0) * (0.16 + 0.22 * kick * beatK + 0.10 * drop) * (kind > 0.5 && hit ? 0.25 : 1.0) * (halo < 50.0 ? 1.0 : 0.0);
    // Sparks go up.
    col += fire(0.8) * terraMotes(uv, gClock * 0.5, vec2(0.06, -0.26), 0.10) * (0.12 + 0.8 * hat + 0.3 * drop) * 0.7;

    // Life: a bubble of lava.
    if (uLife > 0.0) {
        for (int k = 0; k < 3; k++) {
            if (!growBorn(k)) continue;
            vec3 at = eye + look * (uBirths[2 * k].xyz * 0.6 + vec3(0.0, 0.0, 2.0));
            vec3 v = normalize(look * vec3(uv, uCamFocal));
            float s = terraSphere(eye, v, at, 0.36 * growBirthScale(uBirths[2 * k], uBirths[2 * k + 1]));
            if (s > 0.0) {
                vec3 m = normalize(eye + v * s - at);
                float g = pow(1.0 - abs(dot(m, v)), 2.0);
                col = mix(col, fire(0.4 + 0.6 * terraNoise(m.xy * 4.0 + gClock)) * (0.4 + g) + film(g) * 0.2, 0.85);
            }
        }
    }

    col *= 0.90 + 0.14 * clamp(SND_INTENSITY * uSoundDrive, 0.0, 1.5);
    col *= 0.80 + 0.20 * (1.0 - smoothstep(0.6, 2.2, length(uv)));
    col = 1.0 - exp(-col * 2.1);
    col *= pow(max(uIntensity, 1.0), -0.6);
    fragColor = vec4(grade(col), 1.0);
}

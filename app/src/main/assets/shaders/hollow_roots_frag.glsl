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
//#include lib_hollow

// Hollow Roots: the cage of the world tree, and the turning solid hung in it. Family: Newton's fractal, extruded.
//
// Under the world, a tree stands with no top and no end: trunks, and between the trunks thinner trunks, and between
// those thinner ones, wound about each other. Half way up they bow out round a hollow and hold a seed, a glowing
// solid that is by turns a ball and a dodecahedron. Where they reach the floor the floor goes on as they are cut through: a pavement
// of stained glass, every tile the section of a root. The far walls of the cave are the same glass.
//
// THE FRACTAL is the word taken at its word. Newton's way of finding the roots of an equation, z -> z - f/f', sends
// every point of the plane to one of them, and the lands of the roots are plaited for ever along their borders. Cut
// the tree across at any height and that is the picture: each trunk is a root of an equation whose terms change
// with height, each thin stem between them a land that takes more steps to come home (rootsStep). A fourth root
// comes in from outside by degrees, the step is bent off its straight line, the trunks wind: the whole tree is
// re-plaited at once, and stays joined to its floor, because the floor is the same sum.
// THE GLASS IS MOLTEN: every pane is a drain, bands run down a spiral into its root for ever. The tree bends the
// wall's glass, wears it as bark, and goes back into it at its edges.
//
// Music: kick - a bulge of sap is swallowed down the trunks, and one ring runs out through all the glass; bass - the trunks thicken; snare - the plait jerks
// round; mids - the step bends, and every small stem winds; the twelve notes light the floor's tiles; hats -
// sparks in the air; build - bar by bar the cage winds itself shut round the seed, a fourth root
// comes in, the glass turns its colours; drop - it flies
// open, and the seed's fire stands up; every two bars another plait, while the eye walks
// round the tree. In silence the sap stands still.
// Knobs: 0 PULSE "Sap", 1 TEXTURE "Bark", 2 FLOW "Plait", 3 TONE "Glass and gold", 4 BUILD "Cage",
// 5 SPACE "Cave depth".
// Morph (Complexity) brings the fourth root, Warp bends the step, Turbulence gnarls the wood.
// Cost: three Newton steps a read, up to 90 reads; the floor's, the walls' and the seed's glass are one short read
// each where the ray ends.

/** What the last read hit: 0 the floor, 1 the tree, 2 the seed, 3 the near root, 4 its octahedra, 5 the cord. */
float gMat;
/** On the tree: the root it belongs to, how many steps away it was, the angle round it, how thick (its cage radius). */
vec4 gAt;

float gPulse;
/** The equation: three roots, and the fourth with how much of it there is. */
vec2 gA;
vec2 gB;
vec2 gC;
vec3 gD;
/** The step, a complex number near one. */
vec2 gLam;
float gWind;
float gCage;
float gThick;
float gSapAt;
float gSap;
float gHoard;
float gHeld;
float gNotes[12];
/** A pixel's width at the read, world units: stems finer than that are not drawn. */
float gLod;
/** The near root's height and depth, and the turn into the view it lies across. */
vec2 gNear;
mat2 gNearTurn;
vec3 gSeed;
float gSeedR;
mat3 gSeedTurn;

#define ROOTS_FLOOR (-2.55)

vec2 cmul(vec2 a, vec2 b) {
    return vec2(a.x * b.x - a.y * b.y, a.x * b.y + a.y * b.x);
}

vec3 rootsInk(vec3 own, float t) {
    return mix(own, hollowCol(gHollowTone + t), 0.30);
}

/** The plaits: bend of the step (x, y), how much of the fourth root, how far the cage opens. */
vec4 rootsPose(float n) {
    n = mod(n, 4.0);
    return n < 0.5 ? vec4(1.0, 0.0, 0.0, 0.80) : n < 1.5 ? vec4(1.08, 0.26, 0.15, 0.95) : n < 2.5 ? vec4(0.95, -0.12, 0.95, 0.85) : vec4(1.22, -0.30, 0.45, 1.02);
}

/** Bars since the song began, one rising number: the shapes and the camera walk along it, so neither ever jumps. */
float gWalk;
/**
 * How many bars a build has climbed, still climbing for as long as it lasts, and let go in the first third of the
 * drop's first bar. (SND_BUILD_UP itself is full within a second.) gBud is how tight that has wound things, 0..1.
 */
float gClimb;
float gBud;

void taleSetup() {
    float bars = SND_SECTION_BARS + clamp(SND_BAR_PHASE, 0.0, 1.0);
    float state = SND_SECTION_STATE;
    gWalk = gBars;
    gClimb = state > 1.5 && state < 2.5 ? bars : state > 2.5 ? 5.0 * (1.0 - smoothstep(0.0, 0.35, bars)) : 0.0;
    gClimb *= smoothstep(0.0, 0.3, gDrive);
    gBud = 1.0 - exp(-0.55 * gClimb);
}

void rootsSetup() {
    gPulse = 1.0 + 2.0 * neonKnob(0);
    float drive = gDrive * gPulse;
    for (int i = 0; i < 12; i++) gNotes[i] = sndChroma(float(i)) * gDrive;
    float bars = SND_SECTION_BARS + clamp(SND_BAR_PHASE, 0.0, 1.0);
    // Another plait every two bars, always on the way to the next.
    float n = floor(gWalk * 0.5);
    float go = smoothstep(0.25, 1.0, fract(gWalk * 0.5));
    gHeld = 0.0;
    if (abs(SND_SECTION_STATE - 3.0) < 0.5) {
        gHeld = smoothstep(0.0, 0.15, bars) * smoothstep(12.0, 5.0, bars);
    }
    vec4 pose = mix(rootsPose(n), rootsPose(n + 1.0), go);
    float bud = gBud;
    float flow = 1.0 + 2.0 * neonKnob(2);
    float mid = clamp(SND_MID_ATT * uSoundDrive - 0.6, 0.0, 1.2) * drive;
    gLam = pose.xy + vec2(0.0, 0.14 * sin(HOLLOW_TAU * hollowPhase(150.0)) + 0.10 * mid + 0.32 * neonFlow() + 0.35 * (flow - 1.0) * 0.5);
    // The build, bar by bar: the cage closes, the fourth root comes in, the step swirls, the glass turns its colours.
    gD.z = clamp(pose.z + 0.8 * gHeld + gHollowForm + 0.9 * smoothstep(1.0, 2.2, gClimb), 0.0, 1.3);
    gLam.y += 0.22 * smoothstep(2.0, 3.2, gClimb) * sin(1.3 * gClimb);
    gHollowTone += 0.12 * (floor(gClimb) + smoothstep(0.4, 1.0, fract(gClimb)));
    gCage = max(pose.w * (1.0 + 1.6 * neonKnob(4)) * (1.0 - 0.62 * bud) + 0.45 * gHeld, 0.05);
    gWind = (0.42 + 0.9 * neonKnob(2) + 0.20 * gClimb / (1.0 + 0.10 * gClimb) + 0.10 * sin(HOLLOW_TAU * hollowPhase(110.0))) - 0.3 * gHeld;
    gThick = 0.16 * clamp(SND_BASS_ATT * uSoundDrive - 0.6, 0.0, 1.2) * drive - 0.55 * neonKnob(4);
    gSapAt = mix(-2.4, 3.6, gKick);
    gSap = 0.62 * smoothstep(0.0, 0.25, gKick) * gPulse;
    // The three roots wander about the corners of a triangle; the fourth crosses in from outside.
    float w = HOLLOW_TAU * hollowPhase(130.0);
    float jerk = 0.30 * gSnareBounce * gPulse + HOLLOW_TAU * hollowPhase(40.0);
    vec2 a = vec2(1.0 + 0.10 * sin(w), 0.16 * cos(2.0 * w));
    vec2 b = vec2(-0.5 + 0.14 * sin(2.0 * w + 1.0), 0.866 + 0.10 * cos(w));
    vec2 c = vec2(-0.5 + 0.10 * cos(w + 2.0), -0.866 + 0.16 * sin(w + 0.5));
    mat2 r = hollowRot(jerk);
    gA = r * a;
    gB = r * b;
    gC = r * c;
    gD.xy = r * (vec2(0.15, 0.10) + vec2(1.5, 1.1) * (1.0 - 0.75 * min(gD.z, 1.0)));
    gHoard = 1.0 + 0.36 * min(gClimb, 7.0) + 0.6 * gThump * gPulse + 1.2 * gDrop;
    gSeed = vec3(0.0, 0.45 + 0.06 * sin(HOLLOW_TAU * hollowPhase(330.0)), 0.0);
    gSeedR = 0.40 * (1.0 + 0.05 * gKickBounce * gPulse + 0.30 * gHeld - 0.12 * bud);
    float t = HOLLOW_TAU * hollowPhase(210.0);
    gSeedTurn = mat3(cos(t), 0.0, -sin(t), 0.0, 1.0, 0.0, sin(t), 0.0, cos(t)) * mat3(1.0, 0.0, 0.0, 0.0, 0.88, -0.47, 0.0, 0.47, 0.88);
}

/**
 * One Newton step for (z-a)(z-b)(z-c)(z-d)^m: z less lam over the sum of 1/(z - root). dz takes on the step's stretch,
 * hit what it is nearest to (x the root, y how near).
 */
void rootsStep(inout vec2 z, inout float dz, out vec2 hit) {
    vec2 s = vec2(0.0);
    vec2 q = vec2(0.0);
    hit = vec2(0.0);
    for (int j = 0; j < 4; j++) {
        vec2 v = z - (j == 0 ? gA : j == 1 ? gB : j == 2 ? gC : gD.xy);
        float m = j == 3 ? gD.z : 1.0;
        float i2 = 1.0 / max(dot(v, v), 1.0e-9);
        vec2 u = vec2(v.x, -v.y) * i2;
        s += m * u;
        q += m * vec2(u.x * u.x - u.y * u.y, 2.0 * u.x * u.y);
        i2 *= min(m * 4.0, 1.0);
        if (i2 > hit.y) hit = vec2(float(j), i2);
    }
    float ss = 1.0 / max(dot(s, s), 1.0e-9);
    vec2 inv = vec2(s.x, -s.y) * ss;
    z -= cmul(gLam, inv);
    // 1 - lam q / s^2
    vec2 d = cmul(gLam, cmul(q, cmul(inv, inv)));
    dz *= max(length(vec2(1.0 - d.x, -d.y)), 1.0e-7);
}

/** How wide the tree stands at height y, and how fast that changes. */
vec2 rootsWide(float y) {
    float c = (y - 0.45) / 0.85;
    float bow = gCage * exp(-c * c);
    float foot = max(-1.0 - y, 0.0);
    float head = max(y - 1.7, 0.0);
    return vec2(0.36 + bow + 0.30 * foot * foot + 0.24 * head * head, -2.0 * c / 0.85 * bow - 0.60 * foot + 0.48 * head);
}

/** How close to its root a point starting at distance e has come after the three steps, as a logarithm. */
float rootsReach(float e) {
    float d = length(vec2(1.0 - gLam.x, gLam.y));
    float l = length(gLam);
    for (int i = 0; i < 3; i++) e = d * e + l * e * e;
    return log(max(e, 1.0e-30));
}

/** The levels rootsReach gives for a thin stem and a thick one, taken once. */
vec2 gLevel;

float gBark;
/** How far the tree is melted into the walls, 0..1. */
float gMelt;

/** The bark's cuts, a whole number apart: they run with the wood and wind round it. Each step has doubled the angle, so two turns of it are sixteen cuts. */
float rootsGrain(float y, float ang) {
    return y * 3.0 + ang * 0.31831 + 0.35 * sin(ang + y * 5.0) + 0.22 * sin(y * 11.0 - ang);
}

/** The tree at p: its distance, and gAt. */
float rootsTree(vec3 p) {
    vec2 wide = rootsWide(p.y);
    float rr = length(p.xz);
    float out2 = rr - 3.0 * wide.x;
    if (out2 > 0.5) return out2 * 0.6;
    vec2 z = hollowRot(gWind * 1.6 * p.y + 0.25 * sin(p.y * 1.7)) * p.xz / wide.x;
    if (gHollowChaos > 0.0) z += gHollowChaos * 0.10 * sin(z.yx * 5.0 + p.y * 6.0);
    float far = length(z);
    float dz = 1.0;
    float depth = 4.0;
    float size = 0.0;
    vec2 hit = vec2(0.0);
    vec2 back = vec2(0.0);
    for (int k = 0; k < 3; k++) {
        float was = dz;
        rootsStep(z, dz, hit);
        if (depth > 3.5 && hit.y > 2.6) {
            depth = float(k);
            size = 0.35 / was;
        }
    }
    // The nearest root now.
    vec2 w = z - gA;
    float id = 0.0;
    vec2 v = z - gB;
    if (dot(v, v) < dot(w, w)) { w = v; id = 1.0; }
    v = z - gC;
    if (dot(v, v) < dot(w, w)) { w = v; id = 2.0; }
    v = z - gD.xy;
    if (gD.z > 0.02 && dot(v, v) < dot(w, w)) { w = v; id = 3.0; }
    float l = max(length(w), 1.0e-30);
    // Stems thin toward the outside, thin round the hollow, and swell where the sap goes by.
    float cage = clamp((wide.x - 0.36) * 1.3, 0.0, 1.0) * smoothstep(2.2, 1.2, abs(p.y - 0.45));
    float sap = (p.y - gSapAt) * 1.5;
    float fat = 0.75 - 0.85 * cage + gThick + gSap * exp(-sap * sap) - 0.55 * max(far - 1.5, 0.0);
    fat -= 1.2 * smoothstep(12.0, 4.0, size * wide.x / gLod);
    float a = log(l);
    float lead = a - mix(gLevel.x, gLevel.y, fat);
    float ang = atan(w.y, w.x);
    gAt = vec4(id, depth, ang, size * wide.x / gLod);
    float bark = cos(HOLLOW_TAU * rootsGrain(p.y, ang)) * smoothstep(6.0, 30.0, gAt.w);
    float d = l / max(dz, 1.0e-30) * clamp(lead, -1.0, 0.9) * wide.x;
    float shear = far * (wide.x * (gWind * 1.6 + 0.3) * 0.7);
    d *= 0.9 / sqrt(1.0 + 0.6 * far * far * wide.y * wide.y + 0.6 * shear * shear);
    return min(d + 0.045 * min(size * wide.x, 1.0) * gBark * bark, 1.3);
}

/** The near root's middle line: x along the frame. */
vec3 rootsNear(float x) {
    return vec3(x, gNear.x + 0.55 * sin(x * 1.1 + 2.2) + 0.12 * sin(x * 3.1), gNear.y + 0.25 * sin(x * 1.7));
}

float hollowMap(vec3 p) {
    gMat = 1.0;
    float d = rootsTree(p);
    // The floor takes the tree in.
    // Round the seed there is room.
    vec3 q = p - gSeed;
    d = hollowSmax(d, 0.48 + gSeedR - length(q * vec3(1.0, 0.75, 1.0)), 0.2);
    float bed = p.y - ROOTS_FLOOR;
    if (bed < d) gMat = 0.0;
    d = hollowSmin(d, bed, 0.22);
    // The seed.
    // By turns a ball and a solid of twelve faces.
    float ball = length(q) - gSeedR;
    if (ball < 0.25) {
        vec3 k = abs(gSeedTurn * q);
        float solid = max(max(0.5257 * k.y + 0.8507 * k.z, 0.5257 * k.z + 0.8507 * k.x), 0.5257 * k.x + 0.8507 * k.y) - 0.90 * gSeedR;
        ball = mix(ball, solid, 0.5 - 0.5 * cos(gWalk * 1.57));
    }
    if (ball < d) {
        d = ball;
        gMat = 2.0;
    }
    // Its cord: two strands twined, up through the middle of the tree.
    if (p.y > gSeed.y) {
        float tw = p.y * 9.0;
        vec2 c = 0.035 * vec2(cos(tw), sin(tw));
        vec2 o = p.xz - 0.08 * vec2(sin(p.y * 2.3 + HOLLOW_TAU * hollowPhase(200.0)), cos(p.y * 1.9)) * smoothstep(0.4, 1.0, p.y);
        float cord = (min(length(o - c), length(o + c)) - 0.028) * 0.8;
        if (cord < d) {
            d = cord;
            gMat = 5.0;
        }
    }
    // A root crosses close by, ringed, with three nested octahedra on it.
    p.xz = gNearTurn * p.xz;
    vec3 n = rootsNear(p.x);
    vec2 o = p.yz - n.yz;
    float near = length(o) - 0.55;
    if (near < 0.3) {
        float th = atan(o.y, o.x);
        float rad = 0.17 + 0.05 * sin(p.x * 1.9) + 0.018 * sin(3.0 * th + p.x * 4.0) + 0.010 * sin(p.x * 23.0 + 2.0 * sin(th * 2.0)) + 0.05 * gSap * exp(-4.0 * (p.x - 3.0 * (0.5 - gKick)) * (p.x - 3.0 * (0.5 - gKick)));
        near = (length(o) - rad) * 0.7;
        if (near < d) {
            d = near;
            gMat = 3.0;
        }
        for (int i = 0; i < 3; i++) {
            float f = float(i);
            float x = -0.95 + 0.42 * f + 0.10 * f * f;
            vec3 b = p - rootsNear(x) - vec3(0.0, 0.10 + 0.07 * f, -0.14);
            float size = 0.27 - 0.07 * f;
            // An octahedron in an octahedron in an octahedron, each cut away to show the next, all turning.
            b.y -= 0.10;
            b.xz = hollowRot(0.4 * gBeats + 2.0 * f) * b.xz;
            b.xy = hollowRot(0.75 + 0.3 * f) * b.xy;
            vec3 k = abs(b);
            float octa = (k.x + k.y * 0.8 + k.z) * 0.61;
            float open2 = min(k.x + k.y, min(k.y + k.z, k.z + k.x)) - size * (0.22 + 0.10 * gKickBounce * gPulse);
            float dish = 9.0;
            for (int j = 0; j < 3; j++) {
                float r = size * (0.78 - 0.24 * float(j));
                dish = min(dish, j == 2 ? octa - r : max(abs(octa - r) - 0.012, open2));
            }
            dish *= 0.8;
            if (dish < d) {
                d = dish;
                gMat = 4.0;
            }
        }
    }
    return d;
}

float rootsField(vec3 p) {
    float m = 0.0;
    // One map call in a loop, as lib_hollow_march's hollowField: the world, then Life's births while they live.
    for (int i = min(int(uLife), 0); i < 4; i++) {
        if (i > 0 && !growBorn(i - 1)) continue;
        float c = hollowMap(i == 0 ? p : growBirthAt(i - 1, p));
        m = i == 0 ? c : min(m, growBirthDist(c));
    }
    return m;
}

/**
 * The glass: the lands of the roots at z, `foot` a pixel's width there. rgb the pane by the light behind it, w how
 * much lead.
 */
vec4 rootsGlass(vec2 z, float foot, float shine) {
    float dz = 1.0;
    vec2 hit = vec2(0.0);
    float steps = 0.0;
    float home = 0.0;
    float gap = 9.0;
    vec2 first = z;
    for (int k = 0; k < 9; k++) {
        float was = dz;
        vec2 at = z;
        rootsStep(z, dz, hit);
        if (hit.y > 14.0) {
            // How near the tile's own edge, as a share of the tile, and in the plane.
            float e = 1.0 / sqrt(hit.y);
            home = 1.0;
            steps += (0.267 - e) / 0.267;
            gap = min(gap, (0.267 - e) / was);
            vec2 root = hit.x < 0.5 ? gA : hit.x < 1.5 ? gB : hit.x < 2.5 ? gC : gD.xy;
            first = (at - root) / 0.267;
            break;
        }
        steps += 1.0;
        dz = min(dz, 1.0e6);
    }
    float ring = floor(steps);
    float hue = 0.27 * hit.x + 0.11 * ring;
    vec3 own = hit.x < 0.5 ? vec3(1.0, 0.55, 0.10) : hit.x < 1.5 ? vec3(0.05, 0.75, 0.55) : hit.x < 2.5 ? vec3(0.70, 0.08, 0.60) : vec3(0.15, 0.30, 1.0);
    vec3 pane = rootsInk(own, hue) * (0.35 + 0.65 * fract(ring * 0.381966 + 0.2));
    // A rose cut in every pane: its petals are the angle it comes home at.
    float r = length(first);
    float petal = 0.5 + 0.5 * cos(atan(first.y, first.x) * 6.0 + ring);
    float rose = smoothstep(0.05, -0.05, r - 0.35 - 0.45 * petal);
    // Molten: every pane is a drain. Bands on a spiral of its own run down into its root for ever, stirred as they go.
    vec2 q = first;
    q += 0.22 * sin(q.yx * 4.0 + HOLLOW_TAU * vec2(hollowPhase(170.0), hollowPhase(-130.0)) + hit.x);
    q += 0.12 * sin(q.yx * 8.0 + 2.0 - HOLLOW_TAU * vec2(hollowPhase(90.0), hollowPhase(210.0)));
    float x = 1.15 * log(dot(q, q) + 0.02) + (mod(ring, 2.0) * 4.0 - 2.0) * atan(q.y, q.x) / HOLLOW_TAU + 0.5 * gBeats;
    float n = floor(x);
    float part = x - n;
    vec3 run = mix(hollowCol(gHollowTone + hue + 0.10 * n), hollowCol(gHollowTone + hue + 0.10 * n + 0.10), smoothstep(0.55, 1.0, part));
    // The Bark knob is their grain too: plain colour, then bands, then bands cut into fine ones.
    float cut = part * 2.0 + 0.3 * sin(q.x * 9.0);
    run *= mix(1.0, 0.48 + 0.52 * cos(HOLLOW_TAU * cut), min(gBark, 1.0));
    run *= 1.0 - 0.75 * max(gBark - 1.0, 0.0) * (0.5 + 0.5 * cos(HOLLOW_TAU * cut * 4.0));
    // Where a pane is only a few pixels wide it keeps one colour.
    pane = mix(pane, run * 1.1, (shine > 0.99 ? 0.42 : 0.72) * smoothstep(0.20, 0.03, foot * dz));
    pane = mix(pane, rootsInk(own.zxy, hue + 0.4) * 0.8, 0.30 * rose);
    float note = gNotes[int(mod(hit.x * 4.0 + ring * 5.0, 12.0))];
    pane *= shine * (0.35 + 1.6 * note * note + 0.5 * (1.0 - r));
    float fade = smoothstep(0.35, 0.05, foot * dz * 0.25);
    float lead = (1.0 - smoothstep(0.02, 0.02 + 1.5 * foot * min(dz, 1.0e4) + 0.03, (1.0 - r) * 0.267)) * home;
    vec3 blur = rootsInk(vec3(0.20, 0.24, 0.30), 0.3) * shine * 0.4;
    return vec4(mix(blur, pane, fade * home), mix(0.35, lead, fade));
}

void main() {
    vec2 uv = view();
    hollowSetup();
    taleSetup();
    rootsSetup();
    gBark = clamp(1.0 + 2.0 * neonKnob(1), 0.0, 2.0);
    gLevel = vec2(rootsReach(0.12), rootsReach(0.58));
    vec3 ro;
    vec3 rd;
    camFly(uv, ro, rd);
    ro = hollowEye(ro);
    float narrow = smoothstep(1.0, 0.5, uSceneView.x);
    // The eye walks round the tree for as long as the song lasts, stooping to the glass and rising to the crown.
    float yaw = 0.34 * gWalk + HOLLOW_TAU * uCamTravel / 512.0 + 0.1 * gPan;
    float pitch = 0.13 + 0.17 * sin(gWalk * 0.55 + 0.6);
    float dist = (5.9 + 2.4 * neonKnob(5)) * mix(1.0, 1.45, narrow) * (1.0 + 0.15 * sin(gWalk * 0.73 + 1.0)) - 1.3 * gBud + 0.5 * gDrop - 0.2 * gKick * gPulse;
    ro = vec3(ro.xy * 0.4, -dist);
    ro.yz = hollowRot(pitch) * ro.yz;
    rd.yz = hollowRot(pitch) * rd.yz;
    ro.xz = hollowRot(yaw) * ro.xz;
    rd.xz = hollowRot(yaw) * rd.xz;
    ro.y = max(ro.y + 0.25, -1.9);
    gEye = ro;
    gNear = vec2(ro.y - mix(1.45, 1.25, narrow), 3.4 - dist);
    gNearTurn = hollowRot(-yaw);
    float px = 1.0 / (uResolution.y * 0.5 * uCamFocal);

    float n = HOLLOW_STEPS;
    float t = 1.2 + 0.05 * hollowDither();
    float far = dist + 8.0;
    bool hit = false;
    for (int i = 0; i < HOLLOW_MAX_STEPS; i++) {
        if (float(i) >= n || t > far) break;
        vec3 p = ro + rd * t;
        gLod = max(t, 0.5) * px;
        float d = rootsField(p);
        if (d < 0.0016 * t || (float(i) >= n - 1.0 && d < 0.02 * t)) {
            hit = true;
            break;
        }
        t += d;
    }
    vec3 gold = rootsInk(vec3(1.0, 0.62, 0.18), 0.08);
    gMelt = clamp(0.32 + 0.16 * sin(gWalk * 0.85 + 2.0) + 0.30 * gBud - 0.10 * gDrop, 0.0, 0.8);
    float mat = gMat;
    vec4 at = gAt;
    vec3 nor = -rd;
    float occ = 1.0;
    if (hit) {
        vec3 p = ro + rd * t;
        vec2 e = vec2(1.0, -1.0) * 0.0016 * t;
        vec3 g = vec3(0.0);
        for (int i = min(int(uLife), 0); i < 5; i++) {
            if (i == 4 && dot(g, g) > 1.0e-18) nor = normalize(g);
            vec3 k = i == 0 ? e.xyy : i == 1 ? e.yyx : i == 2 ? e.yxy : i == 3 ? e.xxx : nor * 0.20;
            float d = rootsField(p + k);
            if (i < 4) g += k * d;
            else occ = 0.25 + 0.75 * clamp(d / 0.14, 0.0, 1.0);
        }
    }
    // What stands before the wall bends the wall's glass, and wears it.
    float bend = hit ? 1.0 - 0.6 * clamp(dot(nor, -rd), 0.0, 1.0) : 0.0;
    // The cave wall: the same plane rolled up into a round wall, exp(z), three lands to a turn for ever upward.
    float wall = 9.0 + 5.0 * neonKnob(5);
    float qa = dot(rd.xz, rd.xz);
    float qb = dot(ro.xz, rd.xz);
    float tw = (-qb + sqrt(max(qb * qb - qa * (dot(ro.xz, ro.xz) - wall * wall), 0.0))) / max(qa, 1.0e-4);
    vec3 wp = ro + rd * tw;
    vec2 wd = hollowRot(-yaw) * wp.xz;
    float wa = atan(wd.x, wd.y) + 0.55 * bend * (hollowRot(-yaw) * nor.xz).x;
    wa += yaw;
    float up = clamp(wp.y / wall, -3.0, 3.0) + 0.40 * bend * nor.y;
    up += 0.05 * sin(wa * 6.0 + HOLLOW_TAU * hollowPhase(140.0));
    wa += 0.06 * sin(up * 7.0 - HOLLOW_TAU * hollowPhase(110.0));
    // The kick runs out through the glass as one ring, over the tree and the walls alike.
    float ripple = (length(uv) - mix(2.4, 0.1, gKick)) * 3.0;
    ripple = exp(-ripple * ripple) * smoothstep(0.0, 0.25, gKick) * gPulse;
    vec2 wz = exp(up * 1.0 - 0.1 - 0.16 * ripple - 0.10 * clamp(SND_BASS_ATT * uSoundDrive - 0.9, -0.5, 1.2) * gDrive) * vec2(cos(wa), sin(wa));
    vec4 pane = rootsGlass(wz * 1.3, tw * px / wall * length(wz) * 1.3, 0.62 + 0.30 * gDrive);
    vec3 dark = rootsInk(vec3(0.015, 0.03, 0.05), 0.6) * 0.35;
    float vault = exp(-abs(up - 0.1) * 0.9);
    // Dark molten ground, and the leads between the panes burn.
    vec3 lead3 = hollowCol(gHollowTone + 0.5 + 0.1 * up) * (0.30 + 0.35 * gDrive + 0.6 * gHat);
    vec3 col = mix(pane.rgb * (0.12 + 0.88 * pane.rgb) * (0.45 + 0.55 * vault), dark + lead3 * vault, pane.w * 0.9) * 0.9;
    vec3 mist = rootsInk(vec3(0.02, 0.10, 0.13), 0.5) * 0.35 * (0.4 + 0.6 * vault);
    col += mist * 0.6;
    // It is dimmer behind the tree, so that the tree stands out before it goes back in.
    col *= 0.62 + 0.38 * smoothstep(0.15, 0.95, length(uv));
    vec3 open3 = col;
    vec3 worn = pane.rgb * (1.0 - 0.7 * pane.w);
    float end = tw;
    if (hit) {
        vec3 p = ro + rd * t;
        end = t;
        float foot = t * px;
        float fine = clamp(1.0 + 2.0 * neonKnob(1), 0.0, 2.0);
        vec3 toSeed = gSeed - p;
        float sl = dot(toSeed, toSeed);
        float warm = max(dot(nor, toSeed) / sqrt(sl) + 0.15, 0.0) * gHoard / (0.25 + 0.9 * sl);
        vec3 key = normalize(vec3(-0.6, 0.75, -0.5));
        float dif = max(dot(nor, key), 0.0);
        vec3 base = vec3(0.0);
        vec3 glow = vec3(0.0);
        float gloss = 0.35;
        if (mat < 0.5) {
            vec2 z = hollowRot(gWind * 1.6 * ROOTS_FLOOR + 0.25 * sin(ROOTS_FLOOR * 1.7)) * p.xz / rootsWide(ROOTS_FLOOR).x;
            float graze = max(-rd.y, 0.12);
            vec4 glass = rootsGlass(z, foot / rootsWide(ROOTS_FLOOR).x / graze, 1.0);
            base = glass.rgb * glass.rgb * 1.2;
            glow = glass.rgb * glass.rgb * (1.0 - glass.w) * (0.8 + 0.7 * exp(-0.35 * dot(p.xz, p.xz))) ;
            base = mix(base, gold * 0.55, glass.w * clamp(neonKnob(3) + 0.6, 0.0, 1.0));
            gloss = 0.8;
        } else if (mat < 1.5) {
            // Bark: fibres that run with the wood and ring round it, darker and finer the thinner the stem.
            vec3 own = at.x < 0.5 ? vec3(0.95, 0.42, 0.10) : at.x < 1.5 ? vec3(0.10, 0.60, 0.45) : at.x < 2.5 ? vec3(0.62, 0.12, 0.62) : vec3(0.15, 0.30, 0.95);
            base = rootsInk(own, 0.27 * at.x + 0.09 * at.y);
            // The thin stems are bone and gold, so that they read as one hair and not as sand.
            base = mix(base, rootsInk(vec3(1.0, 0.80, 0.50), 0.12), min(0.32 * at.y, 0.65));
            base = mix(base, worn * 1.5, gMelt * 1.1);
            float grain = rootsGrain(p.y, at.z);
            float cut = abs(fract(grain) - 0.5) * 2.0;
            float bark = smoothstep(0.25, 0.75, cut);
            float small = smoothstep(6.0, 30.0, at.w);
            base *= mix(1.0, 0.25 + 0.85 * bark, min(0.5 * fine + 0.25 * fine * fine, 1.0) * small);
            float hair = abs(fract(grain * 3.0 + at.z * 0.31831) - 0.5) * 2.0;
            base *= 1.0 - 0.35 * fine * 0.5 * hair * smoothstep(0.010, 0.003, foot);
            // Sap: beads of light climb the cuts, and run down in a flood with the kick.
            float bead = 0.5 + 0.5 * cos(HOLLOW_TAU * (p.y * 0.8 + 0.33 * at.x - 0.5 * gBeats));
            float flood = (p.y - gSapAt) * 1.5;
            float level = sndSpectrum(0.10 + 0.13 * at.x + 0.12 * at.y) * gDrive;
            glow = hollowCol(gHollowTone + 0.27 * at.x + 0.5) * (1.0 - bark) * small * (0.10 + 1.5 * level * bead * bead * bead);
            glow += gold * exp(-flood * flood) * gSap * (0.35 + 1.0 * (1.0 - bark));
        } else if (mat < 2.5) {
            // The seed: the same lands, drawn on a ball.
            vec3 s = gSeedTurn * normalize(p - gSeed);
            vec2 z = s.xz / max(1.0 - s.y, 0.02) * 0.9;
            vec4 glass = rootsGlass(z, foot / gSeedR * (1.0 + dot(z, z)), 1.0);
            base = glass.rgb;
            glow = (glass.rgb * glass.rgb * 1.3 + gold * 0.45 * glass.w) * gHoard * 0.8;
            base *= 0.3;
        } else if (mat < 3.5) {
            p.xz = gNearTurn * p.xz;
            base = rootsInk(vec3(0.16, 0.10, 0.20), 0.7);
            base = mix(base, worn, 0.6);
            // Lichen in rosettes, and a vein of sap under the skin.
            vec2 v = vec2(p.x * 5.0, atan(p.y - rootsNear(p.x).y, p.z - rootsNear(p.x).z) * 1.5);
            v += 0.4 * sin(v.yx * 2.3 + 1.0);
            float ros = length(fract(v) - 0.5) + 0.05 * sin(atan(fract(v.y) - 0.5, fract(v.x) - 0.5) * 7.0);
            float li = smoothstep(0.38, 0.30, ros) * smoothstep(-0.2, 0.5, nor.y + 0.5 * sin(p.x * 2.7));
            base = mix(base, rootsInk(vec3(0.20, 0.75, 0.50), 0.45) * (0.4 + 1.6 * abs(sin(ros * 26.0))), 0.8 * li);
            float vein = smoothstep(0.06, 0.0, abs(v.y + 0.5 * sin(p.x * 3.0) + 0.6));
            glow = gold * vein * (0.10 + 0.9 * pow(0.5 + 0.5 * cos(3.0 * p.x - HOLLOW_TAU * gBeats * 0.5), 4.0) * gDrive);
            base *= 0.75 + 0.25 * sin(p.x * 46.0 + 6.0 * nor.y);
        } else if (mat < 4.5) {
            p.xz = gNearTurn * p.xz;
            // Which of the three, and which shell of it: every edge a lit line.
            float f = p.x < -0.74 ? 0.0 : p.x < -0.20 ? 1.0 : 2.0;
            vec3 b = p - rootsNear(-0.95 + 0.42 * f + 0.10 * f * f) - vec3(0.0, 0.20 + 0.07 * f, -0.14);
            float shell = floor(length(b) / (0.27 - 0.07 * f) * 4.0);
            base = hollowCol(gHollowTone + 0.22 * f + 0.17 * shell);
            float step2 = 0.5 + 0.5 * cos(HOLLOW_TAU * (length(b) * 14.0 - 0.5 * gBeats));
            glow = base * (0.15 + 0.6 * step2 * step2 + 1.3 * gSnare * gPulse);
            gloss = 0.9;
        } else {
            base = gold;
            glow = gold * (0.15 + 0.7 * pow(0.5 + 0.5 * cos(p.y * 5.0 + HOLLOW_TAU * gBeats * 0.5), 6.0) * gDrive);
        }
        float ndv = clamp(dot(nor, -rd), 0.0, 1.0);
        float rim = pow(1.0 - ndv, 3.0);
        vec3 moon = rootsInk(vec3(0.35, 0.65, 0.90), 0.55);
        vec3 ref = reflect(rd, nor);
        col = base * (0.10 + 0.55 * dif * moon + 2.2 * warm * gold) * occ;
        col += moon * rim * 0.45 * occ;
        col += (pow(max(dot(ref, key), 0.0), 40.0) * moon + pow(max(dot(ref, normalize(toSeed)), 0.0), 24.0) * gold / (0.5 + 0.4 * sl)) * gloss * occ;
        col += glow * gHollowGlow;
        // Its edges go back into the glass behind.
        col = mix(col, open3, clamp(gMelt * 1.3 * pow(1.0 - ndv, 3.0) * (mat < 1.5 ? 1.0 : 0.3) * step(0.5, mat), 0.0, 0.8));
        col = mix(col, mix(mist, open3, 0.6), 1.0 - exp(-0.0030 * t * t));
    }
    // The seed's light in the air of its cage.
    vec3 s = gSeed - ro;
    float along = dot(s, rd);
    if (along < end + gSeedR) {
        float hd = length(s - rd * along) / gSeedR;
        col += gold * 0.035 * gHoard / (0.12 + max(hd * hd - 0.9, 0.0));
    }
    // Sparks: a few that wander among the trunks, and dust.
    for (int i = 0; i < 6; i++) {
        float f = float(i);
        float w = HOLLOW_TAU * (hollowPhase(90.0 + 23.0 * f) + hollowHash(f + 3.0));
        vec3 k = vec3((1.1 + 0.25 * f) * cos(w), -1.6 + 0.75 * f + 0.4 * sin(1.7 * w), (1.1 + 0.25 * f) * sin(w)) - ro;
        float c = dot(k, rd);
        if (c < 0.2 || c > end) continue;
        float d2 = dot(k - rd * c, k - rd * c) / (c * c);
        float on = 0.35 + 0.65 * pow(0.5 + 0.5 * sin(HOLLOW_TAU * hollowPhase(1500.0 + 170.0 * f)), 4.0) + 1.5 * gHat * gPulse;
        col += hollowCol(gHollowTone + 0.15 * f) * on * (0.000022 / (0.000012 + d2)) * smoothstep(0.02, 0.0, d2);
    }
    fragColor = hollowFinish(col, 1.25);
}

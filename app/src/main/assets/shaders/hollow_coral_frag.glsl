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

// Hollow Coral: the ruffle that never stops folding. Family: hyperbolic ruffles by angle doubling.
//
// Over a bed of ridges hangs a surface with too much edge: three sheets one inside another round a star, by turns a
// cup, a bell, a wide saddle and a ball of lace, and always melting from one to the next.
//
// THE FRACTAL is a frill of frills. A coral's edge grows faster than its middle, so it has to fold, and the folds
// have to fold. Here the direction round the star is a complex number and every generation squares it: z -> z*z
// turns three waves into six, twelve, twenty four, each starting farther out than the last (coralFrill). The veins
// in the skirt are the zeros of the same numbers, so they split in two wherever a new generation begins, and the
// tide behind is its rings, going on outward for ever.
// THE TIDE covers the whole frame: one marbled field that the sheets, the water and the bed all wear. The folds bend it,
// their edges go back into it, and now and then it folds into a kaleidoscope of six.
//
// Music: every generation of folds is moved by a band of its own, the great ones by the bass, the hem by the
// treble; kick - a stroke, a swelling that runs from the star out through all three sheets and on through
// the tide; mids - the tide is stirred; snare - the hems
// curl over; hats - the hem glitters; the twelve notes light twelve rays of the sheets and drive out the star's twelve needles; build - bar by bar it
// closes to a shivering bud, the sheets wringing against each other, the colours turning over, the light hoarded;
// drop - it bursts wide open and goes on changing shape. The song's bars carry the eye round, over and under it. In
// silence it sinks and folds.
// Knobs: 0 PULSE "Swim stroke", 1 TEXTURE "Veins and hems", 2 FLOW "Current", 3 TONE "Reef light",
// 4 BUILD "Skirt opening", 5 SPACE "Dive depth".
// Morph (Complexity) adds folds upon folds, Warp turns the skirts against each other, Turbulence shakes the water.
// Cost: up to 72 steps; the ruffle, the brain coral, the sponges and the bed are each read only near themselves,
// the sea fans, the tide and the water are not marched.

/** What the last read hit: 0 the bed, 1 a skirt, 3 the star, 4 brain coral, 5 sponge. */
float gMat;
/** On a skirt: how far out (1 at the hem), the nearest vein, which skirt, the angle as a complex number. */
vec4 gAt;
vec2 gDir;
/** The nearest skirt so far, for the two above. */
float gDirBest;

float gPulse;
/** The pose: cup, bow, wings, folds. */
vec4 gPose;
/** Spread between the skirts, reach, curl of the hem, the kick ring's radius. */
vec4 gPose2;
float gRing;
vec4 gAmp;
vec2 gPh[4];
mat3 gTurn;
vec3 gMid;
float gSway;
/** How wide the sheets are open round the star. */
float gHole;
/** How far the build has wound the skirts against each other. */
float gWring;
float gNotes[12];
/** Away from the eye along the bed. */
vec2 gAway;

vec2 cmul(vec2 a, vec2 b) {
    return vec2(a.x * b.x - a.y * b.y, a.x * b.y + a.y * b.x);
}

vec3 coralInk(vec3 own, float t) {
    return mix(own, hollowCol(gHollowTone + t), 0.45);
}

/** The four shapes. xyzw cup, bow, wings, folds. */
vec4 coralPose(float n) {
    n = mod(n, 4.0);
    return n < 0.5 ? vec4(0.62, 0.02, 0.0, 1.2) : n < 1.5 ? vec4(0.30, -0.42, 0.10, 1.05) : n < 2.5 ? vec4(0.10, 0.04, 0.42, 0.95) : vec4(0.35, -0.10, 0.0, 1.45);
}

/** Their spread, reach and tilt toward the eye. */
vec3 coralPose2(float n) {
    n = mod(n, 4.0);
    return n < 0.5 ? vec3(0.50, 1.0, 1.02) : n < 1.5 ? vec3(0.25, 1.08, 0.38) : n < 2.5 ? vec3(0.20, 1.12, 0.80) : vec3(0.85, 0.92, 0.70);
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

void coralSetup() {
    gPulse = 1.0 + 2.0 * neonKnob(0);
    float drive = gDrive * gPulse;
    for (int i = 0; i < 12; i++) gNotes[i] = sndChroma(float(i)) * gDrive;
    float bars = SND_SECTION_BARS + clamp(SND_BAR_PHASE, 0.0, 1.0);
    // A new shape every bar and a half, always on the way to the next.
    float n = floor(gWalk / 1.5);
    float go = smoothstep(0.35, 1.0, fract(gWalk / 1.5));
    float held = 0.0;
    if (abs(SND_SECTION_STATE - 3.0) < 0.5) {
        held = smoothstep(0.0, 0.12, bars) * smoothstep(12.0, 5.0, bars);
    }
    vec4 a = mix(coralPose(n), coralPose(n + 1.0), go);
    vec3 b = mix(coralPose2(n), coralPose2(n + 1.0), go);
    float bud = gBud;
    float open = 2.0 * neonKnob(4);
    // The stroke: it draws in on the hit and opens as it falls.
    float stroke = gKickBounce * gPulse;
    a.x += 1.0 * bud - 0.35 * held - 0.55 * open - 0.16 * stroke;
    a.y += -0.10 * stroke + 0.10 * sin(HOLLOW_TAU * hollowPhase(620.0));
    a.w *= 1.0 + 0.5 * held + 0.35 * open;
    gPose = a;
    gPose2 = vec4(b.x, b.y * (1.0 - 0.34 * bud + 0.22 * held + 0.22 * open), 0.55 + 0.8 * gSnare * gPulse + 0.5 * neonFlow(), 0.0);
    gRing = mix(2.6, 0.2, gKick);
    gHole = 0.42 + 0.30 * held;
    gPose2.w = 0.30 * smoothstep(0.0, 0.3, gKick) * gPulse;
    float form = gHollowForm;
    vec4 band = clamp(vec4(vec3(SND_BASS_ATT, SND_MID_ATT, SND_MID_HIGH_ATT) * uSoundDrive, 2.2 * sndSpectrum(0.8)) - 0.55, 0.0, 1.3) * drive;
    gAmp = vec4(0.22, 0.155, 0.115, 0.066) * a.w * (vec4(0.85, 0.8, 0.75, 0.7) + vec4(0.45, 0.6, 0.7, 0.8) * band);
    gAmp *= mix(vec4(1.0), vec4(0.8, 1.1, 1.6, 2.2), form);
    gAmp.zw *= 1.0 + 1.5 * neonKnob(1);
    // The build: bar by bar the hems grow finer lace, the skirts wind past each other, the colours turn over.
    gAmp *= vec4(1.0, 1.0, 1.0, 1.0) + vec4(0.0, 0.08, 0.16, 0.24) * min(gClimb, 6.0);
    gAmp = min(gAmp, vec4(0.45, 0.30, 0.18, 0.095));
    gWring = 0.42 * gClimb;
    gHollowTone += 0.11 * (floor(gClimb) + smoothstep(0.4, 1.0, fract(gClimb)));
    gAmp.zw *= 1.0 + 0.25 * bud * sin(HOLLOW_TAU * hollowPhase(28000.0));
    float flow = 1.0 + 2.0 * neonKnob(2) + 2.0 * max(neonKnob(2), 0.0);
    // The waves of each generation run round at their own pace, some against the rest; the pace is not a dial's (a
    // dial that scaled a clock would jump), the dial's part is how far they swing.
    for (int k = 0; k < 4; k++) {
        float f = float(k);
        float w = HOLLOW_TAU * hollowPhase(k == 0 ? 170.0 : k == 1 ? -260.0 : k == 2 ? 430.0 : -690.0);
        w += flow * (0.5 + 0.2 * f) * sin(HOLLOW_TAU * hollowPhase(230.0 + 90.0 * f) + 1.7 * f);
        gPh[k] = vec2(cos(w), sin(w));
    }
    gSway = flow * (0.10 * sin(HOLLOW_TAU * hollowPhase(360.0)) + 0.05 * gKickBounce * gPulse);
    float tilt = b.z + 0.14 * sin(HOLLOW_TAU * hollowPhase(150.0)) * flow + 0.2 * bud;
    float turn = HOLLOW_TAU * hollowPhase(64.0) + 0.5 * gPan;
    float lean = 0.22 * sin(HOLLOW_TAU * hollowPhase(190.0) + 1.0) * flow;
    mat3 rx = mat3(1.0, 0.0, 0.0, 0.0, cos(tilt), -sin(tilt), 0.0, sin(tilt), cos(tilt));
    mat3 rz = mat3(cos(lean), -sin(lean), 0.0, sin(lean), cos(lean), 0.0, 0.0, 0.0, 1.0);
    mat3 ry = mat3(cos(turn), 0.0, -sin(turn), 0.0, 1.0, 0.0, sin(turn), 0.0, cos(turn));
    gTurn = ry * rx * rz;
    float quiet = neonQuiet();
    gMid = vec3(0.15 * sin(HOLLOW_TAU * hollowPhase(130.0)), 0.55 + 0.16 * sin(HOLLOW_TAU * hollowPhase(210.0)) + 0.22 * stroke * 0.6 - 0.5 * quiet, 0.0);
}

/**
 * One skirt: a sheet over the plane, y = slope of the pose + the waves, cut off at the hem. Its slope is known
 * from the same terms, so the height above it becomes a distance.
 */
float coralFrill(vec3 q, float r, vec2 e, float i) {
    float reach = gPose2.y * (1.95 - 0.40 * i);
    // Skirts turn against each other.
    float w = i * 1.9 + gWring * (i - 1.0) + neonFlow() * 1.6 * (i - 1.0) * r * 0.5;
    vec2 z = cmul(e, vec2(cos(w), sin(w)));
    vec2 two = cmul(z, z);
    reach *= 1.0 + gPose.z * two.x * (1.0 - 0.3 * i);
    float x = r / reach;
    vec2 wing = two;
    z = cmul(two, z);
    float h = 0.0;
    float c = 0.0;
    vec2 slope = vec2(0.0);
    float curl = 0.0;
    float n = 3.0;
    float vein = 9.0;
    float s1 = gPose.x + gPose2.x * (i - 0.6);
    float s2 = gPose.y * (1.0 + 0.2 * i);
    float lift = q.y - 0.10 * i + 0.25 - s1 * r - s2 * r * r;
    float steep = abs(s1 + 2.0 * s2 * r) + 0.5;
    float tight = 0.9 / sqrt(1.0 + steep * steep);
    float hemFar = r - reach * 1.45;
    if (hemFar > 0.25) return hemFar;
    for (int k = 0; k < 4; k++) {
        z = cmul(z, gPh[k]);
        float lo = 0.05 + 0.155 * float(k);
        float grow = clamp((x - lo) / (1.02 - lo), 0.0, 1.15);
        float a = gAmp[k] * reach * grow * grow * (3.0 - 1.6 * grow);
        h += a * z.x;
        c += a * z.y;
        slope += a * n * z.yx;
        curl += a * n * n;
        // The veins: where this generation's wave crosses zero, thinner each time.
        vein = min(vein, abs(z.y) * r / n + 0.012 * float(k) + 0.25 * (1.0 - smoothstep(0.0, 0.12, x - lo)));
        z = cmul(z, z);
        n *= 2.0;
        // Far off the sheet the finer half of the folds cannot matter: a bound is enough.
        if (k < 2) {
            float off = abs(lift - h) - (k == 0 ? 0.62 : 0.36) * gPose.w * min(x, 1.2) * reach - 0.12;
            if (off > 0.25) return max(off * tight, hemFar);
        }
    }
    float rr = r - c * gPose2.z;
    float y = q.y - 0.10 * i + 0.25 - s1 * rr - s2 * rr * rr - h;
    // Wings beat: the two sides lift and fall together.
    y -= gPose.z * 0.5 * r * r * 0.25 * sin(HOLLOW_TAU * gBeats * 0.25) * (wing.x + 0.3);
    float ring = max(1.0 - 1.9 * abs(r - gRing), 0.0);
    y -= gPose2.w * ring * ring;
    float sr = s1 + 2.0 * s2 * rr;
    slope /= max(r, 0.15);
    slope.y *= gPose2.z;
    float along = slope.x + sr * slope.y;
    // The slope here says too little where the sheet folds a little further on: what it may curl by is counted too.
    float s0 = 1.0 + 1.6 * sr * sr + along * along;
    float d = 2.0 * abs(y) / (sqrt(s0) + sqrt(s0 + 0.5 * curl * abs(y) / max(r * r, 0.1))) - mix(0.030, 0.011, clamp(x, 0.0, 1.0));
    float hem = (rr - reach) / sqrt(1.3 + slope.y * slope.y);
    d = d > 0.0 && hem > 0.0 ? length(vec2(d, hem)) : max(d, hem);
    // Open in the middle, round the star.
    d = max(d, gHole - 0.03 * i - r) * 0.8;
    if (d < gDirBest) {
        gDirBest = d;
        gAt = vec4(rr / reach, vein, i, h / reach);
        gDir = e;
    }
    return d;
}

/** Brain coral: the maze on the dome, a wall between two winding valleys, and a finer maze on the wall. */
float coralMaze(vec3 b) {
    vec3 s = b * 8.0 + 1.5 * sin(b.yzx * 4.3 + vec3(0.0, 1.0, 2.0 + 2.0 * gSway));
    return dot(sin(s), cos(s.zxy));
}

/** The bed: leaf coral from above, ridges that carry ridges. */
float coralBed(vec2 v, float over) {
    float a = 0.34;
    float h = 0.0;
    for (int i = 0; i < 5; i++) {
        v += 0.55 * sin(v.yx * 1.3 + vec2(0.0, 1.0));
        float c = abs(sin(v.x) * cos(v.y * 0.8));
        h += a * (1.0 - sqrt(c + 0.003));
        v = mat2(0.8, 0.6, -0.6, 0.8) * v * 1.85;
        a *= 0.52;
        // Far above, what is left of the ridges is only a margin.
        if (over - h > 3.0 * a) return h + 1.2 * a;
    }
    return h;
}

float hollowMap(vec3 p) {
    if (gHollowChaos > 0.0) p += gHollowChaos * 0.09 * sin(p.yzx * 3.1 + uTime * HOLLOW_RATE(1500) + vec3(0.0, 2.1, 4.2));
    gMat = 0.0;
    float d = 9.0;
    // The ruffle.
    vec3 q = p - gMid;
    float ball = length(q) - 2.75 * gPose2.y * (1.0 + 0.3 * gPose.z);
    if (ball > 0.35) d = ball;
    else {
        q = gTurn * q;
        float r = length(q.xz);
        vec2 e = r > 1.0e-4 ? q.xz / r : vec2(1.0, 0.0);
        gDirBest = 9.0;
        for (int i = 0; i < 3; i++) d = hollowSmin(d, coralFrill(q, r, e, float(i)), 0.07);
        gMat = 1.0;
        // The star: a dodecahedron with a needle out of each of its twelve faces, each needle a note.
        float s = length(q);
        if (s < d + 1.7 && s < 2.0) {
            vec3 k = abs(q);
            vec3 along = vec3(0.5257 * k.y + 0.8507 * k.z, 0.5257 * k.z + 0.8507 * k.x, 0.5257 * k.x + 0.8507 * k.y);
            float h = max(along.x, max(along.y, along.z));
            int face = h == along.x ? 0 : h == along.y ? 1 : 2;
            vec2 way = face == 0 ? q.yz : face == 1 ? q.zx : q.xy;
            int id = face * 4 + (way.x > 0.0 ? 1 : 0) + (way.y > 0.0 ? 2 : 0);
            float reach = 0.80 + 0.55 * gNotes[id] * gNotes[id] + 0.22 * gKickBounce * gPulse + 0.25 * gDrop;
            float side = sqrt(max(s * s - h * h, 0.0));
            float star = min(max(side - 0.095 * (1.0 - h / reach), h - reach) * 0.85, h - 0.17 - 0.05 * gThump * gPulse);
            if (star < d) {
                gMat = 3.0;
                gAt = vec4(float(id), h / reach, side, 0.0);
                d = star;
            }
        }
    }
    // The reef.
    vec3 b = p - vec3(1.15, -2.65, -0.7);
    float dome = length(b * vec3(1.0, 1.1, 1.0)) - 1.05 - 0.05 * gKickBounce;
    if (dome < 0.2) dome = (dome + 0.040 * smoothstep(0.75, 0.0, abs(coralMaze(b * 1.7)))) * 0.75;
    if (dome < d) {
        d = dome;
        gMat = 4.0;
    }
    // Three sponge pipes of one root, open at the top, each its own height, girth and lean.
    vec3 s = p - vec3(-1.25, -3.3, 0.0);
    float pipe = length(s.xz) - 1.1;
    if (max(pipe, s.y - 2.5) > 0.2) pipe = max(pipe, s.y - 2.5);
    else {
        pipe = 9.0;
        for (int i = 0; i < 3; i++) {
            float f = float(i);
            float tall = 2.35 - 0.62 * f + 0.06 * gKickBounce * (1.0 - f);
            float y = s.y / tall;
            vec3 k = s - vec3((f - 0.7) * 0.55 * y + 0.12 * sin(3.0 * y + 2.0 * f) + gSway * s.y * 0.3, 0.0, -0.36 * f + 0.1);
            float rad = 0.13 + 0.035 * f + 0.13 * y * y + (0.05 + 0.10 * gSnare * gPulse) * smoothstep(0.85, 1.0, y);
            float th = atan(k.z, k.x);
            rad += 0.016 * sin(th * 7.0 + 4.0 * y + f) + 0.012 * sin(k.y * 21.0);
            float o = abs(length(k.xz) - rad) - 0.035;
            pipe = hollowSmin(pipe, max(o, k.y - tall), 0.10);
        }
        pipe *= 0.7;
    }
    if (pipe < d) {
        d = pipe;
        gMat = 5.0;
    }
    // The bed, rising into banks at the sides and falling away ahead.
    float side = max(abs(p.x) - 0.9, 0.0);
    // No bank stands between the eye and the ruffle.
    float bed = p.y + 2.45 - 0.32 * side * side / (1.0 + 0.35 * side) * smoothstep(-3.2, 0.3, dot(p.xz, gAway));
    if (bed < 0.75) bed = (bed - coralBed(p.xz * 1.1 + vec2(0.0, 3.0), bed) + 0.12) * 0.5;
    if (bed < d) {
        d = bed;
        gMat = 0.0;
    }
    return d;
}

float coralField(vec3 p) {
    float m = 0.0;
    // One map call in a loop, as lib_hollow_march's hollowField: the world, then Life's births while they live.
    for (int i = min(int(uLife), 0); i < 4; i++) {
        if (i > 0 && !growBorn(i - 1)) continue;
        float c = hollowMap(i == 0 ? p : growBirthAt(i - 1, p));
        m = i == 0 ? c : min(m, growBirthDist(c));
    }
    return m;
}

/** A sea fan: a stem that forks, and every fork forks. x the distance to it, y how far up the tree, 0..1. */
vec2 coralFan(vec2 p, float open, float bend) {
    float d = 9.0;
    float s = 1.0;
    float best = 0.0;
    p.x += bend * p.y * p.y * 0.25;
    float ca = cos(open + bend * 0.15);
    float sa = sin(open + bend * 0.15);
    for (int i = 0; i < 9; i++) {
        float f = float(i);
        float y = clamp(p.y, i == 0 ? -4.0 : 0.0, 1.0);
        // Polyps bead the twigs; each twig thins toward its fork.
        float c = (length(vec2(p.x, p.y - y)) - 0.095 + 0.022 * y - 0.014 * abs(sin(y * 15.0)) * step(3.0, f)) / s;
        if (c < d) {
            d = c;
            best = f / 8.0;
        }
        p.y -= 1.0;
        p.x = abs(p.x);
        p = vec2(ca * p.x - sa * p.y, sa * p.x + ca * p.y) * 1.31;
        s *= 1.31;
    }
    return vec2(d, best);
}

/** The water: light from above in shafts, a net of light on the surface, far reefs. */
vec3 coralWater(vec3 rd, vec2 uv, float deep) {
    float up = rd.y / max(rd.z, 0.3);
    vec3 col = mix(coralInk(vec3(0.03, 0.02, 0.16), 0.70), coralInk(vec3(0.02, 0.36, 0.50), 0.55), smoothstep(-0.9, 1.0, up)) * mix(0.50, 0.16, deep);
    // The surface: a net of light, bent through itself three times.
    vec2 w = rd.xz / max(rd.y + 0.55, 0.12) * 1.4;
    float net = 0.0;
    for (int i = 0; i < 3; i++) {
        float f = float(i);
        w += 0.55 * sin(w.yx * 1.7 + HOLLOW_TAU * hollowPhase(300.0 + 110.0 * f) + f);
        net += 0.05 / (0.05 + abs(sin(w.x) * cos(w.y)));
    }
    net *= smoothstep(0.1, 1.0, up) * (1.0 - 0.8 * deep);
    float a = uv.x / (1.75 - uv.y);
    float shaft = (0.5 + 0.5 * sin(a * 19.0 + HOLLOW_TAU * hollowPhase(240.0))) * (0.5 + 0.5 * sin(a * 31.0 - HOLLOW_TAU * hollowPhase(170.0)));
    col += coralInk(vec3(0.25, 0.85, 0.80), 0.50) * (0.25 * net + 0.30 * shaft * smoothstep(-0.6, 1.1, uv.y)) * (1.0 - 0.85 * deep);
    // Two far reefs, one behind the other.
    for (int i = 0; i < 2; i++) {
        float f = float(i);
        float x = rd.x / max(rd.z, 0.3) * (4.0 - 1.6 * f) + 3.0 * f;
        float h = 0.0;
        float s = 0.30;
        for (int k = 0; k < 5; k++) {
            h += s * abs(sin(x));
            x = x * 1.9 + 1.0;
            s *= 0.52;
        }
        h = -1.02 - 0.2 * f + h * (0.75 + 0.3 * f) + 0.35 * smoothstep(0.1, 1.2, abs(rd.x + 0.1));
        float in2 = smoothstep(0.0, 0.012, h - up);
        col = mix(col, coralInk(vec3(0.05, 0.10, 0.30), 0.65 + 0.1 * f) * (0.75 - 0.4 * f) * (1.0 - 0.5 * deep), in2 * 0.85);
    }
    return col;
}

/** How far the ruffle is melted into the water, 0..1, and how far the water is folded into a kaleidoscope. */
float gMelt;
float gFold;

/** v folded into n mirrored sectors, the whole wheel turned by spin. */
vec2 coralWheel(vec2 v, float n, float spin) {
    float s = HOLLOW_TAU / n;
    float a = abs(mod(atan(v.y, v.x) + spin, s) - 0.5 * s);
    return length(v) * vec2(cos(a), sin(a));
}

/**
 * The tide: the waves of the hems themselves, going on out through everything there is. The rings stand on a logarithm, so
 * they come out of the star for ever; each generation of folds bends them, and a current bends the bent ones. rgb
 * the marble, w the thin dark line between two bands.
 */
vec4 coralTide(vec2 v) {
    // Six mirrors that come and go.
    v = mix(v, coralWheel(v, 6.0, 0.1 * gBeats), gFold);
    // The mids stir it deeper; the kick runs out through it as one ring, over the ruffle and the water and the bed alike.
    float swing = 1.0 + neonKnob(2) + 0.45 * clamp(SND_MID_ATT * uSoundDrive - 0.5, 0.0, 1.5) * gDrive;
    float beat = (length(v) - mix(3.0, 0.1, gKick)) * 2.6;
    v *= 1.0 - 0.14 * clamp(SND_BASS_ATT * uSoundDrive - 0.9, -0.5, 1.2) * gDrive;
    v *= 1.0 - 0.20 * exp(-beat * beat) * smoothstep(0.0, 0.25, gKick) * gPulse;
    vec2 q = v;
    for (int k = 0; k < 3; k++) {
        float f = float(k);
        q += swing * (0.34 - 0.07 * f) * sin(q.yx * (1.5 + 0.8 * f) + vec2(1.7, 0.0) * f + HOLLOW_TAU * vec2(hollowPhase(150.0 + 70.0 * f), hollowPhase(-190.0 - 50.0 * f)));
    }
    float r = length(v);
    vec2 z = r > 1.0e-4 ? v / r : vec2(1.0, 0.0);
    z = cmul(cmul(z, z), z);
    float h = 0.0;
    float a = 0.5;
    for (int k = 0; k < 4; k++) {
        z = cmul(z, gPh[k]);
        h += a * z.x * smoothstep(0.1 + 0.25 * float(k), 0.9 + 0.35 * float(k), r);
        a *= 0.6;
        z = cmul(z, z);
    }
    float x = 3.4 * log(r + 0.35) - 0.9 * h + 1.1 * sin(q.x * 1.3 + 0.8 * q.y) + 0.7 * cos(q.y * 1.9 - q.x) - 0.5 * gBeats;
    float n = floor(x);
    float f = x - n;
    // One band runs into the next, and in each there are thinner ones, the way oil lies on water.
    vec3 c = mix(hollowCol(gHollowTone + 0.12 * n), hollowCol(gHollowTone + 0.12 * n + 0.12), smoothstep(0.55, 1.0, f));
    float fine = 0.5 + 0.5 * cos(HOLLOW_TAU * (f * 4.0 + 0.6 * sin(q.x * 2.0)));
    c *= 0.62 + 0.38 * mix(1.0, fine, 0.75);
    c = mix(c, hollowCol(gHollowTone + 0.12 * n + 0.5), 0.45 * smoothstep(0.35, 0.0, f) * fine);
    // Dark ground, lit lines: between two bands a filament burns, and one closed line round the star is the spectrum.
    float w = (0.045 + 0.04 / (0.4 + r)) * (1.0 - 0.4 * clamp(gHat, 0.0, 1.0));
    float line = 1.0 - smoothstep(w * 0.3, w, min(f, 1.0 - f));
    c = c * (0.50 + 0.50 * smoothstep(0.0, 0.5, f)) + hollowCol(gHollowTone + 0.12 * n + 0.62) * line * (0.9 + 1.2 * gHat);
    float ang = abs(atan(v.x, v.y)) / 3.14159;
    float level = sndSpectrum(0.04 + 0.86 * ang) * gDrive;
    float live = abs(r - 1.75 - 0.75 * level) / (1.0 + 2.0 * level);
    c += hollowCol(gHollowTone + 0.8 * ang) * (0.010 / (0.010 + live * live * 6.0)) * smoothstep(0.0, 0.3, gDrive);
    return vec4(c, line);
}

void main() {
    vec2 uv = view();
    hollowSetup();
    taleSetup();
    coralSetup();
    vec3 ro;
    vec3 rd;
    camFly(uv, ro, rd);
    ro = hollowEye(ro);
    // Near the sunlit surface, or down in the dark where the star is the only lamp.
    float deep = clamp(0.35 + 1.1 * neonKnob(5), 0.0, 0.9);
    // The eye swims: round it, up over it and down to the bed, near and far, on the song's bars.
    float yaw = 0.62 * sin(gWalk * 0.62 + 0.4) + 0.10 * sin(HOLLOW_TAU * uCamTravel / 64.0);
    float pitch = 0.05 + 0.24 * sin(gWalk * 0.47 + 1.2);
    float roll = 0.14 * sin(gWalk * 0.38);
    rd.xy = hollowRot(roll) * rd.xy;
    float dist = (6.3 + 1.8 * neonKnob(5)) * mix(1.0, 1.18, smoothstep(1.0, 0.5, uSceneView.x)) * (1.0 + 0.16 * sin(gWalk * 0.81 + 2.0)) - 1.5 * gBud + 0.7 * gDrop;
    ro = vec3(ro.xy * 0.4, -dist);
    ro.yz = hollowRot(pitch) * ro.yz;
    rd.yz = hollowRot(pitch) * rd.yz;
    ro.xz = hollowRot(yaw) * ro.xz;
    rd.xz = hollowRot(yaw) * rd.xz;
    gAway = normalize(-ro.xz);
    ro.y = max(ro.y, -1.35);
    gEye = ro;
    float px = 1.0 / (uResolution.y * 0.5 * uCamFocal);

    // The skirts are most of the cost, and what is left out at the end of the steps counts as a hit.
    float n = 0.8 * HOLLOW_STEPS;
    float t = 0.6 + 0.05 * hollowDither();
    bool hit = false;
    float far = 13.0;
    for (int i = 0; i < HOLLOW_MAX_STEPS; i++) {
        if (float(i) >= n || t > far) break;
        float d = coralField(ro + rd * t);
        // Out of steps close to something is a hit on it: fine reef is never a hole.
        if (d < 0.0020 * t || (float(i) >= n - 1.0 && d < 0.03 * t)) {
            hit = true;
            break;
        }
        t += d * 0.9;
    }
    vec3 heart = gMid + vec3(0.0, 0.14, 0.0) * gTurn;
    vec3 warm = coralInk(vec3(1.0, 0.55, 0.22), 0.10);
    float hoard = 1.0 + 0.36 * min(gClimb, 7.0) + 0.7 * gThump * gPulse + 1.0 * gDrop;
    vec3 water = coralWater(rd, uv, deep);
    // The tide stands in the plane behind the star.
    float th = dot(heart - ro, rd) + 0.9;
    float bright = (0.32 + 0.12 * gDrive + 0.10 * gKick * gPulse) * (1.0 - 0.55 * deep) * (0.8 + 0.2 * min(hoard, 3.0));
    // The plane the tide is drawn on faces the eye, so it runs on across every edge.
    vec3 flat3 = ro + rd * th - heart;
    vec2 tideAt = vec2((hollowRot(-yaw) * flat3.xz).x, flat3.y) / (0.9 * gPose2.y);
    gMelt = clamp(0.24 + 0.14 * sin(gWalk * 0.9) + 0.30 * gBud - 0.10 * gDrop, 0.0, 0.8);
    gFold = clamp(smoothstep(0.3, 1.0, sin(gWalk * 0.52 + 2.2)) + gBud, 0.0, 1.0);
    vec4 tide = coralTide(tideAt);
    vec3 col = water * 0.55 + tide.rgb * bright;
    vec3 open3 = col;
    float deepT = far;
    if (hit) {
        vec3 p = ro + rd * t;
        float mat = gMat;
        vec4 at = gAt;
        vec2 dir = gDir;
        vec2 e = vec2(1.0, -1.0) * 0.0014 * t;
        vec3 g = vec3(0.0);
        vec3 nor = -rd;
        float occ = 1.0;
        for (int i = min(int(uLife), 0); i < 5; i++) {
            if (i == 4 && dot(g, g) > 1.0e-18) nor = normalize(g);
            vec3 k = i == 0 ? e.xyy : i == 1 ? e.yyx : i == 2 ? e.yxy : i == 3 ? e.xxx : nor * 0.18;
            float d = coralField(p + k);
            if (i < 4) g += k * d;
            else occ = 0.3 + 0.7 * clamp(d / 0.18, 0.0, 1.0);
        }
        float ndv = clamp(dot(nor, -rd), 0.0, 1.0);
        float fine = clamp(1.0 + 2.0 * neonKnob(1), 0.0, 2.0);
        float foot = t * px;
        vec3 key = normalize(vec3(-0.35, 0.9, -0.45));
        float dif = dot(nor, key);
        vec3 toHeart = heart - p;
        float hl = dot(toHeart, toHeart);
        float inner = hoard / (0.8 + 1.3 * hl);
        float lit = dot(nor, toHeart) / sqrt(hl);
        vec3 base;
        vec3 glow = vec3(0.0);
        float thin = 0.0;
        // The same tide, bent by the shape it runs over.
        vec2 lens = vec2((hollowRot(-yaw) * nor.xz).x, nor.y);
        vec4 over = coralTide(tideAt + (mat < 0.5 ? 0.30 : 0.42) * lens * (1.0 - 0.6 * ndv));
        vec3 marble = over.rgb;
        if (mat > 0.5 && mat < 1.5) {
            float x = clamp(at.x, 0.0, 1.0);
            float hue = 0.16 * at.z + 0.35 * x;
            // Crimson at the root, coral, cream toward the hem; then the hem's own stripes.
            base = mix(coralInk(vec3(0.75, 0.04, 0.32), hue), coralInk(vec3(1.0, 0.38, 0.22), hue + 0.15), smoothstep(0.15, 0.7, x));
            base = mix(base, coralInk(vec3(0.35, 0.10, 0.85), hue + 0.5), 0.75 * step(0.5, at.z) * step(at.z, 1.5));
            // Agate: rings that follow the folds and run outward.
            float ag = x * 6.0 + 4.5 * at.w - 0.25 * gBeats;
            float band = abs(fract(ag) - 0.5) * 2.0;
            vec3 stone = hollowCol(gHollowTone + 0.23 * floor(ag) + 0.3 * at.z);
            float every = step(0.5, fract(floor(ag) * 0.5 + 0.25));
            base = mix(base, stone * (0.45 + 0.65 * band), (0.15 + 0.75 * every) * min(fine, 1.0) * smoothstep(0.15, 0.3, x));
            // Gill lines, split in two half way out.
            float gill = atan(dir.y, dir.x) * 48.0;
            gill = mix(cos(gill), cos(2.0 * gill), smoothstep(0.45, 0.6, x));
            base *= 1.0 + 0.6 * fine * gill * smoothstep(0.35, 0.12, foot * 96.0 / max(x * 1.9, 0.1)) * (0.4 + 0.6 * every);
            base *= 1.0 - 0.6 * min(fine, 1.0) * smoothstep(0.10 + 9.0 * foot, 0.0, 1.0 - band) * smoothstep(0.15, 0.4, x);
            base = mix(base, marble * 1.2, gMelt * smoothstep(0.1, 0.5, x));
            float s = (1.0 - x) * 13.0;
            float edge = smoothstep(0.35 * fine, 0.35 * fine - 0.12, abs(s - 1.7));
            base = mix(base, vec3(1.0, 0.92, 0.78), edge * min(fine, 1.0));
            float rim = smoothstep(0.75, 0.55, s);
            base = mix(base, hollowCol(gHollowTone + 0.6 + 0.2 * at.z) * 1.1, rim);
            glow += hollowCol(gHollowTone + 0.6 + 0.2 * at.z) * rim * (0.25 + 0.5 * gDrive);
            float w = 0.012 * fine;
            float vein = (1.0 - smoothstep(w, w + 0.010 + foot, at.y)) * min(fine, 1.0) * (1.0 - rim);
            base = mix(base, base * base * 0.35, vein * 0.85);
            // Spots between the veins, gone where they would be finer than a pixel.
            // Twelve rays, each a note.
            float ray = atan(dir.y, dir.x) / HOLLOW_TAU * 12.0;
            float id = mod(floor(ray + 0.5) + 12.0, 12.0);
            float on = gNotes[int(id)];
            float run = 0.5 + 0.5 * cos(HOLLOW_TAU * (x * 2.0 - 0.5 * gBeats));
            glow += hollowCol(gHollowTone + id / 12.0 * 1.4) * vein * on * on * (0.4 + 1.8 * run * run) * 1.3;
            float spark = hollowHash(floor(ray * 9.0) + 41.0 * floor(gBeats * 2.0) + 7.0 * at.z);
            glow += vec3(1.0, 0.95, 0.85) * step(0.72, spark) * smoothstep(1.6, 0.4, s) * gHat * 1.4 * gPulse;
            float kr = max(1.0 - 2.2 * abs(length((gTurn * (p - gMid)).xz) - gRing), 0.0) * smoothstep(0.0, 0.3, gKick);
            glow += warm * kr * kr * (0.15 + 0.85 * band * band) * 0.9 * gPulse;
            thin = mix(0.5, 1.0, x) * (1.0 - 0.6 * vein);
        } else if (mat < 0.5) {
            float h = coralBed(p.xz * 1.1 + vec2(0.0, 3.0), -9.0);
            base = mix(coralInk(vec3(0.08, 0.03, 0.30), 0.75), coralInk(vec3(0.04, 0.50, 0.55), 0.45), smoothstep(0.10, 0.45, h));
            base = mix(base, coralInk(vec3(1.0, 0.36, 0.42), 0.2), smoothstep(0.40, 0.62, h));
            base = mix(base, vec3(1.0, 0.90, 0.70), smoothstep(0.62, 0.80, h));
            base = mix(base, marble * 1.1, 0.72);
            glow = marble * 0.16 + hollowCol(gHollowTone + 0.35 + h) * smoothstep(0.58, 0.8, h) * (0.08 + 0.9 * hollowKickRing(gEye.z + 1.6 * length(p.xz)));
        } else if (mat < 3.5) {
            // The star: facets of light, brightest where a note is held.
            float note = gNotes[int(at.x + 0.5)];
            base = mix(hollowCol(gHollowTone + at.x / 12.0 * 1.4), warm, 0.35);
            float ring2 = 0.5 + 0.5 * cos(HOLLOW_TAU * (at.y * 5.0 - gBeats));
            glow = (base * (0.35 + 0.5 * ring2 + 1.8 * note * note) + warm * 0.25) * min(hoard, 3.0) * 0.6;
        } else if (mat < 4.5) {
            vec3 b = p - vec3(1.15, -2.65, -0.7);
            float maze = coralMaze(b * 1.7);
            float wall = smoothstep(0.15, 0.7, abs(maze));
            base = mix(vec3(0.02, 0.22, 0.45), mix(vec3(0.10, 0.85, 0.60), hollowCol(gHollowTone + 0.30), 0.25), wall);
            base = mix(base, mix(vec3(1.0, 0.50, 0.20), hollowCol(gHollowTone + 0.12), 0.25), wall * smoothstep(0.3, -0.2, maze));
            // Combs across the walls, and a light the bass runs through the valleys.
            base *= 0.75 + 0.25 * sin(maze * 40.0) * smoothstep(0.012, 0.004, foot);
            float run = 0.5 + 0.5 * sin(9.0 * length(b.xz) - HOLLOW_TAU * gBeats * 0.5);
            glow = hollowCol(gHollowTone + 0.32) * (1.0 - wall) * (0.06 + 0.8 * run * run * sndLevel(SND_BASS_ATT) * gDrive);
        } else {
            float top = smoothstep(-2.7, -1.2, p.y);
            base = mix(mix(vec3(0.70, 0.02, 0.45), hollowCol(gHollowTone + 0.62), 0.2), mix(vec3(1.0, 0.32, 0.10), hollowCol(gHollowTone + 0.12), 0.2), top) * 1.5;
            base = mix(base, coralInk(vec3(0.15, 0.95, 0.85), 0.45), smoothstep(0.4, 1.0, sin(p.y * 21.0 + 69.3)) * 0.7);
            base = mix(base, marble * 1.3, 0.5 * gMelt);
            glow = warm * top * top * (0.05 + 1.3 * gSnare * gPulse) * (1.0 - ndv);
            thin = 0.3 * top;
        }
        float rim = pow(1.0 - ndv, 3.0);
        vec3 sea = coralInk(vec3(0.45, 0.95, 1.0), 0.52) * (1.0 - 0.75 * deep);
        // Skirts are thin: light on the far side comes through them, saturated.
        col = base * (0.14 + (0.95 * max(dif, 0.0) + 0.75 * thin * max(-dif, 0.0)) * sea) * occ;
        col += base * warm * inner * (max(lit, 0.0) + thin * 0.9 * max(-lit, 0.0) + 0.12) * 1.15 * occ;
        vec3 film = 0.5 + 0.5 * cos(HOLLOW_TAU * (vec3(0.0, 0.33, 0.67) + 1.1 * ndv + 0.5 * at.x));
        col += mix(sea, film, 0.6) * rim * (0.35 + 0.4 * thin) * occ;
        col += pow(clamp(dot(reflect(rd, nor), key), 0.0, 1.0), 40.0) * 0.55 * occ * sea;
        // The net of light from the surface lies on everything that looks up.
        vec2 w = p.xz * 1.5 + 0.4 * p.y;
        w += 0.6 * sin(w.yx * 1.6 + HOLLOW_TAU * hollowPhase(700.0));
        w += 0.5 * sin(w.yx * 2.1 - HOLLOW_TAU * hollowPhase(560.0));
        float net = 0.05 / (0.06 + abs(sin(w.x) * cos(w.y)));
        col += base * sea * net * max(nor.y, 0.0) * 0.55 * occ;
        col += glow * gHollowGlow;
        // It comes out of the water's pattern and goes back into it at its edges; the far bed is lost in it.
        col = mix(col, open3, clamp(gMelt * 1.6 * pow(1.0 - ndv, 4.0) * (mat < 1.5 ? 1.0 : 0.4), 0.0, 0.85));
        col = mix(col, open3, 1.0 - exp(-(0.010 + 0.02 * deep) * max(t - 4.0, 0.0) * t));
        deepT = t;
    }
    // Two fans stand in the current, one behind it, one close by at the side.
    float foot = 0.0;
    for (int i = 0; i < 3; i++) {
        float near2 = min(float(i), 1.0);
        float z = i == 0 ? 2.2 : i == 1 ? -2.6 : -3.1;
        float tf = (z - ro.z) / max(rd.z, 0.2);
        if (tf > deepT || tf < 0.2) continue;
        vec3 p = ro + rd * tf;
        vec2 v = i == 0 ? (p.xy - vec2(-1.55, -2.9)) / 1.55 : i == 1 ? (p.xy - vec2(1.25 * min(uSceneView.x * 1.8, 1.9), -3.15)) / vec2(-0.55, 0.60) : (p.xy - vec2(-1.15 * min(uSceneView.x * 1.8, 1.9), 2.35)) / vec2(0.5, -0.42);
        if (abs(v.x) > 2.9 || v.y > 4.2) continue;
        vec2 f = coralFan(v, i == 0 ? 0.52 : i == 1 ? 0.40 : 0.66, gSway * (2.0 + float(i)));
        float size = i == 0 ? 1.55 : i == 1 ? 0.55 : 0.42;
        float cover = smoothstep(foot + tf * px, -tf * px, f.x * size);
        float round2 = clamp(-f.x * 9.0, 0.0, 1.0);
        vec3 c = mix(coralInk(vec3(0.55, 0.03, 0.42), 0.62), coralInk(vec3(1.0, 0.35, 0.55), 0.18), f.y) * (0.35 + 0.65 * round2);
        // The near ones stand against the light: dark, with a lit rind.
        c = mix(c, coralInk(vec3(0.05, 0.02, 0.14), 0.7) * 0.5 + coralInk(vec3(1.0, 0.25, 0.60), 0.18 + 0.3 * f.y) * (0.75 * (1.0 - round2) + 0.2 * f.y), near2);
        // The notes climb it, fork by fork.
        float level = sndSpectrum(0.08 + 0.7 * f.y) * gDrive;
        c += hollowCol(gHollowTone + 0.15 + 0.6 * f.y) * level * level * 1.4;
        c = mix(c, open3, near2 > 0.5 ? 0.05 : 0.30 + 0.3 * deep);
        col = mix(col, c, cover);
    }
    // The star's light in the water, and marine snow.
    float hd = length(cross(heart - ro, rd));
    col += warm * 0.020 * hoard / (0.07 + hd * hd);
    for (int i = 0; i < 2; i++) {
        float f = float(i);
        vec2 v = uv * (5.0 + 5.0 * f) + vec2(0.4 * sin(HOLLOW_TAU * hollowPhase(200.0) + f), 64.0 * hollowPhase(9.0 + 5.0 * f));
        vec2 c = floor(v);
        float h = hollowHash(c.x * 17.0 + mod(c.y, 64.0) * 59.0 + f * 7.0);
        vec2 o = fract(v) - 0.5 - 0.35 * vec2(sin(h * 40.0), cos(h * 91.0));
        float dot2 = exp(-dot(o, o) * (260.0 + 500.0 * h));
        col += coralInk(vec3(0.7, 0.95, 1.0), 0.5) * dot2 * step(0.55, h) * (0.25 + 0.7 * gHat);
    }
    fragColor = hollowFinish(col, 1.05);
}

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

// Flame Helix: a tower with no floors, only stairs, that unwinds into a stack of trumpets.
//
// Family: minimal surfaces, from the helicoid to the catenoid, drawn in filaments.
//
// THE TOWER is one unbroken surface. Seen from above it is a map of windings, w*w times (w^7 - b) over (w^5 - a), and
// wherever the winding there equals the height there is floor: a double spiral stair up the middle, five smaller stairs
// round it that turn the other way, seven more outside them. When a and b go to nothing the small stairs run back into
// the middle one, so they are born out of it and it is never cut. Add to the height the curve of a hanging chain, and
// the stairs draw down into horns, the catenoid's shape. It is two lines of complex arithmetic a step, no iterations.
// THE FILAMENTS are the winding and its partner, the potential: rails and treads that cross square everywhere, squares
// in squares between them. A double cord winds round it all, a light stands in the well.
// THE SKY is the same thing seen flat: two rows of whirlpools round the horizon, one turning back on the other.
//
// ---- audio ------------------------------------------------------------------
//
//   bass         draws the floors apart, and screws the tower upward
//   kick         a ring of light climbs the tower and swells the cords as it passes
//   snare        parts every filament in two
//   notes        light the treads, a flight to an octave
//   mids         sway the tower, stir the whirlpools
//   hats         run along the scalloped hem
//   build        the first bar draws all to one spindle, then the five stairs step out, then the seven, then it closes
//                in; the floors crowd and the eye rolls and comes nearer with every bar
//   drop         it lets go: the top is off, every flight is a trumpet, and we look down their throat at the light
//   section      the colours
//
// ---- controls ---------------------------------------------------------------
//
//   PULSE    Stretch        how far the bass draws the floors apart, how hard kick and snare strike
//   TEXTURE  Wire           bare film .. filaments within filaments
//   FLOW     Sway           a straight tower in still air .. one that writhes among whirlpools
//   TONE     Oil            the colours
//   BUILD    Horns          bells hanging down .. stairs .. trumpets opening up
//   SPACE    Storeys        crowded floors .. a few great ones
//
// Speed runs the clocks. Morph draws the stairs into horns and moves the small ones, Warp sways, Turbulence parts the
// filaments, Detail how far the search goes.
//
// Written from scratch; no code was taken from any published shader.

#define FH_TAU 6.2831853
#define FH_RATE(k) (FH_TAU * float(k) / 7100.0)
#define FH_STEPS 80
#define FH_INKS 24

vec3 gInk[FH_INKS];
float gK;         // how fast the floors follow one another going up
float gHorn;      // 0 a staircase .. a horn
float gC1;        // how far out the first ring of small stairs stands, and the second, to the fifth and seventh power
float gC2;
float gOut;       // the rim
float gThick;
float gRise;      // how far it has screwed itself up
float gSway;
float gTide;
float gStir;
float gFine;
float gKick;
float gRingAt;
float gRingOn;
float gHat;
float gLive;
float gSplit;
float gPx;
float gCord;      // the double cord: how far out
float gCordK;

// what the field last found
vec2 gGrad;       // of the winding, over the plan
float gWind;      // the winding itself
float gPot;       // and its partner, the potential
float gWhat;
float gHem;       // how far in from the rim
float gBead;
float gLow;
float gPour;
float gTop;       // the drop takes the tower off above this

mat2 turn(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }
vec2 mul(vec2 a, vec2 b) { return vec2(a.x * b.x - a.y * b.y, a.x * b.y + a.y * b.x); }
vec2 div(vec2 a, vec2 b) { return vec2(dot(a, b), a.y * b.x - a.x * b.y) / max(dot(b, b), 1e-9); }

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 24.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0), c = max(1.0 - abs(x - 8.0 - k), 0.0), d = max(1.0 - abs(x - 12.0 - k), 0.0), e = max(1.0 - abs(x - 16.0 - k), 0.0), f = max(1.0 - abs(x - 20.0 - k), 0.0);
    a.x += max(x - 23.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c + mat4x3(gInk[12], gInk[13], gInk[14], gInk[15]) * d + mat4x3(gInk[16], gInk[17], gInk[18], gInk[19]) * e + mat4x3(gInk[20], gInk[21], gInk[22], gInk[23]) * f;
}

vec3 sway(vec3 p) {
    p.xz += gSway * vec2(sin(0.85 * p.y + gTide), cos(0.62 * p.y - 0.8 * gTide));
    return p;
}

/**
 * The floors. Over the plan w = x + iz stands the winding of h(w) = 2 log w - log(w^5 - c1) + log(w^7 - c2): a double
 * stair up the middle, five round it that turn the other way, seven more outside those. Where the winding equals the
 * height there is floor. Add to it a share of the arc-hyperbolic sine of the radius and every flight becomes a horn.
 */
float field(vec3 p) {
    vec2 w = p.xz;
    float r2 = dot(w, w) + 1e-5;
    vec2 w2 = mul(w, w), w4 = mul(w2, w2);
    vec2 a = mul(w4, w) - vec2(gC1, 0.0);
    vec2 w6 = mul(w4, w2);
    vec2 b = mul(w6, w) - vec2(gC2, 0.0);
    // One product, one arc tangent; the bar on a makes its stairs turn the other way.
    vec2 z = mul(mul(w2 / r2, vec2(a.x, -a.y) / (length(a) + 1e-6)), b / (length(b) + 1e-6));
    gWind = atan(z.y, z.x);
    gPot = log(r2) - 0.5 * log(dot(a, a) + 1e-9) + 0.5 * log(dot(b, b) + 1e-9);
    vec2 h = 2.0 * vec2(w.x, -w.y) / r2 - 5.0 * div(w4, a) + 7.0 * div(w6, b);
    float r = sqrt(r2);
    float s = sqrt(r2 + 0.12);
    gGrad = vec2(h.y, h.x) - gHorn * w / (r * s);
    float run = gRingOn * exp(-2.0 * abs(p.y - gRingAt));
    float f = gWind - gHorn * log(r + s) - gK * p.y + gRise;
    f -= FH_TAU * floor(f / FH_TAU + 0.5);
    float g = sqrt(dot(gGrad, gGrad) + gK * gK);
    float d = abs(f) / g - gThick;
    // Cut clear at the eye of it, and at the rim.
    // Its outline goes in and out on the way up, and every flight has a scalloped hem.
    float rim = gOut * (1.0 - gBead * (0.5 + 0.5 * cos(1.05 * p.y - 1.4 * gTide))) * (1.0 + 0.10 * sin(3.0 * gWind + 0.5 * p.y)) * (1.0 + 0.16 * run);
    gHem = rim - r;
    d = max(d, max(max(r - rim, 0.20 - r), (p.y - gTop - 0.25 * r) * 0.9));
    gWhat = 0.0;
    // The double cord outside it.
    float th = atan(w.y, w.x);
    float u = 2.0 * (th - gCordK * p.y) + gRise;
    u = (u - FH_TAU * floor(u / FH_TAU + 0.5)) * 0.5;
    float pull = 1.0 / sqrt(1.0 + gCord * gCord * gCordK * gCordK);
    vec2 q = vec2(r - gCord, u * r * pull);
    float e = length(q) - 0.020 - 0.05 * run;
    if (e < d) { d = e; gWhat = 1.0; }
    return d;
}

vec2 csin(vec2 z) { float e = exp(z.y), f = 1.0 / e; return 0.5 * vec2(sin(z.x) * (e + f), cos(z.x) * (e - f)); }

/** Where every ray ends: the same windings seen flat, rows of whirlpools round the whole sky, one row turning back. */
vec3 beyond(vec3 d) {
    float az = atan(d.x, d.z);
    float el = clamp(d.y / sqrt(max(1.0 - d.y * d.y, 0.02)), -3.0, 3.0);
    vec2 q = vec2(az, 0.95 * el);
    for (int i = 0; i < 2; i++) q += gStir * vec2(0.30, 0.20) * sin(q.yx * vec2(1.7, 2.0) + vec2(0.0, 2.1) * float(i) + gTide * vec2(0.7, -0.5));
    vec2 a = csin(4.0 * q + vec2(0.4 * gTide, 1.1));
    vec2 b = csin(6.0 * q + vec2(-0.3 * gTide, -2.0));
    float la = log(dot(a, a) + 1e-5), lb = log(dot(b, b) + 1e-5);
    vec2 z = mul(a / (length(a) + 1e-6), vec2(b.x, -b.y) / (length(b) + 1e-6));
    float V = atan(z.y, z.x);
    float U = 0.5 * (la - lb);
    // Spiral arms: a share of the potential added to the winding.
    float s = (4.0 * V + 3.4 * U) / FH_TAU + 0.55 * gTide;
    float e = abs(fract(s) - 0.5) * 2.0;
    float o = abs(fract((4.0 * V - 6.0 * U) / FH_TAU - 0.3 * gTide) - 0.5) * 2.0;
    float deep = exp(0.55 * min(la, 0.0)) * exp(0.55 * min(lb, 0.0));   // dark down the throat of each
    vec3 c = ink(0.50 + 0.05 * U) * (0.05 + 0.30 * (1.0 - e) * (0.5 + 0.5 * o));
    c += ink(0.62 + 0.05 * U) * 0.50 * smoothstep(0.80, 0.98, e) * smoothstep(0.04, 0.4, deep);
    c += ink(0.40) * 0.28 * smoothstep(0.88, 0.99, o);
    return c * (0.35 + 0.65 * deep) + ink(0.05) * 0.5 * exp(-9.0 * deep) * (0.6 + 0.8 * gRingOn);
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    gLive = 1.0 - neonQuiet();
    float kick = min(neonKick(), 1.0) * gLive;
    float snare = min(sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)), 1.0) * gLive;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2) * gLive;
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2) * gLive;
    gHat = max(neonSparkle(), 0.6 * clamp(sndLevel(SND_TREBLE_ATT), 0.0, 1.0) - 0.2) * gLive;
    float state = floor(SND_SECTION_STATE + 0.5);
    float phase = clamp(SND_BAR_PHASE, 0.0, 1.0);
    float into = smoothstep(0.0, 0.42, phase);
    float climb = SND_CLIMB;
    float bars = SND_SECTION_BARS + phase;
    float swing = SND_BAR_COUNT + phase;  // the song's bars: what sways on them is not jerked by a new section
    float open_ = SND_IN_DROP;
    float held = SND_IN_BUILD;

    float tone = 0.8 * (k3 - 0.5) + neonKeyTurn() + 0.65 + 0.21 * SND_SECTION_GLIDE + 0.07 * held * climb + 0.25 * open_ + 0.10 * sin(uTime * FH_RATE(70));
    for (int i = 0; i < FH_INKS; i++) {
        float t = float(i) / float(FH_INKS) + tone;
        vec3 c = 0.5 + 0.5 * cos(FH_TAU * (vec3(0.02, 0.36, 0.66) + t));
        gInk[i] = neonPal(mix(c, c * c * 1.4, 0.6), t);
    }
    gTide = uTime * FH_RATE(560) + 0.10 * uSoundTimeSped.y;
    gStir = 0.05 + 0.6 * k2 + 0.10 * mids + 0.3 * neonFlow();
    gSway = 0.01 + 0.70 * k2 * k2 + 0.08 * k2 + 0.2 * neonFlow() + 0.05 * mids;
    gFine = 2.0 * k1;
    gRingOn = 2.0 * k0 * smoothstep(0.02, 0.35, kick);
    gSplit = 0.8 * smoothstep(0.18, 0.7, snare) * min(2.0 * k0, 1.4) + 0.4 * neonChaos();

    // Small stairs leave the middle one and stand round it; the build sends them out ring by ring.
    float c1 = 0.80 + 0.60 * sin(uTime * FH_RATE(530)) + 0.3 * neonForm();
    float c2 = 1.60 + 0.45 * sin(uTime * FH_RATE(470) + 1.0);
    c1 = mix(c1, 0.35 + 0.95 * smoothstep(1.0, 2.0, climb) - 0.6 * smoothstep(3.0, 4.0, climb) + 0.4 * sin(1.5708 * max(climb - 4.0, 0.0)), held);
    c2 = mix(c2, 0.55 + 1.35 * smoothstep(2.0, 3.0, climb), held);
    c1 = mix(c1, 0.20, open_);
    c2 = mix(c2, 1.55 + 0.35 * sin(1.2 * swing), open_);
    float spread = 0.7 + 0.6 * k4;
    gC1 = pow(max(c1 * spread, 0.05), 5.0);
    gC2 = pow(max(c2 * spread, 0.05), 7.0);
    float floors = 7.0 * exp2(-2.0 * (k5 - 0.5));
    gK = floors * mix(mix(1.0, 0.75 + 0.16 * climb, held), 0.62, open_) * (1.0 - (0.05 + 1.1 * k0) * clamp(0.8 * bass - 0.2, -0.2, 0.55));
    gHorn = mix(2.2 * sin(uTime * FH_RATE(430) + 0.7), 0.0, held);
    gHorn = mix(gHorn, -6.0 - 1.8 * sin(1.5708 * swing), open_);
    gLow = bass;
    gPour = open_ * (0.8 + 0.5 * bass);
    gTop = mix(9.0, 1.1 + 0.5 * bass, open_);
    gHorn -= 1.5 * neonForm() + mix(9.0, 6.0, open_) * (k4 - 0.5);
    gOut = mix(2.15, 2.45, open_) * (0.85 + 0.3 * k4) * (1.0 - 0.10 * held * smoothstep(3.0, 4.0, climb));
    gThick = 0.012;
    gRise = mod(0.70 * uSoundTimeSped.x + uTime * FH_RATE(400), FH_TAU);
    gCord = gOut + 0.55 + 0.15 * sin(0.9 * gTide);
    gCordK = 0.75 + 0.35 * held;

    // The eye climbs beside it, comes in under the floors, and in the drop looks down the throat of the horns.
    float yaw = 0.3 + uTime * FH_RATE(380) + 0.25 * clamp(uCamPos.x, -1.5, 1.5) + 0.35 * held * climb + 0.5 * open_ * bars;
    float near_ = 0.5 - 0.5 * cos(uTime * FH_RATE(610) + 0.3);
    float dist = mix(7.4, 4.3, near_);
    dist = mix(dist, 6.6 - 0.62 * min(climb, 5.0), held);
    gBead = mix(0.45, 0.62 - 0.12 * min(climb, 5.0), held) * (1.0 - open_);
    dist = mix(dist, 4.3 + 0.7 * sin(0.9 * swing), open_);
    float narrow = clamp(uSceneView.x, 0.4, 1.0);
    dist *= (1.0 - 0.2 * uCamDolly) * mix(1.25, 1.0, smoothstep(0.45, 1.0, narrow)) * clamp(uCamFocal / 1.5, 0.6, 1.4);
    float el = 0.50 * sin(uTime * FH_RATE(520) + 0.4);
    el = mix(el, -0.35 + 0.18 * climb, held);
    el = mix(el, 0.98 + 0.26 * cos(1.3 * swing), open_);
    vec3 ro = dist * vec3(cos(el) * sin(yaw), sin(el), cos(el) * cos(yaw));
    vec3 fw = normalize(-ro);
    vec3 rt = normalize(cross(vec3(0.0, 1.0, 0.0), fw));
    vec3 upv = cross(fw, rt);
    vec3 rd;
    // It leans; a build swings it upright and on round.
    float lean = mix(0.42 * sin(uTime * FH_RATE(490) + 1.0), -0.3 + 0.22 * climb, held) + 0.45 * open_ * sin(1.3 * swing);
    vec2 roll = vec2(cos(lean), sin(lean));
    rd = normalize(mat3(rt * roll.x + upv * roll.y, upv * roll.x - rt * roll.y, fw) * (uCamBasis * vec3(uv, uCamFocal)));
    gPx = 2.0 / (uResolution.y * max(uCamFocal, 0.2));
    gRingAt = ro.y * 0.3 - 3.5 + 7.0 * (1.0 - kick);

    // Only the pillar of air the tower stands in is searched.
    float reach = max(gCord, 1.15 * gOut) + 0.15 + 1.5 * gSway;
    float A = dot(rd.xz, rd.xz), B = dot(ro.xz, rd.xz), C = dot(ro.xz, ro.xz) - reach * reach;
    float disc = B * B - A * C;
    float t = 0.02, end = -1.0;
    if (disc > 0.0) {
        disc = sqrt(disc);
        t = max((-B - disc) / A, 0.02);
        end = min((-B + disc) / A, 15.0);
    }
    int most = int(clamp(uSteps * 0.72, 30.0, float(FH_STEPS)));
    vec3 col = vec3(0.0);
    float see = 1.0;
    float slack = 0.80 / (1.0 + 0.9 * gSway);
    float dith = fract(52.9829189 * fract(dot(gl_FragCoord.xy, vec2(0.06711056, 0.00583715))));
    t += 0.05 * dith;
    for (int i = 0; i < FH_STEPS; i++) {
        if (i >= most || t > end || see < 0.05) break;
        vec3 p = sway(ro + rd * t);
        float d = field(p);
        float wide = gPx * t;
        if (d < 0.6 * wide + 0.001) {
            float fog = exp(-0.012 * t * t);
            vec3 c;
            float a;
            float r = length(p.xz);
            float ring = gRingOn * exp(-3.0 * abs(p.y - gRingAt));
            if (gWhat > 0.5) {
                c = mix(ink(0.12), vec3(1.0, 0.8, 0.5), 0.3) * (0.7 + 2.0 * ring);
                a = 1.0;
            } else {
                vec3 n = normalize(vec3(gGrad.x, -gK, gGrad.y));
                float ndv = abs(dot(n, rd));
                float g = length(gGrad);
                float w = wide / max(ndv, 0.25);
                // Rails go round each stair, treads across: the potential and the winding, square to each other everywhere.
                vec2 s = vec2(gPot * 6.0, gWind * 12.0) / FH_TAU * 2.0;
                vec2 e = abs(fract(s) - 0.5);
                float per = g * 12.0 / FH_TAU * 2.0;        // how fast the treads go by
                vec2 gone = vec2(w * per * 0.5, w * per);
                float wire = max(smoothstep(0.05 + gone.x, 0.01, abs(0.5 - e.x - 0.10 * gSplit)), smoothstep(0.05 + gone.y, 0.01, abs(0.5 - e.y - 0.10 * gSplit)));
                wire *= smoothstep(0.9, 0.2, gone.y);
                // Between them finer ones, where there is room to see them.
                vec2 e3 = abs(fract(3.0 * s) - 0.5);
                float thin = max(smoothstep(0.05 + 3.0 * gone.x, 0.0, 0.5 - e3.x), smoothstep(0.05 + 3.0 * gone.y, 0.0, 0.5 - e3.y)) * smoothstep(0.12, 0.03, gone.y) * min(gFine, 1.4);
                // In every square a square, and in that.
                float m = max(e.x, e.y) + 1e-4;
                m = min(m, 0.72 * (e.x + e.y));
                float lv = log2(m) * (0.8 + 0.7 * gFine) + 0.4 * gTide;
                float nest = smoothstep(0.045 + 2.0 * gone.y / m, 0.0, abs(fract(lv) - 0.5) / (0.8 + 0.7 * gFine)) * smoothstep(0.35, 0.08, gone.y);
                float hue = 0.03 + 0.055 * gPot + 0.10 * r / gOut;
                float step_ = floor(s.y);
                float note = sndChroma(mod(step_, 12.0));
                note *= note * gLive;
                float key = 0.35 + 0.65 * abs(n.y) + 0.5 * exp(-1.6 * r);
                float film = 0.5 + 0.5 * cos(FH_TAU * (1.6 * ndv + 0.5 * gPot));
                c = mix(ink(hue + 0.42), ink(hue + 0.24), film);
                c = c * c * (0.02 + 0.10 * film * film + 0.55 * note * smoothstep(0.5, 0.1, m)) * key;
                c += ink(hue + 0.14) * thin * 0.42;
                c += ink(hue + 0.30) * nest * 0.42 * min(gFine, 1.3);
                vec3 lit = ink(hue);
                c += lit * lit * wire * (0.62 + 1.8 * ring) * min(0.3 + 0.7 * gFine, 1.25);
                float rim = smoothstep(0.035 + w, 0.0, gHem) + smoothstep(0.05 + w, 0.0, r - 0.20) * max(1.0 - 1.1 * gPour, 0.0);
                c += mix(ink(hue - 0.10), vec3(1.0, 0.7, 0.35), 0.35) * rim * (0.65 + 0.9 * gHat);
                c += ink(0.10) * 0.55 * exp(-3.2 * r) * (1.0 + gLow);
                // With the top off, the light in the well pours up over the lip.
                c += (ink(0.95 + 0.12 * r) * (0.25 + 0.75 * wire) * 0.9 * exp(-1.1 * r) + c * 0.7) * gPour;
                a = clamp((0.46 + 0.32 * film) * mix(1.5, 0.35, k1) + wire + rim + 0.5 * nest + 0.4 * note, 0.0, 0.97);
            }
            col += see * a * mix(ink(0.55) * 0.10, c, fog);
            see *= 1.0 - a;
            // Step through to the other side of the sheet.
            t += 2.0 * gThick + 0.05 + 1.5 * wide;
            continue;
        }
        t += max(d * slack, 0.4 * wide + 0.002);
    }
    // The light that stands in the middle of the stair.
    float l2 = max(A, 1e-4);
    float side = abs(ro.x * rd.z - ro.z * rd.x) / sqrt(l2);
    col += mix(vec3(1.0, 0.82, 0.55), ink(0.08), smoothstep(0.0, 0.3, side)) * (0.5 * exp(-22.0 * side) + 0.10 * exp(-3.0 * side)) * (0.12 + 0.88 * see) * (0.8 + 0.9 * bass) * smoothstep(0.0, 0.4, l2)
         * smoothstep(gTop + 0.2, gTop - 0.9, ro.y - rd.y * B / l2);
    if (see > 0.03) col += see * beyond(rd);
    col *= mix(1.0, neonGlow(), 0.7);
    fragColor = vec4(neonFinish(col, 1.30), 1.0);
}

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

// Nebula: the inside of a cloud that its own stars are hollowing out.
//
// Fractal family: a cascade, marched as a true volume: nothing in it has a hard edge. The gas is stirred in eddies, those stir smaller ones, and so on five deep. A hidden star
// lights the gas round it out to a sharp front (a Stromgren sphere); where the gas is thick the front is held up and
// leaves a pillar pointing at the star, with smaller pillars on it. Young stars sit in the wall and blow bubbles of
// their own, and where two bubbles press on one another a bow of light stands between them. One great pillar passes close
// by the eye; far off a torn cavity with a cluster of stars in it glows. Outside the front is dust.
//
// THE DROP is the star going off: the eye is carried down the way it tore through the cloud, a winding canyon with three
// arms, gate after gate, with a cluster of stars burning at the far end of it and their rays breaking through the gaps.
//
// ---- audio ------------------------------------------------------------------
//
//   bass       swells the bubbles
//   kick       a front of light runs out from the star, through the hollow and into the dust
//   snare      lights the bows between the bubbles
//   mids       turn the eddies
//   notes      each young star answers to notes of its own
//   hats       knots in the filaments glitter
//   build      the gas brightens and, one after another, two young stars wake and blow their bubbles into the hollow
//   drop       down the jet
//
// ---- controls ---------------------------------------------------------------
//
//   PULSE Shock front, TEXTURE Filaments, FLOW Eddies, TONE Element, BUILD Pillars, SPACE Hollow
//
// Speed runs the clocks. Morph turns the pillars into sheets, Warp and Turbulence stir harder, Spawn wakes the young
// stars, Fractal deepens the cascade, Front layer brightens the front, Back layer the dust, Detail the marching.
//
// Written from the geometry; no code was taken from any published shader.

#define NB_TAU 6.2831853
#define NB_INKS 12
#define NB_STEPS 150
#define NB_STARS 3      // the last is the far cavity

vec3 gInk[NB_INKS];
vec4 gStar[NB_STARS];   // where the young stars are, and how far their bubbles reach
float gHollow;
float gStir;
float gFinger;
float gFine;
float gGrain;
float gBurst;
float gRun;
vec3 gLamp;
float gSheet;
vec3 gChurn;
int gDeep;
int gDeepest;
float gStride;          // how far the last step went: the finest wisps fade where it was longer than they are
float gFoot;
vec4 gPillar;           // the foot of the great pillar, and its height
vec3 gUpward;
vec3 gArmX, gArmY;      // the plane the arms of the far cavity lie in
bool gMeets[NB_STARS];  // whether the ray comes near a bubble at all
bool gStands;           // and near the great pillar

// What the last look saw.
float gRidge;
float gBow;
float gNear;
float gTurb;

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0), c = max(1.0 - abs(x - 8.0 - k), 0.0);
    a.x += max(x - 11.0, 0.0);
    a = a * a * (3.0 - 2.0 * a);
    b = b * b * (3.0 - 2.0 * b);
    c = c * c * (3.0 - 2.0 * c);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}

/** The way the jet winds. */
vec2 lane(float z) { return vec2(0.55 * sin(0.61 * z) + 0.25 * sin(1.37 * z), 0.40 * cos(0.47 * z) + 0.22 * sin(1.13 * z)); }

/** How far p is outside the lit gas: below 0 in the hollow, above it in the dust. */
float front(vec3 p) {
    float r = max(length(p), 0.05);
    // The great eddy winds the whole of it, the faster the nearer the star.
    float w = gStir * 1.3 / (0.5 + r), c = cos(w), s = sin(w);
    vec3 q = vec3(c * p.x - s * p.z, p.y, s * p.x + c * p.z);
    // Seen from the star the gas is the same at every distance: so what stands in it stands in line with the star.
    q *= mix(1.0, gHollow / r, 0.72) * gGrain;
    float z = p.z + gRun, pipe = 0.0, rr = 0.0;
    if (gBurst > 0.0) {
        // Along the jet all of it stands square to the axis instead, and gate follows gate.
        vec2 e = p.xy - lane(z) + lane(gRun);
        rr = max(length(e), 0.05);
        float tw = gStir * 0.35 * sin(0.7 * z), ct = cos(tw), st = sin(tw);
        e = vec2(ct * e.x - st * e.y, st * e.x + ct * e.y);
        // The way out is torn, not bored: two long arms and a short one, turning slowly as it goes.
        float w2 = 0.55 * z + 0.6, w3 = 0.8 - 0.4 * z, two = ((e.x * e.x - e.y * e.y) * cos(w2) + 2.0 * e.x * e.y * sin(w2)) / (rr * rr);
        float three_ = (e.x * (e.x * e.x - 3.0 * e.y * e.y) * cos(w3) + e.y * (3.0 * e.x * e.x - e.y * e.y) * sin(w3)) / (rr * rr * rr);
        pipe = gHollow * (0.62 + 0.20 * cos(1.45 * z) + 0.10 * sin(0.63 * z)) * (0.74 + 0.52 * two + 0.30 * three_);
        q = mix(q, vec3(e * mix(1.0, pipe / rr, 0.62), z) * gGrain * 1.45, gBurst);
    }
    float h = 0.0, amp = 1.0, sum = 0.0, ridge = 1.0;
    float pillar = 0.0, second = 0.0, third = 0.0, size = mix(1.0, mix(r / gHollow, rr / max(pipe, 0.1), gBurst), 0.6) / gGrain;
    for (int i = 0; i < 7; i++) {
        // Down to what a pixel can still show.
        float least = max(max(9.0 * gFoot, 0.046 + 0.05 * gBurst), 0.8 * gStride), seen = i > 2 ? smoothstep(least, 1.7 * least, size) : 1.0;
        if (i >= gDeep || seen <= 0.0) break;
        if (i < 2) q += 0.45 * sin(q.yzx * 0.9 + gChurn * (1.0 + 0.4 * float(i)));
        float g = dot(sin(q), cos(1.27 * q.yzx));
        if (i == 0) pillar = mix(smoothstep(0.30, 1.05, g), 1.0 - smoothstep(0.0, 0.6, abs(g)), gSheet);
        if (i == 1) second = smoothstep(0.35, 1.1, g);
        if (i == 2) third = smoothstep(0.35, 1.1, g);
        if (i > 0) { h += seen * amp * (i < 3 ? 0.45 : 1.0) * (0.45 - abs(g)); if (i < 4) ridge = min(ridge, abs(g) * size); }
        amp *= 0.52 + 0.12 * uFractal;
        size *= 0.52;
        q = 1.93 * vec3(0.80 * q.x + 0.60 * q.z, 0.36 * q.x + 0.80 * q.y - 0.48 * q.z, -0.48 * q.x + 0.60 * q.y + 0.64 * q.z) + 1.7;
    }
    gRidge = ridge;
    gTurb = h;
    // Pillars, smaller ones on their heads, and smaller ones on those.
    pillar = pillar * 0.70 + second * (0.10 + 0.32 * pillar) + third * (0.05 + 0.15 * (pillar + second));
    // The star keeps the space about itself clear.
    float d1 = r - gHollow * (1.0 - gFinger * pillar * smoothstep(0.10, 0.75, r)), d2 = 9.0;
    gNear = 0.0;
    if (gBurst > 0.0) d1 = mix(d1, rr - pipe * (1.0 - 0.55 * gFinger * pillar), gBurst);
    for (int i = 0; i < NB_STARS; i++) {
        if (!gMeets[i]) continue;
        vec3 c = p - gStar[i].xyz;
        float e = 0.8 * length(c) - 1.45 * gStar[i].w;
        // Too far off to matter here.
        if (e > d1 + 0.45) continue;
        if (i == NB_STARS - 1) {
            // The cavity is torn open, not blown round.
            c += 0.46 * sin(3.1 * c.yzx + vec3(0.4, 2.1, 4.0)) + 0.13 * sin(7.3 * c.zxy + vec3(1.0, 5.0, 3.0));
            // Arms of unequal reach, set out across the view: the middle is always open, so no knot of dust stands in it.
            vec2 a = vec2(dot(c, gArmX), dot(c, gArmY)) / max(length(c), 0.05);
            e = length(c) - gStar[i].w * (0.66 + 0.75 * (a.x * a.x - a.y * a.y) + 0.55 * a.x * (a.x * a.x - 3.0 * a.y * a.y));
        } else {
            float w = gStar[i].w;
            c += 0.62 * w * sin(2.6 * c.yzx / max(w, 0.15) + float(i) + vec3(0.0, 2.0, 4.0));
            e = length(c * vec3(1.0, 0.8, 1.25)) - w * (1.0 - 0.45 * pillar);
        }
        if (e < d1) { d2 = d1; d1 = e; gNear = float(i + 1); } else d2 = min(d2, e);
    }
    gBow = exp(-90.0 * (d1 - d2) * (d1 - d2)) * smoothstep(0.25, -0.05, d1);
    float k = max(0.18 - abs(d1 - d2), 0.0);
    float s_ = d1 - k * k * 1.4 + gFine * h * (0.35 + 0.25 * min(r, 2.0));
    if (gStands && gBurst < 0.99) {
        // One great pillar before the eye, reaching for the star.
        vec3 c = p - gPillar.xyz;
        float up_ = dot(c, gUpward), tall = gPillar.w;
        if (0.75 * tall - length(c - gUpward * clamp(up_, 0.0, tall)) > max(s_ - 0.1, -0.45)) {
            c -= gUpward * min(up_, tall);
            c += 0.07 * sin(4.0 * up_ + vec3(0.0, 2.0, 4.0));
            float wide = tall * 0.40 * pow(clamp(1.0 - up_ / tall, 0.0, 1.4), 1.25);
            float in_ = wide * (0.8 + 0.8 * h + 0.6 * second) - length(c) - 0.02 - 2.0 * gBurst;
            // Its reach ends softly, well inside the ball that is tested for.
            in_ -= 1.5 * smoothstep(0.18, 0.42, -in_);
            float b = max(0.10 - abs(in_ - s_), 0.0);
            s_ = max(in_, s_) + b * b * 2.5;
        }
    }
    return s_;
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    float live = clamp(SND_PRESENCE, 0.0, 1.0), pump = 2.0 * k0;
    float kick = min(sndShaped(clamp(SND_KICK_ENV, 0.0, 1.0)), 1.0) * live;
    float snare = min(sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)), 1.0) * live;
    float hat = clamp(0.6 * sndShaped(SND_HAT_ENV) + 0.4 * sndLevel(SND_TREBLE_ATT), 0.0, 1.2) * live;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.3) * live;
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.3) * live;
    float mt = uSoundTimeSped.y;
    float bars = SND_BAR_COUNT + mix(clamp(SND_BAR_PHASE, 0.0, 1.0), smoothstep(0.0, 1.0, SND_BAR_PHASE), 0.5);
    float climb = min(SND_CLIMB, 4.0), open_ = SND_IN_DROP, sect = SND_SECTION_GLIDE;

    float tone = 0.975 + 0.66 * (k3 - 0.5) + 0.13 * sect + 0.012 * bars + 0.27 * open_;
    for (int i = 0; i < NB_INKS; i++) {
        float x = float(i) / float(NB_INKS);
        // The front, the hollow and the dust each have a colour of their own, a third of the wheel apart.
        float t = tone + (0.10 * smoothstep(0.02, 0.22, x) + (0.35 + 0.20 * open_) * smoothstep(0.28, 0.46, x) - 0.13 * smoothstep(0.64, 0.80, x) - (0.32 + 0.20 * open_) * smoothstep(0.86, 1.0, x));
        vec3 c = 0.5 + 0.5 * cos(NB_TAU * (vec3(0.0, 0.32, 0.64) + t));
        c = mix(c, c * c * (3.0 - 2.0 * c), 0.8);
        gInk[i] = mix(c, pal(t), mix(0.2, 0.85, clamp(uPalLutMix, 0.0, 1.0)));
    }

    gBurst = smoothstep(0.0, 1.0, open_);
    gHollow = 1.75 * (1.0 + 0.08 * pump * (bass - 0.45)) * exp2(0.8 * (k5 - 0.5));
    gStir = (0.8 * sin(0.21 * mt) + 0.5 * sin(0.5 * bars)) * 2.0 * k2 + 0.8 * uWarp + 0.08 * pump * (mids - 0.45);
    gFinger = mix(0.25, 0.86, k4) * (1.0 + 0.05 * climb * (1.0 - open_));
    gFine = (0.45 + 0.25 * uTurbulence) * mix(0.5, 1.4, k1);
    gGrain = 2.1 * exp2(1.0 * (k1 - 0.5)) * mix(1.0, 0.9, gBurst);
    gRun = 0.9 + 1.9 * bars + 0.35 * mt;
    gLamp = vec3(lane(gRun + 3.6) - lane(gRun), 3.6) * gBurst;
    gSheet = 0.5 - 0.5 * cos(0.55 * bars + 3.0 * uMorph);
    gChurn = vec3(0.23, -0.31, 0.27) * mt;
    gDeepest = uSteps < 72.0 ? 4 : 5;
    gDeep = gDeepest;
    float awake = clamp(climb + 4.0 * uSpawn, 0.0, 4.0);
    for (int i = 0; i < NB_STARS - 1; i++) {
        float fi = float(i), a = 2.4 * fi + 0.22 * bars, on = i == 0 ? 0.55 + 0.45 * smoothstep(0.0, 1.0, awake) : smoothstep(2.2 * fi - 0.6, 2.2 * fi + 0.9, awake);
        on = mix(on, 0.0, gBurst);
        vec3 at = vec3(cos(a), 0.75 * sin(1.7 * fi + 0.4 * bars), sin(a)) * gHollow * 0.86;
        gStar[i] = vec4(at, on * (0.62 + 0.10 * sin(fi + 0.7 * bars) + 0.12 * pump * (bass - 0.45)));
    }

    // The eye flies low along the wall of the hollow, as over ground: the pillars stand up from it toward the star
    // overhead, and the far side of the hollow is the sky.
    float az = 0.46 * bars + 0.16 * mt + 0.22;
    float far_ = gHollow * (0.46 + 0.08 * sin(0.8 * bars) + 0.03 * climb) * (1.0 - 0.2 * uCamDolly);
    vec3 ro = far_ * normalize(vec3(sin(az), 0.35 * sin(0.61 * az), cos(az)));
    vec3 upward = -normalize(ro);
    vec3 along = normalize(cross(upward, vec3(0.25 * sin(0.45 * bars), 1.0, 0.0)));
    vec3 fw = normalize(along - (0.02 + 0.32 * sin(0.6 * bars + 1.0)) * upward);
    // Once the star has gone off the eye is carried down the jet after it.
    ro *= 1.0 - gBurst;
    fw = normalize(mix(fw, normalize(gLamp + vec3(1.25 * sin(0.8 * bars + 0.6), 0.95 * cos(0.67 * bars), 0.2)), gBurst));
    float roll = mix(0.35 * sin(0.37 * bars), 0.30 * bars, gBurst);
    vec3 rt = normalize(cross(mix(upward, vec3(0.02, 1.0, 0.0), gBurst), fw));
    vec3 up = cross(fw, rt);
    rt = cos(roll) * rt + sin(roll) * up;
    up = cross(fw, rt);
    float focal = uCamFocal * 0.72 * mix(0.78, 1.0, smoothstep(0.45, 1.0, uSceneView.x));
    // A cavity far off, with a cluster in it; it hangs before the eye like a moon, and the pillars pass in front of it.
    float glow_ = 1.0 - gBurst;
    gStar[NB_STARS - 1] = vec4(ro + 2.05 * normalize(fw + 0.34 * sin(0.9 * bars + 0.5) * rt + 0.22 * cos(0.7 * bars) * up), (0.80 + 0.06 * climb) * glow_);

    gUpward = upward;
    float lean = 0.5 + 0.5 * sin(0.7 * bars);
    gArmX = cos(lean) * rt + sin(lean) * up;
    gArmY = cos(lean) * up - sin(lean) * rt;
    float pass_ = 0.42 * sin(0.8 * bars + 2.4);
    gPillar = vec4(ro + 0.95 * along + (pass_ + 0.10) * rt - 0.62 * upward, 0.74 + 0.05 * climb);
    vec3 rd = normalize(mat3(rt, up, fw) * (uCamBasis * vec3(uv, focal)));

    float px = 2.0 / (uResolution.y * focal);
    float wave = mix(5.0, 0.0, sqrt(kick)), waveOn = pump * smoothstep(0.02, 0.5, kick);
    float young[NB_STARS];
    for (int i = 0; i < NB_STARS; i++) {
        float n = max(sndChroma(float(i) * 3.0), sndChroma(float(i) * 3.0 + 1.0));
        young[i] = n * n * live * pump;
    }

    vec3 col = vec3(0.0);
    float clear_ = 1.0;
    int most = int(clamp(uSteps * 0.66, 34.0, float(NB_STEPS)));
    for (int i = 0; i < NB_STARS; i++) {
        vec3 c = gStar[i].xyz - ro;
        float b = max(dot(c, rd), 0.0), reach = 1.7 * gStar[i].w + 0.55;
        gMeets[i] = gStar[i].w > 0.02 && dot(c, c) - b * b < reach * reach && gBurst < 0.98;
    }
    // One ball holds the whole pillar.
    vec3 mid = gPillar.xyz + 0.5 * gPillar.w * upward - ro;
    float midAt = max(dot(mid, rd), 0.0);
    gStands = dot(mid, mid) - midAt * midAt < 0.80;
    float sWas = 0.0, slope = 3.0;
    float sunAt = -1.0, sunWas = 0.0;
    // Neighbouring rays go in strides half a step apart and are averaged below, so one ray needs fewer steps. Both rows of
    // a block of two by two do the same, so this holds where the GPU has but one slope for the block.
    float cell = mod(floor(gl_FragCoord.x), 2.0);
    vec2 block = floor(gl_FragCoord.xy * 0.5);
    float own = 0.5 * (cell + fract(sin(dot(block, vec2(12.9898, 78.233))) * 43758.5453)), t = 0.20 + 0.020 * own, dt = 0.0, solid = 9.0;
    vec3 hot = ink(0.50), bowInk = ink(0.42), heart = ink(0.04), rimInk = ink(0.47), rayInk = mix(ink(0.12), ink(0.46), 0.5);
    float tanhWas = -1.0;
    // One loop through gas and dust alike. Dust thickens over a width, so nothing has a hard edge; wherever there is
    // some, one more look toward the star that lights it finds its grain and the shade of what stands before it.
    bool shade = false;
    float s0 = 0.0, sig = 0.0, sigWas = 0.0, onWas = 0.0;
    vec3 e = vec3(0.0), eWas = vec3(0.0), skin = vec3(0.0), edge = vec3(0.0), edgeWas = vec3(0.0);
    vec3 p = ro, q = ro;
    for (int i = 0; i < NB_STEPS; i++) {
        if (clear_ < 0.09 || (!shade && (i >= most || t > 3.9))) break;
        gFoot = px * t;
        gStride = dt;
        // The look toward the star is after broad shade, not grain.
        gDeep = shade ? 2 : gDeepest;
        float s = front(q);
        if (shade) {
            // How the dust thickens away from the star: what faces it is lit, what lies behind is not.
            float sun = clamp(0.16 + 6.0 * (s0 - s), 0.0, 1.5) * smoothstep(0.40, -0.10, s);
            e += skin * sun;
            sunAt = t;
            sunWas = sun;
            s = s0;
            shade = false;
        } else {
            float r = length(p - gLamp), ringAt = r - wave, ring = (1.0 + 0.16 * climb * glow_) * (1.0 + 0.8 * waveOn * exp(-5.0 * ringAt * ringAt));
            float lit = 1.0 / (0.45 + mix(0.45, 0.10, gBurst) * r * r / (gHollow * gHollow));
            float in_ = smoothstep(0.02, -0.22, s), line_ = smoothstep(0.045 + 0.014 * t, 0.0, gRidge);
            float knot = line_ * smoothstep(1.1, 0.10, -s) * in_, deep = mix(smoothstep(0.1, 1.7, t), 0.7, gBurst);
            // The gas: brighter the further off, so that what is near stands dark before it.
            e = hot * in_ * (0.006 + 0.03 / (0.3 + r * r)) + (knot > 0.01 ? ink(0.50 + 0.25 * gTurb + 0.06 * r) : hot) * knot * (0.20 + 0.45 * hat) * (0.08 + 1.0 * deep);
            e += hot * (0.018 + 0.040 * lit) * (0.2 + 2.2 * deep * deep) * in_;
            if (gBurst > 0.0) {
                // Rays of the star, broken by what stands in its way.
                vec3 n = (p - gLamp) / max(r, 0.05);
                float ray = sin(9.0 * n.x + 2.0 * sin(5.0 * n.y + 1.0)) * sin(8.0 * n.y - 1.7 * sin(6.0 * n.x));
                e += gBurst * in_ * rayInk * smoothstep(0.15, 0.9, ray) * 0.42 / (0.35 + r);
            }
            int j = int(gNear + 0.5);
            if (j > 0) e += in_ * ink(0.60 + 0.07 * gNear) * (0.10 + 2.0 * young[j - 1]) * smoothstep(-0.7, 0.0, s);
            vec3 c = p - gStar[NB_STARS - 1].xyz;
            float cc = dot(c, c);
            e += glow_ * in_ * mix(heart, rimInk, smoothstep(0.02, 0.5, cc)) * (0.10 / (0.22 + cc)) * exp(-0.9 * cc);
            e += bowInk * gBow * (0.7 + 1.8 * snare * pump) * (0.3 + 1.2 * line_);
            // The front itself: a thin bright skin of gas boiling off the dust.
            e *= ring * 1.7 * (1.0 - 0.45 * gBurst);
            // Only near the front is there any of it.
            edge = abs(s + 0.03) > 0.35 && (s + 0.03) * onWas > 0.0 ? vec3(0.0) : ink(0.12 + 0.14 * gTurb) * lit * ring * (3.2 + 0.8 * line_) * (0.45 + 0.75 * deep) * (1.0 + uFrontLayer) * (1.0 - 0.55 * gBurst);
            float dust = smoothstep(-0.05, 0.17, s) * mix(smoothstep(0.30, 1.15, t), 1.0, 0.5 * gBurst);
            sig = 0.14 + 1.2 * knot + 24.0 * dust * dust;
            s0 = s;
            if (dust > 0.08 && clear_ > 0.18) {
                float lane_ = smoothstep(-0.35, 0.45, gTurb);
                vec3 lamp = gNear > 0.5 ? gStar[int(gNear - 0.5)].xyz : gBurst * vec3(lane(p.z + gRun) - lane(gRun), p.z + 0.25);
                skin = 36.0 * dust * dust * ring * ink(mix(0.02 + 0.10 * gTurb, 0.17 + 0.05 * r, lane_)) * lit * (0.12 + 0.62 * lane_ * lane_ + 0.35 * line_) * (0.30 + 0.80 * deep);
                e += 24.0 * dust * dust * ink(0.80 + 0.10 * gTurb) * (0.060 + 1.2 * gBurst * (1.0 - gBurst) * (0.4 + lane_) + 0.07 * lane_ * lane_ + 0.05 * line_) * (1.0 + uBackLayer);
                if (t - sunAt > 0.016 + 0.010 * t) {
                    q = p + 0.13 * normalize(lamp - p + 1e-4);
                    shade = true;
                    continue;
                }
                e += skin * sunWas;
            }
        }
        // Between this look and the last one everything changes evenly.
        float o = 0.5 * (sig + sigWas) * dt, pass = exp(-o);
        // The front is thinner than a step, so what of it lies between the two looks is taken exactly.
        float on = (s + 0.03) / (0.024 + 0.010 * t), rise_ = on - onWas;
        float th = tanh(clamp(on, -9.0, 9.0)), met = abs(rise_) > 0.02 ? (th - tanhWas) / rise_ : 1.0 - th * th;
        tanhWas = th;
        // Of the two looks the one nearer the front knows better how bright it is.
        float near_ = (abs(onWas) + 0.5) / (abs(on) + abs(onWas) + 1.0);
        col += clear_ * 0.5 * (e + eWas + 2.0 * mix(edgeWas, edge, near_) * met) * dt * (o > 1e-3 ? (1.0 - pass) / o : 1.0);
        onWas = on;
        edgeWas = edge;
        if (clear_ > 0.5 && clear_ * pass <= 0.5) solid = t;
        clear_ *= pass;
        eWas = e;
        sigWas = sig;
        // Short strides only where the gas thickens steeply: so far that it changes by a little, going by the last stride.
        slope = max(abs(s - sWas) / max(dt, 0.004), 0.45 * slope);
        sWas = s;
        dt = clamp((0.033 + 0.26 * abs(s + 0.03)) / max(slope, 0.7), 0.007 + 0.0042 * t, 0.17);
        // Longer ones as the looks run out, so that a ray that skims along the dust still gets somewhere.
        dt *= 0.95 + 0.10 * own + 1.2 * smoothstep(0.35, 1.0, float(i) / float(most)) + 0.7 * smoothstep(0.9, 2.6, t);
        t += dt;
        q = p = ro + rd * t;
    }
    col += clear_ * mix(mix(ink(0.50), ink(0.80), 0.5 + 0.5 * rd.y) * 0.13, eWas / max(sigWas, 0.5), sigWas / (sigWas + 1.0));
    col = max(col + (0.5 - cell) * dFdx(col), 0.0);
    t = solid;
    // The stars that hang before the wall: the hidden one, the young ones, and the dust of small ones on four spheres.
    float b0 = dot(gLamp - ro, rd), q0 = length(ro + rd * b0 - gLamp);
    float seen = mix(smoothstep(-0.05, 0.25, t - b0), 0.45 + 0.55 * smoothstep(1.0, 2.6, t), gBurst) * smoothstep(0.0, 0.3, b0);
    col += seen * mix(ink(0.46), vec3(1.0), 0.35) * ((0.010 + 0.035 * gBurst) / (q0 * q0 + 0.010 + 0.02 * gBurst)) * (0.8 + 1.4 * kick * pump);
    for (int i = 0; i < NB_STARS; i++) {
        vec3 at = gStar[i].xyz - ro;
        float b = dot(at, rd), q = length(at - rd * b);
        float on = smoothstep(0.05, 0.5, gStar[i].w) * smoothstep(-0.02, 0.10, t - b) * smoothstep(0.1, 0.4, b);
        col += mix(ink(0.60 + 0.07 * float(i + 1)), vec3(1.0), 0.4) * on * (0.0018 / (q * q + 0.0012)) * (0.35 + 1.4 * young[i]);
    }
    // The cluster in the far cavity.
    vec3 heartAt = mix(gStar[NB_STARS - 1].xyz, gLamp, gBurst) - ro;
    float heartB = dot(heartAt, rd);
    int cluster = dot(heartAt, heartAt) - heartB * heartB < 0.30 + 1.4 * gBurst ? 8 : 0;
    for (int i = 0; i < cluster; i++) {
        float fi = float(i), a = 2.4 * fi;
        vec3 at = mix(gStar[NB_STARS - 1].xyz + 0.10 * sqrt(fi + 0.3) * (cos(a) * rt + sin(a) * up + 0.8 * sin(3.7 * fi) * fw), gLamp + 0.30 * sqrt(fi + 0.3) * vec3(cos(a), 0.55 * sin(a), -0.6 * sin(3.7 * fi)), gBurst) - ro;
        float b = dot(at, rd), q = length(at - rd * b);
        col += (1.0 + 7.0 * gBurst) * mix(ink(0.40 + 0.09 * fi), vec3(1.0), 0.55) * mix(smoothstep(-0.15, 0.15, t - b), 0.6, gBurst) * (0.00035 + 0.0004 * fract(fi * 0.618)) / (q * q + 0.00025) * (0.5 + 0.9 * hat);
    }
    float grains = 0.5 * abs(2.0 * gBurst - 1.0);
    for (int k = 0; k < 3; k++) {
        float R = gHollow * (0.28 + 0.22 * float(k)), many = 9.0 + 3.0 * float(k), tt, wide;
        vec2 g = vec2(0.0);
        if (gBurst < 0.5) {
            float bo = dot(-ro, rd), h = bo * bo - dot(ro, ro) + R * R;
            tt = bo + sqrt(max(h, 0.0));
            if (h < 0.0 || tt < 0.08 || tt > t) continue;
            vec3 n = (ro + rd * tt) / R;
            g = n.xz / (1.0 + abs(n.y)) * many + (n.y > 0.0 ? 40.0 : 0.0);
            wide = 1.4 * R / many;
        } else {
            // Down the jet they stand on pipes round the axis, and stream by.
            R *= 0.45;
            tt = R / max(length(rd.xy), 1e-3);
            if (tt > t) continue;
            g = vec2(atan(rd.y, rd.x) * 11.0 / NB_TAU + 5.5, (ro.z + rd.z * tt + gRun) * 1.6);
            wide = NB_TAU * R / 11.0;
        }
        g += 7.0 * float(k);
        vec2 id = floor(g), at = g - id;
        vec3 rn = fract(sin(vec3(dot(id, vec2(127.1, 311.7)), dot(id, vec2(269.5, 183.3)), dot(id, vec2(419.2, 371.9)))) * 43758.5453);
        at = (at - 0.25 - 0.5 * rn.xy) * wide;
        float away = length(at), sz = 0.0014 + 0.55 * px * tt;
        col += grains * mix(ink(rn.x), vec3(1.0), 0.5) * exp(-away * away / (sz * sz)) * rn.z * rn.z * rn.z * (0.5 + 1.2 * hat * rn.x) * 0.026 / sz * exp(-0.2 * tt) * 0.8;
    }

    col *= 0.6 + 0.4 * clamp(uIntensity, 0.0, 2.0);
    col = max(col, 0.0) * (1.30 + 0.45 * gBurst);
    // Darks go down, lights come up.
    float lum = dot(col, vec3(0.3, 0.5, 0.2));
    col *= mix(1.0, (lum + 0.02) / (lum + 0.16), 0.75);
    col = col / (1.0 + 0.60 * max(col.r, max(col.g, col.b)));
    fragColor = vec4(grade(col * 1.2), 1.0);
}

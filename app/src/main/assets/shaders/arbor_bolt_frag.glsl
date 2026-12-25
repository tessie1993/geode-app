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

// Arbor Bolt: a tree of lightning standing in a block of glass.
//
// Fractal family: Lichtenberg figures. A discharge goes out from a point; every channel parts in two, those in two again,
// closer and finer toward the rim, and every channel is feathered with sparks of its own. Here the tree is written in
// circles round its foot: in each ring there are twice as many channels as in the one inside it, and a channel finds its
// parent by halving its number, so a point need look only at its own ring, however many thousand channels there are.
//
// THE BLOCK is cut from slabs, and goes from cube to eight-sided crystal and back. Three sheets cross on its axis, each
// with a tree in it, and light goes in by a face, is bent, and is thrown back by the far face to pass the trees again.
// THE HALL: the same discharge spreads from the foot of the block over a wet floor, and another over the vault.
//
// ---- audio ------------------------------------------------------------------
//
//   kick         a new discharge: white at the front that runs out from the foot to the last twig, cooling behind it
//   bass         the charge that keeps the great channels glowing, and how thick they are
//   snare        the channels jump aside, and swing back
//   mids         spread the forks
//   spectrum     every ring of the tree its own band, lows at the foot and highs in the twigs
//   notes        light the faces of the block
//   hats         sparks along the feathers and the edges of the glass
//   build        a stage to every bar: the trees climb, we come nearer
//   drop         we go in through the glass, and hang among mirrors with trees on every side
//   section      how the block is cut, the colours
//
// ---- controls ---------------------------------------------------------------
//
//   PULSE    Charge       how hard kick, bass and snare strike
//   TEXTURE  Feathers     bare channels .. channels feathered with sparks
//   FLOW     Wander       straight channels .. crooked ones that wander
//   TONE     Heat         the colours
//   BUILD    Branches     a few short arms .. a great thicket
//   SPACE    Block        a small block in a great hall .. one that fills the view
//
// Speed runs the clocks. Morph cuts the block, Warp and Turbulence make the channels crooked, Detail how often the light
// is thrown back in the glass. Written from scratch.

#define AB_TAU 6.2831853
#define AB_SEG 4
#define AB_INKS 16

vec3 gInk[AB_INKS];
float gT;
float gCut;              // cube 0 .. eight-sided 1
float gSize;
float gJump;
float gCrook;
float gFork;
float gArms;             // how many channels leave the foot
float gFeather;
float gRingW;            // how many doublings a ring is wide: the fewer, the thicker the tree grows
float gFront, gFrontOn;  // where the discharge has got to
float gCharge;
float gHat;
float gReach;            // how far out a tree has grown

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 16.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0), c = max(1.0 - abs(x - 8.0 - k), 0.0), d = max(1.0 - abs(x - 12.0 - k), 0.0);
    a.x += max(x - 15.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c + mat4x3(gInk[12], gInk[13], gInk[14], gInk[15]) * d;
}

float hash1(float n) { return fract(sin(n * 12.9898) * 43758.5453); }

/** Where channel k of ring l leaves its ring, as a share of the circle: a place of its own, never at rest. */
float node(float k, float l, float many, float seed) {
    k = mod(k, many);
    float h = hash1(k + 57.0 * l + seed);
    return (0.62 + 0.10 * gFork) * (h - 0.5) + 0.16 * sin(AB_TAU * h * 3.0 + 0.5 * gT) + gJump * (fract(h * 7.31) - 0.5);
}

/** The light of a tree at q round its foot; px a pixel there. x the channels, y the feathers, z how hot, w which ring. */
vec4 tree(vec2 q, float px, float seed) {
    // Crooked: the plane is shaken, more finely further out.
    float r = length(q) + 1e-4;
    vec2 z = q / r * log(r + 0.02) * 2.4;
    q += gCrook * r * (0.13 * sin(z.yx * 1.9 + seed + vec2(0.2, -0.17) * gT) + 0.03 * sin(z.yx * 5.9 + seed * 2.0 + vec2(-0.3, 0.2) * gT));
    r = length(q) + 1e-4;
    float a = fract(atan(q.x, q.y) / AB_TAU);
    float u = log2(r / 0.12) / gRingW;
    float l = max(floor(u), -1.0), v = clamp(u - l, 0.0, 1.0);
    float many = gArms * floor(exp2(l + 1.0) + 0.5);                  // channels that leave this ring
    float base = floor(a * many);
    float best = 1e3, own = 0.0, light = 0.0;
    float swell = exp2(0.30 * max(u, 0.0)) * (0.8 + 0.5 * gCharge) * min(gRingW * 1.25, 1.1);
    for (int i = -2; i <= 2; i++) {
        float k = base + float(i);
        float par = floor(k * 0.5);
        float to = (k + 0.5 + node(k, l + 1.0, many, seed)) / many;
        float from = l < 0.0 ? to : (par + 0.5 + node(par, l, many * 0.5, seed)) / (many * 0.5);
        // One of the two goes straight on, the other leaves it later.
        float late = mod(k, 2.0) < 0.5 ? 0.0 : 0.15 + 0.35 * hash1(par + seed);
        float s = clamp((v - late) / (1.0 - late), 0.0, 1.0);
        float mine = hash1(mod(k, many) + 57.0 * (l + 1.0) + seed);
        // It goes in jerks.
        float zig = abs(fract(v * 3.0 + mine * 5.0) - 0.5) + 0.5 * abs(fract(v * 7.0 + mine * 9.0) - 0.5) - 0.375;
        float at = mix(from, to, s) + 0.16 * gCrook * zig * v * (1.0 - v) * 4.0 / many;
        float slope = (to - from) * AB_TAU / (1.0 - late) / (gRingW * 0.693) * step(late, v);
        float d = abs(a - at) * AB_TAU * r / sqrt(1.0 + slope * slope);
        // How old a channel is: how many rings it has come straight through. Old ones are stout.
        float age = 0.0, kk = mod(k, many);
        for (int j = 0; j < 5; j++) { if (mod(kk, 2.0) > 0.5) break; age += 1.0; kk *= 0.5; }
        age = min(mix(max(age - 1.0, 0.0), age, v), 3.5);
        float thick = 0.0030 * (0.25 + age) * swell;
        float w = max(thick, 0.7 * px);
        float lit = thick * w / (d * d + w * w);
        light += (lit * lit + 0.09 * exp(-d / (7.0 * thick))) * (0.10 + 0.22 * age);
        if (d < best) { best = d; own = mine; }
    }
    float cut = smoothstep(gReach + 0.25, gReach - 0.25, r * (0.85 + 0.3 * own));
    // Feathers: sparks that leave the channel aslant, as in the figure on a charged plate.
    float gap = AB_TAU * r / many;
    float x = best / gap;
    float comb = u * 6.0 - x * 4.0 + 3.0 * own + 0.5 * sin(7.0 * x + 5.0 * own + gT * 0.4);
    float cw = clamp(1.7 * px * (6.0 / (r * gRingW * 0.693) + 5.0 / gap), 0.0, 1.0);   // how many combs a pixel holds
    // Where they are too fine to see one by one, a haze as bright as they are.
    float spark = smoothstep(0.30 + cw, 0.04, abs(fract(comb) - 0.5)) * (0.35 + 0.65 * fract(own * 5.7 + floor(comb) * 0.618));
    float feather = mix(spark, 0.08, smoothstep(0.25, 0.75, cw)) * exp(-3.2 * x);
    float behind = gFront - r;
    float hot = gFrontOn * (behind > 0.0 ? exp(-2.0 * behind) : exp(18.0 * behind));
    return vec4(min(light, 1.6) * cut, feather * cut, hot, u);
}

/** What colour that is: white where the front passes, then through the ramp as it cools. */
vec3 burn(vec4 b, float hue) {
    float band = sndSpectrum(clamp(0.06 + 0.075 * b.w, 0.0, 0.95));
    float heat = 0.32 + 0.35 * gCharge * exp(-0.22 * max(b.w, 0.0)) + 0.50 * band;
    vec3 cool = ink(hue + 0.030 * b.w);
    vec3 c = cool * b.x * heat * 1.5 + mix(cool, vec3(1.0, 0.95, 0.9), 0.35) * b.x * b.x * (0.10 + 0.35 * heat);
    c += mix(ink(hue + 0.10), vec3(1.0, 0.97, 0.92), 0.4) * b.x * b.z * 0.8;
    c += ink(hue + 0.14 + 0.03 * b.w) * b.y * gFeather * (0.35 + 0.35 * band + 0.7 * b.z + 0.35 * gHat);
    return c;
}

/** The slabs the block is cut from. Going in: the last face met; coming out: the first. */
vec2 block(vec3 o, vec3 d, out vec3 nIn, out vec3 nOut, out vec2 rim) {
    float a = -1e5, b = 1e5, a2 = -1e5, b2 = 1e5;
    nIn = vec3(0.0); nOut = vec3(0.0);
    float side = gSize * mix(1.0, 1.42, gCut), slant = gSize * mix(1.62, 0.92, gCut);
    for (int i = 0; i < 7; i++) {
        vec3 n = i == 0 ? vec3(1.0, 0.0, 0.0) : i == 1 ? vec3(0.0, 1.0, 0.0) : i == 2 ? vec3(0.0, 0.0, 1.0)
               : 0.57735 * vec3(i == 4 || i == 6 ? -1.0 : 1.0, 1.0, i > 4 ? -1.0 : 1.0);
        float w = i < 3 ? side * (i == 1 ? 1.12 : 1.0) : slant;
        float k = dot(d, n), m = dot(o, n);
        k = abs(k) < 1e-5 ? 1e-5 : k;
        float t0 = (-w * sign(k) - m) / k, t1 = (w * sign(k) - m) / k;
        if (t0 > a) { a2 = a; a = t0; nIn = -n * sign(k); } else a2 = max(a2, t0);
        if (t1 < b) { b2 = b; b = t1; nOut = n * sign(k); } else b2 = min(b2, t1);
    }
    rim = vec2(a - a2, b2 - b);
    return vec2(a, b);
}

/** The air of the hall and what the glass mirrors: one flowing field, warp fed by warp. */
vec3 air(vec3 d) {
    vec3 w = d * 1.8;
    for (int i = 0; i < 3; i++) w += (0.42 + 0.35 * uKnob[2]) * sin(w.yzx * 1.6 + vec3(0.0, 2.1, 4.2) + vec3(0.21, -0.17, 0.13) * gT * (1.0 + 0.5 * float(i)));
    float v = 0.85 * (w.x + 0.7 * w.y);
    float e = abs(fract(v) - 0.5) * 2.0;
    vec3 c = ink(0.55 + 0.05 * sin(2.4 * floor(v)) + 0.03 * w.z) * (0.03 + 0.30 * (1.0 - e) * (1.0 - e));
    return c + ink(0.66 + 0.06 * sin(1.7 * floor(v))) * 0.34 * smoothstep(0.84, 0.99, e);
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    float live = 1.0 - neonQuiet();
    float pulse = k0 < 0.5 ? 2.0 * k0 : 1.0 + 2.4 * (k0 - 0.5);
    float kick = min(neonKick(), 1.0) * live;
    float snare = min(sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)), 1.0) * live;
    gHat = max(neonSparkle(), 0.6 * clamp(sndLevel(SND_TREBLE_ATT), 0.0, 1.0) - 0.2) * live;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2) * live;
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2) * live;
    float climb = SND_CLIMB, held = SND_IN_BUILD, open_ = SND_IN_DROP;
    float phase = clamp(SND_BAR_PHASE, 0.0, 1.0);
    float swing = SND_BAR_COUNT + phase;

    gT = 0.8 * uSoundTimeSped.x + 0.6 * uSoundTimeSped.y;
    float tone = 0.8 * (k3 - 0.5) + 0.012 * gT + 0.21 * SND_SECTION_GLIDE + 0.05 * climb + 0.32 * open_;
    for (int i = 0; i < AB_INKS; i++) {
        float t = float(i) / float(AB_INKS) + tone;
        vec3 c = 0.5 + 0.5 * cos(AB_TAU * (vec3(0.62, 0.95, 0.22) + t));
        gInk[i] = neonPal(mix(c, c * c * 1.35, 0.6), t);
    }

    gCut = 0.5 + 0.5 * sin(0.23 * gT + 1.1 * SND_SECTION_GLIDE + 3.0 * neonForm() + 0.7 * climb);
    gCrook = 0.25 + 1.5 * k2 * k2 + 0.8 * neonChaos() + 0.8 * neonFlow();
    gJump = 0.07 * snare * pulse;
    gFork = clamp(1.0 + 1.2 * (mids - 0.4), 0.0, 2.0);
    gArms = 5.0;
    gFeather = 2.0 * k1 * (1.0 + clamp(uFractal, 0.0, 1.0));
    gFront = 3.4 * (1.0 - kick);
    gFrontOn = pulse * smoothstep(0.02, 0.35, kick);
    gCharge = bass * min(pulse, 1.6);
    float grown = mix(1.9, 0.7 + 0.45 * min(climb, 4.0), held);
    gReach = mix(grown, 3.0, open_) * mix(0.75, 1.3, k4);
    gRingW = mix(1.10, 0.62, k4);

    // The block. In the drop it grows until we are inside; as its face goes by us it is as thin as air.
    float grow = open_ * open_ * (3.0 - 2.0 * open_);
    gSize = mix(1.0, 3.0, grow) * exp2(0.9 * (k5 - 0.5)) * (1.0 + 0.15 * uFrontLayer);

    float narrow = clamp(uSceneView.x, 0.4, 1.0);
    float yaw = 0.21 * gT + 0.35 * climb * held + 0.3 * clamp(uCamPos.x, -1.5, 1.5);
    float el = mix(0.16 + 0.20 * sin(0.29 * gT + 0.5), 0.05 + 0.09 * climb, held);
    el = mix(el, 0.35 * sin(0.7 * swing), open_);
    float dist = mix(3.9 + 0.7 * sin(0.21 * gT + 1.0), 4.3 - 0.35 * min(climb, 5.0), held);
    dist = mix(dist, 1.7 + 0.35 * sin(0.8 * swing), grow) * mix(1.25, 1.0, smoothstep(0.45, 1.0, narrow)) * (1.0 - 0.2 * uCamDolly);
    vec3 ta = vec3(0.0, 0.05 * sin(0.3 * gT) - 0.25 * (1.0 - open_), 0.0);
    vec3 ro = ta + dist * vec3(cos(el) * sin(yaw), sin(el), cos(el) * cos(yaw));
    float bed = -1.25 - 2.6 * grow;
    ro.y = max(ro.y, bed + 0.25);
    vec3 fw = normalize(ta - ro);
    float roll = 0.10 * sin(0.17 * gT) + 0.4 * open_ * sin(0.45 * swing);
    vec3 rt = normalize(cross(vec3(sin(roll), cos(roll), 0.0), fw));
    vec3 up = cross(fw, rt);
    float foc = uCamFocal * mix(0.95, 0.68, open_);
    vec3 rd = normalize(mat3(rt, up, fw) * (uCamBasis * vec3(uv, foc)));
    float px1 = 2.0 / (uResolution.y * max(foc, 0.2));

    vec3 col = vec3(0.0), see = vec3(1.0);
    vec3 nI, nO;
    vec2 rim;
    vec2 hit = block(ro, rd, nI, nO, rim);
    float in0 = max(max(hit.x, -hit.y), 0.0);
    bool inside = hit.x < 0.0 && hit.y > 0.0;
    bool meets = hit.y > max(hit.x, 0.0);
    float edgeW = 0.012 + px1 * 3.0;
    float thin = smoothstep(0.0, 0.9, abs(hit.x));       // glass close to the eye is as thin as air
    vec3 o = ro, d = rd;
    float gone = 0.0;
    float foot = -0.92 * gSize * (1.0 - open_);
    if (meets && !inside) {
        vec3 P = ro + rd * hit.x;
        float ndv = clamp(-dot(rd, nI), 0.0, 1.0);
        float fr = (0.05 + 0.95 * pow(1.0 - ndv, 5.0)) * thin;
        float note = sndChroma(mod(floor(dot(nI, vec3(3.0, 5.0, 7.0)) * 2.0 + 24.0), 12.0));
        note *= note * live;
        col += air(reflect(rd, nI)) * fr * 1.5 + ink(0.30 + 0.1 * dot(nI, vec3(1.0, 2.0, 3.0))) * (0.02 + 0.10 * note) * thin;
        float line_ = smoothstep(edgeW, 0.0, rim.x * ndv);
        col += mix(ink(0.12), vec3(1.0), 0.35) * line_ * (0.35 + 0.8 * gHat) * thin;
        see *= 1.0 - fr;
        d = refract(rd, nI, 1.0 / mix(1.0, 1.42, thin));
        o = P + d * 0.002;
        gone = hit.x;
    }
    // Along the ray: through the sheets in the glass, thrown back by its faces, and at last out to floor or vault.
    int most = meets ? int(clamp(uSteps / 26.0, 2.0, float(AB_SEG))) : 1;
    bool glass = meets;
    float turnA = 0.11 * gT, spin = 0.0;
    for (int s = min(int(uSpawn), 0); s < AB_SEG; s++) {
        bool last = s >= most - 1 || !glass;
        float end = 1e5;
        vec3 nA = vec3(0.0), nB = vec3(0.0);
        vec2 rm = vec2(1.0);
        if (!last) end = max(block(o, d, nA, nB, rm).y, 0.0);
        for (int j = 0; j < 3; j++) {
            vec2 q;
            float t, seed, fade = 1.0, hue, scale = 1.0;
            vec3 n = vec3(0.0, 1.0, 0.0);
            if (last) {
                // Floor and vault.
                if (j > 0) break;
                float h = d.y < 0.0 ? bed : 3.6 + 1.5 * grow + 0.6 * uBackLayer;
                if (abs(d.y) < 1e-3) d.y = d.y < 0.0 ? -1e-3 : 1e-3;
                t = (h - o.y) / d.y;
                if (t < 0.0) break;
                q = (o + d * t).xz;
                scale = d.y < 0.0 ? 1.6 : 2.6;
                seed = d.y < 0.0 ? 11.0 : 29.0;
                hue = d.y < 0.0 ? 0.42 : 0.62;
                fade = 1.0 / (1.0 + 0.012 * t * t);
            } else {
                float a = turnA + float(j) * 1.0471976;
                n = vec3(cos(a), 0.0, sin(a));
                float k = dot(d, n);
                t = -dot(o, n) / (abs(k) < 1e-4 ? 1e-4 : k);
                if (t < 0.0 || t > end) continue;
                vec3 P = o + d * t;
                q = vec2(P.x * n.z - P.z * n.x, P.y - foot);
                scale = mix(1.0, 1.2, grow) * gSize / mix(1.0, 1.8, grow);
                seed = 3.0 + 5.0 * float(j);
                hue = 0.02 + 0.13 * float(j);
                fade = smoothstep(0.02, 0.35, t + (s > 0 ? 1.0 : gone));
            }
            float px = px1 * (gone + t) / sqrt(max(abs(dot(d, n)), 0.05)) / scale;
            vec4 b = tree(q / scale, px, seed);
            vec3 c = burn(b, hue);
            if (last) {
                // Wet stone under it, cloud over it, lit by it.
                vec3 flow = air(vec3(q.x, d.y < 0.0 ? 0.0 : 3.0, q.y) * 0.45);
                float r = length(q);
                vec3 lit = ink(0.08) * (0.10 + 0.4 * gCharge + 0.4 * gFrontOn * exp(-0.8 * abs(gFront - r / scale))) / (0.6 + 0.35 * r * r);
                c = c * (d.y < 0.0 ? 1.0 : 0.9) + flow * (0.8 + 2.0 * lit) + lit * 0.35;
                c = mix(ink(0.56) * 0.10 + air(d) * 0.55, c, fade);
                fade = 1.0;
            }
            col += see * c * fade;
        }
        if (last) break;
        // The far face: some goes out, most is thrown back.
        vec3 P = o + d * end;
        float line_ = smoothstep(edgeW * 1.5, 0.0, rm.y * max(dot(d, nB), 0.0));
        col += see * mix(ink(0.16), vec3(1.0), 0.25) * line_ * (0.22 + 0.6 * gHat);
        col += see * air(refract(d, -nB, 1.0) + 0.3 * nB) * 0.20;
        see *= mix(vec3(0.55), ink(0.35 + 0.08 * float(s)), 0.45) * 0.80;
        gone += end;
        if (s == most - 2) { o = P + d * 0.01; }
        else { d = reflect(d, nB); o = P + d * 0.002; }
    }
    // The foot, where it all starts.
    vec3 f = vec3(0.0, foot, 0.0) - ro;
    float fd = length(cross(rd, f));
    col += mix(ink(0.06), vec3(1.0, 0.95, 0.9), 0.5) * (0.006 + 0.016 * gCharge + 0.016 * gFrontOn * kick) / (0.02 + fd * fd * 1.6) * step(0.0, dot(rd, f));
    col *= mix(1.0, neonGlow(), 0.7);
    fragColor = vec4(neonFinish(col, 1.35), 1.0);
}

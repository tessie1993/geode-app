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
//#include lib_petal

// Petal Drift: petals ride a whirl out of the depth in rows, coral and turquoise, and close into stars.
//
// Family: Thom's elementary catastrophes, the shapes on which a balance tips over: the cusp and the umbilic.
//
// Five petals stand in every ring of the whirl, each ring a size larger than the last and turned a little on, so the eye
// can follow one row from a speck in the depth to a petal as large as the picture. Every petal is a sheet swept out by
// straight lines, and its tip rolls over as a cusp unfolds. In its skin a fan of veins runs out from the foot, and
// between the veins lie rows of smaller petals, with smaller ones in them. Thousands more ride the same whirl in the
// distance. At the drop the sheets become umbilics, stars drawn by a wheel that rolls within a wheel: the first set of
// rows closes into one great star flower with stars within it, the second into five smaller ones round it. Their skin,
// like the sky, is light through rippled water, dyed another colour where the picture is folded over.
//
// ---- audio ------------------------------------------------------------------
//
//   bass       opens the petals and lights the depth of the whirl
//   kick       a gust that runs along the rows from the depth to us; every petal it passes curls up and opens again
//   snare      lays the petals down along the flow
//   mids       the flutter of the petals and the lines of the sky
//   notes      lie side by side along every petal and light their strip
//   pitch      the height of the sun
//   hats       the hems
//   bars       blow the petals one place on
//   build      a second set of rows comes out between the first, the whirl is wound tighter, the tips roll over
//   drop       the star flowers, with a lamp in the heart of the great one
//   section    other corals, another tilt
//
// ---- the six knobs ----------------------------------------------------------
//
//   PULSE    Gust         how far bass, kick, snare and mids bend the petals
//   TEXTURE  Skin         plain silk .. veins, and petals within petals
//   FLOW     Whirl        rows wound to the left .. to the right
//   TONE     Season       turns all the hues
//   BUILD    Rows         one loose set of rows .. two, closely set
//   SPACE    Nearness     the whole whirl .. in among the petals
//
// Morph closes the stars, Formula lays the petals down along the flow, Warp and Turbulence stir the flutter, Spawn brings
// the second rows, Fractal puts another size of petal in the skin, the layers size the petals and the sky.
//
// How it is drawn: no marching. A sheet swept out by lines is met by a ray where one function of one number is nothing,
// and that is searched along the sheet. Written from scratch.

#define DR_KEEP 8
#define DR_SHEETS 17
#define DR_SAMPLES 22

// three rings of inks, each a mean and one turn of cosine and sine: a petal's face, its back, the sky
vec3 gInk[9];
float gTime;
// one petal: how much of it is already a star, its curl, how far its tip rolls over, its phase, size, place and frame
float gStar;
float gCurl;
float gRoll;
float gSwing;
float gWring;
float gPhase;
float gFlutter;
float gLean;       // how far the petals lie down along the flow
float gBeta;       // how far they stand up
float gWind;       // how tightly the rows are wound
float gRows;       // how far the second set of rows has come out
float gTurn;
float gGustAt;     // where along the rows the kick is, and how strong
float gGust;
float gSize;
vec3 gPlace;
mat3 gFrame;
// the ring the petal stands in (drRing): its phase, its way round, the star's own turn, the ring's size and its petals',
// which set of rows it is, the cosine and sine of how far its petals lie down (xy) and stand up (zw)
float gRingPhase;
float gRingRow;
float gRingRoll;
float gRingSize;
float gRingFull;
float gRingOdd;
vec4 gRingSlant;
// what is kept along the ray, nearest first: distance, along the line, t, which sheet
vec4 gHit[DR_KEEP];
float gCov[DR_KEEP];

/** The ink at t of a petal's face (ring 0), its back (6) or the sky (12). */
vec3 drInk(float t, int ring) {
    float c = cos(PETAL_TAU * t), s = sin(PETAL_TAU * t);
    return max(ring == 0 ? gInk[0] + c * gInk[1] + s * gInk[2] : ring == 6 ? gInk[3] + c * gInk[4] + s * gInk[5] : gInk[6] + c * gInk[7] + s * gInk[8], 0.0);
}

/** The ink of a petal's face or back; at the drop every other star is dyed the other way round. */
vec3 drDye(float t, int ring, float swap) { return mix(drInk(t, ring), drInk(t, 6 - ring), swap); }

/** Line t of the sheet, from the foot of the petal (-1) to its tip (1): every point of it is a + s * b. */
void drLine(float t, out vec3 a, out vec3 b) {
    a = vec3(0.0); b = vec3(0.0);
    if (gStar < 1.0) {
        // cupped at the foot, and rolled back at the tip until it turns over: the unfolding of a cusp, u - r u^4
        float u = 0.5 + 0.5 * t, u2 = u * u;
        float w = 4.0 * u - 1.6 * gTime + gPhase;
        a += (1.0 - gStar) * vec3(0.22 * u2 * gLean, 1.35 * (u - 0.42 * gRoll * u2 * u2), gCurl * u2 - 0.95 * gRoll * u2 * u2 + 0.05 * gFlutter * u * sin(w));
        b += (1.0 - gStar) * vec3(1.0, -0.25 * gLean * u, gSwing * u + 0.10 * gFlutter * u * cos(w));
    }
    if (gStar > 0.0) {
        // the umbilic's star: a point on a small wheel that rolls inside a large one, its lines wrung to a corolla
        float q = 3.14159265 * t;
        vec2 h = 4.0 * vec2(cos(q), sin(q)) + vec2(cos(4.0 * q), -sin(4.0 * q));
        float q2 = q + gWring;
        vec2 h2 = 4.0 * vec2(cos(q2), sin(q2)) + vec2(cos(4.0 * q2), -sin(4.0 * q2));
        a += gStar * vec3(0.0, h / 5.0);
        b += gStar * vec3(1.0, -0.15 * h2);
    }
}

/**
 * Ring l, all that its five petals share. The rings stand on one whirl, tiny in the depth, large near us, each turned a
 * little on from the last, so that the petals follow one another in rows along the flow. Returns how much of it is there.
 * Worked out once a ring; drPetal then sets each petal in it.
 */
float drRing(int l, float wind, float drop) {
    const float FIFTH = PETAL_TAU / 5.0;
    float x = (float(l) + fract(wind)) / float(DR_SHEETS);        // 0 far away .. 1 upon us
    float id = float(l) - floor(wind);
    float odd = mod(id, 2.0);
    gRingOdd = odd;
    gRingPhase = 1.7 * mod(id, 40.0);
    gStar = drop;
    // the kick runs along the rows from the depth to us, and every petal it passes curls up and opens again
    float g = (x - gGustAt) * 4.5;
    g = gGust * exp(-g * g);
    float rock = sin(0.31 * gTime + 0.8 * id);
    gCurl = 0.55 + 0.08 * rock + 0.9 * g;
    gRoll = clamp(0.50 + 0.12 * rock + 0.25 * gRows - 0.8 * g, 0.0, 1.1);
    gSwing = 0.20 * sin(0.27 * gTime + 0.8 * id) + 0.10 * gLean;
    // the way round: along the row while the whirl goes, by the star's own fifth at the drop
    float row = FIFTH * (fract(0.125 * id + 0.5 * odd + 0.5) - 0.5) + gWind * x;
    gRingRow = row * (1.0 - drop);
    gRingRoll = 0.5 * FIFTH * (fract(0.25 * id + 0.5) - 0.5) * drop;
    gWring = 0.35 * sin(0.19 * gTime + 0.5 * id);
    float size = mix(0.115 * exp(2.75 * x), 0.13 * exp(3.4 * x), drop);
    size *= mix(mix(1.0, gRows, odd), 1.0, drop);
    gRingSize = size;
    float beta = gBeta + 0.10 * rock + 0.35 * g;
    gRingSlant = vec4(cos(gLean), sin(gLean), cos(beta), sin(beta));
    gRingFull = size * mix(0.95, 1.0, drop) * (1.0 + 0.3 * clamp(uFrontLayer, -1.0, 1.0));
    // at the drop the second set of rows goes to the five small star flowers that stand round the great one
    if (odd > 0.5) gRingFull = mix(gRingFull, 0.028 * exp(2.0 * x), drop);
    return smoothstep(0.0, 0.10, x) * smoothstep(1.0, 0.90, x);
}

/** Petal k (of five) of the ring drRing was last asked for: its phase, size, place and frame. */
void drPetal(float k, float drop) {
    gPhase = gRingPhase + 2.4 * k;
    float at = gTurn + PETAL_TAU / 5.0 * k + gRingRow;
    float roll = at + gRingRoll;
    vec2 o = vec2(cos(at), sin(at)), e = vec2(cos(roll), sin(roll)), tang = vec2(-e.y, e.x);
    vec2 out_ = gRingSlant.x * e + gRingSlant.y * tang;
    vec3 y = vec3(gRingSlant.z * out_, -gRingSlant.w);
    vec3 n = vec3(-gRingSlant.w * out_, -gRingSlant.z);
    vec3 ax = normalize(mix(cross(y, n), vec3(0.0, 0.0, 1.0), drop));
    y = mix(y, vec3(e, 0.0), drop);
    y = normalize(y - ax * dot(ax, y));
    gFrame = mat3(ax, y, cross(ax, y));
    gPlace = mix(vec3(0.42 * gRingSize * o, 2.9 - 0.42 * gRingSize), vec3(0.0, 0.0, 2.7), drop);
    gSize = gRingFull;
    if (gRingOdd > 0.5) {
        gPlace = mix(gPlace, vec3(0.88 * o, 1.55), drop);
    } else if (k > 0.5) {
        // one petal of each ring of the first set opens into the great star; the other four fold away into its heart
        gSize *= 1.0 - smoothstep(0.0, 0.6, drop);
    }
}

/** Where the petal ends: how far a point is from the nearest hem. */
float drRoom(float s, float t) {
    float room = 0.0;
    if (gStar < 1.0) {
        // narrow at the foot, round at the tip; the distance is measured square to the hem, so the rim is even
        float u = clamp(0.5 + 0.5 * t, 0.001, 0.999), u3 = u * u * u;
        float q = u * (1.0 - u3 * u), wide = 0.53 * sqrt(q);
        float slope = 0.265 * (1.0 - 5.0 * u3 * u) / sqrt(q) / 1.35;
        room = (1.0 - gStar) * (wide - abs(s)) / sqrt(1.0 + slope * slope);
    }
    if (gStar > 0.0) {
        float q = 15.70796 * t;
        room += gStar * min(0.55 + 0.34 * cos(q) + 0.05 * cos(3.0 * q) + s, 1.25 - s);
    }
    return room;
}

/** The ray meets line t where this is nothing. */
float drMiss(float t, vec3 ro, vec3 rd) {
    vec3 a, b;
    drLine(t, a, b);
    return dot(rd, cross(b, a - ro));
}

void drKeep(float t, vec3 ro, vec3 rd, float px, float seen, float who) {
    vec3 a, b;
    drLine(t, a, b);
    vec3 w = a - ro, n = cross(rd, b);
    float nn = max(dot(n, n), 1e-9);
    float far = dot(cross(w, b), n) / nn * gSize;
    float s = dot(cross(w, rd), n) / nn;
    float room = drRoom(s, t);
    if (far < 0.12 || room < 0.0) return;
    vec4 h = vec4(far, s, t, who);
    float cov = seen * smoothstep(0.0, 1.5, room * gSize / (px * far));
    for (int j = 0; j < DR_KEEP; j++) {
        if (h.x < gHit[j].x) {
            vec4 g = gHit[j]; float c = gCov[j];
            gHit[j] = h; gCov[j] = cov;
            h = g; cov = c;
        }
    }
}

/**
 * Light through rippled water: where the ripple bends it so hard that rays cross, the picture is folded over and bright
 * lines stand. x: how far from a fold (0 on it, below 0 where it is turned over), y: how steep, z: the ripple itself.
 */
vec3 drFolds(vec2 q, float px, float deep) {
    float xx = 0.0, yy = 0.0, xy = 0.0, s = 1.0, z = 0.0, grad = 0.0;
    vec2 k = vec2(1.0, 0.0);
    for (int i = 0; i < 6; i++) {
        float keep = smoothstep(0.35, 0.10, px * s);
        if (keep <= 0.0) break;
        float w = dot(q, k) * s + 0.4 * gTime * (0.6 + 0.2 * float(i)) + 1.9 * float(i);
        float v = dot(q, vec2(-k.y, k.x)) * s * 1.13 + 2.3 * float(i) + z;
        float c1 = sin(w) * keep * deep, c2 = sin(v) * keep * deep;
        xx += c1 * k.x * k.x + c2 * k.y * k.y;
        yy += c1 * k.y * k.y + c2 * k.x * k.x;
        xy += (c1 - c2) * k.x * k.y;
        z += 0.5 * (c1 + c2) / (1.0 + float(i));
        grad = max(grad, s * keep);
        k = vec2(0.36 * k.x - 0.933 * k.y, 0.933 * k.x + 0.36 * k.y);
        s *= 1.75;
        deep *= 0.88;
    }
    float det = (1.0 + xx) * (1.0 + yy) - xy * xy;
    return vec3(det, px * grad * 1.6, z);
}

float drHash(vec2 p) { return fract(sin(dot(p, vec2(12.71, 31.17))) * 4375.85); }

/** The rest of the whirl, too far off to be more than leaves of colour: n of them to a turn, in rows along the flow. */
vec4 drFlock(vec2 z, float n, float wind, float px) {
    float l = 0.5 * log(max(dot(z, z), 1e-8));
    vec2 q = vec2(l * n / PETAL_TAU - wind, petalAtan(z) * n / PETAL_TAU - 0.16 * n / PETAL_TAU * gTime);
    // sheared so that one step out is a step along the row as well
    q.y -= gWind * 0.4 * l * n / PETAL_TAU;
    float row = floor(q.x), col = mod(floor(q.y), n);
    float h = drHash(vec2(mod(row, 64.0), col));
    vec2 c = fract(q) - 0.5;
    float a = 0.25 + 0.5 * gLean + 0.25 * sin(1.1 * gTime - 0.7 * row);
    c = vec2(cos(a) * c.x + sin(a) * c.y, cos(a) * c.y - sin(a) * c.x) / 0.46;
    float foot = px * n / PETAL_TAU / (0.46 * exp(l));
    float u = clamp(0.5 + 0.5 * c.x, 0.001, 0.999);
    float wide = 0.62 * sqrt(u * (1.0 - u * u * u * u));
    float room = min(wide - abs(c.y), 1.0 - abs(c.x));
    float rib = c.y / wide;
    float vein = 0.7 + 0.3 * cos(14.0 * rib);
    vec3 ink = drInk(0.25 * u + 0.2 * h, int(mod(col + row, 2.0)) * 6) * (0.25 + 0.75 * u) * mix(1.0, vein, smoothstep(0.3, 0.1, foot)) * (0.75 + 0.25 * rib);
    ink += 0.30 * smoothstep(0.10 + foot, 0.03, room) * smoothstep(0.35, 0.1, foot);
    return vec4(ink, smoothstep(0.0, 0.04 + foot, room) * smoothstep(0.9, 0.25, foot));
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    float live = 1.0 - neonQuiet();
    float kick = min(neonKick(), 1.0) * live;
    float snare = min(sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)), 1.0) * live;
    float hat = min(neonSparkle(), 1.0) * live;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2);
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2);
    vec3 clock = uSoundTimeSped;
    float into = smoothstep(0.0, 1.0, clamp(SND_BAR_PHASE, 0.0, 1.0));
    float bars = mod(SND_BAR_COUNT, 600.0) + into;
    float falls = clamp(SND_IN_DROP + neonForm(), 0.0, 1.0);
    float drop = smoothstep(0.0, 0.55, falls);      // the stars close quickly, the whirl runs on after them
    float climb = 1.0 - exp(-0.35 * SND_CLIMB);
    float sect = SND_SECTION_GLIDE;
    gTime = clock.x + 0.5 * clock.y;

    float tone = 0.8 * (k3 - 0.5) + 0.03 * climb + 0.002 * clock.y;
    for (int i = 0; i < 9; i++) gInk[i] = vec3(0.0);
    for (int i = 0; i < 18; i++) {
        float x = PETAL_TAU * float(i) / 6.0;
        float hue = tone + (i < 6 ? 0.842 + 0.02 * sect + 0.038 * sin(x) : i < 12 ? 0.486 - 0.01 * sect + 0.036 * sin(x) : 0.24 - 0.08 * sect + 0.08 * sin(x));
        vec3 c = 0.5 + 0.5 * cos(PETAL_TAU * (vec3(0.0, 0.34, 0.63) + hue));
        c = neonPal(mix(c, c * c * 1.3, 0.75), 0.16 * hue) / 6.0;
        int k = i / 6 * 3;
        gInk[k] += c; gInk[k + 1] += 2.0 * cos(x) * c; gInk[k + 2] += 2.0 * sin(x) * c;
    }

    // the eye stands in the wind and leans with it
    vec2 lean = vec2(0.42 * sin(0.21 * gTime + 0.5), 0.26 * sin(0.27 * gTime + 2.0) + 0.24 * climb) * (1.0 - 0.45 * falls);
    vec3 ro = vec3(0.0, 0.0, 2.7) - 2.7 * normalize(vec3(lean, 1.0));
    ro.z -= 1.4 * (0.5 - k5) * 1.5 - 0.6 * uCamDolly;
    vec3 fw = normalize(vec3(lean, 1.0));
    float bank = 0.35 * sin(0.17 * gTime) + 0.5 * sect;
    vec3 rt = normalize(cross(vec3(sin(bank), cos(bank), 0.0), fw));
    vec3 up = cross(fw, rt);
    float narrow = clamp(uSceneView.x, 0.45, 1.0);
    float focal = uCamFocal * mix(0.65, 1.0, narrow) * 0.85;
    vec3 rd = normalize(mat3(rt, up, fw) * (uCamBasis * vec3(uv, focal)));
    float px = 1.4 / (uResolution.y * max(focal, 0.2));

    for (int i = 0; i < DR_KEEP; i++) { gHit[i] = vec4(1e3); gCov[i] = 0.0; }
    float grown = clamp(climb * 1.2 + 1.2 * (k4 - 0.5) + clamp(uSpawn, 0.0, 1.0), 0.0, 1.0);
    gGustAt = 1.25 * (1.0 - sqrt(kick));
    gGust = 1.3 * k0 * smoothstep(0.0, 0.3, kick) * smoothstep(1.0, 0.85, kick);
    gFlutter = (0.6 + 1.2 * mids * k0 + 1.6 * neonFlow()) * (1.0 + neonChaos() * sin(2.3 * gTime));
    gRows = grown;
    gLean = 0.55 + 1.6 * (k2 - 0.5) + 0.30 * climb + 0.25 * k0 * snare + 0.4 * clamp(uFormula, 0.0, 1.0);
    gBeta = 0.55 - 0.45 * k0 * (bass - 0.5);
    gWind = 0.5 + 1.1 * climb + 3.0 * (k2 - 0.5);
    gTurn = 0.16 * gTime;
    float wind = 0.8 * bars + 0.10 * gTime + 2.0 * falls;
    int samples = drop > 0.0 ? int(clamp(uSteps * 0.22, 14.0, float(DR_SAMPLES))) : int(clamp(uSteps * 0.11, 7.0, 11.0));
    float step_ = 2.0 / float(samples - 1);

    for (int l = 0; l < DR_SHEETS; l++) {
        // the three petals of this ring that stand nearest to the ray
        float seen = drRing(l, wind, drop);
        drPetal(0.0, drop);
        if (seen < 0.01 || gSize < 0.01) continue;
        float deep = mix(gPlace.z - 0.33 * gSize * (1.0 - drop), gPlace.z, drop);
        vec2 on = (ro + rd * (deep - ro.z) / max(rd.z, 0.05)).xy;
        vec3 mid = gPlace + gFrame * vec3(0.05, 0.70, 0.0) * gSize;
        float whole = (petalAtan(on) - petalAtan(mix(mid.xy, vec2(cos(gTurn), sin(gTurn)), drop))) * 5.0 / PETAL_TAU;
        float first = floor(whole + 0.5);
        bool great = mod(float(l) - floor(wind), 2.0) < 0.5;
        for (int side = 0; side < 5; side++) {
            // 0, 1, -1, and while the stars are closing 2 and -2 as well
            if (side > (drop > 0.999 ? 0 : drop > 0.0 ? 4 : 2)) break;
            float k = first + float((side + 1) / 2) * (side % 2 == 1 ? 1.0 : -1.0);
            k = drop > 0.999 && great ? 0.0 : mod(k, 5.0);
            drPetal(k, drop);
            if (gSize < 0.01) continue;
            vec3 oc = gPlace - ro;
            {
                vec3 c = oc + gFrame * vec3(0.05, 0.66, 0.05) * gSize * (1.0 - drop);
                float al = dot(c, rd), ball = mix(1.0 + 0.3 * gGust, 2.15, min(3.0 * drop, 1.0)) * gSize;
                if (dot(c, c) - al * al > ball * ball || al < -ball) continue;
            }
            vec3 o = (-oc) * gFrame / gSize, d = rd * gFrame;
            float who = float(l) + 32.0 * k;
            float f0 = 0.0, f1 = 0.0;
            for (int i = 0; i < DR_SAMPLES; i++) {
                if (i >= samples) break;
                float t = -1.0 + step_ * float(i);
                float f = drMiss(t, o, d);
                // a crossing between two lines; or it came close and went away again, and perhaps the ray went in and out
                int ways = i > 0 && f * f1 < 0.0 ? 1 : 0;
                float m = t - step_, fm = f1;
                if (ways == 0 && i > 1 && f * f1 > 0.0 && f0 * f1 > 0.0 && abs(f1) <= abs(f) && abs(f1) < abs(f0)) {
                    m += 0.5 * step_ * (f0 - f) / (f0 - 2.0 * f1 + f);
                    fm = drMiss(m, o, d);
                    if (fm * f1 < 0.0) ways = 2;
                }
                for (int way = 0; way < ways; way++) {
                    float a = m, b = way == 0 ? t : t - 2.0 * step_, fa = fm, fb = way == 0 ? f : f0;
                    for (int j = 0; j < 4; j++) {
                        float q = mix(a, b, clamp(fa / (fa - fb), 0.04, 0.96));
                        float fq = drMiss(q, o, d);
                        if (fq * fa < 0.0) { b = q; fb = fq; fa *= j > 0 ? 0.6 : 1.0; } else { a = q; fa = fq; fb *= j > 0 ? 0.6 : 1.0; }
                    }
                    drKeep(mix(a, b, fa / (fa - fb)), o, d, px, seen, who);
                }
                f0 = f1; f1 = f;
            }
        }
    }

    float high = mix(0.4, clamp(SND_PITCH_HEIGHT, 0.0, 1.0), clamp(SND_PITCH_CONFIDENCE, 0.0, 1.0));
    vec3 col = vec3(0.0);
    float through = 1.0;
    vec3 sun = normalize(vec3(-0.7, 0.2 + 1.0 * high, -0.35));
    for (int j = 0; j < DR_KEEP; j++) {
        vec4 h = gHit[j];
        if (h.x > 100.0 || through < 0.02) break;
        int l = int(h.w) % 32;
        drRing(l, wind, drop);
        drPetal(floor(h.w / 32.0), drop);
        float id = float(l) - floor(wind);
        vec3 a0, b0, a1, b1;
        drLine(h.z - 0.004, a0, b0);
        drLine(h.z + 0.004, a1, b1);
        vec3 sb = 0.5 * (b0 + b1);
        vec3 st = (a1 - a0 + h.y * (b1 - b0)) / 0.008;
        vec3 n = cross(sb, st);
        float area = length(n);
        // the petal is hollow across as well, a little more toward the hem
        n = n / max(area, 1e-6) - (1.0 - gStar) * 0.9 * h.y * normalize(sb);
        n = gFrame * normalize(n);
        float side = dot(n, rd) > 0.0 ? -1.0 : 1.0;
        int ring = side > 0.0 ? 0 : 6;
        n *= side;
        float ndv = clamp(-dot(n, rd), 0.02, 1.0);
        float foot = px * h.x / gSize / max(ndv, 0.2);
        float room = drRoom(h.y, h.z);
        float in_ = 1.0 - gStar;
        float u = 0.5 + 0.5 * h.z;
        // the skin of a star: folds of light, and in them smaller folds
        vec3 f = vec3(1.0, 0.0, 0.0);
        float line = 0.0, over = 1.0, some = min(2.0 * k1, 1.0);
        if (gStar > 0.0) {
            f = drFolds(vec2(h.y * 4.0, h.z * 12.0) + 3.1 * gPhase, foot * 5.0, 0.60 + 0.5 * k1 + 0.3 * clamp(uFractal, 0.0, 1.0));
            line = smoothstep(0.10 + f.y, 0.02, abs(f.x)) * smoothstep(0.9, 0.2, f.y) * some;
            line = gStar * max(line, 0.45 * smoothstep(0.10 + 2.0 * f.y, 0.02, abs(fract(2.0 * f.x) - 0.5)) * smoothstep(0.45, 0.12, f.y) * some);
            over = mix(1.0, smoothstep(-0.05 - f.y, 0.05 + f.y, f.x), gStar);
        }
        // the skin of a petal: a fan of veins from the foot, and between them rows of smaller petals, each with its own fan
        float fan = 0.0, scale_ = 0.0, tip = 0.0;
        if (in_ > 0.0) {
            float wide = max(0.53 * sqrt(max(u * (1.0 - u * u * u * u), 0.0)), 0.03);
            float across = h.y / wide;
            float bent = across * (1.0 - 0.25 * u);
            float ff = foot / wide;
            float v1 = abs(fract(4.5 * bent) - 0.5), v2 = abs(fract(9.0 * bent + 0.5) - 0.5);
            fan = max(smoothstep(0.44 - 4.5 * ff, 0.50, v1), 0.6 * smoothstep(0.42 - 9.0 * ff, 0.50, v2) * smoothstep(0.35, 0.65, u)) * smoothstep(0.10, 0.02, ff);
            vec2 g = vec2(9.0 * u + 1.2 * across * across, 4.5 * bent);
            float grow = 1.0;
            for (int i = 0; i < 2 + int(uFractal + 0.5); i++) {
                float n_ = floor(g.x);
                vec2 c = vec2(fract(g.x), fract(g.y + 0.5 * mod(n_, 2.0)) - 0.5);
                float w = 0.47 * sqrt(max(c.x * (1.0 - c.x * c.x * c.x * c.x), 0.0)) / 0.78;
                float r_ = w - abs(c.y);
                float keep = smoothstep(0.30, 0.08, foot * 9.0 * grow) * (i == 0 ? 1.0 : 0.6);
                scale_ += keep * (smoothstep(0.0, 0.10, r_) * (0.25 + 0.75 * c.x) - 0.45);
                tip = max(tip, keep * smoothstep(0.10 + 9.0 * foot * grow, 0.02, abs(r_ - 0.05)) * smoothstep(0.2, 0.7, c.x));
                g *= 3.0; grow *= 3.0;
            }
            fan *= some * in_; scale_ *= some * in_; tip *= some * in_;
        }
        // the rows go coral and turquoise by turns, and so do a petal's two faces
        float swap = mix(mod(floor(0.5 * id), 2.0), mod(floor(0.5 * id), 2.0), drop);
        float hue = mix(0.55 * u - 0.10 + 0.10 * sin(gPhase), 0.16 * h.z + 0.10 * gPhase, gStar) + 0.10 * f.z + 0.10 * scale_ + 0.20 * shadeEscape(clamp(0.5 + 0.35 * f.x * gStar + 0.3 * scale_, 0.0, 1.0));
        vec3 own = drDye(hue + 0.14 * over * some, ring, swap);
        // toward the tip each petal grows pale and takes light
        own = mix(own, mix(own, vec3(1.0, 0.93, 0.86), 0.55) * 1.1, in_ * smoothstep(0.55, 1.05, u + 0.10 * scale_));
        float v1 = abs(fract(h.z * 22.0 + 0.6 * sin(3.0 * h.y)) - 0.5) * 2.0, v2 = abs(fract(h.z * 44.0 + 1.2 * sin(3.0 * h.y)) - 0.5) * 2.0;
        float vein = gStar * mix(v1, v1 * v2, smoothstep(0.5, 0.1, room)) * smoothstep(0.02, 0.005, foot);
        float day = dot(n, sun);
        float key = smoothstep(-0.15, 1.0, day);
        float glass = max(-day, 0.0);
        float shade = 1.0;
        for (int m = 0; m < j; m++) shade *= 1.0 - 0.55 * gCov[m] * exp(-2.0 * (h.x - gHit[m].x));
        shade = mix(1.0, shade, clamp(1.6 * uShadow, 0.0, 1.0));
        vec3 c = own * mix(own, vec3(1.0), 0.35) * (0.13 + mix(1.75, 1.25, gStar) * key * mix(key, 1.0, 0.35) * shade) * (0.35 + 0.65 * ndv) * (1.0 - 0.45 * vein * vein) * mix(1.0, 0.55 + 0.6 * over, 0.8 * some * gStar);
        c *= mix(1.0, 0.30 + 0.70 * smoothstep(0.0, 0.45, u), in_) * (1.0 + 0.8 * scale_);
        c = mix(c, mix(drDye(hue + 0.3, 6 - ring, swap), drInk(0.4, 12), 0.35) * (0.15 + 0.75 * key * shade + 0.5 * glass), max(0.45 * fan * (1.0 - 0.5 * u), 0.32 * tip));
        c += drDye(hue + 0.3, ring, swap) * mix(0.85, 0.30, drop) * glass * shade * (0.4 + 0.6 * ndv);
        // at the drop each star is lit at its points and dark where the next one covers it
        c *= mix(1.0, 0.18 + 1.25 * smoothstep(1.0, -0.5, h.y), drop);
        c = mix(c, drDye(hue + 0.5, ring, swap) * (0.12 + 0.8 * key * shade + 0.5 * glass), line * 0.45);
        // at the drop a lamp stands in the heart
        float heart = length(ro + rd * h.x - vec3(0.0, 0.0, 3.4));
        c += drInk(0.5, 6) * drop * (0.25 + 0.7 * bass) / (0.6 + 3.0 * heart * heart) * (0.3 + 0.7 * own);
        vec3 mid_ = normalize(sun - rd);
        float th = dot(gFrame * normalize(sb), mid_);
        c += mix(own, vec3(1.0, 0.95, 0.85), 0.5) * pow(max(1.0 - th * th, 0.0), 16.0) * smoothstep(-0.1, 0.6, day) * 0.22 * shade;
        c += vec3(1.0, 0.97, 0.9) * pow(max(dot(n, mid_), 0.0), 80.0) * 0.5 * shade;
        // the edge along which the sheet turns back on itself, and the hem
        float fold = area / max(length(sb), 1e-4);
        float edge = smoothstep(0.26 + 6.0 * foot, 0.05, fold);
        float rim = smoothstep(0.022 + 1.5 * foot, 0.012, room) * min(1.0, 0.03 / foot);
        c = mix(c, mix(drDye(0.6, 6 - ring, swap), vec3(1.0, 0.95, 0.85), 0.55) * (0.45 + 0.5 * key + 1.0 * hat), max(edge, 0.8 * rim));
        c += drDye(hue + 0.25, 6 - ring, swap) * pow(1.0 - ndv, 4.0) * 0.6;
        // the notes lie side by side across the petal
        float pc = fract(0.5 * h.z + 0.5) * 12.0;
        float note = mix(sndChroma(floor(pc)), sndChroma(floor(pc) + 1.0), smoothstep(0.0, 1.0, fract(pc))) * live;
        c += own * note * note * (0.25 + 0.6 * line);
        c = mix(drInk(0.2, 12) * 0.05, c, exp(-0.10 * h.x));
        float a = 1.0 - pow(mix(0.05, 0.02, drop), 1.0 / ndv);
        a = max(a, 0.95 * max(max(edge, rim), line * 0.8)) * gCov[j] * smoothstep(0.35, 0.95, h.x);
        col += through * a * c;
        through *= 1.0 - a;
    }
    if (through > 0.02) {
        vec2 z = rd.xy / (0.25 + abs(rd.z));
        vec2 z0 = z;
        float turn = 1.1 * log(length(z) + 0.15) + 0.05 * gTime;
        z = mat2(cos(turn), sin(turn), -sin(turn), cos(turn)) * z;
        z *= (4.5 - 1.0 * clamp(uBackLayer, -1.0, 1.0));
        z += vec2(0.25 * gTime, 0.1 * gTime);
        vec3 f = drFolds(z, px * 6.0, 0.80);
        float line = smoothstep(0.08 + f.y, 0.01, abs(f.x));
        float light = 1.0 / (0.35 + abs(f.x));
        vec3 b = drInk(0.3 * f.z + 0.4 * smoothstep(-0.2, 0.2, f.x), 12);
        b = b * b * (0.02 + 0.05 * light);
        line = max(line, 0.35 * smoothstep(0.12 + 2.0 * f.y, 0.02, abs(fract(1.5 * f.x) - 0.5)) * smoothstep(0.5, 0.1, f.y));
        b += drInk(0.5 + 0.3 * f.z, 12) * line * (0.12 + 0.35 * mids);
        // the wind has a light at its end, and all the other petals are in it
        float mid = length(z0);
        b += drInk(0.2, 0) * (0.35 + 0.45 * bass) * exp(-5.5 * mid) * (1.0 - 0.6 * drop);
        for (int k = 0; k < 2; k++) {
            float n = k == 0 ? 45.0 : 25.0;
            float air = k == 0 ? 0.40 : 0.70;
            vec4 f_ = drFlock(z0 + 0.013 * float(k) * lean, n, wind * (0.9 + 0.5 * float(k)) + 0.37 * float(k), px * 1.2);
            float there = f_.a * (0.60 + 0.40 * climb) * (1.0 - drop);
            b = mix(b, f_.rgb * air * (0.55 + 0.6 * exp(-1.5 * mid)), clamp(there, 0.0, 1.0));
        }
        col += through * b;
    }
    col /= 1.0 + 0.4 * max(col.r, max(col.g, col.b));
    fragColor = vec4(neonFinish(col, 1.7 * neonGlow()), 1.0);
}

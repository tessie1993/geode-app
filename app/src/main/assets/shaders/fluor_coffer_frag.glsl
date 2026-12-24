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
//#include lib_neon
//#include lib_strata
//#include lib_fluor

// Fluor Coffer: a muqarnas vault seen from beneath, its niches lit from within.
//
// Family: muqarnas over a meromorphic plan. The plan is one complex function with domes at its zeros and pendants at its
// poles; the logarithm of its size counts tiers and its angle counts niches, so everywhere the cells stay
// true to shape while they shrink without end into every crown and down every pendant tip. Each tier hangs out over the
// one below in pointed niches, set half a niche over from the last, and each niche is a smaller muqarnas again.
//
// ---- audio ------------------------------------------------------------------
//
//   bass         draws the vault taller; its clock makes tiers bud in the crowns and wander down to the pendants
//   kick         a tier of light runs out of every crown and down the pendants
//   snare        the arrises spring: niches pinch to points and open again
//   mids         carry the crowns and pendants round one another
//   hats         glint along the ribs
//   notes        each niche is a note, and its lamp lights when that note sounds
//   pitch        the tier that is brightest climbs with the melody
//   build        bar by bar the vault unpacks out of its flat plan, and the eye goes nearer
//   drop         up into a crown: the niches wind into spirals and stream past
//   section      the hues, and which crown we stand under
//
// ---- controls ---------------------------------------------------------------
//
//   PULSE Lamps, TEXTURE Inlay, FLOW Budding, TONE Glaze, BUILD Height, SPACE Niches
//
// Speed runs the clocks. Morph rounds the pointed niches into shells, Warp and Turbulence sway the plan, Formula winds
// the tiers, Spawn and Fractal set more niches in the niches, Front layer widens the glowing ribs, Back layer lights the
// crowns, Soft shadows darken the niches' depths, Escape colour paints by tier, Detail the search.
//
// Written from the geometry; no code was taken from any published shader.

#define CO_TAU 6.2831853
#define CO_STEPS 88
#define CO_POLES 7
#define CO_INKS 12

vec3 gInk[CO_INKS];
vec4 gPole[CO_POLES];       // a crown and a pendant
float gNiches;              // to a crown
float gTiers;               // to a natural logarithm
float gBud;
float gFold;                 // how far the tiers have sprung out of the bare dome
float gTall, gHang;          // how high the crowns, how deep the pendants
float gWind;
float gPinch;
float gSmall;
float gSee;                  // the size of a picture point where we are looking
float gSway, gSwayAt;
float gRing, gRingOn;

float oTier, oNiche, oUp, oSide, oUp2, oSide2, oScale, oLog, oShock;

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0), c = max(1.0 - abs(x - 8.0 - k), 0.0);
    a.x += max(x - 11.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}

/** How a tier rises across its own depth: at the middle of a niche at once, at a rib only at the very end. */
float rise(float x, float side) { return 1.0 - pow(max(1.0 - x, 0.0), mix(3.4 + gPinch, 0.30, side)); }

/** The height of the vault over the plan at z. */
float vault(vec2 z) {
    z += gSway * sin(z.yx * 1.3 + vec2(gSwayAt, 2.0 - gSwayAt));
    vec2 P = vec2(1.0, 0.0), D = vec2(0.0);
    float big = 0.0;
    for (int i = 0; i < CO_POLES; i++) {
        vec2 a = z - gPole[i].xy, b = z - gPole[i].zw;
        float aa = dot(a, a) + 1e-7, bb = dot(b, b) + 1e-7;
        // P times a over b.
        vec2 q = vec2(dot(a, b), a.y * b.x - a.x * b.y) / bb;
        P = vec2(P.x * q.x - P.y * q.y, P.x * q.y + P.y * q.x);
        D += vec2(a.x, -a.y) / aa - vec2(b.x, -b.y) / bb;
    }
    // Far down a fold the cells close up again before they grow finer than the picture.
    float grain = gSee * length(D) * gNiches / CO_TAU, coarse = smoothstep(0.55, 0.20, grain), finer = smoothstep(0.25, 0.09, grain);
    float lg = clamp(-0.5 * log(dot(P, P) + 1e-12), -7.0, 7.0);
    float an = atan(P.y, P.x) / CO_TAU;
    oScale = length(D);
    oLog = lg;
    float h = lg * gTiers - gBud, s = an * gNiches + gWind * lg;
    // The smaller muqarnas first, then the great one built out of its steps.
    float h2 = 2.0 * h, k2 = floor(h2), x2 = h2 - k2;
    float s2 = 2.0 * s + 0.5 * mod(k2, 2.0), e2 = abs(2.0 * fract(s2) - 1.0);
    oUp2 = x2; oSide2 = e2;
    h = mix(h, 0.5 * (k2 + rise(x2, e2 * e2)), gSmall * finer);
    float k = floor(h), x = h - k;
    float s1 = s + 0.5 * mod(k, 2.0), e = abs(2.0 * fract(s1) - 1.0);
    oTier = k; oNiche = floor(s1); oUp = x; oSide = e;
    h = k + mix(x, rise(x, e * e), gFold * coarse);
    float l = (h + gBud) / gTiers;
    float r = lg - gRing;
    oShock = gRingOn * exp(-5.0 * r * r);
    return (l > 0.0 ? gTall : -gHang) * (1.0 + 0.10 * oShock) * (1.0 - exp(-1.35 * abs(l)));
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
    float bt = uSoundTimeSped.x, mt = uSoundTimeSped.y, tt = uSoundTimeSped.z;
    float bars = SND_BAR_COUNT + SND_BAR_PHASE;
    float climb = SND_CLIMB * SND_IN_BUILD, drop = smoothstep(0.0, 1.0, SND_IN_DROP);
    float pump = 2.0 * k0;
    float high = mix(0.4, clamp(SND_PITCH_HEIGHT, 0.0, 1.0), clamp(SND_PITCH_CONFIDENCE, 0.0, 1.0));

    float tone = 0.86 + 0.8 * (k3 - 0.5) + 0.16 * SND_SECTION_GLIDE + 0.020 * bars - 0.24 * drop;
    for (int i = 0; i < CO_INKS; i++) {
        float t = float(i) / float(CO_INKS);
        vec3 c = 0.5 + 0.5 * cos(CO_TAU * (vec3(0.0, 0.33, 0.67) + t + tone));
        c = mix(c, c * c * (3.0 - 2.0 * c), 0.9);
        gInk[i] = mix(c, pal(t + tone), mix(0.25, 0.85, clamp(uPalLutMix, 0.0, 1.0)));
    }

    gNiches = 14.0;
    gTiers = mix(1.4, 4.0, k5);
    gBud = 0.16 * bt + 0.10 * bars + 1.5 * drop + 1.6 * (k2 - 0.5) + 0.5 * k2 * sin(0.31 * mt);
    gTall = mix(0.60, 2.5, k4) * (0.66 + 0.12 * min(climb, 5.0) + 0.10 * pump * (bass - 0.4)) + 0.55 * drop;
    gHang = gTall * mix(0.85, 0.42, drop);
    gWind = 2.6 * drop + 2.0 * uFormula;
    gPinch = 2.2 * pump * snare - 2.2 * uMorph + 9.0 * max(k2 - 0.5, 0.0);
    gFold = smoothstep(0.0, 0.5, k2 + 0.04);
    gSmall = clamp(1.3 * k1 + 0.5 * uFractal + 0.5 * uSpawn, 0.0, 1.0);
    gSway = 0.05 + 0.10 * (uWarp + uTurbulence);
    gSwayAt = 0.31 * mt;
    gRing = mix(3.4, -2.6, 1.0 - sqrt(kick));
    gRingOn = pump * smoothstep(0.0, 0.30, kick) * smoothstep(1.0, 0.75, kick);

    // Crowns and pendants stand on a chequer and go slowly round one another.
    for (int i = 0; i < CO_POLES; i++) {
        float f = float(i);
        float a = CO_TAU * (f - 1.0) / 6.0 + 0.045 * mt, R = i == 0 ? 0.0 : 3.1;
        vec2 c = R * vec2(cos(a), sin(a)) + 0.22 * vec2(sin(0.33 * mt + 2.4 * f), cos(0.27 * mt + 1.7 * f));
        vec2 b = c + (i == 0 ? vec2(1.55, 0.55) : 1.75 * vec2(cos(a + 1.35), sin(a + 1.35))) + 0.2 * vec2(cos(0.29 * mt + f), sin(0.36 * mt + 2.0 * f));
        gPole[i] = vec4(c, b);
    }

    // The eye wanders beneath, looking up; in the drop it stands in the mouth of a crown.
    float way = 0.40 * bars;
    vec3 ro = vec3(1.7 * sin(way + 0.4), -1.95 + 0.25 * sin(0.8 * way), 1.7 * cos(0.8 * way + 0.4));
    vec3 at = vec3(0.7 * sin(0.6 * way + 2.0), 0.55, 0.7 * cos(0.5 * way));
    ro = mix(ro, vec3(gPole[0].x, 0.10 + 0.22 * sin(1.3 * way - 1.0), gPole[0].y) + 0.42 * vec3(sin(1.9 * way), 0.0, cos(1.9 * way)), drop);
    at = mix(at, vec3(gPole[0].x, 1.5, gPole[0].y) - 0.55 * vec3(sin(1.9 * way + 0.8), 0.0, cos(1.9 * way + 0.8)), drop);
    ro.y -= 0.35 * (1.0 - smoothstep(0.45, 1.0, uSceneView.x)) - 0.4 * uCamDolly - 0.05 * climb;
    gSee = 0.0;
    vec3 fw = normalize(at - ro);
    float roll = 0.45 * bars * 0.5;
    vec3 rt = normalize(cross(vec3(sin(roll), 0.05, cos(roll)), fw));
    vec3 up = cross(fw, rt);
    float focal = uCamFocal * mix(0.85, 0.50, drop);
    vec3 rd = normalize(mat3(rt, up, fw) * (uCamBasis * vec3(uv, focal)));
    float px = 2.0 / (uResolution.y * max(focal, 0.2));

    float most = clamp(uSteps * 0.68, 40.0, float(CO_STEPS));
    float ry = max(rd.y, 0.02);
    float t = max((-gHang * 1.12 - ro.y) / ry, 0.02), hitT = -1.0, used = 0.0, eps = 0.001, tIn = t, tOver = 0.0;
    int halved = 0, tap = -1;
    vec3 nrm = vec3(0.0), base = ro, p = ro;
    float sTier = 0.0, sNiche = 0.0, sUp = 0.0, sSide = 0.0, sUp2 = 0.0, sSide2 = 0.0, sScale = 1.0, sLog = 0.0, sShock = 0.0, glow = 0.0;
    for (int i = 0; i < CO_STEPS + 12; i++) {
        vec3 kx = vec3(0.0);
        if (tap >= 0) {
            kx = vec3(tap == 0 || tap == 3 ? 1.0 : -1.0, tap == 2 || tap == 3 ? 1.0 : -1.0, tap == 1 || tap == 3 ? 1.0 : -1.0);
            p = base + kx * eps;
        } else p = ro + rd * t;
        if (tap < 0) gSee = px * t;
        float d = vault(p.xz) - p.y;
        if (tap >= 0) { nrm += kx * d; if (++tap > 3) { nrm = normalize(nrm); break; } continue; }
        if (tap == -2) {
            if (d < 0.0) tOver = t; else tIn = t;
            if (++halved < 7) { t = 0.5 * (tIn + tOver); continue; }
            d = 0.0;
        } else if (d < 0.0 && used > 0.0) { tap = -2; tOver = t; t = 0.5 * (tIn + tOver); continue; }
        used += 1.0;
        if (d < 0.5 * px * t) {
            hitT = t; base = p; tap = 0; eps = 1.0 * px * t + 0.0005;
            sTier = oTier; sNiche = oNiche; sUp = oUp; sSide = oSide; sUp2 = oUp2; sSide2 = oSide2; sScale = oScale; sLog = oLog; sShock = oShock;
            continue;
        }
        tIn = t;
        // The cells are true to shape, so a safe step is a part of a cell as well as a part of the drop.
        t += min(d * 0.36, 0.30 / (oScale * gTiers) + 0.25 * d) + 0.002;
        if (t > 16.0 || used > most) break;
    }

    vec3 air = ink(0.55) * 0.05;
    vec3 col = air;
    if (hitT > 0.0) {
        float cell = max(sScale, 0.05) * gNiches / CO_TAU;            // niches to a unit of the plan
        float wide = px * hitT * cell / max(abs(dot(nrm, -rd)), 0.25); // a pixel, in niches
        float clear_ = smoothstep(0.45, 0.10, wide), fine = smoothstep(0.22, 0.05, wide);
        // Where the vault itself falls steeply its tiers are left plain, and stand in shade.
        float calm = smoothstep(4.5, 1.6, (sLog > 0.0 ? gTall : gHang) * exp(-1.35 * abs(sLog)) * sScale);
        fine *= calm;
        float id = mod(sNiche * 5.0 + sTier * 3.0, 12.0);
        float note = sndChroma(id); note = note * note * live;
        float tierHue = 0.10 * mod(sTier, 3.0) + 0.06 * sTier * uEscapeColor;
        float ndv = max(dot(nrm, -rd), 0.0);
        vec3 key = normalize(vec3(0.75, -0.42, 0.50));
        float lit = max(dot(nrm, key), 0.0), down = max(-nrm.y, 0.0);
        // How deep in its niche: the back of a niche is dark, or holds a lamp.
        float deep = (1.0 - sSide) * smoothstep(0.7, 0.0, sUp);
        float ao = mix(1.0, 0.10 + 0.90 * smoothstep(0.0, 0.75, sUp + 0.45 * sSide * sSide), 0.6 + 0.4 * uShadow) * (0.35 + 0.65 * smoothstep(0.0, 0.6, sUp2 + 0.5 * sSide2));
        vec3 glaze = ink(0.02 + tierHue);
        col = glaze * glaze * (0.04 + (0.25 + 0.5 * calm) * lit + 0.10 * down) * ao;
        // Inlay: arches within arches in every niche, twice as many wherever there is room for them.
        float w2 = 2.0 * wide;
        float lev = clamp(log2(0.055 / max(wide, 1e-4)) + 2.0 * (k1 - 0.5), 0.0, 3.4), l0 = floor(lev), f = smoothstep(0.3, 0.8, lev - l0);
        float arch = rise(sUp2, sSide2 * sSide2) * exp2(l0), steep = 0.25 + 0.75 * (1.0 - sUp2 * (1.0 - sSide2));
        float a1 = abs(fract(arch) - 0.5) * 2.0, a2 = abs(fract(2.0 * arch) - 0.5) * 2.0;
        float nest = smoothstep(0.62, 0.95, mix(a1, a2, f)) * fine * smoothstep(0.15, 0.6, cell);
        float rib2 = max(smoothstep(0.10 + w2, 0.03, 1.0 - sSide2), smoothstep(0.08 + w2, 0.02, min(sUp2, 1.0 - sUp2)));
        col *= 0.55 + 0.9 * nest;
        col += ink(0.20 + tierHue + 0.05 * floor(arch)) * nest * (0.30 + 0.35 * lit) * (0.35 + 0.65 * ao);
        col += ink(0.30 + tierHue) * rib2 * fine * 0.55 * (0.4 + 0.6 * ao);
        // The lamp in the niche.
        float band = 1.0 - smoothstep(0.0, 1.6, abs(sLog * 0.8 - mix(-1.0, 2.2, high)));
        col += ink(0.34 + 0.02 * id) * exp(-5.0 * (sSide * sSide + 1.6 * (sUp - 0.25) * (sUp - 0.25))) * (0.14 + 0.20 * band + 1.5 * note * pump) * clear_ * smoothstep(0.8, 2.0, cell);
        // The arrises are the light: ribs between niches, and the lip of every tier.
        float bold = min(0.075, 0.020 * cell) * (1.0 + 0.5 * hat + 0.7 * uFrontLayer);
        float rib = smoothstep(bold + wide, 0.3 * bold, 1.0 - sSide) * bold / (bold + 0.5 * wide);
        float lip = smoothstep(bold + 0.8 * wide, 0.3 * bold, min(sUp, 1.0 - sUp)) * bold / (bold + 0.5 * wide);
        float line_ = max(rib * (0.15 + 0.85 * calm), lip) * (0.45 + 0.55 * calm);
        line_ *= 0.25 + 0.75 * smoothstep(0.60, 0.22, wide);
        col += mix(ink(0.50 + tierHue), vec3(1.0), 0.12) * line_ * (0.75 + 0.9 * sShock + 0.7 * hat);
        col += ink(0.50 + tierHue) * 0.14 * (exp(-(1.0 - sSide) / (1.6 * bold)) + exp(-min(sUp, 1.0 - sUp) / (1.6 * bold)));
        col += glaze * sShock * 0.45;
        col += vec3(1.0, 0.95, 0.9) * pow(max(dot(reflect(rd, nrm), key), 0.0), 30.0) * 0.35 * ao * calm;
        // Light stands in the crowns, and the pendants' tips burn.
        col += ink(0.36) * smoothstep(1.4, 5.0, sLog) * (0.55 + 0.6 * uBackLayer) + ink(0.62) * smoothstep(1.6, 5.0, -sLog) * 0.6;
        float fog = 1.0 - exp(-mix(0.022, 0.055, drop) * hitT * hitT);
        col = mix(col, ink(0.60) * 0.10, fog);
    }

    col *= 0.6 + 0.4 * clamp(uIntensity, 0.0, 2.0);
    col = max(col, 0.0) * 1.35;
    col = col / (1.0 + 0.55 * max(col.r, max(col.g, col.b)));
    fragColor = vec4(grade(col * 1.25), 1.0);
}

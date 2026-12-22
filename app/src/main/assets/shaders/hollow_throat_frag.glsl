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

// Hollow Throat: a passage that turns itself inside out round you.
//
// The world is one endless gullet of lantern stalks and spiral stairs, but it is seen through a conformal
// bend of all space (a sphere inversion, a shift, the inversion again) that leaves the eye where it is and
// drags the passage's far end, an infinite way off, to a star hanging close in front. With no bend it is a
// throat. Bent a little the walls flare into a horn; at 1 / its radius they lie open as a country under a
// sky; past that the throat is everted: a ring world, stalks outward, every turn of it wound smaller and
// smaller into the star. Angles are kept, so a lantern is a lantern at every size, and the scale of the map
// is known exactly, so the march needs no safety factor for it.
//
// Music: the build-up winds the throat open and cracks its walls into plates with the star's light behind
// them; the drop throws it right over into the ring world, which closes again over the next bars. A kick sends a swallow down the passage (stalks bow away from it, the walls close
// behind) and tugs the star nearer. The snare splits the lanterns open, the hats light the stairs one by
// one, each of the twelve rows of stalks is a pitch class and grows with its note. Each phrase the star
// moves to another part of the sky and the stalks turn from anemones to spires to leaves.
// Morph splays the passage's section into lobes and widens the stairs; Warp and Turbulence bend and shiver it;
// the knobs: PULSE the light, TEXTURE the stalks' length, FLOW the twist, TONE the hues, BUILD the glow, SPACE
// how far the world is turned out.
// Cost: at most 90 map reads and 5 more on a hit, no noise.

#define THROAT_R 1.75

/** The bend: the star is at gBend / |gBend|^2 from the eye. */
vec3 gBend;
float gBendB;
/** Unit, toward the star. */
vec3 gLook;
float gTwist;
float gFlow;
/** Bulb, spire, leaf: the stalk's shape, weights that sum to 1. */
vec3 gKind;
float gLobe;
/** Each pitch class's level, read once: the map asks for two at every step. */
float gNotes[12];
/** How far the walls have broken into plates, 0..1. */
float gCrack;
/** How far round an eye the last read was from its pupil, as a cosine; -1 off an eye. */
float gIris;
float gGrown;
/** What the last map read saw: where in the passage, which row, height up the stalk 0..1, the step's number. */
vec3 gAt;
float gRow;
float gUp;
/** Across the nearest stalk, from its middle. */
vec2 gSide;
/** The same at the wall, unswayed. */
float gFoot;
/** Past the wall's shell, on the light's side. */
bool gOut;

void throatSetup() {
    for (int i = 0; i < 12; i++) gNotes[i] = sndChroma(float(i)) * gDrive;
    float breath = 0.5 - 0.5 * cos(HOLLOW_TAU * hollowPhase(310.0));
    // A build winds the passage open as far as a country under a sky. The drop throws it the rest of the way, to
    // a ring world, and holds it there for some bars before it closes. (The engine zeroes the build-up on the
    // very frame of the drop, so the drop section takes over from where a full build stood.)
    float wound = 0.72 * smoothstep(0.06, 0.62, gBuild);
    float burst = 0.0;
    if (abs(SND_SECTION_STATE - 3.0) < 0.5) {
        float bars = SND_SECTION_BARS + clamp(SND_BAR_PHASE, 0.0, 1.0);
        float away = 1.0 - smoothstep(5.0, 9.0, bars);
        burst = smoothstep(0.0, 0.5, bars) * away;
        wound = max(wound, mix(0.72, 1.0, burst) * away);
    }
    // On a log scale, so every stretch of the way from throat to ring world takes as long as it looks.
    float open = clamp(0.08 + 0.6 * breath * (1.0 - wound) + 0.9 * wound + 0.3 * gDrop + 0.3 * neonKnob(5), 0.0, 1.0);
    open = 0.12 * exp(3.35 * open);
    // Which way the star lies from the passage's own way: 0 straight down it, 1.57 out through the wall.
    float lean = 0.25 + 1.1 * hollowPhrase(11.0) * smoothstep(0.2, 0.9, open);
    float turn = HOLLOW_TAU * hollowPhase(95.0);
    gLook = vec3(sin(lean) * cos(turn), sin(lean) * sin(turn), cos(lean));
    gBend = gLook * (open / THROAT_R) * (1.0 + 0.08 * gKickBounce);
    gBendB = dot(gBend, gBend);
    gTwist = 0.35 * sin(HOLLOW_TAU * hollowPhase(170.0)) + 0.35 * wound + 0.4 * neonKnob(2);
    gFlow = HOLLOW_PERIOD * hollowPhase(70.0);
    float k = 3.0 * fract(hollowPhase(210.0) + 0.35 * hollowPhrase(41.0));
    gKind = max(1.0 - abs(mod(k - vec3(0.0, 1.0, 2.0) + 1.5, 3.0) - 1.5), 0.0);
    gCrack = clamp(0.45 * wound + 0.6 * burst + 0.5 * gDrop + 0.25 * smoothstep(0.55, 1.0, breath), 0.0, 1.0);
    gLobe = 0.12 + 0.3 * gHollowForm;
    gGrown = 1.0 + 0.5 * neonKnob(1);
}

/** The passage itself, unbent: x the distance to it. gHollowMat 0 the wall, 1 a stalk, 2 the stairs, 3 a pearl. */
float throatMap(vec3 q) {
    float zr = q.z - gEye.z;
    float z = q.z + gFlow;
    float r = length(q.xy);
    float th = (r > 1.0e-5 ? atan(q.y, q.x) : 0.0) + gTwist * clamp(zr, -40.0, 40.0) * 0.5;
    float zone = sin(z * HOLLOW_TAU / HOLLOW_PERIOD);
    float swallow = gKick > 0.0 ? hollowKickRing(q.z) : 0.0;
    float bore = THROAT_R * (1.0 + gLobe * cos(3.0 * th + 2.0 * zone) * 0.6) + 0.18 * zone - 0.35 * swallow;

    // Stalks: twelve to the round, on a hexagonal lattice, standing on the wall.
    vec2 s = vec2(th * 12.0 / HOLLOW_TAU, z * 0.75);
    vec2 a = fract(s) - 0.5;
    vec2 b = fract(s + 0.5) - 0.5;
    vec2 cell = vec2(r * HOLLOW_TAU / 12.0, 1.0 / 0.75);
    bool first = dot(a * cell, a * cell) < dot(b * cell, b * cell);
    vec2 l = (first ? a : b) * cell;
    float edge = 0.5 * abs(length(a * cell) - length(b * cell));
    float row = mod(floor(first ? s.x : s.x + 0.5), 12.0);
    float note = gNotes[int(row)];
    // The wall is a shell of plates, one under each stalk: shut they meet, cracked the light behind shows.
    if (gCrack > 0.0) bore += gCrack * (0.12 * sin(row * 2.4 + z * 0.7853982) + 0.2 * note);
    float plate = length(vec2(l.x * bore / max(r, 0.05), l.y));
    float d = max(abs(r - bore - 0.09) - 0.09, plate - 0.60 + 0.27 * gCrack) * 0.8;
    gHollowMat = 0.0;
    gUp = 0.0;
    gRow = row;
    gFoot = plate;
    gOut = r > bore + 0.3;
    float len = (0.42 + 0.22 * zone + 0.55 * note * note) * gGrown;
    float up = clamp((bore - r) / len, 0.0, 1.0);
    // They sway, and bow away from a swallow.
    l.y += up * up * (0.22 * sin(HOLLOW_TAU * (z / 8.0) + row * 2.0 + uTime * HOLLOW_RATE(1900)) - 0.5 * swallow);
    float over = max(bore - r - len, 0.0);
    gSide = l;
    float rad = dot(gKind, vec3(0.035, 0.17 * (1.0 - up) + 0.008, 0.02 + 0.8 * up * (1.0 - up) * (1.0 - 0.45 * up)));
    float stalk = length(vec3(l.x, l.y * mix(1.0, 1.6, gKind.z), over)) - rad;
    float tip = bore - r - len;
    float ballR = (0.155 + 0.05 * gSnareBounce) * smoothstep(0.0, 0.5, gKind.x);
    float mid = length(vec3(l, tip));
    float ball = mid - ballR;
    gIris = ball < stalk ? tip / max(mid, 0.01) : -1.0;
    stalk = hollowSmin(stalk, ball, 0.05) * (0.72 - 0.2 * gKind.z);
    // The next cell's stalk is not read here: never step far past the border to it.
    d = min(d, edge + 0.16 + max(-tip - 0.3, 0.0));
    if (stalk < d) {
        d = stalk;
        gHollowMat = 1.0;
        gUp = up;
        gRow = row;
    }

    // Two spiral stairs of floating keys, 48 to a period, each a pitch class that dips as it sounds.
    float rs = 1.05 + 0.15 * zone + 0.12 * swallow;
    if (abs(r - rs) - 0.28 < d) {
        float turn = th - z * HOLLOW_TAU * 2.0 / HOLLOW_PERIOD;
        float w = HOLLOW_TAU * 0.5;
        float local = (turn - w * floor(turn / w + 0.5)) * rs;
        float along = (z + 0.484 * local) * 3.0;
        float key = floor(along);
        float dip = 0.22 * gNotes[int(mod(key, 12.0))];
        vec3 bx = abs(vec3(r - rs - dip, local * 0.78, (along - key - 0.5) * 0.427)) - vec3(0.03, 0.2 + 0.1 * gHollowForm, 0.13);
        float stair = (length(max(bx, 0.0)) + min(max(bx.x, max(bx.y, bx.z)), 0.0) - 0.025) * 0.8;
        if (stair < d) {
            d = stair;
            gHollowMat = 2.0;
            gRow = key;
            gUp = r < rs + dip ? 1.0 : 0.0;
            gSide = vec2(local * 0.78, (along - key - 0.5) * 0.427);
        }
    }

    // Pearls, being swallowed.
    float zp = z - 2.0 * gBeats;
    float pz = zp - 8.0 * floor(zp / 8.0 + 0.5);
    float pearl = length(vec3(q.xy, pz)) - 0.26 - 0.08 * gKickBounce;
    pearl = max(pearl, 0.9 - length(q - gEye));
    if (pearl < d) {
        d = pearl;
        gHollowMat = 3.0;
    }
    return d / (1.0 + 0.4 * abs(gTwist));
}

/** The passage seen through the bend, at p in the world. */
float hollowMap(vec3 p) {
    vec3 x = p - gEye;
    float x2 = dot(x, x);
    float k = max(1.0 - 2.0 * dot(gBend, x) + gBendB * x2, 1.0e-6);
    gAt = gEye + (x - gBend * x2) / k;
    // Turbulence shivers the passage's own space, so it shrinks toward the star with everything else.
    if (gHollowChaos != 0.0) gAt += gHollowChaos * 0.12 * sin(gAt.yzx * 3.0 + uTime * HOLLOW_RATE(1500) + vec3(0.0, 2.1, 4.2));
    float d = throatMap(gAt);
    // The nearest point of a ball through an inversion.
    return d * k / (1.0 + max(d, 0.0) * sqrt(gBendB * k));
}

float throatField(vec3 p) {
    vec3 q = hollowBend(p);
    float m = 0.0;
    // One map call in a loop, as lib_hollow_march's hollowField: the world, then Life's births while they live.
    for (int i = min(int(uLife), 0); i < 4; i++) {
        if (i > 0 && !growBorn(i - 1)) continue;
        float c = hollowMap(i == 0 ? q : hollowBend(growBirthAt(i - 1, p)));
        m = i == 0 ? c : min(m, growBirthDist(c));
    }
    return m;
}

/** The sky round the star: deep, with a halo of rings that carry the spectrum outward from it. */
vec3 throatSky(vec3 rd) {
    float c = dot(rd, gLook);
    float a = 0.5 - 0.5 * c;
    float x = sqrt(max(a, 0.0));
    vec3 deep = mix(hollowCol(gHollowTone + 0.42) * 0.95, hollowCol(gHollowTone + 0.3) * 0.4, smoothstep(0.08, 0.42, x));
    deep = mix(deep, hollowCol(gHollowTone + 0.12) * 0.05, smoothstep(0.25, 0.8, x));
    float ring = abs(fract(x * 14.0 - gBeats * 0.25) - 0.5);
    float s = sndSpectrum(0.1 + 0.8 * x) * gDrive;
    deep += hollowCol(gHollowTone + 0.5) * smoothstep(0.12, 0.02, ring) * (0.05 + 0.5 * s) * (1.0 - smoothstep(0.3, 0.8, x));
    return deep;
}

/** Turns the way ahead (+z) onto unit w, the short way. */
vec3 throatToward(vec3 v, vec3 w) {
    vec3 ax = vec3(-w.y, w.x, 0.0);
    return v * w.z + cross(ax, v) + ax * (dot(ax, v) / (1.0 + max(w.z, -0.9)));
}

void main() {
    vec2 uv = view();
    hollowSetup();
    vec3 ro;
    vec3 rd;
    hollowView(uv, ro, rd);
    throatSetup();
    rd = throatToward(rd, normalize(mix(vec3(0.0, 0.0, 1.0), gLook, 0.9)));

    float n = HOLLOW_STEPS;
    float stride = 0.95 / (1.0 + 0.4 * gHollowFlow + 0.4 * gHollowChaos);
    float t = 0.02 + 0.05 * hollowDither();
    bool hit = false;
    float d = 1.0;
    for (int i = 0; i < HOLLOW_MAX_STEPS; i++) {
        if (float(i) >= n || t > 40.0) break;
        d = throatField(ro + rd * t);
        if (d < 0.0016 * (0.3 + t)) {
            hit = true;
            break;
        }
        if (gOut) break;
        t += d * stride;
    }

    // The star: the passage's far end.
    vec3 star = gBend / max(gBendB, 1.0e-6);
    float sd = length(star);
    float near = length(cross(rd, gLook)) + step(dot(rd, gLook), 0.0);
    vec3 sky = throatSky(rd);
    vec3 col = sky;
    // Out through a crack, not off into the sky: the light behind the walls.
    float core = clamp(1.0 - near, 0.0, 1.0);
    if (gOut) col = mix(hollowCol(gHollowTone + 0.5) * 0.7, hollowCol(gHollowTone + 0.42) + 0.5, core * core * core) * (1.0 + 0.6 * gKick);
    if (hit) {
        vec3 p = ro + rd * t;
        float mat = gHollowMat;
        vec3 at = gAt;
        float up = gUp;
        float row = gRow;
        vec2 side = gSide;
        float foot = gFoot;
        float iris = gIris;
        vec2 e = vec2(1.0, -1.0) * 0.0015 * (0.3 + t);
        vec3 g = e.xyy * throatField(p + e.xyy) + e.yyx * throatField(p + e.yyx) + e.yxy * throatField(p + e.yxy) + e.xxx * throatField(p + e.xxx);
        vec3 nor = length(g) > 1.0e-9 ? normalize(g) : -rd;
        float ndv = clamp(dot(nor, -rd), 0.0, 1.0);
        float rim = pow(1.0 - ndv, 3.0);
        vec3 toStar = ro + star - p;
        float ls = length(toStar);
        float lit = clamp(dot(nor, toStar / ls) * 0.6 + 0.4, 0.0, 1.0);
        float sun = clamp(dot(nor, normalize(vec3(-0.5, 0.75, -0.4))), 0.0, 1.0);
        float occ = clamp(throatField(p + nor * 0.07 * (0.3 + t)) / (0.05 * (0.3 + t)), 0.0, 1.0);
        float deep = length(at - gEye);
        float hue = gHollowTone + 0.1 * sin(at.z * HOLLOW_TAU / HOLLOW_PERIOD);
        // Ripples stand round every stalk's foot and run out with the beat.
        float rip = sin(foot * 21.0 - gBeats * HOLLOW_TAU * 0.25);
        vec3 base = mix(hollowCol(hue + 0.12) * 0.12, hollowCol(hue + 0.3 * foot) * (0.25 + 0.9 * foot), smoothstep(-0.7, 0.7, rip));
        vec3 glow = hollowCol(hue + 0.45) * smoothstep(0.24, 0.34, foot) * gCrack * gCrack * 0.35;
        if (mat > 2.5) {
            // A mirror for the sky and a skin of oil.
            base = hollowCol(hue + 0.4 + 0.8 * ndv) * 0.7;
            glow = throatSky(reflect(rd, nor)) * 0.9 + hollowCol(gHollowTone + 0.42) * rim;
        } else if (mat > 1.5) {
            float note = gNotes[int(mod(row, 12.0))];
            float run = fract(row * 0.125 - gBeats * 0.5);
            vec2 rim2 = abs(side) - vec2(0.2 + 0.1 * gHollowForm, 0.13);
            float inlay = smoothstep(0.02, 0.008, abs(max(rim2.x, rim2.y) + 0.045));
            vec3 pitch = hollowCol(gHollowTone + mod(row, 12.0) / 12.0 + 0.3);
            vec3 pearl = mix(vec3(1.0, 0.93, 0.84), hollowCol(hue + 0.9 * ndv + 0.4), 0.45) * 1.25;
            base = up > 0.5 ? mix(pearl, pitch * 0.5, inlay) : pitch;
            glow = hollowCol(gHollowTone + mod(row, 12.0) / 6.0) * (0.9 * note * note + pow(run, 8.0) * (0.15 + 1.2 * gHat));
        } else if (mat > 0.5) {
            base = mix(hollowCol(hue + 0.1), hollowCol(hue + 0.55), up);
            glow = hollowCol(hue + 0.5 + row * 0.03) * up * up * up * (0.15 + 0.8 * gNotes[int(row)]);
            // The bulbs are eyes, all of them on you; the snare widens them.
            if (iris > -0.2) {
                occ = 0.5 + 0.5 * occ;
                float wide = 0.93 - 0.12 * gSnare;
                vec3 ring = hollowCol(gHollowTone + 0.5 + row / 12.0) * mix(1.4, 0.5, smoothstep(wide, 0.72, iris));
                base = mix(mix(vec3(1.35, 1.25, 1.2), ring, smoothstep(0.7, 0.74, iris)), vec3(0.01), smoothstep(wide - 0.02, wide + 0.02, iris));
                glow *= smoothstep(0.7, 0.74, iris) * smoothstep(wide + 0.02, wide - 0.02, iris) * 0.6;
            }
        }
        col = base * (0.2 + 0.75 * sun + 0.6 * lit + 0.35 * ndv * ndv) * (0.2 + 0.8 * occ);
        col += glow * gHollowGlow;
        col += hollowCol(hue + 0.55) * rim * 0.6 * occ;
        col += pow(clamp(dot(reflect(rd, nor), toStar / ls), 0.0, 1.0), 30.0) * 0.6 * occ;
        float fog = 1.0 - exp(-0.06 * t - 0.035 * deep);
        col = mix(col, hollowCol(gHollowTone + 0.42) * mix(0.35, 1.3, smoothstep(6.0, 40.0, deep)), fog);
    }
    float front = dot(rd, star) > 0.0 && (!hit || t > sd * 0.8) ? 1.0 : 0.0;
    col += hollowCol(gHollowTone + 0.42) * front * (0.004 / (0.002 + near * near)) * (0.6 + 0.5 * gKick);
    fragColor = hollowFinish(col, 1.0);
}

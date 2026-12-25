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

// Gyroid Cavern: one endless wall that parts space into two labyrinths, a river of light in each, and the two never meet.
//
// Fractal family: triply periodic minimal surfaces, put inside themselves. The wall is Schoen's gyroid, his I-WP and the
// Fischer-Koch S surface, gliding from one to the next; the wall is not solid but the same labyrinth again, three times
// smaller, and its strands are carved with the same twice more. The river of a half lies along the bottom of it and is all the
// light there is: one half is warm, the other cold; where the wall between them is cut through it is agate, band on band.
// We swim down the one half. On the drop all of space is turned through a point that comes to hang before us: the whole
// endless labyrinth is a ball about that point, wells out of it and sinks in again, lit from its heart; we fall to it and in.
//
// Music: the bass bends space (toward that point) and swells the rivers; the kick is a shell of light that runs outward; the
// snare tears the holes of the wall wider; the mids push the rivers on; the hats glint on the carving; each stretch of the
// cave is a note and lights with it; each bar of the build opens the wall further and winds space up.
//
// Morph leads to the diamond surface, Warp bends the walls, Turbulence ripples them, Spawn puts light into the small labyrinths,
// Fractal deepens the carving, Front layer is the room round the eye, Back layer the light far off.
// The knobs: 0 PULSE how far the music bends, opens and lights it; 1 TEXTURE the lace and the carving; 2 FLOW how fast we and
// the rivers go; 3 TONE the hues; 4 BUILD which labyrinth and how thick; 5 SPACE from narrow passages to wide halls.
//
// Cost: one march, one sine and cosine a step (the smaller generations by the triple angle). Own code.

#define GC_TAU 6.2831853
#define GC_INKS 12
#define GC_STEPS 110

vec3 gInk[GC_INKS + 1];
vec4 gKind;       // how much gyroid, I-WP, S and diamond
vec3 gBendTo;     // space is turned through the point this way, 1 over this far off
vec3 gAt;         // where in the labyrinth the eye is
mat3 gLat;        // how the labyrinth lies
float gWall, gLace, gFat, gWarpy, gRipple, gRoom, gDrop, gPx, gFine, gTorn, gTide, gFull, gFlow, gKnobby;

// what the field last found
float gF1, gF2, gF3, gF4, gK, gCut, gSkin;
vec3 gX;
vec2 gRun;

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0), c = max(1.0 - abs(x - 8.0 - k), 0.0);
    a.x += max(x - 11.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}

/** The four surfaces at once, from the sines and cosines of the place. About -1.4..1.4. */
float labyrinth(vec3 s, vec3 c) {
    vec3 d = 2.0 * c * c - 1.0;
    float gy = s.x * c.y + s.y * c.z + s.z * c.x;
    float iw = 0.36 * (2.0 * (c.x * c.y + c.y * c.z + c.z * c.x) - (d.x + d.y + d.z));
    float fs = 1.05 * (d.x * s.y * c.z + c.x * d.y * s.z + s.x * c.y * d.z);
    float di = 1.1 * (s.x * s.y * s.z + s.x * c.y * c.z + c.x * s.y * c.z + c.x * c.y * s.z);
    return dot(gKind, vec4(gy, iw, fs, di));
}

/** How far to the lace, from a place seen from the eye. */
float cave(vec3 p) {
    float pp = dot(p, p), bb = dot(gBendTo, gBendTo);
    gK = max(1.0 - 2.0 * dot(gBendTo, p) + bb * pp, 1.0e-4);
    vec3 q = gLat * ((p - gBendTo * pp) / gK);
    vec3 x = q + gAt;
    x += gWarpy * sin(0.5 * x.yzx + vec3(0.0, 1.3, 2.1) + gTide);
    x += gRipple * 0.14 * sin(2.0 * x.zxy + 2.0 * gTide + vec3(2.0, 0.0, 1.0));
    gX = x;
    vec3 s = sin(x), c = cos(x);
    gF1 = labyrinth(s, c);
    vec3 s3 = s * (3.0 - 4.0 * s * s), c3 = c * (4.0 * c * c - 3.0);
    gF2 = labyrinth(s3, c3);
    vec3 s9 = s3 * (3.0 - 4.0 * s3 * s3), c9 = c3 * (4.0 * c3 * c3 - 3.0);
    gF3 = labyrinth(s9, c9);
    float lod = gPx * length(p) / gK;                              // a pixel, measured in the labyrinth
    float wall = abs(gF1) - gWall;
    float hole = (abs(gF2) - gFat - 6.0 * lod) * 0.36;                                // the wall is a labyrinth of its own
    hole -= (1.0 - gLace) * 0.5;
    gCut = wall - hole;
    float k = 0.10, h = max(k - abs(wall - hole), 0.0) / k;
    float d = max(wall, hole) + h * h * k * 0.25;
    // Carved with its own smaller selves, with sharp crests: the coarse carving nearest to the eye, the finer in it.
    float fine = (0.55 - 1.5 * abs(gF3)) * smoothstep(0.10, 0.02, lod);
    if (lod < 0.012) {
        // Close by, the fourth generation too.
        s9 *= 3.0 - 4.0 * s9 * s9; c9 *= 4.0 * c9 * c9 - 3.0;
        fine += (0.16 - 0.45 * abs(labyrinth(s9, c9))) * smoothstep(0.012, 0.003, lod);
    }
    float carve = gFine * (0.034 * fine + 0.05 * (0.5 - 1.2 * abs(gF2 - 0.25)) * smoothstep(0.08, 0.03, lod)) * 0.50 * gK;
    // The river in the middle of each half is the smaller labyrinth once more, but this one flows.
    gF4 = labyrinth(s3 * gRun.x - c3 * gRun.y, c3 * gRun.x + s3 * gRun.y);
    d *= 0.50 * gK;                                                  // back in our own measure
    float r = sqrt(pp);
    // Room for the eye; on the drop also a clearing before the heart, so that it hangs free.
    vec2 axis = x.xy - vec2(1.5707963, 0.0);
    float room = max(gRoom - r, (gRoom * 0.95 - length(axis)) * 0.7 * gK * (1.0 - gDrop) - 2.0 * gDrop);
    float k2 = 0.35, h2 = max(k2 - abs(d - room), 0.0) / k2;
    d = max(d, room) + h2 * h2 * k2 * 0.25;
    if (gDrop > 0.0) {
        vec3 away = p - gBendTo / max(bb, 1.0e-4);
        float gap = min(length(away) - 1.62 - gKnobby * gF1, max(1.45 / sqrt(bb), 3.0) - length(away)) - 2.5 * (1.0 - gDrop);
        gSkin = gap - d;
        float k3 = 0.12, h3 = max(k3 - abs(d - gap), 0.0) / k3;
        d = max(d, gap) + h3 * h3 * k3 * 0.25;
    }
    return d - carve;
}

/** What is beyond the last wall one can make out: the labyrinth's own bands, folded over one another. */
vec3 beyond(vec3 d) {
    vec3 a = d * 2.2 + 0.15 * gAt;
    a += 0.9 * sin(a.yzx * 1.4 + 0.3 * gTide);
    a += 0.5 * sin(a.zxy * 2.6 - 0.2 * gTide);
    float g = dot(sin(a), cos(a.yzx));
    float e = abs(fract(1.5 * g) - 0.5) * 2.0;
    return ink(0.60 + 0.08 * g) * (0.03 + 0.12 * e * e) + ink(0.10 + 0.1 * g) * 0.22 * smoothstep(0.82, 1.0, e);
}

void main() {
    vec2 uv = growBirths2(view());
    float awake = 1.0 - neonQuiet();
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    float pulse = 2.0 * k0;
    float kick = clamp(neonKick(), 0.0, 1.0) * awake;
    float snare = clamp(sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)), 0.0, 1.0) * awake;
    float bass = clamp(sndLevel(SND_BASS_ATT) - 0.4, -0.3, 0.9) * awake;
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.3) * awake;
    float hats = clamp(neonSparkle() + 0.3 * sndLevel(SND_TREBLE_ATT) - 0.15, 0.0, 1.0) * awake;
    float ringAt = 0.3 + 9.0 * (1.0 - sqrt(kick));
    float ringOn = smoothstep(0.0, 0.12, kick) * pulse;

    float into = clamp(SND_BAR_PHASE, 0.0, 1.0);
    into = mix(into, smoothstep(0.0, 1.0, into), 0.4);
    float bars = SND_BAR_COUNT + into;
    float climb = SND_CLIMB, sect = SND_SECTION_GLIDE;
    gDrop = smoothstep(0.0, 0.7, SND_IN_DROP);
    vec3 clock = uSoundTimeSped * (0.4 + 1.2 * k2);
    gTide = 0.35 * clock.y;
    gFlow = 2.4 * clock.y;
    gRun = vec2(cos(1.4 * clock.y), sin(1.4 * clock.y));

    vec3 own[GC_INKS] = vec3[GC_INKS](
        vec3(1.00, 0.52, 0.10), vec3(0.96, 0.37, 0.11), vec3(0.78, 0.17, 0.42), vec3(0.62, 0.07, 0.80),
        vec3(0.38, 0.06, 0.92), vec3(0.10, 0.10, 0.86), vec3(0.02, 0.34, 0.96), vec3(0.00, 0.70, 0.92),
        vec3(0.02, 0.72, 0.60), vec3(0.10, 0.66, 0.36), vec3(0.62, 0.76, 0.14), vec3(1.00, 0.76, 0.08));
    float tone = 0.9 * (k3 - 0.5) - 0.04 + 0.020 * bars + 0.08 * sect + 0.05 * SND_CHORD_HUE + 0.14 * gDrop;
    for (int i = 0; i < GC_INKS; i++) {
        float t = float(i) / float(GC_INKS) + tone, x = fract(t) * float(GC_INKS);
        int j = int(x);
        gInk[i] = neonPal(mix(own[j % GC_INKS], own[(j + 1) % GC_INKS], x - float(j)), t);
    }
    gInk[GC_INKS] = gInk[0];

    // Which labyrinth: gyroid, I-WP, S, each fading into the next in eight bars; the drop is S.
    float which = GC_TAU * (0.125 * (bars - 1.0) + 0.33 * sect + 0.9 * (k4 - 0.5));
    vec3 w = max(vec3(0.45) + vec3(cos(which), cos(which - 2.0944), cos(which + 2.0944)), 0.0);
    w /= w.x + w.y + w.z;
    w = mix(w, vec3(0.12, 0.10, 0.78), 0.85 * gDrop * (1.0 - 1.7 * abs(k4 - 0.5)));
    float dia = 0.75 * neonForm();
    gKind = vec4(w * (1.0 - dia), dia);
    gLace = clamp(0.90 + 0.05 * climb + 0.45 * gDrop + 1.0 * (k1 - 0.5), 0.0, 1.0);
    gTorn = snare * pulse;
    gFat = clamp(0.56 - 0.035 * climb - 0.16 * gTorn - 0.75 * (k1 - 0.5), 0.10, 1.1);
    gWall = (0.26 + 0.03 * climb) * (0.5 + 1.0 * k4) * (1.0 + 0.25 * bass * pulse);
    gFull = dot(gKind, vec4(1.44, 1.07, 1.05, 1.28)) * (0.45 + 0.55 * length(gKind)) - 0.08 * bass * pulse;
    gFine = 0.2 + 1.6 * k1 + 1.0 * clamp(uFractal, 0.0, 1.0);
    gWarpy = 0.12 + 0.8 * neonFlow();
    gRipple = neonChaos();

    // Down the winding channel of the gyroid's one half, a little to the side of the river in it.
    float way = 1.9 * bars * (0.5 + 1.0 * k2) + 0.35 * clock.y;
    float turn_ = way;
    vec3 mid = vec3(1.5707963 + 0.42 * sin(turn_), -0.42 * cos(turn_), turn_);
    vec3 fore = normalize(vec3(0.10 * cos(turn_ + 0.5), 0.10 * sin(turn_ + 0.5), 1.0));
    gAt = mid;
    gLat = mat3(1.0);
    float roll = 0.35 * sin(0.37 * bars) + 0.5 * gDrop * sin(0.6 * bars);
    float yaw = 0.35 * sin(0.53 * bars + 0.4), pitch = 0.28 * sin(0.41 * bars + 2.0);
    vec3 rt = normalize(cross(vec3(sin(roll), cos(roll), 0.0), fore));
    vec3 up = cross(fore, rt);
    vec3 fw = normalize(fore + yaw * rt + pitch * up);
    rt = normalize(cross(up, fw));
    up = cross(fw, rt);
    float narrow = clamp(uSceneView.x, 0.42, 1.0);
    float focal = uCamFocal * mix(0.80, 1.0, gDrop) * exp2(0.9 * (0.5 - k5)) * mix(0.75, 1.0, smoothstep(0.42, 1.0, narrow)) * (1.0 + 0.12 * uCamDolly);
    vec3 rd = normalize(mat3(rt, up, fw) * (uCamBasis * vec3(uv, focal)));
    gPx = 1.0 / (uResolution.y * focal);

    // Where the turned space has its heart. Far off to one side in the verse, before us on the drop.
    float curve = (0.10 + 0.10 * bass * pulse + 0.022 * climb) * (1.0 - gDrop);
    vec3 side = normalize(fw + 0.8 * rt * sin(0.6 * bars) + 0.6 * up * cos(0.45 * bars));
    vec3 drawn = normalize(fw + 0.10 * rt * sin(0.9 * bars) * 2.2 + 0.20 * up * cos(0.7 * bars));
    // We fall to it, come into it, and are borne out again, once in four bars.
    float off = 2.55 + 1.15 * cos(0.25 * GC_TAU * (bars - 9.9)) - 0.2 * bass * pulse;
    gBendTo = mix(side * curve, drawn / off, gDrop * gDrop * (3.0 - 2.0 * gDrop) * 0.999);
    gKnobby = 0.05 + 0.28 * k0 + 0.15 * bass * pulse;
    gRoom = 0.55 + 0.35 * uFrontLayer;

    float most = clamp(uSteps * 0.9, 40.0, float(GC_STEPS));
    float reach = 26.0;
    float t = 0.25, keep = 0.0, stage = 0.0;
    vec3 n = vec3(0.0), in_ = vec3(0.0), p = vec3(0.0), hitX = vec3(0.0), rivers = vec3(0.0);
    float f1 = 0.0, f2 = 0.0, f3 = 0.0, f4 = 0.0, lost = 0.0, k = 1.0, cut = 0.0, skin = 0.0;
    vec3 warm = ink(0.02), cold = ink(0.55), foam = ink(0.12);
    for (float i = 0.0; i < most + 4.0; i++) {
        // One place in the program where the field is read: the march, then four taps for the way the wall faces.
        vec3 e = vec3(0.0);
        if (stage > 0.0) {
            float j = stage - 1.0;
            e = vec3(mod(j, 2.0), mod(floor(0.5 * j), 2.0), mod(j + floor(0.5 * j), 2.0)) * 2.0 - 1.0;
        }
        p = rd * t + e * keep;
        float d = cave(p);
        if (stage > 0.0) {
            n += e * d;
            in_ += e * gF1;
            stage += 1.0;
            if (stage > 4.5) break;
            continue;
        }
        if (d < 0.8 * gPx * t + 0.0006 || i >= most - 1.0) {
            f1 = gF1; f2 = gF2; f3 = gF3; f4 = gF4; k = gK; cut = gCut; skin = gSkin; hitX = gX;
            lost = smoothstep(3.0, 12.0, d / (gPx * t));
            keep = 1.2 * gPx * t + 0.0012;
            stage = 1.0;
            continue;
        }
        float go = min(d, 0.30 + 0.08 * t);
        // Spawn: light that stands inside the small labyrinths.
        if (uSpawn > 0.0) {
            go = min(go, 0.10 + 0.03 * t);
            float swell = 0.5 + 0.5 * sin(gX.x + gX.y + gX.z - gFlow);
            rivers += (gF1 > 0.0 ? warm : cold) * 0.8 * uSpawn * smoothstep(-0.10, 0.15, abs(gF2) - gFull) * (0.3 + swell) * go * exp(-0.10 * t) * smoothstep(0.5, 2.2, t);
        }
        t += go;
        if (t > reach) break;
    }
    // One deep colour far off, a breath of either river in it.
    vec3 haze = ink(0.70);
    haze = haze * haze * 0.10 * (1.0 + 1.2 * uBackLayer) + beyond(rd) * 0.35;
    vec3 col = haze;
    if (stage > 0.0) {
        n = unitOr(n, -rd);
        in_ = normalize(in_ + 1.0e-5);
        bool ours = f1 > 0.0;
        in_ = ours ? in_ : -in_;                                      // toward the river of this half
        float facing = min(abs(dot(n, rd)), 1.0), lod = gPx * t / k;
        // Two families of hue, and nothing else: warm stone round the one river, cold round the other.
        float shift = 0.045 * sin(dot(hitX, vec3(0.5, 0.3, 0.4))) + 0.035 * f2;
        vec3 stone = ink((ours ? 0.985 : 0.565) + shift);
        vec3 light = ours ? warm : cold, bright = ours ? foam : ink(0.63);
        stone = mix(vec3(dot(stone, vec3(0.33))), stone, 0.85);
        // The stone lies in beds, cut across by the caves, and between some of them runs a vein of crystal.
        float beds = 3.2 * hitX.y + 1.4 * hitX.x + 0.9 * f1 + 0.25 * f2, wideBed = 6.0 * lod;
        float bed = fract(sin(floor(beds) * 12.9898) * 43758.5453), next = fract(sin(floor(beds + 1.0) * 12.9898) * 43758.5453), in4 = fract(beds);
        float layer = mix(0.5, mix(bed, next, smoothstep(1.0 - 0.06 - wideBed, 1.0, in4)), smoothstep(0.35, 0.06, lod));
        float vein = smoothstep(0.07 + wideBed, 0.0, abs(in4 - 0.5)) * step(0.62, bed) * smoothstep(0.10, 0.02, lod);
        stone *= 0.62 + 0.76 * layer;
        // Dark where it is hollow: in the thickness of the wall, and in the bottom of every groove.
        float depth = clamp(abs(f1) / max(gWall, 0.05), 0.0, 1.2);
        float sawn = smoothstep(0.86, 0.80, depth);                     // where the wall is cut through one sees its beds
        float hollow = mix(1.0, 0.55 + 0.45 * smoothstep(0.0, 0.8, depth), sawn);
        float groove = smoothstep(0.75, 0.05, abs(f3)) * smoothstep(0.10, 0.02, lod) + 0.5 * smoothstep(0.02, 0.10, lod);
        hollow *= 0.45 + 0.75 * groove;
        // The river lights its walls, and the light runs along with its swells.
        float swell = 0.5 + 0.5 * sin(hitX.x + hitX.y + hitX.z - gFlow);
        vec3 cell = floor(hitX / 3.1415927 + 0.5);
        float note = sndChroma(mod(cell.x * 5.0 + cell.y * 7.0 + cell.z * 3.0, 12.0));
        vec3 mid3 = 1.0 - smoothstep(0.30, 0.48, abs(fract(hitX / 3.1415927 + 0.5) - 0.5));
        note *= note * awake * mid3.x * mid3.y * mid3.z;
        float ring = exp(-1.3 * (t - ringAt) * (t - ringAt)) * ringOn;
        // The river lies along the bottom of its half: light in threads that run, brightest in midstream.
        float lay = in_.y + 0.04 * sin(3.0 * (hitX.x + hitX.z) - 1.5 * gFlow);
        float bank = smoothstep(0.52, 0.66, lay) * smoothstep(0.25, 0.8, depth), midst = smoothstep(0.60, 0.97, lay);
        float seen = smoothstep(0.16, 0.03, lod);
        float thread = pow(0.5 + 0.5 * sin(13.0 * in_.x + 5.0 * f4 + 0.6 * sin(2.0 * hitX.z)), 4.0) * seen + 0.3 * (1.0 - seen);
        thread = mix(thread, 0.35 * thread + 0.9 * pow(0.5 + 0.5 * sin(47.0 * in_.x + 9.0 * f4 + 4.0 * f2), 5.0), smoothstep(0.012, 0.004, lod));
        thread += 0.7 * smoothstep(0.22 + 5.0 * lod, 0.0, abs(f4)) * seen;
        // It lights the walls from below: strongest by the water, and under the vault.
        float below = (0.5 - 0.5 * n.y) * (0.35 + 0.65 * smoothstep(-1.0, 0.5, in_.y)) + 0.5 * smoothstep(0.0, 0.6, in_.y);
        float shine = below * (0.35 + 0.65 * swell * swell + 0.45 * mids * pulse + 0.9 * note + 1.0 * ring);
        // On the drop the ball is lit from its heart, by the other river; from without it has only a little light on it.
        float in2 = length(p - drawn * off), deep = gDrop * smoothstep(1.75, 0.55, in2);
        col = stone * mix(vec3(0.5), light, 0.6) * shine * hollow * 0.70 + stone * hollow * 0.10;
        // Agate in the cut: thin bands from one half's colour over to the other's.
        float rings = depth * 7.0 + 0.5 * f3 + 0.4 * sin(3.0 * hitX.x), wideRing = 7.0 * lod / max(gWall, 0.05);
        float band = mix(0.4, smoothstep(0.0, 0.16 + wideRing, fract(rings)) * smoothstep(1.0, 0.45, fract(rings)), smoothstep(0.7, 0.2, wideRing));
        vec3 agate = mix(ink(0.72), mix(light, bright, bed), band) * (0.10 + 0.55 * band) * (0.30 + 0.9 * shine + 0.5 * sqr(1.0 - facing));
        col = mix(col, agate * (0.42 + 0.5 * layer), sawn);
        col += bright * vein * hollow * (0.05 + 0.35 * shine + 0.4 * hats * pulse);
        vec3 h = normalize(in_ - rd);
        col += light * pow(max(dot(n, h), 0.0), 70.0) * hollow * (0.25 + 0.35 * swell + 0.6 * hats * pulse);
        // Light that comes through from the other half, along the edges of the holes.
        float edge = smoothstep(0.14 + 3.0 * lod, 0.0, abs(cut)) * smoothstep(1.0, 0.75, depth) * 0.6;
        col += (ours ? cold : warm) * edge * (0.12 + 0.30 * gTorn + 0.2 * ring);
        col += cold * deep * deep * (0.30 + 0.7 * smoothstep(0.9, 0.2, depth)) * (0.8 + 0.6 * bass * pulse + 0.5 * mids);
        col += bright * pow(1.0 - facing, 3.0) * hollow * (0.30 + 0.25 * swell);
        vec3 water = light * light * (0.35 + 0.45 * swell + 0.35 * midst);
        water += mix(bright, vec3(1.0, 0.95, 0.82), 0.15 + 0.45 * midst) * thread * (0.22 + 0.75 * midst) * (0.6 + 0.7 * swell);
        col = mix(col, water * (1.0 + 0.6 * bass * pulse + 0.9 * note + 1.2 * ring + 0.4 * hats * pulse), bank);
        float fog = 1.0 - exp(-0.018 * t * t * (1.0 - 0.7 * gDrop));
        col = mix(col, haze, max(fog, lost));
    }
        float hot = dot(rivers, vec3(0.33));
    rivers += vec3(1.0, 0.92, 0.80) * 0.35 * hot * hot;                                     // the thick of the stream runs white
    col = col * exp(-1.5 * hot) + 1.1 * rivers / (1.0 + 0.45 * max(rivers.r, max(rivers.g, rivers.b)));
    col *= mix(1.0, neonGlow(), 0.7);
    float grey = dot(col, vec3(0.3, 0.5, 0.2));
    col = max(mix(vec3(grey), col, 0.92), 0.0);
    col = col / (1.0 + 0.30 * max(col.r, max(col.g, col.b)));
    fragColor = vec4(neonFinish(col, 1.35), 1.0);
}

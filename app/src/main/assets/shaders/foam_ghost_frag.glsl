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
//#include lib_sdf3
//#include lib_foam

// Foam Ghost: a translucent body cut into slices that hang apart in the air, light shining out of the slits. On every cut
// face the section is drawn, rooms inside rooms; through each slice one sees the next, and smoke stands between them.
//
// FRACTAL: the Mandelbox. A point is folded back at the walls of a box, turned inside out at a sphere, enlarged, and the
// same again. The relief is its surface, the drawings are its sections, the smoke is the distance to it.
//
// ---- audio ------------------------------------------------------------------
//
//   bass         the slits open and the slices stand apart
//   kick         a front of light runs through the stack, slice after slice
//   snare        the slices slip sideways over one another, and slide back
//   hats         the outlines glint
//   notes        the contour lines in the sky are twelve to an octave, each lights with its note
//   mids         the smoke thickens
//   verse        the cuts move on through the body, the box folds over, and each bar has its own place to look from
//   build        a bar for each thing: the block is cut, the slices twist, they spread to a cone, the eye dives in
//   drop         inside: a corridor of roses without an end, each slice turned against the last, a light far down the axis
//
// ---- controls ---------------------------------------------------------------
//
//   PULSE Shock, TEXTURE Etching, FLOW Haunting, TONE Mist to neon, BUILD Rooms, SPACE Slices
//
// Speed runs the clocks. Complexity (Morph) turns the box as it folds, Warp and Turbulence make the cuts wave,
// Intensity the light. Spawn moves the walls of the box, Fractal cuts the smaller rooms, Front layer how solid the
// slices are, Back layer the sky, Detail (steps) how far the eye follows the light.
//
// Written from the known formula (Tom Lowe, 2010); no code was taken from any published shader.

#define GH_TAU 6.2831853
#define GH_INKS 24
#define GH_STEPS 110

vec3 gInks[GH_INKS];
float gHue;
float gScale;
float gInner;    // the inner sphere's square
float gWall;     // where the box folds
mat3 gTurn;
float gFit;      // brings the box to one size, whatever its scale
vec3 gNorm;      // across the slices
vec3 gAx;
vec3 gAy;
float gEndless;  // 0 one box .. 1 a corridor of them, each the last one mirrored
float gBore;     // a hole down the axis
float gTele;     // how much each slice is larger than the one behind it
float gGap;
float gGo;
float gThick;
float gCap;      // nothing of the body is left in front of this
float gTwist;
float gSlip;
float gWave;
float gTime;
int gRooms;
float gSect;     // at the point met: how far from the box, how far from its slice's faces, which slice, how far to the next
float gFace;
float gId;
float gRoomTo;
vec4 gTrap;      // how near the orbit came: to the middle, to a wall's plane, to the axis, and when it left

float ghSat(float x) { return clamp(x, 0.0, 1.0); }
mat2 ghRot(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }

void ghMix() {
    for (int i = 0; i < GH_INKS; i++) {
        float t = float(i) / float(GH_INKS);
        float h = gHue + 0.10 * sin(GH_TAU * 2.0 * t) + 0.33 * smoothstep(0.28, 0.38, t) * smoothstep(1.0, 0.94, t) + 0.20 * smoothstep(0.66, 0.74, t) * smoothstep(1.0, 0.94, t);
        vec3 c = 0.5 + 0.5 * cos(GH_TAU * (vec3(0.0, 0.34, 0.66) + h));
        c = mix(c, c * c * (3.0 - 2.0 * c), 0.75);
        gInks[i] = mix(c, pal(h), mix(0.28, 0.85, clamp(uPalLutMix, 0.0, 1.0)));
    }
}

vec3 ghInk(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 24.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0), c = max(1.0 - abs(x - 8.0 - k), 0.0), d = max(1.0 - abs(x - 12.0 - k), 0.0), e = max(1.0 - abs(x - 16.0 - k), 0.0), f = max(1.0 - abs(x - 20.0 - k), 0.0);
    a.x += max(x - 23.0, 0.0);
    return mat4x3(gInks[0], gInks[1], gInks[2], gInks[3]) * a + mat4x3(gInks[4], gInks[5], gInks[6], gInks[7]) * b + mat4x3(gInks[8], gInks[9], gInks[10], gInks[11]) * c + mat4x3(gInks[12], gInks[13], gInks[14], gInks[15]) * d + mat4x3(gInks[16], gInks[17], gInks[18], gInks[19]) * e + mat4x3(gInks[20], gInks[21], gInks[22], gInks[23]) * f;
}

/** The box: the distance to it, as far as a detail of the size `fine` can be seen. */
float ghBox(vec3 p, int most, float fine) {
    p *= gFit;
    fine *= gFit;
    vec3 z = p;
    float dr = 1.0;
    gTrap = vec4(1e3, 1e3, 1e3, 0.0);
    for (int i = 0; i < most; i++) {
        z = clamp(z, -gWall, gWall) * 2.0 - z;
        float r2 = dot(z, z);
        gTrap.x = min(gTrap.x, r2);
        float k = r2 < gInner ? 1.0 / gInner : (r2 < 1.0 ? 1.0 / r2 : 1.0);
        z = gTurn * (z * k) * gScale + p;
        dr = dr * k * abs(gScale) + 1.0;
        gTrap.y = min(gTrap.y, abs(z.x + 0.4 * z.y));
        gTrap.z = min(gTrap.z, length(z.xy));
        gTrap.w += exp(-0.35 * dot(z, z));
        if (dr * fine > 1.0 || dot(z, z) > 900.0) break;
    }
    return (length(z) - abs(gScale - 1.0) * gWall) / (dr * gFit);
}

/** The box in slices: every slice is turned and slipped a little further than the one before. */
float ghMap(vec3 p, float fine, bool sky) {
    float along = dot(p, gNorm);
    vec3 side = p - gNorm * along;
    float u = (along + gWave * sin(1.3 * side.x + gTime) * sin(1.1 * side.y - 0.7 * gTime)) / gGap - gGo;
    gId = floor(u);
    float w = abs(u - gId - 0.5);
    gFace = (w - 0.5 * gThick) * gGap;
    gRoomTo = (0.5 - w) * gGap + 0.02 + 2.0 * fine;
    if (gEndless > 0.5) along = abs(mod(along - 2.1, 8.4) - 4.2) - 2.1;
    else gFace = max(gFace, along - gCap);
    // The hole is a flower, and turns with its slice.
    float bent = atan(dot(side, gAy), dot(side, gAx) + 1e-6) - gTwist * gId;
    gFace = max(gFace, (gBore * (1.0 + 0.26 * cos(6.0 * bent)) - length(side)) * 0.75);
    if (sky) gId = 0.0;
    float a = gTwist * gId;
    float c = cos(a), s = sin(a);
    // Round the axis across the slices (Rodrigues), so that a cut stays a cut.
    float k = clamp(1.0 - gTele * gId, 0.4, 1.8);
    vec3 q = (side * c + cross(gNorm, side) * s) * k + gNorm * along;
    q += gSlip * (mod(gId, 2.0) - 0.5) * vec3(gNorm.y, gNorm.z, -gNorm.x);
    gSect = ghBox(q, gRooms, fine) / max(k, 1.0);
    return max(gSect, gFace);
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = ghSat(uKnob[0]), k1 = ghSat(uKnob[1]), k2 = ghSat(uKnob[2]);
    float k3 = ghSat(uKnob[3]), k4 = ghSat(uKnob[4]), k5 = ghSat(uKnob[5]);
    float kick = ghSat(sndShaped(SND_KICK_ENV));
    float snare = ghSat(sndShaped(SND_SNARE_ENV));
    float hat = ghSat(0.7 * sndShaped(SND_HAT_ENV) + 0.35 * sndLevel(SND_TREBLE_ATT));
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2);
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2);
    float bt = uSoundTimeSped.x, mt = uSoundTimeSped.y;

    float state = floor(SND_SECTION_STATE + 0.5);
    float phase = ghSat(SND_BAR_PHASE);
    float ease = smoothstep(0.0, 0.42, phase);
    float bars = SND_BAR_COUNT + ease;
    float on2 = SND_IN_BUILD;
    float drop = SND_IN_DROP;
    float turned = drop;
    float verse = 1.0 - max(on2, turned);
    float step_ = 4.0 - abs(mod(SND_CLIMB, 8.0) - 4.0);

    gHue = 0.60 + 0.9 * (k3 - 0.5) + 0.010 * mt + 0.10 * verse * sin(1.5708 * bars) + 0.12 * SND_CLIMB + 0.21 * SND_SECTION_GLIDE + 0.74 * turned;
    ghMix();

    // The box: its scale is below minus one, so each room is the last one turned round; the further below, the more broken.
    float fold = sin(1.2566 * bars + 0.9 * SND_SECTION_GLIDE + 0.05 * mt);
    gScale = -1.62 - 0.22 * fold - 0.9 * (k4 - 0.5) - 0.40 * turned;
    gInner = clamp(0.25 + 0.14 * (0.4 + k0) * (bass - 0.4) + 0.06 * sin(0.17 * mt), 0.06, 0.8);
    gWall = 1.0 + 0.10 * sin(0.8 * bars + 1.0) + 0.06 * uSpawn;
    gFit = 0.85;
    float tw = 0.16 * sin(0.11 * mt + 1.5708 * bars) + 0.45 * uMorph + 0.10 * k2;
    float place = 1.5708 * bars + 0.6 * SND_SECTION_GLIDE;
    // The slices lie across an axis of the box, now the one through its faces, now the one through its corners, and it
    // folds with a turn about the same axis: so every section is a rose, of four or of three and six.
    float corner = mix(smoothstep(-0.25, 0.25, sin(place + 0.9)), 1.0, max(on2, 0.0));
    corner = mix(corner, smoothstep(-0.2, 0.2, sin(1.5708 * bars + 0.6)), turned);
    gNorm = normalize(mix(vec3(0.0, 0.0, 1.0), vec3(1.0), corner));
    vec3 g = gNorm * sin(tw);
    float c1 = cos(tw);
    vec3 h = gNorm * (1.0 - c1);
    gTurn = mat3(gNorm.x * h + vec3(c1, g.z, -g.y), gNorm.y * h + vec3(-g.z, c1, g.x), gNorm.z * h + vec3(g.y, -g.x, c1));

    // The eye goes round the body, now far off, now between two sheets; in the drop it is where the shells begin.
    float way = 0.16 * mt + 0.9 * place + 0.12 * (uCamTravel - uTime) + 0.5 * SND_CLIMB;
    float off = mix(0.32 + 0.30 * sin(place + 0.4), 0.30 + 0.25 * sin(1.2566 * step_ + 0.6), on2) + 0.08 * sin(0.23 * bt);
    float narrow = mix(1.25, 1.0, smoothstep(0.45, 1.0, clamp(uSceneView.x, 0.4, 1.0)));
    float dist = mix(4.3 + 1.2 * sin(place + 2.2), 5.6 - 0.75 * step_, on2) * narrow * (1.0 - 0.18 * uCamDolly);
    vec3 ax = normalize(cross(gNorm, vec3(0.3, -0.7, 0.2)));
    vec3 ay = cross(gNorm, ax);
    gAx = ax;
    gAy = ay;
    vec3 ro = dist * (cos(off) * gNorm + sin(off) * (cos(way) * ax + sin(way) * ay));
    vec3 ta = 0.25 * (sin(0.21 * mt) * ax + sin(0.17 * mt) * ay);
    // The build ends with a dive to the axis, and in the drop the eye goes on along it.
    float dive = on2 * smoothstep(3.0, 4.0, step_);
    ro = mix(ro, gNorm * 2.2, dive);
    vec3 seat = gNorm * -(1.1 * bars + 0.30 * mt) + 0.10 * (sin(0.13 * mt) * ax + cos(0.11 * mt) * ay);
    ro = mix(ro, seat, turned);
    ta = mix(ta, seat - gNorm + (0.16 + 0.22 * sin(0.7854 * bars)) * (cos(way) * ax + sin(way) * ay), turned);
    vec3 fw = normalize(ta - ro);
    vec3 rt = normalize(cross(ay, fw));
    vec3 up = cross(fw, rt);
    vec3 v = uCamBasis * normalize(vec3(uv, uCamFocal * mix(1.05, 0.62, drop)));
    v.xy = ghRot(0.25 * sin(0.19 * mt) + 0.4 * SND_CLIMB) * v.xy;
    vec3 rd = normalize(mat3(rt, up, fw) * v);
    float px = 2.0 / (uResolution.y * max(uCamFocal, 0.2));

    gCap = mix(0.75 + 0.85 * sin(place + 1.2) + 0.12 * sin(0.3 * bt), 2.6 - 0.45 * step_, on2);
    gEndless = step(0.03, turned);
    gBore = turned * (0.34 + 0.45 * k0 * (bass - 0.4)) + on2 * 0.40 * smoothstep(3.0, 4.0, step_) + 0.22 * verse * smoothstep(0.2, 0.9, sin(place + 2.0));
    gTele = on2 * 0.16 * smoothstep(2.0, 3.0, step_) + turned * 0.05 * sin(0.7854 * bars);
    gGap = mix(0.55, 1.6, k5) * mix(1.0, 0.65 + 0.45 * smoothstep(2.0, 3.0, step_), on2);
    gGo = 0.35 * bars + (0.06 + 0.20 * k2) * mt;
    float cutting = mix(1.0, smoothstep(0.0, 1.0, SND_CLIMB), on2);
    gThick = 1.0 - cutting * clamp(mix(0.42, 0.62, turned) + (0.06 + 0.85 * k0) * (bass - 0.4) + 0.26 * (k0 - 0.5) + 0.32 * k0 * k0 * kick, 0.12, 0.85);
    gTwist = (0.10 + 0.5 * k2 * k2) * sin(place + 0.3 * mt) * verse + on2 * 0.45 * smoothstep(1.0, 2.0, step_) + turned * (0.26 + 0.16 * sin(0.7854 * bars));
    gSlip = 1.1 * snare * k0;
    gWave = 0.10 * k2 + 0.45 * clamp(uWarp + uTurbulence, 0.0, 2.0);
    gTime = 0.4 * mt;
    gRooms = 3 + int(3.4 * k1 + 2.0 * clamp(uFractal, 0.0, 1.0));

    vec3 sun = normalize(vec3(0.5, 0.8, 0.35));
    vec3 col = vec3(0.0);
    float thru = 1.0;
    float FAR = 15.0;
    float t = 0.3;
    int most = int(clamp(uSteps * 1.25, 60.0, float(GH_STEPS)));
    int mode = 0;      // 0 on the way, 1 to 4 feeling the surface, 5 the sky
    int skins = 0;
    bool within = false;
    float mist = 0.0;
    float used = 0.0;
    vec3 n = vec3(0.0), hp = ro;
    float sect = 0.0, face = 0.0, id = 0.0;
    vec4 trap = vec4(0.0);
    float front = 9.0 * (1.0 - kick) - 3.0;
    // One loop for all of it: the way, the four touches that give a surface its slope, the light, and on through it.
    for (int i = 0; i < GH_STEPS; i++) {
        if (mode == 0 && (t > FAR || i >= most - 6 || skins > 2)) mode = 5;
        float fine = px * t;
        vec3 e = vec3(0.0);
        if (mode > 0 && mode < 5) e = 0.5773 * (2.0 * vec3(float(((mode + 2) >> 1) & 1), float(((mode - 1) >> 1) & 1), float((mode - 1) & 1)) - 1.0);
        vec3 p = mode == 0 ? ro + rd * t : (mode < 5 ? hp + e * (2.0 * fine + 0.001) : rd * 3.4 + 0.45 * sin(2.0 * rd.zxy + 0.2 * mt));
        float d = ghMap(p, mode == 5 ? px * 3.4 : fine, mode == 5);
        if (mode == 0) {
            float eps = 0.0012 + 0.7 * fine;
            if (within) {
                // Inside a slice: walk on until it is left.
                if (d > eps) within = false;
                t += max(0.07, abs(d));
                continue;
            }
            float go = min(d * 0.9, gRoomTo);
            mist += thru * exp(-5.0 * max(gSect, 0.0)) * go;
            used += 1.0;
            if (d < eps) {
                mode = 1;
                hp = p;
                n = vec3(0.0);
                sect = gSect; face = gFace; id = gId; trap = gTrap;
                continue;
            }
            t += max(go, 0.3 * eps);
            continue;
        }
        if (mode < 4) { n += e * d; mode++; continue; }
        float oct = log2(max(gSect, 1e-4)) * 6.0 - 0.10 * bt;
        float note = mod(floor(oct), 12.0);
        float chroma = sndChroma(mod(note * 5.0, 12.0));
        if (mode == 5) {
            // The sky: a far section of the same body, and round it the contour lines of the distance to it.
            float wide = px * 3.4;
            float in_ = smoothstep(2.0 * wide, 0.0, gSect);
            float lw = clamp(wide / max(gSect, 1e-4) * 10.0, 0.08, 1.0);
            float cont = smoothstep(lw, 0.0, abs(fract(oct) - 0.5)) * min(0.12 / lw, 1.0);
            float ring = abs(fract(2.5 * sqrt(gTrap.x) + 0.04 * bt) - 0.5) * 2.0;
            vec3 c = mix(ghInk(0.52), ghInk(0.85), ring) * in_ * (0.05 + 0.28 * ring * ring);
            c += ghInk(0.10 + 0.03 * note) * (1.0 - in_) * (0.07 + cont * (0.30 + 1.6 * chroma * chroma));
            col += thru * c * (1.0 + 0.8 * uBackLayer);
            break;
        }
        // The fourth touch: the slope is known, so light it.
        n = normalize(n + e * d + 1e-6);
        float ndv = clamp(-dot(n, rd), 0.0, 1.0);
        float key = max(dot(n, sun), 0.0);
        float back = max(dot(n, vec3(-sun.x, -0.2, -sun.z)), 0.0);
        float fr = pow(1.0 - ndv, 3.0);
        float hue = 0.19 * id;
        bool cutFace = face > sect;
        float wide = 1.2 * fine;
        float tr = sqrt(trap.x);
        float ring = abs(fract(tr * mix(1.2, 5.0, k1) + 0.05 * bt) - 0.5) * 2.0;
        float vein = exp(-(14.0 + 30.0 * k1) * trap.y);
        float lit = 2.4 * k0 * exp(-0.8 * (id - front) * (id - front)) * step(0.02, kick);
        vec3 c;
        float a;
        if (cutFace) {
            // A cut face: the section, and the light of the slit on it.
            vec3 room = ghInk(hue + 0.02 + 0.5 * tr) * (0.05 + 0.34 * smoothstep(0.1, 0.8, tr)) * (1.0 - 0.7 * ring);
            c = (room + ghInk(hue + 0.42 + 0.12 * trap.w) * 1.5 * ring * ring * ring) * (0.5 + 0.5 * ndv);
            c += vec3(1.0, 0.94, 0.84) * pow(ring, 9.0) * 0.45;
            c += ghInk(hue + 0.72) * vein * (0.20 + 0.5 * k1);
            float line = smoothstep(0.10, 0.45, sect / wide);
            c += mix(ghInk(hue + 0.60), vec3(1.0, 0.92, 0.78), 0.45) * line * (0.9 + 1.0 * hat);
            c *= 0.9 + lit;
            a = 0.85;
        } else {
            // The body's own skin, lit from outside and out of the slits.
            float slit = exp(-max(-face, 0.0) / (0.012 + 0.022 * gGap));
            // Strata: thin layers all through the slice, coloured in turn, and between them lines of light.
            float bed = -face / gGap * mix(8.0, 26.0, k1) + 0.8 * tr;
            float strata = abs(fract(bed) - 0.5) * 2.0;
            float blur = clamp(fine / gGap * 40.0, 0.12, 1.0);
            float seam = smoothstep(1.0 - 2.0 * blur, 1.0, strata) * min(0.2 / blur, 1.0);
            float shade = 1.0 / (1.0 + 0.07 * used);
            c = mix(ghInk(hue + 0.74 + 0.15 * tr), ghInk(hue + 0.12 + 0.05 * floor(bed)), 0.75 * ring) * (0.04 + 1.05 * key * key + 0.10 * ndv) * smoothstep(0.05, 0.75, tr);
            c += ghInk(hue + 0.10) * back * 0.35;
            c += ghInk(hue + 0.32) * vein * 0.6 + ghInk(hue + 0.18) * seam * (0.35 + 0.6 * hat);
            c *= shade * 1.5;
            c += mix(ghInk(hue + 0.60), vec3(1.0, 0.92, 0.78), 0.6) * slit * (0.8 + 0.7 * bass + lit);
            c += ghInk(hue + 0.15) * fr * 0.25;
            a = 0.80 + 0.15 * fr;
        }
        a = clamp(a * mix(0.75, 1.15, k3) * (1.0 + 0.25 * uFrontLayer), 0.2, 0.96);
        float far = exp(-0.012 * t * t);
        c = mix(ghInk(0.12) * 0.12, c, far);
        c *= 0.25 + 0.75 * smoothstep(0.1, 1.1, t);
        col += thru * a * c;
        thru *= 1.0 - a;
        skins++;
        used *= 0.5;
        within = true;
        t += 0.10;
        mode = thru < 0.03 ? 5 : 0;
    }
    col += thru * ghInk(0.72) * pow(max(-dot(rd, gNorm), 0.0), 90.0) * turned * (0.4 + 0.9 * bass);
    float haze = 1.0 - exp(-mist * (0.05 + 0.35 * mids + 0.25 * k2) * mix(1.6, 0.6, k3));
    col = mix(col, mix(ghInk(0.12), ghInk(0.68), 0.5 + 0.5 * sin(1.5 * mist + 0.3 * mt)) * 0.75, 0.55 * haze);
    col *= 0.55 + 0.45 * clamp(uIntensity, 0.0, 2.0);
    col = max(mix(vec3(dot(col, vec3(0.299, 0.587, 0.114))), col, 1.22), 0.0);
    col = 1.0 - exp(-1.75 * col);
    col = mix(col, col * col * (3.0 - 2.0 * col), 0.7);
    fragColor = vec4(grade(col), 1.0);
}

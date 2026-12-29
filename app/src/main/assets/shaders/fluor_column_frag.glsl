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
//#include lib_strata
//#include lib_fluor

// Fluor Column: a hall of columns of glowing fluid, all rolling rings, that fan out into one floor and one vault.
//
// Family: Taylor-Couette flow, the fluid between two turning cylinders. Driven gently it breaks into rings that roll
// against one another; harder, the rings go wavy; then forks climb through them and leave spirals; then every ring is a
// chain of smaller rolls, and each of those again. The forks are the zeros of a complex sine wrapped round the column,
// so rings above and spirals below join without a seam. Dye laid in the fluid is wound up by the rolling.
//
// ---- audio ------------------------------------------------------------------
//
//   bass         its clock lifts the rings up the column; its level swells the rolls
//   kick         a pulse of light and girth runs up the column
//   snare        the small rolls stand out and sink back
//   mids         turn the column and carry the waves round it; their level deepens the waves
//   hats         the dye lines glint
//   notes        each small roll round a ring is a note, and lights when it sounds
//   build        bar by bar: waves, then forks and spirals, then rolls within the rolls
//   drop         the hall flies apart and the near column opens into five strands winding round the eye, each a column of its own
//   section      the hues
//
// ---- controls ---------------------------------------------------------------
//
//   PULSE Surge, TEXTURE Eddies, FLOW Waves, TONE Dye, BUILD Rolls, SPACE Nearness
//
// Speed runs the clocks. Morph brings the forks and spirals, Warp and Turbulence bend the column, Formula twists it,
// Spawn and Fractal raise the smaller rolls, Front layer lights the creases, Back layer the far haze, Soft shadows darken
// the creases' sides, Escape colour spreads the hues round the column, Detail the search.
//
// Written from the flow's own geometry; no code was taken from any published shader.

#define CL_TAU 6.2831853
#define CL_STEPS 96
#define CL_INKS 12

vec3 gInk[CL_INKS];
float gOpen;                // from one column to five strands
float gApart, gTop;         // between two columns; from the middle to the vault, and to the floor
float gTwist, gFace;        // how the strands wind, and which way their gap faces
float gLift, gTurn;
float gWave, gWaveAt;
float gFork, gForkAt;       // the height the forks have reached, and where round the column
float gRoll, gSmall, gFine;
float gSee, gSeeFine;       // the small rolls melt together before they grow finer than the picture
float gBend, gBendAt;
float gPulse, gPulseOn;

float oAcross, oSpin, oAlong, oTiny, oHeight, oStrand, oRim, oGroin;

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0), c = max(1.0 - abs(x - 8.0 - k), 0.0);
    a.x += max(x - 11.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}

/** The distance to the fluid, near enough: a column whose skin is rolls upon rolls. */
float fluid(vec3 p) {
    float y = p.y;
    p.xz += gBend * vec2(sin(0.55 * y + gBendAt), cos(0.47 * y - gBendAt));
    float R = 1.0, lay = 1.0;
    vec2 cell = floor(p.xz / gApart + 0.5), q = p.xz - gApart * cell;
    float groin = 0.5 * gApart - max(abs(q.x), abs(q.y)), odd = mod(cell.x + 3.0 * cell.y, 5.0);
    oStrand = odd;
    if (gOpen > 0.001) {
        float turn = gTwist * y + gFace, a = atan(q.y, q.x) - turn, n = floor(a / (CL_TAU / 5.0) + 0.5), c = gOpen * 2.5, w = n * CL_TAU / 5.0 + turn;
        q -= c * vec2(cos(w), sin(w));
        // Seen from its own axis a strand turns as it winds.
        q = vec2(q.x * cos(w) + q.y * sin(w), q.y * cos(w) - q.x * sin(w));
        oStrand = mod(n + odd, 5.0);
        R = mix(1.0, 0.86, gOpen);
        y += 0.37 * mod(n, 5.0) * gOpen;
        lay = 1.0 / sqrt(1.0 + c * c * gTwist * gTwist);
    }
    // The shaft runs into the floor and the vault by a wide hollow curve, so the columns fan out and meet.
    float r = length(q), side = gTop - abs(p.y), a = r - 0.80 * R;
    const float FAN = 2.5;
    float body = max(FAN, min(a, side)) - length(max(FAN - vec2(a, side), 0.0));
    if (body > 1.25) return (body - 1.05) * lay;
    float th = atan(q.y, q.x) + gTurn + 1.3 * odd;
    // How far along the shaft, and on out over the floor or the vault.
    y += (2.0 * smoothstep(-0.7, 0.7, p.y) - 1.0) * max(r - 1.2, 0.0) * smoothstep(3.0, 1.2, side);
    float Yc = clamp(1.5 * (y - gFork), -9.0, 9.0), Yt = clamp(1.5 * (gTop - 1.0 - y), -9.0, 9.0), tf = th - gForkAt;
    // Rings between the forks, a double spiral on the floor below them and on the vault above.
    float sh = 0.5 * (exp(Yc) - exp(-Yc)), ch = 0.5 * (exp(Yc) + exp(-Yc));
    float sh2 = 0.5 * (exp(Yt) - exp(-Yt)), ch2 = 0.5 * (exp(Yt) + exp(-Yt));
    float fork = (atan(cos(tf) * sh, sin(tf) * ch) + atan(cos(tf) * sh2, sin(tf) * ch2) + 2.0 * tf) / CL_TAU;
    float ph = 0.62 * y - gLift + 0.37 * odd + fork + gWave * (sin(5.0 * th - gWaveAt) + 0.35 * sin(2.0 * th + 1.1 * y + 0.6 * gWaveAt));
    float c2 = 2.0 * fract(ph), k = floor(c2), x = 2.0 * (c2 - k) - 1.0;
    float s = 1.0 - 2.0 * k;
    float ang = asin(clamp(x, -1.0, 1.0)), up1 = sqrt(max(1.0 - x * x, 0.0));
    // Each roll is a chain of smaller ones, wound the way it turns.
    float p2 = 24.0 * th / CL_TAU + s * (1.1 * ang + 0.35 * sin(3.0 * th + gWaveAt)), x2 = 2.0 * fract(p2) - 1.0, up2 = sqrt(max(1.0 - x2 * x2, 0.0));
    float p3 = 9.0 * ang / 3.14159 + s * 1.3 * x2, x3 = 2.0 * fract(p3) - 1.0, up3 = sqrt(max(1.0 - x3 * x3, 0.0));
    oAcross = ang; oSpin = s; oAlong = p2; oTiny = p3; oHeight = y; oRim = min(1.0 - abs(x), 1.0);
    float soft = smoothstep(0.0, 0.5, up1);
    float pulse = gPulseOn * exp(-1.6 * (p.y - gPulse) * (p.y - gPulse));
    float h = gRoll * up1 + soft * gSmall * gSee * (up2 - 0.4) + soft * smoothstep(0.0, 0.5, up2) * gFine * gSeeFine * (up3 - 0.4);
    // Where two fans meet a rib of the same fluid runs between them.
    oGroin = groin;
    float rib = smoothstep(0.62, 0.10, groin);
    h = mix(h, 0.60 * gRoll + 0.16 * smoothstep(0.30, 0.0, groin), rib);
    return (body - (R * h + 0.10 * pulse)) * lay;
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
    float climb = SND_CLIMB, drop = smoothstep(0.0, 1.0, SND_IN_DROP);
    float pump = 2.0 * k0;

    float tone = 0.52 + 0.8 * (k3 - 0.5) + 0.17 * SND_SECTION_GLIDE + 0.022 * bars + 0.20 * drop;
    for (int i = 0; i < CL_INKS; i++) {
        float t = float(i) / float(CL_INKS);
        vec3 c = 0.5 + 0.5 * cos(CL_TAU * (vec3(0.0, 0.33, 0.67) + t + tone));
        c = mix(c, c * c * (3.0 - 2.0 * c), 0.8);
        c = mix(c, vec3(c.r * 0.9, c.g * 0.75, c.b + 0.25 * c.g), smoothstep(0.0, 0.7, c.g - max(c.r, c.b)));
        gInk[i] = mix(c, pal(t + tone), mix(0.25, 0.85, clamp(uPalLutMix, 0.0, 1.0)));
    }

    float wavy = smoothstep(0.0, 1.2, climb), forked = smoothstep(0.7, 2.4, climb), eddies = smoothstep(1.7, 3.4, climb);
    wavy = max(wavy, drop); eddies = max(eddies, drop);
    gOpen = smoothstep(0.0, 0.6, SND_IN_DROP);
    float enter = smoothstep(0.45, 1.0, SND_IN_DROP);
    gTwist = 0.42 * gOpen;
    gApart = 6.8 + 40.0 * gOpen;
    gTop = 3.7 + 40.0 * gOpen;
    gLift = 0.10 * bt + 0.10 * bars + 1.6 * enter * sin(0.4 * bars);
    gTurn = 0.16 * mt + 0.10 * bars + 0.4 * uFormula * sin(0.3 * mt);
    gWave = (0.03 + 0.10 * wavy + 0.05 * pump * (mids - 0.3)) * 2.0 * k2;
    gWaveAt = 0.55 * mt;
    gFork = mix(-2.6, 1.6, max(forked, clamp(uMorph, 0.0, 1.0))) + 0.8 * sin(0.7 * bars) - 1.5 * drop + 3.0 * max(k2 - 0.5, 0.0);
    gForkAt = 0.9 + 0.35 * bars;
    gRoll = mix(0.10, 0.62, k4) * (0.80 + 0.35 * bass * pump * 0.5);
    float deep = clamp(uSpawn + uFractal, 0.0, 1.0);
    gSmall = (0.20 * k1 - 0.10 * max(k1 - 0.5, 0.0)) * (0.12 + 0.95 * eddies + 0.25 * wavy + 0.7 * pump * 0.5 * snare + 0.6 * deep + (1.0 - eddies) * max(k1 - 0.5, 0.0));
    gFine = (0.07 * k1 - 0.05 * max(k1 - 0.5, 0.0)) * (0.10 + 1.0 * eddies + 0.6 * deep + (1.0 - eddies) * max(k1 - 0.5, 0.0));
    gBend = 0.16 + 0.10 * climb * 0.3 + 0.35 * (uWarp + uTurbulence);
    gBendAt = 0.23 * bt;
    gPulse = mix(-3.6, 4.2, 1.0 - sqrt(kick));
    gPulseOn = pump * smoothstep(0.0, 0.30, kick) * smoothstep(1.0, 0.75, kick);

    // The eye swings round it, now from below, now from above; in the drop it stands among the strands.
    float way = 0.42 * bars;
    float dist = mix(2.4, 3.9, k5) * (1.0 + 0.12 * sin(1.3 * way + 0.6)) * (1.0 - 0.055 * min(climb, 4.0) * (1.0 - drop)) * mix(1.1, 1.0, smoothstep(0.45, 1.0, uSceneView.x)) * (1.0 - 0.12 * uCamDolly);
    float high = 1.7 * sin(0.9 * way + 0.9);
    vec3 ro = vec3(dist * sin(way), high, dist * cos(way));
    float past = 1.5 * cos(0.8 * way + 0.4) * (1.0 - 0.15 * min(climb, 4.0));
    vec3 at = vec3(past * cos(way), -0.45 * high, -past * sin(way));
    ro = mix(ro, vec3(0.55 * sin(1.4 * way), -1.4, 0.55 * cos(1.4 * way)), enter);
    gFace = 1.570796 - way + 0.2 * CL_TAU * 0.5 - gTwist * ro.y + 1.8 * enter * sin(1.3 * bars);
    at = mix(at, ro + vec3((0.75 + 0.35 * sin(2.0 * way)) * cos(2.6 * way), 1.0, (0.75 + 0.35 * sin(2.0 * way)) * sin(2.6 * way)), enter);
    vec3 fw = normalize(at - ro);
    float roll = (0.55 * sin(0.8 * way + 0.3)) * (1.0 - drop) + 0.30 * enter * sin(0.8 * bars);
    vec3 rt = normalize(cross(vec3(sin(roll), cos(roll), 0.07), fw)), up = cross(fw, rt);
    float focal = uCamFocal * mix(0.72, 0.55, enter);
    vec3 rd = normalize(mat3(rt, up, fw) * (uCamBasis * vec3(uv, focal)));
    float px = 2.0 / (uResolution.y * max(focal, 0.2));

    // The far wall of the vessel: the same rings seen inside, their dye wound into scrolls.
    float wa = dot(rd.xz, rd.xz) + 1e-5, wb = dot(ro.xz, rd.xz), wt = (-wb + sqrt(max(wb * wb - wa * (dot(ro.xz, ro.xz) - 64.0), 0.0))) / wa;
    vec3 wp = ro + rd * min(wt, 60.0);
    float wth = atan(wp.z, wp.x);
    vec2 cellAt = vec2(10.0 * wth / CL_TAU + 0.04 * mt, 0.20 * wp.y + 0.12 * sin(5.0 * wth + 0.3 * mt) - 0.05 * bt);
    vec2 ci = floor(cellAt), cf = fract(cellAt) - 0.5;
    float hand = 1.0 - 2.0 * mod(ci.x + ci.y, 2.0), cr = max(abs(cf.x), abs(cf.y)) * 0.3 + 0.7 * length(cf), ca = atan(cf.y, cf.x) / CL_TAU;
    float scroll = fract(5.0 * cr - hand * ca - 0.15 * tt), sline = abs(scroll - 0.5) * 2.0;
    float edgeFade = smoothstep(0.5, 0.40, cr), haze = exp(-0.09 * abs(wp.y - ro.y));
    vec3 far_ = ink(0.10 + 0.25 * cr + 0.04 * wp.y) * (0.07 + 0.42 * smoothstep(0.55, 1.0, sline) * edgeFade + 0.10 * exp(-12.0 * cr)) * haze;
    far_ += ink(0.62) * 0.10 * smoothstep(0.42, 0.52, cr) * haze;
    far_ *= 0.85 + 0.9 * uBackLayer;
    // In the hall there is only lit haze between the furthest columns.
    far_ = mix((ink(0.62 + 0.05 * sin(3.0 * wth)) * (0.42 + 0.10 * sin(9.0 * wth + 2.0 * sin(5.0 * rd.y + 0.3 * mt))) * exp(-7.0 * rd.y * rd.y) + ink(0.75) * 0.07) * (1.0 + 0.8 * uBackLayer), far_, gOpen);
    // Up the middle of the strands stands the light they wind round.
    float off = max(1.0 - rd.y, 1e-4), curl = 0.5 + 0.5 * sin(5.0 * atan(rd.z, rd.x) + 5.0 * log(off) - 0.8 * bt);
    far_ += enter * (ink(0.70 + 0.16 * curl) * exp(-9.0 * off) * (0.08 + 0.55 * curl * curl * curl) + ink(0.80) * exp(-140.0 * off) * 0.6);

    int most = int(clamp(uSteps, 44.0, float(CL_STEPS)));
    float t = 0.05, hitT = -1.0, eps = 0.001, glow = 0.0;
    int tap = -1, used = 0;
    vec3 nrm = vec3(0.0), base = ro, p = ro;
    float sAcross = 0.0, sSpin = 1.0, sAlong = 0.0, sTiny = 0.0, sHeight = 0.0, sStrand = 0.0, sRim = 1.0, sGroin = 1.0;
    for (int i = 0; i < CL_STEPS + 5; i++) {
        vec3 kx = vec3(0.0);
        if (tap >= 0) {
            kx = vec3(tap == 0 || tap == 3 ? 1.0 : -1.0, tap == 2 || tap == 3 ? 1.0 : -1.0, tap == 1 || tap == 3 ? 1.0 : -1.0);
            p = base + kx * eps;
        } else p = ro + rd * t;
        gSee = smoothstep(0.10, 0.045, px * t); gSeeFine = smoothstep(0.030, 0.012, px * t);
        float d = fluid(p);
        if (tap >= 0) { nrm += kx * d; if (++tap > 3) { nrm = normalize(nrm); break; } continue; }
        glow += exp(-7.0 * max(d, 0.0)) * min(d * 0.5 + 0.02, 0.1);
        if (abs(d) < 0.7 * px * t || ++used >= most) {
            if (d > 0.06) break;
            hitT = t; base = p; tap = 0; eps = 1.3 * px * t + 0.0006;
            sAcross = oAcross; sSpin = oSpin; sAlong = oAlong; sTiny = oTiny; sHeight = oHeight; sStrand = oStrand; sRim = oRim; sGroin = oGroin;
            continue;
        }
        t += d * 0.52;
        if (t > 24.0) break;
    }

    vec3 col = far_;
    if (hitT > 0.0) {
        float ndv = clamp(dot(nrm, -rd), 0.0, 1.0), wide = px * hitT;
        vec3 key = normalize(rt * 0.55 + up * 0.75 - fw * 0.45);
        float lit = max(dot(nrm, key), 0.0), back = max(dot(nrm, -key), 0.0);
        float hue = 0.05 + 0.10 * (0.5 - 0.5 * sSpin) + 0.045 * sHeight + 0.07 * sStrand + 0.25 * uEscapeColor * sin(0.5 * CL_TAU * sAlong / 12.0);
        float note = sndChroma(mod(floor(sAlong), 12.0)); note = note * note * live;
        // Dye: laid in sheets, wound by the roll into lines that run round it and slip toward the crease.
        float turnOf = sAcross / 1.5708, x2 = 2.0 * fract(sAlong) - 1.0, x3 = 2.0 * fract(sTiny) - 1.0;
        float lane = 2.5 * turnOf + (0.15 + 0.40 * eddies) * sin(1.5708 * x2) + 0.22 * sin(CL_TAU * 0.25 * sAlong) - 0.30 * tt * 1.0;
        float laneW = 6.0 * wide / max(ndv, 0.15);
        float l1 = abs(fract(lane) - 0.5) * 2.0, l2 = abs(fract(3.0 * lane) - 0.5) * 2.0;
        float dye1 = mix(0.5, smoothstep(0.35, 0.95, l1), smoothstep(0.9, 0.3, laneW)), dye2 = smoothstep(0.55, 0.95, l2) * smoothstep(0.9, 0.3, 3.0 * laneW);
        float valley = smoothstep(0.55, 0.0, sRim), seam2 = smoothstep(0.70, 1.0, abs(x2)), seam3 = smoothstep(0.75, 1.0, abs(x3)) * gSeeFine;
        float ao = (1.0 - 0.75 * valley * (0.5 + 0.8 * uShadow)) * (1.0 - 0.6 * seam2) * (1.0 - 0.45 * seam3);
        vec3 body = mix(ink(hue), ink(hue + 0.13), dye1);
        col = body * body * (0.05 + 0.85 * lit + 0.20 * back) * ao;
        col += ink(hue + 0.24) * dye2 * (0.22 + 0.30 * lit + 0.5 * hat) * (1.0 - 0.55 * eddies) * ao;
        col += ink(hue + 0.12) * pow(1.0 - ndv, 2.5) * 0.65;
        col += vec3(1.0, 0.95, 0.9) * pow(max(dot(reflect(rd, nrm), key), 0.0), 36.0) * 0.45 * ao;
        // Light comes out of the creases, where one roll goes under the next.
        float crease = smoothstep(0.10 + 1.5 * wide, 0.012, sRim);
        col += mix(ink(hue + 0.52), vec3(1.0), 0.15) * crease * (1.0 + 0.8 * uFrontLayer) + ink(hue + 0.52) * 0.75 * exp(-7.0 * sRim);
        col += ink(hue + 0.62) * smoothstep(0.88, 1.0, abs(x2)) * 0.45 * smoothstep(0.06, 0.02, wide) * (1.0 - valley);
        col += ink(hue + 0.70) * note * pump * 0.9 * (1.0 - x2 * x2) * (1.0 - turnOf * turnOf);
        // The ribs of the vault and the floor carry a line of light.
        col = mix(col, ink(hue + 0.10) * (0.10 + 0.5 * lit), smoothstep(0.40, 0.15, sGroin) * (1.0 - gOpen));
        col += ink(0.40) * (smoothstep(0.05 + wide, 0.01, sGroin) * 0.9 + 0.35 * exp(-9.0 * sGroin)) * (1.0 - gOpen);
        float pulse = gPulseOn * exp(-1.6 * (base.y - gPulse) * (base.y - gPulse));
        col *= 1.0 + 0.9 * pulse;
        float fog = 1.0 - exp(-mix(0.010, 0.012, drop) * hitT * hitT * mix(1.0, 2.6, drop));
        col = mix(col, far_ * 0.8, fog);
    }
    col += ink(0.58) * min(glow, 1.2) * 0.10 * (1.0 + 0.8 * kick * pump);

    col *= 0.6 + 0.4 * clamp(uIntensity, 0.0, 2.0);
    col = max(col, 0.0) * 1.35;
    col = col / (1.0 + 0.55 * max(col.r, max(col.g, col.b)));
    fragColor = vec4(grade(col * 1.25), 1.0);
}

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
//#include lib_shade

// Petal Scales: a sea of fans, and in every fan a sea of fans, rolling up into a wave that curls over.
//
// Fractal family: seigaiha, the old pattern of waves in overlapping rows of discs, put inside itself. Every fan is unrolled by
// its logarithm: there its arcs are straight bands, and each band is a row of the same fans, smaller and smaller toward its
// foot. What stands in those is unrolled again, and again. The unrolling keeps every angle, so a fan is a true fan at any depth.
//
// THE SEA is one sheet, bent and never stretched: flat in the trough, wound round a barrel at the wave, over the lip and down
// the back to the next. The rows climb its face as water does. THE SKY is the same pattern again, its fans as great as suns.
//
// ---- audio ------------------------------------------------------------------
//
//   bass         the height of the waves
//   kick         a swell runs down the wave: the fans lift as it passes, and light
//   snare        the fans rattle, one this way, the next that way
//   mids         the depth of the relief
//   notes        each fan has its note and lights with it
//   hats         glint on the rims
//   pitch        the height of the light
//   build        a bar at a time the wave stands up and curls over, and we come in under it
//   drop         inside the barrel, fans all round, the lip closing overhead
//   section      the next hues, a turn of the head
//
// ---- controls ---------------------------------------------------------------
//
//   PULSE    Swell        how hard the beat lifts the fans and the waves
//   TEXTURE  Fans in fans   plain fans .. fans within fans within fans, deep in relief
//   FLOW     Sway         straight rows .. rows that wind and sway
//   TONE     Season       the hues
//   BUILD    Curl         low swells .. great waves curled right over
//   SPACE    Offing       far out over the sea .. close under the wave
//
// Speed runs the clocks. Morph raises the waves, Formula sets more and narrower fans in each, Warp sways the rows, Turbulence
// makes the waves uneven, Fractal and Steps go deeper, Front layer thickens the rims, Back layer the fans of the sky, Shadow the
// dark under each edge, Escape colour runs the hues with depth. Written from scratch.

#define SC_PI 3.14159265
#define SC_STEPS 84
#define SC_INKS 16
#define SC_DEEP 5
#define SC_FORE 2.6          // the trough before a wave
#define SC_BACK 4.4          // and its back
#define SC_FAN 0.46          // a fan's radius, in the sea's own measure

vec3 gInk[SC_INKS];
float gT;
float gHigh, gUneven, gCurl, gBend;
float gFans, gDeep, gRelief, gSway, gRim, gRattle;
float gRing, gRingOn, gFlow, gLive, gHat, gShade;
vec3 gEye;
float gPx;          // a pixel at one unit off
bool gSky, gPaint, gLook;

// what paint left
vec3 fCol, fGlow;
float fDark, fWave;

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 16.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0), c = max(1.0 - abs(x - 8.0 - k), 0.0), d = max(1.0 - abs(x - 12.0 - k), 0.0);
    a.x += max(x - 15.0, 0.0);
    a = a * a * (3.0 - 2.0 * a);
    b = b * b * (3.0 - 2.0 * b);
    c = c * c * (3.0 - 2.0 * c);
    d = d * d * (3.0 - 2.0 * d);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c + mat4x3(gInk[12], gInk[13], gInk[14], gInk[15]) * d;
}

/** Fans in fans at p, a fan's radius being 1: how high they stand. px: a pixel's size there. */
float fans(vec2 p, float px, float wave) {
    float h = 0.0, scale = 1.0, seen = 1.0;
    if (gPaint) { fCol = vec3(0.0); fGlow = vec3(0.0); fDark = 1.0; }
    p.x += gSway * sin(0.7 * p.y + 0.23 * gT) + 0.5 * gSway * sin(1.9 * p.y - 0.31 * gT);
    for (int i = 0; i < SC_DEEP; i++) {
        float fi = float(i);
        // The rows stand one before the other: the lowest that reaches here is in front.
        float row = ceil(2.0 * (p.y - 1.0)) - 1.0, col_ = 0.0, out_ = 9.0;
        vec2 v = vec2(0.0);
        for (int j = 0; j < 4; j++) {
            float odd = mod(row, 2.0);
            col_ = 2.0 * floor(0.5 * (p.x - odd) + 0.5) + odd;
            v = p - vec2(col_, 0.5 * row);
            float l = length(v);
            if (l < 1.0 || j == 3) break;
            out_ = min(out_, l - 1.0);
            row += 1.0;
        }
        float r = clamp(length(v), 1e-4, 1.0), th = atan(v.x, v.y);
        float wide = px * scale;
        float who = 2.399 * col_ + 1.618 * row + 1.3 * fi;
        float w = seen * smoothstep(0.55, 0.16, wide) * clamp(gDeep - fi, 0.0, 1.0);
        float edge = 1.0 - r;
        // A scale: it rises toward its rim, and the rim is rolled.
        float bevel = smoothstep(0.0, 0.07 + wide, edge);
        float up_ = (0.25 + 0.75 * r * r) * bevel + 0.16 * gRim * smoothstep(0.075, 0.0, abs(edge - 0.075));
        // Beads all along the rim, where there is room to see them.
        vec2 bd = vec2((fract(th * 30.0 / SC_PI) - 0.5) * SC_PI / 30.0 * r, edge - 0.108) / 0.044;
        float bead = sqrt(max(1.0 - dot(bd, bd), 0.0)) * smoothstep(0.035, 0.010, wide);
        up_ += 0.20 * bead;
        float tilt = gRattle * sin(who * 3.0) * v.x + 0.9 * wave * r;
        h += w * gRelief * 0.15 / scale * (up_ + tilt * bevel);
        if (gPaint) {
            float t = 0.04 + 0.30 * (0.5 + 0.5 * sin(who * 0.7 + 0.8 * fi + 0.06 * gT)) + shadeEscape(0.2 * fi);
            vec3 c = ink(t);
            float lit = 0.5 + 0.5 * sin(who);
            vec3 face = c * c * (0.25 + 0.75 * r * r) * (0.55 + 0.6 * lit);
            fCol = mix(fCol, face, w * (i == 0 ? 1.0 : 0.62));
            fDark *= 1.0 - w * gShade * exp(-9.0 * out_);
            fDark *= mix(1.0, 0.45 + 0.55 * smoothstep(0.0, 0.5, r), 0.8 * w);
            float a = wide * 1.3;
            float line_ = smoothstep(0.030 * gRim + a, 0.0, abs(edge - 0.050)) / (1.0 + 7.0 * wide);
            float second = smoothstep(0.012 + a, 0.0, abs(edge - 0.158)) / (1.0 + 9.0 * wide);
            float note = sndChroma(mod(floor(3.0 * col_ + 5.0 * row + 4.0 * fi), 12.0));
            note *= note * gLive;
            fGlow += w * (mix(ink(t + 0.14), vec3(1.0, 0.86, 0.62), 0.30) * line_ + 0.6 * ink(t + 0.22) * second) * (0.42 + 0.9 * gHat + 1.3 * wave);
            fGlow += w * bead * bead * (0.16 + 0.5 * gHat + 0.6 * note + 0.8 * wave) * mix(ink(t + 0.26), vec3(1.0, 0.9, 0.7), 0.3);
            fGlow += w * c * r * r * bevel * (0.8 * note + 0.35 * wave) * (i < 2 ? 1.0 : 0.5);
        }
        // Inside the rim the fan is unrolled, and the rows begin again.
        seen = w * smoothstep(0.160, 0.185 + wide, edge);
        if (seen < 0.004) break;
        float n = gFans / SC_PI;
        scale *= n / r;
        p = vec2(th, log(r)) * n;
        p.y += (0.10 + 0.05 * fi) * gFlow;
        p.y += 0.3 * fi;
    }
    return h;
}

float bend(float z) { return gBend * (sin(0.31 * z + 0.4) + 0.5 * sin(0.17 * z + 2.0)); }

/** The sea with its fans on it. */
float map(vec3 p) {
    if (gSky) {
        // The fans of the sky, set round the horizon.
        vec3 d = normalize(p - gEye);
        float flat_ = max(length(d.xz), 0.05);
        vec2 m = vec2(atan(d.x, d.z) * 5.0 / SC_PI, asinh(d.y / flat_) * 5.0 / SC_PI + 0.35 + 0.04 * gT);
        fWave = 0.0;
        return -0.6 * fans(m, 1.6 * gPx / flat_, 0.0);
    }
    float x = p.x - bend(p.z);
    float id = floor((x + SC_FORE) / (SC_FORE + SC_BACK));
    x -= id * (SC_FORE + SC_BACK);
    float R = gHigh * (1.0 + 0.24 * sin(0.42 * p.z + 1.9 * id + 0.16 * gT) + gUneven * sin(1.3 * p.z + 0.7 * id - 0.21 * gT));
    float lip = gCurl + 0.22 * sin(0.55 * p.z - 0.23 * gT + 2.3 * id) * step(gCurl, 4.9);
    // The lip hangs in points.
    float claw = abs(fract(p.z / (2.0 * SC_FAN) + 0.5) - 0.5) * 2.0;
    lip -= 0.09 * claw * claw;
    float thick = 0.34 * R;
    vec2 c = vec2(x, p.y - R);
    float r = length(c);
    float a = atan(c.x, -c.y);                       // from the foot of the barrel, up its wall and over
    if (a < 0.0) a += 2.0 * SC_PI;
    float fine = 1.0;
    float d, s, over = R * lip + R * (lip - SC_PI);
    const float whole = 32.0 * SC_FAN - SC_FORE;     // a whole number of rows from trough to trough
    if (x >= 0.0) {
        float top = 2.0 * R + thick;
        float back_ = p.y - top * (0.5 + 0.5 * cos(SC_PI * min(x / SC_BACK, 1.0)));
        back_ *= 0.78;
        float in_ = R - r;
        d = max(back_, in_);
        s = in_ > back_ - 0.01 ? R * a : mix(over, whole, x / SC_BACK);
    } else {
        float sheet, s2;
        float k = clamp((lip - a) / max(lip - SC_PI, 0.2), 0.0, 1.0);
        if (a < lip) {
            float t = thick * k * (1.4 - 0.4 * k);
            sheet = max(R - r, (r - R - t) * 0.8);
            s2 = r - R < 0.5 * t ? R * a : R * lip + R * (lip - a);
        } else {
            vec2 tip = R * vec2(sin(lip), -cos(lip));
            sheet = length(c - tip) - 0.006;
            s2 = R * a;
        }
        // The lip is rolled, and the roll has fans of its own, a quarter as large.
        vec2 tip = c - R * vec2(sin(lip), -cos(lip));
        float roll_ = length(tip) - 0.085 * R;
        if (roll_ < sheet) { sheet = roll_; s2 = 0.085 * R * atan(tip.y, tip.x); fine = 4.0; }
        d = min(p.y, sheet);
        if (p.y < sheet) fine = 1.0;
        s = p.y < sheet ? x : s2;
    }
    // Never past a trough in one step.
    d = min(d, min(x + SC_FORE + 0.5, SC_BACK - x + 1.0));
    float t = length(p - gEye);
    if (d > 0.16 && !gLook) return d - 0.12;
    float wave = gRingOn * exp(-1.6 * (abs(p.z - gEye.z) - gRing) * (abs(p.z - gEye.z) - gRing));
    fWave = wave;
    float unit = SC_FAN / fine;
    float h = unit * fans(vec2(p.z, s - 0.55 * gFlow * unit) / unit, 1.4 * gPx * t / unit, wave);
    return (d - h) * 0.8;
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    gLive = 1.0 - neonQuiet();
    float pulse = 2.0 * k0;
    float kick = min(neonKick(), 1.0) * gLive;
    float snare = min(sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)), 1.0) * gLive;
    gHat = max(neonSparkle(), 0.6 * clamp(sndLevel(SND_TREBLE_ATT), 0.0, 1.0) - 0.2) * gLive;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2) * gLive;
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2) * gLive;
    float climb = SND_CLIMB, held = SND_IN_BUILD, open_ = SND_IN_DROP;
    float swing = SND_BAR_COUNT + clamp(SND_BAR_PHASE, 0.0, 1.0);
    float tight = (1.0 - exp(-0.45 * climb)) * held;
    gT = 0.8 * uSoundTimeSped.x + 0.6 * uSoundTimeSped.y;

    float tone = 0.8 * (k3 - 0.5) + 0.012 * gT - 0.25 + 0.16 * SND_SECTION_GLIDE + 0.035 * climb + 0.20 * open_;
    for (int i = 0; i < SC_INKS; i++) {
        float x = float(i) / float(SC_INKS);
        // The first half runs the fans through half the wheel, the other is the deep behind them.
        float deep = smoothstep(0.60, 0.68, x) * smoothstep(0.98, 0.90, x);
        float t = mix(tone + 0.78 + 0.46 * (x < 0.60 ? x / 0.55 : (1.0 - x) / 0.40), 0.35 * tone + 1.45, deep);
        vec3 c = 0.5 + 0.5 * cos(2.0 * SC_PI * (vec3(0.02, 0.35, 0.65) + t));
        gInk[i] = neonPal(mix(c, c * c * 1.35, 0.6), t);
    }

    float high = mix(0.4, clamp(SND_PITCH_HEIGHT, 0.0, 1.0), clamp(SND_PITCH_CONFIDENCE, 0.0, 1.0));
    float over = smoothstep(0.0, 1.0, open_);
    gFlow = gT;
    gHigh = (0.66 + 0.44 * k4) * (0.92 + 0.16 * neonForm()) * (1.0 + 0.20 * pulse * (bass - 0.4)) * mix(1.0 + 0.35 * tight, 1.35, over);
    gUneven = 0.03 + 0.10 * neonChaos();
    gCurl = mix(3.55 + 1.1 * k4 + 0.6 * tight, 4.55 + 1.0 * k4, over);
    gBend = mix(0.7, 1.1, over);
    gFans = 7.0 + 5.0 * clamp(uFormula, 0.0, 1.0);        // the seam lies under the rows in front: any number will do
    gDeep = 1.3 + 3.2 * k1 + 1.0 * clamp(uFractal, 0.0, 1.0);
    gRelief = (0.35 + 0.95 * k1) * (0.85 + 0.35 * (mids - 0.35) * pulse);
    gSway = 0.02 + 0.95 * k2 * k2 + 0.12 * neonFlow();
    gRim = 0.8 + 0.8 * uFrontLayer;
    gRattle = 0.35 * snare * pulse;
    gShade = 0.55 + 0.35 * clamp(uShadow, 0.0, 1.0);
    gRing = mix(-1.0, 13.0, 1.0 - sqrt(kick));
    gRingOn = pulse * smoothstep(0.02, 0.30, kick) * smoothstep(1.0, 0.75, kick);

    // In the trough before the wave, high and then low; a bar of the build at a time in under it; then in the barrel.
    float narrow = clamp(uSceneView.x, 0.4, 1.0);
    float bow = 0.5 - 0.5 * cos(1.0 * swing - 2.6);
    float back_ = exp2(1.0 * (0.5 - k5)) * mix(1.15, 1.0, smoothstep(0.45, 1.0, narrow)) * (1.0 - 0.2 * uCamDolly);
    float at = 0.22 * gT;
    vec3 ro = vec3(mix(-2.1, -1.25, bow), mix(1.35, 0.62, bow), at);
    float yaw = mix(0.85, 0.34, bow) + 0.12 * sin(0.4 * swing) + 0.25 * sin(1.1 * SND_SECTION_GLIDE);
    float down = mix(-0.06, 0.20, bow);
    ro = mix(ro, vec3(-0.85, 0.95, at), tight);
    yaw = mix(yaw, 0.42, tight); down = mix(down, 0.16, tight);
    ro.xy *= back_;
    ro = mix(ro, vec3(0.18 * sin(0.7 * swing) - 0.05, gHigh * (0.95 + 0.18 * cos(0.9 * swing)), at + 0.5 * open_), over);
    yaw = mix(yaw, 0.42 * sin(1.2 * swing + 1.0), over); down = mix(down, 0.22 * sin(1.5 * swing), over);
    float ahead = bend(ro.z + 1.2) - bend(ro.z);
    ro.x += bend(ro.z);
    gEye = ro;
    vec3 fw = normalize(vec3(sin(yaw) + 0.8 * ahead, down, cos(yaw)));
    float roll = 0.10 * sin(0.5 * swing) + 0.9 * over * sin(1.1 * swing);
    vec3 rt = normalize(cross(vec3(sin(roll), cos(roll), 0.0), fw));
    vec3 up = cross(fw, rt);
    float foc = uCamFocal * mix(0.72, 0.52, over) * exp2(mix(0.5, 1.7, over) * (k5 - 0.5));
    vec3 rd = normalize(mat3(rt, up, fw) * (uCamBasis * vec3(uv, foc)));
    gPx = 2.0 / (uResolution.y * max(foc, 0.2));

    float t = 0.03, d = 0.0, tiny = 0.001;
    int look = 0;
    gSky = false; gPaint = false; gLook = false;
    vec3 N = vec3(0.0), P = ro, col0 = vec3(0.0), glow = vec3(0.0);
    float dark = 1.0, wave = 0.0;
    int most = int(clamp(uSteps * 0.7, 30.0, float(SC_STEPS)));
    for (int i = min(int(uSpawn), 0); i < SC_STEPS + 5; i++) {
        if (look == 0) {
            d = map(ro + rd * t);
            bool far_ = t > 24.0;
            if (d < 0.6 * gPx * t || far_ || i >= most) {
                P = ro + rd * t; look = 1; gSky = far_; gPaint = true; gLook = true;
                tiny = gSky ? 0.8 * gPx * t : max(0.8 * gPx * t, 0.0006);
                continue;
            }
            t += d;
        } else {
            int j = look - 1;
            vec3 e = 2.0 * vec3(float(((j + 3) >> 1) & 1), float((j >> 1) & 1), float(j & 1)) - 1.0;
            d = map(P + e * tiny);
            N += e * d;
            if (gPaint) { col0 = fCol; glow = fGlow; dark = fDark; wave = fWave; gPaint = false; }
            if (look == 4) break;
            look++;
        }
    }
    N /= 4.0 * tiny;
    if (gSky) N = N * t * 0.6 - rd;
    N = normalize(N);
    if (dot(N, rd) > 0.0) N = normalize(N - 1.02 * dot(N, rd) * rd);

    vec3 L = normalize(vec3(-0.75 + 0.35 * sin(0.17 * gT), 0.35 + 0.8 * high, 0.55 * cos(0.13 * gT)));
    float key = 0.5 + 0.5 * dot(N, L);
    key *= key;
    float low = pow(max(dot(N, normalize(vec3(-0.3, 0.1, 1.0))) * 0.5 + 0.5, 0.0), 3.0);     // from the far end
    float ndv = clamp(dot(N, -rd), 0.0, 1.0), rim = pow(1.0 - ndv, 3.0);
    float sp = pow(max(dot(N, normalize(L - rd)), 0.0), 50.0);
    vec3 col = col0 * (0.12 + 1.05 * key + 0.55 * low) * dark;
    col += glow * mix(1.0, dark, 0.6) * (0.6 + 0.6 * key);
    col += (sp * (0.30 + 0.6 * gHat) + rim * 0.12) * ink(0.32) * dark;
    float skyward = clamp(rd.y, 0.0, 1.0);
    if (gSky) col = col * (0.42 + 0.5 * clamp(uBackLayer, 0.0, 1.0)) * mix(1.0, 0.7, skyward) + ink(0.80) * 0.16 * exp(-5.0 * skyward);
    else {
        float haze = 1.0 - exp(-0.0055 * t * t);
        col = mix(col, ink(0.80) * mix(0.26, 0.40, over) + col * 0.15, haze * 0.85);
    }
    col *= neonGlow();
    fragColor = vec4(neonFinish(col, 1.2), 1.0);
}

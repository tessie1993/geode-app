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
//#include lib_flame

// Flame Web: webs of light hung in a hall that is itself a web.
//
// Fractal family: iterated Blaschke products, in the potential flow of moving poles.
//
// A Blaschke product folds a disc over itself, some number of times round, and keeps its rim. Taken again and again it
// draws a net whose every thread crosses every other square, coarse in the middle and finer without end toward the edge
// (wbWeb). The discs are carried by a second map that cuts them into petals and leaves the crossings square (wbPetal).
// The hall round them is a flow: poles walk under the floor, and floor and roof are their potential, up and down. So a
// source opens a shaft, a sink draws both together to a pillar, and stream lines and levels are the threads over it.
// Hot colours at the sources, cold ones at the sinks, in the web and over the ground alike; the pair turns with the bars.
// In the drop the hall closes everywhere but at its shafts, and those run together round us: we fall down one, through web
// after web. Three more zeros come in, a disc opens round every one with the whole web in it again, and the threads burst
// out through the rim.
//
//   kick     a ring runs out over floor and roof, and the great web's petals jump
//   bass     lifts the roof
//   snare    wrings the threads one way, then the other
//   mids     lean the spokes into spirals
//   hats     dew glints at the crossings, the threads brighten
//   notes    each zero of the product has one; it and all its images light while it sounds
//   build    the roof comes down, new zeros come in from the rim, so the net is a different one every bar
//   drop     the shaft, and discs within discs
//   bars     the eye goes round, the webs swing past each other and cut and mend their petals
//
// Knobs: 0 how hard it is plucked, 1 how fine the net is, 2 wound one way to the other, 3 colours and open threads to stained
// glass, 4 round webs to deep petals, 5 a low narrow place to a high wide one.
// Morph moves the zeros apart, Warp winds the webs from the rim, Turbulence makes them shiver.

#define WB_TAU 6.2831853
#define WB_POLES 7
#define WB_ZEROS 7
#define WB_MARCH 64

float gT;
float gHue;
vec3 gPole[WB_POLES];    // where in the plan, and how strong: above 0 a shaft, below 0 a pillar
vec2 gZero[WB_ZEROS];    // the zeros of the Blaschke product, inside the unit disc
float gGlow[WB_ZEROS];   // each zero's note
int gCount;              // how many of the zeros are in the disc
vec3 gCold;              // the two colours, and what they are an eighth of the wheel further on
vec3 gColdOn;
vec3 gHot;
vec3 gHotOn;
float gNeck;             // where |B| falls below this a disc opens, and in it stands the whole web again
vec2 gTurn;              // the product's own turn
float gHall;             // half the height of the hall
float gSlope;            // how steeply the potential is raised
float gShear;            // spokes to spirals
float gDrop;
float gFall;
float gKick;
float gHat;
float gStrike;           // the first knob: how hard everything is plucked
float gFront;
vec3 gEye;
float gPx;
float gIters;
float gRings;            // how closely the rings follow one another
float gGlass;            // how much of the panes is there
float gCusp;             // how deep the webs are cut into petals
float gWind;             // Warp: the webs wound up from the rim
float gShiver;           // Turbulence

mat2 wbRot(float a) {
    float c = cos(a), s = sin(a);
    return mat2(c, s, -s, c);
}
vec2 wbMul(vec2 a, vec2 b) { return vec2(a.x * b.x - a.y * b.y, a.x * b.y + a.y * b.x); }
vec2 wbDiv(vec2 a, vec2 b) { return vec2(a.x * b.x + a.y * b.y, a.y * b.x - a.x * b.y) / max(dot(b, b), 1e-9); }

vec3 wbInk(float t) {
    t += gHue;
    // The colours linger from red over violet to cyan and hurry through green.
    vec3 c = clamp(pal(t + 0.085 * sin(WB_TAU * (t - 0.75))), 0.0, 1.0);
    return c * c * (1.45 - 0.45 * c);
}

/** Hot at a source, cold at a sink: h from 0 to 1. Two colours and what lies between them as light, not round the wheel. */
vec3 wbHeat(float t, float h) {
    h = smoothstep(0.12, 0.88, h);
    t *= 8.0;
    return max(mix(mix(gCold, gColdOn, t), mix(gHot, gHotOn, t), h), 0.0) + 0.22 * h * (1.0 - h) * vec3(1.0, 0.5, 1.0);
}

/** The hall: above 0 in the open, its slope in g. Floor and roof are the potential of the poles, once up, once down. */
float wbHall(vec3 p, out vec3 g) {
    float hot = 1.0;
    float cold = 1.0;
    vec2 du = vec2(0.0);
    for (int i = 0; i < WB_POLES; i++) {
        vec2 d = p.xz - gPole[i].xy;
        float r2 = dot(d, d) + 0.003;
        if (i < 4) hot *= r2; else cold *= r2;
        du -= gPole[i].z * d / r2;
    }
    // Two logarithms for all of them: the shafts pull with 1 each, the pillars with -4/3.
    float u = -0.5 * log(hot) + 0.6666667 * log(cold);
    float w = 2.1 * (p.y + gFall);
    float y = mix(abs(p.y), 0.55 * (1.0 - cos(w)), gDrop);
    float dy = mix(sign(p.y), 0.55 * 2.1 * sin(w), gDrop);
    float r = length(p.xz);
    float ring = gKick * 0.16 * exp(-4.0 * (r - gFront) * (r - gFront));
    if (gShiver > 0.0) y += 0.10 * gShiver * sin(3.0 * p.x + gT) * sin(3.0 * p.z - 0.7 * gT);
    vec3 e = p - gEye;
    float clear = 0.9 * exp(-3.0 * dot(e, e));
    g = vec3(gSlope * du.x, -dy, gSlope * du.y) - 6.0 * clear * e;
    return gHall + gSlope * u - y - ring + clear;
}

/**
 * The web: a Blaschke product, taken again and again. z in the unit disc, w a pixel there. rgb its light, a how much of it
 * is thread or pane.
 */
vec4 wbWeb(vec2 z, float w, float hue, float panes, float iters) {
    vec2 d = vec2(1.0, 0.0);
    vec3 c = vec3(0.0);
    float a = 0.0;
    float m = 1.0;
    float shade = 0.0;
    float heat = 0.5;
    float hole = 0.0;
    vec3 glass = vec3(0.0);
    for (int n = 0; n < 5; n++) {
        float share = clamp(iters - float(n), 0.0, 1.0);
        if (share <= 0.0) break;
        vec2 b = gTurn;
        vec2 ld = vec2(0.0);
        float lamp = 0.0;
        vec2 warm = vec2(0.0, 1e-4);
        for (int i = 0; i < WB_ZEROS; i++) {
            if (i >= gCount) break;
            vec2 q = gZero[i];
            vec2 num = z - q;
            vec2 den = vec2(1.0, 0.0) - wbMul(vec2(q.x, -q.y), z);
            b = wbMul(b, wbDiv(num, den));
            ld += wbDiv(vec2(1.0, 0.0), num) + wbDiv(vec2(q.x, -q.y), den);
            float pull = 1.0 / (dot(num, num) + 0.02);
            warm += vec2((i & 1) == 0 ? pull : -pull, pull);
            if (i == 0 && n == 0) hole = dot(num, num);
            lamp += gGlow[i] * exp(-14.0 * dot(num, num) / max(dot(den, den), 1e-4));
        }
        d = wbMul(d, wbMul(b, ld));
        z = b;
        heat = mix(heat, clamp(0.5 + 0.95 * warm.x / warm.y, 0.0, 1.0), n == 0 ? 1.0 : 0.30);
        float r = length(z);
        float px = w * length(d);
        float keep = smoothstep(0.35, 0.08, px) * share;
        // rings: every curve |B| = const, spokes: every curve arg B = const
        float lr = -log(max(r, 1e-4));
        float ring = abs(fract(lr * gRings + 0.5 - 0.10 * gT) - 0.5) * r / gRings;
        float ang = r > 1e-5 ? atan(z.y, z.x) / WB_TAU : 0.0;
        float spoke = abs(fract(ang * 6.0 + 0.5 + gShear * lr) - 0.5) * r * WB_TAU / 6.0;
        float wide = min(0.016, 0.022 * length(d)) + 0.9 * px;
        float t1 = 1.0 - smoothstep(0.5 * wide, 1.6 * wide, ring);
        float t2 = 1.0 - smoothstep(0.4 * wide, 1.4 * wide, spoke);
        float t = max(t1, t2) * keep;
        vec3 ink = wbHeat(hue + 0.05 * float(n) + 0.03 * lr, heat);
        // a round thread: bright along its middle, its own colour at the sides
        float core = max((1.0 - smoothstep(0.0, 0.7 * wide, ring)), (1.0 - smoothstep(0.0, 0.6 * wide, spoke)));
        c = mix(c, mix(ink * 0.75, mix(ink, vec3(1.0, 0.92, 0.80), 0.5) * (0.55 + 0.55 * gStrike + 0.8 * gHat), core), t * (1.0 - 0.1 * float(n)));
        a = max(a, t);
        c += ink * lamp * keep * 0.9;
        a = max(a, min(lamp, 1.0) * keep * 0.8);
        // each cell of the net its own pane, engraved with rays
        vec2 cell = vec2(floor(lr * gRings + 0.5 - 0.10 * gT), floor(ang * 6.0 + 0.5 + gShear * lr));
        float tone = 0.5 + 0.5 * sin(2.3 * cell.x + 1.7 * mod(cell.y, 6.0) + 0.6 * gT);
        glass = mix(glass, wbHeat(hue + 0.12 * tone, 1.0 - heat) * (0.25 + 0.75 * tone) * (0.7 + 0.3 * cos(WB_TAU * (ang * 24.0))), keep * (n == 0 ? 1.0 : 0.55));
        shade = max(shade, keep * (0.4 + 0.6 * tone));
        m *= r;
        if (gNeck < 0.999) {
            // Where the product is small enough a disc opens round the zero, with a rim of its own and the web in it again.
            float lip = abs(r - gNeck) / gNeck;
            float lw = px / gNeck;
            float hoop = (1.0 - smoothstep(0.05, 0.05 + 2.0 * lw, lip)) * smoothstep(0.9, 0.2, lw) * smoothstep(1.0, 0.6, gNeck);
            c = mix(c, mix(vec3(1.0, 0.62, 0.20), ink, 0.3) * 1.3, hoop);
            a = max(a, hoop);
            if (r > gNeck) break;
            // The one in the middle is open: through it hangs the next web.
            if (n == 0 && hole < 0.12) { a *= mix(1.0, hoop, smoothstep(0.6, 0.2, gNeck)); shade *= smoothstep(0.2, 0.6, gNeck); break; }
            z /= gNeck;
            d /= gNeck;
        }
    }
    c = mix(glass, c, a);
    return vec4(c, max(a, panes * shade));
}

/**
 * A web is not always round. The disc is carried by z + a z^n, which gives it n - 1 petals while |a| < 1 / n, and the
 * web with it, threads still crossing square; here the way back, a few of Newton's steps. z holds how much it stretches there.
 */
vec3 wbPetal(vec2 p, int n, float a) {
    vec2 z = p / (1.0 + 0.3 * abs(a));
    float left = 0.0;
    vec2 slope;
    for (int i = 0; i < 5; i++) {
        vec2 q = z;
        for (int j = 2; j < n; j++) q = wbMul(q, z);
        slope = vec2(1.0, 0.0) + float(n) * a * q;
        vec2 off = z + a * wbMul(q, z) - p;
        vec2 by = wbDiv(off, slope);
        left = length(off);
        z -= by * min(1.0, 0.35 / max(length(by), 1e-4));
    }
    // Outside its own disc the way back has other answers: those are no part of the web.
    return vec3(z, left > 0.02 ? 100.0 : length(slope));
}

void main() {
    vec2 uv = growBirths2(view());
    float kPulse = 2.0 * clamp(uKnob[0], 0.0, 1.0);
    float kFine = 2.0 * neonKnob(1);
    float kWind = 2.0 * neonKnob(2);
    float kTone = 2.0 * neonKnob(3);
    float kPetal = 2.0 * neonKnob(4);
    float kSpace = 2.0 * neonKnob(5);
    gStrike = kPulse;
    float en = clamp(uIntensity, 0.0, 1.6) * kPulse;
    gT = 0.55 * uSoundTimeSped.x + 0.45 * uSoundTimeSped.y;
    gKick = clamp(sndShaped(SND_KICK_ENV) * en, 0.0, 1.6);
    gHat = clamp(sndShaped(SND_HAT_ENV) * en, 0.0, 1.5);
    float snare = clamp(sndShaped(SND_SNARE_ENV) * en, 0.0, 1.5);
    float bass = clamp(0.5 * SND_BASS_ATT * uSoundDrive, 0.0, 1.4) * kPulse;
    float mid = clamp(sndShaped(SND_MIDDLE), 0.0, 1.3) * kPulse;
    float st = floor(SND_SECTION_STATE + 0.5);
    float x = SND_SECTION_BARS + SND_BAR_PHASE;
    float ease = smoothstep(0.0, 0.42, SND_BAR_PHASE);
    float S = SND_BAR_COUNT + ease;
    float climb = st == 2.0 ? SND_SECTION_BARS + ease : 0.0;
    float built = climb / (climb + 2.0);
    gDrop = st == 3.0 ? smoothstep(0.0, 0.8, x) : 0.0;
    float sect = floor(SND_SECTION_ID + 0.5);
    gHue = 0.11 * sin(0.9 * S + 0.05 * gT + 1.2 * sect) + 0.28 * kTone;
    gCold = wbInk(0.43);
    gColdOn = wbInk(0.55);
    gHot = wbInk(0.98);
    gHotOn = wbInk(1.07);
    gFront = (1.0 - min(gKick, 1.0)) * 4.5;
    gIters = clamp(3.4 + 0.8 * built + 1.7 * kFine, 1.6, 5.0);
    gRings = 1.1 * exp2(1.1 * kFine);
    gGlass = kTone > 0.0 ? 0.72 + 0.26 * kTone : 0.72 + 0.62 * kTone;
    gCusp = 1.0 + 0.95 * min(kPetal, 0.0);
    gWind = 1.6 * neonFlow() + 1.3 * kWind;
    gShiver = neonChaos();

    float narrow = min(uSceneView.x, 1.0);
    float yaw = 0.5 * S + 0.05 * gT;
    mat2 yr = wbRot(yaw);
    // The poles stand round the web as the eye sees it: shafts at both sides, near and far, pillars behind it, all of
    // them on slow walks of their own. Together they cancel out far away.
    for (int i = 0; i < WB_POLES; i++) {
        float fi = float(i);
        float side = mod(fi, 2.0) < 0.5 ? 1.0 : -1.0;
        float m = i < 4 ? 1.0 : -4.0 / 3.0;
        vec2 at = i < 2 ? vec2(side * (1.75 + 0.35 * sin(0.8 * S + fi * 2.0)), 1.3 + 0.8 * sin(0.6 * S + fi * 2.6))
            : (i < 4 ? vec2(side * (1.35 + 0.25 * sin(0.7 * S + fi)), -1.55 + 0.35 * sin(0.9 * S + fi * 1.7))
            : vec2(2.4 * sin(fi * 2.1 + 0.3 * S), 3.6 + 0.8 * cos(fi * 1.7 + 0.5 * S)));
        at.x *= mix(0.62, 1.0, narrow);
        at = yr * at;
        // In the drop the shafts gather round us and the pillars go off.
        float a = fi * WB_TAU / (i < 4 ? 4.0 : 3.0) + 0.5 * S;
        vec2 to = (m > 0.0 ? 0.42 : 3.4) * vec2(cos(a), sin(a));
        gPole[i] = vec3(mix(at, to, gDrop), m);
    }
    gHall = mix(1.15 + 0.18 * bass - 0.35 * built + (kSpace > 0.0 ? 1.1 : 0.42) * kSpace, -1.95 + 0.2 * bass + 0.45 * kSpace, gDrop);
    gSlope = mix((0.42 + 0.18 * built) * (0.35 + 0.65 * kPulse), 0.62, gDrop);
    gShear = 0.5 * sin(0.3 * S) + 0.4 * mid + 0.7 * snare * (SND_SNARE_TOGGLE - 0.5) + 0.8 * kWind;
    gCount = gDrop > 0.0 ? WB_ZEROS : 4;
    gNeck = exp(-3.9 * gDrop);
    for (int i = 0; i < WB_ZEROS; i++) {
        float fi = float(i);
        float a = fi * WB_TAU / 4.0 + 0.4 * sin(0.23 * gT + fi * 1.7) + 0.5 * S;
        float in_ = i < 2 ? 0.0 : (i == 2 ? 0.35 - 0.35 * built : 0.36 - 0.5 * built);
        float r = clamp(0.52 + 0.14 * sin(0.31 * gT + fi * 2.0) + in_ + 0.22 * neonForm() * sin(fi * 2.6 + 0.5), 0.0, 0.985);
        // In the drop three more come in over the rim: one stands in the middle, six round it.
        if (i > 3) r = 1.0;
        r = mix(r, i == 0 ? 0.0 : 0.66 + 0.05 * sin(0.7 * gT + fi * 2.0), gDrop);
        a = mix(a, (fi - 1.0) * WB_TAU / 6.0 + 0.5 * S + 0.10 * sin(0.4 * gT + fi), gDrop);
        gZero[i] = r * vec2(cos(a), sin(a));
        float n = sndChroma(mod(fi * 3.0 + floor(fi / 4.0), 12.0));
        gGlow[i] = n * n * uSoundDrive;
    }
    float tt = 0.17 * gT;
    gTurn = vec2(cos(tt), sin(tt));

    vec3 rd = camRayDir(uv);
    float far = mix(2.75 + 0.6 * sin(0.9 * S) + 0.9 * kSpace, 1.2, gDrop) / pow(narrow, 0.6);
    vec3 ro = vec3(0.0, 0.0, -far);
    float pitch = -1.5708 * gDrop + (1.0 - gDrop) * 0.10 * sin(0.7 * S);
    mat2 pr = wbRot(-pitch);
    ro.yz = pr * ro.yz; rd.yz = pr * rd.yz;
    ro.xz = yr * ro.xz; rd.xz = yr * rd.xz;
    vec3 axis = vec3(0.0, 0.0, 1.0);
    axis.yz = pr * axis.yz; axis.xz = yr * axis.xz;
    gEye = ro;
    gPx = 2.0 / (uResolution.y * uCamFocal);
    const float L = 2.99199;     // from neck to neck of the shaft: a whole turn of wbHall's wave
    gFall = -fract(0.55 * S) * L * gDrop;

    float t = 0.02;
    vec3 g;
    float f = 0.0;
    float n = min(floor(uSteps * 0.5), float(WB_MARCH));
    float FAR = 24.0;
    for (int i = 0; i < WB_MARCH; i++) {
        if (float(i) >= n) break;
        f = wbHall(ro + rd * t, g);
        float d = f / sqrt(1.0 + dot(g.xz, g.xz));
        if (d < 0.002 * t || t > FAR) break;
        t += clamp(0.8 * d, 0.01, 1.2);
    }
    vec3 horizon = wbHeat(0.0, 0.5 + 0.8 * rd.y) * 0.16 + mix(wbHeat(0.0, 1.0), vec3(1.0, 0.7, 0.4), 0.4) * 0.9 * exp(-14.0 * abs(rd.y));
    vec3 col = horizon;
    if (t < FAR) {
        vec3 p = ro + rd * t;
        vec3 nrm = -normalize(g);
        // the flow through the poles: its strength and direction, and the angle round all of them
        vec2 flow = vec2(0.0);
        float u = 0.0;
        float v = 0.0;
        for (int i = 0; i < WB_POLES; i++) {
            vec2 d = p.xz - gPole[i].xy;
            float r2 = dot(d, d) + 0.003;
            u -= gPole[i].z * 0.5 * log(r2);
            v -= gPole[i].z * atan(d.y, d.x) / WB_TAU;
            flow -= gPole[i].z * d / r2;
        }
        float speed = length(flow);
        float px = gPx * t / max(abs(dot(nrm, rd)), 0.12);
        float w = px * speed / sqrt(1.0 + gSlope * gSlope * speed * speed) ;
        // The same web is thrown over the land from the one that hangs there, and past its rim turned inside out.
        vec2 q = p.xz / 2.6;
        float q2 = max(dot(q, q), 1e-4);
        float out_ = max(q2, 1.0);
        float thrown = smoothstep(1.3, 0.3, q2) * (1.0 - gDrop);
        vec4 web = thrown > 0.0 ? wbWeb(q / out_, px / 2.6 / out_, p.y > 0.0 ? 0.08 : 0.0, 0.25, min(gIters, 3.0)) : vec4(0.0);
        web.a *= thrown;
        // the net, finer where there is room
        float oct = clamp(-log2(w * 60.0), 1.0, 7.0);
        float k = exp2(floor(oct));
        float mixo = fract(oct);
        vec2 uvn = vec2(u, (v + 0.12 * gShear * u) * WB_TAU);
        vec2 n1 = abs(fract(uvn * k / WB_TAU * 4.0) - 0.5);
        float wk = w * k * 4.0 / WB_TAU;
        // Field lines and levels stand up from the ground as cords, thick ones, and thinner ones between them.
        vec2 way2 = speed > 1e-4 ? flow / speed : vec2(1.0, 0.0);
        vec2 lean = vec2(0.0);
        float net = 0.0;
        float kk = k * 2.0 / WB_TAU;
        for (int o = 0; o < 3; o++) {
            kk *= 2.0;
            float so = float(o) - mixo;
            float much = smoothstep(-1.0, 0.0, so) * smoothstep(2.0, 1.0, so);
            vec2 e = fract(uvn * kk + 0.5) - 0.5;
            much *= smoothstep(0.30, 0.08, w * kk);
            vec2 cord = max(1.0 - 30.0 * e * e, 0.0);
            cord *= cord * vec2(0.55, 1.0);
            lean += much * e * cord * 16.0;
            net = max(net, much * max(cord.x, cord.y) * (1.0 - 0.22 * float(o)));
        }
        nrm = normalize(nrm + 0.55 * vec3(way2.x * lean.x - way2.y * lean.y, 0.0, way2.y * lean.x + way2.x * lean.y));
        float heat = 0.5 + 0.5 * u / (0.7 + abs(u));
        heat = mix(heat, 0.5 + 0.5 * sin(3.0 * atan(p.z, p.x) + 1.3 * p.y + S), gDrop);
        vec2 cell = floor(uvn * k / WB_TAU * 4.0 + 0.5);
        float tone = 0.5 + 0.5 * sin(cell.x * 1.9 + 2.7 * mod(cell.y, 4.0 * k) + 0.5 * gT);
        vec3 l = normalize(vec3(0.0) - p);
        float dif = clamp(dot(nrm, l), 0.0, 1.0);
        float rim = pow(1.0 - clamp(-dot(nrm, rd), 0.0, 1.0), 3.0);
        float lit = 0.16 + 2.3 * dif / (1.0 + 0.12 * dot(p, p));
        vec3 base = wbHeat(0.0, heat) * 0.09;
        // silk: the sheen runs across the threads
        float sheen = pow(abs(dot(normalize(rd + l), nrm)), 12.0);
        vec3 silk = wbHeat(0.10 * tone, heat) * (0.07 + 0.50 * tone * tone * tone);
        col = base + mix(silk, web.rgb * 1.3, 0.6 * web.a) * lit * 1.6 + sheen * wbHeat(0.0, 1.0 - heat) * 0.7 * lit;
        col += net * wbHeat(0.0, heat) * (0.28 + 1.25 * lit + 1.3 * pow(clamp(dot(nrm, normalize(l - rd)), 0.0, 1.0), 14.0)) * (0.7 + 0.8 * gHat) * (1.0 + 0.7 * gDrop);
        col += rim * wbHeat(0.0, 1.0 - heat) * 0.16;
        // dew where the threads cross
        float dew = length(max(vec2(0.5) - n1, 0.0));
        col += (1.0 - smoothstep(0.02, 0.05 + 2.0 * wk, dew)) * smoothstep(0.35, 0.1, wk) * vec3(1.0, 0.9, 0.75) * lit * (0.5 + 2.2 * gHat);
        col = mix(horizon, col, exp(-0.0045 * t * t));
    }
    // The webs: one hangs before us with others round it, near and far, each at its own slant; in the drop they
    // turn face on and string themselves one after another down the shaft.
    vec3 right = vec3(yr[0].x, 0.0, yr[0].y);
    vec3 ahead = vec3(yr[1].x, 0.0, yr[1].y);
    for (int k = 3; k >= 0; k--) {
        float fk = float(k);
        vec3 hang = k == 0 ? vec3(-1.22 * cos(0.62 * S - 0.4), -0.50 * cos(0.41 * S), -1.25) : (k == 1 ? vec3(0.38 * sin(0.7 * S), 0.10 * sin(1.1 * S), 0.0)
            : (k == 2 ? vec3(-1.45 + 0.4 * sin(0.6 * S), 0.38, 2.1) : vec3(1.75, -0.30 + 0.2 * sin(0.8 * S), 3.0)));
        hang.x *= mix(0.6, 1.0, narrow);
        vec3 at = right * hang.x + vec3(0.0, hang.y, 0.0) + ahead * hang.z;
        at = mix(at, axis * (fk * L + gFall), gDrop);
        float slant = (1.0 - gDrop) * (k == 1 ? 0.62 * sin(0.9 * S + 0.7) : 0.75 * sin(fk * 2.3 + 0.6 * S + 1.0));
        float nod = (1.0 - gDrop) * 0.30 * sin(fk * 1.7 + 0.8 * S);
        vec3 e1 = normalize(mix(right, right * cos(slant) + ahead * sin(slant), 1.0));
        vec3 nn = normalize(axis * cos(slant) - right * sin(slant) + vec3(0.0, nod, 0.0));
        e1 = normalize(e1 - nn * dot(e1, nn));
        vec3 e2 = cross(nn, e1);
        float dn = dot(rd, nn);
        dn = abs(dn) < 1e-3 ? 1e-3 : dn;
        float td = dot(at - ro, nn) / dn;
        if (td < 0.05 || td > t) continue;
        vec3 p = ro + rd * td - at;
        float R = mix(k == 0 ? 0.85 : (k == 1 ? 1.0 : 0.72), 0.9, gDrop);
        vec2 z = wbRot(fk * 0.9 + (mod(fk, 2.0) * 2.0 - 1.0) * 0.25 * S) * vec2(dot(p, e1), dot(p, e2)) / R;
        if (dot(z, z) > mix(2.2, 5.3, gDrop)) continue;
        int petals = k == 0 ? 4 : (k == 1 ? 6 : (k == 2 ? 3 : 5));
        float cusp = min((0.46 + 0.36 * sin(0.8 * S + fk * 2.1)) * gCusp + 0.45 * max(kPetal, 0.0) + 0.25 * gKick * float(k == 1), 0.98) / float(petals) * (1.0 - gDrop);
        vec3 way = wbPetal(z * (1.0 + 0.6 * cusp), petals, cusp);
        z = way.xy;
        float r = length(z);
        if (r > mix(1.12, k > 1 ? 1.12 : 2.3, gDrop) || way.z > 50.0) continue;
        // In the drop the threads burst through the rim and run on outside it, as the web seen in a round mirror.
        float past = r;
        if (r > 1.0 && gDrop > 0.0) { z /= r * r; r = 1.0 / r; }
        z += 0.05 * gShiver * sin(7.0 * z.yx + 2.0 * sin(5.0 * z + gT) + gT) * (1.0 - min(r * r, 1.0));
        z = wbRot(gWind * (1.0 - min(r * r, 1.0))) * z;
        float w = gPx * td / R / max(abs(dn), 0.2) * (1.0 + abs(gWind));
        vec4 web = r < 1.0 ? wbWeb(z, w / max(way.z, 0.25) / max(past * past, 1.0), 0.03 * fk, past > 1.0 ? 0.0 : mix(gGlass, 0.45 * gGlass, gDrop), past > 1.0 ? min(gIters, 2.0) : gIters - mix(k == 1 ? 0.0 : 0.7, 0.6 * fk, gDrop)) : vec4(0.0);
        web.a *= exp(-0.5 * max(past - 1.0, 0.0)) * (past > 1.0 ? gDrop * smoothstep(2.25, 1.3, past) * smoothstep(0.0, 0.5, t - td) : 1.0);
        float hoop = 1.0 - smoothstep(0.018, 0.018 + 2.0 * w, abs(past - 1.0) * way.z);
        web = mix(web, vec4(mix(vec3(1.0, 0.62, 0.20), wbHeat(0.0, 1.0), 0.3) * (0.4 + 0.8 * abs(sin(3.0 * atan(z.y, z.x) + gT))), 1.0), hoop);
        float seen = smoothstep(0.1, 0.8, td);
        col = mix(col, web.rgb * 1.25 * mix(1.0, 0.6, smoothstep(3.0, 7.0, td)), web.a * seen);
    }
    col = max(mix(vec3(dot(col, vec3(0.3, 0.59, 0.11))), col, 1.25), 0.0);
    col = 1.0 - exp(-1.4 * col);
    fragColor = vec4(grade(col), 1.0);
}

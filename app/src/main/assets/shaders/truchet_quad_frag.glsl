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

// Truchet Quad: a floor of crystal wedges that split in five, and those in five, until no two of them face the same way.
//
// FRACTAL: Conway's pinwheel tiling. A right triangle with legs 1 and 2 falls into five of its own shape, each smaller by
// the root of 5 and turned by an angle that is no fraction of a circle; split for ever, and the tiles point in every
// direction there is. Each tile is a prism here, its top a mirror tipped its own way, so one light finds another set of
// them at every moment. A tile that has not split yet is five that still lie flush: splitting is only their rising.
// The tiling is the same at every size about one point, and grows out of it without end.
// THE DROP: the wedges draw apart and each turns about itself like its name, a second field hangs down from above, and
// both are wound into a whirl.
//
// ---- audio ------------------------------------------------------------------
//
//   bass       the ground heaves in long waves
//   kick       a ring runs outward, wedges leaping as it passes
//   snare      tiles split
//   spectrum   the wedges stand as tall as their own band is loud
//   mids       tip the mirrors
//   hats       glint on the edges
//   pitch      the height of the light
//   build      a finer split with every bar, the wedges higher, the eye lower
//   drop       a cavern of two whirling fields, wedge against wedge
//   section    another key of colour, another way round
//
// ---- the six knobs ----------------------------------------------------------
//
//   PULSE    Leap       how far wedges jump on kick and band
//   TEXTURE  Splits     a few great tiles .. split down to splinters
//   FLOW     Spin       wedges at rest .. each turned about itself
//   TONE     Mirror     turns the colours of glass and light
//   BUILD    Height     a flat floor .. a forest of columns
//   SPACE    Ground     a level plain .. hills and hollows
//
// Complexity (Morph) and Fractal split further, Warp and Turbulence roll the ground, Spawn hangs the upper field in at any
// time, Front layer raises the near ground, Back layer the far.
//
// Written from scratch from Conway's and Radin's tiling; no code was taken from any published shader.

#define PW_TAU 6.2831853
#define PW_STEPS 60
#define PW_DEEP 12
const vec2 PW_MID = vec2(0.66666667, 0.33333333);

vec3 gInk[12];
float gZoom;
float gLast;      // no tile is split below this size
float gSplit;     // how far tiles of the middle sizes have split
float gTip;
float gTall;
float gLeap;
float gRing;
float gRingK;
float gRoll;
float gFunnel;
float gClock;
float gEq[8];
// the tile over a point, by pwTile()
vec2 gQ;          // where in it, in its own frame, legs 2 and 1
mat2 gJ;          // from the ground to that frame
float gSize;
float gCode;      // a number for its last few places in the splitting
float gHigh;
vec2 gLean;       // slope of its top
float gBase;
float gFree;
float gRoof;
vec3 gLines;

vec3 pwInk(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    vec3 x = vec3(0.0, 4.0, 8.0) - fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x.x + k), 0.0), b = max(1.0 - abs(x.y + k), 0.0), c = max(1.0 - abs(x.z + k), 0.0);
    a.x += max(-x.z - 3.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}

/** The rolling ground under the wedges. */
float pwGround(vec2 p) {
    float r = length(p);
    float a = 0.55 * sin(0.8 * p.x + 0.45 * gClock) * sin(0.65 * p.y - 0.33 * gClock) + 0.25 * sin(1.3 * (p.x + p.y) + 0.6 * gClock);
    a += 0.05 * r * (1.0 - gFunnel);
    float arm = r > 1e-4 ? sin(3.0 * atan(p.y, p.x) + 4.5 * log(r + 0.05) - 1.5 * gClock) : 0.0;
    float w = 0.60 * arm * smoothstep(0.1, 1.2, r) - 2.4 / (1.0 + 1.5 * r * r) + 0.075 * r * r;
    return mix(a * gRoll, w, gFunnel);
}

/**
 * The tile over p, and how high it stands. finest: nothing smaller is looked for. ink: draw the borders too.
 * Well above everything a tile can bear it is not looked into: gFree is then the clear height over (and under) p.
 */
void pwTile(vec3 at, float finest, bool ink) {
    vec2 p = at.xz;
    float land = pwGround(p);
    float steep = mix(0.75 * gRoll, 3.0 + 0.16 * length(p), gFunnel);
    gFree = 0.0;
    float s = gZoom;
    vec2 q = vec2(0.75, 0.25) + p / s;
    mat2 J = mat2(1.0 / s, 0.0, 0.0, 1.0 / s);
    float code = 0.0;
    float open = 1.0;
    float high_ = 0.0;
    vec2 lean = vec2(0.0);
    vec2 middle = vec2(0.0);
    gLines = vec3(0.0);
    vec2 way = vec2(cos(0.31 * gClock), sin(0.31 * gClock));
    for (int i = 0; i < PW_DEEP; i++) {
        if (!ink) {
            float bear = 0.9 * s / (1.0 + 0.4 * s) * (1.8 * gTall + 1.2 * gTip) + 2.3 * s * (length(lean) + steep) + gRingK + 0.5 * abs(uFrontLayer) + 0.5 * abs(uBackLayer);
            float free = min(at.y - land - high_ - bear, gRoof + 0.55 * land * gFunnel - 0.45 * high_ - at.y - bear);
            if (free > 0.0) { gFree = free; break; }
        }
        // Does this tile split? The greatest always, the smallest never, those between as the music has it.
        float size = 0.4472136 * s;
        float more = smoothstep(gLast, 1.8 * gLast, size) * smoothstep(finest, 2.0 * finest, size);
        float mine = 0.5 + 0.5 * sin(PW_TAU * code * 0.13 + 0.5 * gClock);
        more *= max(smoothstep(0.9, 1.6, size), smoothstep(mine - 0.22, mine + 0.22, gSplit));
        if (!ink) open *= more;
        else open *= smoothstep(finest, 2.0 * finest, size);
        if (open < 0.015) break;
        // Where the height from the right angle meets the long side the tile parts in two; the greater part again in four.
        vec2 h = q - vec2(0.4, 0.8);
        float a = 2.0 * h.x - h.y;
        float b = -h.x - 2.0 * h.y;
        float id;
        mat2 M;
        if (a < 0.0) { q = vec2(b, -a); id = 0.0; M = mat2(-1.0, -2.0, -2.0, 1.0); }
        else {
            q = vec2(a, b);
            M = mat2(2.0, -1.0, -1.0, -2.0);
            if (a > 2.0) { q.x -= 2.0; id = 1.0; }
            else if (b > 1.0) { q.y -= 1.0; id = 2.0; }
            else if (0.5 * a + b > 1.0) { q = vec2(2.0 - a, 1.0 - b); id = 3.0; M = -M; }
            else id = 4.0;
        }
        J = M * J;
        s = size;
        code = mod(code, 25.0) * 5.0 + id;
        vec2 off = q - PW_MID;
        middle = p - s * s * (off * J);
        float band = gEq[int(clamp(2.0 - 1.6 * log2(s) + 0.6 * id, 0.0, 7.0))];
        float up = (id == 3.0 ? 1.0 : (id == 0.0 ? 0.55 : (id == 1.0 ? -0.35 : 0.1))) + 0.24 * band * gLeap;
        // The great tiles rise no higher than the middling ones: the land stays a floor.
        float hs = s / (1.0 + 0.8 * s * s);
        high_ += open * gTall * hs * up;
        vec2 dir = vec2(way.x + 0.5, way.y + 0.6) * (0.4 + 0.12 * id);
        high_ += open * gTip * hs * dot(off, dir);
        lean += open * gTip * hs * (dir * J);
        if (ink) {
            float d = min(min(q.x, q.y), (1.0 - 0.5 * q.x - q.y) * 0.894) * s;
            float w = 0.006 * s + 0.4 * finest;
            float hot = exp(-d / w) * open;
            gLines += pwInk(0.16 + 0.11 * log2(s) + 0.05 * id) * hot * min(1.0, 0.02 * s / finest + 0.15) * (0.35 + 1.2 * band);
        }
    }
    float r = length(middle);
    float base = pwGround(middle);
    float ring = (r - gRing);
    base += gRingK * exp(-3.0 * ring * ring);
    base += 0.5 * (uFrontLayer * exp(-0.3 * r * r) + uBackLayer * (1.0 - exp(-0.05 * r * r)));
    gQ = q; gJ = J; gSize = s; gCode = code; gBase = base; gHigh = high_ + base; gLean = lean;
}

/** Light from everywhere, for the mirrors: flowing bands of the same inks. */
vec3 pwAir(vec3 d) {
    vec3 w = d * 1.8;
    for (int i = 0; i < 3; i++) w += 0.45 * sin(w.yzx * (1.6 + 0.4 * float(i)) + vec3(0.0, 1.9, 4.0) + (i == 1 ? -0.20 : 0.26) * gClock);
    float v = 0.8 * w.x + 0.7 * w.y - 0.5 * w.z;
    float e = 0.5 + 0.5 * sin(PW_TAU * v);
    return pwInk(0.10 * v + 0.35 + 0.15 * d.y) * (0.06 + 0.95 * e * e * e);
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
    float into = smoothstep(0.0, 0.9, clamp(SND_BAR_PHASE, 0.0, 1.0));
    float barsIn = mod(SND_BAR_COUNT, 600.0) + into;
    float climb = SND_CLIMB;
    float tight = 1.0 - exp(-0.45 * climb);
    float drop = SND_IN_DROP;
    float sect = SND_SECTION_GLIDE;
    float pulse = 2.0 * k0;
    gClock = clock.x + 0.5 * clock.y;

    float tone = 0.62 * (k3 - 0.5) + 0.86 + 0.19 * sect + 0.05 * climb + 0.006 * clock.y + 0.08 * SND_CHORD_HUE + 0.82 * drop;
    for (int i = 0; i < 12; i++) {
        float x = float(i) / 12.0;
        float t = tone + 0.15 * sin(PW_TAU * x) + 0.42 * smoothstep(0.35, 0.50, x) * smoothstep(0.92, 0.76, x);
        vec3 c = 0.5 + 0.5 * cos(PW_TAU * (vec3(0.0, 0.31, 0.64) + t));
        gInk[i] = neonPal(mix(c, c * c * 1.35, 0.65), t);
    }
    for (int i = 0; i < 8; i++) gEq[i] = sndSpectrum(0.05 + 0.10 * float(i)) * live;

    float grow = 0.10 * clock.x + 0.05 * clock.y;
    gZoom = 125.0 * exp(1.6094379 * fract(grow / 1.6094379));
    float more = 0.35 * clamp(uMorph, 0.0, 1.0) + 0.5 * clamp(uFractal, 0.0, 1.0);
    gLast = 0.13 * exp2(-1.4 * (k1 - 0.5) * 2.0 - more);
    gSplit = mix(0.05, 0.75, k1) + 0.22 * sin(PW_TAU * 83.0 / 600.0 * barsIn) + 0.45 * tight + 0.03 * snare - 0.10 * drop;
    gTip = (0.32 + 0.06 * mids) * mix(0.1, 1.9, k4) * mix(1.0, 1.5, drop);
    gTall = mix(0.01, 0.60, k4 * (0.35 + 0.65 * k4)) * (1.0 + 0.7 * tight);
    gLeap = pulse * sqrt(pulse);
    gRing = 7.0 * (1.0 - kick);
    gRingK = 0.22 * pulse * smoothstep(0.02, 0.35, kick);
    gRoll = mix(0.10, 1.75, k5) * (0.93 + 0.12 * bass) + 0.5 * neonFlow() + 0.4 * neonChaos() * sin(1.3 * clock.y);
    gFunnel = drop;
    float gap = mix(0.985, 0.70, clamp(drop + 1.4 * max(k2 - 0.5, 0.0), 0.0, 1.0));
    float spin = (0.55 * drop + 1.1 * max(k2 - 0.5, 0.0));

    float way = 0.12 * clock.x + 1.3 * sect + 0.5 * sin(PW_TAU * 29.0 / 600.0 * barsIn) + 0.2 * clamp(uCamPos.x, -1.5, 1.5) + 0.25 * drop * clock.y;
    float off = mix(2.6 + 0.8 * sin(PW_TAU * 91.0 / 600.0 * barsIn), mix(2.0, 1.25, drop), max(tight, drop));
    off *= exp2(1.2 * (k5 - 0.5));
    vec3 ro = vec3(off * sin(way), 0.0, off * cos(way));
    float high_ = mix(1.9 + 0.8 * sin(PW_TAU * 67.0 / 600.0 * barsIn + 1.0), 1.25, tight);
    high_ *= exp2(1.6 * (k5 - 0.5));
    ro.y = mix(high_, 2.5 + 0.5 * sin(0.5 * clock.x), drop) * (1.0 - 0.2 * uCamDolly);
    // Never into the ground: ride over it.
    ro.y += (pwGround(ro.xz) + 1.2 * gTall) * (1.0 - drop);
    vec3 aim = vec3(-0.5 * sin(way + 1.0), mix(-0.25, -0.55, drop), -0.5 * cos(way + 1.0));
    vec3 fw = normalize(aim - ro);
    float bank = 0.35 * sin(0.27 * clock.x + sect) + 0.3 * drop * sin(0.4 * clock.y);
    vec3 rt = normalize(cross(vec3(sin(bank), cos(bank), 0.0), fw));
    vec3 up = cross(fw, rt);
    float narrow = clamp(uSceneView.x, 0.42, 1.0);
    float focal = uCamFocal * mix(0.82, 0.62, drop) * mix(0.8, 1.0, narrow);
    vec3 rd = normalize(mat3(rt, up, fw) * (uCamBasis * vec3(uv, focal)));
    rd.y += abs(rd.y) < 1e-4 ? 1e-4 : 0.0;
    float px = 1.3 / (uResolution.y * max(focal, 0.2));
    float tone_ = mix(0.5, clamp(SND_PITCH_HEIGHT, 0.0, 1.0), clamp(SND_PITCH_CONFIDENCE, 0.0, 1.0));
    vec3 key = normalize(0.8 * rt + (0.30 + 0.9 * tone_) * vec3(0.0, 1.0, 0.0) + 0.5 * fw);
    gRoof = mix(9.0, 4.8, max(drop, clamp(uSpawn, 0.0, 1.0)));

    // Nothing stands higher than this: begin there, and give up beyond.
    float ceil_ = 0.35 + 3.4 * gTall + 0.8 * gRoll + gRingK + 0.5 * max(uFrontLayer, 0.0);
    float t = 0.02;
    if (drop < 0.01 && ro.y > ceil_ && rd.y < 0.0) t = (ceil_ - ro.y) / rd.y;
    vec3 n = vec3(0.0, 1.0, 0.0);
    int what = 0;     // 1 top, 2 side, 3 the floor between
    float above = 1.0;
    float size = 1.0, code = 0.0, topAt = 0.0;
    float edge = 1.0;
    int most = int(clamp(uSteps * 0.60, 30.0, float(PW_STEPS)));
    for (int i = min(int(uLife), 0); i < PW_STEPS + 1; i++) {
        vec3 p = ro + rd * t;
        bool last = what > 0 || i >= most || t > 26.0 || (drop < 0.01 && uSpawn <= 0.0 && rd.y > 0.0 && p.y > ceil_);
        // Once it is known what we see, the same tile is read again, borders and all.
        if (last && what == 0) p = vec3(rd.xz / (0.25 + abs(rd.y)) * 1.6, 0.0).xzy;
        pwTile(p, (last && what == 0 ? 0.02 : 1.6 * px * t), last);
        if (last) break;
        vec2 dq = gJ * rd.xz;
        // Out of the tile.
        vec3 f = vec3(gQ, 1.0 - 0.5 * gQ.x - gQ.y);
        vec3 v = vec3(dq, -0.5 * dq.x - dq.y);
        float leave = 1e6;
        for (int k = 0; k < 3; k++) if (v[k] < -1e-9) leave = min(leave, max(-f[k] / v[k], 0.0));
        if (gFree > 0.0) { t += min(leave + 2e-4 + 0.02 * px * t, gFree / abs(rd.y) + 1e-3); continue; }
        // The wedge stands in it a little smaller, turned about its middle.
        float a = spin * sin(gCode * 2.4 + 0.9 * gClock);
        float c = cos(a), s = sin(a);
        mat2 R = mat2(c, s, -s, c);
        vec2 q = R * (gQ - PW_MID) / gap + PW_MID;
        vec2 d2 = R * dq / gap;
        f = vec3(q, 1.0 - 0.5 * q.x - q.y);
        v = vec3(d2, -0.5 * d2.x - d2.y);
        float in_ = 0.0, out_ = leave;
        int side = -1;
        for (int k = 0; k < 3; k++) {
            float at = -f[k] / (abs(v[k]) < 1e-9 ? 1e-9 : v[k]);
            if (v[k] < 0.0) out_ = min(out_, at);
            else if (at > in_) { in_ = at; side = k; }
        }
        // In the drop a second field hangs overhead, its wedges the same ones upside down.
        float slope = dot(gLean, rd.xz);
        float best = 1e6;
        for (int u = 0; u < 2; u++) {
            float sg = u == 0 ? 1.0 : -1.0;
            float rel = sg * p.y - (u == 0 ? gHigh : 0.45 * gHigh - 0.55 * gBase * gFunnel - gRoof);
            float fall = sg * rd.y - (u == 0 ? 1.0 : 0.45) * slope;
            float at = 1e6;
            int w = 0;
            if (in_ < out_) {
                float h = rel + fall * in_;
                if (h < 0.0 && side >= 0) { at = in_; w = 2; }
                else if (h < 0.0 && i > 0) { at = in_; w = 2; }
                else if (fall < 0.0) {
                    float hit = -rel / fall;
                    if (hit < out_ && hit >= in_ - 1e-4) { at = hit; w = 1; }
                }
            }
            float under = sg * p.y - (u == 0 ? gBase : -0.55 * gBase * gFunnel - gRoof) + 0.8 * gSize;
            float down = sg * rd.y < 0.0 ? -under / (sg * rd.y) : 1e6;
            if (down < leave && down < at) { at = max(down, 0.0); w = down < 1e-4 ? 4 : 3; }
            if (at < best) {
                best = at;
                what = w;
                above = sg;
                if (w == 1) n = normalize(vec3(-(u == 0 ? 1.0 : 0.45) * gLean.x, 1.0, -(u == 0 ? 1.0 : 0.45) * gLean.y)) * vec3(1.0, sg, 1.0);
                else if (w == 2) {
                    vec2 e = side == 0 ? vec2(1.0, 0.0) : (side == 1 ? vec2(0.0, 1.0) : vec2(-0.4472136, -0.8944272));
                    vec2 g = (e * R) * gJ * gSize;
                    n = normalize(vec3(-g.x, 0.0, -g.y));
                    if (side < 0) n = -rd;
                }
                else n = vec3(0.0, sg, 0.0);
            }
        }
        if (what > 0) { t += best; size = gSize; code = gCode; topAt = gHigh; continue; }
        t += leave + 2e-4 + 0.02 * px * t;
    }
    vec3 p = ro + rd * t;
    vec3 look = what > 0 ? reflect(rd, n) : rd;
    vec3 air = pwAir(look);
    vec3 col = air * 0.65 + 1.2 * gLines * (0.5 + 0.8 * mids) * smoothstep(-0.05, 0.3, abs(rd.y));
    if (what > 0) {
        float lit = max(dot(n, key), 0.0);
        float spec = pow(max(dot(look, key), 0.0), 24.0);
        float c1 = clamp(-dot(n, rd), 0.0, 1.0);
        float fr = 0.12 + 0.88 * pow(1.0 - c1, 4.0);
        float hue = 0.09 * log2(size) + 0.075 * mod(code, 5.0) + 0.03 * floor(code / 25.0);
        float rd_ = length(p.xz);
        float arm = 0.5 + 0.5 * sin(3.0 * atan(p.z, p.x) + 4.5 * log(rd_ + 0.05) - 1.5 * gClock);
        hue += 0.42 * drop * arm;
        vec3 own = pwInk(hue + 0.02 * gClock) * mix(1.0, 0.45 + 0.9 * arm, drop);
        vec3 c;
        if (what == 1) {
            c = own * (0.10 + 0.55 * lit) + air * (0.30 + 0.9 * fr) * mix(vec3(1.0), own * 1.6, 0.5);
            c += (0.4 + 0.6 * own) * spec * 1.3;
            c += gLines * (0.55 + 0.9 * hat);
        } else if (what == 2) {
            float up_ = (above > 0.0 ? topAt - p.y : 0.2) / max(size, 1e-3);
            c = pwInk(hue + 0.45) * (0.08 + 0.45 * lit) + air * fr * 0.7;
            // Growth lines down the side.
            float course = up_ * mix(4.0, 14.0, k1);
            float cw = px * t / size * 14.0;
            c *= 0.65 + 0.8 * smoothstep(0.55 - cw, 0.65 + cw, abs(fract(course) - 0.5) * 2.0) * smoothstep(0.6, 0.2, cw);
            c *= mix(1.0, 0.35, smoothstep(0.0, 1.2, up_));
            c += pwInk(hue + 0.2) * exp(-22.0 * abs(up_)) * (0.5 + hat);
        } else if (what == 4) {
            // The step between two floors, deep between the wedges: a glow coming up.
            c = pwInk(0.30 + 0.42 * arm + 0.02 * gClock) * (0.05 + 0.16 * bass);
        } else {
            c = pwInk(0.30 + 0.42 * arm + 0.02 * gClock) * (0.05 + 0.16 * bass) + min(gLines, 0.8) * (0.25 + 0.6 * bass);
        }
        if (what > 2) {
            float level = 7.0 * p.y - 0.6 * gClock;
            float lw = 7.0 * px * t * 2.0;
            c += pwInk(0.75 + 0.42 * arm) * smoothstep(0.80 - lw, 0.92 + lw, abs(fract(level) - 0.5) * 2.0) * smoothstep(0.8, 0.2, lw) * (0.35 + 0.5 * bass);
        }
        float r = length(p.xz);
        float ring = r - gRing;
        c += pwInk(0.38) * gRingK * exp(-3.0 * ring * ring) * 1.1;
        float mist = 1.0 - exp(-0.016 * t * t);
        col = mix(c, pwAir(rd) * 0.50, mist);
    }
    col *= 1.3 - 0.2 * smoothstep(0.7, 2.0, length(uv));
    col /= 1.0 + 0.40 * max(col.r, max(col.g, col.b));
    fragColor = vec4(neonFinish(col, 1.75 * neonGlow()), 1.0);
}

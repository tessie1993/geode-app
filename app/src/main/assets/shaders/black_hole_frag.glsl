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

// Black Hole: a turning hole, and every ray of light truly bent round it.
//
// Fractal family: whirls within whirls (a plane rolled up in cells, and those cells rolled up in smaller cells), and
// the photon rings, where the bent light itself repeats the whole picture inside its own rim, smaller each time.
//
// Rays follow Kerr's space in Kerr-Schild coordinates. They cross a disc of streams that curl into eddies, each eddy
// made of eddies; two nests of funnels, the field lines that stand on the poles; and end in a sky of the same whirls,
// or on the hole itself, whose skin carries a faint engraving seen whole, front and back at once. The disc bends into
// waves out of its own plane. In the drop the hole is spun past what it can hold: its darkness opens into a ring,
// and through the ring there is the sky of another space.
//
// Music: the bass raises the disc's bending waves; each kick runs outward through the disc and up the funnels, and
// reaches the inner rings of light a moment later; the snare wrings the eddies; the mids wind the field lines; the
// twelve notes light twelve sectors of the disc; hats strike glints from the finest threads. Each bar of a build tips
// the eye further over the pole, spins the hole up and raises another funnel; the drop opens the ring.
// Morph rolls the streams up tighter, Warp bends the disc, Turbulence sets the small eddies against the large.
// Knobs: 0 PULSE the kick's wave and the bass, 1 TEXTURE broad streams to fine threads, 2 FLOW flat disc to one that
// heaves and curls, 3 TONE the hues, 4 BUILD how fast the hole turns, up to an open ring, 5 SPACE far off to close in.
// Cost: at most 64 steps a ray, each two readings of a closed form; the whirls only where a ray meets a surface.

#define BH_TAU 6.2831853
#define BH_MAX_STEPS 64
#define BH_OUT 44.0

vec3 gRamp[12];
float gSpin;
float gSpin2;
float gSoft;
/** Where the disc ends: the faster the hole turns, the nearer it can come. */
float gIn;
float gPulse;
float gKick;
float gSnare;
float gMidsUp;
float gCurl;
float gFine;
float gDrop;
vec3 gGold;
float gClimb;
/** The disc's bending: how high, how it winds, where it stands. */
vec3 gBend;
vec3 gClock;

mat2 bhRot(float a) {
    float c = cos(a);
    float s = sin(a);
    return mat2(c, -s, s, c);
}

vec3 hue(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    vec3 x = vec3(0.0, 4.0, 8.0) - fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x.x + k), 0.0), b = max(1.0 - abs(x.y + k), 0.0), c = max(1.0 - abs(x.z + k), 0.0);
    a.x += max(-x.z - 3.0, 0.0);
    return mat4x3(gRamp[0], gRamp[1], gRamp[2], gRamp[3]) * a + mat4x3(gRamp[4], gRamp[5], gRamp[6], gRamp[7]) * b + mat4x3(gRamp[8], gRamp[9], gRamp[10], gRamp[11]) * c;
}

/**
 * One slope of the light's way: at x with momentum p, in space turning about z at gSpin. `side` is which of the two
 * spaces the ring joins (1 ours, -1 the other). Gives the velocity and the pull; d tells how near the ring is.
 */
float slope(vec3 x, vec3 p, float side, out vec3 dx, out vec3 dp, out float d) {
    float b = dot(x, x) - gSpin2;
    d = max(sqrt(b * b + 4.0 * gSpin2 * x.z * x.z), 0.02);
    float r2 = b > 0.0 ? 0.5 * (b + d) : 2.0 * gSpin2 * x.z * x.z / (d - b);
    float r = side * max(sqrt(r2), 1.0e-3);
    float c = clamp(x.z / r, -1.0, 1.0);
    vec3 gr = (r * x + vec3(0.0, 0.0, gSpin2 * c)) / d;
    vec3 gc = (vec3(0.0, 0.0, r) - c * x) / d;
    // Once the ring is open its pull is spread over a small width, so that light passes it cleanly.
    float w = 1.0 / (d * d + gSoft);
    float f = 2.0 * r * d * w;
    vec3 gf = 2.0 * d * w * gr + 2.0 * r * (gSoft - d * d) * w * w * (2.0 * r * gr + 2.0 * gSpin2 * c * gc);
    float den = 1.0 / (r * r + gSpin2);
    vec3 k = vec3((r * x.x + gSpin * x.y) * den, (r * x.y - gSpin * x.x) * den, c);
    float s = 1.0 + dot(k, p);
    float a = (r * dot(x.xy, p.xy) + gSpin * (x.y * p.x - x.x * p.y));
    vec3 gs = (gr * dot(x.xy, p.xy) + vec3(r * p.x - gSpin * p.y, r * p.y + gSpin * p.x, 0.0)) * den - (2.0 * r * a * den * den) * gr + p.z * gc;
    dx = p - f * s * k;
    dp = 0.5 * s * s * gf + f * s * gs;
    return r;
}

/** Whether the straight way from a to b leads through the ring. */
bool throughRing(vec3 a, vec3 b) {
    if (a.z * b.z >= 0.0) return false;
    vec2 at = mix(a.xy, b.xy, a.z / (a.z - b.z));
    return dot(at, at) < gSpin2;
}

/** How far x stands over the bent disc. */
float overDisc(vec3 x) {
    float q = max(dot(x.xy, x.xy), 0.01);
    float t = gBend.y * 0.5 * log(q) + gBend.z;
    float rise = gBend.x * smoothstep(4.0, 60.0, q);
    return x.z - rise * (x.x * cos(t) + x.y * sin(t));
}

/**
 * The whirls at q (cells; x closes after a whole number of them): a plane of level streams, rolled up in every cell,
 * the result rolled up in cells half the size, and so on. Every row of cells slides at its own pace, which tears
 * nothing, because a roll is level again at its rim. px: how much of a cell one pixel covers.
 * Gives: x the stream's own number, y how close its edge is (light), z the depth of the curl, w the finest thread.
 */
vec4 whirls(vec2 q, float px, float roll) {
    float deep = 0.0;
    float scale = 1.0;
    float stretch = 1.0;
    for (int i = 0; i < 4; i++) {
        float show = smoothstep(0.5, 0.12, px * scale);
        if (show <= 0.0) break;
        float row = floor(q.y);
        float slide = gClock.x * (0.16 + 0.07 * cos(3.14159265 * row + float(i))) + 0.5 * row;
        q.x += slide;
        vec2 cell = floor(q) + 0.5;
        vec2 c = q - cell;
        float m = max(1.0 - 4.0 * dot(c, c), 0.0);
        float turn = roll * m * m * show * (i == 0 ? 1.0 : 0.15 + 1.4 * gFine) * (i == 1 ? 1.0 - 1.6 * neonChaos() : 1.0);
        c = bhRot(turn) * c;
        deep += m * m * show / (1.0 + 0.6 * float(i));
        stretch *= 1.0 + 0.55 * abs(turn) * m;
        q = (cell + c) * 2.0;
        scale *= 2.0;
        q.x -= 2.0 * slide;
    }
    float y = q.y / scale;
    float w = max(px * stretch, 1.0e-4);
    float n = y * 3.0;
    float e = (0.5 - abs(fract(n) - 0.5)) / 3.0;
    float width = 0.016 + 0.9 * w;
    float edge = exp(-e * e / (width * width)) * min(1.0, 0.03 / width + 0.25);
    vec2 e2 = (0.5 - abs(fract(y * vec2(12.0, 24.0)) - 0.5)) / vec2(12.0, 24.0);
    vec2 w2 = vec2(0.007, 0.004) + 0.7 * w;
    e2 = exp(-e2 * e2 / (w2 * w2)) * vec2(smoothstep(0.05, 0.012, w), smoothstep(0.025, 0.006, w));
    float fine = e2.x * min(2.0 * gFine, 1.0) + e2.y * max(2.0 * gFine - 1.0, 0.0);
    // A stream's own number, blended across its edge so that nothing crawls there.
    float id = floor(n) + smoothstep(0.5 - 1.5 * w - 0.02, 0.5 + 1.5 * w + 0.02, fract(n) - 0.0) ;
    return vec4(id, edge, deep, fine);
}

float notes(float turn) {
    float x = fract(turn) * 12.0;
    float i = floor(x);
    return mix(sndChroma(i), sndChroma(i + 1.0), smoothstep(0.0, 1.0, x - i)) * clamp(SND_DRIVE * 1.6, 0.0, 1.0) * min(0.25 + 0.75 * gPulse, 1.6);
}

void setup() {
    gPulse = mix(0.0, 2.0, clamp(uKnob[0], 0.0, 1.0));
    float drive = clamp(SND_DRIVE * 1.7, 0.0, 1.2);
    gClock = uSoundTimeSped;
    gKick = sndShaped(clamp(SND_KICK_ENV, 0.0, 1.0));
    gSnare = clamp(SND_SNARE_ENV, 0.0, 1.0) * drive;
    gMidsUp = clamp(SND_MID_ATT * 0.4, 0.0, 1.0) * drive;
    gDrop = SND_IN_DROP;
    gClimb = SND_CLIMB;
    float flow = clamp(uKnob[2], 0.0, 1.0);
    gCurl = (0.2 + 7.2 * flow) * (0.75 + 0.5 * neonForm()) + min(2.0 * flow, 1.0) * (0.7 * gMidsUp + 0.9 * gSnare * gPulse + 0.25 * min(gClimb, 5.0));
    gFine = clamp(uKnob[1], 0.0, 1.0);
    gBend = vec3(0.60 * flow * (0.4 + 1.2 * flow) * (0.45 + 0.65 * neonFlow() + (0.5 * SND_BASS_ATT * drive) * gPulse) * (1.0 - 0.55 * gDrop) + 0.10 * neonFlow() + 0.30 * flow * (1.0 - gDrop) * exp(-0.45 * gClimb), 1.7, 0.21 * gClock.x);
    float spin = uKnob[4] < 0.5 ? mix(0.2, 0.86, 2.0 * uKnob[4]) : mix(0.86, 1.5, 2.0 * uKnob[4] - 1.0);
    spin += (1.0 - exp(-0.35 * gClimb)) * 0.11;
    spin = mix(spin, 1.15 + 1.6 * uKnob[4] + 0.15 * sin(0.4 * gClock.x), smoothstep(0.15, 1.0, gDrop));
    gSpin = spin;
    gSpin2 = spin * spin;
    gIn = 1.9 + 3.4 * smoothstep(0.86, 0.1, spin);
    gSoft = 1.6 * smoothstep(0.97, 1.25, spin);
    float tone = 0.33 + 0.68 * neonKnob(3) + 0.13 * SND_SECTION_GLIDE + 0.010 * gClock.y - 0.36 * gDrop - 0.055 * min(gClimb, 6.0);
    gGold = 0.5 + 0.5 * cos(BH_TAU * (tone + 0.56 + vec3(0.0, 0.33, 0.67)));
    gGold = mix(gGold * gGold, vec3(1.0, 0.9, 0.75), 0.25);
    for (int i = 0; i < 12; i++) {
        float t = float(i) / 12.0;
        // Few hues at once: the ramp swings out and back through two fifths of the wheel.
        float h = tone + 0.21 * sin(BH_TAU * t) + 0.05 * sin(2.0 * BH_TAU * t);
        vec3 own = 0.5 + 0.5 * cos(BH_TAU * (h + vec3(0.0, 0.33, 0.67)));
        own = own * own * (3.0 - 2.0 * own);
        own = neonPal(own, h);
        gRamp[i] = max(mix(vec3(dot(own, vec3(0.299, 0.587, 0.114))), own, 1.45), 0.0);
    }
}

void main() {
    vec2 uv = growBirths2(view());
    setup();
    float bars = max(SND_BAR_COUNT - 1.0 + smoothstep(0.0, 0.9, SND_BAR_PHASE), 0.0);
    float lift = 1.0 - exp(-0.45 * gClimb);
    // The view: tilted over the disc in a verse, climbing over the pole bar by bar, and above the open ring in a drop.
    float over = 0.80 - 0.10 * cos(1.2 * bars - 2.5) + 0.30 * lift;
    over = mix(over, 1.12 + 0.16 * sin(0.45 * bars + 1.0), gDrop);
    float away = mix(38.0, 17.0, clamp(uKnob[5], 0.0, 1.0)) * (1.0 + 0.20 * sin(1.0 * bars - 0.6) - 0.16 * lift);
    away = mix(away, 0.17 * away, gDrop);
    away /= pow(clamp(uSceneView.x, 0.3, 1.0), 0.6);
    // In a verse the disc leans across the picture and runs out of it on one side.
    float calm = (1.0 - lift) * (1.0 - gDrop);
    float bank = 0.56 * calm + mix(0.42, 0.10, calm) * sin(0.9 * bars + 0.6) + 0.3 * gDrop * sin(0.16 * gClock.x);
    uv = bhRot(bank) * uv + vec2(min(uSceneView.x, 1.0) * mix(0.22 * sin(0.8 * bars), 0.40, calm), 0.13 * cos(0.6 * bars)) * (1.0 - 0.5 * gDrop);

    vec3 ro;
    vec3 rd;
    camAround(uv, away, CAM_SPIN_UNIT * 2.0, ro, rd);
    vec3 axis = normalize(cross(ro, vec3(0.0, 1.0, 0.0)) + vec3(1.0e-5, 0.0, 0.0));
    float ca = cos(over);
    float sa = sin(over);
    ro = ro * ca + cross(axis, ro) * sa + axis * dot(axis, ro) * (1.0 - ca);
    rd = rd * ca + cross(axis, rd) * sa + axis * dot(axis, rd) * (1.0 - ca);
    // The hole's own axis is z.
    vec3 x = vec3(ro.x, -ro.z, ro.y);
    vec3 p = vec3(rd.x, -rd.z, rd.y);
    mat2 about = bhRot(0.30 * bars);
    x.xy = about * x.xy;
    p.xy = about * p.xy;

    // Light has no mass: scale the momentum until that is so here.
    float side = 1.0;
    vec3 dx;
    vec3 dp;
    float d;
    {
        float r = length(x);
        float f = 2.0 / r;
        float kd = dot(x / r, p);
        float a = 1.0 - f * kd * kd;
        float h = f * kd;
        p *= (h + sqrt(h * h + a * (1.0 + f))) / a;
    }
    float pixel = 2.0 / (uCamFocal * uResolution.y);
    float rim = 1.0 + sqrt(max(1.0 - gSpin2, 0.0));
    bool hole = gSpin < 1.0;
    float stepLen = 0.17 * clamp(90.0 / max(uSteps, 30.0), 0.8, 1.6);
    int count = int(clamp(uSteps * 0.62, 24.0, float(BH_MAX_STEPS)));

    vec3 col = vec3(0.0);
    float through = 1.0;
    float bent = 0.0;
    vec3 last = vec3(0.0);
    float far = 0.0;
    bool caught = false;
    float over0 = overDisc(x);
    float shell0 = log2(max(length(x) - abs(x.z), 1.0e-3));
    vec3 ember = vec3(0.0);
    float near = mix(1.0, 0.6, gDrop);
    float fall = 0.22 * gClock.x;
    // The kick's front: how far out it has got, as a logarithm of the radius.
    float front = 0.5 + 2.4 * (1.0 - sqrt(gKick));
    float frontOn = smoothstep(0.0, 0.25, gKick) * gPulse;

    for (int i = 0; i < count; i++) {
        float r = slope(x, p, side, dx, dp, d);
        float h = stepLen * sqrt(d) * (d < 12.0 ? near : 1.0);
        if (hole && r < rim * 1.02) {
            caught = true;
            break;
        }

        if (r * side > 46.0 && dot(x, dx) > 0.0) {
            break;
        }
        float dmid;
        vec3 dx2;
        vec3 dp2;
        vec3 xm = x + 0.5 * h * dx;
        slope(xm, p + 0.5 * h * dp, throughRing(x, xm) ? -side : side, dx2, dp2, dmid);
        vec3 xn = x + h * dx2;
        p += h * dp2;
        vec3 now = normalize(dx2);
        if (i > 0) bent += length(cross(last, now));
        last = now;
        far += h;
        if (gSoft > 0.0 && d < 2.0) {
            // The ring itself: a thread of fire that the notes play on.
            float t = atan(xn.y, xn.x) / BH_TAU;
            float g = min(h * 2.6 * exp(-7.0 * d * d), 1.0) * min(gSoft, 1.0);
            g *= 0.40 + 0.60 * sin(BH_TAU * (24.0 * t + 1.3 * log(d + 0.02) - 0.5 * gClock.z)) * sin(BH_TAU * (9.0 * t - 0.8 * log(d + 0.02) + 0.3 * gClock.x));
            ember += through * g * mix(hue(0.75 + 0.5 * t), gGold, 0.35 + 0.4 * gKick) * (0.55 + 1.6 * notes(t));
            through *= 1.0 - 0.8 * g;
        }

        // What was crossed on this step: the bent disc, or one of the funnels.
        float over1 = overDisc(xn);
        // In the other space the funnels stand all about, and stream past for ever: one is the next, a quarter as wide.
        float shell1 = log2(max(length(xn) - abs(xn.z), 1.0e-3));
        if (side < 0.0) shell1 = 0.5 * shell1 + fall;
        float tDisc = over0 * over1 < 0.0 ? over0 / (over0 - over1) : 2.0;
        float level = max(floor(shell0), floor(shell1));
        float tShell = floor(shell0) != floor(shell1) && (side < 0.0 || (level > -1.5 && level < 1.5)) ? (level - shell0) / (shell1 - shell0) : 2.0;
        for (int s = 0; s < 2; s++) {
            float t = min(tDisc, tShell);
            if (t > 1.0) break;
            float kind = 1.0;
            if (tDisc <= tShell) tDisc = 2.0;
            else {
                kind = 3.0 + level;
                tShell = 2.0;
            }
            vec3 at = mix(x, xn, t);
            if (kind < 1.5) {
                float e = overDisc(at);
                t = clamp(t + (e * over0 > 0.0 ? 1.0 : -1.0) * abs(e) / abs(over0 - over1), 0.0, 1.0);
                at = mix(x, xn, t);
            }
            float rho = length(at.xy);
            float R = length(at);
            float turn = atan(at.y, at.x) / BH_TAU;
            float lr = log(R);
            float show;
            vec2 q;
            float roll;
            vec3 way = now;
            float px;
            float tint;
            float band = kind < 1.5 ? 1.0 / 6.0 : 1.0 / 12.0;
            if (kind < 1.5) {
                show = smoothstep(gIn * 0.9, gIn * 1.35, rho) * smoothstep(BH_OUT, BH_OUT * 0.3, rho);
                // Seven cells round, six arms: the streams climb six rows on the way round, so they run inward as open spirals.
                q = vec2(7.0 * turn - 0.65 * lr - 0.2 * gClock.x, 1.9 * lr + 6.0 * turn + 0.05 * gClock.x);
                roll = gCurl;
                px = pixel * far * 1.15 / max(rho, 0.5) / max(abs(way.z), 0.18);
                tint = 0.0;
            } else {
                float cone = abs(at.z) / R;
                float clear = smoothstep(0.8, 5.0, far);
                float up = kind - 2.0;
                show = smoothstep(0.55, 0.80, cone) * smoothstep(46.0, 20.0, R) * smoothstep(1.4, 2.6, R) * clear;
                if (side < 0.0) {
                    show = smoothstep(30.0, 12.0, R) * smoothstep(0.3, 1.2, R) * smoothstep(0.02, 0.2, cone) * 1.25;
                }
                else show *= smoothstep(up * 1.1 - 0.4, up * 1.1 + 0.6, 0.55 + gClimb + 3.0 * gDrop + 0.8 * uKnob[4]) * 0.8;
                q = vec2(4.0 * turn + lr * 0.8, 4.0 * turn - 1.5 * lr + 0.30 * gClock.y);
                roll = 0.3 * gCurl;
                px = pixel * far * 1.3 / max(rho, 0.4);
                tint = side < 0.0 ? 0.55 : 0.36;
            }
            if (show > 0.01) {
                // Every half turn round the hole squeezes the picture; what is too fine is let go.
                px *= exp(0.9 * bent);
                vec4 w = whirls(q, px * (kind < 1.5 ? 1.6 : 0.9), roll);
                float beta = clamp(0.75 / sqrt(max(rho, 1.6)), 0.0, 0.55);
                float along = dot(vec3(-at.y, at.x, 0.0) / max(rho, 0.1), -way);
                float shift = kind < 1.5 ? sqrt(1.0 - beta * beta) / (1.0 - beta * along) * sqrt(clamp(1.0 - 1.4 / R, 0.1, 1.0)) : 0.9;
                float ring = exp(-9.0 * (lr - front + 0.35 * bent / 3.14) * (lr - front + 0.35 * bent / 3.14)) * frontOn;
                float lit = notes(turn + 0.02 * gClock.y);
                vec3 body = hue(tint + 0.10 * sin(BH_TAU * band * w.x) + 0.16 * lr - 0.22 * (shift - 1.0));
                vec3 thread = hue(tint + 0.42 + 0.10 * sin(BH_TAU * band * w.x) + 0.16 * lr + 0.1 * lit);
                float heat = 0.22 + 0.16 * calm + 2.9 * exp(-0.24 * R);
                float hot = min(1.3 * exp(-0.22 * R), 1.0) * (1.0 - 0.8 * gDrop);
                body = mix(body, gGold, 0.75 * hot);
                thread = mix(thread, gGold, 0.35 * w.z + 0.4 * hot);
                vec3 em = body * (0.04 + 0.55 * w.z * w.z) * (0.5 + 0.9 * lit + 1.2 * ring);
                em += thread * w.y * (0.25 + 0.6 * lift + 0.6 * gDrop + 1.4 * lit + 2.2 * ring);
                em += mix(thread, vec3(1.0), 0.35) * w.w * (0.20 + 0.9 * SND_HAT_ENV) * (0.3 + w.z);
                // Each image squeezed round the hole is fainter than the one before: thin arcs, not a second lid.
                em *= exp(-0.42 * bent * (1.0 - lift));
                em *= heat * shift * shift * (1.5 + 0.22 * min(gClimb, 5.0));
                float solid = kind < 1.5 ? clamp(mix(0.85, 0.10, smoothstep(3.0, 12.0, rho)) + 0.55 * w.z + 0.5 * w.y, 0.0, 0.96) : clamp(0.06 + 0.55 * w.y + 0.12 * w.z, 0.0, 0.8);
                solid *= show;
                col += through * em * (kind < 1.5 ? show : show * (0.25 + 0.75 * w.y));
                through *= 1.0 - solid;
            }
        }
        if (through < 0.02) break;
        // Through the ring lies the other space.
        if (throughRing(x, xn)) {
            side = -side;
            shell1 = side < 0.0 ? 0.5 * shell1 + fall : 2.0 * (shell1 - fall);
        }
        x = xn;
        over0 = over1;
        shell0 = shell1;
    }

    // Where the light came from: the sky, the other sky, or the skin of the hole.
    vec3 dir = normalize(caught ? x : dx);
    float wide = clamp(length(fwidth(dir)), 0.0, 4.0);
    if (through > 0.02) {
        float flat1 = max(length(dir.xy), 1.0e-3);
        float turn = atan(dir.y, dir.x) / BH_TAU;
        float mer = log(flat1 / (1.0 + abs(dir.z))) * (dir.z < 0.0 ? -1.0 : 1.0);
        float px = wide / flat1;
        bool other = side < 0.0;
        vec2 q = caught ? vec2(6.0 * turn, 1.6 * mer + 2.0 * turn + 0.1 * gClock.x)
            : other ? vec2(5.0 * turn, 1.3 * mer + 4.0 * turn - 0.12 * gClock.y) : vec2(4.0 * turn, 1.15 * mer - 2.0 * turn + 0.04 * gClock.y);
        vec4 w = whirls(q, px, caught ? 3.0 : gCurl * 0.8);
        float base = caught ? 0.5 : other ? 0.42 : 0.62;
        float band = other ? 1.0 / 12.0 : 1.0 / 6.0;
        vec3 body = hue(base + band * w.x);
        vec3 thread = hue(base + 0.24 + band * w.x);
        vec3 em;
        if (caught) em = thread * (0.16 * w.y + 0.10 * w.w) + body * 0.02 * w.z;
        else em = body * (0.025 + 0.12 * w.z * w.z) + thread * (0.24 * w.y + 0.16 * w.w * (0.4 + w.z)) * (other ? 1.7 : 1.0) + (other ? body * 0.18 : vec3(0.0));
        col += through * em * smoothstep(2.5, 0.4, wide);
    }
    col += ember;

    col *= 1.45 * neonGlow();
    float peak = max(col.r, max(col.g, col.b));
    col *= (1.0 - exp(-1.35 * peak)) / max(peak, 1.0e-3);
    fragColor = vec4(grade(col), 1.0);
}

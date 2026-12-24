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

// Loom Cocoon: a nest of silk cocoons lit from within, cocoon in cocoon in cocoon, all of it hung inside one greater cocoon.
//
// Fractal family: geodesics of the triaxial ellipsoid, nested without end. A taut thread on such a body (three unlike axes) never
// leaves a band between two curves, which it touches again and again. Jacobi found the coordinates in which every such thread is
// a straight line; here they are worked out exactly, so a whole winding is two sets of parallel lines, and how far apart two
// threads lie is one square root. Each skin is three such windings at slightly different angles. Every thread is a bundle of six,
// each of those a bundle of six, and so on down. Between the bundles lie slits that run round the body as spirals.
//
// ---- audio ------------------------------------------------------------------
//
//   bass       the bodies swell and the light within brightens
//   kick       a wave of light from the heart out through all the skins and the nest
//   snare      each skin slips a little against the next and swings back
//   mids       turn them, neighbours opposite ways
//   notes      twelve bundles to a winding, one to a note
//   hats       glints that run along the silk
//   build      a stage to a bar: the slits widen in the outermost skin, then in the one below, then the next
//   drop       the cocoon bursts: its skins fly out past us as long arcs of unwound silk, and the next cocoon hangs at the heart
//   section    dyes, and how the skins lie to each other
//
// ---- the six knobs ----------------------------------------------------------
//
//   PULSE    Breath       how far the music moves and lights the silk
//   TEXTURE  Strands      one smooth sheen .. bundles of bundles, hair by hair
//   FLOW     Slits        wound shut .. spiral slits wide open
//   TONE     Dye          turns the hues
//   BUILD    Silk         gossamer .. thick bright silk
//   SPACE    Shape        almost round .. long spindles
//
// Morph opens the slits too, Warp and Turbulence set the strands waving, Formula lays the skins crosswise, Spawn hangs more cocoons in the nest,
// Fractal splits the strands once more, Front layer brings us nearer, Back layer lights the great cocoon, Detail is how many skins deep we see.
//
// Written from Jacobi's solution of 1839; no code was taken from any published shader.

#define CC_TAU 6.2831853
#define CC_SKINS 5           // skins of the cocoon in the middle
#define CC_NEST 12           // cocoons round it
#define CC_BODIES 17         // both
#define CC_WEBS 12           // fans of thread from cocoon to cocoon
#define CC_WINDINGS 4        // unlike windings there are
#define CC_HITS 18
#define CC_BUNDLES 12.0      // bundles to a winding

vec3 gInk[12];
vec3 gAxes;                  // squares of the three half axes; the last is the long one
vec3 gInv;                   // one over the half axes
vec3 gRound[CC_WINDINGS];    // sine of the band's edge, gamma, turns to a unit of the round integral
vec4 gF[CC_WINDINGS];        // the winding's integrals as sines: across the band
vec4 gG[CC_WINDINGS];        // and round it
mat3 gTurn[CC_BODIES];
vec4 gPlace[CC_BODIES];      // where, and how large
vec4 gLook[CC_BODIES];       // how much there is of it, slit, one way only, dye
float gFine;                 // how clearly the strands part
float gWave;
float gClock;
float gSilk;
float gSplit;
float gBurst;
float gNumber[CC_BODIES];    // a skin keeps its number as it grows
vec3 gKey;
vec2 gHit[CC_HITS];          // how far off, what
int gHits;

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    vec3 x = vec3(0.0, 4.0, 8.0) - fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x.x + k), 0.0), b = max(1.0 - abs(x.y + k), 0.0), c = max(1.0 - abs(x.z + k), 0.0);
    a.x += max(-x.z - 3.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}

mat3 rot(vec3 a) {
    vec3 c = cos(a), s = sin(a);
    return mat3(c.y, 0.0, -s.y, 0.0, 1.0, 0.0, s.y, 0.0, c.y) * mat3(1.0, 0.0, 0.0, 0.0, c.x, s.x, 0.0, -s.x, c.x) * mat3(c.z, s.z, 0.0, -s.z, c.z, 0.0, 0.0, 0.0, 1.0);
}

float hash(float n) { return fract(sin(n * 12.9898) * 43758.547); }

/** Keeps what is met in order, nearest first. */
void meet(float t, float what) {
    if (t < 0.02 || (gHits == CC_HITS && t >= gHit[CC_HITS - 1].x)) return;
    int j = min(gHits, CC_HITS - 1);
    for (int n = 0; n < CC_HITS; n++) {
        if (j == 0 || gHit[j - 1].x <= t) break;
        gHit[j] = gHit[j - 1];
        j--;
    }
    gHit[j] = vec2(t, what);
    gHits = min(gHits + 1, CC_HITS);
}

/**
 * Bundles of bundles: how much silk there is at x, one bundle to a unit. fw: a pixel in the same measure, wide: how much of its room
 * a bundle fills. tone: its own shade, bend: across the strand, -1 to 1.
 */
float strands(float x, float fw, float wide, out float tone, out float bend) {
    float there = 1.0, id = floor(x);
    tone = 0.0; bend = 0.0;
    x = fract(x) - 0.5;
    float fill = wide;
    for (int l = 0; l < 4; l++) {
        float far_ = smoothstep(0.30, 1.1, fw);
        float d = 2.0 * abs(x) / fill;
        float soft = 2.0 * fw / fill + 0.10;
        float body = fill >= 0.999 ? 1.0 : smoothstep(1.0 + 0.5 * soft, 1.0 - soft, d);
        float part = l == 0 ? 1.0 : l == 3 ? gFine * gSplit : gFine;
        float round_ = body * (0.45 + 0.55 * sqrt(max(1.0 - d * d, 0.0)) / 0.89);
        there *= mix(1.0, mix(l == 0 ? body : round_, l == 0 ? fill : fill * 0.88, far_), part);
        bend = mix(bend, clamp(2.0 * x / fill, -1.0, 1.0), (1.0 - far_) * part * 0.8);
        tone += (hash(id + 7.3 * float(l)) - 0.5) * (1.0 - far_) * (l == 0 ? 0.5 : part);
        if (far_ > 0.9) break;
        x = (clamp(x / fill, -0.4999, 0.4999) + 0.5) * 6.0;
        fw *= 6.0 / fill;
        id = id * 6.0 + floor(x);
        x = fract(x) - 0.5;
        fill = 0.66;
    }
    return there;
}

/** Light on a strand that runs along T: silk shines across itself. */
vec3 sheen(vec3 own, vec3 T, vec3 rd, float bend) {
    float a = dot(T, gKey), b = dot(T, -rd);
    float across = sqrt(max(1.0 - a * a, 0.0)) * sqrt(max(1.0 - b * b, 0.0)) - a * b;
    float shine = pow(clamp(across, 0.0, 1.0), 26.0), wide = pow(clamp(across, 0.0, 1.0), 5.0);
    return own * (0.05 + 0.60 * wide) + mix(own, vec3(1.0), 0.35) * shine * 0.75;
}

/** One skin at the point q of the body of size 1. Gives its colour, already weighed, and how much it covers. */
vec4 skin(vec3 q, vec3 rd, float foot, vec4 look, float who, int windings, float lamp, float wave, float hat) {
    float a = gAxes.x, b = gAxes.y, c = gAxes.z;
    // Jacobi's coordinates: t1 falls from the girdle to the tips, t2 goes round.
    vec3 qq = q * q;
    float sum = a + b + c - qq.x - qq.y - qq.z;
    float mul = a * b + b * c + c * a - qq.x * (b + c) - qq.y * (a + c) - qq.z * (a + b);
    float root = sqrt(max(sum * sum - 4.0 * mul, 1e-8));
    float t1 = clamp(0.5 * (sum + root), b, c), t2 = clamp(0.5 * (sum - root), a, b);
    float sb = clamp(q.z * sqrt((c - a) / c) / sqrt(max(c - t2, 1e-4)), -1.0, 1.0);
    float cb = sqrt(max(1.0 - sb * sb, 1e-5));
    vec2 round_ = vec2(q.x * sqrt((c - a) / (a * max(t1 - a, 1e-4))), q.y / (sqrt(b) * cb));
    float w = atan(round_.y, round_.x);
    round_ /= max(length(round_), 1e-5);
    float cw = round_.x, sw = round_.y;
    vec3 n = normalize(q * gInv * gInv);
    // Along the body, and round it.
    vec3 e1 = normalize(vec3(cw * sqrt(a / (c - a)) * sb * cb * (b - c) / sqrt(max(t1 - a, 1e-4)), -sqrt(b) * sb * sw, cb * sqrt(c * max(c - t2, 1e-4) / (c - a))) + 1e-6);
    vec3 e2 = normalize(cross(n, e1));
    float ndv = abs(dot(n, rd));
    // Looked at aslant, a pixel covers more of it.
    foot /= max(ndv, 0.12);
    vec3 col = vec3(0.0);
    float clear_ = 1.0;
    float lean = 1.0 / max(ndv, 0.45);
    vec3 warm = mix(ink(0.08 + look.w), vec3(1.0, 0.90, 0.74), 0.45);
    vec2 w1 = vec2(cw, sw), w2 = vec2(w1.x * w1.x - w1.y * w1.y, 2.0 * w1.x * w1.y), w4 = vec2(w2.x * w2.x - w2.y * w2.y, 2.0 * w2.x * w2.y);
    vec3 g2 = vec3(w2.y, w4.y, w4.y * w2.x + w4.x * w2.y);
    float sway = gWave * (sin(5.0 * q.z + 2.0 * w + gClock) + 0.5 * sin(11.0 * q.z - 3.0 * w - 1.4 * gClock));
    for (int j = 0; j < 3; j++) {
        if (j >= windings) break;
        int kind = (int(who) + j) % CC_WINDINGS;
        float k = gRound[kind].x;
        float inside = smoothstep(0.0, 0.02 + 1.5 * foot, (k - abs(sb)) / cb);
        if (inside <= 0.0) continue;
        float f = asin(clamp(sb / k, -1.0, 1.0));
        float f0 = clamp(sb / k, -1.0, 1.0), f1 = sqrt(1.0 - f0 * f0);
        vec2 d2 = vec2(1.0 - 2.0 * f0 * f0, 2.0 * f0 * f1), d4 = vec2(d2.x * d2.x - d2.y * d2.y, 2.0 * d2.x * d2.y);
        float F = gF[kind].x * f + dot(gF[kind].yzw, vec3(d2.y, d4.y, d4.y * d2.x + d4.x * d2.y)), G = gG[kind].x * w + dot(gG[kind].yzw, g2);
        float phi = max(t1 - b + gRound[kind].y, 0.0), gam = max(b - t2 - gRound[kind].y, 0.0);
        float turn = gRound[kind].z;
        float space = sqrt(phi * gam) / turn / max(sqrt(phi + gam), 0.05);
        float fw = foot / max(space, 1e-4);
        vec2 e = sqrt(vec2(phi, gam) / max(phi + gam, 1e-4));
        float slip = wave * (float(j) - 1.0) + 0.37 * who;
        for (int s = 0; s < 2; s++) {
            float way = s == 0 ? 1.0 : -1.0;
            float some = s == 0 ? 1.0 : 1.0 - look.z;
            if (some < 0.01) continue;
            float x = (G - way * F) * turn + slip + sway + 48.0;
            float tone, bend;
            float wide = mix(0.98, mix(0.28, 0.20, look.z), look.y);
            float m = strands(x, fw, wide, tone, bend);
            float bundle = mod(floor(x), CC_BUNDLES);
            vec3 T = normalize(e1 * e.x + way * e2 * e.y);
            // Laid by hand, no two bundles quite alike.
            T = normalize(T + 0.10 * tone * n + 0.35 * bend * cross(n, T));
            vec3 own = ink(look.w + 0.05 * float(j) + 0.07 * tone + 0.22 * uEscapeColor * way);
            float note = sndChroma(mod(bundle * 7.0, 12.0));
            float along = (G + way * F) * turn;
            vec3 lit = sheen(own, T, rd, bend);
            // The light within comes through the silk, brightest where we look straight into it.
            lit += mix(own, own * warm * 1.6, 0.5) * lamp * (0.10 + 0.90 * ndv * ndv * ndv) * (1.0 - 0.4 * abs(bend));
            lit += own.gbr * note * note * 0.7 * (0.3 + 0.7 * pow(0.5 + 0.5 * cos(1.3 * along - 4.0 * gClock), 4.0));
            lit += vec3(1.0, 0.95, 0.88) * hat * pow(0.5 + 0.5 * cos(2.1 * along + 3.0 * bundle - 5.0 * gClock), 30.0) * 0.8;
            // Strands shade one another, more where the skin turns away.
            lit *= 1.0 - uShadow * (0.45 * bend * bend + 0.35 * (1.0 - ndv));
            float cover = clamp(m * gSilk * lean * smoothstep(0.02, 0.32, ndv) * inside * some * look.x, 0.0, 0.94);
            col += clear_ * cover * lit;
            clear_ *= 1.0 - cover;
        }
    }
    return vec4(col, 1.0 - clear_);
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    float live = 1.0 - neonQuiet();
    float kick = min(neonKick(), 1.0) * live;
    float snare = min(sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)), 1.0) * live;
    float hat = min(0.7 * neonSparkle() + 0.35 * sndLevel(SND_TREBLE_ATT), 1.1) * live;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2) * live;
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2) * live;
    vec3 clock = uSoundTimeSped;
    float climb = SND_CLIMB, held = SND_IN_BUILD, drop = SND_IN_DROP, sect = SND_SECTION_GLIDE;
    float jump = 2.0 * k0;
    float bars = SND_BAR_COUNT + smoothstep(0.0, 0.9, clamp(SND_BAR_PHASE, 0.0, 1.0));
    float in_ = smoothstep(0.0, 1.0, drop);

    float tone = 0.45 + 0.8 * (k3 - 0.5) + 0.21 * sect + 0.05 * climb + 0.012 * clock.y + 0.30 * drop;
    for (int i = 0; i < 12; i++) {
        float x = float(i) / 12.0;
        float t = tone + 0.12 * sin(CC_TAU * x) + 0.42 * smoothstep(0.32, 0.48, x) * smoothstep(0.88, 0.72, x);
        vec3 c = 0.5 + 0.5 * cos(CC_TAU * (vec3(0.0, 0.33, 0.67) + t));
        gInk[i] = neonPal(mix(c, c * c * 1.35, 0.65), t);
    }

    gClock = clock.x;
    gBurst = in_;
    gSilk = 0.46 * exp2(2.8 * (k4 - 0.5));
    gFine = smoothstep(0.0, 0.75, k1);
    gSplit = clamp(k1 + 0.6 * uFractal, 0.0, 1.0);
    gWave = 0.05 + 0.35 * neonChaos() + 0.35 * neonFlow() + 0.10 * in_;
    float swell = jump * (bass - 0.4);

    // One body for all: three unlike axes, long like a spindle.
    float long_ = mix(0.25, 4.2, k5 * k5 * 0.7 + 0.3 * k5) * (1.0 + 0.10 * swell);
    gAxes = vec3(0.72 + 0.05 * swell, 1.0, 1.0 + long_);
    gInv = inversesqrt(gAxes);
    float a = gAxes.x, b = 1.0, c = gAxes.z;
    for (int i = 0; i < CC_WINDINGS; i++) {
        // How near the tips it goes: the steeper windings do, the flatter turn back sooner.
        float k = i == 0 ? 0.992 : i == 1 ? 0.955 : i == 2 ? 0.985 : 0.90;
        k -= 0.006 * (0.5 + 0.5 * sin(0.37 * clock.y + 1.7 * float(i)));
        float gam = (c - b) * (1.0 - k * k);
        vec4 f = vec4(0.0), g = vec4(0.0);
        for (int j = 0; j < 8; j++) {
            float y = (float(j) + 0.5) * 0.19634954;
            float s = k * sin(y), s2 = s * s, t1 = b * s2 + c * (1.0 - s2);
            float ff = sqrt(t1 / ((t1 - a) * (c - b) * (1.0 - s2)));
            float n = sin(y), t2 = a * n * n + b * (1.0 - n * n);
            float gg = sqrt(t2 / ((c - t2) * ((b - a) * n * n + gam)));
            vec4 m = vec4(1.0, cos(2.0 * y), cos(4.0 * y) * 0.5, cos(6.0 * y) * 0.3333333);
            f += ff * m; g += gg * m;
        }
        gF[i] = f * 0.125; gG[i] = g * 0.125;
        // The band's edge lies where t1 is b + gam: from there on phi is counted.
        gRound[i] = vec3(k, -gam, CC_BUNDLES / (CC_TAU * gG[i].x));
    }

    // The cocoon in the middle: skins grow out of its heart for ever, and the outermost is gone.
    float grow = 0.10 * clock.x + 0.07 * clock.y;
    float part = fract(grow), born = floor(grow);
    float front = 9.0 * (1.0 - sqrt(kick));
    float push = jump * smoothstep(0.02, 0.35, kick);
    for (int i = 0; i < CC_SKINS; i++) {
        float x = float(i) + 1.0 - part;       // 0 outermost, about to go
        float id = mod(float(i) + born, 3600.0);
        float way = mod(id, 2.0) < 0.5 ? 1.0 : -1.0;
        float size = 1.45 * pow(0.70, x);
        // In the drop the outer ones fly open round us; the next is left at the heart.
        float burst = in_ * smoothstep(3.3, 2.2, x);
        size *= mix(1.0, 1.0 + 2.9 * smoothstep(3.6, 0.0, x), in_);
        float stage = smoothstep(0.0, 1.0, climb - 0.9 * max(x - 0.7, 0.0)) * held;
        float slit = clamp(0.15 + 0.50 * smoothstep(1.9, 0.5, x) + 0.6 * stage + 0.8 * neonForm() + 1.5 * (k2 - 0.5) + 0.25 * sin(1.7 * id + 0.3 * clock.y), 0.0, 1.0);
        slit = mix(slit, 1.0, burst);
        float turn = way * (0.16 * clock.y + 0.10 * jump * snare * (1.0 - 0.75 * in_) + 0.10 * jump * mids) + 0.5 * sect;
        vec3 lie = vec3(1.25 + 0.30 * sin(1.9 * id), 0.5 * sin(2.3 * id + 0.1 * clock.x), 0.9 * id + turn);
        lie.x += 1.5708 * uFormula * step(0.0, -way);
        lie += burst * vec3(0.9 * sin(3.1 * id), 1.2 * cos(2.3 * id), 0.0);
        gTurn[i] = rot(lie);
        gNumber[i] = id;
        gPlace[i] = vec4(0.0, 0.0, 0.0, size * (1.0 + 0.05 * push * exp(-4.0 * (size - front) * (size - front))));
        gLook[i] = vec4(smoothstep(0.0, 0.6, x) * smoothstep(5.0, 4.0, x), slit, burst, 0.02 + 0.13 * id);
    }
    float more = mix(8.0, 12.0, clamp(uSpawn, 0.0, 1.0));
    for (int i = 0; i < CC_NEST; i++) {
        float h = float(i);
        float y = 1.0 - (2.0 * h + 1.0) / 12.0, r = sqrt(1.0 - y * y), p = 2.39996 * h;
        float off = 4.6 + 3.4 * hash(h + 2.0);
        vec3 at = off * vec3(r * cos(p), 0.8 * y, r * sin(p)) + 0.25 * sin(vec3(0.31, 0.27, 0.23) * clock.x + 2.0 * h);
        int o = i + CC_SKINS;
        gPlace[o] = vec4(at, (0.62 + 0.55 * hash(h + 9.0)) * clamp(more - h, 0.0, 1.0));
        float way = mod(h, 2.0) < 0.5 ? 1.0 : -1.0;
        gNumber[o] = h;
        gTurn[o] = rot(vec3(1.2 + 0.7 * sin(2.7 * h), 1.1 * cos(1.9 * h), h + way * 0.16 * clock.y));
        gLook[o] = vec4(1.0, clamp(0.45 + 0.35 * sin(2.0 * h + 0.4 * clock.y) + (k2 - 0.5) + neonForm(), 0.0, 1.0), 0.0, 0.31 * h);
    }

    float swing = 0.6 * bars + 1.1 * sect;
    float az = 0.12 * clock.x + 0.08 * clock.y + 0.9 * sect + 0.5 * sin(0.5 * swing);
    float high = 0.75 * sin(0.8 * swing);
    float dist = mix(3.1 + 0.75 * sin(0.9 * swing + 1.0) - 0.10 * climb * held, 1.75, in_) - 0.7 * uFrontLayer;
    vec3 ro = dist * vec3(cos(high) * cos(az), sin(high), cos(high) * sin(az));
    vec3 rt = vec3(-sin(az), 0.0, cos(az));
    vec3 at = rt * mix(0.9, 0.35, in_) * sin(0.7 * swing) + vec3(0.0, 0.5 * sin(0.9 * swing + 2.0), 0.0);
    vec3 fw = normalize(at - ro);
    float bank = 0.6 * sin(0.5 * swing);
    rt = normalize(cross(fw, vec3(sin(bank) * rt.x, cos(bank), sin(bank) * rt.z)));
    vec3 up = cross(rt, fw);
    float narrow = clamp(uSceneView.x, 0.45, 1.0);
    float focal = uCamFocal * mix(0.85, 0.58, in_) * mix(0.72, 1.0, narrow) * (1.0 + 0.15 * uCamDolly);
    vec3 rd = normalize(mat3(rt, up, fw) * (uCamBasis * vec3(uv, focal)));
    float px = 1.4 / (uResolution.y * max(focal, 0.2));
    gKey = normalize(0.6 * rt + 0.7 * up - 0.45 * fw);

    // Everything the ray meets, in order. 0.. bodies, 100.. inner skins of the nest, 200.. fans, 300.. lights.
    gHits = 0;
    for (int i = 0; i < CC_BODIES; i++) {
        vec4 P = gPlace[i];
        if (P.w < 0.01) continue;
        vec3 o = ro - P.xyz;
        float mid = -dot(o, rd), off2 = dot(o, o) - mid * mid;
        if (off2 > P.w * P.w * gAxes.z) continue;
        vec3 lo = o * gTurn[i] / P.w * gInv, ld = rd * gTurn[i] / P.w * gInv;
        float A = dot(ld, ld), B = dot(lo, ld), C = dot(lo, lo);
        bool nest = i >= CC_SKINS;
        for (int l = 0; l < 2; l++) {
            if (l == 1 && !nest) break;
            float s = l == 0 ? 1.0 : 0.62;
            float D = B * B - A * (C - s * s);
            if (D <= 0.0) break;
            D = sqrt(D);
            float code = float(i) + 100.0 * float(l);
            meet((-B - D) / A, code);
            meet((-B + D) / A, code);
        }
        if (nest || i == 0) meet(mid, 300.0 + float(i));
    }
    for (int i = 0; i < CC_WEBS; i++) {
        vec4 P = i < 6 ? vec4(0.0, 0.0, 0.0, mix(1.1, 0.35, gBurst)) : gPlace[CC_SKINS + i - 6], Q = gPlace[CC_SKINS + (i < 6 ? i : (i - 3))];
        if (min(P.w, Q.w) < 0.3) continue;
        vec3 z = Q.xyz - P.xyz;
        float len = length(z);
        z /= len;
        vec3 x = normalize(cross(z, vec3(0.31, 0.9, 0.2))), y = cross(z, x);
        vec3 o = ro - 0.5 * (P.xyz + Q.xyz);
        vec3 lo = vec3(dot(o, x), dot(o, y), dot(o, z)), ld = vec3(dot(rd, x), dot(rd, y), dot(rd, z));
        float slope = 1.1 * min(P.w, Q.w) / len, waist = 0.05;
        float A = dot(ld.xy, ld.xy) - slope * slope * ld.z * ld.z, B = dot(lo.xy, ld.xy) - slope * slope * lo.z * ld.z;
        float C = dot(lo.xy, lo.xy) - waist * waist - slope * slope * lo.z * lo.z;
        float D = B * B - A * C;
        if (D <= 0.0 || abs(A) < 1e-5) continue;
        D = sqrt(D);
        for (int s = 0; s < 2; s++) {
            float t = (-B + (s == 0 ? -D : D)) / A;
            float z_ = lo.z + ld.z * t;
            if (z_ > -0.5 * len + 0.7 * P.w && z_ < 0.5 * len - 0.7 * Q.w) meet(t, 200.0 + float(i));
        }
    }

    vec3 col = vec3(0.0);
    float clear_ = 1.0;
    float lamp0 = (0.80 + 0.5 * bass * jump);
    int most = min(int(clamp(uSteps * 0.3, 10.0, float(CC_HITS))), gHits);
    for (int i = min(int(uLife), 0); i <= CC_HITS; i++) {
        bool wall = i >= most;
        float t = 0.0, code = 400.0;
        if (!wall) { t = gHit[i].x; code = gHit[i].y; }
        vec4 got = vec4(0.0);
        vec3 p = ro + rd * t;
        float ring = push * exp(-0.8 * (length(p) - front) * (length(p) - front));
        if (code < 199.0 || wall) {
            int o = wall ? 0 : int(mod(code, 100.0));
            float s = code >= 100.0 ? 0.62 : 1.0;
            mat3 R = gTurn[o];
            vec4 P = gPlace[o], look = gLook[o];
            if (wall) {
                // The great cocoon round it all, of which this nest is the heart.
                R = rot(vec3(1.1, 0.05 * clock.y, 0.4));
                P = vec4(0.0, 0.0, 0.0, 10.5);
                look = vec4(1.0, 0.30, 0.0, 0.55);
                s = 1.0;
                vec3 lo = ro * R / P.w * gInv, ld = rd * R / P.w * gInv;
                float A = dot(ld, ld), B = dot(lo, ld), C = dot(lo, lo) - 1.0;
                t = (-B + sqrt(max(B * B - A * C, 0.0))) / A;
                p = ro + rd * t;
                ring = push * exp(-0.8 * (length(p) - front) * (length(p) - front));
            }
            if (code >= 100.0 && !wall) look.w += 0.17;
            vec3 q = (p - P.xyz) * R / (P.w * s);
            float lamp = wall ? 0.10 + 0.25 * uBackLayer : lamp0 * (o < CC_SKINS ? 0.9 / (0.35 + P.w * P.w * 0.6) : 0.85 * s);
            look.x *= smoothstep(0.03, 0.45, t);
            got = skin(q, rd * R, px * t / (P.w * s), look, gNumber[o] + (s < 1.0 ? 2.0 : 0.0), wall || o >= CC_SKINS ? 2 : 3, lamp + 0.65 * ring, 0.22 * jump * snare * (1.0 - 0.8 * in_), hat);
            if (wall) got.rgb *= 0.55 + 0.6 * uBackLayer;
        } else if (code < 299.0) {
            int j = int(code - 200.0);
            vec4 P = j < 6 ? vec4(0.0, 0.0, 0.0, mix(1.1, 0.35, gBurst)) : gPlace[CC_SKINS + j - 6], Q = gPlace[CC_SKINS + (j < 6 ? j : (j - 3))];
            vec3 z = Q.xyz - P.xyz;
            float len = length(z);
            z /= len;
            vec3 x = normalize(cross(z, vec3(0.31, 0.9, 0.2))), y = cross(z, x);
            vec3 o = p - 0.5 * (P.xyz + Q.xyz);
            vec3 l = vec3(dot(o, x), dot(o, y), dot(o, z));
            float slope = 1.1 * min(P.w, Q.w) / len, r = length(l.xy);
            // A fan of straight threads that cross at a waist: the two rulings of one hyperboloid.
            float psi = atan(l.y, l.x) - atan(slope * l.z, 0.05);
            float turn = (psi / CC_TAU + 1.0) * 10.0 + 0.03 * clock.y * 10.0 / CC_TAU;
            float tone_, bend;
            float m = strands(turn, px * t * 10.0 / (CC_TAU * max(r, 0.03)), 0.5, tone_, bend);
            vec3 T = normalize(x * (-slope * sin(psi)) + y * (slope * cos(psi)) + z);
            vec3 own = ink(0.30 + 0.08 * float(j) + 0.08 * tone_);
            float run = pow(0.5 + 0.5 * cos(2.0 * l.z - 3.0 * clock.x + float(j)), 8.0);
            vec3 lit = sheen(own, T, rd, bend) + own * (0.35 + 0.9 * run * (0.3 + mids) + 0.8 * ring);
            float cover = clamp(m * (0.30 + 0.45 * gSilk) * smoothstep(0.05, 0.5, t) * smoothstep(0.7, 1.0, (l.z + 0.5 * len) / P.w) * smoothstep(0.7, 1.0, (0.5 * len - l.z) / Q.w), 0.0, 0.9);
            got = vec4(lit * cover, cover);
        } else {
            // The light at the heart.
            int o = int(code - 300.0);
            vec3 to = p - gPlace[o].xyz;
            float s = o == 0 ? 0.42 : 0.30 * gPlace[o].w;
            float glow = s * s / (dot(to, to) + 0.10 * s * s);
            got = vec4(mix(ink(0.08 + gLook[o].w), vec3(1.0, 0.90, 0.74), 0.5) * min(glow, 7.0) * 0.16 * lamp0 * smoothstep(0.1, 0.8, t), 0.0);
        }
        // What is far off sinks into the dusk of the nest.
        float haze = 1.0 - exp(-0.010 * t * t * (wall ? 0.35 : 1.0));
        got.rgb = mix(got.rgb, ink(0.58) * 0.10 * got.a, haze);
        col += clear_ * got.rgb;
        clear_ *= 1.0 - got.a;
        if (wall || clear_ < 0.05) break;
    }
    col += clear_ * ink(0.6) * 0.03;
    fragColor = vec4(neonFinish(col, 1.2), 1.0);
}

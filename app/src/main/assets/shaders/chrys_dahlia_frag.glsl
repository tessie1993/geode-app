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

// Chrysanthemum Dahlia: one endless pleated ribbon, wound from pole to pole into a ball of frills.
//
// Fractal family: Takagi's curve (the blancmange): a zigzag, plus a zigzag of half the size and twice the count, plus
// the next, without end. Here it is the hem of a cloth: every pleat is pleated, and those again. One number, how much
// smaller each generation is, takes the cloth from round scallops to folded paper to thorns, and below nothing the folds
// turn inside out. The outline of the whole is Gielis' superformula, which has the ball, the cube, the star and the
// flower in it, and all that lies between them.
//
// The floor is the same pleating in rings about the ball; the wall behind is the same frills, laid flat, winding inward for ever.
//
// ---- audio ------------------------------------------------------------------
//
//   bass         how deep the ribbon is pleated
//   kick         a swelling runs from the core out to the hem, over the floor in rings, and out along the wall
//   snare        the outline snaps toward a cube or a star, and swings back
//   mids         curl the hem over
//   treble       how sharp the small pleats are
//   notes        twelve pleats of every turn listen for the twelve notes and light
//   hats         glints on the hem
//   beat         the ribbon runs one step further through the ball
//   build        a stage a bar: drawn tight, squared, pulled out to a star, wrung
//   drop         the ribbon springs loose: great open turns in long points, the lit core bare, and we are among them
//
// ---- controls ---------------------------------------------------------------
//
//   PULSE    Swelling     how far bass and kick work the cloth
//   TEXTURE  Pleats       smooth scallops to pleats of pleats of pleats
//   FLOW     Curl         how the hem curls over, one way or the other
//   TONE     Core light   heavy silk to silk with a lamp inside, through other colours
//   BUILD    Outline      a round ball to a star to long points
//   SPACE    Turns        many close turns to a few wide ones
//
// Speed runs the clocks. Complexity (Morph) wrings the cloth, Warp and Turbulence stir the wall, Intensity the light. Spawn
// brings a second ball, Fractal adds the next generation of pleats, Front layer sizes the ball, Back layer the wall.
//
// Written from scratch; no code was taken from any published shader.

#define DA_TAU 6.2831853
#define DA_STEPS 72
#define DA_INKS 16

vec3 gInk[DA_INKS];
float gW;          // each generation's size beside the last
float gGens;       // how many, a part of one fading in
float gPleats;     // pleats in a turn
float gGap;        // from turn to turn, radians
float gSlide;
float gDeep;       // how deep the pleats are, in turns
float gCurl;
float gWring;
float gSize;
vec4 gFormA;       // superformula round the axis: share of the 5-fold, 1/n1, n2, how much
vec2 gFormB;       // and from pole to pole
float gFringe;
float gRing;
float gHit;
float gFloor;
float gCore;
mat3 gFrame;
vec3 gAt;
float gTide;
float gStir;
float gPixel;      // what a pixel covers where we are
float gTwin;
int gTwins;

// What map() was nearest to.
float gWhat;       // 0 the ribbon, 1 the floor, 2 the core
vec4 gOn;          // distance out (1 the hem), along the ribbon in turns, which side, the pleating's height
float gFold;       // the pleat's slope

mat2 turn(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 16.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0), c = max(1.0 - abs(x - 8.0 - k), 0.0), d = max(1.0 - abs(x - 12.0 - k), 0.0);
    a.x += max(x - 15.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c + mat4x3(gInk[12], gInk[13], gInk[14], gInk[15]) * d;
}

/** Takagi's sum at x (period 1), its mean taken off: the height, and the slope. No more than `most` generations. */
vec2 pleat(float x, float most) {
    float a = 1.0;
    float h = 0.0, s = 0.0, m = 0.0;
    for (int i = 0; i < 6; i++) {
        float on = clamp(min(gGens, most) - float(i), 0.0, 1.0);
        if (on <= 0.0) break;
        float f = fract(x);
        h += on * a * (0.5 - abs(f - 0.5));
        s += on * a * (f < 0.5 ? 1.0 : -1.0) * exp2(float(i));
        m += on * a * 0.25;
        x *= 2.0;
        a *= gW;
    }
    return vec2(h - m, s);
}

/** Gielis' superformula, m corners: 1 on the round. */
float gielis(float a, float m, float inv, float n) {
    float c = pow(abs(cos(0.25 * m * a)), n) + pow(abs(sin(0.25 * m * a)), n);
    return pow(max(c, 1e-3), -inv);
}

/** How far out the hem is in direction (th from the pole, ph round it). */
float hem(float th, float ph) {
    float a = gFormA.x <= 0.001 ? 0.0 : gielis(ph, 5.0, gFormA.y, gFormA.z);
    float b = gFormA.x >= 0.999 ? 0.0 : gielis(ph, 8.0, gFormA.y, gFormA.z);
    float round_ = mix(1.0, mix(b, a, gFormA.x), gFormA.w * sin(th));
    float up = mix(1.0, gielis(th, 4.0, 1.0 / gFormB.y, gFormB.y), gFormB.x);
    return gSize * clamp(round_ * up, 0.35, 2.4);
}

float ball(vec3 p) {
    vec3 q = gFrame * (p - gAt);
    float r = max(length(q), 1e-3);
    float flat_ = max(length(q.xy), 1e-4);
    float th = atan(flat_, q.z);
    float ph = atan(q.y, q.x);
    float R = hem(th, ph);
    float far_ = r - R * (1.12 + gFringe);
    if (far_ > 0.35) return far_ * 0.75;
    float u = r / R;
    float kk = (u - gRing) * 3.2;
    float hit = gHit * exp(-kk * kk);
    float open_ = smoothstep(0.15, 1.0, u);
    float sn = flat_ / r;
    // The pleats start from nothing at the core and die out at the poles.
    float A = gDeep * open_ * smoothstep(0.0, 0.35, sn) * (1.0 + 1.2 * hit);
    float x = gPleats * (ph + gWring * u) / DA_TAU;
    // Pleats finer than a pixel are left out.
    vec2 t = pleat(x, log2(max(0.13 * r * sn / gPixel, 1.0)));
    float s = (th + gCurl * u * u * sn) / gGap - ph / DA_TAU + gSlide - A * t.x;
    float turn_ = floor(s + 0.5);
    float side = s - turn_;
    // How fast that changes for a step in space, up, round and out.
    vec3 g = vec3(1.0 / gGap, (A * t.y * gPleats / DA_TAU + 0.16) / max(sn, 0.08), gDeep * t.x * 1.6 * u + 2.0 * gCurl * u / gGap);
    float d = abs(side) * r / length(g) - 0.010 - 0.012 * (1.0 - u);
    // The hem: cut in points, one to a pleat.
    float edge = (u - 1.0 - gFringe * (2.0 * t.x)) * R;
    d = max(d, edge * 0.6);
    gWhat = 0.0;
    float core = r - gCore * (1.0 + 0.10 * t.x * sn + 0.5 * hit);
    if (core < d) { d = core; gWhat = 2.0; }
    gOn = vec4(u, turn_ - gSlide + ph / DA_TAU, side, t.x);
    gFold = t.y;
    return d;
}

float map(vec3 p) {
    float d = ball(p);
    vec4 on = gOn;
    float what = gWhat, fold = gFold;
    if (gTwins > 1) {
        float e = ball((p - vec3(1.7, 0.9, 0.6)) / gTwin) * gTwin;
        if (e < d) { d = e; on = gOn; what = gWhat; fold = gFold; }
    }
    d *= 0.72;
    // The floor: the pleating in rings, its folds running in and out.
    float y = p.y - gFloor;
    if (y < d + 0.6) {
        float r = max(length(p.xz), 0.05);
        float a = atan(p.z, p.x);
        float lr = log(r);
        float fine = clamp(log2(max(0.05 * r / gPixel, 1.0)), 0.3, 2.0);
        vec2 t = pleat((3.0 * lr + 5.0 * a / DA_TAU) - 0.20 * gTide, fine);
        vec2 c = pleat((13.0 * a / DA_TAU - 1.0 * lr), fine);
        float k = (r - 2.8 * gRing) * 1.4;
        float w = gHit * exp(-k * k);
        float amp = 0.20 * min(r, 1.8) * exp(-0.60 * max(r - 1.4, 0.0));
        float h = amp * (t.x + 0.7 * c.x) + 0.35 * w;
        float sl = amp / r * 7.5;       // the steepest it gets, not the slope here: the folds are sharp
        float e = (y - h) / sqrt(1.0 + sl * sl) * 0.95;
        if (e < d) {
            d = e;
            what = 1.0;
            on = vec4(r, 3.0 * lr + 5.0 * a / DA_TAU - 0.20 * gTide, c.x, t.x);
            fold = t.y;
        }
    }
    gOn = on; gWhat = what; gFold = fold;
    return d;
}

/** The wall: the frills laid flat, ring in ring, winding in without end. */
vec3 wall(vec2 z, float px) {
    z *= 1.0 - 0.3 * uBackLayer;
    for (int i = 0; i < 3; i++) {
        float f = float(i);
        z += gStir * vec2(sin(1.6 * z.y * (1.0 + 0.7 * f) + 0.31 * gTide + f), sin(1.8 * z.x * (1.0 + 0.5 * f) - 0.27 * gTide + 2.0 * f)) * 0.26 / (1.0 + 0.5 * f);
    }
    float r = max(length(z), 1e-3);
    float lr = log(r);
    float a = atan(z.y, z.x);
    float kk = (r - 1.6 * gRing) * 2.6;
    float ring = min(gHit * 2.0, 1.0) * exp(-kk * kk);
    vec2 t = pleat(11.0 * a / DA_TAU + 0.6 * lr, 6.0);
    float s = 2.6 * lr - a / DA_TAU - 0.13 * gTide - (0.9 + 0.7 * ring) * t.x;
    float k = floor(s);
    float f = s - k;
    float fine = px / r * 2.6 * (1.0 + 2.5 * abs(t.y) * 0.4);
    // Each ring of cloth hangs over the next and shades it.
    float sh = smoothstep(0.0, 0.55, f);
    float lit = 0.62 + 0.10 * clamp(t.y, -3.0, 3.0);
    vec3 c = ink(0.54 + 0.05 * sin(1.9 * k) + 0.10 * f + 0.03 * gTide);
    vec3 o = c * c * (0.05 + 0.60 * sh * lit);
    float hemline = smoothstep(0.10 + 1.5 * fine, 0.0, 1.0 - f) * (1.0 - smoothstep(0.3, 1.0, fine));
    o += ink(0.70 + 0.05 * k) * hemline * 0.75;
    float thread = abs(fract(f * 4.0) - 0.5);
    o += c * smoothstep(0.10 + 5.0 * fine, 0.0, thread) * 0.22 * sh * (1.0 - smoothstep(0.05, 0.25, fine));
    return o + ink(0.10) * ring * 0.30;
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    float awake = 1.0 - neonQuiet();
    float kick = min(neonKick(), 1.0) * awake;
    float snare = sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)) * awake;
    float hat = neonSparkle();
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.3);
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.3);
    float treb = clamp(sndLevel(SND_TREBLE_ATT), 0.0, 1.3);
    float phase = clamp(SND_BAR_PHASE, 0.0, 1.0);
    float swing = SND_BAR_COUNT + phase;
    float walk = SND_BAR_COUNT + smoothstep(0.0, 0.7, phase);
    float climb = SND_CLIMB, held = SND_IN_BUILD, drop = SND_IN_DROP;
    float c0 = held * smoothstep(0.0, 1.0, climb);
    float c1 = held * smoothstep(1.0, 2.0, climb);
    float c2 = held * smoothstep(2.0, 3.0, climb);
    float c3 = held * smoothstep(3.0, 4.0, climb);
    float past = held * max(climb - 4.0, 0.0);
    float time = dot(uSoundTimeSped, vec3(0.28));   // the sound's own clocks: silence stands still

    float tone = 0.8 * (k3 - 0.5) + 0.05 * walk + 0.17 * SND_SECTION_GLIDE + 0.12 * drop;
    for (int i = min(int(uLife), 0); i < DA_INKS; i++) {
        float t = float(i) / float(DA_INKS) + tone;
        vec3 c = 0.5 + 0.5 * cos(DA_TAU * (vec3(0.0, 0.40, 0.62) + t));
        gInk[i] = neonPal(mix(c, c * c * 1.35, 0.7), t);
    }

    // ---- the cloth ----
    float beat = SND_BEAT_COUNT + mix(clamp(SND_BEAT_PHASE, 0.0, 1.0), smoothstep(0.0, 1.0, SND_BEAT_PHASE), 0.6);
    gW = 0.36 + 0.13 * sin(0.8 * walk + 0.4) + 0.10 * treb * awake;
    gW = mix(gW, 0.52, c0);
    gW = mix(gW, -0.45, c3);
    gW = mix(gW, 0.47 + 0.05 * sin(1.5708 * swing), drop);
    gW = clamp(gW + 0.30 * (k1 - 0.5), -0.6, 0.66);
    gGens = clamp(1.0 + 6.0 * k1 + clamp(uFractal, 0.0, 1.0), 1.0, 6.0);
    gPleats = 12.0;
    gGap = 0.40 + 0.06 * sin(0.7 * walk + 1.0);
    gGap = mix(gGap, 0.27, c0 * (1.0 - c2));
    gGap = mix(gGap, 0.36, c2);
    gGap = mix(gGap, 0.62, drop);
    gGap *= exp2(1.6 * (k5 - 0.5));
    gSlide = -0.12 * beat - 0.10 * time;
    float work = (0.2 + 1.6 * k0);
    gDeep = 0.55 + 0.55 * (bass - 0.3) * work * awake * 0.7 + 0.25 * sin(0.6 * walk + 2.0) + 0.5 * (k0 - 0.5) + 0.10 * drop;
    gDeep = clamp(gDeep, 0.12, mix(1.30, 0.72 + 0.4 * (k0 - 0.5), drop));
    gCurl = 0.30 * sin(0.9 * walk + 0.3) + 0.25 * (mids - 0.5) * awake + 0.35 * drop * sin(0.7854 * swing) + 1.5 * (k2 - 0.5);
    gWring = 0.35 * sin(0.5 * walk) + 0.9 * c3 * cos(1.3 * past) + 1.2 * neonForm() + 0.5 * drop;
    gRing = mix(1.9, 0.0, sqrt(kick));
    gHit = 0.55 * k0 * 2.0 * k0 * 2.0 * 0.6 * smoothstep(0.0, 0.5, kick);
    float five = clamp(0.5 + 0.8 * sin(0.9 * walk), 0.0, 1.0);
    five = mix(five, 0.0, c1 * (1.0 - c2));
    five = mix(five, 1.0, max(c2, drop));
    float star = 0.35 + 0.35 * sin(1.3 * walk + 1.0) + 0.5 * snare;
    star = mix(star, 0.0, c0 * (1.0 - c1));
    star = mix(star, 1.0, max(c2, drop));
    star *= clamp(2.0 * k4, 0.0, 1.0);
    gFormA = vec4(five, 0.55 + 0.35 * max(k4 - 0.5, 0.0), 1.15 - 0.25 * drop, star);
    gFormB = vec2(clamp(0.9 * c1 * (1.0 - c2) + 0.35 * snare, 0.0, 1.0), 7.0);
    gFringe = 0.03 + 0.05 * sin(0.8 * walk) * sin(0.8 * walk) + 0.10 * c2 + 0.16 * drop + 0.5 * max(k4 - 0.5, 0.0);
    gSize = (1.0 + 0.10 * (bass - 0.5) * work * awake + 0.12 * (k0 - 0.5)) * (1.0 + 0.35 * uFrontLayer);
    gCore = 0.16 + 0.10 * bass * awake + 0.12 * drop;
    gFloor = -1.55 - 0.25 * drop;
    gTwins = uSpawn > 0.0 ? 2 : 1;
    gTwin = 0.15 + 0.45 * clamp(uSpawn, 0.0, 1.0);
    gTide = 1.0 * time + 0.5 * uSoundTimeSped.y;
    gStir = (0.5 + 0.4 * mids) * (0.4 + 0.8 * k2) + 0.6 * neonFlow() + 0.4 * neonChaos();

    // ---- the eye ----
    float narrow = clamp(uSceneView.x, 0.42, 1.0);
    float tip = 0.55 + 0.45 * sin(1.1 * walk + 0.2);
    tip = mix(tip, 1.25, c0 * (1.0 - c1));
    tip = mix(tip, 0.75, c1 * (1.0 - c2));
    tip = mix(tip, 0.10, c2 * (1.0 - c3));
    tip = mix(tip, 0.55, c3);
    tip = mix(tip, 0.45 + 0.30 * sin(0.7854 * swing + 0.5), drop);
    float az = 1.45 + 1.4 * sin(0.17 * time + 0.45 * walk);
    vec3 Z = normalize(vec3(sin(tip) * cos(az), sin(tip) * sin(az), -cos(tip)));
    vec3 X = normalize(cross(vec3(0.3, 0.95, 0.1), Z));
    vec3 Y = cross(Z, X);
    float spin = 0.10 * time;
    gFrame = transpose(mat3(X * cos(spin) + Y * sin(spin), Y * cos(spin) - X * sin(spin), Z));
    float dist = (2.85 + 0.75 * sin(1.9 * walk + 0.6) * (1.0 - drop) * (1.0 - 0.6 * held) - 0.3 * c0 - 0.95 * drop) * mix(1.25, 1.0, smoothstep(0.45, 1.0, narrow));
    dist *= (1.0 - 0.22 * uCamDolly) * uCamFocal / 1.6;
    gAt = vec3(0.34 * sin(1.1 * walk) * (1.0 - 0.5 * held), 0.10 * cos(0.27 * time) + 0.15, 0.0);
    // The eye goes round and up and down, on arcs.
    float ea = 0.45 * sin(0.4 * walk + 0.2 * time), eb = 0.20 + 0.16 * sin(0.6 * walk + 1.0) - 0.05 * drop;
    vec3 F = -vec3(sin(ea) * cos(eb), sin(eb), -cos(ea) * cos(eb));
    vec3 Rt = normalize(cross(vec3(0.0, 1.0, 0.0), F));
    mat3 B = mat3(Rt, cross(F, Rt), F);
    vec3 ro = vec3(0.0, gAt.y, 0.0) - F * dist + B * vec3(0.12 * clamp(uCamPos.xy, -1.5, 1.5), 0.0);
    ro.y = max(ro.y, gFloor + 0.6);
    B = B * uCamBasis;
    // The ball is turned with the eye, so its face is where the tilt says.
    gFrame = gFrame * transpose(mat3(Rt, cross(F, Rt), F));
    vec3 rd = normalize(B * vec3(uv, uCamFocal));
    float px = 1.4 / (uResolution.y * max(uCamFocal, 0.2));

    float t = 0.05;
    float end = 14.0;
    bool hit = false;
    int most = int(clamp(uSteps, 24.0, float(DA_STEPS)));
    float lamp = 1e3;
    vec3 n = vec3(0.0);
    vec3 p = ro;
    vec4 on = vec4(0.0);
    vec2 more = vec2(0.0);
    int tap = 0;
    float used = 0.0;
    // The march, and once it has hit the four taps of the normal, through one call of the field.
    for (int i = min(int(uLife), 0); i < DA_STEPS + 4; i++) {
        vec3 o = vec3(0.0);
        if (hit) o = 0.5773 * (2.0 * vec3(float(((tap + 3) >> 1) & 1), float((tap >> 1) & 1), float(tap & 1)) - 1.0);
        vec3 at = hit ? p + o * (0.8 * px * t + 0.0006) : ro + rd * t;
        gPixel = px * t;
        float d = map(at);
        if (hit) {
            n += o * d;
            tap++;
            if (tap == 4) break;
            continue;
        }
        lamp = min(lamp, length(at - gAt) - gCore);
        if (d < px * t * (0.8 + 0.03 * float(i)) + 0.0010 * max(t - 2.5, 0.0) * max(t - 2.5, 0.0)) {
            hit = true;
            p = at;
            on = gOn;
            more = vec2(gWhat, gFold);
            used = float(i);
            continue;
        }
        t += d;
        if (t > end || i >= most) break;
    }
    vec3 hv = transpose(B) * (gAt - ro);
    vec2 heart = hv.xy / max(hv.z, 0.1) * uCamFocal;
    vec2 bend = vec2(0.0);
    float far_ = smoothstep(2.4, 6.5, t);          // the floor runs over into the wall
    if (hit) {
        n = unitOr(n, -rd);
        // The floor's folds are lit softly, or every facet would be a tile of its own.
        if (more.x == 1.0) n = normalize(n + vec3(0.0, 1.6, 0.0));
        bend = 0.8 * (transpose(B) * reflect(rd, n)).xy * (more.x == 1.0 ? 0.3 * (1.0 - far_) : 1.0);
    }
    vec3 flow = wall(uv - heart + bend, 2.0 / uResolution.y * (hit && !(more.x == 1.0 && far_ > 0.98) ? 4.0 : 1.0));
    vec3 col = flow;
    if (hit) {
        float ndv = clamp(-dot(n, rd), 0.0, 1.0);
        float fr = pow(1.0 - ndv, 3.0);
        vec3 key = normalize(B * vec3(-0.5, 0.75, -0.6));
        float dif = max(dot(n, key), 0.0);
        float back = max(-dot(n, key), 0.0);
        float hot = pow(max(dot(reflect(rd, n), key), 0.0), 36.0);
        float ao = 1.0 - 0.45 * used / float(DA_STEPS);
        if (more.x == 1.0) {
            float f = fract(on.y);
            vec3 a = ink(0.60 + 0.03 * sin(2.0 * floor(on.y)) + 0.012 * on.x), b = ink(0.68);
            float wide = px * t / max(on.x, 0.1) * 6.0 / max(ndv, 0.15);
            float line = smoothstep(0.10 + wide, 0.0, abs(f - 0.5)) * (1.0 - smoothstep(0.3, 1.0, wide));
            float k = (on.x - 2.8 * gRing) * 1.4;
            float ring = min(gHit, 1.0) * exp(-k * k);
            col = a * a * (0.05 + 0.55 * dif * (0.45 + 1.1 * smoothstep(-0.5, 0.7, on.w + 0.7 * on.z))) * ao + flow * (0.12 + 0.6 * fr) + b * line * 0.6 * ao + ink(0.1) * ring * 0.35;
            // The ball's shadow and its light.
            float under = length(p.xz - gAt.xz);
            col *= 0.45 + 0.55 * smoothstep(0.2, 1.8, under);
            col += ink(0.12) * 0.22 * k3 * exp(-1.2 * under) * (0.5 + bass);
            col = mix(col, flow, far_);
        } else if (more.x == 2.0) {
            float w = 0.5 + 0.5 * sin(DA_TAU * (on.w * 3.0) + 9.0 * n.y - 2.0 * gTide);
            col = mix(ink(0.10), ink(0.22), w) * (0.7 + 0.8 * bass) + vec3(1.0, 0.92, 0.78) * ndv * ndv * 0.45;
        } else {
            float u = clamp(on.x, 0.0, 1.2);
            float pet = floor(on.y * 12.0);
            float note = sndChroma(pet) * awake;
            float kk = (u - gRing) * 3.2;
            float ring = min(gHit * 1.6, 1.0) * exp(-kk * kk);
            float face = step(0.0, on.z);
            float hue = 0.02 + 0.12 * u + 0.022 * on.y + 0.16 * face;
            vec3 a = ink(hue), b = ink(hue + 0.12), c = ink(hue + 0.42);
            vec3 base = mix(a, b, u * u);
            float wide = px * t / gSize / max(ndv, 0.12);
            // Woven stripes that follow the pleats and crowd toward the hem.
            float g = 1.0 - u + 0.10 * on.w;
            float lg = log2(max(g, 0.012)) * (1.2 + 1.6 * k1) + 0.05 * gTide;
            float fw = wide * 3.0 / max(g, 0.012);
            float show = (1.0 - smoothstep(0.25, 0.9, fw)) * clamp(0.3 + 1.2 * k1, 0.0, 1.0);
            float f = abs(fract(lg) - 0.5);
            base = mix(base, mix(c, b, 0.3), show * smoothstep(0.25 + fw, 0.25 - fw, f) * 0.65);
            float line = smoothstep(0.07 + fw, 0.0, abs(f - 0.25)) * show;
            base *= 0.72 + 0.09 * clamp(more.y, -3.0, 3.0);
            // Light from the core comes through the cloth.
            float glow = exp(-3.0 * u) * (0.4 + 1.6 * k3);
            ao *= 0.22 + 0.78 * smoothstep(0.10, 0.95, u);
            col = base * base * (0.12 + 1.0 * dif + 0.2 * ndv + 0.6 * back * (0.3 + 1.0 * k3)) * ao;
            col += ink(0.12 + 0.1 * u) * glow * (0.5 + 0.8 * bass);
            col += flow * (0.08 + 0.6 * fr) * ao + ink(hue + 0.5) * line * (0.20 + 0.5 * treb) * ao;
            float rim = smoothstep(0.965, 1.0, u - 2.0 * gFringe * on.w);
            col += ink(hue + 0.46) * rim * (0.26 + 0.7 * hat + 0.7 * note);
            col += b * (0.9 * note * smoothstep(0.3, 0.9, u) + 0.6 * ring) + hot * vec3(1.0, 0.95, 0.88) * 0.5;
        }
        col *= mix(1.0, neonGlow(), 0.7);
    }
    lamp = max(lamp, 0.0);
    col += ink(0.12) * (0.10 + 0.22 * bass) * (0.3 + 1.4 * k3) * exp(-3.5 * lamp);
    fragColor = vec4(neonFinish(col, 1.15), 1.0);
}

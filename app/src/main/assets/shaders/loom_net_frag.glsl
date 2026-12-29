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

// Loom Net: a cloth of plain knitting, loop drawn through loop, whose yarn is itself a knitted tube, and its yarn is knitted too.
//
// Fractal family: a knit of knits. Plain knitting is one curve, laid row over row: it winds sideways as sin 2t, up and down as
// cos t and in and out as cos 2t, and so each loop comes up through the loop below. Here that curve is thickened to a tube, and
// round the tube, twelve stitches to a turn, runs the same curve again, a thread of solid yarn. The thread
// has the V pattern of a knit pressed in it once more. A dropped stitch is a ladder: the loops of one column let go, row after
// row, to straight rungs, the cloth stands open there, and closes again.
//
// ---- audio ------------------------------------------------------------------
//
//   bass       fills the tubes, they swell and their stitches stretch
//   kick       a bulge runs outward along the yarn, and light with it
//   snare      ladders spring a little and catch themselves
//   mids       pull the cloth askew
//   notes      twelve columns of stitches round each tube, one to a note
//   hats       glint on the wool
//   build      a ladder to a bar: column after column of the tubes lets go to rungs, and one sees into them
//   drop       through a stitch into the yarn: we ride inside the knitted tube along its own loops, looking out through its lace
//   section    colours, and which way we look at the cloth
//
// ---- the six knobs ----------------------------------------------------------
//
//   PULSE    Swelling     how far the music blows up the yarn
//   TEXTURE  Wool         smooth thread .. thread knitted of thread
//   FLOW     Stretch      pulled askew one way .. the other
//   TONE     Dye          turns the hues
//   BUILD    Stitches     loose lace .. tight and full
//   SPACE    Distance     close to the loops .. the wide cloth
//
// Morph and Formula open ladders, Warp and Turbulence billow the cloth, Spawn thickens the thread,
// Fractal the finest knit, Front layer the tubes' girth, Back layer brings the second cloth, Soft shadows, Escape colour.
//
// The curve is the well-known description of plain knitting by sines; the code is written from scratch.

#define LN_TAU 6.2831853
#define LN_PI 3.1415927
#define LN_STEPS 130
#define LN_ROW 5.0         // from one row to the next
#define LN_WALES 12.0      // stitches round a tube
#define LN_ALONG 46.0      // the small cloth's length to one t of the great curve

vec3 gInk[12];
float gGirth;      // the tube's radius
float gYarn;       // the small thread's, in the small cloth's measure
float gRun;        // how many of a tube's twelve columns have let go, 0..1
float gCrawl;      // the small cloth creeps along the tube
float gKick;
float gFront;
vec2 gHere;
float gBillow;
float gAskew;
float gClock;
float gRelief;
float gWool;       // smooth cord 0, knitted 1
float gCoreR;
float gFoot;
vec3 gEye;
float gClear;
float gBack;       // where the second cloth hangs
// the curve last looked at
float kT;          // how far along, counted from the start of the row
vec3 kOff;         // from the curve to here
vec3 kTan;
float kWale, kRow, kDrop;
// what map() met
vec4 gAt;          // round and along the thread, column, height in the small cloth
vec3 gWho;         // row, dropped, which cloth
float gGlow;       // how near the light in the tube
float gAlong;

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    vec3 x = vec3(0.0, 4.0, 8.0) - fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x.x + k), 0.0), b = max(1.0 - abs(x.y + k), 0.0), c = max(1.0 - abs(x.z + k), 0.0);
    a.x += max(-x.z - 3.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}

vec3 loop_(float t, float hold) {
    return vec3(t + 1.3 * hold * sin(2.0 * t), 4.0 * (hold * (1.0 + cos(t)) - 1.0), 1.0 - hold * (1.0 - cos(2.0 * t)));
}

/** How far from the knitted curve p is. drops: how many columns have let go; deep: how far the loops stand in and out. */
float knit(vec3 p, float drops, float many, float deep) {
    float n = floor(p.x / LN_TAU + 0.5);
    float x = p.x - LN_TAU * n, m = x < 0.0 ? -1.0 : 1.0;
    x = abs(x);
    float j = floor(p.y / LN_ROW + 0.5);
    float rel = p.y - LN_ROW * j;
    float best = 1e3;
    float w = mod(n, many);
    // Each column its turn; the ladder runs from row to row.
    float turn = fract(w * 0.618034 + 0.31);
    for (int i = 0; i < 2; i++) {
        float row = i == 0 ? j : j + (rel < 0.0 ? -1.0 : 1.0);
        float y = p.y - LN_ROW * row;
        float let_ = smoothstep(turn, turn + 0.22, drops + 0.05 * sin(row * 0.9 + 2.0 * w)) * 0.985;
        float hold = 1.0 - let_;
        vec3 q = vec3(x, y, p.z), o = vec3(0.0), v = vec3(1.0);
        // Where to start: from how high we are, or, on a loop that has let go, from how far along; whichever is nearer.
        float t = acos(clamp((y / 4.0 + 1.0) / max(hold, 0.05) - 1.0, -1.0, 1.0));
        if (let_ > 0.02) {
            float u = clamp(x, 0.0, LN_PI), m2 = 0.5 * (t + u);
            vec3 A = vec3(t, u, m2);
            vec3 dx = x - A - 1.3 * hold * sin(2.0 * A), dy = y + 4.0 - 4.0 * hold * (1.0 + cos(A));
            vec3 far2 = dx * dx + dy * dy;
            t = far2.y < far2.x ? (far2.z < far2.y ? m2 : u) : (far2.z < far2.x ? m2 : t);
        }
        for (int k = 0; k < 3; k++) {
            float s = sin(t), c = cos(t), s2 = 2.0 * s * c, c2 = 1.0 - 2.0 * s * s;
            o = q - vec3(t + 1.3 * hold * s2, 4.0 * (hold * (1.0 + c) - 1.0), deep * (1.0 - hold * hold * (1.0 - c2)));
            v = vec3(1.0 + 2.6 * hold * c2, -4.0 * hold * s, -2.0 * hold * hold * deep * s2);
            float vv = dot(v, v), bend = dot(o, hold * vec3(-5.2 * s2, -4.0 * c, -4.0 * hold * deep * c2));
            t = clamp(t + dot(o, v) / max(vv - bend, 0.4 * vv), 0.0, LN_PI);
        }
        float s = sin(t), c = cos(t), s2 = 2.0 * s * c, c2 = 1.0 - 2.0 * s * s;
        o = q - vec3(t + 1.3 * hold * s2, 4.0 * (hold * (1.0 + c) - 1.0), deep * (1.0 - hold * hold * (1.0 - c2)));
        float d = dot(o, o);
        if (d < best) {
            best = d;
            kT = m * t + LN_TAU * n;
            kOff = vec3(m * o.x, o.yz);
            kTan = vec3(v.x, m * v.yz);
            kWale = w;
            kRow = row;
            kDrop = let_;
        }
    }
    return sqrt(best);
}

float map(vec3 p) {
    vec3 q = p;
    float cloth = 0.0;
    float sway = gBillow * (sin(0.21 * p.x + 0.7 * gClock) + sin(0.27 * p.y - 0.5 * gClock + 0.13 * p.x));
    q.z -= sway;
    float other = 1e3;
    float open_ = gClear - length(p - gEye);
    if (q.z < 0.5 * gBack) {
        // The second cloth, turned and larger, hangs behind.
        other = q.z - 0.5 * gBack;
        q.z -= gBack;
        q.xy = 0.7 * vec2(0.8 * q.x - 0.6 * q.y, 0.6 * q.x + 0.8 * q.y);
        q.z *= 0.7;
        cloth = 1.0;
    } else other = q.z - 0.5 * gBack;
    q.x += gAskew * q.y;
    float scale = cloth > 0.5 ? 0.7 : 1.0;
    float slab = abs(q.z) - 2.6 - gGirth * 1.3;
    float gate = max(other, 0.0) + 0.6;
    if (slab > 0.4) { gGlow = 9.0; return max(min(slab / scale * 0.95, abs(other) + 0.6), open_); }
    float d0 = knit(q, 0.0, 7.0, 1.55);
    gWho = vec3(kRow, kDrop, cloth);
    gAlong = kT;
    float w = distance(p.xy, gHere) - gFront;
    float bulge = gKick * exp(-0.35 * w * w);
    float R = gGirth * (1.0 + 0.20 * bulge);
    // The small stitches crowd where the great curve is slow.
    float crowd = min(length(kTan) * gGirth / (4.4 * R), 1.0);
    gGlow = d0;
    float kUnit = R / LN_WALES;
    float skin = d0 - R;
    vec3 T = normalize(kTan);
    vec3 e1 = normalize(vec3(T.y, -T.x, 1e-4));
    vec3 e2 = cross(e1, T);
    float turn = atan(dot(kOff, e2), dot(kOff, e1));
    float fine = smoothstep(5.0, 11.0, LN_TAU * kUnit / (gFoot * scale)) * gWool;
    gAt = vec4(0.0, 0.0, mod(floor(turn * LN_WALES / LN_TAU + 0.5), LN_WALES), 0.0);
    float d = skin - 0.12 * R;
    float reach = 2.4 * kUnit;
    if (abs(skin) < reach + 0.10 && fine > 0.0) {
        float cT = kT;
        float d1 = knit(vec3(turn * LN_WALES, cT * LN_ALONG - gCrawl, skin / kUnit), gRun, LN_WALES, 0.75);
        vec3 T1 = normalize(kTan);
        vec3 f1 = normalize(vec3(T1.y, -T1.x, 1e-4));
        float a = atan(dot(kOff, cross(f1, T1)), dot(kOff, f1));
        gAt = vec4(a, kT, kWale, skin / kUnit);
        float thread = gYarn;
        // Pressed in the thread: the knit's own V, three columns of it.
        float col = a * 3.0 / LN_TAU, v = abs(fract(col) - 0.5) * 2.0;
        float press = abs(fract(kT * 2.6 + v * 0.8) - 0.5) * 2.0;
        thread += gRelief * smoothstep(25.0, 70.0, LN_TAU * kUnit / (gFoot * scale)) * (press * 0.7 + v * 0.3 - 0.5);
        float e = (d1 - thread) * kUnit * 0.68 * crowd;
        d = mix(d, e, fine);
    } else if (fine > 0.0) d = max(abs(skin) - reach, 0.0) + 0.06;
    // The light in the tube.
        d = min(d * 0.8 / scale, max(other, -other) + 0.6);
    return max(d, open_);
}

/** Behind both: slow light, folded through itself, ruled with rows. */
vec3 beyond(vec3 d) {
    vec3 w = d * 2.1;
    for (int i = 0; i < 3; i++) w += 0.55 * sin(w.yzx * (1.4 + 0.5 * float(i)) + vec3(0.0, 2.1, 4.2) + vec3(0.14, -0.12, 0.10) * gClock);
    float v = 0.5 + 0.5 * sin(w.x + w.y + w.z);
    float row = abs(fract(2.0 * w.y + 0.35 * abs(fract(3.0 * w.x) - 0.5)) - 0.5) * 2.0;
    return ink(0.55 + 0.16 * v) * (0.05 + 0.35 * v * v) + ink(0.12 + 0.1 * v) * 0.30 * smoothstep(0.75, 1.0, row) * v;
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
    float bars = SND_BAR_COUNT + smoothstep(0.0, 0.6, clamp(SND_BAR_PHASE, 0.0, 1.0));

    float tone = 0.05 + 0.8 * (k3 - 0.5) + 0.19 * sect + 0.04 * climb + 0.012 * clock.y + 0.64 * drop;
    for (int i = 0; i < 12; i++) {
        float x = float(i) / 12.0;
        float t = tone + 0.12 * sin(LN_TAU * x) + 0.45 * smoothstep(0.32, 0.48, x) * smoothstep(0.88, 0.72, x);
        vec3 c = 0.5 + 0.5 * cos(LN_TAU * (vec3(0.0, 0.33, 0.67) + t));
        gInk[i] = neonPal(mix(c, c * c * 1.35, 0.65), t);
    }

    gClock = clock.x;
    gGirth = min((0.88 + 0.16 * jump * (bass - 0.4) + 0.12 * uFrontLayer) * mix(0.72, 1.12, k4) * (1.0 - 0.045 * min(climb, 5.0)), 0.95);
    gYarn = mix(0.42, 0.98, k4) * (1.0 + 0.3 * uSpawn) * (1.0 - 0.06 * drop);
    gRun = 0.02 + 0.13 * min(climb, 5.0) + 0.26 * drop + 0.5 * uFormula + 0.5 * neonForm() + 0.06 * jump * snare;
    gCrawl = 2.2 * clock.x;
    gKick = jump * smoothstep(0.02, 0.35, kick);
    gFront = 16.0 * (1.0 - sqrt(kick)) - 1.0;
    gBillow = 0.55 + 0.8 * neonFlow() + 0.4 * neonChaos() * sin(1.7 * clock.x);
    gAskew = 1.7 * (k2 - 0.5) + 0.12 * sin(0.4 * clock.y) + 0.10 * mids * jump * 0.5;
    gWool = smoothstep(0.0, 0.35, k1);
    gRelief = 0.02 + 0.45 * k1 * k1 * k1 + 0.2 * uFractal;
    gCoreR = 0.0;
    gBack = -15.0 + 4.0 * uBackLayer;

    float in_ = smoothstep(0.1, 1.0, drop);
    // Where along the row we are; and the row itself.
    float s = 0.42 * clock.x + 0.30 * bars;
    vec3 track = loop_(s, 1.0), ahead = loop_(s + 0.42, 1.0);
    track.z = 1.55 * track.z; ahead.z = 1.55 * ahead.z;
    track.x -= gAskew * track.y; ahead.x -= gAskew * ahead.y;
    track.z += gBillow * (sin(0.21 * track.x + 0.7 * gClock) + sin(0.27 * track.y - 0.5 * gClock + 0.13 * track.x));
    ahead.z += gBillow * (sin(0.21 * ahead.x + 0.7 * gClock) + sin(0.27 * ahead.y - 0.5 * gClock + 0.13 * ahead.x));
    float swing = 0.55 * bars + 1.3 * sect;
    float far_ = mix(7.0, 17.0, k5) * (1.0 + 0.28 * sin(swing + 0.8)) * (1.0 - 0.10 * climb * held);
    vec3 aim = vec3(s + 2.0 * sin(0.7 * swing), 1.0 + 2.0 * sin(0.5 * swing), 0.0);
    vec3 dir = normalize(vec3(0.85 * sin(0.9 * swing + 0.4), 0.75 * cos(0.62 * swing), 1.0));
    vec3 ro = mix(aim + far_ * dir, track, in_);
    vec3 at = mix(aim, ahead, smoothstep(0.0, 0.7, in_));
    gEye = ro;
    gClear = 0.34;
    gHere = mix(aim.xy, ro.xy, in_);
    vec3 fw = normalize(at - ro);
    // Inside we do not stare down the tube: the look goes slowly round its wall.
    vec3 aside = normalize(cross(fw, vec3(0.0, 0.0, 1.0)));
    float round_ = 0.9 * swing + 0.8;
    fw = normalize(fw + 0.95 * smoothstep(0.4, 1.0, in_) * (cos(round_) * aside + sin(round_) * cross(aside, fw)));
    vec3 head = normalize(mix(vec3(sin(0.35 * swing), cos(0.35 * swing), 0.15), vec3(0.0, 0.0, 1.0), in_));
    vec3 rt = normalize(cross(fw, head));
    vec3 up = cross(rt, fw);
    float narrow = clamp(uSceneView.x, 0.45, 1.0);
    float focal = uCamFocal * mix(0.95, 0.62, in_) * mix(0.75, 1.0, narrow) * (1.0 + 0.15 * uCamDolly);
    vec3 rd = normalize(mat3(rt, up, fw) * (uCamBasis * vec3(uv, focal)));
    float px = 1.4 / (uResolution.y * max(focal, 0.2));
    vec3 key = normalize(0.55 * rt + 0.75 * up - 0.45 * fw);

    float t = 0.05;
    bool hit = false;
    int tap = 0, used = 0;
    vec3 n = vec3(0.0);
    vec4 place = vec4(0.0);
    vec3 who = vec3(0.0);
    float core = 0.0, along = 0.0, shade = 1.0, glow = 0.0, run = 0.0;
    int most = int(clamp(uSteps * 1.3, 40.0, float(LN_STEPS)));
    for (int i = min(int(uLife), 0); i < LN_STEPS + 5; i++) {
        vec3 o = vec3(0.0);
        if (hit) o = tap < 4 ? 0.5773 * (2.0 * vec3(float(((tap + 3) >> 1) & 1), float((tap >> 1) & 1), float(tap & 1)) - 1.0) : key;
        vec3 p = ro + rd * t;
        gFoot = px * t + 0.0002;
        float reach = tap < 4 ? max(0.8 * px * t, 0.0010) : 0.35;
        float d = map(p + o * reach);
        if (hit) {
            if (tap < 4) n += o * d; else { shade = clamp(d / reach * 1.8, 0.0, 1.0); break; }
            tap++;
            continue;
        }
        used = i;
        glow += min(d, 0.5) * (0.012 / (0.02 + gGlow * gGlow)) * (0.35 + 0.65 * pow(0.5 + 0.5 * cos(gAlong * 2.0 - 3.0 * gClock), 3.0));
        float tired = float(i) / float(most);
        if (d < px * t * (0.5 + 3.0 * tired * tired * tired) + 0.0002) {
            hit = true;
            place = gAt; who = gWho; core = gGlow; along = gAlong;
            continue;
        }
        if (i >= most || t > 70.0) break;
        t += d;
    }
    vec3 sky = beyond(rd);
    vec3 col = sky;
    if (hit) {
        vec3 p = ro + rd * t;
        n = normalize(n + 1e-6);
        float ndv = clamp(-dot(n, rd), 0.0, 1.0);
        float lamp = clamp(0.5 + 0.5 * dot(n, key), 0.0, 1.0);
        shade = mix(1.0, shade, 0.2 + 0.8 * uShadow);
        float note = sndChroma(mod(place.z * 7.0, 12.0));
        float dye = 0.02 + 0.035 * mod(who.x, 4.0) + 0.5 * who.z + 0.30 * uEscapeColor * sin(LN_TAU * place.z / 12.0);
        vec3 own = ink(dye);
        // One column in three is laid in the other colour.
        float inlaid = mod(place.z, 3.0) < 0.5 ? 1.0 : 0.0;
        own = mix(own, ink(dye + 0.46), 0.75 * inlaid);
        // The thread is knitted too: rows of small V's, drawn where one is near enough to see them.
        float ridge = abs(fract(place.x * 4.0 / LN_TAU) - 0.5) * 2.0;
        float vee = 0.5 + 0.5 * cos(LN_TAU * (place.y * 5.0 + 0.7 * ridge));
        float near_ = smoothstep(30.0, 90.0, LN_TAU * gGirth / LN_WALES / (px * t)) * min(1.6 * k1, 1.0);
        own *= mix(1.0, (0.45 + 0.75 * vee) * (0.70 + 0.40 * smoothstep(0.0, 0.35, ridge) * smoothstep(1.0, 0.65, ridge)), near_);
        own = mix(own, ink(dye + 0.16), 0.35 * near_ * vee);
        float deep = smoothstep(-2.0, 1.4, place.w);
        col = own * (0.02 + 1.05 * lamp * lamp * lamp + 0.40 * in_ * ndv) * mix(0.30, 1.0, shade) * mix(0.35, 1.0, deep);
        // Wool: light caught in the nap at the rim.
        col += mix(own, vec3(1.0), 0.25) * pow(1.0 - ndv, 3.0) * 0.45 * mix(0.4, 1.0, shade);
        vec3 hv = normalize(key - rd);
        col += mix(own, vec3(1.0, 0.95, 0.85), 0.6) * pow(max(dot(n, hv), 0.0), 40.0) * (0.25 + 0.9 * hat);
        // Light from within the tube falls on the inner side of its stitches.
        float inner = smoothstep(0.6, -1.6, place.w) ;
        col += ink(dye + 0.22) * inner * 0.22 * (0.4 + bass);
        col += ink(dye + 0.30) * (0.05 + 0.75 * inlaid) * note * note * (0.4 + 0.6 * ndv);
        float w = distance(p.xy, gHere) - gFront;
        col += ink(dye + 0.2) * gKick * 0.12 * exp(-0.35 * w * w);
        float air = mix(0.0011, 0.006, in_);
        col = mix(col, sky, 1.0 - exp(-air * t * t));
    }
    col += mix(ink(0.08), vec3(1.0, 0.92, 0.8), 0.25) * min(glow, 1.2) * mix(0.40, 0.16, in_) * (0.6 + 0.6 * bass * jump);
    fragColor = vec4(neonFinish(col, 1.15), 1.0);
}

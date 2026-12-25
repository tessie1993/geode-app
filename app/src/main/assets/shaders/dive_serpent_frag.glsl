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

// Dive Serpent: riding a road that never repeats a turn and never leaves its own two loops.
//
// Fractal family: a strange attractor (Lorenz's), its road cut into lanes by the Cantor set.
//
// THE ROAD is a real path of Lorenz's three equations: a periodic one, five loops long, that goes twice round the one
// wing and once round the other, then once and once, and closes. It lies flat along the attractor's own sheet, so that
// beside our road runs a road and beside that another, and where the wings meet they slide over one another. Its mirror
// image, which the same equations allow, is laid through it.
// Each road parts into two lanes, those into two, those into two, and further on they run together again.
// THE DROP throws us off it. The sum has a hidden sixfold sister (turn the angle round the axis three times slower),
// so the two wings open into six, and we fall through the middle of a flower made of road.
//
// ---- audio ------------------------------------------------------------------
//
//   bass       broadens the road and sends a swell along it
//   kick       a pulse of light runs ahead of us down the road
//   snare      the lanes part
//   notes      light the lanes, one note to a lane
//   mids       drive the arrows on the road, stir the sky
//   hats       glint on the kerbs
//   build      closer to the ground with every bar, wider the eye, steeper the lean
//   drop       off the road, into the flower of six wings
//   section    the colours
//
// ---- controls ---------------------------------------------------------------
//
//   PULSE Swell, TEXTURE Scales, FLOW Writhing, TONE Paint, BUILD Lanes, SPACE Height
//
// Speed runs the clocks. Morph opens the wings towards the flower, Warp writhes the road, Turbulence shakes it, Spawn
// and Fractal split the lanes, Front layer broadens the road, Back layer lights the sky, Detail lays the second road.
//
// The two paths were found with Newton's method from the equations (sigma 10, rho 28, beta 8/3) and are stored as points
// at equal steps, with the direction in which the sheet lies. No code was taken from any published shader.

#define DS_TAU 6.2831853
#define DS_N 84
#define DS_LEN 126.0    // the length of the whole road, in steps of the scales on it
#define DS_INKS 16

const vec3 ROAD[DS_N] = vec3[DS_N](
    vec3(1.27, .19, 1.72), vec3(1.38, .65, 1.61), vec3(1.40, 1.03, 1.32), vec3(1.32, 1.21, .89), vec3(1.11, 1.15, .46),
    vec3(.84, .89, .16), vec3(.56, .53, .02), vec3(.32, .10, .01), vec3(.18, -.35, .08), vec3(.16, -.82, .20),
    vec3(.29, -1.18, .48), vec3(.51, -1.24, .90), vec3(.74, -1.08, 1.29), vec3(.96, -.78, 1.62), vec3(1.15, -.40, 1.84),
    vec3(1.32, .04, 1.94), vec3(1.45, .50, 1.90), vec3(1.53, .94, 1.71), vec3(1.53, 1.28, 1.37), vec3(1.44, 1.46, .93),
    vec3(1.27, 1.43, .48), vec3(1.02, 1.23, .12), vec3(.73, .91, -.10), vec3(.44, .54, -.19), vec3(.18, .12, -.19),
    vec3(.00, -.32, -.16), vec3(-.10, -.80, -.19), vec3(-.24, -1.19, -.41), vec3(-.46, -1.30, -.82), vec3(-.69, -1.17, -1.22),
    vec3(-.91, -.90, -1.57), vec3(-1.11, -.54, -1.82), vec3(-1.29, -.12, -1.96), vec3(-1.43, .35, -1.97),
    vec3(-1.53, .80, -1.84), vec3(-1.56, 1.19, -1.55), vec3(-1.52, 1.44, -1.14), vec3(-1.38, 1.51, -.69),
    vec3(-1.16, 1.39, -.27), vec3(-.89, 1.12, .03), vec3(-.59, .78, .19), vec3(-.31, .39, .24), vec3(-.08, -.04, .21),
    vec3(.07, -.50, .21), vec3(.20, -.95, .33), vec3(.40, -1.19, .68), vec3(.63, -1.12, 1.10), vec3(.86, -.89, 1.46),
    vec3(1.06, -.54, 1.72), vec3(1.25, -.12, 1.88), vec3(1.39, .34, 1.89), vec3(1.49, .79, 1.75), vec3(1.51, 1.17, 1.45),
    vec3(1.45, 1.39, 1.03), vec3(1.29, 1.41, .58), vec3(1.05, 1.23, .20), vec3(.76, .93, -.05), vec3(.47, .55, -.15),
    vec3(.22, .14, -.16), vec3(.04, -.31, -.12), vec3(-.05, -.78, -.12), vec3(-.15, -1.24, -.26), vec3(-.34, -1.46, -.62),
    vec3(-.57, -1.40, -1.05), vec3(-.79, -1.20, -1.42), vec3(-1.00, -.89, -1.74), vec3(-1.19, -.50, -1.96),
    vec3(-1.35, -.07, -2.08), vec3(-1.49, .40, -2.08), vec3(-1.58, .85, -1.94), vec3(-1.62, 1.24, -1.66),
    vec3(-1.59, 1.52, -1.26), vec3(-1.48, 1.63, -.81), vec3(-1.29, 1.56, -.37), vec3(-1.04, 1.35, -.01),
    vec3(-.75, 1.04, .21), vec3(-.45, .67, .32), vec3(-.17, .28, .33), vec3(.06, -.15, .31), vec3(.22, -.60, .37),
    vec3(.42, -.91, .67), vec3(.66, -.88, 1.08), vec3(.89, -.63, 1.42), vec3(1.10, -.25, 1.65));
const vec3 SIDE[DS_N] = vec3[DS_N](
    vec3(-.39, .10, -.92), vec3(-.47, -.30, -.83), vec3(-.50, -.70, -.51), vec3(-.42, -.91, .01), vec3(-.21, -.82, .52),
    vec3(.05, -.58, .81), vec3(.30, -.35, .89), vec3(.50, -.15, .85), vec3(.59, .05, .81), vec3(.54, .36, .76),
    vec3(.29, .89, .36), vec3(.02, .98, -.20), vec3(-.11, .86, -.49), vec3(-.20, .68, -.70), vec3(-.28, .46, -.84),
    vec3(-.35, .19, -.92), vec3(-.42, -.13, -.90), vec3(-.47, -.46, -.75), vec3(-.49, -.75, -.45), vec3(-.43, -.90, -.03),
    vec3(-.29, -.86, .41), vec3(-.10, -.69, .71), vec3(.12, -.48, .87), vec3(.34, -.32, .88), vec3(.52, -.20, .83),
    vec3(.59, -.15, .80), vec3(.53, -.28, .80), vec3(.32, -.82, .48), vec3(.04, -.99, -.12), vec3(-.09, -.90, -.44),
    vec3(-.18, -.73, -.65), vec3(-.26, -.53, -.81), vec3(-.33, -.28, -.90), vec3(-.40, .01, -.92), vec3(-.46, .33, -.83),
    vec3(-.49, .64, -.59), vec3(-.47, .86, -.22), vec3(-.37, .90, .21), vec3(-.21, .79, .58), vec3(.00, .59, .81),
    vec3(.21, .41, .89), vec3(.42, .27, .87), vec3(.56, .19, .80), vec3(.57, .20, .80), vec3(.44, .59, .67),
    vec3(.14, .99, .09), vec3(-.06, .93, -.36), vec3(-.16, .78, -.61), vec3(-.25, .56, -.79), vec3(-.33, .30, -.90),
    vec3(-.40, -.01, -.92), vec3(-.46, -.35, -.81), vec3(-.49, -.68, -.55), vec3(-.45, -.88, -.12), vec3(-.32, -.88, .33),
    vec3(-.13, -.72, .68), vec3(.10, -.51, .86), vec3(.32, -.33, .89), vec3(.51, -.19, .84), vec3(.59, -.12, .80),
    vec3(.55, -.15, .82), vec3(.41, -.62, .67), vec3(.11, -.99, .07), vec3(-.05, -.95, -.31), vec3(-.14, -.83, -.54),
    vec3(-.21, -.67, -.71), vec3(-.27, -.48, -.84), vec3(-.34, -.23, -.91), vec3(-.40, .04, -.92), vec3(-.45, .34, -.83),
    vec3(-.48, .61, -.63), vec3(-.47, .83, -.30), vec3(-.41, .91, .09), vec3(-.28, .84, .46), vec3(-.11, .68, .73),
    vec3(.09, .49, .86), vec3(.29, .35, .89), vec3(.48, .27, .84), vec3(.59, .23, .78), vec3(.51, .47, .72),
    vec3(.22, .95, .21), vec3(-.05, .93, -.37), vec3(-.18, .72, -.66), vec3(-.29, .44, -.85));
const vec3 ROAD6[DS_N] = vec3[DS_N](
    vec3(.39, -.50, 2.09), vec3(.46, .00, 2.31), vec3(.52, .55, 2.35), vec3(.56, 1.08, 2.17), vec3(.57, 1.43, 1.75),
    vec3(.53, 1.43, 1.20), vec3(.44, 1.10, .76), vec3(.33, .66, .44), vec3(.20, .17, .20), vec3(.16, -.37, .08),
    vec3(.28, -.92, .10), vec3(.67, -1.25, .24), vec3(1.19, -1.19, .44), vec3(1.64, -.92, .59), vec3(2.00, -.50, .71),
    vec3(2.23, .00, .75), vec3(2.29, .55, .72), vec3(2.16, 1.08, .60), vec3(1.80, 1.43, .38), vec3(1.31, 1.43, .14),
    vec3(.88, 1.10, .00), vec3(.55, .66, -.07), vec3(.27, .17, -.07), vec3(.15, -.37, -.09), vec3(.23, -.92, -.19),
    vec3(.54, -1.25, -.46), vec3(.97, -1.19, -.81), vec3(1.34, -.92, -1.12), vec3(1.61, -.50, -1.38), vec3(1.77, .00, -1.55),
    vec3(1.77, .55, -1.62), vec3(1.60, 1.08, -1.57), vec3(1.23, 1.43, -1.37), vec3(.78, 1.43, -1.06), vec3(.44, 1.10, -.76),
    vec3(.22, .66, -.51), vec3(.07, .17, -.27), vec3(-.01, -.37, -.18), vec3(-.05, -.92, -.29), vec3(-.12, -1.25, -.70),
    vec3(-.22, -1.19, -1.25), vec3(-.31, -.92, -1.72), vec3(-.39, -.50, -2.09), vec3(-.46, .00, -2.31),
    vec3(-.52, .55, -2.35), vec3(-.56, 1.08, -2.17), vec3(-.57, 1.43, -1.75), vec3(-.53, 1.43, -1.20), vec3(-.44, 1.10, -.76),
    vec3(-.33, .66, -.44), vec3(-.20, .17, -.20), vec3(-.16, -.37, -.08), vec3(-.28, -.92, -.10), vec3(-.67, -1.25, -.24),
    vec3(-1.19, -1.19, -.44), vec3(-1.64, -.92, -.59), vec3(-2.00, -.50, -.71), vec3(-2.23, .00, -.75),
    vec3(-2.29, .55, -.72), vec3(-2.16, 1.08, -.60), vec3(-1.80, 1.43, -.38), vec3(-1.31, 1.43, -.14), vec3(-.88, 1.10, .00),
    vec3(-.55, .66, .07), vec3(-.27, .17, .07), vec3(-.15, -.37, .09), vec3(-.23, -.92, .19), vec3(-.54, -1.25, .46),
    vec3(-.97, -1.19, .81), vec3(-1.34, -.92, 1.12), vec3(-1.61, -.50, 1.38), vec3(-1.77, .00, 1.55), vec3(-1.77, .55, 1.62),
    vec3(-1.60, 1.08, 1.57), vec3(-1.23, 1.43, 1.37), vec3(-.78, 1.43, 1.06), vec3(-.44, 1.10, .76), vec3(-.22, .66, .51),
    vec3(-.07, .17, .27), vec3(.01, -.37, .18), vec3(.05, -.92, .29), vec3(.12, -1.25, .70), vec3(.22, -1.19, 1.25),
    vec3(.31, -.92, 1.72));
const vec3 SIDE6[DS_N] = vec3[DS_N](
    vec3(.08, -.54, .84), vec3(.11, -.26, .96), vec3(.14, .10, .99), vec3(.17, .53, .83), vec3(.19, .92, .35),
    vec3(.20, .90, -.39), vec3(.32, .60, -.73), vec3(.55, .31, -.78), vec3(.94, -.05, -.34), vec3(.96, .00, .28),
    vec3(.84, .47, .28), vec3(.23, .97, .07), vec3(-.31, .94, -.16), vec3(-.57, .78, -.26), vec3(-.77, .54, -.35),
    vec3(-.89, .26, -.38), vec3(-.92, -.10, -.37), vec3(-.81, -.53, -.27), vec3(-.40, -.92, -.02), vec3(.24, -.90, .37),
    vec3(.47, -.60, .65), vec3(.40, -.31, .86), vec3(-.18, .05, .98), vec3(-.72, .00, .69), vec3(-.66, -.47, .58),
    vec3(-.17, -.97, .16), vec3(.30, -.94, -.19), vec3(.51, -.78, -.36), vec3(.68, -.54, -.49), vec3(.77, -.26, -.58),
    vec3(.78, .10, -.61), vec3(.64, .53, -.56), vec3(.21, .92, -.34), vec3(-.44, .90, .02), vec3(-.80, .60, .09),
    vec3(-.95, .31, -.08), vec3(-.76, -.05, -.65), vec3(-.24, .00, -.97), vec3(-.17, .47, -.86), vec3(-.06, .97, -.23),
    vec3(.01, .94, .35), vec3(.06, .78, .62), vec3(.08, .54, .84), vec3(.11, .26, .96), vec3(.14, -.10, .99),
    vec3(.17, -.53, .83), vec3(.19, -.92, .35), vec3(.20, -.90, -.39), vec3(.32, -.60, -.73), vec3(.55, -.31, -.78),
    vec3(.94, .05, -.34), vec3(.96, .00, .28), vec3(.84, -.47, .28), vec3(.23, -.97, .07), vec3(-.31, -.94, -.16),
    vec3(-.57, -.78, -.26), vec3(-.77, -.54, -.35), vec3(-.89, -.26, -.38), vec3(-.92, .10, -.37), vec3(-.81, .53, -.27),
    vec3(-.40, .92, -.02), vec3(.24, .90, .37), vec3(.47, .60, .65), vec3(.40, .31, .86), vec3(-.18, -.05, .98),
    vec3(-.72, .00, .69), vec3(-.66, .47, .58), vec3(-.17, .97, .16), vec3(.30, .94, -.19), vec3(.51, .78, -.36),
    vec3(.68, .54, -.49), vec3(.77, .26, -.58), vec3(.78, -.10, -.61), vec3(.64, -.53, -.56), vec3(.21, -.92, -.34),
    vec3(-.44, -.90, .02), vec3(-.80, -.60, .09), vec3(-.95, -.31, -.08), vec3(-.76, .05, -.65), vec3(-.24, .00, -.97),
    vec3(-.17, -.47, -.86), vec3(-.06, -.97, -.23), vec3(.01, -.94, .35), vec3(.06, -.78, .62));

vec3 gInk[DS_INKS];
float gTime;
float gSix;        // 0 Lorenz's two wings .. 1 six
float gWrithe;
float gSwell;
float gWide;
float gGap;
float gNom;       // how broad the lane last asked for would be with no gaps

struct Seen { float t; float along; float across; float copy; vec3 n; vec3 side; };

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 16.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0), c = max(1.0 - abs(x - 8.0 - k), 0.0), d = max(1.0 - abs(x - 12.0 - k), 0.0);
    a.x += max(x - 15.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c + mat4x3(gInk[12], gInk[13], gInk[14], gInk[15]) * d;
}

int wrap(int i) { return ((i % DS_N) + DS_N) % DS_N; }

/** The road at post i: where, and which way its breadth lies. */
void post(int i, out vec3 p, out vec3 w) {
    i = wrap(i);
    float a = DS_TAU * float(i) / float(DS_N);
    p = mix(ROAD[i], ROAD6[i], gSix);
    w = normalize(mix(SIDE[i], SIDE6[i], gSix) + 1e-4);
    p += gWrithe * vec3(sin(7.0 * a + gTime), cos(5.0 * a - 0.8 * gTime), sin(6.0 * a + 0.6 * gTime + 2.0));
    p.y += gSwell * sin(9.0 * a - 2.0 * gTime);
}

/** The same between the posts, a smooth curve through them all. */
void ride(float s, out vec3 p, out vec3 w) {
    s *= float(DS_N) / DS_LEN;
    float f = floor(s);
    float x = s - f, y = 1.0 - x;
    int i = int(f);
    vec4 k = vec4(y * y * y, 3.0 * x * x * x - 6.0 * x * x + 4.0, 3.0 * y * y * y - 6.0 * y * y + 4.0, x * x * x) / 6.0;
    p = vec3(0.0); w = vec3(0.0);
    for (int j = 0; j < 4; j++) {
        vec3 a, b;
        post(i - 1 + j, a, b);
        p += k[j] * a; w += k[j] * b;
    }
    w = normalize(w);
}

/** Lanes: x across the road, -1..1. Returns how far inside a lane (below 0: in a gap), where in it (-1..1), its breadth, its number. */
vec4 lanes(float x, float along, float part) {
    float a = DS_TAU * along / DS_LEN;
    gNom = 1.0;
    float lo = -1.0, hi = 1.0, id = 0.0, in_ = 1.0 - abs(x);
    for (int i = 0; i < 3; i++) {
        // Every parting opens and closes again as the road goes on.
        float open_ = 0.5 - 0.5 * cos((11.0 - 4.0 * float(i)) * a + 1.7 * float(i) + id);
        float g = (hi - lo) * gGap * part * (0.15 + 0.85 * open_) * (i == 0 ? 0.55 : 1.0);
        float cut = i == 1 ? 0.58 : 0.45, mid = mix(lo, hi, cut);
        in_ = min(in_, abs(x - mid) - 0.5 * g);
        if (x > mid) { lo = mid + 0.5 * g; id += pow(2.0, float(i)); gNom *= 1.0 - cut; } else { hi = mid - 0.5 * g; gNom *= cut; }
    }
    return vec4(in_, clamp((x - lo) / max(hi - lo, 1e-3) * 2.0 - 1.0, -1.0, 1.0), 0.5 * (hi - lo), id);
}

float line(float d, float wide, float foot) { return smoothstep(wide + foot, max(wide - foot, 0.0), d) * min(1.0, 1.5 * wide / foot); }

/** The sky: one road that winds out of a point behind us and into a point ahead, turn beside turn, smaller for ever. */
vec3 sky(vec3 d, float px) {
    vec3 ax = normalize(vec3(cos(0.11 * gTime + 0.7), 0.50 + 0.25 * sin(0.17 * gTime), sin(0.11 * gTime + 0.7)));
    vec3 e1 = normalize(cross(ax, vec3(0.0, 1.0, 0.0))), e2 = cross(e1, ax);
    float c = clamp(dot(d, ax), -0.9999, 0.9999), th = atan(dot(d, e2), dot(d, e1));
    float rho = 0.5 * log((1.0 + c) / (1.0 - c)), s = sqrt(1.0 - c * c);
    rho += 0.22 * sin(2.0 * th + 0.4 * gTime) * s;
    // Along the road and across it: the same scale both ways, and whole numbers for one turn round.
    vec2 u = vec2(3.0 * th - 2.0 * rho, 2.0 * th + 3.0 * rho) / DS_TAU;
    u.y = u.y - 0.10 * gTime;
    float foot = 0.60 * px / s;
    float x = fract(u.y) * 2.0 - 1.0, n = floor(u.y);
    vec4 L = lanes(x, DS_LEN * th / DS_TAU, 0.75);
    float seen = smoothstep(0.12, 0.02, foot);
    float on = smoothstep(-2.0 * foot, 2.0 * foot, L.x);
    float rim = line(abs(L.x - 0.03), 0.018, 2.0 * foot);
    float rows = gNom > 0.13 ? 3.0 : 5.0;
    vec2 v = vec2(abs(fract(u.x * rows + 0.12 * gTime) - 0.5) * 2.0, abs(L.y));
    float loz = v.x + v.y, inn = abs(1.0 - loz);
    float cut = line(inn, 0.06, 2.0 * rows * foot);
    float hue = 0.50 + 0.04 * L.w;
    vec3 col = ink(hue + (loz < 1.0 ? 0.06 : 0.0)) * on * (0.06 + 0.16 * inn) + ink(0.44 + 0.05 * x) * (1.0 - on) * 0.05;
    col += ink(0.05 + 0.03 * L.w) * rim * 0.50 * seen + ink(hue + 0.12) * cut * on * 0.24 * seen;
    col += ink(0.10) * 0.10 * smoothstep(0.90, 1.0, abs(c));
    return col * (1.0 + 0.8 * uBackLayer);
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    float live = 1.0 - neonQuiet();
    float kick = min(neonKick(), 1.0) * live;
    float snare = min(sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)), 1.0) * live;
    float hat = min(neonSparkle(), 1.0) * live;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2) * live;
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2) * live;
    float bt = uSoundTimeSped.x, mt = uSoundTimeSped.y;
    float held = SND_IN_BUILD, climb = SND_CLIMB, open_ = SND_IN_DROP;
    float sect = SND_SECTION_GLIDE;
    gTime = 0.5 * bt + 0.6 * mt;

    float tone = 0.8 * (k3 - 0.5) - 0.05 + 0.20 * sect + 0.05 * held * climb + 0.42 * open_ + 0.010 * mt;
    for (int i = 0; i < DS_INKS; i++) {
        float x = float(i) / float(DS_INKS);
        float t = tone + 0.14 * sin(DS_TAU * x) + 0.42 * smoothstep(0.32, 0.46, x) * smoothstep(0.84, 0.70, x);
        vec3 c = 0.5 + 0.5 * cos(DS_TAU * (vec3(0.0, 0.32, 0.63) + t));
        gInk[i] = neonPal(mix(c, c * c * 1.35, 0.7), t);
    }

    float swell = 2.0 * k0 * (bass - 0.42);
    gSix = clamp(smoothstep(0.0, 1.0, open_) + 0.35 * neonForm() * (1.0 - open_), 0.0, 1.0);
    gWrithe = 0.02 + 0.30 * k2 * k2 + 0.20 * neonFlow() + 0.03 * neonChaos() * sin(5.0 * gTime);
    gSwell = 0.10 * k0 * (0.3 + bass) + 0.06 * k2;
    gWide = (0.29 + 0.22 * k0) * (1.0 + 0.22 * swell) * (1.0 + 0.5 * uFrontLayer) * (1.0 + 0.8 * gSix);
    gGap = clamp(0.05 + 0.42 * k4 + 0.18 * k0 * snare + 0.15 * uSpawn + 0.15 * uFractal, 0.0, 0.62);

    gGap *= 1.0 - 0.30 * open_;

    // On the road: just over it, looking where it goes.
    float s = mod(3.0 * bt + 1.5 * mt + 6.0 * open_ + 1.2 * uCamDolly, DS_LEN);
    vec3 p0, w0, p1, w1, p2, w2;
    ride(s, p0, w0);
    ride(s + 1.2, p1, w1);
    ride(s + 6.5 - 0.5 * min(climb, 4.0) * held, p2, w2);
    vec3 dir = normalize(p1 - p0);
    vec3 nor = normalize(cross(dir, w0));
    float high = mix(0.46 + 0.22 * sin(0.45 * bt + 0.7), 0.56 - 0.05 * min(climb, 5.0), held) * exp2(2.4 * (k5 - 0.5));
    float aside = 0.24 * sin(0.38 * bt);
    vec3 ro = p0 + nor * high + w0 * aside;
    vec3 fw = normalize(p2 + 0.35 * high * normalize(cross(normalize(p2 - p0), w2)) - ro);
    vec3 upw = nor;
    // It leans the way the road turns, with a little weight.
    float bend = dot(normalize(p2 - p0) - dir, w0);
    float lean = clamp(1.1 * bend, -0.7, 0.7) * mix(1.0, 1.3, held);
    // Off the road: over the flower, round it, and down.
    float round_ = 0.35 * gTime + 0.6;
    vec3 off = vec3(1.5 * cos(round_), 2.7 + 0.4 * sin(0.6 * gTime), 1.5 * sin(round_)) * exp2(1.1 * (k5 - 0.5));
    vec3 offw = normalize(vec3(0.0, -0.25, 0.0) - off + 0.35 * vec3(-sin(round_), 0.0, cos(round_)));
    float fall = smoothstep(0.05, 1.0, open_);
    ro = mix(ro, off, fall);
    fw = normalize(mix(fw, offw, fall));
    upw = normalize(mix(upw, vec3(-cos(round_ + 0.5), 0.35, -sin(round_ + 0.5)), fall));
    vec3 rt = normalize(cross(upw, fw));
    vec3 up = cross(fw, rt);
    lean *= 1.0 - fall;
    vec2 roll = vec2(cos(lean), sin(lean));
    float narrow = clamp(uSceneView.x, 0.42, 1.0);
    float focal = uCamFocal * mix(0.62 - 0.03 * min(climb, 4.0) * held, 0.60, fall) * mix(0.85, 1.0, narrow);
    vec3 rd = normalize(mat3(rt * roll.x + up * roll.y, up * roll.x - rt * roll.y, fw) * (uCamBasis * vec3(uv, focal)));
    float px = 1.5 / (uResolution.y * max(focal, 0.2));

    // Every plank of the road in turn; the three nearest that this ray strikes are kept.
    Seen a = Seen(1e3, 0.0, 0.0, 0.0, vec3(0.0), vec3(0.0)), b = a, c = a;
    float turn_ = DS_TAU * 0.5 + gSix * DS_TAU / 12.0;
    vec2 cs = vec2(cos(turn_), sin(turn_));
    float grow_ = mix(1.0, 1.45, gSix);
    vec3 ro2 = vec3(cs.x * ro.x - cs.y * ro.z, ro.y, cs.y * ro.x + cs.x * ro.z) / grow_;
    vec3 rd2 = vec3(cs.x * rd.x - cs.y * rd.z, rd.y, cs.y * rd.x + cs.x * rd.z);
    int copies = uSteps < 56.0 ? 1 : 2;
    vec3 A, B, C, wa;
    post(-1, A, wa);
    post(0, B, wa);
    post(1, C, wa);
    // The four waves that writhe the road, turned on by one step a post instead of asked for afresh.
    const vec4 FREQ = vec4(7.0, 5.0, 6.0, 9.0);
    vec4 at0 = FREQ * (DS_TAU * 2.0 / float(DS_N)) + vec4(gTime, 1.5707963 - 0.8 * gTime, 0.6 * gTime + 2.0, -2.0 * gTime);
    vec4 sn = sin(at0), cn = cos(at0), sd_ = sin(FREQ * DS_TAU / float(DS_N)), cd_ = cos(FREQ * DS_TAU / float(DS_N));
    float wide2 = gWide * gWide * 1.15;
    for (int i = 0; i < DS_N; i++) {
        int i2 = (i + 2) % DS_N;
        vec3 D = mix(ROAD[i2], ROAD6[i2], gSix) + gWrithe * sn.xyz;
        D.y += gSwell * sn.w;
        vec4 keep = sn * cd_ + cn * sd_;
        cn = cn * cd_ - sn * sd_; sn = keep;
        vec3 seg = C - B, mid = 0.5 * (B + C);
        float reach = 0.36 * dot(seg, seg) + wide2;
        for (int k = 0; k < copies; k++) {
            vec3 O = k == 0 ? ro : ro2, R = k == 0 ? rd : rd2;
            vec3 m = mid - O;
            float along = dot(m, R);
            if (along < -1.0 || dot(m, m) - along * along > reach) continue;
            int i1 = (i + 1) % DS_N;
            vec3 Tb = normalize(C - A), Tc = normalize(D - B);
            vec3 Wb = normalize(mix(SIDE[i], SIDE6[i], gSix) + 1e-4), Wc = normalize(mix(SIDE[i1], SIDE6[i1], gSix) + 1e-4);
            vec3 pn = cross(seg, Wb + Wc);
            float len = length(seg);
            // First the flat plank, then twice the curved one it stands for: neighbours meet without a seam.
            float t = dot(m, pn) / (dot(R, pn) + 1e-7), f = 0.0, x = 0.0;
            vec3 sd, tn;
            for (int j = 0; j < 4; j++) {
                vec3 h = O + R * t;
                float e0 = dot(h - B, Tb), e1 = dot(C - h, Tc);
                f = clamp(e0 / max(e0 + e1, 0.2 * len), -0.3, 1.3);
                sd = mix(Wb, Wc, f); tn = mix(Tb, Tc, f);
                float g = 1.0 - f;
                vec3 P = B * (1.0 + 2.0 * f) * g * g + C * f * f * (3.0 - 2.0 * f) + len * f * g * (Tb * g - Tc * f);
                vec3 q = cross(tn, sd);
                if (j == 3) { x = abs(dot(h - P, q)) > 0.03 * length(q) ? 9.0 : dot(h - P, sd) / (dot(sd, sd) * gWide); break; }
                t = dot(P - O, q) / (dot(R, q) + 1e-6);
            }
            if (t < 0.03 || f < 0.0 || f >= 1.0 || abs(x) > 1.0) continue;
            if (k == 1) t *= grow_;
            if (t >= c.t) continue;
            float q = (float(i) + f) * DS_LEN / float(DS_N);
            if (lanes(x, q, clamp(1.2 + 0.6 * gSix - 0.2 * t, 0.0, 1.0)).x < 0.0) continue;
            Seen z = Seen(t, q, x, float(k), normalize(cross(tn, sd)), sd);
            if (k == 1) {
                z.n = vec3(cs.x * z.n.x + cs.y * z.n.z, z.n.y, -cs.y * z.n.x + cs.x * z.n.z);
                z.side = vec3(cs.x * z.side.x + cs.y * z.side.z, z.side.y, -cs.y * z.side.x + cs.x * z.side.z);
            }
            if (t < a.t) { c = b; b = a; a = z; }
            else if (t < b.t) { c = b; b = z; }
            else c = z;
        }
        A = B; B = C; C = D;
    }

    vec3 back = sky(rd, px);
    vec3 air = ink(0.55) * 0.05;
    vec3 col = vec3(0.0);
    float see = 1.0;
    vec3 hides = vec3(0.0);
    vec3 key = normalize(vec3(0.4, 0.8, -0.3));
    float pulse = 30.0 * (1.0 - kick), pulseOn = 2.0 * k0 * smoothstep(0.02, 0.3, kick);
    float want = min(2.0 * k1, 1.0);
    for (int i = 0; i < 3; i++) {
        Seen z = a;
        if (i == 1) z = b;
        if (i == 2) z = c;
        if (z.t > 900.0 || see < 0.03) break;
        vec4 L = lanes(z.across, z.along, clamp(1.2 + 0.6 * gSix - 0.2 * z.t, 0.0, 1.0));
        vec3 n = dot(z.n, rd) > 0.0 ? -z.n : z.n;
        // Every lane is a little rounded, like a strap.
        n = normalize(n + 0.75 * L.y * L.y * L.y * normalize(z.side));
        float ndv = clamp(-dot(n, rd), 0.0, 1.0);
        float foot = px * z.t / gWide / max(ndv, 0.12);
        float ahead = mod(z.along - s + 0.5 * DS_LEN, DS_LEN) - 0.5 * DS_LEN;
        float run = z.copy < 0.5 ? pulseOn * exp(-0.10 * (ahead - pulse) * (ahead - pulse)) : pulseOn * 0.4 * exp(-0.4 * (z.t - 0.2 * pulse) * (z.t - 0.2 * pulse));
        float note = sndChroma(mod(L.w * 5.0 + 3.0 * z.copy, 12.0));
        note = note * note * live;
        float hue = 0.04 + 0.055 * L.w + 0.18 * z.copy + 0.05 * sin(DS_TAU * z.along / DS_LEN * 3.0);
        // Scales: a lozenge in every step of the lane, lozenges in it, moving on with the music.
        float walk = z.along * 1.0 - 1.6 * mt * 0.5;
        float rows = gNom > 0.12 ? 2.0 : 3.0;
        float fine = foot * 2.2 * rows;
        vec2 u = vec2(abs(fract(walk * rows) - 0.5) * 2.0, abs(L.y));
        float loz = u.x + u.y;
        float inn = loz < 1.0 ? 1.0 - loz : loz - 1.0;          // the lozenge, and the four halves round it
        float lv = log2(max(inn, 0.01)) * 1.3 + 0.3 * gTime;
        float seen = smoothstep(0.9, 0.15, fine);
        float nest = smoothstep(0.55, 0.9, abs(fract(lv) - 0.5) * 2.0) * smoothstep(0.35, 0.08, fine / max(inn, 0.05) * 0.5);
        float edge = line(abs(loz - 1.0), 0.07, fine) * seen;
        vec3 look = reflect(rd, n);
        float lit = 0.35 + 0.65 * max(dot(n, key), 0.0);
        float tile = loz < 1.0 ? 1.0 : 0.35;
        vec3 e = ink(hue + (loz < 1.0 ? 0.0 : 0.06)) * (0.10 + 0.34 * lit * mix(0.6, tile, seen) + 0.9 * note + 0.8 * run);
        e += ink(hue + 0.46) * (edge * (0.40 + 0.6 * k1) + nest * (0.10 + 0.95 * k1)) * want * (0.6 + 0.6 * note);
        e += ink(hue + 0.28 + 0.2 * look.y) * pow(max(0.5 + 0.5 * dot(look, key), 0.0), 6.0) * 0.45;
        e += ink(hue + 0.2) * pow(1.0 - ndv, 4.0) * 0.35;
        float kerb = smoothstep(0.030 + 1.2 * foot, 0.022 - 0.01 * min(foot * 50.0, 1.0), L.x) * smoothstep(1.0, 0.2, foot * 4.0);
        e = mix(e, mix(ink(hue + 0.10), vec3(1.0, 0.94, 0.82), 0.25) * (0.66 + 0.8 * hat + 1.2 * run), kerb);
        float fog = exp(-0.030 * z.t * z.t * (1.0 - 0.6 * fall));
        e = mix(air, e, fog);
        float cover = smoothstep(0.0, 0.006 + foot, L.x) * 0.95 * smoothstep(0.04, 0.14, z.t);
        col += see * cover * e;
        see *= 1.0 - cover;
        hides[i] = cover;
    }
    col += see * back;
    // A small sun stands in the eye of every wing: two of them, or six.
    for (int i = 0; i < 6; i++) {
        float an = DS_TAU * float(i) / 6.0;
        float on = i % 3 == 0 ? 1.0 : gSix;
        if (on < 0.02) continue;
        float an2 = mix(0.785 + an, 0.262 + an, gSix);
        vec3 q = vec3(1.20 * cos(an2), 0.20, 1.20 * sin(an2)) * mix(1.0, 1.15, gSix) - ro;
        float al = dot(q, rd);
        if (al < 0.0) continue;
        float d2 = max(dot(q, q) - al * al, 0.0);
        float shown = (1.0 - hides.x * step(a.t, al)) * (1.0 - hides.y * step(b.t, al)) * (1.0 - hides.z * step(c.t, al));
        col += mix(ink(0.12), vec3(1.0, 0.9, 0.75), 0.35) * on * shown * (0.0040 / (d2 + 0.006) + 0.05 * exp(-6.0 * d2)) * (0.7 + 0.8 * bass);
    }
    col *= 1.0 - 0.15 * smoothstep(0.8, 2.0, length(uv));
    col = max(col, 0.0);
    col /= 1.0 + 0.40 * max(col.r, max(col.g, col.b));
    fragColor = vec4(neonFinish(col, 1.6 * neonGlow()), 1.0);
}

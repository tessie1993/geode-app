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
//#include lib_rig

// Supershape: one jewelled body that is now a star, now a shell, now an urchin, now a cube, with a smaller one on every spine.
//
// Fractal family: Johan Gielis' superformula, taken round a ball. A few numbers say what a body is: how many spines go round it,
// how sharp they are, and how full it is between them; glide the numbers and the bodies pass into one another (outline()). Each
// spine bears another body at its tip, further on in the same change, and each of that one's spines another (body()).
//
// The hall it hangs in is the same body turned inside out, far off and dim. On the drop all of space is turned inside out, as a
// ball can be turned on itself in four dimensions: what was within the body is now outside, and we hang in that hall ourselves, its rosettes meshing round us like wheels, in the middle of each the next one.
//
// Music: the bass swells the bodies between their spines; the kick is a ring of light from the heart out to the tips; the snare
// makes the spines shoot out; the mids turn the small ones on their tips; hats glitter at the points; bodies that bear the
// sounding note light up; each bar of the build brings the numbers one stage on.
//
// Round it stand thin spikes, each as tall as its own band is loud; contour lines climb the shell with the mids; the snare cuts
// the picture in slabs that slide and come back; hats throw sparks.
//
// Morph sharpens the spines, Warp leans space over, Turbulence rocks the spines, Spawn makes the small ones larger, Fractal
// deepens the ribs, Front layer brings us nearer, Back layer is the light of the hall behind.
// The knobs: 0 PULSE how strongly the drums and bass work the body; 1 TEXTURE the ribs and pores of the shell; 2 FLOW the
// speed; 3 TONE the hues; 4 BUILD which body it is; 5 SPACE from near before us to far off, small in its hall.
//
// Cost: one march, three bodies a step, the smaller only where they can be near; a miss goes on for some steps more in the hall. Own code; the formula is Gielis' of 2003.

#define SU_TAU 6.2831853
#define SU_INKS 12
#define SU_STEPS 46
#define SU_FAR 16          // steps in the hall behind
#define SU_LEVELS 3

vec3 gInk[SU_INKS + 1];
vec4 gNum[SU_LEVELS];      // spines round, spines up, sharpness (as a power), fullness
float gLean[SU_LEVELS];    // whether a spine or a valley lies on the girdle
vec4 gSpin[SU_LEVELS];     // cosine and sine of the turn on the tip, and the rocking
float gSize, gPore, gRock, gPx, gRoom, gTurnC, gTurnS, gFoot, gReach, gRough;  // gRough: 1 on the way, where a ball will do for a body; 0 for the looks at the surface
int gDeep;                 // how many generations are looked at
vec3 gAxis;

// what the field last found: which generation, how far up a spine, the relief, which spine, how far from the heart
float gGen, gUp, gGrain, gWhich, gFar;

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0), c = max(1.0 - abs(x - 8.0 - k), 0.0);
    a.x += max(x - 11.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}

/** The superformula at angle a, 1 at the spines, less between them; and how steeply it goes there. */
vec2 outline(float a, float m, float n, float full) {
    // From the square of the cosine, so that there is one cosine in it, and both powers at once.
    float cc = 0.5 + 0.49999 * cos(0.5 * m * a), ss = 1.0 - cc;
    vec2 both = exp2(0.5 * n * log2(vec2(cc, ss)));
    float all = both.x + both.y, t = sqrt(ss / cc);
    return vec2(exp2(-(log2(all) + 0.5 * n - 1.0) / full), 0.25 * m * n / full * (both.x * t - both.y / t) / all);
}

/** The angle of (x, y) without its sign, 0 to half a turn, by a short series; y is not below 0. */
float angle(float y, float x) {
    float ax = abs(x), a = min(ax, y) / max(max(ax, y), 1.0e-6), s = a * a;
    float r = ((-0.0464965 * s + 0.1593142) * s - 0.3276228) * s * a + a;
    r = y > ax ? 1.5707963 - r : r;
    return x < 0.0 ? 3.1415927 - r : r;
}

/** How far to the bodies, from a place in their own space. */
float body(vec3 p) {
    float d = 1.0e3, size = 1.0, which = 0.0;
    gFar = length(p);
    // All of it keeps within this much of the heart.
    if (gRough > 0.5 && gFar > gReach + 0.12) return gFar - gReach;
    for (int i = 0; i < SU_LEVELS; i++) {
        vec4 num = i == 0 ? gNum[0] : (i == 1 ? gNum[1] : gNum[2]), spin = i == 0 ? gSpin[0] : gSpin[1];
        float lean0 = i == 0 ? gLean[0] : (i == 1 ? gLean[1] : gLean[2]);
        float rho = length(p.xy) + 1.0e-5, th = angle(abs(p.y), p.x);
        vec2 one = outline(th, num.x, num.z, num.w);
        float flat_ = rho / one.x, ph = angle(abs(p.z), flat_), q = length(vec2(flat_, p.z));
        float e, up = 0.0, relief = 0.0, off = length(p) - 1.06;
        if (gRough > 0.5 && off > 0.22) {
            e = off * size;                                       // clear of this body: its ball is all one need know
        } else {
            vec2 two = outline(ph + lean0 * SU_TAU * 0.5 / num.y, num.y, num.z, num.w);
            float co = flat_ / max(q, 1.0e-4), lean2 = two.y * two.x / max(q, 0.2);
            float steep = sqrt((co * co / (one.x * one.x)) * (1.0 + one.y * one.y) + 1.0 - co * co) * sqrt(1.0 + lean2 * lean2);
            up = one.x * two.x;
            e = q - two.x;
            if (gRough < 0.5 || e < 0.10 * steep) {
                // Round cells with sharp creases between them, and on every cell a finer net of the same, that follow the spines.
                float px = 1.5 * num.x * th, py = 2.0 * num.y * ph, net = smoothstep(1.0, 3.0, size / gFoot * 0.02);
                float grain = abs(sin(px)) + abs(sin(py)) + abs(sin(px + py)) - 1.35;
                float rib = net > 0.0 ? abs(sin(4.0 * px + py)) + abs(sin(4.0 * py - px)) - 1.2 : 0.0;
                relief = (0.80 * grain + 0.45 * rib * net) * smoothstep(0.02, 0.2, co) * gPore;
            }
            e = (e - 0.030 * relief) / steep * size;
        }
        // Grown together at the foot.
        float k = 0.10 * size, h = max(k - abs(e - d), 0.0) / k;
        if (e < d) { gGen = float(i); gUp = up; gGrain = relief; gWhich = which; }
        d = min(e, d) - h * h * k * 0.25;
        if (i >= gDeep - 1) break;
        // To the nearest spine: its angle round, its angle up, and we stand at its tip looking out along it.
        float k1 = floor(th * num.x / SU_TAU), th1 = (k1 + 0.5) * SU_TAU / num.x;
        float lean = 0.5 - 0.5 * lean0;
        float k2 = max(floor(ph * num.y / SU_TAU + 0.5 - lean), 0.0), ph1 = (k2 + lean) * SU_TAU / num.y;
        th1 *= p.y < 0.0 ? -1.0 : 1.0;
        ph1 = min(ph1, 1.5707963) * (p.z < 0.0 ? -1.0 : 1.0);
        which += 3.0 * k1 + 5.0 * k2 + 1.0;
        vec2 ct = vec2(cos(th1), sin(th1)), cp = vec2(cos(ph1), sin(ph1));
        vec3 a = vec3(p.x * ct.x + p.y * ct.y, p.y * ct.x - p.x * ct.y, p.z);
        a = vec3(a.x * cp.x + a.z * cp.y, a.y, a.z * cp.x - a.x * cp.y);
        if (gRock > 0.0) a.yz += gRock * a.x * sin(spin.zw + vec2(2.0, 1.0) * which) * 0.12;
        // No larger than there is room for between its neighbours; at the pole itself there is one alone.
        float s = max(min(gSize * (0.55 + 0.45 * cp.x), 4.2 * cp.x / num.x), 0.5 * gSize * smoothstep(0.14, 0.0, cp.x));
        a.x -= 0.90 + 0.35 * s;
        p = vec3(a.y, a.z, a.x) / s;
        p.xy = vec2(p.x * spin.x - p.y * spin.y, p.y * spin.x + p.x * spin.y);
        size *= s;
        // The whole small body keeps within so much of itself; farther off it cannot be the nearest.
        float clear_ = length(p) - (i + 2 >= gDeep ? 1.15 : gReach);
        if (clear_ * size > max(d, 0.03 * size)) break;
        // And while we are well clear of it, its ball will do.
        if (gRough > 0.5 && clear_ > 0.30) { d = min(d, clear_ * size); break; }
    }
    return d;
}

/** Space turned on itself along an axis: laid on the ball in four dimensions, turned there, and laid back. */
vec3 turned(vec3 p, out float scale) {
    float pp = dot(p, p), x = dot(p, gAxis);
    float l = 2.0 / (1.0 + pp), w = 1.0 - l;                       // the fourth place on the ball
    float a = l * x, a2 = a * gTurnC - w * gTurnS, w2 = a * gTurnS + w * gTurnC;
    float back = 1.0 / max(1.0 - w2, 1.0e-3);
    scale = l * back;
    return (l * p + (a2 - a) * gAxis) * back;
}

void main() {
    vec2 uv = growBirths2(view());
    float awake = 1.0 - neonQuiet();
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    float pulse = 2.0 * k0;
    float kick = clamp(neonKick(), 0.0, 1.0) * awake;
    float snare = clamp(sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)), 0.0, 1.0) * awake;
    float bass = clamp(sndLevel(SND_BASS_ATT) - 0.4, -0.3, 0.9) * awake;
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.3) * awake;
    float hats = clamp(neonSparkle() + 0.3 * sndLevel(SND_TREBLE_ATT) - 0.15, 0.0, 1.0) * awake;
    float ringAt = 1.9 * (1.0 - sqrt(kick)), ringOn = smoothstep(0.0, 0.12, kick) * pulse;
    float into = clamp(SND_BAR_PHASE, 0.0, 1.0);
    into = mix(into, smoothstep(0.0, 1.0, into), 0.4);
    float bars = SND_BAR_COUNT + into;
    float climb = SND_CLIMB, sect = SND_SECTION_GLIDE;
    float drop = smoothstep(0.0, 0.8, SND_IN_DROP);
    vec3 clock = uSoundTimeSped * (0.4 + 1.2 * k2);

    vec3 own[SU_INKS] = vec3[SU_INKS](
        vec3(1.00, 0.56, 0.16), vec3(1.00, 0.32, 0.24), vec3(1.00, 0.14, 0.44), vec3(0.90, 0.08, 0.68),
        vec3(0.60, 0.12, 0.96), vec3(0.30, 0.18, 1.00), vec3(0.08, 0.38, 1.00), vec3(0.00, 0.66, 0.94),
        vec3(0.00, 0.80, 0.74), vec3(0.06, 0.84, 0.50), vec3(0.96, 0.58, 0.34), vec3(1.00, 0.44, 0.34));
    float tone = 0.9 * (k3 - 0.5) + 0.03 * bars + 0.08 * sect + 0.06 * SND_CHORD_HUE + 0.50 - 0.42 * drop;
    for (int i = 0; i < SU_INKS; i++) {
        float t = float(i) / float(SU_INKS) + tone, x = fract(t) * float(SU_INKS);
        int j = int(x);
        gInk[i] = neonPal(mix(own[j % SU_INKS], own[(j + 1) % SU_INKS], x - float(j)), t);
    }
    gInk[SU_INKS] = gInk[0];

    // The numbers of each generation: star, shell, urchin, cube, and round again, each generation a stage on.
    float stage = 0.36 * bars * (0.5 + k2) + sect + 3.0 * (k4 - 0.5);
    for (int i = 0; i < SU_LEVELS; i++) {
        float a = SU_TAU * 0.25 * (stage + 1.35 * float(i)), turn = 0.9 * sin(0.45 * bars + 2.0 * float(i)) + 0.5 * mids * pulse * sin(0.7 * clock.y);
        vec4 is = max(vec4(cos(a), sin(a), -cos(a), -sin(a)), 0.0);
        is *= is;
        // The great body has more spines, and is never so full that it lies bare; the cube proper is for the small ones.
        float great = i == 0 ? 1.0 : i == 1 ? 0.6 : 0.0, cube = is.w * (1.0 - great);
        float round_ = dot(is, vec4(6.0, 7.0, 10.0, mix(4.0, 9.0, great))), upward = dot(is, vec4(4.0, 6.0, 8.0, mix(4.0, 7.0, great)));
        float sharp = dot(is, vec4(4.2, 3.2, 5.0, mix(7.0, 4.0, great))) + 1.5 * neonForm() + 0.8 * snare * pulse;
        float full = dot(is, vec4(1.9, 1.7, 2.6, mix(7.0, 2.2, great))) * (1.0 + 0.55 * bass * pulse) / (1.0 + 0.10 * climb * (1.0 - is.w));
        // On the drop as many as there is room for, so that the rosettes mesh, with one more in the middle of each.
        vec4 hall = i == 0 ? vec4(10.0, 8.0, 4.0, 2.3) : i == 1 ? vec4(8.0, 4.0, 3.8, 2.2) : vec4(8.0, 4.0, 4.2, 2.2);
        hall += (k4 - 0.5) * (i == 0 ? (k4 < 0.5 ? vec4(5.0, 3.0, 1.0, 0.0) : vec4(6.0, 4.0, 2.0, 1.2)) : i == 1 ? (k4 < 0.5 ? vec4(6.0, 0.0, -2.4, -0.8) : vec4(8.0, 3.0, 4.0, -1.4)) : (k4 < 0.5 ? vec4(6.0, 0.0, -2.0, 1.2) : vec4(-6.0, 0.0, 4.0, 5.0)));
        hall = max(hall, vec4(3.0, 2.0, 2.0, 1.4));
        gNum[i] = mix(vec4(round_, upward, sharp, full), hall + vec4(0.0, 0.0, 0.8 * snare * pulse, 0.7 * bass * pulse), drop);
        gLean[i] = mix(1.0 - cube, 1.0, drop);
        gSpin[i] = vec4(cos(turn), sin(turn), 1.3 * clock.y + float(i), 1.7 * clock.y + 2.0 * float(i));
    }
    gSize = 0.42 + 0.10 * uSpawn;
    gReach = 0.95 + 1.55 * gSize;
    gPore = 0.1 + 1.8 * k1 + uFractal;
    gRock = neonChaos();

    // The eye goes round the body; on the drop it hangs in the middle of the hall and looks about.
    float narrow = clamp(uSceneView.x, 0.42, 1.0);
    float focal = uCamFocal * mix(0.70, 1.0, smoothstep(0.42, 1.0, narrow)) * (1.0 + 0.12 * uCamDolly) * mix(1.0, 0.62 * exp2(1.5 * (0.5 - k5)), drop);
    float az = 0.42 * bars + 0.9 * (k2 - 0.5) * bars + 0.4, el = 0.45 * sin(0.37 * bars + 0.5);
    vec3 to = vec3(cos(el) * cos(az), cos(el) * sin(az), sin(el));
    float dist = (2.25 + 0.30 * sin(0.7 * bars) - 0.10 * bass * pulse) * exp2(0.8 * (k5 - 0.5)) * (1.0 - 0.16 * uFrontLayer);
    float inside = (0.30 + 0.14 * sin(0.9 * bars)) * exp2(0.8 * (k5 - 0.5)) * (1.0 - 0.3 * uFrontLayer);
    vec3 ro = to * mix(dist, inside, drop);
    vec3 fw = -to, side = normalize(vec3(-to.y, to.x, 0.0)), up = cross(side, fw);
    // A little past the middle, so that the body is not always in the centre of the frame.
    fw = normalize(fw + (1.0 - drop) * (0.16 * side * sin(0.61 * bars) + 0.12 * up * cos(0.47 * bars)) + drop * (0.75 * side * sin(0.8 * bars) + 0.45 * up * cos(0.63 * bars)));
    side = normalize(cross(fw, up));
    up = cross(side, fw);
    float roll = 0.4 * sin(0.29 * bars);
    vec2 cr = vec2(cos(roll), sin(roll));
    // Other slabs every bar, and none are out while they are picked anew.
    float still_ = smoothstep(0.0, 0.05, SND_BAR_PHASE) * smoothstep(1.0, 0.95, SND_BAR_PHASE);
    uv.x += rigSlab(uv.y, SND_BAR_COUNT, 0.12 * snare * min(pulse, 1.4) * (1.0 - drop) * still_);
    vec3 rd = normalize(mat3(side * cr.x + up * cr.y, up * cr.x - side * cr.y, fw) * (uCamBasis * vec3(uv, focal)));
    gPx = 1.0 / (uResolution.y * focal);
    vec3 eye = rd;
    // Leaning toward the eye, so that the eye stays in the open while space turns.
    gAxis = normalize(to + 0.45 * vec3(cos(0.23 * bars), sin(0.23 * bars), 0.4));
    float turn = 3.1415927 * drop + 0.35 * neonFlow() * sin(0.6 * bars) + 0.10 * bass * pulse * sin(0.8 * bars);
    gTurnC = cos(turn);
    gTurnS = sin(turn);
    gRoom = mix(0.35, 0.10, drop);

    float most = clamp(uSteps * 0.47, 30.0, float(SU_STEPS));
    float t = 0.02, tapped = -1.0, keep = 0.0, gen = 0.0, high = 0.0, grain = 0.0, which = 0.0, heart = 0.0, closest = 1.0e3, taken = 0.0;
    vec3 n = vec3(0.0), from = ro, along = rd;
    float reach = mix(5.5, 5.0, drop);
    bool hall_ = false;
    gDeep = SU_LEVELS;
    gRough = 1.0;
    // One place where the field is read: the march, then four looks for how the surface lies. A look that misses the body goes
    // on into the hall round it, which is the same body turned inside out, slowly turning the other way.
    for (int i = 0; i < SU_STEPS + SU_FAR + 5; i++) {
        vec3 e = vec3(0.0);
        if (tapped >= 0.0) e = vec3(mod(tapped, 2.0), mod(floor(0.5 * tapped), 2.0), mod(tapped + floor(0.5 * tapped), 2.0)) * 2.0 - 1.0;
        vec3 p = from + along * t + e * keep;
        float scale;
        vec3 at = turned(p, scale);
        gFoot = gPx * t * scale;
        float d = body(at) / scale;
        if (tapped >= 0.0) {
            if (tapped < 0.5) { gen = gGen; high = gUp; grain = gGrain; which = gWhich; heart = gFar; }
            n += e * d;
            tapped += 1.0;
            if (tapped > 3.5) break;
            continue;
        }
        d = max(d, (hall_ ? 0.1 : gRoom) - length(p - from));
        float eps = (hall_ ? 2.5 : 1.1) * gPx * t + 0.0004;
        if (!hall_) closest = min(closest, d / (gPx * t + 1.0e-4));
        taken += 1.0;
        bool spent = taken > (hall_ ? float(SU_FAR) : most);
        if (d < eps || (spent && (hall_ || d < 14.0 * eps))) {
            gRough = 0.0;
            keep = max(1.2 * gPx * t, 0.0006);
            tapped = 0.0;
            continue;
        }
        // Longer strides in the open, careful ones by the surface.
        t += d * (hall_ ? 0.95 : mix(0.70, 0.98, smoothstep(0.012, 0.08, d)));
        if (t > reach || spent) {
            if (hall_) break;
            hall_ = true;
            taken = 0.0;
            t = 0.02;
            float c = cos(0.35 * bars), s = -sin(0.35 * bars);
            from = 0.10 * to;
            along = vec3(c * rd.x - s * rd.y, s * rd.x + c * rd.y, rd.z);
            gTurnC = -gTurnC;
            gTurnS = -gTurnS;
            gDeep = 2;
        }
    }

    vec3 deepc = ink(0.60), col = deepc * deepc * 0.10;
    if (tapped >= 0.0) {
        n = unitOr(n, -rd);
        float facing = min(abs(dot(n, rd)), 1.0);
        vec3 lamp = normalize(mix(0.7 * up + 0.5 * side - 0.5 * fw, up * 0.4 - fw, drop * 0.6));
        float lit = max(dot(n, lamp), 0.0), under = max(dot(n, -lamp), 0.0);
        // Each generation has its hue; in the valleys it is deep, toward the spines it is clear, and the tips are light.
        float dome = smoothstep(-1.1, 1.0, grain);
        float tip = smoothstep(0.55, 1.0, high), low = smoothstep(0.05, 0.6, high);
        float hue = 0.55 + mix(0.075, 0.13, drop) * gen + 0.06 * high + 0.05 * dome + 0.05 * dot(n, side);
        vec3 skin = ink(hue), glow = ink(0.05 + 0.05 * gen);
        float note = sndChroma(mod(which, 12.0));
        note *= note * awake;
        float ring = ringOn * exp(-9.0 * (heart - ringAt) * (heart - ringAt));
        float hollow = (0.12 + 0.88 * low) * (0.08 + 0.92 * dome * sqrt(dome)) * mix(0.30, 1.15, smoothstep(0.55, 1.55, heart)) * (gen < 0.5 ? 0.42 : gen < 1.5 ? 0.72 : 1.0);
        vec3 sheen = ink(hue + 0.09 + 0.10 * (1.0 - facing));
        col = skin * skin * (0.16 + 0.95 * lit * lit) * hollow;
        col += sheen * pow(1.0 - facing, 3.0) * 0.45 * hollow;
        col += (0.85 * sheen + 0.15) * pow(max(dot(reflect(rd, n), lamp), 0.0), 60.0) * 0.6 * hollow;
        col += glow * under * 0.25 * hollow;
        // Light within: it shows in the pores, and at the points.
        col += glow * smoothstep(-1.15, -1.75, grain / (0.4 + 0.6 * gPore)) * (0.01 + 0.10 * mids * pulse + 0.9 * ring + 0.5 * note) * (0.4 + 0.6 * low);
        col += glow * tip * tip * (0.25 + 0.75 * dome) * (0.10 + 0.16 * gen + 0.9 * hats * pulse + 0.8 * note + 0.7 * ring);
        // Slices through the body, climbing.
        vec3 on_ = from + along * t;
        float steep = max(sqrt(max(1.0 - n.z * n.z, 0.0)), 0.05);
        float slice = hall_ ? 0.0 : rigContour(on_.z + 0.05 * uSoundTimeSped.y, 13.0, 0.0045 * steep, 1.4 * gPx * t * steep / max(abs(dot(n, along)), 0.15));
        col += (sheen + 0.15) * slice * (0.06 + 0.45 * mids * pulse) * (1.0 - drop);
        float fog = 1.0 - exp(-0.10 * max(t - mix(1.2, 0.3, drop), 0.0) * mix(1.0, 1.6, drop));
        col = mix(col, deepc * deepc * 0.12, fog);
    }
    if (hall_) {
        // The hall is dim and of one hue, so that the body stands before it; a thin glow lies round the body.
        float lum = dot(col, vec3(0.35, 0.45, 0.20));
        col = mix(col, deepc * lum * 1.6, 0.65) * (0.34 + 0.30 * uBackLayer) + deepc * deepc * 0.05;
        col += ink(0.05) * exp(-0.12 * closest) * 0.25 * (1.0 - drop);
    }
    if (drop < 0.98) {
        // On the drop space itself is turned, and what stands in plain space gives way.
        float clear_ = hall_ ? 1.0e3 : t, open_ = 1.0 - drop;
        vec3 rig = rigSpikes(ro, eye, clear_, vec3(0.0), 0.95, 1.5 * open_ * awake * (0.5 + 0.5 * pulse), gPx * 1.4, ink(0.62), ink(0.05) + 0.25);
        rig += rigSparks(ro, eye, clear_, vec3(0.0), 1.15, 1.2, 0.9 * uSoundTimeSped.z, gPx * 1.4, ink(0.05), hats * open_ * (0.5 + 0.5 * pulse));
        col += rig * 0.9;
    }
    col *= mix(1.0, neonGlow(), 0.7);
    float grey = dot(col, vec3(0.3, 0.5, 0.2));
    col = max(mix(vec3(grey), col, 1.28), 0.0);
    col = col / (1.0 + 0.30 * max(col.r, max(col.g, col.b)));
    fragColor = vec4(neonFinish(col, 1.8), 1.0);
}

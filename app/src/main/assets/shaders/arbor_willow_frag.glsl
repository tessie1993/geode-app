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
//#include lib_sdf3
//#include lib_arbor

// Arbor Willow: a tree whose every thread is one line that fills the plane, let down from the crown and wound up again.
//
// Fractal family: space-filling curves, with the corner let go. A veil hangs from the crown of a trunk, bulging and
// parting as it goes, and the wind has it to one side; both are woven of threads, and each thread is Hilbert's curve, four generations deep, laid down the veil.
// The curve's corner may be any angle: at a right angle the thread fills its strip to the last gap, and as the angle
// closes every generation unbends at once until a straight line hangs there. Let go, a thread frays into finer ones that
// run beside it at even distances. The nearest piece of the thread is found by walking down the generations, part by
// part, which also tells how far along the thread it is; light and colour run by that.
//
// All about stands a wall wound with the same thread, ruled with lines of equal distance from it, and dark water
// mirrors the whole.
//
// ---- audio ------------------------------------------------------------------
//
//   kick         a light runs the length of every thread, crown to foot, and on through the wall; rings on the water
//   bass         winds the corners up a little, all generations at once, and swells the veil
//   snare        jerks them
//   mids         the swing of the hanging threads; the treble's clock is how it travels down them
//   chroma       each thread is one of the twelve notes and lights when it sounds
//   hats         dashes of light on their way down; treble the glow between the threads
//   build        pulls the threads straight, bar by bar, raises the crown and takes the eye in among them
//   drop         the crown opens and they wind up again as another curve, Gosper's of seven parts, seen from over the crown
//   section      colours
//
// ---- controls ---------------------------------------------------------------
//
//   PULSE Kick light, TEXTURE Thread, FLOW Braid, TONE Colours, BUILD Winding, SPACE Distance
//
// Twist winds the veils about the trunk, Warp swings them, Turbulence stirs the threads sideways, Morph unbends them.
// Spawn, Fractal, the layers and Life are lib_arbor_field's. Detail is the length of the walk.
//
// Cost: at most 72 steps, each at most two walks of nine parts. No noise. Written from scratch.

#define WI_TAU 6.2831853
#define WI_STEPS 72
#define WI_FAR 12.0
#define WI_INKS 12
#define WI_KIDS 7
#define WI_DEEP 4

vec3 gInk[WI_INKS];
/** Where each part of a curve begins (x, y) and which way it runs (cosine, sine), generation by generation. */
vec4 gPart[WI_DEEP * WI_KIDS];
/** Each generation: its end, its middle. */
vec4 gSpan[WI_DEEP + 1];
float gMiddle;    // how far to one side of its chord the whole curve lies
/** Each part: 1 or -1 for its handedness; the same for the way it is run. */
vec2 gHand[WI_KIDS];
int gKids;
int gDeep;
float gJoin;      // whether the parts are joined by a stitch, and how long it is
float gSmall;     // one part's share of the thread
float gThick;
float gFray;
float gCrown;     // how high it stands
float gHang;      // the hanging veil, open: how much farther out its foot is
float gOpen;      // how far the crown has opened, which it does in the drop
float gBell;      // the hanging veil, closed: how much wider at the foot, or narrower
float gBulge;     // the swellings that run down it
float gBulgeAt;
float gLobe;      // how far every other tress stands out, and how that turns on the way down
float gLobeAt;
float gTress;     // how wide a tress is at its foot, where 0.5 closes the veil
float gFlare;     // how suddenly the trunk opens
float gWide;
float gTurn;
float gWind;      // how far the veils are wound about the trunk, from foot to crown
float gStir;
vec2 gBlow;       // the wind: how far it carries the tresses
vec3 gEye;
float gPix;
float gHue;
float gClock;
float gFloor;
float gSway;
float gSwayAt;
vec2 gRing;
float gGlow;

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0), c = max(1.0 - abs(x - 8.0 - k), 0.0);
    a.x += max(x - 11.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}

mat2 turn(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }
vec2 cmul(vec2 a, vec2 b) { return vec2(a.x * b.x - a.y * b.y, a.x * b.y + a.y * b.x); }

/**
 * Winds the curve: `corner` is 0 for a thread pulled straight and 1 for the finished curve. Hilbert's (four parts, joined
 * by stitches, the first and last left-handed) or Gosper's (seven parts end to end, three of them run backward).
 */
void windUp(bool gosper, float corner) {
    gKids = gosper ? 7 : 4;
    gDeep = gosper ? 2 : 4;
    gJoin = gosper ? 0.0 : 1.0;
    gSmall = 1.0 / float(gKids);
    float a = corner * (gosper ? 1.0471976 : 1.5707963);
    vec2 end = gosper ? vec2(1.0, 0.0) : vec2(0.0);
    vec2 mid0 = 0.5 * end;
    gSpan[0] = vec4(end, mid0);
    for (int n = 0; n < gDeep; n++) {
        vec2 at = vec2(0.0);
        vec2 mid = vec2(0.0);
        for (int c = 0; c < gKids; c++) {
            float h;
            vec2 hand = vec2(1.0);
            if (gosper) {
                // A - B - - B + A + + A A + B -
                h = c == 0 ? 0.0 : c == 1 ? -1.0 : c == 2 ? -3.0 : c == 3 ? -2.0 : c == 4 ? 0.0 : c == 5 ? 0.0 : 1.0;
                hand.y = c == 1 || c == 2 || c == 6 ? -1.0 : 1.0;
            } else {
                // + B F - A F A - F B +
                h = c == 0 ? 1.0 : c == 3 ? -1.0 : 0.0;
                hand.x = c == 0 || c == 3 ? -1.0 : 1.0;
                if (c == 3) at += vec2(cos(a), -sin(a));
            }
            vec2 d = vec2(cos(h * a), sin(h * a));
            vec2 e = cmul(vec2(end.x, end.y * hand.x), d);
            vec2 from = hand.y < 0.0 ? at + e : at;
            vec2 dir = d * hand.y;
            gPart[n * WI_KIDS + c] = vec4(from, dir);
            gHand[c] = hand;
            mid += (from + cmul(vec2(mid0.x, mid0.y * hand.x), dir)) * gSmall;
            at += e;
            if (!gosper) {
                if (c == 0) at += d;
                if (c == 1) at += vec2(1.0, 0.0);
            }
        }
        end = at;
        mid0 = mid;
        gSpan[n + 1] = vec4(end, mid);
    }
    gMiddle = (mid0.y * end.x - mid0.x * end.y) / max(dot(end, end), 1.0e-6);
}

float seg(vec2 p, vec2 a, vec2 b) {
    vec2 q = p - a, d = b - a;
    return length(q - d * clamp(dot(q, d) / max(dot(d, d), 1.0e-6), 0.0, 1.0));
}

/** The thread run from (0, 0) to (1, 0): how far p is from it, and how far along the thread that is. */
vec2 thread(vec2 p) {
    vec2 e = gSpan[gDeep].xy;
    float len = max(length(e), 1.0e-3);
    vec2 q = cmul(p, e);
    float best = 1.0e3, along = 0.0;
    float from = 0.0, share = 1.0, way = 1.0;
    int n = gDeep;
    vec2 other = vec2(0.0);
    vec4 otherAt = vec4(0.0);
    float otherIn = 1.0e3;
    for (int w = 0; w < 2 * WI_DEEP + 1; w++) {
        if (n == 0) {
            // A single stitch, or for the seven a single step.
            float d = seg(q, vec2(0.0), gSpan[0].xy);
            if (d < best) { best = d; along = from; }
        }
        if (n == 0) {
            if (otherIn >= best) break;
            otherIn = 2.0e3;
            q = other;
            from = otherAt.x;
            share = otherAt.y;
            way = otherAt.z;
            n = int(otherAt.w);
            if (n == 0) continue;
        }
        n--;
        vec4 s = gSpan[n];
        float d1 = 1.0e3, d2 = 1.0e3;
        int c1 = 0, c2 = 0;
        vec2 q1 = q, q2 = q;
        vec2 was = vec2(0.0);
        for (int c = 0; c < gKids; c++) {
            vec4 k = gPart[n * WI_KIDS + c];
            vec2 hand = gHand[c];
            vec2 r = q - k.xy;
            r = vec2(dot(r, k.zw), (r.y * k.z - r.x * k.w) * hand.x);
            float d = length(r - s.zw);
            if (d < d1) { d2 = d1; c2 = c1; q2 = q1; d1 = d; c1 = c; q1 = r; }
            else if (d < d2) { d2 = d; c2 = c; q2 = r; }
            // The stitch from the last part to this one.
            vec2 end = k.xy + cmul(vec2(s.x, s.y * hand.x), k.zw);
            if (gJoin > 0.5 && c > 0) {
                float l = seg(q, was, k.xy);
                if (l < best) { best = l; along = from + way * share * float(c) * gSmall; }
            }
            was = end;
        }
        share *= gSmall;
        vec2 h2 = gHand[c2];
        vec2 h1 = gHand[c1];
        if (d2 < otherIn && otherIn < 1.5e3) {
            otherIn = d2;
            other = q2;
            otherAt = vec4(from + way * share * (float(c2) + (h2.y < 0.0 ? 1.0 : 0.0)), share, way * h2.y, float(n));
        }
        from += way * share * (float(c1) + (h1.y < 0.0 ? 1.0 : 0.0));
        way *= h1.y;
        q = q1;
    }
    return vec2(best / len, along);
}

/**
 * How far out veil i stands at height v (0 its foot, 1 the crown) on the side a. The inner one is the trunk; the outer
 * springs from its top as a dome and hangs, wide or gathered at the foot, with bulges running down it, each second tress before the others.
 * In the drop it opens out to the crown's rim and the trunk with it.
 */
float profile(int i, float v, float a) {
    float x = 1.0 - v;
    if (i == 1) return gWide * (0.17 + mix(0.55, 0.83, gOpen) * pow(max(v, 0.0), gFlare));
    float s = max(2.5 * v - 1.5, 0.0);
    float r = sqrt(1.0 - 0.74 * s * s) * (1.0 + gBell * x * x + gBulge * x * sin(gBulgeAt - 6.0 * x));
    // Every other tress hangs farther out.
    r *= 1.0 + gLobe * smoothstep(0.0, 0.7, x) * (sin(3.0 * (a + gTurn + gWind * (0.5 - v)) + gLobeAt * x) + 0.7 * sin(2.0 * a + gLobeAt));
    float top = smoothstep(0.80, 1.0, v);
    return mix(gWide * r, gWide + gHang * x * x - 0.10 * gWide * top * top, gOpen);
}

ArborHit arborMap(vec3 p) {
    ArborHit h = arbHit(1.0e3);
    for (int i = min(int(uLife), 0); i < 2; i++) {
        float many = i == 0 ? 6.0 : 4.0;
        // The wind has the tresses all to one side, the more the lower; the trunk leans against it.
        float down = clamp(1.0 - p.y / gCrown, 0.0, 1.0);
        vec2 q = p.xz - gBlow * (i == 0 ? down * (1.6 - 0.6 * down) : -1.3 * down * (1.0 - down));
        float r0 = length(q);
        float a0 = atan(q.y, q.x);
        float v = p.y / gCrown;
        // No two boughs are equally high.
        v -= (1.0 - 0.6 * gOpen) * (0.035 * sin(3.0 * (a0 + gTurn) + gLobeAt) + 0.045 * sin(7.0 * a0 - 1.3 * gLobeAt) + 0.05 * sin(a0 + 0.5 * gLobeAt)) * smoothstep(0.25, 1.0, v);
        // A slow swing that runs down the threads, the foot after the crown.
        float loose = i == 0 ? clamp(1.0 - v, 0.0, 1.1) : 0.3 * clamp(v * (1.0 - v) * 4.0, 0.0, 1.0);
        float swing = gSway * loose * sin(gSwayAt - 2.4 * (1.0 - v) + 2.0 * a0);
        float vc = clamp(v, 0.0, 1.0);
        float r = profile(i, vc, a0);
        // How it slants there, up and round.
        float lean = (profile(i, vc - 0.02, a0) - r) / (0.02 * gCrown);
        float turned = i == 0 ? (profile(i, vc, a0 + 0.04) - r) / (0.04 * max(r, 0.2)) : 0.0;
        r += swing;
        float f = (r0 - r) / sqrt(1.0 + lean * lean + turned * turned + 1.5 * dot(gBlow, gBlow) / (gCrown * gCrown));
        float d = length(vec2(f, max(max(v - 1.0, -v) * gCrown, 0.0)));
        if (d > h.d) continue;
        if (d > 0.10) { h.d = d - 0.06; h.level = 9.0; continue; }
        float tall = i == 0 ? 2.0 : 3.0;
        float unit = gCrown / tall;
        float wound = r * gWind / gCrown;
        float w = (a0 + (gTurn + gWind * (0.5 - v)) * float(1 - 2 * i) + gStir * sin(3.0 * a0 + 5.0 * v)) * many / WI_TAU;
        float cell = floor(w);
        float u = w - cell - 0.5;
        // Neighbours are each other's mirror image, so they meet.
        if (mod(cell, 2.0) > 0.5) u = -u;
        // Tresses, narrower to the foot, with air between them; the trunk parts into boughs.
        float share = i == 0 ? mix(0.42, gTress, smoothstep(0.0, 0.8, 1.0 - v)) : mix(0.5, 0.33, smoothstep(0.35, 0.95, v));
        share = mix(share, 0.5, gOpen);
        u *= 0.5 / share;
        float wide = r * WI_TAU / many * 2.0 * share;
        // As wide as it is tall where there is room, squeezed where there is not.
        float fit = max(0.92 * unit, 0.0);
        float squeeze = min(wide / fit, 1.0);
        float row = clamp(floor((1.0 - v) * tall), 0.0, tall - 1.0);
        // Each second row is run upward, so that what is on either side of a joint is the same.
        float up = mod(row, 2.0);
        float x = (1.0 - v) * tall - row;
        vec2 t = thread(vec2(mix(x, 1.0 - x, up), u * wide / (unit * squeeze) + gMiddle));
        t.y = mix(t.y, 1.0 - t.y, up);
        float run = ((row + t.y) / tall - 0.3125 * gRing.x) * 9.0;
        float fat = gThick * (1.0 + 0.30 * gRing.y * exp(-run * run)) * (i == 0 ? 1.0 : 0.85) * (0.30 + 0.70 * squeeze);
        float flat_ = t.x * unit * squeeze / sqrt(1.1 + wound * wound);
        // The threads end in points: at a ragged hem below, and at the open crown's rim. Near the eye they part.
        float hem = i == 0 ? (1.0 - gOpen) * max(0.13 + 0.17 * sin(1.7 * cell + 2.0 * gLobeAt), 0.0) : -0.2;
        fat *= smoothstep(hem - 0.01, hem + 0.16, v) * mix(1.0, smoothstep(1.0, 0.86, v), 0.4 + 0.6 * gOpen);
        float near_ = length(p - gEye);
        fat *= smoothstep(0.12, 0.70, near_);
        if (share < 0.499) fat *= smoothstep(0.66, 0.54, abs(u));
        // Let go, a thread frays: finer ones run beside it at even distances, as many as there is room for.
        float gap = 0.105 * (0.4 + 0.6 * squeeze);
        float ply = min(floor(flat_ / gap + 0.5), 4.0);
        if (ply > 0.5) {
            flat_ = abs(flat_ - ply * gap);
            fat *= 0.62 * clamp(5.0 * gFray - ply + 1.0, 0.0, 1.0) - 0.02;
        }
        // Never thinner than the eye can follow.
        if (fat > 0.001) fat = max(fat, 0.55 * gPix * near_);
        float e = length(vec2(flat_, d)) - fat;
        if (e < h.d) {
            h.d = e;
            h.level = float(i);
            h.along = (row + t.y) / tall;
            h.path = mod(cell, many) + 6.0 * float(i);
            h.tip = ply;
        }
    }
    return h;
}

//#include lib_arbor_field

/**
 * The far wall: the same thread at the size of a building, wound across a dark liquid, and every line of equal distance
 * from it drawn, so the whole wall is ruled by it.
 */
vec3 wall(vec3 ro, vec3 d, float px, float loud, float front) {
    // Where the ray meets a round wall about it all.
    const float R = 9.0;
    float a = max(dot(d.xz, d.xz), 1.0e-5);
    float b = dot(ro.xz, d.xz);
    float t = (-b + sqrt(max(b * b - a * (dot(ro.xz, ro.xz) - R * R), 0.0))) / a;
    vec3 p = ro + d * t;
    float high = p.y * 1.0 / (1.0 + 0.06 * abs(p.y));
    vec2 z = vec2(atan(p.z, p.x) * 8.0 / WI_TAU, high / 7.0);
    // One slow swell under it, warp fed by warp.
    vec2 w = 0.7 * vec2(sin(WI_TAU * z.x / 8.0), cos(WI_TAU * z.x / 8.0)) + vec2(0.0, 2.2 * z.y);
    vec2 o = 0.5 * sin(2.1 * w.yx + vec2(0.0, 1.7) + vec2(0.6, -0.5) * gClock);
    o += 0.3 * sin(3.1 * (w + o).yx + vec2(2.0, 0.3) - vec2(0.5, 0.7) * gClock);
    z += 0.07 * o;
    float cell = floor(z.x);
    float u = z.x - cell - 0.5;
    if (mod(cell, 2.0) > 0.5) u = -u;
    float row = floor(z.y + 0.35);
    float up = mod(row, 2.0);
    float x = 1.0 - fract(z.y + 0.35);
    vec2 h = thread(vec2(mix(x, 1.0 - x, up), u * 1.15 + gMiddle));
    float s = mix(h.y, 1.0 - h.y, up);
    float e = px * t / 7.0;
    float v = 0.5 + 0.5 * sin(2.0 * o.x + 1.6 * o.y + 1.3 * w.x);
    float bands = h.x * 26.0 - 0.6 * gClock;
    float rule = abs(fract(bands) - 0.5) * 2.0;
    float line = smoothstep(1.0 - min(60.0 * e, 0.8) - 0.12, 1.0, rule) * smoothstep(0.02, 0.006, e);
    float hue = gHue + 0.42 + 0.22 * (s - row);
    vec3 c = ink(hue + 0.02 * floor(bands + 0.5)) * (0.10 + 0.50 * v * v);
    c += ink(hue + 0.12) * line * (0.22 + 0.50 * v);
    float body = smoothstep(0.013 + e, 0.013 - e, h.x);
    float run = (s - front) * 7.0;
    float note = sndChroma(mod(cell + 3.0 * row, 12.0));
    c = mix(c, ink(hue + 0.5) * (0.35 + 0.45 * v + 0.9 * note * note * loud + 1.2 * exp(-run * run) * gRing.y) * (0.5 + 0.5 * sqrt(max(1.0 - h.x * h.x / 1.7e-4, 0.0))), body);
    return c;
}

/** A ray that met the water at w, thrown back by its ripples. */
vec3 ripple(vec2 w, vec3 rd, float far, float kick, float pulse) {
    float ring = length(w) - 4.0 * (1.0 - kick);
    vec2 tip = 0.018 / (1.0 + 0.1 * far * far) * sin(5.0 * w.yx + 2.0 * sin(2.3 * w) + 3.0 * gClock);
    tip += normalize(w + 1.0e-4) * 0.64 * pulse * kick * ring * exp(-6.0 * ring * ring);
    return normalize(vec3(rd.x + tip.x, -rd.y, rd.z + tip.y));
}

void main() {
    vec2 uv = view();
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    float pulse = 2.0 * k0 * clamp(SND_PRESENCE, 0.0, 1.0);
    float kick = sndShaped(clamp(SND_KICK_ENV, 0.0, 1.0));
    float snare = sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0));
    float hat = sndShaped(clamp(SND_HAT_ENV, 0.0, 1.0));
    float bass = clamp(SND_BASS_ATT - 1.0, -1.0, 1.0) * uSoundDrive;
    float mids = clamp(SND_MID_ATT - 1.0, -1.0, 1.5) * uSoundDrive;
    float treb = clamp(SND_TREBLE_ATT - 1.0, -1.0, 1.5) * uSoundDrive;
    float bars = SND_BAR_COUNT + mix(clamp(SND_BAR_PHASE, 0.0, 1.0), smoothstep(0.0, 1.0, SND_BAR_PHASE), 0.35);
    float drop = SND_IN_DROP;
    float wind_ = SND_IN_BUILD * (1.0 - exp(-0.45 * SND_CLIMB));
    float part = SND_SECTION_GLIDE;
    gClock = 0.30 * uSoundTimeSped.y;
    gHue = 0.04 * bars + 0.15 * part + 0.30 * drop + 0.5 * (k3 - 0.5);
    for (int i = 0; i < WI_INKS; i++) gInk[i] = pal(float(i) / float(WI_INKS));

    // ---- the threads ----
    // The build pulls them straight; straight, both curves are one line, and there the one is changed for the other.
    float corner = 0.80 + 0.20 * sin(0.70 * bars + 0.6) + 0.10 * bass * pulse + 0.9 * (k4 - 0.5) - 0.3 * uMorph;
    corner = mix(corner, 0.48 + 0.20 * sin(1.1 * bars) + 0.10 * bass * pulse + 0.6 * (k4 - 0.5), drop);
    corner *= 1.0 - 0.75 * wind_;
    corner *= smoothstep(0.0, 0.35, abs(drop - 0.35)) + 0.0;
    corner = clamp(corner + 0.06 * snare * pulse, 0.0, 1.0);
    windUp(drop > 0.35, corner);
    gFray = 1.0 - smoothstep(0.30 + 0.25 * drop, 0.80 + 0.20 * drop, corner);
    gThick = mix(0.007, 0.046, k1) * (1.0 + 0.45 * drop);
    gCrown = 3.4 + 1.0 * wind_;
    gWide = 1.75 + 0.15 * sin(0.45 * bars) + 0.9 * drop;
    gOpen = drop;
    gHang = 0.35 + 0.35 * sin(0.6 * bars + 1.0);
    gBell = 0.12 + 0.55 * sin(bars - 1.3);
    gBulge = 0.24 + 0.10 * sin(0.7 * bars) + 0.10 * bass * pulse + 0.10 * uWarp;
    gBulgeAt = 1.3 * bars;
    gLobe = 0.20 + 0.16 * sin(0.8 * bars - 5.0) + 0.10 * wind_;
    gLobeAt = 1.2 * sin(0.5 * bars);
    gTress = 0.30 + 0.09 * sin(0.9 * bars + 0.5) - 0.05 * wind_;
    gFlare = 3.2 + 1.5 * sin(0.37 * bars) + 2.5 * drop;
    gTurn = 0.10 * bars;
    gWind = 0.4 * sin(0.33 * bars + 1.0) + mix(-1.7, 4.1, k2) + 1.2 * uTwist + 0.7 * drop;
    gStir = 0.10 * uTurbulence;
    gRing = vec2(4.0 * (1.0 - sqrt(kick)), smoothstep(0.0, 0.25, kick) * pulse);
    gSway = 0.05 + 0.05 * mids * pulse + 0.10 * uWarp;
    gSwayAt = 0.9 * uSoundTimeSped.z;
    gFloor = -0.12;

    // ---- the eye ----
    float yaw = 0.50 * bars + CAM_SPIN_UNIT * 8.0 * (uCamTravel - uTime);
    // It comes from the side, seen from here, so the tree never stands square to the eye.
    gBlow = vec2(cos(yaw), sin(yaw)) * (1.15 + 0.30 * sin(0.9 * bars - 1.0) + 0.15 * mids * pulse) * (1.0 - drop);
    float dist = mix(3.4, 7.0, k5) * (1.0 - 0.34 * drop) * (1.0 + mix(0.20, 0.14, drop) * sin(1.4 * bars - 5.6)) * (1.0 - 0.3 * uCamDolly);
    dist /= pow(clamp(uSceneView.x, 0.3, 1.0), 0.45);
    // The build takes the eye in among the hanging threads.
    float inside = smoothstep(0.0, 0.85, wind_);
    dist = mix(dist, mix(1.0, 1.9, k5), inside);
    float tilt = mix(0.24 + 0.30 * sin(0.9 * bars - 1.0) * (1.0 - inside), 0.98 + 0.16 * sin(0.9 * bars), drop);
    vec3 aim = vec3(0.0, 1.7 + 1.0 * drop, 0.0);
    vec3 ro = aim + dist * vec3(sin(yaw) * cos(tilt), sin(tilt), -cos(yaw) * cos(tilt));
    ro.y = max(ro.y, gFloor + 0.3);
    aim += vec3(cos(yaw), 0.0, sin(yaw)) * (0.45 * sin(0.9 * bars) * (1.0 - drop) + 0.7 * inside);
    aim += vec3(gBlow.x, 0.0, gBlow.y) * 0.45 * (1.0 - inside);
    aim.y += 0.45 * inside;
    vec3 fw = normalize(aim - ro);
    vec3 rt = normalize(cross(vec3(0.0, 1.0, 0.0), fw));
    mat3 cam = mat3(rt, cross(fw, rt), fw);
    uv = turn(0.12 * sin(0.41 * bars)) * uv;
    vec3 rd = normalize(cam * (uCamBasis * vec3(uv, uCamFocal)));
    growSetup(ro, 3.0, true);
    gGrowBasis = cam;

    float pixel = 1.0 / (uCamFocal * uResolution.y * 0.5);
    gPix = pixel;
    gEye = ro;
    float n = min(uSteps * 0.75, float(WI_STEPS));
    float front = 0.3125 * gRing.x;
    float t = 0.05, far0 = 0.0;
    bool hit = false, wet = false;
    float used = 0.0;
    vec3 glow = vec3(0.0);
    ArborHit h = arbHit(1.0e3);
    ArborHit got = h;
    vec3 at = vec3(0.0), nor = vec3(0.0);
    int tap = -1;
    for (int i = 0; i < WI_STEPS + 4; i++) {
        vec3 kk = tap == 0 ? vec3(1.0, -1.0, -1.0) : tap == 1 ? vec3(-1.0, -1.0, 1.0) : tap == 2 ? vec3(-1.0, 1.0, -1.0) : vec3(1.0);
        float eps = max(0.6 * pixel * (t + far0), 0.0008);
        h = arborField(tap < 0 ? ro + rd * t : at + kk * eps);
        if (tap >= 0) {
            nor += kk * h.d;
            tap++;
            if (tap > 3) break;
            continue;
        }
        if (h.level < 5.0 && h.d < 0.7 * pixel * (t + far0) + 0.0004) {
            hit = true;
            got = h;
            at = ro + rd * t;
            tap = 0;
            continue;
        }
        used += 1.0;
        if (used > n || t + far0 > WI_FAR) break;
        float d = max(h.d, 0.004) * 0.85;
        if (h.level < 5.0) glow += ink(gHue + 0.14 * h.level + 0.5 * h.along) * exp(-26.0 * h.d) * min(d, 0.04) * smoothstep(0.1, 1.1, t + far0);
        t += d;
        if (!wet && rd.y < 0.0) {
            float ts = (gFloor - ro.y) / rd.y;
            // Beyond the wall there is no water.
            vec2 w = ro.xz + rd.xz * ts;
            if (t > ts && dot(w, w) < 81.0) {
                wet = true;
                far0 = ts;
                ro += rd * ts;
                rd = ripple(ro.xz, rd, ts, kick, pulse);
                ro.y += 0.002;
                t = 0.02;
            }
        }
    }
    // A walk that ended short of the water still meets it.
    if (!hit && !wet && rd.y < 0.0) {
        float ts = (gFloor - ro.y) / rd.y;
        vec2 w = ro.xz + rd.xz * ts;
        if (dot(w, w) < 81.0) {
            wet = true;
            far0 = ts;
            t = 0.0;
            ro = vec3(w.x, gFloor + 0.002, w.y);
            rd = ripple(w, rd, ts, kick, pulse);
        }
    }
    float loud = 0.5 + 0.8 * pulse * min(SND_LEVEL, 1.0);
    if (hit) nor = normalize(nor + 1.0e-9);
    vec3 env = wall(hit ? at : ro, hit ? reflect(rd, nor) : rd, hit ? 0.02 : pixel, loud, front);
    vec3 col = env;
    float gone = t + far0;
    if (hit) {
        float ndv = clamp(-dot(nor, rd), 0.0, 1.0);
        float rim = pow(1.0 - ndv, 3.0);
        float s = got.along;
        float note = sndChroma(mod(got.path, 12.0));
        note *= note;
        float hue = gHue + 0.14 * got.level + 0.50 * s + 0.05 * got.tip;
        float run = (s - front) * 9.0;
        float beam = exp(-run * run) * kick * pulse;
        // Dashes of light on their way down the thread.
        float dash = smoothstep(0.75, 1.0, sin(WI_TAU * (6.0 * s - 0.5 * gClock)));
        vec3 base = ink(hue);
        float dif = clamp(dot(nor, normalize(vec3(-0.4, 0.8, -0.4))) * 0.55 + 0.45, 0.0, 1.0);
        col = base * (0.15 + 0.8 * dif) + env * (0.2 + rim);
        col += ink(hue + 0.12) * (1.0 * beam + 1.0 * note * loud + 0.5 * dash * (0.4 + hat));
        col = mix(col, env, 1.0 - exp(-0.004 * gone * gone));
    }
    col += glow * (1.6 + 2.0 * treb * pulse);
    if (wet) col = col * 0.75 + ink(gHue + 0.5) * 0.03;
    col *= 1.0 - 0.45 * dot(vUv - 0.5, vUv - 0.5);
    col = max(mix(vec3(dot(col, vec3(0.3, 0.6, 0.1))), col, 1.15), 0.0) * 1.6;
    col = col / (1.0 + 0.55 * col);
    fragColor = vec4(grade(col), 1.0);
}

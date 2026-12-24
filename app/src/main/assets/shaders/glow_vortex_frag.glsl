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

// Glow Vortex: a flight down a smoke tunnel through rings of twisted light that overtake each other, the hinder one
// shrinking and slipping through the other; on the drop two meet head on and burst into crowns of rings that carry rings.
//
// Fractal family: vortices in vortices. Every ring is a rope of strands, each strand a rope of finer ones and those of
// finer still: the same three lines each time, turn with the twist, go to the nearest strand, start again there. The
// tunnel's layers of smoke are carried by the rings' own whirl, so they are dragged in and wrapped round every rope. The two
// radii keep the sum of their squares, as real rings do, and a head-on pair breaks up into rings (Lim and Nickels saw it
// in dyed water); each of those breaks up the same way.
//
// Music: bass - the ropes' glow; mids - the strands roll; kick - a ring of light runs down the tunnel; snare - a light runs
// round the rings; notes - each strand has one and lights with it; hats - the finest strands glint; pitch - which side of the
// smoke is lit; build - rings crowd in closer with every bar; drop - the collision and the crowns.
//
// Knobs: 0 PULSE how hard the beat drives it; 1 TEXTURE plain ropes .. three windings deep; 2 FLOW how far the smoke is
// wrapped and the ropes twisted; 3 TONE the hues, thin smoke .. dense; 4 BUILD slender .. swollen ropes; 5 SPACE crowded .. far apart.
// Morph kinks the rings, Turbulence and Warp shake the smoke, Spawn thickens it, Fractal opens the finest strands, Front layer
// the rings' size, Back layer the tunnel's. Written from scratch.

#define GV_TAU 6.2831853
#define GV_STEPS 96
#define GV_INKS 12
#define GV_CROWN 6.0

vec3 gInk[GV_INKS];
float gEye, gGap;       // where we are along the axis, counted in cells, and how long a cell is
vec2 gCoreA, gCoreB;    // the pair in the half plane (distance from the axis, height along it)
float gBody;            // thickness of the ropes
float gKink, gKinkAt;   // waves round the rings
float gRoll, gTwist;
float gBurst;           // 0 the pair .. 1 the crowns
float gFine;            // how far the finest strands are opened
float gCurl, gShake, gWall, gDrift;

// What the last map() found.
float gAng;             // the angle round the tunnel
float gHue, gSide, gWho, gThick, gWarm, gBright, gFat;
float gVeil, gLayer;    // distance to the nearest layer of smoke, and how many layers deep we are
vec2 gFrom;             // where the smoke here came from

mat2 turn(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0), c = max(1.0 - abs(x - 8.0 - k), 0.0);
    a.x += max(x - 11.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}

/** The same between 0.42 and 0.75, the ropes' own hues, without a look-up at every step. */
vec3 warm(float t) {
    vec4 u = clamp(t * float(GV_INKS) - vec4(5.0, 6.0, 7.0, 8.0), 0.0, 1.0);
    return mix(mix(mix(mix(gInk[5], gInk[6], u.x), gInk[7], u.y), gInk[8], u.z), gInk[9], u.w);
}

/** Distance to the finest strand of a rope with half thickness a; x is across it, s the angle along the ring. */
float rope(vec2 x, float s, float a, float turns, float reach) {
    float size = 0.62 * a, n = 5.0, twist = turns;
    float whole = length(x) - a;
    float d = whole;
    gWho = 0.0;
    // Out of reach of its strands a rope is one round cord.
    if (whole > 0.5 * a) return whole + 0.12 * a;
    for (int i = 0; i < 3; i++) {
        float open_ = clamp(gFine * 3.0 - float(i), 0.0, 1.0) * smoothstep(0.45, 0.18, reach / size);
        if (open_ <= 0.0) break;
        // Each strand comes round to the next one's place, so the twist is a whole number of places.
        float u = (atan(x.y, x.x) + gRoll * (1.0 + float(i))) * n / GV_TAU - twist * s / GV_TAU;
        float k = floor(u + 0.5);
        if (i == 0) gWho = k;
        gSide = (u - k) * GV_TAU / n;
        x = length(x) * vec2(cos(gSide), sin(gSide)) - vec2(size, 0.0);
        float thick = (i == 0 ? 0.40 : (i == 1 ? 0.34 : 0.30)) * size;
        d = mix(d, length(x) - max(thick, 0.6 * reach), open_);
        size *= 0.42;
        n = i == 0 ? 4.0 : 3.0;
        twist *= 2.0;
    }
    return d;
}

/** Turns q about c, the more the nearer: `much` radians at the middle, nothing far off. */
vec2 whirl(vec2 q, vec2 c, float much, float size, inout float stretch) {
    vec2 o = q - c;
    float e = dot(o, o) / (size * size);
    if (e > 6.0) return q;
    float a = much / (1.0 + 2.2 * e * e) * smoothstep(6.0, 1.5, e);
    stretch += 1.3 * abs(a) * e / (0.6 + e * e);
    return c + turn(a) * o;
}

/** The smoke's drawing at f, 8 units round the tunnel: curls in curls, each net of them turning the other way. */
vec3 scrolls(vec2 f, float wide) {
    float size = 1.0, much = 0.6 + 0.55 * gCurl, stretch = 1.0;
    for (int i = 0; i < 3; i++) {
        vec2 g = f / size + vec2(0.37, 0.21) * float(i);
        vec2 id = floor(g);
        vec2 o = g - id - 0.5;
        float e = max(1.0 - 4.0 * dot(o, o), 0.0);
        id.x = mod(id.x, 8.0 / size);
        float way = mod(id.x + id.y, 2.0) < 0.5 ? 1.0 : -1.0;
        float a = way * much * (1.0 + 0.35 * sin(gDrift + 2.4 * id.x + 1.7 * id.y)) * e * e;
        stretch *= 1.0 + 0.6 * abs(a) * (1.0 - e);
        f += (turn(a) * o - o) * size;
        size *= 0.5;
        much *= 0.85;
    }
    // Lines at three finenesses, each let go before it is thinner than the picture can show.
    float v = f.y + 0.18 * sin(GV_TAU * f.x * 0.5);
    float w = wide * stretch;
    vec3 keep = smoothstep(vec3(0.42), vec3(0.10), w * vec3(1.0, 3.0, 9.0));
    vec3 l = 0.5 + 0.5 * cos(GV_TAU * v * vec3(1.0, 3.0, 9.0) + vec3(0.0, 1.0, 2.0));
    return mix(vec3(0.35, 0.25, 0.25), vec3(l.x, l.y * l.y * l.y, l.z * l.z), keep);
}

float map(vec3 p, float reach) {
    float cell = p.z / gGap + gEye;
    float k = floor(cell + 0.5);
    float z = (cell - k) * gGap;
    float r = length(p.xy);
    // Sines of four and five times the angle round the tunnel, without the angle.
    vec2 c1 = p.xy / max(r, 1.0e-4);
    vec2 c2 = vec2(c1.x * c1.x - c1.y * c1.y, 2.0 * c1.x * c1.y);
    vec2 c4 = vec2(c2.x * c2.x - c2.y * c2.y, 2.0 * c2.x * c2.y);
    vec2 c5 = vec2(c4.x * c1.x - c4.y * c1.y, c4.y * c1.x + c4.x * c1.y);
    float own = 2.1 * k;
    vec2 q = vec2(r, z);

    // The pair, one always slipping through the other.
    vec2 A = gCoreA, B = gCoreB;
    vec2 own2 = vec2(cos(gKinkAt + own), sin(gKinkAt + own));
    float w = gKink * (c5.y * own2.x + c5.x * own2.y), w2 = gKink * (c5.x * own2.x - c5.y * own2.y);
    vec2 a = q - A - vec2(w, 0.7 * w2), b = q - B - vec2(w2, -0.7 * w);
    bool first = dot(a, a) < dot(b, b);
    vec2 x = first ? a : b;
    float R = first ? A.x : B.x;
    float rad = length(x);

    // The burst runs round the rings both ways: ahead of it the rope closes up, behind it the crown opens.
    float burst = clamp(3.4 * gBurst - 1.2 * (1.0 - (0.6216 * c1.x - 0.7833 * c1.y)), 0.0, 1.0);
    float pinch = max(abs(2.0 * burst - 1.0), 0.05);
    float d, thick = gBody / sqrt(max(R, 0.3));
    gBright = 0.55 + 0.45 * R;
    gWarm = first ? 0.49 : 0.60;
    float turns = 5.0;
    float near = 0.0;
    bool crown = burst > 0.5;
    thick *= crown ? 1.0 : pinch;
    float s = crown || rad < 1.6 * thick || gBurst > 0.0 ? atan(p.y, p.x) : 0.0, round_ = s;
    gAng = s;
    if (crown) {
        // Rings stand on the crown, and rings on those; nearer crowns are wider.
        float grown = clamp(1.42 - 0.15 * (k - gEye) * gGap, 0.42, 1.7);
        float C = 1.30 * grown;
        float u = (s + 0.35 * k) * GV_CROWN / GV_TAU;
        float i = floor(u + 0.5);
        i = mod(i, GV_CROWN);
        float R1 = 0.42 * grown * pinch * (1.0 + 0.12 * sin(2.4 * i + 1.7 * k + 0.5 * gRoll));
        vec3 l = vec3(r - C, (u - floor(u + 0.5)) * GV_TAU * max(r, 0.5 * C) / GV_CROWN, z - 0.06 * grown * sin(2.1 * i + 1.3 * k));
        float lean = 0.40 + 0.25 * sin(1.9 * i + k);
        l.xz = turn(lean) * l.xz;
        round_ = atan(l.x, l.y);
        float around = length(l.xy);
        x = vec2(around - R1, l.z);
        thick = 0.17 * R1 * gBody / 0.15;
        gWarm = 0.49 + 0.13 * fract(0.38 * i + 0.21 * k);
        turns = 5.0;
        // Its rim is a chain of little ones, each through the next, lying flat and standing up by turns.
        float v = round_ * 32.0 / GV_TAU + 0.4 * gRoll;
        float R2 = 0.150 * R1;
        // Away from the rim its chain is one round cord as well, and behind the ring it is not looked at.
        float rim = length(vec2(around - 1.27 * R1, l.z)) - 1.24 * R2;
        bool nearer = rim < length(x) - thick;
        if (nearer && rim > 0.8 * R2) {
            thick = 0.24 * R2;
            x = vec2(rim + thick, 0.0);
            gWarm += 0.10;
            nearer = false;
        }
        for (int m = 0; m < 2 && nearer; m++) {
            float link = floor(v) + float(m);
            vec2 o = vec2(around - 1.27 * R1, (v - link) * GV_TAU * 1.27 * R1 / 32.0);
            bool flat_ = mod(link, 2.0) < 0.5;
            vec2 xx = flat_ ? vec2(length(o) - R2, l.z) : vec2(length(vec2(l.z, o.y)) - R2, o.x);
            if (length(xx) - 0.24 * R2 < length(x) - thick) {
                x = xx;
                thick = 0.24 * R2;
                round_ = 0.0;
                gWarm += 0.10;
            }
        }
        gBright = 1.0;
    }
    d = rope(x, round_, thick, turns * gTwist, reach);
    gHue = length(x) / max(thick, 1.0e-3);
    gFat = thick;

    // The smoke: layers of the tunnel's wall, carried by the whirls.
    float stretch = 1.0;
    if (gBurst > 0.0) {
        float C = 1.30 * clamp(1.42 - 0.15 * (k - gEye) * gGap, 0.42, 1.7);
        A = mix(A, vec2(C, 0.23 * C), gBurst);
        B = mix(B, vec2(C, -0.23 * C), gBurst);
        near = 0.35 * gBurst * cos(GV_CROWN * (s + 0.35 * k));
    }
    float hold = smoothstep(0.5 * gGap, 0.28 * gGap, abs(z));
    vec2 f = q;
    f = whirl(f, A, gCurl * hold, 0.355 * gWall, stretch);
    f = whirl(f, B, (1.0 - 2.0 * gBurst) * gCurl * hold, 0.355 * gWall, stretch);
    // Counted right down the tunnel from here on, or the smoke would tear between one pair of rings and the next.
    f.y += k * gGap;
    f.x += 0.10 * gShake * (c4.y * cos(2.0 * f.y + gDrift) + c4.x * sin(2.0 * f.y + gDrift)) + near * hold * exp(-2.0 * z * z) * 0.6;
    stretch += 1.4 * gBurst * hold * exp(-2.0 * z * z);
    gFrom = f;
    gLayer = (f.x / gWall - 1.0) * 4.0;
    gVeil = abs(gLayer - max(floor(gLayer + 0.5), 0.0)) * gWall / 4.0 / stretch;
    gThick = stretch;
    return min(d, 0.5 * gGap - abs(z) + 0.12);
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    float live = 1.0 - neonQuiet();
    float pulse = 2.0 * k0;
    float kick = min(neonKick(), 1.0) * live;
    float snare = sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)) * live;
    float hat = sndShaped(clamp(SND_HAT_ENV, 0.0, 1.0)) * live;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2) * live;
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2) * live;
    float treb = clamp(sndLevel(SND_TREBLE_ATT), 0.0, 1.2) * live;
    float ph = clamp(SND_BAR_PHASE, 0.0, 1.0);
    float bars = SND_BAR_COUNT + mix(ph, smoothstep(0.0, 1.0, ph), 0.35);
    vec3 clock = uSoundTimeSped;
    float climb = SND_CLIMB;
    float drop = smoothstep(0.0, 1.0, SND_IN_DROP);
    float high = mix(0.5, clamp(SND_PITCH_HEIGHT, 0.0, 1.0), clamp(SND_PITCH_CONFIDENCE, 0.0, 1.0));

    // Three hues at a time: the smoke's, the rings' across from it, and a pale one for the bright edges.
    float tone = 0.24 + 0.004 * clock.y + 0.21 * SND_SECTION_GLIDE + 0.8 * (k3 - 0.5) + 0.025 * climb;
    for (int i = 0; i < GV_INKS; i++) {
        float x = float(i) / float(GV_INKS);
        float warm = smoothstep(0.36, 0.52, x) * smoothstep(0.98, 0.84, x);
        float pale = smoothstep(0.70, 0.80, x) * smoothstep(0.96, 0.84, x);
        float t1 = tone + 0.09 * sin(GV_TAU * x), t2 = tone + 0.65 + 1.4 * (x - 0.56);
        vec3 a = 0.5 + 0.5 * cos(GV_TAU * (vec3(0.0, 0.33, 0.67) + t1));
        vec3 b = 0.5 + 0.5 * cos(GV_TAU * (vec3(0.0, 0.33, 0.67) + t2));
        a = neonPal(mix(a, a * a * 1.2, 0.7), t1);
        b = neonPal(mix(b, b * b * 1.2, 0.6), t2);
        gInk[i] = mix(mix(a, b, warm), mix(b, vec3(1.0, 0.96, 0.88), 0.5), pale);
    }

    // The dance: the squares of the two radii always add up to the same; whoever is small is fast.
    float phase = 0.9 * bars + 0.22 * clock.y;
    float meet = smoothstep(0.0, 0.5, drop);
    float spread = 0.62 * (1.0 - meet);
    float R0 = 1.12 * (1.0 + 0.3 * uFrontLayer) * (1.0 + 0.45 * meet);
    float apart = mix(0.62, 0.16, meet);
    gCoreA = vec2(R0 * sqrt(1.0 + spread * cos(phase)), -apart * sin(phase));
    gCoreB = vec2(R0 * sqrt(1.0 - spread * cos(phase)), apart * sin(phase));
    gGap = mix(mix(1.8, 4.2, k5) * (1.0 - 0.24 * clamp(climb, 0.0, 1.0)), mix(1.15, 1.7, k5), drop);
    gEye = 0.36 * bars + 0.07 * clock.x;
    gBody = 0.17 * mix(0.45, 1.75, k4);
    gKink = 0.02 + 0.04 * clamp(climb, 0.0, 1.0) + 0.12 * neonForm();
    gKinkAt = 0.3 * clock.x + 0.4 * bars;
    gRoll = 0.5 * clock.y + 0.10 * mids * pulse;
    gTwist = floor(mix(0.0, 3.0, k2) + 0.5) + 0.0;
    gBurst = drop;
    gFine = clamp(1.3 * k1 + 0.35 * uFractal + 0.28, 0.0, 1.0);
    gCurl = 0.4 + 5.2 * min(k2, 0.5) + 2.2 * max(k2 - 0.5, 0.0) + 0.4 * sin(0.8 * bars);
    gCurl *= 1.0 - 0.4 * drop;
    gShake = 0.5 + 2.0 * neonChaos() + 1.6 * neonFlow();
    gDrift = 0.4 * clock.y;
    // In the verse we stand by the wall and look across the pair; the build turns us into the middle, down the rings.
    float into = max(smoothstep(0.0, 0.7, climb), drop);
    gWall = mix(3.0, 1.75, into) * (1.0 + 0.3 * uBackLayer) * (1.0 + 0.12 * drop);
    float haze = mix(0.35, 1.25, k3) * (1.0 + 0.5 * uSpawn);

    // Down the axis, a little beside it, looking about.
    float narrow = clamp(uSceneView.x, 0.42, 1.0);
    float about = 0.45 * bars + 0.8;
    vec2 from_ = vec2(cos(about), sin(about));
    vec2 beside = mix(-2.35 * from_, mix(0.24, 0.42, drop) * vec2(sin(0.55 * bars), cos(0.43 * bars + 0.5)), into);
    vec3 ro = vec3(beside, 0.0);
    float roll = 0.5 * sin(0.4 * bars);
    float slant = mix(1.12 + 0.22 * sin(0.9 * bars), 0.0, into);
    vec3 fw = normalize(vec3(sin(slant) * from_, cos(slant)) + into * vec3(0.42 * sin(0.72 * bars + 1.0) - 0.3 * beside.x, 0.36 * cos(0.61 * bars) - 0.3 * beside.y, 0.0));
    vec3 side = normalize(cross(vec3(sin(roll), cos(roll), 0.0), fw));
    vec3 up = cross(fw, side);
    float lens = uCamFocal * mix(0.72, 0.62, drop) * mix(0.85, 1.0, smoothstep(0.42, 1.0, narrow)) * (1.0 + 0.3 * uCamDolly);
    vec3 rd = normalize(mat3(side, up, fw) * (uCamBasis * vec3(uv, lens)));
    float px = 2.0 / (uResolution.y * lens);

    vec3 glow = mix(gInk[6], gInk[7], 0.6);
    vec3 pale = mix(gInk[9], gInk[10], 0.6);
    float most = clamp(uSteps * 0.9, 44.0, float(GV_STEPS));
    float front = 9.0 * (1.0 - sqrt(kick));
    float shine = smoothstep(0.0, 0.3, kick) * pulse;
    vec2 lampAt = vec2(cos(3.0 * high), sin(3.0 * high));
    vec3 col = vec3(0.0);
    float through = 1.0, last = 1.0, stepped = 0.1, layer = 0.0;
    vec2 from = vec2(0.0);
    float jit = fract(52.9829189 * fract(dot(gl_FragCoord.xy, vec2(0.06711056, 0.00583715))));
    float t = 0.18 + 0.05 * jit;
    // Far down the tunnel: the light everything streams out of.
    float centre = rd.z > 0.0 ? length(rd.xy) : 2.0;
    float ang = atan(rd.y, rd.x);
    float rays = 0.55 + 0.45 * sin(7.0 * ang + 0.5 * clock.y + 3.0 * sin(3.0 * ang) + 20.0 * centre);
    vec3 far_ = mix(gInk[0], gInk[1], 0.72) * 0.10 + glow * exp(-9.0 * centre) * rays * (0.12 + 0.68 * drop) + pale * exp(-26.0 * centre) * (0.12 + 1.1 * drop);

    for (int i = 0; i < GV_STEPS; i++) {
        if (float(i) > most || t > 11.5 || through < 0.05) break;
        vec3 p = ro + rd * t;
        float reach = px * t;
        float d = map(p, reach);
        float far = exp(-0.15 * t);
        float fog = smoothstep(4.8, 11.5, t);
        float run = t - front;
        float hot = shine > 0.0 ? exp(-1.6 * run * run) * shine : 0.0;
        float dt = clamp(min(0.7 * d, 0.52 * gVeil + 0.018), 0.8 * reach + 0.008, 0.45);
        float r = length(p.xy);

        // The smoke: where the ray goes through a layer of the wall it shows the layer's drawing, lit by the ropes.
        float hit = floor(gLayer) - floor(layer);
        if (abs(hit) > 0.5 && i > 0 && max(gLayer, layer) >= 0.0) {
            float close_ = exp(-0.9 * max(gHue - 1.0, 0.0) * gBody * 2.2);
            float edge = max(max(floor(gLayer), floor(layer)), 0.0);
            float at = clamp((edge - layer) / (gLayer - layer), 0.0, 1.0);
            vec2 f = mix(from, gFrom, at);
            vec2 there = p.xy - rd.xy * stepped * (1.0 - at);
            float slope = clamp(abs(gLayer - layer) * gWall / (4.0 * stepped * gThick), 0.0, 1.0);
            float seen = smoothstep(0.12 + 0.13 * drop, 0.62 + 0.18 * drop, slope);
            slope = max(slope, 0.12);
            vec3 l = scrolls(vec2(atan(there.y, there.x) * 8.0 / GV_TAU, 0.72 * f.y + 0.31 * edge), 0.72 * reach * gThick / slope);
            float body = 0.35 * l.x + 0.40 * l.y + 0.35 * l.z * (0.4 + l.y);
            float limb = pow(1.0 - slope, 3.0);
            float hue = mix(0.02 + 0.06 * edge + 0.14 * l.x, gWarm, smoothstep(0.2, 0.9, close_));
            vec3 c = ink(hue) * (0.05 + 0.85 * body * body) + ink(hue + 0.10) * l.y * l.y * (0.25 + 0.4 * close_);
            c *= (0.65 + 0.35 * dot(p.xy / max(r, 1.0e-3), lampAt) + 0.9 * close_) * (1.0 + 1.4 * hot);
            c += warm(gWarm) * limb * 0.10;
            // The light of the collision, far ahead, on the smoke.
            c += drop * (glow * exp(-2.2 * centre) + pale * exp(-6.0 * centre)) * (0.10 + 0.9 * body * body);
            c *= 1.0 + 0.6 * drop;
            float sa = clamp((0.30 + 0.45 * body + 0.15 * edge) * haze, 0.0, 0.97) * smoothstep(0.1, 0.9, t) * seen;
            col += through * sa * mix(c * far * 1.5, far_, fog);
            through *= 1.0 - sa;
        }
        from = gFrom;
        layer = gLayer;

        // The ropes: strands of light, and the glow they stand in.
        float w = 0.8 * reach + 0.003;
        float a = smoothstep(w, -w, d) * smoothstep(0.4, 1.4, gFat / reach) * smoothstep(0.5, 1.3, t);
        float inside = exp(-0.8 * gHue * gHue);
        if (a > 0.0) {
            float ndv = clamp((last - d) / stepped, 0.0, 1.0);
            float note = sndChroma(mod(gWho * 5.0 + 12.0, 12.0));
            note *= note * live;
            float lap = (1.0 - cos(gAng - 0.3 * bars)) * 0.5 - 1.2 * (1.0 - sqrt(snare));
            float wave = exp(-40.0 * lap * lap) * smoothstep(0.0, 0.3, snare) * pulse;
            vec3 c = warm(gWarm + 0.05 * gSide + 0.05 * sin(GV_TAU * (gWho + 0.3) / 5.0)) * (0.28 + 0.85 * ndv * ndv + 1.1 * note + 0.8 * hot) * gBright;
            c += pale * pow(ndv, 5.0) * (0.12 + 0.35 * hat + 0.2 * treb + 0.8 * wave) * gBright;
            float solid = 0.50;
            col += through * a * solid * mix(c * far * 1.25, far_, fog);
            through *= 1.0 - solid * a;
        }
        col += through * dt * far * warm(gWarm) * (inside * (1.2 + 0.7 * bass) + 0.22 * exp(-0.35 * gHue)) * gBright * smoothstep(0.5, 1.7, t);
        last = d;
        stepped = dt;
        t += dt;
    }

    col += through * far_;
    col *= neonGlow();
    fragColor = vec4(neonFinish(col / (1.0 + 0.3 * max(col.r, max(col.g, col.b))), 1.35), 1.0);
}

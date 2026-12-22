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
//#include lib_nebula

// Nebula Dust: the body that is only just holding together.
//
// Mathematicians have a use for the word. A Julia set is either in one piece or, once its constant has strayed too
// far, falls apart into what is called Fatou dust. Over a desert of coloured powder, in broad day, hangs such a set
// in four dimensions (duBody), of which three are seen: swirled, budded, folded like an ear. Its constant wanders,
// so it goes on melting out of one body into the next; and when the music winds up the constant is driven out, and
// the body parts in two, each part in two again, down to grains. It is cut open on one side, and the cut shows how
// it was laid down, ring in ring, like an agate.
//
// Sand runs out of it on to a heap, each beat another colour. Behind it a tower does the same thing in straight
// lines: the Cantor set in stone (duTower), whole at the foot, its blocks parting in eight, and in eight, toward
// the top. A whirlwind walks the desert, a ringed world with Cantor's gaps in its rings fills the sky, and a
// traveller in a long cloak has stopped to look.
//
// Music: beat - another colour is poured, and runs out over the sand; kick - the body gives and throws off powder;
// snare - the tower's storeys turn a notch; bass - the sea of dunes heaves; mids - the cut goes deeper; notes - move
// the constant; hats - grains glint; spectrum - the bands of the agate light; build - every bar takes it
// further apart, body, tower and heap, winds it a turn and brings on the dusk while the sand runs upward; drop - it slams together again, far larger, split wide open; section -
// other powders.
// Knobs: 0 PULSE "Powder burst", 1 TEXTURE "Wax to coral", 2 FLOW "Whirl", 3 TONE "Chalk to opal",
// 4 BUILD "Solid to dust", 5 SPACE "Giant".
// Complexity cuts it further open, Chaos and Warp ruffle the body, Energy the size of the burst. Spawn gives it a
// moon of its own kind, Fractal another generation of blocks and buds, Front layer brings the traveller near.
// Cost: at most 88 steps, 12 more for shade; ten foldings inside the body's own ball, four inside the tower's box.

#define DU_STEPS 88
#define DU_SHADE 12
#define DU_FAR 26.0
#define DU_FLOOR (-2.05)

float gT;
float gKey;
vec4 gC;         // the constant
float gIter;     // how many foldings of the body
float gLoose;    // 0 one piece .. 1 dust
float gSize;
float gKick;
float gBass;
float gCut;      // how far the cut goes in
float gWhirl;
float gNotch;
float gChaos;
float gStones;   // generations of the tower's blocks
float gPour;     // the poured rings' clock
float gSwing;    // how far the eye has swung round
float gClimb;    // the build, in bars
float gDusk;     // how far the day has gone
mat3 gTurn;
mat2 gStorey;
vec3 gBlade;     // the cut's direction, in the body's own space
vec3 gMan;       // where the traveller stands
vec3 gSun;

// what the last duMap() found
float gWhat;     // 0 sand, 1 body, 2 the cut face, 3 tower, 4 cloak, 5 scarf and staff
vec4 gTrap;      // the orbit's nearest approaches

float duMin(float a, float b, float k) {
    float h = max(k - abs(a - b), 0.0) / k;
    return min(a, b) - h * h * k * 0.25;
}

/** The body: z*z + c in the quaternions. Its distance; gTrap how near the orbit came to the middle and the axes. */
float duBody(vec3 p, vec4 c, out bool face) {
    vec3 q = gTurn * p / gSize;
    float r = length(q);
    face = false;
    if (r > 1.75) return (r - 1.55) * gSize;
    float whirl = gWhirl * q.y;
    q.xz = mat2(cos(whirl), sin(whirl), -sin(whirl), cos(whirl)) * q.xz;
    q += 0.10 * gChaos * sin(q.yzx * 5.0 + gT);
    vec4 z = vec4(q, 0.0).xywz;
    float dz2 = 1.0;
    float m = dot(z, z);
    vec4 trap = vec4(abs(z.xyz), m);
    float n = 0.0;
    for (int i = 0; i < 11; i++) {
        if (float(i) >= gIter) break;
        dz2 *= 4.0 * m;
        z = vec4(z.x * z.x - dot(z.yzw, z.yzw), 2.0 * z.x * z.yzw) + c;
        m = dot(z, z);
        trap = min(trap, vec4(abs(z.xyz), m));
        n += 1.0;
        if (m > 64.0) break;
    }
    gTrap = vec4(trap.xyz, sqrt(trap.w));
    // The set itself has no thickness to speak of once it is dust: what is drawn is the last level set round it.
    float d = m > 1.0 ? 0.25 * log(m) * sqrt(m / dz2) : 0.0;
    d = m > 4.0 ? d : min(d, 0.0) - 0.002;
    d -= 0.004 + 0.012 * gLoose;
    // The cut.
    float cut = dot(q, gBlade) - gCut;
    if (cut > d) {
        d = cut;
        face = true;
    }
    d *= gSize / (1.0 + 0.8 * abs(gWhirl) + 0.5 * gChaos);
    if (gLoose > 0.02 && d < 0.35) {
        // Coming apart it is grains: packed so tight at first that they make a skin, then smaller, then adrift.
        float cell = 0.082 * gSize * (1.35 - 0.45 * gLoose);
        vec3 g = p + 0.16 * sin(p.zxy * 2.7 + 0.7 * gT) * gLoose;
        g += 0.055 * sin(g.yzx * 8.3 + vec3(1.0, 2.0, 3.0));
        vec3 id = floor(g / cell);
        vec3 o = g - (id + 0.5) * cell;
        vec3 rnd = vec3(nebHash3(id), nebHash3(id + 17.0), nebHash3(id + 43.0)) - 0.5;
        float big = rnd.y + 0.5;
        float size = cell * mix(0.92, 0.10 + 0.36 * big * big, smoothstep(0.0, 0.75, gLoose));
        float grain = length(o - rnd * cell * 0.80 * gLoose) - size;
        // Never past the wall of the cell without a look into the next.
        vec3 wall = 0.5 * cell - abs(o);
        grain = min(grain, min(wall.x, min(wall.y, wall.z)) + 0.02);
        d = max(d - 0.09 * gLoose, grain * 0.6);
    }
    return d;
}

/** The tower: Cantor's set in stone, its blocks parting more the higher they stand. */
float duTower(vec3 p) {
    vec3 half_ = vec3(0.50, 2.05, 0.50);
    vec3 b = abs(p) - half_ * 1.25;
    float out_ = length(max(b, 0.0));
    if (out_ > 0.35) return out_;
    float h = clamp(p.y / half_.y * 0.5 + 0.5, 0.0, 1.0);
    float part = 2.03 + (0.25 + 1.2 * gLoose) * smoothstep(0.15, 1.0, h) + 0.75 * gLoose;
    vec3 q = p / half_;
    float s = 1.0;
    float d = 9.0;
    float id = 0.0;
    for (int i = 0; i < 5; i++) {
        float on = clamp(gStones - float(i), 0.0, 1.0);
        if (on <= 0.0) break;
        float k = mix(1.0, part, on);
        // Each generation's eight blocks: mirrored to one, moved to the middle, turned a notch.
        id += (q.y > 0.0 ? 1.0 : 0.0) * exp2(float(i));
        q = abs(q) * k - (k - 1.0);
        q.xz = gStorey * q.xz;
        s *= k;
    }
    vec3 e = abs(q) - 0.90;
    d = (length(max(e, 0.0)) + min(max(e.x, max(e.y, e.z)), 0.0)) / s;
    gTrap = vec4(q, id);
    return d * half_.x * 0.85;
}

/** The sand: long dunes with a sharp lee, and the heap the body has poured. */
float duSand(vec2 g) {
    float t = 0.05 * gT;
    vec2 q = g * 0.34 + vec2(t, 0.3);
    q += 0.35 * sin(q.yx * 2.1 + vec2(0.0, 1.3));
    float a = q.x + 0.5 * q.y + 0.10 * sin(g.y * 1.9 - g.x * 0.6);
    float ridge = 1.0 - abs(2.0 * fract(a) - 1.0);
    ridge = mix(ridge * ridge * (3.0 - 2.0 * ridge), ridge, 0.6);
    float r = length(g);
    float h = (0.55 + 0.30 * gBass) * ridge * smoothstep(0.6, 3.2, r) - 0.10;
    h += 0.10 * sin(g.x * 1.3 + 0.7 * gT * 0.3) * sin(g.y * 1.1);
    float heap = (1.28 - 0.75 * gLoose) - 0.74 * r;
    h = -duMin(-h, -heap, 0.30);
    // A ring runs out from under the body with every kick.
    float w = r - 0.6 - 3.6 * fract(gPour);
    h += 0.16 * gKick * exp(-w * w * 9.0);
    return h;
}

float duTraveller(vec3 p) {
    p = (p - gMan) * 1.35;
    p.xz = nebRot(-gSwing) * p.xz;
    float far = length(p - vec3(0.0, 0.35, 0.0));
    if (far > 1.7) return (far - 1.1) / 1.35;
    // Leaning into the wind; the cloak hangs in gores and lifts at the hem.
    p.x -= 0.10 * p.y * p.y;
    float y = clamp(p.y, 0.0, 0.60);
    float low = 1.0 - y / 0.60;
    vec2 c = p.xz - vec2(-0.16 * low * low * (1.0 + 0.35 * sin(2.3 * gT)), 0.03 * sin(1.7 * gT) * low);
    float an = atan(c.y, c.x);
    float robe = length(vec3(c, p.y - y)) - (0.085 + 0.15 * low + 0.05 * low * low) - 0.022 * low * sin(an * 7.0 + 3.0 * low);
    vec3 h = p - vec3(0.0, 0.70, 0.0);
    h.x += 0.5 * max(h.y, 0.0);
    float hood = length(h * vec3(1.0, 0.72 + 0.25 * step(h.y, 0.0), 1.0)) - 0.085;
    float d = duMin(robe, hood, 0.07);
    float what = 4.0;
    // A staff with a lamp on it, and a scarf the wind has hold of.
    float staff = max(length(p.xz - vec2(0.21, 0.05)) - 0.008, abs(p.y - 0.48) - 0.50);
    float lamp = length(p - vec3(0.21, 1.02, 0.05)) - 0.045;
    vec3 s = p - vec3(0.02, 0.60, 0.02);
    float along = clamp(-s.x, 0.0, 0.95);
    s.y -= 0.22 * along + 0.10 * sin(8.0 * along - 6.0 * gT) * along + 0.05 * sin(15.0 * along - 9.0 * gT) * along;
    s.z -= 0.12 * sin(6.0 * along - 4.7 * gT + 1.0) * along;
    float thin = 0.030 * (1.0 - 0.75 * along);
    vec3 e = abs(s + vec3(along, 0.0, 0.0)) - vec3(0.0, thin, 0.003);
    float scarf = (length(max(e, 0.0)) - 0.005) * 0.6;
    float extra = min(min(staff, scarf), lamp);
    if (extra < d) {
        d = extra;
        what = 5.0;
    }
    gTrap = vec4(an, p.y, along, lamp < 0.02 ? 1.0 : 0.0);
    gWhat = what;
    return d * 0.55;
}

/** The world, one call. */
float duMap(vec3 p) {
    float y = p.y - DU_FLOOR;
    float d = y > 1.9 ? y - 1.3 : (y - duSand(p.xz)) * 0.62;
    float what = 0.0;
    vec4 trap = vec4(0.0);
    for (int i = min(int(uSpawn), 0); i < 2; i++) {
        if (i < 0 || (i == 1 && !(uSpawn > 0.0))) continue;
        bool face;
        // Spawn's moon: the same rule, another constant, on a way round the first.
        float k = i == 0 ? 1.0 : 0.05 + 0.34 * uSpawn;
        vec3 c = i == 0 ? vec3(0.0) : vec3(cos(0.5 * gT), 0.45 * sin(0.37 * gT), sin(0.5 * gT)) * 1.75;
        vec3 q = (p - c) / k;
        float b = duBody(q, i == 0 ? gC : gC.yxzw * vec4(1.0, 1.0, -1.0, 1.0), face) * k;
        if (b < d) {
            d = b;
            what = face ? 2.0 : 1.0;
            trap = gTrap;
        }
    }
    vec3 tw = p - vec3(-1.95, -0.35, -2.4);
    tw.xy = mat2(0.985, 0.174, -0.174, 0.985) * tw.xy;
    tw.y -= 0.6 * gLoose;
    float c = duTower(tw);
    if (c < d) {
        d = c;
        what = 3.0;
        trap = gTrap;
    }
    c = duTraveller(p);
    if (c < d) {
        d = c;
        what = gWhat;
        trap = gTrap;
    }
    gWhat = what;
    gTrap = trap;
    return d;
}

vec3 duInk(float t) {
    return clamp(pal(t + gKey), 0.0, 1.0);
}

vec3 duPowder(float t, float k) {
    return mix(vec3(1.0, 0.95, 0.88), duInk(t), k);
}

/** Cantor's staircase of gaps: how much ring there is at x, 0..1. px: a pixel in x. */
float duGaps(float x, float px) {
    float on = 1.0;
    for (int i = 0; i < 4; i++) {
        float m = abs(x - 0.5);
        on *= mix(1.0, smoothstep(0.165 - px, 0.165 + px, m), smoothstep(0.4, 0.1, px));
        x = fract(x * 3.0);
        px *= 3.0;
    }
    return on;
}

/** The day, and the ringed world in it. */
vec3 duSky(vec3 d) {
    vec3 q = d;
    q.xz = nebRot(-0.88 * gSwing) * q.xz;
    q = growBackdrop(q, 0.12);
    float up = q.y;
    vec3 c = mix(duPowder(0.92, 0.45), duPowder(0.12, 0.55), smoothstep(-0.02, 0.26, up));
    c = mix(c, duPowder(0.46, 0.72) * 0.92, smoothstep(0.16, 0.62, up));
    // Combed cloud.
    float s = nebFbm2(vec2(q.x * 1.8 + 0.01 * gT, up * 9.0 + 0.8 * sin(q.x * 3.0)), 3.0);
    c = mix(c, duPowder(0.97, 0.22), 0.7 * smoothstep(0.50, 0.75, s) * smoothstep(0.0, 0.12, up));
    // The day goes, a shade a bar.
    vec3 night = mix(vec3(0.98, 0.40, 0.24), vec3(0.46, 0.13, 0.50), smoothstep(-0.10, 0.07, up));
    night = mix(night, vec3(0.08, 0.06, 0.32), smoothstep(0.02, 0.30, up));
    c = mix(c, night * (0.55 + 0.75 * c), min(1.15 * gDusk, 1.0));
    c = mix(c, vec3(0.60, 0.20, 0.42), min(1.1 * gDusk, 1.0) * smoothstep(0.015, -0.03, up));
    vec3 at = normalize(vec3(0.13, 0.40 - 0.10 * gDusk, -1.0));
    vec3 e1 = normalize(cross(at, vec3(0.25, 1.0, 0.0)));
    vec3 e2 = cross(e1, at);
    float front = dot(q, at);
    if (front > 0.0) {
        vec2 g = vec2(dot(q, e1), dot(q, e2)) / front;
        float r = length(g);
        float px = 1.5 / uResolution.y;
        float R = 0.25 * (1.0 + 0.35 * gDusk);
        float z = sqrt(max(1.0 - r * r / (R * R), 0.0));
        float lat = g.y / R + 0.10 * sin(g.x / R * 2.0 + 1.0);
        float bands = 0.5 + 0.5 * sin(lat * 13.0 + 1.6 * sin(lat * 5.0 + gT * 0.05) + 1.4 * nebValue2(vec2(g.x * 11.0 + gT * 0.10, lat * 9.0)));
        vec3 world = mix(duPowder(0.02, 0.75), duPowder(0.20, 0.60), bands);
        float lit = smoothstep(-0.4, 0.9, dot(vec3(g / R, z), normalize(vec3(-0.6, 0.6, 0.5))));
        c = mix(c, mix(c, world, 0.30 + 0.65 * lit), 1.0 - smoothstep(R - px, R + px, r));
        vec2 e = nebRot(0.45) * g;
        float o = length(e * vec2(1.0, 4.2));
        float x = (o - R * 1.3) / (R * 1.1);
        if (x > 0.0 && x < 1.0) {
            float over = max(step(e.y, 0.0), step(R, r));
            float ring = duGaps(x, px / (R * 1.1) * 2.0);
            float band = 0.6 + 0.6 * sndSpectrum(0.08 + 0.6 * x);
            c = mix(c, duPowder(0.10 + 0.5 * x, 0.60) * min(band, 1.1), over * ring * 0.80);
        }
    }
    return c;
}

/**
 * How far a build has climbed, in bars: each bar pushes it one up in the bar's first third and then holds, so it
 * mounts for as long as the build lasts (SND_BUILD_UP alone is full within a second), and a bar clock that is set
 * right in mid bar moves nothing.
 */
float duClimb() {
    if (abs(SND_SECTION_STATE - 2.0) > 0.5) return 0.0;
    return SND_SECTION_BARS + smoothstep(0.0, 0.34, SND_BAR_PHASE);
}

/** The eye, carried round the subject: turned by yaw, raised by pitch, drawn in by k, its gaze lifted to `at`. */
void duCarry(inout vec3 ro, inout vec3 rd, float yaw, float pitch, float k, float roll, vec3 at) {
    // The rig's own full circle is undone first.
    mat2 un = nebRot(uCamTravel * CAM_SPIN_UNIT * CAM_AROUND_GAIN);
    ro.xz = -(un * ro.xz);
    rd.xz = -(un * rd.xz);
    rd.xy = nebRot(roll) * rd.xy;
    mat2 up = nebRot(-pitch);
    ro.yz = up * ro.yz * k;
    ro.x *= k;
    rd.yz = up * rd.yz;
    mat2 round_ = nebRot(yaw);
    ro.xz = round_ * ro.xz;
    rd.xz = round_ * rd.xz;
    ro += at;
}

void main() {
    vec2 uv = view();
    NebIn in0 = nebSetup();
    NebSong m = nebSong();
    float en = nebEnergy();
    gT = nebTime();
    float x = SND_SECTION_BARS + SND_BAR_PHASE;
    float st = floor(SND_SECTION_STATE + 0.5);
    // Before the build is called it only loosens; then every bar takes it further apart.
    gClimb = duClimb();
    float build = st == 2.0 ? 0.20 + 0.80 * (1.0 - exp(-0.40 * gClimb)) : 0.22 * m.build * m.build * (3.0 - 2.0 * m.build) * step(st, 1.5);
    float held = 0.0;
    float drop = 0.0;
    float slam = 0.0;
    if (st == 3.0) {
        build = 0.9 * (1.0 - smoothstep(0.0, 0.20, x));
        held = 1.0 - smoothstep(0.0, 0.5, x);
        drop = smoothstep(0.0, 0.35, x) * (1.0 - 0.5 * smoothstep(8.0, 16.0, x));
        slam = smoothstep(0.0, 0.2, x) * (1.0 - smoothstep(0.2, 2.5, x));
    } else if (st > 3.5) {
        drop = 0.5 * (1.0 - smoothstep(0.0, 1.0, x));
    }
    gBass = clamp(sndShaped(SND_LOW), 0.0, 1.3) * en;
    float mid = clamp(sndShaped(SND_MIDDLE), 0.0, 1.3);
    gKick = m.kick * en * 2.0 * in0.pulse;
    gKey = nebKeyShift(0.05) + 0.20 * (m.sect - 0.13);
    gChaos = nebChaos();
    gPour = m.beats * 0.5;

    // ---- the constant, and how far it is driven out ----
    gLoose = clamp(1.5 * max(in0.build - 0.5, 0.0) + build, 0.0, 1.0);
    float solid = clamp(1.0 - 2.0 * in0.build, 0.0, 1.0) * (1.0 - build);
    float go = 0.17 * gT + 0.09 * SND_NOTE_TIME + 0.70 * gClimb + 3.4 * held;
    gDusk = 0.85 * (1.0 - exp(-0.30 * gClimb)) + 0.66 * held;
    gC = 0.44 * cos(vec4(0.6, 3.6, 1.7, 1.2) + go * vec4(0.71, 1.13, 0.87, 1.57)) - vec4(0.20, 0.0, 0.0, 0.0);
    gC *= 1.0 - 0.35 * solid + 0.42 * gLoose + 0.05 * gKick;
    gIter = clamp(3.0 + 8.0 * in0.texture + 2.0 * in0.detail + 2.0 * uFractal, 3.0, 11.0);
    gStones = clamp(1.6 + 4.0 * in0.texture + uFractal, 1.0, 5.0);
    gSize = mix(0.66, 1.80, in0.space) * (1.0 + 0.22 * drop + 0.06 * gLoose + 0.05 * gKick);
    gCut = mix(0.42, -0.02, clamp(0.35 * mid + 0.55 * drop + 0.5 * in0.detail, 0.0, 1.0)) + 0.5 * gLoose;
    gWhirl = 5.6 * (in0.flow - 0.5) + 2.4 * (1.0 - exp(-0.22 * gClimb)) + 1.6 * held + 0.45 * sin(0.31 * gT);
    gStorey = nebRot(0.12 + 0.14 * sin(0.2 * gT) + 0.9 * (in0.flow - 0.5) + 0.22 * m.snare * en);
    float a1 = 0.23 * gT;
    float a2 = 0.5 * sin(0.17 * gT);
    mat3 ry = mat3(cos(a1), 0.0, -sin(a1), 0.0, 1.0, 0.0, sin(a1), 0.0, cos(a1));
    mat3 rx = mat3(1.0, 0.0, 0.0, 0.0, cos(a2), sin(a2), 0.0, -sin(a2), cos(a2));
    gTurn = rx * ry;
    gBlade = gTurn * normalize(vec3(0.62 + 0.3 * sin(0.3 * gT), 0.36, 0.80));
    gSun = normalize(vec3(-0.55, 0.72, 0.42));

    vec3 ro;
    vec3 rd;
    camAround(growBirths2(uv), 6.4, CAM_SPIN_UNIT, ro, rd);
    // The eye goes round with the traveller, now near the sand and now over the dunes. In a build it climbs a step
    // and a turn every bar till it looks down on the cloud; the drop sets it on the ground again, under the giant.
    gSwing = 0.62 * sin(0.50 * gT + 2.6) + 0.30 * gClimb * exp(-0.05 * gClimb) + 1.2 * held;
    float pitch = 0.05 + 0.14 * sin(0.46 * gT + 1.0) + 0.42 * build * (1.0 - drop) - 0.05 * drop;
    float dolly = 1.0 + 0.24 * sin(0.62 * gT) * (1.0 - 0.7 * drop) + 0.04 * drop + build * (0.20 - 0.09 * sin(1.9 * gClimb));
    duCarry(ro, rd, gSwing, pitch, dolly, 0.04 * sin(0.3 * gT) + 0.07 * build * sin(1.6 * gClimb), vec3(0.0, -0.30 + 0.20 * drop, 0.0));
    ro.y = max(ro.y, DU_FLOOR + 1.15);
    float asp = uSceneView.x;
    gMan = vec3(mix(0.50, 1.25, clamp(asp - 0.45, 0.0, 1.0)), 0.0, 2.3 - 0.45 * build + 0.9 * uFrontLayer);
    gMan.xz = nebRot(gSwing) * gMan.xz;
    gMan.y = DU_FLOOR + duSand(gMan.xz) - 0.03;

    float px = 1.0 / (uCamFocal * uResolution.y);
    float t = 0.7;
    float hit = 0.0;
    vec2 close = vec2(9.0, 0.0);
    float mist = 0.0;
    // One loop with one call of the map: it walks the ray, feels round the point it finds (five calls), then walks
    // toward the sun for the shade.
    int phase = 0;
    int feel = 0;
    float what = 0.0;
    vec4 trap = vec4(0.0);
    vec3 n = vec3(0.0);
    vec3 at = vec3(0.0);
    float shade = 1.0;
    float s = 0.06;
    int steps = int(min(uSteps * 0.92, float(DU_STEPS)));
    for (int i = 0; i < DU_STEPS + DU_SHADE + 6; i++) {
        vec3 k = vec3(0.0);
        if (phase == 1 && feel > 0) k = 0.5773 * (2.0 * vec3(float(((feel + 2) >> 1) & 1), float(((feel - 1) >> 1) & 1), float((feel - 1) & 1)) - 1.0);
        float eps = max(0.003, px * t);
        vec3 p = phase < 2 ? ro + rd * t + k * eps : at + gSun * s;
        float d = duMap(p);
        if (phase == 0) {
            // Powder hangs about the body, thicker the looser it is.
            float body = abs(length(p) - 0.9 * gSize);
            mist += exp(-3.0 * body) * min(d, 0.3);
            if (d < px * t) {
                hit = 1.0;
                phase = 1;
                continue;
            }
            if (d < close.x * t) close = vec2(d / t, t);
            t += d * 0.85;
            if (t > DU_FAR || i >= steps) {
                if (close.x < 2.0 * px) {
                    hit = 1.0 - close.x / (2.0 * px);
                    t = close.y;
                } else if (t < DU_FAR && rd.y < -0.03) {
                    // Spent among the grains: the sand behind them is found outright.
                    for (int j = 0; j < 4; j++) t = max(t, (DU_FLOOR + duSand(ro.xz + rd.xz * t) - ro.y) / rd.y);
                    hit = 1.0 - smoothstep(0.7, 1.0, t / DU_FAR);
                } else break;
                phase = 1;
            }
        } else if (phase == 1) {
            if (feel == 0) {
                what = gWhat;
                trap = gTrap;
            }
            n += k * d;
            feel++;
            if (feel > 4) {
                n = normalize(n + vec3(0.0, 1e-6, 0.0));
                at = ro + rd * t + n * 0.03;
                phase = 2;
                feel = 0;
            }
        } else {
            shade = min(shade, 7.0 * d / s);
            s += clamp(d, 0.05, 0.7);
            feel++;
            if (shade < 0.02 || s > 6.0 || feel >= DU_SHADE) break;
        }
    }
    shade = clamp(shade, 0.0, 1.0);
    shade = shade * shade * (3.0 - 2.0 * shade);

    vec3 sky = duSky(rd);
    vec3 haze = mix(duPowder(0.92, 0.42), duPowder(0.12, 0.45), 0.35);
    haze = mix(haze, vec3(0.60, 0.20, 0.42), min(1.1 * gDusk, 1.0));
    vec3 col = sky;
    if (hit > 0.0) {
        vec3 p = ro + rd * t;
        float dif = max(dot(n, gSun), 0.0);
        float up = 0.5 + 0.5 * n.y;
        float fre = pow(1.0 - max(dot(n, -rd), 0.0), 3.0);
        vec3 r = reflect(rd, n);
        vec3 base;
        float gloss = 0.0;
        vec3 glow = vec3(0.0);
        if (what < 0.5) {
            // Sand, and the powders poured on it: every beat a ring, running out and lost among the ripples.
            float rr = length(p.xz);
            float an = rr > 1e-3 ? atan(p.z, p.x) : 0.0;
            float ring = rr * 2.4 - gPour * 2.0 + 0.16 * sin(3.0 * an + 1.7 * rr) + 0.10 * sin(7.0 * an - 2.0 * rr);
            float id = floor(ring);
            float w = clamp(fwidth(ring), 0.01, 0.5);
            float f = fract(ring);
            vec3 one = duPowder(0.31 * id, 0.86);
            vec3 two = duPowder(0.31 * (id + 1.0), 0.86);
            vec3 poured = mix(one, two, smoothstep(1.0 - w - 0.05, 1.0, f));
            // No two pourings alike: some pinstriped, some dotted, some combed crosswise.
            float kind = floor(3.0 * nebHash1(id + 0.5));
            vec2 pat = vec2(an * 24.0, f * (kind < 0.5 ? 5.0 : 3.0));
            float pw = max(fwidth(pat.y), 24.0 * px * t / max(rr, 0.2) * 1.5);
            vec2 cell = abs(fract(pat) - 0.5);
            float mark = kind < 0.5 ? cell.y - 0.13 : (kind < 1.5 ? length(cell * vec2(rr, 1.0)) - 0.20 : abs(cell.x - 0.5 * f * (1.0 - f)) * rr - 0.06);
            mark = (1.0 - smoothstep(-pw, pw, mark)) * smoothstep(0.7, 0.2, pw) * smoothstep(0.02, 0.10, min(f, 1.0 - f));
            poured = mix(poured, duPowder(0.31 * id + 0.5, 0.55), 0.70 * mark);
            float far = smoothstep(1.2, 4.6, rr);
            vec3 sand = mix(duPowder(0.95, 0.38), duPowder(0.12, 0.50), smoothstep(-0.2, 0.7, p.y - DU_FLOOR));
            // Wind ripples, lost with distance before they can shimmer.
            float rip = p.x * 9.0 + 2.2 * sin(p.z * 1.7 + 0.8 * p.x) + 0.6 * sin(p.z * 5.0);
            float rw = fwidth(rip);
            sand *= 1.0 - 0.20 * (0.5 + 0.5 * sin(rip)) * (1.0 - smoothstep(0.6, 2.0, rw));
            base = mix(poured, sand, far * 0.62);
            // Chalk is pale and dry; opal lies like glass.
            base = mix(base, vec3(1.0, 0.95, 0.88), 0.62 * smoothstep(0.5, 0.0, in0.tone));
            float glass = smoothstep(0.5, 1.0, in0.tone);
            base = mix(base, base * base * 0.9, 0.8 * glass);
            gloss = 0.75 * glass;
            float grain = nebHash(floor(p.xz / max(px * t * 1.5, 0.006)));
            base *= 0.93 + 0.12 * grain;
            glow = vec3(1.0, 0.95, 0.85) * step(0.994, grain) * m.hat * 0.7 * exp(-0.2 * t);
        } else if (what < 1.5) {
            // The skin: powder by where its orbit went, darker in the creases; opal when it is polished.
            float w = 0.7 * trap.x + 0.4 * trap.y;
            base = duPowder(0.90 + 1.10 * trap.w + 0.55 * w, 0.84);
            base = mix(base, duPowder(0.42 + 0.9 * trap.w, 0.90), smoothstep(0.30, 0.75, 0.5 + 0.5 * sin(9.0 * trap.w + 7.0 * trap.x)));
            // Drawn round with fine lines, as if it had been turned in the hand: level lines of the same orbit.
            float lines = trap.w * 15.0;
            float lw = clamp(fwidth(lines), 0.02, 0.7);
            float drawn = (1.0 - smoothstep(0.0, lw + 0.05, abs(fract(lines) - 0.5) - 0.03)) * (1.0 - smoothstep(0.3, 0.7, lw));
            base = mix(base, vec3(1.0, 0.94, 0.80), 0.70 * drawn);
            base = mix(base, vec3(1.0, 0.94, 0.82), 0.60 * smoothstep(0.03, 0.0, trap.y));
            base *= 0.45 + 0.55 * smoothstep(0.0, 0.40, trap.w);
            vec3 opal = duInk(0.7 * dot(n, -rd) + 0.5 * trap.w + 0.1 * r.y) * (0.45 + 0.55 * trap.w);
            base = mix(base, opal, smoothstep(0.45, 1.0, in0.tone));
            base = mix(base, mix(vec3(dot(base, vec3(0.33))), vec3(0.96, 0.90, 0.82), 0.6), 0.75 * smoothstep(0.5, 0.0, in0.tone));
            gloss = 0.12 + 0.9 * smoothstep(0.35, 1.0, in0.tone);
            glow = duInk(0.03) * 0.25 * gKick * smoothstep(0.3, 0.0, trap.w);
        } else if (what < 2.5) {
            // The cut: agate, ring in ring, each lit by its own band.
            float w = trap.w * 14.0 + 2.5 * trap.x + 1.5 * trap.y;
            float fw = clamp(fwidth(w), 0.01, 0.6);
            float f = fract(w);
            float id = floor(w);
            float line = smoothstep(0.0, fw + 0.06, min(f, 1.0 - f));
            base = duPowder(0.93 + 0.115 * id, 0.90);
            base = mix(base, vec3(1.0, 0.95, 0.86), 0.55 * smoothstep(0.35, 0.0, abs(f - 0.5)) * step(0.5, fract(id * 0.5)));
            base *= 0.55 + 0.45 * line;
            float band = sndSpectrum(0.06 + 0.6 * fract(id * 0.11));
            glow = base * (0.10 + 0.75 * band);
            // The hollow in the middle is all crystal.
            float geode = smoothstep(0.16, 0.05, trap.w);
            float facet = nebHash3(floor(p * 26.0));
            base = mix(base, duInk(0.30 + 0.2 * facet) * (0.5 + 0.8 * facet), geode);
            glow += geode * pow(facet, 6.0) * (0.5 + 1.5 * m.hat) * vec3(1.0, 0.95, 1.0);
            gloss = 0.55;
        } else if (what < 3.5) {
            // The tower: each storey its own dyed stone, inlaid at the joints.
            vec3 e = abs(trap.xyz);
            float joint = max(min(max(e.x, e.y), max(e.y, e.z)), min(max(e.x, e.y), max(e.x, e.z)));
            float note = sndChroma(mod(trap.w * 5.0, 12.0));
            base = duPowder(0.14 + 0.085 * trap.w, 0.78);
            base *= 0.75 + 0.25 * smoothstep(0.9, 0.7, joint);
            float inlay = smoothstep(0.08, 0.0, abs(max(e.x, e.z) - 0.55)) * step(e.y, 0.75);
            base = mix(base, vec3(1.0, 0.86, 0.55), 0.6 * inlay);
            glow = duInk(0.05 + 0.085 * trap.w) * 0.5 * note * note * inlay;
            gloss = 0.15;
        } else if (what < 4.5) {
            float low = clamp(1.0 - trap.y / 0.6, 0.0, 1.0);
            float zig = trap.y * 11.0 + 0.7 * abs(fract(trap.x * 14.0 / NEB_TAU) - 0.5);
            float stripe = smoothstep(0.30, 0.42, abs(fract(zig) - 0.5));
            base = mix(duInk(0.30) * 0.38, mix(duInk(0.03), vec3(1.0, 0.8, 0.4), step(0.5, fract(floor(zig) * 0.5))) * 0.85, stripe * (0.35 + 0.65 * low));
        } else {
            base = mix(duInk(0.98), vec3(1.0, 0.62, 0.15), 0.45 + 0.4 * trap.z);
            glow = trap.w * vec3(1.0, 0.85, 0.5) * (0.8 + 0.8 * gKick);
        }
        // Sun, sky, light thrown up from the sand, and light that has gone through.
        vec3 sun = mix(vec3(1.0, 0.94, 0.82) * 1.05, vec3(1.0, 0.62, 0.38), gDusk) * dif * shade;
        vec3 fill = mix(duPowder(0.02, 0.45) * 0.42, duPowder(0.40, 0.35) * 0.52, up);
        fill = mix(fill, fill * duInk(0.30) * 1.1, gDusk);
        col = base * (sun + fill);
        col += base * base * 0.22 * (1.0 - shade * dif) * (what > 0.5 && what < 2.5 ? 1.0 : 0.3);
        // What comes apart glows against the dusk.
        if (what > 0.5 && what < 2.5) glow += base * (0.45 + 0.35 * mid) * gDusk;
        col += glow;
        vec3 env = mix(haze, duPowder(0.46, 0.6), smoothstep(-0.1, 0.5, r.y));
        col = mix(col, env, clamp(gloss * (0.08 + 0.75 * fre), 0.0, 0.9));
        col += gloss * shade * pow(max(dot(r, gSun), 0.0), 40.0) * vec3(1.0, 0.96, 0.9);
        col += 0.10 * fre * env;
        col = mix(col, haze, 1.0 - exp(-0.00075 * t * t * t * 0.6));
        col = mix(sky, col, hit);
    }

    // ---- the whirlwind, walking behind: seen through, front and back ----
    float zw = -5.0;
    float tw = (zw - ro.z) / min(rd.z, -0.05);
    if (tw < t || hit <= 0.0) {
        vec3 p = ro + rd * tw;
        float h = p.y - DU_FLOOR;
        float axis = 1.7 + 0.6 * sin(0.13 * gT) + 0.30 * sin(1.1 * h - 1.3 * gT) * (0.3 + 0.2 * h);
        float R = (0.10 + 0.13 * h + 0.05 * h * h) * (0.35 + 1.5 * in0.flow) * (1.0 + 0.3 * gBass);
        float u = (p.x - axis) / max(R, 0.02);
        if (h > -0.2 && abs(u) < 1.0) {
            float as_ = asin(u);
            float edge = 1.0 / sqrt(max(1.0 - u * u, 0.05));
            float spin = 4.0 * h - 5.0 * gT;
            float f1 = 0.5 + 0.5 * sin(3.0 * as_ + spin + 2.0 * nebValue2(vec2(as_ * 2.0 + 2.0 * gT, h * 3.0)));
            float f2 = 0.5 + 0.5 * sin(3.0 * (NEB_PI - as_) + spin);
            float dens = (0.16 * edge) * (0.25 + 0.75 * f1 * f1) + 0.10 * edge * f2 * f2;
            dens *= smoothstep(4.6, 2.5, h) * smoothstep(1.0, 0.85, abs(u));
            col = mix(col, duPowder(0.93 + 0.12 * h, 0.75) * (0.70 + 0.35 * f1), clamp(dens * 2.6, 0.0, 0.90));
        }
    }

    // ---- the stream between the body and the heap: down, or up when it is all going to dust ----
    float ts = -dot(ro.xz, rd.xz) / max(dot(rd.xz, rd.xz), 1e-4);
    vec3 ps = ro + rd * ts;
    if (ts < t + 0.4) {
        float h = ps.y - DU_FLOOR;
        float side = dot(ps.xz, normalize(vec2(-rd.z, rd.x)));
        float dir = mix(1.0, -1.0, smoothstep(0.2, 0.5, gLoose));
        float wide = 0.035 + 0.05 * gLoose + 0.03 * gKick + 0.02 * smoothstep(1.6, 1.0, h);
        float run = h * 5.0 + dir * 9.0 * gT;
        float bits = nebValue2(vec2(side * 60.0, run)) * nebValue2(vec2(side * 23.0 + 5.0, run * 0.45));
        float dens = exp(-side * side / (wide * wide)) * smoothstep(0.7, 1.1, h) * smoothstep(2.05, 1.6, h);
        col = mix(col, duPowder(0.31 * floor(h * 1.2 + 2.0 * gPour), 0.85), clamp(dens * (0.35 + 1.6 * bits), 0.0, 0.95));
    }

    // ---- powder in the air: a haze round the body, thrown out on the drop ----
    float rs = length(uv);
    float puff = nebFbm2(uv * 2.6 + vec2(0.05 * gT, -0.12 * gT) - uv * 1.5 * slam, 3.0);
    vec3 dust = duPowder(0.90 + 0.5 * puff + 0.2 * rs, 0.70);
    float amount = clamp(mist * (0.05 + 0.40 * gLoose + 0.14 * gKick), 0.0, 0.7) * smoothstep(0.30, 0.70, puff);
    float blast = slam * exp(-pow((rs - 1.8 * (1.0 - slam)) * 1.8, 2.0)) * smoothstep(0.38, 0.72, puff);
    col = mix(col, dust, clamp(amount + 0.75 * blast, 0.0, 0.85));
    // Loose grains drifting across the eye.
    vec2 mp = uv * 6.0 + vec2(-0.35 * gT, 0.10 * gT);
    for (int i = 0; i < 2; i++) {
        vec2 c = floor(mp);
        vec2 h = nebHash22(c + 31.0 * float(i));
        float r = length(fract(mp) - 0.2 - 0.6 * h);
        float on = step(0.62 - 0.45 * gLoose, h.x);
        col = mix(col, duPowder(h.y, 0.6), on * (1.0 - smoothstep(0.012, 0.050, r)) * (0.55 + 0.45 * m.hat));
        mp = mp * 1.7 + 4.0;
    }
    col *= 1.0 - 0.16 * smoothstep(0.8, 2.1, rs);
    fragColor = vec4(grade(col), 1.0);
}

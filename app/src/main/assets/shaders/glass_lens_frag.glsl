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
#define GLASS_ENVS (GLASS_ENV_BIT_FRACTAL)
//#include lib_glass

// Glass Lens: light that went in between mirror balls and cannot decide which way out.
//
// FRACTAL FAMILY: a Wada basin. Four polished balls touch, and between them are four gaps, each opening on a world of
// its own colour. A ray of sight that goes in leaves by one of them, after one bounce or after many, and wherever two
// of the worlds meet in the picture the others are there as well, at every scale: windows between windows between
// windows, without end. Nothing is drawn; it is only followed, bounce after bounce.
//
// The balls glide from four to six and back, so the windows go from three-sided to eight about a square. Each mirror
// may be cut with a twist, which winds the windows into whirls. Round the balls the sky itself is bent, as by a heavy
// lens, and they hang over a floor ruled with their own lines of force.
//
// ---- audio ------------------------------------------------------------------
//
//   bass      the balls swell and press the gaps shut
//   kick      a ring of light runs out through the balls, the floor and the sky
//   snare     the mirrors twist, and every window winds at once
//   hats      the borders between the worlds glint
//   notes     each ball has its notes, and burns in its own colour with them
//   mids      the filigree of the skies turns
//   pitch     the lamp
//   build     a stage to a bar: the eye goes nearer, two more balls grow, the windows wind up
//   drop      inside, in the hollow between the balls, windows on every side
//   section   how many balls, the way they lie, the colours
//
// ---- controls ---------------------------------------------------------------
//
//   PULSE    Swell          how hard the bass presses the balls together and the kick lights them
//   TEXTURE  Bounces        from one plain reflection to windows within windows, and finer skies
//   FLOW     Twist          from true mirrors to mirrors that wind every window into a whirl
//   TONE     Silver         from clear silver to mirrors dyed deep in their own colours
//   BUILD    Gaps           from balls standing apart to balls pressed into each other
//   SPACE    Nearness       from the whole cluster far off to an eye right at the gap
//
// Speed runs the clocks. Complexity (Morph) and Fractal add bounces and filigree, Formula glides from four balls to
// six, Warp and Turbulence dent the mirrors, Spawn brings in the last two balls, Front layer sizes the balls, Back
// layer the skies.
//
// Written from scratch; no code was taken from any published shader.

#define GW_BALLS 6
#define GW_DEEP 9
#define GW_INKS 24

vec3 gInk[GW_INKS];
vec4 gBall[GW_BALLS];
vec3 gOut[GW_BALLS];     // the gap across from each ball
vec3 gLamp;
float gRun;
float gFine;             // depth of the skies' filigree
float gSky;
float gFloor;
float gGlint;
vec2 gRing;
mat2 gA;
mat2 gB;

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 24.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0), c = max(1.0 - abs(x - 8.0 - k), 0.0), d = max(1.0 - abs(x - 12.0 - k), 0.0), e = max(1.0 - abs(x - 16.0 - k), 0.0), f = max(1.0 - abs(x - 20.0 - k), 0.0);
    a.x += max(x - 23.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c + mat4x3(gInk[12], gInk[13], gInk[14], gInk[15]) * d + mat4x3(gInk[16], gInk[17], gInk[18], gInk[19]) * e + mat4x3(gInk[20], gInk[21], gInk[22], gInk[23]) * f;
}

mat2 turn(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }

/** What a ray sees that has left the balls at o in direction d, `px` wide per unit of way. */
vec3 world(vec3 o, vec3 d, float px, float soft) {
    // Whose window: the gap it leaves by, and how near it is to the next.
    float a = -9.0, b = -9.0;
    int k = 0, k2 = 0;
    for (int i = 0; i < GW_BALLS; i++) {
        float h = dot(d, gOut[i]);
        if (h > a) { b = a; k2 = k; a = h; k = i; }
        else if (h > b) { b = h; k2 = i; }
    }
    float lip = a - b;
    // Seen straight, the worlds run into one another; the mirrors part them sharply.
    float hue = 0.215 * mix(float(k + k2) * 0.5, float(k), smoothstep(0.0, mix(0.70, 0.02, soft), lip));
    // The sky of that window: filigree folded out of three crossed mirrors.
    vec3 q = d * gSky + vec3(0.31, 0.83, -0.27) + 0.37 * soft * gOut[k].zxy;
    q.xz = gB * q.xz;
    float s = gSky;
    float line_ = 0.0;
    float sheen = 0.0;
    for (int i = min(int(uLife), 0); i < 4; i++) {
        float on = clamp(gFine - float(i), 0.0, 1.0);
        if (on <= 0.0) break;
        q = abs(q) - vec3(0.62, 0.41, 0.53);
        q.xy = gA * q.xy;
        q.yz = gB * q.yz;
        q *= 1.7;
        s *= 1.7;
        float w = px * s * 1.6;
        float see = on * smoothstep(0.5, 0.08, w);
        line_ = max(line_, see * smoothstep(0.022 + w, 0.006, 0.45 * abs(sin(2.0 * q.x + 1.2 * sin(1.6 * q.y + float(i))))));
        line_ = max(line_, see * 0.7 * smoothstep(0.018 + w, 0.005, abs(q.z)));
        sheen += 0.5 * on * sin(q.y * 1.3 + q.z + float(i));
    }
    float v = 0.5 + 0.5 * sin(sheen * 2.2 + 3.0 * d.y + gRun);
    vec3 c = mix(ink(hue), ink(hue + 0.11), v) * (0.12 + 0.50 * v * v);
    c += ink(hue + 0.06 + 0.10 * sheen) * line_ * 0.75;
    // Each window has its own light, right in the middle of it.
    c += mix(ink(hue + 0.03), vec3(1.0, 0.96, 0.9), 0.35) * pow(max(a, 0.0), 26.0) * 1.1;
    float ring = 1.5 + 2.6 * acos(clamp(a, -1.0, 1.0));
    if (d.y < -0.02 && gFloor < 0.0) {
        // The floor: lines of force round where the balls stand.
        float t = (gFloor - o.y) / d.y;
        vec2 g = o.xz + d.xz * t;
        float far_ = length(g);
        float at = 0.0;
        float turns = 0.0;
        for (int i = 0; i < GW_BALLS; i++) {
            vec2 e = g - gBall[i].xz * 1.25;
            at += gBall[i].w * log(dot(e, e) + 0.05);
            if (i < 4) turns += (mod(float(i), 2.0) * 2.0 - 1.0) * atan(e.y, e.x);
        }
        float w = px * t / max(-d.y, 0.08);
        // Whole numbers of lines leave every foot, so none of them breaks.
        vec2 l = vec2(at * 1.1 - 0.7 * gRun, turns * 12.0 / 6.2831853 + 0.4 * gRun);
        vec2 f = abs(fract(l) - 0.5) * 2.0;
        vec2 sl = vec2(4.5, 5.0) / max(far_, 0.6) * w;
        vec2 seen = smoothstep(vec2(0.9), vec2(0.2), sl);
        float chk = 0.5 + 0.5 * sin(l.x * 3.14159) * sin(l.y * 3.14159) * min(seen.x, seen.y);
        vec3 u = mix(ink(hue + 0.52), ink(hue + 0.40), chk) * (0.08 + 0.46 * chk);
        u += ink(hue + 0.05) * (smoothstep(0.80, 0.97, f.x) * seen.x + 0.6 * smoothstep(0.84, 0.98, f.y) * seen.y) * 0.60;
        u *= 0.35 + 0.65 * smoothstep(0.3, 1.8, far_);
        // It has no edge: far out the sky shows through it.
        float solid = smoothstep(9.0, 2.5, far_);
        c = mix(c, u, solid);
        ring = mix(ring, far_, solid);
    }
    // Where two worlds meet.
    float e = smoothstep(0.018 + 1.5 * px, 0.002, lip) * smoothstep(0.5, 0.05, px) * soft;
    c += mix(ink(hue + 0.45), vec3(1.0, 0.97, 0.92), 0.5) * e * gGlint;
    float w = (ring - gRing.x) * 1.6;
    c += ink(hue + 0.08) * exp(-w * w) * gRing.y * 0.8;
    return c;
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    float energy = clamp(uIntensity, 0.0, 2.0);
    float kick = clamp(sndShaped(SND_KICK_ENV), 0.0, 1.0) * min(energy, 1.4);
    float snare = clamp(sndShaped(SND_SNARE_ENV), 0.0, 1.0);
    float hat = clamp(sndShaped(SND_HAT_ENV), 0.0, 1.0);
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2) * energy;
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2);
    float state = floor(SND_SECTION_STATE + 0.5);
    float phase = clamp(SND_BAR_PHASE, 0.0, 1.0);
    float bars = SND_SECTION_BARS + phase;
    float swing = SND_BAR_COUNT + phase;  // the song's bars: what sways on them is not jerked by a new section
    float climb = SND_CLIMB;
    float build = SND_IN_BUILD;
    float more = build * climb / (1.0 + 0.22 * climb);
    float drop = SND_IN_DROP;
    vec3 T = uSoundTimeSped;
    gRun = 0.35 * T.y;

    float tone = 0.31 + 0.5 * (k3 - 0.5) + 0.23 * SND_SECTION_GLIDE + 0.06 * more + 0.30 * drop + 0.03 * SND_NOTE_TIME;
    for (int i = 0; i < GW_INKS; i++) {
        vec3 c = clamp(pal(float(i) / float(GW_INKS) + tone), 0.0, 1.0);
        c = mix(c, c * c * (1.5 - 0.5 * c), 0.85) + 0.012;
        gInk[i] = mix(vec3(dot(c, vec3(0.35, 0.45, 0.2))) * vec3(0.95, 1.0, 1.08) + 0.04, c, min(0.15 + 1.9 * k3, 1.0));
    }

    // ---- the balls: four at a tetrahedron's corners, gliding to six at an octahedron's ----
    float six = 0.5 - 0.5 * cos(0.13 * T.x + 3.14159265 * SND_SECTION_GLIDE);
    six = smoothstep(0.35, 0.80, clamp(six * 0.8 + uFormula + 0.8 * uSpawn + 0.45 * smoothstep(1.0, 2.0, build * climb), 0.0, 1.0));
    six = mix(six, 0.5 - 0.5 * cos(0.7854 * swing + 3.14159265 * (1.0 - six)), drop);
    float press = (0.78 + 0.38 * k4) * (1.0 + (0.02 + 0.34 * k0) * (bass - 0.45)) * (1.0 + 0.25 * uFrontLayer) - 0.015 * drop;
    press = clamp(press, 0.55, mix(1.20, 1.10, drop));
    // A gap always leans toward the eye, and the cluster rolls about it.
    float yaw = 0.21 * T.y + 0.9 * SND_SECTION_GLIDE;
    float lift = 0.24 + 0.22 * sin(0.19 * T.x);
    vec3 eye = vec3(sin(yaw) * cos(lift), sin(lift), cos(yaw) * cos(lift));
    vec3 e0 = normalize(eye + (0.32 - 0.20 * min(more, 1.0)) * vec3(sin(0.31 * T.x + 1.0), cos(0.27 * T.y), sin(0.23 * T.x + 2.0)));
    vec3 e1 = normalize(cross(vec3(0.0, 1.0, 0.0), e0));
    vec3 e2 = cross(e0, e1);
    // From outside it stands like a stack, one ball over two, and only rocks; near by it may roll.
    mat2 r1 = turn(3.30 + 0.30 * sin(0.21 * T.x) + 0.7 * more + drop * 0.17 * T.x);
    vec3 P[GW_BALLS];
    P[0] = mix(vec3(0.577, 0.577, 0.577), vec3(1.0, 0.0, 0.0), six);
    P[1] = mix(vec3(0.577, -0.577, -0.577), vec3(0.0, -1.0, 0.0), six);
    P[2] = mix(vec3(-0.577, 0.577, -0.577), vec3(-1.0, 0.0, 0.0), six);
    P[3] = mix(vec3(-0.577, -0.577, 0.577), vec3(0.0, 0.0, 1.0), six);
    P[4] = vec3(0.0, 1.0, 0.0);
    P[5] = vec3(0.0, 0.0, -1.0);
    for (int i = 0; i < GW_BALLS; i++) {
        vec3 p = normalize(P[i]);
        vec2 l = r1 * vec2(dot(p, vec3(0.7071, -0.7071, 0.0)), dot(p, vec3(0.4082, 0.4082, -0.8165)));
        p = -0.57735 * (p.x + p.y + p.z) * e0 + l.x * e1 + l.y * e2;
        float r = i < 4 ? mix(0.8165, 0.7071, six) : 0.7071 * smoothstep(0.0, 1.0, six);
        gBall[i] = vec4(p, r * press);
        gOut[i] = i < 4 || six > 0.5 ? -p : -p * six * 2.0;
    }
    gRing = vec2(5.0 * (1.0 - kick), (0.1 + 1.6 * k0) * smoothstep(0.02, 0.4, kick) * (0.3 + 0.7 * kick));
    gFine = clamp(0.6 + 3.6 * k1 + uFractal + 0.6 * uMorph, 0.0, 4.0);
    gSky = 2.3 * (1.0 + 0.5 * uBackLayer);
    gGlint = 0.35 + 1.3 * hat;
    float fold_ = 0.55 + 0.16 * sin(0.4 * gRun) + 0.12 * (mids - 0.4);
    gA = turn(fold_ + 0.3 * uWarp);
    gB = turn(0.8 + 0.2 * sin(0.33 * T.x) + 0.2 * uTurbulence);
    float twist = 2.4 * max(k2 - 0.22, 0.0) * (0.45 + 0.30 * sin(0.17 * T.y + SND_SECTION_GLIDE) + 0.6 * snare + 0.22 * more) + 0.25 * uWarp;
    // The bass also beats dents into the metal, and near the end of the knob it is quite soft.
    float dent = 0.10 * (uWarp + uTurbulence) + 0.45 * k0 * k0 * k0 * (0.35 * bass + 0.65 * kick);
    float swirl = drop * 2.6 * (k2 - 0.35);

    // ---- the eye ----
    float narrow = smoothstep(0.45, 1.0, uSceneView.x);
    float dist = mix(4.4, 1.9, k5) + 0.35 * sin(0.23 * T.y);
    dist = mix(dist, 1.12, 1.0 - exp(-0.60 * more)) * mix(1.38, 1.0, narrow) * (1.0 - 0.22 * uCamDolly);
    vec3 ro = dist * eye;
    vec3 ta = vec3(0.0, 0.05, 0.0);
    vec3 fw = normalize(ta - ro);
    // In the drop: the hollow in the middle.
    vec3 in_ = 0.06 * vec3(sin(0.5 * T.x), sin(0.41 * T.y), cos(0.37 * T.x));
    ro = mix(ro, in_, drop);
    // It looks past the balls, at where they touch, never square into one.
    fw = normalize(fw + drop * 0.75 * (e1 * cos(0.3 * T.x) + e2 * sin(0.3 * T.x)));
    vec3 rt = normalize(cross(vec3(0.0, 1.0, 0.0), fw));
    vec3 up = cross(fw, rt);
    uv = turn(0.35 * sin(0.2 * T.y) + drop * (0.9 + 0.2 * T.x)) * uv;
    float focal = uCamFocal * mix(1.0, mix(0.62, 0.32, k5), drop);
    vec3 rd = normalize(mat3(rt, up, fw) * (uCamBasis * vec3(uv, focal)));
    ro += 0.12 * (1.0 - drop) * (uCamPos.x * rt + uCamPos.y * up) / (1.0 + length(uCamPos.xy));
    float px = 2.0 / (uResolution.y * max(focal, 0.2));
    gFloor = drop < 0.5 ? -2.0 : 1.0;
    gLamp = normalize(vec3(0.5, 0.3 + 1.2 * clamp(SND_PITCH_HEIGHT, 0.0, 1.0), 0.4));

    // ---- bounce after bounce ----
    vec3 o = ro, d = rd;
    vec3 keep = vec3(1.0);
    vec3 col = vec3(0.0);
    float wide = 0.0;
    float spread = px;
    float deep = clamp(1.0 + 7.5 * k1 + 1.5 * uMorph + 1.5 * uFractal, 1.0, min(2.0 + uSteps / 11.0, float(GW_DEEP)));
    float n_ = 0.0;
    bool out_ = false;
    vec3 white = vec3(1.0, 0.97, 0.92);
    for (int i = 0; i <= GW_DEEP; i++) {
        float t = 1e3;
        int k = -1;
        for (int j = 0; j < GW_BALLS; j++) {
            vec3 e = o - gBall[j].xyz;
            float b = dot(e, d);
            float h = b * b - dot(e, e) + gBall[j].w * gBall[j].w;
            if (h <= 0.0) continue;
            h = -b - sqrt(h);
            if (h > 1e-3 && h < t) { t = h; k = j; }
        }
        if (k < 0) { out_ = true; break; }
        float on = clamp(deep - float(i), 0.0, 1.0);
        if (on <= 0.0) break;
        vec3 p = o + d * t;
        vec3 c0 = gBall[k].xyz;
        vec3 n = (p - c0) / gBall[k].w;
        wide += spread * t;
        float ndv = clamp(-dot(n, d), 0.02, 1.0);
        float f = float(k);
        float hue = f * 0.215 + 0.30;
        float note = max(sndChroma(f * 2.0), sndChroma(f * 2.0 + 1.0));
        vec3 dye = ink(hue + 0.10 * (1.0 - ndv));
        // Fine rings turned into the metal, about the line to the middle.
        float lat = acos(clamp(dot(n, -normalize(c0)), -1.0, 1.0));
        float g = abs(fract(lat * 5.5 - 0.3 * gRun) - 0.5) * 2.0;
        float groove = smoothstep(0.90, 0.99, g) * smoothstep(0.25, 0.05, wide * 6.0);
        float rim = pow(1.0 - ndv, 4.0);
        vec3 add = dye * (groove * (0.30 + 1.2 * note * note) + 0.05 + 0.55 * rim + 0.35 * note * note * (1.0 - ndv));
        float sp = max(dot(reflect(d, n), gLamp), 0.0);
        add += white * (pow(sp, 300.0) * 2.0 + pow(sp, 30.0) * 0.12);
        float w = (length(p) - gRing.x) * 1.8;
        add += dye * exp(-w * w) * gRing.y * 0.6;
        col += keep * add * mix(1.0, 0.7, min(float(i), 1.0));
        keep *= mix(vec3(0.90), 0.22 + 1.05 * dye, (0.05 + 0.85 * k3) * on) * (0.80 + 0.20 * ndv);
        // The mirror, and its twist.
        vec3 m = normalize(n + dent * sin(6.0 * p.yzx + gRun) + swirl * cross(normalize(c0), n));
        d = reflect(d, m);
        float a = twist * (1.0 - ndv);
        float cs = cos(a), sn = sin(a);
        d = d * cs + cross(m, d) * sn + m * dot(m, d) * (1.0 - cs);
        if (dot(d, n) < 0.02) d = normalize(d + n * (0.02 - dot(d, n)));
        spread = spread + 2.0 * wide / (gBall[k].w * ndv);
        o = p + n * 1e-3;
        n_ += on;
    }
    if (n_ < 0.5) {
        // Past the balls the way is bent, as by a heavy lens.
        float b = -dot(ro, rd);
        vec3 near = ro + rd * b;
        float r = length(near);
        d = normalize(rd - near / r * 0.55 / (r * r) * smoothstep(0.0, 1.0, b));
        o = near;
        spread *= 1.5;
    }
    vec3 far_ = world(o, d, min(spread, 1.0), min(0.25 * n_, 1.0));
    col += keep * far_ * (out_ ? 1.0 + 0.10 * n_ : 0.5);

    col = max(col, 0.0) * 1.6;
    float m = max(max(col.r, col.g), col.b);
    col *= (1.0 - exp(-1.5 * m)) / max(m, 1e-3);
    fragColor = vec4(grade(col), 1.0);
}

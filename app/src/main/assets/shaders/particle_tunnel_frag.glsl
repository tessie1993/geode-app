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

// Particle Tunnel: order in dust. Thousands of points of light, each on its closed curve, islands with islands round
// them, plane behind plane down to a bright far end.
//
// Fractal family: the orbits of Martin's Hopalong map and its kin, the maps that keep areas. Their points lie on nested
// closed curves; where a curve closes after n hops it breaks into a chain of n islands, and round the middle of every
// island the whole picture begins again. It is drawn here from the normal form of such a chain, a ring of pendulums:
// that gives every curve and every point exactly, three generations deep, with no stray dust.
//
// ---- audio ------------------------------------------------------------------
//
//   bass       swells the points and the light at the far end
//   mids       let the islands breathe
//   treble     the filaments under the points
//   kick       a wave of light runs round along all the curves
//   snare      a jolt of turn, each plane its own way
//   spectrum   lights the generations, lows the great rings and highs the smallest islands
//   hats       sparkle on the points
//   beat time  the points follow one another along the curves; each bar carries us a push deeper
//   build      with every bar rings split into chains of islands, and those split again; the planes close up
//   drop       the planes open into tubes of lace, one round the other, and we fly down between them, the points streaking
//   section    other colours
//
// ---- the six knobs ----------------------------------------------------------
//
//   0 PULSE    Drive         calm points .. points that swell with the bass, hard waves of light
//   1 TEXTURE  Dust          few great points on few curves .. fine dust on many
//   2 FLOW     Swirl         the planes wound one way .. plain .. wound the other
//   3 TONE     Colour        turns all the hues
//   4 BUILD    Islands       unbroken rings .. fat islands within islands
//   5 SPACE    Distance      planes close behind each other .. far apart
//
// Complexity (Morph) draws the points out along their curves, Warp and Turbulence bend the planes, Fractal splits more
// rings, Spawn makes larger points, Front layer lights the nearest planes, Back layer spreads the planes.
//
// Written from scratch from the textbook pendulum picture; no code was taken from any published shader.

#define PT_TAU 6.2831853
#define PT_TUBES 3
#define PT_LAYERS 11      // the tubes of the drop, then the planes
#define PT_DEEP 3

vec3 gInk[12];
float gTime;
float gSplit[PT_DEEP];  // how fat the islands of each generation are
float gLamp[PT_DEEP];   // and how the spectrum lights them
float gPoint;           // the size of a point
float gRows;            // curves on either side of a chain
float gCount;           // points from island to island
float gDash;            // how far points are drawn out along their curve
float gWave;            // the kick's wave: how far round it is, how strong
float gWaveK;
float gHat;
float gLine;

vec3 ptInk(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    vec3 x = vec3(0.0, 4.0, 8.0) - fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x.x + k), 0.0), b = max(1.0 - abs(x.y + k), 0.0), c = max(1.0 - abs(x.z + k), 0.0);
    a.x += max(-x.z - 3.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}
float ptHash(float n) { return fract(sin(n * 12.9898) * 43758.5453); }

/**
 * The lace at one place of a plane or a tube. at: which ring (its whole part) and where in it, and the angle round;
 * dr, dt: how both change across the surface; about: how many rings would fit inside the first; wider: 1 where rings
 * grow outward, 0 in a tube, where all are alike; px: a pixel there.
 */
vec4 ptLace(vec2 at, vec2 dr, vec2 dt, float about, float wider, float px, float id, float hue) {
    vec3 ink = vec3(0.0);
    float f = 0.0, u = 0.0, edge = 9.0, lamp = 0.0, turn = 0.0, deep = 0.0;
    vec2 df = vec2(1.0), du = vec2(1.0);
    float fade = 1.0;
    for (int k = 0; k < PT_DEEP; k++) {
        deep = float(k);
        float ring = floor(at.x);
        float y = clamp(2.0 * (at.x - ring) - 1.0, -0.998, 0.998);
        vec2 dy = 2.0 * dr;
        float h = ptHash(ring + 7.0 * id + 31.0 * deep);
        float n = max(floor(PT_TAU * (ring * wider + 0.5 + about) / 1.5 + 0.5) + (k == 0 ? floor(3.0 * h) - 1.0 : (ring < 0.5 ? 1.0 + floor(3.0 * h) : 0.0)), 3.0);
        float way = mod(ring + deep, 2.0) < 0.5 ? 1.0 : -1.0;
        float phi = n * at.y + PT_TAU * h + way * (0.55 + 0.4 * h) * gTime * (k == 0 ? 0.8 : 1.0);
        vec2 dphi = n * dt;
        float isle = floor(phi / PT_TAU + 0.5);
        float half_ = 0.5 * (phi - PT_TAU * isle);
        // The pendulum: y its speed, phi its angle. p is a round coordinate in the island: its rim lies at length 1.
        float A = gSplit[k];
        float c = sqrt(1.0 - y * y);
        vec2 p = vec2(c * sin(half_), y / sqrt(2.0 * A));
        vec2 dpx = 0.5 * c * cos(half_) * dphi - sin(half_) * y / c * dy, dpy = dy / sqrt(2.0 * A);
        float s = max(length(p), 1e-3);
        vec2 ds = (p.x * dpx + p.y * dpy) / s;
        vec2 da = (p.x * dpy - p.y * dpx) / (s * s);
        float a = atan(p.y, p.x);
        hue += 0.09 * mod(ring, 3.0) + (k == 0 ? 0.0 : 0.05 * mod(isle, 2.0));
        turn = at.y;
        lamp = gLamp[k];
        edge = abs(s - 1.0) / max(length(ds), 1e-4);
        if (s < 0.95) {
            hue += 0.21;
            if (k < PT_DEEP - 1) {
                // Within an island everything begins again.
                at = vec2(s / 0.95 * 2.0, a);
                dr = ds / 0.95 * 2.0;
                dt = da;
                about = 0.0;
                wider = 1.0;
                id += isle * 0.013;
                continue;
            }
            f = s * 2.0; df = 2.0 * ds;
            float many = 5.0 + 6.0 * floor(f);
            u = many * a / PT_TAU + 0.3 * gTime; du = many * da / PT_TAU;
        } else {
            float far_ = 1.0 / sqrt(2.0 * A);
            f = clamp((s - 1.0) / (far_ - 1.0), 0.0, 0.999) * gRows; df = ds * gRows / (far_ - 1.0);
            float past = y < 0.0 ? -1.0 : 1.0;
            u = gCount * phi / PT_TAU + past * (0.35 + 0.12 * floor(f)) * gTime + 0.5 * floor(f); du = gCount * dphi / PT_TAU;
        }
        break;
    }
    // Every curve lies in the middle of its row, every point in the middle of its place on it.
    float ldf = max(length(df), 1e-4);
    float gap = 1.0 / ldf;
    float step_ = 1.0 / max(abs(df.x * du.y - df.y * du.x) / ldf, 1e-4);
    float across = (fract(f) - 0.5) * gap;
    float along = (fract(u) - 0.5) * step_;
    float room = min(min(gap, step_), 0.16);
    float wave = 0.5 + 0.5 * cos(turn - gWave + 0.8 * deep);
    wave *= wave; wave *= wave;
    wave *= wave * gWaveK;
    float rad = gPoint * room * (1.0 + 0.5 * wave) * (0.8 + 0.4 * ptHash(floor(u) + 3.0 * floor(f)));
    // Round always: never cut off by the edge of its place.
    rad = min(rad, 0.42 * room);
    float d = length(vec2(across, max(abs(along) - min(0.3 * gDash * step_, 0.46 * step_ - rad), 0.0)));
    float seen = smoothstep(1.6, 4.5, room / px);
    float dot_ = smoothstep(rad + px, rad - px, d) * seen;
    float glow = exp(-d * d / (rad * rad * 5.0 + 1e-6)) * seen;
    float line = smoothstep(1.5 * px + 0.0015, 0.2 * px, abs(across)) * smoothstep(2.0, 6.0, gap / px);
    float rim = smoothstep(1.8 * px + 0.003, 0.3 * px, edge);
    ink = ptInk(hue);
    vec3 other = ptInk(hue + 0.33);
    float ball = clamp(1.0 - d * d / (rad * rad + 1e-6), 0.0, 1.0);
    vec3 col = ink * (0.65 + 0.9 * lamp + 1.6 * wave) * (0.45 + 0.75 * ball) * dot_;
    col += vec3(1.0, 0.96, 0.9) * dot_ * ball * ball * ball * (0.45 + 0.8 * gHat);
    col += ink * glow * (0.05 + 0.16 * lamp + 0.4 * wave);
    col += other * line * (0.07 + 0.5 * gLine + 0.7 * wave);
    col += ptInk(hue + 0.12) * rim * (0.22 + 0.5 * lamp + 0.8 * wave);
    // Too fine to draw: the mean of it all.
    col += ink * (1.0 - seen) * (0.045 + 0.07 * lamp);
    return vec4(col, max(max(dot_, 0.55 * rim), 0.35 * line));
}

vec3 ptFlow(vec3 w) {
    for (int i = 0; i < 3; i++) w += 0.55 * sin(w.yzx * (1.4 + 0.45 * float(i)) + vec3(0.0, 1.9, 4.0) + (i == 1 ? -0.13 : 0.17) * gTime);
    float v = w.x + 0.8 * w.y - 0.7 * w.z;
    float e = 0.5 + 0.5 * sin(PT_TAU * v);
    return ptInk(0.27 + 0.12 * v) * (0.03 + 0.20 * e * e);
}

/** The way the tunnel winds. */
vec2 ptPath(float z) {
    return vec2(0.75 * sin(0.33 * z) + 0.3 * sin(0.71 * z + 1.0), 0.6 * cos(0.29 * z) + 0.25 * sin(0.57 * z));
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    float live = 1.0 - neonQuiet();
    float kick = min(neonKick(), 1.0) * live;
    float snare = min(sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)), 1.0) * live;
    float hat = min(neonSparkle(), 1.0) * live;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2);
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2);
    float treb = clamp(sndLevel(SND_TREBLE_ATT), 0.0, 1.0);
    vec3 clock = uSoundTimeSped;
    float into = smoothstep(0.0, 0.9, clamp(SND_BAR_PHASE, 0.0, 1.0));
    float bars = mod(SND_BAR_COUNT, 600.0) + into;
    float climb = SND_CLIMB;
    float drop = SND_IN_DROP;
    float sect = SND_SECTION_GLIDE;
    float pulse = 2.0 * k0;
    gTime = clock.x + 0.6 * clock.y;

    float tone = 0.8 * (k3 - 0.5) + 1.15 + 0.09 * cos(2.6 + 2.2 * sect + 0.45 * climb + 0.035 * clock.y + 0.5 * SND_CHORD_HUE);
    for (int i = 0; i < 12; i++) {
        float x = float(i) / 12.0;
        float t = tone + 0.31 * sin(PT_TAU * x);
        vec3 c = 0.5 + 0.5 * cos(PT_TAU * (vec3(0.0, 0.32, 0.65) + t));
        c = neonPal(mix(c, c * c * 1.35, 0.65), t);
        gInk[i] = mix(vec3(dot(c, vec3(0.3, 0.5, 0.2))), c, 0.88);
    }

    float c1 = clamp(climb, 0.0, 1.0), c2 = clamp(climb - 1.0, 0.0, 1.0), c3 = clamp(climb - 2.0, 0.0, 1.0);
    // Rings split into chains of islands, generation after generation.
    float fat = mix(0.12, 1.75, k4) * (1.0 + 0.35 * (mids - 0.4)), more = 0.12 * clamp(uFractal, 0.0, 1.0);
    gSplit[0] = clamp((0.20 + 0.07 * sin(0.37 * clock.x) + 0.06 * c1 + 0.08 * drop) * fat + more, 0.012, 0.36);
    gSplit[1] = clamp((0.17 + 0.08 * c1 + 0.08 * drop + 0.04 * sin(0.5 * clock.y)) * fat + more, 0.012, 0.34);
    gSplit[2] = clamp((0.02 + 0.10 * c2 + 0.14 * c3 + 0.16 * drop) * fat + more, 0.012, 0.32);
    for (int i = 0; i < PT_DEEP; i++) gLamp[i] = sndSpectrum(0.06 + 0.27 * float(i)) * live;
    gRows = 1.0 + floor(3.99 * k1);
    gCount = 3.0 + floor(5.99 * k1);
    gPoint = 0.30 * mix(1.15, 0.85, k1) * (0.85 + 0.35 * pulse * bass) * (1.0 + 0.4 * clamp(uSpawn, 0.0, 1.0));
    gDash = clamp(0.9 * neonForm() + 0.75 * drop * (0.5 + 0.5 * kick), 0.0, 1.2);
    gWave = PT_TAU * 1.2 * (1.0 - sqrt(kick));
    gWaveK = pulse * smoothstep(0.02, 0.35, kick);
    gHat = hat;
    gLine = 0.35 * treb;

    float gap = mix(0.55, 1.5, k5) * (1.0 + 0.3 * uBackLayer) * mix(1.0, 0.72, max(c2, drop));
    float travel = 0.26 * clock.x + 0.10 * clock.y + 0.30 * bars;
    float fly = 1.6 * clock.x + 0.8 * clock.y + 1.2 * bars;
    float whole = floor(travel), fr = travel - whole;
    float bendy = 0.10 * neonFlow() + 0.10 * neonChaos();
    float narrow = clamp(uSceneView.x, 0.42, 1.0);
    float focal = uCamFocal * mix(0.95, 0.70, drop) * mix(0.8, 1.0, narrow);
    float yaw = 0.34 * sin(0.31 * clock.x + 1.4 * drop), pit = 0.27 * sin(0.23 * clock.x + 1.3);
    vec3 rd = uCamBasis * vec3(uv, focal);
    rd = vec3(rd.x * cos(yaw) + rd.z * sin(yaw), rd.y, rd.z * cos(yaw) - rd.x * sin(yaw));
    rd = normalize(vec3(rd.x, rd.y * cos(pit) + rd.z * sin(pit), rd.z * cos(pit) - rd.y * sin(pit)));
    float px = 1.0 / (uResolution.y * max(focal, 0.2));
    vec2 eye = 0.3 * clamp(uCamPos.xy, -1.5, 1.5);
    float ways = 0.9 * travel;
    vec2 here = ptPath(ways) + eye;

    vec3 dawn = mix(ptInk(0.08), vec3(1.0, 0.93, 0.85), 0.5);
    vec2 bow = 0.34 * vec2(sin(0.31 * clock.x + 1.0), cos(0.23 * clock.x));

    vec3 col = vec3(0.0);
    float clear_ = 1.0;
    int last = PT_TUBES + int(clamp(uSteps / 12.0, 4.0, float(PT_LAYERS - PT_TUBES)));
    float planes = float(last - PT_TUBES);
    for (int i = min(int(uLife), 0); i < PT_LAYERS; i++) {
        if (i >= last || clear_ < 0.03) break;
        bool tube = i < PT_TUBES;
        if (tube ? drop < 0.01 : drop > 0.99) continue;
        float k = float(tube ? i : i - PT_TUBES);
        float id = tube ? 40.0 + k : whole + k;
        float h = ptHash(id);
        float side = mod(id, 2.0) < 0.5 ? 1.0 : -1.0;
        float show, t, about, away, late;
        vec2 at, dr, dt;
        if (tube) {
            // A tube that bows to one side: look for where the ray has gone R from its middle.
            float R = 0.70 + 0.65 * k;
            t = R / (length(rd.xy) + 0.6 * length(bow) + 0.02);
            float z = 0.0;
            vec2 q = vec2(0.0);
            for (int j = 0; j < 6; j++) {
                z = max(rd.z * t, 0.0);
                q = rd.xy * t - bow * z * z / (5.0 + z);
                vec2 dq = rd.xy - bow * max(rd.z, 0.0) * z * (z + 10.0) / ((5.0 + z) * (5.0 + z));
                float len = max(length(q), 1e-4);
                if (j < 5) t += clamp((R - len) / max(dot(q, dq) / len, 0.02), -0.4 * t, 3.0);
            }
            float wide = 0.62 + 0.10 * k;
            at = vec2((rd.z * t + fly * (1.0 - 0.18 * k)) / wide, atan(q.y, q.x) + side * 0.12 * gTime + (k2 - 0.5) * 0.7 * rd.z * t);
            dr = vec2(1.0 / wide, 0.0);
            dt = vec2((k2 - 0.5) * 0.7, 1.0 / R);
            about = R / wide;
            late = smoothstep(2.5, 8.0, z);
            show = drop * smoothstep(9.0, 5.0, z) * smoothstep(-0.1, 0.25, rd.z);
            away = t / max(length(rd.xy), 0.08) * 0.75;
        } else {
            float zi = (k + 1.0 - fr) * gap;
            t = zi / max(rd.z, 0.05);
            if (rd.z < 0.05) continue;
            vec2 q = rd.xy * t - (ptPath(ways + 0.9 * (k + 1.0 - fr)) - here);
            q += bendy * sin(3.0 * q.yx + 0.5 * gTime);
            float r = max(length(q), 1e-3);
            // Each plane is a wide ring; through its open middle we see the next. At the drop the middle opens past us.
            float hole = 0.30 + 0.14 * h + 3.0 * drop * drop, wide = 0.40 + 0.08 * h;
            at = vec2((r - hole) / wide, atan(q.y, q.x) + side * (0.09 * gTime + 0.10 * bars) + 0.15 * snare * side + (k2 - 0.5) * 2.2 * r);
            dr = q / r / wide;
            dt = vec2(-q.y, q.x) / (r * r) + (k2 - 0.5) * 2.2 * q / r;
            about = floor(0.37 / 0.44 * 2.0 + 0.5) * 0.5;
            show = (1.0 - drop) * smoothstep(0.0, 0.03, r - hole) * smoothstep(0.25, 0.9, zi / gap) * smoothstep(planes, planes - 1.3, k + 1.0 - fr);
            away = t / max(rd.z, 0.4);
            late = 0.04 * k;
        }
        if (show < 0.005) continue;
        float hue = 0.37 * id + 0.02 * gTime;
        vec4 lace = ptLace(at, dr, dt, about, tube ? 0.0 : 1.0, px * away, id, hue);
        float fog = exp(-(tube ? 0.20 : 0.16) * t);
        col += clear_ * show * lace.rgb * (0.25 + 1.1 * fog) * (k < 1.5 ? 1.0 + 0.4 * uFrontLayer : 1.0);
        // Far off, all is lit by the end of the way. Dark glass between, and a faint light in the air behind it.
        col += clear_ * show * dawn * late * 0.38 * (0.7 + 0.5 * bass);
        col += clear_ * show * ptInk(hue + 0.5) * 0.035 * (1.0 + bass);
        clear_ *= 1.0 - show * max(lace.a, tube ? 0.62 : 0.68);
    }
    col += clear_ * ptFlow(rd * 1.3 + vec3(0.0, 0.0, 0.1 * travel));
    // Down the mouth of the drop ring stands within ring, each a string of points, coming at us without end.
    if (drop > 0.01) {
        float come = 0.45 * fly, first = floor(come);
        vec2 dir = rd.xy / max(rd.z, 0.05);
        for (int i = 0; i < 9; i++) {
            float x = float(i) + 1.0 - (come - first);
            float z = 3.6 * exp2(0.42 * x);
            vec2 q = dir - bow * z / (5.0 + z);
            float R = 0.70 / z, wide = 1.4 * px / max(rd.z, 0.3);
            float d = abs(length(q) - R);
            float who = first + float(i);
            float a = (atan(q.y, q.x) / PT_TAU + 0.02 * gTime * (mod(who, 2.0) < 0.5 ? 1.0 : -1.0)) * 24.0;
            float dot_ = length(vec2(d, (abs(fract(a) - 0.5)) * PT_TAU * R / 24.0));
            float there = drop * smoothstep(0.0, 2.0, x) * smoothstep(9.0, 6.0, x) * step(0.05, rd.z);
            vec3 ink = ptInk(0.13 * who + 0.02 * gTime);
            col += there * ink * (0.55 * smoothstep(wide + 0.03 * R, 0.0, d) + 1.1 * smoothstep(0.075 * R + wide, 0.045 * R, dot_));
            clear_ *= 1.0 - 0.5 * there * smoothstep(0.075 * R + wide, 0.045 * R, dot_);
        }
    }
    // The bright far end.
    vec2 end_ = mix((ptPath(ways + 0.6 * planes) - here) / (0.67 * planes * gap), bow * 0.85, drop);
    float off = length(rd.xy / max(rd.z, 0.05) - end_);
    col += dawn * (0.8 + 0.6 * bass) * (0.25 * exp(-7.0 * off) + clear_ * (0.12 * drop + 1.2 * exp(-(6.0 + 5.0 * drop) * off)) + 0.10 * exp(-3.0 * off));
    col *= 1.0 - 0.18 * smoothstep(0.7, 2.0, length(uv));
    col /= 1.0 + 0.40 * max(col.r, max(col.g, col.b));
    fragColor = vec4(neonFinish(col, 1.4 * neonGlow()), 1.0);
}

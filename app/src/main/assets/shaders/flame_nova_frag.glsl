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
//#include lib_flame

// Flame Nova: a star caught in the act of exploding, whose arms never stop budding.
//
// Fractal family: the Nova fractal, Newton's method with its step relaxed and pushed a little off course each time.
//
// Every direction from the star is a point of the complex plane (nvPlane), and how far the nova iteration has to travel
// from there before it settles (nvTravel) is how far the star is thrown out that way. So the arms are the fractal's own
// chains of buds, buds upon buds, and between them lie the still basins, where one sees down to the fire. The roots
// Newton looks for stand in a ring, and each has a weight, so a new arm can grow in from nothing: three-armed, four-armed,
// seven-armed without a cut. What lies all round it is the same plane, on the inside of the front that went before.
// In the drop the front goes over us: the arms run out until they meet its inner wall and we hang between them, looking
// down the axis into the core.
//
//   kick     a ring runs out through the arms and into the wall
//   bass     the size of the star
//   snare    knocks the fractal's constant aside, so every bud jumps and settles
//   mids     wind the basins into spirals
//   hats     the contour lines glint
//   notes    each arm has a note and lights while it sounds
//   build    a new arm or so every bar, and all of them longer, till they come past us on every side
//   drop     inside out, breathing wider and closer bar by bar
//   bars     the star rolls about the line of sight and sways, one of its fires always turned our way
//
// Knobs: 0 how hard all that hits, 1 how deep the fractal is cut and engraved, 2 straight arms to a whirl, 3 the colours and
// how much of the core is fire, 4 a bare core to long arms, 5 far off to inside the front.
// Morph moves the constant out to wilder sets, Warp shears the arms round the axis, Turbulence ripples them.

#define NV_TAU 6.2831853
#define NV_ROOTS 7
#define NV_ITERS 15
#define NV_COARSE 4
#define NV_MARCH 40

float gT;
float gArms;     // how many roots, a fraction being one that is still coming
vec2 gRelax;     // the step's relaxation, complex: its turn makes the basins spirals
float gBody;     // the star's size, and its arms' reach in the same measure
float gReach;
float gWall;     // the old front's radius
float gFront;    // where the kick's ring has got to
float gSide;     // what nvMap found nearer: 0 the star, 1 the front
float gHigh;     // and how far out along an arm
vec3 gEye;
float gPole;
float gCarve;    // how deep the front's inner wall is cut; 0 while it is only the sky
vec2 gSeed;
vec2 gRoot[NV_ROOTS];
float gHeft[NV_ROOTS];
float gNote[NV_ROOTS];
float gShear;
float gRough;
float gFine;
float gBeads;
float gHue;
float gKick;
float gHat;
float gIters;

mat2 nvRot(float a) {
    float c = cos(a), s = sin(a);
    return mat2(c, s, -s, c);
}
vec2 nvMul(vec2 a, vec2 b) { return vec2(a.x * b.x - a.y * b.y, a.x * b.y + a.y * b.x); }
vec2 nvDiv(vec2 a, vec2 b) { return vec2(a.x * b.x + a.y * b.y, a.y * b.x - a.x * b.y) / max(dot(b, b), 1e-9); }

struct Nova {
    float v;      // how far the point travelled before it settled: large along the fractal's own edge
    vec2 g;       // the slope of v
    float who;    // which root it fell to, smooth
    float bead;   // nearness to a node, in units of the local size
    float note;   // how loud the note of that root sounds
    float comb;   // which way it travelled, averaged: rays through every bud
};

/** The nova step at z: z - R / (sum of w / (z - root)) + c, the weights letting roots come and go. */
void nvStep(vec2 z, out vec2 A, out vec2 B) {
    A = vec2(0.0);
    B = vec2(0.0);
    for (int i = 0; i < NV_ROOTS; i++) {
        if (gHeft[i] <= 0.0) break;
        vec2 e = z - gRoot[i];
        vec2 inv = vec2(e.x, -e.y) / max(dot(e, e), 1e-6);
        A += gHeft[i] * inv;
        B += gHeft[i] * nvMul(inv, inv);
    }
}

/** The travel alone, a few steps of it: the shape of the body. */
float nvTravel(vec2 z, vec2 c) {
    float v = 0.0;
    for (int n = 0; n < NV_COARSE; n++) {
        vec2 A = vec2(0.0);
        for (int i = 0; i < NV_ROOTS; i++) {
            if (gHeft[i] <= 0.0) break;
            vec2 e = z - gRoot[i];
            A += gHeft[i] * vec2(e.x, -e.y) / max(dot(e, e), 1e-6);
        }
        vec2 by = c - nvMul(gRelax, vec2(A.x, -A.y)) / max(dot(A, A), 1e-6);
        v += 1.0 - exp(-1.7 * length(by));
        z += by;
    }
    return v;
}

Nova nvField(vec2 z, float iters, vec2 c) {
    Nova o;
    o.v = 0.0;
    o.g = vec2(0.0);
    o.bead = 1.0;
    o.comb = 0.0;
    vec2 d = vec2(1.0, 0.0);
    for (int n = 0; n < NV_ITERS; n++) {
        float share = clamp(iters - float(n), 0.0, 1.0);
        if (share <= 0.0) break;
        vec2 A;
        vec2 B;
        nvStep(z, A, B);
        vec2 stepBy = c - nvMul(gRelax, vec2(A.x, -A.y)) / max(dot(A, A), 1e-6);
        vec2 dD = -nvMul(gRelax, nvMul(nvDiv(B, nvMul(A, A)), d));
        float l = length(stepBy);
        o.bead = min(o.bead, 6.0 * length(A) / max(length(B), 1e-6));
        float e = exp(-1.7 * l);
        float ang = l > 1e-6 ? atan(stepBy.y, stepBy.x) : 0.0;
        o.comb += share * (1.0 - e) * sin(3.0 * ang + 0.6 * gT);
        o.v += share * (1.0 - e);
        o.g += share * 1.7 * e * nvMul(stepBy, vec2(dD.x, -dD.y)) / max(l, 1e-5);
        z += stepBy;
        d += dD;
        if (l < 0.004) break;
    }
    o.who = 0.0;
    o.note = 0.0;
    float sum = 0.0;
    for (int i = 0; i < NV_ROOTS; i++) {
        if (gHeft[i] <= 0.0) break;
        vec2 e = z - gRoot[i];
        float w = gHeft[i] / (dot(e, e) * dot(e, e) + 1e-3);
        o.who += w * (0.5 + 0.5 * sin(float(i) * 2.4));
        o.note += w * gNote[i];
        sum += w;
    }
    o.who /= max(sum, 1e-5);
    o.note /= max(sum, 1e-5);
    return o;
}

vec3 nvInk(float t) {
    vec3 c = clamp(pal(t + gHue), 0.0, 1.0);
    return c * c * (1.45 - 0.45 * c);
}

/** The complex plane seen from the star: a direction, as a point of it (stereographic), and the size of it there. */
vec2 nvPlane(vec3 p, out float size) {
    vec3 q = normalize(p);
    if (gRough > 0.0) q = normalize(q + gRough * sin(4.0 * q.yzx + 1.7 * sin(5.0 * q.zxy + 0.3 * gT) + 0.4 * gT));
    float rho = max(length(q.xy), 1e-4);
    float lat = log((1.0 + abs(q.z)) / rho) * sign(q.z);
    float m = exp(lat);
    size = m / rho;
    // Sheared along the way from pole to pole: the arms lean into a whirl.
    float a = gShear * clamp(lat, -3.0, 3.0);
    vec2 e = q.xy / rho;
    return m * vec2(cos(a) * e.x - sin(a) * e.y, sin(a) * e.x + cos(a) * e.y);
}

/**
 * Distance to the star and to the front that went before it: one reading of the fractal in p's direction raises
 * the star's arms and hangs the front's inner wall. gSide says which is nearer.
 */
float nvMap(vec3 p) {
    float size;
    vec2 z = nvPlane(p, size);
    float r = length(p);
    float v = nvTravel(z, gSeed);
    float s = v / float(NV_COARSE);
    s = mix(s * s, s, 0.25);
    // The two poles stay low, open down to the core.
    s *= 1.0 - gPole * smoothstep(0.72, 1.0, abs(p.z) / r);
    float ring = gKick * 0.22 * exp(-pow((r - gFront) * 1.6, 2.0));
    float star = r - gBody * (0.34 + gReach * s + ring);
    float wall = gWall * (1.12 - gCarve * (0.45 * s + 0.5 * ring)) - r;
    gSide = step(wall, star);
    gHigh = s;
    return max(min(star, wall), 0.42 - distance(p, gEye));
}

/** One surface of the fractal: relief, contour lines, rays and beads. w is the pixel in the plane's units. */
vec3 nvSkin(Nova o, float w, float hue, float dens, float light, float shine) {
    float slope = length(o.g);
    float blur = clamp(w * slope, 0.0, 4.0) * dens;
    float keep = smoothstep(0.8, 0.12, blur);
    float f = (o.v + 0.45 * o.comb) * dens - 0.35 * gT;
    float ld = abs(fract(f) - 0.5);
    float lw = min(0.035, 3.5 * blur + 0.004);
    float line = (1.0 - smoothstep(lw, 1.5 * lw + 1.5 * blur, ld)) * keep;
    float h = hue + 0.018 * o.v + 0.06 * o.who;
    vec3 a = nvInk(h);
    float wave = 0.5 + 0.5 * sin(NV_TAU * f) * keep;
    vec3 c = mix(a * 0.16, mix(nvInk(h + 0.08), a, 0.3) * 1.1, wave * wave * wave) * light;
    c += line * mix(nvInk(h + 0.14), vec3(1.0, 0.95, 0.9), 0.35) * (0.15 + 0.9 * light + 1.0 * gHat);
    c += a * o.note * (0.3 + wave) * 0.7 * light;
    // engraved finer still, where there is room for it
    float fine = abs(fract(f * 5.0) - 0.5);
    c *= 1.0 - gFine * (1.0 - smoothstep(0.08, 0.14 + 8.0 * blur, fine)) * smoothstep(0.16, 0.03, blur);
    c += smoothstep(0.14, 0.03, o.bead) * keep * mix(nvInk(h + 0.5), vec3(1.0, 0.9, 0.7), 0.5) * gBeads;
    c += shine * mix(nvInk(h - 0.15), vec3(1.0), 0.3);
    return c;
}

void main() {
    vec2 uv = growBirths2(view());
    // the knobs, -1..1 off their rest
    float kPulse = 2.0 * clamp(uKnob[0], 0.0, 1.0);
    float kFine = 2.0 * neonKnob(1);
    float kFlow = 2.0 * neonKnob(2);
    float kTone = 2.0 * neonKnob(3);
    float kReach = 2.0 * neonKnob(4);
    float kSpace = 2.0 * neonKnob(5);
    float en = clamp(uIntensity, 0.0, 1.6) * kPulse;
    gT = 0.55 * uSoundTimeSped.x + 0.45 * uSoundTimeSped.y;
    gKick = clamp(sndShaped(SND_KICK_ENV) * en, 0.0, 1.8);
    gHat = clamp(sndShaped(SND_HAT_ENV) * en, 0.0, 1.5);
    float snare = clamp(sndShaped(SND_SNARE_ENV) * en, 0.0, 1.5);
    float bass = clamp(0.5 * SND_BASS_ATT * uSoundDrive, 0.0, 1.4) * kPulse;
    float mid = clamp(sndShaped(SND_MIDDLE), 0.0, 1.3) * kPulse;
    float st = floor(SND_SECTION_STATE + 0.5);
    float x = SND_SECTION_BARS + SND_BAR_PHASE;
    float ease = smoothstep(0.0, 0.42, SND_BAR_PHASE);
    float S = SND_BAR_COUNT + ease;
    float climb = st == 2.0 ? SND_SECTION_BARS + ease : 0.0;
    float built = climb / (climb + 2.6);
    // The drop never opens quite all the way: it breathes between half open and nearly inside out, bar by bar.
    float drop = st == 3.0 ? smoothstep(0.0, 0.7, x) * (0.66 + 0.18 * sin(1.3 * S)) : 0.0;
    // The last knob brings the front in on us whatever the song does.
    drop = max(drop, smoothstep(0.0, 1.0, kSpace));
    float sect = floor(SND_SECTION_ID + 0.5);

    gHue = 0.007 * gT + 0.05 * sect - 0.02 * drop + 0.30 * kTone;
    float arms = mix(4.4 + 0.8 * sin(0.21 * gT) + 2.4 * built, 5.4 + 1.3 * sin(1.7 * S), drop);
    gArms = clamp(arms + 1.6 * kReach, 2.4, 7.0);
    for (int i = 0; i < NV_ROOTS; i++) {
        float a = NV_TAU * float(i) / gArms;
        gRoot[i] = vec2(cos(a), sin(a));
        gHeft[i] = clamp(gArms - float(i), 0.0, 1.0);
        float n = sndChroma(float(i) * 5.0);
        gNote[i] = n * n * uSoundDrive;
    }
    float flow = neonFlow();
    gRelax = vec2(1.0 + 0.3 * sin(0.17 * gT), 0.45 * sin(0.11 * gT + 1.0) + 0.20 * mid + 0.55 * kFlow);
    gShear = 0.35 * sin(0.4 * S) * built + 0.9 * flow + 0.75 * kFlow;
    gRough = 0.14 * neonChaos();
    float jolt = 2.1 * SND_SNARE_TOGGLE + 0.7;
    gSeed = (0.30 + 0.30 * neonForm() + 0.22 * drop) * vec2(cos(0.13 * gT), sin(0.19 * gT)) + 0.16 * snare * vec2(cos(jolt), sin(jolt));
    gIters = clamp(11.0 + 5.0 * kFine, 5.0, float(NV_ITERS));
    gFine = clamp(0.5 + 0.5 * kFine, 0.0, 0.85);
    gBeads = 0.8 * (1.0 - 0.8 * drop) * (1.0 + kFine);
    gBody = 1.25 * (1.0 + 0.10 * bass + 0.15 * built) * (1.0 - 0.4 * drop);
    gReach = mix(1.0 + 2.3 * built, 3.2, drop) * (kReach > 0.0 ? 1.0 + 0.22 * kReach : 1.0 + 0.72 * kReach);
    gWall = mix(6.0, 3.7, drop);
    gCarve = drop;
    gPole = mix(0.86, 0.95, drop);
    gFront = (1.0 - min(gKick, 1.0)) * 4.0;

    float narrow = min(uSceneView.x, 1.0);
    vec3 rd = camRayDir(uv);
    float far = mix(3.3 + 0.7 * sin(1.1 * S), 2.35, drop) * (1.0 - 0.75 * min(kSpace, 0.0)) / pow(narrow, 0.6);
    // One of its still places always looks our way, so we see down to the fire with the arms coming at us all round it;
    // it sways, and the whole star rolls about the line of sight. In the drop we swing over its pole instead.
    float lon = 0.30 * sin(0.70 * S) + 0.10 * sin(0.3 * gT);
    float lat = mix(0.28 * sin(0.95 * S + 0.8), 1.40 + 0.14 * sin(0.9 * S), drop);
    vec3 so = vec3(cos(lat) * cos(lon), cos(lat) * sin(lon), sin(lat));
    vec3 east = vec3(-sin(lon), cos(lon), 0.0);
    vec3 north = cross(so, east);
    rd.xy = nvRot(0.30 * S + 0.5 * sin(0.4 * S)) * rd.xy;
    vec3 sd = east * rd.x + north * rd.y - so * rd.z;
    vec3 sun = normalize(so + 0.9 * north + 0.7 * east);
    so *= far;

    float px = 2.0 / (uResolution.y * uCamFocal);
    gEye = so;
    float t = 0.05;
    // Between the star and the front there is nothing: the ray is carried over it.
    float bb = dot(so, sd);
    float cc = dot(so, so);
    float outer = gBody * (0.34 + gReach + 0.22 * gKick);
    float inner = gWall * (1.12 - gCarve * (0.45 + 0.11 * gKick));
    float hs = bb * bb - cc + outer * outer;
    float tIn = hs > 0.0 ? -bb - sqrt(hs) : 1e3;
    float tOut = hs > 0.0 ? -bb + sqrt(hs) : -1.0;
    float tWall = -bb + sqrt(max(bb * bb - cc + inner * inner, 0.0));
    if (outer < inner) t = max(tIn < tWall ? tIn : tWall, t);
    float n = floor(uSteps * 0.32);
    float near = 1e3;
    float hit = 0.0;
    float pace = mix(0.45, 0.38, drop);
    for (int i = 0; i < NV_MARCH; i++) {
        if (float(i) >= n) break;
        if (outer < inner && t > tOut) {
            t = max(t, tWall);
            if (gCarve <= 0.0) { gSide = 1.0; gHigh = 0.5; break; }
        }
        vec3 p = so + sd * t;
        float e = nvMap(p);
        if (gSide < 0.5) near = min(near, e / t);
        if (e < 0.004 * t) { hit = 1.0; break; }
        t += clamp(pace * e, 0.010, 1.4);
    }
    vec3 col;
    {
        vec3 p = so + sd * t;
        float side = gSide;
        float high = gHigh;
        float size;
        vec2 z = nvPlane(p, size);
        float r = length(p);
        Nova o = nvField(z, side > 0.5 && gCarve <= 0.0 ? 7.0 : gIters, gSeed);
        vec3 nrm = vec3(0.0);
        float eps = 0.004 + 1.5 * px * t;
        for (int i = side > 0.5 && gCarve <= 0.0 ? 4 : 0; i < 4; i++) {
            vec3 e = 0.5773 * (2.0 * vec3(float(((i + 3) >> 1) & 1), float((i >> 1) & 1), float(i & 1)) - 1.0);
            nrm += e * nvMap(p + e * eps);
        }
        nrm = normalize(nrm - 1e-4 * p);
        float dif = clamp(dot(nrm, sun), 0.0, 1.0);
        float rimL = pow(1.0 - clamp(-dot(nrm, sd), 0.0, 1.0), 3.0);
        float spec = pow(clamp(dot(reflect(sd, nrm), sun), 0.0, 1.0), 14.0);
        float w = px * t / r * size / max(-dot(nrm, sd), 0.25);
        if (side < 0.5) {
            float occ = smoothstep(0.10, 0.50, high);
            float film = 0.10 * dot(nrm, sd) + 0.20 * high;
            col = nvSkin(o, w, -0.06 + film, mix(0.8, 1.5, drop), (0.22 + 1.25 * dif + 0.7 * rimL) * (0.35 + 0.65 * occ), (0.9 * spec + 0.25 * rimL) * occ);
            // the fire it is thrown from shows down between the arms
            float still = smoothstep(0.7, 0.1, 0.8 * w * length(o.g));
            float f = mix(0.3, fract((o.v + 0.45 * o.comb) * 0.8 - 0.35 * gT), still);
            vec3 fire = mix(vec3(0.75, 0.05, 0.12), vec3(1.0, 0.72, 0.22), smoothstep(0.2, 0.5, abs(f - 0.5)));
            fire = mix(fire, nvInk(-0.25 + 0.2 * f), 0.15 + 0.75 * abs(kTone));
            col = mix(fire * fire * (0.8 + 1.6 * abs(f - 0.5) * 2.0), col, occ);
        } else {
            float back = 0.25 + 0.75 * clamp(-dot(nrm, normalize(p)), 0.0, 1.0);
            float deep = 0.30 + 0.9 * high;
            col = nvSkin(o, w, mix(-0.06, -0.14, drop), mix(0.9, 1.5, drop), back * deep, 0.2 * rimL * drop) * mix(0.42, 0.85, drop);
        }
    }
    col += mix(vec3(1.0, 0.6, 0.3), nvInk(-0.1), 0.5) * 0.55 * exp(-11.0 * near) * (1.0 - hit) * (1.0 - drop);
    col = max(mix(vec3(dot(col, vec3(0.3, 0.59, 0.11))), col, 1.3), 0.0);
    col = 1.0 - exp(-1.4 * col);
    fragColor = vec4(grade(col), 1.0);
}

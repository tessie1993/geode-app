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
//#include lib_dive

// Dive Helix: a flight down the inside of a spring that is wound from springs that are wound from springs.
//
// Family: the coiled coil, a helix whose thread is a helix whose thread is a helix.
//
// THE COIL. One step does it all (hxWind): find the nearest of n threads wound round an axis, then take the thread as the
// new axis, with how far out, how far across and how far along as the new three coordinates. Three steps make three
// great cables round the way ahead, four coils in each, three cords in each of those, and a painted twist on every cord.
// The radii and the windings are plain numbers, so a cable goes from rope to spring to open flower without a seam.
// THE FLIGHT runs along the heart of one cable, out through its coils, and between all three.
// THE FAR WALL is a coil too, the greatest: everything here is inside one more thread, drawn flat on a shell.
//
// ---- audio ------------------------------------------------------------------
//
//   notes        twelve coils, twelve notes: the core of each lights when its note sounds
//   bass         the coils swell and stretch like springs
//   kick         a bulge runs away down every cable and over the far wall
//   snare        the cords spring apart
//   mids         writhe the cables
//   hats         glint along the cords
//   build        a turn tighter with every bar: the cables close in, the coils narrow, the eye is drawn into the heart
//   drop         it lets go: the great winding reverses, coils burst open and mesh, and we fall down the middle of all three
//   section      other colours, another winding
//
// ---- controls ---------------------------------------------------------------
//
//   PULSE    Spring         how far bass, kick and snare stretch it
//   TEXTURE  Cords          smooth cables .. coils of coils, every cord wound with fine thread
//   FLOW     Writhe         a true, straight winding .. cables that snake
//   TONE     Enamel         matt to oily, and through the colours
//   BUILD    Openness       tight rope .. wide open springs
//   SPACE    Way out        in the heart of one cable .. out between all of them
//
// Speed runs the clocks. Morph unwinds the great coil, Warp and Turbulence make it writhe, Spawn strings more pearls on
// the cores, Fractal winds the cords finer, Front layer the coils' width, Back layer the far wall, Detail the search.
//
// Written from scratch; no code was taken from any published shader.

#define HX_TAU 6.2831853
#define HX_STEPS 100
#define HX_INKS 12
#define HX_N0 3.0
#define HX_N1 4.0
#define HX_N2 3.0

vec3 gInk[HX_INKS];
float gR0, gK0, gP0;   // the three windings: how wide, how tight, how far run
float gR1, gK1, gP1;
float gR2, gK2, gP2;
float gCord;           // a cord's own thickness
float gCore;
float gPearl;
float gSway, gSwayAt;
float gRingAt, gRingOn;
float gWild;
vec3 gEye;

// What the field last found.
vec3 gId;              // which cable, coil, cord; a core is cord -1
vec3 gC1, gC2, gC3;    // the point as each winding sees it

mat2 hxTurn(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0), c = max(1.0 - abs(x - 8.0 - k), 0.0);
    a.x += max(x - 11.0, 0.0);
    a = a * a * (3.0 - 2.0 * a);
    b = b * b * (3.0 - 2.0 * b);
    c = c * c * (3.0 - 2.0 * c);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}

/** The nearest of n threads wound round the z axis: out from it, across it, along it, and which one. */
vec4 hxWind(vec3 q, float R, float n, float k, float ph, inout float slack) {
    float m = HX_TAU / n;
    float a = atan(q.y, q.x) - k * q.z - ph;
    float id = floor(a / m + 0.5);
    a -= id * m;
    float c = inversesqrt(1.0 + R * R * k * k);
    float r = length(q.xy);
    slack *= max(1.0, c * sqrt(1.0 + r * r * k * k));
    return vec4(r * cos(a) - R, r * sin(a) * c, q.z / c + R * k * c * r * sin(a), mod(id, n));
}

vec2 hxSway(float z) {
    return gSway * vec2(sin(0.42 * z + gSwayAt) + 0.4 * sin(0.97 * z - 1.3 * gSwayAt), cos(0.36 * z - 0.8 * gSwayAt) + 0.4 * sin(1.13 * z + gSwayAt));
}

float hxMap(vec3 p) {
    // Near the eye every cord tapers to a thread, so nothing is ever cut open by it.
    float near_ = length(p - gEye);
    float thin = smoothstep(0.10, 1.25, near_);
    float slack = 1.0;
    p.xy += hxSway(p.z);
    float swell = gRingOn * exp(-0.8 * (p.z - gRingAt) * (p.z - gRingAt));
    vec4 a = hxWind(p, gR0, HX_N0, gK0, gP0, slack);
    float R1 = gR1 * (1.0 + 0.55 * swell + gWild * sin(0.9 * a.z + 2.1 * a.w + 1.7 * gSwayAt));
    float b = length(a.xy) - (R1 + gR2 + gCord);
    gId = vec3(a.w, 0.0, 0.0);
    gC1 = a.xyz;
    if (b > 0.5) return b * 0.85 / slack;
    vec4 e = hxWind(a.xyz, R1, HX_N1, gK1, gP1 + 0.7 * a.w, slack);
    gC2 = e.xyz;
    gId.y = e.w;
    float r = length(e.xy);
    float R2 = gR2 * (1.0 + 0.5 * swell + gWild * sin(1.7 * e.z + 2.0 * e.w)) * (0.35 + 0.65 * thin);
    vec4 f = hxWind(e.xyz, R2, HX_N2, gK2, gP2 + 1.3 * e.w, slack);
    gC3 = f.xyz;
    float d = length(f.xy) - gCord * thin;
    gId.z = f.w;
    // The core, and pearls on it.
    float s = e.z + gP2 / gK2;
    s = (s - 0.9 * floor(s / 0.9 + 0.5));
    float core = min(r - gCore * thin, length(vec2(r, s)) - gPearl * thin);
    if (core < d) { d = core; gId.z = -1.0; }
    return max(d / slack, 0.12 - near_);
}

/** The far wall: the greatest coil of all, seen from inside, its threads drawn as waves upon waves. */
vec3 hxFar(vec3 ro, vec3 rd, float wall) {
    float A = max(dot(rd.xy, rd.xy), 1e-5);
    float B = dot(ro.xy, rd.xy);
    float C = dot(ro.xy, ro.xy) - wall * wall;
    float t = (-B + sqrt(max(B * B - A * C, 0.0))) / A;
    vec3 p = ro + rd * t;
    float z = p.z;
    float th = atan(p.y, p.x);
    float fade = exp(-0.030 * t);
    float fine = 0.0030 * t / sqrt(A);             // how much of the pattern one look takes in
    float run = 0.50 * gP0;
    // Behind the bands the same winding again, faint and fine.
    float g = 12.0 * th + 1.6 * z + 7.0 * run + 1.1 * sin(6.0 * th - 0.9 * z + gSwayAt) + 0.8 * sin(0.8 * z);
    float hair = 1.0 - abs(sin(0.5 * g));
    vec3 col = ink(0.62 + 0.12 * sin(th * 2.0 + 0.2 * z)) * (0.05 + 0.10 * hair + 0.34 * smoothstep(0.86 - 4.0 * fine, 1.0, hair));
    // Nine bands wind round the wall; in each three threads cross over and under; in each of those finer ones.
    float u = 9.0 * th - 0.9 * sign(gK0) * z - 6.0 * run + 0.8 * sin(0.3 * z + gSwayAt) + 0.5 * sin(3.0 * th + gSwayAt);
    float band = floor(u / HX_TAU + 0.5);
    float y = u / HX_TAU - band;
    float ring = gRingOn * exp(-0.25 * (z - 1.4 * gRingAt) * (z - 1.4 * gRingAt));
    float top = -2.0;
    for (int j = 0; j < 3; j++) {
        float w = 1.6 * z + 6.0 * th + HX_TAU / 3.0 * float(j) + 2.2 * run * 6.0;
        float lift = cos(w);
        float v = (y - 0.33 * sin(w)) / (0.15 * (1.0 + 0.25 * lift + 0.4 * ring));
        float body = 1.0 - v * v;
        if (body < 0.0 || lift < top) continue;
        top = lift;
        body = sqrt(body);
        float q = 5.0 * w + 3.0 * asin(clamp(v, -1.0, 1.0));
        float cord = 0.5 + 0.5 * cos(q);
        float hairs = 0.5 + 0.5 * cos(4.0 * q - 9.0 * v);
        cord *= mix(0.80, 0.55 + 0.7 * hairs, smoothstep(0.045, 0.012, fine));
        cord = mix(cord, 0.5, smoothstep(0.02, 0.10, fine));
        vec3 c = ink(0.16 * float(j) + 0.13 * mod(band, 3.0) + 0.45);
        col = c * (0.14 + 0.85 * cord * cord * body) * (0.60 + 0.40 * lift) + ink(0.16 * float(j)) * 0.40 * pow(cord, 8.0) * body;
        col += ink(0.16 * float(j) + 0.55) * 0.55 * smoothstep(0.42 + 4.0 * fine, 0.10, body);
        col += c * ring * 0.8 * cord;
    }
    col *= fade;
    // Where the way leads there is light, and the coils go on in it down to no size at all.
    float ahead = max(rd.z, 0.0);
    float lr = log(length(rd.xy) + 0.004);
    float sp = 3.0 * th - 3.0 * sign(gK0) * lr + 3.0 * run;
    float arm = 0.5 + 0.5 * cos(sp + 0.9 * sin(9.0 * lr + 4.0 * run));
    float beads = 0.5 + 0.5 * cos(12.0 * lr - 3.0 * th + 9.0 * run);
    col += mix(ink(0.08), ink(0.50 + 0.1 * lr), arm) * (0.12 + 0.55 * arm * arm * (0.4 + 0.6 * beads)) * (pow(ahead, 9.0) + 1.1 * pow(ahead, 60.0)) * (1.0 - fade * 0.6);
    return col;
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    float here = clamp(SND_PRESENCE, 0.0, 1.0);
    float push = 2.0 * k0 * clamp(0.4 + 0.6 * uIntensity, 0.0, 1.6);
    float kick = min(sndShaped(clamp(SND_KICK_ENV, 0.0, 1.0)), 1.0) * here;
    float snare = min(sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)), 1.0) * here;
    float hat = clamp(max(SND_HAT_ENV, 0.6 * sndLevel(SND_TREBLE_ATT) - 0.2), 0.0, 1.0) * here;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2) * here;
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2) * here;
    vec3 clock = uSoundTimeSped;
    float phase = clamp(SND_BAR_PHASE, 0.0, 1.0);
    float swing = mod(SND_BAR_COUNT, 512.0) + smoothstep(0.0, 1.0, phase);
    float climb = SND_CLIMB;
    float tight = 1.0 - exp(-0.38 * climb);
    float drop = SND_IN_DROP;
    float calm = 1.0 - max(tight, drop);

    float tone = 0.36 + 0.9 * (k3 - 0.5) + 0.19 * SND_SECTION_GLIDE + 0.05 * climb + 0.45 * drop + 0.012 * clock.y + 0.08 * SND_CHORD_HUE;
    for (int i = 0; i < HX_INKS; i++) {
        float x = float(i) / float(HX_INKS);
        float t = tone + 0.17 * sin(HX_TAU * x) + 0.45 * smoothstep(0.35, 0.50, x) * smoothstep(0.85, 0.70, x);
        vec3 c = 0.5 + 0.5 * cos(HX_TAU * (vec3(0.0, 0.35, 0.65) + t));
        c = mix(c, c * c * 1.35, 0.75);
        gInk[i] = mix(c, pal(t), mix(0.25, 0.85, clamp(uPalLutMix, 0.0, 1.0)));
    }

    // The windings. Each has a clock of its own, so changing how tight it is never throws it.
    float way = 0.75 * clock.x + 0.55 * clock.y;
    float wide = mix(0.50, 1.50, k4) * (1.0 + 0.35 * uFrontLayer);
    float unwind = 0.10 * sin(0.7854 * swing) * calm + 0.45 * uMorph;
    gK0 = (0.36 + 0.16 * tight - unwind) * (1.0 - 1.72 * drop) * (1.0 - 1.1 * tight * max(k5 - 0.5, 0.0));
    gR0 = (2.35 - 0.55 * tight + 0.85 * drop) * mix(0.85, 1.15, k4) + 1.8 * max(k5 - 0.5, 0.0) * (0.3 + 0.5 * tight);
    // The coils of the cable we are in: wound, let down straight, wound the other way, drawn into rings.
    float turn_ = mix(1.75 + 0.55 * sin(0.5236 * swing + 2.6), 2.6, smoothstep(0.0, 1.0, climb));
    turn_ = mix(turn_, 0.12, smoothstep(1.0, 2.0, climb));
    turn_ = mix(turn_, -1.9, smoothstep(2.0, 3.0, climb));
    turn_ = mix(turn_, -4.2, smoothstep(3.0, 4.0, climb));
    gK1 = mix(turn_, 0.62 + 0.30 * sin(0.7854 * swing), drop) * exp2(0.9 - 1.8 * k4);
    gK1 /= 1.0 + 0.05 * abs(gK1);
    gR1 = wide * (0.92 + 0.20 * sin(0.5236 * swing + 1.0) * calm - 0.22 * tight + 0.62 * drop) * (1.0 + 0.30 * push * (bass - 0.6) + 0.10 * (push - 1.0) * sin(HX_TAU * swing));
    gK2 = (5.6 + 2.0 * tight - 0.6 * drop) * (1.0 + 0.4 * uFractal);
    gR2 = 0.24 * mix(0.35, 1.0, smoothstep(0.0, 0.5, k1)) * wide * (1.0 + 0.45 * push * snare + 0.35 * drop);
    gCord = mix(0.17, 0.072, smoothstep(0.0, 0.5, k1));
    gR1 *= 1.0 - 0.8 * tight * max(k5 - 0.5, 0.0);
    // No coil may reach over into its neighbour's third of the space.
    float most1 = 0.80 * gR0 - gR2 - gCord;
    gR1 = most1 - log(1.0 + exp(6.0 * (most1 - gR1))) / 6.0;
    gR2 = min(gR2, 0.66 * gR1 - gCord);
    gCore = 0.045 + 0.02 * bass;
    gPearl = 0.085 + 0.05 * push * bass + 0.09 * clamp(uSpawn, 0.0, 1.0);
    gP0 = mod(0.36 * way, HX_TAU);
    gP1 = mod(2.05 * way + 0.6 * clock.z * 0.2, HX_TAU);
    gP2 = mod(8.4 * way, HX_TAU);
    gSwayAt = 0.55 * clock.y;
    gSway = 0.02 + 0.10 * k2 + 0.95 * k2 * k2 + 0.10 * mids * k2 + 0.30 * clamp(uWarp, 0.0, 1.5);
    gWild = 0.03 * k2 + 0.25 * k2 * k2 + 0.3 * clamp(uTurbulence, 0.0, 1.0);
    gRingAt = 15.0 * (1.0 - kick);
    gRingOn = 1.2 * push * smoothstep(0.02, 0.30, kick);

    // The eye: in the heart of a cable, out through its coils, and in the middle of all three.
    float out_ = 0.5 - 0.5 * cos(1.0472 * swing + 0.6);
    out_ = mix(out_, 0.0, smoothstep(0.0, 0.7, tight));
    out_ = clamp(out_ + 1.6 * (k5 - 0.5), 0.0, 1.0);
    out_ = mix(out_, 0.85 + 0.15 * k5, drop);
    float at = gP0;
    vec2 to = vec2(cos(at), sin(at));
    vec3 ro = vec3(gR0 * (1.0 - out_) * to, 0.0);
    vec3 along = normalize(vec3(gR0 * gK0 * vec2(-to.y, to.x) * (1.0 - 0.75 * out_), 1.0));
    // Out in the open it looks at the cables it goes between.
    vec2 look = 0.38 * out_ * (1.0 + 0.2 * drop) * vec2(cos(mix(0.31 * clock.y, 0.7854 * swing, drop) + 1.0), 0.7 * sin(mix(0.23 * clock.y, 0.7854 * swing, drop)));
    along = normalize(along + vec3(look, 0.0));
    ro.xy -= hxSway(0.0);
    along.xy -= (hxSway(0.6) - hxSway(0.0)) / 0.6;
    along = normalize(along);
    ro.z += 0.5 * uCamDolly;
    ro.xy += 0.15 * clamp(uCamPos.xy, -1.5, 1.5);
    // It banks into the turn.
    float bank = 0.35 * sin(at) * (1.0 - out_) + 0.5 * drop * sin(0.7854 * swing);
    vec3 rt = normalize(cross(vec3(sin(bank), cos(bank), 0.0), along));
    vec3 up = cross(along, rt);
    float focal = uCamFocal * mix(0.72, 0.60, drop) * exp2(0.5 - 1.0 * k5);
    vec3 rd = normalize(mat3(rt, up, along) * (uCamBasis * vec3(uv, focal)));
    gEye = ro;
    float px = 2.0 / (uResolution.y * max(focal, 0.2));

    float reach = 24.0;
    int most = int(clamp(uSteps, 40.0, float(HX_STEPS)));
    float t = 0.05 + 0.04 * fract(52.9829189 * fract(dot(gl_FragCoord.xy, vec2(0.06711056, 0.00583715))));
    float used = 0.0;
    float halo = 0.0;
    int tap = -1;
    vec3 n = vec3(0.0), p = ro, id = vec3(0.0), c1 = vec3(0.0), c2 = vec3(0.0), c3 = vec3(0.0);
    float eps = 0.001;
    for (int i = 0; i < HX_STEPS + 4; i++) {
        vec3 o = tap < 0 ? vec3(0.0) : (tap == 0 ? vec3(1.0, -1.0, -1.0) : (tap == 1 ? vec3(-1.0, -1.0, 1.0) : (tap == 2 ? vec3(-1.0, 1.0, -1.0) : vec3(1.0))));
        float d = hxMap((tap < 0 ? ro + rd * t : p) + o * eps);
        if (tap >= 0) {
            n += o * d;
            tap++;
            if (tap > 3) break;
            continue;
        }
        if (d < px * t * (0.7 + 0.012 * used) + 0.0008) {
            p = ro + rd * t;
            id = gId; c1 = gC1; c2 = gC2; c3 = gC3;
            eps = 1.1 * px * t + 0.0012;
            tap = 0;
            continue;
        }
        used += 1.0;
        t += d * 0.66;
        if (t > reach || i >= most) break;
    }

    vec3 far = hxFar(ro, rd, 7.5 * (1.0 + 0.4 * uBackLayer));
    vec3 col = far;
    if (tap > 0) {
        n = unitOr(n, -rd);
        float fine = px * t;
        float note = sndChroma(mod((id.x * 4.0 + id.y) * 7.0, 12.0));
        note = note * note * here;
        float ndv = clamp(-dot(n, rd), 0.0, 1.0);
        float ring = gRingOn * exp(-0.8 * (p.z - gRingAt) * (p.z - gRingAt));
        vec3 glow = ink(0.05 + 0.07 * id.y + 0.33 * id.x);
        float hue = 0.13 * id.x + 0.25 * id.y + 0.03 * c1.z;
        if (id.z < 0.0) {
            col = mix(glow, vec3(1.0, 0.92, 0.78), 0.35 * ndv) * (0.40 + 1.7 * note + 0.8 * ring) * (0.4 + 0.6 * ndv);
        } else {
            // A cord, and the thread wound on it.
            float a = angleOf(c3.xy);
            float turns = 5.0 + 4.0 * uFractal;
            float w = turns * a + 34.0 * c3.z * mix(0.5, 1.0, k1);
            float seen = smoothstep(0.35, 0.08, fine * 34.0 / HX_TAU) * smoothstep(0.1, 0.7, k1);
            float thread = 0.5 + 0.5 * cos(w);
            float groove = mix(0.75, smoothstep(0.0, 0.55, thread), seen);
            // On each thread finer ones cross it, as long as they can be seen.
            float w2 = 3.0 * turns * a - 118.0 * c3.z;
            float seen2 = smoothstep(0.30, 0.08, fine * 118.0 / HX_TAU) * smoothstep(0.35, 0.8, k1);
            float hair = smoothstep(0.35, 0.95, 0.5 + 0.5 * cos(w2)) * thread;
            float vein = smoothstep(0.86 - 0.3 * (1.0 - seen), 0.99, 1.0 - thread) * seen;
            vec3 base = mix(ink(hue + 0.05 * id.z), ink(hue + 0.05 * id.z + 0.14), mix(0.5, thread, seen));
            // Light from the way ahead, from the side, and out of the core behind the cord.
            vec3 L = normalize(vec3(-0.55 * p.xy, 3.5));
            float dif = 0.5 + 0.5 * dot(n, normalize(vec3(-p.xy - 0.4 * n.xy, 1.2)));
            float sky = 0.5 + 0.5 * dot(n, up);
            float r2 = length(c2.xy);
            float deep = smoothstep(gR2 * 0.5, gR2 + gCord, r2);
            col = base * (0.10 + 0.85 * dif * dif + 0.20 * sky) * (0.25 + 0.75 * deep) * groove;
            vec3 h = reflect(rd, n);
            float film = 0.5 + 0.5 * cos(HX_TAU * (1.5 * ndv + 0.3 * c2.z));
            float fr = pow(1.0 - ndv, 3.0);
            col += mix(ink(hue + 0.10), ink(hue + 0.75), film) * (0.18 + 0.9 * fr) * mix(0.5, 1.4, k3) * (0.4 + 0.6 * groove) * deep;
            float sp = max(dot(h, L), 0.0);
            col += vec3(1.0, 0.94, 0.85) * (0.35 * pow(sp, 24.0) + (0.25 + 1.5 * hat) * pow(sp, 90.0)) * groove;
            col += glow * (0.10 + 1.6 * note + 0.6 * ring) * (1.0 - deep) * 1.3;
            col += glow * ring * 0.35 * groove;
            col *= 1.0 + (1.5 * hair - 0.45) * seen2;
            // Light runs in the grooves.
            float runs = 0.5 + 0.5 * cos(2.4 * c2.z + 1.6 * id.z + 3.0 * gSwayAt);
            col += ink(hue + 0.55) * vein * (0.25 + 1.1 * runs * runs + 0.8 * hat) * (0.35 + 0.65 * deep);
        }
        col *= 0.35 + 0.65 * exp(-0.018 * used);
        float fog = exp(-0.016 * t * t * mix(1.0, 0.75, out_));
        col = mix(far + ink(0.08 + 0.02 * t) * 0.10, col, fog);
    }
    col *= 1.0 - 0.20 * smoothstep(0.7, 2.0, length(uv));
    col = max(mix(vec3(dot(col, vec3(0.299, 0.587, 0.114))), col, 1.28), 0.0);
    col = 1.0 - exp(-col * (1.9 + 0.25 * col));
    fragColor = vec4(grade(col), 1.0);
}

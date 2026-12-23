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

// Flame Aurora: curtains of northern light, wound up by billows on billows, seen from beneath.
//
// Fractal family: iterated vortex folding, the way a sheet between two winds rolls up (Kelvin-Helmholtz).
//
// Every curtain hangs from a straight line. A row of eddies on the line winds it into spirals, a row of eddies a third the
// size winds the spirals, and so on (auPlan). The curtains are lit in columns that fade upward; their hems, and a few levels
// above, are drawn sharp, and there the smaller and smaller curls show. Higher still hang the lines of older curtains, and
// under the horizon still water gives it all back.
// In the drop we fly up the field lines: the curtains close round us and all run to one point far ahead.
//
//   kick     a surge of light runs along the curtains, the water glitters
//   bass     the curtains grow taller, the water heaves
//   snare    the hems flare
//   mids     wind the billows tighter and draw the levels apart
//   hats     the fine rays and the beads on the hems flash
//   notes    every curtain has two and lights with them
//   build    each bar winds the spirals further, and finer curls come out along them
//   drop     the crown of light, rushing past
//   bars     another curtain, another place to look up from
//
// Knobs: 0 how strong the surges are, 1 straight veils to tight spirals, 2 smooth silk to fine rays, 3 colours, 4 few wide
// curtains to many narrow ones, 5 far above to close overhead.
// Morph slides the small eddies along the large ones, Warp makes the curtains lean as they rise, Turbulence frays them.

#define AU_TAU 6.2831853
#define AU_MARCH 80
#define AU_ROWS 9.0

float gT;
float gHue;
float gRoll;      // how far the billows have wound the curtain up
float gFold;      // how much of the finer billows there is
float gPhase;
float gShiver;
float gGap;       // from curtain to curtain
float gDrop;
float gFly;
float gLean;
float gRays;
float gHat;
float gNote[6];

mat2 auRot(float a) {
    float c = cos(a), s = sin(a);
    return mat2(c, s, -s, c);
}

vec3 auInk(float t) {
    t += gHue;
    // The colours linger from red over violet to cyan and hurry through green.
    vec3 c = clamp(pal(t + 0.085 * sin(AU_TAU * (t - 0.75))), 0.0, 1.0);
    return c * c * (1.45 - 0.45 * c);
}

/**
 * The curtains in plan. Each hangs from a straight line; a row of eddies on that line winds it up, a row of eddies a third
 * the size winds up what they made, and so on. Unwound again: x how far along the curtain, y how far from it, z which one,
 * w how much the winding has drawn it out.
 */
vec4 auPlan(vec2 p, int deep) {
    p.y += 0.30 * gGap * sin(p.x * 0.42 + 0.13 * gT) + 0.12 * gGap * sin(p.x * 1.13 - 0.21 * gT);
    float row = floor(p.y / gGap + 0.5);
    float which = mod(row, AU_ROWS);
    p.y -= row * gGap;
    p.x += which * 1.37 + 0.10 * gT * (mod(which, 2.0) * 2.0 - 1.0);
    float size = 0.5 * gGap;
    float pull = 1.0;
    float hand = mod(which, 2.0) * 2.0 - 1.0;
    float roll = gRoll;
    for (int o = 0; o < deep; o++) {
        float step_ = 2.3 * size;
        float cell = floor(p.x / step_ + 0.5);
        vec2 v = vec2(p.x - cell * step_, p.y);
        float r2 = dot(v, v) / (size * size);
        if (r2 < 1.0) {
            float f = 1.0 - r2;
            float a = roll * hand * (0.75 + 0.25 * sin(cell * 2.4 + 0.31 * gT + gPhase * float(o)));
            v = auRot(a * f * f) * v;
            pull *= sqrt(1.0 + a * a * 7.0 * r2 * f * f);
            p = vec2(cell * step_ + v.x, v.y);
        }
        size /= 2.9;
        hand = -hand;
        roll *= gFold;
        p.x += (0.06 * gT + 0.4 * gPhase) * size * 3.0;
    }
    return vec4(p, which, pull);
}

/** Where p, h of the way up the curtains, lies in their plan. */
vec2 auWhere(vec3 p, float h) {
    float turn = atan(p.x, p.y) * (AU_ROWS * gGap / AU_TAU);
    vec2 q = vec2(mix(p.x, p.z + gFly, gDrop), mix(p.z + 0.5 * gFly, turn, gDrop));
    q += h * vec2(0.25 * sin(q.y * 0.8 + 0.2 * gT), 0.18 * sin(q.x * 0.7 - 0.17 * gT)) * (0.5 + 5.0 * gLean);
    return q + gShiver * 0.10 * vec2(sin(q.y * 6.0 + 3.0 * gT), sin(q.x * 7.0 - 2.6 * gT));
}

void main() {
    vec2 uv = growBirths2(view());
    float kPulse = 2.0 * clamp(uKnob[0], 0.0, 1.0);
    float kRoll = 2.0 * neonKnob(1);
    float kRays = 2.0 * neonKnob(2);
    float kTone = 2.0 * neonKnob(3);
    float kMany = 2.0 * neonKnob(4);
    float kHigh = 2.0 * neonKnob(5);
    float en = clamp(uIntensity, 0.0, 1.6) * kPulse;
    gT = 0.55 * uSoundTimeSped.x + 0.45 * uSoundTimeSped.y;
    float kick = clamp(sndShaped(SND_KICK_ENV) * en, 0.0, 1.6);
    gHat = clamp(sndShaped(SND_HAT_ENV) * en, 0.0, 1.5);
    float snare = clamp(sndShaped(SND_SNARE_ENV) * en, 0.0, 1.5);
    float bass = clamp(0.5 * SND_BASS_ATT * uSoundDrive, 0.0, 1.4) * kPulse;
    float mid = clamp(sndShaped(SND_MIDDLE), 0.0, 1.3) * kPulse;
    float st = floor(SND_SECTION_STATE + 0.5);
    float ease = smoothstep(0.0, 0.42, SND_BAR_PHASE);
    float S = SND_BAR_COUNT + ease;
    float climb = st == 2.0 ? SND_SECTION_BARS + ease : 0.0;
    float built = climb / (climb + 2.4);
    gDrop = st == 3.0 ? smoothstep(0.0, 0.6, SND_SECTION_BARS + SND_BAR_PHASE) : 0.0;
    float form = neonForm();
    float flow = neonFlow();
    gHue = 0.12 * sin(0.8 * S + 0.05 * gT + 1.1 * SND_SECTION_GLIDE - 1.4) + 0.03 * built + 0.28 * kTone;
    for (int i = 0; i < 6; i++) gNote[i] = clamp(max(sndChroma(float(i) * 2.0), sndChroma(float(i) * 2.0 + 1.0)), 0.0, 1.0) * clamp(uSoundDrive, 0.0, 1.5) * kPulse;

    gRoll = (2.6 + 4.2 * built + 1.2 * gDrop + 0.9 * mid + 0.5 * sin(0.23 * gT)) * (kRoll < 0.0 ? 1.0 + kRoll : 1.0 + 0.9 * kRoll);
    gFold = clamp(0.80 + 0.25 * built + 0.15 * kRoll, 0.0, 1.2);
    gPhase = 3.0 * form;
    gShiver = neonChaos();
    gGap = 2.1 * exp2(-0.8 * kMany);
    gLean = flow;
    gRays = clamp(0.5 + 0.5 * kRays, 0.0, 1.0);
    gFly = 1.3 * S + 0.25 * gT;

    float narrow = min(uSceneView.x, 1.0);
    vec3 rd = camRayDir(uv);
    // Each bar looks up from somewhere else.
    float pitch = mix(0.46 + 0.20 * sin(1.7 * S) + 0.12 * built, 0.0, gDrop);
    float yaw = 0.55 * sin(0.9 * S) + 0.04 * gT * (1.0 - gDrop);
    rd.xy = auRot(0.22 * sin(1.1 * S) + gDrop * 0.12 * gT) * rd.xy;
    rd = normalize(vec3(rd.xy, rd.z * mix(0.62, 0.95, narrow)));
    rd.yz = auRot(-pitch) * rd.yz;
    rd.xz = auRot(yaw * (1.0 - 0.75 * gDrop)) * rd.xz;
    float px = 2.0 / (uResolution.y * uCamFocal);

    // Under the horizon lies still water: the same sky again, broken by ripples.
    float wet = rd.y < 0.0 ? 1.0 - gDrop : 0.0;
    vec2 pool = vec2(0.0);
    float fall = 0.0;
    if (wet > 0.0) {
        fall = 0.75 / max(-rd.y, 0.02);
        pool = rd.xz * fall + vec2(0.0, 0.5 * gFly);
        vec2 rip = vec2(sin(pool.x * 5.0 + 2.0 * sin(pool.y * 2.1 + gT) + gT), sin(pool.y * 7.0 + 2.0 * sin(pool.x * 1.7 - gT)));
        rd.y -= wet * (0.045 + 0.05 * bass) * rip.x * smoothstep(0.0, 0.25, -rd.y);
        rd.x += wet * 0.03 * rip.y * smoothstep(0.0, 0.25, -rd.y);
    }

    float low = (1.10 - 0.55 * kHigh) * mix(1.0, 0.55, gDrop);
    float tall = 2.3 + 0.8 * bass + 0.9 * built;
    float up = mix(abs(rd.y), length(rd.xy), gDrop);
    up = max(up, 0.035);
    float t = low / up;
    float tEnd = min((low + tall) / up, t + 22.0);
    int deep = uSteps < 24.0 ? 2 : (uSteps < 44.0 ? 3 : 4);
    float n = clamp(floor(uSteps * 1.1), 24.0, float(AU_MARCH));
    float least = (tEnd - t) / n * 0.30;
    vec3 col = vec3(0.0);
    // Every other curtain is hung in the other pair of colours: foot, top and hem.
    vec3 footA = auInk(0.50), footB = auInk(0.38), topA = auInk(0.26), topB = auInk(0.10);
    vec3 hemInk = mix(auInk(0.0), vec3(1.0, 0.46, 0.14), 0.6);
    for (int i = 0; i < AU_MARCH; i++) {
        if (float(i) >= n || t > tEnd) break;
        vec3 p = rd * t;
        float ay = abs(p.y);
        float rr = length(p.xy);
        float h = (mix(ay, rr, gDrop) - low) / tall;
        vec2 plan = auWhere(p, h);
        vec4 c = auPlan(plan, deep);
        float d = abs(c.y) / c.w;
        float w = 0.010 + 0.8 * px * t + 0.012 * h;
        float hop = clamp(0.62 * d, least, 0.6 + 0.05 * t);
        // Rays: the curtain is lit in columns, fine ones in broad ones.
        // Far off a step takes in many of them: there only their mean is left.
        float blur = max(0.6 * hop, 4.0 * px * t) * c.w;
        float see1 = 1.0 / (1.0 + 6.0 * blur * blur);
        float see2 = 1.0 / (1.0 + 130.0 * blur * blur);
        float col1 = 0.5 + 0.5 * see1 * sin(c.x * 5.0 + 1.3 * sin(c.x * 1.7) - 0.7 * gT);
        float col2 = 0.5 + 0.5 * see2 * sin(c.x * 23.0 + 2.0 * sin(c.x * 4.1 + gT));
        float soft = (0.25 + 1.1 * col1) * (0.45 + 1.1 * col2 * (0.6 + 0.8 * gHat));
        float comb = 0.5 + 0.5 * see2 * see2 * sin(c.x * 61.0 + 2.0 * sin(c.x * 9.0 - gT));
        float hard = (0.10 + 1.5 * col1) * (0.05 + 3.2 * col2 * col2 * comb * comb * (0.8 + 0.8 * gHat));
        float rays = gRays < 0.5 ? mix(1.0, soft, 2.0 * gRays) : mix(soft, 2.2 * hard, 2.0 * gRays - 1.0);
        float reach = 0.45 + 0.55 * mix(0.6, col1, gRays);
        float body = smoothstep(0.0, 0.05, h) * exp(-2.6 * max(h, 0.0) / reach);
        float hem = exp(-(h * 13.0 - 0.7) * (h * 13.0 - 0.7));
        float note = gNote[int(mod(c.z, 6.0))];
        float surge = kick * exp(-4.0 * abs(fract(c.x * 0.09 - 0.35 * gT) - 0.5));
        vec3 ink = mod(c.z, 2.0) < 0.5 ? mix(footA, topA, smoothstep(0.05, 0.75, h)) : mix(footB, topB, smoothstep(0.05, 0.75, h));
        vec3 e = ink * body * (0.7 + 1.3 * note + 1.3 * surge) + hemInk * hem * (1.6 + 2.2 * snare);
        float lineOf = w * w / (w * w + d * d) + 0.03 * exp(-3.0 * d);
        col += e * rays * 0.62 * lineOf * min(hop, 3.0 * w + 0.35 * d) / (0.010 + 1.1 * w) * 0.085 * exp(-0.075 * t) * smoothstep(27.0, 8.0, t);
        t += hop;
    }
    // The hem of every curtain, and a few levels over it, drawn sharp: this is where the billows on billows are seen.
    for (int k = 0; k < 6; k++) {
        float h = float(k) * (0.075 + 0.02 * mid);
        float at = (low + h * tall) / up;
        vec3 p = rd * at;
        vec4 c = auPlan(auWhere(p, h), deep + 1);
        float d = abs(c.y);
        float wide = 0.007 + 0.75 * px * at / max(up, 0.12) * c.w;
        float on = 1.0 - smoothstep(0.5 * wide, 1.6 * wide, d);
        on *= min(1.0, 0.016 * c.w / wide + 0.25);
        float note = gNote[int(mod(c.z, 6.0))];
        float bead = 0.55 + 0.45 * sin(c.x * mix(3.0, 30.0, gRays * gRays) - 3.0 * gT + float(k));
        vec3 ink = k == 0 ? hemInk * (1.25 + 1.6 * snare) : mix(mix(hemInk, topB, 0.5), mod(c.z, 2.0) < 0.5 ? footA : topA, float(k) * 0.2);
        col += ink * on * (0.4 + 0.9 * bead + 1.2 * note + 0.8 * gHat * bead) * (k == 0 ? 1.0 : 0.62 - 0.08 * float(k)) * exp(-0.10 * at) * (1.0 - 0.7 * max(2.0 * gRays - 1.0, 0.0) * (1.0 - bead)) * smoothstep(19.0, 7.0, at);
    }
    // Far above, the oldest curtains: only their lines are left.
    float roof = 5.2 / max(mix(abs(rd.y), length(rd.xy), gDrop), 0.05);
    vec3 far = rd * roof;
    vec2 fp = vec2(mix(far.x, far.z + gFly, gDrop), mix(far.z + 0.3 * gFly, atan(far.x, far.y) * (AU_ROWS * gGap / AU_TAU), gDrop));
    vec4 fc = auPlan(fp, 5);
    float fd = abs(fc.y) / fc.w;
    float fw = 0.02 + 1.2 * px * roof;
    float dim = exp(-0.07 * roof);
    vec3 sky = topA * (0.035 + 0.05 * exp(-4.0 * abs(rd.y))) + auInk(0.30) * dim * (1.0 + 2.5 * gDrop) * (0.5 * fw * fw / (fw * fw + fd * fd) + 0.10 * exp(-3.0 * fd));
    col += sky * exp(-0.35 * dot(col, vec3(1.0)));
    // Low over the horizon they run together to one smooth band of light.
    col += (1.0 - gDrop) * mix(footB, hemInk, 0.35) * (0.45 + 0.2 * kick) * exp(-11.0 * abs(rd.y));
    if (wet > 0.0) {
        // The water: darker, and its own thin skin of the same billows drifting on it.
        vec4 s = auPlan(pool * 1.6, 3);
        float sd = abs(s.y) / s.w;
        float sw = 0.012 + 1.6 * px * fall / 0.3;
        float skin = sw * sw / (sw * sw + sd * sd) * exp(-0.16 * fall);
        col = mix(col, col * 0.55 * (0.6 + 0.4 * auInk(0.36)) + auInk(0.44) * 0.55 * skin * (0.6 + 0.8 * kick), wet);
    }
    // In the drop the place we fly at burns.
    col += gDrop * auInk(0.12) * (0.9 + 0.6 * kick) * exp(-9.0 * length(rd.xy));
    col = max(mix(vec3(dot(col, vec3(0.3, 0.59, 0.11))), col, 1.2), 0.0);
    col = 1.0 - exp(-1.5 * col);
    fragColor = vec4(grade(col), 1.0);
}

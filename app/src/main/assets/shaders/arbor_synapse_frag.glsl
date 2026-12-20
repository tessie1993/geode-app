#version 300 es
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

// Arbor Synapse: drifting through a lattice of neurons in a dark void, each
// cell body throwing out eight branching dendrite trees, sparks of signal
// racing outward along them. Raymarched, flown with camFly.
//
// A neuron is a soma plus an octant fold: abs() on all three axes folds space
// into one octant, and a single THREE-armed arborTree grown along that
// octant's diagonal becomes eight dendrite trees, one per octant. Neurons sit
// one per 4-unit cell (the z key wraps at 64 cells, so the lattice repeats
// every 256 units and the rig's 8192 travel wrap is seamless), turned and
// nudged by a cell hash so the lattice never reads as a grid. The signal
// sparks read the fold's own depth record (its level + along) and branch
// id (the hit's path): a spark is a window of that depth sliding outward, and only
// some branches carry one.
//
// ---- audio ------------------------------------------------------------------
//
// Spectral flux (sndLevel(SND_FLUX)) makes the dendrites WRITHE: it adds to the twist
// of every fork, and the twist compounds down the levels, so a busy, changing
// spectrum sets the whole lattice squirming while a held chord lets it hang
// still. The sparks travel on uFlowPhase, the CPU's loudness-rated travel
// clock, so louder passages fire faster but never backwards. Drop (SND_HELD_SURGE)
// swells every soma on its envelope's bump. Brightness follows SND_ENERGY_TREND only.
//
// ---- macros -----------------------------------------------------------------
//
// Speed scales the sparks' travel and the slow hue drift. Complexity:
// uMorph adds a fork level to every dendrite (arbLevels). Chaos: uTurbulence
// and uWarp scatter each neuron's fork angle and twist from its cell hash;
// uTwist adds a standing spiral. Colour: membranes, somas and sparks from
// pal(). Energy: uIntensity scales the flux writhe and the drop swell. Space:
// camFly, the rig's path. Knobs (lib_arbor's roles, offsets from 0.5 so off is
// the tuned look): k0 PULSE the emission, k1 TEXTURE the limbs' girth, k2 FLOW
// added to the Chaos bend, k3 TONE the palette position, k4 BUILD the glow, k5
// SPACE the reach through the void. The mids bow the dendrites (arbMidBow).

#define SY_MAX_STEPS 104
#define SY_FAR 18.0
#define SY_CELL 4.0

ArborForm gF;
float gGrow;
float gSoma;
float gChaos;
vec3 gEye;

/** The octant's diagonal onto +y, as an orthonormal frame (rows). */
const vec3 SY_E1 = vec3(0.70710678, -0.70710678, 0.0);
const vec3 SY_N = vec3(0.57735027, 0.57735027, 0.57735027);
const vec3 SY_E2 = vec3(0.40824829, 0.40824829, -0.81649658);

/** The world: a neuron to a cell. mat.x is the soma share (0 dendrite, 1 soma), mat.y the cell's hash. */
ArborHit arborMap(vec3 p) {
    vec3 c = floor(p / SY_CELL + 0.5);
    ivec3 key = ivec3(int(c.x), int(c.y), int(mod(c.z, 64.0)));
    float h = hashCell(key);
    vec3 q = p - c * SY_CELL;
    q += (vec3(h, fract(h * 5.3), fract(h * 9.1)) - 0.5) * 0.6;
    q = rotY(h * 6.2831) * (rotX(fract(h * 3.7) * 3.0) * q);
    float soma = length(q) - gSoma;

    vec3 o = abs(q);
    vec3 b = vec3(dot(o, SY_E1), dot(o, SY_N) - gSoma * 0.6, dot(o, SY_E2));
    ArborForm f = gF;
    f.tilt += (h - 0.5) * 0.3 * gChaos;
    f.twist += (fract(h * 7.1) - 0.5) * 1.5 * gChaos;
    ArborHit hit = arborTree(b, f, gGrow);
    float tree = hit.d;
    float d = smin(soma, tree, 0.12);
    hit.mat.x = 1.0 - smoothstep(-0.05, 0.05, soma - tree);
    hit.mat.y = h;
    hit.d = smax(d, 0.6 - length(p - gEye), 0.3);
    return hit;
}

//#include lib_arbor_field

/** A spark sliding outward along the dendrite, on some branches only. */
float spark(float level, float along, float path, float cellH, float phase) {
    float carries = step(0.55, arbBranchHash(path, 0.0, cellH * 91.0));
    float depth = level + along;
    float w = fract(depth * 0.4 - phase + arbBranchHash(path, 1.0, cellH));
    return carries * smoothstep(0.0, 0.08, w) * (1.0 - smoothstep(0.08, 0.3, w));
}

void main() {
    vec2 uv = arbView();
    // The normalization shell (lib_arbor): every variable from its driver, mapped to its range here, once.
    ArborIn N = arborIn();
    gChaos = arbSpan(N.chaos, 0.0, 0.0, 2.0);
    float somaR = arbSpan(N.density, 0.26, 0.2, 0.32);
    float reach = arbSpan(N.reach, 1.0, 0.8, 1.2);
    float glowK = arbSpan(N.glow, 1.0, 0.5, 1.5);
    float emit = arbSpan(N.emit, 1.0, 0.75, 1.25);
    float hueShift = arbSpan(N.tone, 0.0, -0.3, 0.3);
    float t = uTime;  // uTime already integrates Speed (ShaderScene::update)
    float energy = uIntensity;
    float swell = clamp(SND_ENERGY_TREND, 0.0, 1.5);
    float flux = clamp(sndLevel(SND_FLUX), 0.0, 1.0) * energy;
    float drop = clamp(SND_HELD_SURGE, 0.0, 1.0);
    float dropBump = 4.0 * drop * (1.0 - drop) * energy;
    float phase = uFlowTime * 0.6;

    gGrow = arbLevels(5.0, 1.0);
    float levelCut = arbLevels2(5.0, 1.0) - gGrow;
    float levelGain = levelCut > 1.5 ? 1.4 : (levelCut > 0.5 ? 1.0 : 0.88);
    gSoma = somaR + 0.10 * dropBump;
    gF = arborShape(ArborForm(3.0, 0.52, arbMidBow(), 0.55 + 0.45 * flux, 0.64, 0.70, 0.07, 0.64), N);

    vec3 ro;
    vec3 rd;
    camFly(uv, ro, rd);
    gEye = ro;

    float hue = 0.62 + 0.002 * t + hueShift;
    vec3 voidCol = pal(hue) * 0.025 + vec3(0.002, 0.003, 0.008);

    float tm = 0.05;
    float hitT = -1.0;
    float used = 0.0;
    float isSoma = 0.0;
    float level = 0.0;
    float along = 0.0;
    float path = 0.0;
    float cellH = 0.0;
    vec3 glow = vec3(0.0);
    vec3 sparkCol = mix(pal(hue + 0.45), vec3(1.0), 0.35);
    vec3 somaGlow = pal(hue + 0.15);
    // The hit epsilon follows the pixel footprint (floored at the old constant), so a low render scale does not burn its steps on grazing rays.
    float epsK = max(0.0008, 1.0 / uResolution.y);
    // The far plane follows the step budget too: a smaller march shortens the ray (full SY_FAR at SY_MAX_STEPS).
    float farT = SY_FAR * sqrt(96.0 / float(SY_MAX_STEPS));
    for (int i = 0; i < SY_MAX_STEPS; i++) {
        if (float(i) >= uSteps) break;
        if (tm > farT) break;
        used = float(i);
        ArborHit h = arborField(ro + rd * tm);
        float d = h.d;
        float eps = epsK * tm + 0.0005;
        if (d < eps) {
            hitT = tm;
            isSoma = h.mat.x;
            level = h.level;
            along = h.along;
            path = h.path;
            cellH = h.mat.y;
            break;
        }
        float near = exp(-d * 14.0);
        glow += sparkCol * spark(h.level, h.along, h.path, h.mat.y, phase) * near * 0.03 * (1.0 - h.mat.x);
        glow += somaGlow * h.mat.x * exp(-d * 5.0) * 0.006;
        tm += max(d * 0.8, eps);
    }

    vec3 col = voidCol;
    if (hitT > 0.0) {
        vec3 p = ro + rd * hitT;
        vec3 n = arborNormal(p, 0.001 * hitT + 0.0005);
        vec3 lit = arbLight(n, rd, -rd, 0.0, 20.0);
        float ao = arbStepAO(used, 96.0);
        vec3 membrane = pal(hue + 0.05 * cellH);
        // Translucent membrane: dark facing you, glowing at its rim.
        col = membrane * (0.04 + 0.12 * lit.x) * ao + membrane * lit.y * 0.9;
        vec3 core = mix(somaGlow, vec3(1.0, 0.9, 0.95), 0.3);
        col = mix(col, core * (0.35 + 0.5 * (1.0 - lit.y)), isSoma);
        col += sparkCol * spark(level, along, path, cellH, phase) * (1.0 - isSoma) * 1.2;
        col *= levelGain;
        col = mix(col, voidCol, 1.0 - exp(-hitT * 0.14 / reach));
    }
    col += glow * (0.8 + 0.3 * swell) * glowK;

    col *= 0.85 + 0.2 * swell;
    col *= 0.75 + 0.25 * (1.0 - smoothstep(0.4, 2.2, length(uv)));
    // k0 PULSE: the emission, as lib_flame's finish.
    col *= emit;
    fragColor = vec4(grade(col), 1.0);
}

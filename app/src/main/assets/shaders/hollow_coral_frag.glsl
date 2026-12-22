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
//#include lib_hollow

#define HOLLOW_MOTES 8

// Hollow Coral: a dive down a reef pipe. Close-packed polyps line the wall, branching corals stand on
// the floor, a school of fish runs the pipe with strings of bubbles, caustics play over everything and
// the surface shines from above.
//
// Polyps snap shut on the snare and open again; a wave of bloom walks the reef a row per beat; the
// branch tips sing the notes; bubbles are blown on the kick; the school tightens in a build-up and
// scatters on a drop. Morph sinks the mounds into pits. Worst case 90 steps, no noise.

vec2 reefCell(vec3 p) {
    float th = (abs(p.y) + abs(p.x) > 0.0 ? atan(p.y, p.x) : 0.0) * 8.0 / HOLLOW_TAU;
    vec2 g = vec2(th, p.z);
    g.x += 0.5 * mod(floor(g.y), 2.0);
    return g;
}

vec2 hollowMap(vec3 p) {
    gHollowMat = 0.0;
    float r = length(p.xy);
    vec2 g = reefCell(p);
    vec2 c = fract(g) - 0.5;
    float bump = max(1.0 - 4.0 * dot(c, c), 0.0);
    float mouth = 1.6 - 1.3 * gSnare;
    float mound = bump * bump * (1.0 - mouth * smoothstep(0.75, 1.0, bump));
    float row = floor(g.y);
    float sway = 1.0 + 0.3 * gDrive * sin(HOLLOW_TAU * (hollowPhase(900.0) + 0.19 * row + 0.125 * floor(g.x)));
    float d = 1.6 - r - mix(0.42, -0.42, gHollowForm) * mound * sway;
    vec2 m = vec2(d * 0.45, 3.0 * bump + 0.25);
    // Staghorn: a forked branch rising from the floor every four units, swaying in the current.
    float k = floor(p.z * 0.25);
    float h = hollowHash(mod(k, 4.0) + 3.0);
    vec3 b = vec3(p.x - 1.7 * (h - 0.5), p.y + 1.55, p.z - 4.0 * k - 2.0);
    float tall = 0.75 + 0.35 * hollowSection(mod(k, 4.0)) * gSecGrow;
    float bound = length(b - vec3(0.0, 0.5, 0.0)) - 0.95;
    if (bound < 0.15) {
        float lean = 0.12 * sin(HOLLOW_TAU * hollowPhase(1100.0) + k) * b.y + 0.08 * gKick * b.y;
        b.x -= lean;
        vec3 f = vec3(abs(b.x), b.y, b.z);
        float horn = hollowCapsule(b, vec3(0.0), vec3(0.0, 0.55 * tall, 0.0), 0.09);
        horn = min(horn, hollowCapsule(f, vec3(0.0, 0.3 * tall, 0.0), vec3(0.42, 0.95 * tall, 0.1), 0.06));
        horn = min(horn, hollowCapsule(vec3(b.x, b.y, abs(b.z)), vec3(0.0, 0.5 * tall, 0.0), vec3(0.08, 1.05 * tall, 0.35), 0.05));
        hollowAdd(m, horn * 0.85, b.y * 6.0, 1.0);
    } else {
        m.x = min(m.x, bound);
    }
    return m;
}

void hollowSkin(inout vec3 col, vec3 q, vec2 m, float mat, float hue, float ndv, float occ) {
    // Caustics: two sets of moving stripes, brightest where they cross, on whatever faces the surface.
    float a = sin(5.0 * q.x + 3.0 * q.z + HOLLOW_TAU * hollowPhase(1700.0));
    float b = sin(4.0 * q.y - 5.0 * q.z + HOLLOW_TAU * hollowPhase(1300.0));
    float caustic = max(1.0 - 3.0 * abs(a + b), 0.0);
    col += hollowCol(hue + 0.55) * caustic * caustic * 0.16 * (0.6 + gDrive);
    float k = floor(q.z * 0.25);
    if (mat > 0.5) {
        float tip = smoothstep(-1.15, -0.55, q.y);
        col += hollowNote(mod(k, 4.0) * 3.0 + floor(5.0 * abs(q.x)) + SND_KEY_ROOT) * tip * 1.1;
        return;
    }
    vec2 g = reefCell(q);
    float inside = smoothstep(0.55, 0.95, 1.0 - 4.0 * dot(fract(g) - 0.5, fract(g) - 0.5));
    // The bloom walks one row a beat, eight rows round.
    float walk = max(1.0 - abs(mod(floor(g.y) - gBeats, 8.0) - 1.0), 0.0);
    col += hollowNote(mod(floor(g.x), 8.0) * 5.0) * inside * (0.12 + 0.9 * walk * gDrive + 0.3 * gSnare);
}

void hollowMote(float i, out vec3 pos, out vec3 tail, out float r, out vec3 col) {
    float h = hollowHash(i + 17.0);
    if (i < 6.0) {
        // The school: a loose ball ahead of the eye on a wandering course.
        float a = HOLLOW_TAU * hollowPhase(260.0);
        vec3 lead = vec3(0.6 * sin(a), 0.35 * sin(2.0 * a + 1.0), 3.2 + 1.3 * sin(3.0 * a) + 0.6 * sin(HOLLOW_TAU * gBars * 0.25));
        vec3 off = vec3(hollowHash(i + 1.0), hollowHash(i + 2.0), hollowHash(i + 4.0)) - 0.5;
        off += 0.15 * sin(HOLLOW_TAU * hollowPhase(1900.0) + i * vec3(2.1, 3.7, 1.3));
        float loose = 0.9 * (1.0 - 0.55 * gBuild) + 2.4 * gDrop;
        pos = lead + off * loose * vec3(1.0, 0.7, 1.6);
        tail = vec3(cos(a) * 0.8, 0.2, sin(a * 3.0)) * 2.6;
        r = 0.045 + 0.02 * h;
        col = hollowCol(gHollowTone + 0.25 + 0.1 * h) * (0.9 + 0.5 * gThump);
        return;
    }
    // Bubbles: buoyant, wobbling, a fresh pulse of size on each kick.
    float rise = fract(h * 5.0 + hollowPhase(500.0 + 50.0 * floor(h * 4.0)));
    float z = mod(h * 16.0 - gEye.z, 8.0) + 0.6;
    pos = vec3((hollowHash(i) - 0.5) * 1.8 + 0.07 * sin(20.0 * rise + i), -1.3 + 2.6 * rise, z);
    tail = vec3(0.0);
    r = (0.02 + 0.035 * rise) * (1.0 + 0.8 * gKick);
    col = hollowCol(gHollowTone + 0.6) * 0.7;
}

vec3 hollowBack(vec3 rd) {
    float up = max(rd.y * 0.7 + rd.z * 0.7, 0.0);
    float ray = sin(23.0 * rd.x / (1.2 - rd.y) + HOLLOW_TAU * hollowPhase(240.0)) * sin(11.0 * rd.x / (1.2 - rd.y) - HOLLOW_TAU * hollowPhase(170.0));
    vec3 water = hollowCol(gHollowTone + 0.55);
    return water * (pow(up, 5.0) * (0.14 + 0.12 * ray * ray) + 0.02) * (1.0 + 0.5 * gBuild);
}

//#include lib_hollow_march

void main() {
    vec2 uv = view();
    hollowSetup();
    gHollowTone += 0.45;
    vec3 ro;
    vec3 rd;
    hollowView(uv, ro, rd);
    fragColor = hollowFinish(hollowTrace(ro, rd), 1.35);
}

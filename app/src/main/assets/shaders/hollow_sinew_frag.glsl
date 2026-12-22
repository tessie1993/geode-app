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

#define HOLLOW_MOTES 7

// Hollow Sinew: the family's opener. A flight down a blood vessel of living tissue: the wall is cords
// of sinew wound along it, tendons cross beside the way, and the whole passage beats.
//
// The beat sends a pressure bulge down the wall; a snare plucks the tendons, which ring and settle;
// kicks send nerve pulses along the cords; red cells tumble past in the flow, bunch in a build-up and
// scatter on a drop; a heart waits at the far end. Sections re-wind the cords.
// Morph tightens the weave. Worst case 90 steps, no noise.

vec2 hollowMap(vec3 p) {
    gHollowMat = 0.0;
    float r = length(p.xy);
    float th = (abs(p.y) + abs(p.x) > 0.0 ? atan(p.y, p.x) : 0.0);
    float twist = 0.7853982 * p.z + 1.5 * sin(0.3926991 * p.z);
    float cord = sin(6.0 * th + twist);
    // Pressure: a swelling that travels one lattice of 4 units a beat.
    float surge = sin(1.5707963 * p.z - HOLLOW_TAU * fract(gBeats));
    surge = max(surge, 0.0);
    float wall = 1.55 + 0.3 * sin(0.7853982 * p.z + th) - r - (0.1 + 0.2 * gHollowForm) * cord
        + 0.14 * gDrive * surge * surge - 0.12 * gBuild;
    // One tendon to every two units of the way, each turned from the last, passing beside the axis.
    float k = floor(p.z * 0.5);
    vec3 q = vec3(p.xy, p.z - 2.0 * k - 1.0);
    q.xy = hollowRot(2.4 * mod(k, 8.0) + 1.2 * hollowSection(9.0)) * q.xy;
    float pluck = 0.22 * gSnareBounce * max(1.0 - q.y * q.y * 0.5, 0.0);
    float tendon = length(vec2(q.x - 0.78 - pluck, q.z + 0.3 * sin(1.5 * q.y))) - (0.07 + 0.13 * gHollowForm) * (1.0 + 0.5 * q.y * q.y);
    vec2 m = vec2(wall, 3.0 * th / HOLLOW_TAU * 6.0 + 0.75 * p.z + 0.6 * cord);
    float d = hollowSmin(wall, tendon, 0.5);
    if (tendon < wall) gHollowMat = 1.0;
    m.x = d;
    return m;
}

void hollowSkin(inout vec3 col, vec3 q, vec2 m, float mat, float hue, float ndv, float occ) {
    if (mat > 0.5) {
        // The tendons carry the note being played.
        float k = floor(q.z * 0.5);
        col += hollowNote(SND_PITCH_CLASS + mod(k, 3.0) * 4.0) * (0.25 + 0.5 * gSnare) * (0.4 + ndv);
        return;
    }
    float th = atan(q.y, q.x);
    float nerve = smoothstep(0.82, 1.0, sin(6.0 * th + 0.7853982 * q.z + 1.5 * sin(0.3926991 * q.z)));
    // Nerve pulses: beads running along the cords, one set a bar, the kick lights them.
    float bead = max(1.0 - 3.0 * abs(fract(q.z * 0.25 - gBars + 0.17 * floor(th * 0.9549)) - 0.5), 0.0);
    col += hollowCol(hue + 0.8) * nerve * bead * bead * (0.15 * gDrive + 1.3 * gKick);
}

void hollowMote(float i, out vec3 pos, out vec3 tail, out float r, out vec3 col) {
    float h = hollowHash(i + 3.0);
    float z = mod(h * 16.0 - gEye.z + 16.0 * hollowPhase(600.0 + 40.0 * floor(h * 5.0)) + 0.5 * gBeats, 16.0);
    float a = HOLLOW_TAU * (hollowHash(i + 7.0) + hollowPhase(90.0));
    float rad = (0.35 + 0.6 * hollowHash(i + 11.0)) * (1.0 - 0.6 * gBuild) + 1.1 * gDrop * (1.0 - gDrop * 0.5);
    pos = vec3(rad * cos(a), rad * sin(a), z);
    // A disc tumbling: its long side turns over.
    float tumble = HOLLOW_TAU * (h + hollowPhase(1400.0));
    tail = vec3(cos(tumble), sin(tumble), 0.3) * 1.4;
    r = 0.055 + 0.03 * h + 0.025 * gThump;
    col = hollowCol(gHollowTone + 0.08 * h) * vec3(1.6, 0.45, 0.4) * 0.8;
}

vec3 hollowBack(vec3 rd) {
    float c = max(rd.z, 0.0);
    float lub = gThump + 0.6 * gKick;
    float heart = pow(c, 60.0 - 30.0 * min(lub, 1.0));
    return hollowCol(gHollowTone + 0.05) * vec3(1.4, 0.5, 0.5) * heart * (0.25 + 0.45 * lub);
}

//#include lib_hollow_march

void main() {
    vec2 uv = view();
    hollowSetup();
    vec3 ro;
    vec3 rd;
    hollowView(uv, ro, rd);
    fragColor = hollowFinish(hollowTrace(ro, rd), 1.0);
}

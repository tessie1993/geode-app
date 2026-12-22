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

#define HOLLOW_MOTES 6

// Hollow Shell: a flight up the middle of a great spiral shell lying in the deep. The nacre wall winds
// turn inside turn, pearls rest in it, sand of light runs down the spiral and a slow galaxy turns at
// the mouth.
//
// The shell holds the sound: its whorls light with the spectrum, low in the middle and high outward;
// the nacre's colour slides with tension and key; pearls bounce off their beds on the kick and ring
// down; grains spiral outward on the beat and are flung by the drop.
// Morph winds the wall from loose turns to tight ones. Worst case 90 steps, no noise.

vec2 hollowMap(vec3 p) {
    gHollowMat = 0.0;
    float r = max(length(p.xy), 1.0e-3);
    float th = (abs(p.y) + abs(p.x) > 0.0 ? atan(p.y, p.x) : 0.0) / HOLLOW_TAU;
    float b = mix(0.9, 0.42, gHollowForm);
    float turn = log(r) / b - th - 0.125 * p.z;
    float c = turn - floor(turn + 0.5);
    float wall = abs(c) * b * r / sqrt(1.0 + 0.0253 * b * b + 0.62 * b * b * r * r) - 0.035 * (1.0 + r);
    // Growth ribs across the whorls, standing up with the kick's ring.
    if (wall < 0.15) {
        wall -= 0.022 * smoothstep(0.4, 1.0, sin(HOLLOW_TAU * (3.0 * th + 0.625 * p.z))) * (1.0 + 2.0 * hollowKickRing(p.z));
    }
    float d = max(wall, 0.55 + 0.05 * sin(1.5707963 * p.z) - r);
    d = min(d, 3.6 - r);
    vec2 m = vec2(d, 10.0 * (th + 0.125 * p.z) + 6.0 * log(r));
    // Pearls: one to every two units, a golden angle apart, thrown inward by the kick and settling.
    float k = floor(p.z * 0.5);
    float z = p.z - 2.0 * k - 1.0;
    float rad = 1.0 - 0.3 * abs(gKickBounce);
    // The ring the pearls lie on: exact only near it.
    float bound = max(abs(z), abs(r - rad)) - 0.22;
    if (bound < 0.15) {
        float a = 2.3999632 * mod(k, 8.0);
        float size = 0.13 + 0.09 * hollowHash(mod(k, 8.0) + gSection) * gSecGrow;
        hollowAdd(m, length(vec3(p.xy - rad * vec2(cos(a), sin(a)), z)) - size, 0.5, 1.0);
    } else {
        m.x = min(m.x, bound);
    }
    return m;
}

void hollowSkin(inout vec3 col, vec3 q, vec2 m, float mat, float hue, float ndv, float occ) {
    if (mat > 0.5) {
        float k = floor(q.z * 0.5);
        vec3 film = 0.5 + 0.5 * cos(HOLLOW_TAU * (ndv * 1.3 + hue + vec3(0.0, 0.33, 0.67)));
        col += film * 0.22 + hollowNote(mod(k, 8.0) * 5.0 + SND_KEY_ROOT) * (0.3 + 0.7 * (1.0 - ndv));
        return;
    }
    float r = length(q.xy);
    // Nacre: thin-film bands that shift with the view and the harmony.
    vec3 film = 0.5 + 0.5 * cos(HOLLOW_TAU * (ndv * 1.6 + 0.3 * r + gTension + SND_KEY_HUE + vec3(0.0, 0.33, 0.67)));
    float x = clamp(log(max(r, 0.55) / 0.55) / 1.9, 0.0, 1.0);
    float level = clamp(sndSpectrum(0.05 + 0.85 * x) * 1.4 * gDrive, 0.0, 1.0);
    float whorl = hollowCut(m.y * 0.5 + 0.5);
    col += film * (1.0 - ndv) * 0.3 * occ + hollowCol(hue + x) * level * level * (0.12 + 0.9 * whorl);
}

void hollowMote(float i, out vec3 pos, out vec3 tail, out float r, out vec3 col) {
    float h = hollowHash(i + 97.0);
    // Grains on a logarithmic spiral, sliding outward, a turn every few beats.
    float u = fract(h + gBeats * 0.125);
    float rad = 0.25 * exp(1.6 * u) * (1.0 + 0.9 * gDrop);
    float a = HOLLOW_TAU * (u * 1.5 + hollowHash(i) + hollowPhase(140.0));
    float z = mod(hollowHash(i + 5.0) * 8.0 - gEye.z * 1.0, 8.0) + 0.4;
    pos = vec3(rad * cos(a), rad * sin(a), z);
    tail = vec3(-sin(a), cos(a), 0.0) * (1.0 + 2.0 * u);
    r = (0.018 + 0.02 * h + 0.02 * gHat) * sin(3.14159265 * u);
    col = hollowCol(gHollowTone + 0.3 * u + 0.5) * (0.7 + 1.1 * gDrive);
}

vec3 hollowBack(vec3 rd) {
    float l = length(rd.xy) + 1.0e-4;
    float arm = 0.5 + 0.5 * sin(2.0 * atan(rd.y, rd.x + 1.0e-5) + 9.0 * log(l) - HOLLOW_TAU * hollowPhase(400.0));
    float disc = exp(-9.0 * l) * step(0.0, rd.z);
    return hollowCol(gHollowTone + SND_KEY_HUE + 0.2) * disc * (0.15 + 0.7 * arm * arm + 0.2 * gBuild);
}

//#include lib_hollow_march

void main() {
    vec2 uv = view();
    hollowSetup();
    gHollowTone += 0.55;
    gHollowStride = 0.7;
    vec3 ro;
    vec3 rd;
    hollowView(uv, ro, rd);
    fragColor = hollowFinish(hollowTrace(ro, rd), 1.0);
}

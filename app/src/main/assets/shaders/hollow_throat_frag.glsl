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

// Hollow Throat: a flight down the gullet of something vast. Soft folded walls, rings of muscle that
// close the way almost shut and pass on down it, rows of teeth, glowing things being swallowed, and at
// the bottom an eye looking back.
//
// Each kick sends a swallow down the passage; the teeth snap on the snare and spring open; the folds
// shiver with the waveform; morsels spiral past, rushing on a drop; the eye dilates through a build-up
// and turns to look somewhere new each phrase.
// Morph works the muscle harder. Worst case 90 steps, no noise.

vec2 hollowMap(vec3 p) {
    gHollowMat = 0.0;
    float r = length(p.xy);
    float th = (abs(p.y) + abs(p.x) > 0.0 ? atan(p.y, p.x) : 0.0);
    float squeeze = 0.5 + 0.5 * sin(0.7853982 * p.z - uTime * HOLLOW_RATE(260));
    squeeze *= squeeze;
    float bore = 1.65 - (0.35 + 0.65 * gHollowForm) * squeeze - 0.1 * gBuild;
    if (gKick > 0.0) bore -= 0.3 * hollowKickRing(p.z);
    float fold = sin(9.0 * th + 0.6 * sin(0.7853982 * p.z) + 1.3 * gTension * sin(1.5707963 * p.z));
    float d = bore - r - (0.06 + 0.16 * gHollowForm) * (0.4 + squeeze) * fold;
    vec2 m = vec2(d * 0.8, 9.0 * th / HOLLOW_TAU + 0.3 * sin(1.5707963 * p.z));
    // Teeth: a ring of twelve every four units, pointing in; alternate rings turned half a tooth.
    float k = floor(p.z * 0.25);
    float z = p.z - 4.0 * k - 2.0;
    if (abs(z) < 0.35) {
        float sector = HOLLOW_TAU / 12.0;
        float a = th + 0.5 * sector * mod(k, 2.0);
        float local = a - sector * floor(a / sector + 0.5);
        vec3 t = vec3(r, local * r, z);
        float bite = 0.6 + 0.35 * gSnare * (1.0 - 0.3 * gHollowForm) + 0.08 * gSnareBounce;
        float len = clamp((bore + 0.1 - r) / bite, 0.0, 1.0);
        float tooth = max(length(t.yz) - 0.2 * (1.0 - len), bore - bite - r);
        hollowAdd(m, tooth * 0.75, 0.5, 1.0);
    } else {
        m.x = min(m.x, max(abs(z) - 0.2, 0.55 - r));
    }
    return m;
}

void hollowSkin(inout vec3 col, vec3 q, vec2 m, float mat, float hue, float ndv, float occ) {
    if (mat > 0.5) {
        float tip = smoothstep(1.5, 0.7, length(q.xy));
        col *= 1.4;
        col += mix(vec3(0.5, 0.45, 0.35), hollowCol(hue + 0.6), 0.5) * (0.12 + 0.5 * tip * (0.3 + gSnare));
        return;
    }
    float th = atan(q.y, q.x);
    float wave = sndWave(fract(q.z * 0.25)) * gDrive;
    float voice = max(1.0 - 9.0 * abs(sin(4.5 * th) - 1.4 * wave), 0.0);
    col += hollowCol(hue + 0.75) * voice * voice * (0.1 + 0.4 * gThump + 0.25 * gDrive) * occ;
}

void hollowMote(float i, out vec3 pos, out vec3 tail, out float r, out vec3 col) {
    float h = hollowHash(i + 61.0);
    // Swallowed: round and down, quicker than the eye, jerked forward by each beat.
    float z = mod(h * 16.0 - gEye.z + 16.0 * hollowPhase(520.0) + gBeats * 0.7 + 3.0 * gDrop, 16.0);
    float a = HOLLOW_TAU * (hollowHash(i + 3.0) + hollowPhase(330.0)) + z * 0.6;
    float rad = 0.3 + 0.45 * hollowHash(i + 6.0);
    rad *= 1.0 - 0.5 * gBuild;
    pos = vec3(rad * cos(a), rad * sin(a), z);
    tail = vec3(-sin(a) * 0.5, cos(a) * 0.5, 1.0) * (1.0 + 2.0 * gDrop);
    float pc = mod(i * 7.0, 12.0);
    r = 0.03 + 0.03 * sndChroma(pc) * gDrive;
    col = hollowNote(pc) * 1.3 + hollowCol(gHollowTone + h) * 0.2;
}

vec3 hollowBack(vec3 rd) {
    vec2 look = 0.09 * vec2(hollowPhrase(31.0) - 0.5, hollowPhrase(37.0) - 0.5);
    vec2 e = rd.xy - look * 0.5;
    float ball = length(e * vec2(1.0, 1.5 + 6.0 * smoothstep(0.93, 1.0, gPhrasePh) * (1.0 - smoothstep(0.985, 1.0, gPhrasePh))));
    float iris = smoothstep(0.17, 0.13, ball);
    float slit = length((e - look) * vec2(3.5 - 2.4 * min(gBuild + gKick * 0.5, 1.0), 1.0));
    float pupil = smoothstep(0.05, 0.075, slit);
    float fibres = 0.7 + 0.3 * sin(24.0 * atan(e.y, e.x));
    return hollowCol(gHollowTone + 0.3 + SND_KEY_HUE) * iris * pupil * fibres * 0.45 * step(0.0, rd.z);
}

//#include lib_hollow_march

void main() {
    vec2 uv = view();
    hollowSetup();
    gHollowTone += 1.8;
    vec3 ro;
    vec3 rd;
    hollowView(uv, ro, rd);
    fragColor = hollowFinish(hollowTrace(ro, rd), 1.0);
}

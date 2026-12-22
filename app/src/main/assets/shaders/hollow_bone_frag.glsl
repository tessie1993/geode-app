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

// Hollow Bone: a flight through the living marrow of a great bone: a spongy lattice of rooms joined
// through round windows, soft marrow drops wandering among the struts, blood cells tumbling through
// and a warm core deep inside.
//
// The marrow drops orbit, meet the struts and melt into them, and jump on each kick; stress lines run
// the struts with the mids and light by the note; the sponge thins through a build-up; the drop flings
// the cells; each section grows the drops anew.
// Morph ages the bone from thick walls to thin struts. Worst case 90 steps, no noise.

vec2 hollowMap(vec3 p) {
    gHollowMat = 0.0;
    vec3 q = p * 1.5707963;
    vec3 c = cos(q);
    float f = c.x + c.y + c.z + mix(0.55, -0.75, gHollowForm) - 0.35 * gBuild;
    float room = f / (1.5707963 * max(length(sin(q)), 0.6));
    vec3 q2 = p * 6.2831853;
    float pit = dot(sin(q2), cos(q2.yzx)) * 0.03 + 0.03;
    float d = room + pit;
    // Marrow: one drop to every two units, circling beside the way, hopping on the kick.
    float k = floor(p.z * 0.5);
    float z = p.z - 2.0 * k - 1.0;
    float relief = 2.5 * (c.x * c.y + c.y * c.z + c.z * c.x) + 0.5;
    // Out of the drops' slab the march is held to the way in, so it cannot step over one.
    // No closer than this to the ring the drop swims in: beyond the melt's reach it changes nothing.
    float least = 0.8 * max(abs(z), abs(length(p.xy) - 0.75)) - 0.6;
    if (least > d + 0.4) return vec2(d, relief);
    float h = hollowHash(mod(k, 8.0) + 51.0);
    float a = HOLLOW_TAU * (h + hollowPhase(200.0 + 30.0 * mod(k, 3.0)));
    vec3 o = vec3(p.x - 0.75 * cos(a), p.y - 0.75 * sin(a) - 0.3 * gKickBounce, z - 0.3 * sin(2.0 * a));
    float size = (0.14 + 0.2 * hollowSection(mod(k, 8.0))) * (0.4 + 0.6 * gSecGrow);
    float drop = length(o * vec3(1.0, 1.0 - 0.25 * gKickBounce, 1.0)) * 0.8 - size;
    if (drop < d) {
        gHollowMat = 1.0;
        relief = 9.0 * o.y;
    }
    return vec2(hollowSmin(d, drop, 0.4), relief);
}

void hollowSkin(inout vec3 col, vec3 q, vec2 m, float mat, float hue, float ndv, float occ) {
    if (mat > 0.5) {
        float k = floor(q.z * 0.5);
        col += (hollowCol(gHollowTone + 0.05) * vec3(1.4, 0.7, 0.3) * 0.35 + hollowNote(mod(k, 8.0) * 7.0 + SND_KEY_ROOT) * 0.6)
            * (0.35 + 0.65 * ndv) * (0.7 + 0.6 * gThump);
        return;
    }
    vec3 c = cos(q * 1.5707963);
    float stress = max(1.0 - 4.0 * abs(fract(0.35 * (c.x + c.y * 2.0 + c.z * 3.0) + q.z * 0.25 - gBars) - 0.5), 0.0);
    float mids = clamp(0.5 * sndEq(0.5), 0.0, 1.0) * gDrive;
    col += hollowNote(SND_PITCH_CLASS) * stress * stress * (0.2 + 0.5 * mids + 0.4 * gSnare) * occ;
}

void hollowMote(float i, out vec3 pos, out vec3 tail, out float r, out vec3 col) {
    float h = hollowHash(i + 83.0);
    float z = mod(h * 16.0 - gEye.z + 16.0 * hollowPhase(380.0 + 25.0 * floor(h * 6.0)), 16.0);
    float a = HOLLOW_TAU * (hollowHash(i + 2.0) + hollowPhase(120.0));
    vec2 base = (0.25 + 0.65 * hollowHash(i + 8.0)) * vec2(cos(a), sin(a));
    base += 0.12 * sin(HOLLOW_TAU * hollowPhase(800.0) + i * vec2(1.7, 2.9));
    base *= 1.0 + 1.2 * gDrop;
    pos = vec3(base, z);
    float spin = HOLLOW_TAU * (h + hollowPhase(1600.0));
    tail = vec3(cos(spin), sin(spin), 0.4) * 1.3;
    bool white = i > 5.0;
    r = (white ? 0.075 : 0.05) * (1.0 + 0.4 * gKick);
    col = white ? hollowCol(gHollowTone + 0.6) * 0.5 : vec3(1.3, 0.25, 0.2) * 0.7;
}

vec3 hollowBack(vec3 rd) {
    float c = max(rd.z, 0.0);
    float pulse = 0.2 + 0.2 * gThump + 0.25 * gBuild;
    return hollowCol(gHollowTone + 0.08) * vec3(1.3, 0.8, 0.45) * (pow(c, 30.0) * pulse + pow(c, 4.0) * 0.035);
}

//#include lib_hollow_march

void main() {
    vec2 uv = view();
    hollowSetup();
    gHollowTone += 1.05;
    gHollowStride = 0.72;
    gHollowFar *= 0.92;
    vec3 ro;
    vec3 rd;
    hollowView(uv, ro, rd);
    fragColor = hollowFinish(hollowTrace(ro, rd), 1.5);
}

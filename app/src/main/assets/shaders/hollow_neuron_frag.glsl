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

// Hollow Neuron: a flight through open dark strung with nerve: cell bodies at the nodes of a lattice,
// fibres between them on every side, signals running the fibres and a storm of thought far off.
//
// Each cell fires with its own note; the kick's pulse spreads outward through the net, swelling the
// cells it passes; signals leap node to node on the beat; snares spark the synapses midway; a build-up
// drives the signals faster and a drop fires the whole net.
// Morph feeds the net. Worst case 90 steps, no noise.

vec3 neuronWarp(vec3 p) {
    vec3 q = p + vec3(1.0, 1.0, 0.0);
    q += 0.12 * sin(q.yzx * 1.5707963);
    return q;
}

/** 1 where the firing front, leaving the axis with each kick, is passing a node. */
float neuronFront(vec3 node) {
    float far = length(node.xy) + 0.45 * max(node.z - gEye.z, 0.0);
    return max(1.0 - 0.9 * abs(far - mix(0.8, 7.0, 1.0 - gKick)), 0.0) * smoothstep(0.0, 0.2, gKick);
}

vec2 hollowMap(vec3 p) {
    gHollowMat = 0.0;
    vec3 q = neuronWarp(p);
    vec3 id = floor(q * 0.5 + 0.5);
    vec3 c = q - 2.0 * id;
    float thick = 0.035 + 0.1 * gHollowForm;
    float fibre = min(length(c.xy), min(length(c.yz), length(c.zx))) - thick;
    float body = length(c) - (0.3 + 0.4 * gHollowForm);
    // Only near a cell body: its own swell, the passing front, and a spiny skin of dendrites.
    if (body < 0.4) {
        float h = hollowHash(dot(id, vec3(1.0, 17.0, 0.0)) + mod(id.z, 8.0) * 5.0);
        body -= 0.16 * neuronFront(vec3(2.0 * id.xy - 1.0, 2.0 * id.z)) + 0.07 * (h - 0.5) + 0.06 * gThump * step(0.5, h);
        body -= 0.035 * sin(17.0 * c.x) * sin(17.0 * c.y) * sin(17.0 * c.z) * (1.0 + 1.5 * gTension);
    } else {
        body -= 0.14;
    }
    float d = hollowSmin(fibre, body, 0.35);
    if (body < fibre) gHollowMat = 1.0;
    return vec2(d * 0.75, 4.0 * length(c) + 0.5);
}

void hollowSkin(inout vec3 col, vec3 q, vec2 m, float mat, float hue, float ndv, float occ) {
    vec3 w = neuronWarp(q);
    vec3 id = floor(w * 0.5 + 0.5);
    float h = hollowHash(dot(id, vec3(1.0, 17.0, 0.0)) + mod(id.z, 8.0) * 5.0);
    float pc = floor(h * 12.0);
    vec3 node = vec3(2.0 * id.xy - 1.0, 2.0 * id.z);
    float fire = neuronFront(node) + gDrop * step(0.35, h);
    if (mat > 0.5) {
        col += hollowNote(pc) * (0.25 + 0.75 * (1.0 - ndv)) + hollowCol(hue + 0.3) * fire * (0.3 + 0.6 * ndv);
        return;
    }
    vec3 c = abs(w - 2.0 * id);
    float along = max(c.x, max(c.y, c.z));
    float spark = max(1.0 - 9.0 * abs(along - 0.95), 0.0) * gSnare;
    float signal = max(1.0 - 6.0 * abs(along - fract(gBars * 2.0 + h + gBuild)), 0.0);
    col += hollowCol(hue + 0.5) * (spark * 1.5 + signal * signal * gDrive * 0.7 + fire * 0.4);
}

void hollowMote(float i, out vec3 pos, out vec3 tail, out float r, out vec3 col) {
    // Signals: each runs one fibre along the way, or across it, node to node, in beat time.
    float h = hollowHash(i + 71.0);
    float run = gBeats * (0.5 + 0.5 * floor(h * 2.0)) + 4.0 * gBuild + h * 8.0;
    vec2 line = vec2(hollowHash(i + 1.0) < 0.5 ? -1.0 : 1.0, hollowHash(i + 2.0) < 0.5 ? -1.0 : 1.0);
    float dir = hollowHash(i + 4.0) < 0.5 ? -1.0 : 1.0;
    if (i < 5.0) {
        float z = mod(h * 16.0 + dir * run * 2.0 - gEye.z, 16.0);
        pos = vec3(line, z);
        tail = vec3(0.0, 0.0, 3.0);
    } else {
        float z = mod(floor(h * 8.0) * 2.0 - gEye.z, 16.0);
        float x = mod(run * 2.0 * dir, 8.0) - 4.0;
        pos = vec3(x, line.y, z);
        tail = vec3(3.0, 0.0, 0.0);
    }
    r = 0.04 + 0.04 * gHat + 0.03 * gDrop;
    col = hollowCol(gHollowTone + 0.4 + 0.3 * h) * (0.5 + 1.4 * gDrive);
}

vec3 hollowBack(vec3 rd) {
    float cloud = sin(5.0 * rd.x + 2.0 * sin(7.0 * rd.y)) * sin(6.0 * rd.y - 3.0 * sin(4.0 * rd.x + HOLLOW_TAU * hollowPhase(130.0)));
    float storm = max(cloud, 0.0);
    return hollowCol(gHollowTone + 0.6 + 0.2 * hollowSection(6.0)) * storm * storm * (0.05 + 0.12 * gKick + 0.1 * gBuild) * step(0.0, rd.z);
}

//#include lib_hollow_march

void main() {
    vec2 uv = view();
    hollowSetup();
    gHollowTone += 0.8;
    gHollowStride = 0.92;
    gHollowBore = 0.2;
    vec3 ro;
    vec3 rd;
    hollowView(uv, ro, rd);
    fragColor = hollowFinish(hollowTrace(ro, rd), 1.7);
}

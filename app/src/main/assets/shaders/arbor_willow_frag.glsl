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

// Arbor Willow: a weeping willow on the edge of a still pond at night, its
// curtain of leaf strands hanging to the water, fireflies drifting through
// it. Raymarched, orbited with camAround.
//
// Two fields. The limbs are arborTree with gravity (`bend`): every child turns
// toward world down in proportion to how far off vertical it already is, so
// the limbs arch out and sag. The curtain is NOT grown off the tips: a strand
// long enough to reach the water leaves its own subtree's fold region and the
// fold would chop it into dashes. It is a separate polar repetition of plumb
// strands on three rings under the crown, each starting at the crown's
// underside and swaying from its top like a pendulum. The pond is a plane,
// solved analytically rather than marched, and everything is cut at its
// surface so the strands end ON the water.
//
// ---- audio ------------------------------------------------------------------
//
// Mid is the WEIGHT. SND_MID_PRESENCE (slew-limited) adds to the limbs' gravity and
// lowers the curtain's hem toward the pond together: a rich mid range drags
// the whole tree down, a thin one lets it lift. Kick (SND_KICK_ENV) sends a ripple
// ring out across the pond from the trunk, as a normal perturbation that only
// bends the moon's reflection. Hat (SND_HAT_ENV) startles the fireflies: their
// swarm radius jumps out and settles back as the envelope falls. Brightness
// follows (0.5 * (SND_BASS_PRESENCE + SND_MID_PRESENCE)) only.
//
// ---- macros -----------------------------------------------------------------
//
// Speed scales every clock (curtain sway, water lap, fireflies).
// Complexity: uMorph adds a fold level (arbLevels) and a fourth curtain ring.
// Chaos: uTurbulence and uWarp shake the per-level twist and the strands'
// sway into a wind-torn curtain; uTwist winds the canopy into a spiral.
// Colour: leaves, sky and fireflies from pal(). Energy: uIntensity scales the
// mid weight, the kick ripple and the hat startle. Space: camAround, the rig's
// orbit and dolly. Knobs (lib_arbor's roles, offsets from 0.5 so off is the
// tuned look): k0 PULSE the emission, k1 TEXTURE the limbs' girth, k2 FLOW
// added to the Chaos bend, k3 TONE the palette position, k4 BUILD the
// fireflies' glow, k5 SPACE the reach through the night air.

#define WL_MAX_STEPS 112
#define WL_FAR 30.0
#define WL_WATER -2.3
#define WL_FIREFLIES 10
#define WL_TRUNK_Y (WL_WATER - 0.05)

ArborForm gF;
float gGrow;
float gHem;
float gSway;
float gTime;
float gRings;
/** The curtain strands' radius (density). */
float gStrand;

/** Height of the crown's underside above radius r: the curtain's top. */
float crownUnder(float r) {
    return WL_TRUNK_Y + 3.4 - 0.22 * r * r;
}

float curtain(vec3 p) {
    float r = length(p.xz);
    float ring = clamp(floor((r - 0.9) / 0.75 + 0.5), 0.0, gRings - 1.0);
    float R = 0.9 + 0.75 * ring;
    float n = 16.0 + 9.0 * ring;
    float w = ARB_TAU / n;
    float a = atan(p.z, p.x);
    float cell = floor(a / w + 0.5);
    float da = a - cell * w;
    float h = hash11(cell * 7.31 + ring * 113.0);
    float top = crownUnder(R);
    float hem = WL_WATER + 0.05 + gHem * (0.4 + 0.6 * h);
    // Pendulum sway, zero at the strand's top and growing toward the hem.
    float drop = clamp((top - p.y) / max(top - hem, 0.1), 0.0, 1.0);
    float sway = gSway * drop * drop * sin(gTime * (0.6 + 0.3 * h) + h * 6.2831);
    vec2 q = vec2(r - R + 0.12 * h, r * sin(da) - sway);
    float vy = max(p.y - top, 0.0) + max(hem - p.y, 0.0);
    float rad = gStrand * (1.0 + 0.35 * sin(p.y * 22.0 + h * 9.0));
    return length(vec3(q, vy)) - rad;
}

/** The world: the tree and the curtain, cut at the pond. mat.x is 1 on the curtain, 0 on the limbs. */
ArborHit arborMap(vec3 p) {
    ArborHit h = arborTree(p - vec3(0.0, WL_TRUNK_Y, 0.0), gF, gGrow);
    float c = curtain(p) * 0.8;
    h.mat.x = step(c, h.d);
    h.d = max(min(h.d, c), WL_WATER - p.y);
    return h;
}

//#include lib_arbor_field

vec3 skyCol(vec3 rd, vec3 moonDir, float hue) {
    float up = clamp(rd.y * 0.5 + 0.5, 0.0, 1.0);
    vec3 c = mix(pal(hue) * 0.16 + vec3(0.02, 0.035, 0.05), pal(hue + 0.15) * 0.02 + vec3(0.004, 0.006, 0.02),
                 smoothstep(0.45, 1.0, up));
    float m = dot(rd, moonDir);
    c += vec3(0.9, 0.95, 1.0) * smoothstep(0.9993, 0.9996, m);
    c += vec3(0.35, 0.45, 0.55) * pow(max(m, 0.0), 60.0) * 0.5;
    return c;
}

void main() {
    vec2 uv = arbView();
    // The normalization shell (lib_arbor): every variable from its driver, mapped to its range here, once.
    ArborIn N = arborIn();
    float chaos = arbSpan(N.chaos, 0.0, 0.0, 2.0);
    float reach = arbSpan(N.reach, 1.0, 0.8, 1.2);
    float glow = arbSpan(N.glow, 1.0, 0.5, 1.5);
    float emit = arbSpan(N.emit, 1.0, 0.75, 1.25);
    float hueShift = arbSpan(N.tone, 0.0, -0.3, 0.3);
    gStrand = arbSpan(N.density, 0.022, 0.016, 0.03);

    float t = uTime;  // uTime already integrates Speed (ShaderScene::update)
    float energy = uIntensity;
    float swell = clamp((0.5 * (SND_BASS_PRESENCE * uSoundDrive + SND_MID_PRESENCE * uSoundDrive)), 0.0, 1.5);
    float mid = clamp(SND_MID_PRESENCE * uSoundDrive, 0.0, 1.5) * energy;
    float kick = clamp(SND_KICK_ENV * uSoundDrive * energy, 0.0, 1.0);
    float hat = clamp(SND_HAT_ENV * uSoundDrive * energy, 0.0, 1.0);

    gTime = t;
    gGrow = arbLevels(7.0, 1.0);
    gRings = 3.0 + floor(N.levels + 0.5);
    float twist = 2.4 + 0.05 * sin(t * 0.23) + chaos * 0.35 * sin(t * 1.7);
    float droop = 0.20 + 0.20 * mid + 0.03 * sin(t * 0.4) + chaos * 0.05 * sin(t * 2.3);
    gF = arborShape(ArborForm(2.0, 0.36, droop, twist, 0.78, 1.40, 0.065, 0.78), N);
    gHem = clamp(1.5 - 0.8 * mid, 0.2, 1.6);
    gSway = 0.10 + 0.25 * chaos;

    vec3 ro;
    vec3 rd;
    camAround(uv, 10.5, 3.0 * CAM_SPIN_UNIT, ro, rd);

    vec3 moonDir = normalize(vec3(-0.45, 0.42, 0.78));
    float hue = 0.48 + 0.05 * sin(t * 0.02) + hueShift;

    float tPlane = rd.y < -1e-4 ? (WL_WATER - ro.y) / rd.y : 1e9;
    float tMax = min(WL_FAR, tPlane);

    float tm = 0.05;
    float hitT = -1.0;
    float used = 0.0;
    float hitLevel = 0.0;
    float hitLeaf = 0.0;
    for (int i = 0; i < WL_MAX_STEPS; i++) {
        if (float(i) >= uSteps) break;
        if (tm > tMax) break;
        used = float(i);
        ArborHit h = arborField(ro + rd * tm);
        float d = h.d;
        float eps = 0.0008 * tm + 0.0005;
        if (d < eps) {
            hitT = tm;
            hitLevel = h.level;
            hitLeaf = h.mat.x;
            break;
        }
        tm += d * 0.8;
    }

    vec3 col;
    if (hitT > 0.0) {
        vec3 p = ro + rd * hitT;
        vec3 n = arborNormal(p, 0.0012 * hitT + 0.0006);
        vec3 lit = arbLight(n, rd, moonDir, 0.6, 18.0);
        float ao = arbStepAO(used, uSteps);
        vec3 bark = vec3(0.13, 0.11, 0.10);
        vec3 leaf = mix(vec3(0.45, 0.60, 0.48), pal(hue + 0.1), 0.6);
        float leafy = max(hitLeaf, smoothstep(3.0, 6.0, hitLevel));
        vec3 base = mix(bark, leaf, leafy);
        col = base * (0.18 + 0.95 * lit.x) * ao;
        col += vec3(0.6, 0.7, 0.8) * lit.y * 0.25 * ao + vec3(lit.z) * 0.15;
        // The hem catches a little moonlight thrown back off the pond.
        col += leaf * 0.15 * (1.0 - smoothstep(WL_WATER, WL_WATER + 1.5, p.y)) * leafy;
        col = mix(col, skyCol(rd, moonDir, hue), 1.0 - exp(-hitT * 0.035 / reach));
    } else if (tPlane < WL_FAR) {
        vec3 p = ro + rd * tPlane;
        float r = length(p.xz);
        // The kick's ripple ring travels outward as its envelope falls.
        float ringR = 0.6 + 6.0 * (1.0 - kick);
        float ringD = (r - ringR) * 3.0;
        float ring = exp(-ringD * ringD) * kick;
        float lap = 0.015 * sin(p.x * 3.1 + t * 0.7) * sin(p.z * 2.7 - t * 0.5);
        vec2 radial = p.xz / max(r, 1e-3) * ring * 0.35;
        vec3 n = normalize(vec3(radial.x + lap, 1.0, radial.y + lap));
        vec3 rr = reflect(rd, n);
        float fres = 0.04 + 0.96 * pow(max(1.0 - max(dot(n, -rd), 0.0), 0.0), 5.0);
        col = skyCol(rr, moonDir, hue) * (0.25 + 0.75 * fres);
        // The canopy's shade on the water, darkest under the trunk.
        col *= mix(0.35, 1.0, smoothstep(0.5, 3.5, r));
        col = mix(col, skyCol(rd, moonDir, hue) * 0.6, 1.0 - exp(-tPlane * 0.04));
    } else {
        col = skyCol(rd, moonDir, hue);
    }

    // Fireflies: points tested against the ray, hidden behind what it hit.
    float tHit = hitT > 0.0 ? hitT : min(tPlane, WL_FAR);
    float swarm = 2.2 + 1.3 * hat;
    vec3 flyCol = mix(vec3(0.75, 1.0, 0.45), pal(hue + 0.3), 0.3);
    for (int k = 0; k < WL_FIREFLIES; k++) {
        float fk = float(k);
        float a = fk * 2.39996 + t * (0.10 + 0.05 * hash11(fk));
        vec3 fp = vec3(cos(a), 0.0, sin(a)) * swarm * (0.6 + 0.6 * hash11(fk + 3.0));
        fp.y = WL_WATER + 0.6 + 2.0 * hash11(fk + 9.0) + 0.3 * sin(t * 0.7 + fk);
        vec3 w = fp - ro;
        float along = dot(w, rd);
        if (along < 0.0 || along > tHit) continue;
        float dist = length(w - rd * along);
        float twinkle = 0.6 + 0.4 * sin(t * (2.0 + hash11(fk + 5.0) * 3.0) + fk);
        col += flyCol * exp(-dist * dist * 600.0 / max(along * 0.15, 0.2)) * twinkle * 0.8 * glow;
    }

    col *= 0.85 + 0.2 * swell;
    col *= 0.75 + 0.25 * (1.0 - smoothstep(0.4, 2.2, length(uv)));
    // k0 PULSE: the emission, as lib_flame's finish.
    col *= emit;
    fragColor = vec4(grade(col), 1.0);
}

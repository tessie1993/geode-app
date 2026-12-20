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
//#include lib_bulb

// Bulb Classic: the power-8 bulb itself, framed whole and turned slowly on the
// shared rig (camAround). The family's free style and its cheapest: six
// fractal iterations (four at low Detail), one bounded march, one normal, no
// second pass. Lit like a sculpture on a plinth - a warm key from the upper
// right, a cool sky fill from above, a thin rim from behind - and coloured by
// the orbit trap, so the lobes carry nested bands of related hue rather than
// one flat tone. The background is a dim vertical wash with a halo hugging
// the silhouette (the closest a missed ray came).
//
// ---- audio ------------------------------------------------------------------
//
// Bass (sndSpectrum(0.23), steadied with sndShaped(SND_LOW)) swells the POLAR power from 8
// toward 9.1: the lobes bloom and the crust tightens on every low note, then
// relax. Only the polar power moves - the azimuth power stays 8 so no seam
// opens (see lib_bulb). The key (uKeyHue, weighted by uKeyStrength) drifts the
// palette a little. Brightness follows SND_INTENSITY only.
//
// ---- macros -----------------------------------------------------------------
//
// Speed scales the palette drift. Complexity (uMorph) adds up to two fractal
// iterations (bulbIters). Chaos (uWarp, uTurbulence, uTwist) warps and twists
// space before the fractal (bulbChaos, estimate divided by bulbChaosLip).
// Energy (uIntensity) scales the bass swell. Colour is tone(), the bronze ramp pal() tints; Space is
// the rig (camAround), its radius the k5 SPACE reach; the other knobs as lib_bulb.

#define BC_MAX_STEPS 128
#define BC_BOUND 1.25
#define BC_CAM_R 3.4
const float BC_SPIN = 4.0 * CAM_SPIN_UNIT;

// Grid cell WHOLE x LIT (see lib_bulb): the one sculpture in the family, a
// mid-tone body on a dark ground. Its own ramp is cast bronze: copper, amber
// and old gold.
vec3 tone(float t) {
    return bulbRamp(t, vec3(0.55, 0.42, 0.30), vec3(0.40, 0.30, 0.22), vec3(1.0), vec3(0.00, 0.08, 0.18));
}

float gPow;
int gIters;

/** The style's body: its distance and orbit trap (mat unused). */
BulbHit bulbMap(vec3 p) {
    vec4 tr;
    float d = bulbDE(bulbChaos(p), gPow, 8.0, vec2(0.0), gIters, tr) / bulbChaosLip();
    return BulbHit(d, tr, 0.0);
}

//#include lib_bulb_field
//#include lib_bulb_shade

void main() {
    vec2 uv = view();
    float swell = clamp(SND_INTENSITY, 0.0, 1.5);
    float bass = clamp(0.6 * sndSpectrum(0.23) + 0.4 * sndShaped(SND_LOW), 0.0, 1.2);
    gPow = 8.0 + 0.9 * bass * bulbEnergy();
    gIters = bulbIters(6);

    vec3 ro;
    vec3 rd;
    camAround(uv, bulbOrbit(BC_CAM_R), BC_SPIN, ro, rd);

    float hue = 0.04 * sin(bulbTime() * 0.021) + 0.12 * uKeyStrength * sin(BULB_TAU * uKeyHue);

    float hitT = -1.0;
    float used = 0.0;
    float near = 1e3;
    vec4 trap = vec4(1.0);
    // The grown body (lib_grow: a twin aside, children out of the crust, a layer opened) reaches past the
    // bound by growSlack while a control is on; BC_BOUND itself at rest.
    vec2 tb = bulbBound(ro, rd, vec3(0.0), BC_BOUND + growSlack(BC_BOUND, 1.0, 0.2));
    if (tb.y > 0.0) {
        float t = tb.x;
        for (int i = 0; i < BC_MAX_STEPS; i++) {
            if (float(i) >= uSteps) break;
            if (t > tb.y) break;
            used = float(i);
            BulbHit h = bulbField(ro + rd * t);
            float d = h.d;
            near = min(near, d);
            float eps = bulbEps(t);
            if (d < eps) {
                hitT = t;
                trap = h.trap;
                break;
            }
            t += max(d * 0.9, eps * 0.5);
        }
    }

    // Sky: a dim wash, darker below the horizon, with the silhouette halo.
    vec3 col = mix(tone(hue + 0.55) * 0.025, tone(hue + 0.45) * 0.09, smoothstep(-0.6, 0.7, rd.y));
    col += tone(hue + 0.1) * exp(-max(near, 0.0) * 9.0) * 0.18;

    if (hitT > 0.0) {
        vec3 p = ro + rd * hitT;
        vec3 n = bulbNormal(p, bulbEps(hitT));
        vec3 key = normalize(vec3(0.55, 0.72, -0.42));
        // The key's soft shadow (lib_bulb_shade), on the key's light and its highlight, by Soft shadows.
        float shade = bulbShadow(p, n, key, 2.0, bulbEps(hitT));
        float dif = max(dot(n, key), 0.0) * shade;
        float sky = 0.5 + 0.5 * n.y;
        float ndv = max(dot(n, -rd), 0.0);
        float rim = pow(max(1.0 - ndv, 0.0), 3.0);
        float spec = pow(max(dot(reflect(rd, n), key), 0.0), 20.0) * shade;
        // Creases: the trap's closest approach plus the step count.
        float ao = bulbStepAO(used) * (0.4 + 0.6 * smoothstep(0.12, 0.95, trap.x));
        // Escape colour (lib_shade): the smoothed escape count moves the bronze along its ramp.
        vec3 base = tone(hue + 0.55 * sqrt(trap.x) + 0.6 * trap.y + shadeEscape(trap.w));
        col = base * dif * vec3(1.0, 0.92, 0.80) * 0.95;
        col += base * sky * vec3(0.55, 0.65, 0.85) * 0.28;
        col += tone(hue + 0.5) * rim * 0.30;
        col += vec3(1.0, 0.95, 0.88) * spec * 0.25;
        col *= ao;
    }
    // The step glow (lib_shade): a halo where a ray crept along the body, by Bloom.
    col += tone(hue + 0.1) * 0.4 * shadeStepGlow(used, uSteps);

    col *= 0.82 + 0.2 * swell;
    col *= 0.75 + 0.25 * (1.0 - smoothstep(0.3, 2.2, length(uv)));
    fragColor = vec4(grade(col), 1.0);
}

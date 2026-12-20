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

// Bulb Contour: a power-9 bulb drawn as a hologram - a near-black glass body
// with no shading to speak of, wrapped in two families of thin neon lines:
// contours of the orbit trap (log of its closest approach, so the lines crowd
// into the creases and open out on the lobes) and rings of constant radius
// (a topographic survey of the crust). A receding neon floor grid lies far
// below, synthwave style, in a dark void.
//
// Framed MACRO (see lib_bulb's grid): the eye flies a low survey pass over
// the crust and looks down at it, so the frame is a sheet of contour lines
// with no outline, the body's horizon a thin edge near the top.
//
// Lines are antialiased with fwidth(), which needs derivatives from every
// pixel of a quad, so the line coordinates are computed for all pixels and
// the lines drawn OUTSIDE the hit branch.
//
// ---- audio ------------------------------------------------------------------
//
// The BEAT PHASE moves the lines. Both families scroll by the analyser's
// beat-clock phase (sndPhase(SND_CURVED_TIME, 2.0)), so the contours flow outward over the
// body once per beat and stay locked to the tempo, wrapping seamlessly; when
// the tempo is lost they keep the last one. The AIR band (sndSpectrum(0.93))
// thickens the lines and spreads their glow, so cymbals and breath fuzz the
// drawing. Brightness follows SND_LEVEL only.
//
// ---- macros -----------------------------------------------------------------
//
// Speed scales the floor's scroll. Complexity (uMorph) adds up to
// two fractal iterations (bulbIters) and a denser second line family. Chaos
// (uWarp, uTurbulence, uTwist) warps the body (bulbChaos, estimate divided by
// bulbChaosLip). Energy (uIntensity) scales the air's thickening. Colour is tone(), its own ramp
// pal() tints. Space is the rig: travel drifts the eye, look and shake ride
// on top (bulbAim), the dolly lowers it toward the crust.

#define BW_MAX_STEPS 128
#define BW_BOUND 1.22
/** The eye's distance from the centre, its height component, and where it looks. */
#define BW_EYE_R 1.52
#define BW_EYE_Y 0.9
#define BW_AIM_R 0.9
#define BW_LEAD 0.38
#define BW_FLOOR -1.3
const float BW_SPIN = -2.0 * CAM_SPIN_UNIT;

// Grid cell MACRO x LINE (see lib_bulb): bright lines on a black body, the
// mirror image of Ink's dark lines on paper. Its own ramp is a survey screen:
// phosphor green into cyan, with a lime second family.
vec3 tone(float t) {
    return bulbRamp(t, vec3(0.30, 0.62, 0.50), vec3(0.30, 0.38, 0.40), vec3(1.0), vec3(0.35, 0.15, 0.05));
}

int gIters;

/** The style's body: its distance and orbit trap (mat unused). */
BulbHit bulbMap(vec3 p) {
    vec4 tr;
    float d = bulbDE(bulbChaos(p), 9.0, 9.0, vec2(0.0), gIters, tr) / bulbChaosLip();
    return BulbHit(d, tr, 0.0);
}

//#include lib_bulb_field

/** A thin line on every integer of f, `w` pixels wide, antialiased. */
float lineOn(float f, float w) {
    float fw = max(fwidth(f), 1e-4);
    float dd = abs(fract(f + 0.5) - 0.5) / fw;
    return 1.0 - smoothstep(0.5 * w, 0.5 * w + 1.0, dd);
}

void main() {
    vec2 uv = view();
    float swell = clamp(SND_LEVEL, 0.0, 1.5);
    float air = clamp(clamp(sndSpectrum(0.93), 0.0, 1.0) * bulbEnergy(), 0.0, 1.5);
    float phase = sndPhase(SND_CURVED_TIME, 2.0);
    // The normalization shell (lib_bulb): Morph doubles the contour lines' density, mapped here, once.
    float dense = bulbSpan(bulbIn().iters, 1.0, 1.0, 2.0);
    gIters = bulbIters(6);

    // MACRO: a survey flight. The eye drifts low over the crust, slower than
    // Chrome and from the other side, and looks steeply down at the skin ahead,
    // so the lines fill the frame as a topographic sheet and only a sliver of
    // void shows at the top.
    float a = uCamTravel * BW_SPIN - 1.9;
    float eyeR = BW_EYE_R * (1.0 - 0.1 * uCamDolly);
    vec3 eye = normalize(vec3(cos(a), BW_EYE_Y, sin(a))) * eyeR;
    vec3 aim = normalize(vec3(cos(a - BW_LEAD), 0.25, sin(a - BW_LEAD))) * BW_AIM_R;
    vec3 ro;
    vec3 rd;
    bulbAim(uv, eye, aim, ro, rd);
    // Grow and layers (lib_grow): the body at the origin is the subject, measured from this eye, kept off it.
    growSetup(ro, 3.0, true);

    float hue = 0.78 + 0.04 * sin(bulbTime() * 0.017);

    float hitT = -1.0;
    float used = 0.0;
    vec4 trap = vec4(1.0);
    // The grown body (lib_grow: a twin aside, children out of the crust, a layer opened) reaches past the
    // bound by growSlack while a control is on; BW_BOUND itself at rest.
    vec2 tb = bulbBound(ro, rd, vec3(0.0), BW_BOUND + growSlack(BW_BOUND, 1.0, 0.2));
    if (tb.y > 0.0) {
        float t = tb.x;
        for (int i = 0; i < BW_MAX_STEPS; i++) {
            if (float(i) >= uSteps) break;
            if (t > tb.y) break;
            used = float(i);
            BulbHit h = bulbField(ro + rd * t);
            float d = h.d;
            float eps = bulbEps(t);
            if (d < eps) {
                hitT = t;
                trap = h.trap;
                break;
            }
            t += max(d * 0.9, eps * 0.5);
        }
    }

    // Line coordinates, for every pixel (zero where they do not apply).
    float fA = 0.0;
    float fB = 0.0;
    float rim = 0.0;
    float ao = 1.0;
    vec3 p = ro + rd * max(hitT, 0.0);
    if (hitT > 0.0) {
        vec3 n = bulbNormal(p, bulbEps(hitT));
        rim = pow(max(1.0 - max(dot(n, -rd), 0.0), 0.0), 2.5);
        ao = clamp(1.0 - used / 96.0 * 1.3, 0.18, 1.0);
        fA = log2(max(trap.x, 1e-4)) * 2.2 - phase;
        fB = length(p) * 16.0 * dense - phase;
    }
    // The floor plane, analytically.
    float fT = rd.y < -1e-3 ? (BW_FLOOR - ro.y) / rd.y : -1.0;
    vec2 fp = ro.xz + rd.xz * max(fT, 0.0);
    fp.y += bulbTime() * 0.4;

    float w = 0.8 + 1.8 * air;
    float lA = lineOn(fA, w);
    float lB = lineOn(fB, w * 0.7);
    float gx = lineOn(fp.x * 2.0, 1.0);
    float gz = lineOn(fp.y * 2.0, 1.0);

    vec3 col = mix(vec3(0.010, 0.004, 0.022), tone(hue + 0.1) * 0.06, smoothstep(-0.2, 0.5, rd.y));
    if (fT > 0.0 && (hitT < 0.0 || fT < hitT)) {
        float fade = exp(-fT * 0.18);
        col += tone(hue + 0.5) * max(gx, gz) * fade * 0.7;
        col += tone(hue + 0.5) * 0.04 * fade;
    }
    if (hitT > 0.0) {
        vec3 glass = vec3(0.012, 0.010, 0.02);
        col = glass + tone(hue + 0.55) * rim * (0.25 + 0.2 * air);
        // Escape colour (lib_shade): the smoothed escape count moves the lines along the ramp.
        float esc = shadeEscape(trap.w);
        col += tone(hue + esc) * lA * (0.9 + 0.3 * air) * ao;
        col += tone(hue + 0.33 + esc) * lB * 0.55 * ao;
    }
    // The step glow (lib_shade): a halo where a ray crept along the crust, by Bloom.
    col += tone(hue + 0.55) * 0.4 * shadeStepGlow(used, 96.0);

    col *= 0.85 + 0.15 * swell;
    fragColor = vec4(grade(col), 1.0);
}

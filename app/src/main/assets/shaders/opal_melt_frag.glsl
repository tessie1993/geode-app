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

// Opal Melt: famous surfaces of algebra in molten opal, running into one another through their own cone points.
//
// Fractal family: algebraic surfaces (Clebsch's cubic of 27 lines, Kummer's quartic of 16 cone points, Barth's sextic
// of 65, Chmutov's octic of beads), set in themselves without end by mirrors that are balls.
//
// Each is one equation, F(x, y, z) = 0, and a sum of two such equations is a third: so they melt. Where such a surface
// has a cone point two bodies touch in a single point; add a little to F and a neck opens there, take a little away and
// they part. THE NESTING: space is folded back at one ball, and again at a smaller one, and so on inward and outward
// (meFold), so a sheet that leaves through a ball meets itself coming back, and the whole figure hangs in the heart of
// a greater one that wraps round the eye. The skins are clear; one looks through sheet behind sheet. What is engraved
// on every skin is the next surface, the one it is about to become, as a map of its heights.
//
// ---- audio ------------------------------------------------------------------
//
//   bass       is added to F: necks open at the cone points, and close again
//   kick       a bulge runs out from the heart through ball after ball
//   snare      slides the engraving
//   mids       wring the figure, one ball against the next
//   notes      light the cone points, each by the height it sits at
//   hats       sharpen the engraved lines
//   pitch      the height of the light
//   build      the next surface to every bar, cubic, quartic, sextic
//   drop       the octic: beads on beads, and we fall inward through ball after ball
//   section    another order of surfaces, other hues
//
// ---- the six knobs ----------------------------------------------------------
//
//   PULSE    Necks        how far the bass opens and shuts the cone points
//   TEXTURE  Engraving    bare molten skin .. crowded with fine contour lines
//   FLOW     Wring        a slight turn from ball to ball .. wrung like a cloth
//   TONE     Opal         milky and pale .. dark fire; turns the hues
//   BUILD    Degree       on through the surfaces, few great sheets to many beads
//   SPACE    Nesting      one vast figure .. figures within figures close together
//
// Complexity (Morph) moves on through the surfaces, Warp and Turbulence stir the melt, Fractal doubles the beads,
// Spawn draws the balls closer, Front layer the thickness of the skins, Back layer the depth of the haze.
//
// The equations are Clebsch's, Kummer's, Barth's and Chmutov's; the code is written from scratch.

#define ME_TAU 6.2831853
#define ME_STEPS 88
#define ME_SKINS 5

vec3 gInk[12];
vec4 gMix;        // how much of each surface
vec4 gNext;       // and of the one engraved on it
float gNeck;
float gNest;      // the log of the way from ball to ball
float gFall;
float gWring;
float gRing;
float gRingK;
float gStir;
float gTime;
float gBeads;
mat3 gPose;

vec3 meInk(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    vec3 x = vec3(0.0, 4.0, 8.0) - fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x.x + k), 0.0), b = max(1.0 - abs(x.y + k), 0.0), c = max(1.0 - abs(x.z + k), 0.0);
    a.x += max(-x.z - 3.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}

/** All four at once, each brought to the same size and slope. */
vec4 meForms(vec3 p) {
    vec4 f;
    // Clebsch's cubic, its tenfold symmetry laid about the diagonal.
    vec3 q = p * 2.1;
    float s = q.x + q.y + q.z + 1.0;
    f.x = 0.085 * (q.x * q.x * q.x + q.y * q.y * q.y + q.z * q.z * q.z + 1.0 - s * s * s);
    // Kummer's quartic on a tetrahedron.
    q = p * 1.45;
    float r2 = dot(q, q);
    vec3 z = q * 1.41421;
    float a = (1.0 - q.z - z.x) * (1.0 - q.z + z.x) * (1.0 + q.z + z.y) * (1.0 + q.z - z.y);
    float m = 1.69;
    float k = r2 - m;
    f.y = 0.30 * (k * k - (3.0 * m - 1.0) / (3.0 - m) * a);
    // Barth's sextic on the golden section.
    q = p * 1.75;
    vec3 e = q * q;
    r2 = e.x + e.y + e.z - 1.0;
    f.z = 0.16 * (4.0 * (2.618034 * e.x - e.y) * (2.618034 * e.y - e.z) * (2.618034 * e.z - e.x) - 4.236068 * r2 * r2);
    f.z /= 1.0 + 0.35 * dot(e, e);
    // Chmutov's: Chebyshev's polynomial of a doubled degree in each direction; every doubling parts a bead in eight.
    q = p * 1.02;
    e = 2.0 * q * q - 1.0;
    e = 2.0 * e * e - 1.0;
    vec3 h = 2.0 * e * e - 1.0;
    f.w = 0.30 * mix(dot(e, vec3(1.0)) + 0.6, 0.6 * (dot(h, vec3(1.0)) + 1.0), gBeads) / (1.0 + 2.0 * dot(q, q) * dot(q, q));
    return f;
}

/** The fold: ball after ball, each the mirror of the next, and each turned a little against it. */
vec3 meFold(vec3 p, out float shell) {
    float r = max(length(p), 1e-4);
    float l = log(r) - gFall;
    float c = l / gNest;
    shell = c;
    float f = abs(fract(0.5 * c) - 0.5) * 2.0;
    vec3 d = p / r;
    float a = gWring * l;
    float s = sin(a), o = cos(a);
    d.xz = vec2(o * d.x - s * d.z, s * d.x + o * d.z);
    return gPose * d * exp(-gNest * (1.0 - f)) * 1.04;
}

/** x the surface that is, y the one engraved. */
vec2 meMap(vec3 p, out float shell) {
    vec3 q = meFold(p, shell);
    q += gStir * sin(q.yzx * 2.7 + vec3(0.0, 2.1, 4.2) + 0.3 * gTime);
    vec4 f = meForms(q);
    float k = shell - gRing;
    return vec2(dot(f, gMix) + gNeck + gRingK * exp(-5.0 * k * k), dot(f, gNext));
}

/** The haze behind it all: the engraved surface again, cut by a dome, in contours over marbled dark. */
vec3 meSky(vec3 d) {
    vec3 w = d * 1.9;
    for (int i = 0; i < 3; i++) w += (0.40 + 0.5 * gStir) * sin(w.yzx * (1.5 + 0.4 * float(i)) + vec3(0.0, 1.9, 4.0) + (i == 1 ? -0.13 : 0.17) * gTime);
    float v = 1.7 * w.x + 1.3 * w.y - 0.9 * w.z + 1.1 * dot(meForms(gPose * d * 0.80 + 0.13 * w), gMix + gNext);
    float px = clamp(fwidth(v) * 1.2, 0.02, 0.5);
    // Its rings too are opened into spirals by the way the level climbs.
    vec2 g = vec2(dFdx(v), dFdy(v));
    v += atan(g.y, g.x + 1e-9) / ME_TAU;
    float e = fract(v);
    float n = floor(v);
    vec3 c = meInk(0.52 + 0.05 * n) * (0.04 + 0.34 * e * e);
    c += meInk(0.10 + 0.05 * n) * 0.60 * smoothstep(1.0 - 2.0 * px - 0.04, 1.0 - 0.3 * px, e) * smoothstep(0.5, 0.2, px);
    float t = abs(fract(4.0 * v + w.z) - 0.5) * 2.0;
    return c * (0.65 + 0.5 * smoothstep(0.2, 0.9, t));
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    float live = 1.0 - neonQuiet();
    float kick = min(neonKick(), 1.0) * live;
    float snare = min(sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)), 1.0) * live;
    float hat = min(neonSparkle(), 1.0) * live;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2);
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2);
    vec3 clock = uSoundTimeSped;
    float into = smoothstep(0.0, 0.9, clamp(SND_BAR_PHASE, 0.0, 1.0));
    float barsIn = mod(SND_BAR_COUNT, 600.0) + into;
    float climb = SND_CLIMB;
    float tight = 1.0 - exp(-0.4 * climb);
    float drop = SND_IN_DROP;
    float sect = SND_SECTION_GLIDE;
    gTime = clock.x + 0.6 * clock.y;

    float tone = 0.62 * (k3 - 0.5) + 0.20 + 0.16 * sect + 0.05 * climb + 0.006 * clock.y + 0.08 * SND_CHORD_HUE;
    for (int i = 0; i < 12; i++) {
        float x = float(i) / 12.0;
        float t = tone + 0.18 * sin(ME_TAU * x) + 0.44 * smoothstep(0.30, 0.45, x) * smoothstep(0.82, 0.66, x);
        vec3 c = 0.5 + 0.5 * cos(ME_TAU * (vec3(0.0, 0.34, 0.64) + t));
        gInk[i] = neonPal(mix(c, c * c * 1.35, 0.65), t);
    }

    // The surfaces in their order, a stage to a bar; the drop is the octic's alone.
    float m = 0.55 * barsIn + 1.3 * sect + 2.0 * (k4 - 0.5) + 3.0 * neonForm();
    vec3 w = pow(vec3(0.5) + 0.5 * cos(ME_TAU / 3.0 * (m - vec3(0.0, 1.0, 2.0))), vec3(2.2));
    w /= dot(w, vec3(1.0));
    vec3 v = pow(vec3(0.5) + 0.5 * cos(ME_TAU / 3.0 * (m + 1.0 - vec3(0.0, 1.0, 2.0))), vec3(2.2));
    v /= dot(v, vec3(1.0));
    float oct = smoothstep(0.0, 1.0, drop);
    gMix = vec4(w * (1.0 - oct), oct);
    gNext = mix(vec4(v, 0.0), vec4(0.3 * w.x, 0.0, 0.7, 0.3), oct);
    gBeads = clamp(0.75 + 1.2 * (k4 - 0.5) + 0.8 * clamp(uFractal, 0.0, 1.0) + 0.35 * sin(ME_TAU * 76.0 / 600.0 * barsIn), 0.0, 1.0);
    float pulse = 2.0 * k0;
    // Barth's nodes stay joined by necks, so the build never falls to crumbs.
    gNeck = 0.15 * w.z * (1.0 - oct) - 0.16 * oct + 0.10 * pulse * (bass - 0.5) + 0.04 * sin(0.37 * gTime);
    gNest = mix(1.9, 0.75, k5) * (1.0 - 0.25 * clamp(uSpawn, 0.0, 1.0)) * (1.0 - 0.35 * oct);
    gFall = 0.16 * clock.x + 0.10 * clock.y + 1.4 * drop;
    // Never quite unwrung: a figure with a left and a right half that match could be taken for a face.
    gWring = 1.15 + 1.3 * (k2 - 0.5) + 0.35 * sin(0.21 * gTime) + 0.25 * mids * k2;
    gStir = 0.02 + 0.10 * k2 * k2 + 0.10 * neonFlow() + 0.08 * neonChaos();

    gRingK = 0.10 * pulse * smoothstep(0.02, 0.3, kick);
    gRing = (mix(1.0, -2.4, kick) - gFall) / gNest;
    float ca = cos(0.31 * clock.y), sa = sin(0.31 * clock.y);
    gPose = mat3(ca, 0.0, -sa, 0.0, 1.0, 0.0, sa, 0.0, ca) * mat3(0.6124, 0.6124, -0.5, -0.0795, 0.6768, 0.7319, 0.7866, -0.4085, 0.4631);

    float narrow = clamp(uSceneView.x, 0.42, 1.0);
    float far = 2.15 * mix(1.3, 1.0, smoothstep(0.42, 1.0, narrow)) * (1.0 + 0.18 * sin(0.47 * clock.x)) * (1.0 - 0.28 * tight) * (1.0 - 0.25 * uCamDolly);
    far = mix(far, 1.35, drop);
    float way = 0.37 * clock.x + 1.2 * sect + 0.3 * clamp(uCamPos.x, -1.5, 1.5);
    float lift = 0.55 * sin(0.33 * clock.x + 0.7);
    vec3 ro = far * vec3(sin(way) * cos(lift), sin(lift), cos(way) * cos(lift));
    vec3 fw = normalize(-ro + 0.16 * far * vec3(sin(0.6 * clock.y), cos(0.45 * clock.y), 0.0));
    vec3 rt = normalize(cross(vec3(0.3 * sin(0.2 * clock.x), 1.0, 0.0), fw));
    vec3 up = cross(fw, rt);
    float focal = uCamFocal * mix(1.0, 0.66, drop);
    vec3 rd = normalize(mat3(rt, up, fw) * (uCamBasis * vec3(uv, focal)));
    float px = 1.3 / (uResolution.y * max(focal, 0.2));
    float high = mix(0.5, clamp(SND_PITCH_HEIGHT, 0.0, 1.0), clamp(SND_PITCH_CONFIDENCE, 0.0, 1.0));
    vec3 key = normalize(0.7 * rt + (0.2 + 1.0 * high) * up - 0.5 * fw);

    vec3 col = vec3(0.0);
    vec3 thr = vec3(1.0);
    float t = 0.10 * far;
    float lastF = 0.0;
    float lastT = t;
    int skins = 0;
    int tap = -1;
    float th = 0.0;
    vec3 grad = vec3(0.0);
    vec3 gradG = vec3(0.0);
    float gVal = 0.0;
    float at = 0.0;
    float hot = 0.0;
    float keepF = 0.0;
    int most = int(clamp(uSteps * 1.0, 40.0, float(ME_STEPS)));
    int marched = 0;
    for (int i = min(int(uLife), 0); i < ME_STEPS + 4 * ME_SKINS; i++) {
        vec3 p;
        float eps = max(px * th, 0.0015);
        if (tap >= 0) p = ro + rd * th + eps * 0.5773 * (2.0 * vec3(float(((tap + 3) >> 1) & 1), float((tap >> 1) & 1), float(tap & 1)) - 1.0);
        else p = ro + rd * t;
        float shell;
        vec2 f = meMap(p, shell);
        if (tap >= 0) {
            vec3 o = 0.5773 * (2.0 * vec3(float(((tap + 3) >> 1) & 1), float((tap >> 1) & 1), float(tap & 1)) - 1.0);
            grad += o * f.x;
            gradG += o * f.y;
            gVal += 0.25 * f.y;
            if (++tap < 4) continue;
            tap = -1;
            // A skin, lit.
            vec3 hitP = ro + rd * th;
            float r = length(hitP);
            grad *= 0.75 / eps;
            gradG *= 0.75 / eps;
            float slope = length(grad);
            vec3 n = grad / max(slope, 1e-5);
            if (dot(n, rd) > 0.0) n = -n;
            float c1 = clamp(-dot(n, rd), 0.0, 1.0);
            float rim = 1.0 - c1;
            vec3 back = reflect(rd, n);
            float lit = max(dot(n, key), 0.0);
            // Flat slope on the surface is a cone point near by: it burns.
            float cone = exp(-7.0 * slope * r);
            float note = sndChroma(floor(mod(3.0 * shell + 6.0 * n.y + 12.0, 12.0))) * live;
            float id = floor(at);
            // The way the engraved surface climbs, as an angle: added to its level it opens every ring into a spiral.
            vec3 along = gradG - n * dot(gradG, n);
            vec2 climbs = vec2(dot(along, rt), dot(along, up));
            float spin = atan(climbs.y, climbs.x + 1e-6) / ME_TAU;
            float hue = 0.05 + 0.30 * rim + 0.09 * gVal + 0.07 * id + spin;
            vec3 own = meInk(hue);
            vec3 skin = own * (0.06 + 0.55 * lit + 0.10 * (0.5 + 0.5 * n.y));
            // Bands of night in the film, so the dark flows over the skin.
            float band = 0.5 + 0.5 * sin(ME_TAU * (0.8 * rim + 0.25 * gVal + spin) + 1.5 * back.y);
            skin *= mix(0.08, 1.25, band);
            skin += mix(own, vec3(1.0, 0.95, 0.9), 0.3) * (0.75 * pow(rim, 4.0) + 0.8 * pow(max(dot(back, key), 0.0), 34.0));
            // The engraving: level lines of the surface it is about to be, two finenesses.
            float gs = length(gradG);
            float many = mix(3.0, 15.0, k1);
            for (int j = 0; j < 2; j++) {
                float x = gVal * many + 2.0 * spin + (j == 0 ? 0.35 * snare : 0.0) + 0.05 * gTime;
                float wide = max(many * gs * px * th * 1.1, 0.0);
                float l = abs(fract(x) - 0.5);
                float edge = (j == 0 ? 0.055 : 0.09) * (1.0 - 0.35 * hat) + wide;
                float on = smoothstep(edge, edge * 0.35, l) * smoothstep(0.42, 0.12, wide);
                skin = mix(skin, meInk(hue + 0.42 + 0.1 * float(j)) * (j == 0 ? 1.0 + 0.8 * hat : 0.55), on * min(2.2 * k1, 1.0) * (j == 0 ? 0.85 : 0.5));
                many *= 4.0;
            }
            skin += mix(meInk(0.12 + 0.05 * id), vec3(1.0, 0.92, 0.8), 0.4) * cone * (0.30 + 1.6 * note);
            float kr = at - gRing;
            skin += own * exp(-6.0 * kr * kr) * gRingK * 3.2;
            float fade = smoothstep(0.18, 0.75, th / far);
            float dim = exp(-0.22 * max(th / far - 0.5, 0.0));
            float body = clamp(mix(0.44, 0.80, k3) + 0.35 * rim * rim + 0.4 * cone + 0.25 * uFrontLayer, 0.1, 0.95);
            col += thr * skin * body * fade * dim * 1.35;
            thr *= mix(vec3(1.0), (1.0 - body) * mix(vec3(1.0), own, 0.5), fade);
            if (++skins >= ME_SKINS || max(thr.x, max(thr.y, thr.z)) < 0.03) break;
            grad = vec3(0.0);
            gradG = vec3(0.0);
            gVal = 0.0;
            lastF = keepF;
            lastT = t;
            t += 0.012 * r;
            continue;
        }
        if (marched++ > most) break;
        float r = length(p);
        if (r > far * 4.5 && dot(p, rd) > 0.0) break;
        if (marched > 1 && f.x * lastF < 0.0) {
            th = mix(lastT, t, lastF / (lastF - f.x));
            tap = 0;
            keepF = f.x;
            at = shell;
            continue;
        }
        // As far as the slope along the ray says, within a share of the way to the heart.
        float slope = marched > 1 ? abs(f.x - lastF) / max(t - lastT, 1e-5) : 1.0;
        hot += 0.02 / (1.0 + 900.0 * f.x * f.x);
        lastF = f.x;
        lastT = t;
        t += clamp(0.7 * abs(f.x) / max(slope, 0.4), 0.020, 0.078) * (r + 0.015);
    }

    vec3 sky = meSky(rd);
    float hub = length(cross(ro, rd)) / far;
    col += thr * sky * (0.75 + 0.4 * uBackLayer);
    col += meInk(0.12) * hot * 0.12;
    col += mix(meInk(0.10), vec3(1.0, 0.9, 0.75), 0.4) * (0.10 + 0.25 * kick * k0) * exp(-26.0 * hub * hub) * max(thr.g, 0.1);
    col *= 1.0 - 0.18 * smoothstep(0.7, 2.0, length(uv));
    col /= 1.0 + 0.40 * max(col.r, max(col.g, col.b));
    fragColor = vec4(neonFinish(max(mix(vec3(dot(col, vec3(0.3, 0.59, 0.11))), col, 1.25), 0.0), 1.35 * neonGlow()), 1.0);
}

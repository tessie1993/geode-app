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
//#include lib_sdf3
//#include lib_bulb

// Bulb Glow: a cage of light spun by orbits, hanging in glowing gas. There is no surface in it at all.
//
// Fractal family: quadratic iteration among the quaternions, drawn the Buddhabrot way: not where an orbit ends, but
// where it passes.
//
// Take a point, square it, turn it, add a constant, and again. Whenever this orbit runs by one certain ring of fire, the
// point it set out from glows (bgLight). So what is seen is the ring and all its ancestors: two rings that land on it,
// four that land on those, eight, sixteen, each a thread bent through the others. As the constant wanders the threads
// swell, link, twist and let go. Past a certain distance space is mirrored in a sphere, so the same cage arches over
// us as well, inside out, and behind it the gas shows in folds how long the orbits stay.
//
// ---- audio ------------------------------------------------------------------
//
//   spectrum  each generation of rings has its band: the lows light the great ring, the highs the finest threads
//   bass      the size of the first ring, and so of all its descendants
//   kick      a flash that runs from the finest generation up to the first
//   snare     every thread splits in two and closes again
//   mids      the cage slides through the fourth dimension
//   hats      sparks in the finest threads
//   notes     move the colours along the generations
//   build     bar by bar a second ring, linked through the first, lights up and one more generation is born
//   drop      forty-eight mirrors close from the rim inward, like an iris: the cage becomes a jewel of threads
//   section   another constant, another key of colour
//
// ---- the six knobs ----------------------------------------------------------
//
//   PULSE    Fire         faint steady threads .. blazing ones that swell with the bass
//   TEXTURE  Generations  two or three great rings .. the whole family down to the finest
//   FLOW     Fourth way   how far the cage is tilted out of our space
//   TONE     Hue          turns the colours of threads and gas
//   BUILD    Ring size    a small tight knot of rings .. a wide open cage
//   SPACE    Closeness    the whole cage from outside .. a view from between its threads
//
// Complexity (Morph) and Fractal bring more generations, Warp and Turbulence stir, Spawn lights the second ring, Front
// layer swells the cage, Back layer draws the mirrored one in. Written from scratch; no code was taken from anywhere.

#define BG_STEPS 72
/** The most generations of rings drawn. */
#define BG_GENS 9
#define BG_BOUND 9.0

float gT;
vec4 gC;         // the constant every orbit adds at each turn
float gSlice;    // where our space cuts the fourth dimension
mat3 gTurn;      // every turn of the iteration also turns space by this
vec4 gPlane2;    // a second ring linked through the first
float gSecond;   // and how far it is lit
vec4 gPlane;     // the plane the first ring lies in
float gFacet;    // how far the mirrors have closed
mat3 gView;
vec3 gRoom;      // where in its room the set stands
float gWorld;    // past this radius space is mirrored: the set again, inside out
mat2 gFold4;     // and how it is tilted there
float gR;        // the first ring
float gSplit;    // two rings out of one
float gStir;     // Warp and Turbulence
float gSize;
float gGens;     // generations born so far
float gNear;     // the nearest filament
// Of each generation: its light in the first ring and in the second, and w how wide its threads are.
vec4 gLit[BG_GENS];
vec3 gLit2[BG_GENS];
vec3 gInk[12];

vec3 bgInk(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    vec3 x = vec3(0.0, 4.0, 8.0) - fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x.x + k), 0.0), b = max(1.0 - abs(x.y + k), 0.0), c = max(1.0 - abs(x.z + k), 0.0);
    a.x += max(-x.z - 3.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}

mat2 bgRot(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }

/**
 * The light at p. Its orbit is followed, z squared plus c among the quaternions, and each time it passes near the
 * ring (a circle of radius gR in the hyperplane w = 0) the point glows: what shows are the ring and all its ancestors.
 * w is how wide a filament is here. rgb the light, a the gas (how long the orbit stays).
 */
vec4 bgLight(vec3 p, float w) {
    p = gView * p / gSize;
    if (gStir > 0.001) p += gStir * sin(p.yzx * 3.0 + vec3(0.7, -0.5, 0.6) * gT);
    // The mirrors of a cube, forty-eight rooms; half closed they only squeeze.
    if (gFacet > 0.001 && w < 0.03) {
        p += gFacet * (sqrt(p * p + 1e-4) - p);
        float e = 0.5 * (p.x - p.y);
        e = gFacet * (sqrt(e * e + 1e-4) - e);
        p.xy += vec2(e, -e);
        e = 0.5 * (p.x - p.z);
        e = gFacet * (sqrt(e * e + 1e-4) - e);
        p.xz += vec2(e, -e);
        e = 0.5 * (p.y - p.z);
        e = gFacet * (sqrt(e * e + 1e-4) - e);
        p.yz += vec2(e, -e);
        p -= gFacet * gRoom;
    }
    float back = 1.0;
    float pp = dot(p, p);
    if (pp > gWorld) {
        back = pp / gWorld;
        p /= back;
        p.xy = p.yx;
        w /= back;
    }
    vec4 z = vec4(p, gSlice);
    z.xw = gFold4 * z.xw;
    float dr = 1.0;
    float m = dot(z, z);
    vec3 sum = vec3(0.0);
    gNear = 1e3;
    float stay = 0.0;
    float thin = 1.0;
    bool on = true;
    float l, d, ww, g;
    // Generation after generation, written out one by one: an array read by a counted index is dear.
#define BG_ONE(i) \
    if (on && gGens > float(i)) { \
        l = sqrt(m); \
        ww = w * gLit[i].w; \
        d = length(vec2(abs(l - gR) - gSplit, dot(z, gPlane))) / dr; \
        g = ww * ww / (ww * ww + d * d) * min(dr * dr * thin, 1.0); \
        sum += gLit[i].rgb * (g * sqrt(g) / ww); \
        gNear = min(gNear, d); \
        if (gSecond > 0.01) { \
            d = length(vec2(l - 0.86 * gR, dot(z, gPlane2))) / dr; \
            g = ww * ww / (ww * ww + d * d) * min(dr * dr * thin, 1.0); \
            sum += gLit2[i] * (g * sqrt(g) / ww); \
            gNear = min(gNear, d); \
        } \
        thin *= 0.42; \
        dr *= 2.0 * l; \
        z = vec4(z.x * z.x - dot(z.yzw, z.yzw), 2.0 * z.x * z.yzw); \
        z.xyz = gTurn * z.xyz; \
        z += gC; \
        m = dot(z, z); \
        stay += exp(-1.5 * m); \
        on = m <= 16.0; \
    }
    BG_ONE(0) BG_ONE(1) BG_ONE(2) BG_ONE(3) BG_ONE(4) BG_ONE(5) BG_ONE(6) BG_ONE(7) BG_ONE(8)
    gNear *= back * gSize / (1.0 + 3.0 * gStir);
    return vec4(sum / back, stay / back);
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = uKnob[0], k1 = uKnob[1], k2 = uKnob[2], k3 = uKnob[3], k4 = uKnob[4], k5 = uKnob[5];
    float live = clamp(SND_PRESENCE, 0.0, 1.0);
    float kick = sndShaped(clamp(SND_KICK_ENV, 0.0, 1.0)) * live;
    float snare = sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)) * live;
    float hat = sndShaped(clamp(SND_HAT_ENV, 0.0, 1.0)) * live;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.3);
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.3);
    // The mirrors close like an iris, from the rim of the picture inward: outside its edge the cage stands complete,
    // inside it the old threads burn on until they are covered. No ray ever sees a half-closed one but at the edge.
    float glide = SND_IN_DROP;
    float iris = length(uv) * (1.0 + 0.07 * cos(6.0 * atan(uv.y, uv.x))) - 1.09 * length(vec2(uResolution.x / uResolution.y, 1.0)) * (1.0 - 1.42 * glide);
    float drop = smoothstep(-0.035, 0.035, iris) * smoothstep(0.0, 0.02, glide);
    float climb = SND_CLIMB;
    float build = climb / sqrt(climb * climb + 6.0);
    float bar = SND_BAR_COUNT + smoothstep(0.0, 1.0, SND_BAR_PHASE);
    float sect = SND_SECTION_GLIDE;
    gT = uSoundTimeSped.x * 0.6 + uSoundTimeSped.y * 0.5;

    float a = 0.23 * gT + 1.3 * sect + 0.18 * climb * (1.0 - drop);
    gC = vec4(-0.16 + 0.24 * sin(a), 0.40 * sin(0.7 * a + 1.0), 0.36 * cos(0.6 * a), 0.12 * sin(0.9 * a));
    gC = mix(gC, vec4(-0.42, 0.20 * sin(a), 0.26, 0.05), drop);
    gSlice = 0.22 * sin(0.31 * gT) + 0.025 * (mids - 0.5);
    gFold4 = bgRot(0.3 * sin(0.17 * gT) + 0.8 * (k2 - 0.5));
    float tw = 0.9 * sin(0.21 * gT + 0.7 * sect) + 0.5;
    gTurn = mat3(1.0);
    mat2 r1 = bgRot(tw);
    mat2 r2 = bgRot(0.6 * cos(0.16 * gT));
    gTurn = mat3(1.0, 0.0, 0.0, 0.0, r1[0][0], r1[0][1], 0.0, r1[1][0], r1[1][1]) * mat3(r2[0][0], 0.0, r2[0][1], 0.0, 1.0, 0.0, r2[1][0], 0.0, r2[1][1]);
    float tp = 0.23 * gT + 0.5 * climb * (1.0 - drop);
    gPlane = normalize(vec4(0.0, cos(tp), sin(tp), 0.35 * sin(0.7 * tp)));
    gPlane2 = normalize(vec4(sin(0.8 * tp), -sin(tp), cos(tp), 0.2));
    gSecond = max(clamp(climb * 0.6, 0.0, 1.0), drop) * 0.9 + 0.25 + clamp(uSpawn, 0.0, 1.0);
    gWorld = 2.4 * (1.0 - 0.3 * clamp(uBackLayer, -1.0, 1.0));
    gR = 0.95 + 0.14 * (bass - 0.5) * k0 + 0.5 * (k4 - 0.5);
    gSplit = 0.024 * snare * (0.4 + 1.2 * k0);
    gGens = 6.0 + 0.5 * climb + 5.0 * (k1 - 0.5) + 1.5 * drop + 1.5 * clamp(uMorph, 0.0, 1.0) + 1.5 * clamp(uFractal, 0.0, 1.0);
    gGens = min(gGens, float(BG_GENS));
    gStir = 0.10 * clamp(uWarp, 0.0, 1.0) + 0.06 * clamp(uTurbulence / 1.5, 0.0, 1.0);
    gSize = 1.0 + 0.25 * clamp(uFrontLayer, -1.0, 1.0);

    float tone = 0.9 * (k3 - 0.5) + 0.013 * gT + 0.21 * sect + 0.05 * climb;
    for (int i = 0; i < 12; i++) {
        float t = float(i) / 12.0 + tone;
        gInk[i] = bulbRamp(t, vec3(0.52, 0.42, 0.55), vec3(0.48, 0.44, 0.45), vec3(1.0), vec3(0.95, 0.30, 0.62));
        gInk[i] = max(mix(vec3(dot(gInk[i], vec3(0.3, 0.6, 0.1))), gInk[i], 1.4), 0.0);
    }
    for (int i = 0; i < BG_GENS; i++) {
        float f = float(i);
        float pulse = f - mix(8.0, -0.5, kick), born = clamp(gGens - f, 0.0, 1.0);
        float band = born * (0.55 + 0.7 * sndSpectrum(0.10 + 0.085 * f) + 1.5 * k0 * kick * exp(-pulse * pulse) + 0.4 * hat * smoothstep(3.0, 6.0, f));
        gLit[i] = vec4(bgInk(0.055 * f + 0.03 * SND_NOTE_TIME + shadeEscape(f / 9.0)) * band, 0.35 + 0.65 * born);
        gLit2[i] = bgInk(0.36 + 0.05 * f) * band * gSecond;
    }

    float focal = uCamFocal * 0.85;
    float dist = 1.55 + 0.25 * sin(bar * 0.6) + 1.0 * drop - 1.2 * (k5 - 0.5);
    float yaw = 0.21 * gT;
    float tip = 0.35 * sin(bar * 0.7);
    float roll = 0.75 + 0.30 * climb * (1.0 - drop) + 0.95 * sin(bar * 0.45 + 0.9);
    vec3 fwd = -vec3(sin(yaw) * cos(tip), sin(tip), cos(yaw) * cos(tip));
    gView = bulbFrame(fwd, vec3(sin(roll), cos(roll), 0.0));
    gFacet = max(drop, 0.0);
    gRoom = vec3(0.72 + 0.14 * sin(bar * 0.9), 0.42, 0.14);
    mat3 V = bulbFrame(normalize(vec3(0.10 * sin(bar * 0.8), 0.08 * cos(bar * 0.6), 1.0)), vec3(0.0, 1.0, 0.0)) * uCamBasis;
    vec3 ro = vec3(0.12 * sin(bar * 0.5), 0.10 * cos(bar * 0.7), -dist);
    vec3 rd = normalize(V * vec3(uv, focal));
    float px = 1.0 / (uResolution.y * focal);

    vec3 col = vec3(0.0);
    float light = (0.165 - 0.035 * drop) * 2.45 / sqrt(max(gGens, 1.0)) * (0.6 + 0.8 * k0);
    float gas = 0.0;
    vec2 B = bulbBound(ro, rd, vec3(0.0), BG_BOUND);
    float jit = fract(52.9829189 * fract(dot(gl_FragCoord.xy, vec2(0.06711056, 0.00583715))));
    vec3 f = rd * 1.9;
    for (int i = 0; i < 2; i++) f += 0.35 * sin(f.yzx * 1.9 + vec3(0.0, 2.1, 4.2) + vec3(0.23, -0.19, 0.15) * gT);
    vec3 far = f * 0.62;
    vec4 deep = vec4(0.0);
    float t = 0.10 + 0.015 * jit;
    int most = int(min(uSteps, float(BG_STEPS)));
    for (int i = 0; i < BG_STEPS; i++) {
        bool last = i >= most - 1 || t > B.y;
        float w = last ? 0.035 : 0.0030 + px * t * 0.8;
        vec4 l = bgLight(last ? far : ro + rd * t, w);
        if (last) {
            // Behind it all, the same orbits once more, huge and out of focus.
            deep = l;
            break;
        }
        float ds = clamp(0.38 * gNear, 0.8 * w, 0.10 + 0.12 * t);
        col += l.rgb * ds * light * smoothstep(0.08, 0.55, t) / (1.0 + 0.25 * t * t);
        gas += l.a * ds;
        t += ds;
    }
    // The gas: how long the orbits along this ray stay, in folds of light and dark.
    gas = gas / (0.8 + gas);
    float fold = 1.6 * deep.a + 0.35 * f.x - 0.25 * gT;
    float tri = abs(fract(fold) - 0.5) * 2.0;
    float fw = fwidth(fold);
    tri = mix(tri, 0.5, smoothstep(0.15, 0.5, fw));
    vec3 dust = mix(bgInk(0.55 + 0.10 * deep.a), bgInk(0.78 + 0.10 * f.z), tri) * (0.26 + 0.50 * tri * tri + 0.25 * gas * gas);
    dust += bgInk(0.35 + 0.1 * deep.a) * smoothstep(0.80 - fw, 0.96 + fw, tri) * smoothstep(0.45, 0.12, fw) * 0.40;
    dust += deep.rgb * 0.0085;
    dust *= 1.0 - 0.55 * smoothstep(0.35, 0.9, gas);
    col += dust;
    col += bgInk(0.12 + 0.15 * length(uv)) * 3.2 * glide * (1.0 - glide) * (exp(-55.0 * abs(iris)) + 0.35 * exp(-9.0 * abs(iris)));
    float top = max(max(col.r, col.g), col.b);
    col = mix(vec3(dot(col, vec3(0.3, 0.6, 0.1))), col, 1.15);
    col = max(col, 0.0) / (1.0 + 0.42 * top);
    col = 1.12 * mix(col, sqrt(col), 0.12);
    fragColor = vec4(grade(col), 1.0);
}

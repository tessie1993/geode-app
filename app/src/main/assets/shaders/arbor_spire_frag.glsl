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

// Arbor Spire: a star that grows spires on its spires, over a country that does the same.
//
// Fractal family: Koch's snowflake in space. Cut a triangle in four, set a pyramid on the middle one, and do the same to
// every triangle there is now. On a four-sided solid it gives first a spire, then the star of two tetrahedra, then spires
// on every face of that; and when each pyramid is exactly regular, the whole star closes into a cube. The heights of
// the pyramids are free here, a height to every generation, and they rise and sink one after the other.
//
// It is done by folding. Three mirrors bring a point into one sixth of its triangle; a fourth, which halves the angle
// between a pyramid's side and the floor it stands on, lays the side down upon the floor. Then twice as large, again.
// THE STAR hangs ahead of us. THE COUNTRY is a floor of such triangles without end, and the two walls that lean over it
// are the same floor in two mirrors, which stand far off in a verse and close in for the drop.
//
// ---- audio ------------------------------------------------------------------
//
//   bass         raises the great spires of the country
//   kick         a wave of taller spires, with light on it, runs out from under us into the distance
//   snare        turns each generation of spires a little on the one it stands on
//   mids         raise the star's second generation, the lean of the walls
//   notes        light the triangles, each its own note
//   hats         glint on the points
//   build        the star grows one generation to a bar
//   drop         the mirrors close to a three-sided shaft of spires and we fly down it after the star
//   section      which generations stand tall; the colours
//
// ---- controls ---------------------------------------------------------------
//
//   PULSE    Upthrust     how strongly bass and kick raise the spires
//   TEXTURE  Inlay        bare polished faces .. triangles cut in triangles
//   FLOW     Twist        straight .. every generation wound round the last
//   TONE     Enamel       the colours
//   BUILD    Spires       flat facets .. needles
//   SPACE    Walls        open country .. a narrow shaft
//
// Speed runs the clocks. Morph moves the star on, Warp and Turbulence wind the spires, Detail the length of the walk.
// Written from scratch.

#define SP_TAU 6.2831853
#define SP_STEPS 72
#define SP_LEV 5
#define SP_INKS 16
#define SP_FAR 34.0

vec3 gInk[SP_INKS];
float gT;
float gHero[SP_LEV];     // the star's heights, one to a generation
float gLand[SP_LEV];     // the country's
vec2 gTwist;             // cos, sin of the turn between generations
vec3 gStar;              // where the star is, and its size
float gStarR;
mat3 gPose;
float gApex;             // how high the two mirrors meet
vec2 gN1, gN2;           // which way they face
float gFloor;
float gGo;               // how far we have come
float gRing;
float gRingOn;
float gBase;             // how big the country's triangles are
vec3 gEye;
float gSecond;

// what the field found
vec3 fAt;                // in the last triangle
float fSeam;             // to the nearest seam between a spire and what it stands on
float fSeamLev;
float fScale;
float fCell;             // which triangle
float fStar;             // 1 on the star
float fTip;
float fTri;              // how far from the middle of the triangle that is cut in triangles
float fTriS;
float fSides;            // how often it was laid down: which face

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 16.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0), c = max(1.0 - abs(x - 8.0 - k), 0.0), d = max(1.0 - abs(x - 12.0 - k), 0.0);
    a.x += max(x - 15.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c + mat4x3(gInk[12], gInk[13], gInk[14], gInk[15]) * d;
}

float hash1(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }

/** The world at p. px: how big a pixel is there, which says how many generations are worth it. */
float map(vec3 p, float px) {
    float best = 1e5;
    for (int k = 0; k < 3; k++) {
        vec3 q;                   // x, y on the triangle (middle to side: 1), z off it
        float s = 1.0, cell = 0.0, grow = 1.0, solid = 0.0;
        if (k == 0) {
            // The country and its two mirrors.
            vec2 c = p.xy - vec2(0.0, gApex);
            float m1 = dot(c, gN1);
            if (m1 > 0.0) c -= 2.0 * m1 * gN1;
            float m2 = dot(c, gN2);
            if (m2 > 0.0) c -= 2.0 * m2 * gN2;
            float up = c.y + gApex - gFloor;
            vec2 g = vec2(c.x, p.z);
            float r = length(vec2(g.x, p.z - gEye.z)) - gRing;
            grow = 0.80 + 0.28 * sin(0.33 * g.x + 0.17 * gT) * sin(0.27 * (g.y + gGo) + 0.13 * gT) + gRingOn * exp(-0.30 * r * r);
            g = vec2(g.x, g.y + gGo) / gBase;
            float j = g.y / 3.0, i = g.x / 3.4641016 - 0.5 * j;
            vec2 id = floor(vec2(i, j)), f = vec2(i, j) - id;
            float down = step(1.0, f.x + f.y);
            if (down > 0.5) f = 1.0 - f;
            q = vec3((f.x + 0.5 * f.y - 0.5) * 3.4641016, f.y * 3.0 - 1.0, up / gBase);
            cell = hash1(id + 0.5 * down);
            s = gBase;
            if (q.z > 3.4 * grow + 1.0) { best = (q.z - 3.0 * grow) * s; continue; }
        } else {
            if (k == 2 && !(gSecond > 0.0)) break;
            q = p - gStar;
            float R = gStarR;
            if (k == 2) { q = p - gStar - vec3(-2.6, 0.9, 1.5) * gStarR * 0.6; R *= 0.45 * gSecond; q = q.zxy; }
            float far = length(q) - R * max(1.5 + gHero[0], 2.5);
            if (far > 0.6) { best = min(best, far + 0.3); continue; }
            // Eight faces, one for every corner of space.
            q = abs(q * gPose) / R;
            q = vec3(dot(q, vec3(0.0, 0.70710678, -0.70710678)), dot(q, vec3(0.81649658, -0.40824829, -0.40824829)), dot(q, vec3(0.57735027)) - 1.41421356);
            s = R;
            solid = 1.0;
        }
        float seam = 1e5, seamLev = 0.0, tip = 1e5, sides = 0.0, tri = 0.0, triS = 1.0;
        for (int l = 0; l < SP_LEV; l++) {
            if (s < 2.0 * px) break;
            // One sixth of the triangle: the corner over us is the nearest.
            q.x = abs(q.x);
            float a = 0.5 * q.x - 0.8660254 * q.y;           // the mirror from the middle through a side's middle
            if (a > 0.0) q.xy -= 2.0 * a * vec2(0.5, -0.8660254);
            q.x = abs(q.x);
            float h = (solid > 0.5 ? gHero[l] : gLand[l] * (l == 0 ? grow : 1.0));
            if (l > 1) {
                float w = l == 2 ? 1.0 : smoothstep(0.05, 0.35, h);
                tri = mix(tri, max(0.8660254 * q.x + 0.5 * q.y, -q.y), w);
                triS = mix(triS, s, w);
            }
            if (l < 2) tip = min(tip, length(q - vec3(0.0, 0.0, h)));
            float c = 0.5 / sqrt(0.25 + h * h);
            vec2 n = vec2(-sqrt(0.5 + 0.5 * c), sqrt(max(0.5 - 0.5 * c, 0.0)));
            vec2 e = vec2(q.y - 0.5, q.z);
            float sd = length(e) * s;
            // A spire that has sunk away takes its seam with it.
            sd += 0.05 * s * smoothstep(0.45, 0.10, h) * 8.0;
            if (sd < seam) { seam = sd; seamLev = float(l); }
            float m = dot(e, n);
            if (m > 0.0) { e -= 2.0 * m * n; e.x *= min(1.5 / sqrt(0.25 + h * h), 1.0); sides = sides * 2.0 + 1.0; } else sides *= 2.0;
            q = vec3(q.x, e.x - 0.5, e.y) * 2.0;
            s *= 0.5;
            q.xy = vec2(gTwist.x * q.x - gTwist.y * q.y, gTwist.y * q.x + gTwist.x * q.y);
        }
        // What is left is a triangle, a slab under it.
        vec2 w = vec2(abs(q.x), q.y);
        float side = max(max(0.8660254 * w.x + 0.5 * w.y, -w.y) - 1.0, 0.0);
        float d = (q.z > 0.0 ? length(vec2(side, q.z)) : side > 0.0 ? side : q.z) * s;
        if (d < best) {
            best = d;
            fAt = q; fSeam = seam; fSeamLev = seamLev; fScale = s; fCell = cell; fStar = solid; fTip = tip; fSides = sides; fTri = tri; fTriS = triS;
        }
    }
    return max(best, 0.7 - length(p - gEye));
}

/** The one flowing field: the air, and what the faces mirror. */
vec3 air(vec3 d) {
    vec3 w = d * 1.9;
    for (int i = 0; i < 3; i++) w += (0.45 + 0.3 * uKnob[2]) * sin(w.yzx * 1.6 + vec3(0.0, 2.1, 4.2) + vec3(0.21, -0.17, 0.13) * gT * (1.0 + 0.5 * float(i)));
    float v = 0.9 * (w.x + 0.7 * w.y);
    float e = abs(fract(v) - 0.5) * 2.0;
    vec3 c = ink(0.55 + 0.05 * sin(2.4 * floor(v)) + 0.03 * w.z) * (0.03 + 0.30 * (1.0 - e) * (1.0 - e));
    return c + ink(0.68 + 0.06 * sin(1.7 * floor(v))) * 0.42 * smoothstep(0.84, 0.99, e);
}

/** The far sky: Koch's line in the flat, ring in ring, its corner opening and closing. */
vec3 far(vec3 d, float px) {
    vec2 q = d.xy / (abs(d.z) + 0.55) * 1.5 - vec2(0.0, 0.35);
    q += 0.10 * (0.5 + uKnob[2]) * sin(q.yx * 2.6 + vec2(0.31, -0.23) * gT);
    float a0 = atan(q.x, q.y), r0 = length(q);
    float sect = 1.0471976;
    a0 = mod(a0 + 0.06 * gT, sect) - 0.5 * sect;
    q = r0 * vec2(sin(a0), cos(a0)) - vec2(0.0, 0.62 + 0.10 * sin(0.3 * gT));
    float s = 1.0;
    float o = 1.0472 * (0.75 + 0.25 * sin(0.27 * gT + 1.0));
    vec2 n = vec2(sin(o), -cos(o));
    q *= 1.35;
    for (int i = 0; i < 4; i++) {
        q.x = abs(q.x);
        q *= 3.0; s /= 3.0;
        q.x -= 1.5;
        q.x += 0.5;
        float m = min(dot(q - vec2(0.0, 0.0), n), 0.0);
        q -= 2.0 * m * n;
        q.x -= 0.5;
    }
    float e = q.y * s;
    float v = log2(abs(e) + 0.012) * 2.3 - 0.22 * gT * sign(e);
    float f = fract(v), k = floor(v);
    float line_ = smoothstep(0.80, 0.97, f) * smoothstep(1.0, 0.985, f);
    float note = sndSpectrum(clamp(0.1 + 0.07 * mod(k + 24.0, 12.0), 0.0, 1.0));
    vec3 c = ink(0.55 + 0.045 * k) * (0.03 + 0.20 * f * f + 0.25 * note * f);
    return c + ink(0.70 + 0.045 * k) * line_ * (0.45 + 0.5 * note);
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    float live = 1.0 - neonQuiet();
    float pulse = k0 < 0.5 ? 2.0 * k0 : 1.0 + 3.0 * (k0 - 0.5);
    float kick = min(neonKick(), 1.0) * live;
    float snare = min(sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)), 1.0) * live;
    float hat = max(neonSparkle(), 0.6 * clamp(sndLevel(SND_TREBLE_ATT), 0.0, 1.0) - 0.2) * live;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2) * live;
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2) * live;
    float climb = SND_CLIMB, held = SND_IN_BUILD, open_ = SND_IN_DROP;
    float phase = clamp(SND_BAR_PHASE, 0.0, 1.0);
    float swing = SND_BAR_COUNT + phase;

    gT = 0.8 * uSoundTimeSped.x + 0.6 * uSoundTimeSped.y;
    float tone = 0.8 * (k3 - 0.5) + 0.011 * gT + 0.23 * SND_SECTION_GLIDE + 0.05 * climb + 0.30 * open_;
    for (int i = 0; i < SP_INKS; i++) {
        float t = float(i) / float(SP_INKS) + tone;
        vec3 c = 0.5 + 0.5 * cos(SP_TAU * (vec3(0.05, 0.38, 0.66) + t));
        gInk[i] = neonPal(mix(c, c * c * 1.35, 0.6), t);
    }

    // The heights. 1.414 is a regular pyramid.
    float form = 0.23 * gT + 1.7 * SND_SECTION_GLIDE + 3.0 * neonForm();
    float tall = exp2((k4 < 0.5 ? 2.4 : 1.4) * (k4 - 0.5));
    for (int l = 0; l < SP_LEV; l++) {
        float f = float(l);
        float wide = l == 0 ? 1.1 : l == 1 ? 1.0 : l == 2 ? 0.55 : 0.25;
        float mean = l == 0 ? 2.6 : l == 1 ? 1.3 : l == 2 ? 0.30 : l == 3 ? 1.1 * k1 - 0.50 : 0.8 * k1 - 0.50;
        float own = mean + wide * sin(form - 1.7 * f);
        // A build brings them up one by one, from a single spire.
        float grown = 0.02 + (l == 1 ? 2.2 : l == 2 ? 0.9 : 0.25) * smoothstep(f - 0.4, f + 0.8, climb);
        own = mix(own, l == 0 ? 4.2 - 0.55 * min(climb, 4.0) : grown, held);
        own = mix(own, l == 0 ? 2.8 + 1.4 * sin(0.8 * swing) : mean * 1.3 + 1.1 * wide * sin(0.8 * swing - 1.4 * f), open_);
        if (l == 1) own += 0.6 * (mids - 0.4) * pulse;
        if (l == 0) own += 0.5 * (bass - 0.4) * pulse;
        gHero[l] = max(own, 0.02) * tall;
        float land = l == 0 ? 2.1 + 1.0 * (bass - 0.4) * pulse : (l == 1 ? 1.0 : l == 2 ? 0.30 : l == 3 ? max(0.8 * k1 - 0.35, 0.0) : 0.7 * max(k1 - 0.5, 0.0)) * (1.0 + 0.8 * sin(0.7 * form + 1.9 * f));
        gLand[l] = max(land, 0.02) * tall * (1.0 + 0.4 * clamp(uFrontLayer, -1.0, 1.0) * step(f, 0.5)) * (l > 2 ? 1.0 + clamp(uFractal, 0.0, 1.0) : 1.0);
    }
    float tw = (0.16 * snare * min(pulse, 1.5) + 0.65 * k2 * k2 * k2 + 0.35 * neonChaos() + 0.25 * neonFlow()) + 0.05 * sin(0.2 * gT);
    gTwist = vec2(cos(tw), sin(tw));

    // The mirrors: they meet high over us, and come down in the drop.
    float shut = clamp(open_ + 0.20 * held * min(climb, 4.0) * 0.5, 0.0, 1.0);
    float near2 = exp2(1.4 * (k5 - 0.5));
    gFloor = -2.7 / near2;
    gApex = mix(9.0, 1.2, shut) * exp2(2.4 * (0.5 - k5)) + 2.0 * uBackLayer;
    float lean = 0.5236 + 0.10 * sin(0.3 * gT) * (1.0 - open_) + 0.12 * (mids - 0.4) * (1.0 - open_);
    gN1 = vec2(sin(lean), cos(lean));
    gN2 = vec2(-sin(1.0472 - lean), cos(1.0472 - lean));
    gBase = 1.25;
    gGo = mod(1.7 * gT + 3.0 * (SND_BAR_COUNT + smoothstep(0.0, 0.7, phase)), 6.0 * gBase * 64.0);
    gRing = 1.0 + 17.0 * (1.0 - kick);
    gRingOn = 1.1 * pulse * smoothstep(0.02, 0.35, kick);

    // The eye rides over the points, the star before it.
    float narrow = clamp(uSceneView.x, 0.4, 1.0);
    vec3 ro = vec3(1.3 * sin(0.21 * gT) * (1.0 - 0.6 * open_), mix(0.35 + 0.55 * sin(0.27 * gT + 1.0), -0.2 + 0.4 * sin(0.8 * swing), open_), 0.0);
    ro.y += 0.18 * min(climb, 5.0) * held;
    gEye = ro;
    float dist = mix(6.4 + 1.3 * sin(0.19 * gT + 2.0), 6.8 - 0.55 * min(climb, 5.0), held);
    dist = mix(dist, 5.0 + 1.2 * cos(0.9 * swing), open_) * mix(1.3, 1.0, smoothstep(0.45, 1.0, narrow)) * (1.0 - 0.25 * uCamDolly) / near2;
    gStar = vec3(0.7 * sin(0.17 * gT + 2.0) * (1.0 - open_), mix(1.25, -0.4, open_) + 0.15 * sin(0.4 * gT), dist);
    gStarR = 0.50 * mix(1.0, 0.95, open_);
    gSecond = clamp(uSpawn, 0.0, 1.0);
    float a1 = 0.30 * gT + 0.4 * climb, a2 = 0.21 * gT + 0.6 * sin(0.5 * swing) * open_;
    float c1 = cos(a1), s1 = sin(a1), c2 = cos(a2), s2 = sin(a2);
    gPose = mat3(c1, 0.0, s1, 0.0, 1.0, 0.0, -s1, 0.0, c1) * mat3(1.0, 0.0, 0.0, 0.0, c2, s2, 0.0, -s2, c2);

    vec3 ta = mix(vec3(0.0, -0.6, dist), gStar, 0.65) + vec3(0.3 * clamp(uCamPos.x, -1.5, 1.5), 0.0, 0.0);
    vec3 fw = normalize(ta - ro);
    float roll = 0.12 * sin(0.23 * gT) + open_ * 0.5 * sin(0.45 * swing);
    vec3 rt = normalize(cross(vec3(sin(roll), cos(roll), 0.0), fw));
    vec3 up = cross(fw, rt);
    float foc = uCamFocal * mix(0.95, 0.70, open_);
    vec3 rd = normalize(mat3(rt, up, fw) * (uCamBasis * vec3(uv, foc)));
    float px1 = 2.0 / (uResolution.y * max(foc, 0.2));

    // One loop: the walk, then four taps for the way the face looks.
    float t = 0.75, near_ = 1e5;
    int most = int(clamp(uSteps * 0.62, 24.0, float(SP_STEPS)));
    int tap = -1, used = 0;
    vec3 P = vec3(0.0), N = vec3(0.0);
    vec3 at = vec3(0.0);
    float seam = 1.0, seamLev = 0.0, scale = 1.0, cell = 0.0, star = 0.0, tip = 1.0, sides = 0.0, tri = 0.0, triS = 1.0;
    bool hit = false;
    float eps = 0.001;
    for (int i = min(int(uLife), 0); i < SP_STEPS + 5; i++) {
        vec3 o = tap < 0 ? vec3(0.0) : 0.5773 * (2.0 * vec3(float(((tap + 3) >> 1) & 1), float((tap >> 1) & 1), float(tap & 1)) - 1.0);
        vec3 p = tap < 0 ? ro + rd * t : P + o * eps;
        float d = map(p, px1 * t);
        if (tap < 0) {
            near_ = min(near_, length(p - gStar));
            if (d < 0.7 * px1 * t || i >= most) {
                if (d < 6.0 * px1 * t + 0.01) {
                    hit = true; P = p; eps = 0.8 * px1 * t; tap = 0; used = i;
                    at = fAt; seam = fSeam; seamLev = fSeamLev; scale = fScale; cell = fCell; star = fStar; tip = fTip; sides = fSides; tri = fTri; triS = fTriS;
                    continue;
                }
                break;
            }
            t += 0.85 * d;
            if (t > SP_FAR) break;
        } else {
            N += o * d;
            if (++tap > 3) break;
        }
    }
    vec3 sky = far(rd, px1);
    vec3 col = sky;
    if (hit) {
        N = normalize(N + 1e-7);
        float px = px1 * t;
        vec3 toStar = gStar - P;
        float ds = length(toStar);
        vec3 lk = normalize(vec3(-0.5, 0.75, -0.35));
        float key = max(dot(N, lk), 0.0);
        float glow = (1.0 - star) * max(dot(N, toStar / ds), 0.0) / (0.5 + 0.10 * ds * ds);
        float core = mix(1.0, smoothstep(0.6, 3.2, ds / gStarR), star);     // the star is dark at its heart, bright at its points
        float fr = pow(1.0 - clamp(dot(N, -rd), 0.0, 1.0), 3.0);
        float r = length(P.xz - ro.xz) - gRing;
        float wave = gRingOn * exp(-0.30 * r * r);
        float note = sndChroma(floor(mod(star > 0.5 ? 5.0 * seamLev + 3.0 * sides : 12.0 * cell, 12.0)));
        note *= note * live;
        float gen = mod(sides, 4.0);
        float hue = star > 0.5 ? 0.02 + 0.09 * gen : 0.42 + 0.10 * cell + 0.03 * seamLev;
        vec3 body = ink(hue);
        vec3 mir = air(reflect(rd, N));
        col = body * body * (0.03 + 0.38 * key * key + 0.9 * glow) + mir * mix(body, vec3(1.0), 0.35) * (0.45 + 1.3 * fr);
        // A second lamp of another colour, from below, for the star alone.
        col += star * body * (0.15 + 0.85 * core) * (0.65 * key * key * key + 0.02) + star * ink(hue + 0.33) * sqr(max(dot(N, normalize(vec3(0.7, -0.6, -0.3))), 0.0)) * 0.55 * core;
        col *= mix(1.0, 0.35 + 0.65 * core, star);
        // It is dark down between the spires.
        if (star < 0.5) {
            vec2 c = P.xy - vec2(0.0, gApex);
            c -= 2.0 * max(dot(c, gN1), 0.0) * gN1;
            c -= 2.0 * max(dot(c, gN2), 0.0) * gN2;
            col *= 0.16 + 0.84 * smoothstep(-0.1, 1.7 * gBase, c.y + gApex - gFloor);
        }
        // Triangles cut in triangles, as far as the eye can tell them apart.
        float aa = px / triS;
        float fine = smoothstep(0.30, 0.08, aa);
        float z = tri * mix(1.0, 5.5, k1) - 0.12 * gT;
        float rung = abs(fract(z) - 0.5) * 2.0;
        float cut = smoothstep(0.50, 0.50 + 0.12 + 4.0 * aa, rung);
        col = mix(col, col * 0.35 + ink(hue + 0.30 + 0.06 * floor(z)) * (0.06 + 0.9 * note + 0.30 * key), 0.8 * cut * fine * smoothstep(0.05, 0.4, k1));
        col += ink(hue + 0.12) * note * 0.55 * (0.4 + 0.6 * key);
        // The seams, where every spire stands on its floor, are led with light.
        float led = smoothstep(0.022 + 1.4 * px, 0.004, seam);
        float halo = exp(-seam * 16.0);
        vec3 neon = mix(ink(star > 0.5 ? 0.10 : 0.60 + 0.04 * seamLev), vec3(1.0, 0.92, 0.8), 0.15);
        col += neon * (0.35 + 1.3 * min(k1, 0.5)) * (led * mix(1.0, 0.35, smoothstep(0.5, 2.0, seamLev) * star) * (0.45 + 0.9 * wave + 0.5 * bass) + halo * (0.10 - 0.06 * star + 0.6 * wave));
        col += mix(ink(hue + 0.15), vec3(1.0, 0.95, 0.85), 0.4) * smoothstep(0.16, 0.0, tip) * (0.10 + 1.7 * hat);
        float ao = clamp(1.12 - float(used) / float(most) * 0.95, 0.12, 1.0);
        col *= ao;
        col = mix(sky * 0.9, col, exp(-0.0032 * t * t * (1.0 + 0.8 * open_)));
    }
    // The light the star gives to the air.
    col += mix(ink(0.06), vec3(1.0, 0.9, 0.75), 0.35) * (0.10 + 0.22 * bass) / (0.35 + near_ * near_ * 1.3) * (1.0 - 0.92 * float(hit) * star);
    col *= mix(1.0, neonGlow(), 0.7);
    fragColor = vec4(neonFinish(col, 1.35), 1.0);
}

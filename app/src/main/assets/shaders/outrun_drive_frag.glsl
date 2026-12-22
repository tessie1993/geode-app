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

// Outrun Drive: the road to the sunset, folded out of paper. The land is one printed sheet in a Miura fold,
// mountains and valleys that are only creases; the sun is a pleated fan; a little car runs ahead on a paper road
// stitched down the middle. And the whole world is a page of a pop-up book.
//
// THE BOOK CLOSES AND OPENS. The land is hinged on both edges of the road. In the build-up its two pages rise and
// lean together until the road runs down the gutter of a book about to shut, one strip of sky left. On the drop it
// is thrown open: the pages slap flat and ring, a tunnel of cut-paper scenes springs up across the road
// (waves, firs, a town, a cloud with a hole in it), the day turns to a night edition in navy and gold, and the
// car's doors fold out into wings: it was a paper crane all along, and it flies.
//
// HOW. The folds are a height over a page, made only of straight ramps, so every facet is truly flat and the
// crease lines fall out of the same numbers that make them. Each half is measured in its page's own frame, turned
// about the hinge. The car and the crane are two solids of flat faces, mixed. The scenes are planes across the
// road with a silhouette each. The sun, the rays and the clouds are drawn on the sky's direction. All of it is a
// function of the uniforms and the position; every length along the road divides 1024, so the rig's wrap is unseen.
//
// ---- audio ------------------------------------------------------------------
//
//   spectrum     the mountains: each pleat out from the road is a band, low notes by the road
//   kick         a fold runs away down the road through the land; the car hops
//   snare        the chevrons of the fold reverse, every zig a zag
//   hats         wings beat, confetti turns over
//   chroma       the leaves of the sun's fan: each stands as long as its note sounds
//   bass         the drive leans the pages in and out
//   build        the book closes; the sun's fan shuts to a sliver
//   drop         the book opens, the scenes pop up, night falls, the car takes off, confetti
//   section      another set of papers
//
// ---- controls ---------------------------------------------------------------
//
// Speed runs the clocks (the rig drives). Morph (neonForm) turns the Miura fold to a diamond one, Warp (neonFlow)
// winds the road, Turbulence (neonChaos) crumples the sheet, Intensity (neonGlow) the light. PULSE the kick's
// fold, TEXTURE the print's size, FLOW the winding, TONE the papers, BUILD the mountains' height, SPACE the eye's
// height and reach. Life is lib_grow's births over the picture.
//
// Written from scratch: the fold is the standard zigzag-times-pleat height of a Miura-ori; no code was taken.

#define PD_TAU 6.2831853
#define PD_RATE(k) (PD_TAU * float(k) / 7100.0)
#define PD_STEPS 90
#define PD_FAR 74.0
#define PD_ROAD 1.5
#define PD_PLEAT 2.4
#define PD_ZIG 8.0
#define PD_SCENE 16.0
#define PD_SCENES 5

float gPage;     // the pages' lean, radians: up is closing
vec2 gPageCS;
float gZig;      // how far the chevrons lean, and which way
float gDiamond;
float gHigh;     // the mountains' height
float gWind;
float gCrumple;
float gTallest;  // no fold stands higher
float gFoldAt;   // the kick's fold: how far down the road, and how strong
float gFoldAmp;
float gPop;      // how far the scenes stand
float gNight;
float gFly;      // 0 a car .. 1 a crane
float gFlap;
float gSet;      // which papers
float gPrint;
float gSunOpen;
float gEyeZ;
vec3 gCar;
float gBank;
vec4 gBands;     // eight bands of the spectrum, for the pleats
vec4 gBands2;
vec3 gPaper[6];

mat2 turn(float a) {
    float c = cos(a);
    float s = sin(a);
    return mat2(c, -s, s, c);
}

float hash1(float p) {
    p = fract(p * 0.1031);
    p *= p + 33.33;
    p *= p + p;
    return fract(p);
}

float hash2(vec2 p) {
    vec3 q = fract(vec3(p.xyx) * 0.1031);
    q += dot(q, q.yzx + 33.33);
    return fract((q.x + q.y) * q.z);
}

/** 0 at whole numbers, 1 half way: one pleat. */
float pleat(float x) {
    return 1.0 - abs(2.0 * fract(x) - 1.0);
}

float sway(float z) {
    return gWind * (sin(z * PD_TAU / 128.0) + 0.35 * sin(z * PD_TAU / 64.0 + 1.0));
}

/** The pleat a page point lies in: x the way across it (its whole part names the pleat), y the zigzag's place. */
vec2 foldAt(vec2 q) {
    float zig = pleat(q.y / PD_ZIG);
    return vec2(q.x / PD_PLEAT + gZig * (zig - 0.5) - 0.3, zig);
}

float bandOf(float i) {
    int k = int(clamp(i, 0.0, 7.0));
    return k < 4 ? gBands[k] : gBands2[k - 4];
}

/** The sheet's height over its page at q (x out from the hinge, y along the road). */
float land(vec2 q) {
    vec2 f = foldAt(q);
    float i = floor(f.x);
    if (i < 0.0) return 0.0;
    float t = pleat(f.x);
    // The diamond fold: a second pleat across the first, the lower of the two.
    t = mix(t, min(t, 0.25 + pleat(q.y / PD_ZIG + 0.5 * mod(i, 2.0))), gDiamond);
    float tall = gHigh * (0.45 + 0.42 * min(i, 5.0)) * (0.55 + 1.1 * bandOf(i));
    float away = (q.y - gEyeZ - gFoldAt) / 5.0;
    tall *= 1.0 + gFoldAmp * max(1.0 - abs(away), 0.0);
    // Crumpled: a small crease run slantwise over it all.
    return t * (tall + gCrumple * 0.7 * pleat((q.x + q.y * 0.5) / 2.0));
}

/** A solid of flat faces: the car, nose to +z. */
float carShape(vec3 p) {
    float y = p.y;
    float lower = max(max(abs(p.x) - 0.40, abs(p.z) - 0.80), max(abs(y - 0.20) - 0.13, dot(vec2(p.z, y), vec2(0.35, 0.94)) - 0.46));
    float cabin = max(abs(p.x) + 0.5 * y - 0.52, max(y - 0.56, dot(vec2(abs(p.z + 0.12), y), vec2(0.80, 0.60)) - 0.60));
    vec2 w = vec2(length(vec2(abs(p.z) - 0.50, y - 0.10)) - 0.13, abs(abs(p.x) - 0.37) - 0.06);
    return min(min(lower, cabin), max(w.x, w.y));
}

/** The paper crane: a keel, a neck and a tail drawn to points, two flat wings. */
float craneShape(vec3 p) {
    float x = abs(p.x);
    p.y -= 0.30;
    float keel = dot(vec3(x, abs(p.y), abs(p.z)), vec3(0.86, 0.42, 0.28)) - 0.17;
    // The neck leans forward and up, the tail back and up; both thin to nothing.
    float along = dot(p.yz, vec2(0.62, 0.785));
    float off = abs(dot(p.yz, vec2(0.785, -0.62)));
    float neck = max(0.9 * (max(x * 1.6, off) - 0.12 * (1.0 - along / 0.95)), max(-along, along - 0.95));
    vec2 h = p.yz - vec2(0.56, 0.84);
    neck = min(neck, max(max(x * 1.5 - 0.05, abs(h.x + 0.55 * h.y) - 0.035), abs(h.y) - 0.15));
    float back = dot(p.yz, vec2(0.50, -0.866));
    off = abs(dot(p.yz, vec2(0.866, 0.50)));
    float tail = max(0.9 * (max(x * 1.6, off) - 0.13 * (1.0 - back / 1.05)), max(-back, back - 1.05));
    // The wing: a kite hinged on the keel, creased down its middle.
    vec2 q = turn(gFlap) * vec2(x, p.y - 0.05);
    float span = 1.25 * gFly + 0.05;
    float edge = max(q.x - span, abs(p.z + 0.10 * q.x) - 0.66 * (1.0 - 0.92 * q.x / span));
    float wing = max(abs(q.y - 0.10 * abs(p.z)) - 0.014, 0.8 * edge);
    return min(min(keel, wing), min(neck, tail)) * 0.85;
}

float flyer(vec3 p) {
    p -= gCar;
    p.xy *= turn(gBank);
    float b = length(p - vec3(0.0, 0.3, 0.0)) - 1.6;
    if (b > 0.4) return b;
    if (gFly < 0.01) return carShape(p) * 0.9;
    float c = craneShape(p);
    return gFly > 0.99 ? c : mix(carShape(p) * 0.9, c, gFly);
}

/** Where a point lies on its page: x out from the hinge, y above it, z along; the road is x below 0. */
vec3 pageAt(vec3 p) {
    float a = abs(p.x - sway(p.z)) - PD_ROAD;
    return vec3(a * gPageCS.x + p.y * gPageCS.y, p.y * gPageCS.x - a * gPageCS.y, p.z);
}

float map(vec3 p) {
    float a = abs(p.x - sway(p.z)) - PD_ROAD;
    vec2 q = vec2(a * gPageCS.x + p.y * gPageCS.y, p.y * gPageCS.x - a * gPageCS.y);
    float d = p.y;
    if (q.x > 0.0) {
        // Clear over the tallest fold there can be, the fold itself is not worth reading.
        float over = q.y - gTallest;
        d = over > 1.0 ? over : (q.y - land(vec2(q.x, p.z))) * 0.56;
        if (a < 0.0) d = min(d, p.y);
    }
    return min(d, flyer(p));
}

vec3 paper(float i) {
    return gPaper[int(mod(i + 0.5, 6.0))];
}

/** One of four prints at p, 0..1; px its pixel, so far away it is an even tint. */
float print_(vec2 p, float kind, float px) {
    float v;
    float mean = 0.35;
    float w = 1.4 * px + 0.02;
    if (kind < 1.0) {
        // Waves of overlapping scales.
        p.y *= 2.0;
        float row = floor(p.y);
        float best = 1.0;
        for (int i = 0; i < 2; i++) {
            float y = p.y - row + float(i);
            float x = fract(p.x + 0.5 * mod(row - float(i), 2.0)) - 0.5;
            float r = length(vec2(x, 0.5 * y));
            if (r < 0.5) {
                best = r;
                break;
            }
        }
        v = smoothstep(0.25 - w * 3.0, 0.25 + w * 3.0, abs(fract(best * 6.0) - 0.5));
        mean = 0.5;
    } else if (kind < 2.0) {
        // Dots, set staggered.
        p.x += 0.5 * mod(floor(p.y), 2.0);
        v = 1.0 - smoothstep(0.24 - w, 0.24 + w, length(fract(p) - 0.5));
        mean = 0.18;
    } else if (kind < 3.0) {
        // Hemp leaf: a star of lines in every hexagon.
        const vec2 s = vec2(1.0, 1.7320508);
        vec2 a = mod(p, s) - 0.5 * s;
        vec2 b = mod(p - 0.5 * s, s) - 0.5 * s;
        vec2 c = dot(a, a) < dot(b, b) ? a : b;
        float an = abs(mod(atan(c.y, c.x) + PD_TAU / 12.0, PD_TAU / 6.0) - PD_TAU / 12.0);
        float r = length(c);
        vec2 g = r * vec2(cos(an), sin(an));
        // Middle to corner, middle to the heart of each triangle, and from that heart to the corner.
        float l = min(abs(g.x * 0.5 - g.y * 0.8660254), length(g - vec2(clamp(g.x, 0.0, 0.3333), 0.0)));
        vec2 h = g - vec2(0.3333, 0.0);
        l = min(l, length(h - vec2(0.5, 0.866) * clamp(dot(h, vec2(0.5, 0.866)), 0.0, 0.3333)));
        v = 1.0 - smoothstep(0.012, 0.012 + w, l);
        mean = 0.3;
    } else {
        v = smoothstep(0.25 - w, 0.25 + w, abs(fract(p.x * 1.5) - 0.5));
        mean = 0.5;
    }
    return mix(v, mean, smoothstep(0.10, 0.35, px));
}

/** The sky: a sunburst of paper strips, the pleated sun, clouds hung on threads. */
vec3 sky(vec3 d, float px) {
    float x = d.x / max(d.z, 0.05);
    float y = d.y / max(d.z, 0.05);
    vec2 s = vec2(x, y - 0.20);
    float r = length(s);
    float a = r > 1e-4 ? atan(s.x, s.y) : 0.0;
    float ray = fract(a / PD_TAU * 24.0 + uTime * 71.0 / 7100.0);
    float aa = 24.0 / PD_TAU * px / max(r, 0.02);
    float on = smoothstep(0.0, aa, ray) * (1.0 - smoothstep(0.5, 0.5 + aa, ray));
    vec3 lo = mix(gPaper[5], gPaper[1], 0.30);
    vec3 c = mix(mix(gPaper[5], lo, 0.55 * on), mix(gPaper[0] * 0.75, gPaper[0] * 1.25, on), gNight);
    c = mix(c, mix(gPaper[4], c, 0.55), smoothstep(0.25, 1.3, y) * (1.0 - gNight));
    // Each strip lies on the last and throws a line of shadow.
    c *= 1.0 - 0.16 * (1.0 - smoothstep(0.0, 0.10, abs(ray - 0.5))) * step(0.5, ray);
    // The sun: a fan of 24 leaves shut to a sliver or spread to a full disc, two tones to a leaf, three rings deep.
    float R = 0.30;
    float open = PD_TAU * 0.5 * gSunOpen;
    if (r < 0.52 && abs(a) < open + 0.02) {
        float leaf = (a / open * 0.5 + 0.5) * 24.0;
        float i = floor(leaf);
        float f = fract(leaf);
        float note = sndChroma(mod(i, 12.0));
        float len = R * (0.92 + 0.42 * note * note) * (1.0 - 0.10 * abs(2.0 * f - 1.0));
        float in_ = 1.0 - smoothstep(len, len + px, r);
        float ring = floor(3.0 * r / len);
        vec3 leafCol = ring < 1.0 ? paper(3.0) : (ring < 2.0 ? paper(1.0) : paper(2.0));
        leafCol *= mix(0.82, 1.08, smoothstep(0.5 - aa, 0.5 + aa, f)) * mix(1.0, 1.12, gNight);
        leafCol = mix(leafCol, vec3(1.0, 0.97, 0.90), 0.6 * (1.0 - smoothstep(0.0, 1.5 * px + 0.003, abs(3.0 * r / len - floor(3.0 * r / len + 0.5)) * len / 3.0)));
        c *= 1.0 - 0.28 * (1.0 - smoothstep(len, len + 0.06, r)) * (1.0 - in_);
        c = mix(c, leafCol, in_);
    }
    // Clouds on threads, bobbing; at night, folded stars between them.
    for (int i = 0; i < 4; i++) {
        float f = float(i);
        vec2 at = vec2(fract(0.31 * f + 0.17 + uTime * (71.0 + 71.0 * mod(f, 2.0)) / 7100.0) * 2.0 - 1.0, 0.30 + 0.10 * f + 0.02 * sin(uTime * PD_RATE(900) + f * 2.0));
        vec2 q = (s - at * vec2(0.35 + 0.65 * min(uSceneView.x, 1.6), 1.0)) / (0.085 + 0.02 * f);
        if (abs(q.x) < 1.3) {
            float thread = 1.0 - smoothstep(0.0, 1.5 * px / 0.10, abs(q.x) - 0.004);
            c = mix(c, c * 0.7, thread * step(0.2, q.y) * 0.8);
            float bumps = min(min(length(q - vec2(0.0, 0.12)) - 0.42, length(q - vec2(0.45, 0.0)) - 0.30), length(q + vec2(0.48, 0.02)) - 0.26);
            float cl = max(bumps, -q.y - 0.16);
            c *= 1.0 - 0.22 * (1.0 - smoothstep(0.0, 0.16, max(length(q - vec2(0.06, -0.10)) - 0.55, -q.y - 0.32)));
            vec3 cc = mix(vec3(1.0, 0.98, 0.94), paper(4.0 + f), 0.18 + 0.4 * gNight);
            cc = mix(cc, cc * 0.86, print_(q * 5.0, 0.0, px * 50.0) * 0.7);
            c = mix(c, cc, 1.0 - smoothstep(0.0, px / 0.10, cl));
        }
    }
    return c;
}

/** The cut-paper scene standing at k, at p (x from the road's middle, y up): its cover, and the height within it. */
float scene(vec2 p, float k, float up) {
    float kind = mod(k, 4.0);
    float x = abs(p.x);
    float y = p.y / max(up, 0.01);
    float d;
    if (kind < 0.5) {
        // A cloud bank with a round way through.
        float rim = 3.0 + 0.22 * abs(sin(atan(p.x, y - 1.2) * 7.0));
        d = max(2.35 - length(vec2(x, y - 1.2)), min(length(vec2(x, y - 1.2)) - rim - 0.9, y - 2.6 - 0.35 * abs(sin(x * 1.6))));
    } else if (kind < 1.5) {
        // Firs, saw-edged.
        float cell = 1.3;
        float i = floor((p.x + 0.65) / cell);
        float u = abs(p.x - i * cell);
        float tall = (1.6 + 1.3 * hash1(i + k * 7.0) + 0.22 * x) * smoothstep(1.4, 2.4, x);
        float step_ = fract(y * 1.6);
        d = u + 0.10 - 0.26 * (tall - y) - 0.16 * (1.0 - step_);
        d = max(d * 0.8, 1.7 - x);
    } else if (kind < 2.5) {
        // A town of gables.
        float i = floor(p.x / 1.1);
        float u = abs(fract(p.x / 1.1) - 0.5) * 1.1;
        float tall = (1.3 + 2.0 * hash1(i * 3.0 + k)) * smoothstep(1.4, 3.2, x);
        d = max(y - tall - 0.9 * (0.5 - u) - 0.03 * float(int(i) & 1), 1.8 - x);
        vec2 w = fract(vec2(p.x / 1.1 * 3.0, y * 1.8)) - 0.5;
        if (y < tall - 0.2 && hash2(floor(vec2(p.x / 1.1 * 3.0, y * 1.8)) + k) < 0.55) d = max(d, 0.24 - max(abs(w.x), abs(w.y)));
    } else {
        // Curling waves, one set behind the other.
        float u = fract(x / 2.4 + 0.2) * 2.4 - 1.2;
        float tall = 0.7 + 0.24 * x;
        float body = y - tall - 0.5 * cos(u * 2.6);
        float eye = length(vec2(u - 0.35, y - tall - 0.05)) - 0.34;
        d = max(max(body * 0.7, -eye), 1.9 - x);
        d = min(d, max(length(vec2(u - 0.42, y - tall - 0.02)) - 0.15, 1.9 - x));
    }
    return d;
}

/** Paper scraps in the air. */
vec3 confetti(vec3 c, vec2 uv, float amount) {
    for (int l = 0; l < 2; l++) {
        float f = float(l);
        float size = 0.24 + 0.12 * f;
        vec2 q = uv / size + vec2(0.7 * sin(uv.y * 2.0 + f), uTime * (1420.0 + 710.0 * f) / 7100.0);
        vec2 id = floor(q);
        id.y = mod(id.y, 142.0);
        float h = hash2(id + 40.0 * f);
        if (h > amount) continue;
        vec2 p = fract(q) - 0.5 - 0.25 * (vec2(hash2(id + 3.0), hash2(id + 5.0)) - 0.5);
        p *= turn(PD_TAU * h * 9.0 + uTime * PD_RATE(1200));
        float flip = cos(uTime * PD_RATE(3600) + h * 90.0 + 2.0 * SND_HAT_ENV);
        float d = max(abs(p.x) - 0.10, abs(p.y) - 0.10 * abs(flip));
        c = mix(c, paper(floor(h * 97.0)) * (flip > 0.0 ? 1.08 : 0.78), 1.0 - smoothstep(0.0, 3.0 / (size * uResolution.y), d));
    }
    return c;
}

void main() {
    // Life's births (lib_grow) over the picture; uv itself at Life 0.
    vec2 uv = growBirths2(view());
    float quiet = neonQuiet();
    float kick = neonKick() * (1.0 - quiet);
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2);
    float drive = clamp(SND_DRIVE, 0.0, 1.0);
    float build = neonBuild();
    float state = floor(SND_SECTION_STATE + 0.5);
    float bars = SND_SECTION_BARS + clamp(SND_BAR_PHASE, 0.0, 1.0);
    float sec = floor(SND_SECTION_ID + 0.5);
    bool dropped = state == 3.0;
    float surge = neonSurge();

    // The book. It leans with the bass and the hour, closes in the build, and is flung open on the drop.
    float idle = 0.16 + 0.20 * sin(uTime * PD_RATE(420)) + 0.10 * bass * drive;
    gPage = mix(idle, 1.16, smoothstep(0.1, 0.95, build));
    if (dropped) gPage = 0.10 + 1.0 * exp(-3.2 * bars) * cos(8.0 * bars) * (1.0 - smoothstep(1.2, 1.8, bars));
    gPageCS = vec2(cos(gPage), sin(gPage));
    gNight = dropped ? smoothstep(0.0, 0.6, bars) : (state == 4.0 ? 1.0 - smoothstep(0.0, 2.0, bars) : 0.0);
    gPop = dropped ? 1.0 : 0.62 * (1.0 - smoothstep(0.2, 0.7, build));
    gFly = dropped ? smoothstep(0.15, 0.8, bars) : (state == 4.0 ? 1.0 - smoothstep(0.0, 1.0, bars) : 0.0);
    gFlap = -0.15 + 0.55 * sin(uTime * PD_RATE(5680) * 0.5) - 0.35 * SND_HAT_ENV;

    // The snare throws every zig over to a zag.
    float side = cos(3.14159265 * clamp(SND_SNARE_TOGGLE, 0.0, 1.0));
    gZig = (0.95 + 0.25 * sin(uTime * PD_RATE(300))) * side;
    gDiamond = clamp(0.5 - 0.7 * cos(uTime * PD_RATE(213)) + neonForm(), 0.0, 1.0);
    gHigh = (0.62 + 0.18 * gNight) * (1.0 + 0.8 * neonKnob(4)) * (1.0 - 0.35 * smoothstep(0.3, 1.0, build));
    gCrumple = neonChaos();
    gWind = 2.2 + 2.6 * clamp(neonFlow() + neonKnob(2), -0.8, 1.0);
    gFoldAt = 2.0 + 40.0 * (1.0 - min(kick, 1.0));
    gFoldAmp = 0.75 * smoothstep(0.02, 0.35, kick) * (1.0 + neonKnob(0));
    gTallest = gHigh * 4.21 * (1.0 + gFoldAmp) + 0.7 * gCrumple;
    gPrint = 1.25 / (1.0 + 0.8 * neonKnob(1));
    gBands = min(vec4(sndSpectrum(0.10), sndSpectrum(0.22), sndSpectrum(0.34), sndSpectrum(0.46)), 1.0);
    gBands2 = min(vec4(sndSpectrum(0.57), sndSpectrum(0.67), sndSpectrum(0.77), sndSpectrum(0.87)), 1.0);
    gSunOpen = mix(0.62 + 0.20 * sin(uTime * PD_RATE(500)), 0.10, smoothstep(0.1, 0.95, build));
    if (dropped) gSunOpen = min(1.0, 0.1 + 1.6 * bars);

    // The papers: ink, vermilion, marigold, cream, teal, the ground tint. Another cut of the deck each section.
    vec3[4] warm = vec3[4](vec3(0.91, 0.25, 0.17), vec3(0.93, 0.36, 0.50), vec3(0.16, 0.42, 0.78), vec3(0.95, 0.45, 0.12));
    vec3[4] sun = vec3[4](vec3(0.98, 0.70, 0.16), vec3(0.99, 0.80, 0.42), vec3(0.98, 0.52, 0.40), vec3(0.99, 0.84, 0.30));
    vec3[4] cool = vec3[4](vec3(0.10, 0.56, 0.55), vec3(0.32, 0.30, 0.68), vec3(0.12, 0.62, 0.50), vec3(0.60, 0.20, 0.44));
    int set = int(mod(sec, 4.0));
    float tone = neonKnob(3) + 0.13 * sec;
    gPaper[0] = mix(vec3(0.07, 0.09, 0.27), pal(tone + 0.65) * 0.25, 0.3);
    gPaper[1] = mix(warm[set], pal(tone), 0.22);
    gPaper[2] = mix(sun[set], pal(tone + 0.18), 0.16);
    gPaper[3] = vec3(0.98, 0.93, 0.83);
    gPaper[4] = mix(cool[set], pal(tone + 0.5), 0.22);
    gPaper[5] = mix(vec3(0.98, 0.80, 0.70), vec3(0.76, 0.88, 0.86), 0.5 - 0.5 * cos(3.14159265 * sec));

    // The eye rides behind the car, over the road's middle, whatever way the road winds.
    float zEye = mod(uCamPos.z, 1024.0);
    gEyeZ = zEye;
    float tall = 1.0 - clamp(uSceneView.x, 0.45, 1.0);
    float high = 1.75 + 0.7 * neonKnob(5) + 0.45 * quiet + 0.85 * gFly;
    vec3 ro = vec3(sway(zEye) + clamp(uCamPos.x, -1.0, 1.0) * 0.4, high + 0.3 * clamp(uCamPos.y, -1.0, 1.0), zEye);
    float ahead = sway(zEye + 7.0) - sway(zEye);
    float az = 0.75 * atan(ahead, 7.0);
    vec3 rd = normalize(uCamBasis * vec3(uv - vec2(0.0, 0.10 + 0.10 * tall), uCamFocal));
    rd.xz = vec2(rd.x * cos(az) + rd.z * sin(az), rd.z * cos(az) - rd.x * sin(az));
    float carZ = zEye + 5.4 + 1.6 * tall + 0.5 * sin(uTime * PD_RATE(700));
    float weave = 0.55 * sin(uTime * PD_RATE(1000));
    float hop = abs(sin(9.0 * (1.0 - min(kick, 1.0)))) * kick;
    gCar = vec3(sway(carZ) + weave, 0.02 + 0.16 * hop + gFly * (0.95 + 0.30 * sin(uTime * PD_RATE(1400))), carZ);
    gBank = 0.14 * cos(uTime * PD_RATE(1000)) * (0.4 + 2.2 * gFly);

    float px = 1.0 / (uResolution.y * max(uCamFocal, 0.2)) * 2.0;
    float far_ = PD_FAR * (1.0 + 0.3 * neonKnob(5));

    // The land, the road and the car.
    float t = 0.05;
    float d = 1.0;
    bool hit = false;
    float steps = min(uSteps, float(PD_STEPS));
    for (int i = 0; i < PD_STEPS; i++) {
        if (float(i) >= steps) break;
        vec3 p = ro + rd * t;
        d = map(p);
        if (d < 0.0007 * t + 0.0005) {
            hit = true;
            break;
        }
        t += d;
        if (t > far_ || (p.y > 9.0 && gPage < 0.4 && rd.y > 0.0)) break;
    }
    if (!hit && t < far_ && d < 0.02 * t) hit = true;
    float tHit = hit ? t : 1.0e4;

    vec3 light = normalize(vec3(-0.45, 0.75, -0.30));
    vec3 haze = mix(mix(gPaper[5], vec3(1.0), 0.25), gPaper[0] * 1.1 + 0.05, gNight);

    // The scenes across the road, nearest first.
    vec3 col = vec3(0.0);
    bool done = false;
    if (rd.z > 0.05) {
        float first = floor(zEye / PD_SCENE) + 1.0;
        for (int i = 0; i < PD_SCENES; i++) {
            float k = first + float(i);
            float z = k * PD_SCENE;
            float ts = (z - ro.z) / rd.z;
            if (ts > tHit) break;
            vec2 q = (ro + rd * ts).xy - vec2(sway(z), 0.0);
            float near = z - zEye;
            // Each springs up a moment after the one before it, and rocks.
            float up = gPop;
            if (dropped) {
                float b = max(bars - 0.10 * float(i), 0.0);
                up = 1.0 - exp(-4.0 * b) * cos(11.0 * b);
            }
            up *= (1.0 + 0.10 * kick * (mod(k, 2.0) - 0.5) * 2.0) * (1.0 - smoothstep(66.0, 78.0, near));
            if (up < 0.03 || q.y > 5.6 * up) continue;
            float id = mod(k, 64.0);
            float s = scene(q, id, up);
            float aa = ts * px * 0.6;
            if (s < aa) {
                float deep = smoothstep(4.0, 74.0, near);
                vec3 c = paper(1.0 + mod(id, 4.0) + step(1.5, mod(id, 4.0)));
                vec3 c2 = mix(c * 0.80, gPaper[3], 0.25);
                float pr = print_(q * gPrint * 1.3, mod(id * 3.0, 4.0), ts * px * gPrint * 1.3);
                c = mix(c, c2, pr * 0.65);
                // The cut edge is white, and the sheet darkens toward its foot.
                c *= 0.80 + 0.22 * clamp(q.y / 3.0, 0.0, 1.0);
                c = mix(c, vec3(1.0, 0.98, 0.93), 0.85 * smoothstep(-0.07 - aa, -0.07 + aa * 0.5, s));
                c = mix(c, haze, 0.70 * deep);
                col = c;
                done = true;
                break;
            }
        }
    }
    if (!done && !hit) col = sky(rd, px);
    if (!done && hit) {
        vec3 p = ro + rd * t;
        float e = 0.0008 * t + 0.0008;
        vec3 n = vec3(0.0);
        for (int i = min(int(uLife), 0); i < 4; i++) {
            vec3 k = 0.5773 * (2.0 * vec3(float(((i + 3) >> 1) & 1), float((i >> 1) & 1), float(i & 1)) - 1.0);
            n += k * map(p + k * e);
        }
        n = normalize(n);
        float lit = max(dot(n, light), 0.0);
        float shade = 0.52 + 0.62 * lit + 0.10 * n.y;
        vec3 c;
        float tp = t * px;
        if (flyer(p) < 0.01 + 0.002 * t) {
            // The car: one sheet, vermilion outside and cream within, with a printed band.
            vec3 q = p - gCar;
            q.xy *= turn(gBank);
            c = mix(paper(1.0), gPaper[3], step(0.33, q.y) * (1.0 - gFly) * step(q.y, 0.52) * step(0.2, abs(n.x) + abs(n.z)));
            c = mix(c, gPaper[3], gFly * (0.15 + 0.55 * print_(q.xz * 3.5, 0.0, tp * 3.5)));
            c = mix(c, gPaper[0], (1.0 - gFly) * (1.0 - smoothstep(0.11, 0.14, length(vec2(abs(q.z) - 0.5, q.y - 0.10)))) * step(0.38, abs(q.x)));
            // Tail lamps.
            c = mix(c, vec3(1.0, 0.86, 0.5) * 1.3, (1.0 - gFly) * step(q.z, -0.78) * step(abs(abs(q.x) - 0.28), 0.09) * step(abs(q.y - 0.24), 0.045));
            shade += 0.10;
        } else {
            vec3 q = pageAt(p);
            float x = p.x - sway(p.z);
            float shadow = 1.0;
            if (q.x < 0.0 || (abs(x) < PD_ROAD && p.y < 0.01)) {
                // The road: a strip of ink paper, a stitched middle, a deckled edge.
                c = mix(gPaper[0] * 1.5 + 0.05, gPaper[0] * 2.2 + 0.03, gNight);
                c = mix(c, c * 1.35, 0.7 * print_(vec2(x, p.z) * gPrint * 1.6, 2.0, tp * gPrint * 1.6));
                float dash = (1.0 - smoothstep(0.05, 0.05 + tp, abs(x))) * smoothstep(0.0, tp + 0.02, pleat(p.z / 2.0) - 0.42);
                c = mix(c, gPaper[2] * 1.1, dash);
                float edge = PD_ROAD - abs(x) - 0.10 - 0.05 * pleat(p.z * 2.0);
                c = mix(gPaper[3], c, smoothstep(-tp, tp, edge));
                // What flies or drives over it leaves its shadow.
                vec2 g = (p.xz - gCar.xz - vec2(0.25, 0.1) * gCar.y) / vec2(mix(0.45, 1.15, gFly), mix(0.85, 0.75, gFly));
                shadow = mix(0.55, 1.0, smoothstep(0.85, 1.05 + 0.5 * gFly, mix(max(abs(g.x), abs(g.y)), abs(g.x) + abs(g.y), gFly)));
                shade = 1.0;
            } else {
                vec2 f = foldAt(q.xz);
                float i = floor(f.x);
                float half_ = step(0.5, fract(f.x));
                float zag = step(0.5, fract(q.z / PD_ZIG));
                float side2 = x < 0.0 ? 3.0 : 0.0;
                float bay = floor(q.z / PD_ZIG);
                float who = hash2(vec2(i + side2 * 5.0, mod(bay, 128.0)));
                // Two papers to a pleat, face and back; a printed one here and there.
                float pick = mod(i + side2, 4.0);
                vec3 face = paper(1.0 + pick);
                vec3 back = mix(gPaper[3], face, 0.30);
                c = half_ > 0.5 ? face : back;
                float kind = floor(who * 4.0);
                vec2 at = vec2(q.x, q.z) * gPrint;
                float pr = print_(at, kind, tp * gPrint * 1.6);
                vec3 ink = half_ > 0.5 ? mix(face * 0.72, gPaper[3], step(0.5, fract(who * 7.0))) : face;
                c = mix(c, ink, pr * 0.55);
                c = mix(c, mix(gPaper[0] * 1.6, c * 0.85, 0.55), gNight * 0.7);
                // Creases: a white line where the sheet is bent, a dark one in the valley.
                float w = tp / PD_PLEAT + 0.006;
                float ridge = abs(fract(f.x) - 0.5);
                float valley = 0.5 - ridge;
                float bend = abs(fract(q.z / (0.5 * PD_ZIG) + 0.5) - 0.5) * 0.5 * PD_ZIG;
                float fine = 1.0 - smoothstep(0.02, 0.10, tp);
                c = mix(c, mix(vec3(1.0, 0.98, 0.92), gPaper[2] * 1.3, gNight), 0.85 * fine * (1.0 - smoothstep(w, 2.2 * w, ridge)));
                c *= 1.0 - 0.30 * (1.0 - smoothstep(0.0, 0.16, valley));
                c = mix(c, c * 1.18, fine * (1.0 - smoothstep(0.02, 0.02 + tp * 1.5, bend)));
                // The kick's fold carries light along its crest.
                float away = abs(q.z - gEyeZ - gFoldAt) / 5.0;
                c += gPaper[2] * 0.35 * gFoldAmp * max(1.0 - 2.5 * away, 0.0);
                shade *= 0.92 + 0.08 * (1.0 - 2.0 * zag * 0.5);
                // Shut in between the pages it grows dim.
                shade *= 1.0 - 0.35 * smoothstep(0.5, 1.2, gPage) * exp(-0.5 * p.y);
            }
            c *= shadow;
        }
        vec3 lamp = mix(vec3(1.04, 1.0, 0.95), vec3(0.80, 0.84, 1.10), gNight);
        c *= shade * lamp;
        // Distance is a stack of tracing paper: haze in sheets.
        float fog = 1.0 - exp(-t * 0.022);
        c = mix(c, haze, fog * 0.85);
        float out_ = smoothstep(0.75, 1.0, t / far_);
        col = out_ > 0.0 ? mix(c, sky(normalize(vec3(rd.x, max(rd.y, 0.0), rd.z)), px), out_) : c;
    }
    float party = dropped ? 0.30 * smoothstep(0.1, 0.4, bars) * (1.0 - smoothstep(5.0, 9.0, bars)) + 0.05 : 0.0;
    party = max(party, 0.3 * surge);
    if (party > 0.0) col = confetti(col, uv, party);
    // The tooth of the paper.
    float tooth = hash2(floor(gl_FragCoord.xy * 0.75)) - 0.5;
    col *= (1.0 + 0.035 * tooth) * mix(1.0, neonGlow(), 0.4);
    fragColor = vec4(grade(clamp(col, 0.0, 1.2)), 1.0);
}

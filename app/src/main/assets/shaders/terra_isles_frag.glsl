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
//#include lib_terra

// Terrain Isles: the archipelago without an end. Shape and family: a KOCH COAST (a side that grows a corner, whose sides
// grow corners) whose angle changes with height, so every isle is a stack of its own stages, with isles round isles.
//
// You fly down a strait. The sea is a mirror that lies: what stands above it as wide stepped atolls hangs below it as
// thin wrung spires, the same body at two stages of one growth, meeting in one coastline. Tide lines leave the
// coasts, run over the water, climb the land as strata and go up into the sky, one flowing pattern. The sun is
// a slice of the same body.
//
//   verse    low terraces under a peach evening, the spires in the mirror
//   build    you sink through the mirror into the deep: above and below change places bar by bar, and the spires
//            grow down round you
//   drop     the sea itself lets go of the horizon: it is a ribbon wound like a corkscrew through violet night, with
//            isles standing out of both its faces
//
// HOW. An isle is read as a flat figure, its own size, turn and coast angle at every height, so a step of the walk costs
// one folded curve (coast()) for each size of isle and no more. Below the water the same read is made with the other
// stage, so the mirror world needs no second walk: the ray goes straight on, bent a little by the ripples. The sky is
// read by the height above or below the horizon, so it mirrors itself. The corkscrew turns space about the
// line of flight, more the further ahead.
//
// ---- audio ------------------------------------------------------------------
//
//   kick       a ring of light runs down the strait, the terraces jump outward
//   snare      every coast snaps to a sharper angle and eases back
//   bass       the land stands taller
//   mid        wrings the spires
//   spectrum   the strata: each storey is lit by its own band, low ones by the water
//   chroma     the tide lines: each glows while its note sounds
//   treble     the tide lines boil; hats throw sparks off the crests
//   build      sinking, and the two stages changing places, bar by bar
//   bars       another coast angle, another number of storeys, on round the colours
//   drop       the corkscrew
//   section    the colours
//
// With no drop marked the sea winds itself up for a while every couple of minutes.
//
// ---- style knobs ------------------------------------------------------------
//
//   0 Surge         how hard the music moves land and light
//   1 Coastline     smooth round shores .. thorns on thorns
//   2 Tide lines    clear glass .. marbled bands over everything
//   3 Reef colour   misty and pale .. neon
//   4 Spires        flat atolls .. towers
//   5 Corkscrew     a level sea .. a sea wound round itself
//
// Speed is the clock. Complexity (uMorph) mixes the two stages. Chaos (uWarp, uTurbulence, uTwist) bends the isles and winds
// the sea. Energy scales the reactions. Spawn grows the small isles, Fractal gives the coast another fold, Front layer
// brings the isles into the strait, Back layer clears the far air, Life sends up glass bubbles.

#define IS_STEPS 46
#define IS_FAR 32.0
/** From isle to isle along the strait: divides lib_terra's z tile. */
#define IS_CELL 16.0

/** A stage of the growth: x how tall, y how it narrows, z how far it is wrung, w how the coast angle runs with height. */
vec4 gAbove;
vec4 gBelow;
float gStoreys;
float gAngle;    // the coast's corner at the water, radians
float gLoose;    // how far off a drum will do: always more than what counts as touching
float gCoarse;   // folds dropped with the distance
float gFolds;    // how many times a coast is folded, fractional
float gSize;
float gSmall;    // the size of an isle's own isles
float gWind;     // the corkscrew, radians a unit
float gWide;     // half the way from isle to isle across the strait
float gHalf;     // half the ribbon's width
float gBend;
float gJump;
float gScroll;
vec3 gEye;
float gClear;    // the strait kept open round the eye
float gTime;
float gFly;      // 0 a sea .. 1 the ribbon
float gUnder;    // 0 evening .. 1 the deep
float gFlow;
float gBands;
float gThread;   // how thick the sky's lines are, in phases: thin where the pattern lies still
float gHue;
float gPale;
float gNeon;
float gPulse;
float gStorey;   // the last isles() read: how far up its isle, 0 .. 1
float gShore;    // how far in from its coast: rings on the flat tops
float gRank;     // which size of isle

vec3[5] gTint;

/** Mixes the five colours once a pixel. */
void tintSetup() {
    vec3[5] c = vec3[5](vec3(0.04, 0.62, 0.52), vec3(1.0, 0.30, 0.32), vec3(1.0, 0.66, 0.20), vec3(0.46, 0.18, 0.92), vec3(0.06, 0.55, 0.98));
    for (int i = min(int(uSpawn), 0); i < 5; i++) {
        vec3 own = mix(c[i], terraPal(0.2 * float(i)), 0.18);
        float l = dot(own, vec3(0.35, 0.5, 0.15));
        own = mix(own, mix(vec3(0.24, 0.30, 0.44), vec3(0.86, 0.74, 0.72), smoothstep(0.15, 0.85, l)), gPale);
        gTint[i] = max(mix(vec3(l), own, 1.0 + 0.7 * gNeon), 0.0) * (1.0 + 0.35 * gNeon);
    }
}

/** The loop of colour: jade, coral, gold, violet, sky. */
vec3 tint(float h) {
    float x = fract(h) * 5.0;
    int i = int(x);
    return mix(gTint[i], gTint[(i + 1) % 5], smoothstep(0.0, 1.0, x - float(i)));
}

mat2 rot(float a) {
    float c = cos(a);
    float s = sin(a);
    return mat2(c, s, -s, c);
}

/** Folds p into the sixth of the plane round the x axis. */
vec2 sixth(vec2 p) {
    p = abs(p);
    const vec2 n = vec2(-0.5, 0.8660254);
    return abs(p - 2.0 * max(dot(p, n), 0.0) * n);
}

/** The way from p to the coast of an isle about one unit across, below zero inside. Its corners stand at `angle`. */
float coast(vec2 p, float angle, float folds) {
    p = sixth(p);
    // Along one side of a hexagon, and out from it.
    vec2 u = vec2(p.y, p.x - 0.8660254);
    float half1 = 1.5707963 - 0.5 * angle;
    vec2 n = vec2(-sin(half1), cos(half1));
    float k = 1.0;
    for (int i = 0; i < 4; i++) {
        float on = min(folds - float(i), 1.0);
        if (on <= 0.0) break;
        // The last fold comes in by degrees: a corner of no angle is a straight side.
        if (on < 1.0) {
            n = normalize(mix(vec2(-1.0, 0.0), n, on));
        }
        u.x = abs(u.x);
        vec2 v = u - vec2(0.1666667, 0.0);
        v -= 2.0 * max(dot(v, n), 0.0) * n;
        u = (v - vec2(0.1666667, 0.0)) * 3.0;
        k *= 3.0;
    }
    return (u.y > 0.0 ? length(vec2(max(abs(u.x) - 0.5, 0.0), u.y)) : u.y) / k;
}

/** Turns p's place in the world to its place over the unwound sea. */
vec3 unwind(vec3 p) {
    p.xy = rot(-gWind * (p.z - gEye.z)) * p.xy;
    return p;
}

/** The nearest of the land at q, a place over the unwound sea. */
float isles(vec3 q) {
    vec4 stage = q.y > 0.0 ? gAbove : gBelow;
    float y = abs(q.y);
    float z = q.z + gScroll + (q.x > 0.0 ? 0.5 * IS_CELL : 0.0);
    float row = floor(z / IS_CELL);
    float side = abs(q.x);
    float file = floor(side / (2.0 * gWide));
    vec2 c = vec2(side - (2.0 * file + 1.0) * gWide, z - (row + 0.5) * IS_CELL);
    float edge = min(min(gWide - abs(c.x), 0.5 * IS_CELL - abs(c.y)), side) + 0.4;
    float r = terraHash3(vec3(mod(row, 32.0) + 3.0, file + (q.x > 0.0 ? 9.0 : 2.0), 5.0));
    c.x -= (r - 0.5) * 1.6;
    c += gBend * sin(c.yx * 1.1 + vec2(0.0, 1.3 * y) + 6.0 * r + 0.4 * gTime);
    c = rot(5.0 * r) * c;
    float size = gSize * (0.75 + 0.45 * r);
    float best = 1e3;
    for (int j = 0; j < 3; j++) {
        // The smallest isles are for near by.
        if (j == 2) {
            if (gCoarse > 0.9) break;
            size *= smoothstep(0.9, 0.6, gCoarse);
        }
        float tall = stage.x * size * (j == 0 ? 0.8 + 0.6 * fract(r * 7.0) : 0.85);
        // The ring of smaller ones grows from one side to the other, so no two neighbours are twins.
        float next = gSmall * (1.0 + 0.45 * dot(c, vec2(0.80, 0.60)) / (length(c) + 0.2));
        // From well outside the drum it stands in will do.
        float drum = max(length(c) - 1.24 * size * (1.0 + gJump), y - tall);
        if (drum > gLoose || drum > best) {
            best = min(best, drum);
            c = sixth(c) - vec2(1.62 * size, 0.0);
            size *= next;
            continue;
        }
        float h = min(y / tall, 1.0);
        // Storeys: the shore goes in by steps.
        float step1 = h - 0.85 * sin(TERRA_TAU * gStoreys * h) / (TERRA_TAU * gStoreys);
        float left = max(1.0 - step1, 0.01);
        float in1 = size * (pow(left, stage.y) * 0.94 + 0.04) * (1.0 + gJump * (1.0 - h));
        // Its slice at this height: smaller, wrung, and with a corner of its own.
        vec2 p = rot(stage.z * h) * c / in1;
        float d = coast(p, clamp(gAngle + stage.w * h, 0.0, 1.45), gFolds - float(j) - gCoarse) * in1;
        // That is the way across; where the land lies flat the way down is shorter.
        float lean = 0.94 * size / tall * stage.y * pow(left, stage.y - 1.0) * (1.0 - 0.85 * cos(TERRA_TAU * gStoreys * h));
        d *= inversesqrt(1.0 + lean * lean);
        float shore = d;
        d = max(d, y - tall);
        if (d < best) {
            best = d;
            gShore = shore;
            gStorey = h;
            gRank = float(j);
        }
        // Six smaller isles lie round every isle.
        c = sixth(c) - vec2(1.62 * size, 0.0);
        size *= next;
    }
    // The strait stays open, and the ribbon has edges.
    best = max(best, gClear - length(q.xy - gEye.xy));
    best = max(best, side - gHalf);
    return min(best, edge);
}

/** A field that flows by itself: noise read where noise has pushed it, pushed again. */
float flowing(vec2 p, float t) {
    vec2 q = p + 0.9 * vec2(terraNoise(p + vec2(40.0, 40.0 + 0.11 * t)), terraNoise(p.yx * 1.3 + vec2(80.0, 60.0 - 0.09 * t)));
    return terraNoise(q * 1.7 + 0.9 * terraNoise(q * 2.1 + 30.0) + vec2(50.0, 50.0 + 0.07 * t));
}

/** The tide line at phase ph: a thread `wide` across on the edge of a softer band; w is a pixel in phases. */
vec3 tide(float ph, float w, float wide) {
    float f = fract(ph);
    float id = floor(ph);
    float line = min(f, 1.0 - f);
    float fine = clamp(1.3 - 2.5 * w, 0.0, 1.0);
    float note = smoothstep(0.35, 1.0, sndChroma(mod(id, 12.0))) * gPulse;
    vec3 c = tint(gHue + 0.13 * id + 0.12 * f) * (0.10 + 0.55 * f * f);
    c += tint(gHue + 0.13 * id + 0.45) * (1.0 - smoothstep(0.4 * wide, wide + w, line)) * (0.75 + 1.3 * note);
    return c * fine + tint(gHue + 0.13 * ph) * 0.24 * (1.0 - fine);
}

/** The sky at h over the horizon (or under it): evening, the deep, or night, all in the one flowing pattern. */
vec3 heavens(vec3 rd) {
    float h = abs(rd.y);
    vec3 dusk = mix(vec3(1.0, 0.56, 0.30), vec3(0.92, 0.26, 0.40), smoothstep(0.0, 0.24, h));
    dusk = mix(dusk, vec3(0.26, 0.13, 0.52), smoothstep(0.16, 0.7, h));
    vec3 deep = mix(vec3(0.02, 0.44, 0.50), vec3(0.0, 0.07, 0.20), smoothstep(0.0, 0.6, h));
    vec3 night = mix(vec3(0.24, 0.05, 0.42), vec3(0.03, 0.01, 0.13), smoothstep(0.0, 0.55, h));
    vec3 c = mix(mix(dusk, deep, gUnder), night, gFly);
    float l = dot(c, vec3(0.35, 0.5, 0.15));
    c = mix(c, vec3(0.30, 0.35, 0.46) + 0.4 * l, 0.8 * gPale);
    float ph = 9.0 * gFlow + 2.2 * h - 0.12 * gTime;
    vec3 t = tide(ph, 0.02, gThread);
    c = mix(c, c * 0.45 + t * mix(0.75, 1.0, gFly), gBands * mix(0.62, 0.8, max(gUnder, gFly)));
    c += terraStars(vec3(rd.x, h, rd.z), 0.02) * gFly;
    // The sun, or the moon: a slice of an isle, low ahead, whole in its own mirror.
    vec2 s = vec2(rd.x, h - 0.15 - 0.10 * gFly) / max(rd.z, 0.2);
    float far = dot(s, s);
    if (rd.z > 0.2 && far < 0.35) {
        float r = 0.21 + 0.05 * gFly;
        float d = coast(rot(0.07 * gTime) * s / r, min(0.3 + 0.9 * gAngle, 1.12), 3.0) * r;
        vec3 disc = mix(vec3(1.0, 0.86, 0.50), vec3(1.0, 0.62, 0.86), gFly);
        disc = mix(disc, vec3(0.45, 1.0, 0.90), gUnder * (1.0 - gFly));
        // Inside, coast within coast.
        float d2 = coast(rot(-0.11 * gTime) * s / (0.52 * r), min(1.35 * gAngle, 1.2), 3.0) * r;
        float in1 = fract(-d * 11.0 + 15.0 * abs(d2) + 3.0 * atan(s.y, s.x) / TERRA_TAU - 0.35 * gTime);
        vec3 face = mix(disc, tint(gHue + 0.2 - 3.0 * d) * 0.35, 0.85 * smoothstep(0.45, 0.6, in1));
        c = mix(c, face, 1.0 - smoothstep(-0.003, 0.003, d));
        c += disc * exp(-16.0 * max(d, 0.0)) * 0.35 * step(0.0, d) * gTerraEmit;
    }
    return c;
}

void main() {
    vec2 uv = view();
    terraSetup();
    float t0 = terraTime();
    gTime = t0;
    gPulse = 2.0 * gTerraIn.emit;
    float energy = min(terraEnergy(), 1.6) * gPulse;
    float kick = clamp(SND_KICK_ENV * energy, 0.0, 1.4);
    float snare = clamp(SND_SNARE_ENV * energy, 0.0, 1.2);
    float hat = clamp(SND_HAT_ENV * energy, 0.0, 1.0);
    float mid = clamp(sndLevel(SND_MID_ATT) * energy, 0.0, 1.2);
    float high = clamp(sndShaped(SND_HIGH) * energy, 0.0, 1.2);
    float low = clamp(sndShaped(SND_LOW) * energy, 0.0, 1.2);
    float state = floor(SND_SECTION_STATE + 0.5);
    float inBars = SND_SECTION_BARS + SND_BAR_PHASE;
    float burst = state == 3.0 ? smoothstep(0.0, 1.1, inBars) : (state == 4.0 ? 1.0 - smoothstep(0.0, 2.5, inBars) : 0.0);
    // The way the song has come, in bars, each eased: it never starts over, so what travels on it never jumps.
    float way = SND_BAR_COUNT + smoothstep(0.0, 0.42, SND_BAR_PHASE);
    // A build climbs bar by bar as long as it lasts; the first signs of one count for a third.
    float climb = state == 2.0 ? SND_SECTION_BARS + smoothstep(0.0, 0.42, SND_BAR_PHASE) : 0.0;
    float build = (state == 2.0 ? 0.3 + 0.7 * (1.0 - exp2(-0.6 * climb)) : (state == 3.0 ? 0.91 * (1.0 - burst) : 0.3 * smoothstep(0.0, 0.8, gSong.build)));
    // By itself the sea winds up for a while in every 142 s.
    float alone = smoothstep(0.72, 0.97, sin(uTime * TERRA_TAU / 142.0 + 2.4)) * (1.0 - build);
    gFly = max(burst, alone);
    // Under the mirror by the end of a build's first bar.
    gUnder = smoothstep(0.32, 0.62, build) * (1.0 - gFly);

    float thorn = gTerraIn.width;
    float swap = clamp(smoothstep(0.35, 0.95, build) + 0.5 * gTerraIn.detail * (0.5 + 0.5 * sin(0.3 * t0)), 0.0, 1.0);
    float lift = exp2(3.4 * (gTerraIn.relief - 0.5)) * (1.0 + 0.22 * low);
    vec4 atoll = vec4(0.62 + 0.14 * sin(0.9 * way), 0.70, 0.35, -0.5);
    vec4 spire = vec4(1.9 + 0.4 * sin(1.1 * way + 1.0), 1.7 + 0.5 * sin(0.7 * way), 2.2 + 1.2 * sin(0.8 * way) + 0.8 * mid, 0.7);
    vec4 fan = vec4(0.85 + 0.25 * sin(1.3 * way), 0.85 + 0.30 * sin(way), 1.1 * sin(1.7 * way) + 0.6 * mid, -0.9 * sin(0.9 * way));
    gAbove = mix(mix(atoll, spire, swap), fan, gFly);
    gBelow = mix(mix(spire, vec4(1.5 + 0.35 * sin(1.3 * way), 1.05 + 0.3 * sin(way), 1.7 * sin(1.2 * way), 0.9), swap), fan * vec4(1.15, 1.8, -1.0, -1.0), gFly);
    gAbove.x *= lift;
    gBelow.x *= lift;
    gStoreys = 3.0 + 1.4 * sin(0.6 * way) + 1.5 * thorn;
    gAngle = clamp(0.10 + 1.5 * thorn + 0.28 * sin(0.85 * way + 0.5) * smoothstep(0.0, 0.3, thorn) + 0.25 * snare, 0.0, 1.4);
    gFolds = clamp(2.6 + 1.0 * (thorn - 0.5) + clamp(uFractal, 0.0, 1.0) + 0.3 * build - (uSteps < 80.0 ? 0.6 : 0.0), 1.0, 4.0);
    gSize = 2.35 * (1.0 + 0.05 * gFly + 0.12 * uFrontLayer);
    gSmall = 0.42 + 0.14 * clamp(uSpawn, 0.0, 1.0);
    gJump = 0.16 * kick;
    gBend = 0.05 + 0.35 * gTerraWarp;
    float coil = 2.0 * (gTerraIn.reach - 0.5);
    gWind = 0.13 * max(coil, 0.0) * sin(0.10 * t0 + 1.2) + 0.12 * gTerraTwist + gFly * (0.235 + 0.04 * sin(0.8 * way)) * (1.0 + 0.6 * coil) + 0.025 * sin(0.23 * t0) * (1.0 + coil);
    gWide = mix(5.6, 4.3, gFly);
    gHalf = mix(70.0, 7.5, smoothstep(0.0, 1.0, gFly));
    gScroll = mod(1.15 * t0, TERRA_PERIOD);
    gBands = clamp(2.0 * gTerraIn.level, 0.0, 1.25) * 0.8;
    gPale = 1.0 - smoothstep(0.0, 0.45, gTerraIn.tone);
    gNeon = smoothstep(0.5, 1.0, gTerraIn.tone);
    gHue = 0.4 * SND_SECTION_GLIDE + 0.004 * t0 + 0.06 * way;
    tintSetup();

    // The eye sails down the strait, dives under the mirror in a build and climbs high over the ribbon.
    float go = 0.56 * t0;
    float wide = min(uSceneView.x, 1.0);
    float over = 1.75 + 0.75 * sin(0.7 * go);
    float below = -1.4 - 2.0 * swap - 0.5 * sin(0.8 * go);
    vec3 ro = vec3(0.9 * sin(0.55 * go) + 0.3 * uCamPos.x, mix(mix(over, below, gUnder), 7.6 + 1.0 * sin(0.6 * go), gFly), 0.0);
    // Never on the mirror itself.
    float yaw = 0.30 * sin(0.45 * go + 1.0);
    float pitch = mix(mix(-0.10, 0.02 + 0.34 * swap, gUnder), -0.36, gFly) + 0.05 * sin(0.6 * go);
    vec3 fw = normalize(vec3(sin(yaw), pitch, cos(yaw)));
    vec3 rt = normalize(cross(vec3(0.0, 1.0, 0.0), fw));
    float bank = 0.12 * sin(0.62 * go) + gFly * 0.5 * sin(0.5 * go + 0.4) + 0.2 * gUnder * sin(0.8 * go);
    vec3 rise = cross(fw, rt);
    rt = cos(bank) * rt + sin(bank) * rise;
    rise = cross(fw, rt);
    vec3 rd = normalize(mat3(rt, rise, fw) * camRayDir(uv));
    gEye = ro;
    gClear = 1.0 - 0.45 * clamp(uFrontLayer, 0.0, 1.0);
    growSetup(ro, 3.0, false);
    vec3 look = rd;
    float px = 2.0 / (uResolution.y * uCamFocal);
    gFlow = flowing(vec2(rd.x, abs(rd.y)) * 1.5 + 60.0, t0);
    gThread = clamp(9.0 * fwidth(gFlow) * uResolution.y / 160.0, 0.004, 0.08);

    // The mirror has the same sky.
    vec3 sky = heavens(rd);

    // One walk, straight on through the mirror.
    float safe = mix(0.85, 0.62, max(gFly, clamp(abs(gWind) * 6.0, 0.0, 1.0)));
    vec3 o = ro;
    float past = 0.0;
    float t = 0.15;
    float tPrev = 0.0;
    vec3 q = unwind(ro);
    float yPrev = q.y;
    bool hit = false;
    vec3 sheet = vec3(0.0);
    float veil = 0.0;
    float first = 1e4;
    float last = 1.0;
    for (int i = 0; i < IS_STEPS; i++) {
        if (float(i) >= uSteps || past + t > IS_FAR) break;
        q = unwind(o + rd * t);
        if (q.y * yPrev < 0.0 && veil < 0.5) {
            // Through the mirror: its tide lines are laid down here, and the ray goes on, bent by the ripples.
            float s = mix(tPrev, t, yPrev / (yPrev - q.y));
            vec3 w = o + rd * s;
            q = unwind(w);
            float side = abs(q.x);
            if (side < gHalf) {
                float dist = past + s;
                q.y = 0.001 * sign(yPrev);
                float away = max(isles(q), 0.0);
                float steep = max(abs(rd.y), 0.03);
                vec2 at = vec2(q.x, q.z + gScroll);
                float swell = terraNoise(vec2(at.x * 1.1 + 40.0, at.y + 0.5 * t0));
                float ph = 2.6 * log2(away + 0.12) - 0.55 * t0 + (2.2 + 1.6 * high) * swell + 9.0 * gFlow * smoothstep(3.0, 20.0, dist);
                vec3 c = tide(ph, 5.0 * px * dist / (steep * (away + 0.25)), 0.07);
                float ring = terraShock(abs(q.z), clamp(SND_KICK_ENV, 0.0, 1.0), 16.0, 1.8);
                c += tint(gHue + 0.3) * max(ring, 0.0) * 0.7 * gPulse;
                float crest = terraNoise(at * vec2(9.0, 6.0) + vec2(40.0 + t0, 20.0));
                c += vec3(1.0, 0.95, 0.85) * smoothstep(0.80, 0.95, crest) * (0.10 + 1.2 * hat + 0.5 * high) * exp(-0.12 * dist);
                // Foam where the land comes through.
                c += vec3(1.0, 0.92, 0.85) * exp(-14.0 * away) * 0.5;
                vec3 body = mix(mix(vec3(0.22, 0.08, 0.22), vec3(0.0, 0.10, 0.17), gUnder), vec3(0.06, 0.02, 0.16), gFly);
                veil = clamp(0.30 + 0.42 * gBands * (1.0 - 0.6 * exp(-0.8 * away)) + 0.30 * gFly, 0.0, 0.86);
                veil *= mix(1.0, smoothstep(gHalf, gHalf - 0.25, side), step(gHalf, 60.0));
                c += tint(gHue + 0.1) * smoothstep(0.35, 0.0, gHalf - side) * 2.2 * gFly;
                c = mix(body, c, 0.85);
                sheet = mix(c, sky, 1.0 - exp(-max(dist - 7.0, 0.0) * 0.07)) * veil;
                first = dist;
                veil = max(veil, 0.51);
                vec2 g = vec2(swell - 0.5, crest - 0.5) * vec2(0.10, 0.07) + 0.05 * ring;
                o = w;
                past += s;
                rd = normalize(rd + vec3(g.x, 0.0, g.y) * min(1.0, 4.0 * steep));
                t = 0.02 / steep;
                tPrev = 0.0;
                last = max(away, 0.001);
                q = unwind(o + rd * t);
            }
        }
        gCoarse = 0.06 * (past + t);
        gLoose = 0.10 + 2.2 * px * (past + t);
        float d = isles(q);
        if (d < (1.8 * px + 0.0004) * (past + t)) {
            hit = true;
            // Stepped inside: back to where the way crossed the skin.
            if (d < 0.0) t = mix(tPrev, t, last / max(last - d, 1e-4));
            break;
        }
        yPrev = q.y;
        tPrev = t;
        last = d;
        t += max(d * safe * (1.0 + 0.02 * t), 0.006 * (past + t));
    }
    float at = past + t;
    vec3 col;
    // Out of steps among the land is land.
    if (!hit && at < IS_FAR && last < 0.12) hit = true;
    if (!hit) {
        col = sky;
    } else {
        float storey = gStorey;
        float rank = gRank;
        float rings = 7.0 * min(gShore, 0.0);
        vec3 p = o + rd * t;
        float e = 0.002 + 0.0012 * at;
        vec3 n = vec3(0.0);
        for (int i = min(int(uSpawn), 0); i < 4; i++) {
            vec3 k = 0.5773 * (2.0 * vec3((((i + 3) >> 1) & 1), ((i >> 1) & 1), (i & 1)) - 1.0);
            n += k * isles(unwind(p + e * k));
        }
        n = normalize(n + 1e-5);
        // Dark under each step, light on its lip.
        float nook = 0.66 + 0.34 * sin(TERRA_TAU * gStoreys * storey + 0.6) * exp(-0.06 * at);
        // The strata: the tide lines go on up the land, a band of sound to a storey.
        float ph = storey * gStoreys * 1.5 + 0.8 * rank - 0.55 * t0 + 5.0 * gFlow + 0.6 * n.x + rings;
        vec3 strata = tide(ph, 14.0 * px * at / gSize, 0.07);
        float band = sndSpectrum(clamp(0.05 + 0.85 * storey, 0.0, 0.95)) * gPulse;
        vec3 alb = tint(gHue + 0.22 * rank + 0.55 * storey + 0.25 * n.y);
        vec3 key = normalize(vec3(-0.5, 0.65, -0.45));
        // Below the mirror the light comes up from below it.
        if (q.y < 0.0) key.y = -key.y;
        float dif = max(dot(n, key), 0.0);
        float back = max(dot(n, vec3(0.1, 0.25, 0.96)), 0.0);
        float rim = pow(1.0 - max(dot(n, -rd), 0.0), 3.0);
        vec3 lit = mix(mix(vec3(1.25, 0.92, 0.66), vec3(0.55, 1.15, 1.10), gUnder), vec3(1.0, 0.75, 1.25), gFly);
        vec3 fill = mix(mix(vec3(0.42, 0.20, 0.36), vec3(0.05, 0.28, 0.36), gUnder), vec3(0.22, 0.10, 0.42), gFly);
        col = alb * (lit * dif * 1.05 + fill + 0.5 * back * lit) * nook;
        col = mix(col, col * 0.35 + strata * (0.45 + 0.75 * nook), 0.70 * gBands);
        col += alb * band * 0.55 * nook;
        col += mix(tint(gHue + 0.62), lit, 0.35) * rim * 0.75 * nook;
        col += tint(gHue + 0.3) * max(terraShock(abs(p.z), clamp(SND_KICK_ENV, 0.0, 1.0), 16.0, 1.8), 0.0) * 0.6 * gPulse;
        // Far isles go over into the sky's own pattern.
        col = mix(col, sky, 1.0 - exp(-max(at - 5.0, 0.0) * 0.055 * (1.0 - 0.6 * uBackLayer) / gTerraReach));
    }
    if (first < 1e3) col = col * (1.0 - veil) + sheet;
    if (gUnder > 0.0) {
        // Shafts of light leaning down through the deep.
        float ray = uv.x * 1.6 + 0.5 * uv.y;
        float shaft = pow(0.5 + 0.5 * sin(ray * 5.0 + 0.5 * t0 + 1.6 * sin(ray * 2.3 - 0.3 * t0)), 3.0);
        col += vec3(0.10, 0.55, 0.52) * shaft * 0.26 * smoothstep(-0.9, 1.0, uv.y) * gUnder;
    }

    // Life: bubbles of glass that swell, drift and fold.
    if (uLife > 0.0) {
        for (int b = 0; b < 3; b++) {
            if (!growBorn(b)) continue;
            vec3 c = ro + rt * uBirths[2 * b].x + rise * uBirths[2 * b].y + fw * 2.6;
            float s = terraSphere(ro, look, c, 0.7 * growBirthScale(uBirths[2 * b], uBirths[2 * b + 1]));
            if (s <= 0.0 || s > at) continue;
            vec3 n = normalize(ro + look * s - c);
            float rim = pow(1.0 - max(dot(n, -look), 0.0), 2.5);
            col = mix(col, tint(gHue + 1.5 * rim + 0.4 * n.y), 0.12 + 0.75 * rim);
        }
    }
    float dust = terraMotes(uv, t0, vec2(0.05 + 0.2 * SND_STEREO_PAN, 0.03 + 0.25 * gUnder), 0.18);
    col += mix(vec3(1.0, 0.8, 0.5), vec3(0.7, 0.9, 1.0), max(gFly, gUnder)) * dust * (0.12 + 0.35 * hat);
    col *= 0.94 + 0.12 * SND_LEVEL;
    col = max(mix(vec3(dot(col, vec3(0.3, 0.55, 0.15))), col, 1.12 + 0.35 * gNeon - 0.35 * gPale), 0.0);
    // Energy is for the reactions: grade() lifts the light with it, and most of that is taken back.
    col /= 1.0 + 0.85 * max(uIntensity - 1.0, 0.0);
    fragColor = vec4(grade(col), 1.0);
}

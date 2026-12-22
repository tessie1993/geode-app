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

// Terrain Dunes: the desert that is somebody. A sea of sand drawn in op-art stripes, and what the sand is
// shaped by changes:
//
//   the wind      long sinuous dunes, their stripes sliding over the crests
//   the sound     sand on a ringing plate: the dunes comb themselves into Chladni figures, a new pair of modes
//                 every two bars, one figure melting into the next, finer and finer as a build climbs
//   the sleeper   in the drop the eye climbs and looks down, and the desert under it is a face: closed eyes,
//                 a mouth that sings, and hair of dunes streaming out to the horizon
//
// THE FLOWER. Over the desert, in the middle of the ringed sun, hangs a jewelled thing that is never the same twice:
// a Mandelbulb whose power slides, so buds split, sink back and come out elsewhere. When the sleeper surfaces it
// comes down and sets itself in the brow. The sand itself is engraved: a filigree of circles inside circles
// (space mirrored and turned inside out, five times over) crawls in it, and is the sleeper's tattoo.
//
// Two striped serpents sew themselves through the sand on either side, rising as a build does.
//
// HOW. One heightfield (terraMap). The Chladni figure is the classic plate formula cos(nx)cos(my) -
// cos(mx)cos(ny); two figures are mixed BEFORE the nodal lines are cut from them, so the lines slide,
// break and rejoin instead of crossfading. The face is a sum of soft bumps and hollows standing still ahead of the
// eye while the sand runs through it. The stripes are a phase, not a texture: distance along the wind plus height, so
// every line bends over whatever lies beneath it and alone would be enough to draw it.
//
// ---- audio ------------------------------------------------------------------
//
//   kick      a ring of raised sand runs out from under the eye, out of the mouth in the drop; the serpents arch
//   snare     the stripes trade places: ink for light, sliding over by half a cycle
//   hats      mica glints on the lit sides and grains hopping off the crests
//   bass      swells the dunes
//   mid       opens the mouth: the sleeper sings the melody
//   spectrum  the hair: each lock stands as high as its own band
//   build     the wind dunes ring into figures, with more nodes the higher it climbs; the serpents surface
//   drop      the face
//   section   which figures, and where on the colour loop the stripes start
//
// With no drop marked the face still surfaces by itself for a while, every couple of minutes.
//
// ---- style knobs ------------------------------------------------------------
//
//   0 Drumming      how hard the music shakes the sand
//   1 Filigree      bare stripes .. sand engraved with lace inside lace
//   2 Drift         ruler-straight stripes .. stripes that wander like smoke
//   3 Dye           one natural sand colour .. every dye at once
//   4 Dune height   a floor of sand .. towering dunes and a bolder face
//   5 Horizon       down in the haze .. high over a small round planet
//
// Speed runs the clock. Complexity (uMorph) rings the plate at any time. Chaos (uWarp, uTurbulence, uTwist) braids the
// ground (terraChaos) and the flower. Energy scales the reactions. Fractal deepens the filigree and grows small
// dunes on the great ones, Spawn raises a second range, Life swells the land, the layers open it.

#define DN_MAX_STEPS 72
#define DN_FAR 44.0
/** The plate's side: divides lib_terra's z tile, so the figures tile. */
#define DN_PLATE 16.0
/** The face's half-height, world units. */
#define DN_FACE 3.1

float gOct;
float gSwell;
float gCreep;
float gPlate;    // 0 wind dunes .. 1 Chladni figure
vec4 gModes;     // the two figures' modes (n, m) and (n, m)
float gModeMix;
float gFace;     // 0 .. 1 the sleeper is there
vec2 gFaceAt;
float gMouth;
vec3 gKick;      // the ring's middle and its envelope
float gStepK;
float gTime;
float gHair;
float gRise;     // how far the serpents are out of the sand
float gDrum;
float gLace;     // how deep the filigree is cut
float gWind;     // how far the stripes wander
float gDull;     // 1 natural sand
float gWild;     // 1 every dye at once
float gTall;
float gCurl;     // the planet's curve
vec3 gBud;       // the flower's middle
float gBudR;
float gPower;
float gTrap;

/** A soft bump: 1 at (0, 0), falling over s. */
float bump(vec2 d, vec2 s) {
    d /= s;
    return exp(-dot(d, d));
}

/** Where a plate rung in modes (n, m) stands still: 0 along the nodal lines. */
float chladni(vec2 a, vec2 nm) {
    vec2 u = cos(a * nm.x);
    vec2 v = cos(a * nm.y);
    return u.x * v.y - v.x * u.y;
}

/** The sleeper's relief at p (right, up; the head's half-height 1). */
float sleeper(vec2 p) {
    float x = abs(p.x);
    float y = p.y;
    float w = 0.76 - 0.20 * smoothstep(0.15, -0.95, y);
    float r2 = x * x / (w * w) + y * y;
    if (r2 >= 1.0) return 0.0;
    float k = 1.0 - r2;
    float h = 0.55 * sqrt(k) * smoothstep(0.0, 0.35, k);
    float in1 = smoothstep(0.0, 0.3, k);
    float s = 0.0;
    vec2 e = vec2(x - 0.29, y - 0.13);
    s -= 0.17 * bump(e - vec2(-0.02, 0.05), vec2(0.17, 0.11));
    s += 0.115 * bump(e, vec2(0.135, 0.078));
    float lash = e.y + 0.045 - 1.7 * e.x * e.x;
    s -= 0.045 * bump(vec2(lash, e.x), vec2(0.014, 0.13));
    s += 0.075 * bump(vec2(x - 0.28, y - 0.33 + 0.9 * (x - 0.24) * (x - 0.24)), vec2(0.19, 0.045));
    float along = clamp((0.34 - y) / 0.46, 0.0, 1.0);
    s += (0.05 + 0.19 * along * along) * bump(vec2(x, 0.0), vec2(0.055 + 0.045 * along, 1.0)) * smoothstep(-0.23, -0.13, y) * (1.0 - smoothstep(0.30, 0.55, y));
    s += 0.075 * bump(vec2(x - 0.095, y + 0.135), vec2(0.045, 0.05));
    float o = gMouth;
    s += 0.09 * bump(vec2(x - 0.055, y + 0.365 - 0.03 * o), vec2(0.13, 0.036));
    s += 0.11 * bump(vec2(x, y + 0.465 + 0.10 * o), vec2(0.15, 0.045));
    s -= (0.06 + 0.20 * o) * bump(vec2(x, y + 0.408 + 0.035 * o), vec2(0.17, 0.014 + 0.05 * o));
    s += 0.10 * bump(vec2(x, y + 0.72 + 0.05 * o), vec2(0.17, 0.10));
    s += 0.07 * bump(vec2(x - 0.42, y + 0.10), vec2(0.17, 0.18));
    return h + s * in1;
}

/** The hair at p: x how far across its lock (a phase, whole at each parting), y the radius in heads. */
vec2 lock(vec2 p) {
    float r = length(p * vec2(1.22, 1.0));
    float a = atan(abs(p.x), p.y);
    float wave = 0.30 * sin(3.4 * r - 1.1 * gTime) * smoothstep(0.9, 2.2, r) + 0.12 * sin(7.0 * r + 5.0 * a - 1.7 * gTime);
    return vec2((a + (0.4 + 1.6 * gWind) * wave * smoothstep(0.0, 0.5, a) * smoothstep(0.0, 0.4, 3.14159 - a)) * 14.0 / 3.14159, r);
}

float terraMap(vec2 xz) {
    vec2 w = terraChaos(terraWrap(xz));
    float h = 0.0;
    if (gFace < 0.999) {
        float f = terraFbm(w, gOct);
        if (gPlate < 0.999) {
            // One asymmetric wave: a long back up the wind, a short slip face down.
            float u = fract(dot(w, vec2(0.05, 0.109375)) + 0.55 * f - gCreep);
            float c = u < 0.76 ? smoothstep(0.0, 0.76, u) : 1.0 - smoothstep(0.76, 1.0, u);
            h = 1.05 * c * (0.55 + 0.45 * f) + 0.25 * f;
        }
        if (gPlate > 0.001) {
            vec2 a = w * (TERRA_TAU / DN_PLATE);
            float c = mix(chladni(a, gModes.xy), chladni(a, gModes.zw), gModeMix);
            float ridge = 1.0 / (1.0 + 9.0 * c * c);
            h = mix(h, 0.95 * ridge + 0.10 * f, gPlate);
        }
        // The far desert lies down, so its crests do not crawl on the horizon.
        vec2 away = xz - uCamPos.xz;
        h *= gSwell / (1.0 + 0.0022 * dot(away, away));
    }
    if (gFace > 0.001) {
        vec2 p = (xz - gFaceAt) / DN_FACE;
        float r = length(p * vec2(1.22, 1.0));
        float up = r < 1.25 ? sleeper(p) : 0.0;
        if (r > 0.88) {
            vec2 l = lock(p);
            float id = floor(l.x);
            float at = l.x - id;
            float tall = 0.09 + 0.26 * gHair * sndSpectrum(0.04 + 0.055 * id);
            float strand = tall * sqrt(max(4.0 * at * (1.0 - at), 0.0)) * smoothstep(0.88, 1.15, l.y);
            // Each lock is of locks, and those of locks, coming apart as they run out.
            float at2 = fract(at * 3.0);
            float at3 = fract(at * 9.0);
            strand += tall * (0.32 * smoothstep(1.1, 1.7, l.y) * sqrt(max(4.0 * at2 * (1.0 - at2), 0.0)) + 0.06 * smoothstep(1.5, 2.2, l.y) * sqrt(max(4.0 * at3 * (1.0 - at3), 0.0)));
            strand += 0.10 * (1.0 - smoothstep(1.0, 1.6, l.y)) * smoothstep(0.9, 1.05, l.y);
            up = max(up, 0.42 * strand);
        }
        h = mix(h, DN_FACE * up * (0.5 + 0.5 * gTall), gFace);
    }
    return h;
}

//#include lib_terra_field

float ring(vec2 xz) {
    return terraShock(length(xz - gKick.xy), gKick.z, 11.0, 1.5);
}

/** The ground with the kick's ring on it. */
float dunes(vec2 xz) {
    vec2 away = xz - uCamPos.xz;
    return terraField(xz) + 0.26 * ring(xz) - gCurl * dot(away, away);
}

/** The flower: a power map of space, z to z^n + c by angles about its own upright axis. Its trap goes to gTrap. */
float flower(vec3 p) {
    p = (p - gBud) / gBudR;
    float a = 0.17 * gTime;
    p.xz = mat2(cos(a), sin(a), -sin(a), cos(a)) * p.xz;
    vec3 z = p;
    float grow = 1.0;
    float r = length(z);
    float trap = 4.0;
    for (int i = 0; i < 4; i++) {
        if (r > 1.6) break;
        float up = acos(clamp(z.y / max(r, 1e-4), -1.0, 1.0)) * gPower + 0.23 * gTime;
        float round1 = atan(z.x, z.z) * gPower;
        float k = pow(r, gPower - 1.0);
        grow = k * gPower * grow + 1.0;
        z = k * r * vec3(sin(up) * sin(round1), cos(up), sin(up) * cos(round1)) + p;
        r = length(z);
        trap = min(trap, r);
    }
    gTrap = trap;
    return 0.5 * log(max(r, 1e-3)) * r / grow * gBudR;
}

/** The engraving at p: x how near a cut line, y which circle of circles. Mirrored, turned inside out, moved, again. */
vec2 filigree(vec2 p, vec2 c) {
    float line = 9.0;
    float trap = 9.0;
    float k = 1.0;
    int n = uFractal > 0.3 ? 7 : 5;
    for (int i = min(int(uSpawn), 0); i < n; i++) {
        float d = clamp(dot(p, p), 0.12, 3.0);
        p = abs(p) / d - c;
        k /= d;
        line = min(line, abs(length(p) - 0.55) * (1.0 + 0.25 * float(i)));
        trap = min(trap, dot(p, p));
    }
    return vec2(exp(-7.0 * line), trap);
}

/** The serpents: an endless body looping through the sand on each side. x the distance, y the place along the body. */
vec2 serpents(vec3 p) {
    float side = p.x < uCamPos.x ? -1.0 : 1.0;
    float z = mod(p.z, TERRA_PERIOD) + side * 1.0;
    float x = p.x - uCamPos.x - side * (3.3 + 0.6 * sin(z * TERRA_TAU / 32.0 + 0.4 * gTime));
    float run = z + 0.9 * gTime * side;
    vec2 off = p.xz - uCamPos.xz;
    float y = p.y - gRise + gCurl * dot(off, off);
    // Well clear of the body the box it lies in is near enough.
    float clear = max(abs(x) - 0.45, abs(y) - 1.7);
    if (clear > 0.3) return vec2(clear, 0.0);
    float c = (fract(run / 4.0) - 0.5) * 4.0;
    float a = atan(y, c);
    float rr = length(vec2(c, y));
    float thick = 0.34 + 0.05 * sin(6.0 * a + 2.0 * gTime);
    return vec2(length(vec2(rr - 1.25, x)) - thick, a);
}

vec3[6] gDye;

/** Mixes the six dyes once a pixel. */
void dyeSetup() {
    vec3[6] c = vec3[6](vec3(0.07, 0.03, 0.20), vec3(0.95, 0.27, 0.17), vec3(0.08, 0.04, 0.24), vec3(1.0, 0.66, 0.30), vec3(0.02, 0.50, 0.52), vec3(1.0, 0.88, 0.70));
    for (int i = min(int(uSpawn), 0); i < 6; i++) {
        float k = float(i);
        vec3 own = c[i];
        own = mix(own, terraPal(k / 6.0) * (0.25 + dot(own, vec3(0.5))), 0.28);
        float l = dot(own, vec3(0.35, 0.5, 0.15));
        own = mix(own, mix(vec3(0.30, 0.15, 0.09), vec3(1.0, 0.80, 0.56), smoothstep(0.05, 0.8, l)), gDull);
        vec3 acid = 0.56 + 0.44 * cos(TERRA_TAU * (vec3(0.02, 0.42, 0.68) + 0.19 * k + 0.02 * gTime));
        gDye[i] = mix(own, acid * (0.22 + 0.85 * smoothstep(0.0, 0.6, l)), gWild);
    }
}

/** The stripes' loop: ink, coral, apricot, cream, teal, rose; leaning on the user's palette. */
vec3 dye(float i) {
    return gDye[int(mod(i, 6.0))];
}

/** Bands of the loop at phase ph, each edge w wide, all melting to their mean as w nears a band's width. */
vec3 bands(float ph, float w) {
    float line = abs(fract(ph) - 0.5);
    float i = floor(ph);
    float f = ph - i;
    w = clamp(w, 0.001, 1.0);
    vec3 a = dye(i);
    vec3 c = mix(a, dye(i + 1.0), smoothstep(1.0 - w, 1.0 + w, f));
    c = mix(dye(i - 1.0), c, smoothstep(-w, w, f));
    // A hairline down the middle of each band, in the colour after next, while a pixel can hold it.
    float thin = max(1.0 - 9.0 * w, 0.0);
    c = mix(c, dye(i + 3.0), 0.75 * thin * (1.0 - smoothstep(0.045, 0.045 + w + 0.01, line)));
    return mix(c, vec3(0.50, 0.33, 0.31), smoothstep(0.45, 1.0, w));
}

void main() {
    vec2 uv = view();
    terraSetup();
    float t0 = terraTime();
    gTime = t0;
    gDrum = 2.0 * gTerraIn.emit;
    float energy = min(terraEnergy(), 1.6) * gDrum;
    float kick = clamp(SND_KICK_ENV * energy, 0.0, 1.5);
    float hat = clamp(SND_HAT_ENV * energy, 0.0, 1.0);
    float state = floor(SND_SECTION_STATE + 0.5);
    float inBars = SND_SECTION_BARS + SND_BAR_PHASE;
    // The way the song has come, in bars, each eased: it never starts over, so what travels on it never jumps.
    float way = SND_BAR_COUNT + smoothstep(0.0, 1.0, SND_BAR_PHASE);
    // A build climbs bar by bar as long as it lasts; the first signs of one count for a third.
    float climb = state == 2.0 ? SND_SECTION_BARS + smoothstep(0.0, 1.0, SND_BAR_PHASE) : 0.0;

    // By itself the sleeper surfaces for a while in every 142 s; a drop wakes it at once.
    float alone = smoothstep(0.90, 0.99, cos(TERRA_TAU * (uTime / 142.0 - 0.72)));
    float woke = state == 3.0 ? smoothstep(0.0, 0.9, inBars) : (state == 4.0 ? 1.0 - smoothstep(0.0, 2.0, inBars) : 0.0);
    float build = (state == 2.0 ? 0.3 + 0.7 * (1.0 - exp2(-0.6 * climb)) : (state == 3.0 ? 0.91 * (1.0 - woke) : 0.3 * smoothstep(0.0, 0.8, gSong.build)));
    gFace = max(alone * (1.0 - build), woke);
    gPlate = clamp(smoothstep(0.12, 0.6, build) + smoothstep(0.55, 0.95, sin(t0 * 0.09)) + gTerraIn.detail, 0.0, 1.0);

    float turn = 0.75 * way + 0.02 * t0;
    float i0 = floor(turn);
    gModeMix = smoothstep(0.35, 1.0, turn - i0);
    float more = floor(4.0 * gSong.sectionSeed);
    vec2[8] modes = vec2[8](vec2(1.0, 3.0), vec2(2.0, 3.0), vec2(1.0, 4.0), vec2(3.0, 4.0), vec2(2.0, 5.0), vec2(1.0, 5.0), vec2(3.0, 5.0), vec2(2.0, 4.0));
    gModes = vec4(modes[int(mod(i0 + more, 8.0))], modes[int(mod(i0 + 1.0 + more, 8.0))]);

    gOct = terraOctaves(2.0);
    gSwell = 1.0 + 0.18 * clamp(sndShaped(SND_LOW), 0.0, 1.2) * energy;
    gCreep = t0 * 0.02;
    gHair = energy;
    gMouth = gFace * clamp(0.12 + 0.75 * sndLevel(SND_MID_ATT) * energy - 0.15, 0.0, 1.0);
    gRise = mix(-1.75, -0.12, max(smoothstep(0.1, 0.85, build), 0.45 + 0.45 * sin(t0 * 0.23))) - 2.4 * gFace + 0.22 * kick;
    gLace = clamp(2.4 * gTerraIn.width * gTerraIn.width + 0.3 * clamp(uFractal, 0.0, 1.0), 0.0, 1.8);
    gWind = 2.2 * gTerraIn.level * gTerraIn.level * gTerraIn.level;
    gDull = 1.0 - smoothstep(0.0, 0.45, gTerraIn.tone);
    gWild = smoothstep(0.55, 1.0, gTerraIn.tone);
    dyeSetup();
    gTall = exp2(3.0 * (gTerraIn.relief - 0.5));
    gSwell *= gTall;
    gStepK = mix(mix(0.50, 0.33, gPlate) / max(gTall, 1.0), 0.56, gFace);
    float space = 2.0 * (gTerraIn.reach - 0.5);
    gKick.z = kick;

    // The eye flies low, and climbs to look straight down on the sleeper.
    vec3 ro;
    vec3 rd;
    terraFly(uv, 2.5 + 1.5 * max(gTall - 1.0, 0.0) + (space > 0.0 ? 3.0 : 0.5) * space, 0.2, ro, rd);
    float wide = min(uSceneView.x, 1.0);
    float up = smoothstep(0.0, 1.0, gFace);
    float dist = DN_FACE * uCamFocal * max(1.42, 0.98 / wide) * (1.0 + 0.15 * sin(0.9 * way)) * (1.0 - 0.12 * uCamDolly);
    // Halfway up already while the plate rings, to see the figures whole.
    float lift = max(gPlate * (0.35 + 0.95 * build), 0.35 * (0.5 - 0.5 * cos(0.9 * way))) * (1.0 - up);
    float pitch = up * (1.12 + 0.13 * sin(0.8 * way)) + 0.42 * lift;
    float roll = up * 0.55 * sin(0.55 * way + 0.6) + (1.0 - up) * 0.16 * sin(0.8 * way);
    if (pitch > 0.0) {
        // Turned about the rig's own right hand, so its look and shake stay on.
        vec3 r = uCamBasis[0];
        float c = cos(pitch);
        float s = sin(pitch);
        rd = rd * c + cross(r, rd) * s + r * dot(r, rd) * (1.0 - c);
        c = cos(roll);
        s = sin(roll);
        vec2 q = rd.xz;
        rd.xz = mat2(c, s, -s, c) * q;
        ro.y = mix(ro.y + 3.2 * lift, dist * sin(1.12) + 0.8, up);
    }
    gFaceAt = ro.xz + vec2(0.0, mix(9.0, dist * cos(1.12), up));
    gKick.xy = mix(ro.xz + vec2(3.0 * (terraRand(floor(SND_KICK_RANDOM * 97.0), 2.0) - 0.5), 7.0), gFaceAt - vec2(0.0, 0.42 * DN_FACE), up);
    growEye(ro);
    gCurl = 0.0065 * max(space, 0.0) * (1.0 - up);
    float hMax = max(1.35 * gSwell, gFace * DN_FACE * 0.86 * (0.5 + 0.5 * gTall)) + 0.3 * kick;
    vec3 sunAt = normalize(vec3(0.055, 0.17, 1.0));
    float opened = 2.2 * build + 0.35 * kick;
    gPower = 5.0 + 2.2 * sin(t0 * 0.11 + 0.5 * way) + 1.2 * sndLevel(SND_MID_ATT) * energy + 0.8 * gTerraWarp + opened;
    gBud = mix(ro + vec3(0.5, 1.45 - 3.6 * lift, 9.0 - 1.5 * sin(0.9 * way)) + vec3(0.0, 0.25 * sin(t0 * 0.5), 0.0), vec3(gFaceAt.x, DN_FACE * 0.60 * (0.5 + 0.5 * gTall), gFaceAt.y + 0.52 * DN_FACE), up);
    gBudR = mix(1.25 + 0.16 * opened, 0.42 + 0.06 * kick, up);

    vec3 sun = normalize(mix(vec3(-0.62, 0.42, 0.55), vec3(-0.75, 0.62, 0.45), up));
    vec3 sunCol = vec3(1.0, 0.90, 0.74);
    vec3 horizon = mix(vec3(1.0, 0.52, 0.36), terraPal(0.08), 0.22);
    vec3 zenith = mix(vec3(0.02, 0.36, 0.46), terraPal(0.55) * 0.5, 0.22);

    float far = max(DN_FAR, 1.6 * dist * up);
    float hitT = -1.0;
    float body = 0.0;
    // The serpents reach over the land; the slab is raised to them while they are out.
    float top = max(hMax, gRise + 1.7);
    vec2 span = terraSlab(ro, rd, top, far);
    if (span.x >= 0.0) {
        float t = span.x;
        float tPrev = t;
        float dyPrev = 1.0;
        for (int i = 0; i < DN_MAX_STEPS; i++) {
            if (float(i) >= uSteps) break;
            if (t > span.y) break;
            vec3 p = ro + rd * t;
            float dy = p.y - dunes(p.xz);
            if (dy < terraEps(t)) {
                hitT = terraRefine(tPrev, dyPrev, t, dy);
                break;
            }
            float go = terraStep(dy, t, gStepK);
            if (gRise > -1.6 && t < 24.0) {
                float s = serpents(p).x;
                if (s < 0.002 * t + 0.002) {
                    hitT = t;
                    body = 1.0;
                    break;
                }
                go = min(go, max(0.8 * s, 0.01));
            }
            tPrev = t;
            dyPrev = dy;
            t += go;
        }
        if (hitT < 0.0 && t <= span.y) hitT = t;
    }

    // The sky: a sun of rings, each a stripe of the desert, widening with the beat.
    float high = clamp(rd.y, 0.0, 1.0);
    vec3 col = mix(horizon, zenith, smoothstep(0.0, 0.55, high));
    float off = acos(clamp(dot(rd, sunAt), -1.0, 1.0));
    float px = 2.0 / (uResolution.y * uCamFocal);
    float rings = off * 13.0 - 0.35 * t0;
    vec3 halo = bands(rings, 13.0 * px * 1.5);
    col = mix(col, halo * 1.05, (1.0 - smoothstep(0.42, 0.46, off)) * 0.85);
    col = mix(col, vec3(1.0, 0.93, 0.78), 1.0 - smoothstep(0.115, 0.118, off * (1.0 - 0.12 * kick)));

    // The flower has a ball of its own to be looked for in, after the land.
    vec3 oc = ro - gBud;
    float ob = dot(oc, rd);
    float od = ob * ob - dot(oc, oc) + 1.56 * gBudR * gBudR;
    float budT = -1.0;
    float haze = 0.0;
    if (od > 0.0 && ob < 0.0) {
        float t = -ob - sqrt(od);
        float end = min(-ob + sqrt(od), hitT > 0.0 ? hitT : 1e4);
        for (int i = min(int(uSpawn), 0); i < 22; i++) {
            if (t > end) break;
            float d = flower(ro + rd * t);
            if (d < 1.2 * px * t) {
                budT = t;
                break;
            }
            haze += exp(-30.0 * d / gBudR) * 0.05;
            t += d;
        }
    }
    if (budT > 0.0) {
        vec3 p = ro + rd * budT;
        float e = max(px * budT, 0.002 * gBudR);
        vec3 n = vec3(0.0);
        float trap = 0.0;
        for (int i = min(int(uSpawn), 0); i < 4; i++) {
            vec3 k = 0.5773 * (2.0 * vec3((((i + 3) >> 1) & 1), ((i >> 1) & 1), (i & 1)) - 1.0);
            n += k * flower(p + e * k);
            trap += 0.25 * gTrap;
        }
        n = normalize(n + 1e-5);
        float rim = pow(1.0 - max(dot(n, -rd), 0.0), 2.5);
        float nest = clamp(1.25 - trap, 0.0, 1.0);
        vec3 petal = bands(9.0 * nest + 2.0 * length(p - gBud) / gBudR - 0.4 * t0, 0.12);
        float band = sndSpectrum(clamp(nest, 0.0, 0.95)) * gDrum;
        float dif = max(dot(n, sun), 0.0);
        col = petal * (0.40 + 0.9 * dif + 0.35 * max(-n.y, 0.0) + 0.9 * band) * mix(0.55, 1.0, smoothstep(0.0, 0.7, trap));
        col += mix(horizon, vec3(0.2, 0.9, 0.9), 0.5 + 0.5 * n.y) * rim * 0.9 + pow(max(dot(reflect(rd, n), sun), 0.0), 24.0) * 0.8;
    } else if (hitT > 0.0) {
        vec3 p = ro + rd * hitT;
        vec3 n;
        vec3 alb;
        float gloss = 0.35;
        float pixel = hitT * px;
        float sh = 1.0;
        if (body > 0.5) {
            vec2 e = vec2(0.004 + 0.001 * hitT, 0.0);
            vec2 s = serpents(p);
            n = normalize(vec3(serpents(p + e.xyy).x, serpents(p + e.yxy).x, serpents(p + e.yyx).x) - s.x);
            float ph = s.y * 24.0 / TERRA_TAU + 0.8 * t0;
            alb = bands(ph, 24.0 / TERRA_TAU * pixel / 1.25 * 1.5);
            gloss = 0.9;
        } else {
            float e = 0.0022 * hitT + 0.008;
            n = terraNormal(p.xz, e);
            float w = ring(p.xz);
            vec2 out2 = (p.xz - gKick.xy) / max(length(p.xz - gKick.xy), 0.1);
            n = normalize(n + vec3(out2.x, 0.0, out2.y) * w * 0.6);
            // The stripes: distance along the wind plus height, so each line rides over what lies under it.
            float h = terraField(p.xz);
            vec2 q = terraChaos(terraWrap(p.xz));
            float fine = mix(1.7, 2.7, gFace) / gTerraWidth;
            float ph = fine * (0.75 * q.y + 0.22 * q.x) + 5.0 * fine * h * mix(1.0, 0.45, gFace) + 3.0 * w;
            vec2 fp = (p.xz - gFaceAt) / DN_FACE;
            vec2 l = lock(fp);
            float hair = gFace * smoothstep(0.99, 1.10, l.y);
            // In the hair the stripes run along the locks, sliding outward.
            float ph2 = 2.0 * l.x + 0.8 * sin(3.0 * l.y - t0) + 2.0 * w;
            // The engraving: read three times for its slope, gone before its lines are thinner than a pixel.
            float fine2 = gLace * (1.0 - hair) * (1.0 - smoothstep(0.008, 0.05, pixel / max(dot(n, -rd), 0.2)));
            float cut = 0.0;
            float nest = 0.0;
            if (fine2 > 0.01) {
                vec2 fold = q * (TERRA_TAU / 16.0);
                vec2 c = vec2(0.80, 0.62) + 0.10 * sin(fold.yx + vec2(0.11, 0.07) * t0);
                vec2 at1 = abs(fract(q / 4.0) - 0.5) * 3.4;
                vec2 at2 = vec2(abs(fp.x), fp.y - 0.1) * 1.9;
                float onFace = smoothstep(0.4, 0.6, gFace);
                vec2 g0 = filigree(mix(at1, at2, onFace), c);
                // One more read, toward the light, is slope enough.
                float g1 = filigree(mix(at1, at2, onFace) + vec2(-0.0085, 0.0085), c).x - g0.x;
                cut = g0.x * fine2;
                nest = g0.y;
                n = normalize(n + 1.1 * fine2 * clamp(vec3(-1.0, 0.0, 1.0) * g1 * 2.0, -1.0, 1.0));
            }
            ph += gWind * (1.6 * sin(q.x * TERRA_TAU / 8.0 + 1.5 * sin(q.y * TERRA_TAU / 16.0 + 0.4 * t0)) + 0.9 * sin(q.y * TERRA_TAU / 4.0 - 0.6 * t0));
            float swap = 3.0 * clamp(SND_SNARE_TOGGLE, 0.0, 1.0) + 6.0 * gSong.sectionSeed;
            float slope = length(n.xz) / max(n.y, 0.2);
            float graze = pixel / max(dot(n, -rd), 0.08);
            vec3 sand = bands(ph + swap - 0.5 * t0, min(0.75 * graze * fine * (0.75 + mix(2.5, 1.2, gFace) * slope), 0.6 + hitT * 0.01));
            if (hair > 0.0) sand = mix(sand, bands(ph2 + swap, 3.0 * graze / (DN_FACE * max(l.y, 0.5)) * 9.0 / 3.14159), hair);
            alb = sand;
            alb = mix(alb, dye(floor(2.5 - 2.0 * log2(nest + 0.03)) + 1.0 + swap), clamp(1.3 * cut * cut, 0.0, 0.9) * (1.0 - hair));
            if (gFace > 0.0) {
                float x = abs(fp.x);
                float o = gMouth;
                float lips = max(bump(vec2(x - 0.05, fp.y + 0.365 - 0.03 * o), vec2(0.14, 0.040)), bump(vec2(x, fp.y + 0.465 + 0.10 * o), vec2(0.155, 0.048)));
                alb = mix(alb, vec3(0.90, 0.10, 0.22), gFace * smoothstep(0.42, 0.60, lips));
                float lid = bump(vec2(x - 0.29, fp.y - 0.135), vec2(0.135, 0.072));
                alb = mix(alb, mix(vec3(0.05, 0.62, 0.62), vec3(1.0, 0.78, 0.30), smoothstep(0.10, 0.18, fp.y)), gFace * smoothstep(0.40, 0.55, lid));
                float lash = fp.y - 0.085 - 1.7 * (x - 0.29) * (x - 0.29);
                alb = mix(alb, vec3(0.04, 0.02, 0.12), gFace * (1.0 - smoothstep(0.012, 0.020, abs(lash))) * (1.0 - smoothstep(0.13, 0.17, abs(x - 0.29))));
                alb = mix(alb, vec3(0.10, 0.0, 0.08), gFace * smoothstep(0.45, 0.8, bump(vec2(x, fp.y + 0.408 + 0.035 * o), vec2(0.17, 0.012 + 0.05 * o))));
            }
            for (int i = 1; i < 4; i++) {
                float d = 0.30 * float(i) * float(i);
                vec3 s = p + n * 0.03 + sun * d;
                sh = min(sh, 1.0 + 5.0 * (s.y - terraField(s.xz)) / d);
            }
            sh = clamp(sh, 0.0, 1.0);
            // Mica on the lit sides, on hats only.
            vec2 at = q * 16.0;
            vec2 cell = floor(at);
            float g = terraHash3(vec3(mod(cell, 509.0), 3.0));
            at -= cell + 0.3 + 0.4 * vec2(fract(g * 57.0), fract(g * 91.0));
            g = step(0.955, g) * exp(-dot(at, at) * 90.0) * exp(-hitT * 0.09) * (1.0 - up);
            alb += sunCol * g * hat * sh * 1.5;
        }
        float dif = max(dot(n, sun), 0.0) * sh;
        vec3 hv = normalize(sun - rd);
        float sheen = pow(max(dot(n, hv), 0.0), 26.0) * sh;
        float rim = pow(1.0 - max(dot(n, -rd), 0.0), 4.0);
        col = alb * (sunCol * dif * 1.25 + mix(vec3(0.55, 0.25, 0.45), vec3(0.35, 0.62, 0.80), 0.5 + 0.5 * n.y) * 0.55);
        col += sunCol * sheen * gloss * 0.55 + horizon * rim * 0.25;
        col = terraFog(col, rd, hitT, mix(0.028 * exp2(-1.6 * space), 0.004, up), horizon, sunAt, sunCol);
    }
    col += mix(horizon, vec3(1.0, 0.85, 0.5), 0.5) * min(haze, 1.0) * (0.35 + 0.6 * kick) * step(budT, 0.0);
    // Grains hopping off the crests, blown along by the pan.
    float hop = abs(sin(uv.x * 9.0 - t0 * 4.0)) * 0.05;
    float grain = uv.y < 0.1 ? terraMotes(uv * vec2(1.0, 1.8) + vec2(0.0, hop), t0, vec2(0.45 + 0.4 * SND_STEREO_PAN, 0.0), 0.3) : 0.0;
    col += sunCol * grain * hat * (1.0 - smoothstep(-0.5, 0.1, uv.y)) * (1.0 - up) * 0.6;
    col *= 0.94 + 0.1 * clamp(0.5 * (SND_BASS_PRESENCE + SND_MID_PRESENCE), 0.0, 1.5);
    // Energy is for the reactions: grade() lifts the light with it, and most of that is taken back.
    col /= 1.0 + 0.85 * max(uIntensity - 1.0, 0.0);
    fragColor = vec4(grade(col), 1.0);
}

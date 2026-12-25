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

// Terrain Dunes: the desert that rings itself into a flower. Hero and family: a MANDELBULB (a power map of space), risen
// out of Chladni figures. A sea of sand drawn in op-art stripes, and what the sand is shaped by changes:
//
//   the wind      long sinuous dunes, their stripes sliding over the crests
//   the sound     sand on a ringing plate: the dunes comb themselves into Chladni figures, one melting into the next,
//                 while the flower comes down to them
//   the body      in the drop flower and sand are one: a giant fractal stands out of the desert, dressed in the
//                 same stripes, which wind up it from streams that turn round it to the horizon; every bar
//                 it is another shape
//
// Until then the flower hangs small in the middle of the ringed sun, never the same twice: its power slides, so buds split,
// sink back and come out elsewhere, and it leans toward its own Julia set, which tears it open. The sand is engraved:
// a filigree of circles inside circles (space mirrored and turned inside out, five times over) crawls in it. Two
// striped coils wind in and out of the sand on either side.
//
// HOW. One heightfield (terraMap). The Chladni figure is the classic plate formula cos(nx)cos(my) -
// cos(mx)cos(ny); two figures are mixed BEFORE the nodal lines are cut from them, so the lines slide,
// break and rejoin instead of crossfading. The flower is walked to by itself inside a ball. The stripes are a phase, not
// a texture: distance along the wind plus height, and round the body an angle that winds with distance; the body
// reads the same phase, so no line stops where sand becomes flower.
//
// ---- audio ------------------------------------------------------------------
//
//   kick      a ring of raised sand runs out, from the body's foot in the drop; the coils arch, the body swells
//   snare     the stripes trade places: ink for light, sliding over by half a cycle
//   hats      mica glints on the lit sides and grains hopping off the crests
//   bass      swells the dunes
//   mid       turns the flower's power up: more buds, finer ones
//   spectrum  the streams: each stands as high as its own band; the body's nested buds are lit the same way
//   build     bar by bar: figures, the flower lower and richer, the eye higher; the coils surface
//   bars      a new pair of modes, a new power, another lean toward the Julia set
//   drop      the body rises
//   section   which figures, and where on the colour loop the stripes start
//
// With no drop marked the body still rises by itself for a while, every couple of minutes.
//
// ---- style knobs ------------------------------------------------------------
//
//   0 Drumming      how hard the music shakes the sand
//   1 Filigree      bare stripes .. sand engraved with lace inside lace
//   2 Drift         ruler-straight stripes .. stripes that wander like smoke
//   3 Dye           one natural sand colour .. every dye at once
//   4 Dune height   a floor of sand .. towering dunes and a taller body
//   5 Horizon       down in the haze .. high over a small round planet
//
// Speed runs the clock. Complexity (uMorph) rings the plate at any time. Chaos (uWarp, uTurbulence, uTwist) braids the
// ground (terraChaos) and the flower. Energy scales the reactions. Fractal deepens the filigree and grows small
// dunes on the great ones, Spawn raises a second range, Life swells the land, the layers open it.

#define DN_MAX_STEPS 56
#define DN_FAR 44.0
/** The plate's side: divides lib_terra's z tile, so the figures tile. */
#define DN_PLATE 16.0
/** The risen body's radius, world units. */
#define DN_BODY 3.1
/** Streams round the body: thrice nine, so the six dyes close the ring. */
#define DN_STREAMS 27.0

float gOct;
float gSwell;
float gCreep;
float gPlate;    // 0 wind dunes .. 1 Chladni figure
vec4 gModes;     // the two figures' modes (n, m) and (n, m)
float gModeMix;
float gRisen;    // 0 .. 1 the body stands
vec2 gBodyAt;
vec3 gJulia;     // what the power map adds each time, where it leans from its own point to a fixed one
float gLeanTo;
vec3 gKick;      // the ring's middle and its envelope
float gStepK;
float gTime;
float gStreams;
float gRise;     // how far the coils are out of the sand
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
mat2 gTip;       // how far the flower leans over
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

/** The streams at p, in bodies: x how far across its stream (a phase, whole at each parting), y the radius. */
vec2 stream(vec2 p) {
    float r = length(p);
    float a = atan(p.x, p.y);
    float wave = 0.30 * sin(3.4 * r - 1.1 * gTime) * smoothstep(0.7, 2.2, r) + 0.10 * sin(7.0 * r + 3.0 * a - 1.7 * gTime);
    // Wound: further out is further round.
    return vec2((a + 0.55 * log(r + 0.15) + 0.06 * gTime + (0.4 + 1.6 * gWind) * wave) * DN_STREAMS / TERRA_TAU, r);
}

float terraMap(vec2 xz) {
    vec2 w = terraChaos(terraWrap(xz));
    float h = 0.0;
    if (gRisen < 0.999) {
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
    if (gRisen > 0.001) {
        vec2 p = (xz - gBodyAt) / DN_BODY;
        float r = length(p);
        // A skirt of sand at the body's foot, then the streams.
        float up = 0.46 * smoothstep(1.30, 0.55, r);
        if (r > 0.5) {
            vec2 l = stream(p);
            float id = floor(l.x);
            float at = l.x - id;
            float tall = 0.09 + 0.26 * gStreams * sndSpectrum(0.04 + 0.06 * abs(mod(id, DN_STREAMS) - 13.0));
            float strand = tall * sqrt(max(4.0 * at * (1.0 - at), 0.0)) * smoothstep(0.5, 1.0, l.y);
            // Each stream is of streams, coming apart as they run out.
            float at2 = fract(at * 3.0);
            strand += tall * (0.32 * smoothstep(1.1, 1.7, l.y) * sqrt(max(4.0 * at2 * (1.0 - at2), 0.0)));
            up = max(up, 0.42 * strand);
        }
        h = mix(h, DN_BODY * up * (0.5 + 0.5 * gTall), gRisen);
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
    p.xy = gTip * p.xy;
    p.yz = gTip * p.yz;
    vec3 z = p;
    vec3 add = mix(p, gJulia, gLeanTo);
    float grow = 1.0;
    float r = length(z);
    float trap = 4.0;
    for (int i = 0; i < 4; i++) {
        if (r > 1.6) break;
        float up = acos(clamp(z.y / max(r, 1e-4), -1.0, 1.0)) * gPower + 0.23 * gTime;
        float round1 = atan(z.x, z.z) * gPower;
        float k = pow(r, gPower - 1.0);
        grow = k * gPower * grow + 1.0;
        z = k * r * vec3(sin(up) * sin(round1), cos(up), sin(up) * cos(round1)) + add;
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

/** A field that flows by itself: noise read where noise has pushed it, pushed again. */
float flowing(vec2 p, float t) {
    vec2 q = p + 0.9 * vec2(terraNoise(p + vec2(40.0, 40.0 + 0.11 * t)), terraNoise(p.yx * 1.3 + vec2(80.0, 60.0 - 0.09 * t)));
    return terraNoise(q * 1.7 + 0.9 * terraNoise(q * 2.1 + 30.0) + vec2(50.0, 50.0 + 0.07 * t));
}

/** The coils: an endless one looping through the sand on each side. x the distance, y the place along the body. */
vec2 coils(vec3 p) {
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

/**
 * The stripes' loop: ink, coral, apricot, cream, teal, rose; leaning on the user's palette. Fixed reads, no
 * computed index: this is copied in at every call, and an index makes the first draw slow.
 */
vec3 dye(float i) {
    float k = min(floor(mod(i, 6.0)), 5.0);
    return mat3(gDye[0], gDye[1], gDye[2]) * vec3(equal(vec3(k), vec3(0.0, 1.0, 2.0)))
        + mat3(gDye[3], gDye[4], gDye[5]) * vec3(equal(vec3(k), vec3(3.0, 4.0, 5.0)));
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
    // A round1line down the middle of each band, in the colour after next, while a pixel can hold it.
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
    float way = SND_BAR_COUNT + smoothstep(0.0, 0.42, SND_BAR_PHASE);
    // A build climbs bar by bar as long as it lasts; the first signs of one count for a third.
    float climb = SND_CLIMB;

    // By itself the body rises for a while in every 142 s; a drop raises it at once.
    float alone = smoothstep(0.90, 0.99, cos(TERRA_TAU * (uTime / 142.0 - 0.72)));
    float woke = SND_IN_DROP;
    float wound = 1.0 - exp2(-0.6 * SND_CLIMB);
    float build = mix(0.3 * smoothstep(0.0, 0.8, gSong.build) * (1.0 - SND_IN_DROP), 0.3 + 0.7 * wound, max(SND_IN_BUILD, wound));
    gRisen = max(alone * (1.0 - build), woke);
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
    gStreams = energy;
    gRise = mix(-1.75, -0.12, max(smoothstep(0.1, 0.85, build), 0.45 + 0.45 * sin(t0 * 0.23))) - 2.4 * gRisen + 0.22 * kick;
    gLace = clamp(2.4 * gTerraIn.width * gTerraIn.width + 0.3 * clamp(uFractal, 0.0, 1.0), 0.0, 1.8);
    gWind = 2.2 * gTerraIn.level * gTerraIn.level * gTerraIn.level;
    gDull = 1.0 - smoothstep(0.0, 0.45, gTerraIn.tone);
    gWild = smoothstep(0.55, 1.0, gTerraIn.tone);
    dyeSetup();
    gTall = exp2(3.0 * (gTerraIn.relief - 0.5));
    gSwell *= gTall;
    gStepK = mix(mix(0.50, 0.33, gPlate) / max(gTall, 1.0), 0.70, gRisen);
    float space = 2.0 * (gTerraIn.reach - 0.5);
    gKick.z = kick;

    // It travels on the clock, not in steps.
    float go = 0.56 * t0;
    // The eye flies low, and climbs to look down on the body.
    vec3 ro;
    vec3 rd;
    terraFly(uv, 2.5 + 1.5 * max(gTall - 1.0, 0.0) + (space > 0.0 ? 3.0 : 0.5) * space, 0.2, ro, rd);
    float wide = min(uSceneView.x, 1.0);
    float up = smoothstep(0.0, 1.0, gRisen);
    float dist = DN_BODY * uCamFocal * max(1.42, 0.98 / wide) * (1.0 + 0.15 * sin(0.9 * go)) * (1.0 - 0.12 * uCamDolly);
    // Halfway up already while the plate rings, to see the figures whole.
    float lift = max(gPlate * (0.35 + 0.95 * build), 0.35 * (0.5 - 0.5 * cos(0.9 * go))) * (1.0 - up);
    float pitch = up * (0.66 + 0.12 * sin(0.8 * go)) + 0.42 * lift;
    float roll = up * 0.42 * sin(0.55 * go + 0.6) + (1.0 - up) * 0.16 * sin(0.8 * go);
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
        ro.y = mix(ro.y + 3.2 * lift, dist * sin(0.66) + 0.9, up);
    }
    // What the eye goes round stays before it, however far it has swung.
    mat2 swing = mat2(cos(roll), sin(roll), -sin(roll), cos(roll));
    gBodyAt = ro.xz + swing * vec2(0.0, mix(9.0, dist * cos(0.66), up));
    gKick.xy = mix(ro.xz + vec2(3.0 * (terraRand(floor(SND_KICK_RANDOM * 97.0), 2.0) - 0.5), 7.0), gBodyAt, up);
    growEye(ro);
    gCurl = 0.0065 * max(space, 0.0) * (1.0 - up);
    float hMax = max(1.35 * gSwell, gRisen * DN_BODY * 0.36 * (0.5 + 0.5 * gTall)) + 0.3 * kick;
    vec3 sunAt = normalize(vec3(0.055, 0.17, 1.0));
    float opened = 2.2 * build + 0.35 * kick;
    gPower = 5.6 + 0.9 * up + mix(2.2 * sin(t0 * 0.11 + 0.5 * way), 2.6 * sin(1.15 * way), up) + 1.2 * sndLevel(SND_MID_ATT) * energy + 0.8 * gTerraWarp + opened;
    gBud = mix(ro + vec3(0.2, 1.45 - 3.6 * lift, 9.0 - 1.5 * sin(0.9 * way)) + vec3(0.0, 0.25 * sin(t0 * 0.5), 0.0), vec3(gBodyAt.x, DN_BODY * 0.34 * (0.5 + 0.5 * gTall), gBodyAt.y), up);
    if (up < 1.0) {
        vec2 side = swing * vec2(0.2, 9.0) - vec2(0.2, 9.0);
        gBud.xz += side * (1.0 - up);
    }
    gBudR = mix(1.25 + 0.16 * opened, DN_BODY * 0.80 * (0.75 + 0.25 * min(gTall, 1.8)) * (1.0 + 0.05 * kick), up);
    float tip = mix(0.55 + 0.25 * sin(0.7 * way), 0.62 * sin(0.8 * way + 0.6), up);
    gTip = mat2(cos(tip), sin(tip), -sin(tip), cos(tip));
    // It leans to and from its Julia set, another one each bar.
    gLeanTo = (0.20 + 0.03 * up) * (0.5 - 0.5 * cos(1.9 * way + 0.05 * t0));
    gJulia = 0.62 * normalize(vec3(sin(1.3 * way), 0.75 * cos(0.8 * way), cos(1.1 * way + 1.0)));

    vec3 sun = normalize(mix(vec3(-0.62, 0.42, 0.55), vec3(-0.75, 0.62, 0.45), up));
    vec3 sunCol = vec3(1.0, 0.90, 0.74);
    vec3 horizon = mix(vec3(1.0, 0.52, 0.36), terraPal(0.08), 0.22);
    vec3 zenith = mix(vec3(0.02, 0.36, 0.46), terraPal(0.55) * 0.5, 0.22);

    float far = max(DN_FAR, 1.6 * dist * up);
    float hitT = -1.0;
    float body = 0.0;
    // The coils reach over the land; the slab is raised to them while they are out.
    float top = max(hMax, gRise + 1.7);
    vec2 span = terraSlab(ro, rd, top, far);
    if (span.x >= 0.0) {
        float t = span.x;
        float tPrev = t;
        float dyPrev = 1.0;
        for (int i = min(int(uSpawn), 0); i < DN_MAX_STEPS; i++) {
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
                float s = coils(p).x;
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
    // The rings wander more the further out they are, and run all over the sky.
    float flow = hitT > 0.0 ? 0.5 : flowing(rd.xy * 1.5 + 60.0, t0);
    float rings = off * 13.0 - 0.35 * t0 + 9.0 * (flow - 0.5) * smoothstep(0.22, 0.9, off);
    vec3 halo = bands(rings, 13.0 * px * 2.5);
    col = mix(col, halo * mix(1.05, 0.72, smoothstep(0.4, 0.9, off)), 0.86);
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
        for (int i = min(int(uSpawn), 0); i < 30; i++) {
            if (t > end) break;
            float d = flower(ro + rd * t);
            if (d < 1.5 * px * t) {
                budT = t;
                break;
            }
            haze += exp(-30.0 * d / gBudR) * 0.05;
            t += d;
        }
    }
    // The land read about what was hit, in one loop so that the field stands here once and the first draw is
    // quick: four for its slope, then its height; under the flower the height alone.
    vec4 side4 = vec4(0.0);
    float ground = 0.0;
    float reach4 = 0.0022 * hitT + 0.008;
    if (budT > 0.0 ? up > 0.0 : hitT > 0.0 && body < 0.5) {
        vec2 at = (ro + rd * (budT > 0.0 ? budT : hitT)).xz;
        for (int i = budT > 0.0 ? 4 : 0; i < 5; i++) {
            vec4 k = vec4(equal(ivec4(i), ivec4(0, 1, 2, 3)));
            float h = terraField(at + reach4 * vec2(k.y - k.x, k.w - k.z));
            side4 += k * h;
            ground = h;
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
        float rim = pow(1.0 - clamp(dot(n, -rd), 0.0, 1.0), 2.5);
        float nest = clamp(1.25 - trap, 0.0, 1.0);
        float own = 11.0 * nest + 3.0 * length(p - gBud) / gBudR - 0.4 * t0;
        vec3 petal;
        float foot = 1.0;
        {
            // It wears the streams' own stripes, wound on up its sides, more of them once it has risen; inside each bud they close into rings.
            vec3 q = (p - gBud) / gBudR;
            vec2 l = stream(normalize(q.xz + 1e-4) * (1.05 - 0.55 * q.y));
            float swap = 3.0 * clamp(SND_SNARE_TOGGLE, 0.0, 1.0) + 6.0 * gSong.sectionSeed;
            float thin = 3.0 * px * budT * DN_STREAMS / (TERRA_TAU * gBudR * max(length(q.xz), 0.04));
            float slide = 0.8 * sin(3.0 * l.y - t0) + swap;
            vec3 worn = up > 0.0 ? bands(2.0 * l.x + slide, clamp(thin, 0.05, 1.0)) : vec3(0.0);
            if (up < 1.0) worn = mix(bands(0.6666667 * l.x + 2.0 * slide, clamp(0.34 * thin, 0.05, 1.0)), worn, up);
            float ringed = max(smoothstep(0.42, 0.62, nest), smoothstep(0.55, 0.25, length(q.xz)));
            petal = mix(worn, bands(own + swap, 0.10), ringed);
            // It comes out of the sand: at the foot no edge, no light of its own.
            foot = mix(1.0, smoothstep(0.0, 0.9, p.y - ground), up);
        }
        float band = sndSpectrum(clamp(nest, 0.0, 0.95)) * gDrum;
        float dif = max(dot(n, sun), 0.0);
        float deep = mix(mix(0.62, 0.38, up), 1.0, smoothstep(0.12, 0.70, trap));
        col = petal * (0.42 + 1.05 * dif + 0.22 * max(-n.y, 0.0) + 0.7 * band * smoothstep(0.2, 0.7, nest)) * mix(1.35, 1.0, up) * deep;
        col += mix(horizon, vec3(0.1, 0.75, 0.8), 0.5 + 0.5 * n.y) * rim * 0.5 * foot + pow(max(dot(reflect(rd, n), sun), 0.0), 24.0) * 0.4 * foot;
        col *= 0.60 + 0.40 * foot;
    } else if (hitT > 0.0) {
        vec3 p = ro + rd * hitT;
        vec3 n;
        vec3 alb;
        float gloss = 0.35;
        float pixel = hitT * px;
        float sh = 1.0;
        if (body > 0.5) {
            // Itself and three steps aside, in one loop: the coils stand here once.
            float e = 0.004 + 0.001 * hitT;
            vec4 near = vec4(0.0);
            float along = 0.0;
            for (int i = min(int(uSpawn), 0); i < 4; i++) {
                vec4 k = vec4(equal(ivec4(i), ivec4(0, 1, 2, 3)));
                vec2 s = coils(p + e * k.xyz);
                near += k * s.x;
                along = s.y;
            }
            n = normalize(near.xyz - near.w);
            float ph = along * 24.0 / TERRA_TAU + 0.8 * t0;
            alb = bands(ph, 24.0 / TERRA_TAU * pixel / 1.25 * 1.5);
            gloss = 0.9;
        } else {
            n = normalize(vec3(side4.x - side4.y, 2.0 * reach4, side4.z - side4.w));
            float w = ring(p.xz);
            vec2 out2 = (p.xz - gKick.xy) / max(length(p.xz - gKick.xy), 0.1);
            n = normalize(n + vec3(out2.x, 0.0, out2.y) * w * 0.6);
            // The stripes: distance along the wind plus height, so each line rides over what lies under it.
            float h = ground;
            vec2 q = terraChaos(terraWrap(p.xz));
            float fine = mix(1.7, 2.7, gRisen) / gTerraWidth;
            float ph = fine * (0.75 * q.y + 0.22 * q.x) + 5.0 * fine * h * mix(1.0, 0.45, gRisen) + 3.0 * w;
            vec2 fp = (p.xz - gBodyAt) / DN_BODY;
            vec2 l = gRisen > 0.0 ? stream(fp) : vec2(0.0, 1.0);
            float round1 = gRisen;
            // Round the body the stripes run along the streams, sliding outward.
            float ph2 = 2.0 * l.x + 0.8 * sin(3.0 * l.y - t0) + 2.0 * w;
            // The engraving: read three times for its slope, gone before its lines are thinner than a pixel.
            float fine2 = gLace * (1.0 - round1) * (1.0 - smoothstep(0.008, 0.05, pixel / max(dot(n, -rd), 0.2)));
            float cut = 0.0;
            float nest = 0.0;
            if (fine2 > 0.01) {
                vec2 fold = q * (TERRA_TAU / 16.0);
                vec2 c = vec2(0.80, 0.62) + 0.10 * sin(fold.yx + vec2(0.11, 0.07) * t0);
                vec2 at1 = abs(fract(q / 4.0) - 0.5) * 3.4;
                vec2 g0 = filigree(at1, c);
                // One more read, toward the light, is slope enough.
                float g1 = filigree(at1 + vec2(-0.0085, 0.0085), c).x - g0.x;
                cut = g0.x * fine2;
                nest = g0.y;
                n = normalize(n + 1.1 * fine2 * clamp(vec3(-1.0, 0.0, 1.0) * g1 * 2.0, -1.0, 1.0));
            }
            ph += gWind * (1.6 * sin(q.x * TERRA_TAU / 8.0 + 1.5 * sin(q.y * TERRA_TAU / 16.0 + 0.4 * t0)) + 0.9 * sin(q.y * TERRA_TAU / 4.0 - 0.6 * t0));
            float swap = 3.0 * clamp(SND_SNARE_TOGGLE, 0.0, 1.0) + 6.0 * gSong.sectionSeed;
            float slope = length(n.xz) / max(n.y, 0.2);
            float graze = pixel / max(dot(n, -rd), 0.08);
            vec3 sand = bands(ph + swap - 0.5 * t0, min(0.75 * graze * fine * (0.75 + 2.5 * slope), 0.6 + hitT * 0.01));
            if (round1 > 0.0) sand = mix(sand, bands(ph2 + swap, 3.0 * graze / (DN_BODY * max(l.y, 0.5)) * DN_STREAMS / (3.0 * TERRA_TAU)), round1);
            alb = sand;
            alb = mix(alb, dye(floor(2.5 - 2.0 * log2(nest + 0.03)) + 1.0 + swap), clamp(1.3 * cut * cut, 0.0, 0.9) * (1.0 - round1));
            // The streams are too low to throw a long shadow.
            int far2 = gRisen > 0.999 ? 2 : 4;
            for (int i = 1 + min(int(uSpawn), 0); i < far2; i++) {
                float d = 0.30 * float(i) * float(i);
                vec3 s = p + n * 0.03 + sun * d;
                sh = min(sh, 1.0 + 5.0 * (s.y - terraField(s.xz)) / d);
            }
            sh = clamp(sh, 0.0, 1.0);
            if (up > 0.0) {
                // The body's shade: how near the way to the sun passes its middle, and the dark at its foot.
                vec3 to = gBud - p;
                float by = length(to - sun * max(dot(to, sun), 0.0)) / gBudR;
                sh *= mix(1.0, smoothstep(0.75, 1.15, by), up * step(0.0, dot(to, sun)));
                alb *= mix(1.0, 0.35 + 0.65 * smoothstep(0.95, 1.5, length(to) / gBudR), up);
            }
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
        float rim = pow(1.0 - clamp(dot(n, -rd), 0.0, 1.0), 4.0);
        col = alb * (sunCol * dif * 1.25 + mix(vec3(0.55, 0.25, 0.45), vec3(0.35, 0.62, 0.80), 0.5 + 0.5 * n.y) * 0.55);
        col += sunCol * sheen * gloss * 0.55 + horizon * rim * 0.25;
        col = terraFog(col, rd, hitT, mix(0.028 * exp2(-1.6 * space), 0.004, up), horizon, sunAt, sunCol);
    }
    col += mix(horizon, vec3(1.0, 0.85, 0.5), 0.5) * min(haze, 1.0) * (0.35 + 0.6 * kick) * step(budT, 0.0) * (1.0 - 0.9 * up);
    // Grains hopping off the crests, blown along by the pan.
    float hop = abs(sin(uv.x * 9.0 - t0 * 4.0)) * 0.05;
    float grain = uv.y < 0.1 ? terraMotes(uv * vec2(1.0, 1.8) + vec2(0.0, hop), t0, vec2(0.45 + 0.4 * SND_STEREO_PAN, 0.0), 0.3) : 0.0;
    col += sunCol * grain * hat * (1.0 - smoothstep(-0.5, 0.1, uv.y)) * (1.0 - up) * 0.6;
    col *= 0.94 + 0.1 * clamp(0.5 * (SND_BASS_PRESENCE + SND_MID_PRESENCE), 0.0, 1.5);
    // Energy is for the reactions: grade() lifts the light with it, and most of that is taken back.
    col /= 1.0 + 0.85 * max(uIntensity - 1.0, 0.0);
    fragColor = vec4(grade(col), 1.0);
}

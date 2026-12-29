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
//#include lib_dive

// Dive Jewel: endless halls whose walls are one single surface, set all over with cut stones.
//
// Family: triply periodic minimal surfaces, Schwarz's P and D and the surface of Neovius, sliding into one another.
//
// THE HALLS. P is a sum of three cosines, D a product of three less a product of three sines, Neovius both a sum and a
// product (jwMap). One set of weights slides between them, so rooms with six round gates turn into rooms with twelve
// narrow ones, or into slanting passages, and no wall is ever cut. Gates are bored along the axes and rimmed with gold.
// THE STONES. Space is packed with rhombic dodecahedra; where the wall cuts a cell, a stone sits, its facets the facets
// of the cell. In the gold between stones sit smaller stones, and between those smaller (jwStone). THE LAMPS in the
// side rooms are crystals with crystals on their points, with crystals on theirs.
//
// ---- audio ------------------------------------------------------------------
//
//   notes        every stone is a note and lights up when it sounds
//   kick         a wave of light runs down the halls from stone to stone, and the lamps leap
//   bass         the walls breathe: the gates open and close
//   snare        every facet tips, the fire jumps
//   mids         the passage bends
//   hats         glints on edges and claws
//   build        a bar to a hall: another surface each time, narrower, the stones finer
//   drop         the walls turn to glass: hall behind hall behind hall, and we fall through them
//   section      other stones, another order of halls
//
// ---- controls ---------------------------------------------------------------
//
//   PULSE    Fire           how bright the notes, the wave and the lamps burn
//   TEXTURE  Stones         a few great slabs .. stones between stones between stones
//   FLOW     Winding        a straight enfilade .. a passage that bends and rolls
//   TONE     Clear to deep  pale crystal .. deep coloured gems, and through the hues
//   BUILD    Halls          on through the family of surfaces
//   SPACE    Room           low, near vaults .. vast halls
//
// Speed runs the clocks. Morph slides on through the surfaces, Warp bends the passage, Turbulence ruffles the walls,
// Intensity the fire. Spawn grows the lamps, Fractal adds stones between stones, Front layer the gates, Back layer the
// haze, Detail (steps) how far the look goes.
//
// Written from scratch; no code was taken from any published shader.

#define JW_TAU 6.2831853
#define JW_STEPS 88
#define JW_INKS 12

vec3 gInk[JW_INKS];
vec3 gForm;        // how much of P, D and Neovius
float gShift;      // which side of the surface is the roomier
float gThick;
float gGate;
float gSquare;     // how square the necks between the halls are
float gSide;       // how much wider the side gates are; under -1 they are shut
float gRoom;       // the size of a hall
float gRun;        // how far along we are, in halls' own units
float gBend, gBendAt;
float gRuffle;
float gLamp;
vec3 gCut;         // the lamps' cut: how far out the eight, six and twelve faces stand
float gGrain;      // the size of the stones
float gLevels;
float gTip;
float gWaveAt, gWaveOn;
float gGlint;
float gFireUp;
float gDeep;
float gGlass;
float gHere;
float gAir;

// What the field last found: 0 wall, 1 the rim of a gate, 2 a lamp.
float gWhat;
vec3 gQ;           // the point in the halls' own frame
float gSeed;

mat2 jwTurn(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0), c = max(1.0 - abs(x - 8.0 - k), 0.0);
    a.x += max(x - 11.0, 0.0);
    a = a * a * (3.0 - 2.0 * a);
    b = b * b * (3.0 - 2.0 * b);
    c = c * c * (3.0 - 2.0 * c);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}

float jwHash(vec3 c) { return fract(sin(dot(c, vec3(12.71, 31.17, 47.53))) * 4375.85); }

vec2 jwBend(float z) { return gBend * vec2(sin(0.21 * z + gBendAt) + 0.35 * sin(0.53 * z - gBendAt), cos(0.17 * z - 0.7 * gBendAt)); }

/** The surfaces one after another. */
vec4 jwForm(float k) {
    k = mod(k, 5.0);
    if (k < 0.5) return vec4(1.0, 0.0, 0.0, 0.0);      // Schwarz P: round rooms, six gates
    if (k < 1.5) return vec4(0.0, 0.0, 1.0, 0.25);     // Neovius: twelve narrow necks
    if (k < 2.5) return vec4(0.25, 0.9, 0.0, 0.0);     // D: slanting passages
    if (k < 3.5) return vec4(0.7, 0.0, 0.0, -0.75);    // P drawn thin: globes on stems
    return vec4(0.0, 0.55, 0.6, 0.1);                  // between Neovius and D
}

float jwMap(vec3 p) {
    vec3 q = p;
    q.xy += jwBend(q.z) - jwBend(0.0);
    q = q / gRoom;
    q.z += gRun;
    gQ = q;
    vec3 c = cos(q), s = sin(q);
    // The field and its slope, all three at once.
    float P = c.x + c.y + c.z;
    float ccc = c.x * c.y * c.z, sss = s.x * s.y * s.z;
    float f = gForm.x * P + gForm.y * 2.0 * (ccc - sss) + gForm.z * (0.75 * P + ccc) - gShift
            - gSquare * (2.0 * dot(c, c) - 3.0);
    vec3 g = -(gForm.x + 0.75 * gForm.z) * s + 4.0 * gSquare * s * c
           - gForm.y * 2.0 * (s * c.yzx * c.zxy + c * s.yzx * s.zxy)
           - gForm.z * s * c.yzx * c.zxy;
    float sl = sqrt(dot(g, g) + 0.10);
    float away = abs(f) / sl;
    float d = away - gThick - gRuffle * (0.5 + 0.5 * dot(sin(q * 7.0), cos(q.yzx * 5.0)));
    vec3 cell = floor(q / JW_TAU + 0.5);
    vec3 v = q - JW_TAU * cell;
    // Gates along all three axes, each with a rim.
    // Eight-sided ahead, a lozenge to the sides, square above and below.
    vec3 b = abs(v);
    float ax = max(max(b.x, b.y), (b.x + b.y) * 0.70711);
    // Only the passage we fly in has gates ahead; the side gates close while a build tightens.
    if (abs(cell.x) + abs(cell.y) > 0.5) ax = 9.0;
    ax = min(ax, min((b.y + b.z) * 0.70711, max(b.z, b.x)) - gSide * gGate);
    d = max(d, gGate - ax);
    gWhat = 0.0;
    float rim = length(vec2(away, ax - gGate)) - 0.075;
    if (rim < d) { d = rim; gWhat = 1.0; }
    // A lamp in the middle of every hall; in those we fly through, four small ones round the way.
    {
        float size = 0.72 * gLamp;
        if (abs(cell.x) + abs(cell.y) < 0.5) {
            size *= 0.60;
            v.xy = jwTurn(0.7854 * cell.z + 0.35 * gBendAt) * v.xy;
            v -= vec3(v.x < 0.0 ? -1.30 : 1.30, v.y < 0.0 ? -1.30 : 1.30, 0.0);
        }
        float far = length(v) - 1.75 * size;
        if (far > 0.3) d = min(d, far);
        else {
            vec3 a = v / size;
            float k = 1.0, e = 1e3;
            a.xy = jwTurn(0.4 * gBendAt + cell.x) * a.xy;
            for (int i = 0; i < 3; i++) {
                a = abs(a);
                if (a.y > a.x) a.xy = a.yx;
                if (a.z > a.x) a.xz = a.zx;
                float m = max((a.x + a.y + a.z) * 0.57735 - gCut.x, max(a.x - gCut.y, (a.x + max(a.y, a.z)) * 0.70711 - gCut.z));
                e = min(e, m / k);
                a.x -= 0.80;
                a.yz = mat2(0.80, -0.60, 0.60, 0.80) * a.yz;    // each smaller one turned about its point
                a *= 1.95;
                k *= 1.95;
            }
            e *= size;
            if (e < d) { d = e; gWhat = 2.0; }
        }
    }
    gSeed = jwHash(mod(cell, 8.0));
    return d * gRoom;
}

/** What lies in direction d for a mirror or a stone: bands of light bent by one another, and small lights. */
vec3 jwFire(vec3 d) {
    vec3 w = d * 1.7 + 0.5 * sin(d.yzx * 3.1 + vec3(0.0, 2.0, 4.0) + gBendAt);
    float v = w.x + 0.8 * w.y - 0.6 * w.z;
    float b = abs(fract(1.3 * v + 0.2 * gBendAt) - 0.5) * 2.0;
    vec3 c = ink(0.10 + 0.22 * v) * (0.10 + 0.9 * b * b * b);
    vec3 l = abs(fract(w * 1.1 + 0.25) - 0.5);
    float lit = max(l.x, max(l.y, l.z)) - 0.5 * (l.x + l.y + l.z) + 0.25;
    c += mix(ink(0.55 + 0.1 * v), vec3(1.0, 0.95, 0.86), 0.55) * 1.6 * smoothstep(0.36, 0.48, lit);
    return c;
}

/** The nearest point of a packing of rhombic dodecahedra: where we are from its middle. */
vec3 jwCell(vec3 q, out vec3 id) {
    id = floor(q + 0.5);
    vec3 v = q - id;
    if (mod(id.x + id.y + id.z, 2.0) > 0.5) {
        vec3 a = abs(v);
        vec3 o = a.x > a.y && a.x > a.z ? vec3(1.0, 0.0, 0.0) : (a.y > a.z ? vec3(0.0, 1.0, 0.0) : vec3(0.0, 0.0, 1.0));
        o *= vec3(v.x < 0.0 ? -1.0 : 1.0, v.y < 0.0 ? -1.0 : 1.0, v.z < 0.0 ? -1.0 : 1.0);
        id += o;
        v -= o;
    }
    return v;
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    gHere = clamp(SND_PRESENCE, 0.0, 1.0);
    float push = 2.0 * k0 * clamp(0.4 + 0.6 * uIntensity, 0.0, 1.6);
    float kick = min(sndShaped(clamp(SND_KICK_ENV, 0.0, 1.0)), 1.0) * gHere;
    float snare = min(sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)), 1.0) * gHere;
    gGlint = clamp(max(SND_HAT_ENV, 0.6 * sndLevel(SND_TREBLE_ATT) - 0.2), 0.0, 1.0) * gHere;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2) * gHere;
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2) * gHere;
    vec3 clock = uSoundTimeSped;
    float phase = clamp(SND_BAR_PHASE, 0.0, 1.0);
    float swing = mod(SND_BAR_COUNT, 480.0) + smoothstep(0.0, 1.0, phase);
    float step_ = mod(SND_BAR_COUNT, 480.0) + smoothstep(0.0, 0.6, phase);
    float climb = SND_CLIMB;
    float tight = 1.0 - exp(-0.38 * climb);
    float drop = SND_IN_DROP;

    float tone = 0.80 + 0.9 * (k3 - 0.5) + 0.23 * SND_SECTION_GLIDE - 0.06 * climb + 0.30 * drop + 0.032 * clock.y + 0.08 * SND_CHORD_HUE;
    for (int i = 0; i < JW_INKS; i++) {
        float x = float(i) / float(JW_INKS);
        float t = tone + 0.13 * sin(JW_TAU * x) + 0.40 * smoothstep(0.40, 0.55, x) * smoothstep(0.85, 0.72, x);
        vec3 c = 0.5 + 0.5 * cos(JW_TAU * (vec3(0.0, 0.35, 0.65) + t));
        c = mix(c, c * c * 1.35, 0.8);
        gInk[i] = mix(c, pal(t), mix(0.25, 0.85, clamp(uPalLutMix, 0.0, 1.0)));
    }

    // The halls.
    float g = 0.5 * step_ + 0.5 * floor(0.0) + 5.0 * clamp(uMorph, 0.0, 1.0) + 4.0 * (k4 - 0.5) + 10.0;
    float gf = fract(g);
    vec4 form = mix(jwForm(floor(g)), jwForm(floor(g) + 1.0), smoothstep(0.1, 0.9, gf));
    form = mix(form, mix(vec4(0.0, 0.0, 1.0, 0.45), vec4(0.1, 1.0, 0.0, 0.0), 0.5 - 0.5 * cos(1.5708 * climb)), min(climb, 1.0) * (1.0 - drop));
    form = mix(form, vec4(0.85, 0.35 * sin(0.7854 * swing), 0.0, -0.15), drop);
    form = mix(form, k4 < 0.5 ? vec4(1.0, 0.0, 0.0, -0.85) : vec4(-0.15, 0.7, 0.75, 0.35), 1.7 * abs(k4 - 0.5));
    form.w -= 0.7 * (k5 - 0.5);
    gForm = form.xyz;
    gShift = form.w + 0.30 * push * (bass - 0.6);
    gThick = 0.10 - 0.05 * drop;
    gGate = (0.95 - 0.22 * tight + 0.10 * drop + 0.12 * push * (bass - 0.6)) * (1.0 + 0.4 * uFrontLayer);
    gSquare = 0.17 * (gForm.x + 0.75 * gForm.z) * (1.0 - drop);
    gSide = 0.35 - 1.6 * smoothstep(0.0, 1.0, climb) * (1.0 - drop);
    gRoom = mix(0.80, 1.20, k5) * (1.0 - 0.20 * tight + 0.10 * drop);
    float way = 0.95 * clock.x + 0.75 * clock.y;
    gRun = mod(way, 8.0 * JW_TAU);
    gBendAt = 0.45 * clock.y;
    gBend = 0.15 + 2.6 * k2 * k2 + 0.20 * mids * k2 + 0.8 * clamp(uWarp, 0.0, 1.5);
    gRuffle = 0.10 * clamp(uTurbulence, 0.0, 1.0);
    gLamp = (0.78 + 0.25 * push * kick) * (1.0 + 0.5 * clamp(uSpawn, 0.0, 1.0));
    float cut = 0.5 + 0.5 * sin(0.7854 * swing);
    gCut = vec3(mix(0.60, 0.78, cut), 1.0, mix(0.86, 0.74, cut));
    gGrain = mix(0.9, 3.0, k1) * (1.0 + 0.45 * tight);
    gLevels = 1.0 + 2.4 * k1 + uFractal;
    gTip = 0.45 + 0.35 * snare * push;
    gWaveAt = 26.0 * (1.0 - kick);
    gWaveOn = push * smoothstep(0.02, 0.3, kick);
    gFireUp = push;
    gDeep = smoothstep(0.0, 1.0, k3);
    gGlass = drop;
    gAir = 0.0055 / (gRoom * gRoom) * (1.0 + 0.8 * uBackLayer);

    // The eye flies down the enfilade, leaning, looking aside into the other halls as it passes them.
    vec3 ro = vec3(0.34 * gGate * gRoom * vec2(sin(0.5236 * swing + 1.0), cos(0.3927 * swing)), 0.0);
    ro.xy += 0.15 * clamp(uCamPos.xy, -1.5, 1.5);
    ro.z += 0.6 * uCamDolly;
    float yaw = (0.40 + 0.42 * sin(0.7854 * swing + 0.5)) * (1.0 - 0.35 * tight) * (1.0 - 0.5 * drop);
    float pitch = (0.30 * cos(0.5236 * swing) - 0.26) * (1.0 - 0.35 * tight) * (1.0 - 0.4 * drop);
    float roll = 1.05 + 0.35 * sin(0.3927 * swing) + 0.5 * k2 * sin(0.2 * clock.y) + 0.7854 * drop + 0.25 * climb * (1.0 - drop);
    vec3 fw = normalize(vec3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch)));
    fw.xy -= (jwBend(1.0) - jwBend(0.0));
    fw = normalize(fw);
    vec3 rt = normalize(cross(vec3(sin(roll), cos(roll), 0.0), fw));
    vec3 up = cross(fw, rt);
    float focal = uCamFocal * mix(0.74, 0.55, drop) * exp2(0.8 - 1.6 * k5);
    vec3 rd = normalize(mat3(rt, up, fw) * (uCamBasis * vec3(uv, focal)));
    float px = 2.0 / (uResolution.y * max(focal, 0.2));

    vec3 col = vec3(0.0);
    float see = 1.0;
    float reach = 34.0 * gRoom;
    int most = int(clamp(uSteps * 0.85, 40.0, float(JW_STEPS)));
    float t = 0.03 + 0.05 * fract(52.9829189 * fract(dot(gl_FragCoord.xy, vec2(0.06711056, 0.00583715))));
    float used = 0.0;
    int tap = -1;
    float eps = 0.001;
    vec3 n = vec3(0.0), p = ro, q = vec3(0.0);
    float what = 0.0, seed = 0.0;
    int lay = 0;
    float ahead = max(dot(rd, fw), 0.0);
    vec3 haze = ink(0.60) * (0.05 + 0.12 * ahead * ahead) + ink(0.08) * 0.16 * pow(ahead, 6.0);
    for (int i = 0; i < JW_STEPS + 16; i++) {
        vec3 o = tap < 0 ? vec3(0.0) : (tap == 0 ? vec3(1.0, -1.0, -1.0) : (tap == 1 ? vec3(-1.0, -1.0, 1.0) : (tap == 2 ? vec3(-1.0, 1.0, -1.0) : vec3(1.0))));
        float d = jwMap((tap < 0 ? ro + rd * t : p) + o * eps);
        if (tap < 0) {
            if (d < px * t * (0.7 + 0.01 * used) + 0.0006) {
                p = ro + rd * t;
                q = gQ;
                what = gWhat;
                seed = gSeed;
                eps = 0.7 * px * t + 0.001;
                tap = 0;
                n = vec3(0.0);
                continue;
            }
            used += 1.0;
            t += max(d * 0.76, 0.0);
            if (t > reach || i >= most) break;
            continue;
        }
        n += o * d;
        if (++tap < 4) continue;
        tap = -1;

        // ---- what was hit
        n = unitOr(n, -rd);
        if (dot(n, rd) > 0.0) n = -n;
        float fine = px * t / gRoom;
        float wave = gWaveOn * exp(-0.10 * (t - gWaveAt) * (t - gWaveAt));
        vec3 gold = mix(vec3(1.25, 0.86, 0.38), ink(0.06), 0.30);
        vec3 N = n;
        float stone = 0.0, metal = 1.0, id = seed, bright = 1.0, edge = 0.0, note = 0.0;
        vec3 v = vec3(0.0);
        if (what < 1.5) {
            float s = gGrain * (what > 0.5 ? 2.4 : 1.0);
            for (int k = 0; k < 4; k++) {
                float on = clamp(gLevels - float(k), 0.0, 1.0) * smoothstep(0.22, 0.07, fine * s);
                if (on <= 0.0) break;
                vec3 c;
                v = jwCell(q * s + 0.31, c);
                vec3 a = abs(v);
                vec3 pr = vec3(a.x + a.y, a.y + a.z, a.z + a.x);
                float big = max(pr.x, max(pr.y, pr.z));
                float e = 1.0 - big;
                float claw = 0.13;
                if (e > claw) {
                    vec3 sg = vec3(v.x < 0.0 ? -1.0 : 1.0, v.y < 0.0 ? -1.0 : 1.0, v.z < 0.0 ? -1.0 : 1.0);
                    // Girdle facets lean out along the cell's own faces, the star facets by its corners, the table lies flat.
                    vec3 lean = pr.x >= big ? vec3(1.0, 1.0, 0.0) : (pr.y >= big ? vec3(0.0, 1.0, 1.0) : vec3(1.0, 0.0, 1.0));
                    vec3 star = a.x > a.y && a.x > a.z ? vec3(1.0, 0.0, 0.0) : (a.y > a.z ? vec3(0.0, 1.0, 0.0) : vec3(0.0, 0.0, 1.0));
                    float mid = e < 0.36 ? 1.0 : (e < 0.56 ? 0.55 : 0.0);
                    vec3 l = (mid > 0.8 ? lean * 0.7071 : star) * sg;
                    l -= n * dot(l, n);
                    N = normalize(n + gTip * mid * 1.3 * l);
                    stone = on;
                    metal = 0.0;
                    id = jwHash(mod(c, 24.0) + 3.0 * float(k));
                    edge = smoothstep(0.05 + 1.5 * fine * s, 0.0, min(abs(e - claw), min(abs(e - 0.36), abs(e - 0.56)) * 1.6));
                    break;
                }
                // The claws are rounded; then on to the smaller stones set in them.
                bright = 0.55 + 0.45 * smoothstep(0.0, 0.5 * claw, abs(e - 0.5 * claw));
                s *= 3.1;
            }
        } else if (what > 1.5) {
            stone = 1.0; metal = 0.0; id = fract(seed * 7.0 + 0.35 * jwHash(floor(3.0 * n + 0.5)));
            v = n * 0.4;
        }
        note = sndChroma(floor(id * 11.99));
        note = note * note * gHere;
        // One mirror look and one through the stone, off its far facets.
        float ndv = clamp(-dot(N, rd), 0.0, 1.0);
        float fr = 0.06 + 0.94 * pow(1.0 - ndv, 5.0);
        vec3 back = refract(rd, N, 0.45);
        vec3 far_ = v + back * 0.9;
        vec3 fa = abs(far_);
        vec3 fm = fa.x < fa.y && fa.x < fa.z ? vec3(0.0, 1.0, 1.0) : (fa.y < fa.z ? vec3(1.0, 0.0, 1.0) : vec3(1.0, 1.0, 0.0));
        fm *= vec3(far_.x < 0.0 ? -1.0 : 1.0, far_.y < 0.0 ? -1.0 : 1.0, far_.z < 0.0 ? -1.0 : 1.0) * 0.7071;
        vec3 hall = JW_TAU * floor(q / JW_TAU + 0.5) - q;
        vec3 L = normalize(hall + 0.6 * vec3(0.3, 1.0, -0.4));
        vec3 body = ink(id * 0.62 + 0.02);
        vec3 c = vec3(0.0);
        for (int k = 0; k < 2; k++) {
            vec3 w = k == 0 ? reflect(rd, N) : reflect(back, fm);
            vec3 f = jwFire(w);
            c += k == 0 ? f * mix(vec3(fr), gold * (0.35 + 0.65 * fr), metal) * (metal > 0.5 ? 1.3 : 1.0)
                        : f * mix(vec3(0.55), body * 1.3, 0.25 + 0.75 * gDeep) * stone * (1.0 - fr);
        }
        float dif = max(dot(N, L), 0.0);
        float lit = 1.6 / (1.0 + 0.10 * dot(hall, hall)) + 0.7 / (1.0 + 0.05 * t * t / (gRoom * gRoom));
        c *= 0.35 + 0.65 * lit;
        c += mix(body, gold, metal) * (0.03 + 0.42 * dif * lit + 0.12 * ndv * ndv * lit) * bright;
        c += body * stone * (0.10 + (1.3 * note + 1.8 * wave) * gFireUp * (0.4 + 0.6 * ndv));
        c += gold * metal * wave * 0.5;
        float sp = max(dot(reflect(rd, N), L), 0.0);
        c += vec3(1.0, 0.95, 0.86) * ((0.5 + 1.6 * gGlint) * pow(sp, 40.0) + edge * (0.18 + 0.9 * gGlint) * (0.3 + 0.7 * dif));
        if (what > 1.5) c = c * 0.7 + body * (0.15 + 0.7 * ndv * ndv * (0.3 + 0.9 * kick * gFireUp + 0.5 * note)) + ink(id * 0.62 + 0.55) * 0.55 * sqr(1.0 - ndv);
        float close = clamp(1.0 - 0.012 * used, 0.35, 1.0);
        c *= close;
        float fog = exp(-gAir * t * t);
        float a = mix(1.0, what > 0.5 ? 1.0 : mix(0.92, 0.16 + 0.5 * fr + 0.3 * note + 0.4 * edge, stone), gGlass);
        // Seen through glass, the halls behind lie deeper.
        c *= 1.0 + 0.35 * gGlass * float(lay);
        col += see * a * mix(haze, c, fog);
        see *= 1.0 - a;
        lay++;
        if (see < 0.05 || lay > 3) { see = 0.0; break; }
        t += (2.0 * gThick + 0.12) * gRoom / max(abs(dot(n, rd)), 0.25);
        used = 0.0;
    }
    col += see * haze;
    col *= 1.0 - 0.20 * smoothstep(0.7, 2.0, length(uv));
    col = max(mix(vec3(dot(col, vec3(0.299, 0.587, 0.114))), col, 1.25), 0.0);
    col = 1.0 - exp(-col * (1.6 + 0.2 * col));
    fragColor = vec4(grade(col), 1.0);
}

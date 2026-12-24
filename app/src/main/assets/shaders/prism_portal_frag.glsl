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

// Prism Portal: hall after hall, each entered through a door that is a polygon turning inside a polygon.
//
// Fractal family: whirls (pursuit polygons), and whirls in the corners that whirls leave over.
//
// THE DOOR. Mark a point the same way along every side of a polygon and join the points: a smaller polygon, turned a
// little, and a triangle left over in each corner. Do it again inside. Six of these set one behind another are a door.
// Each triangle is cut by the same rule, and so are the triangles that leaves. Where the point sits half way the cut
// is Sierpinski's gasket, near a corner it is a spiral of blades; the music slides it from one to the other.
// THE HALLS have six, four, five or three walls in turn, and every wall has shafts of its own that end in another sky.
// THE KEY flies ahead: eight cut triangles joined at their corners, that open and shut (Fuller's jitterbug).
// THE CHAMBER, the drop: a door opens out of the key itself and swallows the hall. Inside is a dodecahedron with a
// shaft in every face, and the key, grown great, in the middle.
// All walls are planes and are met exactly; nothing is marched in small steps.
//
// ---- audio ------------------------------------------------------------------
//
//   bass         turns the doors: every polygon a little further in the one before; opens the key
//   kick         a ring of light runs out from the key, down every shaft
//   snare        slides the cut in all panes toward the gasket and back
//   mids         bend the way ahead and stir the liquid behind the glass
//   notes        light the panes, every cut its own note
//   hats         part the light in the edges into colours
//   bars         carry us on, about two to a hall
//   build        a stage to every bar: shafts deepen, the key opens, the chamber shows in it as a growing door
//   drop         through the key into the chamber
//   section      the colours
//
// ---- controls ---------------------------------------------------------------
//
//   PULSE    Strike        how far bass, kick and snare move it
//   TEXTURE  Cuts          bare plates .. cut within cut within cut
//   FLOW     Winding       a straight still way .. a winding one, the cuts wavy, the liquid in full stir
//   TONE     Glass         dark clear glass of one colour .. thick bright enamel of many
//   BUILD    Turn          doors that hardly turn, narrow blades .. doors turned half way, gaskets
//   SPACE    Depth         flat reliefs close by .. long shafts in wide halls
//
// Formula slides the cut from blades to gasket, Morph opens the key, Warp stirs, Turbulence shakes the way, Spawn and
// Fractal cut deeper, Front and Back layer size the key and light the far skies, Shadow darkens the shafts, Escape
// colour runs the hue along the cuts, Detail is how many cuts and doors are followed.
//
// Written from scratch; no code was taken from any published shader.

#define PP_TAU 6.2831853
#define PP_PI 3.14159265
#define PP_INKS 12
#define PP_DOORS 6
#define PP_WALK 20
#define PP_SHAFT 6
#define PP_CUTS 9
#define PP_LAYERS 5
#define PP_WIDE 1.75

vec3 gInk[PP_INKS];
float gRho;       // how much smaller each polygon of a door is
float gHall;      // length of a hall
float gStep;      // depth of one step of a door
float gLong;      // hall and door together
float gBend;
float gSway;
float gShaftT;    // where the point sits on a side, in the shafts
float gShaftD;
float gCut;       // and in the panes
float gFine;
float gLine;
float gFan;
float gStir;
float gWave;
float gHues;
float gTide;
float gPx;
float gGlass;
float gRing;
float gRingOn;
float gLive;

mat2 turn(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }
vec2 arm(float a) { return vec2(cos(a), sin(a)); }
float hash1(float n) { return fract(sin(n * 12.9898) * 43758.5453); }

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0), c = max(1.0 - abs(x - 8.0 - k), 0.0);
    a.x += max(x - 11.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}

/** Where the middle of the way lies at depth z. */
vec2 path(float z) {
    return gBend * vec2(sin(0.31 * z) + 0.4 * sin(0.73 * z + 1.0), 0.8 * cos(0.27 * z + 0.6) + 0.35 * sin(0.61 * z)) +
        gSway * 0.12 * vec2(sin(1.9 * z + 2.0 * gTide), cos(1.7 * z - 2.3 * gTide));
}

/** The point on a side that makes each polygon rho the size of the last, and the turn that goes with it. */
vec2 pursuit(float n, float rho, float hand) {
    float a = PP_TAU / n;
    float u = min((1.0 - rho * rho) / (2.0 * (1.0 - cos(a))), 0.2499);
    float t = 0.5 - 0.5 * sqrt(1.0 - 4.0 * u);
    if (hand < 0.0) t = 1.0 - t;
    return vec2(t, atan(t * sin(a), 1.0 - t + t * cos(a)));
}

/** How far to the wall of a straight shaft with n sides, corners c from its axis; the wall's outward normal. */
float wallAt(vec2 o, vec2 d, float n, float c, float rot, out vec2 N, out float side) {
    float a = PP_TAU / n, in_ = c * cos(0.5 * a), best = 1e5;
    mat2 m = turn(-a);
    vec2 k = arm(rot + 0.5 * a);
    N = k;
    side = 0.0;
    for (int i = 0; i < 6; i++) {
        if (float(i) >= n) break;
        float g = dot(k, d);
        if (g > 1e-5) {
            float t = (in_ - dot(k, o)) / g;
            if (t < best) { best = t; N = k; side = float(i); }
        }
        k = m * k;
    }
    return max(best, 0.0);
}

/** Is q outside the polygon that pursuit t cuts in the one with corners c? Then A, B, C is the corner it lies in. */
bool blade(vec2 q, float n, float c, float rot, vec2 go, float rho, out vec2 A, out vec2 B, out vec2 C, out float which) {
    float a = PP_TAU / n;
    float best = -1e5;
    vec2 k = arm(rot + go.y + 0.5 * a);
    mat2 m = turn(-a);
    which = 0.0;
    for (int i = 0; i < 6; i++) {
        if (float(i) >= n) break;
        float g = dot(k, q);
        if (g > best) { best = g; which = float(i); }
        k = m * k;
    }
    B = c * arm(rot + (which + 1.0) * a);
    A = mix(c * arm(rot + which * a), B, go.x);
    C = mix(B, c * arm(rot + (which + 2.0) * a), go.x);
    return best > c * rho * cos(0.5 * a);
}

/** The liquid behind all glass: warp fed by warp, in bands. */
vec3 tide(vec2 q, float hue, float lift) {
    vec2 w = q;
    for (int i = 0; i < 3; i++) w += gStir * sin(w.yx * 1.7 + vec2(0.0, 2.1) * float(i) + vec2(1.0, -1.0) * gTide * (0.6 + 0.3 * float(i)));
    float s = 0.8 * w.x + 0.6 * w.y + 0.35 * sin(1.3 * w.y - w.x) - 0.5 * gTide;
    float e = abs(fract(s) - 0.5) * 2.0;
    float id = floor(s);
    return ink(hue + 0.05 * sin(2.4 * id) + 0.03 * w.x) * (0.05 + 0.30 * (1.0 - e) * (1.0 - e)) * lift
         + ink(hue + 0.16 + 0.05 * sin(1.7 * id)) * 0.62 * smoothstep(0.86, 0.99, e);
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    gLive = 1.0 - neonQuiet();
    float kick = min(neonKick(), 1.0) * gLive;
    float snare = min(sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)), 1.0) * gLive;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.3) * gLive;
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2) * gLive;
    float hats = max(neonSparkle(), 0.6 * clamp(sndLevel(SND_TREBLE_ATT), 0.0, 1.0) - 0.2) * gLive;
    float climb = SND_CLIMB, held = SND_IN_BUILD, drop = SND_IN_DROP;
    float phase = clamp(SND_BAR_PHASE, 0.0, 1.0);
    float bars = SND_BAR_COUNT + phase;
    float easy = bars - 0.10 * sin(PP_TAU * phase);

    float tone = 0.55 * (k3 - 0.5) + neonKeyTurn() + 0.19 * SND_SECTION_GLIDE + 0.04 * bars + 0.05 * held * climb;
    for (int i = 0; i < PP_INKS; i++) {
        float t = float(i) / float(PP_INKS) + tone;
        vec3 c = 0.5 + 0.5 * cos(PP_TAU * (vec3(0.02, 0.36, 0.64) + t));
        gInk[i] = neonPal(mix(c, c * c * 1.35, 0.7), t);
    }
    gTide = 0.32 * uSoundTimeSped.y;
    gStir = 0.10 + 0.75 * k2 + 0.10 * mids + 0.4 * neonFlow();
    gBend = (0.05 + 1.1 * k2) * (0.9 + 0.25 * mids);
    gSway = neonChaos();
    gWave = 0.16 * k2 * k2 + 0.10 * neonFlow();
    gHues = 0.45 + 1.1 * k3;
    float cutUp = 2.0 * k0 * snare;
    gRho = 0.885 - 0.05 * (k4 - 0.5) * 2.0 - 0.045 * k0 * (bass - 0.5);
    gShaftT = clamp(0.13 + 0.40 * (k4 - 0.25) * step(0.25, k4) + 0.10 * k0 * (bass - 0.5) + 0.07 * sin(0.7 * bars) + 0.12 * uFormula, 0.05, 0.5);
    gCut = clamp(0.20 + 0.30 * k4 * k4 + 0.09 * sin(0.45 * bars) + 0.05 * held * min(climb, 4.0) + 0.16 * cutUp + 0.25 * uFormula, 0.06, 0.5);
    gShaftD = (0.12 + 0.70 * k5 + 0.9 * k5 * k5 * k5) * (1.0 + 0.22 * held * min(climb, 4.0));
    gFine = 1.0 + 7.0 * k1 + 1.5 * uFractal + uSpawn;
    gLine = 0.010;
    gFan = 0.25 + 1.2 * hats;
    gGlass = k3;
    // The beat carries the ring outward and the kick only lights it, so it never runs backward as the hit rises.
    float beatAt = clamp(SND_BEAT_PHASE, 0.0, 1.0);
    gRing = 0.2 + 5.6 * beatAt;
    gRingOn = 2.2 * k0 * smoothstep(0.0, 0.6, kick) * smoothstep(1.0, 0.7, beatAt);
    gPx = 2.0 / (uResolution.y * max(uCamFocal, 0.2));

    gHall = 2.4 + 1.8 * k5;
    gStep = 0.10 + 0.16 * k5;
    gLong = gHall + gStep * float(PP_DOORS);

    // The way. We lean toward the walls inside a hall, and come back to the middle for the door.
    float go = 0.47 * easy + 0.04 * uSoundTimeSped.x + 0.12;
    float z0 = go * gLong;
    float here = fract(go) * gLong;
    float room = smoothstep(0.0, 0.35 * gHall, here) * smoothstep(gHall + 0.1, 0.62 * gHall, here);
    vec2 lean = vec2(sin(1.35 * bars + 0.6), 0.7 * cos(1.1 * bars)) * 0.52 * room;
    vec3 eye = vec3(path(z0) + lean, z0);
    float zk = z0 + 1.55 - 0.25 * uCamDolly;
    float gone = fract(zk / gLong) * gLong;
    float wide = smoothstep(-0.3, 0.3 * gHall, gone) * smoothstep(gHall + 0.2, 0.7 * gHall, gone);
    vec3 key = vec3(path(zk) + 0.42 * wide * vec2(cos(0.9 * bars), sin(1.25 * bars)), zk);
    float keySize = mix(0.30, 0.46, wide) * (1.0 + 0.25 * uFrontLayer);

    vec3 ta = mix(vec3(path(z0 + 2.4), z0 + 2.4), key, 0.35);
    vec3 fw = normalize(ta - eye);
    float yaw = 0.62 * room * sin(0.95 * bars + 0.4) * (1.0 - 0.6 * held);
    fw.xz = turn(yaw) * fw.xz;
    float roll = 0.35 * sin(0.5 * bars) + 0.5 * k2 * path(z0 + 1.0).x - 0.12 * lean.x;
    vec3 rt = normalize(cross(vec3(sin(roll), cos(roll), 0.0), fw));
    vec3 up = cross(fw, rt);
    mat3 look = mat3(rt, up, fw);
    vec3 look_ = uCamBasis * vec3(uv, uCamFocal);

    // The door in the key: closed in a verse, a little wider each bar of a build, all round us in the drop.
    vec3 kd = (key - eye) * look;
    vec2 at = kd.xy / max(kd.z, 0.2) * uCamFocal;
    float iris = 0.055 * held * climb * (1.0 + 0.3 * bass) + 3.4 * smoothstep(0.0, 1.0, drop) * drop;
    vec2 iq = uv - at * (1.0 - smoothstep(0.0, 0.7, drop));
    float ia = atan(iq.y, iq.x) + 0.5 * bars + 1.2 * drop;
    ia = abs(mod(ia, PP_TAU / 5.0) - PP_PI / 5.0);
    float edge = iris - length(iq) * cos(ia) / cos(PP_PI / 5.0) * (1.0 + 0.10 * cos(5.0 * ia));
    bool chamber = edge > 0.0 && iris > 0.001;

    vec3 ro = eye, rd;
    mat2 spin = turn(0.35 * bars);
    float bigR = 2.35 * (1.0 + 0.12 * k0 * (bass - 0.5)) * (0.70 + 0.60 * k5) + 0.25 * (1.0 - k5);
    if (chamber) {
        float az = 0.55 * bars, el = 0.45 * sin(0.8 * bars);
        ro = (1.35 + 0.35 * sin(0.65 * bars)) * (0.85 + 0.3 * k5) * vec3(cos(el) * sin(az), sin(el), cos(el) * cos(az));
        vec3 f = normalize(vec3(0.35 * sin(0.9 * bars), 0.3 * cos(0.7 * bars), 0.0) - ro);
        vec3 r = normalize(cross(vec3(sin(0.3 * bars), 1.0, 0.0), f));
        look = mat3(r, cross(f, r), f);
        key = vec3(0.0);
        keySize = (0.62 + 0.24 * k0 * (bass - 0.5)) * (1.0 + 0.25 * uFrontLayer);
    }
    rd = normalize(look * look_);
    if (abs(rd.z) < 1e-4) rd.z = 1e-4;

    // What the ray meets last: a pane (its corner A, B, C), a step's side, or a far sky.
    vec2 q = vec2(0.0), A = vec2(0.0), B = vec2(1.0, 0.0), C = vec2(0.0, 1.0);
    float kind = 0.0, hue = 0.0, name = 0.0, far = 0.0, deep = 0.0, size = 1.0;
    bool shaft = false;
    vec3 so = vec3(0.0), sd = vec3(0.0);
    float sn = 4.0, srot = 0.0, rotEnd = 0.0;

    if (chamber) {
        const float G = 1.6180340;
        float best = 1e5;
        vec3 N = vec3(0.0), X = vec3(1.0, 0.0, 0.0);
        for (int i = 0; i < 6; i++) {
            float s = i < 3 ? 1.0 : -1.0;
            int j = i % 3;
            vec3 e = j == 0 ? vec3(0.0, 1.0, 0.0) : j == 1 ? vec3(0.0, 0.0, 1.0) : vec3(1.0, 0.0, 0.0);
            vec3 b = j == 0 ? vec3(0.0, 0.0, 1.0) : j == 1 ? vec3(1.0, 0.0, 0.0) : vec3(0.0, 1.0, 0.0);
            vec3 k = (s * e + G * b) * 0.5257311;
            float g = dot(k, rd), sg = sign(g);
            float t = (bigR * sg - dot(k, ro)) / g;
            if (t < best) { best = t; N = k * sg; X = -e * s * sg; name = float(i) + (sg > 0.0 ? 0.0 : 6.0); }
        }
        far = best;
        X = normalize(X - N * dot(X, N));
        vec3 Y = cross(N, X), p = ro + rd * best;
        float r = bigR * 0.618034;
        so = vec3(dot(p, X), dot(p, Y), 0.0) / r;
        sd = vec3(dot(rd, X), dot(rd, Y), dot(rd, N)) / r;
        sn = 5.0;
        srot = PP_PI / 5.0;
        shaft = true;
        size = r;
        hue = 0.5 + 0.09 * mod(name, 3.0);
    } else {
        float id = floor(go), s = 0.0;
        float into = here - gHall;
        if (into > 0.0) s = min(floor(into / gStep) + 1.0, float(PP_DOORS));
        float way = sign(rd.z);
        float t = 0.0;
        int most = int(clamp(uSteps * 0.2, 9.0, float(PP_WALK)));
        kind = 2.0;
        float f, n = 4.0, c0 = 1.0, was = -1e5;
        vec2 pu = vec2(0.0), cz = vec2(0.0);
        for (int i = 0; i < PP_WALK; i++) {
            if (i >= most) break;
            if (id != was) {
                was = id;
                f = mod(id, 4.0);
                n = f < 0.5 ? 6.0 : f < 1.5 ? 4.0 : f < 2.5 ? 5.0 : 3.0;
                pu = pursuit(n, gRho, mod(id, 2.0) < 0.5 ? 1.0 : -1.0);
                c0 = PP_WIDE * (n < 3.5 ? 1.25 : n < 4.5 ? 1.12 : 1.0);
            }
            float c = c0 * pow(gRho, s), rot = PP_PI / n + 0.15 * id + s * pu.y;
            float za = id * gLong + (s > 0.5 ? gHall + (s - 1.0) * gStep : 0.0);
            float zb = id * gLong + gHall + s * gStep;
            // The end of the last stretch is the start of this one.
            if (i == 0) cz = path(way > 0.0 ? za : zb);
            vec2 cy = path(way > 0.0 ? zb : za);
            vec2 ca = way > 0.0 ? cz : cy, slope = ((way > 0.0 ? cy : cz) - ca) / (zb - za);
            cz = cy;
            vec3 p = ro + rd * t;
            if (i == 0) p.xy += ca + slope * (p.z - za) - path(p.z);
            vec2 o = p.xy - ca - slope * (p.z - za), d = rd.xy - slope * rd.z;
            float tz = ((way > 0.0 ? zb : za) - p.z) / rd.z;
            vec2 N;
            float side;
            float tw = wallAt(o, d, n, c, rot, N, side);
            hue = 0.29 * id;
            name = id * 7.0 + s;
            if (tw < tz) {
                t += tw;
                o += d * tw;
                vec2 T = vec2(-N.y, N.x);
                float u = dot(o, T), hu = c * sin(PP_PI / n);
                float zz = ro.z + rd.z * t - za;
                if (s < 0.5) {
                    float m = n > 4.5 ? 2.0 : 1.0;
                    float hv = 0.5 * gHall / m;
                    float pan = clamp(floor(zz / (2.0 * hv)), 0.0, m - 1.0);
                    so = vec3(u / hu, zz / hv - 2.0 * pan - 1.0, 0.0);
                    float hw = 0.5 * (hu + hv);
                    sd = vec3(dot(d, T) / hu, rd.z / hv, dot(d, N) / hw);
                    sn = 4.0;
                    srot = PP_PI / 4.0;
                    size = hw;
                    shaft = true;
                    name += 2.0 * side + pan;
                } else {
                    kind = 1.0;
                    q = vec2(u / hu, zz / gStep);
                    size = hu;
                }
                break;
            }
            t += max(tz, 0.0);
            o += d * tz;
            float next = s + way;
            if (next > float(PP_DOORS) + 0.5) { id += 1.0; s = 0.0; continue; }
            float which;
            bool plate;
            if (way > 0.0) plate = blade(o, n, c, rot, pu, gRho, A, B, C, which);
            else if (next < -0.5) {
                id -= 1.0;
                s = float(PP_DOORS);
                f = mod(id, 4.0);
                float b = f < 0.5 ? 6.0 : f < 1.5 ? 4.0 : f < 2.5 ? 5.0 : 3.0;
                plate = blade(o, n, c, rot, pursuit(n, 0.6, 1.0), 0.45, A, B, C, which);
                if (plate) { which += 0.5; hue += 0.1; }
            } else plate = false;
            if (plate) { q = o; kind = 0.0; name += 0.37 * which; hue += 0.045 * s + 0.03 * which; break; }
            if (next > -0.5) s = next;
        }
        far = t;
    }

    if (shaft) {
        // Down the shaft: the same rule, each polygon a step deeper.
        float hand = mod(name, 2.0) < 1.0 ? 1.0 : -1.0;
        float a = PP_TAU / sn;
        float t = hand > 0.0 ? gShaftT : 1.0 - gShaftT;
        float rho = sqrt(1.0 - 2.0 * t * (1.0 - t) * (1.0 - cos(a)));
        rho = max(rho, 0.5);
        vec2 pu = vec2(t, atan(t * sin(a), 1.0 - t + t * cos(a)));
        float c = 1.0 / cos(0.5 * a), rot = srot, dz = 0.34 * gShaftD, run = 0.0;
        kind = 2.0;
        for (int i = 0; i < PP_SHAFT; i++) {
            float which;
            deep = float(i);
            if (blade(so.xy, sn, c, rot, pu, rho, A, B, C, which)) { kind = 0.0; q = so.xy; name += 0.37 * which + 3.1 * deep; hue += 0.05 * deep + 0.04 * which; break; }
            c *= rho;
            rot += pu.y;
            vec2 N;
            float side, tz = dz / max(sd.z, 1e-4);
            float tw = wallAt(so.xy, sd.xy, sn, c, rot, N, side);
            if (tw < tz) {
                vec2 h = so.xy + sd.xy * tw;
                kind = 1.0;
                q = vec2(dot(h, vec2(-N.y, N.x)) / (c * sin(0.5 * a)), tw / tz);
                run += tw;
                hue += 0.05 * deep;
                size *= c;
                break;
            }
            so.xy += sd.xy * tz;
            run += tz;
            dz *= mix(1.0, rho, 0.7);
        }
        far += run;
        if (kind > 1.5) { q = sd.xy / max(sd.z, 0.05) * 0.5 + 0.7 * vec2(sin(name * 2.1), cos(name * 3.7)); A = so.xy / c; rotEnd = rot; hue += 0.42; }
    }

    // The key: eight triangles that turn as they part.
    float open_ = 0.5 + 0.5 * sin(0.9 * bars) + 0.7 * k0 * (bass - 0.5) + 0.8 * neonForm();
    open_ = clamp(mix(open_, 0.25 * climb, 0.7 * held), 0.0, 1.0);
    float hit[16];
    mat3 tumble = mat3(1.0);
    { vec2 c1 = arm(0.55 * bars), c2 = arm(0.35 * bars + 0.5);
      tumble = mat3(c1.x, 0.0, c1.y, 0.0, 1.0, 0.0, -c1.y, 0.0, c1.x) * mat3(1.0, 0.0, 0.0, 0.0, c2.x, c2.y, 0.0, -c2.y, c2.x); }
    vec3 ko = (ro - key) * tumble, kr = rd * tumble;
    float near2 = dot(cross(ko, kr), cross(ko, kr));
    bool about = near2 < 2.1 * keySize * keySize;
    float ph0 = PP_PI / 3.0 * (1.0 - open_), ph1 = PP_PI / 3.0 * open_;
    float e0 = 1.414 * keySize, e1 = 0.70 * keySize;
    for (int i = 0; i < 16; i++) {
        hit[i] = 1e5;
        if (!about) continue;
        vec3 sg = vec3((i & 1) == 0 ? 1.0 : -1.0, (i & 2) == 0 ? 1.0 : -1.0, (i & 4) == 0 ? 1.0 : -1.0);
        float D = i < 8 ? e0 * 0.8165 * cos(ph0) : e1 * 0.8165 * cos(ph1);
        float g = dot(sg, kr) * 0.57735;
        float t = (D - dot(sg, ko) * 0.57735) / (abs(g) < 1e-4 ? 1e-4 : g);
        vec3 p = ko + kr * t;
        if (t > 0.05 && dot(p, p) < 0.70 * (i < 8 ? e0 * e0 : e1 * e1) * 1.45) hit[i] = t;
    }

    vec3 col = vec3(0.0);
    float see = 1.0, last = 0.0;
    float cuts = clamp(uSteps / 14.0, 4.0, 9.0);
    for (int l = 0; l < PP_LAYERS; l++) {
        float t = far;
        int k = -1;
        if (about && l < PP_LAYERS - 1) for (int i = 0; i < 16; i++) if (hit[i] > last && hit[i] < t) { t = hit[i]; k = i; }
        vec2 q_ = q, A_ = A, B_ = B, C_ = C;
        float kind_ = kind, hue_ = hue, name_ = name, size_ = shaft ? size : 1.0, solid = 1.0, dark = 1.0, graze = 1.0;
        if (k >= 0) {
            last = t;
            vec3 sg = vec3((k & 1) == 0 ? 1.0 : -1.0, (k & 2) == 0 ? 1.0 : -1.0, (k & 4) == 0 ? 1.0 : -1.0);
            float par = sg.x * sg.y * sg.z;
            vec3 N = sg * 0.57735, X = normalize(vec3(sg.x, 0.0, 0.0) - N * 0.57735), Y = cross(N, X);
            vec3 p = ko + kr * t;
            q_ = vec2(dot(p, X), dot(p, Y));
            float R = (k < 8 ? e0 : e1) * 0.57735;
            float r = (PP_PI / 3.0 - (k < 8 ? ph0 : ph1)) * par;
            A_ = R * arm(r); B_ = R * arm(r + PP_TAU / 3.0); C_ = R * arm(r + 2.0 * PP_TAU / 3.0);
            if (max(max(dot(q_, -A_), dot(q_, -B_)), dot(q_, -C_)) > 0.5 * R * R) continue;
            graze = smoothstep(0.05, 0.24, abs(dot(N, kr)));
            kind_ = 0.0;
            hue_ = (chamber ? 0.95 : 0.29 * floor(go) + 0.5) + (k < 8 ? 0.0 : 0.22) + 0.05 * par;
            name_ = float(k) + 20.0;
            size_ = 1.0;
            solid = 0.0;
        } else {
            dark = exp(-0.085 * t) * (shaft ? mix(1.0, 1.0 / (1.0 + 0.35 * deep), 0.4 + 0.6 * uShadow) : 1.0);
        }
        vec3 wp = ro + rd * t;
        float wv = (length(wp - key) - gRing) * 1.6;
        float ring = gRingOn * exp(-wv * wv);
        float px = gPx * t / size_;

        // One rule cuts every pane: join the points on the sides, go on in the middle or in the corner left over.
        float lines = 0.0, depth_ = 0.0, corner = 0.0, id = name_, gap = 1e3, pick = 0.0, blade_ = -1.0;
        vec3 fan = vec3(0.0);
        vec2 slope_ = vec2(0.0);
        if (kind_ < 0.5) {
            float tt = gCut;
            float few = min(gFine, cuts), nest1 = smoothstep(2.0, 4.6, gFine), nest2 = smoothstep(5.6, 8.0, gFine);
            // the pane's own rim
            for (int i = 0; i < 3; i++) {
                vec2 a = i == 0 ? A_ : i == 1 ? B_ : C_, b = i == 0 ? B_ : i == 1 ? C_ : A_;
                vec2 u = normalize(b - a);
                float d = abs(u.x * (q_.y - a.y) - u.y * (q_.x - a.x));
                if (d < gap) { gap = d; slope_ = vec2(-u.y, u.x); }
            }
            float base = length(B_ - A_), seed0 = hash1(name_);
            float w0 = 0.013 * min(base * 1.2, 1.0) + 0.6 * px;
            fan = smoothstep(vec3(w0), vec3(0.0), abs(vec3(gap) - w0 * gFan * vec3(0.0, 0.55, 1.1))) * min(1.0, 1.3 * w0 / (w0 + px)) * 1.3;
            float narrow = min(base, min(length(C_ - B_), length(A_ - C_)));
            q_ += gWave * narrow * sin(q_.yx * 5.5 / (0.5 * (base + narrow)) + vec2(0.0, 1.9) + vec2(1.2, -1.0) * gTide + 2.0 * seed0);
            for (int i = 0; i < PP_CUTS; i++) {
                float on = clamp(few - float(i), 0.0, 1.0) * (corner < 0.5 ? 1.0 : corner < 1.5 ? nest1 : nest2);
                if (on <= 0.0) break;
                vec2 P = mix(A_, B_, tt), Q = mix(B_, C_, tt), R = mix(C_, A_, tt);
                float big = length(Q - P);
                on *= smoothstep(3.0, 9.0, big / px);
                if (on <= 0.0) break;
                vec2 a = normalize(Q - P), b = normalize(R - Q), c = normalize(P - R);
                float d1 = a.x * (q_.y - P.y) - a.y * (q_.x - P.x);
                float d2 = b.x * (q_.y - Q.y) - b.y * (q_.x - Q.x);
                float d3 = c.x * (q_.y - R.y) - c.y * (q_.x - R.x);
                float m1 = min(abs(d1), min(abs(d2), abs(d3)));
                float w = min(0.030 * big, 0.009 * min(base * 1.4, 1.0)) + 0.55 * px;
                fan = max(fan, on * (corner < 0.5 ? 1.0 / (1.0 + 0.12 * pick) : 0.45) * smoothstep(vec3(w), vec3(0.0), abs(vec3(m1) - w * gFan * vec3(0.0, 0.55, 1.1))) * min(1.0, 1.4 * (w - 0.55 * px) / px));
                if (m1 < gap) { gap = m1; slope_ = m1 == abs(d1) ? vec2(-a.y, a.x) : m1 == abs(d2) ? vec2(-b.y, b.x) : vec2(-c.y, c.x); }
                if (min(d1, min(d2, d3)) >= 0.0) { A_ = P; B_ = Q; C_ = R; depth_ += on; pick += 1.0; }
                else {
                    if (corner < 0.5) blade_ = pick;
                    corner += 1.0;
                    if (d1 < 0.0) { A_ = P; C_ = Q; id += 1.7; }
                    else if (d2 < 0.0) { A_ = Q; B_ = C_; C_ = R; id += 2.9; }
                    else { B_ = A_; A_ = R; C_ = P; id += 4.3; }
                    tt = 1.0 - tt;
                    id += 0.31 * depth_;
                }
            }
            if (k >= 0) solid = max(max(fan.x, fan.y), fan.z) + (pick > 2.5 ? 0.0 : corner > 0.5 ? 0.75 : 0.45);
            solid = clamp(solid, 0.0, 1.0) * graze;
        }

        float seed = hash1(floor(id * 10.0 + 0.5));
        float note = sndChroma(mod(floor(id * 3.0), 12.0));
        note *= note * gLive;
        // By turns enamel and clear glass, going inward: the old black and white whirl, in colour.
        float turnOf = mod(blade_ < 0.0 ? pick : blade_, 2.0);
        float t_ = hue_ + (k < 0 ? 0.17 : 0.30) * gHues * turnOf + 0.035 * depth_ + 0.05 * (seed - 0.5) + clamp(uEscapeColor, 0.0, 1.0) * 0.12 * (depth_ + corner);
        vec3 c;
        if (kind_ < 0.5) {
            // Every pane leans a little its own way, and its edge is ground.
            vec2 tip = 0.45 * arm(PP_TAU * seed) + slope_ * 0.9 * smoothstep(0.05, 0.0, gap / max(length(B_ - A_), 1e-3));
            float lamp = 0.5 + 0.5 * dot(normalize(vec3(tip, 1.0)), normalize(vec3(0.6 * sin(gTide), 0.6, 0.55)));
            float shine = pow(clamp(dot(normalize(vec3(tip + 1.6 * uv, 1.2)), normalize(vec3(0.5 * cos(gTide), 0.5, 1.0))), 0.0, 1.0), 18.0);
            vec3 body = ink(t_);
            float en = mix(turnOf * smoothstep(0.0, 0.5, gGlass), 1.0, smoothstep(0.6, 1.0, gGlass)) * (0.75 + 0.25 * seed);
            vec3 liquid = tide(q_ * size_ * 1.6 + 0.25 * tip + 0.5 * uv + 0.6 * vec2(seed), t_ + 0.08, 1.0);
            c = mix(liquid * (0.35 + 0.5 * gGlass), body * body * (0.06 + (0.35 + 1.0 * gGlass) * lamp * lamp), en);
            c += mix(body, vec3(1.0), 0.35) * shine * (0.25 + 0.35 * gGlass);
            c += ink(t_ + 0.05) * (1.1 * note + 1.0 * ring) * (0.35 + 0.65 * seed);
            vec3 lit = mix(ink(hue_ + 0.52 + 0.03 * depth_), vec3(1.0, 0.93, 0.80), 0.12);
            c = mix(c, vec3(0.0), 0.4 * clamp(fan.y, 0.0, 1.0));
            c += (fan * fan * vec3(1.0, 0.75, 1.0) * (0.10 + 0.40 * hats) + lit * fan.x * 0.70) * (0.75 + 1.3 * ring + 0.5 * hats);
        } else if (kind_ < 1.5) {
            // The side of a step: a band of light along its lip and rungs that crowd toward the corners.
            float r = abs(fract((q_.x * 0.5 + 0.5) * 12.0) - 0.5) * 2.0;
            c = tide(vec2(q_.x, q_.y * 0.4) * size_ * 1.4 + name_, hue_ + 0.30, 1.0) * (0.45 + 0.75 * q_.y);
            c += ink(hue_ + 0.36) * 0.30 * smoothstep(0.75, 0.95, r) * smoothstep(0.02, 0.006, px) * (1.0 - q_.y);
            c += ink(hue_ + 0.42) * (0.8 + 1.8 * ring) * smoothstep(0.86 - 3.0 * px, 1.0, q_.y);
        } else {
            // Another sky, with its own sun at the bottom of the shaft.
            float r = shaft ? length(A_) : length(rd.xy - normalize(vec3(path(z0 + 9.0) - path(z0), 9.0)).xy) * 6.0;
            float lr = log(max(r, 0.02));
            float fo = PP_TAU / max(sn, 3.0);
            float an = atan(rd.y, rd.x);
            if (shaft) an = atan(A_.y, A_.x) - rotEnd;
            an = abs(mod(an + 0.55 * lr, fo) - 0.5 * fo);
            float wave = lr + log(cos(an)) - 0.25 * gTide;
            float on_ = abs(fract(2.5 * wave) - 0.5) * 2.0;
            c = tide(q_ * 1.7, hue_, 1.0) * (0.5 + 0.5 * uBackLayer);
            c += ink(hue_ + 0.08 + 0.05 * floor(2.5 * wave)) * (1.25 * smoothstep(0.30, 0.95, on_) + 0.15) * exp(-0.4 * r);
            c += ink(hue_ + 0.16) * (0.75 + 0.6 * bass + 0.5 * uBackLayer) * exp(-7.0 * r * r) + ink(hue_ + 0.16) * 0.35 * ring;
        }
        if (k < 0) c = kind_ > 1.5 ? c : mix(ink(hue_ + 0.35) * 0.10, c, dark) * (chamber ? 0.62 : 0.85);
        col += see * solid * c;
        see *= 1.0 - solid;
        if (k < 0 || see < 0.03) break;
    }

    // Light hangs round the key, and burns along the rim of the door that opens from it.
    col += ink(chamber ? 0.0 : 0.29 * floor(go) + 0.55) * 0.03 * keySize * keySize / (near2 + 0.12 * keySize * keySize) * (0.6 + bass);
    float rim = smoothstep(0.045, 0.0, abs(edge)) * smoothstep(0.0, 0.05, iris) * (1.0 - smoothstep(0.75, 1.0, drop));
    col += (0.5 + 0.5 * cos(PP_TAU * (vec3(0.0, 0.33, 0.67) + 14.0 * edge))) * rim;
    col *= mix(1.0, neonGlow(), 0.7);
    fragColor = vec4(neonFinish(col, 1.45), 1.0);
}

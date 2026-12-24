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

// Prism Rosette: a rose window built like the light of a quasicrystal, with the sun behind it.
//
// Fractal family: ten-fold rings that follow each other by the golden ratio, each round of them the same rose again.
//
// THE ROSE. Shine a fine beam through a holmium-magnesium-zinc crystal and it falls as rings of ten spots, each ring
// 1.618 times the last and turned by half a spot, with the same rings again round every spot. Here the spots are
// lights, and round each stands tracery of stone: rounds that open into five-pointed foils and close again. New
// rings are always born in the heart and grow outward.
// THE NAVE. Three such roses stand one behind another in the end wall of a vaulted hall and turn against each other. The
// low sun comes through them, colours the air and lies as a carpet on the polished floor. The vault bears the same rose
// in blind stone. In front hangs the crystal, a dodecahedron, that bends what is seen through it.
// THE DROP. The hall flies apart, the wall is gone, and we fall through rose after rose with no stone round them.
//
// ---- audio ------------------------------------------------------------------
//
//   bass         opens the rounds and thins the stone
//   kick         a ring of light runs out from the heart, through all roses, air and floor
//   snare        turns every second ring on by a step, and it swings back
//   mids         turn the wheels against each other
//   notes        light the panes, each ring its own notes
//   pitch        says how far out the brightest ring stands
//   hats         sharpen the spots and their fringes
//   bars         bring up new rings from the heart
//   build        a stage to every bar: the wheels part, wind into a spiral, foils sharpen into stars, we draw near
//   drop         through the window and on, rose after rose
//   section      the colours
//
// ---- controls ---------------------------------------------------------------
//
//   PULSE    Strike        how far bass, kick and snare move it
//   TEXTURE  Tracery       one round of plain panes .. roses in roses in roses
//   FLOW     Wheels        still, straight wheels .. wheels that turn and wind into a spiral
//   TONE     Glass         pale glass and strong daylight .. deep burning colour
//   BUILD    Stone         thin wires round wide panes .. heavy stone cut into stars
//   SPACE    Depth         one flat window close by .. roses far behind each other in a long hall
//
// Formula goes from rounds to stars, Morph winds the wheels, Warp stirs the sky, Turbulence shakes the glass, Spawn and
// Fractal cut the tracery deeper, Front and Back layer size the crystal and light the sky, Shadow darkens the stone,
// Escape colour runs the hue inward, Detail is how finely air and tracery are followed.
//
// Written from scratch; no code was taken from any published shader.

#define RO_TAU 6.2831853
#define RO_INKS 12
#define RO_DEEP 4
#define RO_AIR 9
#define RO_LAYERS 4
#define RO_LOG 0.4812118    // log of the golden ratio
#define RO_FIRST 0.764      // where the outermost ring of a rose stands

vec3 gInk[RO_INKS];
float gFlow;
float gTurn;
float gWind;
float gOpen;      // how wide the rounds are
float gStar;      // 0 rounds, 1 stars
float gStone;
float gDeep;
float gTide;
float gStir;
float gRing;
float gRingOn;
float gFine;
float gLive;
float gLit;       // the ring the pitch lights
float gGlass;

// what the rose last found
float gLead;      // to the nearest stone
float gSpot;      // light of the spots
float gHue;
float gPane;
float gCuts;
vec2 gTilt;       // which way the stone leans
float gGap;       // 1 between the great rounds

mat2 turn(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }
float hash1(float n) { return fract(sin(n * 12.9898) * 43758.5453); }

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0), c = max(1.0 - abs(x - 8.0 - k), 0.0);
    a.x += max(x - 11.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}

/** The rose at p: rings of ten rounds, each ring the golden ratio on, and in every round the same again. px: a pixel. */
void rose(vec2 p, float px, float deep, float spin) {
    float size = 1.0, cuts = 0.0;
    mat2 J = mat2(1.0);
    gLead = 1e3; gSpot = 0.0; gHue = 0.0; gPane = 0.0; gCuts = 0.0; gGap = 0.0;
    gTilt = vec2(0.0);
    for (int i = 0; i < RO_DEEP; i++) {
        float on = clamp(deep - float(i), 0.0, 1.0);
        if (on <= 0.0) break;
        float r = max(length(p), 1e-4);
        float flow = i == 0 ? gFlow : 0.35 * float(i);
        float l = log(r / RO_FIRST) / RO_LOG - flow, m0 = floor(l);
        float an = atan(p.y, p.x);
        float best = 1e3, bestR = 1.0, name = 0.0, ring = 0.0;
        vec2 at = vec2(0.0);
        mat2 M = mat2(1.0);
        for (int j = 0; j < 2; j++) {
            float m = m0 + float(j);
            if (i > 0) m = min(m, floor(-flow) );
            float odd = mod(m, 2.0);
            float c = RO_FIRST * exp((m + flow) * RO_LOG), rad = 0.309 * c * gOpen;
            float a0 = 0.31415927 * odd + (odd < 0.5 ? 1.0 : -1.0) * (i == 0 ? spin : 0.6 * gTurn) + gWind * (m + flow);
            float k = floor((an - a0) / 0.62831853 + 0.5);
            float a = a0 + k * 0.62831853;
            float ca = cos(a), sa = sin(a);
            vec2 q = vec2(ca * p.x + sa * p.y, ca * p.y - sa * p.x) - vec2(c, 0.0);
            float d = length(q) / rad;
            if (d < best) { best = d; bestR = rad; at = q; M = mat2(ca, -sa, sa, ca); name = m * 10.0 + mod(k, 10.0); ring = m; }
        }
        float big = bestR * size;
        on *= smoothstep(2.0, 6.0, big / px);
        if (on <= 0.0) break;
        // The rim of a round, drawn in to five points as it becomes a star.
        float th = atan(at.y, -at.x);
        float foil = 1.0 - gStar * 0.30 * (1.0 - cos(5.0 * th)) * (0.7 + 0.3 * cos(5.0 * th));
        float e = (best - foil) * big;
        float w = gStone * (0.16 * big + 0.010) * on;
        float ld = abs(e) - w;
        vec2 out_ = J * (at * M / max(length(at), 1e-5)) ;
        if (ld < gLead) { gLead = ld; gTilt = (e > 0.0 ? 1.0 : -1.0) * out_ * clamp(abs(e) / max(w, 1e-5), 0.0, 1.0); }
        // The spot in its middle, with the fringes a round hole gives.
        float x = best * (7.0 + 5.0 * gFine) + 1e-3, s = sin(x) / x;
        float weight = on / (1.0 + 0.9 * float(i));
        gSpot += weight * s * s * exp(-0.35 * x) * smoothstep(0.7, 3.0, big / px) * (1.0 + 1.6 * exp(-3.0 * pow(ring + flow + gLit, 2.0)) * float(i == 0));
        gHue += on * (0.055 * (ring + flow * float(i == 0)) + 0.17 * float(i));
        gPane = gPane * 3.1 + name + 1.0;
        gCuts += on;
        if (best > foil) { gHue += 0.11 * on; gPane += 0.5; if (i == 0) gGap = 1.0; break; }
        J = J * transpose(M);
        p = at / bestR;
        size *= bestR;
    }
}

/** The sky behind it all: warp fed by warp, in bands. */
vec3 tide(vec2 q, float hue) {
    vec2 w = q;
    for (int i = 0; i < 3; i++) w += gStir * sin(w.yx * 1.6 + vec2(0.0, 2.1) * float(i) + vec2(1.0, -1.0) * gTide * (0.6 + 0.3 * float(i)));
    float s = 0.8 * length(w) + 0.3 * sin(w.x * 1.3 + w.y) - 0.4 * gTide;
    float e = abs(fract(s) - 0.5) * 2.0, id = floor(s);
    return ink(hue + 0.06 * sin(2.4 * id) + 0.03 * w.x) * (0.06 + 0.26 * (1.0 - e) * (1.0 - e)) + ink(hue + 0.13 + 0.05 * sin(1.7 * id)) * 0.5 * smoothstep(0.86, 0.99, e);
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
    float climb = SND_CLIMB, held = SND_IN_BUILD, drop = smoothstep(0.0, 1.0, SND_IN_DROP);
    float phase = clamp(SND_BAR_PHASE, 0.0, 1.0);
    float bars = SND_BAR_COUNT + phase;

    float tone = 0.45 * (k3 - 0.5) + neonKeyTurn() + 0.18 * SND_SECTION_GLIDE + 0.045 * bars + 0.05 * held * climb + 0.2 * drop;
    for (int i = 0; i < RO_INKS; i++) {
        float t = float(i) / float(RO_INKS) + tone;
        vec3 c = 0.5 + 0.5 * cos(RO_TAU * (vec3(0.10, 0.42, 0.72) + t));
        c = mix(c, c * c * 1.35, 0.4 + 0.6 * k3);
        gInk[i] = neonPal(mix(vec3(0.75, 0.80, 0.85), c, 0.45 + 0.55 * smoothstep(0.0, 0.6, k3)), t);
    }
    gTide = 0.30 * uSoundTimeSped.y;
    gStir = 0.20 + 0.45 * k2 + 0.10 * mids + 0.4 * neonFlow();
    gFlow = 0.30 * (bars - 0.12 * sin(RO_TAU * phase)) + 0.03 * uSoundTimeSped.x;
    gTurn = (0.02 + 0.30 * k2) * gTide + 0.314 * k0 * snare;
    gWind = 3.2 * max(k2 - 0.30, 0.0) * max(k2 - 0.30, 0.0) * (0.6 + 0.4 * sin(0.5 * bars)) + 0.10 * held * max(climb - 1.0, 0.0) + 0.5 * neonForm() + 0.12 * drop * sin(0.7 * bars);
    gOpen = clamp(0.94 + 0.22 * k0 * (bass - 0.5), 0.7, 1.06);
    gStar = clamp(0.30 + 0.35 * sin(0.55 * bars + 0.6) + 0.9 * (k4 - 0.5) + 0.14 * held * climb + uFormula + 0.25 * drop, 0.0, 1.0);
    gStone = (0.25 + 1.5 * k4) * (1.0 - 0.25 * k0 * (bass - 0.5)) * (1.0 - 0.45 * drop);
    gDeep = 1.0 + 3.0 * smoothstep(0.0, 0.9, k1) + 0.5 * uFractal + 0.5 * uSpawn;
    gDeep = min(gDeep, clamp(uSteps / 24.0, 2.0, 4.0));
    gFine = k1 + 0.5 * hats;
    // The beat carries the ring outward and the kick only lights it, so it never runs backward as the hit rises.
    float beat = clamp(SND_BEAT_PHASE, 0.0, 1.0);
    gRing = 0.05 + 2.9 * beat;
    gRingOn = 1.5 * k0 * smoothstep(0.0, 0.7, kick) * smoothstep(1.0, 0.65, beat);
    gLit = 0.4 + 3.0 * (1.0 - clamp(SND_PITCH_HEIGHT * 1.6, 0.0, 1.0));
    gGlass = 0.5 + k3;

    // The nave: the window at z = 0, the hall this side of it.
    float gap = (0.06 + 0.60 * k5) * (1.0 + 0.45 * held * min(climb, 4.0));
    float hall = 1.95 + 0.7 * k5 + 40.0 * drop * drop, ground = -1.12 - 30.0 * drop * drop;
    float narrow = clamp(uSceneView.x, 0.42, 1.0);
    float back = mix(2.55 + 0.80 * sin(0.60 * bars + 0.9), 2.75 - 0.27 * climb, held);
    back = mix(back * mix(1.45, 1.0, smoothstep(0.45, 1.0, narrow)) * (0.75 + 0.5 * k5), 1.6, drop) * (1.0 - 0.2 * uCamDolly);
    vec3 ro = vec3(1.15 * sin(0.47 * bars) * (1.0 - 0.6 * held), -0.35 + 0.50 * sin(0.73 * bars + 2.0), -back);
    vec3 ta = vec3(0.25 * sin(0.9 * bars), mix(0.12 + 0.28 * sin(0.8 * bars + 0.5), 0.1 + 0.1 * climb, held), 0.4);
    ro = mix(ro, vec3(0.5 * sin(0.8 * bars), 0.4 * cos(0.65 * bars), -back), drop);
    ta = mix(ta, vec3(0.35 * sin(0.55 * bars), 0.25 * sin(0.7 * bars), 1.0), drop);
    vec3 fw = normalize(ta - ro);
    float roll = 0.14 * sin(0.4 * bars) + 0.9 * drop * sin(0.35 * bars);
    vec3 rt = normalize(cross(vec3(sin(roll), cos(roll), 0.0), fw));
    vec3 up = cross(fw, rt);
    vec3 rd = normalize(mat3(rt, up, fw) * (uCamBasis * vec3(uv, uCamFocal * mix(0.85, 0.70, drop))));
    rd.z = abs(rd.z) < 1e-3 ? 1e-3 : rd.z;
    float px = 2.0 / (uResolution.y * max(uCamFocal, 0.2));
    vec3 sun = normalize(vec3(0.30 * sin(0.3 * bars), 0.42 + 0.12 * sin(0.37 * bars), 1.0));
    vec3 eye = ro, look = rd;

    vec3 col = vec3(0.0), see = vec3(1.0);

    // The crystal: twelve planes. It bends the ray, and takes a little of it.
    vec3 gem = mix(vec3(0.42 * sin(0.8 * bars + 1.0), 0.05 + 0.22 * sin(1.1 * bars), -1.15), ro + vec3(0.30 * sin(0.9 * bars), 0.2 * cos(1.2 * bars), 1.9), drop);
    float gemR = 0.24 * (1.0 + 0.4 * uFrontLayer + 0.5 * k0 * (bass - 0.5));
    vec2 g1 = vec2(cos(0.6 * bars), sin(0.6 * bars)), g2 = vec2(cos(0.43 * bars), sin(0.43 * bars));
    mat3 G = mat3(g1.x, 0.0, g1.y, 0.0, 1.0, 0.0, -g1.y, 0.0, g1.x) * mat3(1.0, 0.0, 0.0, 0.0, g2.x, g2.y, 0.0, -g2.y, g2.x);
    vec3 go = (ro - gem) * G, gd = rd * G;
    float near_ = -1e5, far_ = 1e5, second = -1e5;
    vec3 nIn = vec3(0.0), nOut = vec3(0.0);
    for (int i = 0; i < 6; i++) {
        float s = i < 3 ? 0.85065 : -0.85065;
        vec3 n = i % 3 == 0 ? vec3(0.0, 0.52573, s) : i % 3 == 1 ? vec3(0.52573, s, 0.0) : vec3(s, 0.0, 0.52573);
        float dn = dot(n, gd), on = dot(n, go);
        dn = abs(dn) < 1e-4 ? 1e-4 : dn;
        float a = (-gemR * sign(dn) - on) / dn, b = (gemR * sign(dn) - on) / dn;
        if (a > near_) { second = near_; near_ = a; nIn = -n * sign(dn); } else second = max(second, a);
        if (b < far_) { far_ = b; nOut = n * sign(dn); }
    }
    bool inGem = near_ < far_ && near_ > 0.0;
    if (inGem) {
        nIn = G * nIn; nOut = G * nOut;
        float c = clamp(-dot(nIn, rd), 0.0, 1.0);
        float edge = smoothstep(0.035, 0.0, min(near_ - second, far_ - near_));
        float shine = pow(max(dot(reflect(rd, nIn), normalize(vec3(0.3, 0.6, 0.8))), 0.0), 12.0);
        col += ink(0.55 + 0.35 * dot(nIn, vec3(0.6, 0.7, 0.2))) * (0.06 + 0.35 * pow(1.0 - c, 2.0) + 0.5 * shine + 0.12 * gRingOn) + vec3(1.0, 0.95, 0.9) * edge * (0.35 + 0.6 * hats);
        see *= mix(vec3(0.92), ink(0.60 + 0.3 * nOut.x), 0.35) * (1.0 - 0.6 * edge);
        ro += rd * near_;
        rd = normalize(rd - 0.32 * nIn - 0.32 * nOut * 0.9 + 0.25 * rd);
        rd.z = abs(rd.z) < 1e-3 ? 1e-3 : rd.z;
    }

    // One list of places where the ray, or the sunlight that reaches it, passes a rose.
    int air = int(clamp(uSteps * 0.11, 5.0, float(RO_AIR)));
    float grain = fract(52.9829189 * fract(dot(gl_FragCoord.xy, vec2(0.06711056, 0.00583715))));
    float stop_ = 1e4, went = inGem ? near_ : 0.0;
    int layer = 0, step_ = 0;
    // First what the ray meets before the window: floor or vault.
    float tw = rd.z > 0.0 ? -ro.z / rd.z : 1e5;
    float tf = rd.y < 0.0 ? (ground - ro.y) / rd.y : 1e5;
    float qa = dot(rd.xy, rd.xy), qb = dot(ro.xy, rd.xy), qc = dot(ro.xy, ro.xy) - hall * hall;
    float tv = (-qb + sqrt(max(qb * qb - qa * qc, 0.0))) / max(qa, 1e-5);
    float firstStop = min(tw, min(tf, tv));
    if (drop > 0.02) firstStop = min(firstStop, 6.0);
    bool wet = false, done = false;
    float mode = 0.0;                                  // 0 a rose, 1 light on the floor, 2 the vault
    if (tf < tw && tf < tv) mode = 1.0; else if (tv < tw) mode = 2.0;
    float grip = 0.0;
    for (int i = 0; i < RO_LAYERS + 2 + RO_AIR; i++) {
        vec2 q;
        float foot, deep = gDeep, spin = gTurn, zl = 0.0, t = 0.0, id = 0.0, fade = 1.0;
        vec3 p = vec3(0.0);
        bool haze = done;
        if (haze) {
            if (step_ >= air) break;
            // The air: how the light that crosses it here came through the window.
            t = firstStop * (float(step_) + 0.35 + 0.3 * grain) / float(air) + 0.02;
            p = eye + look * t;
            vec3 to = mix(sun, normalize(vec3(0.0, 0.0, 3.0) - p), drop);
            q = (p + to * max(-p.z + drop * 1.2, 0.0) / max(to.z, 0.2)).xy;
            deep = min(gDeep, 1.6);
            foot = 0.035;
            step_++;
        } else if (mode > 1.5) {
            p = ro + rd * tv;
            t = went + tv;
            float a = atan(p.x, p.y) * 1.909859;       // six bays round the vault
            float z = p.z / (0.52 * hall);
            q = vec2(fract(a + 0.5) - 0.5, fract(z) - 0.5) * 2.1;
            foot = px * t * 2.0;
            foot /= max(abs(dot(rd.xy, p.xy)) / hall, 0.15);
            id = floor(z) + 5.0 * floor(a + 0.5);
            spin = gTurn * (mod(id, 2.0) < 0.5 ? 1.0 : -1.0);
            deep = min(gDeep, 3.0);
        } else if (mode > 0.5) {
            p = ro + rd * tf;
            t = went + tf;
            q = (p + sun * max(-p.z, 0.0) / sun.z).xy;
            foot = 2.0 * px * t / max(abs(rd.y), 0.08) + 0.004;
        } else {
            // Rose after rose. In the hall they stand still; in the drop they come at us, for ever.
            float go_ = 0.70 * bars, fl = floor(go_), fr = go_ - fl;
            id = float(layer);
            zl = mix(gap * id, ro.z + (id + 1.0 - fr) * 1.15, drop);
            // In the drop each leans its own way, so we pass them on a slant.
            vec2 slant = drop * 0.42 * vec2(sin(2.1 * (id + fl) + 0.5), cos(1.6 * (id + fl)));
            float ahead = (zl - ro.z + dot(slant, ro.xy)) / max(rd.z - dot(slant, rd.xy), 0.05);
            t = went + ahead;
            p = ro + rd * ahead;
            float odd = mod(id + fl, 2.0);
            float big = mix(1.0 + 0.22 * id, 0.85 + 0.75 * odd, drop);
            vec2 off = drop * 0.60 * vec2(sin(1.7 * (id + fl)), cos(2.3 * (id + fl)));
            q = turn((mix(id * 0.157, 0.157 * odd, drop) + 0.3 * gTide * (0.3 + k2) * (odd - 0.5))) * (p.xy - off) / big;
            foot = px * t / big / max(rd.z, 0.2);
            spin = gTurn * (mix(mod(id, 2.0), odd, drop) < 0.5 ? 1.0 : -1.0);
            fade = mix(1.0, smoothstep(0.15, 0.9, ahead) * smoothstep(float(RO_LAYERS) * 1.15, float(RO_LAYERS) * 1.15 - 1.1, ahead), drop);
            deep = gDeep - 0.35 * id * (1.0 - drop);
        }
        q += neonChaos() * 0.03 * sin(q.yx * 9.0 + 3.0 * gTide);
        rose(q, foot, deep, spin);

        float r = length(q);
        float wv = (r - gRing) * 2.6;
        float ring = gRingOn * exp(-wv * wv);
        float note = sndChroma(mod(floor(gPane * 1.7), 12.0));
        note *= note * gLive;
        float hue = gHue + (mode > 1.5 && !haze ? 0.30 + 0.05 * sin(2.4 * id) : 0.05 * id) + clamp(uEscapeColor, 0.0, 1.0) * 0.15 * gCuts;
        float seed = hash1(floor(gPane * 7.0 + 0.5));
        vec3 glass = ink(hue + 0.10 * (seed - 0.5));
        float bare = smoothstep(-foot, foot, gLead);    // 1 on glass, 0 on stone

        if (haze) {
            float within = smoothstep(1.02 + 40.0 * drop, 0.98, r);
            float side = p.z > 0.0 ? drop : 1.0;
            vec3 beam = glass * (0.20 + 1.4 * gSpot + 0.8 * ring + 0.4 * note) * bare * within * side;
            grip = 0.46 * (0.7 + 0.6 * bass) * mix(1.0, 0.30, drop) * (1.0 - 0.10 * held * min(climb, 5.0));
            col += beam * grip * (0.4 + 0.6 * gGlass) * min(firstStop, 4.0) / float(air) * exp(-0.12 * t);
            continue;
        }

        // Stone, cut round: lit by the window beyond it, and at its edge.
        vec3 n = normalize(vec3(gTilt * 1.3, -0.8));
        float key = max(dot(n, normalize(vec3(0.5, 0.7, -0.6))), 0.0);
        vec3 rock = mix(vec3(0.80, 0.64, 0.50), ink(hue + 0.5), 0.40);
        rock = rock * rock * (0.05 + 0.80 * key * key) * (1.0 - 0.5 * uShadow * (1.0 - key)) + ink(hue + 0.08) * 0.55 * smoothstep(0.35, 1.0, length(gTilt)) * smoothstep(-0.02 - foot, 0.0, gLead) + ink(hue + 0.3) * 0.8 * ring;

        if (mode > 1.5) {
            // The vault: the same rose in blind stone, inlaid, dim; what light the floor throws up falls on it.
            vec3 inlay = glass * glass * (0.10 + 0.55 * gSpot + 0.9 * note + 0.9 * ring);
            vec2 b = abs(q) / 1.05;
            float rib = smoothstep(0.86, 0.90, max(b.x, b.y));
            vec3 c = mix(mix(rock * 0.7, inlay, bare), mix(vec3(0.5, 0.42, 0.36), ink(0.3), 0.5) * (0.10 + 0.30 * smoothstep(0.88, 0.93, max(b.x, b.y)) * smoothstep(1.0, 0.95, max(b.x, b.y))), rib);
            float nearW = exp(0.55 * min(p.z, 0.0));
            c *= (0.22 + 0.55 * nearW) * (0.7 + 0.6 * bass);
            c += ink(0.1 + 0.1 * p.z) * 0.10 * nearW;
            col += see * c;
            done = true;
            continue;
        }
        if (mode > 0.5) {
            // Polished floor: the window's light lies on it, and then it mirrors.
            float within = smoothstep(1.03, 0.97, r);
            vec3 carpet = glass * (0.10 + 1.1 * gSpot + 1.0 * note + 1.4 * ring) * bare * within;
            vec2 tile = abs(fract(p.xz * 1.6 * mat2(0.7071, -0.7071, 0.7071, 0.7071)) - 0.5);
            float joint = smoothstep(0.0, 0.012 + foot, 0.5 - max(tile.x, tile.y));
            float fres = pow(1.0 - clamp(-rd.y, 0.0, 1.0), 3.0);
            col += see * (carpet * (1.3 + 0.5 * bass) + ink(0.45) * 0.05) * mix(0.35, 1.0, joint);
            see *= (0.30 + 0.60 * fres) * mix(0.4, 1.0, joint);
            ro = p;
            rd = normalize(vec3(rd.x + 0.012 * sin(9.0 * p.x + 3.0 * gTide), -rd.y + 0.010 * sin(11.0 * p.z), rd.z));
            went = t;
            tw = rd.z > 0.0 ? -ro.z / rd.z : 1e5;
            qa = dot(rd.xy, rd.xy); qb = dot(ro.xy, rd.xy); qc = dot(ro.xy, ro.xy) - hall * hall;
            tv = (-qb + sqrt(max(qb * qb - qa * qc, 0.0))) / max(qa, 1e-5);
            mode = tv < tw ? 2.0 : 0.0;
            continue;
        }

        // A rose. Beyond its rim the first of them is wall.
        float rim = 1.0 + 60.0 * drop * drop;
        float wall = smoothstep(rim - foot, rim + foot, r);
        float hoop = smoothstep(0.045 + foot, 0.045, abs(r - rim));
        bool last = layer == RO_LAYERS - 1;
        float solid = 1.0 - bare;
        vec3 pane = glass * (0.10 + 0.22 * seed + 1.0 * note + 0.9 * ring);
        vec3 light = mix(glass, vec3(1.0, 0.96, 0.88), clamp(0.6 * gSpot, 0.0, 0.6)) * gSpot * (1.1 + 0.7 * hats);
        vec3 c = mix(pane * 0.55 + light, rock, solid);
        float block = mix(0.18 + 0.35 * seed * gGlass * 0.6, 1.0, solid);
        block = mix(block, 0.45 + 0.55 * solid, drop);
        float open_ = gGap * bare * drop;             // between the rounds there is nothing, and the next rose shows
        c *= 1.0 - 0.92 * open_;
        block *= 1.0 - open_;
        if (layer == 0) {
            vec3 blind = mix(rock * 0.9, mix(vec3(0.42, 0.34, 0.30), glass * glass, 0.55) * (0.05 + 0.28 * gSpot + 0.6 * note + 0.8 * ring), bare);
            c = mix(c, blind * (0.35 + 0.9 * exp(-1.2 * (r - rim))), wall);
            block = mix(block, 1.0, wall);
            vec3 band = mix(vec3(0.95, 0.72, 0.42), ink(0.2), 0.4);
            c = mix(c, band * (0.12 + 0.6 * pow(1.0 - abs(r - rim) / 0.05, 2.0)), hoop);
            block = mix(block, 1.0, hoop);
        }
        c *= mix(1.0 / (1.0 + 0.10 * id), 1.0, drop) * exp(-0.22 * drop * max(t - 0.8, 0.0));
        col += see * c * fade;
        see *= mix(vec3(1.0), mix(mix(vec3(1.0), glass * 1.15, 0.55 * min(gGlass, 1.2) * (1.0 - open_)), vec3(0.0), block), fade);
        layer++;
        if (layer >= RO_LAYERS || max(see.x, max(see.y, see.z)) < 0.02) {
            // The sky and the sun.
            vec2 s = (rd.xy / max(rd.z, 0.1) - sun.xy * (1.0 - drop)) * 1.4;
            float rs = dot(s, s);
            vec3 sky = tide(s * 1.5, 0.55) * (1.0 + 0.6 * uBackLayer) + mix(vec3(1.0, 0.85, 0.6), ink(0.05), 0.5) * (0.75 + 0.5 * bass) * exp(-2.4 * rs);
            col += see * sky;
            done = true;
        }
    }
    col *= mix(1.0, neonGlow(), 0.7);
    fragColor = vec4(neonFinish(col, 1.45), 1.0);
}

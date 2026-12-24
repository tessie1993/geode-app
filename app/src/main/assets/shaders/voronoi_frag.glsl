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

// Voronoi: ball within ball within ball, each a thick shell of glass chambers. A chamber is a cell of the sphere; some have a
// floor, and the floor is cut into cells again, and those again; some are open right through, and there you look into the
// hall behind, with its own walls of chambers and the next ball hanging in it.
//
// Fractal family: Voronoi by generations, with weights (the Apollonius diagram). A point belongs to the seed that is nearest
// once each seed's weight is taken off; where weights are equal the wall is straight, where they are not it bends into an
// arc. The weights glide, so cells swell, lean on their neighbours, are swallowed whole and are born again.
//
// ---- audio ------------------------------------------------------------------
//
//   spectrum   every chamber has a band of its own, which is its weight: a loud band swells it against its neighbours
//   bass       the light in the heart of the balls
//   kick       a ring of light runs from the open mouth round the ball, and on over the hall
//   snare      the lids of the small cells flash
//   hats       the corners where three walls meet
//   notes      every chamber has a note and fills with light when it sounds
//   mids       turn the balls inside one another
//   pitch      how high the lamp stands
//   build      each bar we sink toward the open mouth, and the floors are cut finer
//   drop       through the mouth: the walls of the chamber fly past, and we are in the hall inside, among walls that are
//              all arcs, round the next ball; other colours
//
// Morph sharpens the arcs, Warp winds the walls of the chambers, Turbulence makes the seeds stray, Spawn cuts more small
// cells, Fractal cuts deeper, Front layer thickens the frames, Back layer lights the hall, Detail sets the steps.
// Knobs: PULSE how the bands swell the cells; TEXTURE how many generations; FLOW how fast it turns and travels; TONE the
// hues, and from clear glass to milky; BUILD thin wires to heavy frames; SPACE thin shells to deep chambers.
//
// Cost: no field to march. A shell's seeds are found once where the ray enters it; after that the ray only measures against
// the few round its own chamber. Own code.

#define VO_TAU 6.2831853
#define VO_BALL 30          // chambers to a ball
#define VO_MOUTH 12         // the one that is open on every ball
#define VO_NEAR 14
#define VO_SEEDS 16
#define VO_GENS 3
/** Each ball is this much smaller than the one round it. */
#define VO_SHRINK 0.30

vec3 gInk[12];
float gLoose;
float gHeavy;
float gBands;
float gSway;
float gSwell;
float gT;
vec3 gMouth;

vec4 hash4(vec3 p) {
    vec4 q = fract(vec4(p.xyzx) * vec4(0.1031, 0.1030, 0.0973, 0.1099));
    q += dot(q, q.wzxy + 33.33);
    return fract((q.xxyz + q.yzzw) * q.zywx);
}

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    vec3 x = vec3(0.0, 4.0, 8.0) - fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x.x + k), 0.0), b = max(1.0 - abs(x.y + k), 0.0), c = max(1.0 - abs(x.z + k), 0.0);
    a.x += max(-x.z - 3.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}

float weigh(vec4 h) {
    return sin(VO_TAU * h.w + gSwell * (0.6 + 0.8 * h.z)) * gHeavy + gBands * (sndSpectrum(0.05 + 0.75 * h.z) - 0.35);
}

// ---- the chambers of a ball ----
vec4 gRound[VO_NEAR];       // the seeds round this chamber: where on the ball, and their weight
int gCount;
vec3 gBall[VO_BALL];         // where the seeds stand before they stray
vec4 gOwn;
vec3 gNext;                 // the seed across the nearest wall
vec4 gId;
bool gOpen;

vec3 onBall(int i) {
    float z = 1.0 - (2.0 * float(i) + 1.0) / float(VO_BALL);
    float a = 2.3999632 * float(i);
    return vec3(sqrt(1.0 - z * z) * vec2(cos(a), sin(a)), z);
}

/** Which chamber the direction n lies in, and which stand round it. */
void enter(vec3 n, float salt, float arcs) {
    vec4 all[VO_BALL];
    float near = 1.0e3;
    int best = 0;
    for (int i = 0; i < VO_BALL; i++) {
        vec3 s = gBall[i];
        // Those on the far side of the ball have no wall here.
        if (dot(n, s) < -0.25) { all[i] = vec4(-9.0); continue; }
        vec4 h = hash4(vec3(float(i) + 3.0, salt, 7.0));
        float w = 0.55 * arcs * weigh(h);
        if (i == VO_MOUTH) w = 0.10;
        else s = normalize(s + 0.62 * gLoose * sin(VO_TAU * h.xyz + gSway * (0.4 + h.yzx)));
        all[i] = vec4(s, w);
        float d = length(n - s) - w;
        if (d < near) { near = d; best = i; gId = h; }
    }
    gOwn = all[best];
    gOpen = best == VO_MOUTH || gId.y > 0.66;
    gCount = 0;
    for (int i = 0; i < VO_BALL; i++) {
        if (i == best || gCount >= VO_NEAR) continue;
        vec3 e = all[i].xyz - gOwn.xyz;
        if (dot(e, e) < 1.35) { gRound[gCount] = all[i]; gCount++; }
    }
}

/** From the direction n to the walls of its chamber: the nearest and the next, as parts of the radius; and the way inward. */
vec2 sides(vec3 n, out vec3 in_) {
    vec3 e = n - gOwn.xyz;
    float l = length(e) + 1.0e-5;
    vec3 n0 = e / l;
    l -= gOwn.w;
    float a = 1.0e3, b = 1.0e3;
    in_ = vec3(0.0);
    for (int k = 0; k < VO_NEAR; k++) {
        if (k >= gCount) break;
        vec3 f = n - gRound[k].xyz;
        float m = length(f) + 1.0e-5;
        vec3 g = f / m - n0;
        g -= n * dot(g, n);
        float q = length(g) + 1.0e-4;
        float d = (m - gRound[k].w - l) / max(q, 0.08);
        if (d < a) { b = a; a = d; in_ = g / q; gNext = gRound[k].xyz; } else if (d < b) b = d;
    }
    return vec2(a, b);
}

// ---- the small cells of a floor ----
vec3 gSeed[VO_SEEDS];
vec4 gWho;
int gBest;
int gMany;

void gather(vec2 p, float salt) {
    vec2 from = floor(p - 0.5) - 1.0;
    float near = 1.0e3;
    for (int k = 0; k < VO_SEEDS; k++) {
        vec2 cell = from + vec2(float(k & 3), float(k >> 2));
        vec4 h = hash4(vec3(cell + 171.0, salt));
        vec2 s = cell + 0.5 + gLoose * sin(VO_TAU * h.xy + gSway * (0.5 + h.zw));
        float w = weigh(h);
        gSeed[k] = vec3(s, w);
        float d = length(p - s) - w;
        if (d < near) { near = d; gBest = k; gWho = h; }
    }
    // Its own first, then only those near enough to share a wall with it.
    vec3 own = gSeed[gBest];
    gSeed[gBest] = gSeed[0];
    gSeed[0] = own;
    gMany = 1;
    for (int k = 1; k < VO_SEEDS; k++) {
        vec2 e = gSeed[k].xy - own.xy;
        if (dot(e, e) < 5.0) { gSeed[gMany] = gSeed[k]; gMany++; }
    }
    gBest = 0;
}

vec4 walls(vec2 p) {
    vec3 own = gSeed[gBest];
    vec2 e = p - own.xy;
    float l = length(e) + 1.0e-5;
    vec2 n0 = e / l;
    l -= own.z;
    float a = 1.0e3, b = 1.0e3;
    vec2 in_ = vec2(0.0, 1.0);
    for (int k = 1; k < VO_SEEDS; k++) {
        if (k >= gMany) break;
        vec2 f = p - gSeed[k].xy;
        float m = length(f) + 1.0e-5;
        vec2 g = f / m - n0;
        float q = length(g) + 1.0e-4;
        float d = (m - gSeed[k].z - l) / max(q, 0.06);
        if (d < a) { b = a; a = d; in_ = g / q; } else if (d < b) b = d;
    }
    return vec4(a, b, in_);
}

/** The smallest cells, those a wall is built of: no weights, so nine seeds are enough. As walls(), and who it is in gWho.z, x. */
vec4 brick(vec2 p, float salt) {
    vec2 c = floor(p), m = p - c, own = vec2(0.0);
    vec2 at_[9];
    float near = 9.0;
    for (int k = 0; k < 9; k++) {
        vec2 o = vec2(float(k % 3), float(k / 3)) - 1.0;
        vec4 h = hash4(vec3(c + o + 171.0, salt));
        vec2 s = o + 0.5 + gLoose * sin(VO_TAU * h.xy + gSway * (0.5 + h.zw)) - m;
        at_[k] = s;
        float d = dot(s, s);
        if (d < near) { near = d; own = s; gWho = h; }
    }
    float a = 9.0, b = 9.0;
    vec2 in_ = vec2(0.0, 1.0);
    for (int k = 0; k < 9; k++) {
        vec2 e = own - at_[k];
        float l = dot(e, e);
        if (l < 1.0e-5) continue;
        l = inversesqrt(l);
        float d = 0.5 * dot(at_[k] + own, -e) * l;
        if (d < a) { b = a; a = d; in_ = e * l; } else if (d < b) b = d;
    }
    return vec4(a, b, in_);
}

vec3 turnRound(vec3 p, vec3 axis, vec2 cs) {
    return p * cs.x + cross(axis, p) * cs.y + axis * dot(axis, p) * (1.0 - cs.x);
}

/** How much light a round bar gives back. */
vec3 bar(vec3 n, vec3 rd, vec3 lamp, vec3 dye) {
    vec3 e = reflect(rd, n);
    float shine = pow(max(dot(e, lamp), 0.0), 24.0);
    float sheen = smoothstep(0.1, 0.9, 0.5 + 0.5 * sin(5.0 * e.y + 3.0 * e.x + 1.0));
    return dye * (0.10 + 0.60 * max(dot(n, lamp), 0.0) + 0.55 * sheen * sheen) + (0.45 + 0.55 * dye) * shine * 0.9;
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    float awake = 1.0 - neonQuiet();
    float kick = min(neonKick(), 1.0) * awake;
    float snare = min(sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)), 1.0) * awake;
    float hat = min(neonSparkle(), 1.0) * awake;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2);
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2);
    float into = clamp(SND_BAR_PHASE, 0.0, 1.0);
    into = mix(into, smoothstep(0.0, 1.0, into), 0.6);
    float bars = SND_BAR_COUNT + into;
    float climb = min(SND_CLIMB, 5.0);
    float drop = SND_IN_DROP;
    float sect = SND_SECTION_GLIDE;
    float pace = 0.3 + 1.4 * k2;

    gT = 0.5 * (uSoundTimeSped.x + uSoundTimeSped.y);
    for (int i = 0; i < 12; i++) {
        float t = float(i) / 12.0;
        vec3 c = 0.5 + 0.5 * cos(VO_TAU * (vec3(0.0, 0.36, 0.62) + t));
        c = neonPal(mix(c, c * c * 1.4, 0.8), t);
        gInk[i] = c * 0.54 / (0.17 + dot(c, vec3(0.3, 0.59, 0.11)));
    }
    // Two hues at a time, and an accent.
    float tone = 0.40 * (k3 - 0.5) + 0.006 * bars + 0.03 * sect + 0.34;
    gSway = 0.45 * gT * pace;
    gSwell = 0.40 * gT * pace;
    gLoose = 0.24 + 0.09 * neonChaos();
    gHeavy = (0.22 + 0.12 * neonForm()) * (0.3 + 1.4 * k0);
    gBands = 0.40 * k0 * (0.6 + 0.8 * k0);
    for (int i = 0; i < VO_BALL; i++) gBall[i] = onBall(i);
    gMouth = gBall[VO_MOUTH];
    float frame = 0.030 * exp2(2.6 * (k4 - 0.5)) * (1.0 + 0.5 * uFrontLayer);
    float milk = clamp(2.0 * k3 - 0.6, 0.0, 1.0);
    float thick = 0.30 * exp2(1.6 * (k5 - 0.5));

    // ---- where we stand: in the hall round a ball, then through its mouth into the next ----
    float dive = drop * drop * (3.0 - 2.0 * drop);
    float level_ = 1.92 + 0.24 * sin(0.85 * bars + 0.4);
    level_ = mix(level_, 1.95 - 0.15 * climb, SND_IN_BUILD);
    float r = exp(mix(log(level_), log(min(level_ * VO_SHRINK, 0.93 * (1.0 - thick))), dive));
    // Which hall: the balls are counted inward.
    vec3 east = normalize(cross(gMouth, vec3(0.3, 1.0, 0.2))), north = cross(east, gMouth);
    float round_ = 0.42 * bars * pace;
    // Away from the mouth when we are free of the shell, before it when we are not.
    float free_ = smoothstep(0.10, 0.62, abs(log(r) + 0.18));
    float wide = free_ * (0.75 + 0.45 * sin(0.45 * bars + 1.0)) * mix(1.0, 0.45, SND_IN_BUILD);
    vec3 dir = normalize(cos(wide) * gMouth + sin(wide) * (cos(round_) * east + sin(round_) * north));
    vec3 ro = dir * r;
    vec3 aim = 0.62 * (r < 0.8 ? VO_SHRINK : 1.0) * free_ * (cos(0.9 * bars) * east + sin(0.7 * bars) * north);
    vec3 fw = normalize(aim - ro);
    float roll = 0.35 * bars * pace;
    vec3 rt = normalize(cross(cos(roll) * north + sin(roll) * east, fw)), up = cross(fw, rt);
    float focal = uCamFocal * mix(0.86, 0.80, dive) * (1.0 + 0.10 * uCamDolly);
    vec3 look = uCamBasis * vec3(uv, focal);
    vec3 rd = normalize(rt * look.x + up * look.y + fw * look.z);
    float px = 2.0 / uResolution.y / focal;

    float high = mix(0.5, clamp(SND_PITCH_HEIGHT, 0.0, 1.0), clamp(SND_PITCH_CONFIDENCE, 0.0, 1.0));
    vec3 lamp = normalize(-fw + 0.8 * rt * sin(0.6 * bars) + up * (0.2 + 1.0 * high));
    float front = 4.2 * (1.0 - sqrt(kick));
    float ringOn = smoothstep(0.0, 0.25, kick) * (1.0 - 0.75 * smoothstep(0.55, 1.0, kick)) * (0.4 + 1.2 * k0);
    int steps = int(clamp(uSteps / 10.0, 4.0, 10.0));

    vec3 col = vec3(0.0), thr = vec3(1.0), p = ro;
    float run = 0.0;
    int ball = 1;
    float R = 1.0;                      // the outer radius of the ball ahead of us
    if (r < 1.0 - thick) { ball = 2; R = VO_SHRINK; }
    bool inside = r <= 1.0 && r >= 1.0 - thick;
    bool floor_ = false;
    vec2 q = vec2(0.0), v = vec2(0.0);
    // In the hall behind the mouth the glass has another hue.
    float hueHere = tone + 0.09 * dive, other = 0.54 + 0.05 * dive + 0.40 * max(0.5 - k3, 0.0), accent = 0.80 - 0.45 * dive;
    float unit = 1.0, salt = 0.0, hue = hueHere, axis = 0.0;
    vec3 fromUp = vec3(0.0);

    for (int e = 0; e < 4; e++) {
        bool inward = true;
        float outer = R, seen = 0.0;
        bool started = e == 0 && inside;
        if (!started) {
            float b = dot(p, rd), pp = dot(p, p), d = b * b - pp + R * R;
            if (b < 0.0 && d > 0.0) seen = -b - sqrt(d);
            else {
                // Past the ball: the wall of the hall, which is the inside of the ball round this one.
                inward = false;
                outer = R / VO_SHRINK;
                float vault = outer * (1.0 - thick);
                seen = -b + sqrt(max(b * b - pp + vault * vault, 0.0));
            }
            p += rd * max(seen, 0.0);
            run += seen;
        }
        int which = inward ? ball : ball - 1;
        float inner = outer * (1.0 - thick), middle = outer * (1.0 - 0.62 * thick);
        // Each ball turns about the line of the mouths, against the one round it.
        float a = (0.16 * gT * pace + 0.12 * bars) * (which % 2 == 0 ? 1.0 : -1.0) + 1.7 * float(which);
        vec2 cs = vec2(cos(a), sin(a));
        p = turnRound(p, gMouth, cs);
        rd = turnRound(rd, gMouth, cs);
        vec3 lampHere = turnRound(lamp, gMouth, cs);
        vec3 n = normalize(p);
        enter(n, 11.0 + float(which), which > 1 ? 3.0 : 1.0);
        // One pair of hues for all, the deeper balls a shade on: the glass one, the frames the other.
        float base = hueHere - 0.035 * (float(which) - 1.0 - dive);
        float hueA = base + 0.07 * (gId.x - 0.5);
        vec3 glass = ink(hueA), metal = ink(base + other), spark = ink(base + accent);
        float loud = smoothstep(0.0, 0.70, sndSpectrum(0.05 + 0.75 * gId.z));
        float note = sndChroma(floor(gId.x * 12.0)) * awake;
        note *= note;
        float away = acos(clamp(dot(n, gMouth), -1.0, 1.0)) + (inward ? 0.0 : 1.6);
        float ring = exp(-6.0 * (away - front) * (away - front)) * ringOn;
        float far = exp(-0.16 * run / max(R, 0.3)) * (inward ? 1.0 : 1.0 + 0.7 * uBackLayer) * (1.0 + 0.45 * dive);
        float hp = px * run / outer;
        vec3 in_;
        vec2 w = sides(n, in_);
        if (!started) {
            float slant = max(abs(dot(rd, n)), 0.15);
            float soft = hp / slant;
            float edge = smoothstep(frame + soft, frame - soft, w.x);
            float x = clamp(w.x / frame, 0.0, 1.0);
            vec3 m = normalize((inward ? n : -n) * sqrt(max(1.0 - x * x, 0.02)) + in_ * x);
            vec3 c = bar(m, rd, lampHere, metal);
            c += metal * 2.2 * ring + (0.4 + spark) * exp(-(w.x + w.y) * 16.0) * hat;
            col += thr * edge * c * far;
            thr *= (1.0 - edge) * mix(0.35, 1.0, smoothstep(0.0, 0.10, w.x - frame));
            if (edge > 0.99) break;
        }
        // Through the chamber.
        int turns = 0;
        bool out_ = false, goesIn = inward;
        for (int bounce = 0; bounce < 3; bounce++) {
            float b = dot(p, rd), pp = dot(p, p);
            float stop = gOpen ? inner : middle, lid = gOpen ? outer : middle;
            // A chamber with a floor ends there, from whichever side we come.
            float tIn = 1.0e3, tOut = 1.0e3;
            float lo = inward ? stop : inner, hi = inward ? outer : lid;
            float d = b * b - pp + lo * lo;
            if (b < 0.0 && d > 0.0) tIn = max(-b - sqrt(d), 0.0);
            tOut = max(-b + sqrt(max(b * b - pp + hi * hi, 0.0)), 0.0);
            float most = min(tIn, tOut), t = 0.0, last = 0.0;
            bool hit = false;
            float size = 1.0;
            int most_ = max(thr.r, max(thr.g, thr.b)) > 0.35 ? steps : 4;
            for (int i = 0; i < steps; i++) {
                vec3 at = p + rd * t;
                size = length(at);
                n = at / size;
                w = sides(n, in_);
                float gap = (w.x - frame) * size, toward = -dot(rd, in_);
                if (gap < 0.003 * outer && toward > 0.0 && t > 0.0) {
                    t += clamp(gap / max(toward, 0.08), -last, 0.02 * outer);
                    hit = true;
                    break;
                }
                if (t >= most) break;
                if (i == most_ - 1) { hit = true; break; }
                last = max(gap, 0.012 * outer) / clamp(toward, 0.55, 1.0);
                last = min(last, most - t);
                t += last;
            }
            p += rd * t;
            run += t;
            if (!hit) {
                goesIn = tIn < tOut;
                floor_ = !gOpen && (inward ? goesIn : !goesIn);
                break;
            }
            // The wall: clear glass, lit from the hall behind it, with the lines of its depth.
            float x = (outer - length(p)) / (outer * thick);
            float face = clamp(-dot(rd, in_), 0.0, 1.0);
            // Terraces: the way down in steps, each a little fluted.
            vec3 along = cross(n, in_);
            float arch = 4.0 * x + 0.10 * sin(dot(n, along) * 34.0 + 6.0 * gId.w) + 0.6 * neonFlow() * sin(9.0 * dot(n, along) + gT);
            float fine = 0.5 + 0.5 * sin(arch * 31.416);
            float into_2 = fract(arch), soft2 = 4.0 * hp / thick;
            float line = smoothstep(0.05 + soft2, 0.02, abs(into_2 - 0.5)) * (1.0 - smoothstep(0.10, 0.35, soft2));
            float relief = mix(into_2 < 0.5 ? into_2 : into_2 - 1.0, 0.0, smoothstep(0.10, 0.35, soft2)) + 0.5;
            float warm = exp(-3.2 * (1.0 - x)) * (0.65 + 0.7 * bass + 0.5 * dive) + exp(-9.0 * x) * 0.30;
            float key = max(dot(in_, lampHere), 0.0);
            vec3 c = glass * (0.03 + 0.14 * milk + (0.10 + 0.26 * key + warm) * (0.30 + 0.75 * relief + 0.30 * fine * (1.0 - smoothstep(0.05, 0.15, soft2))) + 1.2 * ring) + spark * 0.8 * note;
            c *= mix(0.35, 1.0, smoothstep(0.0, 0.12, w.y - frame));
            // Seen from near, the wall is itself built of small cells.
            float cuts = 8.5, f2 = cuts * hp / max(face, 0.25);
            float close_ = bounce == 0 ? (1.0 - smoothstep(0.04, 0.14, f2)) * smoothstep(0.0, 0.3, k1 + 0.05) : 0.0;
            if (close_ > 0.0) {
                vec3 way = normalize(cross(gOwn.xyz, gNext));
                vec2 g = vec2(dot(n, way), x * thick) * cuts + vec2(20.0, 0.4);
                vec4 s = brick(g, 300.0 + floor(gId.w * 90.0));
                float rib = smoothstep(0.06 + f2, 0.06 - f2, s.x), h = s.x * 9.0;
                float step_ = smoothstep(0.70, 0.95, fract(h)) * smoothstep(0.12, 0.05, f2);
                float dome = smoothstep(0.0, 0.5, s.x), tilt = 0.5 + 0.5 * dot(s.zw, vec2(0.6, 0.8));
                float mine = smoothstep(0.0, 0.7, sndSpectrum(0.05 + 0.75 * gWho.z));
                vec3 cell = c * (0.40 + 0.55 * tilt + 0.50 * dome * (0.3 + mine) + 0.45 * step_) + ink(hueA + 0.10 * (gWho.x - 0.5)) * 0.10 * dome * mine;
                float ridge = 1.0 - clamp(s.x / 0.06, 0.0, 1.0);
                c = mix(c, mix(cell, metal * (0.12 + 0.55 * sqrt(ridge)) * (0.4 + warm + 0.4 * key), rib), close_);
                line *= 1.0 - 0.75 * close_;
            }
            c += metal * line * (0.22 + 0.45 * warm + 0.2 * loud);
            float grazing = 1.0 - face;
            float keep = (0.16 + 0.64 * grazing * grazing) * (1.0 - 0.5 * milk);
            col += thr * c * (1.0 - 0.6 * keep) * far * (0.90 + 0.70 * k0 * (2.0 * loud - 1.0));
            thr *= keep * mix(vec3(1.0), glass * 1.2, 0.35);
            rd = reflect(rd, in_);
            turns++;
            if (bounce == 2 || max(thr.r, max(thr.g, thr.b)) < 0.04) { out_ = true; break; }
        }
        if (out_) break;
        if (floor_) {
            // On to the floor, which is as good as flat: the small cells are measured in the plane that touches it.
            vec3 s = gOwn.xyz;
            vec3 a1 = normalize(cross(s, vec3(0.31, 0.2, 0.9))), a2 = cross(s, a1);
            float many = 4.6 * (1.0 + 0.5 * uSpawn);
            n = normalize(p);
            q = vec2(dot(n, a1), dot(n, a2)) * many + 0.5;
            float dn = max(abs(dot(rd, n)), 0.18);
            v = vec2(dot(rd, a1), dot(rd, a2)) / dn;
            unit = middle / many;
            salt = 40.0 + floor(gId.w * 900.0);
            hue = base;
            axis = far;
            fromUp = vec3(dot(lampHere, a1), dot(lampHere, a2), abs(dot(lampHere, n)));
            break;
        }
        // Out into a hall: light hangs in it, more the nearer we pass its heart.
        rd = turnRound(rd, gMouth, vec2(cs.x, -cs.y));
        p = turnRound(p, gMouth, vec2(cs.x, -cs.y));
        if (goesIn) { ball = which + 1; R = outer * VO_SHRINK; col += thr * ink(base) * (0.03 + 0.10 * bass) * (1.0 + uBackLayer); }
        else { ball = which; R = outer; }
        thr *= 0.86;
        if (max(thr.r, max(thr.g, thr.b)) < 0.04) break;
        if (e == 3) col += thr * ink(base) * 0.2;
    }

    // ---- the floor, cut and cut again ----
    if (floor_) {
        float cut = 1.35 + 0.35 * climb + 0.75 * drop + (k1 < 0.5 ? 2.6 : 2.4) * (k1 - 0.5) + uFractal;
        for (int g = 0; g < VO_GENS; g++) {
            float hp = px * run / unit;
            gather(q, salt);
            vec4 w = walls(q);
            float on = clamp(cut - float(g) + 1.0, 0.0, 1.0) * (1.0 - smoothstep(0.10, 0.28, hp));
            bool even = g % 2 == 0;
            vec3 glass = ink(hue + (even ? other : 0.0) + 0.06 * (gWho.x - 0.5)), metal = ink(hue + (even ? 0.0 : other));
            float loud = smoothstep(0.0, 0.70, sndSpectrum(0.05 + 0.75 * gWho.z));
            float note = sndChroma(floor(gWho.x * 12.0)) * awake;
            note *= note;
            float fat = 1.5 * frame;
            float edge = smoothstep(fat + hp, fat - hp, w.x) * on;
            float x = clamp(w.x / fat, 0.0, 1.0);
            vec3 n = vec3(w.zw * x, sqrt(max(1.0 - x * x, 0.02)));
            vec3 eye = normalize(vec3(v, -1.0));
            vec3 lamp2 = normalize(fromUp + vec3(0.0, 0.0, 0.2));
            vec3 c = bar(n, eye, lamp2, metal) + (0.4 + ink(hue + accent)) * exp(-(w.x + w.y) * 14.0) * hat * 0.7;
            col += thr * edge * c * axis;
            thr *= (1.0 - edge) * mix(1.0, mix(0.35, 1.0, smoothstep(0.0, 0.14, w.x - fat)), on);
            // Is this the last cut here? Some cells are left whole: a cut stone, its facets the steps of its own distance.
            float last = max(1.0 - clamp(cut - float(g), 0.0, 1.0), step(0.62, gWho.w));
            if (g == VO_GENS - 1) last = 1.0;
            last = max(last, smoothstep(0.05, 0.16, hp));
            if (last > 0.0) {
                float h = w.x * 7.0;
                float stair = floor(h) + smoothstep(0.75, 0.97, fract(h));
                float riser = smoothstep(0.70, 0.80, fract(h)) * smoothstep(1.0, 0.95, fract(h)) * smoothstep(0.12, 0.04, hp);
                vec3 m = normalize(vec3(-w.zw * (0.35 + 1.0 * riser), 1.0));
                float lit = max(dot(m, lamp2), 0.0);
                float shine = pow(max(dot(reflect(eye, m), lamp2), 0.0), 30.0);
                float heart = smoothstep(0.0, 0.55, w.x);
                vec3 st = glass * (0.10 + 0.10 * stair * (0.4 + 0.6 * loud) + 0.55 * lit * lit * (0.35 + 0.65 * heart) + 0.9 * note * heart + 0.35 * snare * snare);
                st += metal * riser * 0.30 + (0.5 + glass) * shine * 0.6;
                col += thr * last * st * axis;
                thr *= 1.0 - last;
            }
            if (max(thr.r, max(thr.g, thr.b)) < 0.03) break;
            // Down a shaft of its own to the next floor.
            float deep = 0.55 * (0.7 + 0.6 * gWho.w), at = 0.0, last_ = 0.0;
            for (int i = 0; i < 7; i++) {
                if (i > 0) w = walls(q);
                float gap = w.x - fat, toward = -dot(v, w.zw), s = length(v) + 1.0e-4;
                if (gap < 0.004 && toward > 0.0 && i > 0) {
                    q -= v * min(max(-gap, 0.0) / max(toward, 0.15 * s), last_);
                    float x2 = at / deep;
                    vec3 c2 = glass * (0.06 + 0.5 * max(dot(vec3(w.zw, 0.0), lamp2), 0.0) + 0.45 * exp(-5.0 * x2) + 0.6 * note);
                    col += thr * c2 * axis;
                    thr *= 0.0;
                    break;
                }
                if (at >= deep) break;
                last_ = min(max(gap, 0.02) / (s * clamp(toward / s, 0.6, 1.0)), deep - at);
                q += v * last_;
                at += last_;
            }
            if (thr.r + thr.g + thr.b <= 0.0) break;
            run += deep * unit;
            float grow = 2.6 * (0.8 + 0.6 * gWho.y) * (1.0 + 0.4 * uSpawn);
            float a = VO_TAU * gWho.z;
            mat2 m = mat2(cos(a), -sin(a), sin(a), cos(a));
            q = m * (q - gSeed[gBest].xy) * grow + 0.5;
            v = m * v;
            fromUp.xy = m * fromUp.xy;
            salt = floor(gWho.x * 811.0) + 97.0;
            unit /= grow;
        }
    }
    fragColor = vec4(neonFinish(col, 1.35), 1.0);
}

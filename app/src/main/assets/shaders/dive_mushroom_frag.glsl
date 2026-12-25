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

// Dive Mushroom: a slalom through a cathedral that was grown, not built.
//
// Fractal family: caps on caps, circles in circles.
//
// The giants stand in squares, their caps nearly touching: seen from below they are a fan vault, and the gills are its
// ribs. In every gap of the vault stands a lesser cap and in every gap of those a small one, as in a Descartes packing.
// Out of each cap grows a ring of caps, and out of each of those another. The gills fork in two each time the radius
// doubles, so they are as close at the rim as at the stem. On top every cap is a rose window: a disc of discs of discs.
// A cap has one number for its form, bell to plate to goblet, and it moves.
// THE DROP rolls the forest floor up into a well round the flight (the plane carried to a cylinder by the logarithm,
// which bends no angle), the caps turn over into goblets, and we fall down the middle past all the windows at once.
//
// ---- audio ------------------------------------------------------------------
//
//   bass       the caps breathe, bell to plate
//   kick       a pulse runs out through the threads in the ground and up through the gills
//   snare      the gills part, two for every one
//   notes      light the roses, one note to a cap
//   mids       sway the stems and turn the roses inside each other
//   hats       glint on the rims
//   build      a new storey of caps stands up on the caps with every bar, and we sink towards the ground
//   drop       the well
//   section    the colours
//
// ---- controls ---------------------------------------------------------------
//
//   PULSE Breath, TEXTURE Roses, FLOW Sway, TONE Spore colour, BUILD Growth, SPACE Hollow
//
// Speed runs the clocks. Morph swells the caps, Warp bends the wood, Turbulence roughs it, Spawn and Fractal raise the
// upper storeys, Front layer thickens the stems, Back layer lights the sky, Detail the length of the search.
//
// Written from scratch; no code was taken from any published shader.

#define DM_TAU 6.2831853
#define DM_STEPS 92
#define DM_INKS 16

vec3 gInk[DM_INKS];
vec3 gEye;
float gK;          // the bend of the ground: 0 a floor .. a closed well
vec2 gAxis;        // the middle of the well
float gBell;       // 1 bell, 0 plate, -1 goblet
float gStorey;     // how many storeys of caps stand on the caps
float gSwell;
float gSway;
float gTime;
float gStem;
float gShut;       // the giants fold shut while the ground rolls up past them
float gWave;
float gScrew;
vec2 gCalm;        // the wood sways, the lane we fly in does not

// what the field last met
float gPart;       // 0 ground, 1 stem, 2 cap from above, 3 gills
float gRho;        // how far out on the cap, 0..1
float gAng;
float gId;
float gLev;
float gRise;       // up the trumpet of the stem, 0 below .. 1 at the gills
float gMag;        // how much this cap is magnified
float gRib;        // how deep the gills are cut

mat2 turn(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile and to draw.
    float s = 16.0 * fract(t);
    vec4 x = s - vec4(0.0, 4.0, 8.0, 12.0);
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x.x - k), 0.0), b = max(1.0 - abs(x.y - k), 0.0), c = max(1.0 - abs(x.z - k), 0.0), d = max(1.0 - abs(x.w - k), 0.0);
    a.x += max(s - 15.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b
        + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c + mat4x3(gInk[12], gInk[13], gInk[14], gInk[15]) * d;
}

float smax(float a, float b, float k) { float h = max(k - abs(a - b), 0.0); return max(a, b) + h * h * 0.25 / k; }
float smin2(float a, float b, float k) { return -smax(-a, -b, k); }

float field(vec3 w) {
    // Roll the ground up. The logarithm keeps every angle, so a cap stays a cap.
    vec2 e = w.xy - gAxis;
    float rad = max(length(e), 1e-4);
    vec3 q = w;
    if (gK > 0.004) {
        q.x = gAxis.x + (atan(e.x, -e.y)) / gK;
        q.y = -log(rad * gK) / gK;
    }
    q.x += gScrew * (w.z - gEye.z);
    q.xz += gSway * vec2(sin(1.1 * q.y + 0.6 * w.z + gTime), cos(0.9 * q.y + 0.8 * gTime)) - gCalm;
    float best = q.y + 0.05 * sin(2.74889 * q.x + sin(1.9 * q.z)) * sin(2.3 * q.z);
    gPart = 0.0; gMag = 1.0; gLev = 0.0; gRho = 0.0; gAng = 0.0; gId = 0.0;
    // Giants, middling and small, each kind on its own squares: weighed all three at once, then met nearest first.
    vec2 g0 = 2.0 * floor(0.5 * q.xz + 0.5), g1 = 2.0 * floor(0.5 * q.xz) + 1.0;
    vec2 g2 = floor(0.5 * vec2(q.x + q.z - 1.0, q.x - q.z - 1.0) + 0.5);
    vec3 cx = vec3(g0.x, g1.x, g2.x + g2.y + 1.0), cz = vec3(g0.y, g1.y, g2.x - g2.y);
    // The well closes on itself after eight giants.
    const vec3 KIND = vec3(0.5, 7.5, 14.5);
    vec3 ids = fract(sin(mod(mod(cx, 16.0) + KIND, 64.0) * 12.9898 + mod(cz + KIND, 64.0) * 78.233) * 437.585), ids2 = fract(ids * 37.7);
    vec3 Rs = (vec3(0.80 * gShut, 0.42, 0.17) + vec3(0.18 * gShut, 0.17, 0.15) * ids) * gSwell;
    vec3 Hs = vec3(2.15, 0.70, 0.22) + vec3(0.75, 0.55, 0.30) * ids2;
    vec3 dx = q.x - cx, dz = q.z - cz;
    vec3 bounds = max(sqrt(dx * dx + dz * dz) - 1.25 * Rs, q.y - Hs - 1.5 * Rs);
    for (int pick = 0; pick < 3; pick++) {
        float bound = min(bounds.x, min(bounds.y, bounds.z));
        if (bound > min(0.18, best)) { best = min(best, bound); break; }
        int kind = bound == bounds.x ? 0 : (bound == bounds.y ? 1 : 2);
        vec3 one = vec3(equal(ivec3(kind), ivec3(0, 1, 2)));
        bounds += 1e3 * one;
        float id = dot(ids, one), id2 = dot(ids2, one), R = dot(Rs, one), H = dot(Hs, one) / R, row = dot(cz, one);
        vec3 l = vec3(dot(dx, one), q.y, dot(dz, one)) / R;
        float r;
        float s = R;
        float key2 = id;
        for (int lev = 0; lev < 3; lev++) {
            float grown = lev == 0 ? 1.0 : kind == 0 ? 0.6 + 0.4 * smoothstep(0.2, 1.6, gStorey) : smoothstep(0.0, 1.0, gStorey - float(lev) + 1.0 + 0.5 * (id2 - 0.5));
            if (grown < 0.02) break;
            s *= grown; l /= grown;
            r = length(l.xz);
            float a = atan(l.z, l.x);
            float n = lev == 0 ? (kind == 2 ? 6.0 : 5.0) : 5.0;
            float turned = 6.3 * key2 + 0.12 * gTime * (key2 - 0.5);
            float bell = gBell * (0.75 + 0.5 * id2) + gWave * sin(1.1 * row + 0.9 * gTime) - (kind == 1 ? 0.25 * float(lev) : 0.0);
            float edge = 1.0 + 0.055 * cos(n * (a - turned) + DM_TAU * 0.5);
            float x = r / edge;
            float hat = 0.55 * bell * (1.0 - x * x);
            float upper = l.y - H - hat - 0.10 * (1.0 - x * x);
            float lower = H + hat - 0.09 * (1.0 - x * x) - l.y + gRib * cos(20.0 * a) * x * (1.0 - x);
            float cap = smax(max(upper, lower) / sqrt(1.0 + 1.3 * bell * bell), (r - edge) * 0.92, 0.07);
            float st = r - (0.085 + (lev == 0 ? 0.0 : 0.05) + 0.012 * sin(3.0 * a + 7.0 * l.y)) * gStem - 0.42 * exp(4.2 * min(l.y - H, 0.0));
            float stem = max(st * 0.75, l.y - H - 0.5 * hat);
            if (lev > 0) stem = max(stem, -l.y - 0.05);
            float d = smin2(cap, stem, 0.10) * s;
            if (d < best) {
                best = d;
                gRise = smoothstep(H - 1.25, H - 0.45, l.y);
                gPart = l.y > H + hat ? 2.0 : 3.0;
                gRho = x; gAng = a; gId = key2; gLev = float(lev) + (kind == 0 ? 0.0 : 0.5 * float(kind)); gMag = s;
            }
            if (lev == 2 || (kind == 0 && lev == 1)) break;
            // Out on the cap, one of its own children: n mirrors about the stem.
            float w1 = DM_TAU / n;
            float b = a - turned;
            float k = floor(b / w1 + 0.5);
            b -= k * w1;
            const float OUT = 0.60;
            vec3 m = vec3(r * cos(b) - OUT, l.y - H - 0.55 * bell * (1.0 - OUT * OUT), r * sin(b));
            m.xy = turn(0.30 * bell + 0.12) * m.xy;
            float SMALL = 0.36;
            if (kind == 0) {
                // The giants carry theirs as shelves, winding up the stem.
                const float STEP = 0.34;
                float j = min(floor(l.y / STEP), floor((H - 0.75) / STEP));
                b = a - 2.4 * j - 6.3 * id;
                b -= DM_TAU * floor(b / DM_TAU + 0.5);
                m = vec3(r * cos(b) - 0.20, l.y - (j + 0.35) * STEP, r * sin(b));
                m.xy = turn(0.25) * m.xy;
                SMALL = 0.17 + 0.07 * fract(7.7 * id + 0.37 * j);
                k = j;
            }
            l = m / SMALL;
            s *= SMALL;
            H = kind == 0 ? 0.25 : 0.95;
            key2 = fract(key2 * 7.13 + 0.217 * mod(k, n));
            // The child, or anything on it, is no nearer than what is found.
            float room = max(length(l.xz) - 1.25, l.y - H - 1.5) * s;
            if (room > min(0.12, best)) { best = min(best, room); break; }
        }
    }
    // Back from the forest laid flat to the world: how far the logarithm lets us go.
    float bk = gK > 0.004 ? rad * (1.0 - exp(-gK * max(best, 0.0) * 0.9)) + min(best, 0.0) * rad * gK : best;
    // Nothing grows higher than this, so the middle of the well can be crossed in one step.
    if (gK > 0.004) bk = max(bk, exp(-gK * 3.7) / gK - rad);
    return max(bk * 0.72, 0.16 - length(w - gEye));
}

/** A rose window: a disc holding a ring of discs and one in the middle, each of them holding the same. x light, y hue, z lead. */
vec3 rose(vec2 q, float foot, float fine, float seed) {
    float lead = 0.0, hue = 0.0, s = 1.0, glow = 0.0;
    float n = 5.0 + floor(3.0 * fract(seed * 5.7));
    for (int i = 0; i < 4; i++) {
        float r = length(q);
        float wide = foot / s;
        lead = max(lead, smoothstep(0.045 + 1.5 * wide, 0.012, abs(r - 0.95)) * smoothstep(0.45, 0.10, wide));
        glow = mix(glow, (1.0 - 0.75 * r * r), smoothstep(0.7, 0.2, wide));
        if (float(i) > fine || wide > 0.5) break;
        float sn = sin(DM_TAU * 0.5 / n);
        float rs = sn / (1.0 + sn);
        float a = atan(q.y, q.x) + (seed - 0.5) * 0.7 * gTime + float(i);
        float w = DM_TAU / n;
        float k = floor(a / w + 0.5);
        a -= k * w;
        vec2 b = r * vec2(cos(a), sin(a)) - vec2(1.0 - rs, 0.0);
        float rc = 1.0 - 2.0 * rs;
        if (r < rc) { q = q / rc; s *= rc; hue += 0.42; }
        else if (dot(b, b) < rs * rs) { q = b / rs; s *= rs; hue += 0.07; }
        else { glow *= 0.12; break; }
        n = i == 0 ? 6.0 : 5.0;
    }
    return vec3(glow, hue, lead);
}

/** The one field that flows through ground, wood and sky. */
vec2 flow(vec3 p) {
    vec3 w = p;
    for (int i = 0; i < 3; i++) w += 0.55 * sin(w.yzx * (1.3 + 0.5 * float(i)) + vec3(0.0, 1.9, 4.0) + (i == 1 ? -0.17 : 0.21) * gTime);
    return vec2(0.7 * w.x + 0.5 * w.y - 0.6 * w.z, 0.5 * w.y + 0.4 * w.z);
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    float live = 1.0 - neonQuiet();
    float kick = min(neonKick(), 1.0) * live;
    float snare = min(sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)), 1.0) * live;
    float hat = min(neonSparkle(), 1.0) * live;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2) * live;
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2) * live;
    float bt = uSoundTimeSped.x, mt = uSoundTimeSped.y;
    float held = SND_IN_BUILD, climb = SND_CLIMB, open_ = SND_IN_DROP;
    float sect = SND_SECTION_GLIDE;
    gTime = 0.6 * bt + 0.6 * mt;

    float tone = 0.8 * (k3 - 0.5) + 0.02 + 0.19 * sect + 0.05 * held * climb + 0.33 * open_ + 0.012 * mt;
    for (int i = 0; i < DM_INKS; i++) {
        float x = float(i) / float(DM_INKS);
        // Three neighbouring hues and, a third of the way round, the one that answers them.
        float t = tone + 0.13 * sin(DM_TAU * x) + 0.42 * smoothstep(0.32, 0.46, x) * smoothstep(0.84, 0.70, x);
        vec3 c = 0.5 + 0.5 * cos(DM_TAU * (vec3(0.0, 0.35, 0.62) + t));
        gInk[i] = neonPal(mix(c, c * c * 1.35, 0.7), t);
    }

    gSwell = (mix(0.50, 1.18, k4) + 0.16 + 0.16 * neonForm()) * (1.0 + 0.35 * k0 * (bass - 0.45));
    gBell = 0.75 + 0.35 * sin(0.33 * gTime) + 2.2 * k0 * (0.45 - bass);
    gBell = mix(gBell, -0.75 - 0.5 * k0 * (bass - 0.4), open_);
    gStorey = 0.05 + 2.7 * k4 * k4 + uSpawn + uFractal;
    gRib = 0.10 * k1 * k1 + 0.06 * neonChaos();
    gStorey += held * (0.45 * climb) + 1.3 * open_;
    gSway = 0.02 + 0.10 * k2 + 0.38 * k2 * k2 * k2 + 0.10 * mids * k2 + 0.15 * neonFlow();
    gShut = 1.0 - 0.75 * sin(3.14159 * clamp(open_, 0.0, 1.0));
    gWave = 0.75 * open_;
    gStem = 1.0 + 0.6 * uFrontLayer;
    gK = DM_TAU / 16.0 * smoothstep(0.0, 0.92, open_);
    gScrew = 0.22 * open_ * (2.0 * k2);

    // The way: a slalom between the stems, leaning into every curve.
    float go = 0.42 * bt + 0.20 * mt + 2.6 * open_ + 0.35 * uCamDolly;
    float zc = go;
    float amp = 0.30;
    float low = mix(1.35 + 0.42 * sin(0.9 * go + 0.6), 1.05 - 0.13 * climb, held);
    float w = 3.14159265;
    vec3 ro = vec3(0.5 + amp * cos(w * zc), low, zc);
    float lean = -0.45 * cos(w * zc) * (1.0 - open_);
    float yaw = -amp * 0.55 * sin(w * zc + 0.5) * (1.0 - 0.6 * open_) + 0.35 * sin(0.55 * go) * (1.0 - open_) + 0.3 * clamp(uCamPos.x, -1.0, 1.0);
    float pitch = 0.16 + 0.24 * sin(0.7 * go + 2.2);
    pitch = mix(pitch, -0.12 + 0.13 * climb, held);
    pitch = mix(pitch, 0.10 * sin(0.8 * gTime), open_);
    gAxis = vec2(0.5, 1.0 / max(gK, 1e-3));
    // Falling down the well we swing about its middle.
    vec2 mid = gAxis + 0.35 * vec2(sin(0.7 * gTime), cos(0.9 * gTime));
    ro.xy = mix(ro.xy, vec2(mid.x, min(mid.y, 8.0)), open_ * open_);
    gEye = ro;
    gCalm = gSway * vec2(sin(1.1 * ro.y + 0.6 * ro.z + gTime), cos(0.9 * ro.y + 0.8 * gTime)) * (1.0 - open_);
    vec3 fw = vec3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch));
    vec3 rt = normalize(cross(vec3(sin(lean), cos(lean), 0.0), fw));
    vec3 up = cross(fw, rt);
    float narrow = clamp(uSceneView.x, 0.42, 1.0);
    float focal = uCamFocal * mix(0.72, 0.56, open_) * mix(0.85, 1.0, narrow) * exp2(-1.8 * (k5 - 0.5));
    vec3 rd = normalize(mat3(rt, up, fw) * (uCamBasis * vec3(uv, focal)));
    float px = 1.5 / (uResolution.y * max(focal, 0.2));

    float ringAt = 7.0 * (1.0 - kick);
    float ringOn = 2.0 * k0 * smoothstep(0.02, 0.3, kick);

    float t = 0.03;
    bool hit = false;
    int tap = 0, used = 0;
    vec3 n = vec3(0.0);
    float rise = 0.0;
    float part = 0.0, rho = 0.0, ang = 0.0, id = 0.0, lev = 0.0, mag = 1.0;
    vec3 glow = vec3(0.0);
    int most = int(clamp(uSteps * 0.9, 40.0, float(DM_STEPS)));
    float far = 13.0;
    for (int i = min(int(uLife), 0); i < DM_STEPS + 4; i++) {
        vec3 o = vec3(0.0);
        if (hit) o = 0.5773 * (2.0 * vec3(float(((tap + 3) >> 1) & 1), float((tap >> 1) & 1), float(tap & 1)) - 1.0);
        float d = field(ro + rd * t + o * max(0.8 * px * t, 0.0015));
        if (hit) {
            n += o * d;
            if (++tap == 4) break;
            continue;
        }
        used = i;
        if (d < 0.7 * px * t + 0.0005) {
            hit = true;
            rise = gRise; part = gPart; rho = gRho; ang = gAng; id = gId; lev = gLev; mag = gMag;
            continue;
        }
        if (gPart > 2.5) glow += ink(0.08 + 0.35 * id) * exp(-9.0 * d) * d * exp(-0.25 * t);
        if (i >= most || t > far) break;
        t += d;
    }

    vec3 col;
    // The air at the end of the nave: rose light, brighter where the forest thins.
    vec2 fl = flow(hit ? ro + rd * t : rd * 2.6);
    float ends = pow(max(dot(rd, vec3(0.0, 0.10, 0.995)), 0.0), 5.0);
    vec3 air = ink(0.50 + 0.08 * fl.x) * (0.030 + 0.05 * max(rd.y, 0.0)) + ink(0.62) * 0.22 * ends * (1.0 - 0.4 * open_);
    if (!hit) {
        vec3 rs = rose(fract(vec2(rd.x, rd.z) / (0.35 + abs(rd.y)) * 0.8 + 0.1 * fl) * 2.0 - 1.0, px * 4.0, 3.0, 0.3);
        float e = abs(fract(fl.x) - 0.5) * 2.0;
        col = air + ink(0.40 + 0.2 * rs.y) * (0.35 * rs.x + 0.5 * rs.z) * smoothstep(0.0, 0.5, abs(rd.y)) * (1.0 + uBackLayer);
        col += ink(0.75) * 0.25 * smoothstep(0.85, 1.0, e);
        col *= 1.0 + 1.2 * ends;
    } else {
        n = normalize(n + 1e-6);
        vec3 p = ro + rd * t;
        float foot = px * t / max(mag, 1e-3) / sqrt(max(-dot(n, rd), 0.12));
        float away = length(p - ro);
        float ring = ringOn * exp(-1.6 * (away - ringAt) * (away - ringAt));
        float note = sndChroma(floor(id * 12.0));
        note = note * note * live;
        float ndv = clamp(-dot(n, rd), 0.0, 1.0);
        vec3 key = normalize(vec3(0.35, 0.7, -0.35));
        if (gK > 0.004) key = normalize(vec3(gAxis - p.xy, -0.6));
        float lit = 0.5 + 0.5 * dot(n, key);
        lit *= lit;
        float ao = clamp(1.25 - float(used) / 62.0, 0.2, 1.0);
        float band = abs(fract(1.4 * fl.x) - 0.5) * 2.0;
        float hue = 0.10 + 0.38 * id + 0.06 * lev;
        vec3 c;
        if (part < 0.5) {
            // Ground: dark, and through it the threads that join them all.
            float v = 2.6 * fl.y + 0.4 * fl.x;
            float wv = 6.0 * px * t / max(ndv, 0.1);
            float th = smoothstep(0.16 + wv, 0.0, abs(fract(v) - 0.5)) * smoothstep(1.2, 0.3, wv) * 0.16 / (0.16 + wv);
            float th2 = smoothstep(0.22 + 3.0 * wv, 0.0, abs(fract(3.0 * v + fl.x) - 0.5)) * smoothstep(0.5, 0.1, wv) * 0.22 / (0.22 + 3.0 * wv);
            c = ink(0.55 + 0.1 * band) * (0.02 + 0.07 * lit) * (0.4 + 0.9 * band);
            c += ink(0.30 + 0.1 * fl.x) * th * (0.55 + 1.8 * ring);
            c += ink(0.42) * th2 * (0.22 + 0.6 * ring) * 2.0 * k1;
        } else if (part < 2.5) {
            vec3 rs = rose(rho * vec2(cos(ang), sin(ang)), foot, 0.5 + 5.0 * k1, id);
            vec3 skin = ink(hue + 0.04 * fl.x);
            c = skin * (0.08 + 0.55 * lit);
            vec3 pane = ink(hue + 0.18 + rs.y);
            c = mix(c, pane * rs.x * (0.35 + 0.45 * lit + 1.3 * note + 0.5 * open_), smoothstep(1.0, 0.85, rho) * min(0.35 + 1.3 * k1, 1.0));
            c += mix(ink(hue + 0.30), vec3(1.0, 0.92, 0.75), 0.35) * rs.z * (0.40 + 0.5 * hat);
        } else {
            // Gills: they fork each time the radius doubles.
            float lr = log2(max(rho, 0.02) * 32.0);
            float oct = floor(lr), fr = lr - oct;
            float base = 5.0 * exp2(oct) * (1.0 + 0.0 * snare);
            float g1 = abs(fract(base * ang / DM_TAU) - 0.5) * 2.0;
            float g2 = abs(fract(2.0 * base * ang / DM_TAU) - 0.5) * 2.0;
            g2 = mix(g2, abs(fract(4.0 * base * ang / DM_TAU) - 0.5) * 2.0, smoothstep(0.6, 1.0, k1));
            float g = mix(g1, max(1.0 - g2, 0.0) * 0.5 + 0.5 * g1, clamp(smoothstep(0.45, 1.0, fr) + 0.6 * snare, 0.0, 1.0));
            float per = foot * base * 1.4 / max(rho, 0.05) * 0.32;
            float seen = smoothstep(0.7, 0.15, per);
            float blade = mix(0.5, smoothstep(0.25, 0.95, g), seen * smoothstep(0.0, 0.35, k1));
            float fire = 0.30 + 0.9 * note + 1.4 * ring + 0.25 * bass;
            c = ink(hue + 0.30 - 0.22 * rho) * mix(0.10, 1.0, blade) * fire * (0.5 + 0.9 * (1.0 - rho));
            c += ink(hue + 0.12) * lit * 0.20;
            // Cross veins, closer and closer to the stem.
            float vein = abs(fract(2.0 * lr - 0.25 * gTime) - 0.5) * 2.0;
            c += ink(hue + 0.55) * smoothstep(0.86, 1.0, vein) * 0.45 * (1.0 - blade) * seen * 2.0 * k1;
            // Lower down the gills run together into the grain of the stem.
            float v = fract(3.0 * fl.x);
            vec3 wood = ink(hue + 0.50) * (0.05 + 0.45 * lit) * (0.45 + 0.55 * v);
            wood += ink(hue + 0.2) * smoothstep(0.75, 1.0, band) * (0.30 + 0.8 * ring);
            c = mix(wood, c, rise);
        }
        c += step(1.5, part) * mix(ink(hue + 0.35), vec3(1.0, 0.9, 0.75), 0.4) * smoothstep(0.90, 1.0, rho) * (0.30 + 0.8 * hat + ring);
        c += ink(hue + 0.25 + 0.3 * n.y) * pow(1.0 - ndv, 3.0) * (part < 0.5 ? 0.08 : 0.40);
        vec3 h = normalize(key - rd);
        c += vec3(1.0, 0.93, 0.85) * pow(max(dot(n, h), 0.0), 40.0) * 0.35 * step(1.5, part);
        c *= ao;
        float fog = exp(-0.018 * t * t * (1.0 - 0.55 * open_));
        col = mix(air * (1.0 + 0.8 * ends), c, fog);
    }
    col += glow * (0.29 + 0.49 * bass) * (1.0 - 0.85 * open_);
    col *= 1.0 - 0.15 * smoothstep(0.8, 2.0, length(uv));
    col = max(col, 0.0);
    col /= 1.0 + 0.40 * max(col.r, max(col.g, col.b));
    fragColor = vec4(neonFinish(col, 1.45 * neonGlow()), 1.0);
}

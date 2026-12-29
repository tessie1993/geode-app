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

// Dive Neon: a flight down one shaft of a city of light whose space is bent everywhere but where you are.
//
// Fractal family: conformal grids, a grid in every grid; the engineer's Smith chart in the round.
//
// Across the flight the city is a map of the complex plane. Round the eye it is always z itself, plain squares; further
// out it becomes z + a z^2 + b z^3 over (1 - p z)(1 - q z). Squares stay square however hard they are bent: walls that
// ran straight open like curtains round the points where the slope is nothing, and close into circles, all touching,
// round the poles. The numbers a, b, p, q change along the way, so every shaft wrings itself into the next.
// In every wall stands a portal ringed with light, and through it are the shafts beside ours, bent harder and harder.
// In some portals hangs a whole Smith chart, engraved, its lines doubling where the map draws them apart.
// THE DROP does it in three dimensions: all space is turned inside out about a point ahead of us that we never reach,
// every straight edge of the city becomes a ring through that point, and we fall into a flower of rings.
//
// ---- audio ------------------------------------------------------------------
//
//   bass       bends space harder: the poles come nearer and swell
//   kick       a charge runs down the rings, away from us
//   snare      the portals open and shut
//   notes      light the squares and the charts, one note to a portal
//   mids       wring the shaft and turn the charts
//   hats       sparks round the rings
//   build      first the square, then the cube, then one pole, then two: every bar one more term of the map
//   drop       the hub: the flower of rings
//   section    the colours
//
// ---- controls ---------------------------------------------------------------
//
//   PULSE Charge, TEXTURE Engraving, FLOW Wringing, TONE Gas, BUILD Portals, SPACE Curvature
//
// Speed runs the clocks. Morph adds to the square and the cube, Warp wrings the shaft, Turbulence jolts the rings, Spawn
// and Fractal hang more charts, Front layer thickens the rings, Back layer lights the end, Detail the search.
//
// Written from the mathematics; no code was taken from any published shader.

#define DN_TAU 6.2831853
#define DN_STEPS 92
#define DN_INKS 16

vec3 gInk[DN_INKS];
vec3 gEye;
float gTime;
float gA, gB, gP, gQ;      // how strong each term of the map is
float gHub;                // how far space is turned about the point ahead
float gWring;
float gWind;
float gWire;
float gPanes;
float gOpenP;
float gJolt;
float gId;
float gCore;               // how thick the light in a pole is
float gHubR;
float gOpenW;             // how wide the portals stand, in the drop

// what the field last met
float gKind;               // 0 the ring of a portal, 1 a wall, 2 a chart hung in a portal
vec2 gOn;                  // where on the pane, -1..1
float gDeep;               // how near a pole
float gSize;               // the cell's size in the world
float gWay;                // how far along the shaft

mat2 turn(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }
vec2 mul(vec2 a, vec2 b) { return vec2(a.x * b.x - a.y * b.y, a.x * b.y + a.y * b.x); }
vec2 inv(vec2 a) { return vec2(a.x, -a.y) / max(dot(a, a), 1e-6); }
float hash(vec3 p) { p = fract(mod(p, 64.0) * vec3(0.1571, 0.3713, 0.2917)); p += dot(p, p.zyx + 23.19); return fract((p.x + p.y) * p.z); }

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 16.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0), c = max(1.0 - abs(x - 8.0 - k), 0.0), d = max(1.0 - abs(x - 12.0 - k), 0.0);
    a.x += max(x - 15.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c + mat4x3(gInk[12], gInk[13], gInk[14], gInk[15]) * d;
}

/** The lane: where the middle of our shaft runs. */
vec2 lane(float z) { return vec2(1.5 * sin(0.19 * z), 1.1 * cos(0.23 * z)); }

float field(vec3 w) {
    vec3 p = w - gEye;
    // Space turned about a point ahead: k is how much smaller everything is there.
    float r2 = dot(p, p);
    float k = max(1.0 - 2.0 * gHub * p.z + gHub * gHub * r2, 1e-3);
    vec3 q = vec3(p.xy, p.z - gHub * r2) / k;
    q += gEye;
    float z = q.z;
    vec2 c = q.xy - lane(z);
    float tw = gWring * sin(0.33 * z + 0.4 * gTime) + gWind * (z - gEye.z);
    c = turn(tw) * c;
    // The map, and its slope.
    vec2 a = gA * vec2(cos(0.11 * z + 0.3 * gTime), 0.5 * sin(0.09 * z));
    vec2 b = gB * vec2(cos(0.08 * z), 0.4 * sin(0.10 * z + 0.2 * gTime));
    vec2 pp = gP * vec2(cos(0.12 * z - 0.35 * gTime), sin(0.12 * z - 0.35 * gTime));
    vec2 qq = gQ * -vec2(cos(0.12 * z - 0.30 * gTime), sin(0.12 * z - 0.30 * gTime));
    vec2 c2 = mul(c, c);
    vec2 num = c + mul(a, c2) + mul(b, mul(c2, c));
    vec2 dnum = vec2(1.0, 0.0) + 2.0 * mul(a, c) + 3.0 * mul(b, c2);
    vec2 e = vec2(1.0, 0.0) - mul(pp, c), f = vec2(1.0, 0.0) - mul(qq, c);
    vec2 ie = inv(e), jf = inv(f);
    vec2 g = mul(num, mul(ie, jf));
    vec2 dg = mul(dnum, mul(ie, jf)) + mul(g, mul(pp, ie) + mul(qq, jf));
    float m = max(length(dg), 0.05);
    // Towards a pole the squares crowd without end: there a core of light stands in their place.
    float near_ = min(length(e) / max(gP, 0.05), length(f) / max(gQ, 0.05));
    float hub = length(p - vec3(0.0, 0.0, 1.0 / max(gHub, 1e-3)));
    float D = clamp(1.6 * k / m, 0.12, 1.0);
    vec3 U = vec3(g + 1.0, z) * 0.5;
    vec3 cw = 2.0 * vec3(k / m, k / m, k);                   // one square of the map, in the world
    float rough = gJolt * sin(40.0 * U.x + 5.0 * gTime) * sin(37.0 * U.y) * sin(31.0 * U.z);
    float best = (near_ - gCore * (1.0 + 0.25 * sin(5.0 * z))) * k * 0.8;
    gKind = 3.0; gOn = vec2(z, near_ == length(f) / max(gQ, 0.05) ? atan(f.y, f.x) : atan(e.y, e.x)); gId = 0.5; gSize = gCore * k;
    float ball = hub - gHubR;
    if (ball < best) { best = ball; gKind = 4.0; gOn = vec2(atan(p.y, p.x), 0.0); gSize = gHubR; }
    gDeep = D; gWay = z;
    vec3 n = floor(U + 0.5);
    vec3 d = abs(U - n) * cw;
    vec3 l = 2.0 * (U - floor(U)) - 1.0;
    for (int fam = 0; fam < 2; fam++) {
        float dn = fam == 0 ? d.x : d.y;
        vec2 on = fam == 0 ? l.yz : l.xz;
        vec3 cell = fam == 0 ? vec3(n.x, floor(U.yz)) : vec3(floor(U.x), n.y, floor(U.z));
        float id = hash(cell + 11.0 * float(fam));
        float hole = clamp(0.52 + 0.24 * gOpenW, 0.26, 0.86) + (0.38 - 0.12 * abs(gOpenW)) * (0.5 - 0.5 * cos(DN_TAU * fract(id * 17.3 + gOpenP)));
        float rr = length(on);
        float half_ = 0.5 * min(cw.x, cw.z);
        float out_ = (hole - rr) * half_;
        float wall = max(dn - 0.022 * D, out_);
        // In some of the portals hangs a chart.
        float disc = id < gPanes ? max(dn - 0.008 * D, -out_) : 1e3;
        float ring = length(vec2(dn, out_)) - gWire * D * (1.0 + rough);
        float t = min(ring, min(wall, disc));
        if (t < best) {
            best = t;
            gKind = ring <= t ? 0.0 : (wall <= t ? 1.0 : 2.0);
            gOn = gKind > 1.5 ? on / hole : on; gId = id; gSize = half_;
        }
    }
    float ease = 0.72 / (1.0 + 0.5 * gWring);
    return max(best * ease, 0.30 - length(p));
}

float line(float d, float wide, float foot) { return smoothstep(wide + foot, max(wide - foot, 0.0), d) * min(1.0, 1.5 * wide / foot); }

/** A Smith chart on a square: w = (1 + z) / (1 - z), its lines thinned by the same rule as the city's. */
vec3 chart(vec2 z, float foot, float spin) {
    z = turn(spin) * z * 0.94;
    vec2 i = inv(vec2(1.0, 0.0) - z);
    vec2 w = mul(vec2(1.0, 0.0) + z, i);
    float m = 2.0 * dot(i, i);
    float s = log2(max(m, 0.1) * 0.34 * (0.25 + 0.75 * min(length(z - vec2(1.0, 0.0)), 1.0)));
    float o = floor(s), fr = s - o;
    vec2 v = w * exp2(-o);
    float per = m * exp2(-o) * foot;
    vec2 d1 = abs(fract(0.5 * v + 0.5) - 0.5) * 2.0, d2 = abs(fract(v + 0.5) - 0.5);
    float l1 = max(line(d1.x, 0.06, per), line(d1.y, 0.06, per));
    float l2 = max(line(d2.x, 0.035, per), line(d2.y, 0.035, per)) * (1.0 - fr);
    float seen = smoothstep(0.9, 0.2, per);
    return vec3(l1 * seen, l2 * seen, 0.5 + 0.5 * sin(3.14159 * v.x) * sin(3.14159 * v.y) * seen);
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
    gTime = 0.5 * bt + 0.7 * mt;

    float tone = 0.8 * (k3 - 0.5) + 0.94 + 0.17 * sect + 0.045 * held * climb - 0.20 * open_ + 0.012 * mt;
    for (int i = 0; i < DN_INKS; i++) {
        float x = float(i) / float(DN_INKS);
        float t = tone + 0.12 * sin(DN_TAU * x) + 0.40 * smoothstep(0.32, 0.46, x) * smoothstep(0.84, 0.70, x);
        vec3 c = 0.5 + 0.5 * cos(DN_TAU * (vec3(0.0, 0.34, 0.64) + t));
        gInk[i] = neonPal(mix(c, c * c * 1.35, 0.75), t);
    }

    // One more term with every bar of the build.
    float far_ = 1.7 * k5;
    float push = 1.0 + 0.7 * (2.0 * k0) * (bass - 0.42);
    float walk = 0.5 + 0.5 * sin(0.37 * bt + 0.4);
    gA = mix(0.10 + 0.40 * walk, 0.75 * smoothstep(0.0, 1.0, climb), held) + 0.3 * neonForm();
    gB = mix(0.02 + 0.16 * (1.0 - walk), 0.50 * smoothstep(1.0, 2.0, climb), held) + 0.2 * neonForm();
    gP = mix(0.10 + 0.34 * (1.0 - walk), 0.05 + 0.60 * smoothstep(2.0, 3.0, climb), held);
    gQ = mix(0.05, 0.05 + 0.60 * smoothstep(3.0, 4.0, climb), held);
    gA = mix(gA, 0.12, open_) * far_;
    gB = mix(gB, 0.05, open_) * far_ * 0.8;
    gP = min(mix(gP, 0.42, open_) * far_ * push, 0.95);
    gQ = min(mix(gQ, 0.36, open_) * far_ * push, 0.95);
    gHub = open_ * 0.27 * (0.55 + 0.45 * 2.0 * k5) * (1.0 + 0.25 * k0 * (bass - 0.4));
    gWring = 0.05 + 1.1 * k2 * k2 + 0.25 * mids * k2 + 0.6 * neonFlow();
    gWind = 0.16 * k2 * sin(0.21 * bt);
    gWire = (0.030 + 0.012 * k0 * kick) * (1.0 + 0.8 * uFrontLayer);
    gPanes = clamp(0.62 * k4 + 0.10 * held * min(climb, 4.0) * k4 + 0.25 * uSpawn + 0.25 * uFractal + 0.12 * open_ * k4, 0.0, 0.95);
    gOpenP = 0.045 * bt + 0.16 * k0 * snare;
    gCore = 0.16 * (1.0 + 0.8 * k0 * (bass - 0.4) + 0.5 * k0 * kick);
    gHubR = open_ * 0.62 * (1.0 + 0.5 * k0 * (bass - 0.4));
    gOpenW = 0.75 * open_ + 1.7 * (k4 - 0.5) * (1.0 - 0.6 * open_);
    gJolt = 0.6 * neonChaos();

    float go = 0.95 * bt + 0.35 * mt + 3.0 * open_ + 0.3 * uCamDolly;
    vec2 at = lane(go), next = lane(go + 1.6), after = lane(go + 3.0);
    vec3 ro = vec3(at, go);
    gEye = ro;
    vec3 fw = normalize(vec3(next - at, 1.6) + vec3(0.30 * sin(0.31 * go + 1.0), 0.24 * sin(0.43 * go), 0.0) * (1.0 - 0.8 * open_));
    fw = normalize(fw + vec3(0.25 * clamp(uCamPos.x, -1.0, 1.0), 0.0, 0.0));
    float lean = clamp(-0.9 * (after.x - 2.0 * next.x + at.x), -0.6, 0.6) + 0.35 * sin(0.23 * go) + 0.5 * open_ * sin(0.6 * gTime);
    vec3 rt = normalize(cross(vec3(sin(lean), cos(lean), 0.0), fw));
    vec3 up = cross(fw, rt);
    float narrow = clamp(uSceneView.x, 0.42, 1.0);
    float focal = uCamFocal * mix(0.62, 0.52, open_) * mix(0.85, 1.0, narrow);
    vec3 rd = normalize(mat3(rt, up, fw) * (uCamBasis * vec3(uv, focal)));
    float px = 1.5 / (uResolution.y * max(focal, 0.2));

    float ringAt = go + 11.0 * (1.0 - kick);
    float ringOn = 2.0 * k0 * smoothstep(0.02, 0.3, kick);

    float t = 0.03 + 0.05 * fract(52.9829189 * fract(dot(gl_FragCoord.xy, vec2(0.06711056, 0.00583715))));
    bool hit = false;
    int tap = 0, used = 0;
    vec3 n = vec3(0.0);
    float kind = 0.0, deep = 1.0, size = 1.0, way = 0.0;
    vec2 on = vec2(0.0);
    float id = 0.0;
    vec3 glow = vec3(0.0);
    int most = int(clamp(uSteps * 0.9, 40.0, float(DN_STEPS)));
    const float FAR = 15.0;
    for (int i = min(int(uLife), 0); i < DN_STEPS + 4; i++) {
        vec3 o = vec3(0.0);
        if (hit) o = 0.5773 * (2.0 * vec3(float(((tap + 3) >> 1) & 1), float((tap >> 1) & 1), float(tap & 1)) - 1.0);
        float d = field(ro + rd * t + o * max(0.6 * px * t, 0.001));
        if (hit) {
            n += o * d;
            if (++tap == 4) break;
            continue;
        }
        used = i;
        if (gKind < 0.5 || gKind > 2.5) {
            float ring = ringOn * exp(-0.8 * (gWay - ringAt) * (gWay - ringAt));
            glow += (gKind > 2.5 ? 2.2 * ink(0.60) : ink(0.05 + 0.2 * gId)) * (0.7 + 2.5 * ring) * exp(-26.0 * d / gDeep) * min(d + 0.002, 0.04) * exp(-0.22 * t);
        }
        if (d < 0.6 * px * t + 0.0005) {
            hit = true;
            kind = gKind; on = gOn; id = gId; deep = gDeep; size = gSize; way = gWay;
            continue;
        }
        if (i >= most || t > FAR) break;
        t += d;
    }

    // The end of the way: the same chart, seen flat, in the direction we fall.
    vec3 lk = vec3(dot(rd, rt), dot(rd, up), dot(rd, fw));
    vec2 sky = lk.xy / (0.45 + max(lk.z, -0.2));
    vec3 ch = chart(1.1 * sky + 0.25 * vec2(sin(0.3 * gTime), cos(0.23 * gTime)), px * 2.5, 0.15 * gTime);
    float ends = exp(-2.6 * dot(sky, sky));
    vec3 air = ink(0.58 + 0.1 * ch.z) * (0.035 + 0.05 * ch.z) + ink(0.10) * 0.22 * ends * (1.0 + 0.6 * uBackLayer);
    vec3 col = air + ink(0.62) * ch.x * 0.40 + ink(0.03) * ch.y * 0.25;
    if (hit) {
        n = normalize(n + 1e-6);
        float ndv = max(-dot(n, rd), 0.0);
        float ring = ringOn * exp(-0.8 * (way - ringAt) * (way - ringAt));
        float ao = clamp(1.3 - float(used) / 75.0, 0.25, 1.0);
        vec3 c;
        float foot = px * t / max(size, 1e-3) / sqrt(max(ndv, 0.05));
        float note = sndChroma(floor(fract(id * 53.1) * 12.0));
        note = note * note * live;
        vec3 look = reflect(rd, n);
        float want = min(2.0 * k1, 1.0);
        if (kind < 0.5) {
            // A tube of gas: white-hot along the middle, its own colour at the edge.
            float core = pow(ndv, 3.0);
            float round_ = atan(on.y, on.x);
            float spark = pow(0.5 + 0.5 * sin(2.0 * round_ - 9.0 * gTime + 20.0 * id), 24.0) * hat;
            vec3 gas = ink(0.05 + 0.2 * id);
            c = gas * (0.50 + 0.6 * core + 1.6 * ring + 1.5 * spark) + vec3(1.0, 0.95, 0.9) * core * (0.16 + 0.5 * ring + 0.5 * spark);
        } else if (kind < 1.5) {
            // The wall: the map's own lines round the portal, squares between them, and squares in those.
            float r = length(on), lr = log2(r);
            vec2 v = vec2(6.0 * lr, 12.0 * atan(on.y, on.x) / DN_TAU);
            float per = 9.0 * foot / r;
            float l1 = 0.0, l2 = 0.0;
            vec2 e = abs(fract(v + 0.5) - 0.5);
            l1 = max(line(e.x, 0.03, per), line(e.y, 0.03, per)) * smoothstep(0.8, 0.2, per);
            vec2 e2 = abs(fract(2.0 * v + 0.5) - 0.5);
            l1 = max(l1, 0.8 * smoothstep(0.5, 1.0, k1) * max(line(e2.x, 0.04, 2.0 * per), line(e2.y, 0.04, 2.0 * per)) * smoothstep(0.8, 0.2, 2.0 * per));
            vec2 sq = abs(fract(v) - 0.5) * 2.0;
            float in_ = max(sq.x, sq.y);
            float lv = log2(max(1.0 - in_, 0.02)) - 0.3 * gTime;
            l2 = smoothstep(0.75, 1.0, abs(fract(lv) - 0.5) * 2.0) * smoothstep(0.5, 0.1, per * 2.0);
            float hue = 0.52 + 0.14 * id;
            c = ink(hue + 0.05 * in_) * (0.03 + 0.05 * ndv + 0.6 * note * (1.0 - in_));
            c += ink(hue + 0.10 + 0.2 * look.y) * pow(max(0.5 + 0.5 * look.z, 0.0), 4.0) * 0.22;
            c += ink(0.08 + 0.2 * id) * l1 * (0.75 + 1.4 * ring) * want;
            c += ink(0.24 + 0.2 * id) * l2 * (0.10 + 0.35 * k1) * want;
            c *= ao;
        } else if (kind > 2.5) {
            // The light in a pole: what is left of all the lines, wound round it.
            float round_ = on.y / DN_TAU;
            float wind = kind > 3.5 ? 12.0 * round_ + 3.0 * log2(0.02 + max(1.0 - ndv, 0.0)) - gTime : 4.0 * round_ + 1.1 * on.x - 1.2 * gTime;
            float s1 = abs(fract(wind) - 0.5) * 2.0;
            float s2 = abs(fract(2.0 * wind - 6.0 * round_) - 0.5) * 2.0;
            c = ink(0.58 + 0.10 * s2) * (0.25 + 0.6 * s1 * s1 + 0.8 * ring) + mix(ink(0.08), vec3(1.0, 0.95, 0.88), 0.35) * smoothstep(0.70, 0.95, s1) * (0.7 + 0.8 * bass);
            c += ink(0.70) * smoothstep(0.80, 1.0, s2) * 0.5;
        } else {
            vec3 cc = chart(on, foot / 0.7, DN_TAU * id + 0.35 * gTime * (fract(id * 31.0) - 0.5) * 2.0);
            float hue = 0.60 + 0.12 * id;
            c = ink(hue) * (0.03 + 0.10 * cc.z + 0.65 * note * cc.z);
            c += ink(hue + 0.12 + 0.2 * look.y) * pow(max(0.5 + 0.5 * look.z, 0.0), 4.0) * 0.25;
            c += ink(0.12 + 0.2 * id) * cc.x * (0.70 + 1.2 * note + ring) * want;
            c += ink(0.30 + 0.2 * id) * cc.y * 0.45 * want * (0.4 + 1.2 * k1);
            c *= ao;
        }
        float fog = exp(-0.012 * t * t * (1.0 - 0.4 * open_));
        col = mix(air, c, fog);
    }
    col += glow * (1.5 + 0.8 * bass);
    // Where all the rings meet.
    float hub = length(lk.xy) / max(lk.z, 0.05) + (lk.z < 0.0 ? 9.0 : 0.0);
    col += open_ * mix(ink(0.12), vec3(1.0, 0.95, 0.88), 0.4) * (0.0035 / (hub * hub + 0.004)) * (0.6 + 0.8 * bass + kick * k0);
    col *= 1.0 - 0.15 * smoothstep(0.8, 2.0, length(uv));
    col = max(col, 0.0);
    col /= 1.0 + 0.40 * max(col.r, max(col.g, col.b));
    fragColor = vec4(neonFinish(col, 1.6 * neonGlow()), 1.0);
}

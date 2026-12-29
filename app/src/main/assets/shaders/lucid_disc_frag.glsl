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

// Lucid Disc: pierced discs hung one behind the other, each with a whole endless plane on it, and we fall through them.
//
// Fractal family: hyperbolic tilings {p,q} in Poincare's disc, every tile a medallion that holds another such disc.
//
// On a disc like this all tiles are the same size to those who live there, and to us they crowd for ever toward the rim.
// Three mirrors make the whole of it (diTile): a point is thrown back and forth between them until it lies in one small
// triangle, and the ribs are the three perpendiculars dropped from one free point in there. Let that point wander and
// the tiles change: heptagons shrink, are cut to fourteen-sided ones, vanish at triangles, and nothing ever breaks.
// Every disc has its own p and q, so as they come past us 7 and 3 give way to 5 and 4, to 6 and 4, to 8 and 3.
// THE DISC is not flat. It domes, sinks to a bowl, is drawn out to a horn, and its edge ruffles, for there is too much of it.
//
// ---- audio ------------------------------------------------------------------
//
//   bass       domes the discs
//   kick       a wave runs from the heart of every disc to its rim, disc after disc
//   snare      the panes spring open
//   mids       carry each disc's plane over itself, tiles swelling in the middle and crowding at the rim
//   notes      every tile is a note, its enamel lights
//   hats       glint on the ribs
//   build      bar by bar the free point crosses its triangle: each bar another tiling, the edge ruffles more
//   drop       the discs are drawn out into horns, their hearts open, and we fall down the middle of them
//   section    another key of colour, another tilt
//
// ---- the six knobs ----------------------------------------------------------
//
//   PULSE Swell, TEXTURE Medallions, FLOW Ruffle, TONE Enamel, BUILD Tile cut, SPACE Tilt
//
// Complexity (Morph) moves the free point too, Warp and Turbulence bend the discs, Fractal adds mirrors' throws, Spawn
// opens the panes, Front layer thickens the ribs, Back layer sets the discs further apart.
//
// Written from the geometry (Wythoff's construction in Minkowski space); no code was taken from any published shader.

#define DI_TAU 6.2831853
#define DI_SETS 4
#define DI_STEPS 90
#define DI_LAYERS 5

/** One mirror triangle and the free point in it: all that a tiling needs. */
struct Group {
    float wedge;     // half the angle at the middle
    vec2 ball;       // the round mirror: where its middle lies, its radius squared
    vec3 ea;         // the three ribs, as planes through the hyperboloid
    vec3 eb;
    vec3 ec;
    vec2 q;          // the corner where q tiles meet
    float ro;        // how wide a disc fits the tile in the middle, and the tile at that corner
    float rq;
};

Group gSet[DI_SETS];
vec3 gInk[24];
float gTime;
float gTravel;
float gFirst;
float gGap;
float gDome;
float gHorn;
float gRuff;
float gFold;
float gRing;
float gRingK;
float gThick;
float gRib;
float gFine;
float gPane;
float gIris;
vec2 gDrift;
int gThrows;
// what diTile() found
float gFace;     // 0 rib, 1 the ring and web of a medallion, 2 rib of the inner disc, 3 open
float gId;
float gEdge;
float gClear;    // how far, on the disc, one may go sideways and still meet nothing

vec3 diInk(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float s = 24.0 * fract(t);
    vec3 x = s - vec3(0.0, 4.0, 8.0), y = s - vec3(12.0, 16.0, 20.0);
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x.x - k), 0.0), b = max(1.0 - abs(x.y - k), 0.0), c = max(1.0 - abs(x.z - k), 0.0);
    vec4 d = max(1.0 - abs(y.x - k), 0.0), e = max(1.0 - abs(y.y - k), 0.0), g = max(1.0 - abs(y.z - k), 0.0);
    a.x += max(s - 23.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b
        + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c + mat4x3(gInk[12], gInk[13], gInk[14], gInk[15]) * d
        + mat4x3(gInk[16], gInk[17], gInk[18], gInk[19]) * e + mat4x3(gInk[20], gInk[21], gInk[22], gInk[23]) * g;
}
mat2 diRot(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }
float diHash(float n) { return fract(sin(n * 91.7 + 2.3) * 4375.5453); }
float diDot(vec3 a, vec3 b) { return a.x * b.x + a.y * b.y - a.z * b.z; }
vec3 diCross(vec3 a, vec3 b) { return cross(a, b) * vec3(1.0, 1.0, -1.0); }
vec2 diMul(vec2 a, vec2 b) { return vec2(a.x * b.x - a.y * b.y, a.x * b.y + a.y * b.x); }
vec2 diDiv(vec2 a, vec2 b) { return vec2(dot(a, b), a.y * b.x - a.x * b.y) / max(dot(b, b), 1e-9); }
/** The plane carried over itself so that a comes to the middle. */
vec2 diMove(vec2 z, vec2 a) { return diDiv(z - a, vec2(1.0, 0.0) - diMul(vec2(a.x, -a.y), z)); }

/** The rib from g square to mirror n, positive on v's side. */
vec3 diRib(vec3 g, vec3 n, vec3 v) {
    vec3 e = diCross(g, n);
    e /= sqrt(max(diDot(e, e), 1e-6));
    return diDot(e, v) < 0.0 ? -e : e;
}

Group diGroup(float p, float q, vec3 w) {
    Group g;
    float sp = sin(0.5 * DI_TAU / p), cp = cos(0.5 * DI_TAU / p), cq = cos(0.5 * DI_TAU / q);
    float k = sqrt(cq * cq - sp * sp);
    float c = cq / k, s = sp / k;
    g.wedge = 0.5 * DI_TAU / p;
    g.ball = vec2(c, s * s);
    vec3 na = vec3(0.0, 1.0, 0.0), nb = vec3(sp, -cp, 0.0), nc = vec3(-c, 0.0, -1.0) / s;
    vec3 da = diCross(nb, nc), db = diCross(nc, na), dc = diCross(na, nb);
    da /= diDot(da, na);
    db /= diDot(db, nb);
    dc /= diDot(dc, nc);
    vec3 f = w.x * da + w.y * db + w.z * dc;
    f /= sqrt(max(-diDot(f, f), 1e-6));
    g.ea = diRib(f, na, dc);
    g.eb = diRib(f, nb, dc);
    g.ec = diRib(f, nc, db);
    vec3 v = da / sqrt(max(-diDot(da, da), 1e-6)) * sign(da.z);
    g.q = v.xy / (1.0 + v.z);
    float o = min(g.ea.z * -1.0, g.eb.z * -1.0);
    o = log(max(o, 0.0) + sqrt(o * o + 1.0));
    g.ro = o / (2.0 + 0.25 * o * o);
    o = min(-diDot(v, g.eb), -diDot(v, g.ec));
    o = log(max(o, 0.0) + sqrt(o * o + 1.0));
    g.rq = o / (2.0 + 0.25 * o * o);
    return g;
}

/** The lace at z (|z| < 1) on the disc with tiling k: how thick it is there, 0 where one sees through. */
float diTile(vec2 z, int k) {
    float thick = 0.0;
    float worth = 1.0;
    float size = 1.0;
    gClear = 0.0;
    gId = 0.0;
    gFace = 3.0;
    gEdge = 1.0;
    for (int level = 0; level < 2; level++) {
        Group g = gSet[(k + level) % DI_SETS];
        float id = 1.0 + 7.0 * float(level) + gId;
        for (int i = 0; i < 12; i++) {
            if (i >= gThrows) break;
            float a = atan(z.y, z.x);
            float n = floor(a / (2.0 * g.wedge) + 0.5);
            a = abs(a - 2.0 * g.wedge * n);
            z = length(z) * vec2(cos(a), sin(a));
            vec2 e = z - vec2(g.ball.x, 0.0);
            float r2 = dot(e, e);
            if (r2 >= g.ball.y) break;
            id = fract(id * 0.731 + 0.137 * n + 0.291);
            z = vec2(g.ball.x, 0.0) + e * g.ball.y / r2;
        }
        float m = max(1.0 - dot(z, z), 1e-4);
        vec3 x = vec3(2.0 * z, 2.0 - m) / m;
        float a = diDot(x, g.ea), b = diDot(x, g.eb), c = diDot(x, g.ec);
        bool mid_ = a > 0.0 && b > 0.0;
        bool cornr = !mid_ && b <= 0.0 && c < 0.0;
        float e = mid_ ? min(a, b) : (cornr ? min(-b, -c) : min(-a, c));
        e = abs(e);
        float w = level == 0 ? gRib : gRib * 1.15;
        float rib = max(1.0 - e / w, 0.0);
        gClear = max(e - w, 0.0) * 0.45 * m * size;
        if (level == 0) gEdge = e;
        if (level == 1) { if (rib > 0.0) { gFace = 2.0; thick = max(thick, worth * sqrt(rib) * 0.8); } }
        else {
            gId = id + (mid_ ? 0.0 : (cornr ? 0.37 : 0.61));
            if (rib > 0.0) { gFace = 0.0; return sqrt(rib * (2.0 - rib)); }
            if (!mid_ && !cornr) { thick = 0.0; gFace = 3.0; return 0.0; }
            // The medallion: a disc of the tile's own, in a ring, in a web.
            float R = mid_ ? g.ro : g.rq;
            if (!mid_) z = diMove(z, g.q);
            size = R * gFine * (mid_ ? 1.0 : 0.7);
            z /= max(R * gFine, 1e-3);
            float r = length(z);
            float web = smoothstep(gPane, gPane - 0.08, e / max(w, 1e-3) * 0.06);
            if (r > 0.93) {
                float ring = 1.0 - abs(r - 1.0) / 0.07;
                gFace = 1.0;
                return ring > 0.0 ? 0.35 + 0.45 * sqrt(ring) : 0.35 * web;
            }
            z /= 0.94;
            worth = 0.62;
        }
    }
    return thick;
}

/** Disc number k: how far its middle has come (0 at the threshold), its shape at radius r, angle c. */
float diShape(float k, float s, float r, float ruff, float iris) {
    float r2 = r * r;
    float own = 0.6 + 0.4 * sin(2.4 * k + 0.5);
    float x = 1.0 - r2;
    float ring = r - gRing + 0.18 * s;
    return gDome * own * x + gHorn * exp(-3.0 * max(r - iris, 0.0)) + gRuff * r2 * r2 * ruff * cos(2.1 * k)
        + gRingK * 0.16 * exp(-28.0 * ring * ring);
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    float live = 1.0 - neonQuiet();
    float kick = min(neonKick(), 1.0) * live;
    float snare = min(sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)), 1.0) * live;
    float hat = min(0.75 * neonSparkle() + 0.35 * sndLevel(SND_TREBLE_ATT), 1.2) * live;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2);
    vec3 clock = uSoundTimeSped;
    float into = smoothstep(0.0, 0.9, clamp(SND_BAR_PHASE, 0.0, 1.0));
    float bars = mod(SND_BAR_COUNT, 600.0) + into;
    float climb = SND_CLIMB;
    float tight = 1.0 - exp(-0.45 * climb);
    float drop = SND_IN_DROP;
    float sect = SND_SECTION_GLIDE;
    float pulse = 2.0 * k0;
    gTime = 0.6 * clock.x + 0.6 * clock.y;

    float tone = 0.9 * (k3 - 0.5) - 0.03 + 0.13 * sect + 0.045 * climb - 0.12 * drop + 0.010 * clock.y;
    for (int i = 0; i < 24; i++) {
        // Three families of ink, a third of the ramp each.
        float x = float(i) / 24.0;
        float t = tone + 0.06 * sin(3.0 * DI_TAU * x) + 0.15 * smoothstep(0.29, 0.37, x) * smoothstep(1.0, 0.94, x) + 0.31 * smoothstep(0.62, 0.70, x) * smoothstep(1.0, 0.94, x);
        vec3 c = 0.5 + 0.5 * cos(DI_TAU * (vec3(0.0, 0.33, 0.67) + t));
        gInk[i] = neonPal(mix(c, c * c * 1.4, 0.6), t);
    }

    // The free point goes round its triangle; the build walks it, a bar to a side.
    for (int i = 0; i < DI_SETS; i++) {
        float ph = DI_TAU * (0.145 * bars + 0.25 * float(i) + 0.33 * climb * 0.5) + 2.6 * (k4 - 0.5) * 1.2 + 2.0 * neonForm();
        vec3 w = max(0.42 + 0.62 * cos(ph + vec3(0.0, 2.1, 4.2)), 0.0) + 0.05;
        vec2 pq = i == 0 ? vec2(7.0, 3.0) : (i == 1 ? vec2(5.0, 4.0) : (i == 2 ? vec2(8.0, 3.0) : vec2(6.0, 4.0)));
        gSet[i] = diGroup(pq.x, pq.y, w);
    }
    gThrows = 9 + int(3.0 * clamp(uFractal, 0.0, 1.0) + 0.5);
    gRib = mix(0.17, 0.09, k1) * (1.0 + 0.6 * uFrontLayer);
    gFine = mix(0.35, 0.96, smoothstep(0.0, 0.6, k1));
    gPane = 0.24 - 0.10 * snare * min(pulse, 1.0) - 0.08 * uSpawn;
    gThick = 0.045;
    gGap = (0.95 + 0.25 * uBackLayer) * mix(1.0, 1.25, drop);
    gDome = (0.55 * sin(0.47 * gTime + 0.4) + 0.9 * pulse * (bass - 0.45)) * (1.0 - 0.7 * drop);
    gHorn = 1.05 * drop + 0.30 * smoothstep(0.3, 1.0, sin(0.21 * gTime));
    gRuff = 0.60 * k2 * k2 * (0.9 + 0.7 * tight) + 0.10 * neonFlow() + 0.10 * neonChaos();
    gFold = 5.0;
    gRing = 1.5 * (1.0 - kick);
    gRingK = pulse * smoothstep(0.02, 0.35, kick);
    gTravel = 0.20 * clock.x + 0.12 * clock.y + 1.3 * drop;
    gFirst = floor(gTravel);
    gIris = 0.42 * drop;

    // The eye: before the discs, off to one side, and in the drop over their hearts.
    float lean = mix(mix(0.15, 1.05, k5) * (0.85 + 0.25 * sin(0.33 * gTime)), 0.22, drop);
    float way = 0.27 * gTime + 0.8 * sect + 1.0;
    vec3 back = vec3(sin(lean) * cos(way), sin(lean) * sin(way), cos(lean));
    float dist = mix(mix(3.1, 2.7, k5), 2.45, tight);
    dist = mix(dist, 1.9, drop) * (1.0 - 0.2 * uCamDolly);
    vec3 aim = vec3(0.22 * sin(0.31 * gTime), 0.18 * cos(0.23 * gTime), -0.75 * gGap * (0.4 + lean));
    vec3 ro = aim * (1.0 - drop * 0.5) + back * dist;
    vec3 fw = normalize(aim - ro);
    float bank = 0.25 * sin(0.21 * gTime);
    vec3 rt = normalize(cross(fw, vec3(sin(bank), cos(bank), 0.0)));
    vec3 up = cross(rt, fw);
    float narrow = clamp(uSceneView.x, 0.42, 1.0);
    float focal = uCamFocal * mix(0.95, 0.70, drop) * mix(0.66, 1.0, narrow);
    vec3 rd = uCamBasis * vec3(uv, focal);
    rd = normalize(rt * rd.x + up * rd.y + fw * rd.z);
    float px = 1.4 / (uResolution.y * max(focal, 0.2));
    float pitch = mix(0.5, clamp(SND_PITCH_HEIGHT * 1.5, 0.0, 1.0), clamp(SND_PITCH_CONFIDENCE, 0.0, 1.0));
    vec3 key = normalize(rt * -0.6 + up * (0.4 + 0.9 * pitch) - fw * 0.7);
    gDrift = mix(0.18, 0.66, k2) * vec2(sin(0.41 * clock.y), cos(0.33 * clock.y + 1.0));

    const float RIM = 1.55;
    float t = 0.05;
    vec3 col = vec3(0.0);
    vec3 pass = vec3(1.0);
    vec3 n = vec3(0.0);
    bool hit = false;
    int tap = 0;
    float face = 3.0, id = 0.0, rho = 0.0, layer = 0.0, edge = 0.0, high = 0.0, deepS = 0.0, seen = -100.0;
    float slack = 0.75 / (1.0 + 1.3 * gHorn + abs(gDome) * 0.4 + 1.6 * gRuff);
    float most = clamp(uSteps * 0.9, 40.0, float(DI_STEPS));
    bool far = false;
    for (int i = min(int(uLife), 0); i < DI_STEPS + 6; i++) {
        vec3 o = vec3(0.0);
        if (hit) o = 0.5773 * (2.0 * vec3(float(((tap + 3) >> 1) & 1), float((tap >> 1) & 1), float(tap & 1)) - 1.0);
        vec3 p = ro + rd * t + o * max(1.2 * px * t, 0.003);
        // The nearest disc.
        float r = length(p.xy) / RIM;
        float a = atan(p.y, p.x);
        float ruff = sin(gFold * a + 0.6 * gTime) + 0.6 * sin((2.0 * gFold + 1.0) * a - 0.8 * gTime) * r;
        float iris = 0.0;
        float best = 1e3, bz = 0.0, bk = 0.0, bs = 0.0;
        for (int j = 0; j < DI_LAYERS; j++) {
            float k = gFirst + float(j);
            float s = k - gTravel;
            float open_ = max(1.25 * smoothstep(0.10, -0.85, s), gIris * smoothstep(3.2, 0.2, s));
            float z = p.z + s * gGap - diShape(k, s, clamp(r, min(open_, 1.0), 1.0), ruff, open_) * smoothstep(4.0, 3.0, s);
            float over = max(max(r - 1.0, open_ - r), 0.0) * RIM;
            float d = length(vec2(z, over));
            if (d < best) { best = d; bz = z; bk = k; bs = s; iris = open_; }
        }
        bool in_ = best < gThick * 1.3 && r < 1.0 && r > iris - 0.03;
        float d = best - gThick;
        if (in_ || hit || far) {
            // Its own turn, its own journey over the plane.
            vec2 z = p.xy / RIM * 0.999;
            z = diRot(0.10 * gTime * (mod(bk, 2.0) * 2.0 - 1.0) + 1.3 * bk) * z;
            z = diMove(z, diRot(1.9 * bk) * gDrift);
            if (far) {
                // Behind them all the same plane in another of its maps: not a disc but endless bands.
                z = rd.xy / max(abs(rd.z), 0.25) * 1.7;
                z += 0.22 * sin(1.9 * z.yx + 0.4 * gTime + vec2(0.0, 2.0));
                z = diRot(0.6 + 0.05 * gTime) * z;
                z.x = abs(mod(z.x + 0.9, 1.8) - 0.9);
                float hc = cosh(2.0 * z.x) + cos(2.0 * z.y);
                z = vec2(sinh(2.0 * z.x), sin(2.0 * z.y)) / max(hc, 1e-3);
                float zz = dot(z, z);
                if (zz > 1.0) z /= zz;
                rho = zz > 1.0 ? 1.0 / zz : zz;
            }
            float th = diTile(z, int(mod(bk, float(DI_SETS))));
            if (far) { high = th; face = gFace; id = gId; edge = gEdge; break; }
            // Lace finer than a pixel closes to plain metal.
            float grain = 0.10 * (1.0 - r * r) * RIM / (px * t);
            if (gFace > 1.5) th = mix(0.45, th, smoothstep(0.25, 1.1, grain * 0.4));
            float whole = smoothstep(0.3, 1.3, grain);
            th = mix(0.75, th, whole);
            if (whole < 0.5) gFace = 4.0;
            // The heart opens as it nears us, wide enough to let us by.
            float lip = r - iris;
            th *= smoothstep(0.0, 0.02, lip);
            if (iris > 0.02) th = max(th, 1.0 - abs(lip) / 0.022);
            float rim = 1.0 - abs(r - 0.985) / 0.03;
            th = max(th, sqrt(max(rim, 0.0)));
            float body = gThick * th;
            d = abs(bz) - body;
            if (hit) { n += o * d; if (++tap == 4) break; continue; }
            if (th > 0.02 && d < px * t) {
                hit = true;
                face = (rim > 0.0 || (iris > 0.02 && abs(lip) < 0.022)) ? 4.0 : gFace;
                id = gId; rho = r; layer = bk; edge = gEdge; high = th; deepS = bs;
                continue;
            }
            // Through a pane: its glass gives the light a little colour, once for a disc.
            if (seen != bk && lip > 0.0) {
                seen = bk;
                float note = sndChroma(mod(floor(gId * 37.0), 12.0)) * live;
                vec3 tint = diInk(0.55 + 0.3 * fract(gId * 3.7));
                col += pass * tint * (0.03 + 0.30 * note * note * k0 * 2.0) * smoothstep(0.0, 0.5, gEdge);
                pass *= mix(vec3(1.0), tint, 0.25);
            }
            d = max(d, max(gThick * 0.30, th > 0.0 ? 0.0 : 1.3 * gClear * RIM));
        }
        if (float(i) >= most || t > 9.0) { far = true; continue; }
        t += max(d * slack, 0.003);
    }
    vec3 c = vec3(0.0);
    float note = sndChroma(mod(floor(id * 37.0), 12.0)) * live;
    note *= note;
    if (hit) {
        n = normalize(n + 1e-6);
        if (dot(n, rd) > 0.0) n = -n;
        float hue = 0.3333 * layer + 0.05 * rho;
        float lit = max(dot(n, key), 0.0);
        float ndv = clamp(-dot(n, rd), 0.0, 1.0);
        vec3 look = reflect(rd, n);
        vec3 base = face < 0.5 ? diInk(0.05 + hue) : (face < 1.5 ? diInk(0.37 + 0.16 * fract(id * 5.3) + hue) : (face < 2.5 ? diInk(0.72 + hue) : diInk(0.40 + hue)));
        // The world in the metal: bands of the same inks.
        float sky = look.x * 1.3 + look.y * 1.9 + 0.7 * sin(2.3 * look.z + 0.4 * gTime);
        vec3 env = diInk(0.5 + 0.25 * sky) * (0.5 + 0.5 * sin(6.0 * sky));
        bool metal = face < 0.5 || face > 3.5;
        float fr = pow(1.0 - ndv, 3.0);
        if (metal) {
            // Polished: it is mostly what it mirrors, and an engraved line runs along each side of a rib.
            c = base * (0.05 + 0.55 * lit * lit) + mix(env, env * base * 2.0, 0.6) * (0.55 + 0.9 * fr);
            c *= 1.0 - 0.6 * smoothstep(0.10, 0.03, abs(high - 0.80)) * min(2.0 * k1, 1.0);
        } else c = base * (0.08 + 0.80 * lit) + env * (0.12 + 0.6 * fr);
        if (face > 0.5 && face < 1.5) c += base * note * (0.2 + 1.5 * k0);
        c += mix(base, vec3(1.0, 0.94, 0.84), 0.6) * pow(max(dot(look, key), 0.0), 30.0) * (0.5 + 1.3 * hat);
        float ring = rho - gRing + 0.18 * deepS;
        c += diInk(0.35 + hue) * gRingK * 0.8 * exp(-28.0 * ring * ring);
        c *= 0.12 + 0.88 * high * (metal ? high : 1.2);
        float mist = 1.0 - exp(-0.42 * max(deepS + 0.2, 0.0));
        c = mix(c, diInk(0.58) * 0.10, mist * 0.8);
    } else {
        // The bands, drawn in light on the dark: ribs, medallions, and the glow along the lines at infinity.
        c = diInk(0.62 + 0.10 * fract(id * 5.3)) * (0.02 + 0.05 * (1.0 - rho));
        if (face < 0.5) c += diInk(0.40) * 0.20 * high * high * (1.0 - 0.6 * rho);
        else if (face < 1.5) c += diInk(0.40 + 0.2 * fract(id * 5.3)) * (0.03 + 0.12 * high + 0.6 * note);
        else if (face < 2.5) c += diInk(0.05) * 0.16 * high * (1.0 - rho);
        c += diInk(0.72) * 0.30 * smoothstep(0.75, 1.0, rho);
    }
    col += pass * c;
    col *= 1.0 - 0.16 * smoothstep(0.7, 2.0, length(uv));
    col /= 1.0 + 0.35 * max(col.r, max(col.g, col.b));
    fragColor = vec4(neonFinish(col, 1.8 * neonGlow()), 1.0);
}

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
//#include lib_truchet

// Truchet Hex: a net of rope that ties and unties itself, and under it another net, and under that another.
//
// Shape family: hexagonal tiles as knot diagrams, ropes laid up of ropes. Every tile is a hexagon with three strands that
// join its six sides two by two: past each other, across each other once, or across twice. Colour the regions between
// the strands black and white by turns, as any such drawing allows, and let a strand go over when it comes to a crossing
// with black on its left: then over and under alternate along every strand in the whole net, however the tiles lie. So
// each tile may turn a third of the way round, like a railway turntable, and the net is always a true alternating knot.
//
// The hero is a medallion of such tiles, the same three ways round, on a sheet whose curvature is one number: a disc, a
// dish, a dome, a ball drawn shut. A rope is three plies and each ply three yarns, one twist on another.
//
// ---- audio ------------------------------------------------------------------
//
//   bass       thickens the ropes
//   kick       a wave lifts the net from the middle outward, and a ring of light goes with it, on down through the nets
//   snare      turns a third of the tiles on to their next place
//   mids       the lay of the ropes: they wind up and unwind
//   notes      the plies each have their notes and shine with them
//   spectrum   from the middle of the medallion, the lows, to its rim, the highs
//   hats       glint on the yarns
//   build      the medallion draws itself shut, a bar at a time, into a ball about its light
//   drop       it bursts open round us and we fall, net after net after net
//   section    the colours, and which knots the tiles are
//
// ---- controls ---------------------------------------------------------------
//
//   PULSE Wave, TEXTURE Mesh, FLOW Billowing, TONE Dyes, BUILD Disc to ball, SPACE Distance
//
// Morph swells the ropes, Warp billows the nets, Turbulence shakes them, Twist wrings the view, Spawn adds a second
// medallion crosswise through the first, Fractal deepens the lay, Front layer the medallion's size, Back layer how far
// apart the nets hang. Detail is the length of the walk.
//
// Written from scratch; that alternation follows from the two-colouring is classical knot theory.

#define TH_TAU 6.2831853
#define TH_STEPS 92
#define TH_INKS 12

vec3 gInk[TH_INKS];
float gT;
float gTurns;     // the tiles' own clock, in thirds of a turn
float gLinger;    // how long they rest between turns
float gCalm;      // 1 in the drop: what is near lies still, every rope joined to the next
float gStill;     // the same for the net at hand
float gThick;     // rope radius, in tiles
float gLay;       // how deep the plies are cut
float gCurl;      // curvature of the medallion
float gWide;      // its radius, in tiles
float gTile;      // the size of its tiles
float gGrid;      // tile of the nets behind
vec3 gWave;       // place, height, 1/width
float gBillow;
float gSwell;     // the medallion's own slow billows
float gFall;
float gHang;      // from net to net
float gTop;       // the highest net there is
float gHole;      // how far the nets part for us
vec3 gEye;
float gClear;
mat3 gPose;
// what net() met
vec4 gRope;       // round it, along it, its height, which net

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0), c = max(1.0 - abs(x - 8.0 - k), 0.0);
    a.x += max(x - 11.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}

mat2 turn(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }

/** The net at q (in tiles, z off the sheet), its ropes `thick` in radius. `three`: the same three ways round. */
float net(vec3 q, float thick, bool three, float which) {
    const vec2 L = vec2(1.0, 1.7320508);
    vec2 a = floor(q.xy / L) + 0.5, b = floor(q.xy / L + 0.5);
    vec2 ha = q.xy - a * L, hb = q.xy - b * L;
    bool first = dot(ha, ha) < dot(hb, hb);
    vec2 h = first ? ha : hb, c = q.xy - h;
    float turned = 0.0;
    if (three && dot(c, c) > 0.1) {
        turned = floor(atan(c.y, c.x) / (TH_TAU / 3.0) + 0.01 + 0.5) * (TH_TAU / 3.0);
        c = turn(turned) * c;
    }
    vec2 id = floor(c * vec2(2.0, 1.1547005) + 0.5);
    float r1 = truchetHash3(vec3(id, 3.0 + which)), r2 = truchetHash3(vec3(id, 11.0 + which));
    float kind = floor(r1 * 3.999);
    if (three && dot(c, c) < 0.1) kind = 0.0;
    // On its turntable.
    float clock = gTurns * 0.5 + r2 * 3.0;
    float way = floor(clock) + smoothstep(gLinger, 1.0, fract(clock));
    // Round by thirds and back again, so that there is a short way home when the net must lie still.
    way = (2.0 - abs(mod(way, 4.0) - 2.0)) * (1.0 - gStill);
    float place = floor(truchetHash3(vec3(id, 29.0 + which)) * 6.0);
    float sgn = mod(place, 2.0) > 0.5 ? -1.0 : 1.0;
    h = turn(turned + place * TH_TAU / 6.0 + way * TH_TAU / 3.0) * h;
    float best = 1.0e3;
    for (int i = 0; i < 3; i++) {
        // The strand: 0 round a corner, 1 a wide bend, 2 straight; the angle it lies at; its sign.
        vec3 s;
        if (kind < 0.5) s = vec3(0.0, 30.0 + 120.0 * float(i), 0.0);
        else if (kind < 1.5) s = i == 0 ? vec3(1.0, 60.0, 1.0) : i == 1 ? vec3(1.0, 240.0, -1.0) : vec3(2.0, 60.0, -1.0);
        else if (kind < 2.5) s = i == 0 ? vec3(1.0, 60.0, 1.0) : i == 1 ? vec3(1.0, 120.0, -1.0) : vec3(0.0, 270.0, 0.0);
        else s = i == 0 ? vec3(1.0, 180.0, 1.0) : i == 1 ? vec3(2.0, 0.0, 1.0) : vec3(1.0, 0.0, -1.0);
        float an = s.y * (TH_TAU / 360.0);
        vec2 u = turn(an) * h;
        float off, along, up;
        if (s.x > 1.5) {
            off = u.y;
            along = clamp(0.5 - u.x, 0.0, 1.0);
            float w = sin(TH_TAU * along);
            up = clamp(1.9 * w * abs(sin(0.5 * TH_TAU * along)), -1.0, 1.0);
        } else {
            float far = s.x > 0.5 ? 1.0 : 0.57735;
            float rad = s.x > 0.5 ? 0.8660254 : 0.2886751;
            u.x -= far;
            float l = length(u);
            off = rad - l;
            along = clamp(atan(u.y, -u.x) / (s.x > 0.5 ? TH_TAU / 6.0 : TH_TAU / 3.0) + 0.5, 0.0, 1.0);
            float w = sin(0.5 * TH_TAU * along);
            up = w * w;
        }
        up *= s.z * sgn;
        vec2 e = vec2(off, q.z - 1.12 * thick * up);
        float d = length(e);
        if (d < best) {
            best = d;
            // The lay turns once in every strand, but at the tile's edge equally fast in all, short or long.
            float ease = s.x > 1.5 ? 0.25 : s.x > 0.5 ? 0.13 : -0.24;
            gRope = vec4(atan(e.y, e.x), along + ease * sin(TH_TAU * along) / TH_TAU, up, which);
        }
    }
    float rope = best - thick;
    if (rope < 0.06) {
        // Three plies, a full turn to a tile.
        float lay = 3.0 * (gRope.x - TH_TAU * 0.25) + TH_TAU * 3.0 * gRope.y;
        rope += thick * gLay * (0.5 - 0.5 * cos(lay));
    }
    return rope;
}

float map(vec3 p) {
    float d = 1.0e3;
    vec4 rope = vec4(0.0);
    // One call for the medallion and for the nets behind.
    int most = uSpawn > 0.0 ? 3 : 2;
    for (int i = min(int(uLife), 0); i < most; i++) {
        float k;
        vec3 q;
        float thick = gThick, reach = 0.0;
        gStill = gCalm;
        if (i != 1) {
            q = gPose * p;
            if (i == 2) q = vec3(q.x, -q.z, q.y) / clamp(uSpawn, 0.05, 1.0);
            // Unroll the sheet: a ball of radius 1 / curl that touches the origin.
            float c = abs(gCurl) < 0.02 ? 0.02 : gCurl;
            vec3 o = q + vec3(0.0, 0.0, 1.0 / c);
            float l = length(o), flat_ = max(length(q.xy), 1.0e-4);
            float rho = atan(flat_, o.z * sign(c)) / abs(c);
            float squeeze = flat_ / max(rho, 1.0e-4);
            float z = (l - 1.0 / abs(c)) * sign(c);
            q = vec3(q.xy / flat_ * rho, z);
            float w = (rho - gWave.x) * gWave.z;
            q.z -= gWave.y * exp(-w * w) + gSwell * rho * sin(3.0 * atan(q.y, q.x) + 1.7 * rho - 1.2 * gT);
            q /= gTile;
            rho /= gTile;
            reach = rho - gWide;
            k = gTile * clamp(squeeze, 0.25, 1.0);
            thick *= smoothstep(0.02, 0.0, reach);
            if (i == 2) k *= clamp(uSpawn, 0.05, 1.0);
            float bound = max(reach, abs(q.z) - 0.5);
            if (bound > 0.25) { d = min(d, bound * k * 0.8); continue; }
            q.z /= clamp(squeeze, 0.25, 1.0);
        } else {
            q = p;
            q.z += gBillow * sin(0.55 * p.x + 0.4 * gT) * sin(0.5 * p.y - 0.33 * gT) + gFall;
            float n = floor(q.z / gHang + 0.5);
            float world = n * gHang - gFall;
            gStill = gCalm * smoothstep(-6.5, -3.0, world);
            q.z -= n * gHang;
            float w = (length(p.xy) - 2.0 * gWave.x - 0.5 * world) * 0.6;
            q.z -= 1.2 * gWave.y * exp(-w * w);
            q.xy = turn(0.7 * n) * q.xy;
            // The nets part round the way we fall.
            float r = length(q.xy);
            float open_ = gHole * exp(-0.12 * r * r);
            q.xy *= sqrt(max(r * r - open_ * open_, 0.0)) / max(r, 1.0e-3);
            k = gGrid;
            q /= k;
            thick *= smoothstep(gTop + 0.8, gTop - 0.8, world) * smoothstep(1.15, 1.6, r / max(gHole, 0.01));
            if (thick < 0.004 || abs(q.z) > 0.6) { d = min(d, max(abs(q.z) - 0.45, 0.10 + 0.2 * step(thick, 0.004)) * k); continue; }
            k *= 0.8;
        }
        float e = 1.0e3;
        gRope = vec4(0.0);
        if (thick > 0.004) e = net(q, thick, i != 1, i != 1 ? 0.0 : 40.0) * k;
        // The hoop the medallion is tied to.
        if (i != 1) {
            vec2 o = vec2(reach, q.z);
            float w = 3.0 * atan(o.y, o.x) + 24.0 * atan(q.y, q.x);
            float hoop = (length(o) - 0.17 + 0.05 * cos(w)) * k * 0.8;
            if (hoop < e) { e = hoop; gRope = vec4(w / 3.0, 0.0, 0.5, 0.0); }
        }
        if (e < d) { d = e; rope = vec4(gRope.xyz, float(i)); }
    }
    gRope = rope;
    d = max(d, gClear - length(p - gEye));
    return d * 0.72;
}

/** The air behind everything: ink in water, warp fed by warp. */
vec3 air(vec2 w, float hue) {
    vec2 q = w + 0.55 * sin(1.7 * w.yx + vec2(0.31, -0.23) * gT);
    q += 0.35 * sin(3.1 * q.yx + vec2(-0.4, 0.27) * gT + vec2(0.0, 1.7));
    q += 0.18 * sin(6.3 * q.yx + vec2(0.37, 0.21) * gT);
    float v = 0.5 + 0.5 * sin(2.2 * q.x + 1.3 * q.y);
    float l = abs(fract(3.0 * v + 0.15 * q.x) - 0.5) * 2.0;
    vec3 c = ink(hue + 0.5 + 0.18 * v) * (0.05 + 0.20 * v * v);
    return c + ink(hue + 0.62 + 0.1 * q.y) * smoothstep(0.82, 1.0, l) * 0.20;
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    float pulse = 2.0 * k0 * clamp(SND_PRESENCE, 0.0, 1.0);
    float kick = sndShaped(clamp(SND_KICK_ENV, 0.0, 1.0));
    float snare = sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0));
    float hat = sndShaped(clamp(SND_HAT_ENV, 0.0, 1.0));
    float bass = clamp(SND_BASS_ATT - 1.0, -1.0, 1.0) * uSoundDrive;
    float mids = clamp(SND_MID_ATT - 1.0, -1.0, 1.5) * uSoundDrive;
    float treb = clamp(SND_TREBLE_ATT - 1.0, -1.0, 1.5) * uSoundDrive;
    float bars = SND_BAR_COUNT + mix(clamp(SND_BAR_PHASE, 0.0, 1.0), smoothstep(0.0, 1.0, SND_BAR_PHASE), 0.4);
    float drop = SND_IN_DROP;
    float climb = SND_IN_BUILD * (1.0 - exp(-0.45 * SND_CLIMB));
    float part = SND_SECTION_GLIDE;
    float hue = 0.08 + 0.03 * bars + 0.21 * part + 0.37 * drop + 0.7 * (k3 - 0.5);
    for (int i = 0; i < TH_INKS; i++) gInk[i] = pal(float(i) / float(TH_INKS));

    gT = uSoundTimeSped.y;
    gTurns = (0.5 * bars) + 0.12 * snare * pulse ;
    gThick = 0.118 + 0.016 * bass * pulse + 0.03 * uMorph;
    gLay = (0.12 + 0.36 * k1) * (1.0 + 0.3 * uFractal);
    gGrid = mix(1.9, 1.35, drop);
    gLinger = 0.96 - 0.16 * k2;
    gCurl = 0.12 + 0.34 * sin(1.2 * bars + 0.2) * (1.0 - 0.7 * climb) + 0.62 * climb + 1.1 * (k4 - 0.5) - 0.5 * drop;
    gCurl = 0.80 * tanh(gCurl / 0.80);
    float mesh = exp(1.15 * (0.5 - k1));
    gSwell = 0.02 + 0.30 * max(k2 - 0.5, 0.0) + 0.05 * k2;
    gTile = 0.60 * mesh * (1.0 + 0.55 * max(gCurl, 0.0)) * (1.0 + 0.25 * uFrontLayer) * (1.0 + 1.6 * drop);
    gWide = 3.5 / mesh;
    gWave = vec3(3.4 * (1.05 - kick), 0.32 * pulse * smoothstep(0.0, 0.3, kick), 1.3);
    gBillow = 0.18 + 0.4 * uWarp + 0.2 * uTurbulence * sin(2.0 * gT);
    gHang = 2.9 * (1.0 + 0.3 * uBackLayer);
    gFall = gHang * 0.55 * bars;
    gTop = mix(-3.0, 6.0, drop);
    gHole = 1.15 * drop;
    gCalm = smoothstep(0.0, 0.45, drop);
    float roll = 0.22 * bars;
    float nod = 0.85 * sin(1.15 * bars + 0.4) * (1.0 - drop);
    gPose = mat3(1.0);
    {
        float c = cos(nod), s = sin(nod), a = cos(roll), b = sin(roll);
        gPose = mat3(a, b, 0.0, -b, a, 0.0, 0.0, 0.0, 1.0) * mat3(1.0, 0.0, 0.0, 0.0, c, s, 0.0, -s, c);
    }

    // ---- the eye ----
    float shut = gWide * gTile * 0.75 * gCurl;
    vec3 mid = -(1.0 - cos(shut)) / (abs(gCurl) < 0.02 ? 0.02 : gCurl) * vec3(gPose[0][2], gPose[1][2], gPose[2][2]);
    float yaw = 0.85 * sin(0.8 * bars + 0.3), lift = 0.30 + 0.45 * sin(0.9 * bars + 2.0);
    float dist = mix(3.4, 7.6, k5) * (1.0 + 0.16 * sin(0.9 * bars)) * (1.0 - 0.30 * climb) * (1.0 - 0.3 * uCamDolly) / pow(clamp(uSceneView.x, 0.3, 1.0), 0.6);
    vec3 dir = normalize(vec3(sin(yaw), -0.9 * lift, 1.0));
    vec3 ro = mix(mid + dist * dir, vec3(0.25 * cos(0.5 * bars), 0.25 * sin(0.5 * bars), 1.2), drop);
    vec3 aim = mix(mid, ro + vec3(0.42 * cos(0.6 * bars), 0.42 * sin(0.6 * bars), -1.0), drop);
    gEye = ro;
    gClear = 0.45;
    vec3 fw = normalize(aim - ro);
    vec3 rt = normalize(cross(vec3(0.0, 1.0, 0.0), -fw));
    rt = -rt;
    mat3 cam = mat3(rt, cross(fw, rt), fw);
    uv = turn(0.2 * sin(0.37 * bars) + drop * 0.35 * bars) * uv;
    vec3 rd = normalize(cam * (uCamBasis * vec3(uv, uCamFocal)));
    float pixel = 1.0 / (uCamFocal * uResolution.y * 0.5);

    float n = min(uSteps * 0.95, float(TH_STEPS)), used = 0.0;
    float t = 0.1;
    bool hit = false;
    vec3 at = vec3(0.0), nor = vec3(0.0);
    vec4 got = vec4(0.0);
    int tap = -1;
    
    for (int i = 0; i < TH_STEPS + 4; i++) {
        vec3 kk = tap == 0 ? vec3(1.0, -1.0, -1.0) : tap == 1 ? vec3(-1.0, -1.0, 1.0) : tap == 2 ? vec3(-1.0, 1.0, -1.0) : vec3(1.0);
        float eps = max(0.8 * pixel * t, 0.0015);
        if (tap < 0 && (t > 22.0 || used > n)) break;
        float d = map(tap < 0 ? ro + rd * t : at + kk * eps);
        if (tap >= 0) {
            nor += kk * d;
            if (++tap > 3) break;
            continue;
        }
        if (d < 0.7 * pixel * t + 0.0005) {
            hit = true;
            at = ro + rd * t;
            got = gRope;
            tap = 0;
            continue;
        }
        used += 1.0;
        t += d;
    }

    vec3 s = growBackdrop(rd, 0.3);
    vec3 col = air(1.6 * s.xy / (0.6 + abs(s.z)) + 0.2 * ro.xy, hue);
    vec3 heart = mix(1.1 * mid - vec3(0.0, 0.0, 0.3), vec3(0.0, 0.0, -9.0), drop);
    float beat = pulse * smoothstep(0.0, 0.3, kick);
    if (hit) {
        nor = normalize(nor + 1.0e-9);
        bool hero = got.w != 1.0;
        float occ = clamp(1.25 - 1.0 * used / n, 0.12, 1.0);
        float r = length(at.xy);
        vec3 key = normalize(vec3(-0.5, 0.7, 0.75));
        float dif = clamp(0.5 + 0.5 * dot(nor, key), 0.0, 1.0);
        dif *= dif;
        // Which ply, and in it which yarn.
        float lay = (got.x - TH_TAU * 0.25) / TH_TAU + got.y;
        float ply = fract(lay) * 3.0;
        float top = abs(fract(lay + 0.1667) - 0.1667) < 0.1667 ? 1.0 : 0.0;
        float across = abs(fract(ply + 0.5) - 0.5) * 2.0;
        float yarn = 0.5 + 0.5 * cos(TH_TAU * (3.0 * ply + 4.0 * got.y));
        float fine = smoothstep(0.03, 0.008, pixel * t / (gTile * gThick * 6.0));
        // The note belongs to the place and the ply, never to the tile, so it runs on over the edges.
        float seat = 6.0 + 3.0 * sin(0.7 * at.x + 0.5 * at.y) + 5.0 * top + (hero ? 0.0 : 2.0), s0 = floor(seat);
        float note = mix(sndChroma(mod(s0, 12.0)), sndChroma(mod(s0 + 1.0, 12.0)), smoothstep(0.0, 1.0, seat - s0));
        float h = hue + (hero ? 0.0 : 0.47) + mix(0.10, 0.20, drop) * top + 0.05 * got.z + 0.06 * sin(0.8 * at.x + 0.6 * at.y);
        h += hero ? 0.05 * r : 0.03 * at.z;
        vec3 base = ink(h);
        base *= mix(1.0, 0.45 + 0.75 * yarn, fine * k1 * 1.4 * (1.0 - 0.4 * across));
        // The light at the heart, on whatever faces it.
        vec3 to = heart - at;
        float l2 = dot(to, to);
        float warm = clamp(dot(nor, to / sqrt(l2)), 0.0, 1.0) / (0.35 + 0.35 * l2);
        // Ropes that pass under are darker where they pass.
        float under = 0.65 + 0.35 * smoothstep(-0.9, 0.3, got.z);
        col = base * (0.06 + 0.85 * dif) * occ * under;
        col += base * note * note * (0.35 + 0.5 * pulse * min(SND_LEVEL, 1.0)) * occ;
        col += ink(hue + 0.14) * warm * 1.5 * (1.0 - drop) * occ;
        vec3 ref = reflect(rd, nor);
        float shine = pow(clamp(dot(ref, key), 0.0, 1.0), 22.0);
        col += mix(ink(h + 0.12), vec3(1.0), 0.5) * shine * (0.35 + 0.9 * hat) * (0.6 + 0.4 * yarn) * occ;
        float band = min(sndSpectrum(clamp(0.06 + 0.24 * r, 0.0, 0.95)), 1.0);
        float ring = hero ? (r - gWave.x) * 1.4 : (r - 2.0 * gWave.x - 0.5 * at.z) * 0.6;
        col += ink(hue + 0.55) * smoothstep(0.75, 1.0, across) * (0.30 + 1.0 * band * band + 1.6 * beat * exp(-ring * ring));
        float fres = pow(1.0 - clamp(-dot(nor, rd), 0.0, 1.0), 3.0);
        col += ink(h + 0.35) * fres * (0.35 + 0.3 * max(treb, 0.0) * pulse) * occ;
        float deep = 1.0 - exp(-(hero ? 0.0004 : 0.0012) * t * t * (1.0 + drop));
        if (!hero) col *= mix(0.38, 1.0, drop);
        col = mix(col, ink(hue + 0.55) * 0.13, deep);
    }
    vec3 to = heart - ro;
    float hz = dot(to, rd), hq = dot(to, to) - hz * hz;
    float seen = hit && t < hz ? 0.35 : 1.0;
    col += ink(hue + 0.14) * step(0.0, hz) * (0.05 / (0.05 + hq)) * (0.8 + 0.5 * bass * pulse) * seen;
    col += ink(hue + 0.14) * step(0.0, hz) * 0.05 / (0.25 + hq);

    col *= 1.0 - 0.5 * dot(vUv - 0.5, vUv - 0.5);
    col = max(mix(vec3(dot(col, vec3(0.3, 0.6, 0.1))), col, 1.18), 0.0) * 1.7;
    col = col / (1.0 + 0.55 * col);
    fragColor = vec4(grade(col), 1.0);
}

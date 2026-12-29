#version 300 es
#define VIEW_OWNS_SHAPE
precision highp float;
precision highp sampler2D;

in vec2 vUv;
out vec4 fragColor;

//#include lib_scene_uniforms
//#include lib_scene_motion
//#include lib_camera
//#include lib_shapes
//#include lib_palette
//#include lib_scene_grade
//#include lib_neon

// Solar: a sun whose magnetic field can be seen. Ropes of light arch from spot to spot in long arcades, small loops under
// great ones; each rope is a twist of ropes, and those of threads. The surface boils in granules within granules, combed
// into whorls round the spots, and the same field lines run on outward and fill the whole sky.
//
// Fractal family: field lines. The whorls and the corona are the lines of one field, the sum of the angles at which each
// pair of spots is seen (a complex potential), drawn at several sizes of thread. The loops are the circles through both
// spots of a pair, which are the lines of the same field above it.
//
// ---- audio ------------------------------------------------------------------
//
//   bass       the loops rise from the surface and sink back
//   kick       a front of light runs out from the middle of the disc, over the limb and away along the field lines
//   snare      the ropes light up from both feet to the top
//   mids       wind the ropes
//   treble     the finest threads of the corona; hats the sparks where ropes stand on the spots
//   notes      each loop of an arcade has a note
//   pitch      how far the corona reaches
//   bars       every two bars one region winds itself up, snaps and throws a shell of light
//   build      the eye comes down toward the arcades bar by bar, the net heats up to white gold, small loops rise all over
//   drop       we fly low over the surface, down the nave of an endless arcade: loops in loops in loops pass
//              overhead, snap at the top and close again, and fine rays fill the sky
//
// Morph raises tall loops, Warp bends the threads, Turbulence stirs the granules, Spawn adds loops, Fractal frays the ropes
// into finer threads, Front layer thickens them, Back layer lights the corona, Shapes melts the shape graph into the sun.
// Knobs: PULSE how the music swells and lights the loops; TEXTURE from a smooth sun to granules in granules and frayed
// ropes; FLOW how fast it boils, runs and turns; TONE the hues, from ember to plasma; BUILD how high the loops stand;
// SPACE from a small sun in a wide corona to a close one.
//
// Cost: the sphere, the loops and the shell are all met exactly; nothing is marched unless Shapes is on. Own code.

#define SO_TAU 6.2831853
#define SO_REGIONS 6
#define SO_LOOPS 12
#define SO_NAVE 21
#define SO_SMALL 160

vec3 gInk[12];
float gT;
vec3 gUp[SO_REGIONS];     // where a region stands
vec3 gAx[SO_REGIONS];     // from its one spot to the other
vec3 gAlong[SO_REGIONS];  // along its arcade
float gWide[SO_REGIONS];  // half the way between its spots

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    vec3 x = vec3(0.0, 4.0, 8.0) - fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x.x + k), 0.0), b = max(1.0 - abs(x.y + k), 0.0), c = max(1.0 - abs(x.z + k), 0.0);
    a.x += max(-x.z - 3.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}

vec3 hash3(vec3 p) {
    p = fract(p * vec3(0.1031, 0.1030, 0.0973));
    p += dot(p, p.yxz + 33.33);
    return fract((p.xxy + p.yxx) * p.zyx);
}

/** Cells on the sphere: how far from the edge of its own cell p is (0 at the edge), a number of the cell's own, the bare way, and how far the next edge is. */
vec4 cells(vec3 p, vec3 up, float boil, bool great) {
    vec3 c = floor(p), m = p - c - 0.5, ra = vec3(9.0);
    float a = 8.0, b = 8.0, who = 0.0, wall = 8.0, next = 8.0;
    // The great cells go round twice: first for the nearest seed, then for the way to every wall of its cell.
    int rounds = great ? 54 : 27;
    for (int i = 0; i < 54; i++) {
        if (i >= rounds) break;
        int k = (i + 13) % 27;     // the middle one first: most of the others are then too far
        vec3 o = vec3(float(k % 3), float((k / 3) % 3), float(k / 9)) - 1.0;
        // Far corners cannot hold the nearest or the next.
        vec3 e = max(abs(o - m) - 0.36, 0.0);
        if (dot(e, e) > (i < 27 ? b : a + 0.8)) continue;
        vec3 h = hash3(c + o + 90.0);
        vec3 r = o - m + 0.36 * sin(SO_TAU * h + boil * (0.6 + h.zxy));
        float d = dot(r, r);
        if (i > 26) {
            // Measured along the surface, so that a wall which lies flat under it does not show as a patch.
            vec3 g = r - ra;
            bool other = dot(g, g) > 1.0e-6;
            g -= up * dot(g, up);
            if (other) {
                d = (d - a) / max(length(g), 0.05);
                if (d < wall) { next = wall; wall = d; } else next = min(next, d);
            }
        } else if (d < a) { b = a; a = d; ra = r; who = h.x; } else if (d < b) b = d;
    }
    return vec4(wall, who, sqrt(b) - sqrt(a), next);
}

/** The angle of the field at q on the sphere: every pair of spots seen from there. Its level lines are the field's. */
float whorl(vec3 q, out float spot, out float fibre) {
    float s = 0.0;
    spot = 0.0;
    fibre = 0.0;
    for (int i = 0; i < SO_REGIONS; i++) {
        vec3 c = gUp[i];
        vec2 z = vec2(dot(q, gAx[i]), dot(q, gAlong[i])) / max(1.0 + dot(q, c), 0.03);
        float a = 0.5 * gWide[i];
        vec2 u = z - vec2(a, 0.0), v = z + vec2(a, 0.0);
        s += atan(u.y, u.x) - atan(v.y, v.x);
        // The spot that leads is large and whole; those behind it are small, and broken by bridges of light.
        float lu = length(u) * 2.0, lv = length(v) * 2.0;
        float big = (i & 1) == 1 ? 0.36 : (i == 0 ? 1.10 : (i == 2 ? 0.80 : 0.58));
        float round_ = atan(u.y, u.x);
        spot = max(spot, smoothstep(0.120, 0.030, lu / big + 0.022 * sin(3.0 * round_ + float(i)) + 0.020 * sin(7.0 * round_ + 40.0 * lu) + 0.012 * sin(16.0 * round_)));
        spot = max(spot, 0.75 * smoothstep(0.075, 0.03, lv + 0.030 * sin(2.0 * atan(v.y, v.x) + 60.0 * lv + float(i))));
        fibre = max(fibre, smoothstep(0.85, 0.12, min(lu, lv)));
    }
    return s;
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    float awake = 1.0 - neonQuiet();
    float pulse = 2.0 * k0;
    float kick = min(neonKick(), 1.0) * awake;
    float snare = min(sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)), 1.0) * awake;
    float hat = min(neonSparkle(), 1.0) * awake;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2);
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2);
    float treb = clamp(sndLevel(SND_TREBLE_ATT), 0.0, 1.2);
    float into = clamp(SND_BAR_PHASE, 0.0, 1.0);
    into = mix(into, smoothstep(0.0, 1.0, into), 0.6);
    float bars = SND_BAR_COUNT + into;
    float climb = min(SND_CLIMB, 5.0);
    float held = SND_IN_BUILD;
    float drop = SND_IN_DROP;
    float sect = SND_SECTION_GLIDE;
    float pace = 0.3 + 1.4 * k2;
    float high = mix(0.4, clamp(SND_PITCH_HEIGHT, 0.0, 1.0), clamp(SND_PITCH_CONFIDENCE, 0.0, 1.0));

    gT = 0.5 * (uSoundTimeSped.x + uSoundTimeSped.y) * pace;
    float tone = -0.07 + 0.55 * (k3 - 0.5) + 0.006 * bars + 0.07 * sect;
    for (int i = 0; i < 12; i++) {
        float t = float(i) / 12.0;
        vec3 c = 0.5 + 0.5 * cos(SO_TAU * (vec3(0.02, 0.30, 0.62) + t));
        gInk[i] = neonPal(mix(c, c * c * 1.4, 0.8), t);
    }

    // ---- the regions ----
    for (int i = 0; i < SO_REGIONS; i++) {
        float f = float(i);
        float lon = f * 1.22 + 0.3 * sin(f * 2.3), lat = 0.42 * sin(f * 2.6 + 0.5);
        if (i == SO_REGIONS - 1) { lon = 0.0; lat = 1.25; }
        vec3 c = vec3(cos(lat) * cos(lon), sin(lat), cos(lat) * sin(lon));
        vec3 e = normalize(cross(vec3(0.02, 1.0, 0.05), c));
        float a = 0.5 * sin(f * 1.7) + 0.12 * sin(0.3 * gT + f);
        vec3 n = cross(c, e);
        gUp[i] = c;
        gAx[i] = cos(a) * e + sin(a) * n;
        gAlong[i] = cross(c, gAx[i]);
        gWide[i] = 0.40 + 0.09 * sin(f * 3.1);
    }

    // ---- where we are: round the sun, then low over it ----
    float orbit = 0.30 * bars * pace + 0.4;
    float tilt = 0.22 * sin(0.7 * bars) + 0.10 * sect;
    float dist = (2.75 + 0.60 * sin(1.05 * bars + 2.2) - 0.20 * climb) * exp2(-0.9 * (k5 - 0.5)) / clamp(uSceneView.x, 0.62, 1.0);
    vec3 far = dist * vec3(cos(tilt) * cos(orbit), sin(tilt), cos(tilt) * sin(orbit));
    vec3 aim = 0.55 * vec3(sin(0.8 * bars), cos(0.63 * bars), sin(0.5 * bars));
    vec3 upw = normalize(vec3(0.25 * sin(0.4 * bars), 1.0, 0.0));
    // The nave runs round a great circle a little off the regions' own belt.
    float ride = 0.34 * bars * pace;
    vec3 pole = normalize(vec3(0.35, 0.90, -0.25));
    vec3 g0 = normalize(cross(pole, vec3(0.0, 0.0, 1.0))), g1 = cross(pole, g0);
    vec3 here = cos(ride) * g0 + sin(ride) * g1, fore = -sin(ride) * g0 + cos(ride) * g1;
    float push = smoothstep(0.0, 1.0, drop);
    vec3 low = here * (1.13 + 0.025 * sin(1.1 * bars) + 0.10 * (k5 < 0.5 ? 0.5 - k5 : 0.0)) + pole * 0.06 * sin(0.9 * bars);
    vec3 ro = mix(far, low, push);
    float hold = length(ro), want = mix(length(far), length(low), push);
    ro *= max(hold, min(want, 1.17)) / max(hold, 1.0e-3);
    vec3 to = mix(normalize(aim - far), normalize(fore + here * (-0.16 + 0.10 * sin(0.8 * bars)) + 0.12 * pole * sin(0.6 * bars)), push);
    vec3 fw = normalize(to);
    vec3 up0 = normalize(mix(upw, normalize(here + 0.25 * sin(0.7 * bars) * pole), push));
    vec3 rt = normalize(cross(up0, fw)), up = cross(fw, rt);
    float focal = mix(1.75, 1.05, push) * uCamFocal / 1.6;
    vec3 look = uCamBasis * vec3(uv, focal);
    vec3 rd = normalize(rt * look.x + up * look.y + fw * look.z);
    float px = 2.0 / uResolution.y / focal;

    // ---- the sun's face ----
    float mid = dot(ro, rd), off2 = dot(ro, ro) - mid * mid;
    float ball = 1.0 + 0.015 * bass * pulse;
    float seen = -1.0;
    float off = sqrt(max(off2, 0.0));
    if (mid < 0.0 && off < ball) seen = -mid - sqrt(ball * ball - off2);
    vec3 norm = vec3(0.0);
    float shapeHue = 0.0;
    if (uShapeMix > 0.0) {
        // The shape graph melts in, and then the sun is no ball any more.
        float t = max(-mid - SHAPES_REACH, 0.0);
        seen = -1.0;
        int most = int(min(uSteps, 72.0));
        for (int i = 0; i < 76; i++) {
            if (i >= most) break;
            vec3 p = ro + rd * t;
            float hue = 0.0;
            float d = shapesInto(length(p) - ball, p, hue);
            if (d < 0.002) { seen = t; shapeHue = hue; break; }
            t += d * 0.9;
            if (t > -mid + SHAPES_REACH) break;
        }
    }

    vec3 col = vec3(0.0);
    float hot = held * smoothstep(0.0, 4.0, climb) + 0.35 * drop;
    float front = 5.0 * (1.0 - sqrt(kick));
    float frontOn = smoothstep(0.0, 0.3, kick) * (1.0 - 0.7 * smoothstep(0.6, 1.0, kick)) * pulse;
    if (seen > 0.0) {
        vec3 p = ro + rd * seen;
        norm = normalize(p);
        float face = clamp(-dot(norm, rd), 0.0, 1.0);
        float hp = px * seen / max(face, 0.12);
        vec3 q = norm + 0.018 * (1.0 + 2.5 * neonChaos()) * sin(norm.yzx * 9.0 + vec3(0.5, 0.37, 0.41) * gT);
        float spot, fibre;
        float s = whorl(q, spot, fibre);
        // Great cells, in them small ones, in those smaller, down to what a pixel can show.
        float rough = min(2.0 * k1, 1.0), grain = 1.0, net = 0.0, own = 0.5, small = 0.5, knot = 0.0, f = 4.2, edgeOf = 0.0;
        for (int i = 0; i < 4; i++) {
            float on = (1.0 - smoothstep(0.10, 0.30, hp * f)) * (i > 0 ? rough : 1.0);
            if (on <= 0.0) { if (i == 1) grain = 0.62; break; }
            vec4 c = cells(q * f, norm, (0.25 + 0.25 * float(i)) * gT, i == 0);
            if (i == 0) { net = smoothstep(0.11, 0.0, c.x); own = mix(0.5, c.y, smoothstep(0.0, 0.15, c.z)); edgeOf = c.z; knot = exp(-3.2 * (c.x + c.w)); }
            else grain *= mix(1.0, (i == 1 ? 0.28 : 0.45) + (i == 1 ? 0.95 : 0.80) * smoothstep(0.0, 0.42, c.z), on * (0.75 + 0.5 * k1));
            if (i == 1) small = mix(0.5, c.y, smoothstep(0.0, 0.12, c.z));
            f *= 3.3;
        }
        // Near the spots the granules are combed along the field.
        float hair = 0.5 + 0.5 * sin(11.0 * s + 5.0 * edgeOf + 2.5 * sin(3.0 * s));
        float hair2 = 0.5 + 0.5 * sin(29.0 * s + 4.0 * sin(3.0 * s));
        hair = mix(hair, hair * (0.45 + 0.9 * hair2), 1.0 - smoothstep(0.004, 0.018, hp));
        float body = mix(grain, 0.15 + 1.1 * hair * hair, fibre * (0.35 + 0.5 * k1 + 0.15 * neonFlow()));
        float heat = 0.14 + 0.72 * body + 0.22 * net - 0.55 * spot + 0.16 * (small - 0.5);
        float hue = tone + 0.05 - 0.13 * (heat - 0.4) + 0.05 * (own - 0.5) + 0.07 * fibre + shapeHue;
        vec3 deep = ink(hue + 0.16), warm = ink(hue);
        vec3 skin = mix(deep * 0.30, warm, smoothstep(0.15, 0.80, heat)) * (0.22 + 0.95 * heat * heat);
        skin += ink(tone + 0.02) * net * net * (0.20 + 0.30 * bass) * (1.0 - spot);
        // In the build the net heats up from its knots, to white gold.
        skin *= 1.0 + 0.85 * hot;
        skin += ink(tone - 0.03) * hot * (0.16 * body + 0.30 * net * (0.4 + body)) * (1.0 - spot);
        skin += (ink(tone - 0.04) + vec3(0.55, 0.50, 0.38)) * knot * (0.12 + 1.05 * hot + 0.5 * hat * hot) * (0.10 + 0.90 * knot * knot + 0.25 * net) * (1.0 - spot);
        // A spot is no hole: the lines that dive into it are seen in it, in the colour of the sky.
        skin = mix(skin, ink(tone + 0.34 + 0.10 * hair2) * (0.10 + 0.85 * hair2 * hair2 * (0.4 + 0.6 * hair)), 0.85 * spot);
        float round_ = length(norm - normalize(ro)) * 1.6;
        float hit = round_ - front;
        skin += ink(tone + 0.10) * exp(-14.0 * hit * hit) * frontOn * (0.25 + 0.9 * body);
        // The edge of the disc is cooler, and burns in a thin line.
        skin *= 0.35 + 0.65 * pow(face, 0.45);
        skin += ink(tone + 0.52) * pow(1.0 - face, 5.0) * 0.5;
        // The last pixel of the disc runs over into the glow outside it.
        if (uShapeMix <= 0.0) skin = mix(ink(tone + 0.04) * (0.55 + 0.35 * bass), skin, smoothstep(0.0, 2.5 * px * seen, ball - off));
        col = skin;
    }

    // ---- the corona: the same field, run out over the sky ----
    vec3 centre = vec3(dot(-ro, rt), dot(-ro, up), dot(-ro, fw));
    vec3 v3 = vec3(dot(rd, rt), dot(rd, up), dot(rd, fw));
    // Which way round the sun this ray passes, and how far out.
    vec3 near = ro - rd * mid;
    if (seen < 0.0) {
        float r = max(mid < 0.0 ? off : length(ro), 1.0);
        vec3 q = near / max(off, 1.0e-3);
        float s = 0.0, along = 0.0;
        vec2 z = vec2(dot(near, rt), dot(near, up));
        if (push > 0.0) z = mix(z, vec2(dot(near, pole), dot(near, here)), push);
        for (int i = 0; i < SO_REGIONS; i++) {
            vec3 a = gUp[i] + 0.9 * gWide[i] * gAx[i], b = gUp[i] - 0.9 * gWide[i] * gAx[i];
            vec2 u = z - 0.92 * vec2(dot(a, rt), dot(a, up)), v = z - 0.92 * vec2(dot(b, rt), dot(b, up));
            s += atan(u.y, u.x) - atan(v.y, v.x);
            along += 0.5 * log(max(dot(u, u), 1.0e-3) / max(dot(v, v), 1.0e-3));
        }
        s += 2.0 * atan(z.y, z.x);
        float out_ = log(r);
        s += 0.25 * sin(3.0 * out_ - 0.4 * gT) * (0.4 + neonFlow());
        float thick = 0.5 + 0.5 * sin(3.0 * s + 0.35 * along);
        float thin = 0.5 + 0.5 * sin(10.0 * s + 2.0 * sin(2.0 * s) - 0.3 * gT);
        float hair = 0.5 + 0.5 * sin(31.0 * s + 3.0 * sin(5.0 * s));
        float reach = (0.95 + 0.6 * high + 0.5 * bass * k0) * (1.0 + 0.7 * uBackLayer);
        float fall = exp(-out_ * 2.1 / reach);
        float streamer = 0.35 + 0.65 * sndSpectrum(0.08 + 0.7 * thick);
        thin *= thin; hair *= hair * hair;
        float light = fall * (0.07 + 0.42 * (1.0 - 0.72 * push) * thick * thick * thin + (0.40 + 0.45 * treb) * 1.8 * k1 * (0.1 + k1) * hair * (0.35 + thick * thin)) * (0.6 + 0.8 * streamer);
        float hit = 1.6 + 1.9 * out_ - front;
        light *= 1.0 + 2.2 * exp(-5.0 * hit * hit) * frontOn;
        // Fine rays stand on the limb and reach across the whole sky.
        float th = atan(z.y, z.x) + 0.05 * sin(3.0 * s) + 0.02 * sin(4.0 * out_ - 0.5 * gT);
        vec3 comb = 0.5 + 0.5 * sin(th * vec3(38.0, 91.0, 211.0) + vec3(0.13, -0.21, 0.17) * gT + 2.0 * sin(th * vec3(7.0, 17.0, 31.0)));
        comb *= comb; comb *= comb;
        float rays = comb.x * (0.35 + comb.y) + 0.55 * comb.y * comb.z + 0.35 * comb.z * k1;
        light += fall * rays * (0.12 + 0.95 * push) * (0.5 + 0.7 * treb + 0.4 * streamer);
        // Knots of plasma ride out along the lines.
        float knot = 0.5 + 0.5 * sin(9.0 * out_ + 3.0 * sin(s * 2.0) - 1.6 * gT);
        light += fall * knot * knot * knot * thin * thick * 0.35;
        vec3 sky = mix(ink(tone + 0.36), ink(tone + 0.46 + 0.14 * thin), thick);
        col = sky * light * 1.5 + ink(tone + 0.34) * 0.05;
        col += mix(ink(tone + 0.04), ink(tone + 0.22), smoothstep(0.0, 0.10, r - 1.0)) * exp(-(r - 1.0) * 17.0) * (0.55 + 0.35 * bass);
    }
    float wall = seen > 0.0 ? seen : 1.0e3;

    // ---- the ropes ----
    float loud = 0.55 + 0.45 * pulse;
    float round2 = 0.5 * bars, turnOf = floor(round2), wind = round2 - turnOf;
    int threads = uSteps < 50.0 ? 4 : 5;
    vec3 ropes = vec3(0.0);
    float lift = 1.1 * (k4 - 0.5) + 0.45 * (bass - 0.45) * pulse + 0.8 * neonForm();
    // The part of the ray that runs low enough over the face to meet a small loop, as a span of heights.
    float skirt = sqrt(max(1.44 - off2, 0.0));
    vec2 span = ro.z + rd.z * vec2(max(-mid - skirt, 0.0), min(max(-mid + skirt, 0.0), wall));
    span = vec2(min(span.x, span.y) - 0.22, max(span.x, span.y) + 0.22);
    // They stand in order of height, so that only those in the span are looked at.
    float first = clamp(ceil((1.0 - span.y) * 0.5 * float(SO_SMALL) - 0.5), 0.0, float(SO_SMALL));
    float last = clamp(floor((1.0 - span.x) * 0.5 * float(SO_SMALL) - 0.5), -1.0, float(SO_SMALL) - 1.0);
    for (int i = 0; i < SO_REGIONS + 2; i++) {
        bool nave = i == SO_REGIONS, tiny = i > SO_REGIONS;
        if ((nave && drop <= 0.0) || (tiny && off2 > 1.44)) continue;
        vec3 c = nave || tiny ? here : gUp[i];
        // One region after another winds itself up for two bars and snaps.
        float mine = nave || tiny ? 0.0 : step(abs(mod(turnOf, float(SO_REGIONS)) - float(i)), 0.5);
        float ripe = mine * wind * wind * (1.0 - smoothstep(0.86, 1.0, wind));
        if (!nave && !tiny) {
            // Is this region anywhere near the ray?
            float tall = gWide[i] * 1.1 * max(0.70 + 1.5 * ripe + lift, 0.0);
            float R = sqrt(1.2 * gWide[i] * gWide[i] + tall * tall);
            float reach = max(0.5 * (tall + R), R) + 0.40;
            vec3 m = c * (0.92 + 0.5 * (tall + R)) - ro;
            float b = dot(m, rd);
            if (dot(m, m) - b * b > reach * reach || b < -reach || b > wall + reach) continue;
        }
        int count = tiny ? int(last - first) + 1 : nave ? SO_NAVE : int(min(6.0 + climb * 0.8 + 5.0 * uSpawn, float(SO_LOOPS)));
        for (int j = 0; j < SO_SMALL; j++) {
            if (j >= count) break;
            // Which of them it is: 113 undoes a step of 17 round the 160.
            float at_ = first + float(j), f = tiny ? mod(at_ * 113.0, float(SO_SMALL)) : float(j);
            float born = tiny ? clamp(20.0 + 40.0 * climb + 120.0 * drop - f, 0.0, 1.0) : nave ? smoothstep(0.0, 0.7, drop * 1.6 - 0.03 * f) : clamp(6.0 + climb * 0.8 + 5.0 * uSpawn - f, 0.0, 1.0);
            if (born <= 0.0) continue;
            vec3 stand, ax;
            float half_, rise, lean, fade = born, id, cut = -1.0;
            if (tiny) {
                // Small loops all over the face: they come up, stand and snap, each in its own time.
                id = f + 90.0;
                float z = 1.0 - (2.0 * at_ + 1.0) / float(SO_SMALL), a = 2.3999632 * at_;
                stand = vec3(sqrt(1.0 - z * z) * vec2(cos(a), sin(a)), z);
                float hide = dot(stand - ro, stand);
                float b = dot(stand - ro, rd);
                if (hide > 0.25 || dot(stand - ro, stand - ro) - b * b > 0.05) continue;
                float life = fract(0.25 * bars + 0.618 * f);
                float up_ = smoothstep(0.0, 0.35, life);
                cut = 2.6 * smoothstep(0.72, 1.0, life);
                fade *= smoothstep(0.0, 0.12, life) * smoothstep(1.0, 0.86, life);
                ax = normalize(cross(stand, vec3(sin(3.0 * f), cos(5.0 * f), 0.4)));
                half_ = 0.058 + 0.026 * sin(2.3 * f);
                rise = half_ * (-0.35 + 1.25 * up_ + 0.3 * sin(1.7 * f));
                // They lean well over, so that they are arches from above too, and each foot stands in a white-gold knot.
                lean = (mod(f, 2.0) < 0.5 ? 1.0 : -1.0) * (1.0 + 0.3 * sin(4.1 * f));
                c = cross(stand, ax);
                if (seen > 0.0) {
                    vec3 s = ro + rd * seen, f1 = s - ball * normalize(stand + ax * half_), f2 = s - ball * normalize(stand - ax * half_);
                    float foot = exp(-dot(f1, f1) * 9000.0) + exp(-dot(f2, f2) * 9000.0);
                    ropes += (ink(tone - 0.04) + vec3(0.55, 0.50, 0.38)) * foot * fade * smoothstep(0.0, 0.2, life) * (1.4 + 0.8 * hot);
                }
            } else if (nave) {
                // Hoops at even steps along the way, coming on as we fly.
                float gap = 0.125, gen = mod(f, 3.0);
                // Loops in loops in loops at every station.
                float n = floor(ride / gap) + floor(f / 3.0);
                float th = n * gap;
                id = mod(n, 64.0) + 21.0 * gen;
                stand = cos(th) * g0 + sin(th) * g1;
                vec3 on = -sin(th) * g0 + cos(th) * g1;
                ax = normalize(pole + 0.35 * sin(1.7 * id) * on);
                float part = gen < 0.5 ? 1.0 : (gen < 1.5 ? 0.60 : 0.34);
                float life = fract(0.25 * bars + 0.382 * id);
                cut = 2.6 * smoothstep(0.78, 1.0, life);
                fade *= smoothstep(0.0, 0.10, life) * smoothstep(1.0, 0.90, life);
                half_ = (0.29 + 0.06 * sin(2.1 * n)) * part;
                rise = (0.19 + 0.10 * sin(1.3 * n + 0.5 * gT)) * part * mix(0.2, 1.0, smoothstep(0.0, 0.3, life));
                lean = 0.22 * sin(2.9 * n);
                fade *= smoothstep(6.0, 4.0, n - ride / gap) * smoothstep(-0.1, 0.5, n + 0.6 - ride / gap);
                c = on;
            } else {
                id = f + 7.0 * float(i);
                float x = mod(f * 0.618 + 0.31, 1.0) * 2.0 - 1.0;
                bool small = (j & 1) == 1;
                stand = normalize(gUp[i] + gAlong[i] * x * 0.26);
                ax = normalize(gAx[i] + gAlong[i] * (0.45 * sin(2.4 * f + 0.2 * gT) + 0.5 * ripe));
                half_ = gWide[i] * (small ? 0.42 : 0.80 + 0.25 * sin(1.9 * f));
                rise = half_ * (0.35 + 0.35 * sin(1.3 * f + float(i)) + 1.5 * ripe);
                lean = 0.7 * x;
                c = gAlong[i];
            }
            float note = sndChroma(mod(id * 5.0, 12.0)) * awake;
            rise += half_ * lift;
            vec3 u = normalize(stand + lean * c);
            ax = normalize(ax - u * dot(ax, u));
            vec3 n = cross(ax, u);
            vec3 C = stand * (tiny ? ball : 0.985) + u * rise;
            float R = sqrt(half_ * half_ + rise * rise);
            float fat = R * (nave ? 0.085 : (tiny ? 0.12 : 0.10)) * (1.0 + 0.4 * uFrontLayer);
            vec3 m = C - ro;
            float tc = dot(m, rd);
            float miss = dot(m, m) - tc * tc;
            float outer = R + 3.0 * fat;
            if (miss > outer * outer) continue;
            float half2 = sqrt(max(R * R - miss, 0.0));
            float was = -1.0e3;
            for (int side_ = 0; side_ < 2; side_++) {
                float t = tc + (side_ == 0 ? -half2 : half2);
                vec3 k = vec3(0.0);
                for (int e = 0; e < 8; e++) {
                    if (e > 3 && !nave) break;
                    vec3 w = rd * t - m;
                    w -= n * dot(w, n);
                    k = w * R * inversesqrt(max(dot(w, w), 1.0e-6));
                    float t1 = dot(m + k, rd);
                    t += (e < 3 ? 1.4 : 1.0) * (t1 - t);
                }
                if (abs(t - was) < 0.25 * fat) break;
                was = t;
                if (t < 0.02 || t > wall + fat) continue;
                vec3 at = C + k;
                float clear = (tiny ? smoothstep(ball - 0.004, ball + 0.004, length(at)) : smoothstep(0.985, 1.03, length(at))) * smoothstep(0.02, 0.12, t);
                if (clear <= 0.0) continue;
                vec3 T = cross(n, k) / R;
                vec3 across = cross(T, rd);
                float slant = dot(across, across);
                across *= inversesqrt(max(slant, 1.0e-4));
                float d = dot(rd * t - m - k, across);
                // The rope is loose at the top and tight where it stands.
                float way = atan(dot(k, ax), dot(k, u));       // 0 at the top
                float open_ = fat * (0.45 + 0.75 * cos(clamp(way * 0.6, -1.5, 1.5)));
                float loose = length(rd * t - m - k) - abs(d);
                float keep = (1.0 - smoothstep(1.3, 2.2, abs(d) / open_)) * (1.0 - smoothstep(0.5, 1.5, loose / open_)) * smoothstep(0.01, 0.12, slant) * (1.0 - smoothstep(wall, wall + fat, t));   // not where we look down its length
                // Snapped at the top: the two ends draw back, white where they are torn.
                float torn = 0.0;
                if (cut > 0.0) { keep *= smoothstep(cut - 0.10, cut + 0.10, abs(way)); torn = exp(-abs(abs(way) - cut) * 6.0); }
                if (keep <= 0.0) continue;
                vec2 fr = vec2(dot(k, across) / R, dot(n, across));
                float fine = tiny ? 0.065 : 0.040, w = max(open_ * fine, px * t * 0.7);
                float turn_ = way * (2.2 + 1.6 * mids + 5.0 * ripe) + 0.35 * gT + 2.0 * f;
                float sum = 0.0, core = 0.0;
                for (int b = 0; b < threads; b++) {
                    if (tiny && b > 2) break;
                    float a = SO_TAU * float(b) / float(tiny ? 3 : threads) + turn_;
                    vec2 o = open_ * vec2(cos(a), sin(a));
                    for (int e = 0; e < 3; e++) {
                        float a2 = 2.0943951 * float(e) - 3.1 * turn_ + float(b);
                        vec2 o2 = o + open_ * (0.02 + 0.62 * k1 + 0.4 * uFractal) * vec2(cos(a2), sin(a2));
                        float x = (d - dot(o2, fr)) / w;
                        x *= x;
                        // Threads on the near side of the rope are the brighter ones.
                        sum += (0.65 + 0.35 * sin(a)) / (1.0 + x * x);
                    }
                }
                sum *= min(open_ * fine / w * (tiny ? 1.5 : 1.0), 1.0);
                core = exp(-d * d / (open_ * open_) * 1.2);
                float up_ = abs(way) / 2.4;                      // 0 at the top, 1 at the feet
                float run = 0.5 + 0.5 * sin(way * 5.0 - 1.4 * gT + 1.7 * id);
                float climbOn = exp(-14.0 * (up_ - sqrt(snare)) * (up_ - sqrt(snare))) * smoothstep(0.0, 0.2, snare);
                float power = keep * fade * clear * (0.40 + 0.45 * run * run + loud * (1.1 * note * note + 0.9 * climbOn) + 1.4 * ripe + 1.6 * torn);
                float hue = tone - 0.05 + 0.14 * fract(id * 0.618) + 0.12 * (1.0 - up_) + (nave ? 0.42 * fract(id * 0.382) : 0.0);
                vec3 dye = ink(hue);
                ropes += (dye + 0.20 * sum * sum) * sum * power * (nave ? 1.0 : (tiny ? 0.42 + 0.25 * hot : 0.72)) + ink(hue + 0.12) * core * power * 0.10;
                // Sparks where it stands on the spot.
                float foot = length(at) - 1.0;
                ropes += (0.4 + dye) * exp(-900.0 * foot * foot) * min(sum, 1.5) * keep * fade * (0.15 + 0.9 * hat);
            }
        }
    }

    // ---- the shell that is thrown when a region snaps ----
    float gone = round2 - 0.93 - floor(round2 - 0.93);
    float from = mod(floor(round2 - 0.93), float(SO_REGIONS));
    vec3 dir = gUp[int(from)];
    float size = 0.15 + 2.2 * (1.0 - (1.0 - gone) * (1.0 - gone));
    vec3 heart = dir * (0.85 + 0.75 * size);
    vec3 h = heart - ro;
    float hb = dot(h, rd), hm = dot(h, h) - hb * hb;
    float lit = smoothstep(0.0, 0.06, gone) * (1.0 - smoothstep(0.35, 0.95, gone)) * (0.7 + 0.9 * drop) * min(awake + 0.2, 1.0);
    if (hm < size * size && lit > 0.0) {
        float s = sqrt(size * size - hm);
        for (int k = 0; k < 2; k++) {
            float t = hb + (k == 0 ? -s : s);
            if (t < 0.05 || t > wall) continue;
            vec3 q = (rd * t - h) / size;
            float skim = 1.0 - s / size;
            float a = dot(q, dir), b = atan(dot(q, gAx[int(from)]), dot(q, gAlong[int(from)]));
            float lace = 0.5 + 0.5 * sin(8.0 * b + 9.0 * a + 3.0 * sin(5.0 * a + 2.0 * b));
            lace = pow(lace, 5.0) + 0.6 * pow(0.5 + 0.5 * sin(5.0 * b - 14.0 * a), 7.0);
            ropes += ink(tone + 0.32 + 0.12 * a) * lit * (0.9 * lace * (0.3 + skim) + 0.40 * pow(skim, 4.0)) * smoothstep(-0.95, -0.3, a) * smoothstep(0.05, 0.6, t);
        }
    }
    col *= 1.0 - 0.45 * clamp(max(ropes.r, max(ropes.g, ropes.b)), 0.0, 1.0);
    col += ropes;
    fragColor = vec4(neonFinish(col, 1.25), 1.0);
}

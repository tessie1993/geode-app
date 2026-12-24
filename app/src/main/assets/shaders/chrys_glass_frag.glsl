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
//#include lib_chrys

// Chrysanthemum Glass: a rose window that goes on for ever, and the coloured light it throws down a hall.
//
// FRACTAL: Ford's circles, the Farey sequence drawn. Over every fraction p/q on a line stands a circle 1/(q*q) wide;
// none of them ever cross, and between any two that touch stands the one of the fraction between them. Bent round a ring
// they are the tracery of a rose window: each great pane is a whole number, the ones between it the halves, the thirds,
// the fifths, down to the rim. The ring's inner edge is the rim of the next rose, so there is no last one, and in
// every pane hangs a small rose of its own. Along the vault the same circles stand straight, as arcades.
// A point finds its pane by the modular group's two moves, a step aside and a turn inside out, eight times at most.
//
// ---- audio ------------------------------------------------------------------
//
//   beat         clockwork: the rings turn against each other, one pane to a beat, and settle
//   bass         the sun behind the window
//   kick         the lead swells and lights up in a ring that runs outward through every rose
//   snare        the small roses spin half a pane
//   notes        each fraction has a note, and its panes blaze while it sounds
//   mids         swing the shafts of light
//   hats         glints on the lead
//   build        a second rose is born at the window's edge and draws in, a stage to a bar; the tracery winds up
//   drop         the wall swells and closes round us: a globe of glass, a rose at either pole, and we hang inside
//
// ---- controls ---------------------------------------------------------------
//
//   PULSE Sunbursts, TEXTURE Small roses, FLOW Clockwork, TONE Glass, BUILD Second rose, SPACE Hall
//
// Speed runs the clocks. Complexity (Morph) winds the tracery, Warp ripples the glass, Turbulence stains it, Intensity
// the light. Spawn sets a third generation of roses in the panes, Fractal more fractions, Front layer the lead,
// Back layer the arcades, Detail (steps) the shafts.
//
// Written from the number theory; no code was taken from any shader.

#define RG_TAU 6.2831853
#define RG_INKS 16
#define RG_SHAFTS 9

vec3 gInks[RG_INKS];
float gHue;
float gBeats;
float gSpin2;
float gFine;     // how much of the small roses shows
float gLeadW;
float gRing;
float gRingOn;
float gThird;
int gFolds;
float gStain;
float gNotes;

float rgSat(float x) { return clamp(x, 0.0, 1.0); }
vec2 rgDiv(vec2 a, vec2 b) { return vec2(a.x * b.x + a.y * b.y, a.y * b.x - a.x * b.y) / max(dot(b, b), 1e-6); }

void rgMix() {
    for (int i = 0; i < RG_INKS; i++) {
        float t = float(i) / float(RG_INKS);
        float h = gHue + 0.09 * sin(RG_TAU * 2.0 * t) + 0.42 * smoothstep(0.42, 0.52, t) * smoothstep(1.0, 0.92, t) - 0.20 * smoothstep(0.72, 0.80, t) * smoothstep(1.0, 0.92, t);
        vec3 c = 0.5 + 0.5 * cos(RG_TAU * (vec3(0.0, 0.34, 0.67) + h));
        c = mix(c, c * c * (3.0 - 2.0 * c), 0.9);
        gInks[i] = mix(c, pal(h), mix(0.25, 0.85, clamp(uPalLutMix, 0.0, 1.0)));
    }
}

vec3 rgInk(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 16.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0), c = max(1.0 - abs(x - 8.0 - k), 0.0), d = max(1.0 - abs(x - 12.0 - k), 0.0);
    a.x += max(x - 15.0, 0.0);
    return mat4x3(gInks[0], gInks[1], gInks[2], gInks[3]) * a + mat4x3(gInks[4], gInks[5], gInks[6], gInks[7]) * b + mat4x3(gInks[8], gInks[9], gInks[10], gInks[11]) * c + mat4x3(gInks[12], gInks[13], gInks[14], gInks[15]) * d;
}

/** What a place in the window holds: glass (its light), the lead's height 0..1, how brightly the lead burns. */
struct Pane {
    vec3 glass;
    float lead;
    float burn;
};

/** z = x + iy of the half plane carried into the modular group's home region; the fraction p/q whose circle it met. */
void rgFold(inout vec2 z, out vec2 pq, int n) {
    vec2 a = vec2(1.0, 0.0), b = vec2(0.0, 1.0);
    for (int i = 0; i < 10; i++) {
        float s = floor(z.x + 0.5);
        z.x -= s;
        a -= s * b;
        float m = dot(z, z);
        if (m >= 1.0 || i >= n) break;
        z = vec2(-z.x, z.y) / m;
        vec2 t = a;
        a = -b;
        b = t;
    }
    float sg = b.x < 0.0 ? -1.0 : 1.0;
    pq = vec2(-b.y * sg, max(abs(b.x), 1.0));
}

/** The tracery at z (one ring or one arcade, 0 < y < 1), `turn` panes round, a unit of z being `unit` wide; px a pixel. */
Pane rgPane(vec2 z, float turn, float id, float unit, float px, float wave, bool rough) {
    Pane o;
    vec2 z0 = z;
    vec2 pq;
    rgFold(z, pq, gFolds);
    float scale = z0.y / max(z.y, 1e-4) * unit;
    float d = abs(z.y - 1.0) * scale;
    float p = mod(pq.x, turn), q = pq.y;
    float seed = p * 5.0 + q * 3.0 + id * 7.0;
    float note = sndChroma(mod(p * 7.0 + q * 2.0 + id * 5.0, 12.0));
    note = note * note * gNotes;
    float tone = 0.22 * id + 0.11 * q;
    bool inPane = z.y > 1.0;
    float ringHere = gRingOn * exp(-9.0 * wave * wave);
    float w1 = gLeadW * min(unit * (0.014 + 0.018 / q), 0.020) * (1.0 + 0.9 * ringHere);
    // The ring's own edges.
    float edge = min(z0.y, 1.0 - z0.y) * unit;
    if (rough) {
        float open = smoothstep(0.0, 0.05 * unit, d);
        o.glass = rgInk(tone + (inPane ? 0.0 : 0.5)) * (inPane ? 0.45 + 1.5 * note : 0.12) * open;
        o.lead = 0.0;
        o.burn = 0.0;
        return o;
    }
    float lead = 0.0;
    vec3 g;
    if (inPane) {
        // The small rose: the pane's own disc, ringed the same way.
        float rad = 0.5 / (q * q);
        vec2 c = (z0 - vec2(pq.x / q, rad)) / rad;
        float r2 = max(length(c), 1e-4);
        float m = 5.0 + mod(floor(seed), 4.0);
        float y = -log(r2) * m / RG_TAU;
        float lev = floor(y);
        vec2 s = vec2(atan(c.x, -c.y) / RG_TAU * m + (mod(lev, 2.0) * 2.0 - 1.0) * gSpin2, y - lev);
        float u2 = r2 * rad * RG_TAU / m * unit;
        vec2 s0 = s;
        vec2 pq2;
        rgFold(s, pq2, gFolds - 3);
        float sc2 = s0.y / max(s.y, 1e-4) * u2;
        float d2 = abs(s.y - 1.0) * sc2;
        float seen = gFine * smoothstep(1.5, 7.0, u2 / px);
        float w2 = min(0.030 * u2, 0.010) * gLeadW + 0.35 * px;
        bool in2 = s.y > 1.0;
        // Panes within: bands that all touch where the circle touches the rim.
        float bnd = log2(max(s.y, 1.0));
        float hoop = fract(1.5 * bnd - 0.5 * gBeats);
        vec3 a = rgInk(tone + 0.05 + 0.06 * pq2.y + 0.04 * lev);
        vec3 b = rgInk(tone + 0.45 + 0.05 * lev);
        vec3 small = in2 ? mix(a, b, 0.75 * smoothstep(0.55, 0.75, hoop) * smoothstep(1.0, 0.85, hoop)) * (0.75 + 0.35 * cos(RG_TAU * s.x))
                         : rgInk(tone + 0.62) * (0.35 + 0.5 * smoothstep(0.86, 1.0, length(s)));
        if (gThird > 0.0 && in2) small = mix(small, b * 1.3, gThird * smoothstep(0.12, 0.04, abs(length(vec2(s.x, s.y - 1.55)) - 0.32)));
        // Far off the small rose is one colour, brighter to its middle.
        vec3 plain = mix(a, b, 0.25 + 0.35 * sin(5.0 * r2 + id)) * (1.05 - 0.5 * r2);
        g = mix(plain, small, seen);
        g *= 0.40 + 0.35 * (1.0 - r2 * r2) + 2.3 * note;
        lead = max(lead, seen * smoothstep(1.0, 0.0, d2 / w2) * 0.65);
        lead = max(lead, seen * smoothstep(1.0, 0.0, min(s0.y, 1.0 - s0.y) * u2 / w2) * 0.6);
    } else {
        // Between three circles: dark glass, a jewel in the corner, and the straight lines of that geometry.
        float jewel = length(vec2(abs(z.x) - 0.5, z.y - 0.8660254));
        g = mix(rgInk(tone + 0.58) * 0.22, rgInk(tone + 0.78) * 1.1, smoothstep(0.115, 0.085, jewel) * smoothstep(1.0, 4.0, scale / px));
        // Seen close, the jewel is a three leaved flower in rings.
        vec2 jv = vec2(abs(z.x) - 0.5, z.y - 0.8660254);
        float leaf = jewel / 0.115 / (0.72 + 0.28 * cos(3.0 * atan(jv.x, jv.y) + 3.0 * gSpin2));
        float ringJ = fract(2.5 * leaf - 0.5 * gBeats);
        vec3 bloom = mix(rgInk(tone + 0.78) * 1.1, rgInk(tone + 0.20 + 0.1 * floor(2.5 * leaf)), smoothstep(0.35, 0.5, ringJ) * smoothstep(1.0, 0.85, ringJ));
        g = mix(g, bloom * (1.15 - 0.4 * leaf), smoothstep(0.115, 0.085, jewel) * gFine * smoothstep(0.03, 0.12, scale / unit) * smoothstep(8.0, 30.0, scale / px));
        g += rgInk(tone + 0.78) * 0.45 * exp(-24.0 * max(jewel - 0.1, 0.0)) * (0.5 + note);
        lead = max(lead, 0.7 * smoothstep(1.0, 0.0, (0.5 - abs(z.x)) * scale / (0.5 * w1)) * smoothstep(1.0, 4.0, scale / px));
        lead = max(lead, 0.7 * smoothstep(1.0, 0.0, abs(jewel - 0.115) * scale / (0.4 * w1)) * smoothstep(1.0, 4.0, scale / px));
    }
    // Old glass: streaks and seeds.
    float st = sin(9.0 * z0.x + 4.0 * sin(5.0 * z0.y + seed)) * sin(7.0 * z0.y + 3.0 * sin(6.0 * z0.x));
    g *= 1.0 + (0.22 + 0.5 * gStain) * st;
    // Past the finest fraction drawn, the glass is dark and the lead closes up.
    lead = max(lead, smoothstep(1.0, 0.0, d / (w1 + 0.4 * px)));
    lead = max(lead, smoothstep(1.0, 0.0, edge / (1.6 * w1 + 0.4 * px)));
    float size = inPane ? 2.0 * unit / (q * q) : scale;
    lead = max(lead, smoothstep(2.5, 0.5, size / px) * 0.6);
    o.glass = g * (1.0 - smoothstep(0.15, 0.7, lead));
    o.lead = sqrt(rgSat(lead));
    o.burn = ringHere + 0.6 * note * (inPane ? 1.0 : 0.0);
    return o;
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = rgSat(uKnob[0]), k1 = rgSat(uKnob[1]), k2 = rgSat(uKnob[2]);
    float k3 = rgSat(uKnob[3]), k4 = rgSat(uKnob[4]), k5 = rgSat(uKnob[5]);
    float kick = rgSat(sndShaped(SND_KICK_ENV));
    float snare = rgSat(sndShaped(SND_SNARE_ENV));
    float hat = rgSat(0.7 * sndShaped(SND_HAT_ENV) + 0.35 * sndLevel(SND_TREBLE_ATT));
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2);
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2);
    float bt = uSoundTimeSped.x, mt = uSoundTimeSped.y;
    float drop = SND_IN_DROP;
    float climb = 5.0 - abs(mod(SND_CLIMB, 10.0) - 5.0);
    float bars = SND_BAR_COUNT + smoothstep(0.0, 0.7, rgSat(SND_BAR_PHASE));
    float beatEase = smoothstep(0.0, 0.55, rgSat(SND_BEAT_PHASE));

    gHue = 0.02 + 0.9 * (k3 - 0.5) + 0.009 * mt + 0.17 * SND_SECTION_GLIDE + 0.045 * climb + 0.30 * drop;
    rgMix();
    gBeats = mod(SND_BEAT_COUNT, 5040.0) + beatEase;
    gSpin2 = 0.5 * snare * 2.0 * k0 + 0.10 * mt;
    gFine = rgSat(2.0 * k1);
    gLeadW = (1.25 - 0.45 * k1) * (1.0 + 0.4 * uFrontLayer);
    gRing = -2.2 + 3.6 * (1.0 - kick);
    gRingOn = smoothstep(0.02, 0.4, kick) * 2.0 * k0;
    gThird = clamp(uSpawn, 0.0, 1.0);
    gFolds = uSteps < 60.0 ? 6 : (uFractal > 0.4 ? 9 : 8);
    gStain = clamp(uTurbulence, 0.0, 1.0);
    gNotes = 0.4 + 1.2 * k0;

    // The room: a floor, a round vault, the window at the end; the drop lets the walls go and bends the window round us.
    float far = mix(2.9, 1.75, k5 < 0.5 ? 1.0 - 2.0 * k5 : 0.0) + 1.5 * max(k5 - 0.5, 0.0) * 2.0;
    float D = mix(far * (1.0 + 0.16 * sin(0.7854 * bars)) - 0.28 * rgSat(0.25 * climb) * far, 1.9, drop);
    D *= 1.0 - 0.12 * uCamDolly;
    float bend = drop * (0.62 + 0.10 * bass) + 0.10 * rgSat(0.3 * climb) * (1.0 - drop);
    float hall = mix(1.55, 5.5, drop) * (1.0 + 0.10 * uBackLayer);
    float floorY = mix(-0.92, -5.0, drop);
    vec3 ro = vec3(0.42 * sin(0.21 * mt), -0.10 + 0.22 * sin(0.17 * bt), 0.0) * (1.0 - 0.6 * drop);
    float wide = mix(1.75, 1.15, smoothstep(0.45, 1.2, uSceneView.x)) * mix(1.0, 1.25, drop);
    vec3 rd = uCamBasis * normalize(vec3(uv * wide, uCamFocal * 0.9));
    float yaw = -0.35 * sin(0.21 * mt) * (1.0 - drop) + drop * 0.38 * sin(0.3927 * bars);
    float pit = 0.10 * sin(0.17 * bt + 0.6) - 0.05 + drop * 0.26 * cos(0.3927 * bars);
    float rol = 0.10 * sin(0.13 * mt);
    float cr = cos(rol), sr = sin(rol);
    rd.xy = mat2(cr, -sr, sr, cr) * rd.xy;
    float cp = cos(pit), sp = sin(pit);
    rd.yz = mat2(cp, -sp, sp, cp) * rd.yz;
    float cy = cos(yaw), sy = sin(yaw);
    rd.xz = mat2(cy, -sy, sy, cy) * rd.xz;
    float px = 2.0 * wide / (uResolution.y * uCamFocal * 0.9);

    // The nearest of the three.
    vec3 T = vec3(0.0, 0.12, D);
    vec3 q = ro - T;
    float qb = bend * dot(q, rd) + rd.z;
    float qc = bend * dot(q, q) + 2.0 * q.z;
    float qs = qb * qb - bend * qc;
    float tW = qs > 0.0 && qb + sqrt(max(qs, 0.0)) > 1e-3 ? -qc / (qb + sqrt(qs)) : 1e4;
    vec2 e = ro.xy - vec2(0.0, 0.05);
    float ca = max(dot(rd.xy, rd.xy), 1e-6), cb = dot(e, rd.xy), cc = dot(e, e) - hall * hall;
    float tV = (-cb + sqrt(max(cb * cb - ca * cc, 0.0))) / ca;
    float tF = rd.y < -1e-3 ? (floorY - ro.y) / rd.y : 1e4;
    float t = min(tW, min(tV, tF));
    int kind = t == tW ? 0 : (t == tF ? 1 : 2);

    // The sun, and how the window's second rose, its winding and its fall inward go.
    vec2 sun = vec2(0.34 * sin(0.23 * mt) + 0.16 * (mids - 0.5), -0.46 - 0.10 * sin(0.19 * bt));
    float pole = 0.11 * climb + 0.9 * max(k4 - 0.45, 0.0) + 0.12 * (0.5 + 0.5 * sin(0.31 * mt)) + 0.10 * drop;
    vec2 pb = pole * vec2(cos(0.27 * mt + 0.8), sin(0.27 * mt + 0.8));
    float wind = 0.30 * sin(0.7854 * bars) + 0.22 * climb + 1.3 * (k4 - 0.5) + 1.5 * drop + clamp(uMorph, 0.0, 1.0);
    float fallIn = 0.10 * bt + 0.07 * mt + 1.1 * drop;
    float churn = k2 * 2.0;
    float walk = 0.22 * bt + 0.16 * mt;

    vec3 n = vec3(0.0, 0.0, 1.0);
    vec3 shafts = vec3(0.0);
    Pane c0;
    float h0 = 0.0;
    vec2 slope = vec2(0.0);
    float jit = fract(52.9829189 * fract(dot(gl_FragCoord.xy, vec2(0.06711056, 0.00583715))));
    int rays = uSteps < 60.0 ? 5 : RG_SHAFTS;
    float reach = min(t, 1.15 * D);
    float eps = max(px * t * 0.8, 0.0012);
    float foot = px * t;
    // One loop, one place where the window is read: the surface met and two looks beside it, then along the ray for the dust.
    for (int i = min(int(uLife), 0); i < 3 + RG_SHAFTS; i++) {
        if (i >= 3 + rays) break;
        bool dust = i > 2;
        vec2 w = vec2(0.0);
        vec2 z;
        float unit = 1.0, id = 0.0, turn = 24.0, wave = 9.0;
        vec3 p = ro + rd * (dust ? reach * (float(i - 3) + jit) / float(rays) : t);
        bool strip = false;
        float fp = foot;
        vec2 o = i == 1 ? vec2(eps, 0.0) : (i == 2 ? vec2(0.0, eps) : vec2(0.0));
        if (dust || kind == 1) {
            w = p.xy - T.xy - sun * (D - p.z) + o;
            if (dust && (dot(w, w) > 2.6 || p.y < floorY)) continue;
        } else if (kind == 0) {
            vec3 h = p - T;
            w = h.xy * 2.0 / max(2.0 + bend * h.z, 0.02) + o;
            fp *= max(1.0, 1.0 + 0.25 * bend * dot(w, w)) / max(abs(rd.z), 0.35);
        } else {
            // The vault: arcades standing on arcades.
            strip = true;
            float up = atan(p.y - 0.05, abs(p.x));
            float s = (up + 0.70) * hall / 1.12 + o.y;
            id = floor(s) + 3.0;
            z = vec2((p.z + walk) / 1.12 * (mod(id, 2.0) * 2.0 - 1.0) + 0.5 * id + o.x, fract(s));
            unit = 1.12;
            fp /= max(abs(dot(normalize(vec2(p.x, p.y - 0.05)), rd.xy)), 0.12);
        }
        if (!strip) {
            w += clamp(uWarp, 0.0, 1.0) * 0.06 * sin(3.0 * w.yx + vec2(0.0, 1.5) + 0.5 * mt);
            // FLOW past the middle melts the tracery.
            w += 0.16 * max(churn - 1.0, 0.0) * sin(2.6 * w.yx + vec2(0.4, 2.0) - 0.4 * mt + 0.8 * sin(3.1 * w.xy + 0.3 * bt));
            vec2 den = vec2(1.0, 0.0) + vec2(w.x * pb.x - w.y * pb.y, w.x * pb.y + w.y * pb.x);
            vec2 v = rgDiv(w, den);
            float r = max(length(v), 1e-4);
            float L = log(r) ;
            wave = L - gRing;
            float an = atan(v.y, v.x) + wind * L * 0.5;
            L -= fallIn;
            // Three roses to a turn, of twelve panes, six and nine.
            const float WIDE = 2.268928;
            float lap = floor(L / WIDE);
            float y = L - lap * WIDE;
            float N = 12.0, base = 0.0;
            id = 0.0;
            if (y > 0.523599) { N = 6.0; base = 0.523599; id = 1.0; }
            if (y > 1.570796) { N = 9.0; base = 1.570796; id = 2.0; }
            float per = N / RG_TAU;
            id += 3.0 * mod(lap, 12.0);
            float dirn = mod(id, 2.0) * 2.0 - 1.0;
            float tick = mix(0.12 * mt, gBeats, smoothstep(0.02, 0.10, k2));
            z = vec2(an * per + dirn * tick, 1.0 - (y - base) * per);
            // Between beats FLOW lets them swing further before they settle.
            z.x += dirn * 0.25 * (churn - 1.0) * sin(RG_TAU * 0.5 * beatEase) * (1.0 - beatEase);
            unit = r / per * dot(den, den);
            turn = N;
        }
        z.y = clamp(z.y, 1e-3, 1.0);
        Pane c = rgPane(z, turn, id, unit, max(fp, 1e-4), wave, dust);
        if (dust) {
            shafts += c.glass * smoothstep(1.6, 0.7, length(w)) * smoothstep(floorY, floorY + 0.25, p.y);
        } else if (i == 0) {
            c0 = c;
            h0 = c.lead;
            if (kind == 1) i = 2;
        } else if (i == 1) slope.x = c.lead - h0;
        else slope.y = c.lead - h0;
    }
    shafts /= float(rays);

    vec3 p = ro + rd * t;
    vec3 col;
    float beat = 0.55 + 0.75 * bass * (0.4 + 1.2 * k0);
    vec3 gold = mix(rgInk(0.80), vec3(1.0, 0.86, 0.62), 0.45);
    if (kind == 1) {
        // The floor: polished, so the pool of light lies on it and the window stands in it.
        float joint = smoothstep(0.03, 0.0, min(abs(fract(p.x * 1.5) - 0.5), abs(fract((p.z + walk) * 1.5) - 0.5)));
        float away = length(p.xy - T.xy - sun * (D - p.z));
        float pool = smoothstep(2.4, 0.5, away);
        col = c0.glass * (0.10 + 1.0 * pool) * beat * (1.0 - 0.7 * joint);
        col += rgInk(0.55) * 0.05 * (1.0 + joint);
        col += gold * c0.burn * 0.12 * pool;
    } else {
        slope *= 0.012 / eps * (kind == 0 ? 1.0 : 1.3);
        vec3 nn = normalize(vec3(-slope, 1.0));
        vec3 lt = kind == 0 ? normalize(vec3(0.5 * sin(0.3 * mt), 0.7, 0.6)) : normalize(vec3(0.9, 0.25, 0.45));
        float key = max(dot(nn, lt), 0.0);
        float spec = pow(max(dot(nn, normalize(lt + vec3(0.0, 0.0, 1.0))), 0.0), 40.0);
        float isLead = smoothstep(0.25, 0.75, c0.lead);
        float near = exp(-0.6 * max(D - p.z, 0.0));
        // Wall glass is lit from the window; the window by the sun.
        float light = kind == 0 ? beat * 0.95 : 0.12 + 0.70 * near * beat;
        col = c0.glass * light;
        vec3 metal = mix(rgInk(0.10), gold, key) * (0.015 + 0.42 * key * key * key);
        metal += gold * spec * (0.55 + 1.8 * hat);
        metal *= kind == 0 ? 1.0 : 0.35 + 0.9 * near;
        col = mix(col, metal, isLead);
        col += gold * isLead * c0.burn * 0.9;
        col += rgInk(0.15) * 0.10 * exp(-3.0 * abs(p.z - D)) * float(kind == 2);
    }
    // The dust in the shafts.
    float air = smoothstep(0.25, 1.0, t / D);
    vec3 beam = shafts * shafts * (1.2 + 1.2 * bass) * (0.35 + 0.65 * air) * mix(kind == 0 ? 0.35 : 0.8, 0.10, drop);
    beam = beam / (1.0 + 1.6 * max(beam.r, max(beam.g, beam.b)));
    col = col * (1.0 - 0.5 * rgSat(dot(beam, vec3(0.6)))) + beam * 0.7;
    // Down the hall behind: never black.
    if (kind == 2) col += rgInk(0.52 + 0.1 * sin(p.z)) * 0.05;

    col *= 1.0 - 0.09 * dot(uv, uv);
    col *= 0.6 + 0.4 * clamp(uIntensity, 0.0, 2.0);
    col = max(mix(vec3(dot(col, vec3(0.299, 0.587, 0.114))), col, 1.20), 0.0);
    col = 1.0 - exp(-1.9 * col);
    col = mix(col, col * col * (3.0 - 2.0 * col), 0.35);
    fragColor = vec4(grade(col), 1.0);
}

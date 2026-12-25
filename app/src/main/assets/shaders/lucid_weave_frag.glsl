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

// Lucid Weave: veil behind veil of knotwork that ties itself anew every bar, and every strand of it is a plait of plaits.
//
// Fractal family: interlace, taken of itself. A veil is laid out in squares. In each, two strands either cross, one over the
// other by turns, or meet and turn away (the breaks from which Celtic knots are drawn). A strand is no line but a flat plait of
// four; each of the four is that plait again, and each of those (wvPlait). Four, because such a plait looks the same from either
// end, so strands may join up any way they like.
//
// THE VEILS hang one behind the other and ripple, each with its own knots; the mesh before us is drawn open as we go through.
// THE BELLS are the same veils drawn together to a point, bell inside bell, and we look up into them, for ever to the tip.
//
// ---- audio ------------------------------------------------------------------
//
//   bass       sets the veils rippling, and fattens the strands
//   kick       a fold runs outward through every veil, bright on its crest
//   snare      pulls the plaits tight
//   mids       carry us on through the meshes, and crumple the veils
//   notes      light the strands, one to a note
//   hats       glint along the selvedges
//   bar        some of the crossings come undone and are tied another way
//   build      bar by bar the plaits open to lace
//   drop       all is unravelled to threads and woven again as the bells
//   section    colours, and which way we lean
//
// ---- the six knobs ----------------------------------------------------------
//
//   PULSE    Billow       how deep the veils ripple and the kick folds them
//   TEXTURE  Plies        plain bands .. plaits of plaits of plaits
//   FLOW     Knots        a straight plain weave .. winding strands, all turns and loops
//   TONE     Dye          the colours
//   BUILD    Lace         tight cord .. open lace
//   SPACE    Mesh         thick close netting .. fine strands with wide air between
//
// Speed runs the clocks. Morph ties more knots, Warp winds the strands, Turbulence crumples them, Spawn fattens the strands, Fractal
// adds plies, Front layer lifts the near veil's strands, Back layer clears the far ones.
//
// Written from scratch; no code was taken from any published shader.

#define WV_TAU 6.2831853
#define WV_STEPS 84
#define WV_INKS 12
#define WV_FAR 24.0

vec3 gInk[WV_INKS];
float gW;         // half a strand's width, in squares
float gLace;      // half a ply's, in strands
float gPlies;
float gKnots;
float gWind;      // how far the strands wander from the straight
float gStage;
float gTurn;
float gGap;       // from veil to veil
float gRipple;
float gCrumple;
float gRunT;
float gFoldAt;
float gFoldK;
float gBells;
float gThread;    // 1 = whole, 0 = nothing but threads
float gRise;
float gSpin;
vec3 gEye;
float gHat;

// what wvMap() met
vec3 gLoc;        // along, across and up in the finest ply
float gId;        // which strand
float gPly;
float gNook;      // how far to the next strand: the dark of the crossing
float gOver;      // 1 on top of a crossing, -1 under it
float gVeil;
float gFold;
float gSize;      // squares to one unit of length

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0), c = max(1.0 - abs(x - 8.0 - k), 0.0);
    a.x += max(x - 11.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}

vec2 wvPath(float z) {
    return vec2(1.7 * sin(0.21 * z), 1.2 * sin(0.17 * z + 1.0));
}

float wvHash(vec2 p) {
    return fract(sin(dot(mod(p, 289.0), vec2(12.9898, 78.233))) * 4375.5453);
}

/** How a square is tied at a stage: 0 crossed, 1 or -1 turned away one way or the other. Mirror-true about every fourth square. */
float wvTie(vec2 id, float stage, float veil) {
    vec2 m = mod(id + 4.0, 8.0) - 4.0;
    vec2 a = abs(m);
    if (min(a.x, a.y) < 0.5 || max(a.x, a.y) > 3.5) return 0.0;
    float lo = min(a.x, a.y), hi = max(a.x, a.y);
    float h = 0.04 + 0.94 * wvHash(vec2(lo + 4.0 * hi + 11.0 * mod(stage, 61.0), 7.0 * veil + 3.0));
    if (h > gKnots) return 0.0;
    return sign(m.x * m.y) * (fract(h * 37.0) > 0.5 ? 1.0 : -1.0);
}

/** One flat band: across and up, with half its width and thickness. */
float wvBand(vec2 p, float w, float t) {
    vec2 q = abs(p) - vec2(w - t, 0.0);
    return length(vec2(max(q.x, 0.0), q.y)) - t;
}

/**
 * The plait inside a strand. p: x along in turns, y across and z up in half-widths. slope: how steep a turn is. Gives back the
 * place in the nearest ply, in the same measure of its own, and its distance (in the strand's half-widths).
 */
float wvPlait(inout vec3 p, float slope, out float ply, out float next) {
    float th = WV_TAU * p.x;
    vec2 a = vec2(sin(th), cos(th));
    vec2 b = a * (4.0 * a * a - 3.0);           // -sin and cos of three times it
    float best = 1e3;
    next = 1e3;
    ply = 0.0;
    vec3 o = p;
    for (int k = 0; k < 4; k++) {
        float sg = k < 2 ? 1.0 : -1.0;
        float y = sg * ((k & 1) == 0 ? a.x : a.y), dy = sg * ((k & 1) == 0 ? a.y : -a.x);
        float z = sg * ((k & 1) == 0 ? b.y : b.x);
        float c = inversesqrt(1.0 + slope * slope * dy * dy);
        vec2 q = vec2((p.y - (1.0 - gLace) * y) * c, p.z - 0.17 * z);
        float d = wvBand(q, gLace, 0.13);
        if (d < best) {
            next = best;
            best = d;
            ply = float(k);
            o = vec3(p.x + 0.25 * float(k), q / gLace);
        } else next = min(next, d);
    }
    p = o;
    return best;
}

float wvMap(vec3 p, float px) {
    float s = 1.0, z, veil, room;
    vec2 q;
    float amp = gRipple;
    if (gBells < 0.5) {
        veil = floor(p.z / gGap + 0.5);
        z = p.z - veil * gGap;
        vec2 c = wvPath(veil * gGap);
        q = p.xy - c;
        // The mesh in front of us is drawn open.
        float near_ = abs(veil * gGap - gEye.z);
        float open_ = 0.35 * smoothstep(1.5, 0.3, near_);
        float r = length(q);
        room = 0.5 * gGap - abs(z);
        gFold = gFoldK * exp(-3.0 * (r - gFoldAt) * (r - gFoldAt));
        float turn = 0.6 * sin(2.4 * veil);
        z += amp * (0.5 * sin(0.9 * q.x + 0.5 * q.y + gRunT + 2.0 * veil) + 0.35 * sin(1.3 * q.y - 0.7 * q.x - 0.8 * gRunT + veil));
        z += gCrumple * 0.10 * sin(3.1 * q.x + gRunT) * sin(2.9 * q.y);
        z += 0.65 * gFold;
        q *= max(r - open_, 0.0) / max(r, 1e-4);
        q = mat2(cos(turn), sin(turn), -sin(turn), cos(turn)) * q;
        s = 0.62 + 0.20 * mod(veil, 3.0);
        q *= s;
        q += gWind * sin(WV_TAU / 3.0 * q.yx) + 0.5;
        z *= s;
        room = max(room, 0.0) + 0.08;
        if (open_ > r) {
            gLoc = vec3(0.0);
            return min(open_ - r + 0.05, room);
        }
    } else {
        // Drawn to a point: the angle from the axis is the depth, and the logarithm of the way from the tip runs up the cloth.
        float R = max(length(p), 1e-4);
        float th = acos(clamp(p.z / R, -1.0, 1.0));
        veil = clamp(floor((th - 0.15) / 0.8), 0.0, 2.0);
        float at = 0.8 * veil + 0.55;
        float sn = sin(at);
        float n = 2.0 * floor(WV_TAU * sn / 1.1 + 0.5);
        s = n / (WV_TAU * R * sn);
        float l = log(R);
        gFold = gFoldK * exp(-9.0 * (l - gFoldAt) * (l - gFoldAt));
        q = vec2(atan(p.y, p.x) / WV_TAU * n + gSpin * (mod(veil, 2.0) < 0.5 ? 1.0 : -0.5), n * l / (WV_TAU * sn) - gRise);
        q += gWind * sin(WV_TAU / 3.0 * q.yx);
        z = (th - at) * R;
        room = 0.4 - abs(th - at) + 0.05;
        if ((veil < 0.5 && th < at) || veil > 1.5) room = 1.0;
        room *= R;
        z += R * (0.05 * amp * sin(WV_TAU * q.x / n * 4.0 + 3.0 * l + gRunT) + 0.07 * gFold);
        z *= s;
        veil += 20.0;
    }
    gVeil = veil;
    gSize = s;

    vec2 id = floor(q + 0.5);
    vec2 f = q - id;
    float par = mod(id.x + id.y, 2.0) < 0.5 ? 1.0 : -1.0;
    float was = wvTie(id, gStage, veil), will = wvTie(id, gStage + 1.0, veil);
    float late = 0.45 * wvHash(abs(mod(id + 4.0, 8.0) - 4.0) + veil);
    float go = smoothstep(0.0, 1.0, clamp((gTurn - late) / 0.5, 0.0, 1.0));
    float best = 1e3, next = 1e3;
    vec3 loc = vec3(0.0);
    float strand = 0.0, thick = 1.0;
    int both = was == will ? 1 : 2;
    for (int j = 0; j < both; j++) {
        float tie = j == 0 ? was : will;
        float a = both == 1 ? 1.0 : min(1.0, 2.0 * (j == 0 ? 1.0 - go : go));
        for (int k = 0; k < 2; k++) {
            float side = k == 0 ? 1.0 : -1.0;
            vec3 c;
            float over = 0.0;
            if (tie == 0.0) {
                // Right-handed both: along x with y across, and along y with -x across.
                c = k == 0 ? vec3(f.x + 0.5, f.y, 0.0) : vec3(f.y + 0.5, -f.x, 0.0);
                over = side * par * sin(3.14159265 * c.x);
                c.z = z - 0.10 * over;
            } else {
                vec2 e = f - 0.5 * side * vec2(1.0, tie);
                vec2 g = -e * side * vec2(1.0, tie);
                c = vec3(atan(g.y, g.x) / (0.25 * WV_TAU), (0.5 - length(e)) * tie, z);
            }
            float w = gW * a;
            float d = wvBand(vec2(c.y, c.z), w, 0.30 * w);
            if (d < best) {
                next = best;
                best = d;
                loc = vec3(c.x, c.yz / w);
                strand = float(k) + 2.0 * (tie == 0.0 ? 0.0 : 1.0);
                thick = w;
                gOver = over;
            } else next = min(next, d);
        }
    }
    float d = best;
    gId = strand + 4.0 * mod(id.x + 2.0 * id.y, 3.0);
    gNook = next;
    gPly = 0.0;
    gLoc = loc;
    float w = thick;
    // Strand in strand: only close by, and only as deep as a pixel can see.
    if (best < 0.5 * w) {
        for (int j = 0; j < 2; j++) {
            float on = clamp(gPlies - float(j), 0.0, 1.0) * smoothstep(0.30, 0.10, px * s / w);
            if (on <= 0.0) break;
            float ply, nx;
            vec3 was_ = loc;
            float e = wvPlait(loc, WV_TAU * (1.0 - gLace) * w * (j == 0 ? 1.0 : 4.0), ply, nx) * w;
            d = mix(d, e, on);
            gNook = min(gNook, mix(gNook, nx * w, on));
            gPly = gPly * 4.0 + ply;
            if (on > 0.5) gLoc = loc;
            w *= gLace;
            loc.x *= 4.0;
        }
    }
    return min(d / s * (0.78 - 0.7 * gWind), room);
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    float live = 1.0 - neonQuiet();
    float kick = min(neonKick(), 1.0) * live;
    float snare = min(sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)), 1.0) * live;
    gHat = max(min(neonSparkle(), 1.0), 0.6 * clamp(sndLevel(SND_TREBLE_ATT), 0.0, 1.0) - 0.2) * live;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2) * live;
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2) * live;
    vec3 clock = uSoundTimeSped;
    float bar = mod(SND_BAR_COUNT, 600.0), beat = clamp(SND_BAR_PHASE, 0.0, 1.0);
    float swing = bar + smoothstep(0.0, 0.9, beat);
    float drop = SND_IN_DROP;
    float sect = SND_SECTION_GLIDE;
    float held = 1.0 - exp(-0.45 * SND_CLIMB);
    float pulse = 2.0 * k0;

    float tone = 0.9 * (k3 - 0.5) + 0.78 + 0.23 * sect + 0.05 * SND_CLIMB + 0.07 * SND_CHORD_HUE;
    for (int i = 0; i < WV_INKS; i++) {
        float x = float(i) / float(WV_INKS);
        float t = tone + 0.12 * sin(WV_TAU * x) + 0.44 * smoothstep(0.32, 0.46, x) * smoothstep(0.90, 0.74, x);
        vec3 c = 0.5 + 0.5 * cos(WV_TAU * (vec3(0.0, 0.31, 0.62) + t));
        gInk[i] = neonPal(mix(c, c * c * 1.35, 0.6), t);
    }

    // Unravelled to threads half way, and there one becomes the other.
    gBells = drop > 0.5 ? 1.0 : 0.0;
    gThread = smoothstep(0.0, 0.42, abs(drop - 0.5));
    gWind = (0.30 * k2 + 0.08 * neonFlow()) * (gBells > 0.5 ? 0.35 : 1.0);
    gStage = bar;
    gTurn = beat;
    gKnots = 1.2 * k2 + 0.15 * neonForm() - 0.05;
    gW = mix(0.24, 0.08, k5) * (1.0 + 0.10 * pulse * bass + 0.25 * clamp(uSpawn, 0.0, 1.0) + 0.2 * uFrontLayer) * mix(0.06, 1.0, gThread);
    gLace = mix(0.31, 0.12, clamp(k4 + 0.35 * held, 0.0, 1.0)) + 0.07 * snare;
    gPlies = 2.4 * k1 + 0.5 + 0.8 * clamp(uFractal, 0.0, 1.0);
    gGap = 3.0;
    gRipple = pulse * (0.50 + 0.35 * bass);
    gCrumple = neonChaos() + 0.4 * mids;
    gRunT = mod(1.1 * clock.x + 0.4 * clock.y, WV_TAU * 100.0);
    gFoldAt = gBells > 0.5 ? mix(2.2, -1.2, kick) : mix(6.0, 0.2, kick);
    gFoldK = pulse * smoothstep(0.02, 0.35, kick);
    gRise = 0.55 * clock.y + 0.45 * clock.x;
    gSpin = 0.35 * clock.y;

    float gone = 0.62 * clock.y + 0.42 * clock.x;
    vec3 ro = vec3(wvPath(gone), gone);
    float yaw = 0.62 * sin(WV_TAU * 71.0 / 600.0 * swing + 0.6 + 1.2 * sect) + 0.2 * clamp(uCamPos.x, -1.5, 1.5) + 0.3 * neonFlow();
    float pit = 0.45 * sin(WV_TAU * 97.0 / 600.0 * swing + 2.0);
    float lean = 0.5 * sin(WV_TAU * 43.0 / 600.0 * swing + 1.7 * sect);
    vec3 fw = normalize(vec3(sin(yaw) * cos(pit), sin(pit), cos(yaw) * cos(pit)));
    if (gBells > 0.5) {
        // Between the spire and the dome, looking to the tip.
        float about = 0.22 * clock.x + 0.9 * sect;
        float R = 2.4 * (1.0 - 0.15 * uCamDolly), th = 0.20 + 0.06 * sin(0.5 * clock.x);
        ro = R * vec3(sin(th) * cos(about), sin(th) * sin(about), cos(th));
        vec3 aim = vec3(0.12 * cos(0.3 * clock.y), 0.12 * sin(0.3 * clock.y), 0.0);
        fw = normalize(aim - ro);
        lean += 0.6;
    }
    gEye = ro;
    vec3 rt = normalize(cross(fw, abs(fw.y) > 0.95 ? vec3(1.0, 0.0, 0.0) : vec3(0.0, 1.0, 0.0)));
    vec3 up = cross(rt, fw);
    float cl = cos(lean), sl = sin(lean);
    float narrow = clamp(uSceneView.x, 0.42, 1.0);
    float focal = uCamFocal * 0.78 * mix(0.85, 1.0, narrow);
    vec3 rd = normalize(mat3(rt * cl + up * sl, up * cl - rt * sl, fw) * (uCamBasis * vec3(uv, focal)));
    float px = 1.3 / (uResolution.y * max(focal, 0.2));

    float t = 0.05;
    bool hit = false;
    int tap = 0;
    vec3 n = vec3(0.0), loc = vec3(0.0);
    float id = 0.0, ply = 0.0, nook = 0.0, veil = 0.0, fold = 0.0, over = 0.0;
    vec3 glow = vec3(0.0);
    int most = int(clamp(uSteps * 0.85, 40.0, float(WV_STEPS)));
    for (int i = min(int(uLife), 0); i < WV_STEPS + 4; i++) {
        vec3 o = vec3(0.0);
        if (hit) o = 0.5773 * (2.0 * vec3(float(((tap + 3) >> 1) & 1), float((tap >> 1) & 1), float(tap & 1)) - 1.0);
        float d = wvMap(ro + rd * t + o * max(0.8 * px * t, 0.0006), px * t);
        if (hit) {
            n += o * d;
            if (++tap == 4) break;
            continue;
        }
        if (d < 0.6 * px * t) {
            hit = true;
            loc = gLoc; id = gId; ply = gPly; nook = gNook; veil = gVeil; fold = gFold; over = gOver * (rd.z > 0.0 || gBells > 0.5 ? -1.0 : 1.0);
            continue;
        }
        if (i >= most || t > WV_FAR) break;
        glow += ink(0.42 + 0.1 * veil) * exp(-14.0 * d) * min(d, 0.2) * exp(-0.35 * t) * 0.4;
        t += d;
    }
    // The far air.
    float haze_ = 0.5 + 0.5 * sin(3.0 * rd.x + 2.0 * rd.y + 0.2 * gRunT);
    vec3 air = mix(ink(0.60), ink(0.02), haze_);
    air = air * air * 0.07;
    vec3 col = air;
    if (hit) {
        n = normalize(n + 1e-6);
        vec3 key = normalize(vec3(0.5, 0.7, -0.6));
        if (gBells > 0.5) key = normalize(vec3(0.3, 0.4, 0.8));
        float lit = 0.5 + 0.5 * dot(n, key);
        lit *= lit;
        float cf = clamp(-dot(n, rd), 0.0, 1.0);
        float fr = pow(1.0 - cf, 3.0);
        float ao = 0.12 + 0.88 * smoothstep(0.0, 0.05, nook);
        // The four plies are dyed two and two, and the dye runs slowly over the veil.
        vec3 p = ro + rd * t;
        float first = floor(ply * 0.25 + 0.01);
        if (ply < 3.5) first = ply;
        float hue = 0.15 * mod(veil, 4.0) + 0.10 * sin(0.8 * p.x + 0.5 * p.y + 0.2 * gRunT) + (mod(first, 2.0) < 0.5 ? 0.0 : 0.36);
        if (gBells > 0.5) hue += 0.12 * sin(3.0 * log(length(p)) - 0.5 * gRise);
        vec3 base = ink(0.05 + hue);
        base = mix(base, ink(0.17 + hue), smoothstep(0.2, 1.0, abs(loc.y)) * 0.6);
        // Threads drawn along the finest ply.
        float across = abs(loc.y);
        float hem = smoothstep(0.62, 0.86, across) * smoothstep(1.15, 0.95, across);
        vec3 c = base * base * (0.03 + 1.0 * lit * lit);
        float note = sndChroma(mod(id * 5.0 + floor(ply * 0.25), 12.0));
        note = note * note * live;
        c += base * note * 0.9;
        c += ink(0.50 + hue) * hem * (0.18 + 0.8 * gHat + 0.7 * fold);
        c += ink(0.75 + hue) * fr * 0.35;
        c += vec3(1.0, 0.95, 0.9) * pow(max(dot(reflect(rd, n), key), 0.0), 40.0) * (0.35 + 0.5 * gHat);
        c += ink(0.45) * fold * 0.35;
        c *= ao * mix(0.22, 1.25, smoothstep(-0.9, 0.5, over));
        if (gBells > 0.5) c *= veil < 20.5 ? 1.15 : 0.30;
        float mist = 1.0 - exp(-(0.045 - 0.036 * uBackLayer) * t * t);
        col = mix(c, air, clamp(mist, 0.0, 0.97));
    }
    col += glow * (0.5 + 0.8 * bass) * mix(3.0, 1.0, gThread);
    col *= 1.0 - 0.15 * smoothstep(0.8, 2.0, length(uv));
    col /= 1.0 + 0.35 * max(col.r, max(col.g, col.b));
    fragColor = vec4(neonFinish(col, 2.7 * neonGlow()), 1.0);
}

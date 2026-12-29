#version 300 es
#define VIEW_OWNS_SHAPE
precision highp float;
precision highp int;
precision highp sampler2D;

in vec2 vUv;
out vec4 fragColor;

//#include lib_scene_uniforms
//#include lib_scene_motion
//#include lib_camera
//#include lib_palette
//#include lib_scene_grade
//#include lib_neon
//#include lib_loom

// Loom Spool: a ring of silk that is a ring wound twice inside itself, and that ring wound twice again.
//
// Fractal family: Smale's solenoid. Take a ring, stretch it to twice its length and lay it twice round inside the space
// it had. Do the same to the new ring, and so for ever: cut across, what is left is a dust of discs within discs, and
// lengthwise it is one thread that never closes. Every ring here is wound with thread like a bobbin, first one way and
// then back across, and the thread that covers it is wound of the same rings.
//
// Two such rings hang linked, each through the other, inside a third so large that only its near side is seen.
//
// THE DROP goes through the wall of the great ring and along inside it, with its two windings turning round the eye.
//
// ---- audio ------------------------------------------------------------------
//
//   bass       plumps the rings
//   kick       a swelling runs round the whole length of the thread, twice round, four times round
//   snare      the windings spring apart
//   mids       the rings roll in themselves, so that the thread travels
//   notes      light the bands of dye, one note to a band
//   hats       draw the shine along the silk
//   build      every bar the ring is wound once more inside itself
//   drop       in through the wall of the great ring, whose windings part to let the eye fly between them
//
// ---- controls ---------------------------------------------------------------
//
//   PULSE Plump, TEXTURE Thread, FLOW Roll, TONE Dye, BUILD Windings, SPACE Distance
//
// Speed runs the clocks. Morph lets the windings out, Formula twists them harder, Warp and Turbulence sway the rings,
// Spawn and Fractal wind once more, Front layer thickens the rings, Back layer lights the warp behind, Soft shadows
// closes the gauze, Detail lengthens the search.
//
// Written from the geometry; no code was taken from any published shader.

#define SP_TAU 6.2831853
#define SP_INKS 16
#define SP_STEPS 120
#define SP_DEEP 4
#define SP_RINGS 3
#define SP_GREAT 4.6

const mat3 SP_LEAN = mat3(0.6201, 0.6801, 0.3910, -0.7845, 0.5376, 0.3090, 0.0, -0.4984, 0.8670);

vec3 gInk[SP_INKS + 1];
vec4 gOpen;
vec4 gRate;
vec4 gRoll;
float gLoose;
float gTube;
float gLeast;      // the shortest step we take here
float gRun;
float gRunOn;
float gLink;
float gSway;
float gT;
float gPer;

// What the last look at one ring found.
vec4 oD;                   // for each depth of winding how far outside its tube, below 0 inside
// And for the one depth that was asked for:
vec2 oQ;                   // where round the tube
vec2 oN;                   // and which way that is in the plain cut through the ring
float oAlong;              // how far along the thread
float oR;                  // the tube's own radius
float oDeep;               // how far out in the winding round it
vec3 oOut;                 // away from the ring's axis
vec3 oUp;
float oSize;

vec3 ink(float t) {
    t = fract(t) * float(SP_INKS);
    int i = int(t);
    return mix(gInk[i], gInk[i + 1], t - float(i));
}
mat2 rot(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }

/** Looks at ring k from p. Returns a step that is safe there. */
float march(int k, vec3 p) {
    // The second ring goes through the first.
    float size = k == 2 ? SP_GREAT : 1.0;
    vec3 u = k == 0 ? p : (k == 1 ? vec3(p.x - 1.0, -p.z, p.y) : SP_LEAN * p / SP_GREAT);
    float tube = gTube * (k == 2 ? 0.8 + 0.2 * gLink : 1.0), loose = gLoose * (k == 2 ? 1.0 : 0.25);
    float rho = length(u.xz), wide = tube * (1.06 + 0.5 * loose);
    oD = vec4(9.0);
    // Far from the ring its plain tube is near enough.
    float clear = (length(vec2(rho - 1.0, u.y)) - wide - gSway) * size * 0.98;
    if (clear > 0.10 * size) return clear;
    float th = atan(u.z, u.x);
    vec2 q = vec2(rho - 1.0, u.y + gSway * sin(2.0 * th + gT + 2.0 * float(k)));
    float hull = (length(q) - wide) * size * 0.8;
    if (hull > 0.05 * size) return hull;
    q /= tube;
    float s = tube * size, along = th, turns = 1.0, step_ = 9.0;
    for (int i = 0; i < SP_DEEP; i++) {
        // The swelling that runs along the thread.
        float r = 1.0;
        if (gRunOn > 0.0) {
            float at = fract(along / (SP_TAU * turns) - gRun + 0.5) - 0.5;
            r += gRunOn * 0.12 * exp(-60.0 * at * at * turns);
        }
        float l = length(q), d = (l - r) * s;
        if (i == 0) oD.x = d; else if (i == 1) oD.y = d; else if (i == 2) oD.z = d; else oD.w = d;
        step_ = min(step_, abs(d));
        // Well outside this winding, all those within it are farther still.
        if (d > 0.08 * s + gLeast) break;
        float o = i < SP_DEEP - 1 ? gOpen[i] : 0.0;
        if (o < 0.02) break;
        float ang = (k == 2 && i == 0 ? 4.5 : gRate[i]) * along / turns + gRoll[i] * (k == 1 ? -1.0 : 1.0);
        vec2 cs = vec2(cos(ang), sin(ang));
        q = vec2(cs.x * q.x + cs.y * q.y, cs.x * q.y - cs.y * q.x);
        if (q.x < 0.0) { q = -q; along += SP_TAU * turns; }
        turns *= 2.0;
        float soft = 0.16 * o * (1.0 - o);
        q.x = sqrt(q.x * q.x + soft * soft) - (0.505 + (i == 0 ? 0.26 : (i == 1 ? 0.12 : 0.05)) * loose) * o;
        float in_ = mix(0.94, 0.455 - (i == 0 ? 0.17 : 0.05) * loose, o);
        q /= in_; s *= in_;
    }
    return step_ * (k == 2 ? 0.72 : 0.9);
}

/** Looks closely at winding `ask` of ring k, there where it is met. */
void look(int k, vec3 p, int ask) {
    // The second ring goes through the first.
    float size = k == 2 ? SP_GREAT : 1.0;
    vec3 u = k == 0 ? p : (k == 1 ? vec3(p.x - 1.0, -p.z, p.y) : SP_LEAN * p / SP_GREAT);
    float tube = gTube * (k == 2 ? 0.8 + 0.2 * gLink : 1.0), loose = gLoose * (k == 2 ? 1.0 : 0.25);
    float rho = length(u.xz);
    float th = atan(u.z, u.x);
    vec2 q = vec2(rho - 1.0, u.y + gSway * sin(2.0 * th + gT + 2.0 * float(k)));
    oSize = size;
    q /= tube;
    float s = tube * size, along = th, turns = 1.0;
    vec2 back = vec2(1.0, 0.0);
    for (int i = 0; i < SP_DEEP; i++) {
        float l = length(q);
        if (i == ask - 1) oDeep = l;
        if (i == ask) {
            oQ = q; oAlong = along; oR = s;
            oOut = vec3(u.x, 0.0, u.z) / max(rho, 1e-3);
            oUp = vec3(0.0, 1.0, 0.0);
            if (k == 1) { oOut = vec3(oOut.x, oOut.z, 0.0); oUp = vec3(0.0, 0.0, -1.0); }
            else if (k == 2) { oOut = oOut * SP_LEAN; oUp = oUp * SP_LEAN; }
            vec2 n = q / max(l, 1e-4);
            oN = vec2(n.x * back.x + n.y * back.y, n.y * back.x - n.x * back.y);
            break;
        }
        float o = i < SP_DEEP - 1 ? gOpen[i] : 0.0;
        float ang = (k == 2 && i == 0 ? 4.5 : gRate[i]) * along / turns + gRoll[i] * (k == 1 ? -1.0 : 1.0);
        vec2 cs = vec2(cos(ang), sin(ang));
        q = vec2(cs.x * q.x + cs.y * q.y, cs.x * q.y - cs.y * q.x);
        back = vec2(back.x * cs.x - back.y * cs.y, back.x * cs.y + back.y * cs.x);
        if (q.x < 0.0) { q = -q; back = -back; along += SP_TAU * turns; }
        turns *= 2.0;
        float soft = 0.16 * o * (1.0 - o);
        q.x = sqrt(q.x * q.x + soft * soft) - (0.505 + (i == 0 ? 0.26 : (i == 1 ? 0.12 : 0.05)) * loose) * o;
        float in_ = mix(0.94, 0.455 - (i == 0 ? 0.17 : 0.05) * loose, o);
        q /= in_; s *= in_;
    }
}

/** The 30th power. */
float shine(float x) { float a = x * x, b = a * a, c = b * b; return a * b * c * c * c; }

/** One line of a family at every whole number. */
float thread(float x, float w, float f) {
    float d = 0.5 - abs(fract(x) - 0.5);
    return mix(smoothstep(w + f, max(w - f, 0.0), d) * min(1.0, 2.0 * w / f), 2.0 * w, smoothstep(0.25, 0.6, f));
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    float live = clamp(SND_PRESENCE, 0.0, 1.0), pump = 2.0 * k0;
    float kick = min(sndShaped(clamp(SND_KICK_ENV, 0.0, 1.0)), 1.0) * live;
    float snare = min(sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)), 1.0) * live;
    float hat = clamp(0.6 * sndShaped(SND_HAT_ENV) + 0.4 * sndLevel(SND_TREBLE_ATT), 0.0, 1.2) * live;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.3) * live;
    float bt = uSoundTimeSped.x, mt = uSoundTimeSped.y;
    float bars = SND_BAR_COUNT + mix(clamp(SND_BAR_PHASE, 0.0, 1.0), smoothstep(0.0, 1.0, SND_BAR_PHASE), 0.45);
    float held = SND_IN_BUILD, climb = SND_CLIMB, open_ = SND_IN_DROP, sect = SND_SECTION_GLIDE;
    gT = 0.6 * mt + 0.3 * bt;

    float tone = 0.06 + 0.8 * (k3 - 0.5) + 0.16 * sect + 0.015 * bars - 0.15 * open_;
    for (int i = 0; i <= SP_INKS; i++) {
        float x = float(i) / float(SP_INKS);
        float t = tone + 0.12 * sin(SP_TAU * x) + 0.42 * smoothstep(0.30, 0.45, x) * smoothstep(0.88, 0.74, x);
        vec3 c = 0.5 + 0.5 * cos(SP_TAU * (vec3(0.0, 0.29, 0.61) + t));
        c = mix(c, c * c * (3.0 - 2.0 * c), 0.8);
        gInk[i] = mix(c, pal(t), mix(0.2, 0.85, clamp(uPalLutMix, 0.0, 1.0)));
    }

    // How far each winding has been wound: one more with every bar of the build.
    float deep = 1.9 + 2.2 * (k4 - 0.5) + 0.35 * sin(0.7 * bars) + 0.55 * min(climb, 4.0) * held + 0.6 * open_ + max(uSpawn, uFractal);
    for (int i = 0; i < SP_DEEP; i++) {
        gOpen[i] = smoothstep(0.0, 1.0, clamp(deep - float(i) + (i == 0 ? 0.6 : 0.0), 0.0, 1.0));
        float m = i == 0 ? 1.0 : (i == 1 ? 3.0 : (i == 2 ? 4.0 : 5.0));
        gRate[i] = m + 0.5;
        gRoll[i] = (0.25 + 0.5 * k2) * mt * (i == 0 ? 0.5 : (i == 1 ? -0.8 : 1.1)) + 1.2 * uFormula * float(i + 1);
    }
    gLoose = 0.80 * smoothstep(0.0, 1.0, open_) + 0.20 * pump * snare + 0.4 * uMorph;
    gTube = (mix(0.28, 0.44, k0) + 0.05 * pump * (bass - 0.45) + 0.05 * uFrontLayer) * (1.0 - 0.12 * open_);
    gLink = smoothstep(0.0, 1.0, open_);
    gSway = 0.03 + 0.12 * uWarp + 0.06 * uTurbulence + 0.16 * k2 * k2;
    gPer = floor(mix(0.5, 1.5, k1) * 8.0 + 0.5) / 8.0;
    gRun = 1.0 - sqrt(kick);
    gRunOn = pump * smoothstep(0.02, 0.35, kick);

    // The eye swings before the linked rings, always where both stand open to it; at the drop it goes in through the wall of the great one and flies along it.
    float a = 1.57 + 0.80 * sin(0.42 * bars);
    float near_ = exp2(1.2 * (k5 - 0.5)) * (1.0 - 0.2 * uCamDolly);
    vec3 at = vec3(0.5, 0.0, 0.0) + 0.25 * vec3(sin(0.5 * bars), cos(0.7 * bars), 0.0);
    vec3 ro = at + normalize(vec3(cos(a), 0.80 + 0.25 * sin(0.6 * bars), sin(a))) * (2.45 - 0.45 * sin(0.75 * bars + 0.6) - 0.05 * min(climb, 4.0) * held) * near_;
    vec3 fw = normalize(at - ro);
    float lon0 = 0.16 * bars + 0.05 * bt + 2.2, lon1 = lon0 + 0.42;
    vec3 in0 = SP_GREAT * (vec3(cos(lon0), 0.0, sin(lon0)) * SP_LEAN), in1 = SP_GREAT * (vec3(cos(lon1), 0.0, sin(lon1)) * SP_LEAN);
    float push = smoothstep(0.0, 1.0, open_);
    ro = mix(ro, in0, push);
    fw = normalize(mix(fw, normalize(in1 - in0), push));
    float roll = 0.35 * sin(0.4 * bars) * (1.0 - push) + 0.5 * bars * push;
    vec3 rt = normalize(cross(vec3(sin(roll) * fw.z, cos(roll), -sin(roll) * fw.x), fw));
    vec3 up = cross(fw, rt);
    float focal = uCamFocal * mix(0.74, 0.55 * near_, open_) * mix(0.8, 1.0, clamp(uSceneView.x, 0.45, 1.0));
    vec3 rd = normalize(mat3(rt, up, fw) * (uCamBasis * vec3(uv, focal)));
    float px = 1.5 / (uResolution.y * max(focal, 0.2));

    float most = clamp(uSteps * 1.0, 50.0, float(SP_STEPS));
    vec4 was0 = vec4(99.0), was1 = was0, was2 = was0;
    float t = 0.12, last = 0.0, through = 1.0;
    vec3 col = vec3(0.0);
    vec3 L1 = normalize(vec3(0.5, 0.8, 0.4)), L2 = normalize(-0.7 * rd + vec3(0.3, 0.6, -0.2));
    vec3 H1 = normalize(L1 - rd), H2 = normalize(L2 - rd);
    for (int i = 0; i < SP_STEPS; i++) {
        if (float(i) > most || t > 9.0 || through < 0.07) break;
        vec3 p = ro + rd * t;
        gLeast = 0.012 + 0.009 * t;
        float go = march(0, p);
        vec4 d0 = oD;
        go = min(go, march(1, p));
        vec4 d1 = oD;
        go = min(go, march(2, p));
        vec4 d2 = oD;
        // Most steps cross nothing at all.
        vec4 any_ = min(min(d0 * was0, d1 * was1), d2 * was2);
        if (min(min(any_.x, any_.y), min(any_.z, any_.w)) < 0.0 && was0.x < 90.0) {
            for (int k = 0; k < SP_RINGS; k++) {
                vec4 d = k == 0 ? d0 : (k == 1 ? d1 : d2), w = k == 0 ? was0 : (k == 1 ? was1 : was2);
                // A wall has been gone through where a sign has changed: the outermost is drawn.
                bvec4 cross_ = lessThan(d * w, vec4(0.0));
                if (!any(cross_)) continue;
                int n = cross_.x ? 0 : (cross_.y ? 1 : (cross_.z ? 2 : 3));
                float fk = float(k), fn = float(n);
                // The wall itself lies between this step and the last: look again just there.
                look(k, p - rd * last * clamp(d[n] / (d[n] - w[n]), 0.0, 1.0), n);
                vec3 nor = normalize(oOut * oN.x + oUp * oN.y), way = normalize(cross(oOut, oUp));
                float ndv = max(abs(dot(nor, rd)), 0.06);
                // Wound one way and then back across, closer on the thin rings than on the thick.
                float lon = oAlong / SP_TAU, psi = atan(oQ.y, oQ.x) / SP_TAU;
                float a_ = (k == 2 ? 3.0 : 1.0) * (n == 0 ? 36.0 : (n == 1 ? 46.0 : 60.0)) * gPer, b_ = n == 0 ? 7.0 : (n == 1 ? 4.0 : 2.0);
                vec2 gr = vec2(a_ / (SP_TAU * oSize), b_ / (SP_TAU * oR));
                float f = px * t * length(gr) / ndv;
                float x1 = lon * a_ + psi * b_, x2 = lon * a_ - psi * b_;
                // The innermost winding is close and full; those outside it are gauze.
                float solid = n == SP_DEEP - 1 ? 1.0 : 1.0 - smoothstep(0.0, 0.5, gOpen[n]);
                float leaving = d[n] > 0.0 ? (k == 2 ? 1.0 - gLink : 1.0) : 0.0;
                float wd = mix(0.045, 0.07, solid);
                float l1 = thread(x1, wd, f), l2 = thread(x2, wd, f);
                // The shine of silk: brightest across the way the thread lies.
                vec3 round_ = cross(nor, way);
                vec3 T1 = normalize(round_ * gr.x - way * gr.y), T2 = normalize(round_ * gr.x + way * gr.y);
                float s1 = dot(T1, H1), s2 = dot(T2, H1), s3 = dot(T1, H2), s4 = dot(T2, H2);
                float sh1 = shine(1.0 - s1 * s1), sh2 = shine(1.0 - s2 * s2), sh3 = shine(1.0 - s3 * s3), sh4 = shine(1.0 - s4 * s4);
                sh1 += 0.6 * sh3 * sh3; sh2 += 0.6 * sh4 * sh4;
                float band = floor(lon * 3.0);
                float note = sndChroma(mod(band * 5.0 + 4.0 * fn, 12.0)); note *= note * live;
                float at = fract(lon / exp2(fn) - gRun + 0.5) - 0.5, run = gRunOn > 0.0 ? gRunOn * exp(-60.0 * at * at * exp2(fn)) : 0.0;
                float hue = 0.03 + 0.11 * fn + 0.17 * fk + 0.05 * mod(band, 4.0) + 0.10 * uEscapeColor * fn;
                vec3 c1 = ink(hue), c2 = ink(hue + mix(0.42, 0.07, solid));
                float rim = (1.0 - ndv) * (1.0 - ndv) * (1.0 - ndv);
                float show = n == 0 ? 1.0 : smoothstep(0.05, 0.6, gOpen[n - 1]);
                float inn = n == 0 ? 1.0 : smoothstep(-0.2, 1.0, oDeep);
                float lit = (0.10 + 0.75 * max(dot(nor, L1) * (d[n] > 0.0 ? -1.0 : 1.0), 0.0) + 0.25 * ndv) * (0.25 + 0.75 * inn) * (1.0 - 0.5 * leaving) + 0.5 * run + 0.7 * note * pump;
                sh1 *= 0.35 + 0.65 * inn; sh2 *= 0.35 + 0.65 * inn;
                vec3 c = c1 * l1 * (lit + sh1 * (0.8 + 0.8 * hat)) + c2 * l2 * (1.0 - 0.7 * l1) * (lit + sh2 * (0.8 + 0.8 * hat));
                float a = max(l1, l2);
                // The silk between the threads.
                float film = mix(0.02 + 0.40 * rim, 1.0, solid) * (1.0 + 0.6 * uFrontLayer);
                vec3 core = vec3(0.0);
                if (solid > 0.0) {
                    // Closely wound: hair beside hair, with one long shine down the whole of it.
                    float hair = thread(lon * a_ * 4.0 + psi, 0.22, px * t * 4.0 * gr.x / ndv);
                    float h1 = dot(round_, H1), h2 = dot(round_, H2);
                    float satin = pow(max(1.0 - h1 * h1, 0.0), 22.0) * (1.0 - leaving) * smoothstep(-0.2, 0.5, dot(nor, L1)) + 0.8 * pow(max(1.0 - h2 * h2, 0.0), 50.0) * ndv;
                    vec3 dyed = mix(c1, ink(hue + 0.30), smoothstep(0.55, 0.75, 0.5 + 0.5 * sin(SP_TAU * 3.0 * lon)));
                    core = dyed * (0.75 * lit + (0.9 + 0.8 * hat) * satin * (0.35 + 0.65 * inn)) * (0.45 + 0.75 * hair);
                }
                c += (core * solid + ink(hue + 0.10 + 0.2 * rim) * (0.30 * rim + 0.25 * run) * film) * (1.0 - a);
                a = clamp(max(a * (0.78 + 0.2 * uShadow), film), 0.0, 1.0);
                // The outer winding keeps the light; those inside it stand in its shade, the more so the fuller it is wound.
                c *= n == 0 ? 1.0 + 0.35 * held : mix(1.0, 0.62 - 0.10 * fn, held);
                float near_ = smoothstep(0.15, 0.7, t) * show * exp(-0.10 * t);
                col += through * c * near_;
                through *= 1.0 - a * near_;
            }
        }
        was0 = d0; was1 = d1; was2 = d2;
        last = max(go, 0.010 + 0.007 * t);
        t += last;
    }

    // Behind everything the warp is stretched: straight threads from four far spindles, crossing in the dark.
    vec3 s = growBackdrop(rd, 0.3);
    vec2 g = s.xy / (1.25 + s.z);
    vec3 back = ink(0.60) * 0.035;
    for (int i = 0; i < 4 && through > 0.02; i++) {
        float fi = float(i);
        vec2 q = g - vec2(cos(1.57 * fi + 0.6 + 0.11 * gT), sin(1.57 * fi + 0.6 + 0.11 * gT)) * (0.75 + 0.35 * mod(fi, 2.0) + 0.10 * sin(0.3 * gT + fi));
        float d = length(q), many = 44.0 + 12.0 * fi, ang = atan(q.y, q.x) / SP_TAU * many;
        float line = thread(ang + 0.15 * gT, 0.030 + 0.012 / (d + 0.1) * 0.5, 1.5 * px * many / (SP_TAU * max(d, 0.02)));
        // Light goes out along the threads from the spindle in slow pulses.
        float pulse = 0.5 + 0.5 * sin(5.0 * d - 0.8 * gT + 2.0 * fi + 2.4 * sin(floor(ang + 0.15 * gT + 0.5) * 2.4));
        back += ink(0.52 + 0.09 * fi) * (line * (0.18 + 0.80 * pulse * pulse) * exp(-0.9 * d) * smoothstep(0.02, 0.25, d) + 0.26 * exp(-5.0 * d * d));
    }
    back *= 1.0 + 0.8 * uBackLayer;

    col += through * back;

    col *= 0.6 + 0.4 * clamp(uIntensity, 0.0, 2.0);
    col = max(col, 0.0) * 1.5;
    col = col / (1.0 + 0.55 * max(col.r, max(col.g, col.b)));
    fragColor = vec4(grade(col * 1.2), 1.0);
}

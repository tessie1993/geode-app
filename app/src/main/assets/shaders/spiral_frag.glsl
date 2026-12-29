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

// Spiral: ropes laid in rings that swear they are a spiral, until they are one.
//
// Fractal family: cords laid of cords, on a logarithmic scale, after Fraser's twisted cord and Pinna's turning rings.
// Every ring is a true circle; the light and dark strands it is laid of lean over, and the eye makes a spiral of the
// lean. Each strand is laid of finer ones, those of finer ones again, and the rings are the same at every size, inward
// and outward without end. They lie over a hill, with a thin bright cord wound between every two thick ones, and past
// the hill stands a wall of the same. The rings can also really part and join up one turn further on; then the spiral is
// true.
//
// THE DROP makes the lie true: every ring opens into three arms, the hill turns inside out into a well, and the eye is
// down in it, on the winding.
//
// ---- audio ------------------------------------------------------------------
//
//   bass       swells the cords, the inner ones first
//   kick       a bulge of light runs inward from ring to ring
//   snare      runs along the thin cords, and eases the lean of the strands
//   mids       lay the strands tighter
//   notes      each lights the ring that belongs to it, twelve rings to the octave
//   hats       glint along the finest strands
//   bars       lean the strands over to the other side and back: the spiral that is not there turns round
//   build      bar by bar the hill rises, the thin cords swell, and the rings begin to part
//   drop       the true spiral, and the well
//
// ---- controls ---------------------------------------------------------------
//
//   PULSE Swell, TEXTURE Strands, FLOW Lean, TONE Dye, BUILD Cord, SPACE Hill
//
// Speed runs the clocks, Spin turns it. Morph parts the rings, Warp and Turbulence bend them, Spawn opens them into
// three arms, Fractal shows the finer lay, Front layer thickens the cords, Back layer lights what is behind, Detail the
// marching.
//
// Written from the geometry; no code was taken from any published shader.

#define SP_TAU 6.2831853
#define SP_INKS 12
#define SP_STEPS 90
#define SP_LAYS 20.0      // strands to the turn; an even number, or light would meet light

vec3 gInk[SP_INKS];
float gPitch;       // from ring to ring, in the logarithm of the radius
vec3 gWays;         // how much of rings, of a spiral with one arm, of one with three
float gZoom;
float gTurn;
float gThick;
float gLean;
float gSlope;
float gWaves;
float gRoll;
float gBump;
float gBumpAt;
float gBend;

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0), c = max(1.0 - abs(x - 8.0 - k), 0.0);
    a.x += max(x - 11.0, 0.0);
    a = a * a * (3.0 - 2.0 * a);
    b = b * b * (3.0 - 2.0 * b);
    c = c * c * (3.0 - 2.0 * c);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}

/** The ground at radius r: a cone that is the same at every size, with swells running through it. */
float ground(float lr, float r) {
    return r * (gSlope + gWaves * sin(1.9 * lr - gRoll));
}

/**
 * Where a point lies on its cord: -1..1 from one side of it to the other, and how whole the cord is there.
 * Rings, a spiral of one arm and one of three are three waves; the cords lie where their sum crests. As one gives way to
 * the next the rings part and join again by themselves, and there is no seam to hide.
 */
vec2 cordAt(float a, float th) {
    vec3 b = a - vec3(0.0, 1.0, 3.0) * th;
    vec2 w = vec2(dot(cos(b), gWays), dot(sin(b), gWays));
    return vec2(atan(w.y, w.x) / 3.1415927, length(w));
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
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.3) * live;
    float bt = uSoundTimeSped.x, mt = uSoundTimeSped.y;
    float bars = SND_BAR_COUNT + mix(clamp(SND_BAR_PHASE, 0.0, 1.0), smoothstep(0.0, 1.0, SND_BAR_PHASE), 0.5);
    float climb = min(SND_CLIMB, 4.5), open_ = SND_IN_DROP, sect = SND_SECTION_GLIDE;
    float push = smoothstep(0.0, 1.0, open_);

    float tone = 0.09 + 0.66 * (k3 - 0.5) + 0.14 * sect + 0.012 * bars + 0.30 * open_;
    for (int i = 0; i < SP_INKS; i++) {
        float x = float(i) / float(SP_INKS);
        float t = tone + 0.10 * smoothstep(0.0, 0.25, x) + 0.32 * smoothstep(0.33, 0.50, x) + 0.32 * smoothstep(0.66, 0.80, x) + 0.26 * smoothstep(0.88, 1.0, x);
        vec3 c = 0.5 + 0.5 * cos(SP_TAU * (vec3(0.0, 0.31, 0.62) + t));
        c = mix(c, c * c * (3.0 - 2.0 * c), 0.8);
        gInk[i] = mix(c, pal(t), mix(0.2, 0.85, clamp(uPalLutMix, 0.0, 1.0)));
    }

    float hill = smoothstep(0.6, 4.2, climb) * (1.0 - push);
    gPitch = 0.42 * mix(1.0, 1.2, push);
    float lie = clamp(0.42 * smoothstep(2.0, 4.2, climb) + 0.45 * uMorph * (0.5 + 0.5 * sin(0.7 * bars)), 0.0, 1.0) * (1.0 - push);
    float three = clamp(push + 0.4 * uSpawn, 0.0, 1.0);
    gWays = vec3(1.0 - max(lie, three), lie * (1.0 - three), three);
    gZoom = 0.95 * bars + 0.16 * mt;
    gTurn = 0.10 * mt + 0.22 * bars;
    gThick = mix(0.50, 0.97, k4) + 0.05 * uFrontLayer;
    float thread = mix(0.06, 0.26, k4) * (1.0 + 0.7 * smoothstep(1.5, 3.2, climb) * (1.0 - push));
    float flip = sin(0.39 * bars + 0.6);
    gLean = (0.10 + 1.8 * k2) * (1.0 + 0.45 * (mids - 0.5)) * (flip / sqrt(0.06 + flip * flip) - 0.5 * pump * snare * flip) + 0.4 * uWarp;
    gSlope = mix(mix(0.18 - 0.40 * sin(0.62 * bars + 0.3), 0.95, hill), -1.25, push) * mix(0.55, 1.35, k5);
    gWaves = mix(mix(0.10, 0.20, hill), 0.16, push) * (0.6 + 0.8 * k5);
    gRoll = 0.8 * bars + 0.12 * mt;
    gBumpAt = mix(1.9, -2.6, sqrt(kick));
    gBump = pump * smoothstep(0.02, 0.4, kick);
    gBend = 0.05 + 0.10 * uTurbulence + 0.08 * uWarp;

    // The eye goes round the hill, now high above it, now low over the outer cords. At the drop it is down in the well.
    float az = 0.40 * bars, lean = mix(mix(0.80 + 0.42 * sin(1.05 * bars - 0.6), 1.12, hill), 0.62, push);
    float dist = mix(1.30, 1.02, push) * exp2(0.9 * (k5 - 0.5)) * (1.0 - 0.2 * uCamDolly) * (1.0 + 0.16 * sin(0.7 * bars + 1.0));
    float s1 = sin(lean), hub = s1 * dist;
    vec3 ro = vec3(hub * cos(az), hub * sin(az), cos(lean) * dist + 0.10);
    ro.z += max(0.0, 0.30 * hub - ground(log(hub), hub) - ro.z);
    vec3 side = vec3(-sin(az), cos(az), 0.0), in_ = vec3(-cos(az), -sin(az), 0.0);
    float off = sin(0.85 * bars + 0.7);
    vec3 aim = dist * (side * 0.50 * off / sqrt(0.35 + off * off) + in_ * (0.26 * sin(1.1 * bars + 2.0) - 0.05)) + vec3(0.0, 0.0, -0.22 * hill + 0.16 * push);
    vec3 fw = normalize(aim - ro);
    float roll = 0.45 * sin(0.53 * bars + 0.4);
    vec3 rt = normalize(cross(fw, normalize(in_ * 0.4 + vec3(0.0, 0.0, 1.0) + side * roll)));
    vec3 up = cross(rt, fw);
    float focal = uCamFocal * 0.80 * mix(0.8, 1.0, smoothstep(0.45, 1.0, uSceneView.x));
    vec3 rd = normalize(mat3(rt, up, fw) * (uCamBasis * vec3(uv, focal)));
    float px = 2.0 / (uResolution.y * focal);

    // The march: down to the cords, and to the ground between them.
    float t = 0.0, stride = 0.46 / (1.0 + 0.35 * abs(gSlope));
    int most = int(clamp(uSteps * 0.85, 20.0, float(SP_STEPS)));
    vec3 p = ro;
    vec2 cd = vec2(0.0);
    float r = 1.0, lr = 0.0, th = 0.0, swell = 0.0, thin = 0.0, gone = 0.0;
    int near_ = 0;
    float outAt = 0.0, inAt = 0.0, dOut = 1.0, dIn = -1.0;
    for (int i = 0; i < SP_STEPS + 4; i++) {
        p = ro + rd * t;
        r = max(length(p.xy), 1e-4);
        lr = log(r);
        th = atan(p.y, p.x) + gTurn + gBend * sin(2.6 * lr + 0.3 * mt);
        cd = cordAt(SP_TAU * (lr / gPitch - gZoom + gBend * sin(3.0 * th + 0.23 * mt)), th);
        float bq = lr - gBumpAt, whole = smoothstep(0.02, 0.45, cd.y);
        swell = gThick * (1.0 + 0.24 * pump * (bass - 0.45) * exp(-0.3 * max(lr + 1.5, 0.0))) * (1.0 + 0.25 * gBump * exp(-6.0 * bq * bq)) * whole;
        thin = thread * whole;
        float y = abs(cd.x) - 1.0;
        float high = max(sqrt(max(swell * swell - cd.x * cd.x, 0.0)), 1.25 * sqrt(max(thin * thin - y * y, 0.0)) + 0.18 * whole * step(abs(y), thin));
        float d = p.z + ground(lr, r) - 0.41 * r * gPitch * high;
        if (near_ > 0) {
            if (near_ > 3) break;
            if (d > 0.0) { outAt = t; dOut = d; } else { inAt = t; dIn = d; }
            near_++;
        } else if (d < 0.0 && i > 0) {
            inAt = t; dIn = d; near_ = 1;
        } else {
            if (i >= most || t > 24.0) { gone = smoothstep(0.004, 0.012, d / (t + 0.1)); break; }
            outAt = t; dOut = d;
            t += max(d * stride, 0.002 + 0.024 * r);
            continue;
        }
        t = mix(outAt, inAt, clamp(dOut / (dOut - dIn), 0.08, 0.92));
    }

    vec3 col = vec3(0.0);
    float show = 1.0, f = px * t / r;                       // f: a pixel, in the logarithm of the radius
    vec3 lamp = normalize(vec3(0.75 * cos(az + 1.9), 0.75 * sin(az + 1.9), 0.75));
    vec3 e = vec3(p.xy / r, 0.0);
    vec3 T = normalize(vec3(e.xy, -(ground(lr + 0.02, r * 1.0202) - ground(lr, r)) / (0.0202 * r))), B = vec3(-e.y, e.x, 0.0), N = cross(T, B);
    float ringNo = lr / gPitch - gZoom, haze = (1.0 - exp(-0.10 * max(t - 1.0, 0.0)));
    for (int k = 0; k < 2; k++) {
        float hand = k == 0 ? 1.0 : -1.0;
        if (k == 0 && gone > 0.5) continue;
        if (k == 1) {
            if (show < 0.02) break;
            if (gone > 0.5) {
                // Past the hill stands a wall of the same cords, round a pole far off to one side.
                vec3 A = normalize(in_ * 0.55 + side * 0.95 + vec3(0.0, 0.0, 0.75));
                float c = dot(rd, A);
                vec3 flat_ = rd - A * c;
                float s = max(length(flat_), 1e-3);
                T = (flat_ / s) * c - A * s;
                B = normalize(cross(A, flat_));
                N = -rd;
                lr = log(s / (1.0 + c));
                th = atan(dot(flat_, cross(A, side)), dot(flat_, side)) + 0.5 * gTurn;
                f = px / s;
                haze = 0.35;
                gWays = vec3(1.0 - three, 0.0, three);
            } else {
                // What lies below: the same again, seen through the gaps.
                p += rd * 0.30 * r / max(abs(dot(rd, N)) + 0.15, 0.3);
                r = max(length(p.xy), 1e-4);
                lr = log(r);
                th = atan(p.y, p.x) - 0.7 * gTurn;
            }
            ringNo = lr / gPitch * (gone > 0.5 ? 1.8 : 1.0) - 0.6 * gZoom;
            cd = cordAt(SP_TAU * ringNo, th);
            float whole = smoothstep(0.02, 0.45, cd.y);
            swell = (gone > 0.5 ? 0.90 : 0.80) * whole;
            thin = 0.16 * whole;
        }
        float y = (abs(cd.x) - 1.0) * sign(cd.x);
        bool isThin = abs(y) < thin + (k == 0 ? 0.035 : 0.0);
        float wide = isThin ? thin : swell, x = clamp((isThin ? y : cd.x) / max(wide, 0.05), -1.0, 1.0);
        float onCord = smoothstep(1.0, 1.0 - 2.5 * f / (gPitch * 0.5) - 0.02, isThin ? abs(x) : abs(cd.x) / max(wide, 0.05));
        // Laid once, twice, three times: each lay's strands run slantwise over the last one's.
        float round_ = asin(x * 0.995) / 1.5707963;
        float lays = isThin ? 60.0 : SP_LAYS, slant = gLean * hand * (isThin ? -1.0 : 1.45);
        float p1 = lays * th / SP_TAU + slant * round_;
        float u1 = 2.0 * fract(p1) - 1.0, dark = isThin ? 0.0 : mod(floor(p1), 2.0);
        float r1 = asin(u1 * 0.99) / 1.5707963;
        float p2 = 2.2 * round_ + r1 + 0.21 * bt * hand, u2 = 2.0 * fract(p2) - 1.0;
        float r2 = asin(u2 * 0.99) / 1.5707963;
        float u3 = 2.0 * fract(3.0 * r1 + r2) - 1.0;
        float r3 = asin(u3 * 0.99) / 1.5707963, u4 = 2.0 * fract(3.0 * r2 + 1.5 * r3) - 1.0;
        float fp = f / (gPitch * max(wide, 0.05));
        float see1 = smoothstep(0.7, 0.2, f * lays / SP_TAU), see2 = smoothstep(0.16, 0.06, fp) * mix(0.15, 1.0, k1), see3 = smoothstep(0.05, 0.02, fp) * clamp(1.5 * k1 + uFractal, 0.0, 1.0), see4 = smoothstep(0.018, 0.007, fp) * clamp(1.6 * k1 + uFractal, 0.0, 1.0);
        // Which way each roundness faces: x outward from the middle, y round it.
        vec2 g1 = normalize(vec2(slant * 2.0 / gPitch, lays / SP_TAU));
        vec2 g2 = normalize(vec2(4.4 / gPitch, 0.0) + g1 * 4.0);
        vec2 g3 = normalize(g1 * 6.0 + g2);
        vec3 n = vec3(x * 0.95, 0.0, sqrt(max(1.0 - 0.9 * x * x, 0.02)));
        n.xy += 0.75 * u1 * see1 * g1 + 0.55 * u2 * see2 * g2 + 0.45 * u3 * see3 * g3 + 0.40 * u4 * see4 * g2;
        n = unitOr(n, -rd);
        float grooves = mix(1.0, sqrt(max(1.0 - u1 * u1, 0.0)), 0.75 * see1) * mix(1.0, 0.35 + 0.65 * sqrt(max(1.0 - u2 * u2, 0.0)), see2) * mix(1.0, 0.4 + 0.6 * sqrt(max(1.0 - u3 * u3, 0.0)), see3) * mix(1.0, 0.6 + 0.4 * sqrt(max(1.0 - u4 * u4, 0.0)), see4);
        vec3 nn = normalize(T * n.x + B * n.y + N * n.z);
        float key = 0.5 + 0.5 * dot(nn, lamp), rim = pow(1.0 - clamp(-dot(nn, rd), 0.0, 1.0), 3.0);
        vec3 h = reflect(rd, nn);
        float gl = pow(max(dot(h, lamp), 0.0), 26.0);
        key *= key;

        float at = 0.09 * sin(0.9 * ringNo) + 0.05 * sin(th + 0.3 * mt) + 0.06 * uEscapeColor * u2 - (k == 1 && gone > 0.5 ? 0.17 : 0.0);
        // Close to, the strands within a strand are dyed by turns, and lie deeper.
        float odd = mod(floor(p2), 2.0) - 0.5, fibre = 0.5 + 0.5 * u3;
        grooves *= mix(1.0, 0.45 + 0.75 * sqrt(max(1.0 - u2 * u2, 0.0)), see4);
        vec3 light = mix(ink(0.02 + at + 0.10 * u2 * see2 + 0.06 * u3 * see3), vec3(1.0, 0.94, 0.82), 0.22);
        vec3 deep = ink(0.55 + at + see4 * (0.30 * odd + 0.10 * u3)) * (0.34 + 0.22 * see4 * fibre * (0.5 + odd));
        vec3 body = mix(light, deep, mix(0.4, dark, see1));
        float note = sndChroma(mod(floor(ringNo + 0.5), 12.0));
        note *= note * live * pump;
        vec3 c = body * (0.10 + 1.05 * key * key + 0.20 * max(h.z, 0.0)) * (0.18 + 0.82 * grooves);
        c += mix(light, vec3(1.0), 0.3) * gl * (0.25 + 1.0 * hat) * (1.0 - 0.6 * dark);
        c += ink(0.62 + at + 0.2 * nn.x) * rim * 0.40;
        c += ink(0.55 + at) * note * (0.20 + 0.6 * dark) * grooves;
        // The thin cord between two thick ones glows, and the snare runs along it.
        if (isThin) c = ink(0.83 + 0.3 * at) * (0.35 + 0.9 * key + 1.3 * pump * snare * (0.5 + 0.5 * sin(3.0 * th + 2.0 * ringNo))) * (0.25 + 0.75 * grooves) + 0.4 * gl;
        float bq = lr - gBumpAt;
        if (k == 0) c *= 1.0 + 1.4 * gBump * exp(-9.0 * bq * bq);
        // The side of a cord goes down into the dark, warmed by the thin one beside it.
        float edge = smoothstep(1.02, 0.7, abs(x));
        c *= edge * 0.8 + 0.2;
        if (!isThin) c += ink(0.83 + 0.3 * at) * (1.0 - edge) * 0.20;
        if (k == 1) c = c * ((gone > 0.5 ? 1.25 : 0.6) + 0.4 * uBackLayer) * mix(vec3(1.0), ink(gone > 0.5 ? 0.45 : 0.62 + at) * 1.5, 0.35);
        // Where everything is finer than a pixel there is only its light.
        float fine = smoothstep(0.10, 0.42, f / gPitch);
        c = mix(c, (light + deep) * 0.32 * (0.5 + 0.8 * key), fine);
        c = mix(c, mix(ink(0.80), ink(0.62), 0.5 + 0.5 * sin(lr + 1.7 * rd.x)) * 0.45, haze * 0.5);
        float solid = mix(onCord, 1.0, fine);
        col += show * solid * c;
        show *= 1.0 - solid;
    }
    // Under it all, a slow glow.
    float v = 0.5 + 0.5 * sin(3.0 * lr - 0.6 * mt + 2.0 * sin(2.0 * th + 0.2 * mt));
    col += show * ink(0.80 + 0.15 * v) * (0.12 + 0.30 * v * v);

    col *= 0.6 + 0.4 * clamp(uIntensity, 0.0, 2.0);
    col = max(col, 0.0) * 1.7;
    col = col / (1.0 + 0.55 * max(col.r, max(col.g, col.b)));
    fragColor = vec4(grade(col * 1.2), 1.0);
}

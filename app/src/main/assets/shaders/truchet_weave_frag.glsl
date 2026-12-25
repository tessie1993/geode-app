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

// Truchet Weave: a basket that changes its body while every strip stays whole, over and under all the way round.
//
// Geometry: triaxial weaving, three families of strips at sixty degrees, each going over the second and under the third, with a
// six-sided hole wherever they part. That much lies flat. Leave out a strip end, so that a hole has five sides, and the work must
// bulge: twelve five-sided holes close a ball (the strips are laid on the faces of an icosahedron). The whole weave is worked in
// the ball's own directions and the body is bent with it, so it can swell, draw in to a saddle and put out horns at its five-sided
// holes and no strip ever ends. The fractal: each band is woven of narrower ones the same way, and in the basket
// hangs a basket, and in that another, and all of them hang in an immense one.
//
// ---- audio ------------------------------------------------------------------
//
//   bass       the baskets breathe
//   kick       pops the five-sided holes outward, and a ring of light runs from the middle out to the far wall
//   snare      wrings the body a little about its axis and lets it swing back
//   mids       turn the baskets within one another
//   notes      light the strips where they lie on top, each piece has its note
//   hats       glint on the selvedges
//   build      bar by bar: horns bud, the waist draws in to a saddle, the horns grow long
//   drop       the bands widen and we go in through the five-sided hole at the crown: inside one great dome,
//              light falling in through every hole
//   section    colour, and where we stand
//
// ---- the six knobs ----------------------------------------------------------
//
//   PULSE    Pop          how far the music throws the weave
//   TEXTURE  Threads      smooth bands .. bands woven of bands
//   FLOW     Wringing     the body wrung one way .. straight .. the other way
//   TONE     Dye          turns the hues
//   BUILD    Bands        fine open net .. broad close bands
//   SPACE    Distance     close to the basket .. far off in its hall
//
// Morph grows the horns, Warp draws in the waist, Turbulence ripples the body, Spawn opens the weave, Fractal weaves the bands finer,
// Front layer fattens the strips, Back layer lights the far wall, Detail the steps of the search.
//
// Written from the geometry; no code was taken from any published shader.

#define TW_TAU 6.2831853
#define TW_STEPS 100
#define TW_WALL 5.6        // the immense basket's radius

vec3 gInk[12];
float gBand;       // half a strip's width, as part of the way to the next
float gThick;      // these two likewise
float gLift;
float gSwell;      // the basket's radius
float gHorn;       // how far the five-sided holes stand out
float gPinch;      // how far the waist is drawn in
float gTwist;
float gRipple;
float gRippleAt;
float gInner;      // each basket's size to the one it hangs in
float gSpin;
float gOrbit;
float gRing;       // where the small ones go round
float gFine;       // the weave in the bands
float gFoot;       // a pixel's width out there
vec3 gEye;
float gClear;
// what map() met
vec2 gAt;          // across the strip -1..1, and along it
float gName;       // which strip of its family
float gKind;       // 0 the far wall, 1 the basket, 2 3 those in it, 4 the small ones round it
float gUp;         // over or under here
float gBeam;       // inside the basket: 1 straight below a hole

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    vec3 x = vec3(0.0, 4.0, 8.0) - fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x.x + k), 0.0), b = max(1.0 - abs(x.y + k), 0.0), c = max(1.0 - abs(x.z + k), 0.0);
    a.x += max(-x.z - 3.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}

/** Three families of strips. `x` counts strips across each family, `wide` is the way from one to the next, `h` the height over the surface. */
float weave(vec3 x, float wide, float h, float hand, out vec4 which) {
    vec3 f = fract(x) - 0.5;
    // Where a strip crosses the second family it is above, at the third below.
    vec3 lift = -hand * cos(TW_TAU * (x.yzx + 0.5 * f));
    // Too far to tell the strips apart they close to one skin.
    float shut = smoothstep(14.0, 7.0, wide / gFoot);
    float best = 1e3;
    which = vec4(0.0);
    for (int i = 0; i < 3; i++) {
        vec2 b = abs(vec2(f[i] * wide, h - lift[i] * gLift * wide * (1.0 - shut))) - vec2(mix(gBand, 0.51, shut), gThick) * wide;
        float d = length(max(b, 0.0)) + min(max(b.x, b.y), 0.0);
        if (d < best) {
            best = d;
            which = vec4(f[i] / gBand, x[(i + 1) % 3] + 0.5 * f[i], floor(x[i]), lift[i]);
        }
    }
    return best;
}

float map(vec3 world) {
    float far_ = length(world);
    float hero = far_ - gSwell * (1.06 + gHorn) * (1.0 + 0.3 * gPinch) - gRipple;
    float wall = TW_WALL - far_ - 0.12;
    // Five small ones go round it.
    float a = atan(world.z, world.x) + gOrbit;
    float who = floor(a / TW_TAU * 5.0 + 0.5);
    a -= who * TW_TAU / 5.0;
    vec3 s = vec3(length(world.xz) * vec2(cos(a), sin(a)), world.y).xzy - vec3(gRing, 0.42 * sin(2.4 * who + gOrbit), 0.0);
    float small = length(s) - 0.24;
    gBeam = 0.0;
    float open_ = gClear - length(world - gEye);

    vec3 q;
    float R = 1.0, many = 3.0, safe = 0.8, limit, turn, inside = 0.0;
    if (hero < 0.04 && hero < small) {
        limit = 0.05 + max(small, 0.0);
        q = world;
        gKind = 1.0;
        R = gSwell;
        // The body is bent and the weave with it.
        float w = exp(-4.5 * q.y * q.y), k = 1.0 - gPinch * w;
        q.xz /= k;
        q.y /= 1.0 + 0.3 * gPinch;
        turn = gSpin + gTwist * q.y;
        safe *= min(k, 1.0) / (1.0 + 0.9 * gPinch) / sqrt(1.0 + 0.6 * gTwist * gTwist);
        inside = 1.0;
    } else if (small < 0.04) {
        limit = max(hero, 0.0) + 0.05;
        q = s;
        gKind = 4.0;
        R = 0.20 * gSwell;
        turn = 2.0 * gSpin + who;
    } else if (wall < 0.04) {
        limit = 1e3;
        q = world;
        gKind = 0.0;
        R = TW_WALL;
        many = 5.0;
        turn = 0.0;
    } else return max(min(min(hero, small * 0.9), wall), open_);

    float r = length(q);
    float ct = cos(turn), st = sin(turn);
    q.xz = vec2(q.x * ct - q.z * st, q.x * st + q.z * ct);
    // Which basket in the basket.
    float size = 1.0, next = 0.0, last = 1e3;
    if (inside > 0.5) {
        float rho = r / R, root = sqrt(gInner);
        next = gInner;
        if (rho < root) {
            size = gInner; next = gInner * gInner; last = 1.0; gKind = 2.0;
            if (rho < gInner * root) { size = gInner * gInner; next = 0.0; last = gInner; gKind = 3.0; }
            float u = (gKind > 2.5 ? 2.6 : -1.7) * gSpin, c = cos(u), n = sin(u);
            q.xy = vec2(q.x * c - q.y * n, q.x * n + q.y * c);
        }
    }
    // Stand it on a five-sided hole, then fold it into the hundred and twentieth part of the icosahedron, counting the mirrors.
    q.yz = vec2(q.y * 0.8506508 - q.z * 0.5257311, q.y * 0.5257311 + q.z * 0.8506508);
    float hand = 1.0;
    const vec3 nc = vec3(-0.5, -0.80901699, 0.30901699);
    for (int i = 0; i < 3; i++) {
        hand *= sign(q.x + 1e-9) * sign(q.y + 1e-9) * sign(q.z + 1e-9);
        q = abs(q);
        float m = min(dot(q, nc), 0.0);
        if (m < 0.0) hand = -hand;
        q -= 2.0 * m * nc;
    }
    // Horns at the five-sided holes.
    float slope = 0.0, body = 1.0;
    if (gKind > 0.5 && gKind < 1.5) {
        float cv = min(dot(q, vec3(0.5257311, 0.0, 0.8506508)) / max(r, 1e-4), 1.0);
        float bud = gHorn * exp(20.0 * (cv - 1.0));
        body += bud;
        slope = 20.0 * bud * sqrt(max(1.0 - cv * cv, 0.0));
        body += gRipple * sin(5.0 * world.x + 3.0 * world.y - 4.0 * world.z + gRippleAt);
    }
    R *= size * body;
    vec3 e = q * 1.5115226 / max(dot(q, vec3(0.0, 0.35682209, 0.93417236)), 1e-4);
    float lc = e.y * 0.61803399;
    vec3 x = vec3(0.5 * (1.0 - lc + e.x), 0.5 * (1.0 - lc - e.x), lc) * many;
    float wide = 1.7320508 / many * R / length(e);
    float steep = 1.0 / sqrt(1.0 + slope * slope / (body * body));
    float h = (r - R) * steep * (gKind < 0.5 ? -1.0 : 1.0);
    vec4 which;
    float d = weave(x, wide, h, hand, which);
    gAt = which.xy;
    gName = which.z;
    gUp = which.w;
    if (inside > 0.5) {
        if (size > 0.99 && h < 0.0) {
            vec3 f = abs(fract(x) - 0.5);
            vec3 hole = smoothstep(vec3(gBand), vec3(gBand + 0.05), f);
            gBeam = hole.x * hole.y * hole.z;
        }
        // Not over the gap to the next basket at one stride.
        if (h < 0.0) d = min(d, max(r - next * gSwell, 0.0) + 0.01);
        else d = min(d, max(last * gSwell - r, 0.0) + 0.01);
    }
    // Selvedges.
    float across = abs(gAt.x);
    d -= 0.010 * wide * smoothstep(0.72, 0.84, across) * smoothstep(1.02, 0.94, across) * smoothstep(20.0, 40.0, wide / gFoot);
    d = min(d, 0.07 * R + 0.6 * abs(h));
    return max(min(d * safe * mix(1.0, steep, 0.5), limit), open_);
}

/** What shines outside the last basket: three waves at sixty degrees, folded through themselves. */
vec3 depth(vec3 d, float t) {
    vec3 w = d * 3.0;
    for (int i = 0; i < 3; i++) w += 0.45 * sin(w.yzx * (1.6 + 0.6 * float(i)) + vec3(0.0, 2.1, 4.2) + (i == 1 ? -0.12 : 0.16) * t);
    float v = w.x + w.y + w.z;
    float e = 0.5 + 0.5 * sin(2.0 * v);
    return ink(0.55 + 0.04 * v) * (0.03 + 0.30 * e * e * e) + ink(0.10 + 0.05 * v) * 0.5 * pow(e, 14.0);
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    float live = 1.0 - neonQuiet();
    float kick = min(neonKick(), 1.0) * live;
    float snare = min(sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)), 1.0) * live;
    float hat = min(0.7 * neonSparkle() + 0.35 * sndLevel(SND_TREBLE_ATT), 1.1) * live;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2) * live;
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2) * live;
    vec3 clock = uSoundTimeSped;
    float climb = SND_CLIMB, held = SND_IN_BUILD, drop = SND_IN_DROP, sect = SND_SECTION_GLIDE;
    float jump = 2.0 * k0;

    float tone = 0.62 + 0.8 * (k3 - 0.5) + 0.23 * sect + 0.05 * climb + 0.016 * clock.y + 0.08 * SND_CHORD_HUE + 0.12 * drop;
    for (int i = 0; i < 12; i++) {
        float x = float(i) / 12.0;
        float t = tone + 0.12 * sin(TW_TAU * x) + 0.46 * smoothstep(0.32, 0.46, x) * smoothstep(0.84, 0.68, x);
        vec3 c = 0.5 + 0.5 * cos(TW_TAU * (vec3(0.0, 0.33, 0.67) + t));
        gInk[i] = neonPal(mix(c, c * c * 1.35, 0.65), t);
    }

    float in_ = smoothstep(0.25, 1.0, drop), bend = 1.0 - smoothstep(0.0, 0.45, drop);
    gBand = mix(mix(0.13, 0.35, k4), mix(0.20, 0.38, k4), smoothstep(0.5, 1.0, drop)) * (1.0 - 0.4 * clamp(uSpawn, 0.0, 1.0));
    gThick = 0.026 * (1.0 + 0.6 * uFrontLayer);
    gLift = 0.055 * (1.0 + 0.4 * uFrontLayer);
    gSwell = 1.0 + 0.10 * jump * (bass - 0.4) + 0.10 * drop * (1.0 - k0);
    gHorn = bend * clamp(0.03 * jump + 0.16 * jump * kick + 0.22 * smoothstep(0.0, 1.2, climb) + 0.36 * smoothstep(2.0, 4.2, climb) + 0.5 * neonForm(), 0.0, 1.1);
    gPinch = bend * clamp(0.38 * smoothstep(0.9, 2.4, climb) + 0.10 * sin(0.45 * clock.y) * held + 0.4 * neonFlow(), 0.0, 0.5);
    gTwist = mix(0.6, 1.0, bend) * (2.6 * (k2 - 0.5) + 0.25 * sin(0.33 * clock.y) + 0.30 * jump * 0.5 * snare);
    gRipple = 0.05 * neonChaos();
    gRippleAt = clock.x;
    gInner = mix(0.54, mix(0.20, 0.29, k5), smoothstep(0.2, 0.9, drop));
    gFine = smoothstep(0.0, 0.8, k1);
    gSpin = 0.30 * clock.y + 0.25 * mids;
    gRing = 1.75 + 1.05 * gHorn;

    // Round the basket, now above it, now level with it; at the drop up to its crown and in.
    float away = mix(mix(1.95, 3.6, k5) + 0.45 * sin(0.42 * clock.x) - 0.10 * held, mix(0.40, 0.86, k5), in_);
    float az = 0.21 * clock.x + 0.17 * clock.y + 0.9 * sect;
    // The small ones go round with us, so that none ever hangs in the way.
    gOrbit = 0.6283 - az + 0.24 * sin(0.6 * clock.x);
    float high = mix(0.42 + 0.34 * sin(0.55 * clock.x + 0.6), 1.50, smoothstep(0.0, 0.5, drop));
    vec3 ro = away * vec3(cos(high) * cos(az), sin(high), cos(high) * sin(az));
    // Within, it drifts under the dome.
    ro += in_ * in_ * vec3(0.30 * sin(0.9 * clock.x), -0.10 + 0.10 * sin(0.7 * clock.x), 0.30 * cos(0.8 * clock.x));
    gEye = ro;
    gClear = 0.16;
    vec3 at = mix(0.30 * vec3(sin(0.5 * clock.x), 0.6 * sin(0.37 * clock.y), cos(0.43 * clock.x)), vec3(0.55 * cos(az + 1.0), -0.25, 0.55 * sin(az + 1.0)), in_);
    vec3 fw = normalize(at - ro);
    vec3 rt = vec3(-sin(az), 0.0, cos(az));
    rt = normalize(rt - dot(rt, fw) * fw);
    vec3 up = cross(fw, rt);
    float bank = 0.30 * sin(0.27 * clock.y) + 0.25 * sin(0.21 * clock.x);
    vec3 side = rt * cos(bank) + up * sin(bank);
    up = cross(fw, side);
    rt = side;
    float under = smoothstep(0.65, 1.0, in_);        // 1 once we are inside
    float narrow = clamp(uSceneView.x, 0.45, 1.0);
    float focal = uCamFocal * mix(0.74, mix(0.56, 0.34, k5), in_) * mix(0.75, 1.0, narrow) * (1.0 + 0.15 * uCamDolly);
    vec3 rd = normalize(mat3(rt, up, fw) * (uCamBasis * vec3(uv, focal)));
    float px = 1.4 / (uResolution.y * max(focal, 0.2));
    float pitch = mix(0.4, clamp(SND_PITCH_HEIGHT, 0.0, 1.0), clamp(SND_PITCH_CONFIDENCE, 0.0, 1.0));
    vec3 key = normalize(0.6 * rt + (0.3 + 0.8 * pitch) * up - 0.55 * fw);

    float t = 0.02;
    bool hit = false;
    int tap = 0, used = 0;
    vec3 n = vec3(0.0);
    vec2 place = vec2(0.0);
    float name = 0.0, kind = 0.0, over = 0.0;
    float light = 0.0, beams = 0.0;
    int most = int(clamp(uSteps, 40.0, float(TW_STEPS)));
    for (int i = min(int(uLife), 0); i < TW_STEPS + 4; i++) {
        vec3 o = vec3(0.0);
        if (hit) o = 0.5773 * (2.0 * vec3(float(((tap + 3) >> 1) & 1), float((tap >> 1) & 1), float(tap & 1)) - 1.0);
        vec3 p = ro + rd * t;
        gFoot = px * t + 0.0002;
        float d = map(p + o * max(0.7 * px * t, 0.0008));
        if (hit) {
            n += o * d;
            if (++tap == 4) break;
            continue;
        }
        used = i;
        // The innermost basket is a lamp; and light falls in at every hole.
        float rr = dot(p, p);
        light += d * 0.05 / (0.02 + rr);
        beams += gBeam * d;
        if (d < 0.55 * px * t + 0.0002) {
            hit = true;
            place = gAt; name = gName; kind = gKind; over = gUp;
            continue;
        }
        if (i >= most || t > 14.0) break;
        t += d;
    }
    vec3 look = rd;
    if (hit) {
        n = normalize(n + 1e-6);
        look = reflect(rd, n);
    }
    vec3 env = depth(look, clock.x);
    vec3 col = mix(0.6 * env + ink(0.12) * 0.06, mix(ink(0.12), vec3(1.0, 0.93, 0.82), 0.35) * (0.85 + 0.20 * jump * bass), under);
    if (hit) {
        vec3 p = ro + rd * t;
        float rr = length(p), wallish = kind < 0.5 ? 1.0 : 0.0;
        float ndv = clamp(-dot(n, rd), 0.0, 1.0), fr = 0.05 + 0.9 * pow(1.0 - ndv, 4.0);
        float lit = max(dot(n, key), 0.0), lamp = max(-dot(n, p / max(rr, 1e-3)), 0.0) / (0.5 + 1.2 * rr * rr);
        float ao = clamp(1.25 - float(used) / 85.0, 0.25, 1.0) * mix(0.50, 1.0, 0.5 + 0.5 * over);
        float front = mix(6.2, 1.9, in_) * (1.0 - kick), wave = (rr - front) * mix(2.2, 4.0, in_);
        wave = jump * mix(1.0, 0.35, in_) * smoothstep(0.02, 0.3, kick) * smoothstep(0.0, 0.25, 1.0 - kick) * exp(-wave * wave);
        // Every piece of a strip that lies on top has its note.
        float note = sndChroma(mod(floor(place.y + 0.5) * 5.0 + name * 3.0 + 2.0 * kind + 24.0, 12.0));
        note = note * note * live * smoothstep(-0.2, 0.8, over);
        // Followed from mirror to mirror a strip keeps its side: so there are strips of two dyes.
        float dye = step(0.5, abs(name - 1.0));
        float hue = (wallish > 0.5 ? 0.0 : 0.42 + 0.06 * kind) + 0.13 * dye * (1.0 - 0.6 * wallish);
        vec3 own = ink(hue);
        // The weave in the band: the same three ways again, over and under.
        float piece = (kind < 0.5 ? 1.9 : (kind > 3.5 ? 0.08 : (kind > 2.5 ? gInner * gInner : (kind > 1.5 ? gInner : 1.0)) * 0.38));
        float finer = mix(0.55, 1.45, k1) * (1.0 + uFractal);
        float fine = clamp(px * t / (piece * 0.075) * finer / max(ndv, 0.3) * 1.6, 0.0, 1.0);
        vec2 u = vec2(place.x * 3.0, place.y * 14.0) * finer;
        vec3 y = vec3(u.x, -0.5 * u.x + 0.8660254 * u.y, -0.5 * u.x - 0.8660254 * u.y);
        vec3 fy = abs(fract(y) - 0.5);
        vec3 ov = 0.5 + 0.5 * cos(TW_TAU * y.yzx);
        vec3 on = smoothstep(vec3(0.30), vec3(0.22), fy) * (0.35 + 0.65 * ov);
        float thread = max(on.x, max(on.y, on.z));
        float whose = on.x >= thread ? 0.0 : (on.y >= thread ? 1.0 : 2.0);
        float worn = gFine * smoothstep(1.0, 0.45, fine);
        vec3 cloth = mix(own, ink(hue + 0.10 * whose + 0.03), worn) * mix(0.72, 0.12 + 0.95 * thread, worn);
        float edge = smoothstep(0.78, 0.88, abs(place.x)) * smoothstep(3.0, 7.0, piece * gBand / (px * t));
        vec3 body = cloth * (0.03 + 0.42 * lit * lit + 0.12 * lit + 0.75 * lamp);
        body += cloth * (0.7 * note + 0.8 * wave);
        body = mix(body, ink(hue + 0.44) * (0.14 + 0.45 * lit + 0.5 * lamp + 0.6 * hat + 0.8 * wave), edge);
        body += 0.8 * env * fr;
        body += mix(own, vec3(1.0, 0.95, 0.88), 0.6) * pow(max(dot(look, key), 0.0), 34.0) * (0.35 + 0.6 * hat) * (1.0 - 0.8 * wallish);
        body *= ao;
        // The far wall is quiet: dim, one hue, nearly without edges.
        body = mix(body, mix(own * (0.055 + 0.022 * over), ink(0.44) * 0.15, 0.8 * edge) * (1.0 + 2.5 * wave + 3.0 * note) * (1.0 + uBackLayer), 0.85 * wallish);
        // From within, all that lies outside is one great light; it catches the selvedges and stays off the bands.
        float out_ = under * smoothstep(1.06 * gSwell, 1.16 * gSwell, rr);
        body = mix(body, mix(ink(0.12), vec3(1.0, 0.93, 0.82), 0.35) * (0.85 + 0.20 * jump * bass) + 0.4 * body, 0.85 * out_);
        body *= mix(1.0, 0.72 + 0.6 * edge, under * (1.0 - out_) * (kind > 1.5 ? 0.0 : 1.0));
        col = body;
    }
    light *= mix(1.0, 0.5, in_);
    vec3 glow = ink(0.12) * light + ink(0.10 + 0.08 * rd.x) * beams * (0.55 + 0.45 * jump * bass) * in_;
    col += 0.8 * glow / (1.0 + 1.2 * max(glow.r, max(glow.g, glow.b)));
    col *= 1.0 - 0.18 * smoothstep(0.7, 2.0, length(uv));
    col /= 1.0 + 0.40 * max(col.r, max(col.g, col.b));
    fragColor = vec4(neonFinish(col, 1.85 * neonGlow()), 1.0);
}

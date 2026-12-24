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

// Loom Spokes: a times table strung as a loom, wheel inside wheel without end, straight threads and ruled glass.
//
// Fractal family: modular multiplication. Sixty threads leave the pegs of a wheel, and the thread from peg n goes to
// peg k * n of the next wheel in. Nothing here is curved but the wheels, yet the threads lean on a curve: k = 2 draws a
// cardioid, 3 a nephroid, 4 and 5 roses with a cusp more, and in between, while k glides, the web comes loose and
// ties itself anew. The next wheel hangs in the hollow that the last one leaves, and is strung in the same way. Between two
// neighbouring threads is a pane of glass, and in the pane finer threads, and finer ones between those.
// Far off in the dark three greater wheels, strung in the same way, turn over one another.
//
// ---- audio ------------------------------------------------------------------
//
//   notes      pluck the strings: every twelfth thread has the same note, and a plucked string blurs into a spindle
//   kick       a ring of light runs from the hub out over wheels, threads and sky
//   bass       draws the wheels apart, so the webs are pulled taut
//   snare      twists every wheel against the next, and they swing back
//   mids       turn the wheels; hats light the pegs and the beads on the threads
//   build      bar by bar the flat web is drawn out into a deep funnel, and k goes up
//   drop       the wheels come to one size and stand in a row, and we are inside: hyperboloid after hyperboloid, threads
//              crossing overhead and below
//   section    the colours
//
// ---- controls ---------------------------------------------------------------
//
//   PULSE Pluck, TEXTURE Fine Thread, FLOW Glide, TONE Dye, BUILD Multiplier, SPACE Funnel
//
// Morph puts us in the hall, Formula carries k through nought to its opposite (cusps outward), Warp and
// Turbulence bend the sky and shake the pegs, Spawn hangs the wheels closer, Fractal adds finer threads, Front layer the
// weight of the thread, Back layer the light of the sky, Soft shadows the depth of the dark behind, Escape colour the
// spread of hue along a wheel, Detail the search for the rims.
//
// Every thread is met exactly (the ray against a straight line); only the rims are marched. Own code.

#define SP_TAU 6.2831853
#define SP_THREADS 60
#define SP_WEBS 5
#define SP_INKS 8

vec3 gInk[SP_INKS];
vec3 gC[SP_WEBS + 1];     // each wheel: its middle,
vec3 gU[SP_WEBS + 1];     // and the two arms that span it
vec3 gV[SP_WEBS + 1];
float gR[SP_WEBS + 1];

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile, and to draw.
    float x = fract(t) * 8.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0);
    // Past the last comes the first again.
    a.x += max(x - 7.0, 0.0);
    a = a * a * (3.0 - 2.0 * a); b = b * b * (3.0 - 2.0 * b);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b;
}
mat2 rot(float a) { float c = cos(a), s = sin(a); return mat2(c, s, -s, c); }
/** Up and down between 0 and n. */
float pingpong(float x, float n) { return n - abs(mod(x, 2.0 * n) - n); }

/** How far the ray at t is from a wheel's rim: run and pass say how it goes by that wheel. */
float rimOff(vec4 run, vec2 pass, float R, float t) {
    float s = t - pass.x;
    return sqrt(max(s * s + pass.y + R * (R - 2.0 * length(run.xy + s * run.zw)), 0.0));
}

void main() {
    vec2 uv = growBirths2(view());
    float awake = 1.0 - neonQuiet();
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    float pulse = 2.0 * k0;
    float kick = min(neonKick(), 1.0) * awake;
    float snare = min(sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)), 1.0) * awake;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2) * awake;
    float hats = clamp(0.6 * neonSparkle() + 0.4 * sndLevel(SND_TREBLE_ATT), 0.0, 1.2) * awake;
    float into = clamp(SND_BAR_PHASE, 0.0, 1.0);
    float bars = SND_BAR_COUNT + mix(into, smoothstep(0.0, 1.0, into), 0.4);
    float climb = SND_CLIMB, drop = SND_IN_DROP, sect = SND_SECTION_GLIDE;
    float bt = uSoundTimeSped.x, mt = uSoundTimeSped.y;

    float tone = 0.66 * (k3 - 0.5) + 0.11 * sect + 0.012 * bars + 0.10 * drop + 0.04 * SND_CHORD_HUE;
    vec3 jewel[SP_INKS] = vec3[SP_INKS](
        vec3(1.00, 0.42, 0.10), vec3(1.00, 0.16, 0.24), vec3(0.92, 0.05, 0.55), vec3(0.50, 0.08, 0.90),
        vec3(0.12, 0.16, 0.95), vec3(0.00, 0.50, 0.90), vec3(0.00, 0.78, 0.62), vec3(0.70, 0.78, 0.10));
    for (int i = 0; i < SP_INKS; i++) gInk[i] = neonPal(jewel[i], float(i) / float(SP_INKS));

    // The dive: every wheel grows, goes by, and the next one in stands in its place.
    float ratio = mix(1.62, 1.42, uSpawn);
    float Z = 0.30 * bars + 0.10 * bt + 0.2 * uCamDolly;
    float m = floor(Z), f = Z - m;
    // How far the wheels are drawn out into a funnel, and how far each is thrown across the last.
    float deep = (0.10 + 0.17 * min(climb, 5.0) + 0.10 * pulse * (bass - 0.4)) * mix(0.0, 2.2, k5) + 0.30 * sin(0.5 * bars) * k5;
    // Inside: the wheels come to one size and stand in a row, and we go through them.
    float hall = clamp(drop + neonForm(), 0.0, 1.0);
    float lean = mix(0.14 + 0.46 * k2 * (1.0 - 0.10 * min(climb, 5.0)), 0.30, hall);
    float apart = mix(1.7, 3.0, k5);
    for (int i = 0; i <= SP_WEBS; i++) {
        float id = m + float(i);
        float R = 2.5 * pow(ratio, f - float(i));
        float s = mod(id, 2.0) < 0.5 ? 1.0 : -1.0;
        float axle = 2.0944 * mod(id, 3.0) + 0.05 * mt;
        float tilt = lean * s * (0.75 + 0.25 * sin(0.35 * bars + 1.7 * mod(id, 7.0)));
        float spin = s * (0.10 * mt + 0.06 * bars) + 0.10 * pulse * snare * s;
        vec3 u = vec3(cos(spin), sin(spin), 0.0), v = vec3(-sin(spin), cos(spin), 0.0);
        mat2 ax = rot(axle), ti = rot(tilt);
        u.yz = ti * u.yz; v.yz = ti * v.yz;
        u.xy = ax * u.xy; v.xy = ax * v.xy;
        // Never one straight inside the last: the way in winds.
        float side = 1.88496 * mod(id, 10.0) + 0.07 * mt;
        vec3 middle = vec3(0.34 * R * vec2(cos(side), sin(side)), deep * R);
        float row = float(i) - f - 0.55;
        R = mix(R, 1.75, hall);
        // The row bends away from us, now to one side and now to the other.
        middle = mix(middle, vec3(0.055 * row * row * vec2(sin(0.35 * bars), cos(0.29 * bars)), -row * apart), hall);
        gC[i] = middle;
        gU[i] = u * R; gV[i] = v * R; gR[i] = R;
    }

    // The eye goes round, never quite over the hub.
    float narrow = smoothstep(0.42, 1.0, uSceneView.x);
    float go = 0.42 * bars + 0.6 * sect;
    float over = 0.46 + 0.26 * sin(0.55 * bars + 2.1) + 0.15 * drop;
    float dist = mix(3.6, 3.0, narrow) * mix(0.8, 1.2, k5) * (1.0 - 0.12 * drop);
    vec3 ro = dist * vec3(sin(over) * cos(go), sin(over) * sin(go), cos(over));
    vec3 at = vec3(0.35 * cos(0.31 * bars), 0.35 * sin(0.43 * bars), 0.9 * deep);
    ro = mix(ro, vec3(0.55 * sin(0.61 * bars), 0.45 * cos(0.47 * bars), 0.0), hall);
    at = mix(at, vec3(0.9 * sin(0.37 * bars + 1.0), 0.8 * sin(0.45 * bars), -3.2), hall);
    vec3 fw = normalize(at - ro);
    float roll = 0.5 * sin(0.27 * bars);
    vec3 rt = normalize(cross(vec3(sin(roll), cos(roll), 0.25), fw));
    vec3 up = cross(fw, rt);
    float focal = uCamFocal * mix(0.80, 0.52, hall);
    vec3 rd = normalize(mat3(rt, up, fw) * (uCamBasis * vec3(uv, focal)));
    float px = 2.0 / (uResolution.y * focal);
    float ringAt = mix(1.4, -2.4, sqrt(kick));
    float ringOn = pulse * smoothstep(0.02, 0.30, kick);

    // ---- the rims, marched -----------------------------------------------------
    float tRim = 1.0e3, rimHalo = 0.0;
    vec3 col = vec3(0.0);
    {
        float t = 0.3, slim = 1.0 - 0.75 * smoothstep(0.0, 0.8, f) * (1.0 - hall);
        int most = int(clamp(uSteps * 0.45, 20.0, 96.0));
        // How the ray passes each wheel: along the two arms where it comes nearest the middle, and how that changes on the way.
        vec4 run[SP_WEBS + 1];
        vec2 pass[SP_WEBS + 1];
        for (int i = 0; i <= SP_WEBS; i++) {
            vec3 q = ro - gC[i];
            float s = -dot(q, rd);
            q += rd * s;
            run[i] = vec4(dot(q, gU[i]), dot(q, gV[i]), dot(rd, gU[i]), dot(rd, gV[i])) / gR[i];
            pass[i] = vec2(s, dot(q, q));
        }
        for (int j = 0; j < most; j++) {
            float d = 1.0e3; int who = 0;
            float girth_ = 0.020 * smoothstep(0.3, 1.6, t);
            // Wheel by wheel with fixed places: at every step a place worked out on the way is dear to read.
#define RIM(I, SLIM) { float dd = rimOff(run[I], pass[I], gR[I], t) - girth_ * gR[I] * SLIM; if (dd < d) { d = dd; who = I; near = gR[I]; } }
            float near = 1.0;
            RIM(0, slim) RIM(1, 1.0) RIM(2, 1.0) RIM(3, 1.0) RIM(4, 1.0) RIM(5, 1.0)
            rimHalo += exp(-18.0 * d / near) * 0.05;
            if (d < 0.4 * px * t + 0.0004) {
                tRim = t;
                float R = gR[who], id = m + float(who);
                vec3 q = ro + rd * t - gC[who], l;
                l.xy = run[who].xy + (t - pass[who].x) * run[who].zw;
                l.z = length(l.xy) - R;
                vec3 c = (gU[who] * l.x + gV[who] * l.y) / R; 
                vec3 n = normalize(q - c * R / max(length(l.xy), 1.0e-4));
                float a = atan(l.y, l.x), b = atan(length(q - c) * sign(dot(cross(gU[who], gV[who]), q)), l.z);
                float lay = 0.5 + 0.5 * sin(60.0 * a + 2.0 * b);
                lay = mix(0.6, lay, smoothstep(0.30, 0.08, px * t * 60.0 / R / SP_TAU));
                float nv = max(-dot(n, rd), 0.0);
                float key = 0.5 + 0.5 * dot(n, normalize(vec3(0.3, 0.5, 0.8)));
                vec3 own = ink(tone + 0.02 + 0.09 * id);
                float ring = ringOn * exp(-6.0 * pow(log(R / 1.2) - ringAt, 2.0));
                col = own * (0.10 + 0.9 * key * key) * (0.25 + 0.75 * lay) + mix(own, vec3(1.0), 0.5) * pow(nv, 12.0) * 0.5 * lay;
                col += own * (0.8 * ring + 0.35 * hats * lay * lay * lay);
                col += ink(tone + 0.4 + 0.09 * id) * pow(1.0 - nv, 3.0) * 0.6;
                break;
            }
            t += d;
            if (t > 13.0) break;
        }
    }

    // ---- the threads and the panes between them -----------------------------------
    vec4 acc = vec4(0.0);
    float clear = 1.0;
    vec3 light = vec3(0.0);
    float dT = SP_TAU / float(SP_THREADS);
    float girth = mix(0.0150, 0.0035, sqrt(k1)) * (1.0 + 0.6 * uFrontLayer);
    float fine = clamp(2.0 * k1 + uFractal, 0.0, 2.0);
    float thin = mix(3.0, 1.1, hall);
    float near2 = dot(ro, ro) - dot(ro, rd) * dot(ro, rd);
    // The frame of the ray: two ways across it and one along. There a thread is a line in the plane, and the ray is its origin.
    vec3 aside = normalize(abs(rd.y) < 0.7 ? vec3(rd.z, 0.0, -rd.x) : vec3(0.0, -rd.z, rd.y));
    mat3 toRay = transpose(mat3(aside, cross(rd, aside), rd));
    for (int i = 0; i < SP_WEBS; i++) {
        float id = m + float(i);
        float span = gR[i] * (sqrt(1.0 + deep * deep) + 0.34) + 20.0 * hall;
        if (near2 > span * span) break;
        float arrive = smoothstep(0.0, 1.0, float(SP_WEBS) - float(i) - 1.0 + f);
        // And the one that is going by us thins out.
        float gone = i == 0 ? smoothstep(0.0, 0.8, f) * (1.0 - hall) : 0.0;
        arrive *= 1.0 - 0.7 * gone;
        // The multiplier: rests on whole numbers, and glides from one to the next.
        float x = 0.5 * bars + 1.37 * mod(id, 8.0) + 1.1;
        float k = 2.0 + 2.0 * k2 * (pingpong(floor(x) + smoothstep(0.15, 0.95, fract(x)), 2.0) - 1.0) + 0.30 * min(climb, 5.0) + 3.0 * (k4 - 0.5) + 3.0 * pow(max(k4 - 0.5, 0.0), 2.0);
        // In the hall by turns a plain hyperboloid, wrung to a waist, and a web across the way.
        k = mix(k, 1.0 + mod(id, 2.0) + 6.0 * (k4 - 0.5) * max(k4, 0.35), hall);
        k = mix(k, -k, uFormula);
        float twist = 0.5 * pulse * snare + 0.12 * mt + (1.9 + 1.6 * (k2 - 0.5)) * hall;
        float th = -0.5 * SP_TAU;
        vec2 ca = vec2(cos(th), sin(th)), cb = vec2(cos(k * th + twist), sin(k * th + twist));
        vec2 da = vec2(cos(dT), sin(dT)), db = vec2(cos(k * dT), sin(k * dT));
        vec3 c0 = gC[i] - ro, c1 = gC[i + 1] - ro;
        mat3 A = mat3(toRay * c0, toRay * gU[i], toRay * gV[i]), B = mat3(toRay * c1, toRay * gU[i + 1], toRay * gV[i + 1]);
        float wide = 0.1 * max(gR[i], gR[i + 1]) * max(1.0, pulse);
        vec3 last = vec3(0.0), lastP = vec3(0.0);
        float hue0 = tone + 0.09 * id;
        for (int n = 0; n <= SP_THREADS; n++) {
            vec3 P = A[0] + A[1] * ca.x + A[2] * ca.y;
            vec3 E = B[0] + B[1] * cb.x + B[2] * cb.y - P;
            float nn = dot(E.xy, E.xy) + 1.0e-9;
            float sd = (E.x * P.y - E.y * P.x) * inversesqrt(nn), u = -dot(P.xy, E.xy) / nn, t = P.z + u * E.z;
            float fn = float(n);
            if (abs(sd) < wide + 2.0 * px * t && u > -0.02 && u < 1.02 && t > 0.25) {
                float R = mix(gR[i], gR[i + 1], u);
                float eye = smoothstep(0.25, 1.2, t);
                float note = sndChroma(mod(fn * 7.0, 12.0));
                float swing = note * note * note * awake * pulse * 0.045 * R * 4.0 * u * (1.0 - u);
                float r0 = girth * R * mix(0.4, 1.0, eye), r1 = max(r0, 0.6 * px * t);
                float d = abs(sd);
                float body = smoothstep(r1 + 0.6 * px * t, r1 - 0.6 * px * t, d) * r0 / r1;
                // A plucked string is everywhere at once between two edges.
                float blur = swing > r1 ? smoothstep(swing + r1, swing - r1, d) * min(1.4 * r1 / sqrt(max(swing * swing - d * d, r1 * r1)), 1.0) : 0.0;
                float a = mix(body, blur, smoothstep(r1, 2.5 * r1, swing));
                if (a > 0.004) {
                    float ring = ringOn * exp(-7.0 * pow(log(R / 1.2) - ringAt, 2.0));
                    float edge = clamp(d / r1, 0.0, 1.0);
                    vec3 own = ink(hue0 + (0.10 + 0.24 * uEscapeColor) * fn / float(SP_THREADS));
                    float bead = pow(0.5 + 0.5 * cos(SP_TAU * (2.0 * u - 0.25 * mt + 0.31 * fn)), 24.0);
                    vec3 c3 = own * (0.35 + 0.65 * (1.0 - edge * edge)) + mix(own, vec3(1.0), 0.5) * pow(1.0 - edge, 3.0) * 0.25;
                    c3 *= 0.95 + 0.9 * note * note * awake + 1.2 * ring;
                    c3 += mix(own, vec3(1.0), 0.3) * bead * (0.25 + 1.3 * hats);
                    float al = min(a, 0.96) * arrive * eye * (t > tRim ? 0.04 : 1.0) * mix(1.0, smoothstep(0.05, 0.75, u), gone);
                    float wt = al * exp(-thin * t);
                    acc += vec4(c3, 1.0) * wt;
                    clear *= 1.0 - al;
                }
            }
            if (n > 0 && sd * last.x < 0.0) {
                float at_ = last.x / (last.x - sd);
                float uu = mix(last.z, u, at_), tt = mix(last.y, t, at_);
                if (uu > 0.0 && uu < 1.0 && tt > 0.25 && abs(last.z - u) < 0.7) {
                    float R = mix(gR[i], gR[i + 1], uu), sep = abs(sd) + abs(last.x);
                    vec3 nor = normalize(cross(E, P - lastP + 1.0e-6));
                    float face = abs(nor.z);
                    float eye = smoothstep(0.25, 1.4, tt);
                    // Finer threads in the pane, and finer between those, while there is room for them.
                    float lines = 0.0, room = sep / (px * tt);
                    for (int g = 0; g < 2; g++) {
                        float M = g == 0 ? 3.0 : 9.0;
                        float s = abs(fract(at_ * M + 0.5) - 0.5) / M * room;
                        lines = max(lines, smoothstep(1.4, 0.4, s) * smoothstep(2.5, 6.0, room / M) * clamp(fine - float(g) * 0.8, 0.0, 1.0) * (g == 0 ? 1.0 : 0.75));
                    }
                    float film = 0.5 + 0.5 * cos(SP_TAU * (1.4 * face + 2.0 * uu + 0.10 * mt + 2.0 * (fn + at_) / float(SP_THREADS)));
                    film *= film;
                    float ring = ringOn * exp(-7.0 * pow(log(R / 1.2) - ringAt, 2.0));
                    vec3 own = ink(hue0 + 0.36 + 0.24 * film + 0.35 * hall * (uu - 0.5));
                    float graze = pow(1.0 - face, 3.0);
                    // Where neighbours cross they lean on the caustic: there the glass burns.
                    float burn = exp(-sep / (0.022 * R));
                    vec3 c3 = own * (0.03 + mix(0.62, 0.85, hall) * film + 0.5 * graze + 1.1 * ring) + ink(hue0 + 0.10) * lines * 0.9 + mix(ink(hue0 + 0.07), vec3(1.0, 0.8, 0.5), 0.15) * burn * 1.25;
                    float al = clamp(mix(0.20, 0.13, hall) + 0.25 * graze + 0.45 * lines + 0.7 * burn, 0.0, 0.92) * arrive * eye * (tt > tRim ? 0.04 : 1.0) * mix(1.0, smoothstep(0.05, 0.75, uu), gone);
                    float wt = al * exp(-thin * tt);
                    acc += vec4(c3, 1.0) * wt;
                    clear *= 1.0 - al;
                }
            }
            last = vec3(sd, t, u); lastP = P;
            ca = vec2(ca.x * da.x - ca.y * da.y, ca.x * da.y + ca.y * da.x);
            cb = vec2(cb.x * db.x - cb.y * db.y, cb.x * db.y + cb.y * db.x);
        }
    }
    // ---- the dark beyond: far wheels, strung in the same way and turning slowly ------------------
    // It is worked out only where the web lets it through.
    if (tRim > 900.0 && clear > 0.004) {
        vec3 sky;
        vec3 v = rd;
        v += 0.05 * (1.0 + 3.0 * neonFlow() + 3.0 * neonChaos()) * sin(2.6 * v.yzx + vec3(0.21 * mt, 1.0 - 0.17 * mt, 0.13 * mt));
        v = normalize(v);
        float open_ = 1.0 / max(1.0 - v.z, 0.15);
        vec2 g = v.xy * open_;
        float flow = 0.5 + 0.5 * sin(2.5 * v.x + 3.1 * v.y * v.z + 0.2 * mt);
        sky = ink(tone + 0.60 + 0.12 * flow) * (0.025 + 0.07 * flow * flow);
        for (int j = 0; j < 3; j++) {
            float fj = float(j), way_ = j == 1 ? -1.0 : 1.0;
            float size = 1.25 + 0.42 * fj;
            vec2 q = (g - 0.42 * vec2(cos(2.1 * fj + 0.11 * bars), sin(2.1 * fj + 0.11 * bars))) / size;
            q = rot(way_ * (0.05 * mt + 0.09 * bars) + fj) * q;
            float glide = 0.25 * bars + 1.3 * fj;
            float kk = 2.0 + fj + pingpong(floor(glide) + smoothstep(0.1, 0.9, fract(glide)), 2.0);
            // The chord from a to kk * a: which way it faces, and how far it is from the middle.
            float dA = SP_TAU / 72.0;
            vec2 face = vec2(cos(-0.25 * SP_TAU * (kk + 1.0)), sin(-0.25 * SP_TAU * (kk + 1.0))), dF = vec2(cos(0.5 * (kk + 1.0) * dA), sin(0.5 * (kk + 1.0) * dA));
            vec2 from = vec2(cos(-0.25 * SP_TAU * (kk - 1.0)), sin(-0.25 * SP_TAU * (kk - 1.0))), dO = vec2(cos(0.5 * (kk - 1.0) * dA), sin(0.5 * (kk - 1.0) * dA));
            float w = 0.75 * px * open_ / size, sum = 0.0, tick = 0.0, before = 0.0;
            float rad = length(q);
            // No thread outside the wheel.
            int strung = rad < 1.0 + w ? 72 : 0;
            for (int n = 0; n < strung; n++) {
                float d = dot(q, face) - from.x;
                sum += w * w / (w * w + d * d);
                // Between two threads there is glass here too: it is darker where it lies double.
                if (n > 0 && d * before < 0.0) tick += 1.0;
                before = d;
                face = vec2(face.x * dF.x - face.y * dF.y, face.x * dF.y + face.y * dF.x);
                from = vec2(from.x * dO.x - from.y * dO.y, from.x * dO.y + from.y * dO.x);
            }
            float inside = smoothstep(1.0 + w, 1.0 - w, rad);
            float rim = smoothstep(2.5 * w + 0.006, 0.0, abs(rad - 1.0));
            float ring = ringOn * exp(-10.0 * pow(rad - 0.55 - 0.42 * ringAt * -1.0, 2.0));
            vec3 own = ink(tone + 0.44 + 0.13 * fj);
            sky += own * inside * (min(sum, 3.0) * (0.30 + 0.55 * ring) + 0.006 * tick * tick) + own * rim * 0.35;
        }
        col = sky * (1.0 + 0.8 * uBackLayer);
    }

    vec3 web = acc.rgb / max(acc.a, 1.0e-12);
    // The threads throw their dark on what is behind them.
    col = mix(web, col * (1.0 - 0.9 * clamp(uShadow, 0.0, 1.0) * (1.0 - clear)), clear);

    // The hub: only its light comes out.
    float mid = length(cross(rd, normalize(-ro)));
    col += ink(tone + 0.02) * (0.55 * exp(-22.0 * mid) + 0.10 * exp(-4.0 * mid)) * (0.7 + 0.8 * kick * pulse);
    col += ink(tone + 0.08) * min(rimHalo, 1.0) * 0.12;

    float grey = dot(col, vec3(0.3, 0.5, 0.2));
    col = max(mix(vec3(grey), col, 1.15), 0.0);
    fragColor = vec4(neonFinish(col * neonGlow(), 1.25), 1.0);
}

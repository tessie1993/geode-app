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

// Opal Pearls: a chain whose every link is a chain, whose every link is a chain, whose every link is a string of pearls.
//
// Fractal family: Antoine's necklace, a dust of points so well linked that no loop can be drawn out of it.
//
// A ring hangs in the middle, and it is one link of a chain that goes round behind us and comes back; and it is itself
// a chain. Every ring lies in a tube of its own that no other enters, so a ray asks at each size only which of two
// rings is the nearer and goes into that one (peMap): four sizes of chain for the price of a short walk. Each ring
// begins as solid opal and wears away to the chain that was in it: how far that has gone is one number, and the build
// drives it. All the rings run round in themselves, each size its own way, like belts.
//
// ---- audio ------------------------------------------------------------------
//
//   bass       the links stretch and the pearls fatten
//   kick       a swelling runs both ways along the chain from the ring in the middle
//   snare      the links twist against their neighbours and swing back
//   mids       run the belts: rings slide through rings
//   notes      every twelfth link has the same note, and lights with it
//   hats       a point of light on every pearl
//   pitch      the height of the light
//   build      a size deeper to every bar: solid rings, chains, chains of chains, pearls
//   drop       we fly down inside the chain, through link after link, wound into a screw
//   section    other hues, another twist
//
// ---- the six knobs ----------------------------------------------------------
//
//   PULSE    Swell        how much bass, kick and snare move the chain
//   TEXTURE  Fineness     solid opal rings .. chains of chains of pearls
//   FLOW     Belts        rings at rest .. rings wound into a screw
//   TONE     Lustre       turns the hues, from black pearl to white
//   BUILD    Links        long slack thin links .. short fat ones packed tight
//   SPACE    Nearness     the whole chain from outside .. in among the pearls
//
// Complexity (Morph) wears the rings further down, Warp and Turbulence make the chain sway, Fractal adds the last size,
// Spawn fattens the pearls, Front layer the solid cores, Back layer the mail in the sky.
//
// Written from scratch from Antoine's construction of 1921; no code was taken from any published shader.

#define PE_TAU 6.2831853
#define PE_STEPS 96
#define PE_SIZES 4

vec3 gInk[12];
float gLinkA[PE_SIZES];   // a link's radius, against its ring's
float gCount[PE_SIZES];
float gRun[PE_SIZES];     // how far each size's belt has run
float gWorn[PE_SIZES];    // 0 solid .. 1 worn away to its chain
float gScrew;
float gJerk;
float gTube;
float gPearl;
float gRing;
float gRingK;
float gSway;
float gTime;
float gPix;
float gMail;
vec3 gEye;
// what peMap() met
float gLevel;
float gNote;      // the number of the great link, and of the next
float gNote2;
float gKind;      // 0 solid ring, 1 pearl
vec2 gAt;         // round the ring, round the tube
float gWide;      // how wide a pearl is here

mat2 peRot(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }

vec3 peInk(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    vec3 x = vec3(0.0, 4.0, 8.0) - fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x.x + k), 0.0), b = max(1.0 - abs(x.y + k), 0.0), c = max(1.0 - abs(x.z + k), 0.0);
    a.x += max(-x.z - 3.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}

/** Into link i of the ring round p: along it, across it in the link's own plane, and out of that plane; 1 is the link's radius. */
vec3 peLink(vec3 p, float r, float c, float i, int size) {
    float step_ = PE_TAU / gCount[size];
    float d = (c - i) * step_;
    vec3 q = vec3(r * sin(d), r * cos(d) - 1.0, p.z);
    float a = 1.5707963 * mod(i, 2.0) + 0.7853982 + (size == 0 ? gScrew : 0.6 * gScrew) * sin((i - gRun[size]) * step_ * (size == 0 ? 1.0 : 2.0)) + gJerk * (mod(i, 2.0) - 0.5);
    q.yz = peRot(a) * q.yz;
    return q / gLinkA[size];
}

float peMap(vec3 p, float t) {
    p += gSway * sin(p.yzx * 0.9 + vec3(0.0, 2.1, 4.2) + 0.5 * gTime);
    // The great ring lies flat round (-1, 0, 0) of its own radius, so that one of its links hangs in the middle.
    float k = 1.0 / gLinkA[0];
    float scale = k;
    p = vec3(p.x + k, p.z, p.y) / k;
    float d = 1e3;
    float other = 1e3;
    float wave = 0.0;
    for (int s = 0; s < PE_SIZES; s++) {
        float r = length(p.xy);
        float c = atan(p.y, p.x) / PE_TAU * gCount[s] + gRun[s];
        float i0 = floor(c + 0.5);
        float i1 = c > i0 ? i0 + 1.0 : i0 - 1.0;
        vec3 q0 = peLink(p, r, c, i0, s);
        vec3 q1 = peLink(p, r, c, i1, s);
        float a = gLinkA[s] * scale;
        float d0 = length(vec2(length(q0.xy) - 1.0, q0.z));
        float d1 = length(vec2(length(q1.xy) - 1.0, q1.z));
        float id = i0;
        if (d1 < d0) { float x = d0; d0 = d1; d1 = x; q0 = q1; id = i1; }
        if (s == 0) {
            gNote = mod(id, gCount[0]);
            float far = abs(c - gRun[0]) - gRing;
            wave = gRingK * exp(-1.6 * far * far);
        }
        if (s == 1) gNote2 = mod(id, gCount[1]);
        other = min(other, (d1 - gTube) * a);
        float core = (gTube * mix(1.0, 0.16, gWorn[s]) * (s == 0 ? 0.9 : 1.0) * (1.0 + 0.25 * wave)) * a;
        float solid = d0 * a - core;
        // Too small to see into, or not worn yet: the ring is the solid it began as.
        float small = gTube * a / (gPix * t);
        bool last = s == PE_SIZES - 1 || small < 5.0;
        if (gWorn[s] < 0.985 || last) {
            float th = atan(q0.y, q0.x);
            if (solid < d) {
                d = solid;
                gKind = 0.0;
                gLevel = float(s);
                gAt = vec2(th, atan(q0.z, length(q0.xy) - 1.0));
                gWide = core;
            }
        }
        if (last || gWorn[s] < 0.01) {
            if (gWorn[s] > 0.01 || last) {
                // The pearls, strung round the last ring.
                float th = atan(q0.y, q0.x) / PE_TAU * 14.0 + gRun[s] * 0.5;
                float j = (th - floor(th + 0.5)) * PE_TAU / 14.0;
                float rr = length(q0.xy);
                float b = length(vec3(rr * sin(j), rr * cos(j) - 1.0, q0.z)) - 0.21 * gPearl * (1.0 + 0.45 * wave) * gWorn[s];
                b *= a;
                if (b < d) { d = b; gKind = 1.0; gLevel = float(s) + 1.0; gWide = 0.21 * a; gAt = vec2(floor(th + 0.5), rr); }
            }
            break;
        }
        // Far from the tube: no need to go in.
        if (d0 * a - 1.35 * gTube * a > 0.12 * a) { d = min(d, d0 * a - 1.25 * gTube * a); break; }
        p = q0;
        scale = a;
    }
    // The ring next door is only a bound: it may slow the ray, never stop it.
    d = min(d, max(other, 2.0 * gPix * t + 0.002));
    return d * 0.92;
}

/** The sky: chain mail, ring through ring at two sizes, over marbled dark, all in one tide. */
vec3 peSky(vec3 d, float rough) {
    vec3 w = d * 1.8;
    for (int i = 0; i < 3; i++) w += (0.45 + 1.2 * gSway) * sin(w.yzx * (1.5 + 0.4 * float(i)) + vec3(0.0, 1.9, 4.0) + (i == 1 ? -0.13 : 0.17) * gTime);
    float v = 1.1 * w.x + 0.8 * w.y - 0.7 * w.z;
    float e = mix(fract(v), 0.5 + 0.5 * sin(PE_TAU * v), rough);
    float n = floor(v);
    float px = max(clamp(fwidth(v) * 1.2, 0.02, 0.5), rough);
    vec3 c = peInk(0.55 + 0.05 * n) * (0.03 + 0.28 * e * e);
    float comb = abs(fract(5.0 * v + w.z) - 0.5) * 2.0;
    c *= mix(0.55 + 0.75 * smoothstep(0.2, 0.9, comb), 1.0, max(rough, smoothstep(0.03, 0.10, px)));
    c += peInk(0.12 + 0.05 * n) * 0.45 * smoothstep(1.0 - 2.0 * px - 0.04, 1.0 - 0.3 * px, e) * smoothstep(0.5, 0.2, px);
    if (rough > 0.5) return c + vec3(0.9, 0.95, 1.0) * 0.5 * smoothstep(0.55, 0.95, sin(2.2 * w.x + 1.3 * w.y)) * smoothstep(-0.2, 0.5, d.y);
    vec2 q = 2.2 * gMail * (abs(d.y) < 0.75 ? vec2(atan(d.x, d.z) * 1.9098593, 1.9 * d.y / sqrt(1.0 - d.y * d.y)) : vec2(0.0));
    q += 0.10 * (w.xy - 1.8 * d.xy);
    float fade = smoothstep(0.72, 0.45, abs(d.y));
    float wide = clamp(1.1 * gPix * 6.0 * gMail, 0.0, 0.3);
    for (int i = 0; i < 2; i++) {
        vec2 a = fract(q) - 0.5;
        vec2 b = fract(q + 0.5) - 0.5;
        float ra = abs(length(a) - 0.42) - 0.045;
        float rb = abs(length(b) - 0.42) - 0.045;
        // Over here, under there.
        float weave = step(0.0, a.x * a.y);
        float over = mix(ra, rb, weave), under = mix(rb, ra, weave);
        float on = smoothstep(wide, -wide, over), low = smoothstep(wide, -wide, under) * (1.0 - smoothstep(wide + 0.05, wide, over));
        float gain = (i == 0 ? 0.34 : 0.20) * fade;
        c = mix(c, peInk(0.30 + 0.06 * n + 0.25 * float(i)) * (1.0 - 14.0 * abs(over)), on * gain);
        c = mix(c, peInk(0.42 + 0.06 * n + 0.25 * float(i)) * 0.7, low * gain);
        q *= 3.0;
        wide *= 3.0;
    }
    return c;
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    float live = 1.0 - neonQuiet();
    float kick = min(neonKick(), 1.0) * live;
    float snare = min(sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)), 1.0) * live;
    float hat = min(neonSparkle(), 1.0) * live;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2);
    vec3 clock = uSoundTimeSped;
    float into = smoothstep(0.0, 0.9, clamp(SND_BAR_PHASE, 0.0, 1.0));
    float barsIn = mod(SND_BAR_COUNT, 600.0) + into;
    float climb = SND_CLIMB;
    float tight = 1.0 - exp(-0.4 * climb);
    float drop = SND_IN_DROP;
    float sect = SND_SECTION_GLIDE;
    gTime = clock.x + 0.6 * clock.y;

    float tone = 0.62 * (k3 - 0.5) + 0.05 + 0.16 * sect + 0.05 * climb + 0.006 * clock.y + 0.08 * SND_CHORD_HUE;
    for (int i = 0; i < 12; i++) {
        float x = float(i) / 12.0;
        float t = tone + 0.17 * sin(PE_TAU * x) + 0.45 * smoothstep(0.30, 0.45, x) * smoothstep(0.82, 0.66, x);
        vec3 c = 0.5 + 0.5 * cos(PE_TAU * (vec3(0.0, 0.33, 0.63) + t));
        gInk[i] = neonPal(mix(c, c * c * 1.35, 0.65), t);
    }

    float pulse = 2.0 * k0;
    float slack = mix(0.78, 0.665, k4) + 0.03 * pulse * (bass - 0.4);
    gCount[0] = 12.0; gCount[1] = 20.0; gCount[2] = 20.0; gCount[3] = 20.0;
    for (int s = 0; s < PE_SIZES; s++) gLinkA[s] = slack * PE_TAU / gCount[s];
    gTube = mix(0.235, 0.295, k4);
    gPearl = 1.0 + 0.30 * clamp(uSpawn, 0.0, 1.0) + 0.16 * pulse * (bass - 0.4);
    // How far down it is worn: from solid rings to chains to chains of chains, up and down with the bars, on with the build.
    float worn = 0.75 + 2.6 * (k1 - 0.5) + 0.55 * sin(PE_TAU * 86.0 / 600.0 * barsIn + 0.6) * (1.0 - tight) + 1.35 * tight + 0.8 * neonForm() + 0.6 * clamp(uFractal, 0.0, 1.0);
    worn = mix(worn, 2.25 + 1.4 * (k1 - 0.5), drop);
    for (int s = 0; s < PE_SIZES; s++) gWorn[s] = s == 0 ? smoothstep(0.0, 1.0, clamp(worn + 1.0, 0.0, 1.0)) : smoothstep(0.0, 1.0, clamp(worn - float(s - 1), 0.0, 1.0)) * (1.0 - 0.35 * uFrontLayer);
    float belt = 0.30 * clock.y + 0.12 * clock.x;
    gRun[0] = 0.0;
    gRun[1] = 1.1 * belt;
    gRun[2] = -1.7 * belt;
    gRun[3] = 2.3 * belt;
    gScrew = 1.6 * (k2 - 0.5)  + 0.35 * sin(PE_TAU * 48.0 / 600.0 * barsIn + 1.4 * sect) + 0.75 * drop;
    gJerk = 0.30 * pulse * snare;
    gRing = 5.5 * (1.0 - kick);
    gRingK = pulse * smoothstep(0.02, 0.3, kick);
    gSway = 0.02 + 0.10 * neonFlow() + 0.08 * neonChaos() + 0.05 * k2;
    gMail = 1.0 - 0.4 * uBackLayer;

    // The eye: round the middle ring, and in the drop along the chain, between the planes its links lie in.
    float narrow = clamp(uSceneView.x, 0.42, 1.0);
    float far = mix(3.3, 1.75, k5) * mix(1.35, 1.0, smoothstep(0.42, 1.0, narrow)) * (1.0 + 0.16 * sin(0.47 * clock.x + 0.4)) * (1.0 - 0.36 * tight) * (1.0 - 0.25 * uCamDolly);
    float way = 0.40 * clock.x + 1.2 * sect + 0.3 * clamp(uCamPos.x, -1.5, 1.5);
    float lift = 0.65 * sin(0.33 * clock.x + 0.7);
    vec3 out_ = far * vec3(sin(way) * cos(lift), sin(lift), cos(way) * cos(lift));
    float R = 1.0 / gLinkA[0];
    float go = 0.16 * clock.x + 0.10 * clock.y;
    vec3 on[2];
    for (int i = 0; i < 2; i++) {
        float a = go + (i == 0 ? 0.0 : 0.42);
        float turn = 0.7853982 + 0.7853982 + gScrew * sin(a);
        vec2 off = mix(0.52, 0.40, k5) * vec2(cos(turn), -sin(turn)) * (i == 0 ? 1.0 : 0.35);
        on[i] = vec3((R + off.x) * cos(a) - R, off.y, (R + off.x) * sin(a));
    }
    float in_ = smoothstep(0.0, 1.0, drop);
    vec3 ro = mix(out_, on[0], in_);
    vec3 ta = mix(vec3(0.12 * sin(0.5 * clock.y), 0.12 * cos(0.4 * clock.y), 0.0), on[1], in_);
    vec3 fw = normalize(ta - ro);
    vec3 rt = normalize(cross(vec3(0.3 * sin(0.21 * clock.x), 1.0, 0.0), fw));
    vec3 up = cross(fw, rt);
    float focal = uCamFocal * mix(1.0, 0.55, drop);
    // In the drop the way ahead closes into a rose of six mirrors, by as much as the drop is on.
    float round_ = atan(uv.y, uv.x + 1e-5) + 0.12 * gTime;
    float sector = PE_TAU / 6.0;
    float folded = abs(mod(round_, sector) - 0.5 * sector) + 0.35;
    vec2 rose = length(uv) * vec2(cos(folded), sin(folded));
    uv = mix(uv, rose, smoothstep(0.25, 1.0, drop));
    vec3 rd = normalize(mat3(rt, up, fw) * (uCamBasis * vec3(uv, focal)));
    float px = 1.3 / (uResolution.y * max(focal, 0.2));
    gPix = px;
    gEye = ro;
    float high = mix(0.5, clamp(SND_PITCH_HEIGHT, 0.0, 1.0), clamp(SND_PITCH_CONFIDENCE, 0.0, 1.0));
    vec3 key = normalize(0.7 * rt + (0.3 + 1.0 * high) * up - 0.5 * fw);

    float t = 0.06;
    bool hit = false;
    int tap = 0;
    int used = 0;
    vec3 n = vec3(0.0);
    float level = 0.0, note = 0.0, note2 = 0.0, kind = 0.0, wide = 1.0, halo = 0.0;
    vec2 at = vec2(0.0);
    int most = int(clamp(uSteps * 0.92, 40.0, float(PE_STEPS)));
    for (int i = min(int(uLife), 0); i < PE_STEPS + 4; i++) {
        vec3 o = vec3(0.0);
        if (hit) o = 0.5773 * (2.0 * vec3(float(((tap + 3) >> 1) & 1), float((tap >> 1) & 1), float(tap & 1)) - 1.0);
        float d = peMap(ro + rd * t + o * max(0.7 * px * t, 0.0005), t);
        if (hit) {
            n += o * d;
            if (++tap == 4) break;
            continue;
        }
        used = i;
        if (d < px * t) { hit = true; level = gLevel; note = gNote; note2 = gNote2; kind = gKind; at = gAt; wide = gWide; continue; }
        halo += 0.010 / (1.0 + 3000.0 * d * d);
        if (i >= most || t > 14.0) break;
        t += d;
    }
    vec3 look = rd;
    if (hit) {
        n = normalize(n + 1e-6);
        look = reflect(rd, n);
    }
    vec3 col = peSky(look, hit ? 1.0 : 0.0);
    if (hit) {
        vec3 p = ro + rd * t;
        float c1 = clamp(-dot(n, rd), 0.0, 1.0);
        float rim = 1.0 - c1;
        float lit = max(dot(n, key), 0.0);
        float ao = clamp(1.35 - float(used) / 52.0, 0.14, 1.0);
        float lamp = sndChroma(mod(note * 5.0 + note2, 12.0)) * live;
        lamp *= lamp;
        float seen = smoothstep(1.0, 4.0, wide / (px * t));
        // The great links go round the wheel in three hues, and every size inside them moves on from there.
        vec3 own = peInk(0.05 + 0.33 * mod(note, 3.0) * 0.55 + 0.14 * level + 0.02 * mod(note2, 4.0));
        vec3 film = peInk(0.40 + 0.5 * rim + 0.33 * mod(note, 3.0) + 0.14 * level);
        vec3 c;
        if (kind > 0.5) {
            vec3 pearl = mix(own, mix(vec3(0.16, 0.13, 0.20), vec3(1.0, 0.96, 0.92), k3), 0.30);
            c = pearl * (0.06 + 0.80 * lit + 0.14 * (0.5 + 0.5 * n.y));
            c += film * (0.45 * rim * rim + 0.10) + col * (0.18 + 0.7 * rim * rim * rim);
            c += vec3(1.0, 0.97, 0.92) * pow(max(dot(look, key), 0.0), 26.0) * (0.7 + 1.6 * hat);
        } else {
            c = own * (0.05 + 0.62 * lit + 0.12 * (0.5 + 0.5 * n.y)) + col * (0.22 + 0.9 * pow(rim, 4.0));
            c += film * 0.40 * rim * rim;
            // On the solid rings the chain that is in them shows first as a drawing.
            float a = at.x / PE_TAU * 20.0;
            float b = at.y / PE_TAU;
            float s1 = abs(fract(a + 0.5 * sin(PE_TAU * b)) - 0.5);
            float s2 = abs(fract(a + 0.5 - 0.5 * sin(PE_TAU * b)) - 0.5);
            float fine = 24.0 * px * t / max(wide * 4.0, 1e-4) * 0.16 + 0.05;
            float line_ = smoothstep(fine, fine * 0.3, min(s1, s2)) * smoothstep(0.35, 0.10, fine);
            c = mix(c, peInk(0.55 + 0.33 * mod(note, 3.0) + 0.14 * level) * (0.35 + 0.7 * lit + 0.8 * hat), line_ * 0.85);
            c += vec3(1.0, 0.95, 0.88) * pow(max(dot(look, key), 0.0), 40.0) * 0.8;
        }
        c += own * lamp * (0.30 + 0.5 * rim);
        float a0 = abs(atan(p.z, p.x + R)) / PE_TAU * 12.0 - gRing;
        c += film * gRingK * exp(-1.6 * a0 * a0) * 0.55;
        c *= ao * mix(0.65, 1.0, seen);
        float mist = 1.0 - exp(-0.018 * t * t * (1.0 + 1.2 * drop));
        col = mix(c, peInk(0.58) * 0.10, clamp(mist, 0.0, 0.9));
    }
    col += peInk(0.12) * halo * 0.35;
    col *= 1.0 - 0.18 * smoothstep(0.7, 2.0, length(uv));
    col /= 1.0 + 0.40 * max(col.r, max(col.g, col.b));
    fragColor = vec4(neonFinish(col, 1.5 * neonGlow()), 1.0);
}

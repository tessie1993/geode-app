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

// Blacklight Bloom: blossom inside blossom, in fluorescent ink under a black lamp.
//
// Fractal family: the Gumowski-Mira map, the old sum by which a point that hops about a plane draws feathered wings, stars and
// fans, and by one constant changes from one flower into another. Here nobody plots the point: every place of a petal asks
// where it would go itself, and takes the mean of its way there. Places on one ring of the flower have one mean, so the mean is
// a landscape with all the petals, and the islands round the petals, in it (blossom()). Five such flowers stand in one another,
// each a little ahead of the next in its constant, and they grow outward without end.
//
// Music: the bass opens the cups; the kick is the flash of the lamp, a ring that runs outward and leaves the ink glowing behind
// it; the snare flutters the feathers; the mids wind the flowers; hats prick the edges; each flower is a note; the build
// moves the constant on a stage a bar. On the drop the flowers turn into windows: even petals, round and round, are cut out
// of sheets that stand one behind another, each opening on the next blossom, and we fall through them.
//
// Morph moves the constant, Warp winds the petals, Turbulence crumples the sheets, Spawn makes the petals wider, Fractal draws
// more rings on them, Front layer is the height of the cups, Back layer the light behind.
// The knobs: 0 PULSE how strongly the lamp and the drums act; 1 TEXTURE the inked rings; 2 FLOW how fast they grow and turn;
// 3 TONE the inks; 4 BUILD which flowers; 5 SPACE from a flat print to deep cups.
//
// Cost: no march: five curved sheets met exactly, and three neighbouring ways of 36 hops on each. Own code.

#define BB_TAU 6.2831853
#define BB_INKS 12
#define BB_SHEETS 5
#define BB_HOPS 40

vec3 gInk[BB_INKS + 1];
int gHops;

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0), c = max(1.0 - abs(x - 8.0 - k), 0.0);
    a.x += max(x - 11.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}

/** The means along the ways of three neighbouring places: how far out they run, and a second one that marks the islands. */
void blossom(vec3 x, vec3 y, float mu, out vec3 far, out vec3 isle) {
    float k = 2.0 * (1.0 - mu), all = 0.0;
    vec3 xx = x * x, f = mu * x + k * xx / (1.0 + xx);
    far = vec3(0.0);
    isle = vec3(0.0);
    for (int i = 0; i < BB_HOPS; i++) {
        if (i >= gHops) break;
        float t = (float(i) + 0.5) / float(gHops), w = t * (1.0 - t);
        w *= w;
        far += w * log(1.0 + xx + y * y);
        isle += w * cos(0.9 * x);
        all += w;
        vec3 x1 = y + f;
        xx = x1 * x1;
        f = mu * x1 + k * xx / (1.0 + xx);
        y = f - x;
        x = x1;
    }
    far /= all;
    isle /= all;
}

mat2 turn(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }

void main() {
    vec2 uv = growBirths2(view());
    float awake = 1.0 - neonQuiet();
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    float pulse = 2.0 * k0;
    float kick = clamp(neonKick(), 0.0, 1.0) * awake;
    float snare = clamp(sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)), 0.0, 1.0) * awake;
    float bass = clamp(sndLevel(SND_BASS_ATT) - 0.4, -0.3, 0.9) * awake;
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.3) * awake;
    float hats = clamp(neonSparkle() + 0.3 * sndLevel(SND_TREBLE_ATT) - 0.15, 0.0, 1.0) * awake;

    float into = clamp(SND_BAR_PHASE, 0.0, 1.0);
    into = mix(into, smoothstep(0.0, 1.0, into), 0.4);
    float bars = SND_BAR_COUNT + into;
    float climb = SND_CLIMB, sect = SND_SECTION_GLIDE;
    float drop = smoothstep(0.0, 0.8, SND_IN_DROP);
    vec3 clock = uSoundTimeSped * (0.4 + 1.2 * k2);

    vec3 own[BB_INKS] = vec3[BB_INKS](
        vec3(0.10, 1.00, 0.30), vec3(0.62, 1.00, 0.05), vec3(1.00, 0.86, 0.02), vec3(1.00, 0.42, 0.03),
        vec3(1.00, 0.10, 0.22), vec3(1.00, 0.04, 0.58), vec3(0.88, 0.05, 0.98), vec3(0.46, 0.10, 1.00),
        vec3(0.12, 0.22, 1.00), vec3(0.02, 0.56, 1.00), vec3(0.00, 0.88, 0.94), vec3(0.00, 1.00, 0.62));
    float tone = 0.9 * (k3 - 0.5) + 0.075 * bars + 0.05 * climb + 0.12 * sect + 0.08 * SND_CHORD_HUE + 0.35 * drop;
    for (int i = 0; i < BB_INKS; i++) {
        float t = float(i) / float(BB_INKS) + tone, x = fract(t) * float(BB_INKS);
        int j = int(x);
        gInk[i] = neonPal(mix(own[j % BB_INKS], own[(j + 1) % BB_INKS], x - float(j)), t);
    }
    gInk[BB_INKS] = gInk[0];
    vec3 dusk = vec3(0.10, 0.015, 0.26);               // what the black lamp leaves on plain paper

    // The eye looks down into the flowers, from one side and another; on the drop straight in.
    float narrow = clamp(uSceneView.x, 0.42, 1.0);
    float focal = uCamFocal * mix(0.80, 1.0, smoothstep(0.42, 1.0, narrow)) * (1.0 + 0.12 * uCamDolly);
    float az = 0.9 * bars * 0.5 + 0.6, lean = mix(0.66 + 0.36 * sin(1.15 * bars + 0.8), 0.20 + 0.10 * sin(1.1 * bars), drop);
    vec3 from = vec3(sin(lean) * cos(az), sin(lean) * sin(az), cos(lean));
    float dist = mix(2.55 - 0.09 * climb + 0.45 * sin(1.3 * bars + 1.0), 2.5, drop);
    vec3 ro = from * dist;
    // It does not always look at the middle.
    vec3 fw = normalize(-ro + (1.0 - 0.7 * drop) * vec3(0.38 * sin(0.83 * bars + 2.0), 0.38 * cos(0.97 * bars), 0.0));
    float roll = 0.35 * sin(0.31 * bars) + az;
    vec3 rt = normalize(cross(fw, vec3(cos(roll), sin(roll), 0.0)));
    vec3 rd = normalize(mat3(rt, cross(rt, fw), fw) * (uCamBasis * vec3(uv, focal)));
    float px = 2.0 / (uResolution.y * focal);

    float grow = 0.34 * bars * (0.4 + 1.2 * k2) + 0.05 * clock.x;
    float part = fract(grow), whole = floor(grow);
    float cup = (0.55 + 0.32 * bass * pulse + 0.05 * climb) * (0.15 + 1.7 * k5) * (1.0 + 0.6 * uFrontLayer);
    cup = mix(cup, 0.10 + 0.25 * bass * pulse, drop);
    float ringAt = 2.4 * (1.0 - sqrt(kick)), ringOn = smoothstep(0.0, 0.12, kick) * pulse;
    const float STEP = 1.72;

    vec3 col = vec3(0.0);
    float see = 1.0;
    vec3 lamp = normalize(vec3(cos(0.9 * bars), sin(0.9 * bars), 0.62));
    for (int n = 0; n <= BB_SHEETS; n++) {
        if (see < 0.03) break;
        // Front to back: in the flower the small ones stand foremost, in the well of windows the great ones.
        bool back = n == BB_SHEETS;
        int j = drop < 0.5 ? n : BB_SHEETS - 1 - n;
        float v = back ? float(BB_SHEETS) + 0.6 : float(j) + part;
        float id = back ? 40.0 : float(j) - whole;
        float size = 0.15 * pow(STEP, v);
        float there = back ? 1.0 : smoothstep(0.0, 0.5, v) * smoothstep(float(BB_SHEETS), float(BB_SHEETS) - 0.7, v);
        // Heights in the flower; distances in the well.
        float deep = mix(0.10 * (float(BB_SHEETS) - v) * (0.3 + 1.4 * k5) - 0.1, dist * (1.0 - pow(STEP, 0.55 * (3.6 - v))), drop);
        if (back) deep = mix(-0.55, -5.0, drop);
        float away = dist - deep;
        size *= mix(1.0, pow(max(away / dist, 0.01), 1.7 - 1.4 * k5), drop);
        if (back) size = mix(size, 1.7 + 0.5 * bass * pulse, drop);
        float bow = back ? 0.05 : cup / size;
        vec2 off = drop * 0.16 * (away - dist) * vec2(sin(0.8 * bars), cos(0.63 * bars));
        vec3 o = ro - vec3(off, deep);
        float A = bow * dot(rd.xy, rd.xy), B = 2.0 * bow * dot(o.xy, rd.xy) - rd.z, C = bow * dot(o.xy, o.xy) - o.z;
        float D = B * B - 4.0 * A * C;
        if (D < 0.0) continue;
        float t = 2.0 * C / (-B - sqrt(D));
        if (t < 0.05) continue;
        vec2 q = o.xy + rd.xy * t;
        float r = length(q);
        vec3 nrm = normalize(vec3(-2.0 * bow * q, 1.0));

        // The place on this flower, in the measure of the map; wound a little the farther out, and later there than within.
        float spin = 2.4 * id + 0.22 * bars + 0.25 * sin(0.5 * clock.y - 0.4 * v) + (0.35 * neonFlow() + 0.07 * mids * pulse) * log(1.0 + r / size * 4.0);
        // Fewer hops for the ground: its curves stay wide and round.
        gHops = int(clamp(uSteps * (back ? 0.12 : 0.28), back ? 9.0 : 18.0, back ? 14.0 : float(BB_HOPS)));
        vec2 w = turn(spin) * q * (13.0 / size);
        // The windows of the drop have even petals: one petal of the flower, laid round and round.
        float many_ = back ? 12.0 : 7.0 + mod(id + 60.0, 3.0) * 2.0, round_ = atan(q.y, q.x) + spin * 0.4;
        float leaf = abs(fract(round_ * many_ / BB_TAU) - 0.5) * 2.0;                       // 0 along a petal's middle
        float bent = 0.35 + leaf * 0.5 * BB_TAU / many_ * 1.6;
        w = mix(w, r * (13.0 / size) * vec2(cos(bent), sin(bent)), drop);
        w += neonChaos() * 1.2 * sin(0.45 * w.yx + 2.0 * id + 0.6 * clock.y);
        float e = 13.0 / size * px * t * 1.1 / max(abs(dot(nrm, rd)), 0.25);
        // Its constant: a slow swing through all the flowers, each a little ahead of the one round it.
        float m = 0.31 * bars + 0.55 * id + 1.7 * sect + 3.0 * (k4 - 0.5);
        float mu = -0.13 + 0.41 * sin(m) + 0.14 * sin(2.3 * m + 1.0) - 0.25 * neonForm() * (0.4 + 0.6 * cos(m)) + 0.006 * snare * pulse * sin(3.0 * id);
        mu = mix(mu, back ? 0.36 + 0.10 * sin(0.7 * bars) : -0.26 + 0.30 * sin(m), drop);
        vec3 far, isle;
        blossom(w.x + vec3(0.0, e, 0.0), w.y + vec3(0.0, 0.0, e), mu, far, isle);

        vec2 g = (far.yz - far.x) / e;
        float rough = abs(far.y - far.x) + abs(far.z - far.x);       // where neighbours part ways there is no ring to draw
        float calm = 1.0 / (1.0 + 90.0 * rough * rough);
        float h = (far.x + far.y + far.z) / 3.0, s = (isle.x + isle.y + isle.z) / 3.0;
        s = mix(0.0, s, calm);
        float cutAt = 4.75 + 0.5 * uSpawn + 0.06 * climb;
        float edge = cutAt - h, wide = 0.5 * rough + 0.03;
        // On the drop a petal's own outline, feathered by the map.
        float open_ = 1.02 + 0.04 * snare * pulse + 0.10 * bass * pulse - 0.42 * pow(leaf, 1.7) + 0.05 * uSpawn;
        edge = mix(edge, 2.6 * (open_ - r / size) - 0.45 * (h - 3.6) * calm, drop);
        float petal = smoothstep(-wide, wide, edge);
        float solid = back ? 1.0 : mix(petal, 1.0 - petal, drop) * there;
        if (solid < 0.004) continue;

        h = mix(3.8, h, sqrt(calm));
        // The relief of it, in the light of the lamp.
        vec3 bump = normalize(nrm - vec3(g * turn(spin), 0.0) * 1.9 * calm);
        float lit = mix(0.45, max(dot(bump, lamp), 0.0), 0.3 + 0.7 * calm), facing = min(abs(dot(bump, rd)), 1.0);
        float glance = pow(max(dot(reflect(rd, bump), lamp), 0.0), 18.0);
        // Inked rings: lines of equal mean, and finer ones between.
        float lines = mix(3.5, 1.7, drop) * exp2(3.0 * (k1 - 0.5) + 0.8 * uFractal), many = mix(9.0, 6.0, drop) * exp2(2.4 * (k1 - 0.5)), x1 = h * lines, w1 = rough * lines;
        float ring1 = smoothstep(0.16 + w1, 0.02, abs(fract(x1) - 0.5)) * smoothstep(0.55, 0.12, w1);
        float x2 = s * many, w2 = (abs(isle.y - isle.x) + abs(isle.z - isle.x)) * many;
        float ring2 = smoothstep(0.14 + w2, 0.02, abs(fract(x2) - 0.5)) * smoothstep(0.55, 0.12, w2);
        // Hair lines between those, where we are near enough to see them.
        float x3 = x1 * 4.0 + 0.6 * x2, w3 = 4.0 * w1 + 0.6 * w2;
        float ring3 = smoothstep(0.20 + w3, 0.04, abs(fract(x3) - 0.5)) * smoothstep(0.45, 0.08, w3) * min(k1 * 2.0, 1.4);
        float note = sndChroma(mod(5.0 * id + 60.0, 12.0));
        note *= note * awake;
        float hue = mix(0.09, 0.13, drop) * id + 0.14 * s + 0.04 * h;
        // The flash runs outward over everything, and behind it the ink glows on.
        float glow = ringOn * (exp(-16.0 * (r - ringAt) * (r - ringAt)) + 0.45 * smoothstep(0.1, -0.6, r - ringAt));
        float rim = back ? drop * exp(-abs(edge) * 6.0) : exp(-abs(edge) * mix(16.0, 9.0, drop)) * smoothstep(-0.02, 0.06, mix(edge, -edge, drop));

        vec3 paint = mix(ink(hue), ink(hue + 0.09), 0.5 + 0.5 * sin(5.0 * h));
        vec3 c = dusk * (0.10 + 0.55 * lit) + paint * paint * (0.02 + 0.75 * lit * lit) * (0.35 + 0.65 * calm);
        c += paint * ring1 * (0.22 + 0.45 * lit + 0.8 * glow + 0.7 * note);
        c += ink(hue + 0.13) * ring3 * (0.07 + 0.22 * lit + 0.35 * glow + 0.25 * hats * pulse);
        c += ink(hue + 0.42) * ring2 * (0.18 + 0.30 * lit + 0.6 * glow);
        c += mix(ink(hue + 0.48), vec3(1.0), 0.15) * rim * (0.75 + 0.6 * note + 0.9 * glow + 0.7 * hats * pulse);
        c += (0.5 * paint + 0.5 * vec3(0.55, 0.25, 1.0)) * glance * 0.8 * calm;
        c += paint * 0.18 * pow(1.0 - facing, 3.0);
        if (back) c *= (0.45 + 0.35 * uBackLayer) * (1.0 - 0.3 * drop);
        if (back) c += (ink(0.60) * exp(-1.5 * r * r) + ink(0.72) * 0.4 * exp(-0.30 * r * r)) * drop * (0.12 + 1.2 * max(ring1, petal * 0.45) * (0.4 + lit)) * (0.85 + 0.8 * bass * pulse + 0.5 * mids);
        // In the well the light comes up from the bottom: it lies along the cut edges, and the sheets near us are dim.
        if (!back) c *= mix(1.0, (0.16 + 1.1 * exp(-0.85 * max(-edge, 0.0))) * (0.45 + 0.85 * smoothstep(0.2 * dist, 2.2 * dist, away)), drop);
        col += see * solid * c;
        see *= 1.0 - 0.97 * solid;
    }
    col *= mix(1.0, neonGlow(), 0.7);
    float grey = dot(col, vec3(0.3, 0.5, 0.2));
    col = max(mix(vec3(grey), col, 1.25), 0.0);
    col = col / (1.0 + 0.30 * max(col.r, max(col.g, col.b)));
    fragColor = vec4(neonFinish(col, 1.5), 1.0);
}

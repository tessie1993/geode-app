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
//#include lib_bulb

// Bulb Contour: the field round a dark body, built as shells within shells of open tiles.
//
// Fractal family: a quadratic Julia set of the triplex numbers (the Mandelbulb's arithmetic, second power) and the field
// that hangs round it, as if the body were charged. The field has levels, and it has angles: Douady and Hubbard's
// external rays. Colour one cell of level and angle, leave the next one open, and you have the binary decomposition, a
// checker that splits in two and in two again the nearer it comes to the body. Here each level is a shell of its own,
// made of the coloured cells only: through the open ones we see the next shell, cut twice as fine, and behind the last
// the body itself, dark and with bright seams. Between the shells run the field lines, that fork at every level. We
// stand between the shells, so the outermost ones are the sky. In the drop the whole of space is turned over, as a ball
// is turned over in four dimensions: what lay at infinity comes to hang in front of us, a rose of shells round a point,
// and the body lies round it as a coast.
//
// ---- audio ------------------------------------------------------------------
//
//   bass       the shells breathe, outward and in
//   kick       a wave of light falls from the sky to the body, shell by shell, and down the field lines
//   snare      the tiles grow over their gaps and spring back
//   mids       the field lines thicken
//   hats       the edges of the tiles flash
//   notes      the tiles are dealt out among the twelve notes, and each burns with its own
//   build      each bar the tiles are cut over, from eight to a shell toward forty eight, and space begins to tip
//   drop       space turns over
//   section    another body, another key of colour, seen from another side
//
// ---- the six knobs ----------------------------------------------------------
//
//   PULSE    Current    how far bass, kick, snare and hats move and light the field
//   TEXTURE  Fineness   few shells of eight bold tiles .. shell upon shell of forty eight, engraved
//   FLOW     Tide       the pattern stands .. it wheels about the body
//   TONE     Colour     turns every hue
//   BUILD    Gaps       lace, nearly all open .. closed armour
//   SPACE    Closeness  the body far off in its field .. right up against it
//
// Complexity (Morph) walks on to other bodies, Warp and Turbulence bend the field, Twist winds it, Fractal adds a shell,
// Spawn thickens the field lines and adds more, Front layer lights the body and near shells, Back layer the far ones.
//
// Written from scratch; no code was taken from any published shader.

#define BC_TAU 6.2831853
#define BC_INKS 12
#define BC_R 2.75

vec3 gInk[BC_INKS];
float gT;
vec3 gJ;                  // which Julia set
float gLevel;             // log of the radius at which a shell is laid
float gLast;              // the last shell: the body's skin
vec3 gU;                  // the way space is turned over, and how far
vec2 gOver;
mat3 gPose;
float gWarp;
float gTwist;
vec3 gCell;               // how the tiles are cut
// What bcField finds at a point:
vec3 gZ;                  // where the map has brought it
float gV;                 // log of its size
float gDr;                // how much the map has stretched there, seen from outside
int gK;                   // after how many rounds

vec3 bcInk(float t) {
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

mat3 bcTurn(vec3 a) {
    vec3 c = cos(a), s = sin(a);
    return mat3(c.y * c.z, c.y * s.z, -s.y, s.x * s.y * c.z - c.x * s.z, s.x * s.y * s.z + c.x * c.z, s.x * c.y,
                c.x * s.y * c.z + s.x * s.z, c.x * s.y * s.z - s.x * c.z, c.x * c.y);
}

/** The second power, all angles doubled, about the axis z. */
vec3 bcSquare(vec3 z) {
    float f = dot(z.xy, z.xy) + 1e-9;
    float a = 1.0 - z.z * z.z / f;
    return vec3((z.x * z.x - z.y * z.y) * a, 2.0 * z.x * z.y * a, 2.0 * z.z * sqrt(f));
}

/** The checker on a ball of directions: above zero is a tile, below it a gap. From eight tiles to forty eight. */
float bcTile(vec3 n) {
    vec3 s = n * n;
    return gCell.x * 5.2 * n.x * n.y * n.z + gCell.y * 9.0 * (s.x - s.y) * (s.y - s.z) * (s.z - s.x) + gCell.z;
}

/** Runs the map: `want` rounds, or if that is below nought until the point is out. */
void bcField(vec3 p, int want) {
    // Turn space over: up onto the ball in four dimensions, a turn there, and down again.
    p /= BC_R;
    float pp = dot(p, p);
    float w = pp - 1.0;
    float a = 2.0 * dot(p, gU);
    float a1 = a * gOver.x - w * gOver.y;
    float w1 = a * gOver.y + w * gOver.x;
    float down = max(pp + 1.0 - w1, 1e-4);
    vec3 z = (2.0 * p + gU * (a1 - a)) / down;
    gDr = (1.0 + dot(z, z)) / (1.0 + pp);
    z = gPose * z * BC_R;
    z += gWarp * sin(z.yzx * 1.7 + vec3(0.0, 1.7, 3.1) + 0.6 * gT);
    float tw = gTwist * z.z;
    float cs = cos(tw), sn = sin(tw);
    z.xy = mat2(cs, -sn, sn, cs) * z.xy;
    float r = length(z);
    float out_ = exp(gLevel);
    gK = 0;
    int most = want < 0 ? int(gLast) + 1 : want;
    for (int i = 0; i < 9; i++) {
        if (i >= most || (want < 0 && r > out_)) break;
        z = bcSquare(z) + gJ;
        gDr = gDr * 2.0 * r + 1e-6;
        r = length(z);
        gK++;
    }
    gZ = z;
    gV = log(max(r, 1e-5));
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = uKnob[0], k1 = uKnob[1], k2 = uKnob[2], k3 = uKnob[3], k4 = uKnob[4], k5 = uKnob[5];
    float here = clamp(SND_PRESENCE, 0.0, 1.0);
    float kick = min(sndShaped(clamp(SND_KICK_ENV, 0.0, 1.0)), 1.0) * here;
    float snare = min(sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)), 1.0) * here;
    float hat = clamp(max(SND_HAT_ENV, 0.6 * sndLevel(SND_TREBLE_ATT) - 0.2), 0.0, 1.0) * here;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2);
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2);
    float climb = SND_CLIMB;
    float drop = SND_IN_DROP;
    float sec = SND_SECTION_GLIDE;
    gT = 0.6 * uSoundTimeSped.x + 0.4 * uSoundTimeSped.y;

    float hue = BC_TAU * (0.8 * (k3 - 0.5) + 0.31 * sec + 0.026 * gT + 0.08 * climb + 0.12 * drop + 0.05);
    vec3 axis = vec3(0.57735);
    for (int i = 0; i < BC_INKS; i++) {
        float x = float(i) / float(BC_INKS);
        vec3 c = 0.5 + 0.5 * cos(BC_TAU * (vec3(0.0, 0.22, 0.44) + x));
        c = c * cos(hue) + cross(axis, c) * sin(hue) + axis * dot(axis, c) * (1.0 - cos(hue));
        c = max(mix(vec3(dot(c, vec3(0.33))), c, 1.4), 0.0);
        gInk[i] = mix(c, pal(x + 0.1 * sec), mix(0.12, 0.85, clamp(uPalLutMix, 0.0, 1.0)));
    }
    // The body walks along the edge of the Mandelbrot set, where the Julia sets are richest: c = m/2 - m*m/4.
    float walk = 1.9 + 0.17 * gT + 1.7 * sec + 0.5 * climb + 4.0 * uMorph;
    vec2 m = 0.97 * vec2(cos(walk), sin(walk));
    gJ = vec3(0.5 * m - 0.25 * vec2(m.x * m.x - m.y * m.y, 2.0 * m.x * m.y), 0.16 * sin(0.23 * gT + sec));
    gLevel = 1.50 * exp2(0.22 * sin(0.31 * gT) - 0.30 * (bass - 0.4) * k0);
    gLast = clamp(mix(2.6, 6.4, k1) + clamp(uFractal, 0.0, 1.0), 2.0, 7.9);
    float cut = clamp(0.35 + 0.35 * sin(0.37 * gT + 2.0) + 0.5 * climb + 0.9 * (k1 - 0.5), 0.0, 1.0);
    gCell = vec3(1.0 - 0.8 * cut, cut, 0.7 * (k4 - 0.55) + 0.24 * snare * k0);
    gWarp = 0.10 * clamp(uWarp, 0.0, 1.0) + 0.08 * clamp(uTurbulence, 0.0, 1.5);
    gTwist = 0.5 * uTwist;
    float turn = gT * 0.55 * k2;
    gPose = bcTurn(vec3(1.0 + 0.23 * turn, 0.3 * turn + 0.4 * sec, 0.8 * turn));
    float glint = 1.0 + 3.0 * hat * k0;
    float fall = mix(-3.0, 7.0, 1.0 - kick);
    float fallK = 2.0 * k0 * smoothstep(0.0, 0.25, kick);

    float narrow = clamp(uSceneView.x, 0.42, 1.0);
    float dist = mix(4.0, 1.9, k5) * mix(1.25, 1.0, smoothstep(0.42, 1.0, narrow)) * (1.0 + 0.17 * sin(0.8 * gT - 1.9)) * (1.0 - 0.2 * uCamDolly);
    dist = mix(dist, BC_R, drop);
    float way = 0.19 * gT + 1.3 * sec;
    vec3 ro = dist * normalize(vec3(sin(way), 0.30 + 0.35 * sin(0.33 * gT), cos(way)));
    vec3 side = normalize(vec3(cos(way), 0.35, -sin(way)));
    side = normalize(side - ro * dot(side, ro) / dot(ro, ro));
    float over = 0.10 * sin(0.4 * gT) + 0.35 * climb * (1.0 - drop) + 2.1 * drop;
    gU = side;
    gOver = vec2(cos(over), sin(over));
    // What lay at infinity hangs here in the drop; before it we look at the body, a little past it.
    vec3 ta = 0.55 * side * sin(0.43 * gT);
    ta = mix(ta, side * BC_R * 0.62 * -1.0, drop);
    vec3 fw = normalize(ta - ro);
    vec3 rt = normalize(cross(vec3(0.25 * sin(0.27 * gT), 1.0, 0.0), fw));
    vec3 up = cross(fw, rt);
    float focal = uCamFocal * mix(1.0, 0.7, drop);
    vec3 rd = normalize(mat3(rt, up, fw) * (uCamBasis * vec3(uv, focal)));
    float px = 2.0 / (uResolution.y * focal);
    vec3 key = normalize(rt * 0.6 + up * 0.7 - fw * 0.5);

    vec3 col = vec3(0.0);
    float thr = 1.0;
    float t = 0.02;
    float before = 0.0;       // where the last step stood, and how far from the shells within and without
    vec2 near = vec2(0.0);
    int cell = 99;
    int tap = -1;
    int shell = 0;
    float at = 0.0;
    float eps = 0.0;
    vec4 sV = vec4(0.0), sF = vec4(0.0), sH = vec4(0.0);
    vec3 zc = vec3(0.0);
    int last = int(gLast) + 1;
    int most = int(clamp(1.3 * uSteps, 40.0, 150.0));
    int used = 0;
    float lineW = 0.010 + 0.018 * mids * k0 + 0.02 * clamp(uSpawn, 0.0, 1.0);
    for (int i = 0; i < 230; i++) {
        vec3 p;
        vec3 k = 0.5773 * (2.0 * vec3(float(((tap + 3) >> 1) & 1), float((tap >> 1) & 1), float(tap & 1)) - 1.0);
        int want = -1;
        if (tap >= 0) { p = ro + rd * at + k * eps; want = max(shell, 0); }
        else {
            if (used >= most || t > 40.0 || thr < 0.03) break;
            p = ro + rd * t;
        }
        bcField(p, want);
        if (tap >= 0) {
            vec3 n = gZ / max(length(gZ), 1e-5);
            float f = bcTile(n);
            vec3 z2 = bcSquare(n);
            z2 = bcSquare(z2 / max(length(z2), 1e-5));
            float h = bcTile(z2 / max(length(z2), 1e-5));
            sV += vec4(k, 0.25) * gV;
            sF += vec4(k, 0.25) * f;
            sH += vec4(k, 0.25) * h;
            zc += n;
            if (++tap < 4) continue;
            tap = -1;
            // The four samples give the field and the checker here, and how fast each changes.
            vec3 gv = sV.xyz * 0.75 / eps, gf = sF.xyz * 0.75 / eps, gh = sH.xyz * 0.75 / eps;
            vec3 n3 = normalize(gv);
            n3 *= -sign(dot(n3, rd));
            float c = clamp(-dot(n3, rd), 0.0, 1.0);
            float foot = px * (at + 0.05) / max(c, 0.2);
            gf -= n3 * dot(gf, n3);
            gh -= n3 * dot(gh, n3);
            float df = sF.w / max(length(gf), 1e-3);
            float dh = abs(sH.w) / max(length(gh), 1e-3);
            // Where the tiles are finer than the picture they melt together, and so do their edges.
            float melt = smoothstep(1.1, 0.35, foot * max(length(gf), 1.5 * length(gv)));
            float meltF = smoothstep(1.1, 0.35, foot * max(length(gh), 1.5 * length(gv)));
            bool body = shell >= last;
            float solid = body ? 1.0 : mix(0.6, smoothstep(-0.6, 0.6, df / foot), melt);
            // The last shells but one fade in and out as the count changes, and what is close to the eye makes way.
            if (!body) solid *= smoothstep(0.45, 1.25, at) * clamp(gLast + 1.0 - float(shell), 0.0, 1.0);
            float level = float(shell);
            float size = exp2(-0.55 * max(level, 0.0));
            float edgeW = 0.016 * size + 0.7 * foot;
            float edge = smoothstep(edgeW, 0.2 * edgeW, abs(df)) * min(0.016 * size / edgeW * 1.6, 1.0) * melt;
            float fineW = 0.005 * size + 0.7 * foot;
            float fine = smoothstep(fineW, 0.2 * fineW, dh) * min(0.005 * size / fineW * 1.6, 1.0) * meltF;
            float a12 = (atan(zc.y, zc.x) / BC_TAU + 0.5) * 12.0;
            float note = mix(sndChroma(mod(floor(a12) * 7.0, 12.0)), sndChroma(mod(floor(a12 + 1.0) * 7.0, 12.0)), smoothstep(0.3, 0.7, fract(a12)));
            note *= note * here;
            float wave = exp(-1.6 * (level - fall) * (level - fall)) * fallK;
            float lit = max(dot(n3, key), 0.0);
            if (shell < 1) lit = 0.45 + 0.35 * dot(rd, up) + 0.3 * lit;
            float spec = pow(max(dot(reflect(rd, n3), key), 0.0), 24.0);
            float tone = 0.16 * level + 0.03 * a12 / 12.0 + 0.10 * zc.z * 0.25 + shadeEscape(fract(0.2 * level));
            float bulk = smoothstep(0.0, 0.20 * size + 0.02, df);
            float layer = shell < 1 ? 1.05 + 0.7 * uBackLayer : 0.8 + 0.6 * uFrontLayer;
            float grain = 0.5 + 0.5 * sin(9.0 * sH.w + 6.0 * df / (size + 0.02));
            // The checker goes on within the tile: the next cells but one, dealt out in two inks.
            float deal = mix(0.5, smoothstep(-0.7, 0.7, sH.w / max(length(gh), 1e-3) / foot), meltF);
            vec3 two = mix(bcInk(tone), bcInk(tone + 0.30) * 0.85, deal * (0.35 + 0.6 * k1));
            vec3 face = body ? bcInk(tone + 0.35) * (0.05 + 0.10 * lit) : two * (0.34 + 0.85 * lit) * mix(1.15, 0.60, bulk) * (0.72 + 0.5 * grain) + (body ? 0.0 : 0.10) * bcInk(tone + 0.25 + 0.15 * grain);
            face += bcInk(tone + 0.18) * (0.9 * note + 0.6 * wave) * (body ? 0.35 : 0.75);
            face += bcInk(tone + 0.12) * fine * (0.35 + 0.5 * k1);
            face += vec3(1.0, 0.96, 0.9) * spec * 0.7 + bcInk(tone + 0.3) * pow(1.0 - c, 4.0) * 0.7;
            vec3 glow = bcInk(tone + 0.45) * edge * (0.7 + 0.9 * wave) * glint;
            col += thr * (face * solid + glow * (body ? 1.0 : smoothstep(0.45, 1.25, at))) * layer;
            thr *= 1.0 - solid;
            if (body) { thr = 0.0; break; }
            continue;
        }
        used++;
        float r = exp(gV);
        float reach = r / gDr * 1.0;           // one unit of the logarithm, as a way in space
        int now;
        vec2 to;                                // to the shell within, and to the one without
        if (gK > 0) { now = gK; to = vec2(gV - gLevel, 2.0 * gLevel - gV); if (gK >= last) to = vec2(1.0, max(gLevel - gV, 0.0)); }
        else { float x = (gV - gLevel) / (0.5 * gLevel); float n = clamp(floor(x), 0.0, 40.0); now = -int(n); to = vec2(x - n, n + 1.0 - x) * 0.5 * gLevel; }
        to = max(to, 0.0) * reach;
        if (cell == 99) cell = now;
        if (now != cell) {
            shell = min(now, cell);
            float was = now > cell ? near.x : near.y;
            float is_ = now > cell ? to.y : to.x;
            at = mix(before, t, clamp(was / max(was + is_, 1e-6), 0.0, 1.0));
            cell = now;
            if (shell > -6) {
                eps = max(0.6 * px * at, 5e-4);
                tap = 0;
                sV = sF = sH = vec4(0.0);
                zc = vec3(0.0);
            } else { break; }
        }
        // The field lines: where the map brings a point near the axes x and y.
        vec3 n = abs(gZ) / max(r, 1e-5);
        float off = sqrt(max(2.0 - 2.0 * max(n.x, n.y), 0.0)) * reach;
        float wide = lineW * min(reach, 1.5) + 0.5 * px * t;
        float go = max(min(to.x, to.y) * 0.75, 0.05 * reach);
        go = min(go, max(0.6 * off, 0.6 * wide));
        go = clamp(go, 0.6 * px * t, 1.5);
        float lv = float(now);
        float wv = exp(-1.2 * (lv - fall) * (lv - fall)) * fallK;
        col += thr * bcInk(0.16 * lv + 0.62) * (0.35 + 0.5 * mids + 1.6 * wv) * go * wide / (wide * wide + off * off) * 0.30 * smoothstep(0.1, 0.6, t);
        before = t;
        near = to;
        t += go;
    }
    // Past the last shell of the sky: the same checker once more, all its generations laid over each other in light.
    vec3 s = gPose * rd;
    float deal2 = 0.0, seam = 0.0, fine2 = 3.0 * px;
    for (int i = 0; i < 5; i++) {
        float f = bcTile(s);
        float w = 0.02 + fine2;
        float on = smoothstep(0.7, 0.2, fine2) / (1.0 + 0.35 * float(i));
        deal2 += on * smoothstep(-w, w, f);
        seam += on * smoothstep(1.8 * w, 0.3 * w, abs(f)) * 0.02 / w;
        s = bcSquare(s);
        s /= max(length(s), 1e-5);
        fine2 *= 2.2;
    }
    float g = 0.5 + 0.5 * dot(rd, normalize(ta - ro + 2.0 * up));
    col += thr * (bcInk(0.70 + 0.15 * g + 0.15 * deal2) * (0.14 + 0.13 * deal2) + bcInk(0.25 + 0.1 * deal2) * seam * 0.45) * (0.6 + 0.6 * g) * (0.8 + 0.7 * uBackLayer);
    col *= 1.0 - 0.16 * smoothstep(0.7, 2.0, length(uv));
    col = max(mix(vec3(dot(col, vec3(0.299, 0.587, 0.114))), col, 1.2), 0.0);
    col = 1.0 - exp(-col * (1.35 + 0.4 * col));
    fragColor = vec4(grade(col), 1.0);
}

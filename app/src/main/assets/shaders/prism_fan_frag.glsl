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

// Prism Fan: fans of light whose ribs split in two, and in two again, until the rim is lace.
//
// Fractal family: the doubling cascade of one-humped maps (Feigenbaum, Sharkovsky). Each fan is a whole bifurcation
// diagram spread open: the parameter runs from the hinge out to the rim, the state runs round the sweep. One rib
// leaves the hinge, splits into 2, 4, 8 .. and dissolves into chaos, with a clear window where three ribs come back.
// What is drawn is the orbit of the map's crest and its slope: its first steps are the long bright threads that edge
// the chaos, the later ones gather into the ribs or, in the chaos, into a silk as dense as the orbit is there.
// The wheels stand one before another as shallow bells and their fans double as well: 1, 2, 4, 8 to the turn.
//
// ---- audio ------------------------------------------------------------------
//
//   kick       a wave of light runs out along the ribs, through every splitting, to the rim and on over the sky
//   snare      the clear window of three opens wide
//   bass       the bells deepen and the fans spread
//   mids       the shape of the hump: the splittings slide along the ribs
//   notes      each note lights the threads that lie at its height across the fan
//   hats       the finest threads glint
//   build      one doubling to a bar: the next wheel, of twice the fans, comes forward
//   drop       period three: the bells draw out round the eye into a shaft whose walls are the cascade, and we fall in
//   section    another wheel leads, other hues
//
// ---- the six knobs ----------------------------------------------------------
//
//   PULSE    Kick wave    how far and bright the kick runs along the ribs
//   TEXTURE  Threads      a few broad ribs .. fine lace
//   FLOW     Whirl        straight still fans .. fans swept back and turning
//   TONE     Silk         bare threads on dark .. solid coloured silk; turns the hues
//   BUILD    Chaos        ribs that split once or twice .. fans that are nearly all lace
//   SPACE    Bell         flat wheels far off .. deep bells close to the eye
//
// Formula slides through the three humps (parabola, peaked, flat), Morph bends them further, Warp and Turbulence stir
// the silk, Spawn adds a wheel, Fractal carries the orbit further into lace, Front layer and Back layer the near and far
// wheels' size, Shadow how much a wheel darkens those behind it, Escape colour the hues of the threads.
//
// Written from scratch; no code was taken from any published shader.

#define PF_TAU 6.2831853
#define PF_WHEELS 6
#define PF_ORBIT 40

vec3 gInk[12];
float gEdge;      // the glow along the caustics: the images of the crest, where the density is without bound
float gHump;      // the map's hump: 0 a parabola, above 0 flat, below peaked
float gOrbit;     // how many steps of the orbit
float gRing;      // the kick's place along the ribs, and its strength
float gRingK;
float gNote;
float gGlint;
float gThick;     // the density of the orbit at x, 1 its mean, whatever the size of a pixel

mat2 pfRot(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }

/** The palette, once round, worked out once a pixel in main(). */
vec3 pfInk(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    vec3 x = vec3(0.0, 4.0, 8.0) - fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x.x + k), 0.0), b = max(1.0 - abs(x.y + k), 0.0), c = max(1.0 - abs(x.z + k), 0.0);
    a.x += max(-x.z - 3.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}

/**
 * The cascade at parameter mu (0..1) and state x. fx, fm: how much of x and of mu one pixel covers. Every step of the
 * crest's orbit is a curve over mu whose slope is carried along, so each is drawn at its true width and the crowded
 * ones melt into a density. Out: rgb the threads, a the silk; lo and hi bound the orbit, near_ the closest late step.
 */
vec4 pfCascade(float mu, float x, float fx, float fm, float hue, out float lo, out float hi, out float near_) {
    float s = 0.5;
    float d = 0.0;
    vec3 thread = vec3(0.0);
    float silk = 0.0;
    lo = 0.0;
    hi = 1.0;
    near_ = 1.0;
    float crowd = 0.0;
    gEdge = 0.0;
    for (int k = 0; k < PF_ORBIT; k++) {
        if (float(k) >= gOrbit) break;
        float y = 4.0 * s * (1.0 - s);
        float den = 1.0 / (1.0 + gHump * (1.0 - y));
        float g = y * den;
        d = g + mu * (1.0 + gHump) * den * den * 4.0 * (1.0 - 2.0 * s) * d;
        s = mu * g;
        if (k == 0) hi = s;
        if (k == 1) lo = s;
        float w = fx + fm * abs(d);
        float u = (x - s) / w;
        float a = fx / w / (1.0 + u * u * u * u);
        if (k < 9) {
            thread += a * gInk[7 + k % 4] * (1.0 - 0.06 * float(k));
            float v = (x - s) / (0.016 + 0.8 * fm * abs(d));
            gEdge += (1.0 - 0.09 * float(k)) * 0.016 / (0.016 + 0.8 * fm * abs(d)) / (1.0 + v * v);
        } else {
            silk += a;
            float wide = 0.011 + min(fm * abs(d), 0.25);
            float v = (x - s) / wide;
            crowd += 1.0 / (wide * (1.0 + v * v * v * v));
            float e = x - s;
            // Only where the orbit has settled is there a rib; toward the chaos it tapers off.
            float reach = abs(e) + 0.6 * fm * abs(d) + 0.0022 * min(d * d, 400.0);
            if (reach < abs(near_)) near_ = e < 0.0 ? -reach : reach;
        }
    }
    gThick = crowd / (3.7 * max(gOrbit - 9.0, 1.0));
    return vec4(thread, silk);
}

/** The one field under everything, warp fed by warp, of a direction or a place. */
vec3 pfFlow(vec3 w, float t, float stir) {
    for (int i = 0; i < 3; i++) {
        w += stir * sin(w.yzx * (1.5 + 0.3 * float(i)) + vec3(0.0, 2.1, 4.2) + vec3(0.21, -0.17, 0.13) * t);
    }
    return w;
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = uKnob[0], k1 = uKnob[1], k2 = uKnob[2], k3 = uKnob[3], k4 = uKnob[4], k5 = uKnob[5];
    float live = 1.0 - neonQuiet();
    float pulse = 2.0 * k0;
    float kick = min(neonKick(), 1.0) * live;
    float snare = min(sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)), 1.0) * live;
    float hat = clamp(max(neonSparkle(), 0.6 * sndLevel(SND_TREBLE_ATT) - 0.2), 0.0, 1.0) * live;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2);
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2);
    float climb = SND_CLIMB;
    float drop = SND_IN_DROP;
    vec3 clock = uSoundTimeSped;
    float t = 0.6 * clock.x + 0.4 * clock.y;

    // Hues: a few neighbours and one far one, turning over with the song.
    float tone = 0.80 * (k3 - 0.5) + 0.013 * t + 0.12 * SND_SECTION_GLIDE + 0.045 * climb + 0.10 * SND_CHORD_HUE + 0.90 * drop;
    for (int i = 0; i < 12; i++) {
        float x = float(i) / 12.0;
        float h = tone + 0.22 * x * smoothstep(1.0, 0.86, x) + 0.34 * smoothstep(0.44, 0.60, x) * smoothstep(1.0, 0.86, x);
        // To and fro from red through violet and blue to green, never by way of brown and olive.
        h = 0.41 + 0.70 * abs(fract(0.62 * h + 0.30) * 2.0 - 1.0);
        vec3 c = 0.5 + 0.5 * cos(PF_TAU * (vec3(0.55, 0.90, 0.20) + h));
        gInk[i] = neonPal(mix(c, c * c * 1.35, 0.7), h);
    }

    gHump = 0.10 + 0.32 * sin(0.17 * clock.y) + 0.25 * (mids - 0.45) + 1.3 * neonForm() + (uFormula < 0.5 ? -0.9 * uFormula : 2.7 * uFormula - 1.8);
    gHump = clamp(gHump, -0.55, 3.0);
    gOrbit = min(10.0 + 0.20 * uSteps * (0.1 + 1.7 * k1) + 12.0 * clamp(uFractal, 0.0, 1.0), float(PF_ORBIT));
    gRing = 1.25 * (1.0 - kick);
    gRingK = pulse * smoothstep(0.02, 0.35, kick);
    gNote = clamp(SND_PITCH_CLASS, 0.0, 1.0);
    gGlint = hat;

    // The wheels' frame: their axis leans and swings; the eye stands before them, and in the drop within.
    float yaw = (0.70 * sin(0.36 * t + 0.4) + 0.3 * clamp(uCamPos.x, -1.0, 1.0)) * (1.0 - 0.8 * drop);
    float tip = (-0.35 + 0.50 * sin(0.43 * t + 1.9)) * (1.0 - 0.85 * drop);
    vec3 ez = vec3(sin(yaw) * cos(tip), sin(tip), -cos(yaw) * cos(tip));
    vec3 ex = normalize(cross(vec3(0.0, 1.0, 0.0), ez));
    mat3 pose = transpose(mat3(-ex, cross(ez, ex), ez));
    float narrow = clamp(uSceneView.x, 0.42, 1.0);
    float dist = mix(4.7, 2.0, k5) * mix(1.4, 1.0, smoothstep(0.42, 1.0, narrow)) * (1.0 + 0.18 * sin(0.45 * t)) * (1.0 - 0.3 * uCamDolly);
    dist = mix(dist, 2.3, drop);
    vec3 eye = vec3(0.35 * sin(0.33 * t) * (1.0 - drop), -0.25 * cos(0.29 * t) * (1.0 - drop), -dist);
    vec3 ro = pose * eye;
    vec3 rd = pose * normalize(uCamBasis * vec3(uv, uCamFocal * mix(1.0, 0.75, drop)));
    float px = 1.0 / (uResolution.y * uCamFocal);

    float stir = 0.10 + 0.55 * k2 * k2 + 0.6 * neonFlow() + 0.5 * neonChaos();
    vec3 col = vec3(0.0);
    float through = 1.0;
    float bell = mix(0.10, 1.15, k5) + 0.45 * k0 * (bass - 0.4) + 0.2 * sin(0.23 * t);
    float reach = mix(0.90, 1.0, smoothstep(0.0, 5.0, climb)) + (k4 < 0.5 ? 1.1 * (k4 - 0.5) : 0.0);
    float early = mix(1.0, 0.45, max(2.0 * k4 - 1.0, 0.0));
    float cut = (0.30 + 0.70 * snare) * 0.05;
    float lead = mod(1.1 * SND_SECTION_GLIDE + 0.35 * sin(0.37 * t), 4.0);

    for (int i = 0; i < PF_WHEELS; i++) {
        float fi = float(i);
        bool sky = i == PF_WHEELS - 1;
        // From the front: fans of 8, 4, 2, 1 to the turn, a wheel that Spawn adds, and the sky.
        float n = sky ? 4.0 : (i == 0 ? 16.0 : (i == 1 ? 8.0 : (i == 2 ? 4.0 : (i == 3 ? 2.0 : 6.0))));
        float there = 1.0;
        if (i == 4) there = clamp(uSpawn, 0.0, 1.0);
        float come = i < 3 ? smoothstep(0.0, 1.0, climb - (2.0 - fi)) : 1.0;
        come = max(come, drop);
        if (there <= 0.01) continue;
        float R = (0.75 + 0.62 * fi - 0.035 * fi * fi) * mix((i == 2 ? 1.12 : 0.44 + 0.07 * fi) + 0.10 * sin(0.7 * t + 2.1 * fi), i == 2 ? 1.35 : 1.15, come) * (1.0 + 0.06 * climb) * (1.0 + 0.35 * (i < 2 ? uFrontLayer : uBackLayer));
        R *= 1.0 + 0.36 * k0 * (bass - 0.4);
        float slope = bell * (1.0 - 0.17 * fi);
        float off = -0.22 * fi;
        vec3 q;
        float far = 1.0;
        float cosi = 1.0;
        if (sky) {
            vec3 w = pfFlow(rd * 1.6, t, stir);
            q = vec3(rd.xy + 0.16 * (w.xy - 1.6 * rd.xy), 0.0);
            q.xy *= 1.0 / (0.35 + abs(rd.z));
            R = 1.1 + 0.4 * uBackLayer;
            far = 1.0;
        } else {
            // The drop draws the bells out into shafts round the eye.
            slope = mix(slope, mix(4.2, 1.8, k5) + 0.9 * fi, drop);
            off = mix(off, -1.2 - 1.1 * fi, drop);
            // Ray and cone.
            float oz = ro.z - off;
            float s2 = slope * slope;
            float a = rd.z * rd.z - s2 * dot(rd.xy, rd.xy);
            float b = oz * rd.z - s2 * dot(ro.xy, rd.xy);
            float c = oz * oz - s2 * dot(ro.xy, ro.xy);
            float h = b * b - a * c;
            if (h < 0.0) continue;
            h = sqrt(h);
            a = abs(a) < 1e-5 ? 1e-5 : a;
            float t0 = (-b - h) / a;
            float t1 = (-b + h) / a;
            float sg = sign(slope);
            bool ok0 = t0 > 0.02 && (oz + rd.z * t0) * sg >= 0.0;
            bool ok1 = t1 > 0.02 && (oz + rd.z * t1) * sg >= 0.0;
            if (!ok0 && !ok1) continue;
            far = ok0 && ok1 ? min(t0, t1) : (ok0 ? t0 : t1);
            q = ro + rd * far;
            float rr = max(length(q.xy), 1e-4);
            vec3 nn = normalize(vec3(-slope * q.xy / rr, 1.0));
            cosi = abs(dot(nn, rd));
        }
        float r = max(length(q.xy), 1e-4);
        float p = r / R;
        // In the sky the fans stand ring on ring, without end.
        if (sky) p = 0.5 - 0.5 * cos(2.4 * log(r) - 0.25 * t);
        float foot = px * far * 1.2 / max(cosi, 0.12);
        // Round the sweep: n fans, each open by its share of the turn, swept back toward the rim.
        float dir = mod(fi, 2.0) < 0.5 ? 1.0 : -1.0;
        float a = atan(q.x, q.y) + (i == 3 ? 0.9 * sin(0.55 * t + 0.6) * (1.0 - drop) : 0.0) + dir * ((0.10 + 0.25 * k2) * t * 0.5 + (1.4 * (k2 - 0.35) + 0.35 * sin(0.31 * t)) * p);
        vec2 wob = vec2(sin(3.0 * p + 2.0 * a + t), cos(4.0 * p - 3.0 * a - 0.8 * t));
        a += 0.06 * stir * wob.x;
        float w = PF_TAU / n;
        float nth = floor(a / w + 0.5);
        float sec = a - w * nth;
        // Neighbours are mirror images, so the state runs on from fan to fan without a break.
        if (n > 1.5 && mod(nth, 2.0) > 0.5) sec = -sec;
        float open_ = clamp((n < 1.5 ? 0.62 : 0.86) * (0.80 + 0.25 * smoothstep(0.0, 1.0, bass)), 0.2, 1.0);
        float x = 0.5 + sec / (w * open_);
        // Out along the ribs.
        float m = 0.70 + 0.30 * reach * pow(clamp(p, 0.0, 1.0), 0.62 * early);
        float dm = 0.30 * reach * 0.62 * early * pow(clamp(p, 0.02, 1.0), 0.62 * early - 1.0) / (sky ? r : R);
        float dx = 1.0 / (w * open_ * r);
        if (drop > 0.001) {
            // The shaft: the cascade runs round it, three times to the turn, and rings come up out of the deep.
            float ang = 0.5 - 0.5 * cos(3.0 * a);
            float l = log(r) * mix(0.7, 2.1, k5) + 0.55 * t + 0.31 * fi;
            float along = abs(fract(l * 0.5) - 0.5) * 2.0;
            float from = mix(0.72, 0.88, k4) + 0.05 * k0 * (bass - 0.4);
            m = mix(m, mix(from, mix(0.90, 1.0, min(2.0 * k4, 1.0)), ang), drop);
            if (n < 1.5) x = 0.5 + (x - 0.5) * smoothstep(0.30, 0.0, drop);
            x = mix(x, along, drop);
            dm = mix(dm, 0.40 * 3.0 / (PF_TAU * r), drop);
            dx = mix(dx, mix(0.7, 2.1, k5) / r, drop);
        }
        // The window of three, drawn wide.
        float mw = m - 0.9575;
        m -= cut * mw * 20.0 * exp(-mw * mw * 900.0) * 0.5;
        if (m > 1.0) m = 1.0;
        float lo, hi, near_;
        float hue = (0.05 + 0.03 * drop) * fi + (0.35 + uEscapeColor) * 0.5 * clamp(p, 0.0, 1.0);
        vec4 f = pfCascade(m, x, max(foot * dx, 1e-4), foot * dm, fract(hue), lo, hi, near_);
        float edge = foot * dx + 0.004;
        float in_ = smoothstep(lo - edge, lo + edge, x) * smoothstep(hi + edge, hi - edge, x);
        float rim = sky ? 1.0 : mix(smoothstep(1.0 + 0.5 * foot / R, 1.0 - 0.5 * foot / R, p), 1.0, drop);
        in_ *= rim;
        // Silk: the invariant density, whatever the size of a pixel. Ribs: round rods, lit from above.
        float ribW = mix(0.070, 0.010, pow(clamp(p, 0.0, 1.0), 0.7)) * (1.5 - k1);
        ribW = mix(ribW, 0.030 * mix(2.2, 0.35, k1), drop) * (1.0 + 0.7 * k0 * (bass - 0.4) + 0.6 * pulse * kick);
        float q1 = clamp(near_ / ribW, -1.0, 1.0);
        float soft = clamp(foot * dx / ribW, 0.0, 1.0);
        float rib = smoothstep(1.0, 0.75 - 0.6 * soft, abs(q1)) * rim * smoothstep(1.6, 0.4, soft);
        float lift = sqrt(1.0 - q1 * q1);
        float ringD = p - gRing;
        float ring = gRingK * exp(-50.0 * ringD * ringD);
        float dens = 1.0 - exp(-0.20 * f.a / (max(foot * dx, 1e-4) * gOrbit));
        float note = exp(-90.0 * (x - gNote) * (x - gNote)) * live;
        float level = clamp((x - lo) / max(hi - lo, 0.02), 0.0, 1.0);
        float fold_ = 0.5 + 0.5 * cos(PF_TAU * (level * mix(2.0, 8.0, k1) + 0.6 * wob.y));
        vec3 silk = pfInk(0.02 + hue + 0.12 * level) * (0.22 + 0.34 * fold_ * fold_ + 0.8 * dens) * (0.35 + 0.9 * min(p, 1.0)) * mix(0.2, 1.3, k3);
        // Curtains of light: they burn where the orbit crowds, along the caustics and about the ribs.
        float crowd = max(gThick - 0.9, 0.0);
        crowd = crowd / (2.2 + crowd);
        vec3 burn = mix(pfInk(0.30 + hue + 0.10 * level), pfInk(0.64 + 0.5 * hue), crowd);
        silk = silk * (0.7 + 0.5 * crowd) + burn * (crowd * (0.4 + 1.2 * crowd) + 0.75 * min(gEdge, 2.0)) * mix(0.5, 1.3, k3);
        vec3 c = silk * in_ * (1.0 + 1.5 * ring);
        // Between the ribs the air is lit by them.
        c += pfInk(0.34 + hue) * 0.50 * exp(-9.0 * abs(near_)) * rim * (1.0 - in_) * (1.0 + ring);
        vec3 rod = mix(0.55, 1.35, k0) * (pfInk(0.60 + 0.5 * hue) * (0.14 + 1.25 * max(0.55 * lift - 0.65 * q1, 0.0)) + pfInk(0.75 + 0.5 * hue) * 1.1 * pow(max(0.8 * lift - 0.6 * q1, 0.0), 14.0));
        c = mix(c, rod * (1.0 + 2.2 * ring), rib) * mix(1.0, smoothstep(0.05, 0.55, r), drop);
        vec3 lines = f.rgb * (0.85 + 1.7 * ring + 1.1 * note) + pfInk(0.68) * min(f.a, 1.0) * (0.45 + 0.8 * hat);
        c += lines * (mix(0.15, 1.6, k1) + 0.8 * clamp(uFractal, 0.0, 1.0)) * rim * (1.0 - 0.7 * rib) * mix(1.0, smoothstep(0.02, 0.6, r), drop);
        col += through * c * (sky ? 0.55 : there);
        float hide = clamp(in_ * (0.62 + 0.4 * dens) + rib, 0.0, 1.0) * rim * there;
        through *= 1.0 - mix(0.75, 0.97, clamp(uShadow, 0.0, 1.0)) * hide;
        if (sky) {
            vec3 w3 = pfFlow(rd * 2.1, t, stir + 0.25);
            float v = 0.55 * (w3.x + w3.y - w3.z) + 0.4 * ring;
            float e = fract(2.2 * v);
            float comb = abs(fract(11.0 * v + 0.7 * w3.z) - 0.5) * 2.0;
            col += through * pfInk(0.10 + 0.10 * cos(1.7 * floor(2.2 * v))) * (0.20 + 0.42 * e * e) * (0.75 + 0.4 * smoothstep(0.2, 0.8, comb));
            col += through * pfInk(0.07 * floor(2.2 * v) + 0.22) * 0.22 * smoothstep(0.80, 0.985, e);
        }
        if (through < 0.02) break;
    }
    // A shoulder that keeps the hue: the brightest part bends, the others follow it.
    col = max(mix(vec3(dot(col, vec3(0.299, 0.587, 0.114))), col, 1.35), 0.0);
    col *= 1.7 * neonGlow();
    float top = max(max(col.r, col.g), max(col.b, 1e-4));
    col *= (1.0 - exp(-top)) / top;
    fragColor = vec4(grade(col), 1.0);
}

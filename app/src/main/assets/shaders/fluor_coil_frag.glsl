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

// Fluor Coil: a ring of light cut into slices, and on every slice islands, with islands round them.
//
// Fractal family: the breaking of tori (Kolmogorov, Arnold, Moser; the standard map). A line that winds round a ring for
// ever covers a torus, and the tori lie in one another like the skins of an onion. Shake them, and wherever a line comes
// back to itself after a few turns the skins tear and close again as a chain of islands. Each island is an onion too,
// with chains of its own. The ring here is cut some thirty times, so that the chains can be seen winding on from slice
// to slice. Each island is unrolled exactly (it is a pendulum) and drawn again, four deep. The dark behind is one more
// such cut, so great that its islands are as wide as the sky.
//
// THE DROP goes into the ring: the slices open round the line of flight and come toward the eye as gates.
//
// ---- audio ------------------------------------------------------------------
//
//   bass       shakes the tori: the islands swell
//   kick       a light runs round the ring from slice to slice, both ways
//   snare      a ring of light runs outward over every slice
//   mids       wind the chains round, and swell the islands within the islands
//   notes      light the slices, one note to a slice
//   hats       sharpen the lines
//   build      every bar the islands show more of the next generation, and the eye comes nearer
//   drop       into the ring
//
// ---- controls ---------------------------------------------------------------
//
//   PULSE Shaking, TEXTURE Skins, FLOW Winding, TONE Lamp, BUILD Islands, SPACE Distance
//
// Speed runs the clocks. Morph turns the inner islands, Warp and Turbulence bend the slices, Formula changes how fast the
// chains wind along the ring, Spawn and Fractal show more generations, Escape colour parts their hues, Soft shadows makes
// the slices hide more of each other, Detail cuts the ring closer, Front layer adds glow, Back layer lights the sky.
//
// Written from the geometry; no code was taken from any published shader.

#define CO_TAU 6.2831853
#define CO_INKS 16
#define CO_CUTS 30

vec3 gInk[CO_INKS];
float gShake;
float gSpin;
float gWind;
float gSkins;
float gDeep;
float gSharp;
float gTwist;
float gInner;
float gWave;
float gWaveOn;

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 16.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0), c = max(1.0 - abs(x - 8.0 - k), 0.0), d = max(1.0 - abs(x - 12.0 - k), 0.0);
    a.x += max(x - 15.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c + mat4x3(gInk[12], gInk[13], gInk[14], gInk[15]) * d;
}
mat2 rot(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }

/** One cut at p, in its unit disc, `phi` round the ring, f the pixel there: its light, and how much it hides. */
vec4 cut(vec2 p, float phi, float f, float hue0, float note) {
    vec3 col = vec3(0.0);
    float show = 1.0, hide = 0.0, rw = length(p) - gWave, lamp = 1.0 + 0.9 * gWaveOn * exp(-50.0 * rw * rw);
    for (int i = 0; i < 4; i++) {
        float fi = float(i);
        float rho = length(p);
        // Two chains to an onion: a few islands near its heart, more of them outside.
        bool outer = rho > 0.42;
        float at = outer ? 0.70 : 0.25, m = outer ? (i == 0 ? 7.0 : 8.0) : (i == 0 ? 3.0 : 5.0), n = outer ? 2.0 : 1.0;
        float K = (outer ? 0.115 : (i == 0 ? 0.085 : 0.105)) * gShake * (i == 0 ? 1.0 : gInner);
        float half_ = 0.5 * (m * atan(p.y, p.x) - (n + gWind) * phi * (i == 0 ? 1.0 : 2.0) + gSpin * (outer ? 1.0 : -1.4) * (1.0 + 0.5 * fi));
        // One island is as good as the next: counted from its own heart, there is no seam to close.
        half_ = 3.1415927 * (fract(half_ / 3.1415927 + 0.5) - 0.5);
        // The pendulum: inside its unit circle it swings, and that is an island; outside it goes over, and that is a skin.
        float cs = cos(half_);
        vec2 q = vec2(sin(half_), (rho - at) / K);
        float e = length(q);
        float grow = max(0.5 * m / max(rho, 0.05) * abs(cs), 1.0 / K);
        float fe = f * grow, edge = i == 0 ? smoothstep(1.0, 1.0 - 2.0 * f, rho) : 1.0;
        if (i == 0) {
            float rim = exp(-pow((1.0 - rho) / (f + 0.012), 2.0));
            col += ink(hue0 + 0.42) * rim * (0.7 + 1.2 * note);
            hide = max(hide, rim * 0.9);
        }
        float hue = hue0 + (0.07 + 0.12 * uEscapeColor) * fi;
        // Skins: evenly spaced far from the islands, and bent round them.
        float reach = outer ? 0.28 : 0.17, kc = K * K * cs * cs;
        float skin = at + (q.y > 0.0 ? 1.0 : -1.0) * sqrt(max(e * e - 1.0, 0.0) * K * K * reach * reach / max(reach * reach - kc, 0.25 * reach * reach));
        float w = f * min(e / max(sqrt(abs(e * e - 1.0)), 0.2), 3.0) * gSkins * (i == 0 ? 1.0 : 0.45);
        float x = skin * gSkins * (i == 0 ? 1.0 : 0.45), d = abs(fract(x) - 0.5);
        float line = smoothstep(0.10 + w, max(0.10 - w, 0.0), d) * min(1.0, 0.2 / w);
        line = mix(line, 0.2, smoothstep(0.25, 0.6, w)) * smoothstep(1.0, 1.12, e);
        // The heart of an island is left dark: its five small islands are the middle of it.
        if (i > 0) line *= smoothstep(0.12, 0.24, rho);
        float glow = exp(-14.0 * d * d) * smoothstep(1.0, 1.12, e) * smoothstep(0.6, 0.25, w);
        vec3 sc = ink(hue + 0.22 * skin);
        col += sc * edge * show * (line * (0.26 + 0.25 * gSharp + 0.7 * note) + 0.07 * glow + 0.02);
        // Between the lines the slice is glass, every other skin of it full of ink that glows.
        float full = (0.5 + 0.5 * cos(3.1415927 * x)) * smoothstep(0.8, 0.2, w) * smoothstep(1.0, 1.3, e);
        col += ink(hue + 0.10 + 0.22 * skin) * edge * show * full * (0.10 + 0.25 * note);
        hide = max(hide, edge * show * (0.55 + 0.4 * line));
        // The shore of the islands is the brightest line there is, and the island glows from it inward.
        float wide = 0.032 + fe, off = (e - 1.0) / wide, shore = exp(-off * off * 1.4) * min(1.0, 0.06 / fe);
        vec3 ic = ink(hue + 0.45);
        col += ic * edge * show * (shore * (0.80 + 0.5 * gSharp) + 0.10 * exp(-5.0 * abs(e - 1.0)) + (0.16 + 0.35 * note) * max(1.0 - e * e, 0.0));
        col += vec3(1.0, 0.95, 0.9) * edge * show * pow(shore, 6.0) * 0.22;
        hide = max(hide, edge * show * max(shore, e < 1.0 ? 0.80 : 0.0));
        if (e > 1.0) break;
        // Into the island, which is an onion of its own.
        float in_ = clamp(gDeep - fi, 0.0, 1.0) * smoothstep(0.28, 0.10, fe);
        col += ic * edge * show * (1.0 - in_) * (0.10 + 0.30 * smoothstep(0.35, 0.15, abs(fract(3.0 * e) - 0.5)) * smoothstep(0.3, 0.1, fe));
        show *= edge * in_;
        if (show < 0.02) break;
        p = rot(gTwist * (fi + 1.0) + phi * (0.5 + fi)) * q;
        f = fe;
    }
    return vec4(col * lamp, hide);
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
    float mt = uSoundTimeSped.y;
    float bars = SND_BAR_COUNT + mix(clamp(SND_BAR_PHASE, 0.0, 1.0), smoothstep(0.0, 1.0, SND_BAR_PHASE), 0.45);
    float held = SND_IN_BUILD, climb = SND_CLIMB, open_ = SND_IN_DROP, sect = SND_SECTION_GLIDE;

    float tone = 0.66 + 0.8 * (k3 - 0.5) + 0.15 * sect + 0.016 * bars + 0.30 * open_;
    for (int i = 0; i < CO_INKS; i++) {
        float x = float(i) / float(CO_INKS);
        float t = tone + 0.13 * sin(CO_TAU * x) + 0.44 * smoothstep(0.30, 0.45, x) * smoothstep(0.88, 0.74, x);
        vec3 c = 0.5 + 0.5 * cos(CO_TAU * (vec3(0.0, 0.31, 0.63) + t));
        c = mix(c, c * c * (3.0 - 2.0 * c), 0.9);
        gInk[i] = mix(c, pal(t), mix(0.2, 0.85, clamp(uPalLutMix, 0.0, 1.0)));
    }

    gShake = mix(0.35, 1.35, k4) * (1.0 + 0.45 * pump * (bass - 0.45)) + 0.05 * min(climb, 4.0) * held + 0.15 * open_;
    gSpin = (0.5 + 1.0 * k2) * mt;
    gWave = mix(1.3, -0.3, sqrt(snare));
    gWaveOn = pump * smoothstep(0.02, 0.35, snare);
    gWind = 0.6 * uFormula + 1.6 * (k2 - 0.5);
    gSkins = 17.0 * exp2(2.4 * (k1 - 0.5));
    gDeep = 2.6 + 1.2 * (k4 - 0.5) + 0.35 * min(climb, 4.0) * held + 0.8 * open_ + 1.2 * max(uSpawn, uFractal);
    gSharp = hat;
    gTwist = 0.35 * mt + 2.0 * uMorph;
    gInner = 1.35 + 0.5 * pump * (clamp(sndLevel(SND_MID_ATT), 0.0, 1.3) * live - 0.4);

    // The eye: over the ring and round it; at the drop into it, along its heart.
    float a = 0.33 * bars + 0.5;
    float near_ = exp2(1.2 * (k5 - 0.5)) * (1.0 - 0.2 * uCamDolly);
    const float BIG = 1.45;
    float in_ = 0.10 * min(climb, 4.0) * held;
    vec3 ro = vec3(cos(a), 0.0, sin(a)) * (BIG + 0.75 + 0.30 * sin(0.55 * bars) - in_) * near_ + vec3(0.0, (1.10 + 0.25 * sin(0.8 * bars) - in_) * near_, 0.0);
    vec3 at = vec3(BIG * cos(a + 1.05), -0.05, BIG * sin(a + 1.05));
    vec3 fw = normalize(at - ro);
    float lon = a + 0.9, lon1 = lon + 0.5;
    vec3 in0 = BIG * vec3(cos(lon), 0.0, sin(lon)) + vec3(0.0, 0.10 * sin(0.7 * bars), 0.0), in1 = BIG * vec3(cos(lon1), 0.0, sin(lon1));
    float push = smoothstep(0.0, 1.0, open_);
    ro = mix(ro, in0, push);
    fw = normalize(mix(fw, normalize(in1 - in0), push));
    float roll = 0.3 * sin(0.4 * bars) * (1.0 - push) + 0.35 * bars * push;
    vec3 rt = normalize(cross(vec3(sin(roll) * fw.z, cos(roll), -sin(roll) * fw.x), fw));
    vec3 up = cross(fw, rt);
    float focal = uCamFocal * mix(0.78, 0.60 * near_, push) * mix(0.8, 1.0, clamp(uSceneView.x, 0.45, 1.0));
    vec3 rd = normalize(mat3(rt, up, fw) * (uCamBasis * vec3(uv, focal)));
    float px = 1.4 / (uResolution.y * max(focal, 0.2));

    // Every cut holds the axis of the ring, so the ray meets them in the order in which it goes round that axis.
    vec3 col = vec3(0.0);
    int cuts = uSteps < 72.0 ? CO_CUTS / 2 : CO_CUTS;
    float gap = CO_TAU / float(cuts), turn = ro.x * rd.z - ro.z * rd.x > 0.0 ? 1.0 : -1.0;
    float eye = atan(ro.z, ro.x);
    eye += CO_TAU * floor((mix(a, lon, push) - eye) / CO_TAU + 0.5);
    float from = eye / gap, first = turn > 0.0 ? ceil(from) : floor(from);
    float run = 1.0 - sqrt(kick), runOn = pump * smoothstep(0.02, 0.6, kick), through = 1.0;
    for (int i = 0; i < CO_CUTS / 2; i++) {
        if (i >= cuts / 2 || through < 0.03) break;
        float ph = (first + turn * float(i)) * gap;
        vec2 e = vec2(cos(ph), sin(ph));
        float dn = rd.z * e.x - rd.x * e.y;
        float t = (ro.x * e.y - ro.z * e.x) / (abs(dn) < 1e-5 ? 1e-5 : dn);
        if (t < 0.03) continue;
        vec3 p = ro + rd * t;
        vec2 q = vec2(dot(p.xz, e) - BIG, p.y);
        q += (0.02 + 0.06 * uWarp + 0.04 * uTurbulence) * sin(3.0 * q.yx + 3.0 * ph + gSpin);
        if (dot(q, q) > 1.0 || q.x < -BIG + 0.02) continue;
        float f = px * t * pow(max(abs(dn), 0.05), -0.75);
        float which = mod(first + turn * float(i), float(cuts));
        float note = sndChroma(mod(which * 5.0, 12.0)); note *= note * live * pump;
        float far = abs(fract((ph - mix(a, lon, push)) / CO_TAU + 0.5) - 0.5) * 2.0;
        float ring = runOn * exp(-40.0 * pow(far - 1.1 * run, 2.0));
        vec4 c = cut(q, ph, f, 0.03 + 0.10 * sin(ph) + 0.05 * sin(3.0 * ph), note);
        // A slice seen along its edge thins out to nothing.
        float thin = smoothstep(0.05, 0.24, abs(dn));
        float air = exp(-0.30 * t) * smoothstep(0.03, 0.35, t) * thin;
        // Flown through, the slices are open round the line of flight.
        float gate = mix(1.0, smoothstep(0.10, 0.34, length(q)), push);
        col += through * c.rgb * air * gate * (1.0 + mix(1.0, 0.6, push) * ring);
        through *= 1.0 - clamp(c.a * (0.82 + 0.25 * uShadow) * gate * thin * smoothstep(0.03, 0.35, t), 0.0, 0.97);
    }

    // The dark they hang in is itself a cut, so great that its islands are as wide as the sky.
    if (through > 0.02) {
        vec3 s = growBackdrop(rd, 0.3);
        vec2 g = 0.86 * s.xy;
        g += 0.07 * sin(3.6 * g.yx + vec2(0.31, -0.23) * mt) + 0.03 * sin(7.9 * g.yx + vec2(-0.4, 0.27) * mt + vec2(0.0, 1.7));
        vec4 far = cut(g, 0.3 * s.z + 2.0, 1.6 * px, 0.50, 0.0);
        float fl = 0.5 + 0.5 * sin(4.2 * g.x + 3.1 * g.y + 0.2 * mt);
        col += through * (far.rgb * 0.62 + ink(0.55 + 0.15 * fl) * (0.07 + 0.18 * fl * fl)) * (1.0 + 0.8 * uBackLayer);
    }

    col *= (1.0 + 0.5 * uFrontLayer) * (0.6 + 0.4 * clamp(uIntensity, 0.0, 2.0));
    col = max(col, 0.0) * 1.7;
    col = col / (1.0 + 0.55 * max(col.r, max(col.g, col.b)));
    fragColor = vec4(grade(col * 1.2), 1.0);
}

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
//#include lib_nebula

// Nebula Storm: a world of floating ink, marbled by the music.
//
// Shape: marbled ink on a sphere that turns itself inside out.
// The skin of a giant planet is a marbler's bath. Beads of ink fall out of the sky and land on the beat; each
// drop spreads and shoves every older drop aside without mixing (the closed-form marbling of Lu and Jaffer,
// "Mathematical Marbling": a drop of radius r carries a point at distance d to sqrt(d^2 + r^2), a comb drags it
// by z u^d, and a picture is read by undoing the strokes, newest first). So the whole history is a function of
// the beat count, and any frame can be drawn from nothing.
//
// The world itself bends: the bath is a sphere through the point below the eye whose curvature can take either
// sign. Calm music leaves it a planet with a horizon and moons; the build flattens it into an endless sea; the
// drop folds it up over the eye until the storm is the sky as well. Its chart is stereographic, so the ink keeps
// its shapes at every curvature.
// One liquid pattern, warp fed by warp, lies over the whole frame, the sky in the bath's own inks: bands run from the sky across the
// outline of a form and bend over it. How far the forms sink into it, and how far it is mirrored, turns with the
// bars; a beat sends one ring out through all of it, bass drives the bands on, hats light the threads between.
// The eye travels all the while: round, in and out, up and down.
//
// Music: beat - a bead lands and spreads; bar - a comb is drawn through everything; kick - the newest drops
// swell; snare - the combs jerk; mids - the bath rocks; bass -
// the paint stands up; hats - gold leaf glints on the ridges; build - bar by bar the combs
// close up into feathers and the storms wind; drop - the storms throw their arms and the world closes; phrase -
// the inks and the storms move on, over its last bar.
// Knobs: 0 PULSE "Ink drops", 1 TEXTURE "Paint relief", 2 FLOW "Storm winding", 3 TONE "Ink colours",
// 4 BUILD "Comb feathers", 5 SPACE "World curl".
// Complexity combs finer, Chaos and Warp stir the bath, Energy the drops' size. Spawn adds satellites round the
// storms, Fractal a second finer comb, the layers bend near and far, Life's births are baths within the bath.
// Cost: no march; 14 drops, 4 combs and 3 storms undone once a pixel, the pixel's own footprint carried through
// every stroke, so the edges and the relief need no second read.

/** A walk that rests on whole numbers and glides to the next over the last bar of each phrase of eight. */
float stormWalk(float bars) {
    float x = bars / 8.0;
    return floor(x) + smoothstep(0.86, 1.0, fract(x));
}

/** Drops kept; the oldest shrink away unseen under the rest. */
#define ST_DROPS 14

float gKey;
float gBeat;
float gWide;

/** The point being undone and the two screen steps carried with it. */
vec2 gP;
vec2 gDx;
vec2 gDy;

/** One of the inks. Two are neutral: lamp black and shell white. */
vec3 stormInk(float n) {
    float k = floor(fract(n * 0.61803) * 7.0);
    float t = gKey + 0.09 * k;
    vec3 c = nebRich(pal(t), 0.5);
    if (k < 1.0) return mix(vec3(1.0, 0.95, 0.86), c, 0.08);
    if (k < 2.0) return c.brg * 0.16 + vec3(0.012, 0.012, 0.03);
    if (k < 3.0) return c * 0.95 + 0.03;
    if (k < 4.0) return c.gbr * 0.85 + 0.03;
    if (k < 5.0) return mix(c, vec3(1.0, 0.95, 0.88), 0.5);
    if (k < 6.0) return c * 0.42;
    return c.brg * 0.8 + 0.04;
}

/** Where beat n's drop lands on the chart. */
vec2 stormSpot(float n) {
    vec2 h = nebHash22(vec2(mod(n, 509.0) + 3.0, 17.0));
    return vec2((h.x * 2.0 - 1.0) * gWide, mix(-0.75, 2.3, h.y));
}

/** Undo a rotation by an angle a with slope da over the distance. */
void stormTurn(vec2 c, float a, float da) {
    vec2 d = gP - c;
    float h = max(length(d), 1.0e-4);
    mat2 r = nebRot(a);
    vec2 q = r * d;
    vec2 side = vec2(-q.y, q.x) * (da / h);
    gDx = r * gDx + side * dot(d, gDx);
    gDy = r * gDy + side * dot(d, gDy);
    gP = c + q;
}

/** Undo a comb: teeth `gap` apart, drawn along m by z. The profile is smooth, a tooth's drag dying away from it. */
void stormComb(vec2 m, float gap, float z, float shift) {
    vec2 n = vec2(-m.y, m.x);
    float x = (dot(gP, n) + shift) * NEB_TAU / gap;
    float e = exp(1.4 * (cos(x) - 1.0));
    float slope = -z * 1.4 * sin(x) * e * NEB_TAU / gap;
    gP -= m * z * e;
    gDx -= m * slope * dot(n, gDx);
    gDy -= m * slope * dot(n, gDy);
}

// The climb, x: 0 to 1 through a build, a step further with every bar of it and never at rest (the engine's own
// build-up is full within a second); let go over the drop's first moments. y: the bars counted, each eased in
// over its first half: what a new bar turns over is a wave of this, so it runs on through any section.
vec2 stormClimb(NebSong m) {
    float ph = clamp(SND_BAR_PHASE, 0.0, 1.0);
    float ease = smoothstep(0.0, 0.55, ph);
    float swell = smoothstep(0.1, 0.95, m.build);
    float up = 0.2 * swell;
    if (abs(SND_SECTION_STATE - 2.0) < 0.5) {
        float x = SND_SECTION_BARS + mix(ph, ease, 0.6);
        // A build that comes to nothing sinks with the engine's reading, which is 0.25 where it is given up.
        up += 0.8 * (1.0 - exp(-0.42 * x)) * smoothstep(0.25, 0.45, m.build);
    } else if (abs(SND_SECTION_STATE - 3.0) < 0.5) {
        up = max(up, 0.86 * exp(-6.0 * (SND_SECTION_BARS + ph)));
    }
    return vec2(up, floor(m.bars) + ease);
}

float gT;
/** How far the forms are given over to the flow, and how far the flow is mirrored: both come and go with the song. */
float gMelt1;
float gMirror;
float gRush;
/** Where the beat's ring starts in the flow, how far out it is by now, how strong; how bright the threads are. */
vec3 gAim = vec3(0.0, -0.3, 0.954);
vec2 gRing;
float gLine;

/**
 * The flow: one liquid pattern in every direction, warp fed by warp, that covers world and forms alike. A form
 * asks for it along the ray pushed by its normal, not at all at its outline, so the bands run on across the edge
 * and bend over what is there.
 */
vec3 stormFlow(vec3 d) {
    vec3 q = vec3(mix(d.x, sqrt(d.x * d.x + 0.004), gMirror) * 2.6, d.y * 4.4, d.z * 1.5);
    float x0 = length(d - gAim) - gRing.x;
    q += gRing.y * exp(-22.0 * x0 * x0);
    float a = 0.80;
    float f = 1.15;
    for (int i = 0; i < 4; i++) {
        float fi = float(i);
        q += a * sin(q.yzx * f + gT * vec3(0.23, -0.19, 0.16) * (1.0 + 0.4 * fi) + vec3(1.7, 0.6, 2.9) * fi);
        a *= 0.66;
        f *= 1.5;
    }
    // The same inks as the bath below, in bands with a gilt thread between.
    float v = (q.x + 0.7 * q.y + 0.4 * q.z) * 1.15 + 0.3 * gRush;
    float n = floor(v);
    float x = v - n;
    vec3 col = mix(stormInk(n + 60.0), stormInk(n + 61.0), smoothstep(0.90, 1.0, x));
    col *= 0.70 + 0.30 * sin(NEB_TAU * x) + 0.12 * cos(NEB_TAU * 3.0 * x);
    return col + vec3(1.0, 0.78, 0.42) * exp(-26.0 * min(x, 1.0 - x)) * 0.8 * gLine;
}

void main() {
    vec2 uv = view();
    NebIn k = nebSetup();
    NebSong m = nebSong();
    vec2 climb = stormClimb(m);
    float t = nebTime();
    float e = nebEnergy();
    float asp = uResolution.x / max(uResolution.y, 1.0);
    gKey = 0.55 + nebKeyShift(0.1) + 0.6 * nebKnob(3) + 0.13 * stormWalk(m.bars) + (0.04 + 0.12 * climb.x) * sin(1.6 * climb.y);
    gBeat = m.beats;
    gWide = mix(0.95, 1.5, clamp(asp, 0.0, 1.0));
    float chaos = nebChaos();

    // The drop section, held: 1 as it lands, opening again by the eighth bar.
    float drop = 0.0;
    if (abs(SND_SECTION_STATE - 3.0) < 0.5) {
        float bars = SND_SECTION_BARS + clamp(SND_BAR_PHASE, 0.0, 1.0);
        drop = smoothstep(0.0, 0.7, bars) * (1.0 - smoothstep(4.0, 8.0, bars));
    }
    gMelt1 = clamp(0.30 + 0.24 * sin(1.45 * climb.y + 0.5) + 0.22 * climb.x + 0.12 * drop, 0.0, 0.75);
    gMirror = clamp(0.5 + 0.9 * sin(0.8 * climb.y + 0.4) + drop, 0.0, 1.0);
    float since = fract(m.beats);
    gRing = vec2(1.7 * since, 0.55 * smoothstep(0.0, 0.1, since) * (1.0 - since) * (0.35 + 0.65 * e + 0.5 * m.kick));
    gLine = 0.40 + 0.75 * m.hat;
    gRush = 0.55 * t + 1.1 * clamp(sndShaped(SND_LOW), 0.0, 1.0) + 0.6 * m.kick;
    float build = climb.x;
    float hold = 0.35 + 0.65 * build;

    // The bath: y + bend/2 |p|^2 = 0, a planet at bend > 0, a plane at 0, a hollow world below 0.
    float bend = mix(0.44, 0.12, build) + 0.06 * sin(t * 0.13) + 0.20 * hold * sin(2.3 * climb.y);
    bend = mix(bend, -0.52, drop) + 0.75 * nebKnob(5) - 0.1 * uFrontLayer + 0.12 * uBackLayer;
    bend = clamp(bend, -0.62, 0.8);

    vec3 rd0 = camRayDir(nebRot(0.30 * sin(t * 0.57)) * uv);
    float dip = mix(0.62, 0.5, drop) + 0.16 * sin(t * 0.38);
    mat2 tip = nebRot(dip);
    vec3 rd = rd0;
    rd.yz = vec2(tip[0][0] * rd0.y - tip[0][1] * rd0.z, tip[0][1] * rd0.y + tip[0][0] * rd0.z);
    vec3 ro = vec3(0.0, 1.5 - 0.12 * uCamDolly, -1.25);

    float qa = 0.5 * bend;
    float qb = rd.y + bend * dot(ro, rd);
    float qc = ro.y + 0.5 * bend * dot(ro, ro);
    float disc = qb * qb - 4.0 * qa * qc;
    float th = -1.0;
    if (disc >= 0.0 && (qa <= 0.0 || qb < 0.0)) {
        float den = -qb + sqrt(disc);
        if (den > 1.0e-5) th = 2.0 * qc / den;
    }
    vec3 p = ro + rd * max(th, 0.0);
    float w = max(1.0 + 0.5 * bend * p.y, 1.0e-4);
    vec2 chart = p.xz / w;
    vec2 cx = dFdx(chart);
    vec2 cy = dFdy(chart);
    float foot = max(length(cx), length(cy));

    float spin = 0.13 * t;
    float near = 1.0 + 0.26 * sin(t * 0.44) - 0.12 * build;
    vec3 L = normalize(vec3(-0.55, 0.62, 0.35));
    vec3 gold = mix(vec3(1.0, 0.72, 0.32), pal(gKey + 0.2), 0.2);
    vec3 high = mix(nebRich(pal(gKey + 0.45), 0.2), vec3(1.0, 0.9, 0.78), 0.55);
    vec3 low = nebRich(pal(gKey + 0.3), 0.7).brg * 0.3 + vec3(0.0, 0.01, 0.05);

    // The sky (in the eye's own frame, so it stays in view however the world bends) over the planet: a dawn, a wide ring seen from under it, two moons turned out of the same inks.
    float up = clamp(rd0.y * 1.7 + 0.12, 0.0, 1.0);
    vec3 sky = mix(high, low, smoothstep(0.0, 0.85, up));
    gT = t;
    sky = mix(sky, stormFlow(rd0), 0.80 - 0.45 * smoothstep(0.35, 0.0, up));
    sky += nebStars(nebSky(rd0), 7.0, 2, vec2(0.0), 1.0, 0.35, m.hat, t) * smoothstep(0.35, 0.9, up);
    float rr = dot(rd0, normalize(vec3(-0.45 + 0.4 * sin(t * 0.33), 0.8, -0.5))) + 0.12;
    float rx = rr / 0.2;
    float rpx = fwidth(rr) + 1.0e-5;
    if (abs(rx) < 1.0) {
        // Each groove of the ring is a slot of the spectrum: it swells with it.
        float g = (rx * 0.5 + 0.5) * 22.0;
        float sp = sndSpectrum((floor(g) + 0.5) / 22.0);
        float f = abs(fract(g) - 0.5);
        float aw = rpx * 55.0;
        float on = 1.0 - smoothstep(0.16 + 0.3 * sp - aw, 0.16 + 0.3 * sp + aw, f);
        vec3 rc = mix(stormInk(floor(g) + 2.0), gold, 0.35) * (0.7 + 0.6 * sp);
        sky = mix(sky, rc, on * 0.9 * smoothstep(1.0, 0.9, abs(rx)));
    }
    for (int i = 0; i < 2; i++) {
        float fi = float(i);
        float az = -0.32 + 0.62 * fi + 0.24 * sin(t * (0.37 - 0.10 * fi) + fi * 2.0);
        vec3 mc = normalize(vec3(sin(az) * mix(0.1, 1.0, clamp(asp, 0.0, 1.0)), 0.27 + 0.13 * fi + 0.09 * cos(t * 0.41 + fi), cos(az)));
        float mr = (0.13 - 0.07 * fi) * (1.0 + 0.3 * sin(t * 0.3 + 2.0 * fi));
        vec3 o = rd0 - mc * dot(rd0, mc);
        float q = length(o) / mr;
        if (q < 1.0 && dot(rd0, mc) > 0.0) {
            vec3 mn = normalize(o / mr - mc * sqrt(1.0 - q * q));
            float lat = dot(mn, normalize(vec3(0.3, 1.0, 0.2))) * 4.5 + 0.35 * sin(mn.x * 5.0 + t * 0.3) + 0.2 * sin(mn.x * 11.0 - t * 0.2);
            float lf = fract(lat);
            float lw = fwidth(lat) + 1.0e-4;
            vec3 mcol = mix(stormInk(floor(lat) + 11.0 + 9.0 * fi), stormInk(floor(lat) + 12.0 + 9.0 * fi), smoothstep(1.0 - lw, 1.0, lf));
            mcol *= 0.22 + 1.15 * clamp(dot(mn, vec3(-0.6, 0.5, -0.62)), 0.0, 1.0);
            sky = mix(sky, mcol + high * 0.15 * q * q, smoothstep(1.0, 0.97, q));
        }
    }

    vec3 col = sky;
    if (th > 0.0) {
        gP = growBirths2(chart);
        gDx = cx;
        gDy = cy;
        // The whole bath turns, slowly, and rocks with the mids.
        // The eye sinks to the bath and lifts off it, over a place that wanders.
        gDx *= near;
        gDy *= near;
        gP = nebRot(spin) * ((gP - vec2(0.0, 0.8)) * near) + vec2(0.0, 0.8);
        gDx = nebRot(spin) * gDx;
        gDy = nebRot(spin) * gDy;
        float rock = 0.035 + 0.05 * clamp(sndShaped(SND_MIDDLE), 0.0, 1.2) + 0.12 * chaos;
        gP += rock * sin(gP.yx * vec2(3.1, 2.3) + t * vec2(0.6, 0.5)) + 0.06 * chaos * sin(gP.yx * 9.0 + t);

        float size = (1.0 + 1.1 * nebKnob(0)) * (0.85 + 0.15 * e);
        float line = 0.0;
        float seen = 1.0;
        float ink = -1.0;
        float rho = 0.0;
        vec2 grad = vec2(0.0);
        float rim = 0.0;

        // The storms: three whirls, wound by the build, thrown by the drop.
        for (int i = 0; i < 3; i++) {
            float fi = float(i);
            vec2 c = vec2(fi - 1.0, 0.75 + 0.9 * sin(fi * 2.1 + 1.3 * stormWalk(m.bars))) * vec2(0.62 * gWide, 1.0);
            c += 0.12 * vec2(sin(t * 0.21 + fi * 2.0), cos(t * 0.17 + fi));
            float wind = 1.6 + 0.7 * sin(t * 0.23 + fi * 1.7) + 2.0 * build + 1.9 * hold * sin(1.9 * climb.y + fi * 2.1) + 4.0 * drop + 5.0 * nebKnob(2) + 0.5 * m.kick;
            wind *= i == 1 ? -1.0 : 1.0;
            float reach = 0.42 + 0.16 * drop;
            float h = length(gP - c);
            float a = wind * exp(-h / reach);
            stormTurn(c, a, -a / reach);
        }

        // The strokes, newest first: a drop every beat, a comb every fourth.
        // Detail keeps the strokes: the full fourteen from its default up.
        float kept = clamp(floor(uSteps / 6.0), 7.0, float(ST_DROPS));
        float now = floor(gBeat);
        float part = gBeat - now;
        for (int i = 0; i < ST_DROPS; i++) {
            if (float(i) >= kept) break;
            float n = now - float(i);
            float age = part + float(i);
            float bar = mod(n, 4.0);
            if (bar < 0.5) {
                float ang = NEB_PI * nebHash1(mod(n, 509.0) + 7.0);
                float pull = 1.0 - exp(-2.2 * age);
                pull *= 1.0 - smoothstep(kept - 3.0, kept, age);
                float gap = mix(0.5, 0.26, clamp(build * (0.65 + 0.45 * sin(2.6 * climb.y)) + 0.6 * k.detail + 1.6 * nebKnob(4), -0.8, 1.3));
                stormComb(vec2(cos(ang), sin(ang)), gap, (0.2 + 0.13 * build + 0.07 * m.snare) * (1.0 + 1.5 * nebKnob(4)) * pull, n * 0.37);
                if (uFractal > 0.0) stormComb(vec2(-sin(ang), cos(ang)), gap * 0.4, 0.09 * uFractal * pull, n);
            }
            float swell = 1.0 - exp(-3.2 * age) * cos(5.0 * age);
            swell *= 1.0 - smoothstep(kept - 4.0, kept, age);
            float r = (0.2 + 0.3 * nebHash1(mod(n, 509.0) + 1.0)) * size * swell;
            r *= 1.0 + 0.12 * m.kick * exp(-0.5 * age) + 0.35 * uSpawn;
            if (r < 1.0e-3) continue;
            vec2 d = gP - stormSpot(n);
            float dd = dot(d, d);
            float dist = sqrt(max(dd, 1.0e-8));
            vec2 g = vec2(dot(d, gDx), dot(d, gDy)) / dist;
            float px = length(g) + 1.0e-6;
            float wide = 0.006 + 0.7 * px;
            float edge = (1.0 - smoothstep(wide, wide + 1.2 * px, abs(dist - r))) * min(1.0, 0.02 / px + 0.25);
            line += seen * edge;
            seen *= 1.0 - edge;
            if (dd < r * r) {
                ink = n;
                rho = dist / r;
                grad = g / r;
                rim = r;
                break;
            }
            float s = sqrt(1.0 - r * r / dd);
            float back = r * r / (dd * dd * max(s, 0.02));
            gDx = gDx * s + d * (back * dot(d, gDx));
            gDy = gDy * s + d * (back * dot(d, gDy));
            gP = stormSpot(n) + d * s;
        }

        // Bands: rings inside a drop, the old bath's long stripes under them all.
        float x;
        float id;
        if (ink > -0.5) {
            float rings = 2.0 + floor(3.0 * nebHash1(mod(ink, 509.0) + 5.0));
            x = pow(rho, 1.3) * rings;
            grad *= rings * 1.3 * pow(max(rho, 1.0e-3), 0.3);
            id = mod(ink, 509.0) * 3.0;
        } else {
            x = gP.y * 5.0 + 0.8 * sin(gP.x * 1.7);
            float sx = 1.36 * cos(gP.x * 1.7);
            grad = vec2(dot(vec2(sx, 5.0), gDx), dot(vec2(sx, 5.0), gDy));
            id = 40.0;
        }
        float px = length(grad) + 1.0e-6;
        float cell = floor(x);
        float f = x - cell;
        float blur = clamp(px, 0.0, 1.0);
        vec3 here = stormInk(id + cell);
        vec3 next = stormInk(id + cell + 1.0);
        vec3 prev = stormInk(id + cell - 1.0);
        float half1 = 0.5 * min(px, 1.0);
        vec3 base = mix(here, next, smoothstep(1.0 - half1, 1.0 + half1, f));
        base = mix(prev, base, smoothstep(-half1, half1, f));
        vec3 mean = (here + next + prev) / 3.0;
        base = mix(base, mean, smoothstep(0.35, 1.2, blur));
        // Fine veins of the same ink within a band.
        float vein = 0.5 + 0.5 * cos(x * NEB_TAU * 4.0);
        base *= 1.0 - 0.22 * vein * (1.0 - smoothstep(0.06, 0.2, px));

        // The relief: every band is a raised bead of paint. Its slope on screen, turned into the chart.
        float dome = sin(NEB_TAU * f) * (0.4 + 0.35 * clamp(sndShaped(SND_LOW), 0.0, 1.2) + 1.1 * nebKnob(1)) * (1.0 - smoothstep(0.12, 0.5, px));
        vec2 slope = dome * grad / max(px, 1.0e-6);
        // Chart axes on the screen: undo the footprint.
        float det = cx.x * cy.y - cx.y * cy.x;
        vec2 dir = abs(det) > 1.0e-12 ? vec2(slope.x * cy.y - slope.y * cx.y, slope.y * cx.x - slope.x * cy.x) / det : vec2(0.0);
        dir *= length(slope) / max(length(dir), 1.0e-6);
        vec3 nor = normalize(vec3(0.0, 1.0, 0.0) + bend * p);
        vec3 nb = normalize(nor - 0.55 * vec3(dir.x, 0.0, dir.y));

        float far = smoothstep(0.05, 0.35, foot * 18.0);
        float lit = clamp(dot(nb, L), 0.0, 1.0);
        vec3 ref = reflect(rd, nb);
        float fres = pow(1.0 - clamp(dot(nb, -rd), 0.0, 1.0), 4.0);
        float glint = pow(clamp(dot(ref, L), 0.0, 1.0), 40.0);
        vec3 paint = base * (0.36 + 0.95 * lit + 0.4 * drop * (1.0 - lit)) + mix(high, low, clamp(ref.y, 0.0, 1.0)) * (0.05 + 0.5 * fres);
        paint += vec3(1.0, 0.96, 0.9) * glint * 0.7;
        // Gold leaf on the drops' rims, flashing with the hats.
        float leaf = nebHash(floor(gP * 60.0));
        vec3 metal = gold * (0.45 + 0.9 * lit + 2.0 * glint);
        metal += gold * step(0.82, leaf) * m.hat * 1.2;
        paint = mix(paint, metal, clamp(line, 0.0, 1.0));

        // The next bead's shadow, closing in on the place it will land.
        float wait = 1.0 - part;
        vec2 nextSpot = nebRot(-spin) * (stormSpot(now + 1.0) - vec2(0.0, 0.8)) / near + vec2(0.0, 0.8);
        float sh = length(chart - nextSpot);
        paint *= 1.0 - 0.6 * part * (1.0 - smoothstep(0.03, 0.09 + 0.25 * wait, sh));
        // And the ring the last one sends out.
        float ringR = 1.6 * part;
        paint += high * nebFront(length(chart - nebRot(-spin) * (stormSpot(now) - vec2(0.0, 0.8)) / near - vec2(0.0, 0.8)), ringR, 0.03 + 0.05 * part) * (1.0 - part) * 0.35;

        float haze = 1.0 - exp(-0.02 * th * th * (1.0 - drop));
        col = mix(paint, high * 0.9, clamp(haze, 0.0, 1.0) * 0.7);
        // In the hollow world the chart runs away overhead: the light stands there.
        float zen = smoothstep(4.0, 22.0, length(chart)) * step(bend, 0.0);
        col = mix(col, high * 1.25, zen);
    }

    // The bead that will land on the next beat, falling, and one behind it: mirrors of ink.
    for (int i = 1; i <= 2; i++) {
        float n = floor(gBeat) + float(i);
        float left = float(i) - fract(gBeat);
        vec2 s = nebRot(-spin) * (stormSpot(n) - vec2(0.0, 0.8)) / near + vec2(0.0, 0.8);
        float ww = 1.0 / (1.0 + 0.25 * bend * bend * dot(s, s));
        vec3 at = vec3(s.x * ww, -0.5 * bend * dot(s, s) * ww, s.y * ww);
        vec3 nn = normalize(vec3(0.0, 1.0, 0.0) + bend * at);
        at += nn * (0.05 + 1.15 * left * left);
        float r = 0.075 + 0.04 * nebHash1(mod(n, 509.0) + 1.0);
        float hit = nebBall(ro, rd, at, r);
        if (hit > 0.0 && (th < 0.0 || hit < th)) {
            vec3 q = normalize(ro + rd * hit - at);
            float f = 1.0 - clamp(dot(q, -rd), 0.0, 1.0);
            vec3 body = stormInk(mod(n, 509.0) * 3.0);
            vec3 rf = reflect(rd, q);
            col = body * (0.25 + 0.8 * clamp(dot(q, L), 0.0, 1.0)) + mix(low, high, 0.5 + 0.5 * rf.y) * (0.15 + 0.85 * f * f);
            col += vec3(1.0) * pow(clamp(dot(rf, L), 0.0, 1.0), 60.0);
        }
    }
    col = col / (1.0 + 0.22 * col);
    fragColor = vec4(grade(col), 1.0);
}

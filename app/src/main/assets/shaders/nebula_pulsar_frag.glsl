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

// Nebula Pulsar: a young neutron star at the heart of its wind nebula, now a
// body in space you circle. Twin jets of blue synchrotron light shoot out
// along its spin axis as real cones of glowing gas, knotted and widening as
// they go; a glowing torus of hot, dusty gas girdles the star at right angles
// to them, its inner rim lit by the star and its far side shadowed by its own
// dust; a faint cage of warm filament sheets fills the sphere around; the star
// itself is a hard white point with a halo.
//
// Volume-marched, like the family's other 3D clouds (nebVolEmit, front to
// back). The spin axis leans 0.42 rad off +y and precesses a few degrees over
// a minute or so - motion inside the scene. The torus is built in the jets'
// own frame (distance to the axis, distance along it), so it always sits
// square to them, and its tilt toward the eye now comes from the geometry and
// the orbit, not from a squashed ellipse.
//
// ---- the system ---------------------------------------------------------------
//
// The star wears its MAGNETOSPHERE: two shells of dipole field lines
// (r = L sin^2 theta, six planes of them), with plasma running along them on the
// beat. It sweeps two LIGHTHOUSE BEAMS round its spin axis, one turn a bar. A
// bloated COMPANION orbits it and is being pulled apart, its stream spiralling
// into the torus. Three small PULSAR PLANETS circle, solid. A kick throws a
// ripple outward across the torus's plane.
//
// ---- camera -----------------------------------------------------------------
//
// The shared rig, object-centred: camAround at PU_CAM_R, one turn per 1024
// world units of travel (CAM_SPIN_UNIT), so the rig's 8192 wrap is a whole
// number of turns and never shows. Nothing in the world depends on z or on
// travel, so there is no other wrap to fit. The dolly can pull the eye in to
// 0.65 * PU_CAM_R = 2.47, outside the PU_BOUND sphere the march runs in, so
// the eye never starts inside the gas and never meets the star.
//
// ---- audio ------------------------------------------------------------------
//
// As in the flat style: each beat (SND_KICK_ENV) FIRES A PULSE UP BOTH JETS:
// a bright knot leaves the star at the beat and races outward along the cones
// as the beat's envelope falls, fading as it goes. It brightens only the gas
// of the jet where it is, never the frame. Knots in the jets stream outward on
// uFlowTime, so loud passages run them faster. Bass (sndShaped(SND_LOW))
// thickens the torus. The hats twinkle the field stars. The key turns the
// jets' hue. Overall level follows SND_INTENSITY gently.
//
// ---- macros and knobs -------------------------------------------------------
//
// Speed is already in uTime and uFlowTime (nebTime, nebFlow): the knots'
// streaming and the precession. Complexity: uMorph adds octaves to the torus
// and the cage (nebVolOctaves, at most four). Chaos: uWarp/uTurbulence curl
// the whole nebula through nebWarp3, bending the jets; uTwist via view().
// Colour: jets, torus and filaments from pal(). Energy: uIntensity scales the
// beat pulse and the torus swell (nebEnergy). Space: the rig.
//
// Knobs (uKnob, exactly 0.5 = the tuned look): k0 PULSE the beat knot's
// brightness, k1 TEXTURE the noise scale of the torus and cage, k2 FLOW how
// far the beat's knot races out, k3 TONE the jets' hue, k4 BUILD the torus
// glow, k5 SPACE the jets' reach.
//
// ---- why the march is safe --------------------------------------------------
//
// There is no distance estimate to get wrong: the gas is a participating
// medium sampled at bounded steps (nebVolDt, growing with depth, lengthened
// when Detail is short), inside one ray-sphere bound (nebSphere), in one loop
// bounded by NEB_VOL_MAX and broken on uSteps. The only surface is the star,
// an exact ray-sphere test that ends the march where it is hit. Every density
// is a smooth falloff times noise in 0..1, so no step can blow up.

#define PU_CAM_R 3.8
/** The sphere every piece of gas lives in, world units. */
#define PU_BOUND 1.95
/** The neutron star's radius. */
#define PU_STAR_R 0.035
/** The torus's major radius. */
#define PU_RING_R 0.42

float gT;
float gFlow;
float gOct;
float gTex;
float gReach;
float gPulsePos;
float gPulse;
float gTorusW;
/** The field lines' azimuth and the plasma's run along them. */
float gField;
float gRun;
/** The spin axis and two unit vectors across it. */
vec3 gAxis;
vec3 gAcrossU;
vec3 gAcrossV;

/** The torus's smooth envelope at (distance to axis c, distance along it s): no noise, for the light tap. */
float torusShape(float c, float s) {
    vec2 d = vec2(c - PU_RING_R, s * 1.35);
    return exp(-dot(d, d) / (gTorusW * gTorusW));
}

/**
 * What the field holds at a point (lib_nebula_field): the torus's dust (its density here) and its
 * envelope, the light reaching it from the star, the jets' envelope, knots, beat pulse and halo, the
 * squared radius (the wind nebula), the filament cage's sheet and mask, and the distance across the axis.
 */
struct NebHit {
    float dens;
    float tor;
    float lit;
    float jetEnv;
    float knots;
    float pulse;
    float halo;
    float r2;
    float sheet;
    float cageMask;
    float c;
    float field;
};

NebHit nebMap(vec3 p, float oct) {
    NebHit h;
    vec3 q = nebWarp3(p, gT);
    h.r2 = dot(q, q);

    // The jets' frame: s along the axis, c across it.
    float s = dot(q, gAxis);
    float sa = abs(s);
    vec3 across = q - gAxis * s;
    float c = length(across);
    h.c = c;

    // Jets: a cone, knotted, fading with distance from the star.
    float width = 0.03 + 0.085 * sa;
    float core = exp(-(c * c) / (width * width));
    float reachFade = 1.0 - smoothstep(0.7 * gReach, gReach, sa);
    h.jetEnv = core * exp(-sa * 1.5) * smoothstep(0.03, 0.09, sa) * reachFade;
    h.knots = 0.0;
    h.pulse = 0.0;
    h.halo = 0.0;
    if (h.jetEnv > 0.004) {
        float side = step(0.0, s) * 5.0;
        h.knots = nebValue3(vec3(sa * 7.0 - gFlow * 0.6 - gT * 0.15,
                                 dot(across, gAcrossU) / width * 0.8,
                                 dot(across, gAcrossV) / width * 0.8 + side));
        float pulseD = (sa - gPulsePos) / 0.08;
        h.pulse = exp(-pulseD * pulseD) * gPulse * reachFade;
        // The knot's wider glow just around the cone.
        h.halo = exp(-(c * c) / (9.0 * width * width));
    }

    // The torus, square to the jets, lit from the star at its centre.
    h.tor = torusShape(c, s);
    h.dens = 0.0;
    h.lit = 0.0;
    if (h.tor > 0.01) {
        float tex = nebFbm3(q * (4.5 * gTex) + vec3(gT * 0.02, 0.0, 0.0), oct);
        h.dens = h.tor * (0.45 + 0.9 * tex);
        // One tap toward the star: the dust between it and this sample.
        vec3 inward = q - normalize(q) * 0.09;
        float sIn = dot(inward, gAxis);
        h.lit = nebLightTap(torusShape(length(inward - gAxis * sIn), sIn), 1.6);
    }

    // Dipole field lines: on a line r = L sin^2 theta, and only in six planes.
    h.field = 0.0;
    float r = sqrt(h.r2);
    if (r < 1.3 && c > 0.02) {
        float sin2 = c * c / max(h.r2, 1e-4);
        vec2 az = vec2(dot(across, gAcrossU), dot(across, gAcrossV)) / c;
        az = vec2(cos(gField) * az.x + sin(gField) * az.y, cos(gField) * az.y - sin(gField) * az.x);
        // |sin 3 az|, zero on six half-planes; times c, the distance from the plane.
        float plane = abs(az.y * (3.0 - 4.0 * az.y * az.y)) * c / 3.0;
        float d1 = r - 0.62 * sin2;
        float d2 = r - 1.15 * sin2;
        float line = exp(-min(d1 * d1, d2 * d2) * 1200.0) * exp(-plane * plane * 1500.0);
        // Plasma running from pole to equator.
        h.field = line * (0.35 + 0.65 * pow(0.5 + 0.5 * cos(sin2 * 9.0 - gRun), 3.0)) * smoothstep(0.08, 0.2, r);
    }

    // The filament cage: thin sheets of warm gas, faint, round the star.
    h.cageMask = exp(-sqrt(h.r2) * 1.6) * (1.0 - smoothstep(1.5, PU_BOUND, sqrt(h.r2)));
    h.sheet = 0.0;
    if (h.cageMask > 0.02) {
        float n = nebFbm3(q * (1.9 * gTex) + vec3(3.1, 7.7, 1.3), min(oct, 3.0));
        h.sheet = pow(max(1.0 - abs(2.0 * n - 1.0) * 3.0, 0.0), 2.0);
    }
    return h;
}

//#include lib_nebula_field

void main() {
    vec2 uv = view();
    nebSetup();
    gT = nebTime();
    gFlow = nebFlow();
    float e = nebEnergy();
    float beat = clamp(SND_KICK_ENV, 0.0, 1.0);
    float bass = clamp(sndShaped(SND_LOW), 0.0, 1.3) * e;
    float swell = clamp(SND_INTENSITY, 0.0, 1.5);
    float hats = clamp(SND_HAT_ENV, 0.0, 1.0);
    gOct = nebVolOctaves(3.0);
    float key = nebKeyShift(0.1) + 0.12 * (gNebIn.tone - 0.5);
    gTex = 0.8 + 0.4 * gNebIn.texture;
    gReach = 1.7 * (0.8 + 0.4 * gNebIn.space);
    float build = 0.6 + 0.8 * gNebIn.build;

    // The spin axis: leaning off +y, precessing slowly about it.
    float tilt = 0.42 + 0.05 * sin(gT * 0.09);
    float ph = 0.3 + 0.5 * sin(gT * 0.05);
    gAxis = normalize(vec3(sin(tilt) * cos(ph), cos(tilt), sin(tilt) * sin(ph)));
    gAcrossU = normalize(cross(gAxis, vec3(0.0, 0.0, 1.0)));
    gAcrossV = cross(gAxis, gAcrossU);

    // The beat's knot, racing out along both jets as its envelope falls.
    gPulsePos = 0.06 + gReach * (0.55 + 0.5 * gNebIn.flow) * (1.0 - beat);
    gPulse = sqrt(beat) * e * (0.5 + gNebIn.pulse);
    gTorusW = 0.075 + 0.04 * bass;
    NebSong m = nebSong();
    key += 0.16 * (m.sect - 0.5);
    gField = m.bars * NEB_TAU * 0.25;
    gRun = m.beats * NEB_TAU;
    vec3 fieldCol;

    vec3 ro;
    vec3 rd;
    camAround(uv, PU_CAM_R, CAM_SPIN_UNIT, ro, rd);

    vec3 jetCol = nebEmission(0.58 + key, 0.45);
    vec3 torusCol = nebEmission(0.08 + key, 0.35);
    vec3 cageCol = nebEmission(0.95 + key, 0.1);
    fieldCol = nebEmission(0.4 + key, 0.4) * (5.0 + 5.0 * m.build);

    // The star: an exact hit that ends the march there.
    vec2 hs = nebSphere(ro, rd, vec3(0.0), PU_STAR_R);
    bool starHit = hs.y > 0.0;

    // The pulsar's planets: solid, lit by the star.
    float tHit = 1e5;
    vec3 world = vec3(0.0);
    for (int i = 0; i < 3; i++) {
        float fi = float(i);
        float r = 0.78 + 0.34 * fi;
        vec3 at = nebOrbit(r, 0.5 * sin(fi * 2.1) - 0.2, 1.9 * fi, gT * 0.22 / (r * sqrt(r)) + 2.4 * fi);
        float th = nebBall(ro, rd, at, 0.045 + 0.025 * nebHash1(fi + 1.0));
        if (th < 0.0 || th > tHit) continue;
        tHit = th;
        vec3 n = normalize(ro + rd * th - at);
        world = nebPlanet(n, rd, normalize(-at), mix(vec3(0.4, 0.3, 0.25), pal(0.2 + 0.3 * fi + key), 0.4),
                          jetCol * (1.6 + m.kick), gT * 0.3);
    }

    vec4 acc = vec4(0.0, 0.0, 0.0, 1.0);
    // The bounding sphere, widened by growSlack while a grow control is on (lib_grow: a twin, children, a
    // layer opened); as it was at rest.
    vec2 tb = nebSphere(ro, rd, vec3(0.0), PU_BOUND + growSlack(PU_BOUND, 1.0, 0.2));
    if (tb.y > 0.0) {
        float tEnd = min(starHit ? min(tb.y, hs.x) : tb.y, tHit);
        float tt = tb.x + nebDither() * 0.03;
        for (int i = 0; i < NEB_VOL_MAX; i++) {
            if (float(i) >= uSteps) break;
            if (tt > tEnd) break;
            vec3 p = ro + rd * tt;
            float dt = nebVolDt(tt - tb.x, 0.024, 0.014);
            NebHit at = nebField(p, gOct);
            // Near the narrow jets, take finer steps so the cones do not alias.
            dt *= mix(0.55, 1.0, smoothstep(0.0, 0.2, at.c));

            vec3 emit = vec3(0.0);
            float sigma = 0.0;

            // Jets: a cone, knotted, fading with distance from the star.
            if (at.jetEnv > 0.004) {
                emit += jetCol * at.jetEnv * (0.5 + 0.9 * at.knots) * (0.95 + 1.8 * at.pulse) * 9.0;
                // The knot's wider glow just around the cone.
                emit += jetCol * at.pulse * at.halo * 1.4;
            }

            // The torus, square to the jets, lit from the star at its centre.
            if (at.tor > 0.01) {
                emit += torusCol * at.dens * (0.35 + 0.9 * at.lit) * build * 5.0;
                sigma += at.dens * 3.0;
            }

            // The inner wind nebula: a soft glow round the star.
            emit += torusCol * exp(-at.r2 * 7.0) * 0.45;

            // The filament cage: thin sheets of warm gas, faint, round the star.
            if (at.cageMask > 0.02) emit += cageCol * at.sheet * at.cageMask * 0.55;
            emit += fieldCol * at.field;

            nebVolEmit(acc, emit, sigma, dt);
            if (acc.a < NEB_TRANS_MIN) break;
            tt += dt;
        }
    }

    // The neutron star: the hard point, then its halo by the ray's closest
    // approach to the centre (seen through whatever gas is in front).
    float tc = max(-dot(ro, rd), 0.0);
    float dc = length(ro + rd * tc);
    vec3 star = vec3(0.9, 0.95, 1.0);
    vec3 col = acc.rgb;
    if (starHit) col += acc.a * star * 1.6;
    col += acc.a * star * (exp(-dc * dc * 1400.0) * 1.2 + exp(-dc * 16.0) * 0.16);

    vec3 bg = pal(0.68 + key) * 0.012 + nebStars(nebSky(rd), 8.0, 2, vec2(0.0), 1.0, 0.2, hats, gT);
    col += acc.a * (tHit < 1e5 ? world : bg * (starHit ? 0.0 : 1.0));

    float shine = 0.4 + 0.6 * acc.a;
    // The lighthouse beams, square-ish to the spin axis, one turn a bar.
    float turn = m.bars * NEB_TAU;
    vec3 beam = normalize(gAcrossU * cos(turn) + gAcrossV * sin(turn) + gAxis * 0.55);
    vec3 white = mix(jetCol, vec3(1.0), 0.5);
    col += shine * white * nebStreak(ro, rd, beam * 0.05, beam * 2.3, 0.035) * (0.45 + 0.5 * m.kick);
    col += shine * white * nebStreak(ro, rd, -beam * 0.05, -beam * 2.3, 0.035) * (0.45 + 0.5 * m.kick);
    // The companion and the stream torn from it.
    float orb = gT * 0.16 + 1.0;
    vec3 comp = nebOrbit(1.45, 0.28, 0.6, orb);
    vec3 warm = mix(nebEmission(0.1 + key, 0.5), vec3(1.0), 0.2);
    float td;
    float dc2 = nebRayPoint(ro, rd, comp, td);
    col += shine * warm * (exp(-dc2 * dc2 * 260.0) * 0.9 + exp(-dc2 * 14.0) * 0.18);
    vec3 prev = comp;
    for (int i = 1; i <= 6; i++) {
        float k = float(i) / 6.0;
        vec3 next = nebOrbit(mix(1.45, PU_RING_R, sqrt(k)), 0.28 * (1.0 - k), 0.6, orb + 2.6 * k);
        col += shine * warm * nebStreak(ro, rd, prev, next, 0.022) * (0.7 - 0.45 * k);
        prev = next;
    }
    // The kick's ripple crossing the torus's plane.
    float tr;
    float x;
    float R = PU_RING_R + 1.3 * (1.0 - m.kick);
    float ripple = nebDisc(ro, rd, vec3(0.0), gAxis, R - 0.09, R + 0.02, tr, x);
    col += shine * torusCol * ripple * x * m.kick * 0.7;
    col *= 0.85 + 0.15 * swell;
    col *= 0.75 + 0.25 * (1.0 - smoothstep(0.4, 2.2, length(uv)));
    fragColor = vec4(grade(col), 1.0);
}

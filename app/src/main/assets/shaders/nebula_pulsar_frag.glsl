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

// Nebula Pulsar: a neutron star that keeps growing into other solids, over a sea of its own magnetism,
// drawn as op art.
//
// Fractal family: the Mandelbulb, its power a real number.
//
// The star is a Mandelbulb folded into five rays about its pole (puStar), tumbling, so it
// has no front. Its power is a real number and never rests: the body melts from bud to
// horned solid to blossom to coral with no cut anywhere.
//
// Under it the field is made visible: stripes of equal strength on a swelling sea
// (puField), pinched where ropes of plasma go in. Three ropes, no two alike: a fat cable
// out of the star's crown, a slack cage on its other side, a great thin braid arching up
// out of the sea behind. On the shore in front turn a striped trefoil knot and a fallen halo.
// In the sky its pulses go out as rings, and where a lighthouse beam crosses them every
// ring changes to its opposite colour.
//
// ---- audio ------------------------------------------------------------------
//
//   notes    move the star's power: it regrows as another solid
//   kick     the star swells and a pulse goes out, over the sky, the sea and along the ropes
//   snare    the beams jump on; the ropes' strands twang
//   bass     the sea heaves
//   mids     turn the fractal's inner angles (its lobes slide); ropes open to cages
//   hats     the strands' edges and the star's ridges flicker
//   build    the star folds itself into a bud, the ropes wind up tight, stripes crowd in
//   drop     it bursts into full blossom and its ropes are torn off as halos turning round it
//   bars     in a build, each bar melts the star to a simpler solid in other inks, the rings are drawn back in
//   section  the inks
//
// ---- the six knobs ----------------------------------------------------------
//
//   0 PULSE    Star beat        how hard the star swells and the rings jump
//   1 TEXTURE  Fold detail      a smooth solid .. carved, pored and jewelled
//   2 FLOW     Field storm      calm stripes and tight ropes .. swirling sea and wild cages
//   3 TONE     Inks             turns the hues; the star from enamel to black mirror
//   4 BUILD    Star shape       bud .. horned .. blossom .. coral (the bulb's power)
//   5 SPACE    Star size        a far small star on a wide sea .. a giant overhead
//
// Speed is in uTime (drift, winding, the sky's pulses). Complexity (uMorph) folds the
// star once more and adds strands. Chaos (uWarp, uTurbulence) shears the field and
// loosens its folds. Energy scales the reactions. Fractal raises its power and
// folds it finer. Spawn, Life and the layers grow more stars.

#define PU_STEPS 84
#define PU_FAR 22.0
#define PU_SEA -1.55
#define PU_BULB 7

float gT;
float gKey;
float gKick;
float gBeat;
float gBuild;
float gDrop;
float gCage;     // 0 cable .. 1 cage
float gStrands;
float gGirth;
float gHeave;
float gShear;
float gTwang;
float gPower;    // the bulb's
vec2 gTurn;      // its inner angles
int gBulb;
float gSwell;
float gRay;      // how far its rays have turned
float gMirror;
float gRush;     // rings drawn back in by the build, whole ones
mat2 gLand;      // the shore goes part of the way round with the eye
float gFine;     // inlay lines to the fold
vec3 gStar;      // the star's middle
mat2 gLook;
mat2 gNod;
// how the three ropes are turned: the first (A) and second (B) about y, then x; the third (C) about y alone
mat2 gRopeAY;
mat2 gRopeAX;
mat2 gRopeBY;
mat2 gRopeBX;
mat2 gRopeCY;
vec3 gAim;       // from the eye to the star, and across
vec3 gSide;
vec3 gUp;

// what the last map() found
float gWhat;     // 0 sea, 1 strand, 2 bead, 3 star, 4 knot, 5 fallen halo
float gId;
float gLen;      // along the rope, radians
float gPhi;      // the field under the point
float gSec;
vec4 gTrap;      // the star's orbit

/**
 * A rope along a circle of radius R in the local plane (u across, y up, v through), centred at the
 * origin of q: the distance to its nearest strand, and to the bead running along it.
 */
float puRope(vec3 q, float R, float id, float thick, float strands, out float bead) {
    float rho = length(q.xy);
    float a = rho > 1e-4 ? atan(q.y, q.x) : 0.0;
    vec2 s = vec2(rho - R, q.z);
    float r = length(s);
    bead = 1e3;
    float open = thick * (0.16 + 0.62 * gCage * (0.55 + 0.45 * cos(2.0 * (a - 1.5707963))));
    float bound = open + 0.20;
    gLen = a;
    if (r > bound + 0.4) return r - bound;
    // The bead: one a beat from foot to foot; on a whole ring, round and round.
    float span = mix(NEB_PI, NEB_TAU, gDrop);
    float at = gBeat * span;
    float da = a - at;
    da -= NEB_TAU * floor(da / NEB_TAU + 0.5);
    float bulge = exp(-da * da * R * R * 9.0) * gKick;
    open *= 1.0 + 0.9 * bulge;
    bead = length(vec2(r, da * R)) - (0.05 + 0.17 * gKick) * thick;
    float wind = 2.0 + floor(4.0 * id);
    float ph = r > 1e-5 ? atan(s.y, s.x) : 0.0;
    float seg = NEB_TAU / strands;
    float w = ph + wind * a + gT * (0.6 + 0.5 * id) + 4.0 * gBuild * sin(a) + 0.25 * gTwang * sin(a * 9.0);
    w -= seg * floor(w / seg + 0.5);
    float g = (0.052 + 0.03 * (1.0 - gCage)) * gGirth * thick * (1.0 + 0.8 * bulge);
    gSec = w / seg;
    // Strands wound steeply stand closer than their cross-section says.
    float slope = (wind + 4.0 * gBuild + 2.0 * gTwang) * max(open, 0.6 * r) / max(R, 0.5);
    return (length(vec2(r * cos(w) - open, r * sin(w))) - g) / sqrt(1.0 + slope * slope);
}

/** The star at p, in its own space: a bulb of radius about 1.15 with a mirror through x = 0. */
float puStar(vec3 p) {
    float far = length(p) - 1.32;
    if (far > 0.25) return far;
    // Folded into one of ten half wedges about its pole: the whole body is a five-rayed solid, never a front and a back.
    float turn = atan(p.y, p.x) + gRay;
    float wedge = NEB_TAU / 5.0;
    turn = abs(turn - wedge * floor(turn / wedge + 0.5));
    vec3 c = vec3(length(p.xy) * vec2(cos(turn), sin(turn)), p.z);
    vec3 z = c;
    float dr = 1.0;
    float r = length(z);
    vec4 trap = vec4(1e3);
    for (int i = 0; i < PU_BULB; i++) {
        if (i >= gBulb || r > 2.0) break;
        float th = acos(clamp(z.z / max(r, 1e-6), -1.0, 1.0));
        // The turn counted from the mirror: any power is then whole, and everything comes in pairs.
        float ph = abs(z.x) + abs(z.y) > 0.0 ? abs(atan(z.y, z.x)) : 0.0;
        float zr = pow(max(r, 1e-6), gPower - 1.0);
        dr = zr * gPower * dr + 1.0;
        zr *= r;
        th = th * gPower + gTurn.x;
        ph = ph * gPower + gTurn.y;
        z = zr * vec3(sin(th) * cos(ph), sin(th) * sin(ph), cos(th)) + c;
        r = length(z);
        trap = min(trap, vec4(abs(z), r));
    }
    gTrap = trap;
    return 0.42 * log(max(r, 1e-6)) * r / dr;
}

/** The field's strength at sea point g, and the height it pushes it to. */
vec2 puField(vec2 g) {
    g += gShear * vec2(sin(g.y * 0.9 + gT * 0.3), sin(g.x * 1.1 - gT * 0.26));
    float phi = 0.42 * sin(g.x * 0.83 + gT * 0.13) * sin(g.y * 0.39 + 0.6) + 0.25 * sin(g.x * 0.37 - g.y * 0.785 + gT * 0.21);
    // Two poles where the great braid goes in, and the star's own shadow drawing the stripes to it.
    vec2 p1 = g - vec2(-2.7, 2.6);
    vec2 p2 = g - vec2(3.3, 2.6);
    float e1 = exp(-dot(p1, p1) * 0.7);
    float e2 = exp(-dot(p2, p2) * 0.7);
    float r = length(g - gStar.xz);
    float e3 = exp(-r * r * 0.35);
    phi += 1.5 * (e1 - e2) + 0.9 * e3;
    float wave = sin(r * 3.2 - 6.2831853 * gBeat) * exp(-r * 0.35) * gKick;
    return vec2(phi, e1 + e2 - 0.45 * e3 + 0.22 * wave);
}

float puSea(vec2 g) {
    vec2 f = puField(g);
    gPhi = f.x;
    float crest = 0.5 + 0.5 * cos(NEB_TAU * (f.x * 3.2 - gT * 0.22));
    return PU_SEA + gHeave * 0.55 * f.y + 0.065 * crest * (0.6 + max(f.y, 0.0));
}

/** On the shore: a trefoil knot, and a halo fallen on its edge. */
float puShore(vec3 p) {
    p.xz = gLand * p.xz;
    vec3 q = p - vec3(-0.80, PU_SEA - 0.12, -2.35);
    float d = length(q - vec3(0.0, 0.92, 0.0)) - 0.62;
    gWhat = 4.0;
    if (d < 0.2) {
        // A trefoil: one cord through itself, standing on nothing.
        q.y -= 0.92 + 0.05 * sin(gT * 0.9) + 0.04 * gKick;
        q.yz = nebRot(1.25 + 0.4 * sin(gT * 0.37)) * q.yz;
        q.xz = nebRot(0.5 * gT + 0.8 * gTwang) * q.xz;
        float a = atan(q.z, q.x);
        vec2 s = nebRot(1.5 * a) * vec2(length(q.xz) - 0.30, q.y);
        s.x = abs(s.x) - 0.135;
        d = (length(s) - 0.060 * (1.0 + 0.35 * sin(3.0 * a + gT))) * 0.6;
        gLen = a;
    }
    vec3 h = p - vec3(0.80, PU_SEA + 0.18, -2.1);
    float e = length(h) - 0.85;
    if (e < 0.2) {
        h.xz = nebRot(0.7) * h.xz;
        h.yz = nebRot(0.42) * h.yz;
        h.xy = nebRot(0.12 * gT) * h.xy;
        float r = length(h.xy);
        float a = atan(h.y, h.x);
        // A flat hoop, pierced and toothed; a bite is out of it.
        float cell = fract(a * 16.0 / NEB_TAU) - 0.5;
        float hoop = max(abs(r - 0.56) - 0.13 - 0.03 * cos(a * 32.0), abs(h.z) - 0.045 + 0.02 * abs(r - 0.56) / 0.13);
        hoop = max(hoop, 0.055 - length(vec2(cell * 0.22, r - 0.56)));
        hoop = max(hoop, 0.16 - length(h.xy - vec2(0.55, 0.0)));
        e = hoop * 0.75;
        if (e < d) gLen = a;
    }
    if (e < d) {
        d = e;
        gWhat = 5.0;
    }
    return d;
}

/** The sea, the star, its ropes and the shore; copies grown by lib_grow are of the star alone. */
float puWorld(vec3 p, bool alone) {
    vec3 s = p - gStar;
    s.xz = gLook * s.xz;
    s.yz = gNod * s.yz;
    float d = puStar(s / gSwell) * gSwell;
    gWhat = 3.0;
    if (alone) return d;
    float up = p.y - PU_SEA - 0.8 * gHeave - 0.1;
    float gd = up > 0.35 ? up : (p.y - puSea(p.xz)) * 0.55;
    if (gd < d) {
        d = gd;
        gWhat = 0.0;
    }
    float keep = 0.0;
    float ks = 0.0;
    for (int i = min(int(uSpawn), 0); i < 3; i++) {
        if (i < 0) continue;
        vec3 q;
        float R;
        float thick;
        float id;
        float strands;
        if (i == 0) {
            // The cable: out of the crown, over to the left and in at the chin; torn off, a halo.
            q = p - gStar - vec3(-1.02, 0.05, 0.62) * gSwell * (1.0 - gDrop);
            q.xz = gRopeAY * q.xz;
            q.yz = gRopeAX * q.yz;
            R = mix(1.05, 1.62, gDrop) * gSwell;
            thick = 0.62 + 0.45 * sndChroma(0.0);
            id = 0.2;
            strands = gStrands - 1.0;
        } else if (i == 1) {
            q = p - gStar - vec3(0.86, -0.12, 0.55) * gSwell * (1.0 - gDrop);
            q.xz = gRopeBY * q.xz;
            q.yz = gRopeBX * q.yz;
            R = mix(0.78, 2.05, gDrop) * gSwell;
            thick = 0.42 + 0.35 * sndChroma(7.0);
            id = 0.62;
            strands = gStrands + 2.0;
        } else {
            q = p - vec3(0.3, PU_SEA - 0.2 + 1.0 * gDrop, 2.6);
            q.xz = gRopeCY * q.xz;
            R = 3.0;
            thick = 0.9 + 0.5 * sndChroma(4.0);
            id = 0.9;
            strands = gStrands;
        }
        float bead;
        float e = puRope(q, R, id, thick, strands, bead);
        float l = gLen;
        if (e < d) {
            d = e;
            gWhat = 1.0;
            gId = id;
            keep = l;
            ks = gSec;
        }
        if (bead < d && gKick > 0.02) {
            d = bead;
            gWhat = 2.0;
            gId = id;
        }
    }
    float what = gWhat;
    float e = puShore(p);
    if (e < d) return e;
    gWhat = what;
    gLen = keep;
    gSec = ks;
    return d;
}

/** The world with lib_grow's twin, layers and births, one map call in a loop. */
float puMap(vec3 p) {
    bool idle = growIdle();
    vec3 q = p;
    float k = 1.0;
    if (!idle) {
        growFrame();
        k = growOpen(p, 0.18);
        vec3 c = growCentre();
        q = c + growOpened(p - c, k);
        q.y = p.y;
    }
    float d = 1e3;
    vec4 c = vec4(0.0);
    float s = 0.0;
    vec4 trap = vec4(1.0);
    for (int i = min(int(uSpawn), 0), n = growPasses(); i < n; i++) {
        if (i < 0 || i == 2 || (i == 1 && !(uSpawn > 0.0)) || (i > 2 && !growBorn(i - 3))) continue;
        float e = puWorld(i == 0 ? q : (i == 1 ? q - growSpawnShift(vec3(0.0, 0.0, 1.0), 2.0) : growBirthAt(i - 3, p)), i > 0);
        if (i == 0) {
            e *= k;
        }
        if (i > 2) e = growBirthDist(e);
        if (i > 0) e = growClearEye(e, p, 0.8);
        if (e < d) {
            d = e;
            c = vec4(gWhat, gId, gLen, gPhi);
            s = gSec;
            trap = gTrap;
        }
    }
    gWhat = c.x;
    gId = c.y;
    gLen = c.z;
    gPhi = c.w;
    gSec = s;
    gTrap = trap;
    return growClearEye(d, p, 0.30);
}

vec3 puInk(float t) {
    vec3 c = clamp(pal(t + gKey), 0.0, 1.0);
    return mix(c, vec3(1.0, 0.95, 0.88), 0.06 + 0.12 * (1.0 - dot(c, vec3(0.3, 0.6, 0.1))));
}

/** The inks at the hues asked for most, mixed once a pixel in one loop: every puInk() is a copy of the palette, and many of them make the first draw slow. */
const float HUES[4] = float[4](0.34, 0.47, 0.86, 0.985);
vec3 gInks[4];

/** The sky: the far star's pulses as rings, the beams that turn each ring to its opposite. */
vec3 puSky(vec3 d) {
    vec2 q = vec2(dot(d, gSide), dot(d, gUp)) / max(dot(d, gAim), 0.12);
    q = growBackdrop2(q, 0.10);
    q += 0.09 * sin(q.yx * 4.0 + vec2(gT * 0.7, -gT * 0.6) + 1.5 * sin(q * 3.0 + gT * 0.4)) * smoothstep(0.15, 0.7, length(q));
    float r = length(q);
    float a = r > 1e-4 ? atan(q.y, q.x) : 0.0;
    vec3 cream = vec3(1.0, 0.94, 0.84);
    vec3 hot = gInks[3];
    vec3 blue = gInks[0] * vec3(0.55, 0.62, 0.85);
    vec3 sea = gInks[1];
    // Rings crowd outward from the star, the waveform riding on them.
    float lr = log(max(r, 1e-3));
    float phase = 3.1 * lr - gT * 0.35 - 0.30 * gKick + gRush + 0.05 * sndWave(abs(a) / NEB_PI) * smoothstep(0.1, 0.5, r);
    float w = clamp(fwidth(lr) * 3.1, 1e-4, 0.5);
    float ring = smoothstep(-w, w, abs(fract(phase) - 0.5) - 0.25);
    float turn = gT * 0.35 + 0.35 * gTwang + 1.2 * r * (0.3 + gBuild);
    float beams = 3.0;
    float b = abs(fract((a + turn) * beams / NEB_TAU) - 0.5) * 2.0;
    float wb = clamp(2.0 * beams * 1.5 / (uResolution.y * max(r, 0.02) * uCamFocal), 1e-4, 0.5);
    float beam = smoothstep(0.62 - wb, 0.62 + wb, b);
    vec3 deep = gInks[0] * vec3(0.13, 0.10, 0.20) + 0.012;
    vec3 outC = mix(deep, hot * 0.85, ring);
    vec3 inC = mix(sea * 0.75, blue * 0.35, ring);
    vec3 c = mix(outC, inC, beam);
    // Hair rings between the broad ones, and a halo of rays close in round the star.
    float hair = 1.0 - smoothstep(0.0, 2.0 * w, abs(abs(fract(phase * 2.0 + 0.25) - 0.5) - 0.40) - 0.015);
    c = mix(c, mix(cream, blue, ring), 0.7 * hair * smoothstep(0.22, 0.5, r));
    return c;
}

void main() {
    vec2 uv = view();
    NebIn in0 = nebSetup();
    NebSong m = nebSong();
    float en = nebEnergy();
    gT = nebTime();
    float x = SND_SECTION_BARS + SND_BAR_PHASE;
    float st = floor(SND_SECTION_STATE + 0.5);
    // The build climbs by its bars, a step as each one lands. S counts all bars, so what sways on it finds a
    // new place every bar of a build however long; held lets go of it on the drop.
    float land = mix(smoothstep(0.0, 0.4, SND_BAR_PHASE), SND_BAR_PHASE, 0.35);
    float S = SND_BAR_COUNT + land;
    float climb = SND_SECTION_BARS + land;
    // What only loosens before a build is called; then the build itself, and it unwinds as the drop comes in.
    float hint = 0.9 * smoothstep(0.80, 1.0, m.build) * (1.0 - SND_IN_DROP);
    float held = max(hint, SND_IN_BUILD);
    gBuild = max(hint, min(1.15 * SND_CLIMB / sqrt(SND_CLIMB * SND_CLIMB + 14.0), 1.0));
    gDrop = SND_IN_DROP;
    float bass = clamp(sndShaped(SND_LOW), 0.0, 1.3) * en;
    float mid = clamp(sndShaped(SND_MIDDLE), 0.0, 1.3) * en;
    gKey = nebKeyShift(0.05) + 0.09 * smoothstep(0.4, 0.6, m.sect) + 0.16 * held * sin(S * 2.6) + 0.5 * (in0.tone - 0.5);
    for (int i = min(int(uSpawn), 0); i < 4; i++) gInks[i] = puInk(HUES[i]);
    gMirror = smoothstep(0.45, 1.0, in0.tone);
    gKick = (m.kick * en + 0.25) * 2.6 * in0.pulse * (0.5 + in0.pulse);
    gBeat = fract(m.beats);
    gTwang = m.snare * en;
    float storm = in0.flow * in0.flow * 2.0;
    gCage = clamp(0.10 + 0.40 * mid + 0.7 * storm - 0.55 * gBuild + 0.45 * gDrop, 0.0, 1.5);
    gStrands = 5.0 + floor(3.0 * in0.detail + 0.5);
    gGirth = 1.0;
    gHeave = (0.45 + 0.5 * bass) * (0.6 + 0.8 * storm);
    gShear = 0.05 + 0.9 * storm + 1.2 * max(in0.chaos, in0.warp) + 0.25 * gBuild;

    // ---- the star ----
    float walk = SND_NOTE_TIME * 0.24 + gT * 0.07;
    float n = 6.2 + 1.7 * sin(walk) + 0.9 * sin(walk * 0.41 + 1.0);
    // From coral down to a bud, one solid simpler with every bar.
    n = mix(n, mix(9.5, 2.4, gBuild), held);
    n = mix(n, 7.6 + 0.6 * sin(walk), gDrop);
    gPower = in0.build < 0.5 ? mix(2.0, n, 2.0 * in0.build) : mix(n, 11.0, 2.0 * in0.build - 1.0);
    // Fractal: more of everything the star is made of.
    gPower += 3.0 * uFractal;
    gTurn = vec2(0.22 * sin(gT * 0.23) + 0.25 * mid, 0.45 * sin(gT * 0.17 + 1.0) + 0.8 * held * sin(S * 1.9)) * (1.0 + 2.0 * in0.chaos);
    gRay = 0.31 * gT + 0.9 * held * sin(S * 1.3);
    gBulb = 1 + int(4.3 * in0.texture + 1.6 * in0.detail + 1.5 * uFractal);
    gFine = mix(1.5, 11.0, in0.texture);
    gSwell = mix(0.58, 1.38, in0.space) * (1.0 + 0.09 * gKick) * (1.0 - 0.12 * gBuild + 0.12 * gDrop);
    gStar = vec3(0.0, 0.62 + 0.08 * sin(gT * 0.43) + 0.10 * gDrop, 0.0);
    gLook = nebRot(0.75 * sin(gT * 0.41) + 0.15 * gTwang + 0.55 * held * sin(S * 2.1));
    gNod = nebRot(0.60 * sin(gT * 0.53 + 0.5) + 0.30 * held * sin(S * 1.4));
    // The ropes' turns are the frame's, so they are made here and not again at every step of the march.
    gRopeAY = nebRot(0.35 * sin(gT * 0.21) + 1.1 * gDrop * sin(gT * 0.5));
    gRopeAX = nebRot(gDrop * (1.1 + 0.4 * gT));
    gRopeBY = nebRot(-0.5 + 0.3 * sin(gT * 0.17 + 2.0));
    gRopeBX = nebRot(0.3 - gDrop * (0.7 + 0.31 * gT));
    gRopeCY = nebRot(0.12 * sin(gT * 0.13));

    vec3 ro;
    vec3 rd;
    camAround(uv, 5.0 + 0.7 * sin(0.27 * gT + 1.0) - 0.9 * gBuild + 0.2 * gDrop, CAM_SPIN_UNIT, ro, rd);
    float a = uCamTravel * CAM_SPIN_UNIT * CAM_AROUND_GAIN;
    mat2 un = nebRot(a - 0.18 * sin(a));
    ro.xz = un * ro.xz;
    rd.xz = un * rd.xz;
    ro.y = 0.35 * ro.y;
    // The approach: round the star to either side, up over the field and down along it.
    float swing = 0.60 * sin(0.47 * gT) + 0.14 * held * sin(S * 2.3);
    mat2 nod = nebRot(0.13 * cos(0.31 * gT + 1.0) + 0.09);
    mat2 yaw = nebRot(swing);
    ro.yz = nod * ro.yz;
    rd.yz = nod * rd.yz;
    ro.xz = yaw * ro.xz;
    rd.xz = yaw * rd.xz;
    ro.y += 0.25;
    gLand = nebRot(-0.45 * swing);
    gRush = st == 2.0 ? 2.0 * climb : 0.0;
    rd.yz = nebRot(0.02) * rd.yz;
    rd.xy = nebRot(0.12 * sin(gT * 0.29 + 2.0) + 0.16 * gDrop * sin(gT * 0.4)) * rd.xy;
    growEye(ro);
    gAim = normalize(gStar - ro);
    gSide = normalize(cross(vec3(0.0, 1.0, 0.0), gAim));
    gUp = cross(gAim, gSide);

    float px = 1.0 / (uCamFocal * uResolution.y);
    float t = 0.8 + 0.05 * nebDither();
    float hit = 0.0;
    float halo = 0.0;
    float close = 1e3;
    // Along the ray to the first thing, and then, in the same loop, the reads about the hit: itself where the steps
    // ran out over the ground, four for its slope, one along that for its shade. So the field stands once in the
    // program and the first draw is quick.
    float what = 0.0;
    float id = 0.0;
    float len = 0.0;
    float phi = 0.0;
    vec4 trap = vec4(0.0);
    vec3 p = ro;
    vec3 nn = vec3(0.0);
    float open1 = 1.0;
    float e = 0.0;
    int tap = -1;
    for (int i = min(int(uSpawn), 0); i < PU_STEPS + 6; i++) {
        if (tap < 0 && (i >= PU_STEPS || float(i) >= uSteps)) {
            if (t >= PU_FAR || rd.y >= 0.0) break;
            tap = 0;
        }
        int j = tap - 1;
        vec3 k = 0.5773 * (2.0 * vec3(float(((j + 3) >> 1) & 1), float((j >> 1) & 1), float(j & 1)) - 1.0);
        float d = puMap(tap < 1 ? ro + rd * t : p + (tap < 5 ? k * e : nn * 0.16));
        if (tap < 0) {
            if (gWhat == 2.0) halo += 0.02 / (1.0 + 60.0 * d * d);
            if (gWhat == 3.0) close = min(close, d);
            if (d < px * t * 1.2) {
                tap = 0;
            } else {
                t += d * 0.85;
                if (t > PU_FAR) break;
                continue;
            }
        }
        if (tap == 0) {
            hit = 1.0;
            what = gWhat;
            id = gId;
            len = gLen;
            phi = gPhi;
            trap = gTrap;
            p = ro + rd * t;
            e = max(0.002, px * t);
        } else if (tap < 5) {
            nn += k * d;
            if (tap == 4) nn = normalize(nn);
        } else {
            open1 = d;
            break;
        }
        tap++;
    }
    vec3 sky = puSky(rd);
    vec3 col = sky;
    vec3 cream = vec3(1.0, 0.94, 0.84);
    vec3 dark = gInks[0] * vec3(0.40, 0.45, 0.65);
    // Ink gathers close round the star, so it stands clear of its own rings.
    col = mix(col, dark * 0.6, 0.55 * exp(-close * 26.0));
    if (hit > 0.5) {
        float ao = 0.40 + 0.60 * clamp(open1 / 0.11, 0.0, 1.0);
        vec3 L = normalize(vec3(-0.45, 0.75, -0.55));
        float dif = 0.5 + 0.5 * dot(nn, L);
        float seen = clamp(dot(nn, -rd), 0.0, 1.0);
        float fre = pow(1.0 - seen, 3.0);
        vec3 r = reflect(rd, nn);
        float spec = pow(max(dot(r, L), 0.0), 40.0);
        float under = step(0.5, what) * (0.5 - 0.5 * nn.y);
        vec3 plus = gInks[3];
        vec3 minus = gInks[0] * vec3(0.55, 0.62, 0.85);
        vec3 base;
        vec3 add = vec3(0.0);
        if (what < 0.5) {
            // Stripes of equal field, streaming out of one kind of pole and into the other.
            float s = phi * 3.2 - gT * 0.22;
            float w = clamp(px * t * 7.0 / max(abs(rd.y) + 0.15, 0.1), 0.01, 0.5);
            float ink = smoothstep(-w, w, abs(fract(s) - 0.5) - 0.25);
            float hair = smoothstep(-w * 3.0, w * 3.0, abs(fract(s * 3.0) - 0.5) - 0.36) * (1.0 - smoothstep(0.05, 0.16, w));
            float pole = smoothstep(-0.35, 0.35, phi);
            vec3 deep = mix(minus, plus, pole);
            vec3 pale = mix(gInks[1] * 0.30, puInk(0.40) * 0.12, pole);
            base = mix(pale, deep, ink);
            base = mix(base, mix(deep, cream, ink), 0.8 * hair);
            float front = exp(-sqr((abs(phi) - 1.5 * m.kick) * 6.0)) * min(gKick, 1.0);
            base = mix(base, cream, 0.7 * front);
            // The star hangs over it: its shade, and its colours let down into the lacquer.
            vec2 g = p.xz - gStar.xz;
            float sh = exp(-dot(g, g) * 0.7);
            base *= 1.0 - 0.45 * sh;
            add = puInk(0.10 + 0.3 * sin(gT * 0.2)) * sh * fre * 0.6;
        } else if (what < 1.5) {
            float band = sin(len * (id > 0.5 ? 26.0 : 15.0) + 10.0 * id - gT * 2.0);
            float w = clamp(px * t * 26.0, 0.05, 1.0);
            vec3 one = id > 0.8 ? cream : (id > 0.5 ? puInk(0.49) : gInks[2] * 1.12);
            vec3 two = id > 0.8 ? gInks[3] : (id > 0.5 ? puInk(0.12) : minus * 0.6);
            base = mix(one, two, smoothstep(-w, w, band - 0.25));
            add = vec3(0.25 * m.hat * fre);
        } else if (what < 2.5) {
            base = mix(cream, gInks[2], 0.35) * 1.15;
            ao = 1.0;
            dif = 1.0;
        } else if (what < 3.5) {
            // The skin: which way the orbit leaned gives the enamel, how deep it fell the inlay.
            float fall = clamp(trap.w, 0.0, 1.2);
            float hue = 0.53 - 0.36 * min(fall, 1.0) + 0.05 * sin(gT * 0.2);
            base = mix(puInk(hue), puInk(hue - 0.14) * 1.1, smoothstep(0.10, 0.45, trap.y));
            float line = abs(fract(fall * gFine - gT * 0.25) - 0.5);
            float lw = 0.06 + 6.0 * px * t;
            base = mix(base, dark * 0.35, (1.0 - smoothstep(0.07, 0.07 + lw, line)) * 0.60);
            base = mix(base, vec3(1.0, 0.78, 0.36), smoothstep(0.07, 0.02, trap.z) * 0.9);
            base *= 1.35;
            vec3 film = puInk(0.50 + 0.35 * seen);
            base = mix(base, dark * 0.10, 0.85 * gMirror);
            add = film * (0.22 + 0.75 * gMirror) * (0.08 + fre) * ao * 1.5;
            // Light wells up in the deepest folds with the beat.
            add += puInk(0.02 + 0.3 * fall) * smoothstep(0.42, 0.05, fall) * (0.20 + 0.8 * gKick + 0.5 * m.hat * trap.x);
            spec *= 1.0 + 2.0 * gMirror;
            ao *= 0.55 + 0.45 * smoothstep(0.0, 0.5, fall);
        } else if (what < 4.5) {
            float w = clamp(px * t * 40.0, 0.03, 1.0);
            base = mix(cream, plus, smoothstep(-w, w, sin(len * 18.0 - gT * 2.0)));
            base = mix(base, minus * 0.7, smoothstep(0.35, 0.55, nn.y));
        } else {
            float w = clamp(px * t * 40.0, 0.03, 1.0);
            base = mix(gInks[2], puInk(0.12) * 0.6, smoothstep(-w, w, sin(len * 32.0 + gT)));
            base = mix(base, puInk(0.49), step(0.72, abs(nn.y * 0.3 + nn.x)) * 0.5);
        }
        col = base * (0.30 + 0.80 * dif * dif + 0.40 * under) * ao;
        col += base * plus * 0.25 * under;
        col += 0.45 * spec * step(0.5, what) * ao;
        col += fre * 0.22 * gInks[1] + add;
        vec3 mist = mix(plus, minus, 0.5) * 0.35;
        col = mix(col, mist, 1.0 - exp(-0.0030 * max(t - 4.0, 0.0) * max(t - 4.0, 0.0)));
    }
    col += mix(cream, gInks[2], 0.5) * min(halo, 0.35) * min(gKick, 1.0);
    col *= 1.0 - 0.22 * smoothstep(0.8, 2.1, length(uv));
    fragColor = vec4(grade(col), 1.0);
}

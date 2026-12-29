#version 300 es
#define VIEW_OWNS_SHAPE
#define VIEW_BENDS_IN_3D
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
//#include lib_field3d

// MYCELIUM - the present. The state is the trail of thousands of slime mould agents
// (MycoScene), which FieldPresent writes into uField each frame (r the trail's level, g species B's
// trail, b species A's). It is drawn as a CAVERN the rig flies through: the network hangs in the air as
// webs of round living cords, one below the eye and one above, each on a sheet that sags and rolls, and
// covers the ground and the roof as fine hyphae; fruiting bodies stand on the floor and rootlets hang
// from the roof, each as tall as the network over it is dense, so they grow and shrink with the
// colony. The cords glow, light what is beside them and carry pulses along the cave.
//
// A cord's roundness comes from the trail itself: across a cord the trail falls off like a bell, so its
// level says how far the cord's middle is, and with the height over the sheet that is a tube's distance.
//
// Cost: one loop of FIELD_STEPS steps. A step reads the field twice near a web, twice near the ground
// and once for the body in its cell, none in the open; a hit adds four distances for its normal, one for
// occlusion and MYCO_HAZE blurred reads for the haze.

/** The cave's height between the resting floor and roof, world units. */
#define MYCO_ROOF 4.6
/** One body's cell on the ground, world units: a power of two, so they tile the rig's travel wrap. */
#define MYCO_CELL 1.0
#define MYCO_HAZE 5
/** The distance to a body that is not there. */
#define MYCO_NONE 1.0e3
/** How far the cave is drawn before its own light takes it, world units at SPACE's rest. */
#define MYCO_REACH 17.0
/** The parts a ray can meet. */
#define MYCO_GROUND 0
#define MYCO_STEM 1
#define MYCO_CAP 2
#define MYCO_ROOT 3
#define MYCO_CORD 4
// What stands on the floor (uFieldLook[5].x, MycoStyle::body); the roof hangs the same, or rootlets.
#define MYCO_BODY_CAPS 0
#define MYCO_BODY_THORNS 1
#define MYCO_BODY_LANTERNS 2
#define MYCO_BODY_PYLONS 3
#define MYCO_BODY_PUFFS 4
#define MYCO_BODY_PILLARS 5
#define MYCO_BODY_CRYSTALS 6
/** One whole wave per 32 world units along the cave: any multiple survives the travel wrap. */
#define MYCO_WAVE (FIELD_TAU / 32.0)

/** How far the march may go before it meets the next body's cell: a limit on the step, never a surface. */
float gMycoWall;

float mycoHash(vec2 q) {
    q = fract(q * vec2(0.1031, 0.1030));
    q += dot(q, q.yx + 33.33);
    return fract((q.x + q.y) * q.x);
}

/** The field's coordinates over the floor, and half a period away over the roof. */
vec2 mycoSt(vec2 xz, bool roof) {
    vec2 st = fieldWarp(vec2(xz.y / uFieldShape.x, xz.x / uFieldShape.y));
    return roof ? vec2(st.x + 0.5, 0.31 - st.y) : st;
}

/** How dense the network is around xz, 0..1: the field read far down its mip chain. */
float mycoDense(vec2 st, float lod) {
    return clamp(textureLod(uField, st, lod).r * 2.0, 0.0, 1.0);
}

float mycoSmin(float a, float b, float k) {
    float h = max(k - abs(a - b), 0.0) / k;
    return min(a, b) - h * h * k * 0.25;
}

/** How tall the finest threads stand, a share of the relief: Turbulence and TEXTURE (gFieldLines, 0.05 at rest). */
float mycoFine() {
    float knob = gFieldLines / 0.05;
    return 0.12 * gFieldGain * knob * knob;
}

/** The ground's lift at st: hyphae from the trail over soil that swells where the network is dense. */
float mycoLift(vec2 st, float fp, out vec4 f) {
    f = textureLod(uField, 2.0 * st + vec2(0.21, 0.43), log2(max(fp * 2.0, 1.0)));
    float cord = sqrt(clamp(f.r * (2.0 - f.r), 0.0, 1.0));
    // The finest threads only where a pixel can still tell them.
    float fine = fp < 4.0 ? textureLod(uField, -5.0 * st + vec2(0.37, 0.61), log2(max(fp * 5.0, 1.0))).r * (1.0 - smoothstep(2.5, 4.0, fp)) : 0.0;
    fine = mix(clamp(fine, 0.0, 1.0), 1.0 - abs(2.0 * clamp(fine, 0.0, 1.0) - 1.0), gFieldForm);
    f.r = cord;
    return gFieldRelief * (0.12 * cord + mycoFine() * fine);
}

/**
 * The distance to a web's cords: `over` the height over its sheet at field coordinates st. Beside a cord
 * the trail's bell gives the way to its middle; farther off its blur says there is none near.
 */
float mycoWeb(vec2 st, float over, float fp, float thick, out vec4 f) {
    f = vec4(0.0);
    float gap = abs(over);
    if (gap > 0.7) return gap - 0.42;
    float lod = log2(max(fp, 1.0));
    // Tile packs the field tighter, so a texel is that much smaller in the cave.
    float texel = gFieldTexel / gFieldRepeat.y;
    vec4 around = textureLod(uField, st, max(lod, 4.0));
    float dense = around.r;
    // Nothing laid within the blur's reach: no cord to look for.
    if (dense < 0.004) return length(vec2(0.2 / gFieldRepeat.y, over)) - 0.02;
    f = textureLod(uField, st, lod);
    // Two species: B's cords hang over A's and dive through them where they meet.
    // Whose cord it is comes from the blur: texel by texel the two trails are grain.
    f.gb = around.gb;
    float share = f.g / max(f.g + f.b, 1.0e-5);
    over -= uFieldLook[5].z * (share - 0.5);
    float wide = 1.5 * texel * max(fp, 1.0);
    float side = wide * sqrt(max(-log(clamp(f.r, 1.0e-3, 1.0)), 0.0));
    float bare = 1.0 - clamp(14.0 * dense, 0.0, 1.0);
    side += 0.16 * bare / gFieldRepeat.y;
    // Thick where the trail is strong, a thread where it is young.
    // Circuit traces are square, cords are round; Morph draws both up into fins.
    over /= 1.0 + 1.5 * gFieldForm;
    float d = uFieldLook[5].x == 3.0 ? max(side, abs(over)) : length(vec2(side, over));
    return d - thick * (0.4 + 0.6 * smoothstep(0.0, 0.5, dense));
}

/** How far a web's sheet stands from its rest at xz. */
float mycoSag(vec2 xz, float k) {
    return 0.34 * sin(xz.y * MYCO_WAVE * 5.0 + k) * cos(xz.x * 0.8 + 2.0 * k) + 0.16 * sin(xz.y * MYCO_WAVE * 11.0 - xz.x * 1.7 + 3.0 * k);
}

/** The body standing in p's cell, y up from the ground it stands on: its distance and its part. */
float mycoBody(vec3 p, bool roof, float y, out int part) {
    int kind = int(uFieldLook[5].x + 0.5);
    part = MYCO_STEM;
    vec2 id = floor(p.xz / MYCO_CELL);
    // A pillar is one body from floor to roof; everything else on the roof is its own.
    vec2 key = vec2(mod(id.y, 8192.0), id.x) + (roof && kind != MYCO_BODY_PILLARS ? 71.0 : 0.0);
    float h1 = mycoHash(key);
    float h2 = mycoHash(key + 19.7);
    vec2 centre = (id + 0.5 + 0.24 * (vec2(h1, h2) - 0.5)) * MYCO_CELL;
    gMycoWall = 0.5 * MYCO_CELL - max(abs(p.x - (id.x + 0.5) * MYCO_CELL), abs(p.z - (id.y + 0.5) * MYCO_CELL)) + 0.08;
    vec2 c = p.xz - centre;
    float round = length(c) - 0.4;
    if (round > 0.12) return round;
    bool pillar = kind == MYCO_BODY_PILLARS;
    float grown = smoothstep(0.05, 0.4, mycoDense(mycoSt(centre, roof && !pillar), 5.0)) * step(roof || pillar ? 0.5 : 0.3, h2);
    // A body thins to nothing where the eye is about to pass; a pillar, always in its way, from farther off.
    vec2 way = abs(centre - gFieldEye.xz);
    grown *= pillar ? smoothstep(0.35, 1.1, length(way * vec2(1.0, 0.35))) : smoothstep(0.3, 0.8, length(way * vec2(1.0, 0.5)));
    if (grown < 0.02) return MYCO_NONE;
    // Every body leans its own way, more the higher it goes.
    if (!pillar) c -= 0.07 * y * y * (vec2(h2, h1) - 0.5) * 2.0;
    float r = length(c);
    float tall = grown * (0.3 + 0.85 * h1 * h1);
    float d;
    if (pillar) {
        float flare = exp(-3.2 * max(y, 0.0));
        d = (r - grown * (0.05 + 0.07 * h1 + 0.2 * flare + 0.012 * sin(5.0 * p.y + 6.0 * fieldAngle(c)))) * 0.7;
    } else if (kind == MYCO_BODY_LANTERNS) {
        // A lit globe on a hair, riding slowly up and down.
        float ball = grown * (0.09 + 0.15 * h2);
        float at = 0.35 + 0.8 * tall + 0.08 * sin(uTime * FIELD_RATE(900) + 6.28 * h1);
        float hair = max(r - 0.012, y - at);
        float globe = length(vec2(r, y - at)) - ball;
        d = min(hair, globe);
        if (globe < hair) part = MYCO_CAP;
    } else if (kind == MYCO_BODY_PYLONS) {
        // Square towers in steps, each step narrower.
        float w = 0.06 + 0.16 * h2;
        float k = floor(clamp(y / tall, 0.0, 0.999) * 3.0);
        vec2 q = abs(c);
        float side = max(q.x, q.y) - w * (1.0 - 0.27 * k);
        d = max(side, y - tall) * 0.75;
        if (k > 1.5) part = MYCO_CAP;
    } else if (kind == MYCO_BODY_CRYSTALS) {
        float w = grown * (0.09 + 0.13 * h2);
        vec2 q = abs(c);
        float hex = max(q.x * 0.866 + q.y * 0.5, q.y);
        d = max(hex - w, (hex + 0.42 * (y - 1.5 * tall)) * 0.9) * 0.85;
        part = MYCO_CAP;
    } else if (kind == MYCO_BODY_THORNS || roof) {
        // Rootlets from the roof, thorns from the floor: tapering, the rootlets with a drop at the tip.
        float reach = kind == MYCO_BODY_THORNS ? 1.35 * tall : grown * (0.6 + 0.9 * h1);
        float k = clamp(y / reach, 0.0, 1.0);
        float foot = kind == MYCO_BODY_THORNS ? 0.2 : 0.12;
        d = length(vec2(r, y - clamp(y, 0.0, reach))) - mix(foot, 0.01, sqrt(k)) * (0.4 + 0.6 * grown);
        if (kind != MYCO_BODY_THORNS) d -= 0.045 * exp(-9.0 * abs(k - 0.96));
        d *= 0.8;
        part = kind == MYCO_BODY_THORNS ? MYCO_CAP : MYCO_ROOT;
    } else if (kind == MYCO_BODY_PUFFS) {
        float w = grown * (0.12 + 0.2 * h2);
        d = length(vec2(r, y - 0.7 * w)) - w;
        // Its skin is warted all over.
        if (d < 0.06) d = (d + 0.018 * w * 4.0 * (sin(34.0 * c.x + 9.0 * h1) * sin(34.0 * c.y) * sin(34.0 * y))) * 0.7;
        part = MYCO_CAP;
    } else {
        float k = clamp(y / tall, 0.0, 1.0);
        float stem = length(vec2(r, y - clamp(y, 0.0, tall))) - mix(0.1, 0.045, smoothstep(0.0, 0.5, k)) * (0.5 + 0.5 * grown);
        // The cap: a dome over a hollow, gills under it.
        float w = grown * (0.12 + 0.18 * h2);
        vec2 q = vec2(r, y - tall);
        float dome = length(vec2(q.x, q.y * 1.5)) - w;
        float under = length(vec2(q.x, (q.y + 0.42 * w) * 1.35)) - w * (0.96 + 0.03 * cos(18.0 * fieldAngle(c)));
        float cap = max(dome, -under) * 0.62;
        d = min(stem, cap);
        if (cap < stem) part = MYCO_CAP;
    }
    return d;
}

float mycoDist(vec3 p, float fp, out vec4 f, out int part) {
    gMycoWall = MYCO_NONE;
    p = fieldBend(p);
    bool roof = p.y > 0.5 * MYCO_ROOF;
    float y = roof ? MYCO_ROOF - p.y : p.y;
    float web = y - (roof ? 0.95 : 0.8) - mycoSag(p.xz, roof ? 2.1 : 0.0);
    // The cave breathes along its way: the ground rolls and the roof with it.
    float ring = gFieldRipple > 0.0 ? 2.5 * gFieldRipple * sin(2.4 * length(p.xz - gFieldEye.xz) - uTime * FIELD_RATE(2100)) : 0.0;
    web -= ring;
    y -= ring + 0.16 * sin(p.x * 0.9 + 1.3) + 0.2 * sin(p.z * MYCO_WAVE * 3.0);
    f = vec4(0.0);
    part = MYCO_GROUND;
    vec2 st = mycoSt(p.xz, roof);
    float d = y - (0.12 + mycoFine()) * gFieldRelief;
    if (d < 0.1) d = y - mycoLift(st, fp, f);
    // Above the tallest body of its kind there is none to look for.
    if (y < (uFieldLook[5].x > 4.5 ? 2.8 : 1.7)) {
        int which;
        float body = mycoBody(p, roof, y, which);
        if (body < d) part = which;
        d = mycoSmin(d, body, 0.12);
    }
    vec4 fw;
    float cord = mycoWeb(st, web, fp, 0.052 * uFieldLook[5].y, fw);
    if (cord < d) {
        part = MYCO_CORD;
        f = fw;
        d = cord;
    }
    return d;
}

vec3 mycoNormal(vec3 p, vec3 rd, float eps, float fp) {
    vec2 e = vec2(1.0, -1.0) * eps;
    vec4 f;
    int m;
    vec3 g = e.xyy * mycoDist(p + e.xyy, fp, f, m) + e.yyx * mycoDist(p + e.yyx, fp, f, m) +
        e.yxy * mycoDist(p + e.yxy, fp, f, m) + e.xxx * mycoDist(p + e.xxx, fp, f, m);
    float l = length(g);
    return l > 1.0e-9 ? g / l : -rd;
}

/** The cords' colour: species A's and B's own places on the palette, mixed by who laid the trail. */
vec3 mycoHue(vec4 f, float shift) {
    float share = f.g / max(f.g + f.b, 1.0e-5);
    return pal(gFieldTone + 0.35 * uFieldLook[4].y * share + shift);
}

/** The pulses the cords carry down the cave: whole waves per travel wrap, so they never jump. */
float mycoPulse(vec3 p) {
    float w = p.z * FIELD_TAU * 256.0 / 8192.0 * 4.0 + 1.7 * sin(p.x * 1.1) - uTime * FIELD_RATE(1700);
    float s = 0.5 + 0.5 * sin(w);
    return s * s * s;
}

vec3 mycoShade(vec3 p, vec3 rd, float t, vec4 f, int part) {
    float fp = t * gFieldLod;
    vec3 n = mycoNormal(p, rd, max(0.5 * gFieldTexel / gFieldRepeat.y, 0.0015 * (1.0 + t)), fp);
    vec3 b = fieldBend(p);
    bool roof = b.y > 0.5 * MYCO_ROOF;
    float y = roof ? MYCO_ROOF - b.y : b.y;
    vec2 st = mycoSt(b.xz, roof);
    float dense = part == MYCO_GROUND ? mycoDense(st, 3.5) : 0.0;
    float cord = part == MYCO_CORD ? 1.0 : part == MYCO_GROUND ? 0.6 * smoothstep(0.35, 0.95, f.r) : 0.0;
    vec4 ma = mix(uFieldLook[2], uFieldLook[0], cord);
    vec4 mb = mix(uFieldLook[3], uFieldLook[1], cord);

    vec3 glow = mycoHue(f, 0.22 * mycoPulse(b) + 0.06 * b.x);
    vec3 albedo = mix(pal(gFieldTone + 0.52 + 0.3 * dense + 0.05 * b.x) * 0.16, glow, cord);
    float emit = mb.y * cord * (0.35 + 1.3 * mycoPulse(b));
    if (part != MYCO_GROUND && part != MYCO_CORD) {
        // Bodies: the stem pales toward the cap, the cap wears the palette's far side with gills lit from in it.
        float h = part == MYCO_CAP ? 1.0 : clamp(y * 0.8, 0.0, 1.0);
        albedo = mix(pal(gFieldTone + 0.12), pal(gFieldTone + 0.62 + 0.2 * mycoHash(floor(b.xz / MYCO_CELL))), h);
        ma = vec4(0.7, 0.7, 60.0, 1.1);
        mb = vec4(0.3, 0.0, 0.0, 0.8);
        bool under = n.y * (roof ? -1.0 : 1.0) < -0.15;
        emit = part == MYCO_CAP ? (under ? 1.1 : 0.16) : 0.25 + 0.5 * h * mycoPulse(b);
    }

    // The key light travels ahead of the eye, low, so the cords throw their backs into relief.
    vec3 lp = vec3(gFieldEye.x + 0.8, 0.5 * MYCO_ROOF, gFieldEye.z + 3.5);
    vec3 l = normalize(lp - p);
    vec3 v = -rd;
    float ndv = clamp(dot(n, v), 0.0, 1.0);
    float diff = clamp((dot(n, l) + 0.2) / 1.2, 0.0, 1.0);
    vec3 hv = l + v;
    hv = dot(hv, hv) > 1.0e-8 ? normalize(hv) : n;
    float spec = pow(clamp(dot(n, hv), 0.0, 1.0), max(ma.z, 1.0));
    float rim = 1.0 - ndv;
    vec4 fo;
    int mo;
    float k = 0.16;
    float occ = clamp(mycoDist(p + n * k, fp, fo, mo) / k, 0.0, 1.0);
    occ = 0.25 + 0.75 * occ;

    vec3 col = albedo * (0.06 + ma.x * diff) * occ;
    col += pal(gFieldTone + 0.2) * ma.y * spec * occ;
    col += pal(gFieldTone + 0.45) * ma.w * rim * rim * rim * 0.6 * occ;
    col += fieldSky(reflect(rd, n)) * mb.x * 4.0;
    col += pal(gFieldTone + 0.25 + 0.6 * rim) * mb.w * rim * rim * 0.3;
    // The network lights the ground beside it: its own blur, seen through the soil.
    col += pal(gFieldTone) * dense * dense * (1.0 - cord) * 0.12 * occ;
    col += albedo * emit * gFieldGlow;
    return col;
}

vec3 mycoTrace(vec3 ro, vec3 rd) {
    vec4 f = vec4(0.0);
    int part = MYCO_GROUND;
    bool hit = false;
    float t = 0.05 + 0.1 * fieldDither();
    float reach = min(gFieldFar, MYCO_REACH * gFieldFar / 30.0);
    float n = 0.72 * FIELD_STEPS;
    for (int i = 0; i < FIELD_MAX_STEPS; i++) {
        if (float(i) >= n || t > reach) break;
        float d = mycoDist(ro + rd * t, t * gFieldLod, f, part);
        if (d < 0.003 * (0.3 + t)) {
            hit = true;
            break;
        }
        t += max(min(d, gMycoWall) * min(gFieldStride * 1.9, 0.85), 0.004 * t);
    }
    t = min(t, reach);
    // The cave runs on into its own light.
    vec3 far = mix(pal(gFieldTone + 0.55), pal(gFieldTone + 0.8), clamp(0.5 + 1.6 * rd.y, 0.0, 1.0)) * (0.05 + 0.3 * exp(-9.0 * abs(rd.y)));
    vec3 col = hit ? mycoShade(ro + rd * t, rd, t, f, part) : far;
    float air = exp(-0.09 * t) * (1.0 - smoothstep(0.6 * reach, reach, t));
    col = mix(far, col, air);
    // The haze: spores over the floor and under the roof, lit by the network they drift from.
    vec3 haze = vec3(0.0);
    float span = min(t, 14.0) / float(MYCO_HAZE);
    for (int i = 0; i < MYCO_HAZE; i++) {
        float s = (float(i) + fieldDither()) * span;
        vec3 q = fieldBend(ro + rd * s);
        bool roof = q.y > 0.5 * MYCO_ROOF;
        float y = roof ? MYCO_ROOF - q.y : q.y;
        haze += pal(gFieldTone + 0.08 * s) * mycoDense(mycoSt(q.xz, roof), 5.0) * exp(-1.3 * max(y - 0.4, 0.0)) * exp(-0.13 * s);
    }
    return col + haze * span * 0.07;
}

void main() {
    vec2 uv = growBirths2(view());
    fieldSetup();
    vec3 ro;
    vec3 rd;
    fieldEye(uv, ro, rd);
    fragColor = fieldFinish(mycoTrace(ro, rd), 1.15);
}

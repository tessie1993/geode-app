// The Hollows family: the part of lib_hollow that calls the style's own world, which the style
// defines between the two includes: hollowMap, hollowSkin, hollowMote and hollowBack. The field,
// the trace to the walls, the loose bodies in front of them and the far end.
//
// Why a second file: lib_hollow used to declare hollowMap ahead (a prototype) and
// call it before the style defined it. No other style in the app declares a
// function ahead, and only these three families froze and crashed on the
// owner's phone, so every style now defines a function before any call
// (style_reads_test: noStyleDeclaresAFunctionAhead).
//
// INCLUDE ORDER: after lib_hollow and after the style's hollowMap.

vec2 hollowField(vec3 p) {
    vec3 q = hollowBend(p);
    // One map call, in a loop the compiler cannot unroll (it starts at a uniform): the world, then Life's
    // three births (lib_grow) while each lives, each the walls bent as the world's are, in its ball; the
    // nearer wall is kept, so at Life 0 the field is the map at q alone.
    vec2 m = vec2(0.0);
    for (int i = min(int(uLife), 0); i < 4; i++) {
        if (i > 0 && !growBorn(i - 1)) continue;
        vec2 c = hollowMap(i == 0 ? q : hollowBend(growBirthAt(i - 1, p)));
        if (i == 0) {
            m = c;
            continue;
        }
        c.x = growBirthDist(c.x);
        if (c.x < m.x) m = c;
    }
    // Turbulence is 0 at rest: the ripple is then exactly nothing, so its sines are not taken.
    if (gHollowChaos != 0.0) {
        vec3 s = sin(q * 4.0 + uTime * HOLLOW_RATE(1500) + vec3(0.0, 2.1, 4.2));
        m.x += gHollowChaos * 0.05 * (s.x * s.y + s.z);
    }
    m.x += gHollowGroove * hollowCut(m.y);
    return m;
}

/** The wall's normal at p, unit length; straight back along the ray where the field is flat. */
vec3 hollowNormal(vec3 p, vec3 rd, float eps) {
    vec2 e = vec2(1.0, -1.0) * eps;
    vec3 g = e.xyy * hollowField(p + e.xyy).x + e.yyx * hollowField(p + e.yyx).x +
        e.yxy * hollowField(p + e.yxy).x + e.xxx * hollowField(p + e.xxx).x;
    float l = length(g);
    return l > 1.0e-9 ? g / l : -rd;
}

/**
 * The loose bodies in front of the wall at distance `far`. A style's hollowMote gives body i: `pos` with
 * x, y about the axis and z ahead of the eye, `tail` its motion (direction times stretch, 0 is round),
 * its radius (0 skips it) and colour.
 */
vec3 hollowSwarm(vec3 ro, vec3 rd, float far) {
    vec3 sum = vec3(0.0);
    for (int i = 0; i < HOLLOW_MOTES; i++) {
        vec3 pos;
        vec3 tail;
        float r;
        vec3 c;
        hollowMote(float(i), pos, tail, r, c);
        if (r <= 0.0) continue;
        vec3 v = vec3(pos.xy - ro.xy, pos.z);
        float tc = dot(v, rd);
        if (tc <= 0.05 || tc > far + r) continue;
        vec3 off = v - rd * tc;
        float stretch = length(tail);
        if (stretch > 0.0) {
            vec3 dir = tail / stretch;
            off -= dir * dot(off, dir) * (stretch / (1.0 + stretch));
        }
        float d2 = dot(off, off) / (r * r);
        if (d2 > 40.0) continue;
        float core = exp(-1.6 * d2);
        float halo = 0.22 / (1.0 + d2) * (1.0 - d2 / 40.0);
        sum += c * (core + halo) * exp(-1.8 * tc / gHollowFar) * smoothstep(0.05, 0.6, tc);
    }
    return sum;
}

/** The light along one ray: sphere traced to the wall, then the wall lit from the eye. */
vec3 hollowTrace(vec3 ro, vec3 rd) {
    float n = HOLLOW_STEPS;
    // Warp and Turbulence bend the distances out of true: shorter steps while they do, so walls do not tear.
    float stride = gHollowStride / (1.0 + 0.3 * gHollowFlow + 0.3 * gHollowChaos);
    float t = 0.02 + 0.05 * hollowDither();
    vec2 m = vec2(1.0, 0.0);
    bool hit = false;
    float near = 1.0e3;
    for (int i = 0; i < HOLLOW_MAX_STEPS; i++) {
        if (float(i) >= n || t > gHollowFar) break;
        m = hollowField(ro + rd * t);
        float eps = 0.0022 * (1.0 + t);
        near = min(near, m.x / (0.4 + 0.25 * t));
        if (m.x < eps) {
            hit = true;
            break;
        }
        t += max(m.x * stride, 0.25 * eps);
    }
    t = min(t, gHollowFar);
    float depth = t / gHollowFar;
    float hue = gHollowTone + 0.4 * depth;
    vec3 col = vec3(0.0);
    if (hit) {
        float mat = gHollowMat;
        vec3 p = ro + rd * t;
        vec3 nor = hollowNormal(p, rd, 0.003 * (1.0 + t));
        float ndv = clamp(dot(nor, -rd), 0.0, 1.0);
        float rim = (1.0 - ndv) * (1.0 - ndv) * (1.0 - ndv);
        float occ = clamp(hollowField(p + nor * 0.25).x / 0.25, 0.0, 1.0);
        float lamp = ndv / (1.0 + 0.1 * t * t);
        col = hollowCol(hue) * (0.03 + 0.55 * lamp) * (0.25 + 0.75 * occ);
        col += hollowCol(hue + 0.45) * rim * (0.15 + 0.75 * occ);
        float groove = hollowCut(m.y);
        col += hollowCol(hue + 0.25 + 0.381966 * floor(m.y)) * groove * gHollowGlow * 1.5 * (0.5 + 0.5 * occ);
        float gloss = clamp(dot(reflect(rd, nor), normalize(vec3(0.3, 0.7, 0.6))), 0.0, 1.0);
        col += hollowCol(hue + 0.6) * pow(gloss, 24.0) * 0.5;
        float ring = hollowKickRing(p.z);
        col += hollowCol(hue + 0.15) * ring * (0.12 + 1.1 * groove) * (0.4 + 0.6 * occ);
        col += hollowCol(hue + 0.7) * hollowSnareRing(p.z) * (0.05 + 0.5 * rim + 0.8 * groove);
        hollowSkin(col, hollowBend(p), m, mat, hue, ndv, occ);
    }
    float air = exp(-3.2 * depth);
    // Light skims every wall the ray passes close to, and the far end of the way is never quite dark.
    col = col * air + hollowCol(hue + 0.5) * (0.03 * (1.0 - air) + 0.02 * exp(-6.0 * max(near, 0.0)));
    col += hollowBack(rd) * smoothstep(0.3, 0.95, hit ? depth : 1.0);
    col += hollowSwarm(ro, rd, hit ? t : gHollowFar);
    return col;
}

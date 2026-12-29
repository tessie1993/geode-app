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

// Ribbon Storm: one endless sheet wound about an axis in helices and scrolls, slit into ribbons, layer behind layer.
//
// Fractal family: the Lorenz manifold, the stable sheet of the storm equations x' = 10 (y - x), y' = x (r - z) - y,
// z' = x y - 8/3 z. Nearly every path of these goes round the two wings for ever; the few that come to rest at the origin
// make up this one surface, and it has to wind through all the others without ever touching them. Beside the axis the
// equations are linear and the sheet is a stair whose turn at any height can be written down (turned()). Further out it is
// rolled up round the two wings; that part is not solved but shaped after it: space is rolled round each wing's centre,
// the more the nearer (sheet()), and scroll lies within scroll.
//
// THE RIBBONS are cut along lines of equal distance from the axis, slit and slit again. In the gap beside each runs a small
// ribbon that ripples, and curls break off it. Fronts of light run down along them. Behind, the same ribbons far away fill
// the sky (cloud()).
//
// THE DROP: the storm is let off its wings (r goes below 13.9, where the endless orbits die), the sheet winds up about its
// axis, and we look down the axis into the turning stair of ribbons.
//
// ---- audio ------------------------------------------------------------------
//
//   bass       lights the film of the ribbons and leans on r, so that the whole roll gives a little
//   kick       a bright front from the outermost paths in to the axis
//   snare      opens the slits
//   mids       slide the colours of the film
//   hats       the finest threads glint
//   notes      each lights the ribbons that belong to it
//   build      more of the sheet unrolls with every bar, scroll within scroll
//   drop       down the axis
//
// ---- controls ---------------------------------------------------------------
//
//   PULSE Gusts, TEXTURE Threads, FLOW Drift, TONE Film, BUILD Unrolling, SPACE Nearness
//
// Speed runs the light down the sheet. Morph loosens the storm, Warp and Turbulence stir the clouds, Spawn cuts more
// ribbons, Fractal slits them finer, Front layer makes the ribbons broader, Back layer lights the clouds.
//
// Written from the equations; no code was taken from any published shader.

#define RS_TAU 6.2831853
#define RS_INKS 16
#define RS_WIDE 60.0
#define RS_LOOPS 134

vec3 gInk[RS_INKS];
float gRho;    // r of the equations
float gRise;   // the height at which the stair begins to turn
float gTurn;   // how much more it is turned than the equations ask
float gRoll;   // how far the sheet is rolled up round the wings
float gSteep;  // how fast sheet() may change here
vec2 gMark;    // on the sheet: which path one is on, and how long it has yet to run

vec3 ink(float x) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float u = fract(x) * 16.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(u - k), 0.0), b = max(1.0 - abs(u - 4.0 - k), 0.0), c = max(1.0 - abs(u - 8.0 - k), 0.0), d = max(1.0 - abs(u - 12.0 - k), 0.0);
    a.x += max(u - 15.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c + mat4x3(gInk[12], gInk[13], gInk[14], gInk[15]) * d;
}

mat2 rot(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }

/** How far the sheet has turned about the axis at height z: the paths' own rate of turning, summed up over their fall. */
float turned(float z) {
    float u = max(z - gRise, 0.0), a = sqrt(u), b = sqrt(gRise);
    // Lower down the true sheet lies nearly flat; here it goes on turning a little.
    return 2.37 * gTurn * (a - b * atan(a, b)) + 0.030 * gTurn * z;
}

/** Which side of the sheet p lies on, and by how much. */
float sheet(vec3 p) {
    // Rolled round the wings. On the axis nothing is rolled, so the two halves fit.
    float a = 0.7071 * (p.x + p.y), v = 0.7071 * (p.x - p.y), o = abs(a);
    vec2 w = vec2(o - 13.0, p.z - gRho + 1.0);
    float d2 = dot(w, w), roll = gRoll * exp(-d2 / 480.0) * smoothstep(0.0, 18.0, o);
    w = rot(roll) * w;
    a = sign(a + 1e-9) * (w.x + 13.0);
    float z = w.y + gRho - 1.0, r2 = a * a + v * v, th = turned(z) + 0.022 * gRoll * sqrt(r2);
    float slope = 0.030 * gTurn + (z > gRise ? 1.185 * gTurn * sqrt(z - gRise) / z : 0.0);
    gSteep = sqrt(1.0 + r2 * (slope * slope + 0.0005 * gRoll * gRoll)) * (1.0 + 1.1 * abs(roll));
    gMark = vec2(0.5 * log(r2 + 0.6) - 0.012 * z, 0.045 * z + 0.25 * log(r2 + 4.0));
    return a * sin(th) - v * cos(th);
}

/** The clouds: folded by their own swirl. */
vec3 cloud(vec3 d, float t) {
    vec3 b = growBackdrop(d, 0.10);
    vec3 q = b * 2.6;
    float w = 0.0, amp = 1.0;
    for (int i = 0; i < 5; i++) {
        q += (0.55 + 0.4 * uWarp + 0.3 * uTurbulence) * sin(q.yzx * 1.4 + vec3(0.5, 2.1, 4.0) + t * vec3(0.5, -0.4, 0.3) + 1.3 * w);
        w += amp * sin(q.x + 0.7 * q.y - 0.4 * q.z);
        q = q.zxy * 1.5;
        amp *= 0.6;
    }
    w *= 0.42;
    float v = 0.5 + 0.5 * sin(w * 4.0);
    float line = 1.0 - smoothstep(0.0, 0.22, abs(sin(w * 8.0 - 0.5 * t)));
    vec3 c = mix(ink(0.02 + 0.15 * w), ink(0.44 + 0.12 * w), smoothstep(0.4, 1.0, v)) * (0.03 + 0.24 * v * v * v);
    // Far off the storm goes on: broad ribbons round the whole sky, and between them narrow ones.
    float turn_ = atan(b.y, b.x + 1e-5) / RS_TAU, lift = b.z / (length(b.xy) + 0.35);
    for (int i = 0; i < 2; i++) {
        float n = i == 0 ? 2.0 : 5.0, q1 = lift * (i == 0 ? 2.3 : 5.5) + n * turn_ + 0.45 * w + 0.12 * t;
        float id = mod(floor(q1), i == 0 ? 2.0 : 5.0), x = abs(fract(q1) - 0.5) * 2.0;
        float lim = 0.55 + 0.20 * sin(3.0 * w + RS_TAU * turn_), band = smoothstep(lim + 0.04, lim - 0.04, x);
        float slit = 0.5 + 0.5 * cos(q1 * RS_TAU * 5.0), rim = exp(-abs(x - lim) / 0.035);
        vec3 f = ink(0.08 + 0.13 * id + 0.25 * w + 0.4 * float(i)) * (0.05 + 0.20 * slit * (0.4 + 0.6 * v)) + ink(0.55 + 0.1 * id) * rim * 0.20;
        c = mix(c, f, band * (i == 0 ? 0.85 : 0.65)) + ink(0.55 + 0.1 * id) * rim * 0.06;
    }
    return (c + ink(0.24 + 0.2 * w) * line * line * (0.03 + 0.22 * v)) * (1.0 + 0.9 * uBackLayer);
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    float live = clamp(SND_PRESENCE, 0.0, 1.0), pump = 2.0 * k0;
    float kick = min(sndShaped(clamp(SND_KICK_ENV, 0.0, 1.0)), 1.0) * live;
    float snare = min(sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)), 1.0) * live;
    float hat = clamp(0.6 * sndShaped(SND_HAT_ENV) + 0.4 * sndLevel(SND_TREBLE_ATT), 0.0, 1.2) * live;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.3) * live, mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.3) * live;
    float mt = uSoundTimeSped.y, run = 0.45 * uSoundTimeSped.x;
    float bars = SND_BAR_COUNT + mix(clamp(SND_BAR_PHASE, 0.0, 1.0), smoothstep(0.0, 1.0, SND_BAR_PHASE), 0.45);
    float drop = SND_IN_DROP, held = SND_IN_BUILD, climb = min(SND_CLIMB, 5.0) * held, sect = SND_SECTION_GLIDE;

    // Swings between magenta and cyan by way of blue, with gold for an accent; it never settles in the dull greens.
    float tone = 1.29 + 0.60 * (k3 - 0.5) + 0.09 * sin(0.5 * bars - 3.0) + 0.04 * cos(3.1416 * sect) - 0.08 * drop;
    for (int i = 0; i < RS_INKS; i++) {
        float x = float(i) / float(RS_INKS);
        float t = tone + 0.15 * sin(RS_TAU * x) - 0.18 * smoothstep(0.30, 0.45, x) * smoothstep(0.88, 0.74, x);
        vec3 c = 0.5 + 0.5 * cos(RS_TAU * (vec3(0.0, 0.31, 0.63) + t));
        c = mix(c, c * c * (3.0 - 2.0 * c), 0.8);
        gInk[i] = mix(c, pal(t), mix(0.2, 0.85, clamp(uPalLutMix, 0.0, 1.0)));
    }

    // ---- the storm ----------------------------------------------------------------------------------------------------
    gRho = 26.0 + 2.0 * sin(0.6 * bars) + 0.7 * (bass - 0.5) * pump;
    gRho = mix(gRho, 12.0 + 0.5 * (bass - 0.5) * pump, drop);
    gRise = gRho + 2.0;
    gTurn = mix(1.5 + 0.12 * climb, 2.1, drop) * mix(0.75, 1.25, k4);
    gRoll = mix(2.0 + 0.5 * sin(0.45 * bars) + 0.25 * climb, 1.5, drop) + 3.0 * (k4 - 0.5) + 0.15 * (bass - 0.5) * pump - 1.6 * uMorph;
    float cuts = mix(0.50, 1.20, k1) + 0.25 * uSpawn, open_ = 0.38 + 0.14 * drop + 0.07 * snare * pump - 0.35 * uFrontLayer;
    float fine = clamp(1.6 * k1 + uFractal + 0.5 * drop, 0.0, 1.8);
    float front = 2.2 - 3.4 * (1.0 - sqrt(kick)), gust = pump * smoothstep(0.02, 0.5, kick) * smoothstep(-1.2, -0.4, front);

    // ---- the eye --------------------------------------------------------------------------------------------------------
    float go = mix(0.45, 1.15, k2), near = exp2(1.3 * (0.5 - k5));
    float an = 0.68 * go * bars + 2.2, el = 0.52 + 0.34 * sin(0.80 * go * bars + 0.4);
    vec3 mid = vec3(0.0, 0.0, 27.0 + 6.0 * sin(0.4 * bars));
    vec3 ro = mid + near * (74.0 - 4.0 * climb) * vec3(cos(an) * cos(el), sin(an) * cos(el), sin(el));
    vec3 aim = mid + 8.0 * vec3(sin(0.7 * bars), cos(0.6 * bars), 0.0);
    float push = smoothstep(0.0, 1.0, drop);
    float stray = mix(0.2, 1.8, k2);
    vec3 ro1 = vec3(9.0 * stray * cos(0.5 * bars), 9.0 * stray * sin(0.5 * bars), 40.0 + near * 38.0);
    vec3 aim1 = vec3(3.0 * stray * sin(0.7 * bars), 3.0 * stray * cos(0.8 * bars), 20.0);
    ro = mix(ro, ro1, push);
    aim = mix(aim, aim1, push);
    vec3 fw = normalize(aim - ro), side = normalize(mix(vec3(0.25 * sin(0.4 * bars), 0.2, 1.0), vec3(cos(0.45 * bars), sin(0.45 * bars), 0.1), push));
    vec3 rt = normalize(cross(fw, side)), up = cross(rt, fw);
    float focal = uCamFocal * mix(0.8, 1.0, clamp(uSceneView.x, 0.45, 1.0)) * mix(0.95, 0.60, push) * (1.0 + 0.15 * uCamDolly);
    vec3 rd = normalize(mat3(rt, up, fw) * (uCamBasis * vec3(uv, focal)));
    float px = 1.0 / (uResolution.y * max(focal, 0.2));

    // ---- through the layers -----------------------------------------------------------------------------------------------
    float t = mix(6.0, 1.5, push), far = mix(74.0 * near + 62.0, 115.0, push), f0 = 0.0, t0 = t, ta = t, tb = t, fa = 0.0, fb = 0.0, tn = t;
    float eps = 0.02, thr = 1.0;
    int mode = 0, k = 0, all = int(clamp(uSteps * 1.4, 50.0, float(RS_LOOPS)));
    vec3 col = vec3(0.0), n = vec3(0.0), gw = vec3(0.0), gt = vec3(0.0), at = vec3(0.0);
    vec2 mark = vec2(0.0);
    vec3 lamp = normalize(rt * -0.5 + up * 0.75 - fw * 0.45);
    // Only the heart of the storm is drawn; further out the sheet thins away.
    vec3 hub = vec3(0.0, 0.0, 28.0), oc = ro - hub;
    float bq = dot(oc, rd), disc = bq * bq - dot(oc, oc) + RS_WIDE * RS_WIDE;
    if (disc <= 0.0) t = far + 1.0;
    else {
        t = max(t, -bq - sqrt(disc));
        far = min(far, -bq + sqrt(disc));
    }
    t0 = t;
    bool begun = false;
    float hit = t;
    for (int i = min(int(uSteps), 0); i < RS_LOOPS; i++) {
        if (i >= all || t > far + 0.5) break;
        vec3 e = 0.5773 * (2.0 * vec3(float(((k + 3) >> 1) & 1), float((k >> 1) & 1), float(k & 1)) - 1.0);
        vec3 p = ro + rd * t;
        if (mode == 2) p = at + e * eps;
        float f = sheet(p), wl = gMark.x, tl = gMark.y;
        if (mode == 0) {
            if (begun && f * f0 < 0.0) {
                // The sheet lies between: go in after it.
                ta = t0;
                fa = f0;
                tb = tn = t;
                fb = f;
                k = 0;
                mode = 1;
                t0 = tn;
                f0 = f;
                t = mix(ta, tb, fa / (fa - fb));
                continue;
            }
            begun = true;
            t0 = t;
            f0 = f;
            t += clamp(0.75 * abs(f) / gSteep, 0.30 + 0.004 * t, 5.0);
        } else if (mode == 1) {
            if (k > 5 || abs(f) < 0.4 * px * t * gSteep) {
                at = p;
                hit = t;
                eps = clamp(px * t, 0.004, 0.05);
                mark = gMark;
                n = gw = gt = vec3(0.0);
                mode = 2;
                k = 0;
                continue;
            }
            k++;
            if (f * fa < 0.0) {
                tb = t;
                fb = f;
                fa *= 0.5;
            } else {
                ta = t;
                fa = f;
                fb *= 0.5;
            }
            t = mix(ta, tb, clamp(fa / (fa - fb), 0.03, 0.97));
        } else {
            n += e * f;
            gw += e * wl;
            gt += e * tl;
            if (++k < 4) continue;
            // ---- one ribbon -----------------------------------------------------------------------------------------------
            n = unitOr(n, -rd);
            float c = dot(n, rd), seen = min(abs(c), 1.0), foot = px * hit / max(seen, 0.12);
            if (c > 0.0) n = -n;
            // The slope of the marks along the sheet, for lines that stay as fine as a pixel allows.
            gw = 0.75 / eps * (gw - n * dot(gw, n));
            gt = 0.75 / eps * (gt - n * dot(gt, n));
            float fw_ = length(gw) * foot, ft = length(gt) * foot;
            float s = mark.x * cuts * 2.0 + 0.10 * mark.y, id = floor(s), x = abs(fract(s) - 0.5) * 2.0;
            float wd = fw_ * cuts * 4.0, body = 1.0 - smoothstep(-wd, wd, x - (1.0 - open_));
            // Slit again, three and nine times finer.
            float x2 = abs(fract(s * 5.0) - 0.5) * 2.0, x3 = abs(fract(s * 25.0) - 0.5) * 2.0;
            float show2 = smoothstep(0.5, 0.12, wd * 5.0) * min(fine, 1.0), show3 = smoothstep(0.5, 0.12, wd * 25.0) * clamp(fine - 0.4, 0.0, 1.0);
            body *= 1.0 - show2 * smoothstep(0.80 - wd * 5.0, 0.80 + wd * 5.0, x2) * 0.9;
            // In the gap runs a small ribbon that ripples from edge to edge, and off it break curls.
            float gap = x - (1.0 - open_), sway_ = 0.5 + 0.20 * sin(mark.y * 9.0 + 2.4 * id - 0.6 * run);
            float small_ = smoothstep(0.17 + wd / open_, 0.17 - wd / open_, abs(gap / open_ - sway_)) * smoothstep(0.35, 0.10, wd);
            float gx = length(gw) * cuts * 4.0, gy = length(gt), many = 7.0;
            vec2 cu = vec2((fract(mark.y * many + 0.37 * id) - 0.5) / many / max(gy, 1e-4), (gap - 0.5 * open_) / max(gx, 1e-4)) / max(0.5 * open_ / max(gx, 1e-4), 1e-4);
            float cr = length(cu), wind = fract(atan(cu.y, cu.x + 1e-5) / RS_TAU + 0.9 * log(cr + 0.02) - 0.15 * run);
            float curl = smoothstep(0.30, 0.16, abs(wind - 0.5)) * smoothstep(1.0, 0.75, cr) * smoothstep(0.08, 0.20, cr) * smoothstep(0.22, 0.06, wd) * mix(0.35, 1.0, drop) * min(fine, 1.0);
            float extra = gap > 0.0 ? max(small_, curl) * min(0.4 + fine, 1.0) : 0.0;
            body = max(body, 0.9 * extra);
            float alive = smoothstep(RS_WIDE, 0.80 * RS_WIDE, length(at - hub)) * smoothstep(mix(12.0, 3.0, push), mix(34.0, 9.0, push), hit);
            float edge = exp(-abs(x - (1.0 - open_)) / (0.05 + 1.5 * wd));
            float thread = show3 * smoothstep(0.55 - wd * 25.0, 0.95, x3);
            // The time that is left, in fronts of light.
            float beat = mark.y * 5.0 + run, fr = fract(beat), ff = ft * 5.0;
            float pulse = (0.5 - 0.5 * cos(RS_TAU * fr)) * smoothstep(1.2, 0.3, ff);
            float line = exp(-40.0 * (fr - 0.5) * (fr - 0.5)) * smoothstep(0.6, 0.2, ff) * 0.4;
            edge = max(edge, 0.7 * extra);
            float note = sndChroma(mod(id * 5.0, 12.0));
            note *= note * live * pump;
            vec3 r = reflect(rd, n), hl = normalize(lamp - rd);
            float dif = 0.5 + 0.5 * dot(n, lamp), fre = pow(1.0 - seen, 3.0);
            float spec = pow(max(dot(n, hl), 0.0), 60.0);
            float hue = 0.13 * id + 0.35 * seen + 0.10 * mark.y + 0.12 * mids + (c > 0.0 ? 0.45 : 0.0);
            vec3 film = ink(hue);
            vec3 lit = film * (0.03 + 0.42 * dif * dif) * (0.22 + 0.95 * pulse * pulse);
            lit += ink(hue + 0.22) * fre * 0.55;
            lit += mix(vec3(1.0), film, 0.4) * spec * 0.8;
            lit += ink(hue + 0.40) * (edge * (0.55 + 0.8 * note) + line * 0.55 + thread * (0.20 + 0.35 * hat) * (0.5 + 1.4 * k1));
            lit += film * (note * 0.7 + 0.35 * pump * bass * dif);
            float ring = mark.y - front;
            lit += ink(0.46) * gust * exp(-5.0 * ring * ring) * 1.0;
            float air = exp(-0.008 * max(hit - mix(30.0, 8.0, push), 0.0));
            float a = body * alive * mix(0.90, 0.72, seen);
            col += thr * a * lit * air;
            thr *= 1.0 - a;
            if (thr < 0.06) break;
            t = tn;
            mode = 0;
            k = 0;
        }
    }
    col += thr * cloud(rd, 0.5 * mt);

    col *= 1.0 - 0.22 * smoothstep(0.8, 2.1, length(uv));
    col = max(mix(vec3(dot(col, vec3(0.3, 0.5, 0.2))), col, 1.30), 0.0) * 1.45;
    col = col / (1.0 + 0.5 * max(col.r, max(col.g, col.b)));
    fragColor = vec4(grade(col * 1.22), 1.0);
}

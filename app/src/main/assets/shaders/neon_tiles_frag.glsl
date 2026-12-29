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

// Neon Tiles: an endless fall through floors of eightfold neon tiling, each floor the one above it cut into smaller tiles
// of the same kinds; on the drop the floors fold up into a great eightfold jewel with jewel inside jewel.
//
// Fractal family: the Ammann-Beenker tiling, squares and slim rhombs that never repeat. It is the shadow of a flat sheet
// cut through the four-dimensional grid of cubes: four families of parallel lines cross, and every crossing is a tile.
// Every floor is the last one inflated by the silver ratio, 1 + sqrt 2, so all its corners are corners of the next floor
// too. Moving the sheet sideways through the grid makes the tiles change places, three at a time (phason flips).
//
// Music: bass - the panes open and close; mids - the sheet slides and tiles change places; kick - a ring of light runs out
// from below; snare - the places where tiles are changing flash; notes - each of twelve has its own corners, and lights
// them; hats - the finest floors glint; pitch - tilts the view up or down; build - faster fall and more light; drop - the
// jewel.
//
// Knobs: 0 PULSE how hard the beat drives it; 1 TEXTURE bare frames .. panes full of inner lines; 2 FLOW how far and fast the
// tiles change places; 3 TONE the hues, thin .. wide tubes; 4 BUILD open wells .. closed floors; 5 SPACE close .. high above.
// Morph shapes the panes, Turbulence and Warp bend the floors, Fractal adds floors, Spawn closes panes, Front layer the
// jewel's size, Back layer the floors above. Written from scratch.

#define NT_TAU 6.2831853
#define NT_SILVER 2.4142136
#define NT_SLOTS 12
#define NT_INKS 12

const vec2 E[4] = vec2[4](vec2(1.0, 0.0), vec2(0.70710678, 0.70710678), vec2(0.0, 1.0), vec2(-0.70710678, 0.70710678));
const vec2 F[4] = vec2[4](vec2(1.0, 0.0), vec2(-0.70710678, 0.70710678), vec2(0.0, -1.0), vec2(0.70710678, 0.70710678));
// The six pairs of directions, the commonest tiles first, with the other two directions of each.
const ivec4 PAIR[6] = ivec4[6](ivec4(0, 2, 1, 3), ivec4(1, 3, 0, 2), ivec4(0, 1, 2, 3), ivec4(1, 2, 0, 3), ivec4(2, 3, 0, 1), ivec4(0, 3, 1, 2));

vec3 gInk[NT_INKS];

// What the last tile() found.
vec2 gAt;       // where in the tile, 0..1 each way
ivec2 gWays;    // which two directions it is made of
int gKind;
float gDet;     // its slimness: 1 a square, 0.707 a rhomb
vec2 gDeep;     // where its middle lies in the hidden plane
float gEase;    // 0 as it changes places .. 1 settled
float gName;    // a number of its own

mat2 turn(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0), c = max(1.0 - abs(x - 8.0 - k), 0.0);
    a.x += max(x - 11.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}

/** The tile of side 1 at x, for the sheet at c in the hidden plane. */
void tile(vec2 x, vec2 c) {
    vec2 g = 0.5 * c - vec2(0.25, 0.10355339);
    vec2 p = 0.5 * x - vec2(0.25, 0.60355339);
    float gam[4], at[4];
    for (int k = 0; k < 4; k++) {
        gam[k] = dot(g, F[k]);
        at[k] = dot(p, E[k]) + gam[k];
    }
    gAt = vec2(0.5);
    gWays = ivec2(0, 2);
    gDeep = vec2(0.0);
    gDet = 1.0;
    gEase = 1.0;
    gKind = 0;
    gName = 0.0;
    for (int n = 0; n < 6; n++) {
        ivec4 q = PAIR[n];
        vec2 a = E[q.x], b = E[q.y], o = E[q.z], u = E[q.w];
        float det = a.x * b.y - a.y * b.x;
        // The other two directions, written in this pair.
        vec2 oo = vec2(o.x * b.y - o.y * b.x, a.x * o.y - a.y * o.x) / det;
        vec2 uu = vec2(u.x * b.y - u.y * b.x, a.x * u.y - a.y * u.x) / det;
        vec2 xx = vec2(x.x * b.y - x.y * b.x, a.x * x.y - a.y * x.x) / det;
        vec2 low = ceil(vec2(at[q.x], at[q.y]) - 0.605);
        for (int s = 0; s < 4; s++) {
            vec2 m = low + vec2(float(s & 1), float(s >> 1));
            vec2 l = m - vec2(gam[q.x], gam[q.y]);
            float v = dot(oo, l) + gam[q.z], w = dot(uu, l) + gam[q.w];
            float kv = ceil(v), kw = ceil(w);
            vec2 r = xx - kv * oo - kw * uu - m;
            if (r.x >= 0.0 && r.x < 1.0 && r.y >= 0.0 && r.y < 1.0) {
                gAt = r;
                gWays = q.xy;
                gKind = n;
                gDet = det;
                gDeep = (m.x + 0.5) * F[q.x] + (m.y + 0.5) * F[q.y] + kv * F[q.z] + kw * F[q.w] - c;
                vec2 near = vec2(kv - v, kw - w);
                near = min(near, 1.0 - near);
                gEase = smoothstep(0.0, 0.10, min(near.x, near.y));
                gName = mod(m.x + 3.0 * m.y + 5.0 * kv + 7.0 * kw, 12.0);
                return;
            }
        }
    }
}

/** A lantern far off at c, seen along rd from the origin: light, and how much it hides. r is its size, turned by `spin`. */
vec4 lantern(vec3 c, vec3 rd, float r, float beta, float spin, float px, float part) {
    float t = dot(c, rd);
    vec3 o = rd * t - c;
    if (t < 0.5 || dot(o, o) > 5.0 * r * r) return vec4(0.0);
    vec2 across = normalize(vec2(-rd.y, rd.x));
    vec2 x = vec2(dot(o.xy, across), o.z / sqrt(max(1.0 - rd.z * rd.z, 0.05)));
    float w = 1.3 * px * t;
    vec4 sum = vec4(0.0);
    // Lantern in lantern, each a silver step smaller and turned the other way.
    for (int k = 0; k < 3; k++) {
        float R = r * pow(NT_SILVER, -float(k));
        float wide = (R - abs(x.y) * sin(beta)) / cos(beta);
        float d = max((abs(x.x) - wide) * cos(beta), abs(x.y) - R);
        if (d > 3.0 * R) break;
        float line = smoothstep(w, 0.2 * w, abs(d));
        float in_ = smoothstep(w, -w, d);
        if (in_ > 0.0) {
            float a = asin(clamp(x.x / max(wide, 1.0e-3), -1.0, 1.0)) / NT_TAU * 8.0 + (k == 1 ? -spin : spin);
            float y = 1.5 * x.y / R;
            // Its tiling: two slanted families and the ribs between.
            vec3 m = abs(fract(vec3(a + y, a - y, a)) - 0.5);
            float thin = w / R * 1.6 / max(1.0 - abs(x.x) / max(wide, 1.0e-3), 0.15);
            vec3 l = smoothstep(vec3(thin), vec3(0.2 * thin), m) * smoothstep(0.35, 0.10, thin);
            line = max(line, in_ * max(l.x, max(l.y, l.z)));
        }
        vec3 lit = ink(0.50 + 0.07 * float(k)) * (0.9 * line + 0.22 * exp(-7.0 * max(d, 0.0) / R) * (1.0 - in_)) + ink(0.10) * in_ * 0.16;
        lit += ink(0.80) * exp(-9.0 * dot(x, x) / (R * R)) * in_ * 0.35;
        sum.rgb += (1.0 - 0.5 * sum.a) * lit;
        sum.a = max(sum.a, max(line, 0.75 * in_));
    }
    return sum;
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    float live = 1.0 - neonQuiet();
    float pulse = 2.0 * k0;
    float kick = min(neonKick(), 1.0) * live;
    float snare = sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)) * live;
    float hat = sndShaped(clamp(SND_HAT_ENV, 0.0, 1.0)) * live;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2) * live;
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2) * live;
    float treb = clamp(sndLevel(SND_TREBLE_ATT), 0.0, 1.2) * live;
    float ph = clamp(SND_BAR_PHASE, 0.0, 1.0);
    float bars = SND_BAR_COUNT + mix(ph, smoothstep(0.0, 1.0, ph), 0.6);
    vec3 clock = uSoundTimeSped;
    float climb = SND_CLIMB;
    float drop = smoothstep(0.0, 1.0, SND_IN_DROP);
    float high = mix(0.5, clamp(SND_PITCH_HEIGHT, 0.0, 1.0), clamp(SND_PITCH_CONFIDENCE, 0.0, 1.0));

    // Three hues at a time: the panes', the tubes' across from it, and a pale one where light is strongest.
    float tone = 0.34 - 0.004 * clock.y - 0.13 * SND_SECTION_GLIDE + 0.8 * (k3 - 0.5) - 0.03 * climb;
    for (int i = 0; i < NT_INKS; i++) {
        float x = float(i) / float(NT_INKS);
        float warm = smoothstep(0.36, 0.52, x) * smoothstep(0.98, 0.84, x);
        float pale = smoothstep(0.70, 0.80, x) * smoothstep(0.96, 0.84, x);
        float t1 = tone + 0.10 * sin(NT_TAU * x), t2 = tone + 0.66 + 0.9 * (x - 0.56);
        vec3 a = 0.5 + 0.5 * cos(NT_TAU * (vec3(0.0, 0.33, 0.67) + t1));
        vec3 b = 0.5 + 0.5 * cos(NT_TAU * (vec3(0.0, 0.33, 0.67) + t2));
        a = neonPal(mix(a, a * a * 1.2, 0.7), t1);
        b = neonPal(mix(b, b * b * 1.2, 0.6), t2);
        gInk[i] = mix(mix(a, b, warm), mix(b, vec3(1.0, 0.96, 0.88), 0.55), pale);
    }

    // The fall: one floor for every whole step, for ever.
    float fall = 0.26 * bars + 0.05 * clock.x + 0.35 * SND_CLIMB;
    float part = fract(fall);
    // Where the sheet lies in the hidden plane. A quarter turn and a silver step for each floor keep all floors in one tiling.
    vec2 hidden = mix(0.25, 1.5, k2) * vec2(cos(0.21 * clock.y + 0.3 * bars), sin(0.16 * clock.y + 0.23 * bars + 0.7));

    float narrow = clamp(uSceneView.x, 0.42, 1.0);
    float yaw = 0.22 * bars + 0.04 * clock.x;
    float tip = mix(0.78 + 0.50 * sin(1.35 * bars + 0.6) + 0.25 * (high - 0.5), 0.46 + 0.26 * sin(0.9 * bars), drop);
    vec3 fw = vec3(cos(yaw) * cos(tip), sin(yaw) * cos(tip), -sin(tip));
    float lean = 0.55 * sin(0.8 * bars) * (1.0 - 0.5 * drop);
    vec3 side = normalize(cross(fw, vec3(0.0, 0.0, 1.0)));
    vec3 up = cross(side, fw);
    side = cos(lean) * side + sin(lean) * up;
    up = cross(side, fw);
    vec3 rd = normalize(mat3(side, up, fw) * (uCamBasis * vec3(uv, uCamFocal * 0.85)));
    vec2 bend = vec2(sin(3.1 * rd.y + 0.3 * clock.y), cos(2.7 * rd.x - 0.25 * clock.y));
    rd = normalize(rd + vec3(0.0, 0.0, 0.20 * neonChaos() * bend.x + 0.16 * neonFlow() * bend.y));
    float px = 2.0 / (uResolution.y * uCamFocal * 0.85);

    float scale = 0.95 * mix(1.7, 0.55, k5);
    vec2 stand = vec2(1.2 * sin(0.31 * bars), 1.2 * cos(0.27 * bars));

    // The jewel: thirty-two hands of light behind eighteen facets, a shell inside a shell.
    float away = 4.7 * mix(1.4, 1.0, smoothstep(0.42, 1.0, narrow)) * (1.0 - 0.2 * uCamDolly) * mix(0.8, 1.3, k5);
    vec3 jo = -fw * away;
    float beta = 0.76 + 0.10 * sin(0.8 * bars);
    float spin = 0.13 * clock.x + 0.2 * bars;
    vec4 shell = 1.75 * (1.0 + 0.3 * uFrontLayer) * pow(vec4(1.6), -vec4(0.0, 1.0, 2.0, 3.0) + part) * (0.25 + 0.75 * drop);
    vec4 in_ = vec4(-1.0e3), out_ = vec4(1.0e3), in2 = in_, out2 = out_;
    ivec4 inOf = ivec4(0), outOf = ivec4(0);
    if (drop > 0.01) {
        for (int i = 0; i < 18; i++) {
            float a = spin + NT_TAU / 8.0 * float(i & 7) + (i > 7 ? NT_TAU / 16.0 : 0.0);
            vec3 n = vec3(cos(beta) * vec2(cos(a), sin(a)), i > 7 ? -sin(beta) : sin(beta));
            if (i > 15) n = vec3(0.0, 0.0, i > 16 ? -1.0 : 1.0);
            float dn = dot(rd, n);
            vec4 t = (shell - dot(jo, n)) / (abs(dn) < 1.0e-4 ? 1.0e-4 : dn);
            if (dn < 0.0) {
                inOf = ivec4(mix(vec4(inOf), vec4(float(i)), step(in_, t)));
                in2 = max(in2, min(in_, t));
                in_ = max(in_, t);
            } else {
                outOf = ivec4(mix(vec4(outOf), vec4(float(i)), step(t, out_)));
                out2 = min(out2, max(out_, t));
                out_ = min(out_, t);
            }
        }
    }

    float front = 5.0 * (1.0 - sqrt(kick));
    float shine = smoothstep(0.0, 0.3, kick) * pulse;
    float tube = mix(0.012, 0.045, k3);
    float floors = clamp(4.0 + 1.5 * uFractal + 0.012 * (uSteps - 90.0), 3.0, 6.0);
    vec3 col = vec3(0.0);
    float through = 1.0;
    int start = drop > 0.01 ? 0 : 8;

    for (int i = start; i < 8 + 6; i++) {
        if (through < 0.03) break;
        if (i == 8 && drop > 0.01) {
            // Smaller lanterns rise round the great one, near ones and far ones; all stand mirrored in the floor.
            float ground = -2.0;
            for (int n = 0; n < 33; n++) {
                bool far2 = (n & 15) > 7, wet = n > 15;
                if (wet && rd.z > 0.0) break;
                float a = NT_TAU / 8.0 * (float(n & 7) + (far2 ? 0.5 : 0.0)) + 0.03 * bars;
                float own = 0.5 + 0.5 * sin(2.4 * float(n & 15) + 0.7);
                float up_ = mix(ground - 1.5, (far2 ? 0.9 : -0.35) + 0.8 * own + 0.12 * sin(1.3 * bars + 4.0 * own), smoothstep(0.25 * own, 0.6 + 0.4 * own, drop));
                vec3 at = vec3((far2 ? 11.0 : 5.6) * vec2(cos(a), sin(a)), up_);
                float big = (far2 ? 1.15 : 0.75) * (0.75 + 0.5 * own);
                if (n == 32) { at = vec3(0.0); big = shell.y; }
                if (wet) at.z = 2.0 * ground - at.z;
                vec4 l = lantern(at - jo, wet ? normalize(rd + vec3(0.0, 0.0, 0.006 * sin(60.0 * rd.x + 45.0 * rd.y + clock.y))) : rd, big, beta, spin * (own > 0.5 ? 1.0 : -1.0) + own, px, part);
                float air = drop * (wet ? 0.45 : 1.0) * (far2 ? 0.65 : 1.0);
                col += through * air * l.rgb * (0.8 + 0.5 * bass);
                through *= 1.0 - (wet ? 0.15 : 0.8) * air * l.a;
            }
        }
        float t, show, size, level, seam = 1.0e3;
        vec2 q;
        vec3 U, V, N, p;
        if (i < 8) {
            // Front facets from the outer shell in, then back facets from the inner shell out.
            int s = i < 4 ? i : 7 - i;
            if (in_[s] >= out_[s]) continue;
            t = i < 4 ? in_[s] : out_[s];
            if (t < 0.1) continue;
            int of = i < 4 ? inOf[s] : outOf[s];
            float a = spin + NT_TAU / 8.0 * float(of & 7) + (of > 7 ? NT_TAU / 16.0 : 0.0);
            float ud = of > 7 ? -1.0 : 1.0;
            N = vec3(cos(beta) * vec2(cos(a), sin(a)), ud * sin(beta));
            U = vec3(-sin(a), cos(a), 0.0);
            if (of > 15) N = vec3(0.0, 0.0, of > 16 ? -1.0 : 1.0);
            V = cross(N, U);
            p = jo + rd * t;
            level = float(s) - part;
            seam = 0.6 * (i < 4 ? in_[s] - in2[s] : out2[s] - out_[s]);
            size = 0.62 * scale * pow(NT_SILVER, -level) * 0.8;
            q = vec2(dot(p, U), dot(p, V)) / size;
            show = drop * smoothstep(0.56, 0.42, shell[s] / away) * smoothstep(3.0, 2.2, level);
        } else {
            // Floors below, or the same going up.
            float k = float(i - 8);
            if (k > floors) break;
            bool down = rd.z < 0.0;
            level = (down ? 1.0 + k : -k) - part;
            float z = pow(NT_SILVER, -level);
            t = (z - 1.0) / (abs(rd.z) < 1.0e-4 ? 1.0e-4 * sign(rd.z + 1.0e-9) : rd.z);
            p = vec3(stand, 1.0) + rd * t;
            size = 0.80 * scale * z;
            q = p.xy / size;
            U = vec3(1.0, 0.0, 0.0);
            V = vec3(0.0, 1.0, 0.0);
            N = vec3(0.0, 0.0, 1.0);
            show = smoothstep(0.04, 0.30, abs(z - 1.0)) * (down ? smoothstep(floors + 0.2, floors - 0.8, k - part) : smoothstep(3.0, 1.4, k + part) * (1.0 + 0.5 * uBackLayer));
            show *= 1.0 - 0.6 * drop;
        }
        float facing = min(abs(dot(rd, N)), 1.0);
        float foot = px * t / (size * max(facing, 0.08));
        show *= smoothstep(0.8, 0.25, foot);
        if (show < 0.01) continue;
        vec2 c = pow(NT_SILVER, -max(level, -1.5)) * hidden * turn(0.5 * NT_TAU * level);
        // Twice: the tile we are in, and the smaller tile it is cut into, a silver step down in the same tiling.
        vec2 at0 = vec2(0.5), deep0 = vec2(0.0);
        ivec2 ways0 = ivec2(0, 2);
        int kind0 = 0;
        float det0 = 1.0, ease0 = 1.0, name0 = 0.0, young = 0.0, youngNote = 0.0;
        for (int g = 0; g < 2; g++) {
            if (g > 0 && foot > 0.10) break;
            tile(g < 1 ? q : q * NT_SILVER, g < 1 ? c : -c / NT_SILVER);
            if (g < 1) {
                at0 = gAt; ways0 = gWays; kind0 = gKind; det0 = gDet; deep0 = gDeep; ease0 = gEase; name0 = gName;
            } else {
                vec2 o2 = min(gAt, 1.0 - gAt) * gDet;
                float n2 = min(o2.x, o2.y), w2 = 2.6 * foot;
                young = (smoothstep(0.020 + w2, 0.020 - w2, n2) + 0.30 * exp(-11.0 * n2)) * smoothstep(0.10, 0.04, foot);
                youngNote = sndChroma(gName);
                youngNote *= youngNote * live * smoothstep(0.10, 0.04, foot);
            }
        }
        gAt = at0; gWays = ways0; gKind = kind0; gDet = det0; gDeep = deep0; gEase = ease0; gName = name0;

        // How near the ray passes each tube, in tile sides: a true round tube in space.
        vec2 e1 = E[gWays.x], e2 = E[gWays.y];
        float u1 = dot(rd, U * e1.x + V * e1.y), u2 = dot(rd, U * e2.x + V * e2.y);
        vec2 off = min(gAt, 1.0 - gAt) * gDet;
        vec2 pass_ = off * facing / sqrt(max(1.0 - vec2(u2 * u2, u1 * u1), 0.02));
        float nearest = min(pass_.x, pass_.y);
        float inner = min(off.x, off.y);
        float pxl = px * t / size;
        // Where the light of the kick stands.
        float run = (i < 8 ? 1.6 * length(p) : log(1.0 + 2.0 * length(p.xy - stand) / max(size, 0.05))) - front;
        float hot = exp(-3.0 * run * run) * shine;
        float r = tube * (0.6 + 0.4 * gEase) * (1.0 + 0.30 * (bass - 0.5) * pulse + 0.7 * hot);
        float line = smoothstep(r + pxl, r - pxl, nearest) * min(1.0, 2.0 * r / pxl);
        float round_ = sqrt(max(1.0 - nearest * nearest / (r * r), 0.0));
        vec2 corner = min(gAt, 1.0 - gAt);
        float node = length(corner.x * e1 + corner.y * e2 * sign((gAt.x - 0.5) * (gAt.y - 0.5)));

        float turning = 1.0 - gEase;
        float deep = dot(gDeep, gDeep);
        float hue = 0.06 + 0.10 * sin(1.1 * level + 2.2 * deep);
        float warm = 0.50 + 0.08 * sin(1.9 * level) + 0.05 * deep;
        float note = sndChroma(gName);
        note *= note * live;

        // Panes: dark glass with lines that follow the frame, open in the middle of the squares.
        float big = gDet > 0.9 ? 0.5 : 0.35355;
        float in1 = inner / big;
        float full = mix(-0.25, 1.25, clamp(k4 + 0.35 * uSpawn + 0.12 * (bass - 0.5) * pulse, 0.0, 1.0)) + 0.35 * sin(3.0 * deep + 0.4 * bars) + (gDet > 0.9 ? -0.15 : 0.40);
        float hole = mix(in1, 1.0 - 1.4 * length(gAt - 0.5), neonForm());
        float soft = 2.0 * foot + 0.02;
        float pane = smoothstep(full + soft, full - soft, hole);
        float rings = mix(2.0, 5.0, k1);
        float wave = abs(fract(rings * in1 - 0.12 * clock.y - 0.5) - 0.5) * 2.0;
        float fine = smoothstep(0.55, 1.0, 1.0 - wave) * smoothstep(0.5, 0.12, rings * foot / big) * smoothstep(0.0, 0.4, k1) * mix(0.55, 1.0, smoothstep(0.5, 1.0, k1));
        // The finest cut: a lattice along the tile's own sides.
        vec2 comb2 = abs(fract(gAt * 6.0 + 0.5) - 0.5) / 6.0 * gDet;
        float lace = smoothstep(1.4 * foot + 0.006, 0.3 * foot, min(comb2.x, comb2.y)) * smoothstep(0.10, 0.03, foot) * smoothstep(0.55, 1.0, k1);
        fine = max(fine, 0.9 * lace);
        float slant = 0.35 + 0.65 * fract(0.31 * float(gKind) + 0.12);
        float sheen = pow(1.0 - facing, 3.0);
        vec3 glass = ink(hue + 0.02 * float(gKind)) * (0.04 + 0.30 * slant * slant * (1.0 - 0.6 * in1) + 0.4 * sheen);
        glass += ink(hue + 0.05) * fine * (0.42 + 0.9 * hot);
        glass += ink(warm) * (0.9 * turning * (0.03 + 1.1 * snare * pulse) + 0.16 * hot * (1.0 - in1) + 0.22 * note * (1.0 - in1) + 0.9 * note * fine);
        // The next generation glows in the glass already, dim, and rises with the melody.
        glass += ink(warm + 0.06) * young * (i < 8 ? 0.35 : 1.0) * (0.22 + 0.75 * mids + 0.5 * hot) * smoothstep(-0.1, 0.3, k1);
        glass += ink(0.74) * youngNote * (0.12 + 0.6 * young);
        // Tubes with a white heart.
        vec3 lamp = ink(warm) * (0.35 + 0.75 * round_) + ink(0.80) * pow(round_, 6.0) * (0.45 + 0.5 * climb);
        lamp *= 0.75 + 1.4 * hot + (0.5 * hat + 0.3 * treb) * smoothstep(1.5, 3.0, level);
        lamp += ink(0.80) * exp(-90.0 * node * node) * (0.25 + 1.6 * note);
        float haze = exp(-0.10 * t);
        float halo = exp(-13.0 * nearest) * 0.22 * smoothstep(1.0, 0.2, foot);

        // The jewel's own edges, where facet meets facet.
        float rib = 0.010 * (0.4 + shell[min(i, 7 - i) & 3]);
        float ridge = i < 8 ? smoothstep(rib + px * t, rib - px * t, seam) : 0.0;
        float core = max(1.0 - seam / rib, 0.0);
        lamp = mix(lamp, ink(0.52) * (0.4 + 0.6 * core + 0.6 * hot) + ink(0.80) * core * core * 0.7, ridge);
        line = max(line, ridge);
        halo += i < 8 ? 0.30 * exp(-14.0 * seam) : 0.0;

        float a = show * (1.0 - (1.0 - pane * 0.90) * (1.0 - line));
        vec3 here = mix(glass * pane * 0.90, lamp, line);
        col += through * show * haze * (here + ink(warm) * halo * (0.7 + 0.6 * bass + hot));
        through *= 1.0 - a;
    }

    // Where the floors run out, haze, and out of it a city of the same tiles: towers, behind them smaller ones, a silver
    // step each time, and all of it upside down in the floor.
    float rise = abs(rd.z), wetness = rd.z < 0.0 ? 0.75 : 1.0;
    float ha = atan(rd.y, rd.x) / NT_TAU + 0.5;
    vec3 far_ = ink(0.08) * 0.05 + ink(0.10) * exp(-13.0 * rise) * (0.42 + 0.12 * climb) + mix(ink(0.10), vec3(1.0, 0.80, 0.62), 0.6) * exp(-38.0 * rise) * 0.40;
    for (int j = 2; j >= 0; j--) {
        float n = j > 1 ? 233.0 : (j > 0 ? 97.0 : 40.0);
        float step_ = n / 40.0, u = ha * n + 0.3 * float(j);
        float id = mod(floor(u), n), x = abs(fract(u) - 0.5) * 2.0;
        float tall = 0.5 + 0.25 * sin(id * NT_TAU * 17.0 / n + 1.0) + 0.25 * sin(id * NT_TAU * 29.0 / n + 2.0 * float(j));
        float top = (0.012 + 0.17 * pow(tall, 3.0)) / sqrt(step_) * (1.0 + 0.25 * bass * sin(id * NT_TAU * 7.0 / n)) * (1.0 - 1.3 * x) * step(x, 0.62);
        float du = px * n / NT_TAU;
        float body = smoothstep(px, -px, rise - top) * smoothstep(0.60 + 2.0 * du, 0.60 - 2.0 * du, x);
        float rimmed = max(smoothstep(2.4 * px, 0.5 * px, abs(rise - top)) * step(x, 0.60), body * smoothstep(0.54 - 3.0 * du, 0.58, x));
        // Its windows: rhombs.
        vec2 g = vec2(2.0 * x, rise * 40.0 * step_ / 3.0);
        vec2 l2 = abs(fract(vec2(g.x + g.y, g.x - g.y)) - 0.5);
        float mesh = smoothstep(0.08 + 5.0 * du, 0.02, min(l2.x, l2.y)) * smoothstep(0.30, 0.08, du);
        vec3 c = mix(ink(0.12), ink(0.56), clamp(1.0 - rise / max(top, 0.01), 0.0, 1.0)) * (0.55 - 0.10 * float(j)) * (0.5 + 0.7 * mids) + ink(0.50 + 0.05 * sin(id)) * (0.7 * rimmed + 0.25 * mesh * step(0.0, sin(3.7 * id + floor(g.y))));
        c *= (0.75 + 0.35 * climb) * mix(1.0, 0.6, 0.5 * float(j));
        far_ = mix(far_, c, max(body, rimmed) * (1.0 - 0.75 * exp(-35.0 * rise) - 0.15 * float(j)) * (rd.z < 0.0 ? 0.4 : 1.0));
    }
    far_ *= wetness;
    col += through * far_;
    col *= neonGlow();
    fragColor = vec4(neonFinish(col / (1.0 + 0.3 * max(col.r, max(col.g, col.b))), 1.35), 1.0);
}

// The uniform block, the sound engine's frame (lib_sound, included below) and
// view() that EVERY fragment style shares.
//
// This is a verbatim lift out of kaleido_frag.glsl, which was the canonical
// copy: the same block, comments included, was pasted into all 22 fragment
// styles. Duplication that size is not a style problem, it is a correctness
// one - "Drift ping-pongs rather than running away" was fixed in view() once
// and had to land in 22 files, and any file that missed a fix quietly became a
// second behaviour under the same slider. New styles include this instead, so
// there is one view() to reason about and one place a fix has to land.
//
// Frame-invariant view setup is packed by SceneViewTerms on the CPU. The
// legacy uniforms remain declared for style-specific reads and user shader
// overrides; view() itself reads only the packed terms and pixel-dependent
// inputs.
//
// A style includes this, then lib_palette, then lib_scene_grade - grade()
// calls pal(), so the palette has to be declared between them.

// GLSL ES 3.00 defaults fragment sampler2D to LOWP (range [-2,2), ~8
// fraction bits). uSoundTex is R32F; on GPUs honoring sampler precision
// (Mali) every read is clamped and quantized. Declared here as well as at the
// top of the style file so an including shader that forgot its own precision
// statement still reads full-precision texels.
precision highp sampler2D;

// Sound reaches every style through here, so a style never includes lib_sound
// itself (a second paste is a redefinition error). Only a style that does not
// include this file includes lib_sound directly.
//#include lib_sound

// x * x: pow() is undefined for a negative base, and a phone may draw the pixel black.
float sqr(float x) { return x * x; }
vec3 sqr(vec3 x) { return x * x; }

// atan(p.y, p.x), and 0 at the origin, where atan() is undefined.
float angleOf(vec2 p) { return atan(p.y, p == vec2(0.0) ? 1.0 : p.x); }

// n at unit length, or `other` where there is none: the taps round a crease can cancel out.
vec3 unitOr(vec3 n, vec3 other) { return dot(n, n) > 0.0 ? normalize(n) : other; }

uniform float uTime;
uniform vec2 uResolution;
// Frame-invariant view() terms from core/viz/styles/shader/SceneTerms.hpp.
uniform vec4 uSceneView;        // aspect, unused, kaleidoscope segment, morph fade
uniform vec4 uSceneRotation;    // mat2(cos, -sin, sin, cos), column-major constructor payload
uniform vec4 uSceneViewMotion;  // bounded drift x/y, twist exponent, warp amplitude
uniform float uZoom;
uniform float uRotation;
uniform float uColorShift;
uniform float uHueRange;
uniform float uSat;
uniform float uBright;
uniform float uInvert;
uniform float uIntensity;
uniform float uMirrorX;
uniform float uTurbulence;
uniform float uPalBase;
uniform float uPalRange;
uniform float uContrast;
uniform float uGamma;
uniform float uDuotone;
uniform float uBloom;
uniform float uWarp;
uniform float uRipple;
uniform float uSymmetry;
uniform float uKaleido;
uniform float uMorph;
uniform float uPosterize;
uniform float uSway;
uniform float uDriftX;
uniform float uDriftY;
uniform float uTile;
uniform float uTwist;
// Where the twist turns from and how its angle grows with distance (core/viz/TwistShape.hpp); 0, 0 and 0 is the
// plain twist about the middle.
uniform vec2 uTwistCentre;
uniform float uTwistBend;
uniform float uTemperature;
uniform float uSolarize;

// ---- grow and layers --------------------------------------------------------
//
// Customize › Shape › Grow (core/viz/ParamTable.inc spawn .. backLayer), for the
// music to drive through the reaction routes, waves, envelopes and knobs. The
// family libraries draw them; each library takes its old path at the default,
// so a style that ignores them (or sits at 0) draws exactly what it drew.
// None of them may touch a colour, a brightness or a turn.
//
// uSpawn 0..1: more of the subject, a second copy splitting off and easing away.
// uFractal 0..1: smaller self-similar copies growing on the subject's surface.
// uFrontLayer, uBackLayer -1..1: how far the foreground (the subject) and the
// background (the sky, the field) open (up) or draw in (down); 0 as designed.
uniform float uSpawn;
uniform float uFractal;
uniform float uFrontLayer;
uniform float uBackLayer;
// uFormula 0..1: which of a raymarched style's own distance formulas draws it
// (another fold operator, primitive or iteration rule), crossfaded or stepped
// along 0..1; 0 is the style's first, as it always drew. ParamTable.inc formula.
uniform float uFormula;
// uShapeMix 0..1: how far a raymarched style melts the shape graph (core/viz/ShapeGraph) into its own form;
// 0 is the style's own distance and colour, untouched. ParamTable.inc shapes.
uniform float uShapeMix;
// The shape graph itself (ShapeGraph::Packed, ticked once a frame by the renderer and uploaded only to a
// program that reads it; lib_shapes draws it). uShapes: eight shapes of four vec4, [0] place and role (w 0 a
// head, 1 a child), [1] size times presence and colour index, [2] primitives A and B, their crossfade and the
// presence, [3] operations A and B, their crossfade and the blend radius. uShapeCount: how many entries the
// walk reads. uShapeFold: folds A, folds B, their crossfade, how far space is folded. uShapeMelt: the blend
// radius the graph melts into the style's own distance with.
uniform vec4 uShapes[32];
uniform int uShapeCount;
uniform vec4 uShapeFold;
uniform float uShapeMelt;
// uShadow 0..1, uEscapeColor 0..1: Soft shadows and Escape colour (ParamTable.inc shadow, escapeColor), lib_shade's.
uniform float uShadow;
uniform float uEscapeColor;
// uLife 0..1 (ParamTable.inc life) and its births (core/viz/Births: two vec4 a birth, three births), all 0 at
// Life 0, where lib_grow's birth passes are all skipped.
uniform float uLife;
uniform vec4 uBirths[6];
// The rules the family libraries share for Grow and layers (growSwell, growSpawnShift ..).
//#include lib_grow

// ---- the style knobs --------------------------------------------------------
//
// Six per-style controls, each 0..1, whose meaning each style names in its own
// header in the same order: k0 PULSE, k1 TEXTURE, k2 FLOW, k3 TONE, k4 BUILD,
// k5 SPACE. They live here rather than in the style files because they are one
// contract for every style that reads them: the engine fills one array, and a
// second declaration in a style would be a redefinition error once pasted
// beside this one.
//
// Customize › Shape › Style (ParamTable.inc knobPulse .. knobSpace), for the user, the waves, the
// envelopes, the routes and the macro knobs to move. At rest every knob is 0.5, the midpoint each style
// was tuned around. ShaderScene uploads them only to a program that keeps uKnob past linking.
uniform float uKnob[6];

// ---- where the fingers are ------------------------------------------------
//
// core/viz/TouchField is the model; ShaderScene.uploadTouch() is the
// upload. All of it is ZERO when nothing is being touched, so a style that
// ignores these draws exactly what it drew before they existed.
//
// COORDINATES: y-up NDC. x and y in -1..1, origin at the centre of the
// surface, +y toward the top. Aspect is NOT pre-applied - multiply x by
// uResolution.x/uResolution.y yourself, exactly as view() does on its first
// two lines, or a finger on a landscape phone lands somewhere the user did
// not put it. lib_touch.glsl does that correction for you.

/** Slots in uTouchPoints. Mirrors TouchField::kMaxPoints (core/viz); changing one alone breaks the upload. */
#define TOUCH_MAX_POINTS 5

/** xy = the primary point, z = strength 0..1, w = age in seconds. */
uniform vec4 uTouchAnchor;
/** Per finger: xy = position, z = strength 0..1, w = age in seconds. */
uniform vec4 uTouchPoints[TOUCH_MAX_POINTS];
/** Occupied slots of uTouchPoints, including slots still fading after release. */
uniform int uTouchCount;
/** TouchField gesture: 0 none, 1 anchor, 2 axis, 3 vortex. */
uniform int uTouchGesture;
/** Two-finger vector, point 1 minus point 0. Zero with fewer than two down. */
uniform vec2 uTouchAxis;
/** Three-plus-finger signed swirl rate about their centroid. */
uniform float uTouchSpin;

/**
 * The user's Detail control as a march-step budget - MarchBudget.forDetail().
 *
 * A float rather than an int because it is a BUDGET, not a loop bound: the
 * loop bound is a compile-time constant (see lib_sdf3's RAYMARCH note) and
 * this is what the body breaks on. Uploaded to every fragment style; the ones
 * that do not march never read it and the linker drops it.
 */
uniform float uSteps;

/**
 * Tile: the plane `tile` times over, every other copy mirrored so neighbours meet edge to edge (a hard wrap
 * cracked the picture along every boundary). view(), arbView() and lucidView() all tile through this.
 *
 * `halfCopy` is half a copy's width in the plane's own units. A copy is the -1..1 square, but a wide screen runs
 * past it, so squares from the start folded its long side over the moment Tile left 1. There the middle copy
 * begins as wide as the screen and is the square from Tile 2 on. An upright screen fits the square throughout.
 */
vec2 tilePlane(vec2 uv, float tile) {
    if (tile <= 1.0) return uv;
    vec2 p = uv * tile;
    float longSide = uResolution.x / uResolution.y;
    float halfCopy = max(1.0, min(longSide, 1.0 / (tile - 1.0)));
    vec2 n = floor((p + halfCopy) / (2.0 * halfCopy));      // which copy; 0 is the middle one, left as it is
    return (p - 2.0 * halfCopy * n) * (1.0 - 2.0 * mod(n, 2.0));
}

vec2 view() {
    vec2 uv = vUv * 2.0 - 1.0;
    uv.x *= uSceneView.x;
    if (uMirrorX > 0.5) uv.x = abs(uv.x);
    // VIEW_BENDS_IN_3D: a present that bends its 3D shape by the Kaleidoscope, Twist, Tile and Ripple
    // (lib_field3d) defines it before including this file, so the screen is not bent a second time.
#ifndef VIEW_BENDS_IN_3D
    // Kaleidoscope: fold the plane into uSymmetry angular wedges.
    if (uSceneView.z > 0.0) {
        float rad = length(uv);
        float ang = rad > 1e-5 ? atan(uv.y, uv.x) : 0.0; // atan(0, 0) is undefined in GLSL ES
        float seg = uSceneView.z;
        ang = abs(mod(ang, seg) - seg * 0.5);
        uv = vec2(cos(ang), sin(ang)) * rad;
    }
#endif
    // VIEW_OWNS_SHAPE: a style that spends uMorph, uTurbulence and uWarp on
    // its own geometry (the style families: Complexity and Chaos macros move
    // these) defines it before including this file, so the generic screen
    // distortions below do not bend its picture a second time.
#ifndef VIEW_OWNS_SHAPE
    // Morph: blend the plane toward a polar remap (angle,radius swap), a
    // smooth geometric metamorphosis that works on any scene.
    // The angle is folded (abs) rather than taken raw: atan jumps from +pi to
    // -pi along the negative x axis, so a raw ma / pi tore every morphing
    // frame from the left edge to the centre, and MotionField keeps morph
    // above zero for most music.
    if (uSceneView.w > 0.0) {
        float mr = length(uv);
        float ma = mr > 1e-5 ? atan(uv.y, uv.x) : 0.0; // atan(0, 0) is undefined in GLSL ES
        vec2 polar = vec2(abs(ma) / 1.5707963 - 1.0, (mr - 0.7) * 1.6);
        // Faded to nothing at the centre: atan has no angle at r = 0, so every
        // angle met at one point and the centre of the frame drew as a pinched
        // vortex whenever morph was up (MotionField holds it near 0.7).
        uv = mix(uv, polar, uSceneView.w * smoothstep(0.0, 0.6, mr));
    }
#endif
    uv = mat2(uSceneRotation.xy, uSceneRotation.zw) * uv;
    // Drift and shake move the picture after the spin and the morph. Added
    // before them, the rotation pivoted on -drift and the morph's pinch rode
    // the drift, so the whole frame spun around a wandering off-centre point.
    // Drift ping-pongs rather than running away. The composite pass wraps its
    // own drift with fract() because it samples a BOUNDED image ("Wrap so the
    // image scrolls instead of smearing at the clamped edge"), but uv here
    // indexes an unbounded procedural domain, where a hard wrap would teleport
    // the whole field by a screen width once per cycle. A triangle wave is the
    // bounded form that stays continuous: its slope is exactly the old one for
    // the first cycle, so nothing pops on the styles that read as scrolling
    // (plasma, aurora, voronoi, grid, waves), while a centred subject - the
    // sun, the ring, the spiral - always comes back instead of leaving frame
    // for good and stranding the user on a black screen.
    uv += uSceneViewMotion.xy;
    float z = uZoom;
    uv /= max(z, 0.05);
#ifndef VIEW_OWNS_SHAPE
    uv += uTurbulence * 0.06 * vec2(sin(uv.y * 6.0 + uTime), cos(uv.x * 6.0 + uTime * 1.3));
#endif
#ifndef VIEW_BENDS_IN_3D
    // Radial twist: rotate by an angle growing with radius.
    if (abs(uTwist) > 0.001) {
        vec2 tc = uv - uTwistCentre;
        float tl = length(tc);
        if (uTwistBend != 0.0) tl = pow(max(tl, 1e-5), uSceneViewMotion.z);
        float tr = tl * uTwist * 2.0;
        uv = uTwistCentre + mat2(cos(tr), -sin(tr), sin(tr), cos(tr)) * tc;
    }
    uv = tilePlane(uv, uTile);
#endif
#ifndef VIEW_OWNS_SHAPE
    // Domain warp: swirl coordinates by a sin/cos field.
    if (uWarp > 0.001) {
        uv += uSceneViewMotion.w * vec2(sin(uv.y * 3.0 + uTime * 1.1), cos(uv.x * 3.0 + uTime * 0.9));
    }
#endif
#ifndef VIEW_BENDS_IN_3D
    // Concentric ripple distortion driven by radius.
    if (uRipple > 0.001) {
        float r = length(uv);
        uv *= 1.0 + uRipple * 0.15 * sin(r * 14.0 - uTime * 3.0 + sndShaped(SND_LOW) * 4.0);
    }
#endif
    return uv;
}

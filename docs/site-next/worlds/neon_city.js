// Beat Realms 3D's own "neon city" style, as it runs on the phone.
export const uniforms = {"uSoundDrive":1,"uSoundEvents":[0.2,0,0,0],"uTime":37,"uResolution":[0,0],"uSceneView":[0,0,0,0],"uSceneRotation":[0,0,0,0],"uSceneViewMotion":[0,0,0,0],"uZoom":1,"uColorShift":0,"uHueRange":1,"uSat":1,"uInvert":0,"uIntensity":1,"uMirrorX":0,"uTurbulence":0,"uPalBase":0,"uPalRange":1,"uContrast":1,"uDuotone":0,"uWarp":0,"uRipple":0,"uMorph":0,"uPosterize":0,"uTile":1,"uTwist":0,"uTwistCentre":[0,0],"uTwistBend":0,"uSolarize":0,"uSpawn":0,"uFractal":0,"uFrontLayer":0,"uBackLayer":0,"uLife":0,"uBirths":[0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0],"uKnob":[0.5,0.5,0.5,0.5,0.5,0.5],"uSteps":96,"uSoundTimeSped":[37,35,33],"uCamPos":[0,0,37],"uCamBasis":[1,0,0,0,1,0,0,0,1],"uCamFocal":1.6,"uCamDolly":0,"uPalLutMix":0,"uPalLutRow":0.5,"uPalStops":[0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0],"uPalStopCount":0,"uSceneGrade":[0,0,0,0]};
export const frag = `#define VIEW_OWNS_SHAPE
precision highp float;
precision highp sampler2D;
in vec2 vUv;
out vec4 fragColor;
precision highp sampler2D;
precision highp sampler2D;
uniform vec4 uSound[29];
uniform sampler2D uSoundTex;
uniform float uSoundDrive;
uniform vec4 uSoundEvents;
uniform vec2 uSoundCounts;
#define SND_BASS               uSound[0].x
#define SND_MID                uSound[0].y
#define SND_TREBLE             uSound[0].z
#define SND_VOL                uSound[0].w
#define SND_BASS_ATT           uSound[1].x
#define SND_MID_ATT            uSound[1].y
#define SND_TREBLE_ATT         uSound[1].z
#define SND_VOL_ATT            uSound[1].w
#define SND_SUB                uSound[2].x
#define SND_SUB_ATT            uSound[2].y
#define SND_MID_HIGH           uSound[2].z
#define SND_MID_HIGH_ATT       uSound[2].w
#define SND_LOW                uSound[3].x
#define SND_MIDDLE             uSound[3].y
#define SND_HIGH               uSound[3].z
#define SND_LEVEL              uSound[3].w
#define SND_BASS_PRESENCE      uSound[4].x
#define SND_MID_PRESENCE       uSound[4].y
#define SND_TREBLE_PRESENCE    uSound[4].z
#define SND_INTENSITY          uSound[4].w
#define SND_BASS_TIME          uSound[5].x
#define SND_MID_TIME           uSound[5].y
#define SND_TREBLE_TIME        uSound[5].z
#define SND_CURVED_TIME        uSound[5].w
#define SND_HIT_TIME           uSound[6].x
#define SND_NOTE_TIME          uSound[6].y
#define SND_PRESENCE           uSound[6].z
#define SND_RMS                uSound[6].w
#define SND_LOUDNESS           uSound[7].x
#define SND_CENTROID           uSound[7].y
#define SND_ROLLOFF            uSound[7].z
#define SND_FLATNESS           uSound[7].w
#define SND_DENSITY_SLOW       uSound[8].x
#define SND_DENSITY_FAST       uSound[8].y
#define SND_FLUX               uSound[8].z
#define SND_ENERGY_TREND       uSound[8].w
#define SND_PEAK_FREQ          uSound[9].x
#define SND_PEAK_MAG           uSound[9].y
#define SND_STEREO_WIDTH       uSound[9].z
#define SND_STEREO_PAN         uSound[9].w
#define SND_KICK_ENV           uSound[10].x
#define SND_SNARE_ENV          uSound[10].y
#define SND_HAT_ENV            uSound[10].z
#define SND_ONSET_ENV          uSound[10].w
#define SND_KICK_TOGGLE        uSound[11].x
#define SND_SNARE_TOGGLE       uSound[11].y
#define SND_KICK_RANDOM        uSound[11].z
#define SND_NOTE_RANDOM        uSound[11].w
#define SND_KICK               uSound[12].x
#define SND_SNARE              uSound[12].y
#define SND_HAT                uSound[12].z
#define SND_KICK2              uSound[12].w
#define SND_KICK4              uSound[13].x
#define SND_KICK8              uSound[13].y
#define SND_KICK16             uSound[13].z
#define SND_SNARE2             uSound[13].w
#define SND_SNARE4             uSound[14].x
#define SND_HARD_CUT           uSound[14].y
#define SND_ONSET              uSound[14].z
#define SND_SILENCE            uSound[14].w
#define SND_RETURNED           uSound[15].x
#define SND_SURGE              uSound[15].y
#define SND_NOTE_CHANGE        uSound[15].z
#define SND_LEGATO             uSound[15].w
#define SND_REATTACK           uSound[16].x
#define SND_PITCH              uSound[16].y
#define SND_PITCH_CLASS        uSound[16].z
#define SND_PITCH_HEIGHT       uSound[16].w
#define SND_PITCH_CONFIDENCE   uSound[17].x
#define SND_INTERVAL           uSound[17].y
#define SND_GLIDE              uSound[17].z
#define SND_VIBRATO            uSound[17].w
#define SND_EVENNESS           uSound[18].x
#define SND_RUN_DENSITY        uSound[18].y
#define SND_BPM                    uSound[18].z
#define SND_BEAT_PHASE             uSound[18].w
#define SND_BEAT_CONF              uSound[19].x
#define SND_BEAT                   uSound[19].y
#define SND_BEAT_COUNT             uSound[19].z
#define SND_DOWNBEAT               uSound[19].w
#define SND_BAR_PHASE              uSound[20].x
#define SND_BAR_COUNT              uSound[20].y
#define SND_PHRASE                 uSound[20].z
#define SND_PHRASE_INDEX           uSound[20].w
#define SND_PHRASE_PHASE           uSound[21].x
#define SND_FLUX_LOW               uSound[21].y
#define SND_FLUX_MID               uSound[21].z
#define SND_FLUX_HIGH              uSound[21].w
#define SND_HFC                    uSound[22].x
#define SND_KEY_HUE                uSound[22].y
#define SND_KEY_ROOT               uSound[22].z
#define SND_KEY_MAJOR              uSound[22].w
#define SND_KEY_CLARITY            uSound[23].x
#define SND_CHORD_HUE              uSound[23].y
#define SND_TENSION                uSound[23].z
#define SND_HARMONIC_CHANGE        uSound[23].w
#define SND_SCALE                  uSound[24].x
#define SND_SCALE_ROOT             uSound[24].y
#define SND_SCALE_BRIGHTNESS       uSound[24].z
#define SND_SCALE_TENSION          uSound[24].w
#define SND_SCALE_FIT              uSound[25].x
#define SND_NOVELTY                uSound[25].y
#define SND_SECTION_CHANGE         uSound[25].z
#define SND_SECTION_ID             uSound[25].w
#define SND_SECTION_STATE          uSound[26].x
#define SND_SECTION_BARS           uSound[26].y
#define SND_BUILD_UP               uSound[26].z
#define SND_DROP                   uSound[26].w
#define SND_FADE_GAIN              uSound[27].x
#define SND_LOUDNESS_M             uSound[27].y
#define SND_LOUDNESS_S             uSound[27].z
#define SND_BUSY                   uSound[27].w
#define SND_DRIVE                  uSound[28].x
#define SND_TRANSIENT              uSound[28].y
#define SND_TRANSIENT_ENV          uSound[28].z
#define SND_TRANSIENT_SHARPNESS    uSound[28].w
#define SND_HELD_HARD_CUT      uSoundEvents.x
#define SND_HELD_SURGE         uSoundEvents.y
#define SND_HELD_RETURNED      uSoundEvents.z
#define SND_HELD_NOTE_CHANGE   uSoundEvents.w
#define SND_ONSET_COUNT        uSoundCounts.x
#define SND_CUT_COUNT          uSoundCounts.y
float sndSpectrum(float x) { return textureLod(uSoundTex, vec2(clamp(x, 0.0, 1.0), 0.5 / 4.0), 0.0).r * uSoundDrive; }
float sndWave(float x) { return textureLod(uSoundTex, vec2(clamp(x, 0.0, 1.0), 1.5 / 4.0), 0.0).r; }
float sndWave01(float x) { return clamp(sndWave(x) * uSoundDrive * 0.5 + 0.5, 0.0, 1.0); }
float sndEq(float x) { return textureLod(uSoundTex, vec2(clamp(x, 0.0, 1.0), 2.5 / 4.0), 0.0).r * uSoundDrive; }
float sndChroma(float pc) { return textureLod(uSoundTex, vec2((mod(floor(pc + 0.5), 12.0) + 0.5) / 12.0, 3.5 / 4.0), 0.0).r; }
float sndLevel(float relative) { return clamp(relative * 0.5 * uSoundDrive, 0.0, 1.5); }
float sndShaped(float unit) { return clamp(unit * uSoundDrive, 0.0, 1.5); }
float sndPhase(float clock, float period) { return fract(clock / period); }
uniform float uTime;
uniform vec2 uResolution;
uniform vec4 uSceneView;
uniform vec4 uSceneRotation;
uniform vec4 uSceneViewMotion;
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
uniform vec2 uTwistCentre;
uniform float uTwistBend;
uniform float uTemperature;
uniform float uSolarize;
uniform float uSpawn;
uniform float uFractal;
uniform float uFrontLayer;
uniform float uBackLayer;
uniform float uFormula;
uniform float uShapeMix;
uniform vec4 uShapes[32];
uniform int uShapeCount;
uniform vec4 uShapeFold;
uniform float uShapeMelt;
uniform float uShadow;
uniform float uEscapeColor;
uniform float uLife;
uniform vec4 uBirths[6];
vec3 gGrowEye = vec3(0.0);
float gGrowNear = 3.0;
bool gGrowAround = false;
bool gGrowSet = false;
mat3 gGrowBasis = mat3(1.0);
void growSetup(vec3 eye, float near, bool around) {
    gGrowEye = eye;
    gGrowNear = near;
    gGrowAround = around;
    gGrowSet = true;
}
void growEye(vec3 eye) {
    gGrowEye = eye;
}
bool growIdle() {
    return uSpawn == 0.0 && uFractal == 0.0 && uFrontLayer == 0.0 && uBackLayer == 0.0;
}
void growFrame() {
    if (!gGrowSet) gGrowAround = true;
}
vec3 growCentre() {
    return gGrowAround ? vec3(0.0) : vec3(gGrowEye.xy, 0.0);
}
#define GROW_BIRTH_BALL 2.0
#define GROW_BIRTH_AHEAD 2.5
float gGrowBirthS = 1.0;
vec3 gGrowBirthR = vec3(0.0);
float gGrowBirthBall = 1.0;
vec3 gGrowBirthSide = vec3(0.0);
float gGrowBirthCave = 0.0;
bool growBorn(int b) {
    return uLife > 0.0 && uBirths[2 * b].w > 0.0;
}
void growBirthKeep(vec3 r, vec3 side, vec4 how, float ball, float s) {
    if (how.x > 0.5 && how.x < 1.5) {
        float h = ball * (1.0 - 2.0 * how.y);
        float t = dot(r, side);
        if (t > h) r -= 2.0 * (t - h) * side;
    }
    gGrowBirthS = s;
    gGrowBirthR = r;
    gGrowBirthBall = ball;
    gGrowBirthSide = side * ball;
    gGrowBirthCave = how.x > 1.5 ? 2.0 * ball * how.y : 0.0;
}
float growBirthScale(vec4 at, vec4 how) {
    return max(how.x < 0.5 ? at.w * (1.0 - how.y) : at.w, 1.0e-3);
}
vec3 growBirthIn(int b, vec3 p, vec3 eye, float near, bool around) {
    vec4 at = uBirths[2 * b];
    vec4 how = uBirths[2 * b + 1];
    float unit = 0.3 * near;
    vec3 o = at.xyz * unit;
    vec3 middle = around ? gGrowBasis * o : eye + gGrowBasis * (o + vec3(0.0, 0.0, GROW_BIRTH_AHEAD * unit));
    float s = growBirthScale(at, how);
    growBirthKeep((p - middle) / s, gGrowBasis * vec3(how.z, how.w, 0.0), how, GROW_BIRTH_BALL * unit, s);
    return (around ? vec3(0.0) : middle) + gGrowBirthR;
}
vec3 growBirthAt(int b, vec3 p) {
    growFrame();
    return growBirthIn(b, p, gGrowEye, gGrowNear, gGrowAround);
}
float growBirthDist(float d) {
    float e = max(d, length(gGrowBirthR) - gGrowBirthBall);
    if (gGrowBirthCave > 0.0) e = max(e, gGrowBirthCave - length(gGrowBirthR - gGrowBirthSide));
    return e * gGrowBirthS;
}
float growBirthMask() {
    float m = 1.0 - smoothstep(0.8 * gGrowBirthBall, gGrowBirthBall, length(gGrowBirthR));
    if (gGrowBirthCave > 0.0) m *= smoothstep(0.0, 0.2 * gGrowBirthBall, length(gGrowBirthR - gGrowBirthSide) - gGrowBirthCave);
    return m;
}
vec2 growBirth2(int b, vec2 uv, vec2 c, float reach) {
    vec4 at = uBirths[2 * b];
    vec4 how = uBirths[2 * b + 1];
    float unit = 0.3 * reach;
    float s = growBirthScale(at, how);
    growBirthKeep(vec3((uv - c - at.xy * unit) / s, 0.0), vec3(how.z, how.w, 0.0), how, GROW_BIRTH_BALL * unit, s);
    return c + gGrowBirthR.xy;
}
vec2 growBirths2(vec2 uv) {
    if (!(uLife > 0.0)) return uv;
    vec2 q = uv;
    for (int b = 0; b < 3; b++) {
        if (!growBorn(b)) continue;
        vec2 at = growBirth2(b, uv, vec2(0.0), 1.0);
        q = mix(q, at, growBirthMask());
    }
    return q;
}
vec3 growBirthsAt(vec3 p) {
    if (!(uLife > 0.0)) return p;
    for (int b = 0; b < 3; b++) {
        if (!growBorn(b)) continue;
        vec3 at = growBirthAt(b, p);
        if (growBirthMask() > 0.5) return at;
    }
    return p;
}
float growBirthSlack(float near, bool around) {
    if (!(uLife > 0.0)) return 0.0;
    return 0.3 * near * (around ? 3.2 : 6.0);
}
float growSlack(float extent, float span, float reach) {
    bool idle = growIdle();
    if (idle && !(uLife > 0.0)) return 0.0;
    growFrame();
    float born = growBirthSlack(gGrowNear, gGrowAround);
    if (idle) return born;
    float grown = (gGrowAround ? 0.3 * gGrowNear : span) * clamp(uSpawn, 0.0, 1.0) + reach * clamp(uFractal, 0.0, 1.0);
    return grown + 0.18 * max(abs(uFrontLayer), abs(uBackLayer)) * (abs(extent) + grown) + born;
}
vec3 growSpawnShift(vec3 axis, float span) {
    return gGrowAround ? vec3(0.3 * gGrowNear * uSpawn, 0.0, 0.0) : axis * (span * uSpawn);
}
vec3 growChildSpace(vec3 q, float scale, float cell) {
    vec3 r = q + 0.5 * cell;
    r -= cell * floor(r / cell + 0.5);
    return r * scale;
}
float growFractalReach(float reach) {
    return reach * uFractal;
}
float growFractalChild(float child, float parent, float reach) {
    return max(child, parent - reach);
}
float growClearEye(float d, vec3 p, float clear) {
    return max(d, clear - length(p - gGrowEye));
}
float growDepth(vec3 p) {
    return smoothstep(0.5 * gGrowNear, 2.0 * gGrowNear, length(p - gGrowEye));
}
float growOpen(vec3 p, float amp) {
    if (uFrontLayer == 0.0 && uBackLayer == 0.0) return 1.0;
    float layer = mix(uFrontLayer, uBackLayer, growDepth(p));
    layer *= layer < 0.0 ? 0.6 : 1.0;
    return 1.0 + amp * layer * (0.9 + 0.1 * sin(dot(p, vec3(2.3, 1.7, 2.9))));
}
vec3 growOpened(vec3 q, float k) {
    if (k == 1.0) return q;
    return gGrowAround ? q / k : vec3(q.xy / k, q.z);
}
float growSwellOf(float layer, vec3 p, float amp) {
    if (layer == 0.0) return 0.0;
    layer *= layer < 0.0 ? 0.6 : 1.0;
    return amp * layer * (0.7 + 0.3 * sin(dot(p, vec3(2.3, 1.7, 2.9))));
}
vec3 growBackdrop(vec3 d, float amp) {
    if (uBackLayer == 0.0) return d;
    return d + amp * uBackLayer * sin(d.yzx * 2.6 + vec3(0.0, 1.7, 3.1));
}
vec2 growBackdrop2(vec2 d, float amp) {
    if (uBackLayer == 0.0) return d;
    return d + amp * uBackLayer * sin(d.yx * 2.6 + vec2(0.0, 1.7));
}
uniform float uKnob[6];
#define TOUCH_MAX_POINTS 5
uniform vec4 uTouchAnchor;
uniform vec4 uTouchPoints[TOUCH_MAX_POINTS];
uniform int uTouchCount;
uniform int uTouchGesture;
uniform vec2 uTouchAxis;
uniform float uTouchSpin;
uniform float uSteps;
vec2 view() {
    vec2 uv = vUv * 2.0 - 1.0;
    uv.x *= uSceneView.x;
    if (uMirrorX > 0.5) uv.x = abs(uv.x);
#ifndef VIEW_BENDS_IN_3D
    if (uSceneView.z > 0.0) {
        float rad = length(uv);
        float ang = rad > 1e-5 ? atan(uv.y, uv.x) : 0.0;
        float seg = uSceneView.z;
        ang = abs(mod(ang, seg) - seg * 0.5);
        uv = vec2(cos(ang), sin(ang)) * rad;
    }
#endif
#ifndef VIEW_OWNS_SHAPE
    if (uSceneView.w > 0.0) {
        float mr = length(uv);
        float ma = mr > 1e-5 ? atan(uv.y, uv.x) : 0.0;
        vec2 polar = vec2(abs(ma) / 1.5707963 - 1.0, (mr - 0.7) * 1.6);
        uv = mix(uv, polar, uSceneView.w * smoothstep(0.0, 0.6, mr));
    }
#endif
    uv = mat2(uSceneRotation.xy, uSceneRotation.zw) * uv;
    uv += uSceneViewMotion.xy;
    float z = uZoom;
    uv /= max(z, 0.05);
#ifndef VIEW_OWNS_SHAPE
    uv += uTurbulence * 0.06 * vec2(sin(uv.y * 6.0 + uTime), cos(uv.x * 6.0 + uTime * 1.3));
#endif
#ifndef VIEW_BENDS_IN_3D
    if (abs(uTwist) > 0.001) {
        vec2 tc = uv - uTwistCentre;
        float tl = length(tc);
        if (uTwistBend != 0.0) tl = pow(max(tl, 1e-5), uSceneViewMotion.z);
        float tr = tl * uTwist * 2.0;
        uv = uTwistCentre + mat2(cos(tr), -sin(tr), sin(tr), cos(tr)) * tc;
    }
    if (uTile > 1.01) {
        uv = 1.0 - abs(mod(uv * uTile * 0.5 + 1.0, 4.0) - 2.0);
    }
#endif
#ifndef VIEW_OWNS_SHAPE
    if (uWarp > 0.001) {
        uv += uSceneViewMotion.w * vec2(sin(uv.y * 3.0 + uTime * 1.1), cos(uv.x * 3.0 + uTime * 0.9));
    }
#endif
#ifndef VIEW_BENDS_IN_3D
    if (uRipple > 0.001) {
        float r = length(uv);
        uv *= 1.0 + uRipple * 0.15 * sin(r * 14.0 - uTime * 3.0 + sndShaped(SND_LOW) * 4.0);
    }
#endif
    return uv;
}
const float uEnergyRel = 1.0;
const float uMotionBright = 0.0;
const float uHarmony = 0.5;
const float uKeyHue = 0.0;
const float uKeyStrength = 0.0;
const float uBarOsc = 0.5;
const vec2 uOrbit = vec2(0.0, 0.0);
const float uDrift = 0.0;
const float uBreath = 1.0;
uniform float uFlowPhase;
uniform float uFlowTime;
uniform vec3 uSoundTimeSped;
const vec2 uMoveDir = vec2(1.0, 0.0);
const float uSpawnSeed = 0.0;
const float uSpawnAge = 1000.0;
const float uFormPhase = 0.0;
float spawnGrow(float seconds) {
    return smoothstep(0.0, max(seconds, 1e-3), uSpawnAge);
}
float spawnFresh(float seconds) {
    return 1.0 - spawnGrow(seconds);
}
vec2 flowOffset(float rate) {
    return uMoveDir * (uFlowPhase * rate);
}
mat2 flowBasis() {
    return mat2(uMoveDir.x, -uMoveDir.y, uMoveDir.y, uMoveDir.x);
}
float motionHash(vec2 p) {
    vec3 q = fract(vec3(p.xyx) * 0.1031);
    q += dot(q, q.yzx + 33.33);
    return fract((q.x + q.y) * q.z);
}
float motionNoise(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    return mix(mix(motionHash(i), motionHash(i + vec2(1.0, 0.0)), f.x),
               mix(motionHash(i + vec2(0.0, 1.0)), motionHash(i + vec2(1.0, 1.0)), f.x), f.y);
}
float motionFbm(vec2 p) {
    return 0.62 * motionNoise(p) + 0.38 * motionNoise(p * 2.17 + 11.3);
}
vec2 curlVelocity(vec2 p, float scale) {
    vec2 q = p * scale + flowOffset(0.35);
    const float e = 0.09;
    float dx = motionFbm(q + vec2(e, 0.0)) - motionFbm(q - vec2(e, 0.0));
    float dy = motionFbm(q + vec2(0.0, e)) - motionFbm(q - vec2(0.0, e));
    return vec2(dy, -dx) / (2.0 * e);
}
vec2 fluidWarp(vec2 p, float scale, float amount) {
    return p + curlVelocity(p, scale) * amount * (0.7 + 0.5 * SND_INTENSITY);
}
float fluidMotes(vec2 p, float density, float size) {
    vec2 q = fluidWarp(p, 1.4, 0.22) * density + flowOffset(0.9) * density * 0.15;
    vec2 cell = floor(q);
    vec2 local = fract(q) - 0.5;
    float seed = motionHash(cell + floor(uSpawnSeed * 64.0));
    float phase = uFlowPhase * (0.4 + seed) + seed * 6.2831853;
    local += 0.3 * vec2(cos(phase), sin(phase * 1.13));
    float mote = (1.0 - smoothstep(size * 0.15, size, length(local)));
    float alive = step(0.62, seed);
    return mote * alive * (0.35 + 0.65 * seed) * (0.5 + 0.9 * SND_TREBLE_PRESENCE) * spawnGrow(0.9);
}
vec3 abcFlow(vec3 p) {
    return vec3(sin(p.z) + cos(p.y),
                sin(p.x) + cos(p.z),
                sin(p.y) + cos(p.x));
}
vec3 fluidWarp3(vec3 p, float scale, float amount) {
    vec3 drift = vec3(uMoveDir * (uFlowPhase * 0.30), uFlowPhase * 0.18);
    vec3 q = p + amount * abcFlow(p * scale + drift);
    return q + amount * 0.55 * abcFlow(q * scale * 2.07 + drift * 1.4 + 3.1);
}
float fluidWarp3Lipschitz(float scale, float amount) {
    return (1.0 + 2.0 * amount * scale) * (1.0 + 2.0 * 0.55 * amount * 2.07 * scale);
}
uniform vec3 uCamPos;
uniform mat3 uCamBasis;
uniform float uCamFocal;
uniform float uCamTravel;
uniform float uCamDolly;
#define CAM_SPIN_UNIT (6.2831853 / 1024.0)
#define CAM_AROUND_GAIN 8.0
vec3 camRayDir(vec2 uv) {
    return normalize(uCamBasis * vec3(uv, uCamFocal));
}
void camFly(vec2 uv, out vec3 ro, out vec3 rd) {
    ro = uCamPos;
    rd = camRayDir(uv);
    growSetup(ro, 3.0, false);
    gGrowBasis = uCamBasis;
}
void camAround(vec2 uv, float radius, float spin, out vec3 ro, out vec3 rd) {
    float a = uCamTravel * spin * CAM_AROUND_GAIN;
    mat3 turn = mat3(cos(a), 0.0, -sin(a), 0.0, 1.0, 0.0, sin(a), 0.0, cos(a));
    mat3 b = turn * uCamBasis;
    ro = -b[2] * radius * (1.0 - 0.35 * uCamDolly);
    rd = normalize(b * vec3(uv, uCamFocal));
    growSetup(ro, 1.5 * radius, true);
    gGrowBasis = b;
}
precision highp sampler2D;
uniform sampler2D uPalLut;
uniform float uPalLutMix;
uniform float uPalLutRow;
uniform vec3 uPalStops[8];
uniform float uPalStopCount;
vec3 palStops(float t) {
    int n = int(uPalStopCount + 0.5);
    float x = fract(t * uHueRange + uColorShift) * float(n);
    int i = min(int(x), n - 1);
    return mix(uPalStops[i], uPalStops[(i + 1) % n], x - float(i));
}
vec3 palProcedural(float t) {
    return uPalStopCount > 0.5 ? palStops(t)
        : 0.5 + 0.5 * cos(6.2831 * (uPalBase + uColorShift + t * uPalRange * uHueRange + vec3(0.0, 0.33, 0.67)));
}
vec3 pal(float t) {
    if (uPalLutMix <= 0.001) return palProcedural(t);
    float u = fract(t * uHueRange + uColorShift);
    vec3 mapped = texture(uPalLut, vec2(u, uPalLutRow)).rgb;
    if (uPalLutMix >= 1.0) return mapped;
    return mix(palProcedural(t), mapped, clamp(uPalLutMix, 0.0, 1.0));
}
uniform vec4 uSceneGrade;
vec3 grade(vec3 col) {
    if (uPosterize > 0.001) {
        col = floor(col * uSceneGrade.x + 0.5) / uSceneGrade.x;
    }
    float g = dot(col, vec3(0.299, 0.587, 0.114));
    if (uDuotone > 0.5) col = pal(g);
    col = mix(vec3(g), col, uSat);
    col = (col - 0.5) * uContrast + 0.5;
    col = pow(max(col, 0.0), vec3(uSceneGrade.y));
    col.r += uSceneGrade.z;
    col.b -= uSceneGrade.z;
    if (uSolarize > 0.5) col = abs(1.0 - 2.0 * col);
    col *= uSceneGrade.w;
    return mix(col, max(vec3(1.0) - col, 0.0), uInvert);
}
float neonForm() { return clamp(uMorph, 0.0, 1.0); }
float neonFlow() { return clamp(uWarp, 0.0, 1.0); }
float neonChaos() { return clamp(uTurbulence / 1.5, 0.0, 1.0); }
float neonGlow() { return 0.5 + 0.5 * clamp(uIntensity, 0.0, 2.0); }
float neonKnob(int i) { return clamp(uKnob[i], 0.0, 1.0) - 0.5; }
float neonKeyTurn() { return 0.35 * uKeyHue * clamp(uKeyStrength, 0.0, 1.0); }
vec3 neonPal(vec3 own, float t) {
    float pull = mix(0.3, 0.85, clamp(uPalLutMix, 0.0, 1.0));
    return mix(own, pal(t), pull);
}
vec3 neonAces(vec3 x) {
    return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), 0.0, 1.0);
}
vec3 neonFinish(vec3 col, float exposure) {
    col = max(mix(vec3(dot(col, vec3(0.299, 0.587, 0.114))), col, 1.2), 0.0);
    return grade(neonAces(col * exposure));
}
float neonKick() { return sndShaped(clamp(SND_KICK_ENV, 0.0, 1.0)); }
float neonSurge() { return clamp(SND_HELD_SURGE, 0.0, 1.0); }
float neonBuild() { return clamp(SND_BUILD_UP, 0.0, 1.0); }
float neonWeight() { return sndShaped(0.5 * (SND_BASS_ATT + SND_SUB_ATT)); }
float neonSparkle() { return sndShaped(clamp(SND_HAT_ENV, 0.0, 1.0)); }
float neonQuiet() { return 1.0 - clamp(SND_PRESENCE, 0.0, 1.0); }
#define NC_TAU 6.2831853
#define NC_RATE(k) (NC_TAU * float(k) / 7100.0)
#define NC_STEPS 56
#define NC_ROUNDS 5
#define NC_INKS 24
#define NC_TWIN_AT vec3(3.4, 0.0, 1.2)
#define NC_STRIDE 1.1
#define NC_LAND (8.0 * NC_STRIDE)
vec3 gInk[NC_INKS];
float gBand[NC_ROUNDS];
vec2 gLean[NC_ROUNDS];
float gHigh[NC_ROUNDS];
vec4 gHabit;
float gRounds;
float gThick;
float gOut;
float gWring;
float gMelt;
float gMeltAt;
float gStand;
float gRing;
float gLoose;
int gTwins;
float gTwin;
float gWalk;
float gCurl;
float gMirror;
float gStir;
vec2 gWave;
float gTide;
float gSunR;
float gInside;
float gWild;
float gFire;
vec3 gSunDir;
vec3 gSunX;
vec3 gSunY;
float gRidge;
float gLvl;
float gUp;
float gId;
mat2 turn(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }
vec3 ink(float t) {
    t = fract(t) * float(NC_INKS);
    int i = int(t);
    return mix(gInk[i % NC_INKS], gInk[(i + 1) % NC_INKS], t - float(i));
}
vec4 habit(float k) {
    k = mod(k, 5.0);
    if (k < 0.5) return vec4(0.0, 0.42, 0.10, 2.2);
    if (k < 1.5) return vec4(1.0, 0.00, 0.52, 0.5);
    if (k < 2.5) return vec4(0.0, 1.05, 0.06, 1.5);
    if (k < 3.5) return vec4(1.0, 0.78, 0.62, 1.9);
    return vec4(0.3, 0.20, 0.34, 3.4);
}
float crystal(vec3 p) {
    float k = p.y < 0.0 ? 1.5 : 1.0;
    p.y = abs(p.y) * k;
    p.xz += gMelt * 0.34 * sin(vec2(0.95, 0.80) * p.y + vec2(gMeltAt, 1.6 - gMeltAt)) * smoothstep(0.0, 2.0, p.y);
    p.xz *= turn(gWring * p.y);
    float d = 1e3;
    float s = 1.0;
    for (int i = 0; i < NC_ROUNDS; i++) {
        float on = min(gRounds - float(i), 1.0);
        if (on <= 0.0) break;
        float H = gHigh[i] * on;
        float R = gThick * (i == 0 ? 1.0 : 0.92) * (0.4 + 0.6 * on);
        vec2 a = abs(p.xz);
        float a1 = 0.866 * a.x + 0.5 * a.y;
        float r = mix(max(a1, a.y), max(a.x, a.y), gHabit.x);
        float side = r - R * (0.62 + 0.38 * clamp(p.y / (0.7 * H), 0.0, 1.0));
        float peak = (r * gHabit.w + p.y - H) / sqrt(1.0 + gHabit.w * gHabit.w);
        float e = max(max(side, peak), -p.y - 0.25) / s;
        if (e < d) {
            d = e;
            gRidge = min(abs(side - peak), mix(min(abs(a1 - a.y), a.y), abs(a.x - a.y), gHabit.x)) / s;
            gLvl = float(i);
            gUp = p.y / H;
        }
        p.xz += vec2(0.10, -0.06) * R;
        if (i == 1) p.xz = 0.7071 * vec2(p.x + p.z, p.z - p.x);
        p.xz = abs(p.xz);
        if (p.x < p.z) p.xz = p.zx;
        p.x -= R * gOut;
        p.y -= H * gHabit.z;
        p.xy = vec2(p.x * gLean[i].x - p.y * gLean[i].y, p.x * gLean[i].y + p.y * gLean[i].x);
        const float z = 1.85;
        p *= z;
        s *= z;
    }
    return d * mix(0.86, 0.55, min(abs(gWring) * 0.9 + 0.5 * gMelt, 1.0)) / k;
}
float map(vec3 p) {
    float d = 1e3;
    p.y -= gStand;
    for (int i = 0; i < gTwins; i++) {
        float s = i == 0 ? 1.0 : gTwin;
        vec3 was = vec3(gRidge, gLvl, gUp);
        float e = crystal((p - (i == 0 ? vec3(0.0) : NC_TWIN_AT)) / s) * s;
        if (e < d) { d = e; gRidge *= s; }
        else { gRidge = was.x; gLvl = was.y; gUp = was.z; }
    }
    if (gLoose > 0.0) {
        float w = NC_TAU / 7.0;
        float a = atan(p.x, p.z) + 0.35 * gMeltAt;
        float id = floor(a / w);
        a = (fract(a / w) - 0.5) * w;
        id = mod(id, 7.0);
        float h = fract(id * 0.618 + 0.2);
        float l = length(p.xz);
        vec3 q = vec3(l * sin(a), p.y, l * cos(a));
        q -= vec3(0.0, 3.6 * h - 1.0 + 0.3 * sin(gMeltAt + 2.0 * id), gRing * (0.85 + 0.35 * fract(id * 0.382)));
        q.xy *= turn(0.5 * sin(id * 2.0 + 0.5 * gMeltAt));
        q.y *= 0.42;
        q = abs(q);
        float e = (q.x + q.y + q.z - gLoose * (0.6 + 0.7 * h)) * 0.55;
        if (e < d) {
            d = e;
            gLvl = -1.0; gId = id; gUp = 0.5;
            gRidge = min(min(q.x, q.y), q.z);
        }
    }
    return d;
}
vec2 streets(vec2 p, float px) {
    p.y += gWalk;
    p = abs(mod(p, NC_LAND) - 0.5 * NC_LAND);
    float s = 1.0;
    vec2 o = vec2(0.0);
    for (int i = 0; i < 4; i++) {
        p = abs(p);
        if (p.x < p.y) p = p.yx;
        p -= vec2(1.42, 0.55);
        p *= turn(0.7854);
        p *= 1.44;
        s *= 1.44;
        float l = min(abs(p.x), abs(p.y)) / s;
        float w = max(0.045 / float(i + 2), px);
        float on = 0.045 / float(i + 2) / w * (1.0 - smoothstep(0.0, w * 1.6, l));
        if (on > o.x) o = vec2(on, float(i));
    }
    return o;
}
vec2 cdiv(vec2 a, vec2 b) { return vec2(dot(a, b), a.y * b.x - a.x * b.y) / max(dot(b, b), 1e-6); }
vec3 sun(vec2 z, float px, float beat) {
    float r = length(z);
    float way = atan(z.y, z.x) / NC_TAU;
    z /= max(1.25 - 0.55 * r, 0.3);
    vec2 a = vec2(1.0 + 0.55 * gWild + 0.25 * sin(uTime * NC_RATE(190)), 0.55 * sin(uTime * NC_RATE(130)) + 0.35 * gWild);
    float near_ = 0.0;
    float trap = 1e3;
    for (int i = 0; i < 9; i++) {
        vec2 z2 = vec2(z.x * z.x - z.y * z.y, 2.0 * z.x * z.y);
        vec2 z4 = vec2(z2.x * z2.x - z2.y * z2.y, 2.0 * z2.x * z2.y);
        vec2 z5 = vec2(z4.x * z.x - z4.y * z.y, z4.x * z.y + z4.y * z.x);
        vec2 st = cdiv(z5 - vec2(1.0, 0.0), 5.0 * z4);
        st = vec2(st.x * a.x - st.y * a.y, st.x * a.y + st.y * a.x);
        z -= st;
        near_ += exp(-6.0 * length(st));
        trap = min(trap, abs(length(z) - 0.62));
    }
    float root = atan(z.y, z.x) / NC_TAU;
    float lv = abs(fract(2.2 * near_ + 1.6 * log2(r + 0.02) + 5.0 * way - 0.5 * gTide) - 0.5) * 2.0;
    vec3 c = mix(ink(0.013 * near_ + 0.25 * root + 0.02), vec3(1.0, 0.55, 0.18), 0.30);
    c *= (0.36 + 0.74 * smoothstep(0.6, 9.0, near_)) * (0.34 + 0.66 * smoothstep(0.0, 0.8, lv));
    c += ink(0.25 * root + 0.85) * 0.5 * smoothstep(0.86, 0.99, lv) * smoothstep(0.03, 0.0, px);
    c *= 0.35 + 0.85 * c;
    return c + vec3(1.0, 0.85, 0.55) * exp(-18.0 * trap) * (0.35 + 0.5 * beat);
}
vec3 tide(vec2 q) {
    q.x = mix(q.x, sqrt(q.x * q.x + 0.01), gMirror);
    float r = length(q);
    float on_ = (r - gWave.x) * 3.6;
    q *= 1.0 + gWave.y * on_ * exp(-on_ * on_) / max(r, 0.15);
    vec2 w = q * 1.5;
    for (int i = 0; i < 4; i++) {
        w += gStir * sin(w.yx * 1.45 + vec2(0.0, 2.1) * float(i) + vec2(1.0, -1.0) * gTide * (0.6 + 0.3 * float(i)));
    }
    float v = 0.32 * (w.x + 0.8 * w.y) + 0.55 * log2(r + 0.25) - 0.35 * gTide;
    float s = 3.0 * v;
    float edge = abs(fract(s) - 0.5) * 2.0;
    vec3 b = ink(0.075 * (floor(s) + 1.0) + 0.42 + 0.05 * gTide);
    vec3 c = mix(ink(0.075 * floor(s) + 0.42 + 0.05 * gTide), b, smoothstep(0.55, 1.0, fract(s)));
    c *= 0.10 + 0.55 * smoothstep(0.0, 0.85, 1.0 - edge) * (0.55 + 0.45 * sin(9.0 * v));
    return c + b * 0.75 * smoothstep(0.86, 0.99, edge);
}
vec3 sky(vec3 d, vec3 flow, float px, float beat) {
    float f = max(dot(d, gSunDir), 0.05);
    vec2 z = vec2(dot(d, gSunX), dot(d, gSunY)) / (f * gSunR);
    float r = max(length(z), 1e-3);
    float at = abs(atan(z.x, z.y)) / 3.14159265 * 31.0;
    float wv = mix(sndWave((floor(at) + 0.5) / 32.0), sndWave((min(floor(at) + 1.0, 31.0) + 0.5) / 32.0), smoothstep(0.0, 1.0, fract(at)));
    z *= 1.0 - 0.09 * wv * smoothstep(0.0, 2.0, at);
    z *= pow(r, -2.0 * gInside);
    float e = px / gSunR * (1.0 + gInside / r);
    r = length(z);
    for (int i = 0; i < 3; i++) {
        if (r > 0.33) break;
        z *= turn(2.2) / 0.33;
        r /= 0.33;
        e /= 0.33;
    }
    float in_ = 1.0 - smoothstep(1.0 - 1.5 * e, 1.0 + 1.5 * e, r);
    vec3 c = flow;
    if (in_ > 0.0) c = mix(c, sun(z, e, beat), in_);
    return c + vec3(1.0, 0.7, 0.4) * (0.9 * exp(-abs(r - 1.02) * 50.0) + 0.16 * exp(-2.5 * max(r - 1.0, 0.0)));
}
void main() {
    vec2 uv = growBirths2(view());
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    float quiet = neonQuiet();
    float kick = min(neonKick(), 1.0) * (1.0 - quiet);
    float snare = sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)) * (1.0 - quiet);
    float hat = max(neonSparkle(), 0.7 * clamp(sndLevel(SND_TREBLE_ATT), 0.0, 1.0) - 0.2);
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2);
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2);
    float state = floor(SND_SECTION_STATE + 0.5);
    float phase = clamp(SND_BAR_PHASE, 0.0, 1.0);
    float bars = SND_SECTION_BARS + phase;
    float sec = floor(SND_SECTION_ID + 0.5);
    float into = smoothstep(0.0, 0.29, phase);
    float climb = SND_SECTION_BARS + into;
    float held = state == 2.0 ? 1.0 : (state == 3.0 && SND_SECTION_BARS < 0.5 ? 1.0 - smoothstep(0.0, 0.16, phase) : 0.0);
    if (state != 2.0) climb = 5.0;
    float c0 = held * clamp(climb, 0.0, 1.0);
    float c1 = held * clamp(climb - 1.0, 0.0, 1.0);
    float c2 = held * clamp(climb - 2.0, 0.0, 1.0);
    float c3 = held * clamp(climb - 3.0, 0.0, 1.0);
    float c4 = held * clamp(climb - 4.0, 0.0, 1.0);
    float more = held * max(climb - 5.0, 0.0);
    float drop = state == 3.0 ? 1.0 - smoothstep(12.0, 18.0, bars) : 0.0;
    float open_ = drop * smoothstep(0.02, 0.30, bars);
    drop = max(drop * (1.0 - exp(-5.0 * bars) * cos(7.0 * bars)), 0.5 * neonSurge());
    float stomp = 2.0 * k0;
    float tone = 0.9 * (k3 - 0.5) + neonKeyTurn() + 0.08 * (c1 + c3) + 0.10 * more + 0.13 * sec;
    for (int i = 0; i < NC_INKS; i++) {
        float t = float(i) / float(NC_INKS) + tone;
        vec3 c = 0.5 + 0.5 * cos(NC_TAU * (vec3(0.0, 0.33, 0.62) + t));
        gInk[i] = neonPal(mix(c, c * c * 1.4, 0.6), t);
    }
    float ease = smoothstep(0.0, 0.85, clamp(SND_BEAT_PHASE, 0.0, 1.0));
    gWalk = NC_STRIDE * (mod(SND_BEAT_COUNT, 64.0) + ease);
    float step_ = sin(ease * 3.14159265);
    float leap = state == 3.0 && phase < 0.25 ? 16.0 * phase * (1.0 - 4.0 * phase) : 0.0;
    leap *= 0.6 * stomp * smoothstep(0.0, 0.2, drop);
    float alt = mix(mix(0.0, 1.7, min(2.0 * k5, 1.0)), 3.8, max(2.0 * k5 - 1.0, 0.0));
    gStand = alt * (1.0 - c0) + 0.10 * sin(uTime * NC_RATE(700)) + (0.12 * step_ - 0.42 * kick) * stomp * (1.0 - 0.7 * c0) + leap + 0.5 * drop;
    float g = sec + 0.5 * (state == 2.0 || state == 3.0 ? 0.0 : climb == 5.0 ? SND_SECTION_BARS + into : 0.0) + 3.4 * neonForm() + 0.35 * sin(uTime * NC_RATE(210));
    g = max(g, 0.0);
    gHabit = mix(habit(floor(g)), habit(floor(g) + 1.0), smoothstep(0.0, 1.0, fract(g)));
    gHabit = mix(gHabit, vec4(0.9, 0.10, 0.30, 0.9), 0.85 * c0 * (1.0 - c2));
    gHabit = mix(gHabit, vec4(0.0, 0.16, 0.40, 3.2), max(0.8 * c2, c4));
    gHabit = mix(gHabit, vec4(0.0, 1.12 + 0.22 * sin(uTime * NC_RATE(500)), 0.10, 2.6), 0.92 * min(drop, 1.1));
    gMeltAt = uTime * NC_RATE(620);
    float grow = mix(mix(0.42, 1.0, min(2.0 * k4, 1.0)), 1.45, max(2.0 * k4 - 1.0, 0.0)) * (1.0 + 0.10 * c0 + 0.22 * c2 + 0.22 * c4 - 0.10 * drop);
    gThick = 0.86 * (0.75 + 0.5 * k4) * (1.0 - 0.18 * c2 - 0.22 * c4);
    for (int i = 0; i < NC_ROUNDS; i++) {
        float x = min(sndSpectrum(0.08 + 0.18 * float(i)), 1.0);
        gBand[i] = x * (1.0 - 0.5 * quiet);
        gHigh[i] = grow * (i == 0 ? 3.7 : 2.7) * (0.80 + (0.02 + 0.30 * stomp) * gBand[i]) * (i == 1 ? 1.0 + 0.45 * drop : 1.0);
        float l = gHabit.y + 0.9 * neonChaos() * sin(2.1 * float(i) + 1.0) + 0.05 * sin(gMeltAt + float(i));
        gLean[i] = vec2(cos(l), sin(l));
    }
    gRounds = 1.0 + 4.0 * k1 + 1.0 * clamp(uFractal, 0.0, 1.0);
    gRounds = clamp(gRounds, 1.0, min(1.6 + max(uSteps, 20.0) / 26.0, float(NC_ROUNDS)));
    gOut = 1.0 + 0.55 * drop + 0.35 * clamp(uFractal, 0.0, 1.0) - 0.30 * c4;
    gWring = 0.85 * c1 * (1.0 - 0.45 * c3) + 1.3 * max(k2 - 0.5, 0.0) * sin(gMeltAt * 0.7) + 0.10 * neonFlow();
    gMelt = clamp(2.8 * k2 * k2 - 0.45 + 0.5 * neonFlow(), 0.0, 2.0) * (0.8 + 0.4 * mids);
    gLoose = (0.30 + 0.12 * drop + 0.10 * bass) * (1.0 - 0.8 * c0 * (1.0 - c2)) * (1.0 + (uFrontLayer > 0.0 ? 1.1 : 1.0) * uFrontLayer);
    gRing = 3.3 + 1.0 * drop - 0.9 * c4 + 0.5 * uFrontLayer;
    gTwins = uSpawn > 0.0 ? 2 : 1;
    gTwin = 0.15 + 0.45 * clamp(uSpawn, 0.0, 1.0);
    gCurl = mix(mix(0.012, 0.14, neonFlow()), 0.14, c3);
    gFire = k3;
    gTide = uTime * 710.0 / 7100.0 + uSoundTimeSped.x * 852.0 / 7100.0 + 1.6 * neonForm();
    gStir = 0.40 + 0.16 * bass + 0.50 * k2 + 0.25 * neonFlow() + 0.16 * kick;
    gWave = vec2(1.7 * (1.0 - kick), 0.40 * k0 * smoothstep(0.02, 0.4, kick));
    gMirror = clamp(0.5 - 0.5 * cos(3.14159265 * sec) + c1 + 0.35 * neonForm(), 0.0, 1.0);
    float yaw = 0.30 + uTime * NC_RATE(213) + 0.25 * clamp(uCamPos.x, -1.5, 1.5) + 0.6 * drop;
    float crane = 0.5 + 0.5 * sin(uTime * NC_RATE(560) + 0.6);
    float tall = 3.7 * grow;
    float narrow = clamp(uSceneView.x, 0.4, 1.0);
    float dist = (2.5 + 0.78 * tall) * (1.0 - 0.22 * uCamDolly) * clamp(uCamFocal / 1.5, 0.6, 1.4) * mix(1.22, 1.0, smoothstep(0.45, 1.0, narrow));
    dist *= (1.0 + 0.15 * sin(uTime * NC_RATE(410) + 2.0)) * (1.10 - 0.18 * c1 + 0.04 * c3 - 0.20 * c4 - 0.10 * drop + 0.55 * drop * (1.0 - smoothstep(0.45, 1.0, narrow)));
    float mid = alt * (1.0 - c0) + 0.5 * drop + mix(0.22, 0.52, c0) * tall;
    vec3 ta = vec3(0.0, mid, 0.0);
    vec3 ro = ta + dist * vec3(sin(yaw), 0.0, cos(yaw));
    ro.y = max(mid + (crane - 0.55) * 0.95 * dist * (1.0 - 0.6 * c3) + 0.3 * clamp(uCamPos.y, -1.5, 1.5), 0.35);
    vec3 fw = normalize(ta - ro);
    vec3 rt = normalize(cross(vec3(0.0, 1.0, 0.0), fw));
    vec3 up = cross(fw, rt);
    vec3 rd = normalize(mat3(rt, up, fw) * (uCamBasis * vec3(uv, uCamFocal)));
    float hold = max(min(c0 + 0.4 * c1, 1.0), open_);
    float cross_ = uTime * NC_RATE(760);
    vec2 at = vec2((0.30 + 0.34 * narrow) * sin(cross_ + 2.2), 0.32 + 0.18 * cos(cross_ + 2.2)) * (1.0 - hold);
    at += vec2(0.05 * sin(gMeltAt), 0.05 * cos(0.8 * gMeltAt)) * hold;
    gSunDir = normalize(fw + at.x * rt + at.y * up);
    gSunX = normalize(cross(up, gSunDir));
    gSunY = cross(gSunDir, gSunX);
    gSunR = 0.34 * (1.0 + 0.30 * sin(uTime * NC_RATE(530))) + 0.16 * c0 + 0.22 * c1 + 0.34 * c2 + 0.50 * c3 + 0.70 * c4 + 0.30 * more / (1.0 + 0.2 * more);
    gSunR = mix(gSunR, 0.50 + 0.10 * sin(1.5708 * bars), open_) * (1.0 + 0.10 * bass + 0.05 * kick) * (1.0 + 0.55 * uBackLayer);
    gInside = open_;
    gWild = clamp(0.5 * drop + 0.5 * neonChaos() + 0.2 * kick + 0.25 * c1 + 0.35 * c3 + 0.1 * more, 0.0, 1.3);
    float eaten = max(smoothstep(0.0, 1.0, 0.5 * (c2 + c3)), 0.0);
    float px = 2.0 / (uResolution.y * max(uCamFocal, 0.2));
    float tG = 1e5;
    float gb = dot(ro + vec3(0.0, 1.0 / gCurl, 0.0), rd);
    float gd = gb * gb - (dot(ro, ro) + 2.0 * ro.y / gCurl);
    if (gd > 0.0 && gb < 0.0) tG = -gb - sqrt(gd);
    float reach = max(1.45 * gHigh[0] + 0.4 * gOut, 1.25 * gRing + 2.0 * gLoose) * (1.0 + 0.10 * gMelt) + (uSpawn > 0.0 ? 1.8 : 0.0);
    vec3 oc = ro - vec3(0.0, gStand + 0.1 * gHigh[0], 0.0);
    float b = dot(oc, rd);
    float h = b * b - dot(oc, oc) + reach * reach;
    float t = h > 0.0 ? max(-b - sqrt(h), 0.6) : 1e4;
    float end = h > 0.0 ? min(-b + sqrt(h), tG) : 0.0;
    int most = t < end ? int(clamp(uSteps, 24.0, float(NC_STEPS))) : 0;
    bool hit = false;
    for (int i = 0; i < NC_STEPS; i++) {
        if (i >= most || t > end) break;
        float d = map(ro + rd * t);
        if (d < px * t + 0.0005) { hit = true; break; }
        t += d;
    }
    vec3 dir = rd;
    vec3 n = vec3(0.0, 1.0, 0.0);
    vec2 bend = vec2(0.0);
    if (hit) {
        vec3 p = ro + rd * t;
        n = vec3(0.0);
        for (int i = min(int(uLife), 0); i < 4; i++) {
            vec3 o = 0.5773 * (2.0 * vec3(float(((i + 3) >> 1) & 1), float((i >> 1) & 1), float(i & 1)) - 1.0);
            n += o * map(p + o * (0.8 * px * t + 0.0008));
        }
        n = normalize(n);
        dir = normalize(rd - 0.55 * n);
        bend = 0.40 * vec2(dot(n, rt), dot(n, up));
    } else if (tG < 1e4) dir = normalize(vec3(rd.x, rd.y * (2.0 * eaten - 1.0), rd.z));
    vec3 flow = tide(uv + bend);
    vec3 seen = sky(dir, flow, px * (hit ? 3.0 : 1.0), bass);
    vec3 col = seen;
    if (hit) {
        float y = ro.y + rd.y * t - gStand;
        float ndv = max(-dot(n, rd), 0.0);
        float fr = pow(1.0 - ndv, 3.0);
        float key = max(dot(n, normalize(vec3(0.0, 0.7, 0.0) - 0.6 * fw + 0.6 * rt)), 0.0);
        bool loose = gLvl < 0.0;
        float lv = max(gLvl, 0.0);
        float band = gBand[int(lv)];
        vec3 neon_ = ink(0.55 + 0.11 * lv + 0.10 * y + (loose ? gId / 7.0 : 0.0) - 0.1 * gTide);
        vec3 other = ink(0.05 + 0.11 * lv + 0.10 * y);
        float fire = 0.18 + 0.95 * gFire;
        col = seen * fire * (0.45 + 0.75 * ndv) + neon_ * (0.05 + 0.34 * key) + other * fr * 0.55;
        float wide = px * t;
        float c = abs(fract((y * 1.6 + 1.2 * gRidge) * exp2(floor(0.5 * lv)) * mix(0.8, 2.6, k1) - gTide) - 0.5);
        float cut = smoothstep(0.10, 0.02, c) * smoothstep(0.05, 0.01, wide);
        col = mix(col, col * 0.45, smoothstep(0.32, 0.10, c) * 0.6 * k1);
        col += neon_ * cut * (0.15 + 0.9 * mids) * smoothstep(0.0, 0.6, k1);
        float w = (0.030 + 0.020 * kick) / (1.0 + 0.5 * lv);
        float line_ = smoothstep(w + 1.3 * wide, 0.35 * w, gRidge);
        col += mix(neon_, vec3(1.0, 0.95, 0.9), 0.35) * line_ * (0.75 + 0.9 * band);
        col += neon_ * 0.22 * exp(-gRidge * 9.0) * (0.6 + band);
        col += other * 1.4 * exp(-5.0 * abs(y + 1.5 - 6.5 * (1.0 - snare))) * smoothstep(0.05, 0.3, snare);
        col += (0.4 + other) * smoothstep(0.80, 1.0, gUp) * (0.15 + 1.1 * hat);
        if (loose) { float note = sndChroma(mod(gId * 5.0, 12.0)); col += neon_ * (0.10 + 1.1 * note * note); }
        col *= mix(1.0, neonGlow(), 0.7);
    } else if (tG < 1e4) {
        vec2 q = ro.xz + rd.xz * tG;
        vec2 s = streets(q, px * tG / max(sqrt(gd) * gCurl, 0.05));
        float r = length(q);
        float wave = exp(-2.2 * abs(r - 1.0 - 9.0 * (1.0 - kick))) * smoothstep(0.03, 0.35, kick) * min(stomp, 1.6);
        vec3 lamp = ink(0.21 * s.y + 0.5);
        vec3 land = flow * 0.75 + seen * 0.28;
        land *= 1.0 - 0.6 * exp(-0.5 * r * r / (1.0 + gStand));
        land += lamp * (s.x * (0.45 + 0.8 * gBand[int(s.y)] + 1.6 * wave) + 0.35 * wave) * neonGlow();
        land = mix(land, flow * 0.8, 1.0 - exp(-0.02 * tG));
        col = mix(land, seen, eaten);
    }
    fragColor = vec4(neonFinish(col, 1.2), 1.0);
}`;

// Beat Realms 3D's own "terra volcano" style, as it runs on the phone.
export const uniforms = {"uSoundDrive":1,"uTime":37,"uResolution":[0,0],"uSceneView":[0,0,0,0],"uSceneRotation":[0,0,0,0],"uSceneViewMotion":[0,0,0,0],"uZoom":1,"uColorShift":0,"uHueRange":1,"uSat":1,"uInvert":0,"uIntensity":1,"uMirrorX":0,"uTurbulence":0,"uPalBase":0,"uPalRange":1,"uContrast":1,"uDuotone":0,"uWarp":0,"uRipple":0,"uMorph":0,"uPosterize":0,"uTile":1,"uTwist":0,"uTwistCentre":[0,0],"uTwistBend":0,"uSolarize":0,"uSpawn":0,"uFractal":0,"uFrontLayer":0,"uBackLayer":0,"uLife":0,"uBirths":[0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0],"uKnob":[0.5,0.5,0.5,0.5,0.5,0.5],"uSteps":96,"uCamPos":[0,0,37],"uCamBasis":[1,0,0,0,1,0,0,0,1],"uCamFocal":1.6,"uCamDolly":0,"uPalLutMix":0,"uPalLutRow":0.5,"uPalStops":[0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0],"uPalStopCount":0,"uSceneGrade":[0,0,0,0]};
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
#define TERRA_TAU 6.2831853
#define TERRA_PERIOD 512.0
#define TERRA_FREQ 0.25
#define TERRA_CELLS 128.0
#define TERRA_MAX_OCT 5
const mat2 TERRA_OCT = mat2(2.0, -1.0, 1.0, 2.0);
#define TERRA_GROW(p, F) terraGrow(p)
#define TERRA_FORMULA 0.0
struct TerraIn {
    float relief;
    float grain;
    float detail;
    float warp;
    float twist;
    float width;
    float level;
    float reach;
    float glow;
    float emit;
    float tone;
    float formula;
};
float terraKnobN(int i) {
    return clamp(uKnob[i], 0.0, 1.0);
}
TerraIn terraIn() {
    TerraIn n;
    n.relief = terraKnobN(4);
    n.grain = terraKnobN(1);
    n.detail = clamp(uMorph, 0.0, 1.0);
    n.warp = clamp((0.9 * max(uWarp + 0.5 * (terraKnobN(2) - 0.5), 0.0) + 0.6 * uTurbulence + 0.4 * abs(uTwist)) / 2.425, 0.0, 1.0);
    n.twist = clamp(uTwist, -1.0, 1.0);
    n.width = terraKnobN(1);
    n.level = terraKnobN(2);
    n.reach = terraKnobN(5);
    n.glow = terraKnobN(4);
    n.emit = terraKnobN(0);
    n.tone = terraKnobN(3);
    n.formula = TERRA_FORMULA;
    return n;
}
float terraAt(float n, float rest, float span) {
    return rest * (1.0 + span * (2.0 * n - 1.0));
}
float terraShift(float n, float span) {
    return span * (n - 0.5);
}
TerraIn gTerraIn;
float gTerraRelief = 1.0;
float gTerraSteep = 1.0;
float gTerraGrain = 0.0;
float gTerraWarp = 0.0;
float gTerraTwist = 0.0;
float gTerraWidth = 1.0;
float gTerraReach = 1.0;
float gTerraGlow = 1.0;
float gTerraEmit = 1.0;
float gTerraTone = 0.0;
float terraHash3(vec3 p) {
    vec3 q = fract(p * vec3(0.1193, 0.1307, 0.1427));
    q += dot(q, q.zxy + 23.17);
    return fract((q.x + q.z) * q.y);
}
struct TerraSong {
    float bars;
    float beats;
    float evolve;
    float build;
    float drop;
    float calm;
    float sectionSeed;
};
TerraSong gSong;
float terraRand(float n, float salt) {
    return terraHash3(vec3(mod(n, 289.0), salt, 17.0 + uSpawnSeed * 61.0));
}
void terraSongSetup() {
    gSong.bars = SND_BAR_COUNT + SND_BAR_PHASE;
    gSong.beats = SND_BEAT_COUNT + SND_BEAT_PHASE;
    gSong.evolve = 0.5 - 0.5 * cos(TERRA_TAU * gSong.bars / 64.0);
    gSong.build = clamp(SND_BUILD_UP, 0.0, 1.0);
    float state = floor(SND_SECTION_STATE + 0.5);
    float in1 = smoothstep(0.0, 1.0, SND_SECTION_BARS + SND_BAR_PHASE);
    gSong.drop = state == 3.0 ? in1 : 0.0;
    gSong.calm = (state == 0.0 || state >= 4.0) ? in1 : 0.0;
    gSong.sectionSeed = terraRand(SND_SECTION_ID, 5.0);
}
void terraSetup() {
    TerraIn n = terraIn();
    gTerraIn = n;
    gTerraRelief = terraAt(n.relief, 1.0, 0.15);
    gTerraSteep = max(gTerraRelief, 1.0);
    gTerraGrain = n.detail + terraShift(n.grain, 0.6);
    gTerraWarp = 2.425 * n.warp;
    gTerraTwist = n.twist;
    gTerraWidth = terraAt(n.width, 1.0, 0.4);
    gTerraReach = terraAt(n.reach, 1.0, 0.2);
    gTerraGlow = terraAt(n.glow, 1.0, 0.5);
    gTerraEmit = terraAt(n.emit, 1.0, 0.25);
    gTerraTone = terraShift(n.tone, 0.16);
    terraSongSetup();
}
vec3 terraPal(float t) {
    return pal(t + gTerraTone);
}
float terraTime() {
    return uTime;
}
float terraEnergy() {
    return clamp(uIntensity, 0.0, 2.0);
}
float terraOctaves(float hi) {
    float n = hi + gTerraGrain - (uSteps < 80.0 ? 1.0 : 0.0);
    return clamp(n, 2.0, float(TERRA_MAX_OCT));
}
vec2 terraWrap(vec2 xz) {
    return vec2(xz.x, mod(xz.y, TERRA_PERIOD));
}
float terraHash(vec2 i) {
    i = mod(i, TERRA_CELLS);
    vec3 q = fract(i.xyx * vec3(0.1193, 0.1307, 0.1427));
    q += dot(q, q.zxy + 23.17);
    return fract((q.x + q.z) * q.y);
}
float terraNoise(vec2 q) {
    vec2 i = floor(q);
    vec2 f = q - i;
    vec2 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
    float a = terraHash(i);
    float b = terraHash(i + vec2(1.0, 0.0));
    float c = terraHash(i + vec2(0.0, 1.0));
    float d = terraHash(i + vec2(1.0, 1.0));
    return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}
float terraFbm(vec2 xz, float oct) {
    vec2 q = xz * TERRA_FREQ;
    float a = 1.0;
    float s = 0.0;
    float norm = 0.0;
    for (int i = 0; i < TERRA_MAX_OCT; i++) {
        float w = clamp(oct - float(i), 0.0, 1.0);
        if (w <= 0.0) break;
        s += a * w * terraNoise(q);
        norm += a * w;
        a *= 0.45;
        q = TERRA_OCT * q + vec2(13.0, 7.0);
    }
    return s / max(norm, 1e-4);
}
float terraRidged(vec2 xz, float oct) {
    vec2 q = xz * TERRA_FREQ;
    float a = 1.0;
    float s = 0.0;
    float norm = 0.0;
    float prev = 1.0;
    for (int i = 0; i < TERRA_MAX_OCT; i++) {
        float w = clamp(oct - float(i), 0.0, 1.0);
        if (w <= 0.0) break;
        float n = 1.0 - abs(2.0 * terraNoise(q) - 1.0);
        n *= n;
        s += a * w * n * prev;
        norm += a * w;
        prev = clamp(n * 1.6, 0.0, 1.0);
        a *= 0.5;
        q = TERRA_OCT * q + vec2(29.0, 3.0);
    }
    return s / max(norm, 1e-4);
}
float terraChaosAmp() {
    return gTerraWarp;
}
vec2 terraChaos(vec2 xz) {
    float amp = terraChaosAmp();
    if (amp < 1e-4) return xz;
    vec2 q = xz * (TERRA_FREQ * 2.0);
    float t = terraTime() * 0.06;
    vec2 w = vec2(terraNoise(q + vec2(t, 0.0)), terraNoise(q + vec2(5.0 - t, 9.0))) - 0.5;
    float a = gTerraTwist * 1.5707963;
    w = mat2(cos(a), sin(a), -sin(a), cos(a)) * w;
    return xz + 2.0 * amp * w;
}
float terraChaosLip() {
    return 1.0 + 1.9 * terraChaosAmp();
}
void terraFly(vec2 uv, float eye, float tilt, out vec3 ro, out vec3 rd) {
    float roll = 0.028 * sin(terraTime() * 0.13) + 0.016 * sin(terraTime() * 0.071 + 2.0);
    vec2 q = mat2(cos(roll), sin(roll), -sin(roll), cos(roll)) * uv;
    camFly(q - vec2(0.0, tilt), ro, rd);
    ro.y = eye * gTerraSteep + 0.35 * ro.y + 0.14 * (1.0 + sin(terraTime() * 0.17)) + 0.55 * gSong.build;
    growEye(ro);
}
vec2 terraSlab(vec3 ro, vec3 rd, float hMax, float far) {
    hMax += growSlack(hMax, 2.0, 0.3);
    hMax *= gTerraRelief;
    float t0 = 0.0;
    float t1 = far;
    if (ro.y > hMax) {
        if (rd.y >= 0.0) return vec2(-1.0);
        t0 = (hMax - ro.y) / rd.y;
    } else if (rd.y > 0.0) {
        t1 = min(t1, (hMax - ro.y) / rd.y);
    }
    return t0 < t1 ? vec2(t0, t1) : vec2(-1.0);
}
float terraEps(float t) {
    return (uSteps < 80.0 ? 0.004 : 0.002) * t + 0.001;
}
float terraStep(float dy, float t, float k) {
    float lip = terraChaosLip() * gTerraSteep;
    if (!growIdle() || uLife > 0.0) lip *= 1.15 + clamp(uFractal, 0.0, 1.0);
    return max(dy * k * (1.0 + 0.02 * t) / lip, 0.004 + 0.003 * t);
}
float terraRefine(float tPrev, float dyPrev, float t, float dy) {
    return dy < 0.0 ? tPrev + (t - tPrev) * dyPrev / max(dyPrev - dy, 1e-5) : t;
}
float terraStepAO(float used) {
    return clamp(1.0 - used / max(uSteps, 1.0) * 0.9, 0.35, 1.0);
}
vec3 terraSky(vec3 rd, vec3 sun, vec3 zenith, vec3 horizon, vec3 sunCol) {
    float h = clamp(rd.y, 0.0, 1.0);
    vec3 c = mix(horizon, zenith, pow(h, 0.45));
    float s = max(dot(rd, sun), 0.0);
    c += sunCol * ((0.22 * pow(s, 6.0) + 0.5 * pow(s, 64.0)) * gTerraEmit + 1.2 * smoothstep(0.9990, 0.9996, s));
    return c;
}
vec3 terraFog(vec3 col, vec3 rd, float t, float density, vec3 fogCol, vec3 sun, vec3 sunCol) {
    float f = 1.0 - exp(-t * density / gTerraReach);
    vec3 fc = fogCol + sunCol * 0.3 * pow(max(dot(rd, sun), 0.0), 6.0) * gTerraGlow;
    return mix(col, fc, f);
}
float terraStars(vec3 rd, float density) {
    vec3 c = rd * 160.0;
    vec3 i = floor(c);
    float h = terraHash3(i);
    float on = step(1.0 - density, h);
    float d = length(c - i - 0.5);
    return on * (1.0 - smoothstep(0.05, 0.45, d)) * (0.4 + 0.6 * fract(h * 37.0)) * gTerraEmit;
}
float terraDot(vec3 ro, vec3 rd, vec3 c, float r, float maxT) {
    vec3 v = c - ro;
    float t = dot(v, rd);
    if (t <= 0.0 || t > maxT) return 0.0;
    return exp(-max(dot(v, v) - t * t, 0.0) / (r * r));
}
float terraSphere(vec3 ro, vec3 rd, vec3 c, float r) {
    vec3 v = ro - c;
    float b = dot(v, rd);
    float h = b * b - dot(v, v) + r * r;
    if (h < 0.0) return -1.0;
    float t = -b - sqrt(h);
    return t > 0.0 ? t : -1.0;
}
float terraStreak(vec3 ro, vec3 rd, vec3 a, vec3 b, float r, float maxT) {
    vec3 ab = b - a;
    vec3 ao = a - ro;
    float d1 = dot(rd, ab);
    float s = clamp((d1 * dot(rd, ao) - dot(ab, ao)) / max(dot(ab, ab) - d1 * d1, 1e-5), 0.0, 1.0);
    vec3 c = a + ab * s;
    return terraDot(ro, rd, c, r, maxT) * (0.25 + 0.75 * s);
}
float terraShock(float dist, float env, float reach, float w) {
    if (env <= 0.001) return 0.0;
    float d = (dist - (1.0 - env) * reach) * w;
    return (1.0 - d * 0.7) * exp(-d * d) * env * smoothstep(0.0, 0.25, 1.0 - env + 0.1);
}
float terraMotes(vec2 uv, float t, vec2 vel, float density) {
    float acc = 0.0;
    for (int i = 0; i < 3; i++) {
        float k = float(i);
        float cells = 7.0 + 6.0 * k;
        vec2 q = uv * cells - vel * t * cells * (1.0 - 0.25 * k);
        q.x += 0.35 * sin(q.y * 0.7 + t * 0.6 + k * 2.0);
        vec2 c = floor(q);
        float h = terraHash3(vec3(mod(c, 251.0), k + 3.0));
        if (h > density) continue;
        vec2 o = 0.25 + 0.5 * vec2(fract(h * 71.0), fract(h * 137.0));
        float d = length(q - c - o);
        acc += (1.0 - smoothstep(0.03, 0.14 - 0.025 * k, d)) * (1.0 - 0.25 * k);
    }
    return acc;
}
float gClock;
float gLake;
vec4 gC;
float gSlice;
float gBody;
mat3 gPose;
mat3 gInner;
vec4 gSolid;
float gCut;
float gFacet;
float gWring;
vec3 gFold;
float gInv;
float gScale;
int gFolds;
float gHall;
float gNear;
float gTall;
vec2 gAim;
float gRough;
float gProud;
float gKind;
vec4 gTrap;
float solid(vec3 p) {
    vec3 a = abs(p);
    float d = 0.0;
    if (gSolid.x > 0.0) d += gSolid.x * dot(a, vec3(0.57735)) * 1.12;
    if (gSolid.y > 0.0) d += gSolid.y * max(a.x, max(a.y, a.z)) * 1.18;
    if (gSolid.z > 0.0) d += gSolid.z * max(dot(a.xy, vec2(0.85065, 0.52573)), max(dot(a.yz, vec2(0.85065, 0.52573)), dot(a.zx, vec2(0.85065, 0.52573))));
    if (gSolid.w > 0.0) d += gSolid.w * max(a.x + a.y, max(a.y + a.z, a.z + a.x)) * 0.70711 * 1.04;
    return d;
}
vec3 mirror(vec3 p, vec3 n, float m) {
    return p - 2.0 * m * min(dot(p, n), 0.0) * n;
}
float stone(vec3 p) {
    vec3 q = gPose * p / gBody;
    float cutTo = solid(q) - gCut;
    float a = gWring * q.y;
    float ca = cos(a);
    float sa = sin(a);
    q.xz = mat2(ca, -sa, sa, ca) * q.xz;
    q = mirror(q, vec3(1.0, 0.0, 0.0), gFacet);
    q = mirror(q, vec3(0.0, 1.0, 0.0), gFacet);
    q = mirror(q, vec3(0.0, 0.0, 1.0), gFacet);
    q = mirror(q, vec3(-0.5, -0.809017, 0.309017), gFacet * gSolid.z);
    q = mirror(q, vec3(0.70711, -0.70711, 0.0), gFacet * (1.0 - gSolid.z));
    q = mirror(q, vec3(0.0, 0.70711, -0.70711), gFacet * (1.0 - gSolid.z));
    q = gInner * q;
    vec4 z = vec4(q, gSlice);
    float r2 = dot(z, z);
    float dz = 1.0;
    vec4 trap = vec4(1e3);
    for (int i = 0; i < 9; i++) {
        dz *= 4.0 * r2;
        z = vec4(z.x * z.x - dot(z.yzw, z.yzw), 2.0 * z.x * z.yzw) + gC;
        r2 = dot(z, z);
        if (i < 5) trap = min(trap, vec4(abs(z.x), abs(z.y + 0.1), r2, abs(z.z - z.w)));
        if (r2 > 24.0) break;
    }
    gTrap = trap;
    return max(0.25 * log(max(r2, 1.0001)) * sqrt(r2 / max(dz, 1e-6)), cutTo * 0.84) * gBody;
}
float temple(vec3 p, int folds) {
    vec3 c = p;
    float dr = 1.0;
    vec4 trap = vec4(1e3);
    for (int i = 0; i < 9; i++) {
        if (i >= folds) break;
        p = 2.0 * clamp(p, -gFold, gFold) - p;
        float r2 = max(dot(p, p), 1e-4);
        trap = min(trap, vec4(abs(p), r2));
        float k = clamp(gInv / r2, 1.0, 4.0 * gInv);
        p = p * k * gScale + c;
        dr = dr * k * abs(gScale) + 1.0;
    }
    gTrap = trap;
    return (length(p) - 2.0) / dr;
}
float smax(float a, float b, float k) {
    float h = max(k - abs(a - b), 0.0) / k;
    return max(a, b) + h * h * k * 0.25;
}
float map(vec3 p, float t) {
    float r = length(p.xz);
    float hall = r - gHall - 0.25 * p.y * smoothstep(0.0, 3.0, p.y);
    vec2 e = vec2(dot(p.xz, gAim.yx * vec2(1.0, -1.0)), dot(p.xz, gAim));
    float pass = max(length(vec2(e.x, max(p.y - 0.55 * gTall, 0.0))) - gNear, -e.y);
    float mound = r - 0.34 - 0.55 * smoothstep(-0.95, -1.75, p.y);
    float room = min(hall, pass);
    room = max(room, -max(mound, p.y + 1.02));
    float rock = -room;
    float d = rock;
    vec4 trap = vec4(1.0);
    if (rock < 0.95) {
        int n = gFolds - (t > 5.0 ? 2 : (t > 2.5 ? 1 : 0));
        float bay = TERRA_TAU / 7.0;
        float way = atan(p.x, -p.z) + 0.24 * p.y;
        way = abs(mod(way + 0.5 * bay, bay) - 0.5 * bay);
        float carve = temple(vec3(r * sin(way), p.y, r * cos(way)) * 0.62, n) / 0.74;
        trap = gTrap;
        d = min(smax(rock - 0.15 - gProud * smoothstep(0.3, -1.0, e.y), carve, 0.05), rock + 0.42 - gRough * min(0.55 * (trap.x + trap.y) + 0.4 * trap.z, 1.0));
    }
    d = max(d, p.y - gTall - 0.5 * sin(p.x * 1.7 + 0.6) * cos(p.z * 1.3) - 0.18 * sin(p.x * 5.0 + p.z * 3.0) + 0.45 * min(trap.y, 0.8) - 0.15);
    gKind = 0.0;
    float ball = length(p) - gBody * 1.55;
    if (ball < d) {
        float b = ball > 0.25 ? ball : stone(p);
        if (ball > 0.25) gTrap = vec4(1.0);
        if (b < d) {
            d = b;
            gKind = 1.0;
            trap = gTrap;
        }
    }
    gTrap = trap;
    return d;
}
vec3 gFireA;
vec3 gFireB;
vec3 fire(float h) {
    vec3 c = mix(gFireA * 0.35, gFireA, smoothstep(0.0, 0.45, h));
    c = mix(c, gFireB, smoothstep(0.35, 0.9, h));
    return mix(c, vec3(1.0, 0.97, 0.88), 0.8 * smoothstep(0.9, 1.3, h)) * (0.25 + 1.35 * h);
}
vec3 film(float x) {
    return 0.5 + 0.5 * cos(TERRA_TAU * (x + vec3(0.0, 0.33, 0.67)));
}
float inlay(vec3 q) {
    float sc = 1.0;
    float d = 1e3;
    for (int i = 0; i < 5; i++) {
        q = abs(q) - vec3(0.52, 0.40, 0.30);
        q.xy = mat2(0.8, 0.6, -0.6, 0.8) * q.xy;
        q.yz = mat2(0.9211, 0.3894, -0.3894, 0.9211) * q.yz;
        d = min(d, min(abs(q.x), abs(q.z)) / sc);
        q *= 1.75;
        sc *= 1.75;
    }
    return d;
}
void main() {
    vec2 uv = view();
    terraSetup();
    gClock = terraTime();
    float energy = min(terraEnergy(), 1.6);
    float drive = clamp(uSoundDrive, 0.0, 1.5) * energy;
    float kPulse = terraKnobN(0);
    float kCarve = terraKnobN(1);
    float kRest = terraKnobN(2);
    float kTone = terraKnobN(3);
    float kHatch = terraKnobN(4);
    float kHall = terraKnobN(5);
    float beatK = kPulse * kPulse * 4.0;
    float kick = clamp(SND_KICK_ENV * drive, 0.0, 1.2);
    float snare = clamp(SND_SNARE_ENV * drive, 0.0, 1.0);
    float hat = clamp(SND_HAT_ENV * drive, 0.0, 1.0);
    float bass = clamp(SND_BASS_PRESENCE * drive, 0.0, 1.2);
    float mid = clamp(SND_MID_PRESENCE * drive, 0.0, 1.2);
    float state = floor(SND_SECTION_STATE + 0.5);
    float into = SND_SECTION_BARS + SND_BAR_PHASE;
    float turnIn = smoothstep(0.0, 0.42, SND_BAR_PHASE);
    float bars = mod(SND_BAR_COUNT, 256.0) + turnIn;
    float climb = state == 2.0 ? SND_SECTION_BARS + turnIn : 0.0;
    float stage = 8.0 - abs(mod(climb, 16.0) - 8.0);
    float shut = 0.35 * smoothstep(0.2, 0.77, gSong.build) + (state == 2.0 ? 0.62 * (1.0 - exp(-1.2 * climb)) : 0.0);
    if (state == 3.0) shut = 1.0 - smoothstep(0.0, 0.35, into);
    float swell = state == 3.0 ? 5.0 * shut : stage;
    float drop = state == 3.0 ? smoothstep(0.0, 1.0, into) : (state == 4.0 ? 1.0 - gSong.calm : 0.0);
    gLake = -1.55 + 0.085 * swell + 0.04 * bass;
    vec4 K[4] = vec4[4](vec4(-0.20, 0.60, 0.20, 0.20), vec4(-1.0, 0.20, 0.03, 0.0), vec4(-0.162, 0.163, 0.560, -0.399), vec4(-0.08, 0.05, -0.80, -0.025));
    float ph = SND_PHRASE_INDEX + smoothstep(0.0, 0.5, SND_PHRASE_PHASE) + 0.05 * gClock + climb;
    int k0 = int(mod(floor(ph), 4.0));
    float f = fract(ph);
    f = f * f * (3.0 - 2.0 * f);
    vec4 c = mix(K[k0], K[(k0 + 1) & 3], f);
    gSolid = vec4(0.0);
    gSolid[k0] = 1.0 - f;
    gSolid[(k0 + 1) & 3] += f;
    c *= mix(length(K[k0]), length(K[(k0 + 1) & 3]), f) / max(length(c), 0.2);
    float writhe = kRest * kRest * 4.0;
    c += (0.045 * min(writhe, 1.0) + 0.022 * max(writhe - 1.0, 0.0)) * (0.7 + 1.2 * mid) * vec4(sin(gClock * 0.41), sin(gClock * 0.53 + 1.0), sin(gClock * 0.37 + 2.0), sin(gClock * 0.29 + 4.0));
    c += 0.10 * uWarp * vec4(sin(gClock * 0.9), cos(gClock * 0.7), sin(gClock * 1.1), 0.0);
    float hatch = clamp((0.86 + 0.14 * drop) * (1.0 - shut) + shut * min(0.16 * stage, 0.85) + 1.7 * min(kHatch - 0.5, 0.0) + 0.24 * max(kHatch - 0.5, 0.0) + 0.12 * uSpawn, 0.0, 1.12);
    gC = c * hatch;
    gSlice = 0.10 * sin(gClock * 0.23) * writhe + 0.07 * kick * beatK * hatch;
    gBody = (0.80 + 0.10 * bass + 0.34 * drop + 0.50 * max(kHatch - 0.5, 0.0) - 0.12 * shut + 0.045 * swell) * (1.0 + 0.055 * kick * beatK);
    gWring = 0.9 * uTwist + 0.35 * uTurbulence * sin(gClock * 0.6) + 3.4 * max(kRest - 0.5, 0.0) * sin(gClock * 0.33 + 0.9);
    float a = gClock * 0.24 + 0.4 * sin(gClock * 0.1);
    float b = 0.5 * sin(gClock * 0.17) + 0.6 + 0.5 * swell;
    float ca = cos(a);
    float sa = sin(a);
    float cb = cos(b);
    float sb = sin(b);
    gPose = mat3(ca, 0.0, -sa, 0.0, 1.0, 0.0, sa, 0.0, ca) * mat3(cb, sb, 0.0, -sb, cb, 0.0, 0.0, 0.0, 1.0);
    gFacet = 0.86 + 0.14 * sin(gClock * 0.19 + 1.0);
    gCut = mix(1.02 + 0.16 * sin(gClock * 0.31) + 0.10 * mid, 0.80 + 0.05 * stage * (1.0 - 0.06 * stage), shut) + 0.22 * drop + 0.30 * (kHatch - 0.5);
    float g = 0.17 * gClock * (0.4 + 1.2 * kRest) + 0.7 * mid;
    float cg = cos(g);
    float sg = sin(g);
    gInner = mat3(cg, sg, 0.0, -sg, cg, 0.0, 0.0, 0.0, 1.0) * mat3(1.0, 0.0, 0.0, 0.0, 0.8, 0.6, 0.0, -0.6, 0.8);
    float melt = sin(gClock * 0.071);
    gFold = vec3(1.0 + 0.05 * melt, 1.0 + 0.06 * sin(gClock * 0.053 + 2.0), 1.0);
    gInv = 1.0 + 0.08 * sin(gClock * 0.043 + 1.0) + 0.10 * uMorph;
    gRough = mix(0.0, 0.22, smoothstep(0.0, 0.5, kCarve));
    gProud = 0.55 * shut * (1.0 - 0.45 * kick);
    gScale = -1.88 + 0.07 * sin(gClock * 0.061) - 0.10 * uMorph + 0.07 * shut;
    gFolds = clamp(int(2.0 + 6.0 * kCarve + 1.5 * uMorph), 2, uSteps < 60.0 ? 5 : 8);
    float wide = mix(0.62, 1.75, kHall);
    gHall = (2.55 - 0.30 * shut + 0.35 * drop) * wide * (1.0 + 0.25 * uBackLayer);
    gTall = 2.35 * mix(0.75, 1.5, kHall);
    vec3 ro;
    vec3 rd;
    camFly(uv, ro, rd);
    float tall = clamp(uResolution.y / max(uResolution.x, 1.0), 1.0, 2.2);
    float yaw = TERRA_TAU / 16.0 * bars + 0.24 * sin(gClock * 0.33) + 0.05 * uCamPos.x;
    float crane = 0.22 * sin(gClock * 0.29) + 0.62 * sin(1.1780972 * bars + 0.4);
    crane = mix(crane, -0.35 + 0.3 * sin(gClock * 0.29), drop * 0.7);
    float back = (2.6 + 0.75 * tall) * mix(0.80, 1.55, kHall) * (1.0 + 0.06 * drop - 0.028 * swell + 0.13 * sin(1.5707963 * bars + 0.5)) * (1.0 - 0.2 * uCamDolly);
    gAim = vec2(sin(yaw), cos(yaw));
    gNear = max(uSceneView.x / uCamFocal * (back - gHall), 0.30) * (0.90 - 0.16 * shut - 0.35 * uFrontLayer) + 0.17;
    vec3 eye = vec3(sin(yaw) * back, 0.34 + crane + 0.06 * uCamPos.y, cos(yaw) * back);
    vec3 fw = normalize(vec3(0.0, 0.10, 0.0) - eye);
    float roll = 0.05 * sin(gClock * 0.17) + 0.09 * sin(0.7853982 * bars * 3.0);
    vec3 rt = normalize(cross(vec3(sin(roll) * cos(yaw), cos(roll), -sin(roll) * sin(yaw)), fw));
    mat3 look = mat3(rt, cross(fw, rt), fw);
    rd = look * rd;
    ro = eye;
    growEye(ro);
    float pix = 1.0 / (uCamFocal * uResolution.y * 0.5);
    kTone = clamp(kTone + 0.085 * swell, 0.0, 1.0);
    vec3 orange = vec3(1.0, 0.17, 0.02);
    vec3 gold = vec3(1.0, 0.52, 0.07);
    gFireA = kTone < 0.5 ? mix(vec3(0.03, 0.22, 1.0), orange, smoothstep(0.05, 0.45, kTone)) : mix(orange, vec3(0.75, 0.06, 1.0), smoothstep(0.55, 0.95, kTone));
    gFireB = kTone < 0.5 ? mix(vec3(0.20, 0.95, 1.0), gold, smoothstep(0.05, 0.45, kTone)) : mix(gold, vec3(1.0, 0.45, 0.85), smoothstep(0.55, 0.95, kTone));
    gFireA = mix(gFireA, terraPal(0.0), 0.16);
    gFireB = mix(gFireB, terraPal(0.12), 0.16);
    float heat = 0.80 + 0.25 * bass - 0.35 * shut + 0.09 * swell + 0.25 * drop;
    float ring = (1.0 - clamp(SND_KICK_ENV, 0.0, 1.0)) * 5.5;
    float ringOn = kick * beatK;
    vec3 col = vec3(0.0);
    vec3 carry = vec3(1.0);
    float t = 0.02;
    float gone = 0.0;
    float halo = 1e3;
    float left = 1.0;
    int most = int(clamp(uSteps * 1.15, 40.0, 150.0));
    int used = 0;
    bool hit = false;
    bool turned = false;
    vec3 p = ro;
    vec4 trap = vec4(1.0);
    float kind = 0.0;
    float far = 16.0;
    for (int i = 0; i < 150; i++) {
        if (i >= most) break;
        used = i;
        p = ro + rd * t;
        float lake = rd.y < 0.0 ? (gLake - ro.y) / rd.y : 1e4;
        float d = map(p, t + gone);
        if (gKind > 0.5) halo = min(halo, d);
        float eps = pix * (t + gone) * 0.9 + 0.0004;
        if (d < eps) {
            hit = true;
            trap = gTrap;
            kind = gKind;
            break;
        }
        t += d * 0.88;
        if (t > lake) {
            if (turned) break;
            vec3 s = ro + rd * lake;
            float way = lake + gone;
            float px = way * pix / max(-rd.y, 0.06);
            vec2 q = s.xz * 1.3 + 0.25 * vec2(sin(gClock * 0.11 + s.z), cos(gClock * 0.09 + s.x));
            vec2 cell = floor(q);
            float d1 = 8.0;
            float d2 = 8.0;
            for (int j = 0; j < 9; j++) {
                vec2 g = vec2(float(j % 3) - 1.0, float(j / 3) - 1.0);
                float h = terraHash(cell + g + 60.0);
                vec2 o = g + 0.5 + 0.38 * sin(gClock * 0.35 + TERRA_TAU * vec2(h, fract(h * 37.0))) - (q - cell);
                float dd = dot(o, o);
                if (dd < d1) { d2 = d1; d1 = dd; } else if (dd < d2) d2 = dd;
            }
            float seam = sqrt(d2) - sqrt(d1);
            float r = length(s.xz);
            float wave = exp(-abs(r - ring) * 5.0) * ringOn;
            float gap = 0.055 + 0.07 * bass + 0.16 * wave + 0.10 * exp(-r * 1.4) * (1.0 + drop);
            float hot = 1.0 - smoothstep(gap * 0.4, gap + 1.4 * px, seam);
            float glow = exp(-seam * 7.0);
            float grain = terraNoise(q * 7.0 + 3.0) * 0.6 + terraNoise(q * 19.0) * 0.4;
            vec3 n = normalize(vec3(0.05 * sin(q.x * 9.0 + 5.0 * grain) + 0.22 * wave * s.x / max(r, 0.1), 1.0, 0.05 * cos(q.y * 8.0 + 4.0 * grain) + 0.22 * wave * s.z / max(r, 0.1)));
            float fr = 0.10 + 0.90 * pow(1.0 - clamp(dot(-rd, n), 0.0, 1.0), 4.0);
            vec3 here = fire(clamp(hot * (0.55 + 0.45 * grain) * heat + 0.25 * wave, 0.0, 1.1)) * hot;
            here += gFireA * glow * (0.16 + 0.5 * wave) * heat;
            here += film(0.7 * grain + 0.25 * r + 0.3 * seam) * 0.030 * (1.0 - hot);
            here += fire(0.6) * exp(-r * r * 1.1) * 0.35 * (1.0 - hot);
            float fog = exp(-way * 0.075 / gTerraReach);
            col += carry * mix(gFireA * 0.10, here, fog);
            carry *= fr * (1.0 - hot) * fog;
            if (max(carry.r, max(carry.g, carry.b)) < 0.03) {
                left = 0.0;
                break;
            }
            ro = s + n * 0.01;
            rd = reflect(rd, n);
            rd.y = abs(rd.y) + 0.01;
            gone = way;
            t = 0.03;
            turned = true;
            halo = 1e3;
        }
        if (t > far) break;
        if (p.y > gTall + 0.9 && rd.y > 0.0) break;
    }
    if (left > 0.0) {
        float way = t + gone;
        vec3 here = vec3(0.0);
        if (hit) {
            float e = max(pix * way, 0.0007);
            vec3 n = vec3(0.0);
            for (int i = 0; i < 4; i++) {
                vec3 s = vec3((((i + 3) >> 1) & 1), ((i >> 1) & 1), (i & 1)) * 2.0 - 1.0;
                n += s * map(p + s * e, way);
            }
            n = normalize(n + 1e-6);
            float ao = clamp(1.0 - float(used) / float(most) * 0.85, 0.0, 1.0);
            ao = ao * ao * 0.8 + 0.2;
            float edge = pow(1.0 - clamp(dot(n, -rd), 0.0, 1.0), 3.0);
            vec3 rf = reflect(rd, n);
            float up = clamp(p.y - gLake, 0.0, 6.0);
            float below = (0.5 - 0.5 * n.y) * exp(-up * 0.55);
            float r = length(p);
            float wave = exp(-abs(r - ring) * 4.0) * ringOn;
            if (kind > 0.5) {
                float thin = min(trap.x, trap.y * 0.8);
                float split = 0.009 + 0.07 * snare + 0.022 * kick * beatK + 0.010 * bass + 0.012 * shut + 0.004 * drop;
                float vein = 1.0 - smoothstep(split * 0.25, split, thin);
                float deep = smoothstep(0.22, 0.0, trap.z);
                vec3 skin = film(0.9 * sqrt(trap.z) + 0.35 * trap.w + 0.5 * edge + 0.02 * gClock);
                skin = mix(skin, terraPal(trap.w + 0.3 * trap.z), 0.35);
                float key = max(dot(n, normalize(vec3(0.35, 0.9, 0.45))), 0.0);
                float spec = pow(max(dot(rf, normalize(vec3(0.3, 0.95, 0.3))), 0.0), 40.0);
                skin = mix(skin * skin, vec3(0.10, 0.45, 0.95) * skin, 0.45) * 1.35;
                here = skin * (0.07 + 0.50 * key * ao + 1.3 * edge) * vec3(0.75, 0.80, 1.0);
                float vq = sqrt(trap.z) + 0.6 * trap.w;
                float fine = smoothstep(0.012, 0.003, e);
                float line = abs(fract(vq * 7.0 - 0.10 * gClock) - 0.5) * 2.0;
                float hair = abs(fract(vq * 29.0 + 0.16 * gClock) - 0.5) * 2.0;
                here *= 0.62 + 0.55 * smoothstep(0.15, 0.55, line) + 0.22 * hair * fine;
                here += film(vq * 1.6 + 0.35 * dot(n, vec3(0.6, 0.7, 0.4)) - 0.04 * gClock) * smoothstep(0.16, 0.0, line) * (0.30 + 0.5 * hat);
                float wire = inlay(gPose * p / gBody * 1.25) * gBody;
                here = mix(here, mix(here, vec3(1.0, 0.62, 0.22), 0.7) * (0.35 + 0.9 * key + 1.2 * spec + 0.8 * edge) + film(vq + 0.5) * 0.10, (1.0 - smoothstep(0.004, 0.004 + 1.6 * e, wire)) * smoothstep(0.014, 0.004, e) * 0.9);
                here *= 1.0 - 0.35 * vein * (1.0 - smoothstep(0.006, 0.006 + 2.0 * e, wire)) * smoothstep(0.014, 0.004, e);
                here *= 0.75 + 0.25 * smoothstep(0.0, 0.05, wire);
                here += gFireA * below * 0.7;
                here += vec3(0.8, 0.9, 1.0) * spec * 0.8;
                float flow = terraNoise(vec2(trap.w * 9.0 - gClock * 0.6, trap.z * 7.0 + 3.0));
                here = mix(here, fire((0.18 + 0.75 * flow) * (0.35 + 0.65 * vein) * heat + 0.35 * deep * flow) * (0.30 + 0.85 * smoothstep(0.10, 0.65, line)) * (1.0 - 0.6 * (1.0 - smoothstep(0.006, 0.006 + 2.0 * e, wire))), clamp(vein * 0.95 + 0.22 * deep, 0.0, 1.0));
                if (uFractal > 0.0) {
                    float again = 0.5 + 0.5 * sin(60.0 * thin + 18.0 * trap.w);
                    here = mix(here, here * 0.35 + film(trap.w * 3.0) * 0.8 * again, 0.8 * clamp(uFractal, 0.0, 1.0) * smoothstep(0.02, 0.004, e));
                }
            } else {
                float close = smoothstep(gHall - 0.2, gHall + 0.7, length(p.xz)) * step(0.0, dot(p.xz, gAim));
                float leaf = smoothstep(0.30, 0.06, trap.y);
                float seam = smoothstep(0.045, 0.0, min(trap.x + 0.2, trap.z)) * (1.0 - 0.85 * close);
                vec3 rock = mix(vec3(0.050, 0.075, 0.150), terraPal(0.55 + 0.4 * trap.y) * 0.36, 0.35);
                rock = mix(rock, 0.30 * film(0.55 * trap.x - 0.45 * trap.z + 0.5 * trap.y + 0.22 * p.y + 0.55), 0.55);
                rock = mix(rock, vec3(0.95, 0.60, 0.22), leaf * 0.65);
                float band = clamp(sndSpectrum(clamp(0.05 + up / (gTall + 1.5) * 0.85, 0.0, 1.0)) * energy, 0.0, 1.2);
                vec3 toStone = -p / max(r, 0.01);
                float lamp = max(dot(n, toStone), 0.0) * (1.6 - 0.9 * shut) / (0.4 + 0.42 * r * r) * (1.0 - 0.80 * close);
                here = rock * ao * (gFireB * lamp * 1.9 + gFireA * below * 2.3 * heat * (1.0 - 0.6 * close) + vec3(0.30, 0.50, 1.10) * (0.30 + 0.78 * max(n.y, 0.0)) * smoothstep(-1.2, 2.2, p.y) * 3.2);
                here += rock * pow(max(dot(rf, toStone), 0.0), 12.0) * gFireB * 1.6 / (0.5 + 0.3 * r * r);
                here += fire(0.35 + 0.5 * band) * seam * (0.08 + 0.80 * band * band + 0.9 * wave) * 0.9;
                here += film(0.4 * trap.w + 0.1 * way) * edge * 0.10;
                float side = atan(p.x, -p.z);
                float jag = 0.05 * sin(p.y * 3.0 + 1.0) + 0.03 * terraNoise(vec2(p.y * 4.0 + gClock * 2.5, 3.0));
                float w1 = 1.0 - smoothstep(0.05 + 0.05 * bass + 0.03 * drop, 0.11 + 0.06 * bass + 0.04 * drop, abs(side + 0.50 + jag));
                float w2 = 1.0 - smoothstep(0.02 + 0.03 * drop, 0.06 + 0.03 * drop, abs(side - 0.66 - jag));
                float fall = max(w1, w2) * smoothstep(gTall * 0.9, gTall * 0.3, p.y) * (1.0 - 0.75 * shut) * smoothstep(0.8, 1.6, length(p.xz));
                float run = terraNoise(vec2(side * 26.0, p.y * 1.3 + gClock * 2.2)) * 0.6 + terraNoise(vec2(side * 60.0, p.y * 3.0 + gClock * 4.0)) * 0.4;
                here = mix(here, fire(0.12 + 0.75 * run), fall * smoothstep(0.15, 0.5, run + 0.35 * fall));
            }
            float fog = exp(-max(way - 2.5, 0.0) * 0.075 / gTerraReach);
            here = mix(gFireA * 0.05 * heat + vec3(0.040, 0.018, 0.075), here, fog);
        } else {
            vec3 s = rd;
            float h = clamp(s.y, 0.0, 1.0);
            vec2 q = s.xz / (0.35 + h) * 1.4;
            float puff = terraNoise(q * 1.7 + vec2(0.0, 0.10 * gClock));
            puff = terraNoise(q * 3.1 + 1.8 * puff + vec2(0.05 * gClock, 9.0)) * 0.6 + puff * 0.4;
            float fine = terraNoise(q * 9.0 + 3.0 * puff);
            here = mix(vec3(0.020, 0.018, 0.060), vec3(0.16, 0.05, 0.20), puff);
            here += gFireA * smoothstep(0.35, 0.85, puff) * (0.10 + 0.22 * bass) * (0.6 + 0.6 * fine);
            here += terraPal(0.3 + 0.5 * puff) * 0.10 * smoothstep(0.7, 0.3, puff);
            here += vec3(0.8, 0.85, 1.0) * terraStars(s, 0.012) * smoothstep(0.6, 0.3, puff);
            vec3 sunAt = normalize(-fw * vec3(-1.0, 0.0, -1.0) + vec3(0.0, 0.62, 0.0) + rt * 0.10);
            float m = length(s - sunAt);
            vec2 e = vec2(dot(s - sunAt, rt), s.y - sunAt.y);
            float turn = atan(e.y, e.x) + 0.11 * gClock;
            float third = TERRA_TAU / 6.0;
            turn = mod(turn + 0.5 * third, third) - 0.5 * third;
            float size = 0.082;
            e = vec2(m * sin(turn), m * cos(turn) - size) / (1.1547 * size);
            float sc = 1.1547 * size;
            float bend = 0.45 + 0.07 * sin(gClock * 0.23) - 0.10 * bass;
            for (int i = 0; i < 4; i++) {
                e = vec2(3.0 * abs(e.x) - 0.5, 3.0 * e.y);
                sc /= 3.0;
                vec2 v = vec2(-cos(bend), sin(bend));
                e -= 2.0 * max(dot(e, v), 0.0) * v;
                e.x -= 0.5;
            }
            float disc = e.y * sc;
            float ray = 0.6 + 0.4 * sin(atan(dot(s - sunAt, rt), s.y - sunAt.y) * 9.0 + 2.0 * puff + gClock * 0.2);
            here *= smoothstep(-0.004, 0.004, disc);
            here += (gFireB + 0.4) * (exp(-abs(disc) * 90.0) * 0.9 + step(0.0, disc) * exp(-max(m - 1.25 * size, 0.0) * 9.0) * 0.40 * ray) * (0.8 + 0.4 * drop);
            float x = dot(s, rt) - 0.32 * (SND_SNARE_TOGGLE > 0.5 ? 1.0 : -1.0) - 0.10 * (terraNoise(vec2(s.y * 9.0, floor(gSong.beats))) - 0.5) - 0.05 * (terraNoise(vec2(s.y * 31.0, floor(gSong.beats) + 7.0)) - 0.5);
            here += vec3(0.75, 0.80, 1.0) * snare * (exp(-abs(x) * 260.0) * 1.2 + exp(-abs(x) * 14.0) * 0.16) * smoothstep(0.75, 0.35, s.y);
        }
        col += carry * here;
    }
    col += carry * gFireA * exp(-halo * 7.0) * (0.16 + 0.22 * kick * beatK + 0.10 * drop) * (kind > 0.5 && hit ? 0.25 : 1.0) * (halo < 50.0 ? 1.0 : 0.0);
    col += fire(0.8) * terraMotes(uv, gClock * 0.5, vec2(0.06, -0.26), 0.10) * (0.12 + 0.8 * hat + 0.3 * drop) * 0.7;
    if (uLife > 0.0) {
        for (int k = 0; k < 3; k++) {
            if (!growBorn(k)) continue;
            vec3 at = eye + look * (uBirths[2 * k].xyz * 0.6 + vec3(0.0, 0.0, 2.0));
            vec3 v = normalize(look * vec3(uv, uCamFocal));
            float s = terraSphere(eye, v, at, 0.36 * growBirthScale(uBirths[2 * k], uBirths[2 * k + 1]));
            if (s > 0.0) {
                vec3 m = normalize(eye + v * s - at);
                float g = pow(1.0 - abs(dot(m, v)), 2.0);
                col = mix(col, fire(0.4 + 0.6 * terraNoise(m.xy * 4.0 + gClock)) * (0.4 + g) + film(g) * 0.2, 0.85);
            }
        }
    }
    col *= 0.90 + 0.14 * clamp(SND_INTENSITY * uSoundDrive, 0.0, 1.5);
    col *= 0.80 + 0.20 * (1.0 - smoothstep(0.6, 2.2, length(uv)));
    col = 1.0 - exp(-col * 2.1);
    col *= pow(max(uIntensity, 1.0), -0.6);
    fragColor = vec4(grade(col), 1.0);
}`;

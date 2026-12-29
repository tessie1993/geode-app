// Beat Realms 3D's own "black hole" style, as it runs on the phone.
export const uniforms = {"uSoundDrive":1,"uSoundEvents":[0.2,0,0,0],"uSoundCounts":[41,3],"uTime":37,"uSceneView":[0,0,0,0],"uSceneRotation":[0,0,0,0],"uSceneViewMotion":[0,0,0,0],"uZoom":1,"uColorShift":0,"uHueRange":1,"uSat":1,"uInvert":0,"uIntensity":1,"uMirrorX":0,"uTurbulence":0,"uPalBase":0,"uPalRange":1,"uContrast":1,"uDuotone":0,"uWarp":0,"uRipple":0,"uMorph":0,"uPosterize":0,"uTile":1,"uTwist":0,"uTwistCentre":[0,0],"uTwistBend":0,"uSolarize":0,"uLife":0,"uBirths":[0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0],"uKnob":[0.5,0.5,0.5,0.5,0.5,0.5],"uSteps":96,"uCamBasis":[1,0,0,0,1,0,0,0,1],"uCamFocal":1.6,"uCamTravel":37,"uCamDolly":0,"uPalLutMix":0,"uPalLutRow":0.5,"uPalStops":[0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0],"uPalStopCount":0,"uSceneGrade":[0,0,0,0]};
export const frag = `precision highp float;
precision highp sampler2D;
in vec2 vUv;
out vec4 fragColor;
#define VIEW_OWNS_SHAPE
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
float smin(float a, float b, float k) {
    k = max(k, 1e-5) * 4.0;
    float h = max(k - abs(a - b), 0.0) / k;
    return min(a, b) - h * h * k * 0.25;
}
vec2 sminMat(float a, float b, float k) {
    k = max(k, 1e-5) * 4.0;
    float h = max(k - abs(a - b), 0.0) / k;
    float m = h * h * 0.5;
    float s = m * k * 0.5;
    return (a < b) ? vec2(a - s, m) : vec2(b - s, 1.0 - m);
}
float smax(float a, float b, float k) {
    return -smin(-a, -b, k);
}
float sdSphere(vec3 p, float r) {
    return length(p) - r;
}
float sdBox(vec3 p, vec3 b) {
    vec3 q = abs(p) - b;
    return length(max(q, 0.0)) + min(max(q.x, max(q.y, q.z)), 0.0);
}
float sdTorus(vec3 p, vec2 t) {
    vec2 q = vec2(length(p.xz) - t.x, p.y);
    return length(q) - t.y;
}
float sdOctahedron(vec3 p, float s) {
    p = abs(p);
    float m = p.x + p.y + p.z - s;
    vec3 q;
    if (3.0 * p.x < m) {
        q = p.xyz;
    } else if (3.0 * p.y < m) {
        q = p.yzx;
    } else if (3.0 * p.z < m) {
        q = p.zxy;
    } else {
        return m * 0.57735027;
    }
    float k = clamp(0.5 * (q.z - q.y + s), 0.0, s);
    return length(vec3(q.x, q.y - s + k, q.z - k));
}
vec3 opTwist(vec3 p, float k) {
    float a = k * p.y;
    float c = cos(a);
    float s = sin(a);
    return vec3(c * p.x + s * p.z, p.y, -s * p.x + c * p.z);
}
float opRound(float d, float r) {
    return d - r;
}
float opOnion(float d, float t) {
    return abs(d) - t;
}
mat2 rot2(float a) {
    float c = cos(a);
    float s = sin(a);
    return mat2(c, -s, s, c);
}
mat3 rotX(float a) {
    float c = cos(a);
    float s = sin(a);
    return mat3(1.0, 0.0, 0.0, 0.0, c, s, 0.0, -s, c);
}
mat3 rotY(float a) {
    float c = cos(a);
    float s = sin(a);
    return mat3(c, 0.0, -s, 0.0, 1.0, 0.0, s, 0.0, c);
}
mat3 rotZ(float a) {
    float c = cos(a);
    float s = sin(a);
    return mat3(c, s, 0.0, -s, c, 0.0, 0.0, 0.0, 1.0);
}
mat3 rotAxis(vec3 axis, float a) {
    float len = length(axis);
    vec3 u = len > 1e-6 ? axis / len : vec3(0.0, 1.0, 0.0);
    float c = cos(a);
    float s = sin(a);
    float t = 1.0 - c;
    return mat3(
        t * u.x * u.x + c, t * u.x * u.y + s * u.z, t * u.x * u.z - s * u.y,
        t * u.x * u.y - s * u.z, t * u.y * u.y + c, t * u.y * u.z + s * u.x,
        t * u.x * u.z + s * u.y, t * u.y * u.z - s * u.x, t * u.z * u.z + c
    );
}
precision highp int;
uint uhash(uint x) {
    x ^= x >> 16u;
    x *= 0x7feb352du;
    x ^= x >> 15u;
    x *= 0x846ca68bu;
    x ^= x >> 16u;
    return x;
}
float uhashUnit(uint h) {
    return float(h >> 8u) * (1.0 / 16777216.0);
}
uint uhash3(uvec3 q) {
    return uhash(q.x ^ uhash(q.y + 0x9e3779b9u) ^ uhash(q.z + 0x85ebca6bu));
}
float hash11(float p) {
    return uhashUnit(uhash(floatBitsToUint(p) + 0x9e3779b9u));
}
float hash13(vec3 p) {
    return uhashUnit(uhash3(floatBitsToUint(p)));
}
float hashCell(ivec3 c) {
    return uhashUnit(uhash3(uvec3(c)));
}
void hashCellCube(ivec3 a, ivec3 b, out vec4 lo, out vec4 hi) {
    uvec3 ua = uvec3(a);
    uvec3 ub = uvec3(b);
    uint y0 = uhash(ua.y + 0x9e3779b9u);
    uint y1 = uhash(ub.y + 0x9e3779b9u);
    uint z0 = uhash(ua.z + 0x85ebca6bu);
    uint z1 = uhash(ub.z + 0x85ebca6bu);
    lo = vec4(uhashUnit(uhash(ua.x ^ y0 ^ z0)), uhashUnit(uhash(ub.x ^ y0 ^ z0)),
              uhashUnit(uhash(ua.x ^ y1 ^ z0)), uhashUnit(uhash(ub.x ^ y1 ^ z0)));
    hi = vec4(uhashUnit(uhash(ua.x ^ y0 ^ z1)), uhashUnit(uhash(ub.x ^ y0 ^ z1)),
              uhashUnit(uhash(ua.x ^ y1 ^ z1)), uhashUnit(uhash(ub.x ^ y1 ^ z1)));
}
float vnoise3(vec3 p) {
    vec3 f = floor(p);
    ivec3 i = ivec3(f);
    vec3 t = p - f;
    vec3 w = t * t * t * (t * (t * 6.0 - 15.0) + 10.0);
    vec4 lo;
    vec4 hi;
    hashCellCube(i, i + 1, lo, hi);
    float x00 = mix(lo.x, lo.y, w.x);
    float x10 = mix(lo.z, lo.w, w.x);
    float x01 = mix(hi.x, hi.y, w.x);
    float x11 = mix(hi.z, hi.w, w.x);
    return mix(mix(x00, x10, w.y), mix(x01, x11, w.y), w.z);
}
#define FBM3_MAX_OCTAVES 6
float fbm3(vec3 p, int octaves) {
    float sum = 0.0;
    float amp = 0.5;
    float norm = 0.0;
    for (int i = 0; i < FBM3_MAX_OCTAVES; i++) {
        if (i >= octaves) break;
        sum += amp * vnoise3(p);
        norm += amp;
        p = p * 2.02 + vec3(37.13, 11.71, 53.29);
        amp *= 0.5;
    }
    return norm > 0.0 ? sum / norm : 0.0;
}
#define BH_MAX_STEPS 120
#define BH_DISC_IN 2.3
#define BH_DISC_OUT 24.0
#define BH_ESCAPE 48.0
float bhNoise3(vec3 p) {
    vec3 f = floor(p);
    vec3 t = p - f;
    t = t * t * (3.0 - 2.0 * t);
    ivec3 i = ivec3(f);
    vec4 lo;
    vec4 hi;
    hashCellCube(i, i + 1, lo, hi);
    return mix(mix(mix(lo.x, lo.y, t.x), mix(lo.z, lo.w, t.x), t.y), mix(mix(hi.x, hi.y, t.x), mix(hi.z, hi.w, t.x), t.y), t.z);
}
float bhFbm(vec3 p) {
    float s = 0.0;
    float a = 0.5;
    for (int i = 0; i < 4; i++) {
        s += a * bhNoise3(p);
        p = p * 2.03 + vec3(5.1, 1.7, 9.3);
        a *= 0.5;
    }
    return s / 0.9375;
}
float gTone;
float gWake;
vec3 gAxis;
float gArms;
vec3 neon(float t) {
    float x = fract(t + gTone) * 5.0;
    vec3 s0 = vec3(0.05, 0.30, 1.00);
    vec3 s1 = vec3(0.50, 0.08, 1.00);
    vec3 s2 = vec3(1.00, 0.06, 0.62);
    vec3 s3 = vec3(1.00, 0.42, 0.03);
    vec3 s4 = vec3(0.30, 1.00, 0.18);
    float f = smoothstep(0.0, 1.0, fract(x));
    vec3 a = x < 1.0 ? s0 : x < 2.0 ? s1 : x < 3.0 ? s2 : x < 4.0 ? s3 : s4;
    vec3 b = x < 1.0 ? s1 : x < 2.0 ? s2 : x < 3.0 ? s3 : x < 4.0 ? s4 : s0;
    return neonPal(mix(a, b, f), t + gTone);
}
float bhLine(float x, float xAlt, float sharp) {
    float fw = max(min(fwidth(x), fwidth(xAlt)), 1e-4);
    float d = abs(fract(x) - 0.5) / fw;
    float core = exp(-d * d * sharp);
    float glow = 0.10 / (1.0 + d * 0.5);
    return mix(min(fw, 1.0) * 0.5, core + glow, 1.0 - smoothstep(0.12, 0.35, fw));
}
vec3 bhStars(vec3 d, float twinkle) {
    vec3 col = vec3(0.0);
    for (int l = 0; l < 3; l++) {
        float sc = 38.0 + 46.0 * float(l);
        vec3 p = d * sc;
        vec3 c = floor(p);
        vec3 f = p - c - 0.5;
        float h = hash13(c + float(l) * 31.7);
        if (h > 0.72) {
            vec3 o = vec3(hash13(c + 1.31), hash13(c + 2.77), hash13(c + 4.13)) - 0.5;
            vec3 q = f - o * 0.55;
            float dd = dot(q, q);
            float b = (h - 0.72) / 0.28;
            b = b * b * (1.0 + twinkle * (0.5 + 0.5 * sin(uTime * 3.0 + h * 90.0)));
            vec3 tint = mix(vec3(1.0, 0.75, 0.55), vec3(0.65, 0.8, 1.0), fract(h * 13.7));
            col += tint * b * (exp(-dd * 600.0) * 5.0 + exp(-dd * 60.0) * 0.12);
        }
    }
    vec3 ax = gAxis;
    vec3 e1 = normalize(cross(ax, vec3(0.0, 1.0, 0.0)));
    vec3 e2 = cross(e1, ax);
    float th = acos(clamp(dot(d, ax), -1.0, 1.0));
    float psi = atan(dot(d, e2), dot(d, e1));
    float psiAlt = atan(-dot(d, e2), -dot(d, e1)) + 3.1415927;
    float lr = log(max(th, 1e-3));
    float neb = bhFbm(vec3(lr * 1.5, cos(psi) * 1.3, sin(psi) * 1.3) + 1.7);
    vec3 base = mix(vec3(0.10, 0.03, 0.26), vec3(0.02, 0.10, 0.30), neb);
    col += base * (0.45 + 0.8 * neb * neb) * gWake;
    col += neon(0.15 + 0.6 * neb) * smoothstep(0.55, 0.9, neb) * 0.35 * gWake;
    float arms = gArms;
    float flow = uTime * 0.15;
    for (int i = 0; i < 5; i++) {
        float fi = float(i);
        float n = arms * (1.0 + fi * 0.8) + 2.0 * fi;
        float tw = (1.6 + 0.6 * fi) * (i == 1 || i == 3 ? -1.0 : 1.0);
        float u = lr * tw * n / 6.2831853 - flow * (1.0 + 0.3 * fi);
        float x1 = u + psi * n / 6.2831853;
        float x2 = u + psiAlt * n / 6.2831853;
        float l = bhLine(x1, x2, 0.6);
        float vary = 0.4 + 0.6 * smoothstep(0.3, 0.7, bhFbm(vec3(lr * 2.0 + fi, cos(psi) * 2.0, sin(psi) * 2.0)));
        col += neon(0.2 * fi + lr * 0.25 + 0.3 * neb) * l * vary * (0.30 - 0.045 * fi) * gWake;
    }
    return col;
}
void main() {
    vec2 uv = growBirths2(view());
    vec3 ro;
    vec3 rd;
    float surge = neonSurge();
    float quiet = neonQuiet();
    float kPulse = clamp(0.15 + 0.85 * max(neonKick(), 0.7 * sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0))) + 0.5 * surge, 0.0, 1.0) * (1.0 - 0.7 * quiet);
    float kTex = mix(0.5, 1.0, neonForm());
    float kFlow = clamp(0.5 + 0.5 * neonFlow() + 0.25 * (neonWeight() - 0.5), 0.0, 1.0);
    float kBuild = clamp(0.5 + 0.5 * neonBuild() + 0.8 * surge - 0.3 * quiet, 0.0, 1.5);
    float kSpace = clamp(0.5 + 0.45 * quiet - 0.35 * surge, 0.0, 1.0);
    float glow = neonGlow();
    kPulse = clamp(kPulse + neonKnob(0), 0.0, 1.0);
    kTex = clamp(kTex + neonKnob(1), 0.0, 1.0);
    kFlow = clamp(kFlow + neonKnob(2), 0.0, 1.0);
    kBuild = clamp(kBuild + neonKnob(4), 0.0, 1.5);
    kSpace = clamp(kSpace + neonKnob(5), 0.0, 1.0);
    gTone = 0.12 + neonKeyTurn() + 0.6 * neonKnob(3);
    gWake = 0.75 + 0.4 * kBuild;
    gArms = 6.0 + 2.0 * mod(floor(SND_CUT_COUNT + 0.5), 3.0);
    camAround(uv, mix(16.0, 23.0, kSpace), CAM_SPIN_UNIT * 3.0, ro, rd);
    float wobble = 0.14 * neonChaos() * sin(uTime * 0.6);
    mat3 tilt = rotAxis(cross(ro, vec3(0.0, 1.0, 0.0)), 0.10 + wobble);
    ro = tilt * ro;
    rd = tilt * rd;
    gAxis = normalize(-ro);
    float spin = uTime * 0.57 + (0.5 + 0.5 * neonFlow()) * 3.0;
    float stepScale = clamp(96.0 / max(uSteps, 24.0), 0.75, 2.5);
    vec3 p = ro;
    vec3 v = rd;
    vec3 hc = cross(p, v);
    float h2 = dot(hc, hc);
    vec3 col = vec3(0.0);
    float trans = 1.0;
    float ring = 0.0;
    float haze = 0.0;
    bool captured = false;
    for (int i = 0; i < BH_MAX_STEPS; i++) {
        if (float(i) >= uSteps) break;
        float r = length(p);
        if (r < 1.0) {
            captured = true;
            break;
        }
        if (r > BH_ESCAPE && dot(p, v) > 0.0) break;
        float dt = clamp(0.085 * r, 0.035, 2.0) * stepScale;
        dt *= mix(0.45, 1.0, smoothstep(1.3, 2.6, r));
        vec3 acc = -1.5 * h2 * p / (r * r * r * r * r);
        vec3 pn = p + (v + acc * dt) * dt;
        v += acc * dt;
        float dr = r - 1.5;
        ring += dt * exp(-dr * dr * 60.0);
        float rr = length(p.xz);
        haze += dt * exp(-abs(p.y) * (5.5 - 3.0 * kFlow)) * (1.0 - smoothstep(BH_DISC_IN, BH_DISC_OUT, rr)) * smoothstep(BH_DISC_IN - 0.6, BH_DISC_IN + 0.8, rr);
        if (p.y * pn.y < 0.0) {
            float f = p.y / (p.y - pn.y);
            vec3 hit = mix(p, pn, f);
            float hr = length(hit.xz);
            if (hr > BH_DISC_IN * 0.85 && hr < BH_DISC_OUT * 1.1) {
                float omega = 1.6 * pow(hr, -1.5);
                float baseAng = atan(hit.z, hit.x);
                float dens = 0.0;
                float fil = 0.0;
                float hueN = 0.0;
                float lineCount = 8.5;
                for (int k = 0; k < 2; k++) {
                    float ph = fract(spin * 0.12 + 0.5 * float(k));
                    float w = 1.0 - abs(2.0 * ph - 1.0);
                    float ang = baseAng - omega * ph * 22.0 + float(k) * 2.4;
                    vec3 q = vec3(cos(ang) * 3.2, sin(ang) * 3.2, log(hr) * 4.5 + float(k) * 7.0);
                    float n = bhFbm(q);
                    float lanes = bhFbm(vec3(cos(ang) * 1.1, sin(ang) * 1.1, log(hr) * 13.0 + float(k) * 3.0));
                    dens += w * smoothstep(0.3, 0.8, n) * (0.4 + 0.6 * smoothstep(0.35, 0.65, lanes));
                    float fl = abs(fract(n * lineCount + lanes * 2.0) - 0.5);
                    fil += w * exp(-fl * mix(22.0, 40.0, kTex));
                    hueN += w * n;
                }
                float armAng = baseAng - spin * 0.25;
                float armX = log(hr) * 2.2 * gArms / 6.2831853 + armAng * gArms / 6.2831853;
                float armXAlt = log(hr) * 2.2 * gArms / 6.2831853 + (atan(-hit.z, -hit.x) + 3.1415927 - spin * 0.25) * gArms / 6.2831853;
                float armL = bhLine(armX, armXAlt, 0.5);
                dens = max(dens, 0.0) + 0.5 * armL;
                fil += armL;
                float edge = smoothstep(BH_DISC_IN * 0.85, BH_DISC_IN * 1.25, hr) * (1.0 - smoothstep(BH_DISC_OUT * 0.55, BH_DISC_OUT * 1.1, hr));
                float x = BH_DISC_IN / hr;
                float temp = max(1.55 * pow(x, 0.75) * pow(max(1.0 - sqrt(x * 0.8), 0.0), 0.25), 0.45);
                vec3 tang = normalize(vec3(-hit.z, 0.0, hit.x));
                float beta = clamp(sqrt(0.5 / hr), 0.0, 0.7);
                vec3 toEye = -normalize(v);
                float gamma = inversesqrt(1.0 - beta * beta);
                float dop = 1.0 / (gamma * (1.0 - beta * dot(tang, toEye)));
                float grav = sqrt(max(1.0 - 1.0 / hr, 0.05));
                float shift = dop * grav;
                float bright = shift * shift * shift;
                float hue = 0.1 + 1.2 * x + 0.7 * hueN + 0.15 * log(hr) - 0.3 * (shift - 1.0) + 0.2 * SND_CHORD_HUE;
                vec3 em = neon(hue) * (0.10 + 0.9 * dens + 1.6 * fil * (0.3 + 0.7 * dens));
                em *= temp * bright * 3.0 * (0.75 + 0.35 * kBuild) * glow * (1.0 - 0.5 * quiet);
                em += vec3(1.0, 0.92, 1.0) * kPulse * x * x * x * bright * (0.5 + fil) * 1.5;
                float alpha = clamp((0.25 + 0.6 * dens) * edge, 0.0, 0.9);
                col += trans * em * alpha;
                trans *= 1.0 - alpha;
                if (trans < 0.02) break;
            }
        }
        p = pn;
    }
    col += neon(0.75) * haze * 0.004 * (0.8 + 1.2 * kFlow);
    if (captured) {
        float b = sqrt(h2) / 2.6;
        float a = (abs(uv.y) + abs(uv.x) > 0.0 ? atan(uv.y, uv.x) : 0.0);
        float seg = 6.2831853 / 12.0;
        float fa = abs(mod(a + uTime * 0.04, seg) - 0.5 * seg);
        float rings = exp(-abs(fract(log(max(b, 1e-3)) * 5.0 - uTime * 0.1) - 0.5) * 22.0);
        float petal = 0.0;
        for (int i = 0; i < 3; i++) {
            float R0 = 0.3 + 0.22 * float(i);
            float pr = R0 * (1.0 + 0.25 * cos(fa * (6.0 + 2.0 * float(i))));
            petal += exp(-abs(b - pr) * 40.0);
        }
        float spokes = exp(-fa * b * 40.0) * smoothstep(0.1, 0.5, b);
        vec3 inner = neon(0.05 + b * 0.5) * rings * 0.35 + neon(0.25 + b * 0.4) * petal * 0.6 + neon(0.6) * spokes * 0.25;
        inner += vec3(0.06, 0.02, 0.16) * (0.4 + b);
        col += trans * inner * (0.5 + 0.5 * kBuild) * smoothstep(0.0, 0.4, b) * (0.7 + 0.6 * kPulse);
    }
    if (!captured) {
        col += trans * mix(neon(0.5), vec3(1.0), 0.5) * ring * (0.6 + 1.2 * kPulse) * glow;
        col += trans * bhStars(normalize(v), 0.3 + 1.5 * neonSparkle());
        float kick = neonKick() * (1.0 - quiet);
        float wave = 2.7 + (1.0 - kick) * 9.0;
        float bImpact = sqrt(h2);
        col += trans * neon(0.35 + 0.05 * wave) * exp(-abs(bImpact - wave) * 2.5) * kick * 0.9 * glow;
    }
    fragColor = vec4(neonFinish(col, 0.95), 1.0);
}`;

// Beat Realms 3D's own "arbor grove" style, as it runs on the phone.
export const uniforms = {"uSoundDrive":1,"uTime":37,"uResolution":[0,0],"uZoom":1,"uRotation":0,"uColorShift":0,"uHueRange":1,"uSat":1,"uInvert":0,"uIntensity":1,"uMirrorX":0,"uTurbulence":0,"uPalBase":0,"uPalRange":1,"uContrast":1,"uDuotone":0,"uWarp":0,"uRipple":0,"uSymmetry":6,"uKaleido":0,"uMorph":0,"uPosterize":0,"uSway":0,"uDriftX":0,"uDriftY":0,"uTile":1,"uTwist":0,"uSolarize":0,"uSpawn":0,"uFractal":0,"uFrontLayer":0,"uBackLayer":0,"uLife":0,"uBirths":[0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0],"uKnob":[0.5,0.5,0.5,0.5,0.5,0.5],"uSteps":96,"uCamBasis":[1,0,0,0,1,0,0,0,1],"uCamFocal":1.6,"uCamTravel":37,"uCamDolly":0,"uPalLutMix":0,"uPalLutRow":0.5,"uPalStops":[0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0],"uPalStopCount":0,"uSceneGrade":[0,0,0,0]};
export const frag = `precision highp float;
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
#define ARB_MAX_LEVELS 9
#define ARB_TAU 6.2831853
struct ArborHit {
    float d;
    float level;
    float along;
    float path;
    float tip;
    vec4 mat;
};
ArborHit arbHit(float d) {
    return ArborHit(d, 0.0, 0.0, 0.0, 0.0, vec4(0.0));
}
ArborHit arbNear(ArborHit a, ArborHit b) {
    if (b.d < a.d) return b;
    return a;
}
struct ArborForm {
    float arms;
    float tilt;
    float bend;
    float twist;
    float ratio;
    float len;
    float girth;
    float taper;
};
struct ArborForm2 {
    vec2 spread;
    vec2 ratio;
    float lean;
    float jitter;
    float len;
    float girth;
    float taper;
};
float arbLimb3(vec3 p, float h, float r0, float r1, out float along) {
    along = clamp(p.y / max(h, 1e-4), 0.0, 1.0);
    return length(vec3(p.x, p.y - along * h, p.z)) - mix(r0, r1, along);
}
float arbLimb2(vec2 p, float h, float r0, float r1, out float along) {
    along = clamp(p.y / max(h, 1e-4), 0.0, 1.0);
    return length(vec2(p.x, p.y - along * h)) - mix(r0, r1, along);
}
ArborHit arborTree(vec3 p, ArborForm f, float grow) {
    float s = 1.0;
    float r = f.girth * f.len;
    float best = 1e9;
    float path = 0.0;
    float tipD = 1e9;
    vec3 tipP = p;
    float tipS = 1.0;
    vec3 g = vec3(0.0, -1.0, 0.0);
    mat2 tiltM = rot2(-f.tilt);
    mat2 twistM = rot2(f.twist);
    ArborHit hit = arbHit(1e9);
    for (int i = 0; i <= ARB_MAX_LEVELS; i++) {
        float fill = clamp(grow - float(i), 0.0, 1.0);
        if (fill <= 0.0) break;
        if (i > 0) {
            p.y -= f.len;
            if (f.arms < 2.5) {
                float side = step(0.0, p.x);
                path = path * 2.0 + side;
                float m = 2.0 * side - 1.0;
                p.x *= m;
                g.x *= m;
            } else {
                float w = ARB_TAU / f.arms;
                float a = (abs(p.z) + abs(p.x) > 0.0 ? atan(p.z, p.x) : 0.0) + 0.5 * w;
                float k = floor(a / w);
                path = path * f.arms + mod(k, f.arms);
                a -= (k + 0.5) * w;
                p.xz = length(p.xz) * vec2(cos(a), sin(a));
                float c = cos(k * w);
                float sn = sin(k * w);
                g.xz = vec2(c * g.x + sn * g.z, c * g.z - sn * g.x);
            }
            p.xy = tiltM * p.xy;
            g.xy = tiltM * g.xy;
            p.xz = twistM * p.xz;
            g.xz = twistM * g.xz;
            float gl = length(g.xz);
            if (f.bend != 0.0 && gl > 1e-4) {
                vec2 h = g.xz / gl;
                float beta = f.bend * gl;
                float cb = cos(beta);
                float sb = sin(beta);
                float pa = dot(p.xz, h);
                vec2 pr = p.xz - pa * h;
                p = vec3(pr.x + (cb * pa - sb * p.y) * h.x, sb * pa + cb * p.y, pr.y + (cb * pa - sb * p.y) * h.y);
                float ga = dot(g.xz, h);
                vec2 gr = g.xz - ga * h;
                g = vec3(gr.x + (cb * ga - sb * g.y) * h.x, sb * ga + cb * g.y, gr.y + (cb * ga - sb * g.y) * h.y);
            }
            p /= f.ratio;
            s *= f.ratio;
        }
        float h = f.len * fill;
        float al;
        float d = arbLimb3(p, h, r, r * f.taper, al) * s;
        if (d < best) {
            best = d;
            hit.level = float(i);
            hit.along = al;
        }
        tipP = p - vec3(0.0, h, 0.0);
        tipS = s;
    }
    tipD = length(tipP) * tipS;
    hit.d = best;
    hit.path = path;
    hit.tip = tipD;
    return hit;
}
ArborHit arborTree2(vec2 p, ArborForm2 f, float grow, float seed) {
    float s = 1.0;
    float r = f.girth * f.len;
    float best = 1e9;
    float path = 0.0;
    float tipD = 1e9;
    ArborHit hit = arbHit(1e9);
    for (int i = 0; i <= ARB_MAX_LEVELS; i++) {
        float fill = clamp(grow - float(i), 0.0, 1.0);
        if (fill <= 0.0) break;
        if (i > 0) {
            p.y -= f.len;
            float lean = f.lean + f.jitter * (hash11(seed + path * 0.7123 + float(i) * 3.1) - 0.5);
            p = rot2(-lean) * p;
            float side = step(0.0, p.x);
            p.x = abs(p.x);
            p = rot2(-mix(f.spread.y, f.spread.x, side)) * p;
            float k = mix(f.ratio.y, f.ratio.x, side);
            p /= k;
            s *= k;
            path = path * 2.0 + side;
        }
        float h = f.len * fill;
        float al;
        float d = arbLimb2(p, h, r, r * f.taper, al) * s;
        if (d < best) {
            best = d;
            hit.level = float(i);
            hit.along = al;
        }
        tipD = length(p - vec2(0.0, h)) * s;
    }
    hit.d = best;
    hit.path = path;
    hit.tip = tipD;
    return hit;
}
ArborHit arborDendrite2(vec2 p, float side, float mainRatio, float sideRatio, float len, float girth, float grow) {
    float s = 1.0;
    float r = girth * len;
    float best = 1e9;
    float path = 0.0;
    float tipD = 1e9;
    ArborHit hit = arbHit(1e9);
    for (int i = 0; i <= ARB_MAX_LEVELS; i++) {
        float fill = clamp(grow - float(i), 0.0, 1.0);
        if (fill <= 0.0) break;
        if (i > 0) {
            p.y -= len;
            p.x = abs(p.x);
            float k = mainRatio;
            float branch = 0.0;
            if (atan(p.x, p.y) > 0.5 * side) {
                p = rot2(-side) * p;
                k = sideRatio;
                branch = 1.0;
            }
            p /= k;
            s *= k;
            path = path * 2.0 + branch;
        }
        float h = len * fill;
        float al;
        float d = arbLimb2(p, h, r, r * 0.8, al) * s;
        if (d < best) {
            best = d;
            hit.level = float(i);
            hit.along = al;
        }
        tipD = length(p - vec2(0.0, h)) * s;
    }
    hit.d = best;
    hit.path = path;
    hit.tip = tipD;
    return hit;
}
vec2 arbView() {
    vec2 uv = vUv * 2.0 - 1.0;
    uv.x *= uResolution.x / uResolution.y;
    if (uMirrorX > 0.5) uv.x = abs(uv.x);
    if (uKaleido > 0.5 && uSymmetry >= 2.0) {
        float ang = (abs(uv.y) + abs(uv.x) > 0.0 ? atan(uv.y, uv.x) : 0.0);
        float rad = length(uv);
        float seg = 6.2831853 / uSymmetry;
        ang = abs(mod(ang, seg) - seg * 0.5);
        uv = vec2(cos(ang), sin(ang)) * rad;
    }
    float a = uRotation + uSway * 0.35 * sin(uTime * 0.7);
    uv = mat2(cos(a), -sin(a), sin(a), cos(a)) * uv;
    vec2 driftPhase = fract(vec2(uDriftX, uDriftY) * uTime * 0.025 + 0.25);
    uv += 1.0 - 2.0 * abs(2.0 * driftPhase - 1.0);
    float z = uZoom;
    uv /= max(z, 0.05);
    if (uTile > 1.01) {
        uv = 1.0 - abs(mod(uv * uTile * 0.5 + 1.0, 4.0) - 2.0);
    }
    if (uRipple > 0.001) {
        float r = length(uv);
        uv *= 1.0 + uRipple * 0.15 * sin(r * 14.0 - uTime * 3.0 + sndShaped(SND_LOW) * 4.0);
    }
    return uv;
}
float arbKnob(int i) {
    return clamp(uKnob[i], 0.0, 1.0) - 0.5;
}
float arbMidBow() {
    return 0.08 * sndShaped(SND_MIDDLE) * clamp(SND_DRIVE, 0.0, 1.0);
}
float arbMorph() {
    return clamp(uMorph, 0.0, 1.0);
}
float arbChaos() {
    return clamp(uTurbulence, 0.0, 1.5) + clamp(uWarp, 0.0, 1.0);
}
float arbLevels(float full, float extra) {
    float n = full + extra * arbMorph();
    n -= uSteps < 80.0 ? 2.0 : (uSteps < 104.0 ? 1.0 : 0.0);
    return clamp(n, 1.0, float(ARB_MAX_LEVELS) + 1.0);
}
float arbLevels2(float full, float extra) {
    return clamp(full + extra * arbMorph(), 1.0, float(ARB_MAX_LEVELS) + 1.0);
}
struct ArborIn {
    float levels;
    float chaos;
    float twist;
    float girth;
    float density;
    float spread;
    float bend;
    float flow;
    float scale;
    float reach;
    float glow;
    float emit;
    float tone;
};
ArborIn arborIn() {
    float kTex = 2.0 * arbKnob(1);
    float kFlow = 2.0 * arbKnob(2);
    float kSpace = 2.0 * arbKnob(5);
    ArborIn n;
    n.levels = arbMorph();
    n.chaos = clamp(0.5 * arbChaos() + 0.125 * kFlow, -1.0, 1.0);
    n.twist = clamp(uTwist, -1.0, 1.0);
    n.girth = kTex;
    n.density = kTex;
    n.spread = kFlow;
    n.bend = kFlow;
    n.flow = kFlow;
    n.scale = kSpace;
    n.reach = kSpace;
    n.glow = 2.0 * arbKnob(4);
    n.emit = 2.0 * arbKnob(0);
    n.tone = 2.0 * arbKnob(3);
    return n;
}
float arbSpan(float n, float rest, float lo, float hi) {
    return rest + n * (n < 0.0 ? rest - lo : hi - rest);
}
ArborForm arborShape(ArborForm f, ArborIn n) {
    f.tilt *= arbSpan(n.spread, 1.0, 0.8, 1.25);
    f.bend += arbSpan(n.bend, 0.0, -0.12, 0.12);
    f.twist += arbSpan(n.twist, 0.0, -0.6, 0.6);
    f.len *= arbSpan(n.scale, 1.0, 0.92, 1.08);
    f.girth *= arbSpan(n.girth, 1.0, 0.75, 1.25);
    return f;
}
ArborForm2 arborShape2(ArborForm2 f, ArborIn n) {
    f.spread *= arbSpan(n.spread, 1.0, 0.8, 1.25);
    f.lean += arbSpan(n.twist, 0.0, -0.15, 0.15);
    f.len *= arbSpan(n.scale, 1.0, 0.92, 1.08);
    f.girth *= arbSpan(n.girth, 1.0, 0.75, 1.25);
    return f;
}
float arbBranchHash(float path, float level, float seed) {
    return hash11(path * 0.6180339 + level * 17.13 + seed);
}
float arbStepAO(float used, float budget) {
    return clamp(1.0 - used / max(budget, 1.0) * 1.3, 0.2, 1.0);
}
vec3 arbLight(vec3 n, vec3 rd, vec3 l, float wrap, float shine) {
    float diff = clamp((dot(n, l) + wrap) / (1.0 + wrap), 0.0, 1.0);
    float rim = pow(1.0 - clamp(dot(n, -rd), 0.0, 1.0), 3.0);
    float spec = pow(max(dot(reflect(rd, n), l), 0.0), shine);
    return vec3(diff, rim, spec);
}
float arbInk(float d, float px) {
    return 1.0 - smoothstep(-px, px, d);
}
#define GR_MAX_STEPS 120
#define GR_FAR 42.0
#define GR_HILL -1.9
#define GR_ORBIT 9.5
#define GR_SHEAR_TOP 5.0
#define GR_LEAN_MAX 0.024
#define GR_BOUND_Y 2.3
#define GR_BOUND_R 4.8
ArborForm gF;
float gGrow;
float gLean;
vec2 gWind;
float gPad;
float gTreeY;
vec3 gSun;
ArborForm2 gFar;
float groundH(vec2 xz) {
    return GR_HILL + 0.75 * exp(-dot(xz, xz) * 0.05) + 0.12 * sin(xz.x * 0.45 + 0.4) * sin(xz.y * 0.5 + 1.1);
}
float ridgeEl(float az) {
    return 0.035 + 0.03 * sin(az * 3.0 + 1.0) + 0.015 * sin(az * 7.0 + 0.3);
}
ArborHit treeD(vec3 p) {
    vec3 q = p - vec3(0.0, gTreeY, 0.0);
    float bound = length(q - vec3(0.0, GR_BOUND_Y, 0.0)) - GR_BOUND_R;
    if (bound > 0.5) {
        ArborHit far = arbHit(bound);
        far.mat.x = 1.0;
        return far;
    }
    float h = clamp(q.y, 0.0, GR_SHEAR_TOP);
    q.xz -= gWind * (gLean * h * h);
    float lip = 1.0 + 2.0 * abs(gLean) * GR_SHEAR_TOP;
    ArborHit hit = arborTree(q, gF, gGrow);
    float bark = hit.d;
    float pad = hit.tip - gPad * (0.7 + 0.6 * arbBranchHash(hit.path, 0.0, 3.0));
    hit.mat.x = pad < bark ? 2.0 : 1.0;
    hit.d = min(bark, pad) / lip;
    return hit;
}
ArborHit arborMap(vec3 p) {
    float g = (p.y - groundH(p.xz)) * 0.95;
    ArborHit tr = treeD(p);
    if (g < tr.d) tr.mat.x = 0.0;
    tr.d = min(g, tr.d);
    return tr;
}
ArborHit arborGrow(vec3 p) {
    bool idle = growIdle();
    float k = 1.0;
    vec3 q = p;
    float reach = 0.0;
    if (!idle) {
        growFrame();
        k = growOpen(p, 0.18);
        vec3 c = growCentre();
        q = c + growOpened(p - c, k);
        reach = growFractalReach(0.2);
    }
    int n = (idle && !(uLife > 0.0)) ? 1 : 6;
    ArborHit h;
    for (int i = min(int(uSpawn), 0); i < n; i++) {
        if (i < 0 || (i > 0 && i < 3 && (idle || (i == 1 && !(uSpawn > 0.0)) || (i == 2 && !(reach > 0.0)))) || (i > 2 && !growBorn(i - 3))) continue;
        ArborHit c = arborMap(i == 0 ? q : (i == 1 ? q - growSpawnShift(vec3(0.0, 0.0, 1.0), 1.0) : (i == 2 ? growChildSpace(q, 3.0, 2.0) : growBirthAt(i - 3, p))));
        if (i == 0) {
            h = c;
            continue;
        }
        if (i == 2) c.d = growFractalChild(c.d / 3.0, h.d, reach);
        if (i > 2) c.d = growBirthDist(c.d);
        else if (gGrowSet) c.d = growClearEye(c.d, p, 0.6);
        if (c.d < h.d) h = c;
    }
    if (!idle) h.d *= gGrowAround ? k : min(k, 1.0);
    return h;
}
#define ARBOR_GROW(p, F) arborGrow(p)
ArborHit arborField(vec3 p) {
    return ARBOR_GROW(p, arborMap);
}
vec3 arborNormal(vec3 p, float eps) {
    vec2 k = vec2(1.0, -1.0);
    return normalize(k.xyy * arborField(p + k.xyy * eps).d + k.yyx * arborField(p + k.yyx * eps).d
                   + k.yxy * arborField(p + k.yxy * eps).d + k.xxx * arborField(p + k.xxx * eps).d);
}
vec3 skyCol(vec3 rd, float hue, float swell, float halo, float t) {
    float el = rd.y;
    float toSun = max(dot(rd, gSun), 0.0);
    vec3 horizon = mix(pal(hue + 0.02) * 1.15, vec3(1.0, 0.52, 0.24), 0.35);
    vec3 dusk = mix(pal(hue + 0.30) * 0.55, vec3(0.50, 0.20, 0.32), 0.35);
    vec3 night = pal(hue + 0.62) * 0.05 + vec3(0.02, 0.018, 0.06);
    vec3 low = mix(dusk * 0.7, horizon, 0.35 + 0.65 * toSun * toSun);
    vec3 col = mix(low, dusk, smoothstep(-0.02, 0.30, el));
    col = mix(col, night, smoothstep(0.18, 0.85, el));
    vec3 sunCol = mix(pal(hue + 0.05), vec3(1.0, 0.85, 0.6), 0.55);
    float ang = sqrt(max(2.0 * (1.0 - dot(rd, gSun)), 0.0));
    col += sunCol * (1.0 - smoothstep(0.034, 0.040, ang)) * 0.8;
    col += horizon * exp(-ang * (5.0 - 1.3 * swell)) * (0.30 + 0.12 * swell) * halo;
    vec3 sp = rd * 150.0;
    float s = hashCell(ivec3(floor(sp)));
    float star = (1.0 - smoothstep(0.0, 0.3, length(fract(sp) - 0.5))) * step(0.993, s);
    star *= smoothstep(0.15, 0.6, el) * (0.6 + 0.4 * sin(t * (1.0 + 3.0 * s) + s * 400.0));
    col += vec3(0.85, 0.85, 1.0) * star * 0.7;
    return col;
}
float farTree(float az, float el, float az0, float scale, float seed, float px, float lean, float jitter) {
    float da = az - az0;
    da -= ARB_TAU * floor(da / ARB_TAU + 0.5);
    vec2 q = vec2(da, el - ridgeEl(az0) + 0.004) / scale;
    if (abs(q.x) > 1.8 || q.y < -0.1 || q.y > 1.9) return 0.0;
    ArborForm2 f = gFar;
    f.lean += lean;
    f.jitter = jitter;
    float d = arborTree2(q, f, arbLevels2(7.0, 1.0), seed).d * scale;
    return arbInk(d, px);
}
vec3 backdrop(vec3 rd, float hue, float swell, float halo, float t, float px, float lean, float jitter) {
    vec3 col = skyCol(rd, hue, swell, halo, t);
    float az = atan(rd.z, rd.x);
    float el = rd.y;
    if (el < 0.14) {
        vec3 haze = mix(col, pal(hue + 0.45) * 0.18 + vec3(0.05, 0.02, 0.04), 0.62);
        col = mix(col, haze, arbInk(el - ridgeEl(az), px));
        float sunAz = atan(gSun.z, gSun.x);
        float ft = farTree(az, el, sunAz + 0.30, 0.055, 3.0, px, lean * 0.6, jitter + 0.1);
        ft = max(ft, farTree(az, el, sunAz + 2.70, 0.045, 7.0, px, lean * 0.5, jitter + 0.1));
        ft = max(ft, farTree(az, el, sunAz - 2.20, 0.040, 13.0, px, lean * 0.5, jitter + 0.1));
        col = mix(col, haze * 0.8, ft);
    }
    return col;
}
void main() {
    vec2 uv = arbView();
    float t = uTime;
    float energy = uIntensity;
    ArborIn N = arborIn();
    float chaos = arbSpan(N.chaos, 0.0, 0.0, 2.0);
    float kickK = arbSpan(N.emit, 1.0, 0.2, 1.8);
    float gustRate = arbSpan(N.flow, 1.0, 0.6, 1.4);
    float gustAmp = arbSpan(N.flow, 0.45, 0.3, 0.6);
    gPad = arbSpan(N.density, 0.10, 0.04, 0.16);
    float hue = arbSpan(N.tone, 0.0, -0.05, 0.05);
    float halo = arbSpan(N.glow, 1.0, 0.3, 1.7);
    float fogK = arbSpan(N.reach, 0.032, 0.0128, 0.0512);
    gFar = arborShape2(ArborForm2(vec2(0.50, 0.44), vec2(0.70, 0.66), 0.0, 0.0, 0.40, 0.09, 0.70), N);
    float swell = clamp(SND_LEVEL, 0.0, 1.5);
    float bass = clamp(SND_BASS_PRESENCE, 0.0, 1.5) * energy;
    float kick = clamp(SND_KICK_ENV, 0.0, 1.0) * energy * kickK;
    float air = clamp(sndSpectrum(0.93), 0.0, 1.0) * energy;
    float gust = 0.55 + gustAmp * sin(t * 1.25 * gustRate) * sin(t * 0.53 * gustRate + 1.0);
    float flutter = chaos * 0.35 * sin(t * 4.1) * sin(t * 2.7 + 1.3);
    float lean = (0.15 + 0.9 * bass) * (gust - 0.35) + 0.12 * sin(t * 0.37) + flutter + 0.35 * kick;
    lean = clamp(lean, -1.0, 1.0);
    gLean = GR_LEAN_MAX * lean;
    float windA = 0.6 + 0.4 * sin(t * 0.05);
    gWind = vec2(cos(windA), sin(windA));
    gGrow = arbLevels(8.0, 1.0);
    float twist = 2.25 + 0.07 * lean + chaos * 0.12 * sin(t * 3.1 + 0.4);
    gF = arborShape(ArborForm(2.0, 0.50, 0.05 + 0.02 * lean + arbMidBow(), twist, 0.72, 1.15, 0.085, 0.72), N);
    gTreeY = groundH(vec2(0.0)) - 0.05;
    float sunAz = -1.2;
    gSun = normalize(vec3(cos(sunAz), 0.10, sin(sunAz)));
    float lean2 = (0.006 + 0.04 * bass) * (gust - 0.35) + 0.010 * sin(t * 0.37) + 0.07 * flutter;
    float jitter2 = 0.20 + 0.45 * chaos;
    vec3 ro;
    vec3 rd;
    camAround(uv, GR_ORBIT, 2.0 * CAM_SPIN_UNIT, ro, rd);
    ro.y = max(ro.y, groundH(ro.xz) + 0.5);
    float px = max(length(fwidth(rd)), 1e-4);
    float tm = 0.05;
    float hitT = -1.0;
    float used = 0.0;
    float hitMat = 0.0;
    float hitLevel = 0.0;
    float hitPath = 0.0;
    for (int i = 0; i < GR_MAX_STEPS; i++) {
        if (float(i) >= uSteps) break;
        used = float(i);
        ArborHit h = arborField(ro + rd * tm);
        float d = h.d;
        if (d < 0.0005 + 0.0008 * tm) {
            hitT = tm;
            hitMat = h.mat.x;
            hitLevel = h.level;
            hitPath = h.path;
            break;
        }
        tm += d * 0.8;
        if (tm > GR_FAR) break;
    }
    vec3 col;
    if (hitT > 0.0) {
        vec3 p = ro + rd * hitT;
        vec3 n = arborNormal(p, 0.0012 * hitT + 0.0006);
        float ao = arbStepAO(used, uSteps);
        vec3 horizon = mix(pal(hue + 0.02) * 1.15, vec3(1.0, 0.52, 0.24), 0.35);
        vec3 dusk = mix(pal(hue + 0.30) * 0.55, vec3(0.50, 0.20, 0.32), 0.35);
        vec3 sunCol = mix(pal(hue + 0.05), vec3(1.0, 0.85, 0.6), 0.55);
        vec3 ink = vec3(0.025, 0.018, 0.04);
        float intoSun = max(dot(rd, gSun), 0.0);
        float backlit = intoSun * intoSun;
        vec3 lit = arbLight(n, rd, gSun, 0.35, 16.0);
        float skyLight = 0.5 + 0.5 * n.y;
        if (hitMat < 0.5) {
            vec3 grass = mix(ink, pal(hue + 0.35) * 0.08, 0.5);
            col = grass * (0.6 + 0.6 * skyLight) * ao + horizon * lit.x * 0.10 * (1.0 - backlit);
            col += horizon * lit.y * 0.12 * backlit;
        } else {
            vec3 base = hitMat > 1.5 ? mix(ink, pal(hue + 0.30) * 0.22 + vec3(0.03, 0.05, 0.02), 0.6) : ink * 1.4;
            col = base * (0.5 + 0.8 * skyLight) * ao;
            col += base * dusk * 0.6 * skyLight * ao;
            col += sunCol * base * 3.0 * lit.x * (1.0 - backlit) * ao;
            col += horizon * lit.y * (0.15 + 0.55 * backlit);
            if (hitMat > 1.5) col += horizon * 0.25 * backlit * pow(max(dot(-n, gSun), 0.0), 2.0) * 0.6;
            float outer = step(gGrow - 2.5, hitLevel) * step(1.5, hitMat);
            float pick = step(0.55, arbBranchHash(hitPath, 1.0, 9.0));
            float tw = 0.5 + 0.5 * sin(t * 7.0 + arbBranchHash(hitPath, 2.0, 5.0) * 40.0);
            float sunSide = smoothstep(0.0, 0.5, dot(n, gSun));
            col += sunCol * outer * pick * tw * sunSide * air * 0.9;
        }
        vec3 fogCol = skyCol(normalize(vec3(rd.x, 0.02, rd.z)), hue, swell, halo, t);
        fogCol = mix(fogCol, pal(hue + 0.45) * 0.18 + vec3(0.05, 0.02, 0.04), 0.45);
        col = mix(col, fogCol, 1.0 - exp(-hitT * fogK));
    } else {
        col = backdrop(rd, hue, swell, halo, t, px, lean2, jitter2);
    }
    col *= 0.9 + 0.12 * swell;
    col *= 0.78 + 0.22 * (1.0 - smoothstep(0.5, 2.2, length(uv)));
    fragColor = vec4(grade(col), 1.0);
}`;

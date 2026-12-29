// Beat Realms 3D's own "opal ribbon" style, as it runs on the phone.
export const uniforms = {"uSoundDrive":1,"uTime":37,"uSceneView":[0,0,0,0],"uSceneRotation":[0,0,0,0],"uSceneViewMotion":[0,0,0,0],"uZoom":1,"uColorShift":0,"uHueRange":1,"uSat":1,"uInvert":0,"uIntensity":1,"uMirrorX":0,"uTurbulence":0,"uPalBase":0,"uPalRange":1,"uContrast":1,"uDuotone":0,"uWarp":0,"uRipple":0,"uMorph":0,"uPosterize":0,"uTile":1,"uTwist":0,"uTwistCentre":[0,0],"uTwistBend":0,"uSolarize":0,"uLife":0,"uBirths":[0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0],"uKnob":[0.5,0.5,0.5,0.5,0.5,0.5],"uSteps":96,"uCamPos":[0,0,37],"uCamBasis":[1,0,0,0,1,0,0,0,1],"uCamFocal":1.6,"uPalLutMix":0,"uPalLutRow":0.5,"uPalStops":[0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0],"uPalStopCount":0,"uSceneGrade":[0,0,0,0]};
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
#define OPAL_TAU 6.2831853
#define OPAL_MAX_STEPS 100
#define OPAL_STEPS (min(uSteps * 0.78, float(OPAL_MAX_STEPS)))
#define OPAL_HITS 4
#define OPAL_PERIOD 16.0
#define OPAL_RATE(k) (OPAL_TAU * float(k) / 7100.0)
float gOpalForm;
float gOpalFlow;
float gOpalChaos;
float gOpalSwell;
float gOpalFar;
float gOpalBands;
float gOpalLines;
float gOpalTone;
float gOpalStride;
vec3 gOpalPal0;
vec3 gOpalPal1;
vec3 gOpalPal2;
vec3 gOpalPal3;
vec3 gOpalPal4;
mat2 opalRot(float a) {
    float c = cos(a);
    float s = sin(a);
    return mat2(c, -s, s, c);
}
float opalSmin(float a, float b, float k) {
    float h = max(k - abs(a - b), 0.0) / k;
    return min(a, b) - h * h * k * 0.25;
}
float opalHash(vec2 c) {
    return fract(sin(dot(c, vec2(127.1, 311.7))) * 43758.5453);
}
vec3 opalCol(float t) {
    float x = 4.0 * abs(2.0 * fract(0.5 * t) - 1.0);
    vec3 c = mix(gOpalPal0, gOpalPal1, smoothstep(0.0, 1.0, clamp(x, 0.0, 1.0)));
    c = mix(c, gOpalPal2, smoothstep(0.0, 1.0, clamp(x - 1.0, 0.0, 1.0)));
    c = mix(c, gOpalPal3, smoothstep(0.0, 1.0, clamp(x - 2.0, 0.0, 1.0)));
    return mix(c, gOpalPal4, smoothstep(0.0, 1.0, clamp(x - 3.0, 0.0, 1.0)));
}
void opalSetup() {
    gOpalForm = neonForm();
    gOpalFlow = clamp(neonFlow() + 0.5 * neonKnob(2), 0.0, 1.0);
    gOpalChaos = neonChaos();
    gOpalFar = 11.0 * (1.0 + 0.4 * neonKnob(5));
    gOpalBands = 1.6 * (1.0 + 0.8 * neonKnob(4));
    gOpalLines = 0.6 * (1.0 + neonKnob(1));
    gOpalTone = 0.6 * neonKnob(3);
    gOpalStride = 0.85;
    float drive = clamp(SND_DRIVE, 0.0, 1.0);
    gOpalSwell = sndShaped(SND_LOW) * drive;
    gOpalPal0 = pal(0.0);
    gOpalPal1 = pal(0.25);
    gOpalPal2 = pal(0.5);
    gOpalPal3 = pal(0.75);
    gOpalPal4 = pal(1.0);
}
vec3 opalBend(vec3 p) {
    float zc = p.z * (OPAL_TAU / OPAL_PERIOD);
    p.xy = opalRot(gOpalFlow * 0.9 * sin(zc + 0.6 * p.y + uTime * OPAL_RATE(150))) * p.xy;
    p.x += 0.5 * min(gOpalFlow + 0.3 * gOpalSwell, 1.0) * sin(2.0 * zc + 1.1 * p.y + uTime * OPAL_RATE(210));
    p.y += gOpalFlow * 0.4 * sin(zc + 1.3 * p.x);
    return p;
}
float opalDither() {
    vec2 f = gl_FragCoord.xy;
    return fract(52.9829189 * fract(dot(f, vec2(0.06711056, 0.00583715))));
}
vec4 opalFinish(vec3 col, float exposure) {
    col *= exposure * neonGlow() * (1.0 + 0.5 * neonKnob(0));
    col = max(mix(vec3(dot(col, vec3(0.299, 0.587, 0.114))), col, 1.2), 0.0);
    col = grade(neonAces(col));
    if (any(isnan(col)) || any(isinf(col))) col = vec3(0.0);
    return vec4(col, 1.0);
}
vec2 opalMap(vec3 p) {
    float off = dot(p.xy, p.xy);
    p.xy = opalRot(0.3926991 * p.z) * p.xy;
    p.xy *= p.x < 0.0 ? -1.0 : 1.0;
    float a = (abs(p.y) + abs(p.x) > 0.0 ? atan(p.y, p.x) : 0.0);
    vec2 q = vec2(p.x - 1.3, p.y);
    q = opalRot(0.3926991 * p.z) * q;
    float wide = mix(0.65, 0.0, gOpalForm);
    float band = length(vec2(max(abs(q.x) - wide, 0.0), q.y)) - 0.05;
    float pipe = abs(length(p.xy) - 1.3) - 0.05;
    float d = mix(band, pipe, smoothstep(0.5, 1.0, gOpalForm));
    d /= sqrt(1.0 + 0.6 * off);
    return vec2(d, mix(6.0 * q.x, 12.0 * a / OPAL_TAU, smoothstep(0.5, 1.0, gOpalForm)) + 0.5);
}
vec2 opalField(vec3 p) {
    vec3 q = opalBend(p);
    vec2 m = vec2(0.0);
    for (int i = min(int(uLife), 0); i < 4; i++) {
        if (i > 0 && !growBorn(i - 1)) continue;
        vec2 c = opalMap(i == 0 ? q : opalBend(growBirthAt(i - 1, p)));
        if (i == 0) {
            m = c;
            continue;
        }
        c.x = growBirthDist(c.x);
        if (abs(c.x) < abs(m.x)) m = c;
    }
    if (gOpalChaos != 0.0) {
        vec3 s = sin(q * 5.0 + uTime * OPAL_RATE(1700) + vec3(0.0, 2.1, 4.2));
        m.x += gOpalChaos * 0.035 * (s.x * s.y + s.z);
    }
    return m;
}
vec3 opalNormal(vec3 p, vec3 rd, float eps) {
    vec2 e = vec2(1.0, -1.0) * eps;
    vec3 g = e.xyy * opalField(p + e.xyy).x + e.yyx * opalField(p + e.yyx).x +
        e.yxy * opalField(p + e.yxy).x + e.xxx * opalField(p + e.xxx).x;
    float l = length(g);
    return l > 1.0e-9 ? g / l : -rd;
}
vec3 opalSkin(vec3 p, vec3 rd, float skin, float eps) {
    vec3 n = opalNormal(p, rd, eps);
    if (dot(n, rd) > 0.0) n = -n;
    float ndv = clamp(-dot(n, rd), 0.0, 1.0);
    float rim = 1.0 - ndv;
    vec3 r = reflect(rd, n);
    float film = gOpalTone + gOpalBands * rim * rim + 0.3 * r.y + 0.15 * skin;
    vec3 col = opalCol(film) * (0.1 + 1.3 * rim * rim);
    float rim3 = rim * rim * rim;
    col += opalCol(film + 0.45) * 1.6 * rim3 * rim3;
    float spec = pow(clamp(dot(r, normalize(vec3(0.45, 0.8, -0.35))), 0.0, 1.0), 60.0);
    col += mix(vec3(1.0), opalCol(film + 0.2), 0.35) * spec;
    float c = fract(skin) - 0.5;
    col += opalCol(film + 0.3) * gOpalLines * 0.0025 / (c * c + 0.0025) * (0.25 + 0.75 * rim);
    return col;
}
vec3 opalTrace(vec3 ro, vec3 rd) {
    float n = OPAL_STEPS;
    vec3 acc = vec3(0.0);
    float through = 1.0;
    float halo = 0.0;
    float t = 0.05 + 0.1 * opalDither();
    int hits = 0;
    for (int i = 0; i < OPAL_MAX_STEPS; i++) {
        if (float(i) >= n || t > gOpalFar) break;
        vec3 p = ro + rd * t;
        vec2 m = opalField(p);
        float d = abs(m.x);
        float eps = 0.0025 * (1.0 + t);
        float air = exp(-2.2 * t / gOpalFar);
        halo += air * 0.012 / (1.0 + 60.0 * d * d);
        if (d < eps) {
            acc += opalSkin(p, rd, m.y, eps) * through * air * smoothstep(0.1, 0.8, t);
            through *= 0.6;
            hits++;
            if (hits >= OPAL_HITS) break;
            t += 6.0 * eps;
        } else {
            t += max(d * gOpalStride, 0.25 * eps);
        }
    }
    return acc + opalCol(gOpalTone + 0.5) * halo;
}
void main() {
    vec2 uv = view();
    opalSetup();
    gOpalStride = 0.8;
    vec3 ro;
    vec3 rd;
    camFly(uv, ro, rd);
    ro.z = mod(ro.z, OPAL_PERIOD);
    fragColor = opalFinish(opalTrace(ro, rd), 1.3);
}`;

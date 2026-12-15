#pragma once
#include <cstdint>

namespace geode::viz {

// The uniform names the per-frame uploads of ShaderScene, CompositePass, and the UI blur passes write,
// interned as ids at compile time. UniformCache::loc(Uniform) resolves each name against its program once and
// then reads a slot, so a frame never hashes a name. A new per-frame uniform is one X() line in its group here.
#define GEODE_FRAME_UNIFORMS(X) \
    X(uBackLayer) \
    X(uBassRel) \
    X(uBirths) \
    X(uBlendMode) \
    X(uBloom) \
    X(uBright) \
    X(uCamBasis) \
    X(uCamDolly) \
    X(uCamFlat) \
    X(uCamFocal) \
    X(uCamPos) \
    X(uCamRoll) \
    X(uCamTiltCS) \
    X(uCamTravel) \
    X(uColorShift) \
    X(uContrast) \
    X(uDither) \
    X(uDriftX) \
    X(uDriftY) \
    X(uDuotone) \
    X(uEscapeColor) \
    X(uField) \
    X(uFieldGeom) \
    X(uFieldLook) \
    X(uFieldRes) \
    X(uFieldShape) \
    X(uFlow) \
    X(uFlowPhase) \
    X(uFlowTime) \
    X(uFormula) \
    X(uFxA) \
    X(uFxB) \
    X(uFxFrame) \
    X(uFxL) \
    X(uFractal) \
    X(uFrontLayer) \
    X(uGamma) \
    X(uGateA) \
    X(uGateB) \
    X(uGateL) \
    X(uGrain) \
    X(uHarmony) \
    X(uHasLayer) \
    X(uHueRange) \
    X(uHue) \
    X(uIntensity) \
    X(uInvert) \
    X(uKaleido) \
    X(uKnob) \
    X(uLayerMix) \
    X(uLife) \
    X(uMidRel) \
    X(uMirrorX) \
    X(uMorph) \
    X(uNoise) \
    X(uPalBase) \
    X(uPalLut) \
    X(uPalLutMix) \
    X(uPalLutRow) \
    X(uPalRange) \
    X(uPalSpan) \
    X(uPalTint) \
    X(uPalStopCount) \
    X(uPalStops) \
    X(uPoolLook) \
    X(uPoolRings) \
    X(uPoolView) \
    X(uPoolWakes) \
    X(uPoolWaves) \
    X(uPostBirths) \
    X(uPostBloom) \
    X(uPostBright) \
    X(uPostContrast) \
    X(uPostGeo) \
    X(uPostGeo2) \
    X(uPostHueCS) \
    X(uPostLens) \
    X(uPostLens2) \
    X(uPostSat) \
    X(uPostScreen) \
    X(uPostShade) \
    X(uPostTile) \
    X(uPostTwistCentre) \
    X(uPosterize) \
    X(uProgress) \
    X(uRatio) \
    X(uResolution) \
    X(uRipple) \
    X(uRotAB) \
    X(uRotL) \
    X(uRotation) \
    X(uSat) \
    X(uScanline) \
    X(uSceneGrade) \
    X(uSceneRotation) \
    X(uSceneView) \
    X(uSceneViewMotion) \
    X(uShadow) \
    X(uShapeCount) \
    X(uShapeFold) \
    X(uShapeMelt) \
    X(uShapeMix) \
    X(uShapes) \
    X(uSolarize) \
    X(uSound) \
    X(uSoundCounts) \
    X(uSoundDrive) \
    X(uSoundEvents) \
    X(uSoundTex) \
    X(uSoundTimeSped) \
    X(uSpawn) \
    X(uSteps) \
    X(uStyle) \
    X(uSway) \
    X(uSymmetry) \
    X(uTemperature) \
    X(uTexA) \
    X(uTexB) \
    X(uTex) \
    X(uTexL) \
    X(uTile) \
    X(uTime) \
    X(uTouchAnchor) \
    X(uTouchAxis) \
    X(uTouchCount) \
    X(uTouchGesture) \
    X(uTouchPoints) \
    X(uTouchSpin) \
    X(uTrebRel) \
    X(uTurbulence) \
    X(uTwist) \
    X(uTwistBend) \
    X(uTwistCentre) \
    X(uUnderlay) \
    X(uUnderlayAmount) \
    X(uUnderlayBlend) \
    X(uWarp) \
    X(uWorld) \
    X(uWorldShapes) \
    X(uWorldTex) \
    X(uZoom)

// The names the fluid passes upload (viz/styles/fluid, FluidParticles), interned the same way.
#define GEODE_FLUID_UNIFORMS(X) \
    X(uAmp) \
    X(uAspect) \
    X(uAudio) \
    X(uBass) \
    X(uBeat) \
    X(uBrightness) \
    X(uBuoyancy) \
    X(uCatchCount) \
    X(uCatches) \
    X(uCeiling) \
    X(uCount) \
    X(uCur) \
    X(uCurl) \
    X(uCurlStrength) \
    X(uCurve) \
    X(uDecay) \
    X(uDetail) \
    X(uDirection) \
    X(uDitherScale) \
    X(uDrag) \
    X(uDt) \
    X(uDx) \
    X(uDye) \
    X(uE) \
    X(uEnergy) \
    X(uFlowScale) \
    X(uForward) \
    X(uFreq) \
    X(uGlow) \
    X(uH2) \
    X(uHalfRdx) \
    X(uHeat) \
    X(uHueBase) \
    X(uHueSpan) \
    X(uInvRes) \
    X(uLookHue) \
    X(uMaxHeat) \
    X(uMaxStretch) \
    X(uMeta) \
    X(uMid) \
    X(uMode) \
    X(uOmega) \
    X(uP) \
    X(uPeriod) \
    X(uPointScale) \
    X(uPressure) \
    X(uPrev) \
    X(uRadius) \
    X(uRdx) \
    X(uRhs) \
    X(uSeg) \
    X(uShape) \
    X(uSource) \
    X(uSpawnCount) \
    X(uSpawns) \
    X(uSrcInvRes) \
    X(uState) \
    X(uStir) \
    X(uStirFreq) \
    X(uStirTime) \
    X(uStretchSeconds) \
    X(uSunrays) \
    X(uTarget) \
    X(uTexelSize) \
    X(uTexture) \
    X(uThreshold) \
    X(uTreble) \
    X(uVal) \
    X(uValue) \
    X(uVelInvRes) \
    X(uVelocity) \
    X(uVelocityField) \
    X(uViewport) \
    X(uWeight)

// The UI blur passes upload (viz/passes/UiBlurPass), interned the same way.
#define GEODE_UI_BLUR_UNIFORMS(X) \
    X(uBlur) \
    X(uCorner) \
    X(uRectTerms) \
    X(uSrc) \
    X(uStep) \
    X(uStrength) \
    X(uTexScale)

// The dive and liquid passes upload (viz/passes/DivePass, viz/liquid/LiquidPass), interned the same way.
#define GEODE_FEEDBACK_UNIFORMS(X) \
    X(uAge) \
    X(uBase) \
    X(uBlend) \
    X(uBornGain) \
    X(uBornMode) \
    X(uBornR) \
    X(uCentre) \
    X(uCx) \
    X(uCy) \
    X(uDy) \
    X(uEdge) \
    X(uFeedback) \
    X(uFog) \
    X(uInject) \
    X(uInner) \
    X(uLens) \
    X(uLight) \
    X(uMix) \
    X(uMotionFlags) \
    X(uPassFlags) \
    X(uPhase) \
    X(uRotCS) \
    X(uScene) \
    X(uSharpen) \
    X(uShimmer) \
    X(uStyleTexel) \
    X(uSurface) \
    X(uSx) \
    X(uSy) \
    X(uTexel) \
    X(uVelScale) \
    X(uVp) \
    X(uWarpFreq) \
    X(uWarpInvScale) \
    X(uWarpPhase) \
    X(uZoomExp)

enum class Uniform : uint16_t {
#define GEODE_UNIFORM_ENUM(name) name,
    GEODE_FRAME_UNIFORMS(GEODE_UNIFORM_ENUM)
    GEODE_FLUID_UNIFORMS(GEODE_UNIFORM_ENUM)
    GEODE_UI_BLUR_UNIFORMS(GEODE_UNIFORM_ENUM)
    GEODE_FEEDBACK_UNIFORMS(GEODE_UNIFORM_ENUM)
#undef GEODE_UNIFORM_ENUM
    kCount
};

inline constexpr const char* kUniformNames[] = {
#define GEODE_UNIFORM_NAME(name) #name,
    GEODE_FRAME_UNIFORMS(GEODE_UNIFORM_NAME)
    GEODE_FLUID_UNIFORMS(GEODE_UNIFORM_NAME)
    GEODE_UI_BLUR_UNIFORMS(GEODE_UNIFORM_NAME)
    GEODE_FEEDBACK_UNIFORMS(GEODE_UNIFORM_NAME)
#undef GEODE_UNIFORM_NAME
};

}  // namespace geode::viz

#include "viz/styles/shader/ShaderScene.hpp"

#include <algorithm>
#include <array>
#include <chrono>
#include <cmath>
#include <span>

#include "util/Log.hpp"
#include "viz/nodes/StyleLinks.hpp"
#include "viz/passes/Births.hpp"
#include "viz/styles/catalogue/Catalogue.hpp"
#include "viz/colour/Colour.hpp"
#include "viz/passes/TwistShape.hpp"
#include "viz/styles/shared/SceneCommon.hpp"
#include "viz/clock/TimeBase.hpp"
#include "viz/gl/ProgramStager.hpp"
#include "viz/styles/shader/SceneTerms.hpp"
#include "viz/styles/shader/StyleKnobs.hpp"
#include "viz/styles/shader/WorldAssets.hpp"

namespace geode::viz {

namespace {

constexpr const char* kTag = "ShaderScene";
// What a build the driver never finished is reported as (LiveBuild::Turn::Stalled).
constexpr const char* kStalled = "the driver did not finish compiling it";
constexpr int kPaletteRows = 5;
constexpr int kMarchMaxSteps = 128;
constexpr int kMarchFloorSteps = 64;
// The Detail range is the catalogue's: the shell's slider quotes the same numbers.
constexpr float kMarchMinDetail = catalogue::kMarchDetail.min;
constexpr float kMarchMaxDetail = catalogue::kMarchDetail.max;
// The fewest steps Settings › Performance may scale a march down to; below this most SDFs miss surfaces.
constexpr float kMarchMinScaledSteps = 24.0f;

float paletteRowCoordinate(int index) {
    return (static_cast<float>(std::clamp(index, 0, kPaletteRows - 1)) + 0.5f) / static_cast<float>(kPaletteRows);
}

float flag(bool on) { return on ? 1.0f : 0.0f; }

double nowSeconds() {
    return std::chrono::duration<double>(std::chrono::steady_clock::now().time_since_epoch()).count();
}

}  // namespace

ShaderScene::ShaderScene(std::string id, std::string vertexSrc, std::string fragmentSrc, ProgramBinaryCache* cache, SceneHost host)
    : id_(std::move(id)),
      vertexSrc_(std::move(vertexSrc)),
      currentFragment_(std::move(fragmentSrc)),
      stockFragment_(currentFragment_),
      cache_(cache),
      host_(std::move(host)),
      editBuild_(cache),
      worldBuild_(cache) {
    pendingFragment_ = currentFragment_;
    if (id_ == catalogue::kMorphWorld) world_ = std::make_unique<world::MorphDriver>();
    if (id_ == catalogue::kPool) pool_ = std::make_unique<pool::Pool>();
}

ShaderScene::~ShaderScene() { release(); }

void ShaderScene::setFragmentSource(const std::string& source) {
    std::lock_guard<std::mutex> lock(pendingLock_);
    // "" is a cleared shader override (viz/glsl/ShaderOverrides): back to the built-in style.
    pendingFragment_ = source.empty() ? stockFragment_ : source;
}

void ShaderScene::setLinks(std::shared_ptr<const nodes::StyleLinks> links) {
    links_ = std::move(links);
    linkUniforms_.clear();
    if (links_ == nullptr) return;
    for (const nodes::Property& p : links_->properties()) linkUniforms_.push_back(nodes::uniformOf(p));
}

void ShaderScene::setWorldAssets(const std::string& shapes, const std::string& maps) {
    if (shapes.size() != world::kShapeBytes || maps.size() != world::kTexBytes) return;
    world::setShapeVolumes(std::vector<uint8_t>(shapes.begin(), shapes.end()));
    worldShapes_ = shapes;
    worldMaps_ = maps;
}

void ShaderScene::init() {
    flow_.reset();
    program_ = 0;
    uniforms_ = UniformCache(0);
    worldParts_ = 0;
    stockProgram_ = 0;
    stockUniforms_ = UniformCache(0);
    worldAsked_ = 0;
    editBuild_.onContext();
    worldBuild_.onContext();
    {
        std::lock_guard<std::mutex> lock(pendingLock_);
        // The newest source asked for: one not taken yet, else an edit the old context never finished, else what drew.
        if (!pendingFragment_) pendingFragment_ = edit_ ? *edit_ : currentFragment_;
    }
    edit_.reset();
    glGenVertexArrays(1, &vao_);
    sound_.init();
    if (layer_) layer_->init();
}

void ShaderScene::resize(int width, int height) {
    width_ = width;
    height_ = height;
}

void ShaderScene::update(const GeodeSoundFrame& sound, float dt) {
    sound_.step(sound, dt);
    const SceneParams& p = params_;
    const bool seam = sound.hardCut > 0.0f || sound.sectionChange > 0.0f;
    timebase::step({p.speed * clockStep_, seam}, shaderTime_);
    drift_.step(p.driftX, p.driftY, p.speed * clockStep_);
    rotationAngle_ = std::fmod(rotationAngle_ + p.rotation * clockStep_, kTwoPi);
    flow_.step(p.speed, clockStep_);
    // With the weight the styles are shown (SoundBody): a hit speeds the flow up, and it coasts.
    const GeodeSoundFrame& shown = sound_.shown();
    const float soundTimes[3] = {shown.bassTime, shown.midTime, shown.trebleTime};
    for (int b = 0; b < 3; ++b) soundTimeSped_[b].step(soundTimes[b], p.speed * std::max(clockRate_, 0.0f), seam);
    if (layer_) layer_->update(sound, p.audioDrive, dt, p.speed * clockStep_);
    if (pool_) {
        std::array<float, pool::kMaxFingers * 2> fingers{};
        int down = 0;
        if (touchField_) {
            const auto& pts = touchField_->points();
            for (int i = 0; i < TouchField::kMaxPoints && down < pool::kMaxFingers; i++) {
                const size_t base = static_cast<size_t>(i * TouchField::kPointStride);
                // A lifted finger fades out of the field; only one still down stirs the water.
                if (pts[base + 2] < 1.0f) continue;
                fingers[static_cast<size_t>(down * 2)] = pts[base];
                fingers[static_cast<size_t>(down * 2 + 1)] = pts[base + 1];
                down++;
            }
        }
        pool_->step(dt, poolControls(), fingers.data(), down, static_cast<float>(width_) / static_cast<float>(std::max(height_, 1)));
    }
    if (world_) {
        // A new seed is a new play: the world starts over from one of its seeds.
        const uint64_t seed = host_.playSeed ? host_.playSeed() : 0;
        if (!worldSeeded_ || seed != world_->seedValue()) {
            world_->reset(seed);
            worldSeeded_ = true;
        }
        world::DriverInput in = world::DriverInput::fromSound(sound, p.audioDrive);
        in.morph = p.morph;
        in.warp = p.warp;
        in.turbulence = p.turbulence;
        in.detail = p.marchDetail;
        in.intensity = p.intensity;
        world_->step(in, dt);
        worldDt_ = dt;
    }
}

void ShaderScene::draw(float timeSeconds) {
    (void) timeSeconds;
    compilePendingIfAny();
    if (program_ == 0) return;
    specializeWorld();
    glDisable(GL_BLEND);
    glUseProgram(program_);
    uploadParams();
    uniforms_.set2f(Uniform::uResolution, static_cast<float>(width_), static_cast<float>(height_));
    const SceneParams& p = params_;
    // The look's palette stack draws through the colour map's path: one ramp, read along pal(t). Without a
    // stack the look's own palette draws (Colour map, which once chose a row of the atlas here, is retired).
    const GLuint ramp = host_.paletteRamp ? host_.paletteRamp() : 0;
    const GLuint lut = ramp != 0 ? ramp : paletteLutTex_;
    const bool lutSelected = ramp != 0;
    // The sampler unit is assigned with or without a texture: left at 0 it shares a unit with another sampler.
    uniforms_.set1i(Uniform::uPalLut, 2);
    if (lut != 0) {
        glActiveTexture(GL_TEXTURE2);
        glBindTexture(GL_TEXTURE_2D, lut);
        glActiveTexture(GL_TEXTURE0);
    }
    set1f(Uniform::uPalLutMix, flag(lutSelected));
    set1f(Uniform::uPalLutRow, ramp != 0 ? 0.5f : paletteRowCoordinate(0));
    const float marchScale = host_.marchScale ? host_.marchScale() : 1.0f;
    set1f(Uniform::uSteps, std::max(std::round(marchSteps(p.marchDetail) * marchScale), kMarchMinScaledSteps));
    uploadMotion();
    uploadLinks();
    uploadTouch();
    uploadCamera();
    uploadWorld();
    uploadPool();
    uploadField();
    uploadShapes();
    // The whole GeodeSoundFrame for lib_sound; its texture takes unit 3 (1 and 2 are the flow and the palette LUT).
    sound_.upload(uniforms_, p.audioDrive);
    const bool layered = layer_ && layer_->begin(width_, height_);
    glBindVertexArray(vao_);
    glDrawArrays(GL_TRIANGLES, 0, 3);
    glBindVertexArray(0);
    if (layered) layer_->end();
}

void ShaderScene::uploadParams() {
    const SceneParams& p = params_;
    const float time = static_cast<float>(shaderTime_);
    const TwistShape twist = twistShape(styleVariantSeed(id_), time);
    // The shared view()/grade() helpers read these packed terms. Legacy uniforms stay uploaded below for
    // style-specific reads and user shader overrides; UniformCache skips each name the program linked away.
    const shader::SceneViewTerms view = shader::describeView(p, width_, height_, rotationAngle_, time, twist.bend, drift_);
    uniforms_.setFloats(Uniform::uSceneView, 4, 1, view.view.data());
    uniforms_.setFloats(Uniform::uSceneRotation, 4, 1, view.rotation.data());
    uniforms_.setFloats(Uniform::uSceneViewMotion, 4, 1, view.motion.data());
    const shader::SceneGradeTerms grade = shader::describeGrade(p);
    uniforms_.setFloats(Uniform::uSceneGrade, 4, 1, grade.shade.data());

    set1f(Uniform::uTime, time);
    set1f(Uniform::uZoom, p.zoom);
    set1f(Uniform::uRotation, rotationAngle_);
    // The bare phase, for user-written styles that still spell their own zoom; no bundled style reads it.
    set1f(Uniform::uColorShift, p.colorShift + p.paletteShift);
    set1f(Uniform::uHueRange, p.hueRange);
    set1f(Uniform::uSat, p.saturation);
    set1f(Uniform::uBright, p.brightness);
    set1f(Uniform::uInvert, flag(p.invert));
    set1f(Uniform::uIntensity, p.intensity);
    set1f(Uniform::uMirrorX, flag(p.mirror));
    set1f(Uniform::uTurbulence, p.turbulence);
    set1f(Uniform::uPalBase, p.paletteBase());
    set1f(Uniform::uPalRange, p.paletteRange());
    {
        const auto stops = p.paletteStops();
        const int count = p.paletteStopCount();
        std::array<float, 3 * colour::kMaxStops> rgb{};
        for (int i = 0; i < count; ++i) {
            const colour::Rgb c = colour::unpack(stops[static_cast<size_t>(i)]);
            rgb[static_cast<size_t>(3 * i)] = c.r;
            rgb[static_cast<size_t>(3 * i + 1)] = c.g;
            rgb[static_cast<size_t>(3 * i + 2)] = c.b;
        }
        set1f(Uniform::uPalStopCount, static_cast<float>(count));
        uniforms_.setFloats(Uniform::uPalStops, 3, uniforms_.arrayCount(Uniform::uPalStops, colour::kMaxStops), rgb.data());
    }
    set1f(Uniform::uDuotone, flag(p.duotone));
    set1f(Uniform::uBloom, p.bloom);
    set1f(Uniform::uWarp, p.warp);
    set1f(Uniform::uRipple, p.ripple);
    set1f(Uniform::uMorph, p.morph);
    // Grow and layers (ParamTable.inc), resolved: the family libraries draw them and take their old path at 0.
    set1f(Uniform::uSpawn, p.spawn);
    set1f(Uniform::uFractal, p.fractal);
    set1f(Uniform::uFrontLayer, p.frontLayer);
    set1f(Uniform::uBackLayer, p.backLayer);
    // Which of the style's own distance formulas draws it, 0 its first (the styles in Scope::Formula read it).
    set1f(Uniform::uFormula, p.formula);
    // How far the shape graph melts into the style's form, 0 the style untouched (the styles in Scope::Shapes read it).
    set1f(Uniform::uShapeMix, p.shapes);
    // The shading pass (lib_shade): the soft shadows' darkness (Scope::Shadow) and the escape colour's reach (Scope::Escape).
    set1f(Uniform::uShadow, p.shadow);
    set1f(Uniform::uEscapeColor, p.escapeColor);
    // Life's births (viz/passes/Births) on the scene's own clock, already Speed-integrated: all 0 at Life 0, so lib_grow's
    // birth passes are all skipped.
    set1f(Uniform::uLife, p.life);
    {
        const auto b = births::compute(time, p.life);
        uniforms_.setFloats(Uniform::uBirths, 4, uniforms_.arrayCount(Uniform::uBirths, 2 * births::kBirths), b.data());
    }
    set1f(Uniform::uPosterize, p.posterize);
    set1f(Uniform::uSway, p.sway);
    set1f(Uniform::uDriftX, p.driftX);
    set1f(Uniform::uDriftY, p.driftY);
    set1f(Uniform::uTile, p.tile);
    set1f(Uniform::uTwist, p.twist);
    uniforms_.set2f(Uniform::uTwistCentre, twist.x, twist.y);
    set1f(Uniform::uTwistBend, twist.bend);
    set1f(Uniform::uTemperature, p.temperature);
    set1f(Uniform::uSolarize, flag(p.solarize));
    set1f(Uniform::uContrast, p.contrast);
    set1f(Uniform::uGamma, p.gamma);
    // The style knobs (lib_scene_uniforms' uKnob): only to a program that reads them.
    uploadStyleKnobs(uniforms_, p);
}

// Every style is handed these; the ones that read none of them link them away
// (location -1). Each still costs a cached lookup; the UniformCache setters then skip the driver
// call, as they do for a value the program already holds.
void ShaderScene::uploadMotion() {
    // Only the flow clocks move: a fixed base rate, with Speed on uFlowTime, never a loudness term. The rest of
    // lib_scene_motion (uEnergyRel .. uBreath, uMoveDir, uSpawnSeed, uSpawnAge, uFormPhase) is GLSL constants.
    set1f(Uniform::uFlowPhase, static_cast<float>(flow_.phase));
    set1f(Uniform::uFlowTime, static_cast<float>(flow_.time));
    uniforms_.set3f(Uniform::uSoundTimeSped, static_cast<float>(soundTimeSped_[0].value), static_cast<float>(soundTimeSped_[1].value),
                         static_cast<float>(soundTimeSped_[2].value));
}

// What the style's own links move: the uniforms its source declares as properties.
void ShaderScene::uploadLinks() {
    if (links_ == nullptr) return;
    for (size_t i = 0; i < links_->properties().size(); ++i) {
        const std::span<const float> values = links_->values(i);
        const GLint at = uniforms_.loc(std::string_view(linkUniforms_[i]));
        if (at >= 0) glUniform1fv(at, static_cast<GLsizei>(values.size()), values.data());
    }
}

void ShaderScene::uploadTouch() {
    if (touchField_) {
        touchAnchor_ = {touchField_->anchorX(), touchField_->anchorY(), touchField_->anchorStrength(), touchField_->anchorAge()};
        touchPoints_ = touchField_->points();
    } else {
        touchAnchor_.fill(0.0f);
        touchPoints_.fill(0.0f);
    }
    uniforms_.setFloats(Uniform::uTouchAnchor, 4, 1, touchAnchor_.data());
    // Only as many elements as survived linking: uploading past the live length is an INVALID_OPERATION.
    uniforms_.setFloats(Uniform::uTouchPoints, 4, uniforms_.arrayCount(Uniform::uTouchPoints, TouchField::kMaxPoints), touchPoints_.data());
    uniforms_.set1i(Uniform::uTouchCount, touchField_ ? touchField_->count() : 0);
    uniforms_.set1i(Uniform::uTouchGesture, touchField_ ? touchField_->gesture() : TouchField::kGestureNone);
    uniforms_.set2f(Uniform::uTouchAxis, touchField_ ? touchField_->axisX() : 0.0f, touchField_ ? touchField_->axisY() : 0.0f);
    set1f(Uniform::uTouchSpin, touchField_ ? touchField_->spin() : 0.0f);
}

void ShaderScene::uploadCamera() {
    if (camera_) {
        const CameraPose& c = *camera_;
        const float basis[9] = {c.right[0], c.right[1], c.right[2], c.up[0], c.up[1], c.up[2], c.fwd[0], c.fwd[1], c.fwd[2]};
        uniforms_.setFloats(Uniform::uCamPos, 3, 1, c.pos.data());
        uniforms_.setMatrix3(Uniform::uCamBasis, basis);
        set1f(Uniform::uCamFocal, c.focal);
        set1f(Uniform::uCamTravel, c.travel);
        set1f(Uniform::uCamDolly, c.dolly);
    }
}

void ShaderScene::uploadWorld() {
    if (!world_) return;
    if (worldShapesTex_ == 0 && !worldShapes_.empty()) {
        // The slabs stacked in z would be 32 x 32 x 768, over the 256 GLES 3.0 promises; the atlas
        // (WorldAssets::packAtlas, 192 x 128 x 32) fits any device. Should a driver still report
        // less, leave the assets unbound: lib_world draws its sphere (WG_ASSETS 0), not garbage.
        GLint max3d = 0;
        glGetIntegerv(GL_MAX_3D_TEXTURE_SIZE, &max3d);
        const std::vector<uint8_t> atlas = world::packAtlas(std::vector<uint8_t>(worldShapes_.begin(), worldShapes_.end()));
        if (max3d < world::atlasMaxDimension() || atlas.empty()) {
            GEODE_LOGW(kTag, "Morph World shapes need a %d^3 texture, this device allows %d: drawing spheres",
                       world::atlasMaxDimension(), static_cast<int>(max3d));
            world_->setAssetsBound(false);
        } else {
            glPixelStorei(GL_UNPACK_ALIGNMENT, 1);
            glGenTextures(1, &worldShapesTex_);
            glBindTexture(GL_TEXTURE_3D, worldShapesTex_);
            glTexImage3D(GL_TEXTURE_3D, 0, GL_R8, world::kAtlasWidth, world::kAtlasHeight, world::kAtlasDepth, 0, GL_RED,
                         GL_UNSIGNED_BYTE, atlas.data());
            glTexParameteri(GL_TEXTURE_3D, GL_TEXTURE_MIN_FILTER, GL_LINEAR);
            glTexParameteri(GL_TEXTURE_3D, GL_TEXTURE_MAG_FILTER, GL_LINEAR);
            glTexParameteri(GL_TEXTURE_3D, GL_TEXTURE_WRAP_S, GL_CLAMP_TO_EDGE);
            glTexParameteri(GL_TEXTURE_3D, GL_TEXTURE_WRAP_T, GL_CLAMP_TO_EDGE);
            glTexParameteri(GL_TEXTURE_3D, GL_TEXTURE_WRAP_R, GL_CLAMP_TO_EDGE);
            glGenTextures(1, &worldMapsTex_);
            glBindTexture(GL_TEXTURE_2D_ARRAY, worldMapsTex_);
            glTexImage3D(GL_TEXTURE_2D_ARRAY, 0, GL_R8, world::kTexRes, world::kTexRes, world::kTexCount, 0, GL_RED,
                         GL_UNSIGNED_BYTE, worldMaps_.data());
            glGenerateMipmap(GL_TEXTURE_2D_ARRAY);
            glTexParameteri(GL_TEXTURE_2D_ARRAY, GL_TEXTURE_MIN_FILTER, GL_LINEAR_MIPMAP_LINEAR);
            glTexParameteri(GL_TEXTURE_2D_ARRAY, GL_TEXTURE_MAG_FILTER, GL_LINEAR);
            glTexParameteri(GL_TEXTURE_2D_ARRAY, GL_TEXTURE_WRAP_S, GL_MIRRORED_REPEAT);
            glTexParameteri(GL_TEXTURE_2D_ARRAY, GL_TEXTURE_WRAP_T, GL_MIRRORED_REPEAT);
            glPixelStorei(GL_UNPACK_ALIGNMENT, 4);
            world_->setAssetsBound(worldShapesTex_ != 0 && worldMapsTex_ != 0);
        }
        // Uploaded or refused, the bytes (about 1 MB) are never read again: every release() of a scene is
        // followed by its destruction, so there is no second upload from this object.
        std::string().swap(worldShapes_);
        std::string().swap(worldMaps_);
    }
    // Units 4 and 5: 1 is the flow, 2 the palette LUT, 3 the sound texture. A 3D and an array sampler left
    // together at unit 0 fail the draw, so the units are assigned whether or not the assets are bound.
    uniforms_.set1i(Uniform::uWorldShapes, 4);
    uniforms_.set1i(Uniform::uWorldTex, 5);
    if (worldShapesTex_ != 0) {
        glActiveTexture(GL_TEXTURE4);
        glBindTexture(GL_TEXTURE_3D, worldShapesTex_);
        glActiveTexture(GL_TEXTURE5);
        glBindTexture(GL_TEXTURE_2D_ARRAY, worldMapsTex_);
        glActiveTexture(GL_TEXTURE0);
    }
    // The rig was stepped before this draw: the world's z phase and wake follow the eye.
    if (camera_) world_->travel(camera_->pos, worldDt_);
    worldDt_ = 0.0f;
    const auto& u = world_->uniforms();
    uniforms_.setFloats(Uniform::uWorld, 4, uniforms_.arrayCount(Uniform::uWorld, world::kVec4), u.data());
}

pool::Controls ShaderScene::poolControls() const {
    const SceneParams& p = params_;
    pool::Controls c;
    c.morph = p.morph;
    c.warp = p.warp;
    c.turbulence = p.turbulence;
    c.intensity = p.intensity;
    c.speed = p.speed;
    return c;
}

void ShaderScene::uploadPool() {
    if (!pool_) return;
    const pool::Surface s = pool_->surface(poolControls());
    static_assert(sizeof(pool::Wave) == 4 * sizeof(float) && sizeof(pool::Ring) == 4 * sizeof(float) &&
                  sizeof(pool::Wake) == 4 * sizeof(float));
    uniforms_.setFloats(Uniform::uPoolWaves, 4, uniforms_.arrayCount(Uniform::uPoolWaves, pool::kWaves), &s.waves[0].kx);
    uniforms_.setFloats(Uniform::uPoolRings, 4, uniforms_.arrayCount(Uniform::uPoolRings, pool::kRings), &s.rings[0].x);
    uniforms_.setFloats(Uniform::uPoolWakes, 4, uniforms_.arrayCount(Uniform::uPoolWakes, pool::kMaxWakes), &s.wakes[0].x);
    uniforms_.set4f(Uniform::uPoolLook, s.look.refraction, s.look.focus, s.look.caustics, s.look.shade);
    uniforms_.set4f(Uniform::uPoolView, s.view.sinTilt, s.view.cosTilt, s.view.height, s.view.fov);
}

void ShaderScene::uploadField() {
    if (!field_ || field_->texture == 0) return;
    glActiveTexture(GL_TEXTURE4);
    glBindTexture(GL_TEXTURE_2D, field_->texture);
    uniforms_.set1i(Uniform::uField, 4);
    glActiveTexture(GL_TEXTURE0);
    uniforms_.setFloats(Uniform::uFieldRes, 2, 1, field_->size.data());
    uniforms_.setFloats(Uniform::uFieldGeom, 4, 1, field_->geom.data());
    uniforms_.setFloats(Uniform::uFieldShape, 4, 1, field_->shape.data());
    uniforms_.setFloats(Uniform::uFieldLook, 4, uniforms_.arrayCount(Uniform::uFieldLook, kFieldLooks), field_->look.data());
}

// The shape graph (viz/styles/shared/ShapeGraph) as the renderer ticked it this frame, for lib_shapes. Only a style that melts
// it in (catalogue::Scope::Shapes) keeps uShapes past linking, so every other style skips the 128 floats on the
// location's -1. Only as many vec4 as survived linking are written (past the live length is an
// INVALID_OPERATION). A host that hands no graph uploads an empty one: uShapeCount 0, the style its own.
void ShaderScene::uploadShapes() {
    const GLint at = uniforms_.loc(Uniform::uShapes);
    if (at < 0) return;
    static const shapes::Packed kNone{};
    const shapes::Packed* g = host_.shapeGraph ? host_.shapeGraph() : nullptr;
    if (!g) g = &kNone;
    uniforms_.setFloats(Uniform::uShapes, 4, uniforms_.arrayCount(Uniform::uShapes, shapes::kMaxShapes * shapes::kVec4PerShape),
                        g->shapes.data());
    uniforms_.set1i(Uniform::uShapeCount, g->count);
    uniforms_.setFloats(Uniform::uShapeFold, 4, 1, g->fold.data());
    set1f(Uniform::uShapeMelt, g->melt);
}

void ShaderScene::dropWorldVariant() {
    worldBuild_.clear();
    worldAsked_ = 0;
    worldParts_ = 0;
    if (stockProgram_ == 0) return;
    glDeleteProgram(program_);
    program_ = stockProgram_;
    uniforms_ = std::move(stockUniforms_);
    stockProgram_ = 0;
    stockUniforms_ = UniformCache(0);
    drawsCamera_ = uniforms_.loc(Uniform::uCamBasis) >= 0;
}

void ShaderScene::specializeWorld() {
    // A user's shader override keeps its own source.
    if (!world_ || currentFragment_ != stockFragment_) return;
    const uint32_t want = world_->parts();
    if (want == world::MorphDriver::kAllParts || (worldParts_ != 0 && (want & ~worldParts_) == 0)) return;
    // The variant on screen lacks a part: the stock program, which has every part, draws until the new one is
    // built, so a retarget's new parts are never missing from the frame that first needs them.
    if (stockProgram_ != 0) dropWorldVariant();
    // An edit on its way replaces what a variant would be made of, and a frame compiles for one of them only.
    if (edit_) return;
    // Only the world the seed opens with is cached: it comes back at every visit. The mixes after it rarely repeat,
    // so each would store one more binary, and hours of them evict the other styles' programs from the cache.
    ProgramBinaryCache* const cache = world_->retargets() == 0 ? cache_ : nullptr;
    std::string error;
    GLuint built = 0;
    if (host_.offscreen && host_.offscreen()) {
        // An export renders the same frames whatever the compile takes: built here, before the frame draws.
        built = program::build(vertexSrc_, world::withParts(stockFragment_, want), cache, &error);
    } else {
        // Live, the compile is the stager's: in the driver's background where it can (or a cached binary), polled
        // a frame at a time, never a link the frame waits for while another program can draw.
        const double now = nowSeconds();
        if (worldAsked_ != want) {
            worldBuild_.ask(now);
            worldAsked_ = want;
        }
        const LiveBuild::Turn turn = worldBuild_.turn(
            now, [&] { built = program::build(vertexSrc_, world::withParts(stockFragment_, want), cache, &error); },
            [&] {
                glDeleteProgram(built);
                built = 0;
            });
        if (turn == LiveBuild::Turn::Waiting) return;
        worldAsked_ = 0;
        if (turn == LiveBuild::Turn::Stalled) error = kStalled;
    }
    // On a failure the stock program keeps drawing; marking the parts done keeps a broken driver from being
    // asked again every frame.
    worldParts_ = want;
    if (built == 0) {
        GEODE_LOGW(kTag, "Morph World parts %u did not build, drawing every part: %s", want, error.c_str());
        return;
    }
    stockProgram_ = program_;
    stockUniforms_ = std::move(uniforms_);
    program_ = built;
    uniforms_ = UniformCache(built);
    drawsCamera_ = uniforms_.loc(Uniform::uCamBasis) >= 0;
}

void ShaderScene::set1f(Uniform id, float value) { uniforms_.set1f(id, value); }

float ShaderScene::marchSteps(float detail) {
    if (detail != stepsDetail_) {
        stepsDetail_ = detail;
        const float t = std::clamp((detail - kMarchMinDetail) / (kMarchMaxDetail - kMarchMinDetail), 0.0f, 1.0f);
        stepsBudget_ = static_cast<float>(std::lround(kMarchFloorSteps + (kMarchMaxSteps - kMarchFloorSteps) * t));
    }
    return stepsBudget_;
}

void ShaderScene::compilePendingIfAny() {
    bool asked = false;
    {
        std::lock_guard<std::mutex> lock(pendingLock_);
        if (pendingFragment_) {
            edit_ = std::move(pendingFragment_);
            pendingFragment_.reset();
            asked = true;
        }
    }
    if (!edit_) return;
    std::string error;
    GLuint built = 0;
    // A user's edit is not cached: each edit would store a binary and evict built-in styles from the
    // cache, so the next cold start compiled them again. The built-in source still is.
    ProgramBinaryCache* const cache = *edit_ == stockFragment_ ? cache_ : nullptr;
    const auto make = [&] { built = program::build(vertexSrc_, *edit_, cache, &error); };
    const bool exporting = host_.offscreen && host_.offscreen();
    if (program_ == 0 || exporting || ProgramStager::current() != nullptr) {
        // Nothing to draw meanwhile, an export's frame, or a scene build the renderer already stages.
        editBuild_.clear();
        make();
    } else {
        // Live, the program on screen draws until the edit is whole; a newer edit replaces one still building.
        const double now = nowSeconds();
        if (asked) editBuild_.ask(now);
        const LiveBuild::Turn turn = editBuild_.turn(now, make, [&] {
            glDeleteProgram(built);
            built = 0;
        });
        if (turn == LiveBuild::Turn::Waiting) return;
        if (turn == LiveBuild::Turn::Stalled) error = kStalled;
    }
    std::string source = std::move(*edit_);
    edit_.reset();
    if (built == 0) {
        host_.onShaderError(error);
        return;
    }
    dropWorldVariant();
    if (program_ != 0) glDeleteProgram(program_);
    program_ = built;
    uniforms_ = UniformCache(built);
    drawsCamera_ = uniforms_.loc(Uniform::uCamBasis) >= 0;
    currentFragment_ = std::move(source);
    host_.onShaderError("");
}

void ShaderScene::release() {
    editBuild_.clear();
    worldBuild_.clear();
    worldAsked_ = 0;
    if (stockProgram_ != 0) glDeleteProgram(stockProgram_);
    stockProgram_ = 0;
    stockUniforms_ = UniformCache(0);
    if (program_ != 0) glDeleteProgram(program_);
    if (vao_ != 0) glDeleteVertexArrays(1, &vao_);
    sound_.release();
    if (layer_) layer_->release();
    if (worldShapesTex_ != 0) glDeleteTextures(1, &worldShapesTex_);
    if (worldMapsTex_ != 0) glDeleteTextures(1, &worldMapsTex_);
    worldShapesTex_ = 0;
    worldMapsTex_ = 0;
    if (world_) world_->setAssetsBound(false);
    program_ = 0;
    vao_ = 0;
    uniforms_ = UniformCache(0);
}

}  // namespace geode::viz

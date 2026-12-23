#include <jni.h>
#include <android/asset_manager_jni.h>
#include <android/native_window_jni.h>

#include <algorithm>
#include <vector>

#include "api/geode_responder_api.h"
#include "api/geode_stage_api.h"
#include "geode_game_activity_host.h"
#include "jni_util.hpp"

// The native stage's JNI: values in, values out. The stage thread never calls up
// here; the shell polls. A handle that is gone is the C API's to ignore.
namespace {

using geode::jni::FloatElements;
using geode::jni::Utf8Chars;

geode_stage* stageOf(jlong handle) { return reinterpret_cast<geode_stage*>(handle); }

// The stage's renderer for one any-thread geode_viz_* call; null once the stage let it go, which those calls ignore.
class StageViz {
public:
    explicit StageViz(jlong handle) : viz_(geode_stage_viz_lock(stageOf(handle))) {}
    ~StageViz() {
        if (viz_) geode_stage_viz_unlock();
    }
    StageViz(const StageViz&) = delete;
    StageViz& operator=(const StageViz&) = delete;
    operator geode_viz*() const { return viz_; }

private:
    geode_viz* viz_;
};

}  // namespace

extern "C" {

JNIEXPORT jlong JNICALL
Java_dev_geode_engine_bridge_StageNative_stageCreate(JNIEnv* env, jobject, jobject assetManager, jstring cacheDir,
                                                     jint kind, jfloat capFps) {
    Utf8Chars cache(env, cacheDir);
    AAssetManager* assets = assetManager ? AAssetManager_fromJava(env, assetManager) : nullptr;
    return reinterpret_cast<jlong>(geode_stage_create_live(kind, assets, cache.get(), capFps));
}

JNIEXPORT void JNICALL
Java_dev_geode_engine_bridge_StageNative_stageDestroy(JNIEnv*, jobject, jlong stage) {
    geode_stage_destroy(stageOf(stage));
}

// The stage takes its own reference to the window, so this one is let go as soon as the call returns.
JNIEXPORT void JNICALL
Java_dev_geode_engine_bridge_StageNative_stageSetWindow(JNIEnv* env, jobject, jlong stage, jobject surface, jint width,
                                                        jint height) {
    ANativeWindow* window = surface ? ANativeWindow_fromSurface(env, surface) : nullptr;
    geode_stage_set_window(stageOf(stage), window, width, height);
    if (window) ANativeWindow_release(window);
}

JNIEXPORT void JNICALL
Java_dev_geode_engine_bridge_StageNative_stageSetSize(JNIEnv*, jobject, jlong stage, jint width, jint height) {
    geode_stage_set_size(stageOf(stage), width, height);
}

JNIEXPORT void JNICALL
Java_dev_geode_engine_bridge_StageNative_stageSetView(JNIEnv*, jobject, jlong stage, jint viewFlags) {
    geode_stage_set_view(stageOf(stage), static_cast<unsigned>(viewFlags));
}

JNIEXPORT void JNICALL
Java_dev_geode_engine_bridge_StageNative_stagePause(JNIEnv*, jobject, jlong stage) {
    geode_stage_pause(stageOf(stage));
}

JNIEXPORT void JNICALL
Java_dev_geode_engine_bridge_StageNative_stageResume(JNIEnv*, jobject, jlong stage) {
    geode_stage_resume(stageOf(stage));
}

JNIEXPORT jlong JNICALL
Java_dev_geode_engine_bridge_StageNative_stageRedraw(JNIEnv*, jobject, jlong stage) {
    return static_cast<jlong>(geode_stage_redraw(stageOf(stage)));
}

JNIEXPORT jlong JNICALL
Java_dev_geode_engine_bridge_StageNative_stageRedrawnSequence(JNIEnv*, jobject, jlong stage) {
    return static_cast<jlong>(geode_stage_redrawn_sequence(stageOf(stage)));
}

JNIEXPORT void JNICALL
Java_dev_geode_engine_bridge_StageNative_stageSetCap(JNIEnv*, jobject, jlong stage, jfloat capFps) {
    geode_stage_set_cap(stageOf(stage), capFps);
}

JNIEXPORT void JNICALL
Java_dev_geode_engine_bridge_StageNative_stageSetLiveFps(JNIEnv* env, jobject, jlong stage, jint storedFps, jfloatArray rates) {
    FloatElements r(env, rates);
    geode_stage_set_live_fps(stageOf(stage), storedFps, r.get(), r.length());
}

JNIEXPORT jint JNICALL
Java_dev_geode_engine_bridge_StageNative_stageState(JNIEnv*, jobject, jlong stage) {
    return static_cast<jint>(geode_stage_state(stageOf(stage)));
}

JNIEXPORT jlong JNICALL
Java_dev_geode_engine_bridge_StageNative_stageFrameBudgetNs(JNIEnv*, jobject, jlong stage) {
    return static_cast<jlong>(geode_stage_frame_budget_ns(stageOf(stage)));
}

JNIEXPORT void JNICALL
Java_dev_geode_engine_bridge_StageNative_stageBindGameActivity(JNIEnv*, jobject, jlong stage) {
    geode_game_activity_bind_stage(stageOf(stage));
}

JNIEXPORT void JNICALL
Java_dev_geode_engine_bridge_StageNative_stageUnbindGameActivity(JNIEnv*, jobject, jlong stage) {
    geode_game_activity_unbind_stage(stageOf(stage));
}

JNIEXPORT jint JNICALL
Java_dev_geode_engine_bridge_StageNative_stageEventFd(JNIEnv*, jobject, jlong stage) {
    return static_cast<jint>(geode_stage_event_fd(stageOf(stage)));
}

JNIEXPORT jint JNICALL
Java_dev_geode_engine_bridge_StageNative_stageTakeEvents(JNIEnv*, jobject, jlong stage) {
    return static_cast<jint>(geode_stage_take_events(stageOf(stage)));
}

// A ring handle is valid while its Kotlin holder is reachable: the shell holds the ring until it has set another.
JNIEXPORT void JNICALL
Java_dev_geode_engine_bridge_StageNative_stageSetSound(JNIEnv*, jobject, jlong stage, jlong ring) {
    geode_stage_set_sound(stageOf(stage), reinterpret_cast<const geode_pcm_ring*>(ring));
}

JNIEXPORT void JNICALL
Java_dev_geode_engine_bridge_StageNative_stageSetLook(JNIEnv* env, jobject, jlong stage, jstring sceneId, jfloatArray params,
                                                      jstring lfos, jstring adsrs, jfloatArray tuning, jstring reactions,
                                                      jboolean reducedMotion, jstring transitionId, jlong transitionMs) {
    geode::jni::LookArgs look(env, sceneId, params, lfos, adsrs, tuning, reactions, reducedMotion, transitionId, transitionMs);
    if (look.ok()) geode_stage_set_look(stageOf(stage), look.get());
}

// Checked against the array's length and treated as a clear when it does not fit, so a stale width or height
// never reads past the JVM's buffer.
JNIEXPORT void JNICALL
Java_dev_geode_engine_bridge_StageNative_stageSetUnderlay(JNIEnv* env, jobject, jlong stage, jintArray pixels, jint width,
                                                          jint height, jint blend, jfloat amount) {
    StageViz viz(stage);
    jint* data = pixels ? env->GetIntArrayElements(pixels, nullptr) : nullptr;
    if (pixels && !data) return;
    const jlong needed = static_cast<jlong>(width) * static_cast<jlong>(height);
    const bool fits = data && width > 0 && height > 0 && needed <= env->GetArrayLength(pixels);
    geode_viz_set_underlay_rgba(viz, fits ? reinterpret_cast<const uint32_t*>(data) : nullptr, fits ? width : 0, fits ? height : 0,
                                blend, amount);
    if (data) env->ReleaseIntArrayElements(pixels, data, JNI_ABORT);
}

JNIEXPORT void JNICALL
Java_dev_geode_engine_bridge_StageNative_stageSetUnderlayMix(JNIEnv*, jobject, jlong stage, jint blend, jfloat amount) {
    geode_viz_set_underlay_mix(StageViz(stage), blend, amount);
}

JNIEXPORT void JNICALL
Java_dev_geode_engine_bridge_StageNative_stageSetQuality(JNIEnv*, jobject, jlong stage, jfloat marchScale, jboolean postFx) {
    geode_viz_set_quality(StageViz(stage), marchScale, postFx == JNI_TRUE ? 1 : 0);
}

JNIEXPORT void JNICALL
Java_dev_geode_engine_bridge_StageNative_stageBeginParamMorph(JNIEnv*, jobject, jlong stage, jfloat seconds) {
    geode_viz_begin_param_morph(StageViz(stage), seconds);
}

JNIEXPORT void JNICALL
Java_dev_geode_engine_bridge_StageNative_stageSetTouch(JNIEnv* env, jobject, jlong stage, jfloatArray xy, jint points) {
    FloatElements data(env, xy);
    const jint available = data.get() ? data.length() / 2 : 0;
    geode_viz_set_touch(StageViz(stage), data.get(), std::min(points, available));
}

JNIEXPORT void JNICALL
Java_dev_geode_engine_bridge_StageNative_stageSetTouchSmear(JNIEnv*, jobject, jlong stage, jboolean on, jfloat strength) {
    geode_viz_set_touch_smear(StageViz(stage), on == JNI_TRUE ? 1 : 0, strength);
}

JNIEXPORT void JNICALL
Java_dev_geode_engine_bridge_StageNative_stageSetFluidInjection(JNIEnv* env, jobject, jlong stage, jstring force, jstring dye) {
    Utf8Chars forceSrc(env, force);
    Utf8Chars dyeSrc(env, dye);
    geode_viz_set_fluid_injection(StageViz(stage), forceSrc.get(), dyeSrc.get());
}

JNIEXPORT jint JNICALL
Java_dev_geode_engine_bridge_StageNative_stageTakeDirectorMoments(JNIEnv*, jobject, jlong stage) {
    return geode_stage_take_director_moments(stageOf(stage));
}

JNIEXPORT jint JNICALL
Java_dev_geode_engine_bridge_StageNative_stageLiquidMode(JNIEnv*, jobject, jlong stage) {
    return geode_stage_liquid_mode(stageOf(stage));
}

JNIEXPORT jstring JNICALL
Java_dev_geode_engine_bridge_StageNative_stageError(JNIEnv* env, jobject, jlong stage) {
    std::vector<char> text(geode_stage_error(stageOf(stage), nullptr, 0) + 1, '\0');
    geode_stage_error(stageOf(stage), text.data(), text.size());
    return geode::jni::utf8String(env, text.data());
}

JNIEXPORT void JNICALL
Java_dev_geode_engine_bridge_StageNative_stageGyroPush(JNIEnv*, jobject, jlong stage, jfloat x, jfloat y, jfloat z, jfloat w,
                                                       jint displayRotation) {
    geode_viz_gyro_push(StageViz(stage), x, y, z, w, displayRotation);
}

JNIEXPORT jboolean JNICALL
Java_dev_geode_engine_bridge_StageNative_stageGyroListens(JNIEnv*, jobject, jlong stage, jboolean wanted) {
    return geode_stage_gyro_listens(stageOf(stage), wanted == JNI_TRUE ? 1 : 0) ? JNI_TRUE : JNI_FALSE;
}

JNIEXPORT void JNICALL
Java_dev_geode_engine_bridge_StageNative_stageSetUiBlurRegion(JNIEnv*, jobject, jlong stage, jfloat left, jfloat top,
                                                              jfloat right, jfloat bottom, jfloat strength, jfloat cornerPx) {
    geode_viz_set_ui_blur_region(StageViz(stage), left, top, right, bottom, strength, cornerPx);
}

JNIEXPORT void JNICALL
Java_dev_geode_engine_bridge_StageNative_stageSetCastSource(JNIEnv*, jobject, jlong stage, jboolean on) {
    geode_viz_set_cast_source(StageViz(stage), on == JNI_TRUE ? 1 : 0);
}

JNIEXPORT jboolean JNICALL
Java_dev_geode_engine_bridge_StageNative_stageKnows(JNIEnv* env, jobject, jlong stage, jstring sceneId) {
    Utf8Chars id(env, sceneId);
    return geode_viz_knows(StageViz(stage), id.get()) ? JNI_TRUE : JNI_FALSE;
}

JNIEXPORT jstring JNICALL
Java_dev_geode_engine_bridge_StageNative_stageSceneIds(JNIEnv* env, jobject, jlong stage) {
    StageViz viz(stage);
    std::vector<char> ids(geode_viz_scene_ids(viz, nullptr, 0) + 1, '\0');
    geode_viz_scene_ids(viz, ids.data(), ids.size());
    return geode::jni::utf8String(env, ids.data());
}

// The Song events page's picker plays a response on the stage's renderer, and reads its event lights and cost.
JNIEXPORT void JNICALL
Java_dev_geode_engine_bridge_StageNative_stageResponsePreview(JNIEnv* env, jobject, jlong stage, jfloatArray values) {
    FloatElements data(env, values);
    if (data.get()) geode_viz_response_preview(StageViz(stage), data.get(), data.length());
}

JNIEXPORT jfloatArray JNICALL
Java_dev_geode_engine_bridge_StageNative_stageResponderStatus(JNIEnv* env, jobject, jlong stage) {
    float out[GEODE_RESP_STATUS_VALUES] = {};
    const int raw = geode_viz_responder_status(StageViz(stage), out, GEODE_RESP_STATUS_VALUES);
    const int n = std::clamp(raw, 0, GEODE_RESP_STATUS_VALUES);
    jfloatArray result = env->NewFloatArray(n);
    if (result && n > 0) env->SetFloatArrayRegion(result, 0, n, out);
    return result;
}

JNIEXPORT void JNICALL
Java_dev_geode_engine_bridge_StageNative_stageWarmTransition(JNIEnv* env, jobject, jlong stage, jstring id) {
    Utf8Chars name(env, id);
    geode_stage_warm_transition(stageOf(stage), name.get());
}

// The tile is copied by the call, so the buffer is the caller's again when it returns. A heap buffer has no
// address: it crosses as no tile, which a recording that owes a mark fails on.
JNIEXPORT jboolean JNICALL
Java_dev_geode_engine_bridge_StageNative_stageRecordStart(JNIEnv* env, jobject, jlong stage, jlong recorder, jlong session,
                                                          jobject tile, jint tileWidth, jint tileHeight, jint placement,
                                                          jint corner) {
    const jlong needed = (tileWidth > 0 && tileHeight > 0)
                             ? static_cast<jlong>(tileWidth) * static_cast<jlong>(tileHeight) * 4
                             : 0;
    auto* bytes = tile ? static_cast<const uint8_t*>(env->GetDirectBufferAddress(tile)) : nullptr;
    const bool fits = bytes && needed > 0 && env->GetDirectBufferCapacity(tile) >= needed;
    return geode_stage_record_start(stageOf(stage), reinterpret_cast<geode_recorder*>(recorder),
                                    reinterpret_cast<geode_record_session*>(session), fits ? bytes : nullptr,
                                    fits ? tileWidth : 0, fits ? tileHeight : 0, placement, corner)
               ? JNI_TRUE
               : JNI_FALSE;
}

JNIEXPORT void JNICALL
Java_dev_geode_engine_bridge_StageNative_stageRecordStop(JNIEnv*, jobject, jlong stage) {
    geode_stage_record_stop(stageOf(stage));
}

JNIEXPORT jboolean JNICALL
Java_dev_geode_engine_bridge_StageNative_stageRecordClosed(JNIEnv*, jobject, jlong stage) {
    return geode_stage_record_closed(stageOf(stage)) ? JNI_TRUE : JNI_FALSE;
}

JNIEXPORT void JNICALL
Java_dev_geode_engine_bridge_StageNative_stageStillRequest(JNIEnv*, jobject, jlong stage) {
    geode_viz_still_request(StageViz(stage));
}

JNIEXPORT jboolean JNICALL
Java_dev_geode_engine_bridge_StageNative_stageStillSize(JNIEnv* env, jobject, jlong stage, jintArray out) {
    if (!out || env->GetArrayLength(out) < 2) return JNI_FALSE;
    jint size[2] = {0, 0};
    if (!geode_stage_still_size(stageOf(stage), &size[0], &size[1])) return JNI_FALSE;
    env->SetIntArrayRegion(out, 0, 2, size);
    return JNI_TRUE;
}

JNIEXPORT jboolean JNICALL
Java_dev_geode_engine_bridge_StageNative_stageStillRead(JNIEnv* env, jobject, jlong stage, jobject out) {
    void* bytes = out ? env->GetDirectBufferAddress(out) : nullptr;
    const jlong capacity = bytes ? env->GetDirectBufferCapacity(out) : 0;
    return bytes && capacity > 0 && geode_stage_still_read(stageOf(stage), bytes, static_cast<size_t>(capacity)) ? JNI_TRUE : JNI_FALSE;
}

JNIEXPORT jboolean JNICALL
Java_dev_geode_engine_bridge_StageNative_stageTapAlong(JNIEnv*, jobject, jlong stage, jlong uptimeNs) {
    return geode_viz_tap_along(StageViz(stage), uptimeNs) ? JNI_TRUE : JNI_FALSE;
}

}  // extern "C"

#include <algorithm>
#include <array>
#include <atomic>
#include <chrono>
#include <cstring>
#include <memory>
#include <mutex>
#include <sstream>
#include <string>
#include <string_view>
#include <utility>
#include <vector>

#include <time.h>

#include <EGL/egl.h>

#include "api/geode_api.h"
#include "api/geode_ingest_handles.hpp"
#include "api/geode_record_handles.hpp"
#include "api/geode_viz_internal.hpp"
#include "sound/Tuning.hpp"
#include "sound/hop/SharedAnalysis.hpp"
#include "util/WorkHint.hpp"
#include "viz/styles/catalogue/Catalogue.hpp"
#include "audio/ingest/LayerMix.hpp"
#include "viz/director/AutoPlan.hpp"
#include "viz/director/Director.hpp"
#include "viz/director/DirectorReach.hpp"
#include "viz/director/DirectorStyle.hpp"
#include "viz/director/StyleBag.hpp"
#include "viz/looks/LookSnapshot.hpp"
#include "viz/modulation/ReactionResolve.hpp"
#include "viz/Renderer.hpp"
#include "viz/styles/catalogue/SceneRegistry.hpp"
#include "viz/SceneResidency.hpp"
#include "viz/frame/LiveFps.hpp"
#include "viz/frame/LiveFrame.hpp"
#include "viz/frame/PresentTime.hpp"
#include "viz/frame/RecordTap.hpp"
#include "output/Take.hpp"
#include "sound/PlayerSignals.hpp"
#include "viz/director/DirectorTuning.hpp"
#include "viz/frame/CastTee.hpp"
#include "viz/gl/StyleQuarantine.hpp"

struct geode_viz {
    // What a recording's take compares from one kept frame to the next. The shared parts are held, so a pointer that is
    // the same is the same value.
    struct TakeSeen {
        std::string scene;
        geode::signal::EngineSettings settings;
        uint64_t look = 0;
        uint32_t morphs = 0;
        bool same(const TakeSeen& o) const {
            const auto& a = settings;
            const auto& b = o.settings;
            return scene == o.scene && look == o.look && morphs == o.morphs && a.directorTuning == b.directorTuning &&
                   a.reach == b.reach && a.director.amount == b.director.amount;
        }
    };

    geode_viz(AAssetManager* assets, std::string cacheDir) : renderer(assets, std::move(cacheDir)) {
        // An export's style schedule switches the scene without the shell: the routes follow it in the same
        // frame, on the render thread, before the frame's params resolve (#352).
        renderer.setScheduledSceneHook([this](const std::string& id) {
            geode::viz::RouteArray routes{};
            std::lock_guard<std::mutex> lock(reactLock);
            reactions.setScene(id);
            if (reactions.resolve(routes)) renderer.setReactionRoutes(routes);
        });
        renderer.setCompositeHook([this](GLuint fbo, int width, int height) {
            recordFrame(fbo, width, height);
            castFrame(fbo, width, height);
            stillFrame(fbo, width, height);
        });
    }

    // Cast's tee (geode_viz_set_cast_source): the stage's finished visual into the running cast's tee, at most once
    // per cast frame (the tee decides). A tee that ended, or a renderer no longer the source, frees its
    // textures here, in this context. Render thread only, apart from the flag.
    void castFrame(GLuint fbo, int width, int height) {
        std::shared_ptr<geode::viz::frame::CastTee> now =
            castSource.load(std::memory_order_relaxed) ? geode::viz::frame::CastTee::current() : nullptr;
        if (now != castTee) {
            if (castTee) castTee->releaseWriter();
            castTee = std::move(now);
        }
        if (!castTee) return;
        // Stamped when the viewer sees the frame, as the picture and the sound are: the copy cadence (one per cast frame) then
        // counts the stage's presentations, which are evenly spaced, not its draws, which jitter. The cast's own clock sets
        // the stream's PTS, so the stamp paces nothing downstream.
        const auto since = std::chrono::steady_clock::now().time_since_epoch();
        castTee->publish(fbo, width, height, geode::viz::frame::listenAtNs(std::chrono::duration_cast<std::chrono::nanoseconds>(since).count(), presentNs));
    }

    // Shake to screenshot (geode_viz_still_request): the finished visual read back once, flipped to rows
    // top first. Render thread only, apart from the request flag.
    void stillFrame(GLuint fbo, int width, int height) {
        if (!stillWanted.exchange(false) || width <= 0 || height <= 0) return;
        const size_t row = static_cast<size_t>(width) * 4u;
        std::vector<uint8_t> pixels(row * static_cast<size_t>(height), 0);
        GLint previous = 0;
        glGetIntegerv(GL_READ_FRAMEBUFFER_BINDING, &previous);
        glBindFramebuffer(GL_READ_FRAMEBUFFER, fbo);
        glPixelStorei(GL_PACK_ALIGNMENT, 4);
        glReadPixels(0, 0, width, height, GL_RGBA, GL_UNSIGNED_BYTE, pixels.data());
        glBindFramebuffer(GL_READ_FRAMEBUFFER, static_cast<GLuint>(previous));
        std::vector<uint8_t> swap(row);
        for (int y = 0; y < height / 2; ++y) {
            uint8_t* a = pixels.data() + row * static_cast<size_t>(y);
            uint8_t* b = pixels.data() + row * static_cast<size_t>(height - 1 - y);
            std::memcpy(swap.data(), a, row);
            std::memcpy(a, b, row);
            std::memcpy(b, swap.data(), row);
        }
        {
            std::lock_guard<std::mutex> lock(stillLock);
            still = std::move(pixels);
            stillWidth = width;
            stillHeight = height;
        }
        stillFresh = true;
    }

    // The look a kept frame is drawn with, into the recording's take when it is another than the last (output/Take).
    // Render thread only.
    void noteTake() {
        if (!takeLog) return;
        namespace take = geode::output::take;
        namespace player = geode::sound::player;
        const geode::signal::EngineSettings& s = renderer.drawnSettings();
        TakeSeen now;
        now.scene = renderer.drawnSceneId();
        now.settings = s;
        now.settings.songMap = nullptr;
        now.look = lookVersion.load();
        now.morphs = morphs.load();
        if (!now.same(takeSeen)) {
            takeSeen = now;
            ++takeVersion;
        }
        const geode::viz::songmap::Now song = geode::viz::songmap::live();
        const take::Place place{song.ms,
                                song.playing && player::playerIsSource() && player::micSource() == player::GainSource::kNone,
                                s.director.seed, song.track};
        if (now.scene.empty() || !takeLog->due(recordPtsNs, place, takeVersion)) return;
        takeLog->add(takeState(now));
    }

    // Everything takeSeen names, as output/Take keeps it.
    geode::output::take::State takeState(const TakeSeen& seen) {
        namespace take = geode::output::take;
        const geode::signal::EngineSettings& s = seen.settings;
        take::State out;
        out[take::kScene] = seen.scene;
        {
            std::lock_guard<std::mutex> lock(lookLock);
            const geode::viz::LookSnapshot& l = shellLook.look();
            out[take::kParams] = take::floats(l.params);
            out[take::kTuning] = take::floats(l.tuning);
            out[take::kReducedMotion] = l.reducedMotion ? "1" : "0";
            out[take::kKnobs] = l.knobs;
        }
        // How long the last change of style faded: Auto's own fades are not found again from the default.
        if (renderer.playedFadeMs() > 0) out[take::kTransition] = std::to_string(renderer.playedFadeMs());
        out[take::kDirector] = std::to_string(s.director.amount) + ' ' + std::to_string(static_cast<int>(s.reach));
        if (s.directorTuning) out[take::kDirectorTuning] = geode::viz::director::tuningText(*s.directorTuning);
        out[take::kMorph] = std::to_string(seen.morphs) + ' ' + std::to_string(morphSeconds.load());
        return out;
    }

    // Record's tee (geode_viz_record_start): the finished visual into the encoder's surface, when the
    // recorder's clock kept this frame (recordPtsNs, asked in geode_viz_render). A frame the driver will not
    // take ends the recording. Render thread only.
    void recordFrame(GLuint fbo, int width, int height) {
        if (!recorder || recordPtsNs < 0) return;
        noteTake();
        bool ok = recordTap.begin(fbo, width, height);
        if (ok) {
            if (recordWatermark) geode_export_watermark_draw(recordWatermark, recordTap.width(), recordTap.height(), 0);
            ok = recordTap.present(recordPtsNs, fbo);
        }
        if (!ok) recorder->stop(geode::output::record::Stop::Failed, geode_record_now_ns());
    }

    geode::viz::Renderer renderer;
    // Set by geode_viz_prepare_offscreen: every set_params then carries the export's pinned params.
    std::atomic<bool> offline{false};
    // The live frame (geode_viz_frame): its order, and the scene and quality latched for it from any
    // thread. Everything else of the look is latched by the renderer itself, and a new surface keeps it all
    // (Renderer::onSurfaceCreated forgets GL objects and the stages' motion, never what the shell set), so the
    // shell never sends the look again for a new surface.
    geode::viz::frame::LiveFrame live;
    // The time the last live frame was drawn at (seconds, CLOCK_MONOTONIC), so the next never runs back. GL thread only.
    double liveSeconds = 0.0;
    // The shell's whole look as set last (geode_viz_set_look), so only the parts that differ reach the renderer; a new
    // handle starts with none, so it gets the whole look. lookLock: the compare and its sets never interleave.
    std::mutex lookLock;
    geode::viz::LookLatch shellLook;
    // What the reaction matrix plays (#750): the scene and reactSeed in, resolved on the render thread only when one
    // changed. reactLock guards it: set_params may come from any thread.
    std::mutex reactLock;
    geode::viz::ReactionResolve reactions{&styleTraits};
    // When the display is expected to show the frame being drawn (CLOCK_MONOTONIC ns, 0: none), set by the live
    // frame before it feeds the ring. Render thread only.
    int64_t presentNs = 0;
    // The frame is for a stage that may leave the last buffer on screen (vizFrameAt's mayRepeat); the legacy
    // geode_viz_frame never sets it. Render thread only.
    bool mayRepeat = false;
    // The live feed (geode_viz_feed_ring): the ring this renderer hears and its place in it. The cursor is
    // declared after the ring it refers to. Render thread only.
    std::shared_ptr<const geode::audio::ingest::PcmRing> feedRing;
    std::unique_ptr<geode::audio::ingest::Cursor> feedCursor;
    // The ring layered over it (geode_pcm_ring_set_layer) and this renderer's mix of the two.
    std::shared_ptr<const geode::audio::ingest::PcmRing> feedLayerRing;
    std::unique_ptr<geode::audio::ingest::LayerMix> feedLayer;
    // This renderer's hold on the ring's shared analysis, kept while the mic is layered in too: that mix only this
    // renderer hears and analyses (Renderer::writeAudio), and once the mic is off the shared one knows the song still.
    // Declared after feedRing.
    geode::sound::SharedAnalysis::Listening feedListening;
    // Record (geode_viz_record_start): the recording's clock, shared with the encoder thread's handle, the
    // GL copy into the encoder and the frame's PTS, -1 for a frame the clock left out. Render thread only.
    std::shared_ptr<geode::output::record::Recorder> recorder;
    geode::viz::frame::RecordTap recordTap;
    geode_export_pass* recordWatermark = nullptr;
    int64_t recordPtsNs = -1;
    // The recording's take, what it was last told of and how often that changed. Render thread only.
    std::shared_ptr<geode::output::take::Log> takeLog;
    TakeSeen takeSeen;
    uint64_t takeVersion = 0;
    // How often the shell's look changed, and the preset glides asked for with the last one's length. Any thread.
    std::atomic<uint64_t> lookVersion{0};
    std::atomic<uint32_t> morphs{0};
    std::atomic<float> morphSeconds{0.0f};
    // Cast's tee (geode_viz_set_cast_source): whether this renderer is the stage the cast carries, and the tee it
    // last copied into (render thread only).
    std::atomic<bool> castSource{false};
    std::shared_ptr<geode::viz::frame::CastTee> castTee;
    std::atomic<bool> stillWanted{false};
    // The still and its size: written by the render thread, read by the shell's thread (stillLock).
    std::mutex stillLock;
    std::vector<uint8_t> still;
    int stillWidth = 0;
    int stillHeight = 0;
    // Read back since the last live frame told the shell (GEODE_FRAME_STILL_READY). Render thread only.
    bool stillFresh = false;

    static geode::viz::StyleTraits styleTraits(std::string_view id) {
        const std::string s(id);
        return {geode::viz::SceneRegistry::spinRate(s), geode::viz::SceneRegistry::isShaderStyle(s), geode::viz::catalogue::holdsShape(s)};
    }
};

namespace {

using namespace geode::viz;

// Takes per geode_viz_feed_ring: one per rate in the frame's audio, with room for a change or two.
constexpr int kFeedRunsPerFrame = 4;

static_assert(frame::kEventErrorChanged == GEODE_FRAME_ERROR_CHANGED);
static_assert(frame::kEventDirectorMoment == GEODE_FRAME_DIRECTOR_MOMENT);
static_assert(frame::kEventStillReady == GEODE_FRAME_STILL_READY);

// The picture's clock: CLOCK_MONOTONIC, the clock the vsync's frame time and expected presentation time are on.
double monotonicSeconds() {
    timespec ts{};
    clock_gettime(CLOCK_MONOTONIC, &ts);
    return static_cast<double>(ts.tv_sec) + static_cast<double>(ts.tv_nsec) * 1e-9;
}

std::string text(const char* s) { return s ? std::string(s) : std::string(); }

// The director's tuning texts: valid until this thread's next tuning call.
const char* tuningOut(std::string out) {
    thread_local std::string held;
    held = std::move(out);
    return held.c_str();
}

// The ring's shared analysis, made on the first ask; null without memory for it.
std::shared_ptr<geode::sound::SharedAnalysis> ringAnalysis(const geode_pcm_ring& ring) {
    std::lock_guard<std::mutex> lock(ring.analysisLock);
    if (!ring.analysis) {
        try {
            geode::sound::AnalysisThread::setWorkReporter(&geode::util::reportThreadWork);
            ring.analysis = std::make_shared<geode::sound::SharedAnalysis>(ring.ring);
        } catch (...) {
            return nullptr;
        }
    }
    return ring.analysis;
}

// geode_viz_set_params, and the params of a look on a style just asked for (`sceneId`, null for none) with the knobs that
// changed along with it (null: they did not).
void setParams(geode_viz& v, const float* values, int count, const std::string* sceneId, const std::string* knobs) {
    if (!values || count != SceneParams::kFieldCount) return;
    const SceneParams p = SceneParams::fromWire(values);
    {
        std::lock_guard<std::mutex> lock(v.reactLock);
        v.reactions.setSeed(p.reactSeed);
    }
    if (knobs) {
        v.renderer.setParams(p, sceneId, *knobs);
    } else if (sceneId) {
        v.renderer.setParams(p, *sceneId);
    } else {
        v.renderer.setParams(p);
    }
}

}  // namespace

extern "C" {

geode_viz* geode_viz_create(AAssetManager* assets, const char* cache_dir) {
    if (!assets || !cache_dir) return nullptr;
    return std::make_unique<geode_viz>(assets, std::string(cache_dir)).release();
}

void geode_viz_destroy(geode_viz* v) {
    std::unique_ptr<geode_viz> owned(v);
    // The tee outlives this renderer while a cast runs: its writer names go with this stage's context.
    if (owned && owned->castTee) owned->castTee->forgetWriter();
}

int geode_viz_param_count(void) {
    return SceneParams::kFieldCount;
}

const char* geode_viz_param_name(int index) {
    if (index < 0 || index >= SceneParams::kFieldCount) return nullptr;
    return SceneParams::fieldNames()[static_cast<size_t>(index)];
}

void geode_viz_set_params(geode_viz* v, const float* values, int count) {
    if (v) setParams(*v, values, count, nullptr, nullptr);
}

void geode_viz_set_style_knobs(geode_viz* v, const char* saved) {
    if (!v) return;
    try {
        v->renderer.setStyleKnobs(text(saved));
    } catch (...) {
        // No memory for the knobs: the renderer keeps the ones it has.
    }
}

void geode_viz_set_reduced_motion(geode_viz* v, int on) {
    if (v) v->renderer.setReducedMotion(on != 0);
}

void geode_viz_begin_param_morph(geode_viz* v, float seconds) {
    if (!v) return;
    v->morphSeconds.store(seconds);
    v->morphs.fetch_add(1);
    v->renderer.beginParamMorph(seconds);
}

void geode_viz_set_touch(geode_viz* v, const float* xy_ndc, int points) {
    if (!v) return;
    v->renderer.submitTouchPoints(xy_ndc ? xy_ndc : nullptr, xy_ndc ? std::max(points, 0) : 0);
}

void geode_viz_set_touch_smear(geode_viz* v, int on, float strength) {
    if (v) v->renderer.setTouchSmear(on != 0, strength);
}

int geode_viz_take_director_style_moments(geode_viz* v) {
    return v ? v->renderer.takeDirectorStyleMoments() : 0;
}

void geode_viz_write_audio(geode_viz* v, const float* interleaved, int frames, int channels, int sample_rate) {
    if (v) v->renderer.writeAudio(interleaved, frames, channels, sample_rate);
}

int geode_viz_hear_track(geode_viz* v, geode_track_feed* feed) {
    // With no renderer the frames are still handed out (to nobody), so the feed keeps its place.
    const geode_track_sink sink = [](void* context, const float* interleaved, int frames, int channels,
                                     int sample_rate) {
        geode_viz_write_audio(static_cast<geode_viz*>(context), interleaved, frames, channels, sample_rate);
    };
    return geode_track_feed_deliver(feed, v ? sink : nullptr, v);
}

int geode_viz_end_pre_roll(geode_viz* v, int64_t range_start_ms) {
    return v && v->renderer.endPreRoll(range_start_ms) ? 1 : 0;
}

void geode_viz_feed_ring(geode_viz* v, const geode_pcm_ring* ring) {
    if (!v) return;
    if (!ring) {
        v->feedCursor.reset();
        v->feedRing.reset();
        v->feedLayer.reset();
        v->feedLayerRing.reset();
        v->renderer.setLayerAlone(false);
        v->renderer.hearAnalysis(nullptr);
        v->feedListening = {};
        return;
    }
    if (auto layer = ring->heardLayer(); layer != v->feedLayerRing) {
        v->feedLayer.reset();
        v->feedLayerRing = std::move(layer);
        try {
            if (v->feedLayerRing) v->feedLayer = std::make_unique<geode::audio::ingest::LayerMix>(*v->feedLayerRing);
        } catch (...) {
            // No memory for the mix: hear the ring alone this frame and try again on the next.
            v->feedLayerRing.reset();
        }
    }
    if (v->feedRing != ring->ring) {
        v->feedCursor.reset();
        v->feedRing = ring->ring;
        try {
            v->feedCursor = std::make_unique<geode::audio::ingest::Cursor>(*v->feedRing);
        } catch (...) {
            // No memory for the cursor: hear nothing this frame and try again on the next.
            v->feedRing.reset();
            return;
        }
    }
    // Speaker sync: behind the player's sink the engine hears up to the sample the speaker plays now.
    // steady_clock is CLOCK_MONOTONIC on Android, the clock System.nanoTime stamps the sink's reports with.
    const auto sinceBoot = std::chrono::steady_clock::now().time_since_epoch();
    const int64_t nowNs = std::chrono::duration_cast<std::chrono::nanoseconds>(sinceBoot).count();
    const geode_playout* playout = ring->playout.load(std::memory_order_acquire);
    // A ring no sink plays is not the player's: its engine never takes the player's source, fade or boundary.
    v->renderer.setFedPlayersRing(playout != nullptr);
    // The output mix (a Visualizer's 8-bit snapshots, after the volume) is never heard through the automatic gain.
    v->renderer.setFedOutputMix(ring->kind == GEODE_PCM_RING_OUTPUT_MIX);
    // Read where the viewer sees the frame, not where it starts drawing: a frame waits in the swap queue.
    const int64_t limit = geode_playout_listen_limit(playout, geode::viz::frame::listenAtNs(nowNs, v->presentNs));
    // The ring is analysed once, on its own thread, ahead of the speaker, for every renderer hearing it; this
    // frame reads it at the speaker's sample. The mic layered over it is heard by this renderer alone.
    const auto& listening = v->feedListening.shared();
    if (!(listening && listening->hears(*v->feedRing))) {
        v->feedListening = geode::sound::SharedAnalysis::Listening(ringAnalysis(*ring));
    }
    v->renderer.hearAnalysis(v->feedLayer ? nullptr : listening);
    v->renderer.setListenPosition(limit);
    // A take ends where the rate changes, so a frame that straddles one takes twice; the bound keeps a
    // writer that outruns this loop from holding the frame.
    for (int run = 0; run < kFeedRunsPerFrame; ++run) {
        const geode::audio::ingest::Cursor::Take take = v->feedCursor->take(limit);
        if (take.restarted) {
            v->renderer.resetAudio(v->feedCursor->position() - take.frames);
            if (v->recorder) v->recorder->restarted();
        }
        if (take.frames <= 0) break;
        const int channels = v->feedCursor->channels();
        const float* block = v->feedCursor->interleaved();
        if (v->feedLayer) block = v->feedLayer->mixed(block, take.frames, channels, take.sampleRateHz);
        v->renderer.writeAudio(block, take.frames, channels, take.sampleRateHz);
        // Record's sound is exactly this: what the engine just heard, the mic layer included.
        if (v->recorder) v->recorder->hear(block, take.frames, channels, take.sampleRateHz, geode_record_now_ns());
    }
    if (v->feedLayer) {
        // With the ring's own source stopped, the layer is what this renderer hears.
        const geode::audio::ingest::LayerMix::Alone alone = v->feedLayer->takeAlone();
        v->renderer.writeAudio(alone.interleaved, alone.frames, alone.channels, alone.sampleRateHz);
        if (v->recorder && alone.frames > 0) {
            v->recorder->hear(alone.interleaved, alone.frames, alone.channels, alone.sampleRateHz, geode_record_now_ns());
        }
    }
    v->renderer.setLayerAlone(v->feedLayer && v->feedLayer->heardAlone());
}

void geode_viz_set_sound_tuning(geode_viz* v, const float* saved, int count) {
    if (!v) return;
    float slots[GEODE_SOUND_TUNING_FLOATS];
    geode::sound::tuning::resolve(saved, count, slots);
    GeodeSoundTuning t;
    std::memcpy(&t, slots, sizeof t);
    v->renderer.setSoundTuning(t);
}

void geode_style_quarantine_deaths(const int* pids, const int64_t* times_ms, const int* verdicts, int count) {
    using geode::viz::StyleDeaths;
    std::vector<StyleDeaths::Death> deaths;
    for (int i = 0; pids && times_ms && verdicts && i < count; ++i) {
        const auto verdict = verdicts[i] == GEODE_DEATH_CRASH   ? StyleDeaths::Verdict::Crash
                             : verdicts[i] == GEODE_DEATH_OTHER ? StyleDeaths::Verdict::Other
                                                                : StyleDeaths::Verdict::Unknown;
        deaths.push_back({pids[i], static_cast<long long>(times_ms[i]), verdict});
    }
    StyleDeaths::process().tell(std::move(deaths));
}

int geode_style_quarantine_suspects(const char* cache_dir, int* out, int capacity) {
    if (!cache_dir) return 0;
    const std::vector<int> pids = geode::viz::StyleQuarantine::suspectPids(cache_dir);
    for (int i = 0; out && i < capacity && i < static_cast<int>(pids.size()); ++i) out[i] = pids[static_cast<size_t>(i)];
    return static_cast<int>(pids.size());
}

void geode_style_quarantine_free_styles(const char* ids) {
    std::vector<std::string> list;
    std::istringstream lines(ids ? ids : "");
    for (std::string id; std::getline(lines, id);) {
        if (!id.empty()) list.push_back(id);
    }
    geode::viz::FreeStyles::process().set(std::move(list));
}

int geode_live_fps_choices(const float* rates, int count, int* out, int capacity) {
    static_assert(geode::viz::frame::kLiveFpsDefault == GEODE_LIVE_FPS_DEFAULT);
    static_assert(geode::viz::frame::kLiveFpsMaxRates <= GEODE_LIVE_FPS_MAX_CHOICES);
    return geode::viz::frame::liveFpsChoices(rates, std::max(count, 0), out, std::max(capacity, 0));
}

int geode_live_fps_cap(int stored_fps, const float* rates, int count) {
    return geode::viz::frame::liveFpsCap(stored_fps, rates, std::max(count, 0));
}

void geode_memory_trim(int android_level) {
    const auto trim = geode::viz::SceneResidency::trimForAndroidLevel(android_level);
    geode::viz::SceneResidency::trimSignal().request(trim);
    // The signal is read inside a frame; a stage that draws none is told on its own thread.
    if (trim != geode::viz::MemoryTrim::None) geode::api::trimStages();
}

}  // extern "C"

namespace {

// Before a render: what plays, worked out again only when the scene or the seed changed.
void syncReactions(geode_viz* v) {
    RouteArray routes{};
    std::lock_guard<std::mutex> lock(v->reactLock);
    if (v->reactions.resolve(routes)) v->renderer.setReactionRoutes(routes);
}

// The live frame's stages, bound to one renderer and this frame's ring (frame::LiveFrame keeps the order).
class VizStages final : public frame::LiveStages {
public:
    VizStages(geode_viz& v, const geode_pcm_ring* ring, int64_t presentNs, bool mayRepeat) : v_(v), ring_(ring) {
        v_.presentNs = presentNs;
        v_.mayRepeat = mayRepeat;
    }

    void setPacedFps(float pacedFps, float capFps) override { v_.renderer.setPacedFps(pacedFps, capFps); }
    void applyQuality(const frame::UserQuality& q) override {
        v_.renderer.setUserQuality(q.marchScale, q.postFx);
    }
    bool setScene(const std::string& id) override { return geode_viz_set_scene(&v_, id.c_str()) != 0; }
    void feedRing() override { geode_viz_feed_ring(&v_, ring_); }
    void render() override { geode_viz_render(&v_, frameSeconds(), 0); }
    std::string lastError() override { return v_.renderer.lastError(); }
    bool directorMomentsPending() override { return v_.renderer.directorStyleMomentsPending(); }
    bool stillReady() override { return std::exchange(v_.stillFresh, false); }
    bool frameRepeated() override { return v_.renderer.frameRepeated(); }

private:
    // The frame's time: when the display is expected to show it (the stage's pacer, stage/SwapPace's PresentClock),
    // so the picture's step is the presentations' own spacing and not the draw's jitter. The stage gives every frame one
    // (a still frame no pacer asked for included); only a caller outside the stage (geode_viz_frame) has none and draws at
    // the clock now. Never earlier than the last frame's.
    double frameSeconds() {
        double seconds = monotonicSeconds();
        if (v_.presentNs > 0) seconds = static_cast<double>(v_.presentNs) * 1e-9;
        seconds = std::max(seconds, v_.liveSeconds);
        v_.liveSeconds = seconds;
        return seconds;
    }

    geode_viz& v_;
    const geode_pcm_ring* ring_;
};

}  // namespace

// The two below are defined by qualified name, so each must match its declaration in api/geode_viz_internal.hpp:
// a drift is a compile error here, not a new overload that geode_stage_api.cpp fails to link against.

// geode_viz_frame for a frame the stage's pacer asked for (declared in api/geode_viz_internal.hpp): presentNs,
// CLOCK_MONOTONIC, is when the display is expected to show it, the picture's clock for this frame and where the sound
// is read; 0 draws at the clock now. Not part of the C ABI.
int geode::api::vizFrameAt(geode_viz* v, const geode_pcm_ring* ring, float pacedFps, float capFps, int64_t presentNs, bool mayRepeat) {
    if (!v) return 0;
    try {
        VizStages stages(*v, ring, presentNs, mayRepeat);
        return static_cast<int>(v->live.run(stages, pacedFps, capFps));
    } catch (...) {
        // Nothing to tell the shell this frame; the next one starts over.
        return 0;
    }
}

void geode::api::vizRestartClock(geode_viz* v) {
    if (v) v->renderer.restartClock();
}

// geode_viz_still_read without the copy (declared in api/geode_viz_internal.hpp): the still's buffer itself is
// handed over. False, nothing touched, when none is ready. Render thread. Not part of the C ABI.
bool geode::api::takeVizStill(geode_viz* v, int& width, int& height, std::vector<uint8_t>& rgba) {
    if (!v) return false;
    std::lock_guard<std::mutex> lock(v->stillLock);
    if (v->still.empty()) return false;
    width = v->stillWidth;
    height = v->stillHeight;
    rgba = std::move(v->still);
    v->still.clear();
    return true;
}

bool geode::api::vizPinnedDirector(const geode_viz* v) { return v && v->renderer.pinnedDirector(); }

void geode::api::vizPinSong(geode_viz* v, viz::songmap::MapPtr map, int64_t startMs) {
    if (v) v->renderer.pinSong(std::move(map), startMs);
}

void geode::api::vizPinDirector(geode_viz* v, bool on) {
    if (v) v->renderer.editPin([on](signal::EngineSettings& s) { s.director.amount = on ? 1.0f : 0.0f; });
}

void geode::api::vizShareUnderlay(geode_viz* v, std::shared_ptr<const std::vector<uint8_t>> rgba, int width, int height, int blend,
                                  float amount) {
    if (v) v->renderer.shareUnderlay(std::move(rgba), width, height, blend, amount);
}

void geode::api::vizPerform(geode_viz* v, const output::take::State& state, uint32_t changed) {
    namespace take = output::take;
    if (!v) return;
    const auto number = [](const std::string& s) { return std::strtod(s.c_str(), nullptr); };
    // The part after the first space.
    const auto rest = [](const std::string& s) {
        const size_t at = s.find(' ');
        return at == std::string::npos ? std::string() : s.substr(at + 1);
    };
    v->renderer.editPin([&](signal::EngineSettings& s) {
        if ((changed >> take::kDirectorTuning) & 1u) {
            s.directorTuning = std::make_shared<const viz::director::Tuning>(viz::director::parseTuning(state[take::kDirectorTuning]));
        }
        s.director.amount = static_cast<float>(number(state[take::kDirector]));
        s.reach = static_cast<viz::director::Reach>(std::clamp(static_cast<int>(number(rest(state[take::kDirector]))), 0, 2));
    });
    // The first look has nothing to glide from.
    if (((changed >> take::kMorph) & 1u) != 0 && changed != take::kKnown) {
        geode_viz_begin_param_morph(v, static_cast<float>(number(rest(state[take::kMorph]))));
    }
    // The fade first, so a switch of style on the same frame is made with it. A take from before any switch holds none.
    if (((changed >> take::kTransition) & 1u) != 0 && !state[take::kTransition].empty()) {
        v->renderer.setFadeMs(static_cast<int64_t>(number(state[take::kTransition])));
    }
    const std::vector<float> params = take::floats(state[take::kParams]);
    const std::vector<float> tuning = take::floats(state[take::kTuning]);
    geode_viz_look look{};
    look.scene_id = state[take::kScene].c_str();
    look.params = params.empty() ? nullptr : params.data();
    look.param_count = static_cast<int>(params.size());
    look.tuning = tuning.empty() ? nullptr : tuning.data();
    look.tuning_count = static_cast<int>(tuning.size());
    look.reduced_motion = state[take::kReducedMotion] == "1" ? 1 : 0;
    look.knobs = state[take::kKnobs].c_str();
    geode_viz_set_look(v, &look);
    if ((changed >> take::kScene) & 1u) geode_viz_set_scene(v, look.scene_id);
}

void geode::api::vizPinSeed(geode_viz* v, uint64_t seed) {
    if (v) v->renderer.pinSeed(seed);
}

extern "C" {

void geode_director_set(int on, float amount, long long seed) {
    director::setGlobal(on != 0, amount, static_cast<uint64_t>(seed));
}

float geode_director_live_amount(int on, int entitled, long long position_ms, int playing) {
    return director::liveAmount(on != 0, entitled != 0, position_ms, playing != 0);
}

void geode_director_reach_set(int level) { director::setReach(level); }

void geode_director_tuning_set(const char* tuning) { director::setTuning(text(tuning)); }

int geode_director_tuning_count(void) { return director::kTunes; }

const char* geode_director_tuning_label(int index) {
    return index >= 0 && index < director::kTunes ? director::tuneSpecs()[static_cast<size_t>(index)].label : "";
}

const char* geode_director_tuning_help(int index) {
    return index >= 0 && index < director::kTunes ? director::tuneSpecs()[static_cast<size_t>(index)].help : "";
}

int geode_director_tuning_range(int index, float* out4) {
    if (index < 0 || index >= director::kTunes || !out4) return 0;
    const director::TuneSpec& s = director::tuneSpecs()[static_cast<size_t>(index)];
    out4[0] = s.min;
    out4[1] = s.max;
    out4[2] = s.step;
    out4[3] = director::isSwitch(s) ? 1.0f : 0.0f;
    return 1;
}

float geode_director_tuning_value(const char* tuning, int index) {
    if (index < 0 || index >= director::kTunes) return 0.0f;
    return director::parseTuning(text(tuning)).v[static_cast<size_t>(index)];
}

const char* geode_director_tuning_value_text(const char* tuning, int index) {
    return tuningOut(director::valueText(director::parseTuning(text(tuning)), index));
}

const char* geode_director_tuning_with(const char* tuning, int index, float value) {
    return tuningOut(director::tuningWith(text(tuning), index, value));
}

int geode_auto_pick_among(const char* ids, int on_screen, int director_moment) {
    return director::autoPick(text(ids), on_screen, director_moment != 0, director::global().seed);
}

const char* geode_auto_draw(const char* locked_styles, const char* current_style, const char* preset_styles,
                            int preset_on_screen, int sources,
                            long long now_ms, int* out2) {
    thread_local std::string picked;
    auto_timer::restart(auto_timer::kRandom, now_ms);
    const auto lines = [](const char* s) {
        std::vector<std::string> out;
        const std::string all = text(s);
        if (all.empty()) return out;
        size_t at = 0;
        for (size_t nl; (nl = all.find('\n', at)) != std::string::npos; at = nl + 1) out.push_back(all.substr(at, nl - at));
        if (at < all.size()) out.push_back(all.substr(at));
        return out;
    };
    const auto locked = lines(locked_styles);
    const auto pool = auto_plan::pool(lines(geode_catalogue_style_ids(GEODE_STYLE_AUTO_DRAW)), auto_plan::refused(locked),
                                      text(current_style),
                                      lines(preset_styles), preset_on_screen, sources);
    const int pick = geode_auto_pick_among(pool.ids.c_str(), pool.onScreen, (sources & GEODE_AUTO_DRAW_KEEP_LOOK) ? 1 : 0);
    if (pick < 0 || pick >= static_cast<int>(pool.entries.size())) return nullptr;
    const auto [kind, index] = pool.entries[static_cast<size_t>(pick)];
    if (out2) {
        out2[0] = kind;
        out2[1] = index;
    }
    const std::string_view ids = pool.ids;
    size_t at = 0;
    for (int i = 0; i < pick; ++i) at = ids.find('\n', at) + 1;
    picked = std::string(ids.substr(at, ids.find('\n', at) - at));
    return picked.c_str();
}

void geode_viz_request_scene(geode_viz* v, const char* scene_id) {
    if (!v || !scene_id) return;
    try {
        v->live.requestScene(scene_id);
    } catch (...) {
        // No memory for the id: the scene drawn stays until the next request.
    }
}

void geode_viz_set_look(geode_viz* v, const geode_viz_look* look) {
    if (!v || !look) return;
    try {
        LookSnapshot next;
        next.sceneId = text(look->scene_id);
        if (look->params && look->param_count > 0) next.params.assign(look->params, look->params + look->param_count);
        if (look->tuning && look->tuning_count > 0) next.tuning.assign(look->tuning, look->tuning + look->tuning_count);
        next.reducedMotion = look->reduced_motion != 0;
        next.knobs = text(look->knobs);
        std::lock_guard<std::mutex> one(v->lookLock);
        const uint32_t parts = v->shellLook.take(std::move(next));
        const LookSnapshot& l = v->shellLook.look();
        if (parts != 0) v->lookVersion.fetch_add(1);
        // A new style takes its look's params with it, equal to the last ones or not, and before it is asked for: the
        // frame that sets the style finds them waiting, so none draws one look's style with another's params.
        const bool restyled = (parts & kLookScene) != 0;
        const bool turned = (parts & kLookKnobs) != 0;
        if ((restyled || (parts & kLookParams) != 0) && l.params.size() == static_cast<size_t>(SceneParams::kFieldCount)) {
            setParams(*v, l.params.data(), static_cast<int>(l.params.size()), restyled ? &l.sceneId : nullptr, turned ? &l.knobs : nullptr);
        } else if (turned) {
            v->renderer.setStyleKnobs(l.knobs);
        }
        if (restyled) geode_viz_request_scene(v, l.sceneId.c_str());
        if ((parts & kLookTuning) != 0) {
            geode_viz_set_sound_tuning(v, l.tuning.empty() ? nullptr : l.tuning.data(), static_cast<int>(l.tuning.size()));
        }
        if ((parts & kLookReducedMotion) != 0) geode_viz_set_reduced_motion(v, l.reducedMotion ? 1 : 0);
    } catch (...) {
        // No memory for the look: the renderer keeps the one it has.
    }
}

const char* geode_viz_look_defaults(void) {
    static const std::string defaults = lookDefaultsText();
    return defaults.c_str();
}

void geode_viz_set_quality(geode_viz* v, float march_scale, int post_fx) {
    if (v) v->live.setQuality(frame::UserQuality{march_scale, post_fx != 0});
}


int geode_viz_frame(geode_viz* v, const geode_pcm_ring* ring, float paced_fps, float cap_fps) {
    return geode::api::vizFrameAt(v, ring, paced_fps, cap_fps, 0);
}

void geode_viz_pin_engine_settings(geode_viz* v, int entitled, long long duration_ms) {
    if (v) v->renderer.pinEngineSettings(entitled != 0, duration_ms);
}

void geode_viz_set_frame_rate(geode_viz* v, int fps) {
    if (v) v->renderer.setFixedFrameRate(fps);
}

void geode_viz_set_offscreen(geode_viz* v, int on) {
    if (!v) return;
    // An export never shows a half-built scene: each one is built whole on the frame that asks for it.
    v->renderer.setBlockingBuilds(on != 0);
    // Nor does it ever carry the app's sheet blur into the video.
    v->renderer.setOffscreen(on != 0);
}

void geode_viz_set_ui_blur_region(geode_viz* v, float left, float top, float right, float bottom, float strength,
                                  float corner_px) {
    if (!v) return;
    geode::viz::UiBlurRegion region;
    region.left = left;
    region.top = top;
    region.right = right;
    region.bottom = bottom;
    region.strength = strength;
    region.cornerPx = corner_px;
    v->renderer.setUiBlurRegion(region);
}

int geode_viz_knows(geode_viz* v, const char* scene_id) {
    return (v && scene_id && v->renderer.knows(scene_id)) ? 1 : 0;
}

size_t geode_viz_scene_ids(geode_viz* v, char* out, size_t capacity) {
    if (!v) return 0;
    std::string joined;
    for (const auto& id : v->renderer.availableSceneIds()) {
        if (!joined.empty()) joined += '\n';
        joined += id;
    }
    if (out && capacity > 0) {
        const size_t n = std::min(capacity - 1, joined.size());
        std::memcpy(out, joined.data(), n);
        out[n] = '\0';
    }
    return joined.size();
}

void geode_viz_set_underlay_rgba(geode_viz* v, const uint32_t* pixels, int width, int height, int blend, float amount) {
    if (v) v->renderer.setUnderlayRgba(pixels, width, height, blend, amount);
}

void geode_viz_set_underlay_mix(geode_viz* v, int blend, float amount) {
    if (v) v->renderer.setUnderlayMix(blend, amount);
}

// Any thread (above the GL-thread divider). Renderer::lastError() copies the
// string out under its own lock, so this never reads a Renderer-owned buffer
// that Renderer::fail() (GL thread) could be mutating concurrently. The
// cache is thread_local (not per-`v`) so two threads calling this
// concurrently, even on the same `v`, never race each other's returned
// pointer: the returned pointer stays valid until the *calling thread's*
// next call to geode_viz_last_error (on any instance).
const char* geode_viz_last_error(geode_viz* v) {
    thread_local std::string cache;
    if (!v) return "";
    cache = v->renderer.lastError();
    return cache.c_str();
}

void geode_viz_surface_created(geode_viz* v) {
    if (!v) return;
    v->renderer.onSurfaceCreated();
    // The tee's writer names belong to the context that just went; a reused handle value must not revive them.
    if (v->castTee) v->castTee->forgetWriter();
    v->live.surfaceCreated();
    // A new surface starts its engine on a full window, not the tail of the last: the next frame's cursor is a
    // new one.
    geode_viz_feed_ring(v, nullptr);
}

void geode_viz_surface_changed(geode_viz* v, int width, int height) {
    if (v) v->renderer.surfaceChanged(std::max(width, 1), std::max(height, 1));
}

int geode_viz_set_scene(geode_viz* v, const char* scene_id) {
    if (!v || !scene_id) return 0;
    {
        std::lock_guard<std::mutex> lock(v->reactLock);
        v->reactions.setScene(geode::viz::catalogue::resolveId(scene_id));
    }
    return v->renderer.setScene(scene_id) ? 1 : 0;
}

void geode_viz_set_style_schedule(geode_viz* v, const double* at_ms, const char* const* scene_ids,
                                  int count, const char* const* cut_ids, int cut_count,
                                  int every_beats, const char* const* locked_ids, int locked_count) {
    if (!v) return;
    std::vector<geode::viz::StyleCue> cues;
    for (int i = 0; at_ms && scene_ids && i < count; ++i) {
        if (!scene_ids[i]) continue;
        geode::viz::StyleCue cue;
        cue.atMs = at_ms[i];
        cue.sceneId = scene_ids[i];
        cues.push_back(std::move(cue));
    }
    std::vector<std::string> cut;
    for (int i = 0; cut_ids && i < cut_count; ++i) {
        if (cut_ids[i]) cut.emplace_back(cut_ids[i]);
    }
    std::vector<std::string> locked;
    for (int i = 0; locked_ids && i < locked_count; ++i) {
        if (locked_ids[i]) locked.emplace_back(locked_ids[i]);
    }
    v->renderer.setStyleSchedule(std::move(cues), std::move(cut), every_beats, locked);
}

void geode_viz_cut(geode_viz* v) {
    if (v) v->renderer.cut();
}

void geode_viz_render(geode_viz* v, double time_seconds, uint32_t target_fbo) {
    if (!v) return;
    syncReactions(v);
    v->recordPtsNs = v->recorder
        ? v->recorder->frame(geode_record_now_ns(), v->renderer.width(), v->renderer.height())
        : -1;
    // A recording, the cast tee and a still each take every frame from the composite: they get a frame each.
    v->renderer.setRepeatAllowed(v->mayRepeat && !v->recorder && !v->castSource.load(std::memory_order_relaxed) &&
                                 !v->stillWanted.load(std::memory_order_relaxed));
    v->renderer.render(time_seconds, target_fbo);
}

void geode_viz_still_request(geode_viz* v) {
    if (v) v->stillWanted.store(true);
}

int geode_viz_still_size(geode_viz* v, int* width, int* height) {
    if (!v) return 0;
    std::lock_guard<std::mutex> lock(v->stillLock);
    if (v->still.empty()) return 0;
    if (width) *width = v->stillWidth;
    if (height) *height = v->stillHeight;
    return 1;
}

int geode_viz_still_read(geode_viz* v, void* out, size_t capacity) {
    if (!v || !out) return 0;
    std::lock_guard<std::mutex> lock(v->stillLock);
    if (v->still.empty() || capacity < v->still.size()) return 0;
    std::memcpy(out, v->still.data(), v->still.size());
    std::vector<uint8_t>().swap(v->still);
    return 1;
}

int geode_viz_record_start(geode_viz* v, const geode_recorder* recorder, void* native_window, int width, int height,
                           geode_export_pass* watermark) {
    if (!v || !recorder || !recorder->recorder) return 0;
    if (!v->recordTap.start(native_window, width, height)) return 0;
    v->recorder = recorder->recorder;
    v->takeLog = recorder->take;
    v->recordWatermark = watermark;
    v->recordPtsNs = -1;
    return 1;
}

void geode_viz_set_cast_source(geode_viz* v, int on) {
    if (v) v->castSource.store(on != 0, std::memory_order_relaxed);
}

void geode_viz_record_stop(geode_viz* v) {
    if (!v) return;
    v->recordTap.stop();
    v->recorder.reset();
    v->takeLog.reset();
    v->recordWatermark = nullptr;
    v->recordPtsNs = -1;
}

void geode_viz_prepare_offscreen(geode_viz* v) {
    if (!v) return;
    // Pinned to the full tier: an export renders as fast as the encoder takes frames, so its wall-clock
    // frame time says nothing about the device.
    geode_viz_set_offscreen(v, 1);
    // A schedule's style switch lands on its frame: a fade of 0 ms (held to 1 ms by setFadeMs).
    v->renderer.setFadeMs(0);
    v->offline.store(true, std::memory_order_relaxed);
}

void geode_viz_release_scenes(geode_viz* v) {
    if (v) v->renderer.releaseScenes();
}

void geode_viz_trim_spares(geode_viz* v) {
    if (!v) return;
    v->renderer.pauseQuarantine();
    // Without a current context (the surface already gone) every GL delete is a no-op: the scenes would be
    // forgotten while their objects stayed in the kept context. Then nothing is shed here.
    if (eglGetCurrentContext() == EGL_NO_CONTEXT) return;
    v->renderer.trimSpares();
}

}

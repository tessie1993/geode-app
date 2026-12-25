// Host checks for the weight of what the shaders are shown (core/viz/modulation/SoundBody.hpp): a hit pushes over a few
// frames, swings past and settles; a flow gathers speed and coasts; every frame rate shows the same motion; a wrap, a
// stall and a bad value do no harm; and what a style counts or picks with is the engine's own, bit for bit.
#include <cmath>
#include <cstdio>
#include <string>
#include <vector>

#include "viz/modulation/SoundBody.hpp"

using namespace geode::viz;

namespace {

int failures = 0;

void check(bool ok, const std::string& what) {
    if (!ok) {
        std::printf("FAIL: %s\n", what.c_str());
        ++failures;
    }
}

// A hit at 0.5 s as the engine shows one in a band: 0, then 1 on one frame, falling with a 0.18 s half-life scale.
std::vector<float> hit(int fps, float seconds) {
    SoundBody body;
    std::vector<float> shown;
    for (int i = 0; i < static_cast<int>(seconds * static_cast<float>(fps)); ++i) {
        const float t = static_cast<float>(i) / static_cast<float>(fps);
        GeodeSoundFrame f{};
        f.bassAtt = t < 0.5f ? 0.0f : std::exp(-(t - 0.5f) / 0.18f);
        shown.push_back(body.step(f, 1.0f / static_cast<float>(fps)).bassAtt);
    }
    return shown;
}

void aHitPushesInsteadOfTeleporting() {
    const std::vector<float> k = hit(60, 2.0f);
    float peak = 0.0f, jump = 0.0f;
    size_t at = 0;
    for (size_t i = 1; i < k.size(); ++i) {
        if (k[i] > peak) { peak = k[i]; at = i; }
        jump = std::max(jump, std::fabs(k[i] - k[i - 1]));
    }
    check(jump < 0.6f, "no frame moves a hit more than 0.6 of its height (" + std::to_string(jump) + ")");
    check(peak > 0.75f && peak < 1.15f, "a hit keeps its punch (" + std::to_string(peak) + ")");
    check(at - 30 <= 4, "it lands within four frames (" + std::to_string(at - 30) + ")");
    check(k.back() < 0.01f, "and settles");
}

void aFlowGathersSpeedAndCoasts() {
    SoundBody body;
    GeodeSoundFrame f{};
    float last = 0.0f, speed = 0.0f, lurch = 0.0f;
    bool back = false;
    for (int i = 0; i < 240; ++i) {
        // The bass clock stands, runs at 2 for a second and stands again.
        if (i >= 60 && i < 120) f.bassTime += 2.0f / 60.0f;
        const float x = body.step(f, 1.0f / 60.0f).bassTime;
        const float v = (x - last) * 60.0f;
        if (i > 0) lurch = std::max(lurch, std::fabs(v - speed));
        back = back || x < last - 1e-5f;
        speed = v;
        last = x;
    }
    check(lurch < 0.15f, "the flow never changes speed by more than 0.15 in a frame, where its source changes by 2");
    check(!back, "it never runs backwards");
    check(std::fabs(last - 2.0f) < 0.01f, "it ends where its source ended (" + std::to_string(last) + ")");
}

void everyFrameRateShowsTheSame() {
    const std::vector<float> slow = hit(30, 1.5f), mid = hit(60, 1.5f), fast = hit(120, 1.5f);
    float worst = 0.0f;
    // Past the attack itself, whose first frame is as long as the frame rate makes it.
    for (size_t i = 21; i < slow.size(); ++i) worst = std::max({worst, std::fabs(slow[i] - mid[2 * i]), std::fabs(slow[i] - fast[4 * i])});
    check(worst < 0.05f, "30, 60 and 120 fps agree (" + std::to_string(worst) + ")");
}

void theSectionGlides() {
    SoundBody body;
    GeodeSoundFrame f{};
    body.step(f, 1.0f / 60.0f);
    f.sectionId = 3.0f;
    const GeodeSoundFrame shown = body.step(f, 1.0f / 60.0f);
    check(shown.sectionId == 3.0f, "the number itself steps");
    check(body.section() < 0.05f, "the glide starts from the last section");
    float last = body.section();
    bool over = false;
    for (int i = 0; i < 150; ++i) {
        body.step(f, 1.0f / 60.0f);
        over = over || body.section() < last || body.section() > 3.0f;
        last = body.section();
    }
    check(!over && last > 2.99f, "and arrives without swinging past");
}

// A build of six bars at two seconds a bar, then the drop: nothing the picture is told of it steps.
void aBuildLetsGoWithoutASnap() {
    SoundBody body;
    GeodeSoundFrame f{};
    f.sectionState = GEODE_SECTION_VERSE;
    body.step(f, 1.0f / 60.0f);
    float climb = 0.0f, jump = 0.0f, top = 0.0f, weight = 0.0f, lurch = 0.0f;
    for (int i = 0; i < 60 * 16; ++i) {
        const float bar = static_cast<float>(i) / 120.0f;
        const bool drop = bar >= 6.0f;
        f.sectionState = drop ? GEODE_SECTION_DROP : GEODE_SECTION_BUILD;
        f.sectionBars = std::floor(drop ? bar - 6.0f : bar);
        f.barPhase = bar - std::floor(bar);
        body.step(f, 1.0f / 60.0f);
        jump = std::max(jump, std::fabs(body.climb() - climb));
        lurch = std::max(lurch, std::fabs(body.dropped() - weight));
        climb = body.climb();
        weight = body.dropped();
        top = std::max(top, climb);
    }
    check(top > 5.9f && top < 6.1f, "the climb counts the bars (" + std::to_string(top) + ")");
    check(jump < 0.35f, "six bars let go over many frames, not one (" + std::to_string(jump) + ")");
    check(climb < 0.01f && body.building() < 0.01f && weight > 0.99f, "and the picture is the drop's");
    check(lurch < 0.06f, "which comes in over many frames too (" + std::to_string(lurch) + ")");
}

// Bars two seconds long; at 7.3 the tracker finds it was half a bar behind.
void aCorrectedBarDoesNotJerk() {
    SoundBody body;
    GeodeSoundFrame f{};
    float last = 0.0f, most = 0.0f, late = 0.0f;
    bool even = true, back = false;
    for (int i = 0; i < 60 * 20; ++i) {
        const float raw = static_cast<float>(i) / 120.0f, bar = raw + (raw > 7.3f ? 0.5f : 0.0f);
        f.barCount = std::floor(bar);
        f.barPhase = bar - f.barCount;
        f.sectionBars = f.barCount;
        const GeodeSoundFrame s = body.step(f, 1.0f / 60.0f);
        const float at = s.barCount + s.barPhase;
        check(s.barPhase >= 0.0f && s.barPhase <= 1.0f && s.sectionBars == s.barCount, "count, phase and section bars agree");
        if (raw > 2.0f && raw < 7.3f) even = even && s.barCount == f.barCount && s.barPhase == f.barPhase;
        if (raw > 2.0f) most = std::max(most, at - last), back = back || at < last;
        last = at;
        late = bar - at;
    }
    check(even, "a bar that runs evenly is the engine's own, bit for bit");
    check(most < 0.04f, "half a bar found missing comes in over many frames (" + std::to_string(most) + ")");
    check(!back && late == 0.0f, "forwards only, and all of it");
}

void nothingBreaksIt() {
    SoundBody body;
    GeodeSoundFrame f{};
    f.bassAtt = 0.6f;
    f.bassTime = 3599.9f;
    check(body.step(f, 1.0f / 60.0f).bassAtt == 0.6f, "the first frame is shown as it is");
    f.bassTime = 0.05f;
    check(body.step(f, 1.0f / 60.0f).bassTime < 0.1f, "a clock that wraps does not run back an hour");
    f.bassAtt = 0.1f;
    check(body.step(f, 5.0f).bassAtt == 0.1f, "a stall lands");
    const float held = body.step(f, 0.0f).bassAtt;
    check(held == 0.1f, "a stopped clock holds");
    f.midAtt = NAN;
    f.spectrum[3] = INFINITY;
    bool finite = true;
    for (int i = 0; i < 30; ++i) {
        const GeodeSoundFrame s = body.step(f, 1.0f / 60.0f);
        finite = finite && std::isfinite(s.midAtt) && std::isfinite(s.spectrum[3]) && s.bassAtt >= 0.0f;
    }
    check(finite, "a bad value never reaches a shader");
}

void whatAStyleCountsWithIsUntouched() {
    SoundBody body;
    GeodeSoundFrame f{};
    body.step(f, 1.0f / 60.0f);
    f.rise[0] = 0.7f, f.onsetEnv = 1.0f, f.hitTime = 1.0f, f.noteRandom = 0.3f, f.barCount = 9.0f, f.sectionState = 3.0f;
    const GeodeSoundFrame s = body.step(f, 1.0f / 60.0f);
    check(s.rise[0] == f.rise[0] && s.onsetEnv == f.onsetEnv && s.hitTime == f.hitTime && s.noteRandom == f.noteRandom &&
              s.barCount == f.barCount && s.sectionState == f.sectionState,
          "triggers, the onset envelope, counts, randoms and the section are the engine's");
}

}  // namespace

int main() {
    aHitPushesInsteadOfTeleporting();
    aFlowGathersSpeedAndCoasts();
    everyFrameRateShowsTheSame();
    theSectionGlides();
    aBuildLetsGoWithoutASnap();
    aCorrectedBarDoesNotJerk();
    nothingBreaksIt();
    whatAStyleCountsWithIsUntouched();
    if (failures == 0) std::printf("sound_body_test: ok\n");
    return failures == 0 ? 0 : 1;
}

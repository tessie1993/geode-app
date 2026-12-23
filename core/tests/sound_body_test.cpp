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

// A kick at 0.5 s as the engine makes one: 0, then 1 on one frame, falling with a 0.18 s half-life scale.
std::vector<float> kick(int fps, float seconds) {
    SoundBody body;
    std::vector<float> shown;
    for (int i = 0; i < static_cast<int>(seconds * static_cast<float>(fps)); ++i) {
        const float t = static_cast<float>(i) / static_cast<float>(fps);
        GeodeSoundFrame f{};
        f.kickEnv = t < 0.5f ? 0.0f : std::exp(-(t - 0.5f) / 0.18f);
        shown.push_back(body.step(f, 1.0f / static_cast<float>(fps)).kickEnv);
    }
    return shown;
}

void aHitPushesInsteadOfTeleporting() {
    const std::vector<float> k = kick(60, 2.0f);
    float peak = 0.0f, jump = 0.0f;
    size_t at = 0;
    for (size_t i = 1; i < k.size(); ++i) {
        if (k[i] > peak) { peak = k[i]; at = i; }
        jump = std::max(jump, std::fabs(k[i] - k[i - 1]));
    }
    check(jump < 0.6f, "no frame moves a kick more than 0.6 of its height (" + std::to_string(jump) + ")");
    check(peak > 0.8f && peak < 1.15f, "a kick keeps its punch (" + std::to_string(peak) + ")");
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
    const std::vector<float> slow = kick(30, 1.5f), mid = kick(60, 1.5f), fast = kick(120, 1.5f);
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

void nothingBreaksIt() {
    SoundBody body;
    GeodeSoundFrame f{};
    f.kickEnv = 0.6f;
    f.bassTime = 3599.9f;
    check(body.step(f, 1.0f / 60.0f).kickEnv == 0.6f, "the first frame is shown as it is");
    f.bassTime = 0.05f;
    check(body.step(f, 1.0f / 60.0f).bassTime < 0.1f, "a clock that wraps does not run back an hour");
    f.kickEnv = 0.1f;
    check(body.step(f, 5.0f).kickEnv == 0.1f, "a stall lands");
    const float held = body.step(f, 0.0f).kickEnv;
    check(held == 0.1f, "a stopped clock holds");
    f.midAtt = NAN;
    f.spectrum[3] = INFINITY;
    bool finite = true;
    for (int i = 0; i < 30; ++i) {
        const GeodeSoundFrame s = body.step(f, 1.0f / 60.0f);
        finite = finite && std::isfinite(s.midAtt) && std::isfinite(s.spectrum[3]) && s.kickEnv >= 0.0f;
    }
    check(finite, "a bad value never reaches a shader");
}

void whatAStyleCountsWithIsUntouched() {
    SoundBody body;
    GeodeSoundFrame f{};
    body.step(f, 1.0f / 60.0f);
    f.kick = 0.7f, f.onsetEnv = 1.0f, f.hitTime = 1.0f, f.snareToggle = 1.0f, f.beatPhase = 0.3f, f.barCount = 9.0f, f.sectionState = 3.0f;
    const GeodeSoundFrame s = body.step(f, 1.0f / 60.0f);
    check(s.kick == f.kick && s.onsetEnv == f.onsetEnv && s.hitTime == f.hitTime && s.snareToggle == f.snareToggle &&
              s.beatPhase == f.beatPhase && s.barCount == f.barCount && s.sectionState == f.sectionState,
          "triggers, the onset envelope, counts, toggles, phases and the section are the engine's");
}

}  // namespace

int main() {
    aHitPushesInsteadOfTeleporting();
    aFlowGathersSpeedAndCoasts();
    everyFrameRateShowsTheSame();
    theSectionGlides();
    nothingBreaksIt();
    whatAStyleCountsWithIsUntouched();
    if (failures == 0) std::printf("sound_body_test: ok\n");
    return failures == 0 ? 0 : 1;
}

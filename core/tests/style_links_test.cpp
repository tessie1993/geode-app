// Host test of the styles' own links (core/viz/nodes/StyleLinks, LinkedStyles, docs/sound-nodes.md): the properties a shader
// declares, a graph that moves them and the look's controls, sets, ranges, turns, the ease-in and Reaction strength; the
// styles a renderer draws at once; a rising scale on the real engine that moves a property by its notes; and every file in
// sound_nodes/styles against what its style can have moved.
//
//   style_links_test [app/src/main/assets/]
#include <cmath>
#include <cstdio>
#include <filesystem>
#include <fstream>
#include <map>
#include <memory>
#include <numbers>
#include <optional>
#include <set>
#include <sstream>
#include <string>
#include <vector>

#include "audio/ingest/PcmRing.hpp"
#include "sound/hop/SharedAnalysis.hpp"
#include "viz/nodes/LinkedStyles.hpp"
#include "viz/nodes/ParamTargets.hpp"
#include "viz/sparks/SparkStreams.hpp"
#include "viz/styles/catalogue/Catalogue.hpp"
#include "viz/styles/catalogue/StyleProperties.hpp"

namespace {

using namespace geode::viz;
using namespace geode::viz::nodes;
namespace sound = geode::sound;

int failures = 0;

void check(bool ok, const std::string& what) {
    if (ok) return;
    std::printf("FAIL %s\n", what.c_str());
    ++failures;
}

void near(float got, float want, float within, const std::string& what) {
    if (std::fabs(got - want) <= within) return;
    std::printf("FAIL %s: %.6f, not %.6f\n", what.c_str(), static_cast<double>(got), static_cast<double>(want));
    ++failures;
}

std::string graph(const std::string& nodes) { return "{\"format\":\"geode-sound-nodes\",\"version\":1,\"nodes\":[" + nodes + "]}"; }
const std::string kBass = "{\"id\":\"s\",\"type\":\"source\",\"source\":\"bass\"}";
std::string out(const std::string& id, const std::string& in, const std::string& target, const std::string& more = "") {
    return ",{\"id\":\"" + id + "\",\"type\":\"out\",\"in\":\"" + in + "\",\"target\":\"" + target + "\"" + more + "}";
}

void testDeclared() {
    std::string why;
    const std::vector<Property> p = propertiesIn("uniform float uTime;\n"
                                                 "uniform float uRise;     //#property -1 1 0\n"
                                                 "  uniform highp float uGlowing; //#property 0 2 0.5 light\n"
                                                 "uniform float uBars[16]; //#property 0 1 0\r\n"
                                                 "uniform float uHue; //#property 0 1 0 turns",
                                                 &why);
    check(why.empty() && p.size() == 4, "four properties: " + why);
    if (p.size() != 4) return;
    check(p[0].name == "rise" && p[0].lo == -1.0f && p[0].hi == 1.0f && p[0].rest == 0.0f && p[0].width == 1 && !p[0].light && !p[0].turns, "rise");
    check(p[1].name == "glowing" && p[1].hi == 2.0f && p[1].rest == 0.5f && p[1].light, "glowing");
    check(p[2].name == "bars" && p[2].width == 16, "bars");
    check(p[3].turns && uniformOf(p[2]) == "uBars" && uniformOf(p[0]) == "uRise", "a name and back");
    for (const char* bad : {"uniform vec2 uA; //#property 0 1 0", "uniform float a; //#property 0 1 0", "uniform float uA; //#property 0 1",
                            "uniform float uA; //#property 1 0 0", "uniform float uA; //#property 0 1 2", "uniform float uA; //#property 0 1 0 loud",
                            "uniform float uA[N]; //#property 0 1 0", "uniform float uA[99999]; //#property 0 1 0", "float uA; //#property 0 1 0", "//#property 0 1 0"}) {
        why.clear();
        check(propertiesIn(bad, &why).empty() && !why.empty(), std::string("refused: ") + bad);
    }
    why.clear();
    check(propertiesIn("uniform float uA; //#property 0 1 0\nuniform float uA; //#property 0 1 0", &why).size() == 1 && !why.empty(), "a name once");
}

// Links heard for `hops` hops of 10 ms with the bass at `bass`, drawn a frame a hop.
void hear(StyleLinks& links, int hops, float bass, float react = 1.0f, float drive = 1.0f) {
    static std::int64_t position = 0;
    for (int i = 0; i < hops; ++i) {
        GeodeSoundFrame f{};
        f.bass = bass;
        f.drive = drive;
        position += 480;
        links.player().hop(f, {0.01f, 20000.0f}, position, 480);
        links.player().at(position + 480);  // the drawn frame is a hop late
        links.frame(react, 0.01f);
    }
}

void testMoves() {
    const std::vector<Property> has = {{"rise", -1.0f, 1.0f, 0.25f, 1, false, false}, {"bars", 0.0f, 1.0f, 0.0f, 4, false, false}, {"hue", 0.0f, 1.0f, 0.0f, 1, false, true}};
    std::string why;
    auto links = StyleLinks::load(graph(kBass + out("a", "s", "rise", ",\"amount\":0.5") + out("b", "s", "bars") + out("c", "s", "zoom", ",\"amount\":0.2")), has, &why);
    check(links != nullptr, "links load: " + why);
    if (!links) return;
    near(links->values(0)[0], 0.25f, 0, "a property rests before any sound");
    links->frame(1.0f, 0.1f);
    near(links->values(0)[0], 0.25f, 0, "and while no hop has come");
    SceneParams look;
    SceneParams moved = look;
    links->apply(moved);
    near(moved.zoom, look.zoom, 0, "nor does a control move");
    hear(*links, 20, 1.0f);
    const float part = 0.2f / StyleLinks::kEase;
    near(links->values(0)[0], 0.25f + 0.5f * part, 1e-3f, "it comes in over a while");
    hear(*links, 100, 1.0f);
    near(links->values(0)[0], 0.75f, 1e-5f, "all the way");
    check(links->values(1).size() == 4 && links->values(1)[0] == 1.0f && links->values(1)[3] == 1.0f, "one value goes to every place of a set");
    links->apply(moved);
    near(moved.zoom, look.zoom + 0.2f * paramTarget("zoom")->scale, 1e-5f, "a control of the look, too");
    hear(*links, 2, 1.0f, 2.0f);
    near(links->values(0)[0], 1.0f, 1e-5f, "Reaction strength takes it further, never past its range");
    hear(*links, 2, 1.0f, 0.0f);
    near(links->values(0)[0], 0.25f, 0, "and 0 leaves it at rest");
    links->player().restart();
    links->frame(1.0f, 0.01f);
    near(links->values(0)[0], 0.25f, 0, "a seek puts it to rest");

    // Round and round: forward over the seam, never back, whatever Reaction strength says.
    links = StyleLinks::load(graph(kBass + out("a", "s", "hue")), has, &why);
    hear(*links, 100, 0.9f, 0.5f);
    near(links->values(2)[0], 0.9f, 1e-4f, "a turn is not scaled");
    GeodeSoundFrame f{};
    f.bass = 0.1f;
    f.drive = 1.0f;
    links->player().hop(f, {0.01f, 20000.0f}, 100000000, 480);
    links->player().at(100000000 + 240);
    links->frame(1.0f, 0.0f);
    near(std::fabs(links->values(2)[0] - 0.5f), 0.5f, 1e-4f, "it goes over its seam");
    links->player().at(100000000 + 480);
    links->frame(1.0f, 0.0f);
    near(links->values(2)[0], 0.1f, 1e-4f, "and comes round");

    check(StyleLinks::load(graph(kBass + out("a", "s", "nowhere")), has, &why) == nullptr && why.find("nowhere") != std::string::npos, "an unknown target is refused by name: " + why);
    check(StyleLinks::load("{", has, &why) == nullptr, "broken text is refused");
    const std::string knob = "{\"id\":\"s\",\"type\":\"knob\",\"label\":\"K\",\"default\":1}";
    check(StyleLinks::load(graph(knob + out("a", "s", "zoom", ",\"level\":\"steady\"")), has, &why) == nullptr, "a steady control is the look's");
    links = StyleLinks::load(graph(knob + out("a", "s", "rise", ",\"level\":\"steady\",\"amount\":0.5")), has, &why);
    check(links != nullptr, "a steady property loads: " + why);
    if (links) {
        links->frame(0.0f, 0.01f);
        near(links->values(0)[0], 0.75f, 1e-5f, "and stands without sound");
    }
    const auto rest = StyleLinks::resting(has);
    rest->frame(1.0f, 0.1f);
    rest->apply(moved);
    check(rest->values(0)[0] == 0.25f && rest->needs() == 0, "links without a graph rest");
}

// The network's channels and the range that follows the song.
void testChannels() {
    const std::vector<Property> has = {{"one", -100.0f, 100.0f, 0.0f, 1, false, false}, {"many", -100.0f, 100.0f, 0.0f, 24, false, false}};
    std::string why;
    auto links = StyleLinks::load(graph("{\"id\":\"h\",\"type\":\"channel\",\"channel\":\"run[height]\"},{\"id\":\"d\",\"type\":\"channel\",\"channel\":\"densityBands\"}" +
                                        out("a", "h", "one") + out("b", "d", "many")),
                                  has, &why);
    check(links != nullptr, "channels load: " + why);
    if (links) {
        check((links->needs() & sound::kDetailMusic) != 0, "and ask for the music network");
        sound::SoundDetail detail;
        detail.has = sound::kDetailPoints | sound::kDetailMusic;
        for (const sound::MusicChannel& c : sound::kMusicChannels) {
            for (int i = 0; i < c.width; ++i) detail.music[static_cast<size_t>(c.at + i)] = c.name == "run" ? static_cast<float>(i) : c.name == "densityBands" ? 0.5f * static_cast<float>(i) : 77.0f;
        }
        GeodeSoundFrame f{};
        f.drive = 1.0f;
        for (int i = 0; i < 100; ++i) {
            links->player().hop(f, {0.01f, 20000.0f, &detail}, 480 * (i + 1), 480);
            links->player().at(480 * (i + 2));
            links->frame(1.0f, 0.01f);
        }
        near(links->values(0)[0], 2.0f, 1e-5f, "a place by its name");
        near(links->values(1)[23], 11.5f, 1e-5f, "a whole set, each in its place");
        links->player().hop(f, {0.01f, 20000.0f}, 480 * 101, 480);
        links->player().at(480 * 102);
        links->frame(1.0f, 0.01f);
        near(links->values(0)[0], 2.0f, 1e-5f, "a hop without the network holds the last");
    }
    for (const char* bad : {"\"nothing\"", "\"run[nothing]\"", "\"run[9]\"", "\"noteLevel[3..1]\"", "\"noteLevel[0..12]\"", "\"\"", "\"run[\""}) {
        check(StyleLinks::load(graph(std::string("{\"id\":\"h\",\"type\":\"channel\",\"channel\":") + bad + "}" + out("a", "h", "one")), has, &why) == nullptr, std::string("refused: ") + bad);
    }
    check(StyleLinks::load(graph("{\"id\":\"d\",\"type\":\"channel\",\"channel\":\"densityBands\"}" + out("a", "d", "one")), has, &why) == nullptr, "a set does not fit one value: " + why);

    links = StyleLinks::load(graph(kBass + ",{\"id\":\"r\",\"type\":\"range\",\"in\":\"s\",\"memory\":2,\"least\":0.1}" + out("a", "r", "one")), has, &why);
    check(links != nullptr, "a range loads: " + why);
    if (!links) return;
    hear(*links, 200, 0.5f);
    near(links->values(0)[0], 0.0f, 1e-3f, "one level is no range");
    hear(*links, 1, 0.8f);
    near(links->values(0)[0], 1.0f, 0.01f, "the most there was lately is 1");
    hear(*links, 1, 0.65f);
    near(links->values(0)[0], 0.5f, 0.02f, "and half way is half");
    hear(*links, 1000, 0.65f);
    hear(*links, 1, 0.66f);
    near(links->values(0)[0], 0.1f, 0.03f, "a step far under the least it counts as a range stays small");
}

void testTogether() {
    std::map<std::string, std::string> files = {
        {LinkedStyles::pathOf("a"), graph(kBass + out("x", "s", "rise"))},
        {LinkedStyles::pathOf("b"), graph("{\"id\":\"s\",\"type\":\"channel\",\"channel\":\"density[now]\"}" + out("x", "s", "rise"))},
        {LinkedStyles::pathOf("broken"), "{\"format\":1}"},
    };
    int reads = 0;
    std::vector<std::string> wrong;
    LinkedStyles all([&](const std::string& path) -> std::optional<std::string> {
        ++reads;
        const auto it = files.find(path);
        return it == files.end() ? std::nullopt : std::optional(it->second);
    }, [](const std::string&) { return std::vector<Property>{{"rise", 0.0f, 1.0f, 0.5f, 1, false, false}}; }, [&](const std::string& said) { wrong.push_back(said); });
    std::vector<std::string> on = {"plain", "", "plain", ""};
    check(!all.play(on) && !all.any() && all.of("plain") == nullptr, "a style without a file has no links");
    for (int i = 0; i < 10; ++i) {
        on = {"plain", "other", "", ""};
        all.play(on);
    }
    check(reads == 2, "and is looked for once");
    on = {"b", "", "a", "a"};
    check(all.play(on) && all.any() && (all.needs() & sound::kDetailMusic) != 0, "two at once, and what they need");
    check(!all.play(on), "the same again changes nothing");
    const std::shared_ptr<StyleLinks> a = all.of("a");
    const SceneParams look;
    all.listen(look, nullptr, 1);
    sound::AnalysisThread::Heard heard;
    heard.frame.bass = 1.0f;
    heard.frame.drive = 1.0f;
    heard.seconds = 0.01f;
    heard.clock.hop = 480;
    for (int i = 0; i < 100; ++i) {
        heard.position += 480;
        all.hop(heard);
        all.at(heard.position);
        all.frame(1.0f, 0.01f);
    }
    near(a->values(0)[0], 1.0f, 1e-5f, "each hears the hops");
    on = {"b", "", "", ""};
    all.play(on);
    on = {"a", "", "", ""};
    check(all.play(on) && all.needs() == 0, "needs go with the style");
    all.frame(1.0f, 0.01f);
    near(a->values(0)[0], 0.5f, 0, "one that comes back starts at rest");
    on = {"broken", "", "", ""};
    all.play(on);
    all.play(on);
    check(wrong.size() == 1 && all.of("broken") != nullptr && all.of("broken")->values(0)[0] == 0.5f, "a broken file is told once, and its style rests");
}

// Eight notes a second up and down a scale: played, the network's channels move a property by what it hears.
void testHeard() {
    constexpr int kRate = 48000;
    constexpr int kHop = 512;
    auto ring = std::make_shared<geode::audio::ingest::PcmRing>(1 << 17, 2, 4096);
    auto shared = std::make_shared<sound::SharedAnalysis>(ring, false);
    LinkedStyles all([](const std::string&) -> std::optional<std::string> {
        return graph("{\"id\":\"n\",\"type\":\"channel\",\"channel\":\"noteSet[count]\"},{\"id\":\"h\",\"type\":\"channel\",\"channel\":\"noteSet[highest]\"},{\"id\":\"r\",\"type\":\"channel\",\"channel\":\"run[distance]\"}" +
                     out("x", "n", "count") + out("y", "h", "high") + out("z", "r", "far"));
    }, [](const std::string&) { return std::vector<Property>{{"count", 0.0f, 12.0f, 0.0f, 1, false, false}, {"high", 0.0f, 130.0f, 0.0f, 1, false, false}, {"far", 0.0f, 1.0e6f, 0.0f, 1, false, false}}; },
                     [](const std::string& said) { check(false, said); });
    const std::vector<std::string> on = {"a"};
    all.play(on);
    const sound::SharedAnalysis::Asking asking(shared, all.needs());
    const SceneParams look;
    sound::interp::FrameReader reader;
    GeodeSoundFrame frame{};
    sound::Emotion::State feeling{};
    sound::interp::Hits hits;
    const int scale[] = {60, 62, 64, 65, 67, 69, 71, 72, 74, 76, 77, 79, 77, 76, 74, 72, 71, 69, 67, 65, 64, 62};
    std::vector<float> pcm(2 * kHop);
    float lowest = 1000.0f;
    float highest = 0.0f;
    int sounding = 0;
    int late = 0;
    double phase = 0.0;
    for (int i = 0; i < 8 * kRate / kHop; ++i) {
        for (int k = 0; k < kHop; ++k) {
            const int at = i * kHop + k;
            const int note = at / (kRate / 8);
            const double hz = 440.0 * std::exp2((scale[note % 22] - 69) / 12.0);
            const double into = static_cast<double>(at % (kRate / 8)) / kRate;
            phase += 2.0 * std::numbers::pi * hz / kRate;
            double y = 0.0;
            for (int h = 1; h <= 6; ++h) y += std::sin(phase * h) / (h * h);
            y *= 0.3 * std::min(into / 0.005, 1.0) * std::exp(-into * 6.0);
            pcm[static_cast<size_t>(2 * k)] = pcm[static_cast<size_t>(2 * k + 1)] = static_cast<float>(y);
        }
        ring->writeFloat(pcm.data(), kHop, 2, kRate);
        shared->thread().pump(0.0f);
        all.listen(look, asking.ring(), 0);
        const std::int64_t head = ring->headFrames();
        reader.read(shared->thread(), head, frame, feeling, hits, &all);
        all.at(head);
        all.frame(1.0f, static_cast<float>(kHop) / kRate);
        if (i < 3 * kRate / kHop) continue;
        ++late;
        const std::shared_ptr<StyleLinks> links = all.of("a");
        if (links->values(0)[0] < 0.5f * frame.drive) continue;
        ++sounding;
        lowest = std::min(lowest, links->values(1)[0]);
        highest = std::max(highest, links->values(1)[0]);
    }
    const float far = all.of("a")->values(2)[0];
    std::printf("a scale of eight notes a second: sounding %d of %d hops, pitch %.1f to %.1f, run travelled %.1f\n", sounding, late, static_cast<double>(lowest), static_cast<double>(highest), static_cast<double>(far));
    check(sounding > late / 2, "its notes are heard most of the time");
    check(highest - lowest > 8.0f, "their pitch goes up and down");
    check(far > 0.0f, "and the run travels");
}

void testFiles(const std::string& assets) {
    const auto read = [&](const std::string& path) -> std::optional<std::string> {
        std::ifstream in(assets + path, std::ios::binary);
        if (!in) return std::nullopt;
        std::ostringstream text;
        text << in.rdbuf();
        return text.str();
    };
    std::set<std::string> linked;
    if (std::filesystem::exists(assets + "sound_nodes/styles")) {
        for (const auto& file : std::filesystem::directory_iterator(assets + "sound_nodes/styles")) linked.insert(file.path().stem().string());
    }
    for (const std::string& id : linked) {
        check(catalogue::knows(id) && catalogue::resolveId(id) == id, id + ".json is a style's");
        std::string why;
        const std::vector<Property> has = propertiesOf(id, read, &why);
        check(why.empty(), id + ": " + why);
        const auto links = StyleLinks::load(*read(LinkedStyles::pathOf(id)), has, &why);
        check(links != nullptr, id + ".json: " + why);
        if (!links) continue;
        for (const sparks::Stream& stream : sparks::streamsIn(*read(LinkedStyles::pathOf(id)))) {
            check(std::filesystem::exists(assets + "effects/" + stream.effect + ".efk"), id + ": there is an effect named " + stream.effect);
        }
        std::set<int> moved;
        for (const Program::Out& o : links->player().program()->outs) moved.insert(o.target.property);
        for (size_t i = 0; i < has.size(); ++i) check(moved.contains(static_cast<int>(i)), id + ": its links move " + has[i].name);
    }
    // A shader's properties rest at 0 without a file, not where it says they do.
    for (const std::string& id : catalogue::allIds()) {
        if (!propertiesOf(id, read).empty()) check(linked.contains(id), id + " declares properties and has a file in sound_nodes/styles");
    }
    std::printf("%zu styles with links of their own\n", linked.size());
}

}  // namespace

int main(int argc, char** argv) {
    testDeclared();
    testMoves();
    testChannels();
    testTogether();
    testHeard();
    testFiles(argc > 1 ? argv[1] : "app/src/main/assets/");
    if (failures == 0) std::printf("style links: ok\n");
    return failures == 0 ? 0 : 1;
}

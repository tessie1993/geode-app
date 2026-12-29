// Host-side checks for the user's modulation document (core/viz/modulation/ModDocument, core/viz/modulation/ModCatalog and the
// handle-free half of api/geode_modulation_api.h): text installs have saved still reads, every forgiving
// read lands on a default or inside a range, each edit clamps, and the pickers list what the engine runs.
// Built and run by CI (.github/workflows/native-host-tests.yml, "Modulation document host tests"); no GL.
#include <cmath>
#include <cstdio>
#include <cstring>
#include <fstream>
#include <iterator>
#include <sstream>
#include <string>
#include <vector>

#include "api/geode_modulation_api.h"
#include "util/NumberText.hpp"
#include "viz/modulation/ModCatalog.hpp"
#include "viz/panel/CustomizeControls.hpp"
#include "viz/frame/ExtraEffects.hpp"
#include "viz/modulation/ModDocument.hpp"
#include "viz/modulation/ModTargets.hpp"
#include "viz/modulation/ReactionText.hpp"

using namespace geode::viz;

namespace {

int failures = 0;

void check(bool ok, const std::string& what) {
    if (!ok) {
        std::printf("FAIL: %s\n", what.c_str());
        ++failures;
    }
}

int ordinal(LfoTarget t) { return static_cast<int>(t); }

bool holds(const std::vector<int>& list, LfoTarget t) {
    for (int v : list) {
        if (v == ordinal(t)) return true;
    }
    return false;
}

// One wave slot and one envelope as nothing saved reads.
const char* const kDefaultLfo =
    "{\"enabled\":false,\"source\":\"LFO\",\"target\":\"NONE\",\"wave\":\"SINE\",\"rateSeconds\":2,\"depth\":0.3,"
    "\"polarity\":\"BIPOLAR\",\"curve\":\"LINEAR\",\"beats\":0,\"knob\":0,\"moment\":-1}";
const char* const kDefaultAdsr =
    "{\"enabled\":false,\"targets\":[],\"attack\":0.05,\"decay\":0.25,\"sustain\":0.5,\"release\":0.35,\"amount\":0.5,"
    "\"band\":\"BASS\",\"gateThreshold\":0.25,\"sustainTrack\":false,\"retrigger\":true,\"knob\":0,\"moment\":-1}";

std::string defaultLfos() { return std::string("[") + kDefaultLfo + "," + kDefaultLfo + "," + kDefaultLfo + "]"; }
std::string defaultAdsrs() { return std::string("[") + kDefaultAdsr + "," + kDefaultAdsr + "]"; }

// Three waves as installs have them saved: a float written as the double it widens to, a whole number
// without a fraction.
const char* const kSavedLfos =
    "[{\"enabled\":true,\"source\":\"BASS\",\"target\":\"ZOOM\",\"wave\":\"TRIANGLE\",\"rateSeconds\":4.5,"
    "\"depth\":0.30000001192092896,\"polarity\":\"POSITIVE\",\"curve\":\"SMOOTH\",\"beats\":8,\"knob\":0,\"moment\":-1},"
    "{\"enabled\":false,\"source\":\"LFO\",\"target\":\"NONE\",\"wave\":\"SINE\",\"rateSeconds\":2,"
    "\"depth\":0.30000001192092896,\"polarity\":\"BIPOLAR\",\"curve\":\"LINEAR\",\"beats\":0,\"knob\":0,\"moment\":-1},"
    "{\"enabled\":true,\"source\":\"LFO\",\"target\":\"MACRO\",\"wave\":\"RANDOM_GLIDE\",\"rateSeconds\":0.05000000074505806,"
    "\"depth\":0.75,\"polarity\":\"NEGATIVE\",\"curve\":\"EXPONENTIAL\",\"beats\":0,\"knob\":3,\"moment\":4}]";

// Two envelopes as installs have them saved.
const char* const kSavedAdsrs =
    "[{\"enabled\":true,\"targets\":[\"ZOOM\",\"BLOOM\"],\"attack\":0.05000000074505806,\"decay\":0.25,\"sustain\":0.5,"
    "\"release\":0.3499999940395355,\"amount\":0.5,\"band\":\"BASS\",\"gateThreshold\":0.25,\"sustainTrack\":false,"
    "\"retrigger\":true,\"knob\":0,\"moment\":-1},"
    "{\"enabled\":false,\"targets\":[],\"attack\":0.20000000298023224,\"decay\":1.5,\"sustain\":1,\"release\":2,"
    "\"amount\":1.5,\"band\":\"WIDTH\",\"gateThreshold\":0.05000000074505806,\"sustainTrack\":true,\"retrigger\":false,"
    "\"knob\":0,\"moment\":2}]";

// Routes as installs have them saved.
const char* const kSavedReactions =
    "reactions/2\n"
    "true|KICK|COLOR_SHIFT|JUMP|0.35|LINEAR|0.08|0.35\n"
    "true|SNARE_2|WARP|FOLLOW|0.6|SMOOTH|0.03|0.45\n"
    "false|KICK_4|ROTATION|STEP|-0.2|LINEAR|0.12|0.12";

void savedWavesRead() {
    ModDocument doc;
    doc.readLfos(kSavedLfos);
    const LfoConfig& a = doc.lfos[0];
    check(a.enabled && a.source == ModSource::Bass && a.target == LfoTarget::Zoom && a.wave == LfoWave::Triangle,
          "a saved wave keeps its switch, source, target and shape");
    check(a.rateSeconds == 4.5f && a.depth == 0.3f, "a saved wave keeps its period and depth");
    check(a.polarity == ModPolarity::Positive && a.curve == ModCurve::Smooth && a.beats == 8.0f,
          "a saved wave keeps its direction, curve and beat timing");
    check(a.knob == 0 && a.moment == -1, "a saved wave with no knob and no moment has neither");
    const LfoConfig& c = doc.lfos[2];
    check(c.target == LfoTarget::Macro && c.knob == 3 && c.moment == 4 && c.wave == LfoWave::RandomGlide,
          "a wave on a knob and a moment keeps both");
    check(c.rateSeconds == 0.05f && c.depth == 0.75f && c.polarity == ModPolarity::Negative, "the shortest period reads");

    const std::string text = doc.lfosText();
    const std::string want =
        std::string("[{\"enabled\":true,\"source\":\"BASS\",\"target\":\"ZOOM\",\"wave\":\"TRIANGLE\",\"rateSeconds\":4.5,"
                    "\"depth\":0.3,\"polarity\":\"POSITIVE\",\"curve\":\"SMOOTH\",\"beats\":8,\"knob\":0,\"moment\":-1},") +
        kDefaultLfo +
        ",{\"enabled\":true,\"source\":\"LFO\",\"target\":\"MACRO\",\"wave\":\"RANDOM_GLIDE\",\"rateSeconds\":0.05,"
        "\"depth\":0.75,\"polarity\":\"NEGATIVE\",\"curve\":\"EXPONENTIAL\",\"beats\":0,\"knob\":3,\"moment\":4}]";
    check(text == want, "the waves write back as: " + text);
    ModDocument again;
    again.readLfos(text);
    check(again.lfosText() == text, "what is written reads back to the same text");
}

void olderWavesRead() {
    // A slot from before the period was saved: a frequency, and a tempo lock nothing reads any more.
    ModDocument doc;
    doc.readLfos("[{\"enabled\":true,\"source\":\"LFO\",\"target\":\"ROTATION\",\"wave\":\"SINE\",\"rateHz\":0.25,"
                 "\"depth\":0.5,\"tempoSync\":true},"
                 "{\"enabled\":true,\"target\":\"WARP\",\"rateHz\":0},"
                 "{\"enabled\":true,\"target\":\"TWIST\",\"rateHz\":100}]");
    check(doc.lfos[0].rateSeconds == 4.0f && doc.lfos[0].target == LfoTarget::Rotation && doc.lfos[0].enabled,
          "a quarter of a cycle a second is a four second period");
    check(doc.lfos[0].beats == 0.0f && doc.lfos[0].moment == -1 && doc.lfos[0].knob == 0, "an older slot runs free");
    check(doc.lfos[1].rateSeconds == LfoConfig::kDefaultRateSeconds, "no frequency is the default period");
    check(doc.lfos[2].rateSeconds == LfoConfig::kMinRateSeconds, "a frequency too fast lands on the shortest period");
    check(doc.lfos[1].source == ModSource::Lfo && doc.lfos[1].wave == LfoWave::Sine && doc.lfos[1].depth == 0.3f,
          "fields an older slot never had take their defaults");

    ModDocument both;
    both.readLfos("[{\"rateSeconds\":7,\"rateHz\":0.5}]");
    check(both.lfos[0].rateSeconds == 7.0f, "a saved period wins over a frequency");
    ModDocument neither;
    neither.readLfos("[{\"enabled\":true}]");
    check(neither.lfos[0].rateSeconds == LfoConfig::kDefaultRateSeconds && neither.lfos[0].enabled, "no rate at all is the default");
}

void forgivingWaves() {
    const std::string defaults = defaultLfos();
    for (const char* text : {"", "not json", "{\"enabled\":true}", "[", "null", "42", "[1,\"two\",null]"}) {
        ModDocument doc;
        doc.readLfos(text);
        check(doc.lfosText() == defaults, std::string("text that holds no slot reads as the defaults: ") + text);
    }
    ModDocument fresh;
    check(fresh.lfosText() == defaults, "a new document writes the defaults: " + fresh.lfosText());

    ModDocument one;
    one.readLfos("[{\"enabled\":true,\"target\":\"ZOOM\"}]");
    check(one.lfos[0].enabled && one.lfos[0].target == LfoTarget::Zoom, "a short list fills its own slots");
    check(!one.lfos[1].enabled && one.lfos[2].target == LfoTarget::None, "a short list leaves the rest default");

    ModDocument many;
    many.readLfos(std::string("[") + kDefaultLfo + "," + kDefaultLfo + "," + kDefaultLfo +
                  ",{\"enabled\":true,\"target\":\"ZOOM\"}]");
    check(many.lfosText() == defaults, "slots past the last are ignored");

    ModDocument odd;
    odd.readLfos("[{\"enabled\":\"TRUE\",\"source\":\"THEREMIN\",\"target\":\"PULSE\",\"wave\":7,\"rateSeconds\":500,"
                 "\"depth\":7,\"polarity\":\"SIDEWAYS\",\"curve\":null,\"beats\":3,\"knob\":-4,\"moment\":99},"
                 "{\"rateSeconds\":\"4.5\",\"depth\":-2,\"beats\":16,\"knob\":\"12\",\"moment\":\"9\"},"
                 "{\"rateSeconds\":\"fast\",\"depth\":\"\",\"beats\":64,\"knob\":1000000,\"moment\":-7}]");
    const LfoConfig& a = odd.lfos[0];
    ModDocument pixelate;
    pixelate.readLfos("[{\"enabled\":true,\"target\":\"PIXELATE\",\"depth\":0.5}]");
    check(pixelate.lfos[0].target == LfoTarget::None, "a wave saved on the retired Pixelate moves nothing");
    check(a.enabled, "a quoted switch reads");
    check(a.source == ModSource::Lfo && a.target == LfoTarget::None && a.wave == LfoWave::Sine &&
              a.polarity == ModPolarity::Bipolar && a.curve == ModCurve::Linear,
          "a name nothing carries is the default");
    check(a.rateSeconds == LfoConfig::kMaxRateSeconds && a.depth == 1.0f, "a number past its range lands on the edge");
    check(a.beats == 0.0f && a.knob == 0 && a.moment == -1, "a period, knob or moment nothing offers is none");
    const LfoConfig& b = odd.lfos[1];
    check(b.rateSeconds == 4.5f && b.depth == 0.0f && b.beats == 16.0f && b.knob == 12 && b.moment == 9,
          "quoted numbers read; a depth below zero is zero");
    const LfoConfig& c = odd.lfos[2];
    check(c.rateSeconds == LfoConfig::kDefaultRateSeconds && c.depth == 0.3f && c.beats == 0.0f && c.knob == 0 && c.moment == -1,
          "text that is no number is the default");
}

// A preset's text comes from anyone: a quoted number too long to read in time is none, and a list of more values than
// any look has is no list.
void hostileWaves() {
    const std::string longest = "0." + std::string(geode::kMaxNumberChars - 2, '7');
    ModDocument numbers;
    numbers.readLfos("[{\"depth\":\"" + longest + "\"},{\"depth\":\"" + longest + "7\"}]");
    check(numbers.lfos[0].depth == 7.0f / 9.0f, "a quoted number at the limit reads");
    check(numbers.lfos[1].depth == 0.3f, "a quoted number past it is the default");

    std::string flood = "[{\"enabled\":true,\"target\":\"ZOOM\"}";
    for (int i = 0; i < 200'000; ++i) flood += ",0";
    ModDocument waves;
    waves.readLfos(flood + "]");
    check(waves.lfosText() == defaultLfos(), "a flood of values reads as the defaults");
}

void savedEnvelopesRead() {
    ModDocument doc;
    doc.readAdsrs(kSavedAdsrs);
    const AdsrConfig& a = doc.adsrs[0];
    check(a.enabled && a.targets.size() == 2 && a.targets[0] == LfoTarget::Zoom && a.targets[1] == LfoTarget::Bloom,
          "a saved envelope keeps its targets in order");
    check(a.attack == 0.05f && a.decay == 0.25f && a.sustain == 0.5f && a.release == 0.35f && a.amount == 0.5f,
          "a saved envelope keeps its stages");
    check(a.band == EnvBand::Bass && a.gateThreshold == 0.25f && !a.sustainTrack && a.retrigger && a.moment == -1,
          "a saved envelope keeps its gate");
    const AdsrConfig& b = doc.adsrs[1];
    check(!b.enabled && b.targets.empty() && b.attack == 0.2f && b.decay == 1.5f && b.sustain == 1.0f && b.release == 2.0f,
          "the second envelope reads");
    check(b.amount == 1.5f && b.band == EnvBand::Width && b.gateThreshold == 0.05f && b.sustainTrack && !b.retrigger && b.moment == 2,
          "its band, gate and moment read");

    const std::string text = doc.adsrsText();
    const std::string want =
        "[{\"enabled\":true,\"targets\":[\"ZOOM\",\"BLOOM\"],\"attack\":0.05,\"decay\":0.25,\"sustain\":0.5,\"release\":0.35,"
        "\"amount\":0.5,\"band\":\"BASS\",\"gateThreshold\":0.25,\"sustainTrack\":false,\"retrigger\":true,\"knob\":0,"
        "\"moment\":-1},"
        "{\"enabled\":false,\"targets\":[],\"attack\":0.2,\"decay\":1.5,\"sustain\":1,\"release\":2,\"amount\":1.5,"
        "\"band\":\"WIDTH\",\"gateThreshold\":0.05,\"sustainTrack\":true,\"retrigger\":false,\"knob\":0,\"moment\":2}]";
    check(text == want, "the envelopes write back as: " + text);
    ModDocument again;
    again.readAdsrs(text);
    check(again.adsrsText() == text, "what is written reads back to the same text");
}

void forgivingEnvelopes() {
    const std::string defaults = defaultAdsrs();
    for (const char* text : {"", "garbage", "{}", "[[],7]"}) {
        ModDocument doc;
        doc.readAdsrs(text);
        check(doc.adsrsText() == defaults, std::string("text that holds no envelope reads as the defaults: ") + text);
    }
    ModDocument fresh;
    check(fresh.adsrsText() == defaults, "a new document writes the defaults: " + fresh.adsrsText());

    // An envelope from before the gate, the knob and the moment were saved, with targets no build knows.
    ModDocument doc;
    doc.readAdsrs("[{\"enabled\":true,\"targets\":[\"ZOOM\",\"PULSE\",\"PIXELATE\",\"NONE\",7,\"ZOOM\",\"TWIST\"],\"attack\":0,\"decay\":9,"
                  "\"sustain\":-1,\"release\":0.001,\"amount\":4,\"band\":\"SUB\"}]");
    const AdsrConfig& a = doc.adsrs[0];
    check(a.targets.size() == 2 && a.targets[0] == LfoTarget::Zoom && a.targets[1] == LfoTarget::Twist,
          "a target nothing carries, nothing, and a repeat are dropped");
    check(a.attack == 0.005f && a.decay == 1.5f && a.sustain == 0.0f && a.release == 0.02f && a.amount == 1.5f,
          "each stage lands inside its range");
    check(a.band == EnvBand::Bass && a.gateThreshold == 0.25f && !a.sustainTrack && a.retrigger && a.knob == 0 && a.moment == -1,
          "fields an older envelope never had take their defaults");
    check(!doc.adsrs[1].enabled && doc.adsrs[1].targets.empty(), "a missing envelope is the default");
}

void savedReactionsRead() {
    ModDocument doc;
    check(doc.reactionsText().empty() && doc.handMask() == 0u, "a new document is Auto");
    doc.readReactions(kSavedReactions, hand::kAll);
    check(doc.hand.user && doc.hand.count == 3 && doc.handMask() == hand::kAll, "saved routes are the user's");
    check(doc.hand.routes[0].source == ReactSource::Kick && doc.hand.routes[0].target == LfoTarget::ColorShift &&
              doc.hand.routes[0].mode == ReactMode::Jump && doc.hand.routes[0].amount == 0.35f,
          "a saved route keeps its source, target, mode and amount");
    check(!doc.hand.routes[2].enabled && doc.hand.routes[2].amount == -0.2f, "a route switched off stays, switched off");
    check(doc.reactionsText() == kSavedReactions, "the routes write back as saved: " + doc.reactionsText());

    ModDocument stray;
    stray.readReactions(kSavedReactions, hand::kAll | 0x80000000u);
    check(stray.hand.user && stray.handMask() == hand::kAll, "a mask's stray bits are dropped");

    for (const char* text : {"", "[{\"source\":\"KICK\"}]", "reactions/1\ntrue|KICK|ZOOM|FOLLOW|0.3|LINEAR|0.05|0.3"}) {
        ModDocument none;
        none.readReactions(text, hand::kAll);
        check(!none.hand.user && none.reactionsText().empty() && none.handMask() == 0u,
              std::string("text that is no route list is Auto, whatever the mask: ") + text);
    }

    ModDocument empty;
    empty.readReactions("reactions/2", hand::kAll);
    check(empty.hand.user && empty.hand.count == 0 && empty.reactionsText() == "reactions/2",
          "an empty list is the user's: nothing plays");
}

// The retired Moments page saved a mask with a bit per moment it owned (Kick 1, Snare 2 .. Loudness 1 << 9) and
// left the route editor's bit (hand::kUnclaimed) off. Its edits do not map onto Song events (stepped and copied
// routes have no response), so such a list loads as Auto: its routes go, its Song events responses stay.
void retiredMomentsListsLoadAsAuto() {
    constexpr std::uint32_t kKickAndDrop = 1u | (1u << 4);
    ModDocument moments;
    moments.readReactions(kSavedReactions, kKickAndDrop);
    check(!moments.hand.user && moments.handMask() == 0u && moments.reactionsText().empty(),
          "a list only Moments owned is Auto, its routes dropped");

    const std::string withRow = std::string(kSavedReactions) + "\nrow|KICK|true";
    ModDocument kept;
    kept.readReactions(withRow, kKickAndDrop);
    check(!kept.hand.user && kept.reactionsText() == "reactions/2\nroutes|auto\nrow|KICK|true",
          "its Song events stay: " + kept.reactionsText());

    // A route editor list a moment was later handed back from: the route editor's work stays, as the whole list.
    ModDocument editor;
    editor.readReactions(kSavedReactions, hand::kAll & ~kKickAndDrop);
    check(editor.hand.user && editor.hand.count == 3 && editor.handMask() == hand::kAll,
          "a route editor list stays the user's whole list");

    const int handAll = static_cast<int>(hand::kAll);
    check(geode_mod_hand_load(kSavedReactions, 1, static_cast<int>(kKickAndDrop)) == 0, "a Moments-only mask loads as 0");
    check(geode_mod_hand_load(kSavedReactions, 1, static_cast<int>(hand::kAll & ~kKickAndDrop)) == handAll,
          "a route editor mask with moments handed back loads whole");
}

void reactionEdits() {
    // A style that deals nothing of its own, so what plays is exactly the user's.
    const StyleDna none{};
    const std::string style;
    ModDocument doc;
    doc.editReactions(none, static_cast<int>(ReactionEdit::RouteAdd), 0, 0, 0.0f);
    check(doc.hand.user && doc.hand.count == 1 && doc.handMask() == hand::kAll, "adding a route makes the list the user's");
    check(doc.hand.routes[0].enabled && doc.hand.routes[0].target != LfoTarget::None, "the added route plays and moves something");

    const int set = static_cast<int>(ReactionEdit::RouteSet);
    doc.editReactions(none, set, 0, static_cast<int>(RouteField::Amount), 99.0f);
    check(doc.hand.routes[0].amount == reactiontext::kMaxAmount, "a route's amount lands inside the matrix's range");
    doc.editReactions(none, set, 0, static_cast<int>(RouteField::Target), static_cast<float>(ordinal(LfoTarget::Twist)));
    check(doc.hand.routes[0].target == LfoTarget::Twist, "a route's target sets");
    doc.editReactions(none, set, 0, static_cast<int>(RouteField::Target), 0.0f);
    check(doc.hand.routes[0].target == LfoTarget::Twist, "a route never moves nothing");
    doc.editReactions(none, set, 0, static_cast<int>(RouteField::ReleaseSeconds), -4.0f);
    check(doc.hand.routes[0].releaseSeconds == 0.0f, "a fall time is never negative");

    const std::string before = doc.reactionsText();
    doc.editReactions(none, set, 5, 0, 1.0f);
    doc.editReactions(none, set, 0, kRouteFieldCount, 1.0f);
    doc.editReactions(none, kReactionEditCount, 0, 0, 1.0f);
    doc.editReactions(none, -1, 0, 0, 1.0f);
    doc.editReactions(none, static_cast<int>(ReactionEdit::RouteRemove), 3, 0, 0.0f);
    for (int retired = static_cast<int>(ReactionEdit::Retired3); retired <= static_cast<int>(ReactionEdit::Retired6); ++retired) {
        doc.editReactions(none, retired, 0, 0, 1.0f);
    }
    check(doc.reactionsText() == before, "an edit that names nothing, or a retired one, changes nothing");

    ModDocument read;
    read.readReactions(before, doc.handMask());
    check(read.hand.count == 1 && read.hand.routes[0].target == LfoTarget::Twist &&
              read.hand.routes[0].amount == reactiontext::kMaxAmount,
          "an edited list reads back from its text");

    for (int i = 0; i < ReactionEngine::kRoutes + 4; ++i) {
        doc.editReactions(none, static_cast<int>(ReactionEdit::RouteAdd), 0, 0, 0.0f);
    }
    check(doc.hand.count == ReactionEngine::kRoutes, "the matrix's room is the limit");
    float playing[ReactionEngine::kRoutes * kRouteValues] = {};
    const int wrote = doc.playingValues(none, style, playing, ReactionEngine::kRoutes * kRouteValues);
    check(wrote == ReactionEngine::kRoutes * kRouteValues, "every route that plays is listed");
    check(playing[static_cast<int>(RouteField::Target)] == static_cast<float>(ordinal(LfoTarget::Twist)),
          "a listed route carries its target's ordinal");

    doc.editReactions(none, static_cast<int>(ReactionEdit::RouteRemove), 0, 0, 0.0f);
    check(doc.hand.count == ReactionEngine::kRoutes - 1 && doc.hand.routes[0].target != LfoTarget::Twist,
          "removing a route closes the gap");
    doc.editReactions(none, static_cast<int>(ReactionEdit::Clear), 0, 0, 0.0f);
    check(!doc.hand.user && doc.reactionsText().empty() && doc.handMask() == 0u, "clearing is Auto again");
}

std::vector<int> offeredTo(const std::string& style, int picker) {
    std::vector<int> out(static_cast<size_t>(modtargets::kTargetCount) + 1);
    out.resize(static_cast<size_t>(ModDocument::targetsOffered(style, picker, out.data(), static_cast<int>(out.size()))));
    return out;
}

void pickers() {
    // No style: only what moves every style, which is what a picker must never lose.
    const std::vector<int> first = offeredTo("", 0);
    check(!first.empty() && first[0] == 0, "a wave's picker starts with nothing");
    check(holds(first, LfoTarget::Zoom) && holds(first, LfoTarget::Macro), "a wave may move a param and a knob");
    check(!holds(first, LfoTarget::Lfo1Rate) && holds(first, LfoTarget::Lfo2Rate) && holds(first, LfoTarget::Lfo3Depth),
          "a wave steers only a later wave");
    const std::vector<int> last = offeredTo("", LfoEngine::kSlots - 1);
    check(!holds(last, LfoTarget::Lfo1Rate) && !holds(last, LfoTarget::Lfo3Rate) && holds(last, LfoTarget::Zoom),
          "the last wave steers none");
    const std::vector<int> route = offeredTo("", modtargets::kPickerReaction);
    check(!holds(route, LfoTarget::None) && !holds(route, LfoTarget::Macro) && !holds(route, LfoTarget::Lfo2Rate) &&
              holds(route, LfoTarget::Zoom),
          "a route moves scene params only");
    for (const std::vector<int>* list : {&first, &last, &route}) {
        check(!holds(*list, LfoTarget::Retired5) && !holds(*list, LfoTarget::Retired13) && !holds(*list, LfoTarget::Retired25), "a retired target is never listed");
        for (size_t i = 1; i < list->size(); ++i) check((*list)[i - 1] < (*list)[i], "a picker lists in catalog order");
    }
    check(offeredTo("", LfoEngine::kSlots).empty() && offeredTo("", -7).empty(), "an unknown picker lists nothing");
    int two[2] = {-1, -1};
    check(ModDocument::targetsOffered("", 0, two, 2) == 2 && two[0] == 0, "a short buffer gets the first that fit");

}

bool hasLine(const std::string& text, const std::string& line);

// The style knobs as targets: a wave, an envelope and a route on one save it by the knob's field name and read it
// back; every picker lists them on a style that reads uKnob, none on one that does not.
void styleKnobTargets() {
    const auto flow = static_cast<LfoTarget>(modtable::kLegacyCount + 2);
    const auto tone = static_cast<LfoTarget>(modtable::kLegacyCount + 3);
    // A picker or a route's summary names a knob with its section, so "Flow" never reads as Flow strength or Flow curl.
    const char* const labels[] = {"Style · Pulse", "Style · Texture", "Style · Flow", "Style · Tone", "Style · Build", "Style · Space"};
    for (int k = 0; k < 6; ++k) {
        const auto t = static_cast<LfoTarget>(modtable::kLegacyCount + k);
        check(std::string(modcatalog::targetLabel(t)) == labels[k], std::string("a knob target reads ") + labels[k]);
        check(hasLine(modcatalog::text(), "target|" + std::to_string(83 + k) + "|" + modtargets::name(t) + "|" + labels[k] + "|" + (labels[k] + sizeof("Style · ") - 1)),
              std::string("the catalog's target row carries ") + labels[k]);
    }
    check(std::string(modcatalog::targetLabel(LfoTarget::Life)) == "Life", "a target outside the Style section keeps its label");
    ModDocument doc;
    doc.readLfos("[{\"enabled\":true,\"source\":\"LFO\",\"target\":\"knobFlow\",\"wave\":\"SINE\",\"rateSeconds\":4,"
                 "\"depth\":0.5,\"polarity\":\"BIPOLAR\",\"curve\":\"LINEAR\",\"beats\":0,\"knob\":0,\"moment\":-1}]");
    check(doc.lfos[0].enabled && doc.lfos[0].target == flow, "a saved wave on knobFlow reads its target");
    check(doc.lfosText().find("\"target\":\"knobFlow\"") != std::string::npos, "and writes it back by name");
    doc.readAdsrs("[{\"enabled\":true,\"targets\":[\"knobTone\",\"ZOOM\"],\"attack\":0.05,\"decay\":0.25,\"sustain\":0.5,"
                  "\"release\":0.35,\"amount\":0.5,\"band\":\"BASS\",\"gateThreshold\":0.25,\"sustainTrack\":false,"
                  "\"retrigger\":true,\"knob\":0,\"moment\":-1}]");
    check(doc.adsrs[0].enabled && doc.adsrsText().find("\"targets\":[\"knobTone\",\"ZOOM\"]") != std::string::npos,
          "an envelope on knobTone keeps it by name");
    const StyleDna none{};
    doc.editReactions(none, static_cast<int>(ReactionEdit::RouteAdd), 0, 0, 0.0f);
    doc.editReactions(none, static_cast<int>(ReactionEdit::RouteSet), 0, static_cast<int>(RouteField::Target), static_cast<float>(ordinal(tone)));
    check(doc.hand.routes[0].target == tone, "a route's target sets to a knob");
    ModDocument read;
    read.readReactions(doc.reactionsText(), doc.handMask());
    check(read.hand.count == 1 && read.hand.routes[0].target == tone && doc.reactionsText().find("|knobTone|") != std::string::npos,
          "a knob route reads back from its text");
    for (int picker = modtargets::kPickerReaction; picker < LfoEngine::kSlots; ++picker) {
        check(holds(offeredTo("plasma", picker), flow) && holds(offeredTo("arbor_willow", picker), tone),
              "every picker lists the knobs on a style that reads them");
        check(!holds(offeredTo("morph_world", picker), flow) && !holds(offeredTo("silk_web", picker), tone),
              "and never on one that does not");
    }
}

bool hasLine(const std::string& text, const std::string& line) {
    return text.rfind(line + "\n", 0) == 0 || text.find("\n" + line + "\n") != std::string::npos;
}

// A picker calls a target what Customize calls the control that writes its field, and files it by that control's key.
void targetsReadAsTheirControls() {
    for (int i = 1; i < modtargets::kTargetCount; ++i) {
        const auto t = static_cast<LfoTarget>(i);
        const std::string label = modcatalog::targetLabel(t);
        const std::string name = modtargets::name(t);
        // The retired print dots keep their field names at ordinals 91 and 92.
        if (name.rfind("RETIRED", 0) == 0 || name.rfind("halftone", 0) == 0) {
            check(label.empty() && std::string(modcatalog::targetControl(t)).empty(), name + " reads as nothing");
            continue;
        }
        check(!label.empty(), name + " has a label");
        const int slot = modtable::slotOf(i);
        const auto* control = slot == modtable::kNoSlot
                                  ? nullptr
                                  : customize::controlOfField(SceneParams::spec(static_cast<ParamSlot>(slot)).name);
        if (!control) continue;
        check(std::string(modcatalog::targetControl(t)) == control->key, name + " is filed by its control");
        if (label.rfind("Style · ", 0) != 0) check(label == customize::labelOf(*control), name + " reads as Customize does");
    }
}

void catalog() {
    const std::string& text = modcatalog::text();
    check(text.rfind("catalog|2\n", 0) == 0, "the catalog opens with its version");
    for (const char* line : {
             "count|waves|3",
             "count|envelopes|2",
             "count|routes|256",
             "range|lfo.rateSeconds|2|0.05|60",
             "range|lfo.depth|0.3|0|1",
             "range|adsr.attack|0.05|0.005|1",
             "range|adsr.release|0.35|0.02|2",
             "beats|0|0|Free",
             "beats|1|1|1 beat",
             "beats|6|32|32 beats",
             "target|0|NONE|None|",
             "target|5|RETIRED_5||",
             "target|15|COLOR_SHIFT|Colour shift|Hue shift",
             "target|16|PALETTE_MIX|Palette 2 amount|Palette",
             "target|69|LAYER_MIX|Layer mix|",
             "control|0|Palette|Palette",
             "control|3|Bloom|Glow",
             "source|0|LFO|Steady wave|0",
             "source|1|BASS|Bass band|1",
             "source|8|STEREO_PAN|L/R movement|0",
             "polarity|2|NEGATIVE|Down only",
             "curve|3|SMOOTH|S-curve",
             "wave|5|RANDOM_GLIDE|Random glide",
             "band|3|RMS|Level",
             "mode|0|FOLLOW|Follow",
             "group|0|LEVELS|Levels",
             "group|10|BEAT_GRID|Beat grid",
             "react|169|BASS_SPIKE|Bass spike|LEVELS|0",
             "react|161|BEAT_SIN_4|Sine, every 4 beats|BEAT_GRID|0",
             "moment|8|NOTE|Note",
         }) {
        check(hasLine(text, line), std::string("the catalog has the row: ") + line);
    }
    check(&modcatalog::text() == &text, "the catalog is built once");
    for (const char* gone : {"recipe|", "music|", "range|music."}) {
        check(text.find(std::string("\n") + gone) == std::string::npos, std::string("the retired Moments rows are gone: ") + gone);
    }

    // Every name the document writes is one it reads.
    for (int i = 0; i < modtargets::kTargetCount; ++i) {
        check(modcatalog::targetNamed(modtargets::name(static_cast<LfoTarget>(i))) == i, "a target reads by the name it saves as");
    }
    for (int i = 0; i < modcatalog::kSourceCount; ++i) {
        check(modcatalog::sourceNamed(modtargets::sourceName(static_cast<ModSource>(i))) == i, "a source reads by its name");
    }
    for (int i = 0; i < modcatalog::kWaveCount; ++i) {
        check(modcatalog::waveNamed(modtargets::waveName(static_cast<LfoWave>(i))) == i, "a shape reads by its name");
    }
    for (int i = 0; i < modcatalog::kBandCount; ++i) {
        check(modcatalog::bandNamed(modcatalog::bandName(static_cast<EnvBand>(i))) == i, "a band reads by its name");
    }
    check(modcatalog::targetNamed("") == -1 && modcatalog::targetNamed("zoom") == -1 && modcatalog::bandNamed("SUB") == -1,
          "a name nothing carries is no ordinal");
    check(modcatalog::beatChoice(0) == 0.0f && modcatalog::beatChoice(3) == 4.0f && modcatalog::beatChoice(99) == 0.0f,
          "the beat periods are the picker's");
}

// The "On a moment" picker's rows, byte-equal to the copy the shell's JVM tests read (ModTriggerRowsTest), in
// wire order: the picker sends back the ordinal it lists.
void momentRows(const char* fixture) {
    std::string rows;
    std::istringstream lines(modcatalog::text());
    for (std::string line; std::getline(lines, line);) {
        if (line.rfind("moment|", 0) == 0) rows += line + "\n";
    }
    std::ifstream in(fixture, std::ios::binary);
    std::stringstream want;
    want << in.rdbuf();
    check(in.good() || in.eof(), std::string("the moment fixture reads: ") + fixture);
    check(rows == want.str(), "the moment rows equal " + std::string(fixture) + ":\n" + rows);
    int n = 0;
    std::istringstream moments(rows);
    for (std::string line; std::getline(moments, line); ++n) {
        check(line.rfind("moment|" + std::to_string(n) + "|", 0) == 0, "the moments are in wire order: " + line);
    }
    check(n == kSourceMoments, "every moment a wave or an envelope can fire on is listed");
}

void abi() {
    char big[8192];
    const int need = geode_mod_matrix_read(nullptr, nullptr, big, sizeof big);
    check(need > 0 && need == static_cast<int>(std::strlen(big)), "nothing saved reads as the default matrix");
    check(geode_mod_matrix_read(kSavedLfos, nullptr, nullptr, 0) > 0, "a call with no buffer still says the length");
    char small[8];
    std::memset(small, 'x', sizeof small);
    check(geode_mod_matrix_read(nullptr, nullptr, small, sizeof small) == need && std::strlen(small) == sizeof small - 1 &&
              std::strncmp(small, big, sizeof small - 1) == 0,
          "a short buffer gets the start, terminated, and the length the whole text needs");
    char edited[8192];
    geode_mod_matrix_edit(big, GEODE_MATRIX_EDIT_ROUTE_ADD, 0, ordinal(LfoTarget::Warp), 2.0f, edited, sizeof edited);
    float row[GEODE_MATRIX_ROW_VALUES] = {};
    check(geode_mod_matrix_row_count(edited) == 1 &&
              geode_mod_matrix_row_values(edited, 0, "plasma", row, GEODE_MATRIX_ROW_VALUES) == GEODE_MATRIX_ROW_VALUES &&
              row[GEODE_MATRIX_ROW_SOURCE] == 2.0f && row[GEODE_MATRIX_ROW_DEST] == static_cast<float>(ordinal(LfoTarget::Warp)),
          "an added route reads back");
    char same[8192];
    geode_mod_matrix_edit(edited, 99, 0, 0, 1.0f, same, sizeof same);
    check(std::strcmp(same, edited) == 0, "an edit that names nothing hands back what came in");

    check(geode_mod_reactions_read(kSavedReactions, big, sizeof big) == static_cast<int>(std::strlen(kSavedReactions)) &&
              std::strcmp(big, kSavedReactions) == 0,
          "saved routes read as saved");
    check(geode_mod_reactions_read("[]", big, sizeof big) == 0 && big[0] == '\0', "text that is no route list is Auto");
    check(geode_mod_reactions_read(nullptr, big, sizeof big) == 0, "no saved routes is Auto");

    const int handAll = static_cast<int>(hand::kAll);
    check(geode_mod_hand_load(nullptr, 0, 0) == 0 && geode_mod_hand_load(nullptr, 1, 5) == 0, "no routes saved: the mask is 0");
    check(geode_mod_hand_load(kSavedReactions, 0, 0) == handAll, "routes saved before the mask existed are a whole list of the user's");
    check(geode_mod_hand_load(kSavedReactions, 1, handAll) == handAll, "routes with a saved mask keep it");
    check(geode_mod_hand_load(kSavedReactions, 1, -1) == handAll, "a damaged saved mask stays inside the mask bits and never reads as a drop");
    check(geode_mod_hand_load("[]", 1, 5) == -1 && geode_mod_hand_load("reactions/1|junk", 0, 0) == -1,
          "routes that no longer read are dropped, whatever mask sat beside them");

    int offered[4] = {};
    check(geode_mod_targets_offered(nullptr, GEODE_MOD_PICKER_REACTION, offered, 4) == 4 && offered[0] != 0,
          "the route editor's picker never lists nothing");
    check(std::string(geode_mod_catalog_text()) == modcatalog::text(), "the catalog crosses as it is built");
}

}  // namespace

int main(int argc, char** argv) {
    savedWavesRead();
    olderWavesRead();
    forgivingWaves();
    hostileWaves();
    savedEnvelopesRead();
    forgivingEnvelopes();
    savedReactionsRead();
    retiredMomentsListsLoadAsAuto();
    reactionEdits();
    pickers();
    styleKnobTargets();
    targetsReadAsTheirControls();
    catalog();
    momentRows(argc > 1 ? argv[1] : "core/tests/mod_catalog_music.txt");
    abi();
    if (failures) {
        std::printf("%d modulation document check(s) failed\n", failures);
        return 1;
    }
    std::printf("modulation document checks passed\n");
    return 0;
}

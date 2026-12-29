// Host-side checks for the modulation matrix's saved text and edits (core/viz/modulation/ModMatrixDocument), and for the
// waves and envelopes saved before it, which must keep their motion. No GL.
#include <algorithm>
#include <cmath>
#include <cstdio>
#include <string>
#include <vector>

#include "viz/modulation/ModCatalog.hpp"
#include "viz/modulation/ModMatrixDocument.hpp"
#include "viz/params/ParamsJson.hpp"

using namespace geode::viz;
namespace mm = geode::viz::modmatrix;

namespace {

int failures = 0;

void check(bool ok, const std::string& what) {
    if (!ok) {
        std::printf("FAIL: %s\n", what.c_str());
        ++failures;
    }
}

bool near(float a, float b, float tol = 1e-3f) { return std::fabs(a - b) <= tol; }

float lfoField(const mm::Document& d, int i, mm::LfoParam f) {
    float v[mm::kLfoParams]{};
    mm::lfoValues(d, i, v, mm::kLfoParams);
    return v[static_cast<int>(f)];
}

void set(mm::Document& d, mm::Edit op, int index, int field, float value) { mm::edit(d, op, index, field, value); }

void textRoundTrips() {
    mm::Document d;
    d.seed = 12345u;
    const auto lfo = [&d](mm::LfoParam f, float v) { set(d, mm::Edit::LfoSet, 4, static_cast<int>(f), v); };
    lfo(mm::LfoParam::Kind, 3);
    lfo(mm::LfoParam::Mode, 1);
    lfo(mm::LfoParam::Sync, 0);
    lfo(mm::LfoParam::Hz, 2.5f);
    lfo(mm::LfoParam::Smooth, 0.25f);
    const float drawn[] = {0.0f, 0.2f, 0.5f, 0.5f, 1.0f, 0.0f, 1.0f, 0.4f, 0.0f};
    mm::setShape(d, 1, drawn, 3);
    set(d, mm::Edit::EnvSet, 3, static_cast<int>(mm::EnvParam::Hold), 0.75f);
    set(d, mm::Edit::EnvSet, 3, static_cast<int>(mm::EnvParam::Gate), static_cast<float>(ReactSource::Level));
    set(d, mm::Edit::RouteAdd, 0, static_cast<int>(LfoTarget::Zoom), 2);
    set(d, mm::Edit::RouteAdd, 0, static_cast<int>(LfoTarget::Macro), mm::kSoundCode + static_cast<int>(ReactSource::Kick));
    set(d, mm::Edit::RouteSet, 1, static_cast<int>(mm::RowParam::Knob), 7);
    set(d, mm::Edit::RouteSet, 1, static_cast<int>(mm::RowParam::Aux), mm::kEnvCode + 2);
    set(d, mm::Edit::RouteSet, 1, static_cast<int>(mm::RowParam::Amount), -9.0f);
    const std::string text = mm::writeMatrix(d);
    const mm::Document back = mm::readMatrix(text);
    check(mm::writeMatrix(back) == text, "a matrix reads back as it was written");
    check(back.seed == 12345u && back.rowCount() == 2, "seed and rows survive");
    check(lfoField(back, 4, mm::LfoParam::Kind) == 3.0f && near(lfoField(back, 4, mm::LfoParam::Hz), 2.5f), "LFO fields survive");
    check(lfoField(back, 1, mm::LfoParam::Shape) == -1.0f && back.lfos[1].shape.count == 3, "a drawn shape survives");
    float row[mm::kRowValues]{};
    check(mm::rowValues(back, 1, "plasma", row, mm::kRowValues) == mm::kRowValues, "a row's values");
    check(row[static_cast<int>(mm::RowParam::Amount)] == -mm::kMaxAmount, "an amount is held to range");
    check(row[static_cast<int>(mm::RowParam::Knob)] == 7.0f && row[static_cast<int>(mm::RowParam::Aux)] == mm::kEnvCode + 2,
          "knob and aux survive");
    set(d, mm::Edit::RouteRemove, 0, 0, 0);
    check(d.rowCount() == 1 && d.rows[0].dest == LfoTarget::Macro, "removing a row moves the rest up");
    set(d, mm::Edit::Clear, 0, 0, 0);
    check(mm::writeMatrix(d) == mm::writeMatrix(mm::Document{}), "clear is the defaults");
}

void readingForgives() {
    for (const char* text : {"", "nonsense", "{}", "{\"matrix\":1,\"lfos\":7,\"rows\":[1,{}]}"}) {
        check(mm::writeMatrix(mm::readMatrix(text)) == mm::writeMatrix(mm::Document{}), std::string("defaults for ") + text);
    }
    check(mm::writeMatrix(mm::readDocument("", "")) == mm::writeMatrix(mm::Document{}), "nothing saved is the defaults");
}

// Every slot filled and every shape drawn at its most points, the largest matrix there is, reads; a text of more values
// than any look has does not.
void theFullestReadsAndAFloodDoesNot() {
    mm::Document d;
    std::vector<float> points;
    for (int p = 0; p < mm::kMaxPoints; ++p) {
        points.insert(points.end(), {static_cast<float>(p) / static_cast<float>(mm::kMaxPoints - 1), 0.123456f, 0.5f});
    }
    for (int i = 0; i < mm::kLfos; ++i) mm::setShape(d, i, points.data(), mm::kMaxPoints);
    for (int i = 0; i < mm::kRows; ++i) set(d, mm::Edit::RouteAdd, 0, static_cast<int>(LfoTarget::Zoom), 2);
    const std::string text = mm::writeMatrix(d);
    const mm::Document back = mm::readMatrix(text);
    check(back.rowCount() == mm::kRows && back.lfos[5].shape.count == mm::kMaxPoints && mm::writeMatrix(back) == text,
          "the fullest matrix reads back");
    // Each value but the last of its list or object is followed by a comma.
    check(std::count(text.begin(), text.end(), ',') * 10 < static_cast<long>(kLookLimits.maxValues), "with room to spare");

    std::string flood = text.substr(0, text.size() - 1) + ",\"x\":[0";
    for (int i = 0; i < 200'000; ++i) flood += ",0";
    check(mm::writeMatrix(mm::readMatrix(flood + "]}")) == mm::writeMatrix(mm::Document{}), "a flood of values reads as the defaults");
}

void savedWavesKeepTheirMotion() {
    const char* lfos =
        R"([{"enabled":true,"target":"ZOOM","wave":"SINE","rateSeconds":4,"depth":0.5,"polarity":"BIPOLAR","curve":"SMOOTH"},)"
        R"({"enabled":false,"source":"BASS","target":"WARP","depth":0.4,"polarity":"NEGATIVE"},)"
        R"({"enabled":true,"target":"KNOB_UNKNOWN"}])";
    const mm::Document d = mm::readDocument(lfos, "");
    check(d.rowCount() == 2, "each pointed wave is a row");
    check(d.rows[0].on && d.rows[0].dest == LfoTarget::Zoom && d.rows[0].bipolar && near(d.rows[0].amount, 0.5f) &&
              d.rows[0].curve == ModCurve::Smooth,
          "the row keeps target, depth, direction and curve");
    check(!d.rows[1].on && d.rows[1].source.kind == mm::SourceKind::Sound && near(d.rows[1].amount, -0.4f) && !d.rows[1].bipolar,
          "a follower becomes a sound source, switched off stays off");
    check(near(d.lfos[0].hz, 0.25f) && !d.lfos[0].sync, "the period becomes a rate");

    // The converted row moves its field as the old wave did, at every point of the cycle.
    geode::viz::LfoEngine old;
    old.configs[0] = waves::Set{}[0];
    ModDocument legacy;
    legacy.readLfos(lfos);
    old.configs[0] = legacy.lfos[0];
    mm::Engine now;
    now.doc = d;
    const GeodeSoundFrame quiet{};
    ReactSignals sig;
    for (int f = 1; f <= 200; ++f) {
        const float a = old.tick(1.0f / 60.0f, quiet)[0];
        now.tick(1.0f / 60.0f, quiet, sig, {f / 60.0, 0u});
        check(near(a, now.rowValue(0), 2e-2f), "sine wave and its row agree at frame " + std::to_string(f));
    }
}

void savedEnvelopesKeepTheirMotion() {
    const char* adsrs = R"([{"enabled":true,"targets":["ZOOM","WARP"],"attack":0.1,"decay":0.2,"sustain":0.3,"release":0.4,)"
                        R"("amount":1.2,"band":"RMS","gateThreshold":0.4,"sustainTrack":true,"retrigger":false}])";
    const mm::Document d = mm::readDocument("", adsrs);
    check(d.rowCount() == 2, "an envelope's targets are its rows");
    for (int i = 0; i < 2; ++i) {
        const mm::Row& r = d.rows[static_cast<size_t>(i)];
        check(r.source == mm::Source{mm::SourceKind::Env, 0} && near(r.amount, 1.2f) && r.on && !r.bipolar, "amount and switch");
    }
    const mm::EnvConfig& e = d.envs[0];
    check(near(e.attack, 0.1f) && near(e.decay, 0.2f) && near(e.sustain, 0.3f) && near(e.release, 0.4f), "stages");
    check(e.trigger == static_cast<int>(ReactSource::Onset) && e.gate == static_cast<int>(ReactSource::Level) &&
              near(e.threshold, 0.4f) && e.track && !e.retrigger,
          "trigger, gate and switches");
}

void wavesForTheRandomiser() {
    mm::Document d;
    geode::viz::LfoConfig w;
    w.enabled = true;
    w.target = LfoTarget::Warp;
    w.wave = LfoWave::Saw;
    w.rateSeconds = 8.0f;
    w.depth = 0.25f;
    w.polarity = ModPolarity::Negative;
    mm::setWave(d, 1, w);
    const waves::Set back = mm::wavesOf(d);
    check(back[1].enabled && back[1].target == LfoTarget::Warp && near(back[1].depth, 0.25f) && back[1].polarity == ModPolarity::Negative &&
              near(back[1].rateSeconds, 8.0f),
          "a rolled wave reads back");
    mm::setWave(d, 1, geode::viz::LfoConfig{});
    check(d.rowCount() == 0, "a wave with no target leaves no row");
}

// A picker's names are the ones a saved matrix carries.
void theCatalogNamesWhatIsSaved() {
    const std::string& catalog = modcatalog::text();
    const auto named = [&catalog](const char* kind, int ordinal, const std::string& name) {
        check(catalog.find(std::string(kind) + "|" + std::to_string(ordinal) + "|" + name + "|") != std::string::npos,
              std::string(kind) + " lists " + name);
    };
    for (int i = 0; i < 6; ++i) {
        mm::Document d;
        set(d, mm::Edit::LfoSet, 0, static_cast<int>(mm::LfoParam::Kind), static_cast<float>(i % 5));
        set(d, mm::Edit::LfoSet, 0, static_cast<int>(mm::LfoParam::Mode), static_cast<float>(i % 3));
        set(d, mm::Edit::LfoSet, 0, static_cast<int>(mm::LfoParam::Feel), static_cast<float>(i % 3));
        mm::Document shaped = d;
        set(shaped, mm::Edit::LfoSet, 0, static_cast<int>(mm::LfoParam::Shape), static_cast<float>(i));
        const std::string text = mm::writeMatrix(shaped);
        const auto first = [&text](const std::string& key) {
            const size_t at = text.find("\"" + key + "\":\"") + key.size() + 4;
            return text.substr(at, text.find('"', at) - at);
        };
        const float kind = lfoField(shaped, 0, mm::LfoParam::Kind);
        named("lfoKind", static_cast<int>(kind), first("kind"));
        named("lfoMode", i % 3, first("mode"));
        named("lfoFeel", i % 3, first("feel"));
        named("lfoShape", i, first("shape"));
        check(mm::writeMatrix(mm::readMatrix(text)) == text, "every choice reads back");
    }
}

}  // namespace

int main() {
    theCatalogNamesWhatIsSaved();
    textRoundTrips();
    readingForgives();
    theFullestReadsAndAFloodDoesNot();
    savedWavesKeepTheirMotion();
    savedEnvelopesKeepTheirMotion();
    wavesForTheRandomiser();
    if (failures == 0) std::printf("mod_matrix_document_test: ok\n");
    return failures == 0 ? 0 : 1;
}

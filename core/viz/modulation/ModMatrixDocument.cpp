#include "viz/modulation/ModMatrixDocument.hpp"

#include <algorithm>
#include <cmath>
#include <optional>

#include "util/Json.hpp"
#include "util/TableNumber.hpp"
#include "viz/modulation/ModCatalog.hpp"
#include "viz/modulation/ModTargets.hpp"

namespace geode::viz::modmatrix {

namespace {

using json::Value;

constexpr std::array kKindNames{"SHAPE", "SAMPLE_HOLD", "RANDOM_SMOOTH", "LORENZ", "ROSSLER"};
constexpr std::array kModeNames{"FREE", "RETRIG", "ONE_SHOT"};
constexpr std::array kFeelNames{"STRAIGHT", "TRIPLET", "DOTTED"};
constexpr std::array kShapeNames{"TRIANGLE", "SINE", "SAW_DOWN", "SAW_UP", "SQUARE", "EXP_DOWN"};
static_assert(kKindNames.size() == static_cast<size_t>(LfoKind::Rossler) + 1);
static_assert(kModeNames.size() == static_cast<size_t>(LfoMode::OneShot) + 1);
static_assert(kFeelNames.size() == static_cast<size_t>(BeatFeel::Dotted) + 1);
static_assert(kShapeNames.size() == static_cast<size_t>(ShapePreset::ExpDown) + 1);

// One float field's range. The defaults are the structs' own.
struct Range {
    float min;
    float max;
};
constexpr Range kHzRange{kMinHz, kMaxHz};
constexpr Range kBeatsRange{0.0625f, 32.0f};
constexpr Range kUnit{0.0f, 1.0f};
constexpr Range kBend{-1.0f, 1.0f};
constexpr Range kDelayRange{0.0f, 10.0f};
constexpr Range kSmoothRange{0.0f, 2.0f};
constexpr Range kStageRange{0.0f, 5.0f};
constexpr Range kReleaseRange{0.0f, 10.0f};
constexpr Range kThresholdRange{0.01f, 1.0f};
constexpr Range kAmountRange{-kMaxAmount, kMaxAmount};

// Holds `into` when the value is no number.
void set(float& into, double value, Range r) {
    if (std::isfinite(value)) into = static_cast<float>(std::clamp(value, static_cast<double>(r.min), static_cast<double>(r.max)));
}

// The ordinal `value` names in 0..count-1, or -1.
int ordinalOf(double value, int count) {
    if (!std::isfinite(value)) return -1;
    const double r = std::round(value);
    return r >= 0.0 && r < count ? static_cast<int>(r) : -1;
}

int knobOf(double v) { return std::isfinite(v) && v >= 1.0 && v <= 999999.0 ? static_cast<int>(v) : 0; }

int presetOf(const LfoShape& s) {
    for (int p = 0; p < static_cast<int>(kShapeNames.size()); ++p) {
        const LfoShape want = LfoShape::preset(static_cast<ShapePreset>(p));
        bool same = want.count == s.count;
        for (int i = 0; same && i < s.count; ++i) {
            const ShapePoint& a = want.points[static_cast<size_t>(i)];
            const ShapePoint& b = s.points[static_cast<size_t>(i)];
            same = std::fabs(a.x - b.x) < 1e-4f && std::fabs(a.y - b.y) < 1e-4f && std::fabs(a.curve - b.curve) < 1e-4f;
        }
        if (same) return p;
    }
    return -1;
}

// ── reading ─────────────────────────────────────────────────────────────────────────────────────────

double numberOf(const Value& o, const char* key) {
    const Value* v = o.get(key);
    if (!v || v->kind() != Value::Kind::Number) return std::nan("");
    return v->number();
}

bool boolOf(const Value& o, const char* key, bool fallback) {
    const Value* v = o.get(key);
    return v && v->kind() == Value::Kind::Bool ? v->boolValue() : fallback;
}

std::string nameOf(const Value& o, const char* key) { return o.optString(key); }

template <typename Names>
int indexIn(const Names& names, std::string_view name) {
    for (size_t i = 0; i < names.size(); ++i) {
        if (name == names[i]) return static_cast<int>(i);
    }
    return -1;
}

template <typename E, typename Names>
void enumOf(E& into, const Value& o, const char* key, const Names& names) {
    if (const int i = indexIn(names, nameOf(o, key)); i >= 0) into = static_cast<E>(i);
}

int reactNamed(std::string_view name) {
    for (int i = 0; i < kReactSourceCount; ++i) {
        if (name == reactSourceInfo(static_cast<ReactSource>(i)).name) return i;
    }
    return -1;
}

// A saved trigger or gate: NONE is none, an unknown name keeps what was there.
void triggerOf(int& into, const Value& o, const char* key) {
    const std::string name = nameOf(o, key);
    if (name == "NONE") {
        into = -1;
    } else if (const int i = reactNamed(name); i >= 0) {
        into = i;
    }
}

Source sourceNamed(std::string_view name) {
    constexpr std::string_view kSound = "SOUND:";
    if (name.substr(0, kSound.size()) == kSound) {
        const int i = reactNamed(name.substr(kSound.size()));
        return i >= 0 ? Source{SourceKind::Sound, i} : Source{};
    }
    for (int i = 0; i < kLfos; ++i) {
        if (name == "LFO" + std::to_string(i + 1)) return {SourceKind::Lfo, i};
    }
    for (int i = 0; i < kEnvs; ++i) {
        if (name == "ENV" + std::to_string(i + 1)) return {SourceKind::Env, i};
    }
    return {};
}

void readLfo(geode::viz::modmatrix::LfoConfig& c, const Value& o) {
    enumOf(c.kind, o, "kind", kKindNames);
    enumOf(c.mode, o, "mode", kModeNames);
    c.sync = boolOf(o, "sync", c.sync);
    set(c.hz, numberOf(o, "hz"), kHzRange);
    set(c.beats, numberOf(o, "beats"), kBeatsRange);
    enumOf(c.feel, o, "feel", kFeelNames);
    set(c.phase, numberOf(o, "phase"), kUnit);
    set(c.delay, numberOf(o, "delay"), kDelayRange);
    set(c.rise, numberOf(o, "rise"), kDelayRange);
    set(c.smooth, numberOf(o, "smooth"), kSmoothRange);
    triggerOf(c.trigger, o, "trigger");
    if (const int p = indexIn(kShapeNames, nameOf(o, "shape")); p >= 0) {
        c.shape = LfoShape::preset(static_cast<ShapePreset>(p));
    } else if (const Value* points = o.get("points"); points && points->kind() == Value::Kind::Array) {
        LfoShape s;
        for (const Value& point : points->array()) {
            if (s.count >= kMaxPoints) break;
            if (point.kind() != Value::Kind::Array || point.array().size() < 3) continue;
            const auto at = [&point](size_t i) { return static_cast<float>(point.array()[i].number()); };
            s.points[static_cast<size_t>(s.count++)] = {at(0), at(1), at(2)};
        }
        s.normalize();
        c.shape = s;
    }
}

void readEnv(EnvConfig& c, const Value& o) {
    set(c.attack, numberOf(o, "attack"), kStageRange);
    set(c.hold, numberOf(o, "hold"), kStageRange);
    set(c.decay, numberOf(o, "decay"), kStageRange);
    set(c.sustain, numberOf(o, "sustain"), kUnit);
    set(c.release, numberOf(o, "release"), kReleaseRange);
    set(c.attackCurve, numberOf(o, "attackCurve"), kBend);
    set(c.decayCurve, numberOf(o, "decayCurve"), kBend);
    set(c.releaseCurve, numberOf(o, "releaseCurve"), kBend);
    triggerOf(c.trigger, o, "trigger");
    set(c.threshold, numberOf(o, "threshold"), kThresholdRange);
    triggerOf(c.gate, o, "gate");
    c.retrigger = boolOf(o, "retrigger", c.retrigger);
    c.track = boolOf(o, "track", c.track);
}

Row readRow(const Value& o) {
    Row r;
    r.on = boolOf(o, "on", r.on);
    r.source = sourceNamed(nameOf(o, "source"));
    if (const int i = modcatalog::curveNamed(nameOf(o, "curve")); i >= 0) r.curve = static_cast<ModCurve>(i);
    set(r.amount, numberOf(o, "amount"), kAmountRange);
    r.bipolar = boolOf(o, "bipolar", r.bipolar);
    if (const int i = modcatalog::targetNamed(nameOf(o, "dest")); i >= 0) r.dest = static_cast<LfoTarget>(i);
    r.knob = knobOf(numberOf(o, "knob"));
    r.aux = sourceNamed(nameOf(o, "aux"));
    r.auxInvert = boolOf(o, "auxInvert", r.auxInvert);
    return r;
}

// ── writing ─────────────────────────────────────────────────────────────────────────────────────────

std::string number(float v) { return std::isfinite(v) ? tableNumber(v) : std::string("0"); }
std::string quoted(const std::string& s) { return "\"" + s + "\""; }
std::string flag(bool on) { return on ? "true" : "false"; }

void put(std::string& out, const char* key, const std::string& value) {
    if (out.back() != '{') out += ',';
    out += quoted(key) + ":" + value;
}

std::string triggerName(int i) {
    return quoted(i >= 0 && i < kReactSourceCount ? reactSourceInfo(static_cast<ReactSource>(i)).name : "NONE");
}

std::string sourceName(Source s) {
    switch (s.kind) {
        case SourceKind::None: break;
        case SourceKind::Lfo: return quoted("LFO" + std::to_string(s.index + 1));
        case SourceKind::Env: return quoted("ENV" + std::to_string(s.index + 1));
        case SourceKind::Sound:
            if (s.index >= 0 && s.index < kReactSourceCount) {
                return quoted(std::string("SOUND:") + reactSourceInfo(static_cast<ReactSource>(s.index)).name);
            }
            break;
    }
    return quoted("NONE");
}

// ── migration ───────────────────────────────────────────────────────────────────────────────────────

ReactSource soundOf(ModSource s) {
    switch (s) {
        case ModSource::Lfo:
        case ModSource::Bass: return ReactSource::BassAtt;
        case ModSource::Mid: return ReactSource::MidAtt;
        case ModSource::Treble: return ReactSource::TrebleAtt;
        case ModSource::Level: return ReactSource::Level;
        case ModSource::Brightness: return ReactSource::Centroid;
        case ModSource::Transient: return ReactSource::TransientEnv;
        case ModSource::StereoWidth: return ReactSource::StereoWidth;
        case ModSource::StereoPan: return ReactSource::StereoPan;
    }
    return ReactSource::BassAtt;
}

ReactSource soundOf(EnvBand b) {
    switch (b) {
        case EnvBand::Bass: return ReactSource::BassAtt;
        case EnvBand::Mid: return ReactSource::MidAtt;
        case EnvBand::Treble: return ReactSource::TrebleAtt;
        case EnvBand::Rms: return ReactSource::Level;
        case EnvBand::Brightness: return ReactSource::Centroid;
        case EnvBand::Width: return ReactSource::StereoWidth;
    }
    return ReactSource::BassAtt;
}

void setOscillator(geode::viz::modmatrix::LfoConfig& l, const geode::viz::LfoConfig& w) {
    l = {};
    // The old waves on the new shapes: the same start, the same direction.
    switch (w.wave) {
        case LfoWave::Sine: l.shape = LfoShape::preset(ShapePreset::Sine); l.phase = 0.25f; break;
        case LfoWave::Triangle: l.shape = LfoShape::preset(ShapePreset::Triangle); l.phase = 0.5f; break;
        case LfoWave::Saw: l.shape = LfoShape::preset(ShapePreset::SawUp); break;
        case LfoWave::Square: l.shape = LfoShape::preset(ShapePreset::Square); break;
        case LfoWave::Random: l.kind = LfoKind::SampleHold; break;
        case LfoWave::RandomGlide: l.kind = LfoKind::RandomSmooth; break;
    }
    set(l.hz, 1.0 / std::max(w.rateSeconds, 0.001f), kHzRange);
    l.sync = w.beats >= 1.0f && w.moment < 0;
    if (w.beats >= 1.0f) set(l.beats, w.beats, kBeatsRange);
    if (w.moment >= 0) {
        l.mode = LfoMode::Retrig;
        l.trigger = static_cast<int>(momentTrigger(static_cast<Moment>(w.moment)));
    }
}

Row rowOf(const geode::viz::LfoConfig& w, int slot) {
    Row r;
    r.on = w.enabled;
    r.source = w.source == ModSource::Lfo ? Source{SourceKind::Lfo, slot} : Source{SourceKind::Sound, static_cast<int>(soundOf(w.source))};
    r.curve = w.curve;
    set(r.amount, w.polarity == ModPolarity::Negative ? -w.depth : w.depth, kAmountRange);
    r.bipolar = w.polarity == ModPolarity::Bipolar;
    r.dest = w.target;
    r.knob = w.knob;
    return r;
}

void addRow(Document& doc, const Row& r) {
    const int n = doc.rowCount();
    if (n < kRows) doc.rows[static_cast<size_t>(n)] = r;
}

// The row a wave of LFO `slot` is: the first that reads it, or for a follower none.
int firstRowOf(const Document& doc, int slot) {
    for (int i = 0; i < doc.rowCount(); ++i) {
        if (doc.rows[static_cast<size_t>(i)].source == Source{SourceKind::Lfo, slot}) return i;
    }
    return -1;
}

template <typename T>
int copyOut(const T* values, int count, T* out, int capacity) {
    if (!out || capacity <= 0) return 0;
    const int n = std::min(count, capacity);
    std::copy_n(values, n, out);
    return n;
}

float asFloat(bool b) { return b ? 1.0f : 0.0f; }

}  // namespace

int sourceCode(Source s) {
    switch (s.kind) {
        case SourceKind::None: break;
        case SourceKind::Lfo: return 1 + s.index;
        case SourceKind::Env: return kEnvCode + s.index;
        case SourceKind::Sound: return kSoundCode + s.index;
    }
    return 0;
}

Source sourceOfCode(int code) {
    if (code >= 1 && code <= kLfos) return {SourceKind::Lfo, code - 1};
    if (code >= kEnvCode && code < kEnvCode + kEnvs) return {SourceKind::Env, code - kEnvCode};
    if (code >= kSoundCode && code < kSoundCode + kReactSourceCount) return {SourceKind::Sound, code - kSoundCode};
    return {};
}

Document readMatrix(std::string_view text) {
    Document doc;
    const std::optional<Value> root = json::parse(std::string(text));
    if (!root || root->kind() != Value::Kind::Object || !root->get("matrix")) return doc;
    const Value& o = *root;
    if (const double seed = numberOf(o, "seed"); seed >= 0.0 && seed <= 4294967295.0) doc.seed = static_cast<std::uint32_t>(seed);
    const auto each = [&o](const char* key, int limit, auto&& read) {
        const Value* list = o.get(key);
        if (!list || list->kind() != Value::Kind::Array) return;
        for (size_t i = 0; i < list->array().size() && static_cast<int>(i) < limit; ++i) {
            if (list->array()[i].kind() == Value::Kind::Object) read(i, list->array()[i]);
        }
    };
    each("lfos", kLfos, [&doc](size_t i, const Value& v) { readLfo(doc.lfos[i], v); });
    each("envs", kEnvs, [&doc](size_t i, const Value& v) { readEnv(doc.envs[i], v); });
    each("rows", kRows, [&doc](size_t, const Value& v) {
        const Row r = readRow(v);
        if (r.source.kind != SourceKind::None) addRow(doc, r);
    });
    return doc;
}

std::string writeMatrix(const Document& doc) {
    std::string out = "{\"matrix\":1,\"seed\":" + std::to_string(doc.seed) + ",\"lfos\":[";
    for (size_t i = 0; i < doc.lfos.size(); ++i) {
        const geode::viz::modmatrix::LfoConfig& c = doc.lfos[i];
        out += i == 0 ? "{" : ",{";
        put(out, "kind", quoted(kKindNames[static_cast<size_t>(c.kind)]));
        put(out, "mode", quoted(kModeNames[static_cast<size_t>(c.mode)]));
        put(out, "sync", flag(c.sync));
        put(out, "hz", number(c.hz));
        put(out, "beats", number(c.beats));
        put(out, "feel", quoted(kFeelNames[static_cast<size_t>(c.feel)]));
        put(out, "phase", number(c.phase));
        put(out, "delay", number(c.delay));
        put(out, "rise", number(c.rise));
        put(out, "smooth", number(c.smooth));
        put(out, "trigger", triggerName(c.trigger));
        if (const int p = presetOf(c.shape); p >= 0) {
            put(out, "shape", quoted(kShapeNames[static_cast<size_t>(p)]));
        } else {
            std::string points = "[";
            for (int k = 0; k < c.shape.count; ++k) {
                const ShapePoint& q = c.shape.points[static_cast<size_t>(k)];
                points += std::string(k == 0 ? "[" : ",[") + number(q.x) + "," + number(q.y) + "," + number(q.curve) + "]";
            }
            put(out, "points", points + "]");
        }
        out += '}';
    }
    out += "],\"envs\":[";
    for (size_t i = 0; i < doc.envs.size(); ++i) {
        const EnvConfig& c = doc.envs[i];
        out += i == 0 ? "{" : ",{";
        put(out, "attack", number(c.attack));
        put(out, "hold", number(c.hold));
        put(out, "decay", number(c.decay));
        put(out, "sustain", number(c.sustain));
        put(out, "release", number(c.release));
        put(out, "attackCurve", number(c.attackCurve));
        put(out, "decayCurve", number(c.decayCurve));
        put(out, "releaseCurve", number(c.releaseCurve));
        put(out, "trigger", triggerName(c.trigger));
        put(out, "threshold", number(c.threshold));
        put(out, "gate", triggerName(c.gate));
        put(out, "retrigger", flag(c.retrigger));
        put(out, "track", flag(c.track));
        out += '}';
    }
    out += "],\"rows\":[";
    for (int i = 0; i < doc.rowCount(); ++i) {
        const Row& r = doc.rows[static_cast<size_t>(i)];
        out += i == 0 ? "{" : ",{";
        put(out, "on", flag(r.on));
        put(out, "source", sourceName(r.source));
        put(out, "curve", quoted(modtargets::curveName(r.curve)));
        put(out, "amount", number(r.amount));
        put(out, "bipolar", flag(r.bipolar));
        put(out, "dest", quoted(modtargets::name(r.dest)));
        put(out, "knob", std::to_string(r.knob));
        put(out, "aux", sourceName(r.aux));
        put(out, "auxInvert", flag(r.auxInvert));
        out += '}';
    }
    return out + "]}";
}

Document readDocument(std::string_view lfos, std::string_view adsrs) {
    // A matrix is an object; what was saved before it is an array.
    const size_t first = lfos.find_first_not_of(" \t\r\n");
    if (first != std::string_view::npos && lfos[first] == '{') return readMatrix(lfos);
    Document doc;
    ModDocument legacy;
    legacy.readLfos(lfos);
    legacy.readAdsrs(adsrs);
    if (first != std::string_view::npos) {
        for (int i = 0; i < LfoEngine::kSlots; ++i) {
            const geode::viz::LfoConfig& w = legacy.lfos[static_cast<size_t>(i)];
            // A slot never pointed at anything keeps the matrix's own defaults.
            if (w.target == LfoTarget::None) continue;
            setOscillator(doc.lfos[static_cast<size_t>(i)], w);
            addRow(doc, rowOf(w, i));
        }
    }
    if (adsrs.find_first_not_of(" \t\r\n") == std::string_view::npos) return doc;
    for (int i = 0; i < AdsrEngine::kCount; ++i) {
        const AdsrConfig& a = legacy.adsrs[static_cast<size_t>(i)];
        if (a.targets.empty()) continue;
        EnvConfig& e = doc.envs[static_cast<size_t>(i)];
        e.attack = a.attack;
        e.decay = a.decay;
        e.sustain = a.sustain;
        e.release = a.release;
        e.attackCurve = e.decayCurve = e.releaseCurve = 0.0f;
        e.trigger = static_cast<int>(a.moment >= 0 ? momentTrigger(static_cast<Moment>(a.moment)) : ReactSource::Onset);
        e.threshold = a.gateThreshold;
        e.gate = static_cast<int>(soundOf(a.band));
        e.retrigger = a.retrigger;
        e.track = a.sustainTrack;
        for (const LfoTarget t : a.targets) {
            if (t == LfoTarget::None) continue;
            Row r;
            r.on = a.enabled;
            r.source = {SourceKind::Env, i};
            set(r.amount, a.amount, kAmountRange);
            r.dest = t;
            r.knob = a.knob;
            addRow(doc, r);
        }
    }
    return doc;
}

void edit(Document& doc, Edit op, int index, int field, float value) {
    const bool finite = std::isfinite(value);
    switch (op) {
        case Edit::LfoSet: {
            if (index < 0 || index >= kLfos || field < 0 || field >= kLfoParams) return;
            geode::viz::modmatrix::LfoConfig& c = doc.lfos[static_cast<size_t>(index)];
            switch (static_cast<LfoParam>(field)) {
                case LfoParam::Kind:
                    if (const int i = ordinalOf(value, static_cast<int>(kKindNames.size())); i >= 0) c.kind = static_cast<LfoKind>(i);
                    break;
                case LfoParam::Mode:
                    if (const int i = ordinalOf(value, static_cast<int>(kModeNames.size())); i >= 0) c.mode = static_cast<LfoMode>(i);
                    break;
                case LfoParam::Sync: c.sync = value > 0.5f; break;
                case LfoParam::Hz: set(c.hz, value, kHzRange); break;
                case LfoParam::Beats: set(c.beats, value, kBeatsRange); break;
                case LfoParam::Feel:
                    if (const int i = ordinalOf(value, static_cast<int>(kFeelNames.size())); i >= 0) c.feel = static_cast<BeatFeel>(i);
                    break;
                case LfoParam::Phase: set(c.phase, value, kUnit); break;
                case LfoParam::Delay: set(c.delay, value, kDelayRange); break;
                case LfoParam::Rise: set(c.rise, value, kDelayRange); break;
                case LfoParam::Smooth: set(c.smooth, value, kSmoothRange); break;
                case LfoParam::Trigger:
                    if (const int i = ordinalOf(value, kReactSourceCount); i >= 0) c.trigger = i;
                    break;
                case LfoParam::Shape:
                    if (const int i = ordinalOf(value, static_cast<int>(kShapeNames.size())); i >= 0) {
                        c.shape = LfoShape::preset(static_cast<ShapePreset>(i));
                        c.kind = LfoKind::Shape;
                    }
                    break;
            }
            break;
        }
        case Edit::EnvSet: {
            if (index < 0 || index >= kEnvs || field < 0 || field >= kEnvParams) return;
            EnvConfig& c = doc.envs[static_cast<size_t>(index)];
            switch (static_cast<EnvParam>(field)) {
                case EnvParam::Attack: set(c.attack, value, kStageRange); break;
                case EnvParam::Hold: set(c.hold, value, kStageRange); break;
                case EnvParam::Decay: set(c.decay, value, kStageRange); break;
                case EnvParam::Sustain: set(c.sustain, value, kUnit); break;
                case EnvParam::Release: set(c.release, value, kReleaseRange); break;
                case EnvParam::AttackCurve: set(c.attackCurve, value, kBend); break;
                case EnvParam::DecayCurve: set(c.decayCurve, value, kBend); break;
                case EnvParam::ReleaseCurve: set(c.releaseCurve, value, kBend); break;
                case EnvParam::Trigger:
                    if (finite) c.trigger = ordinalOf(value, kReactSourceCount);
                    break;
                case EnvParam::Threshold: set(c.threshold, value, kThresholdRange); break;
                case EnvParam::Gate:
                    if (finite) c.gate = ordinalOf(value, kReactSourceCount);
                    break;
                case EnvParam::Retrigger: c.retrigger = value > 0.5f; break;
                case EnvParam::Track: c.track = value > 0.5f; break;
            }
            break;
        }
        case Edit::RouteAdd: {
            const Source source = sourceOfCode(finite ? static_cast<int>(std::clamp(value, 0.0f, 100000.0f)) : 0);
            if (source.kind == SourceKind::None) return;
            Row r;
            r.source = source;
            r.amount = kAddedAmount;
            if (const int i = ordinalOf(field, modtargets::kTargetCount); i >= 0) r.dest = static_cast<LfoTarget>(i);
            addRow(doc, r);
            break;
        }
        case Edit::RouteRemove: {
            const int n = doc.rowCount();
            if (index < 0 || index >= n) return;
            std::copy(doc.rows.begin() + index + 1, doc.rows.begin() + n, doc.rows.begin() + index);
            doc.rows[static_cast<size_t>(n - 1)] = {};
            break;
        }
        case Edit::RouteSet: {
            if (index < 0 || index >= doc.rowCount() || field < 0 || field >= kRowParams || !finite) return;
            Row& r = doc.rows[static_cast<size_t>(index)];
            const int whole = static_cast<int>(std::clamp(std::round(value), -1.0e6f, 1.0e6f));
            switch (static_cast<RowParam>(field)) {
                case RowParam::On: r.on = value > 0.5f; break;
                case RowParam::Source:
                    // A row keeps a source: taking a row away is RouteRemove.
                    if (const Source s = sourceOfCode(whole); s.kind != SourceKind::None) r.source = s;
                    break;
                case RowParam::Dest:
                    if (const int i = ordinalOf(value, modtargets::kTargetCount); i >= 0) r.dest = static_cast<LfoTarget>(i);
                    break;
                case RowParam::Amount: set(r.amount, value, kAmountRange); break;
                case RowParam::Bipolar: r.bipolar = value > 0.5f; break;
                case RowParam::Curve:
                    if (const int i = ordinalOf(value, modcatalog::kCurveCount); i >= 0) r.curve = static_cast<ModCurve>(i);
                    break;
                case RowParam::Knob: r.knob = knobOf(value); break;
                case RowParam::Aux: r.aux = sourceOfCode(whole); break;
                case RowParam::AuxInvert: r.auxInvert = value > 0.5f; break;
            }
            break;
        }
        case Edit::Clear:
            doc = {};
            break;
    }
}

void setShape(Document& doc, int lfo, const float* points, int count) {
    if (lfo < 0 || lfo >= kLfos || !points) return;
    LfoShape s;
    for (int i = 0; i < count && s.count < kMaxPoints; ++i) {
        s.points[static_cast<size_t>(s.count++)] = {points[i * 3], points[i * 3 + 1], points[i * 3 + 2]};
    }
    s.normalize();
    doc.lfos[static_cast<size_t>(lfo)].shape = s;
    doc.lfos[static_cast<size_t>(lfo)].kind = LfoKind::Shape;
}

int lfoValues(const Document& doc, int lfo, float* out, int capacity) {
    if (lfo < 0 || lfo >= kLfos) return 0;
    const geode::viz::modmatrix::LfoConfig& c = doc.lfos[static_cast<size_t>(lfo)];
    const std::array<float, kLfoParams> v{static_cast<float>(c.kind), static_cast<float>(c.mode), asFloat(c.sync), c.hz, c.beats,
                                          static_cast<float>(c.feel), c.phase, c.delay, c.rise, c.smooth,
                                          static_cast<float>(c.trigger), static_cast<float>(presetOf(c.shape))};
    return copyOut(v.data(), kLfoParams, out, capacity);
}

int shapeValues(const Document& doc, int lfo, float* out, int capacity) {
    if (lfo < 0 || lfo >= kLfos) return 0;
    const LfoShape& s = doc.lfos[static_cast<size_t>(lfo)].shape;
    std::array<float, kMaxPoints * 3> v{};
    for (int i = 0; i < s.count; ++i) {
        const ShapePoint& p = s.points[static_cast<size_t>(i)];
        v[static_cast<size_t>(i * 3)] = p.x;
        v[static_cast<size_t>(i * 3 + 1)] = p.y;
        v[static_cast<size_t>(i * 3 + 2)] = p.curve;
    }
    return copyOut(v.data(), s.count * 3, out, capacity);
}

int envValues(const Document& doc, int env, float* out, int capacity) {
    if (env < 0 || env >= kEnvs) return 0;
    const EnvConfig& c = doc.envs[static_cast<size_t>(env)];
    const std::array<float, kEnvParams> v{c.attack, c.hold, c.decay, c.sustain, c.release, c.attackCurve, c.decayCurve,
                                          c.releaseCurve, static_cast<float>(c.trigger), c.threshold, static_cast<float>(c.gate),
                                          asFloat(c.retrigger), asFloat(c.track)};
    return copyOut(v.data(), kEnvParams, out, capacity);
}

int rowValues(const Document& doc, int row, const std::string& styleId, float* out, int capacity) {
    if (row < 0 || row >= doc.rowCount()) return 0;
    const Row& r = doc.rows[static_cast<size_t>(row)];
    const bool reaches = modtargets::offeredTo(r.dest, styleId, modtargets::kPickerEnvelope) && !modtargets::droppedByTier(r.dest);
    const std::array<float, kRowValues> v{asFloat(r.on), static_cast<float>(sourceCode(r.source)), static_cast<float>(r.dest),
                                          r.amount, asFloat(r.bipolar), static_cast<float>(r.curve), static_cast<float>(r.knob),
                                          static_cast<float>(sourceCode(r.aux)), asFloat(r.auxInvert), asFloat(reaches)};
    return copyOut(v.data(), kRowValues, out, capacity);
}

int destsOffered(const std::string& styleId, int* out, int capacity) {
    std::array<int, static_cast<size_t>(modtargets::kTargetCount)> v{};
    int n = 0;
    for (int i = 1; i < modtargets::kTargetCount; ++i) {
        if (modtargets::offeredTo(static_cast<LfoTarget>(i), styleId, modtargets::kPickerEnvelope)) v[static_cast<size_t>(n++)] = i;
    }
    return copyOut(v.data(), n, out, capacity);
}

waves::Set wavesOf(const Document& doc) {
    waves::Set set{};
    for (int i = 0; i < LfoEngine::kSlots; ++i) {
        geode::viz::LfoConfig& w = set[static_cast<size_t>(i)];
        const int at = firstRowOf(doc, i);
        if (at < 0) continue;
        const Row& r = doc.rows[static_cast<size_t>(at)];
        const geode::viz::modmatrix::LfoConfig& l = doc.lfos[static_cast<size_t>(i)];
        w.enabled = r.on;
        w.target = r.dest;
        w.rateSeconds = config::clampTo(config::Slot::lfo_rateSeconds, 1.0f / l.hz);
        w.depth = std::min(std::fabs(r.amount), 1.0f);
        w.polarity = r.bipolar ? ModPolarity::Bipolar : r.amount < 0.0f ? ModPolarity::Negative : ModPolarity::Positive;
        w.curve = r.curve;
        w.beats = l.sync ? l.beats : 0.0f;
        w.knob = r.knob;
    }
    return set;
}

void setWave(Document& doc, int slot, const geode::viz::LfoConfig& wave) {
    if (slot < 0 || slot >= LfoEngine::kSlots) return;
    setOscillator(doc.lfos[static_cast<size_t>(slot)], wave);
    const int at = firstRowOf(doc, slot);
    if (wave.target == LfoTarget::None) {
        if (at >= 0) edit(doc, Edit::RouteRemove, at, 0, 0.0f);
        return;
    }
    const Row r = rowOf(wave, slot);
    if (at >= 0) doc.rows[static_cast<size_t>(at)] = r; else addRow(doc, r);
}

}  // namespace geode::viz::modmatrix

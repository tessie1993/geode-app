#include "sound/Sheet.hpp"

#include <algorithm>
#include <charconv>
#include <cmath>
#include <set>

namespace geode::sound {

namespace {

constexpr float kStepSeconds = 0.11f;  // each of two: a third of a second to land
constexpr float kSlowStepSeconds = 0.5f;
constexpr float kPlaceRiseSeconds = 0.03f;
constexpr float kPlaceFallSeconds = 0.38f;

constexpr Dictionary::Input row(std::string_view name) {
    return {name, BandRows::kSubs, Dictionary::Scale::kErb, BandRows::kLoHz, BandRows::kHiHz};
}
// What a formula may read; rowsOf() gives them in this order.
constexpr std::array kInputs = {row("A"), row("held"), row("sudden"), row("pan"), row("wide"), row("agree"), row("clear"), row("first"),
                                Dictionary::Input{"chroma", 12, Dictionary::Scale::kCircle}, Dictionary::Input{"loud"}, Dictionary::Input{"peak"},
                                Dictionary::Input{"m_place"}, Dictionary::Input{"m_sure"}, Dictionary::Input{"note"},
                                Dictionary::Input{"note_place"}, Dictionary::Input{"chord"}};

std::array<const float*, kInputs.size()> rowsOf(const SheetInput& in) {
    const BandRows& r = in.rows;
    return {r.level.data(), r.held.data(), r.sudden.data(), r.pan.data(), r.wide.data(), r.agree.data(), r.clear.data(), r.first.data(),
            in.chroma.data(), &r.loud, &r.peak, &in.melodyPlace, &in.melodySure, &in.note, &in.notePlace, &in.chord};
}

bool isWord(char c) { return (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9') || c == '_'; }
bool isDigit(char c) { return c >= '0' && c <= '9'; }

std::string_view cell(std::string_view line, int n) {
    for (; n > 0; --n) line = line.substr(std::min(line.find('\t'), line.size() - 1) + 1);
    return line.substr(0, line.find('\t'));
}

std::vector<std::string_view> linesOf(std::string_view text) {
    std::vector<std::string_view> out;
    while (!text.empty()) {
        const std::size_t end = std::min(text.find('\n'), text.size());
        out.push_back(text.substr(0, end));
        text.remove_prefix(std::min(end + 1, text.size()));
    }
    return out;
}

void addWords(std::string_view formula, std::set<std::string_view>& words) {
    for (std::size_t i = 0; i < formula.size();) {
        std::size_t end = i;
        while (end < formula.size() && isWord(formula[end])) ++end;
        if (end > i && !isDigit(formula[i])) words.insert(formula.substr(i, end - i));
        i = std::max(end, i + 1);
    }
}

// The dictionaries' lines that `sheet` uses, in their own order, then the sheet. An entry reads only entries above it,
// so one pass from the last line up finds them all.
std::vector<std::string_view> needed(std::string_view dictionaries, std::string_view sheet) {
    std::set<std::string_view> words;
    const std::vector<std::string_view> own = linesOf(sheet);
    for (const std::string_view line : own) addWords(cell(line, 2), words);
    std::vector<std::string_view> out;
    const std::vector<std::string_view> all = linesOf(dictionaries);
    for (auto line = all.rbegin(); line != all.rend(); ++line) {
        if (line->empty() || line->front() == '#' || words.count(cell(*line, 0)) == 0) continue;
        addWords(cell(*line, 2), words);
        out.push_back(*line);
    }
    std::reverse(out.begin(), out.end());
    out.insert(out.end(), own.begin(), own.end());
    return out;
}

float share(float dt, float seconds) { return 1.0f - std::exp(-dt / seconds); }

}  // namespace

std::string Sheet::load(std::string_view dictionaries, std::string_view sheet) {
    *this = Sheet{};
    const std::vector<std::string_view> lines = needed(dictionaries, sheet);
    std::string text;
    for (const std::string_view line : lines) text.append(line).push_back('\n');
    if (const Dictionary::Error e = book_.load(text, kInputs)) {
        return std::string(cell(lines[static_cast<std::size_t>(e.line - 1)], 0)) + ": " + e.why;
    }
    for (int i = 0; i < book_.size(); ++i) {
        const Dictionary::Entry& entry = book_.entry(i);
        if (entry.move.empty() || !isDigit(entry.move.front())) continue;
        if (const std::string why = link(i, entry.move); !why.empty()) {
            const std::string id = entry.id;
            *this = Sheet{};
            return id + ": " + why;
        }
    }
    std::array<bool, kSlots> taken{};
    std::vector<int> used;
    for (const Link& l : links_) {
        const int where = l.how == How::kPlaces ? where_[static_cast<std::size_t>(l.slot)] : l.entry;
        used.push_back(l.entry);
        used.push_back(where);
        for (int k = l.slot; k < l.slot + std::max(l.places, 1); ++k) {
            const bool twice = taken[static_cast<std::size_t>(k)];
            taken[static_cast<std::size_t>(k)] = true;
            if (!twice && where >= 0) continue;
            const std::string why = book_.entry(l.entry).id + (twice ? ": slot " + std::to_string(k) + " is driven already" : ": no line says which place");
            *this = Sheet{};
            return why;
        }
    }
    book_.select(used);
    return {};
}

std::string Sheet::link(int entry, std::string_view move) {
    Link l;
    l.entry = entry;
    const char* const end = move.data() + move.size();
    const char* at = std::from_chars(move.data(), end, l.slot).ptr;
    if (l.slot < 0 || l.slot >= kSlots) return "there is no slot " + std::string(move);
    if (at == end) {
        // A start stands for one hop: read as a value, a frame drawn between two hops would miss it.
        if (book_.entry(entry).gives == Dictionary::Gives::kHit) return "a start has to end in +, #, ~, ! or @";
        links_.push_back(l);
        return {};
    }
    l.how = static_cast<How>(*at++);
    switch (l.how) {
        case How::kFlow: case How::kCount: case How::kStep: case How::kSlowStep: break;
        case How::kPlaces: {
            if (at == end) {
                where_[static_cast<std::size_t>(l.slot)] = entry;
                return {};
            }
            at = std::from_chars(at, end, l.places).ptr;
            if (l.places < 1 || l.slot + l.places > kSlots) return "there is no room for " + std::string(move);
            break;
        }
        default: return "a slot does not end in " + std::string(move);
    }
    if (at != end) return "a slot does not end in " + std::string(move);
    links_.push_back(l);
    return {};
}

void Sheet::step(const SheetHops& hops) {
    if (links_.empty()) return;
    if (hops.restart) book_.reset();
    for (int i = 0; i < hops.count; ++i) hop(hops.hop[static_cast<std::size_t>(i)], hops.hopSeconds);
    for (std::size_t k = 0; k < shown_.size(); ++k) shown_[k] = before_[k] + (now_[k] - before_[k]) * hops.past;
}

void Sheet::hop(const SheetInput& in, float dt) {
    before_ = now_;
    SheetInput heard = in;
    if (in.note > 0.0f) notePlace_ = in.notePlace;
    heard.notePlace = notePlace_;
    book_.step(rowsOf(heard), dt);
    for (Link& l : links_) {
        const float v = book_.value(l.entry);
        float& out = now_[static_cast<std::size_t>(l.slot)];
        switch (l.how) {
            case How::kValue: out = v; break;
            case How::kFlow: out = static_cast<float>(l.sum += static_cast<double>(v) * dt); break;
            case How::kCount: out = static_cast<float>(l.sum += v > 0.0f ? 1.0 : 0.0); break;
            case How::kStep: case How::kSlowStep: {
                l.sum += v > 0.0f ? 1.0 : 0.0;
                const float g = share(dt, l.how == How::kStep ? kStepSeconds : kSlowStepSeconds);
                l.walked += (static_cast<float>(l.sum) - l.walked) * g;
                out += (l.walked - out) * g;
                break;
            }
            case How::kPlaces: {
                const int lit = std::clamp(static_cast<int>(book_.value(where_[static_cast<std::size_t>(l.slot)]) * static_cast<float>(l.places)), 0, l.places - 1);
                for (int k = 0; k < l.places; ++k) {
                    const auto at = static_cast<std::size_t>(l.slot + k);
                    if (k == lit) lit_[at] = std::max(lit_[at], v);
                    lit_[at] *= 1.0f - share(dt, kPlaceFallSeconds);
                    now_[at] += (lit_[at] - now_[at]) * share(dt, kPlaceRiseSeconds);
                }
                break;
            }
        }
    }
    if (fresh_) before_ = now_, fresh_ = false;
}

}  // namespace geode::sound

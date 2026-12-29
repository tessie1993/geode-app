#include "output/Take.hpp"

#include <algorithm>
#include <bit>
#include <cmath>
#include <cstdlib>
#include <cstring>
#include <utility>

#include "viz/director/SongMap.hpp"

namespace geode::output::take {

namespace {

constexpr char kMagic[4] = {'G', 'T', 'K', 'E'};
constexpr uint32_t kVersion = 1;
constexpr size_t kHeaderBytes = sizeof kMagic + 8;
constexpr size_t kMaxBytes = 32u << 20;

void put(std::string& out, uint64_t v, int bytes) {
    for (int i = 0; i < bytes; ++i) out.push_back(static_cast<char>((v >> (8 * i)) & 0xFFu));
}
void put(std::string& out, const std::string& s) {
    put(out, s.size(), 4);
    out += s;
}

struct Reader {
    const std::string& in;
    size_t at;
    bool ok = true;
    uint64_t number(int bytes) {
        if (in.size() - at < static_cast<size_t>(bytes)) {
            ok = false;
            return 0;
        }
        uint64_t v = 0;
        for (int i = 0; i < bytes; ++i) v |= static_cast<uint64_t>(static_cast<uint8_t>(in[at++])) << (8 * i);
        return v;
    }
    std::string text() {
        const size_t n = static_cast<size_t>(number(4));
        if (!ok || in.size() - at < n) {
            ok = false;
            return "";
        }
        at += n;
        return in.substr(at - n, n);
    }
};

uint32_t checksum(const std::string& bytes, size_t from) {
    uint32_t h = 2166136261u;
    for (size_t i = from; i < bytes.size(); ++i) h = (h ^ static_cast<uint8_t>(bytes[i])) * 16777619u;
    return h;
}

}  // namespace

std::string floats(const std::vector<float>& values) {
    std::string out;
    out.reserve(values.size() * 4);
    for (const float v : values) put(out, std::bit_cast<uint32_t>(v), 4);
    return out;
}

std::vector<float> floats(const std::string& bytes) {
    std::vector<float> out;
    Reader in{bytes, 0};
    for (size_t i = 0; i < bytes.size() / 4; ++i) out.push_back(std::bit_cast<float>(static_cast<uint32_t>(in.number(4))));
    return out;
}

const std::string& Event::value(Field field) const {
    static const std::string kUnchanged;
    if (((changed >> field) & 1u) == 0) return kUnchanged;
    return values[static_cast<size_t>(std::popcount(changed & ((1u << field) - 1u)))];
}

void Event::apply(State* state) const {
    size_t next = 0;
    for (int f = 0; f < kFields; ++f) {
        if ((changed >> f) & 1u) (*state)[static_cast<size_t>(f)] = values[next++];
    }
}

bool Take::directed() const {
    return std::any_of(events.begin(), events.end(), [](const Event& e) { return std::strtof(e.value(kDirector).c_str(), nullptr) > 0.0f; });
}

bool Log::due(int64_t ptsNs, const Place& place, uint64_t version) {
    std::lock_guard<std::mutex> guard(lock_);
    if (broken_) return false;
    if (!place.alone || place.ms < 0.0 || !place.track || place.track->empty()) {
        broken_ = true;
        return false;
    }
    const double pts = static_cast<double>(ptsNs) / 1e6;
    if (!any_) {
        startMs_ = std::max(0.0, place.ms - pts);
        take_.track = *place.track;
        take_.startMs = std::llround(startMs_);
        take_.seed = place.seed;
    } else if (std::abs(place.ms - (startMs_ + pts)) > kStrayMs || place.seed != take_.seed || *place.track != take_.track) {
        broken_ = true;
        return false;
    }
    const int64_t ms = any_ ? static_cast<int64_t>(pts) : 0;
    if (any_ && (version == version_ || ms - atMs_ < kLeastGapMs)) return false;
    any_ = true;
    atMs_ = ms;
    version_ = version;
    return true;
}

void Log::add(State state) {
    std::lock_guard<std::mutex> guard(lock_);
    if (broken_) return;
    Event e;
    e.ms = atMs_;
    for (int f = 0; f < kFields; ++f) {
        const size_t i = static_cast<size_t>(f);
        if (((kKnown >> f) & 1u) != 0 && (take_.events.empty() || state_[i] != state[i])) e.changed |= 1u << f;
    }
    if (e.changed == 0) return;
    e.values.reserve(static_cast<size_t>(std::popcount(e.changed)));
    for (int f = 0; f < kFields; ++f) {
        if ((e.changed >> f) & 1u) e.values.push_back(state[static_cast<size_t>(f)]);
    }
    take_.events.push_back(std::move(e));
    state_ = std::move(state);
}

std::shared_ptr<const Take> Log::take(int64_t durationMs, int width, int height, int fps) {
    std::lock_guard<std::mutex> guard(lock_);
    if (broken_ || take_.events.empty() || durationMs <= 0 || width <= 0 || height <= 0 || fps <= 0) return nullptr;
    broken_ = true;  // a frame still being drawn is not logged after this
    auto out = std::make_shared<Take>(std::move(take_));
    out->durationMs = durationMs;
    out->width = width;
    out->height = height;
    out->fps = fps;
    return out;
}

const State* Player::at(int64_t ms, uint32_t* changed) {
    uint32_t all = 0;
    const State* state = nullptr;
    while (take_ && next_ < take_->events.size() && (next_ == 0 || take_->events[next_].ms <= ms)) {
        all |= take_->events[next_].changed;
        take_->events[next_].apply(&state_);
        state = &state_;
        ++next_;
    }
    if (changed) *changed = all;
    return state;
}

std::string encode(const Take& take) {
    std::string body;
    put(body, take.track);
    put(body, static_cast<uint64_t>(take.startMs), 8);
    put(body, static_cast<uint64_t>(take.durationMs), 8);
    put(body, take.seed, 8);
    put(body, static_cast<uint32_t>(take.width), 4);
    put(body, static_cast<uint32_t>(take.height), 4);
    put(body, static_cast<uint32_t>(take.fps), 4);
    put(body, take.events.size(), 4);
    // Only what changed: a long pinch is a few hundred events of one field.
    for (const Event& e : take.events) {
        put(body, static_cast<uint64_t>(e.ms), 8);
        // No knob turned is left out of the first look: the file is then the one it was before them, for a build that knows none.
        const bool bare = &e == &take.events.front() && e.value(kKnobs).empty();
        const uint32_t held = bare ? e.changed & ~(1u << kKnobs) : e.changed;
        put(body, held, 4);
        for (int f = 0; f < kFields; ++f) {
            if ((held >> f) & 1u) put(body, e.value(static_cast<Field>(f)));
        }
    }
    std::string file(kMagic, sizeof kMagic);
    put(file, kVersion, 4);
    put(file, checksum(body, 0), 4);
    return file + body;
}

std::shared_ptr<const Take> decode(const std::string& bytes) {
    if (bytes.size() < kHeaderBytes || std::memcmp(bytes.data(), kMagic, sizeof kMagic) != 0) return nullptr;
    Reader in{bytes, sizeof kMagic};
    if (in.number(4) != kVersion || in.number(4) != checksum(bytes, kHeaderBytes)) return nullptr;
    auto take = std::make_shared<Take>();
    take->track = in.text();
    take->startMs = static_cast<int64_t>(in.number(8));
    take->durationMs = static_cast<int64_t>(in.number(8));
    take->seed = in.number(8);
    take->width = static_cast<int>(in.number(4));
    take->height = static_cast<int>(in.number(4));
    take->fps = static_cast<int>(in.number(4));
    const uint64_t count = in.number(4);
    int64_t last = 0;
    for (uint64_t i = 0; i < count && in.ok; ++i) {
        Event e;
        e.ms = static_cast<int64_t>(in.number(8));
        e.changed = static_cast<uint32_t>(in.number(4));
        if (e.ms < last || (e.changed >> kFields) != 0) return nullptr;
        const uint32_t held = e.changed;
        // The first event is the whole look, a field from after the take was kept too: that one is empty.
        e.changed = take->events.empty() ? kKnown : e.changed & kKnown;
        e.values.reserve(static_cast<size_t>(std::popcount(e.changed)));
        for (int f = 0; f < kFields; ++f) {
            std::string text = ((held >> f) & 1u) != 0 ? in.text() : "";
            if ((e.changed >> f) & 1u) e.values.push_back(std::move(text));
        }
        last = e.ms;
        // Only something retired changed: no other look.
        if (e.changed == 0 && !take->events.empty()) continue;
        take->events.push_back(std::move(e));
    }
    const bool usable = in.ok && in.at == bytes.size() && !take->events.empty() && !take->track.empty() && take->startMs >= 0 &&
                        take->durationMs > 0 && take->width > 0 && take->height > 0 && take->fps > 0;
    return usable ? take : nullptr;
}

std::string pathOf(int fd, int64_t offset, int64_t length) { return viz::songmap::Store::pathFor(fd, offset, length, "-take"); }

bool keep(int fd, int64_t offset, int64_t length, const Take& take) {
    return viz::songmap::Store::write(pathOf(fd, offset, length), encode(take));
}

std::shared_ptr<const Take> load(const std::string& path) { return decode(viz::songmap::Store::read(path, kMaxBytes)); }

std::shared_ptr<const Take> find(int fd, int64_t offset, int64_t length) { return load(pathOf(fd, offset, length)); }

}  // namespace geode::output::take

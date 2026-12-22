#include "viz/director/SongMap.hpp"

#include <fcntl.h>
#include <sys/stat.h>
#include <unistd.h>

#include <atomic>
#include <cerrno>
#include <cstdio>
#include <cstring>
#include <limits>

namespace geode::viz::songmap {

namespace {

// The two halves a start is judged by, 8 s each: a phrase or two of most music, and the least a section lasts.
constexpr int kHalfRows = 16;
// How unlike the halves must be, as a share of how much they vary inside themselves plus kSpreadFloor.
constexpr float kStartNovelty = 0.9f;
constexpr float kSpreadFloor = 0.15f;
// Two sections closer than this (root mean square over the standardised features) are the same one coming back.
constexpr float kSameSection = 0.5f;
// A start or a build moves to the nearest downbeat within this.
constexpr double kSnapMs = 1500.0;
// How long after the change a drop may be heard and still be that change.
constexpr double kLateDropMs = 6000.0;
constexpr double kMinSectionMs = Builder::kRowMs * kHalfRows;
// A drop is warned of at least this long ahead, and its build is never read longer than this.
constexpr double kLeastBuildMs = 4000.0;
constexpr double kMostBuildMs = 32000.0;

constexpr char kMagic[4] = {'G', 'S', 'M', 'P'};
// Raised whenever the bytes or what the builder reads change: an older file is then analysed again.
constexpr uint32_t kVersion = 2;
constexpr size_t kHeaderBytes = 16;
constexpr size_t kMaxSections = 1024;
constexpr size_t kMaxFileBytes = size_t{1} << 20;

uint32_t fnv32(const char* data, size_t n) {
    uint32_t h = 2166136261u;
    for (size_t i = 0; i < n; ++i) h = (h ^ static_cast<uint8_t>(data[i])) * 16777619u;
    return h;
}

void fnv64(uint64_t& h, const void* data, size_t n) {
    const auto* p = static_cast<const uint8_t*>(data);
    for (size_t i = 0; i < n; ++i) h = (h ^ p[i]) * 1099511628211ull;
}

struct Writer {
    std::string out;
    void u32(uint32_t v) {
        for (int i = 0; i < 4; ++i) out.push_back(static_cast<char>((v >> (8 * i)) & 0xFFu));
    }
    void i32(int v) { u32(static_cast<uint32_t>(v)); }
    void i64(int64_t v) {
        u32(static_cast<uint32_t>(static_cast<uint64_t>(v)));
        u32(static_cast<uint32_t>(static_cast<uint64_t>(v) >> 32));
    }
    void f32(float v) {
        uint32_t bits;
        std::memcpy(&bits, &v, sizeof bits);
        u32(bits);
    }
};

struct Reader {
    const std::string& in;
    size_t at;
    bool ok = true;
    uint32_t u32() {
        if (at + 4 > in.size()) {
            ok = false;
            return 0;
        }
        uint32_t v = 0;
        for (int i = 0; i < 4; ++i) v |= static_cast<uint32_t>(static_cast<uint8_t>(in[at + static_cast<size_t>(i)])) << (8 * i);
        at += 4;
        return v;
    }
    int i32() { return static_cast<int>(u32()); }
    int64_t i64() {
        const uint64_t lo = u32();
        return static_cast<int64_t>(lo | (static_cast<uint64_t>(u32()) << 32));
    }
    float f32() {
        const uint32_t bits = u32();
        float v;
        std::memcpy(&v, &bits, sizeof v);
        if (!std::isfinite(v)) ok = false;
        return v;
    }
};

std::mutex gDirectoryLock;
std::string& directory() {
    static std::string path;
    return path;
}

}  // namespace

void Builder::hop(double ms, float seconds, const GeodeSoundFrame& f, const sound::Emotion::State& feeling) {
    if (!(ms >= 0.0) || !(seconds > 0.0f)) return;
    const size_t at = static_cast<size_t>(ms / kRowMs);
    if (at >= rows_.size()) rows_.resize(at + 1);
    Row& r = rows_[at];
    int d = 0;
    for (int b = 0; b < 16; ++b) {
        float sum = 0.0f;
        for (int k = 0; k < 4; ++k) sum += f.spectrum[4 * b + k];
        r.v[static_cast<size_t>(d++)] += seconds * 0.25f * sum;
    }
    for (const float c : f.chroma) r.v[static_cast<size_t>(d++)] += seconds * c;
    r.v[static_cast<size_t>(d++)] += seconds * f.loudnessM;  // kLoudness
    r.v[static_cast<size_t>(d++)] += seconds * f.busy;
    r.v[static_cast<size_t>(d)] += seconds * f.centroid;
    r.weight += seconds;
    r.drive += seconds * f.drive;
    if (static_cast<int>(std::lround(f.sectionState)) == GEODE_SECTION_BUILD || f.buildUp >= 0.4f) r.building = true;
    r.feeling = feeling;

    if (f.downbeat > 0.0f) downbeats_.push_back(ms);
    if (f.drop > 0.0f) drops_.push_back({ms, f.drop});
    if (f.bpm > 0.0f && f.beatConf > 0.35f) {
        tempo_[static_cast<size_t>(std::clamp(std::lround(f.bpm), 0L, 300L))] += seconds;
    }
    if (f.keyClarity >= 0.3f) {
        const int tonic = ((static_cast<int>(std::lround(f.keyRoot * 12.0f)) % 12) + 12) % 12;
        keys_[static_cast<size_t>(tonic + (f.keyMajor >= 0.5f ? 0 : 12))] += seconds;
    }
}

// Each feature as its distance from the song's mean in the song's own spread, so a quiet folk song's chorus stands out
// as clearly as a club track's. A feature that hardly moves in this song keeps a floor, or its noise would count.
std::vector<Builder::Vec> Builder::standardised() const {
    std::vector<Vec> out(rows_.size());
    std::array<double, kDims> mean{};
    std::array<double, kDims> square{};
    double heard = 0.0;
    for (size_t i = 0; i < rows_.size(); ++i) {
        if (rows_[i].weight <= 0.0f) continue;
        heard += 1.0;
        for (size_t d = 0; d < kDims; ++d) {
            out[i][d] = rows_[i].v[d] / rows_[i].weight;
            mean[d] += static_cast<double>(out[i][d]);
            square[d] += static_cast<double>(out[i][d]) * static_cast<double>(out[i][d]);
        }
    }
    if (heard <= 0.0) return out;
    for (size_t d = 0; d < kDims; ++d) {
        mean[d] /= heard;
        const double spread = std::max(0.08, std::sqrt(std::max(0.0, square[d] / heard - mean[d] * mean[d])));
        for (Vec& v : out) v[d] = static_cast<float>((static_cast<double>(v[d]) - mean[d]) / spread);
    }
    return out;
}

// The rows where a section starts, by how unlike the 8 s before and after are; the highest within 8 s wins.
std::vector<int> Builder::boundaries(const std::vector<Vec>& rows) const {
    const int n = static_cast<int>(rows.size());
    std::vector<float> novelty(rows.size(), 0.0f);
    for (int i = kHalfRows / 2; i + kHalfRows / 2 <= n; ++i) {
        const int from = std::max(0, i - kHalfRows);
        const int to = std::min(n, i + kHalfRows);
        float between = 0.0f;
        float within = 0.0f;
        for (size_t d = 0; d < kDims; ++d) {
            float a = 0.0f, b = 0.0f, a2 = 0.0f, b2 = 0.0f;
            for (int r = from; r < i; ++r) {
                const float x = rows[static_cast<size_t>(r)][d];
                a += x;
                a2 += x * x;
            }
            for (int r = i; r < to; ++r) {
                const float x = rows[static_cast<size_t>(r)][d];
                b += x;
                b2 += x * x;
            }
            const auto na = static_cast<float>(i - from);
            const auto nb = static_cast<float>(to - i);
            a /= na;
            b /= nb;
            between += (a - b) * (a - b);
            within += std::max(0.0f, a2 / na - a * a) + std::max(0.0f, b2 / nb - b * b);
        }
        novelty[static_cast<size_t>(i)] = between / (within + kSpreadFloor * static_cast<float>(kDims));
    }
    std::vector<int> found;
    for (int i = 0; i < n; ++i) {
        const float v = novelty[static_cast<size_t>(i)];
        if (v < kStartNovelty) continue;
        bool highest = true;
        for (int k = std::max(0, i - kHalfRows); k < std::min(n, i + kHalfRows + 1) && highest; ++k) {
            const float o = novelty[static_cast<size_t>(k)];
            highest = o < v || (o == v && k >= i);
        }
        if (highest) found.push_back(i);
    }
    return found;
}

Map Builder::finish(int64_t durationMs) const {
    Map map;
    map.durationMs = std::max<int64_t>(durationMs, 0);
    const auto top = [](const auto& seconds) { return static_cast<int>(std::max_element(seconds.begin(), seconds.end()) - seconds.begin()); };
    if (const int t = top(tempo_); tempo_[static_cast<size_t>(t)] > 0.0f) map.bpm = static_cast<float>(t);
    if (const int k = top(keys_); keys_[static_cast<size_t>(k)] > 0.0f) map.key = k;

    const auto onDownbeat = [&](double ms) {
        double best = ms;
        double off = kSnapMs;
        for (const double d : downbeats_) {
            if (std::fabs(d - ms) <= off) {
                off = std::fabs(d - ms);
                best = d;
            }
        }
        return best;
    };

    struct Start {
        double ms;
        bool drop;
    };
    const std::vector<Vec> rows = standardised();
    std::vector<double> changes;
    for (const int row : boundaries(rows)) changes.push_back(kRowMs * row);
    // Form is sure of a drop only once the bass has been back a while when no build led to it, so a drop belongs to
    // the change of the music just before it; one heard as it happens keeps its own instant.
    const auto openedAt = [&](double drop) {
        for (const double c : changes) {
            if (c >= drop - kLateDropMs && c < drop - kSnapMs) return onDownbeat(c);
        }
        return drop;
    };
    // A drop always opens a section: the strongest first, none within a section's least length.
    std::vector<Start> starts{{0.0, false}};
    std::vector<Mark> drops = drops_;
    std::stable_sort(drops.begin(), drops.end(), [](const Mark& a, const Mark& b) { return a.strength > b.strength; });
    const auto clear = [&](double ms) {
        return std::all_of(starts.begin(), starts.end(), [&](const Start& s) { return std::fabs(s.ms - ms) >= kMinSectionMs; });
    };
    for (const Mark& d : drops) {
        if (const double ms = openedAt(d.ms); clear(ms)) starts.push_back({ms, true});
    }
    for (const double change : changes) {
        const double ms = onDownbeat(change);
        if (clear(ms) && (durationMs <= 0 || ms + kMinSectionMs / 2 <= static_cast<double>(durationMs))) starts.push_back({ms, false});
    }
    std::sort(starts.begin(), starts.end(), [](const Start& a, const Start& b) { return a.ms < b.ms; });

    // What each stretch sounds like as a whole.
    struct Part {
        Start start;
        Vec mean{};
        float rows = 0.0f;
        float drive = 0.0f;
        int id = 0;
        sound::Emotion::State feeling{};
    };
    const auto measure = [&](Part& p, double endMs) {
        const size_t from = std::min(rows.size(), static_cast<size_t>(std::lround(p.start.ms / kRowMs)));
        const size_t to = std::min(rows.size(), static_cast<size_t>(std::max(0.0, std::ceil(endMs / kRowMs))));
        p.mean = {};
        p.rows = p.drive = 0.0f;
        sound::Emotion::State feel;
        float sure = 0.0f;
        for (size_t r = from; r < to; ++r) {
            if (rows_[r].weight <= 0.0f) continue;
            p.rows += 1.0f;
            p.drive += rows_[r].drive / rows_[r].weight;
            for (size_t d = 0; d < kDims; ++d) p.mean[d] += rows[r][d];
            // The feeling glides over seconds, so a section's first moments still hold the last one's: they count less.
            const sound::Emotion::State& s = rows_[r].feeling;
            const float w = (0.1f + s.confidence) * std::min(1.0f, p.rows / 8.0f);
            sure += w;
            feel.valence += w * s.valence;
            feel.energy += w * s.energy;
            feel.tension += w * s.tension;
            feel.sharpness += w * s.sharpness;
            for (size_t g = 0; g < feel.gems.size(); ++g) feel.gems[g] += w * s.gems[g];
            if (s.scale >= 0) {
                feel.scale = s.scale;
                feel.root = s.root;
            }
        }
        if (p.rows > 0.0f) {
            for (float& v : p.mean) v /= p.rows;
            p.drive /= p.rows;
        }
        if (sure > 0.0f) {
            feel.valence /= sure;
            feel.energy /= sure;
            feel.tension /= sure;
            feel.sharpness /= sure;
            for (float& g : feel.gems) g /= sure;
        }
        p.feeling = feel;
    };
    const double end = durationMs > 0 ? static_cast<double>(durationMs) : kRowMs * static_cast<double>(rows.size());
    std::vector<Part> parts;
    for (size_t i = 0; i < starts.size(); ++i) {
        Part p;
        p.start = starts[i];
        measure(p, i + 1 < starts.size() ? starts[i + 1].ms : end);
        parts.push_back(p);
    }

    // Names: every stretch its own group, the two nearest groups joined until none are alike and kIds are left.
    struct Group {
        Vec sum{};
        float rows = 0.0f;
        std::vector<size_t> parts;
    };
    std::vector<Group> groups;
    for (size_t i = 0; i < parts.size(); ++i) {
        Group g;
        g.rows = std::max(parts[i].rows, 1.0f);
        for (size_t d = 0; d < kDims; ++d) g.sum[d] = parts[i].mean[d] * g.rows;
        g.parts = {i};
        groups.push_back(g);
    }
    while (groups.size() > 1) {
        size_t a = 0, b = 1;
        float nearest = std::numeric_limits<float>::max();
        for (size_t i = 0; i < groups.size(); ++i) {
            for (size_t j = i + 1; j < groups.size(); ++j) {
                float sum = 0.0f;
                for (size_t d = 0; d < kDims; ++d) {
                    const float x = groups[i].sum[d] / groups[i].rows - groups[j].sum[d] / groups[j].rows;
                    sum += x * x;
                }
                if (sum < nearest) {
                    nearest = sum;
                    a = i;
                    b = j;
                }
            }
        }
        if (std::sqrt(nearest / static_cast<float>(kDims)) > kSameSection && groups.size() <= static_cast<size_t>(kIds)) break;
        for (size_t d = 0; d < kDims; ++d) groups[a].sum[d] += groups[b].sum[d];
        groups[a].rows += groups[b].rows;
        groups[a].parts.insert(groups[a].parts.end(), groups[b].parts.begin(), groups[b].parts.end());
        groups.erase(groups.begin() + static_cast<std::ptrdiff_t>(b));
    }
    std::vector<int> groupOf(parts.size(), 0);
    for (size_t g = 0; g < groups.size(); ++g) {
        for (const size_t p : groups[g].parts) groupOf[p] = static_cast<int>(g);
    }
    std::array<int, kIds> idOf;
    idOf.fill(-1);
    int next = 0;
    std::vector<Part> kept;
    for (size_t i = 0; i < parts.size(); ++i) {
        int& id = idOf[static_cast<size_t>(groupOf[i])];
        if (id < 0) id = next++;
        parts[i].id = id;
        // The same section twice running is one, unless a drop opens the second.
        if (!kept.empty() && kept.back().id == id && !parts[i].start.drop) continue;
        kept.push_back(parts[i]);
    }
    for (size_t i = 0; i < kept.size(); ++i) measure(kept[i], i + 1 < kept.size() ? kept[i + 1].start.ms : end);

    // Energy against the rest of the song. A song that never changes much stays in the middle.
    float lo = std::numeric_limits<float>::max();
    float hi = 0.0f;
    for (const Part& p : kept) {
        lo = std::min(lo, p.drive);
        hi = std::max(hi, p.drive);
    }
    const float mid = 0.5f * (lo + hi);
    const float range = std::max(hi - lo, 0.15f);
    for (const Part& p : kept) {
        Section s;
        s.startMs = static_cast<int64_t>(std::lround(p.start.ms));
        s.id = p.id;
        s.drop = p.start.drop;
        s.energy = std::clamp(0.55f + 0.8f * (p.drive - mid) / range, 0.05f, 1.0f);
        if (s.drop) s.energy = std::max(s.energy, 0.9f);
        s.valence = p.feeling.valence;
        s.arousal = p.feeling.energy;
        s.tension = p.feeling.tension;
        s.sharpness = p.feeling.sharpness;
        s.gems = p.feeling.gems;
        s.scale = p.feeling.scale;
        s.root = p.feeling.root;
        s.buildMs = s.startMs;
        if (s.drop) {
            const double least = p.start.ms - kLeastBuildMs;
            const double most = std::max(p.start.ms - kMostBuildMs, map.sections.empty() ? 0.0 : static_cast<double>(map.sections.back().startMs));
            double build = least;
            size_t row = static_cast<size_t>(std::max(0.0, least) / kRowMs);
            while (row > 0 && row < rows_.size() && rows_[row].building && kRowMs * static_cast<double>(row) > most) {
                build = kRowMs * static_cast<double>(row);
                --row;
            }
            s.buildMs = static_cast<int64_t>(std::lround(std::clamp(onDownbeat(build), std::max(0.0, most), p.start.ms)));
        }
        map.sections.push_back(s);
    }
    // What each one is, knowing the ones around it.
    for (size_t i = 0; i < map.sections.size(); ++i) {
        Section& s = map.sections[i];
        const bool first = i == 0;
        const bool last = i + 1 == map.sections.size();
        const float before = first ? 0.0f : map.sections[i - 1].energy;
        const float after = last ? 0.0f : map.sections[i + 1].energy;
        if (s.drop) {
            s.state = GEODE_SECTION_DROP;
        } else if (first && !last && s.energy + 0.1f < after) {
            s.state = GEODE_SECTION_INTRO;
        } else if (last && !first && s.energy + 0.1f < before) {
            s.state = GEODE_SECTION_OUTRO;
        } else if (!first && !last && s.energy + 0.2f < before && s.energy < 0.45f) {
            s.state = GEODE_SECTION_BREAKDOWN;
        }
    }
    map.levels = levels();
    return map;
}

std::array<uint8_t, kLevels> Builder::levels() const {
    std::array<uint8_t, kLevels> out{};
    if (rows_.empty()) return out;
    std::array<float, kLevels> loud{};
    for (size_t i = 0; i < loud.size(); ++i) {
        // Every row a stretch touches; a song shorter than kLevels rows gives neighbours the same one.
        const size_t from = i * rows_.size() / loud.size();
        const size_t to = std::max(from + 1, (i + 1) * rows_.size() / loud.size());
        float sum = 0.0f;
        float seconds = 0.0f;
        for (size_t r = from; r < to; ++r) {
            sum += rows_[r].v[kLoudness];
            seconds += rows_[r].weight;
        }
        if (seconds > 0.0f) loud[i] = std::max(0.0f, sum / seconds);
    }
    const float peak = *std::max_element(loud.begin(), loud.end());
    if (!(peak > 0.0f)) return out;
    // Loudness is in decibels (60 of them over 0..1) and would draw nearly flat; as amplitude it draws as a waveform does.
    for (size_t i = 0; i < loud.size(); ++i) out[i] = static_cast<uint8_t>(std::lround(255.0f * std::pow(10.0f, 3.0f * (loud[i] - peak))));
    return out;
}

std::string encode(const Map& map) {
    Writer body;
    body.i64(map.durationMs);
    body.f32(map.bpm);
    body.i32(map.key);
    body.u32(static_cast<uint32_t>(map.sections.size()));
    for (const Section& s : map.sections) {
        body.i64(s.startMs);
        body.i32(s.id);
        body.i32(s.state);
        body.u32(s.drop ? 1u : 0u);
        body.i64(s.buildMs);
        body.f32(s.energy);
        body.f32(s.valence);
        body.f32(s.arousal);
        body.f32(s.tension);
        body.f32(s.sharpness);
        for (const float g : s.gems) body.f32(g);
        body.i32(s.scale);
        body.i32(s.root);
    }
    for (const uint8_t level : map.levels) body.out.push_back(static_cast<char>(level));
    Writer file;
    file.out.assign(kMagic, sizeof kMagic);
    file.u32(kVersion);
    file.u32(static_cast<uint32_t>(body.out.size()));
    file.u32(fnv32(body.out.data(), body.out.size()));
    return file.out + body.out;
}

MapPtr decode(const std::string& bytes) {
    if (bytes.size() < kHeaderBytes || bytes.size() > kMaxFileBytes || std::memcmp(bytes.data(), kMagic, sizeof kMagic) != 0) return nullptr;
    Reader in{bytes, sizeof kMagic};
    if (in.u32() != kVersion) return nullptr;
    if (in.u32() != bytes.size() - kHeaderBytes) return nullptr;
    if (in.u32() != fnv32(bytes.data() + kHeaderBytes, bytes.size() - kHeaderBytes)) return nullptr;
    auto map = std::make_shared<Map>();
    map->durationMs = in.i64();
    map->bpm = in.f32();
    map->key = in.i32();
    const uint32_t count = in.u32();
    if (!in.ok || count == 0 || count > kMaxSections) return nullptr;
    int64_t last = -1;
    for (uint32_t i = 0; i < count; ++i) {
        Section s;
        s.startMs = in.i64();
        s.id = in.i32();
        s.state = in.i32();
        s.drop = in.u32() != 0;
        s.buildMs = in.i64();
        s.energy = in.f32();
        s.valence = in.f32();
        s.arousal = in.f32();
        s.tension = in.f32();
        s.sharpness = in.f32();
        for (float& g : s.gems) g = in.f32();
        s.scale = in.i32();
        s.root = in.i32();
        const bool placed = s.startMs > last && (i > 0 || s.startMs == 0) && s.buildMs >= 0 && s.buildMs <= s.startMs;
        if (!in.ok || !placed || s.id < 0 || s.id >= kIds || s.state < GEODE_SECTION_INTRO || s.state > GEODE_SECTION_OUTRO) return nullptr;
        last = s.startMs;
        map->sections.push_back(s);
    }
    if (bytes.size() - in.at != map->levels.size()) return nullptr;
    for (uint8_t& level : map->levels) level = static_cast<uint8_t>(bytes[in.at++]);
    return map;
}

std::string shapeText(const MapPtr& map) {
    if (!map || map->sections.empty()) return "";
    std::string out = std::to_string(map->durationMs) + '\n';
    for (size_t i = 0; i < map->levels.size(); ++i) out += (i > 0 ? " " : "") + std::to_string(map->levels[i]);
    const auto line = [&out](int64_t ms, int kind) { out += '\n' + std::to_string(ms) + ' ' + std::to_string(kind); };
    int64_t last = -1;
    for (const Section& s : map->sections) {
        // A build as long as the whole section before it takes that one's place.
        if (s.drop && s.buildMs < s.startMs) {
            if (s.buildMs <= last) out.resize(out.rfind('\n'));
            line(s.buildMs, GEODE_SECTION_BUILD);
        }
        line(s.startMs, s.state);
        last = s.startMs;
    }
    return out;
}

void Store::setDirectory(const std::string& path) {
    if (!path.empty()) ::mkdir(path.c_str(), 0700);
    std::lock_guard<std::mutex> guard(gDirectoryLock);
    directory() = path;
}

std::string Store::pathFor(int fd, int64_t offset, int64_t length, const char* suffix) {
    std::string folder;
    {
        std::lock_guard<std::mutex> guard(gDirectoryLock);
        folder = directory();
    }
    if (folder.empty() || fd < 0) return "";
    offset = std::max<int64_t>(offset, 0);
    if (length <= 0) {
        struct stat st {};
        if (::fstat(fd, &st) != 0 || st.st_size <= offset) return "";
        length = st.st_size - offset;
    }
    uint64_t h = 14695981039346656037ull;
    fnv64(h, &length, sizeof length);
    // The start (tags and the first frames), the middle and the end: enough to tell any two songs apart, without
    // reading either.
    std::array<char, 16384> block;
    for (const int64_t at : {int64_t{0}, length / 2, std::max<int64_t>(0, length - static_cast<int64_t>(block.size()))}) {
        const size_t want = static_cast<size_t>(std::min<int64_t>(static_cast<int64_t>(block.size()), length - at));
        size_t got = 0;
        while (got < want) {
            const ssize_t n = ::pread(fd, block.data() + got, want - got, static_cast<off_t>(offset + at + static_cast<int64_t>(got)));
            if (n < 0 && errno == EINTR) continue;
            if (n < 0) return "";
            if (n == 0) break;
            got += static_cast<size_t>(n);
        }
        fnv64(h, block.data(), got);
    }
    char name[32];
    std::snprintf(name, sizeof name, "/%016llx", static_cast<unsigned long long>(h));
    return folder + name + suffix + ".bin";
}

MapPtr Store::load(const std::string& path) { return decode(read(path, kMaxFileBytes)); }

bool Store::save(const std::string& path, const Map& map) { return !map.sections.empty() && write(path, encode(map)); }

std::string Store::read(const std::string& path, size_t most) {
    if (path.empty()) return "";
    const int fd = ::open(path.c_str(), O_RDONLY | O_CLOEXEC);
    if (fd < 0) return "";
    std::string bytes;
    std::array<char, 4096> block;
    while (bytes.size() <= most) {
        const ssize_t n = ::read(fd, block.data(), block.size());
        if (n < 0 && errno == EINTR) continue;
        if (n <= 0) break;
        bytes.append(block.data(), static_cast<size_t>(n));
    }
    ::close(fd);
    return bytes.size() <= most ? bytes : "";
}

bool Store::write(const std::string& path, const std::string& bytes) {
    if (path.empty()) return false;
    static std::atomic<unsigned> serial{0};
    const std::string beside = path + "." + std::to_string(serial.fetch_add(1)) + ".tmp";
    const int fd = ::open(beside.c_str(), O_CREAT | O_TRUNC | O_WRONLY | O_CLOEXEC, 0600);
    if (fd < 0) return false;
    size_t done = 0;
    bool ok = true;
    while (ok && done < bytes.size()) {
        const ssize_t n = ::write(fd, bytes.data() + done, bytes.size() - done);
        if (n < 0 && errno == EINTR) continue;
        ok = n > 0;
        if (ok) done += static_cast<size_t>(n);
    }
    ok = ok && ::fsync(fd) == 0;
    ok = ::close(fd) == 0 && ok;
    ok = ok && ::rename(beside.c_str(), path.c_str()) == 0;
    if (!ok) ::unlink(beside.c_str());
    return ok;
}

}  // namespace geode::viz::songmap

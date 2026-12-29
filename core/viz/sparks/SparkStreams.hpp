#pragma once
#include <array>
#include <cstddef>
#include <cstdint>
#include <span>
#include <string>
#include <string_view>
#include <vector>

#include "viz/nodes/StyleLinks.hpp"

// Which particles a style has and what the music may steer about them. It stands in the style's links file
// (sound_nodes/styles/<id>.json), beside the graph that moves it:
//
//   "particles": [{"name": "high", "effect": "motes", "size": 0.6, "rate": [0, 90], "up": [-0.8, 0.9, 0]}]
//
// A stream is one kind of particle. Each of its jobs is a number, and stays there, or [at 0, at 1] with where it rests: then it
// is a property of the style, "high.rate", and the graph's outs move it like any other. docs/sound-nodes.md, "Particles".
// Pure: no GL, no clock of its own.
namespace geode::viz::sparks {

inline constexpr size_t kMostStreams = 4;

enum class Job : size_t { Rate, Across, Up, Near, Spread, Lean, Side, Speed, Life, Size, White, Light, Flow, Lift, Wind, End, Count };
inline constexpr size_t kJobs = static_cast<size_t>(Job::Count);

struct JobInfo {
    std::string_view name;
    float least, most;   // what a file may ask for: the engine's limits
    float rest;          // for a stream that does not name it
};

inline constexpr std::array<JobInfo, kJobs> kJobInfo{{
    {"rate", 0.0f, 240.0f, 0.0f},    // puffs a second
    // Where: over the picture, -1 to 1 from left to right and from bottom to top, the far things or the near ones, and how
    // far around that place.
    {"across", -1.0f, 1.0f, 0.0f},
    {"up", -1.0f, 1.0f, 0.0f},
    {"near", -1.0f, 1.0f, 0.0f},
    {"spread", 0.05f, 4.0f, 4.0f},
    // Which way they set out: off the surface, bent down or up, left or right.
    {"lean", -1.0f, 1.0f, 0.0f},
    {"side", -1.0f, 1.0f, 0.0f},
    // Of the effect's own, kept from birth on.
    {"speed", 0.1f, 4.0f, 1.0f},
    {"life", 0.2f, 4.0f, 1.0f},
    {"size", 0.2f, 4.0f, 1.0f},
    {"white", 0.0f, 1.0f, 0.25f},    // 0 is the picture's own colour where they come off
    // On all of the stream's that are in the air: how bright they are, how fast their time runs, what carries them (units a second), and what
    // share of them ends before its time (a second).
    {"light", 0.0f, 2.0f, 1.0f},
    {"flow", 0.0f, 3.0f, 1.0f},
    {"lift", -1.0f, 1.0f, 0.0f},
    {"wind", -1.0f, 1.0f, 0.0f},
    {"end", 0.0f, 8.0f, 0.0f},
}};

struct Range {
    float from = 0.0f;   // at 0
    float to = 0.0f;     // at 1; may be the lower one
    float rest = 0.0f;   // 0..1 between them
    bool moved = false;  // named as a range, so a property
};

struct Stream {
    std::string name;
    std::string effect;  // assets/effects/<effect>.efk
    std::array<Range, kJobs> jobs{};
};

// The streams a links file names, none for a file without. One that is wrong gives none, with what is wrong in `why`.
std::vector<Stream> streamsIn(const std::string& links, std::string* why = nullptr);
// Its ranges as properties: "high.rate", 0 to 1.
std::vector<nodes::Property> propertiesOf(std::span<const Stream> streams);

// What each job is at now.
using Jobs = std::array<float, kJobs>;
inline float at(const Jobs& jobs, Job job) { return jobs[static_cast<size_t>(job)]; }

// Reads a stream's jobs from where the style's links have its properties.
class JobReader {
public:
    JobReader(const Stream& stream, const nodes::StyleLinks& links);
    Jobs read(const nodes::StyleLinks& links) const;

private:
    std::array<Range, kJobs> ranges_{};
    std::array<int, kJobs> places_{};   // among the links' properties, -1 for one that stays
};

// Lets puffs go at a rate that may change all the time. The gaps between them vary, or a steady rate would tick like a
// clock that is not in the music. A puff's number is its seed, so an export throws what the screen threw.
class Emitter {
public:
    void reset() { *this = Emitter(); }

    // Moves by dt seconds and calls puff(number, ago) for each that is due; `ago` is how long before the end of dt it was
    // born, so two of one frame do not fly as one.
    template <typename Puff>
    void step(float rate, float dt, Puff&& puff) {
        if (!(dt > 0.0f) || !(rate > 0.0f)) return;
        owed_ += rate * dt;
        while (owed_ >= gap_) {
            owed_ -= gap_;
            puff(count_, owed_ / rate < dt ? owed_ / rate : dt);
            ++count_;
            gap_ = gapAfter(count_);
        }
    }

private:
    static float gapAfter(uint32_t number);
    float owed_ = 0.0f;
    float gap_ = 0.5f;
    uint32_t count_ = 0;
};

}  // namespace geode::viz::sparks

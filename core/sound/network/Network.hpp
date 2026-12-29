#pragma once
#include <cstdint>
#include <memory>
#include <span>
#include <string_view>
#include <vector>

#include "sound/network/Builtins.hpp"
#include "sound/network/Engine.hpp"
#include "sound/network/Plan.hpp"

namespace geode::sound::net {

// A program running: its operators, and one block of memory for every wire and what is published. One for each stream,
// on one thread. configure() allocates; step() and reset() do not, and neither locks nor logs.
class Network {
public:
    // A published channel: where its values lie in published().
    struct Channel {
        std::string_view name;
        int offset = 0;
        int width = 0;
    };

    explicit Network(std::shared_ptr<const Program> program);
    Network(const Network&) = delete;
    Network& operator=(const Network&) = delete;

    // Makes the operators ready for this rate and hop and settles every width; again when either changes. False, `error`
    // filled in, when an operator cannot run on its inputs, a frame field is of another width or a limit is passed: the
    // network then stands still, and gives out nothing, until a configure() that works. `given` is what the file's engine
    // node reads, wired here once: an output the file reads and `given` lacks is an error.
    bool configure(const Format& format, Error& error, std::span<const Given> given = {});
    bool ready() const { return ready_; }
    // The next hop. Before configure() it does nothing.
    void step(const Hop& hop, const Samples& samples);
    // As after configure(): a seek, a new play.
    void reset();
    // Steps since configure() or reset().
    uint64_t steps() const { return steps_; }

    const Program& program() const { return *program_; }
    const Format& format() const { return format_; }

    // What the network gives out: each name once, in the file's order, side by side in published(). They move only at
    // configure(), so a reader looks a name up once (-1 when there is none) and reads by its place from then on.
    std::span<const Channel> channels() const { return channels_; }
    int find(std::string_view name) const;
    std::span<const float> published() const { return published_; }
    std::span<const float> channel(int place) const {
        const Channel& c = channels_[static_cast<size_t>(place)];
        return published_.subspan(static_cast<size_t>(c.offset), static_cast<size_t>(c.width));
    }

    // Values an operator gave that were no number, each passed on as 0, since configure(); and the node of the last one
    // ("" for none). Any is a fault in that operator.
    uint64_t badValues() const { return badValues_; }
    std::string_view badNode() const { return badOp_ < 0 ? std::string_view() : std::string_view(program_->ops[static_cast<size_t>(badOp_)].id); }

    // The operator of a node, to ask it what no channel says (the song's beat clock). Null when no node that runs has this
    // id, or it is no T. It stays the same one for as long as the network lives. A type is known by its make<T>.
    template <class T>
    T* operatorAt(std::string_view node) {
        for (size_t i = 0; i < running_.size(); ++i) {
            const Program::Op& op = program_->ops[i];
            if (op.id == node) return op.type->make == &net::make<T> ? static_cast<T*>(running_[i].op.get()) : nullptr;
        }
        return nullptr;
    }

    // The floats of the memory block.
    size_t memoryFloats() const { return memory_.size(); }

private:
    struct Running {
        std::unique_ptr<Operator> op;
        // Its spans in ins_ and outs_.
        size_t in = 0;
        size_t inputs = 0;
        size_t out = 0;
        size_t outputs = 0;
    };

    // A wire's values of the hop before, kept for a reader that runs after their source.
    struct Held {
        std::span<const float> from;
        std::span<float> to;
    };

    bool settle(Error& error);
    // Where a wire's values lie.
    std::span<const float> valuesOf(const Program::Wire& wire) const;

    std::shared_ptr<const Program> program_;
    std::vector<Running> running_;  // as the program's ops
    Audio* audio_ = nullptr;        // among them, null when nothing reads the audio
    Engine* engine_ = nullptr;      // the same for what the engine hands over
    Format format_;
    bool ready_ = false;
    std::vector<float> memory_;  // the wires, what is held for the next hop, then what is published
    std::span<float> published_;
    std::vector<std::span<const float>> ins_;
    std::vector<std::span<float>> outs_;
    std::vector<Held> held_;
    std::vector<std::span<const float>> publishFrom_;  // each channel's wire
    std::vector<Channel> channels_;
    uint64_t steps_ = 0;
    uint64_t badValues_ = 0;
    int badOp_ = -1;
};

}  // namespace geode::sound::net

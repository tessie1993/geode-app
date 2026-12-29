#include "sound/network/Network.hpp"

#include <algorithm>
#include <bit>
#include <cmath>
#include <string>

namespace geode::sound::net {

namespace {

// The rates and hops the engine can be asked for: a capture's 8 kHz to a DAC's 192, AnalysisSettings' longest window as one hop.
constexpr float kLowestRate = 8000.0f;
constexpr float kHighestRate = 192000.0f;
constexpr int kLongestHop = 16384;

// By the bits, which holds under any floating-point flags.
bool isBad(float v) { return (std::bit_cast<uint32_t>(v) & 0x7F800000u) == 0x7F800000u; }

// Makes every value that is no number 0; how many there were.
int clean(std::span<float> values) {
    // One pass with no branch in it first, since there is hardly ever one.
    uint32_t bad = 0;
    for (const float v : values) bad |= isBad(v) ? 1u : 0u;
    if (bad == 0) return 0;
    int count = 0;
    for (float& v : values) {
        if (!isBad(v)) continue;
        v = 0.0f;
        ++count;
    }
    return count;
}

}  // namespace

Network::Network(std::shared_ptr<const Program> program) : program_(std::move(program)) {
    for (const Program::Op& op : program_->ops) {
        Running running;
        running.op = op.type->make();
        running.inputs = op.in.size();
        running.outputs = static_cast<size_t>(wordCount(op.type->outputs));
        if (!running_.empty()) {
            running.in = running_.back().in + running_.back().inputs;
            running.out = running_.back().out + running_.back().outputs;
        }
        if (op.type == &kAudio) audio_ = static_cast<Audio*>(running.op.get());
        if (op.type == &kEngine) engine_ = static_cast<Engine*>(running.op.get());
        running_.push_back(std::move(running));
    }
}

bool Network::configure(const Format& format, Error& error, std::span<const Given> given) {
    error = {};
    format_ = format;
    ready_ = false;
    steps_ = 0;
    badValues_ = 0;
    badOp_ = -1;
    channels_.clear();
    published_ = {};
    if (!(format.rate >= kLowestRate && format.rate <= kHighestRate) || format.hop < 1 || format.hop > kLongestHop) {
        error.message = "no analysis runs at " + std::to_string(format.rate) + " Hz with a hop of " + std::to_string(format.hop);
        return false;
    }
    if (engine_ != nullptr) engine_->give(given);
    ready_ = settle(error);
    if (!ready_) {
        channels_.clear();
        published_ = {};
    }
    return ready_;
}

std::span<const float> Network::valuesOf(const Program::Wire& wire) const {
    const auto op = static_cast<size_t>(wire.op);
    const std::span<const float> all = program_->ops[op].type == &kEngine ? engine_->wire(wire.output) : outs_[running_[op].out + static_cast<size_t>(wire.output)];
    return wire.count == 0 ? all : all.subspan(static_cast<size_t>(wire.first), static_cast<size_t>(wire.count));
}

bool Network::settle(Error& error) {
    const std::vector<Program::Op>& ops = program_->ops;
    const auto fail = [&](const std::string& node, std::string message) {
        error = {node, std::move(message)};
        return false;
    };
    const auto wireOf = [&](const Program::Wire& w) { return running_[static_cast<size_t>(w.op)].out + static_cast<size_t>(w.output); };
    const auto nameOf = [&](const Program::Wire& w) {
        const Program::Op& from = ops[static_cast<size_t>(w.op)];
        std::string name = from.id + "." + std::string(wordAt(from.type->outputs, w.output));
        if (w.count == 1) name += "[" + std::to_string(w.first) + "]";
        if (w.count > 1) name += "[" + std::to_string(w.first) + ".." + std::to_string(w.first + w.count - 1) + "]";
        return name;
    };
    const size_t wires = running_.empty() ? 0 : running_.back().out + running_.back().outputs;

    // Which of the audio's and the engine's outputs something reads: the others need carry nothing.
    std::vector<bool> isRead(wires);
    for (const Program::Published& p : program_->published) isRead[wireOf(p.from)] = true;
    for (const Program::Op& op : ops) {
        for (const Program::Wire& w : op.in) isRead[wireOf(w)] = true;
    }

    // The audio's windows are as long as the longest any operator reads. One that asks for none itself (a filter, say)
    // passes on what its own readers ask for.
    if (audio_ != nullptr) {
        std::vector<int> asked(ops.size(), 0);
        uint32_t reads = 0;
        int window = 0;
        bool grew = true;
        const auto reading = [&](const Program::Wire& w, int samples) {
            if (samples > asked[static_cast<size_t>(w.op)]) {
                asked[static_cast<size_t>(w.op)] = samples;
                grew = true;
            }
            if (ops[static_cast<size_t>(w.op)].type == &kAudio) reads |= 1u << w.output;
        };
        for (const Program::Published& p : program_->published) reading(p.from, 0);
        // Backwards, so what runs later has asked already; again, for a wire from the hop before, whose reader runs first.
        while (grew) {
            grew = false;
            for (size_t i = ops.size(); i-- > 0;) {
                const Program::Op& op = ops[i];
                const int samples = op.type->window != nullptr ? op.type->window(format_, op.settings) : asked[i];
                if (samples < 0 || samples > kMaxWindow) {
                    return fail(op.id, "asks for a window of " + std::to_string(samples) + " samples, over the limit of " + std::to_string(kMaxWindow));
                }
                if (op.type == &kAudio) window = asked[i];
                for (const Program::Wire& w : op.in) reading(w, samples);
            }
        }
        audio_->ask(window, reads);
    }

    std::vector<int> widths(wires, 0);
    std::vector<int> in;
    int64_t total = 0;
    int64_t reads = 0;
    // How many channels a wire carries, once its source has said how many it gives. 0 when it picks some that are not there.
    const auto widthOf = [&](const Program::Wire& w) {
        const int all = widths[wireOf(w)];
        return w.count == 0 ? all : w.first + w.count <= all ? w.count : 0;
    };
    const auto noSuch = [&](const std::string& node, const char* what, const Program::Wire& w) {
        return fail(node, what + nameOf(w) + ", and that output has a width of " + std::to_string(widths[wireOf(w)]));
    };
    for (size_t i = 0; i < ops.size(); ++i) {
        const Program::Op& op = ops[i];
        const Running& running = running_[i];
        in.clear();
        for (const Program::Wire& w : op.in) {
            // One from an operator after this has a count (Compiler::widthsAhead), held against the output further down.
            in.push_back(static_cast<size_t>(w.op) < i ? widthOf(w) : w.count);
            if (in.back() == 0) return noSuch(op.id, "reads ", w);
            reads += in.back();
        }
        if (reads > kMaxRead) return fail(op.id, "the nodes up to here read " + std::to_string(reads) + " channels, over the limit of " + std::to_string(kMaxRead));
        const std::span<int> out = std::span(widths).subspan(running.out, running.outputs);
        if (!running.op->configure(format_, op.settings, in, out)) {
            std::string message = std::string(op.type->name) + " cannot run on ";
            for (size_t k = 0; k < in.size(); ++k) {
                message += (k > 0 ? ", " : "") + nameOf(op.in[k]) + " (width " + std::to_string(in[k]) + ")";
            }
            if (in.empty()) message += "these settings";
            return fail(op.id, message + " at " + std::to_string(std::lround(format_.rate)) + " Hz");
        }
        for (size_t k = 0; k < out.size(); ++k) {
            // Only what comes from outside may leave out what nothing reads.
            if ((op.type == &kAudio || op.type == &kEngine) && !isRead[running.out + k]) {
                out[k] = 0;
                continue;
            }
            const std::string output(wordAt(op.type->outputs, static_cast<int>(k)));
            if (op.type == &kEngine && out[k] == 0) return fail(op.id, "nothing hands over its output " + output + " here");
            if (out[k] < 1 || out[k] > kMaxWidth) {
                return fail(op.id, "its output " + output + " has a width of " + std::to_string(out[k]) + ", outside 1 to " + std::to_string(kMaxWidth));
            }
            const int named = wordCount(channelNames(*op.type, static_cast<int>(k)));
            if (named > 0 && named != out[k]) {
                return fail(op.id, "its output " + output + " has a width of " + std::to_string(out[k]) + ", and names for " + std::to_string(named));
            }
            if (op.type != &kEngine) total += out[k];
        }
        if (total > kMaxChannels) return fail(op.id, "the wires up to here carry " + std::to_string(total) + " channels, over the limit of " + std::to_string(kMaxChannels));
    }

    // What is read from the hop before: straight from its source when that has not run yet in this hop, else from a copy.
    const auto isHeld = [](const Program::Wire& w, size_t reader) { return w.before && static_cast<size_t>(w.op) <= reader; };
    for (size_t i = 0; i < ops.size(); ++i) {
        for (const Program::Wire& w : ops[i].in) {
            if (widthOf(w) == 0) return noSuch(ops[i].id, "reads ", w);
            if (isHeld(w, i)) total += widthOf(w);
        }
        if (total > kMaxChannels) return fail(ops[i].id, "what it reads from the hop before brings the wires to " + std::to_string(total) + " channels, over the limit of " + std::to_string(kMaxChannels));
    }

    int given = 0;
    for (const Program::Published& p : program_->published) {
        const int width = widthOf(p.from);
        if (width == 0) return noSuch(ops[static_cast<size_t>(p.from.op)].id, "gives out ", p.from);
        channels_.push_back({p.name, given, width});
        given += width;
        if (given > kMaxPublishedValues) {
            return fail(ops[static_cast<size_t>(p.from.op)].id, "published as \"" + p.name + "\", it brings what is given out to " + std::to_string(given) +
                                                                    " values, over the limit of " + std::to_string(kMaxPublishedValues));
        }
    }
    for (const Program::Fill& fill : program_->frame) {
        const Channel& channel = channels_[static_cast<size_t>(fill.channel)];
        int wanted = 0;
        for (const policy::Row* field : fill.fields) wanted += field->count;
        const int width = fill.count == 0 ? channel.width : fill.count;
        if (wanted == width && fill.first + width <= channel.width) continue;
        const Program::Published& from = program_->published[static_cast<size_t>(fill.channel)];
        std::string what = "frame field \"" + std::string(fill.fields.front()->name) + "\"";
        if (fill.fields.size() > 1) what += " and the " + std::to_string(fill.fields.size() - 1) + " after it have";
        else what += " has";
        what += " a width of " + std::to_string(wanted) + ", and channel \"" + from.name + "\" one of " + std::to_string(channel.width);
        if (fill.count > 0) what += ", of which channels " + std::to_string(fill.first) + " to " + std::to_string(fill.first + width - 1) + " are picked";
        return fail(ops[static_cast<size_t>(from.from.op)].id, what);
    }

    memory_.assign(static_cast<size_t>(total + given), 0.0f);
    outs_.clear();
    ins_.clear();
    held_.clear();
    publishFrom_.clear();
    size_t at = 0;
    for (size_t i = 0; i < ops.size(); ++i) {
        for (size_t k = 0; k < running_[i].outputs; ++k) {
            // The engine's lie in its own memory.
            const size_t width = ops[i].type == &kEngine ? 0 : static_cast<size_t>(widths[running_[i].out + k]);
            outs_.push_back(std::span(memory_).subspan(at, width));
            at += width;
        }
    }
    for (size_t i = 0; i < ops.size(); ++i) {
        for (const Program::Wire& w : ops[i].in) {
            std::span<const float> values = valuesOf(w);
            if (isHeld(w, i)) {
                held_.push_back({values, std::span(memory_).subspan(at, values.size())});
                at += values.size();
                values = held_.back().to;
            }
            ins_.push_back(values);
        }
    }
    for (const Program::Published& p : program_->published) publishFrom_.push_back(valuesOf(p.from));
    published_ = std::span(memory_).subspan(at);
    return true;
}

void Network::step(const Hop& hop, const Samples& samples) {
    if (!ready_) return;
    if (audio_ != nullptr) audio_->hear(samples);
    for (size_t i = 0; i < running_.size(); ++i) {
        const Running& r = running_[i];
        const std::span<const std::span<float>> outs = std::span(outs_).subspan(r.out, r.outputs);
        r.op->step(hop, std::span(ins_).subspan(r.in, r.inputs), outs);
        for (const std::span<float> out : outs) {
            const int bad = clean(out);
            if (bad == 0) continue;
            badValues_ += static_cast<uint64_t>(bad);
            badOp_ = static_cast<int>(i);
        }
    }
    for (const Held& h : held_) std::copy(h.from.begin(), h.from.end(), h.to.begin());
    for (size_t i = 0; i < channels_.size(); ++i) {
        std::copy(publishFrom_[i].begin(), publishFrom_[i].end(), published_.begin() + channels_[i].offset);
    }
    ++steps_;
}

void Network::reset() {
    if (!ready_) return;
    for (const Running& r : running_) r.op->reset();
    std::fill(memory_.begin(), memory_.end(), 0.0f);
    steps_ = 0;
}

int Network::find(std::string_view name) const {
    for (size_t i = 0; i < channels_.size(); ++i) {
        if (channels_[i].name == name) return static_cast<int>(i);
    }
    return -1;
}

}  // namespace geode::sound::net

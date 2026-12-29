#pragma once
#include <cstring>
#include <vector>

#include "sound/SoundFrame.h"
#include "sound/network/Network.hpp"

namespace geode::sound::net {

// Writes what a network says about GeodeSoundFrame into a frame SoundEngine made: the fields its file fills, and no other
// float. So a field moves from the engine to the network by one line of the file, and back by taking it out.
class FrameFiller {
public:
    // The network must be configured, and outlive this. Make a new one after each configure().
    explicit FrameFiller(const Network& network) : network_(network) {
        if (!network.ready()) return;
        for (const Program::Fill& fill : network.program().frame) {
            size_t from = static_cast<size_t>(network.channels()[static_cast<size_t>(fill.channel)].offset + fill.first);
            for (const policy::Row* field : fill.fields) {
                const size_t floats = static_cast<size_t>(field->count);
                // Fields that lie side by side in both go as one.
                if (!copies_.empty() && copies_.back().from + copies_.back().floats == from &&
                    copies_.back().to + copies_.back().floats * sizeof(float) == field->offset) {
                    copies_.back().floats += floats;
                } else {
                    copies_.push_back({from, field->offset, floats});
                }
                from += floats;
            }
        }
    }
    // After the network's step for this frame's hop. Before its first the frame stays as it is. Allocates nothing.
    void fill(GeodeSoundFrame& frame) const {
        if (network_.steps() > 0) write(frame);
    }
    // The same at any time: before the first step every field is 0.
    void write(GeodeSoundFrame& frame) const {
        for (const Copy& c : copies_) {
            std::memcpy(reinterpret_cast<char*>(&frame) + c.to, network_.published().data() + c.from, c.floats * sizeof(float));
        }
    }

private:
    struct Copy {
        size_t from;  // into published()
        size_t to;    // bytes into the frame
        size_t floats;
    };
    const Network& network_;
    std::vector<Copy> copies_;
};

}  // namespace geode::sound::net

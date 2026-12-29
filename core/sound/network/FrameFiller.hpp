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
            const Network::Channel& from = network.channels()[static_cast<size_t>(fill.channel)];
            copies_.push_back({static_cast<size_t>(from.offset), fill.field->offset, static_cast<size_t>(from.width) * sizeof(float)});
        }
    }
    // After the network's step for this frame's hop. Before its first the frame stays as it is. Allocates nothing.
    void fill(GeodeSoundFrame& frame) const {
        if (network_.steps() == 0) return;
        for (const Copy& c : copies_) std::memcpy(reinterpret_cast<char*>(&frame) + c.to, network_.published().data() + c.from, c.bytes);
    }

private:
    struct Copy {
        size_t from;  // floats into published()
        size_t to;    // bytes into the frame
        size_t bytes;
    };
    const Network& network_;
    std::vector<Copy> copies_;
};

}  // namespace geode::sound::net

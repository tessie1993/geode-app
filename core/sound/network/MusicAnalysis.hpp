#pragma once
#include <memory>
#include <span>

#include "sound/network/Network.hpp"

namespace geode::sound::net {

// The second network, music-network.json: the notes, slides, arps, runs and density a sound graph may ask for beyond the
// frame (sound/SoundDetail, kDetailMusic). Apart from the default network, since nothing but such a graph hears it, and
// it runs only while one asks. A new operator is a node and a publish line in the file; what a graph can name follows
// from it (sound/MusicChannels.hpp).
Document musicDocument();
// The same, compiled once for the whole process. Never null: default_analysis_test loads and runs it.
std::shared_ptr<const Program> musicProgram();

}  // namespace geode::sound::net

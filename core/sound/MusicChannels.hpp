#pragma once
#include <array>
#include <string_view>

namespace geode::sound {

// What the music network (network/music-network.json) gives a sound graph: each published channel by its name, where its
// values lie in SoundDetail::music, how many there are, and what each is called ("" where a place is all it has). Made from the
// file, as MusicNetwork.inc is, so whoever reads a name needs no network and no operator.
struct MusicChannel {
    std::string_view name;
    int at;
    int width;
    std::string_view places;  // "active|step|height"
};
inline constexpr auto kMusicChannels = std::to_array<MusicChannel>({
#include "sound/network/MusicChannels.inc"
});
inline constexpr int kMusicValues = kMusicChannels.back().at + kMusicChannels.back().width;

}  // namespace geode::sound

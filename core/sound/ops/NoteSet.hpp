#pragma once

// The notes that sound now, as channels: the set ops::Notes writes and ops::Arp, ops::Glide and ops::Layers read. Every
// channel is kSlots wide. A note keeps its slot from its start until it has faded, so one object on screen can follow
// one note, and a slot is empty for at least one hop between two notes.
namespace geode::sound::ops::notes {

constexpr int kSlots = 12;

enum Channel {
    kPitch,  // the MIDI note it sounds at now, with its fraction: a slide moves it. 0 when the slot is empty
    kLevel,  // 0..1 against the loudest note of the last seconds; falls to 0 as the note fades
    kStart,  // the attack's strength, 0..1, on the one hop the note starts or is struck again; 0 on every other
    kAge,    // seconds since that start; 0 when empty
    kHeld,   // 1 while the note sounds, 0 while it fades out or the slot is empty
    kChannels
};

}  // namespace geode::sound::ops::notes

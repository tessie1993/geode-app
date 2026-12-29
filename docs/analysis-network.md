# Analysis network

The analysis network turns sound into numbers: levels, bands, beats. It is a chain of small operators, written in a file. It runs once per analysis hop (512 samples, about 11 ms), on the analysis thread, one network per audio stream.

It gives out named channels, and it can fill the fields of `GeodeSoundFrame` that `SoundEngine` fills today. Style graphs ([sound-nodes.md](sound-nodes.md)) are the other half: they read those values and move the picture.

The runner is in `core/sound/network`. The file reader is in `core/soundfile`. Nothing in the app uses it yet: see [Switching over](#switching-over).

## The file

```json
{
  "format": "geode-analysis-network",
  "version": 1,
  "name": "Levels and notes",
  "nodes": [
    {"id": "sound", "type": "audio"},
    {"id": "fft", "type": "spectrum", "in": "sound", "size": 4096},
    {"id": "notes", "type": "bands", "in": "fft", "low": 55, "high": 7040, "perOctave": 12},
    {"id": "loud", "type": "level", "in": "sound.mono", "scale": "unit"},
    {"id": "size", "type": "level", "in": "sound", "scale": "linear"}
  ],
  "publish": [
    {"name": "notes", "from": "notes"},
    {"name": "loudness", "from": "loud.rms"},
    {"name": "rms", "from": "size"}
  ],
  "frame": [
    {"field": "loudness", "from": "loudness"},
    {"field": "level", "from": "loudness"},
    {"field": "rms", "from": "rms"}
  ]
}
```

- `nodes`: `id`, `type`, `in` and the settings, as in a style graph. Nodes may be in any order. `pos` is allowed and ignored.
- `in`: `node` is that node's first output, `node.output` a named one. Give a list for more than one input.
- `publish`: the channels the network gives out. `from` is written like an input.
- `frame`: which published channel fills which field of `core/sound/SoundFrame.h`. An array such as `chroma` is filled whole, and its width must match. `waveform` and `fadeGain` cannot be filled: the first is drawn for each picture, the second is told by the player.

`publish` and `frame` are lists, so that two entries with one name are caught.

A wire carries a set of channels: 1 for a level, 12 for a chroma, 1025 for a spectrum. The width is fixed when the network is configured. Where inputs go together, 1 spreads to all, equal widths pair by position, and any other mix is an error.

A node that no published channel depends on is checked, except for its widths, and then left out. It costs nothing.

## Errors

A bad file is refused with a message that names the node, such as `node "fft": size is 1000, not a power of two`. An error in `publish` or `frame` names the channel or field.

There are two steps. `load()` finds everything that does not need the sample rate: unknown types, names and settings, values out of range, loops, a frame field filled twice. `Network::configure()` finds the rest: widths that do not go together, a frame field of another width, too many channels.

## The operators

| Type | Inputs | Outputs (first is the default) | Settings |
|---|---|---|---|
| `audio` | 0 | `mono`, `left`, `right`, `side`: the newest window. `monoHop`, `leftHop`, `rightHop`, `sideHop`: this hop's new samples only | One `audio` per file |
| `spectrum` | audio window | `magnitude`: `size` / 2 + 1 values. A full-scale sine reads 1 | `size` (2048, a power of two from 256 to 32768) |
| `bands` | magnitude | `level`: one value per band, equally spaced in pitch. A sine inside a band reads its amplitude | `low` (27.5 Hz) and `high` (14080 Hz): the centres of the first and last band. `perOctave` (12) |
| `level` | audio window | `rms`, `peak` | `window` (2048 samples). `scale`: `db`, `unit` (0 at the floor, 1 at full scale), `linear`. `floor` (-60 dB) |

Things to know:

- `mono` is (left + right) / 2, `side` is (left - right) / 2.
- All audio windows have the same length, the longest that any operator asks for. The newest sample is last. Before there is enough sound, the start of the window is silence.
- The number of bands depends on the settings only, so it is the same at every sample rate. A band above half the sample rate reads 0.
- Low bands need a large `size`. At 2048 a semitone is narrower than one step of the spectrum below about 400 Hz, so a low note shows in several bands. At 16384 that is so below about 50 Hz.

## Adding an operator

Three places: the operator's file, one line in the table, one line in `core/CMakeLists.txt`.

```cpp
// core/sound/ops/Smooth.cpp
#include "sound/ops/Smooth.hpp"  // extern const OperatorType kSmooth;
#include <cmath>
#include <vector>

namespace geode::sound::net {
namespace {
constexpr SettingInfo kSettings[] = {number("time", 0.1f, 0.001f, 10.0f, "s")};

class Smooth final : public Operator {
    float time_ = 0.0f;
    std::vector<float> y_;
    bool configure(const Format&, std::span<const float> settings, std::span<const int> in, std::span<int> out) override {
        time_ = settings[0];
        y_.assign(static_cast<size_t>(in[0]), 0.0f);
        out[0] = in[0];
        return true;
    }
    void step(const Hop& hop, std::span<const std::span<const float>> in, std::span<const std::span<float>> out) override {
        const float keep = std::exp(-hop.seconds / time_);
        for (size_t i = 0; i < y_.size(); ++i) out[0][i] = y_[i] = in[0][i] + (y_[i] - in[0][i]) * keep;
    }
    void reset() override { y_.assign(y_.size(), 0.0f); }
};
}  // namespace

constexpr OperatorType kSmooth{"smooth", 1, 1, "value", "value", kSettings, make<Smooth>};
}  // namespace geode::sound::net
```

Then add `&kSmooth,` to the table in `core/sound/network/Registry.cpp`, and include its header there. Add the `.cpp` to `geode_sound` in `core/CMakeLists.txt` and to `analysis_network_test` in `core/tests/host-tests.txt`. The test checks every row of the table.

`OperatorType`, field by field:

- `minInputs`, `maxInputs`: equal for fixed inputs. A larger maximum means the last ones may be left out. For a list, use `kMaxInputs`. `in.size()` in `configure()` says how many the file connects.
- `inputs`, `outputs`: names, separated by `|`.
- The settings arrive in `configure()` in the table's order. A choice arrives as its place in the list, a flag as 0 or 1. They are already checked.
- `window` (optional): for an operator that reads audio. It returns how many samples to ask for. Read only the last ones, `in[0].last(n)`: the window can be longer when another operator asks for more.
- `wrong` (optional): what two settings get wrong together, such as "high must be above low".

Rules:

- `configure()` may allocate. `step()` and `reset()` may not allocate, lock or log. `configure()` can be called again, and must then start afresh.
- `sharedWidth(in)` in `Operator.hpp` is the size rule. It gives 0 when the widths do not go together: return false then, and the error names the inputs and their widths.
- Count time with `hop.seconds` or from `format.rate`, never in hops of a fixed length.
- An output still holds the values of the hop before when `step()` begins, and 0 after a reset.
- Every output must be finite. The runner replaces any other value with 0 and counts it (`badValues()`, `badNode()`), but it cannot repair the operator's own state.

## In code

```cpp
net::Loaded loaded = net::load(text);                  // allocates: not on the analysis thread
net::Network network(loaded.program);                  // check loaded.program first, or show loaded.error.text()
net::Error error;
if (!network.configure({48000.0f, 512}, error)) show(error.text());

const int notes = network.find("notes");               // once; -1 when there is none
network.step({position, 512 / 48000.0f}, {left, right});  // each hop
use(network.channel(notes));
```

`published()` is all the channels in one block, so they can be copied to another thread at once.

## Limits

| Limit | Value | Why |
|---|---|---|
| Text | 64 KB | As for a style graph |
| Nodes | 128 | One for each frame field and a few more, though most operators give several |
| Inputs of one node | 16 | |
| Published channels | 192 names, 2048 values | Every frame field, and half as many again. The values hold the frame and a 2048-point spectrum. A reader keeps about 2.5 s of them, under 2 MB |
| One wire | 32768 | The longest audio window, 0.7 s |
| All wires | 262144 values, 1 MB | It also limits the work: a file cannot ask for a hundred of the largest transforms |
| Sample rate, hop | 8 to 192 kHz, 1 to 16384 samples | What the engine can be asked for |

All wires are in one block, made by `configure()`. The operators keep their own state beside it.

## Switching over

`SoundEngine` stays in charge while its fields move to the network one by one. `FrameFiller` copies the fields that the file's `frame` list names into a frame that `SoundEngine` made. It changes no other value. So one line in the file moves a field, and removing the line moves it back.

For each field:

1. Write the operators and add them to the default network. Publish the channel.
2. In a host test, run the engine and the network on the same samples, and compare with `frameDifferences()` in `core/tests/FrameDifference.hpp`. It gives the largest and the RMS difference of each field. `testBesideEngine` in `analysis_network_test.cpp` shows how.
3. Decide what difference is acceptable, and add the line to `frame`.
4. When nothing in `SoundEngine` uses the old code any more, delete it.

`rms`, `level` and `loudness` have been through step 2: they equal the engine's bit for bit at 44.1 and 48 kHz.

What the hook in `SoundEngine` has to get right:

- **The same samples.** The network must hear what the engine's detectors hear: after the halving of high rates, the DC filter, the automatic gain and the trim. That is what `feed()` writes to the ring. With raw samples, `rms` was off by up to 0.013 in the same test.
- **The right moment.** Step the network and fill the frame in `analyse()`, after `absolute()` and before `emotion_.step()`. The feeling, the held triggers and the kept hop are all made from that frame.
- **What other stages read.** A stage inside the engine that reads its own state, and not the frame, still hears the old value. Move such stages in order, the ones that are read first.
- **The beat phases.** `beatPhase`, `barPhase` and `phrasePhase` are worked out again for each picture from the engine's beat clock (`Rhythm::Clock`). A channel that fills them is overwritten. They can move only together with that clock.
- **Starting over.** `reset()` with the engine's `reset()`. A new sample rate needs `configure()`. After a gap in the audio the engine reads a whole window of silence at once, while the network fills up with silence hop by hop.
- **Who loads it.** `core/sound` has no JSON reader, because `tools/sound-module-gate.sh` keeps the module on its own. The app loads the file and hands over a `Program`. Before the old code can be deleted, a bare `SoundEngine` in a test needs a default network too: either the tests load the file, or the default is a `Document` written in C++.

## Adding to the default network

Not built. This is the design.

A style, or a user, should be able to add nodes to the default network with a small file:

```
{"format": "geode-analysis-network", "version": 1, "extends": "default",
 "nodes": [{"id": "mine", "type": "level", "in": "notes", "scale": "linear"}],
 "publish": [{"name": "mine", "from": "mine.peak"}]}
```

It can work with the parts that exist. A `Document` is plain data, so two can be put together before `compile()`. `testTwoDocuments` in the test does exactly that, and the joined network compiles. Two ways to run it:

**One joined network.** The new file can read any node of the default one. But a network cannot change while it runs, so each style change would build a new one, and the beat, the key and the running means would start over in the middle of a song. A mistake in a style's file could also stop the analysis for everything.

**A second network after the first (recommended).** The default network runs on, untouched. The added file is a network of its own, stepped after it on the same hop. A small built-in operator, for example `channel`, gives it the default network's published channels. Then:

- A style change replaces only the second network. A bad file stops only itself.
- The added file reads published channels, not inner nodes, so the default network can be changed inside without breaking it.
- `frame` is refused in such a file: a style must not change what other styles hear.
- A published name that the default network already has is an error.
- It has its own `audio` when it needs one, at the cost of a second copy of the window.

To build: the `extends` key in the reader, the `channel` operator, a second `Network` beside the first on the analysis thread, and handing it over between two hops. The new network must be made and configured on another thread, because `configure()` allocates.

## Tests

`bash tools/host-tests.sh --only analysis_network_test`. It also prints what a hop costs. `analysis_network_asan` is the same test under the address and undefined behaviour checks.

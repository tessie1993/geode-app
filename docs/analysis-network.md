# Analysis network

The analysis network turns sound into numbers: levels, bands, beats. It is a chain of small operators, written in a file. It runs once per analysis hop (512 samples, about 11 ms), on the analysis thread, one network per audio stream.

It gives out named channels, and it can fill the fields of `GeodeSoundFrame` that `SoundEngine` fills today. Style graphs ([sound-nodes.md](sound-nodes.md)) are the other half: they read those values and move the picture.

The runner is in `core/sound/network`. The file reader is in `core/soundfile`. The whole sound analysis is written as a network, [default-network.json](../core/sound/network/default-network.json), and gives the same values as `SoundEngine` does, bit for bit. `SoundEngine` does not use it yet: see [The default network](#the-default-network).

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
- `in`: `node` is that node's first output, `node.output` a named one. Give a list for more than one input. `[...]` after it takes some of the channels, and `{"before": ...}` takes the values of the hop before: see below.
- `publish`: the channels the network gives out. `from` is written like an input, but not from the hop before.
- `frame`: which published channel fills which field of `core/sound/SoundFrame.h`. `from` is a published name, with `[...]` for a part of it. `"field"` names one field. `"fields"` is a list of them, which take the channels in order. An array such as `chroma` takes 12. The widths must match. `waveform` and `fadeGain` cannot be filled: the first is drawn for each picture, the second is told by the player.

`publish` and `frame` are lists, so that two entries with one name are caught.

A wire carries a set of channels: 1 for a level, 12 for a chroma, 1025 for a spectrum. The width is fixed when the network is configured. Where inputs go together, 1 spreads to all, equal widths pair by position, and any other mix is an error.

### Some of the channels

`notes[3]` is one channel, counted from 0. `notes[0..11]` is twelve: both ends are included. An output whose channels have names takes those too: `events[onset]`, `energy[energyShort..energyLong]`. A wrong name is refused with the list of the right ones. A window of audio cannot be cut this way, because its length depends on what the other operators ask for.

### The hop before

Links may not run in a loop, but for one kind: `{"before": "drive.eased"}` is what `drive.eased` was on the hop before. It is 0 on the first hop and on the first after a reset. It is the same value wherever the two nodes stand in the file, and a node may read itself.

```json
{
  "format": "geode-analysis-network",
  "version": 1,
  "nodes": [
    {"id": "sound", "type": "audio"},
    {"id": "loud", "type": "level", "in": "sound", "scale": "linear"},
    {"id": "loudBefore", "type": "level", "in": {"before": "sound"}, "scale": "linear"}
  ],
  "publish": [{"name": "now", "from": "loud"}, {"name": "before", "from": "loudBefore"}]
}
```

In a true loop the reader is made before its source, so the reader has to know the width first. Outputs with channel names have a known width. For any other, say which channels: `{"before": "mix.sum[0..11]"}`. The error message says so.

### Leaving out

A node that no published channel depends on is checked, except for its widths, and then left out. It costs nothing.

## Errors

A bad file is refused with a message that names the node, such as `node "fft": size is 1000, not a power of two`. An error in `publish` or `frame` names the channel or field.

There are two steps. `load()` finds everything that does not need the sample rate: unknown types, names and settings, values out of range, loops, a frame field filled twice. `Network::configure()` finds the rest: widths that do not go together, a frame field of another width, too many channels.

## The operators

| Type | Inputs | Outputs (first is the default) | Settings |
|---|---|---|---|
| `engine` | 0 | What `SoundEngine` has worked out before any operator: `flow`, `tuning`, `slices`, `punch`, `power`, `attack`, `meter`, `rms`, `left`, `right`, `mag`, `tilted`, `longMag`. `core/sound/ops/Ports.hpp` says what each is | One `engine` per file |
| `audio` | 0 | `mono`, `left`, `right`, `side`: the newest window. `monoHop`, `leftHop`, `rightHop`, `sideHop`: this hop's new samples only | One `audio` per file |
| `spectrum` | audio window | `magnitude`: `size` / 2 + 1 values. A full-scale sine reads 1 | `size` (2048, a power of two from 256 to 32768) |
| `bands` | magnitude | `level`: one value per band, equally spaced in pitch. A sine inside a band reads its amplitude | `low` (27.5 Hz) and `high` (14080 Hz): the centres of the first and last band. `perOctave` (12) |
| `level` | audio window | `rms`, `peak` | `window` (2048 samples). `scale`: `db`, `unit` (0 at the floor, 1 at full scale), `linear`. `floor` (-60 dB) |

`levels`, `spectrumRow`, `tone`, `flux`, `energy`, `stereo`, `drums`, `attacks`, `events`, `melody`, `clocks`, `passage`, `song` and `drive` are the operators of the default network. The comment at the top of each header in `core/sound/ops` lists its inputs and outputs, the `OperatorType` at its end their names. Only `passage` has settings: what a user can tune arrives as `engine.tuning`.

`notes`, `glide`, `arp`, `runs` and `density` hear what is played instead of drum hits. They are in the [music network](#the-music-network) and not in the default one, so they cost nothing until a style or a graph asks:

```json
{
  "format": "geode-analysis-network",
  "version": 1,
  "nodes": [
    {"id": "engine", "type": "engine"},
    {"id": "notes", "type": "notes", "in": ["engine.longMag", "engine.mag", "engine.flow"]},
    {"id": "glide", "type": "glide", "in": ["notes.pitch", "notes.level", "notes.start", "notes.age", "notes.held", "engine.flow"]},
    {"id": "arp", "type": "arp", "in": ["notes.pitch", "notes.level", "notes.start", "notes.age", "notes.held", "engine.flow"]},
    {"id": "runs", "type": "runs", "in": ["notes.pitch", "notes.level", "notes.start", "notes.age", "notes.held", "engine.flow"]},
    {"id": "density", "type": "density", "in": ["engine.longMag", "engine.flow"]}
  ],
  "publish": [
    {"name": "notes", "from": "notes.pitch"},
    {"name": "slide", "from": "glide.glide"},
    {"name": "arp", "from": "arp.active"},
    {"name": "run", "from": "runs.run"},
    {"name": "path", "from": "runs.trail"},
    {"name": "density", "from": "density.density"},
    {"name": "filled", "from": "density.bands"}
  ]
}
```

`notes` gives up to 12 notes at once, each in a slot it keeps from its start until it has faded (`core/sound/ops/NoteSet.hpp`), and `roll`, how likely each of 73 keys sounds. Its keys follow the music's own tuning, so a song at A = 432 Hz or a tape at another speed is heard as well as one at A = 440 Hz; `pitch` is always the true pitch, with its fraction. `glide` tells a note that slides, `arp` an arpeggio with its steps, speed and direction.

`runs` follows notes that go somewhere one after another: a melody, a scale, a riff, an arp. It is made for movement through space: `height` goes up and down with the pitch, `distance` only goes on, one for each note, `direction` tells rising from falling, and `trail` holds the last 8 notes. `density` is how full the frequency range is, whatever the loudness: `now`, `slow` (the passage), `low`, `middle`, `high`, `change` (filling up or thinning out), and `bands`, how filled each of 24 bands is.

`passage` follows the longer changes, over seconds to a minute, against what the song itself usually has. The default network runs it and publishes it as `passage` and `parts`:

| Channel | Range | What |
|---|---|---|
| `energy` | 0..1 | how full this moment is between the quietest and the fullest of the song lately |
| `trend`, `course` | -1..1 | the level falling or rising over 5 and over 20 seconds, weighed by how surely |
| `build` | 0..1 | the highs climb and go on climbing. One step up is no build |
| `emptied` | 0..1 | how much of what the song usually has is gone |
| `change` | 0..1 | how different the last 4 seconds are from the 8 before |
| `since` | seconds | since the last `section` |
| `back` | one hop | what was missing for 4 seconds is back at once, 0..1 how much |
| `drop` | one hop | the same after a build or a breakdown, 0..1 how tense that was |
| `section` | one hop | another part has begun: at once with a strong `back`, else about 2.5 s after it began |
| `parts[low]`, `[lowMiddle]`, `[highMiddle]`, `[top]` | -1..1 | each band against what the song usually has there: gone, as usual, more |

`song` turns `build` and `drop` into the frame's `buildUp`, `drop` and `sectionState`. The frame's `sectionChange` and `sectionId` are still Form's own, on downbeats.

What they listen for is set in the file, not in the code: `notes` takes `startsAt` and `staysAbove`; `glide` takes `away` and `slowest`; `arp` takes `minSteps`, `fastest`, `slowest`, `sureFrom` and `sureUntil`; `runs` takes `fewest`, `longest` and `farthest`; `density` takes `empty`, `full`, `tilt`, `forget` and `passage`; `passage` takes `usual`, `rise`, `missing`, `backAt`, `before`, `after`, `sectionAt`, `rest`, `tense`, `holds` and `opens`. The defaults are what the detectors were tuned with.

Things to know:

- `engine` copies nothing. Its wires are the caller's own buffers, wired once by `configure()`. An output that the caller does not hand over is an error only when something reads it.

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
- `channels` (optional): what the channels of each output are called, `"kick|snare|hat;;peak"`, one list for each output. They can then be picked by name, and the width is known before the operator is made. The runner checks that there are as many as names.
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

A file with an `engine` node also needs the buffers: `network.configure(format, error, {{"mag", mag}, {"rms", rms}})`, as a list of `Given`. They must stay in place, as wide as they are, for as long as the network runs, and hold finite values: the network does not clean memory that is not its own.

`network.operatorAt<ops::Song>("song")` is a node's operator, for what no channel says, such as the beat clock. It is null when the node is of another type.

## Limits

| Limit | Value | Why |
|---|---|---|
| Text | 64 KB | As for a style graph |
| Nodes | 128 | One for each frame field and a few more, though most operators give several |
| Inputs of one node | 16 | |
| Published channels | 192 names, 2048 values | Every frame field, and half as many again. The values hold the frame and a 2048-point spectrum. A reader keeps about 2.5 s of them, under 2 MB |
| One wire | 32768 | The longest audio window, 0.7 s |
| All wires | 262144 values, 1 MB | The longest windows of all four audio signals, and seven transforms of them |
| All inputs together | 524288 values | It limits the work: a hundred levels of the longest window would fit the line above, and take longer than a hop |
| Sample rate, hop | 8 to 192 kHz, 1 to 16384 samples | What the engine can be asked for |

All wires are in one block, made by `configure()`. The operators keep their own state beside it.

## The default network

`core/sound/network/default-network.json` is the analysis the app runs: 14 operators on the engine's buffers, everything they give published, and the frame fields they fill. `SoundEngine` runs it through `net::DefaultAnalysis`.

`default_analysis_test` runs it beside the same wiring written by hand (`core/tests/HandWired.hpp`) on the buffers of a real `SoundEngine`. Music, silence, stalls, seeks, track boundaries, tuning changes and the automatic gain, at 44.1, 48 and 96 kHz: all values are the same bits.

**Where it lives.** A bare `SoundEngine` in a test, and one in an export, need the network with no app to hand them a file. `core/sound` has no JSON reader, because `tools/sound-module-gate.sh` keeps the module on its own. So the network is compiled in:

- `default-network.json` is what a person edits. It is not packed into the app, since nothing there reads it.
- `DefaultNetwork.inc` is the same as a `Document` in C++, made from the `.json`. There is no file to find, no text to read and no way for it to fail in the app.
- `defaultProgram()` compiles it once for the whole process. All engines share the result.

After an edit of the `.json`, or of the `Document` struct:

```
bash tools/host-tests.sh --only default_analysis_test      # builds it; it fails, and says that the two differ
./default_analysis_test --write core/sound/network/default-network.json core/sound/network/DefaultNetwork.inc
bash tools/host-tests.sh --only default_analysis_test      # builds the new one
```

The test compares the two on every run, so CI refuses one without the other.

**A new input for the operators.** A field that `ops::Sources` gains is an output of `engine` as well: its name in `Engine.cpp`, and its line in `DefaultAnalysis.cpp`. The test does not build until that is done.

## The music network

`core/sound/network/music-network.json` is a second network: notes, slides, arps, runs and density. It runs after the default one on the same hop, only while a style's links or a sound graph read it (`kDetailMusic` in `SoundDetail.hpp`), so the frame and the default network never change by it. `Detailer` runs it on the engine's buffers. Style graphs read what it publishes by name with a `channel` node (`docs/sound-nodes.md`).

It is compiled in like the default network, and its published names with it. After an edit:

```
bash tools/host-tests.sh --only default_analysis_test      # builds it; it fails, and says that the two differ
./default_analysis_test --write core/sound/network/music-network.json core/sound/network/MusicNetwork.inc core/sound/network/MusicChannels.inc
bash tools/host-tests.sh --only default_analysis_test      # builds the new one
```

To give the styles another channel: add its operator to the file, publish it, and run the above. The places of a channel are named by its operator's outputs.

## Changing an analysis

`FrameFiller` copies the fields that a file's `frame` list names into a frame that `SoundEngine` made. It changes no other value. So a changed operator can be tried on one field at a time:

1. In a host test, run the engine and the network on the same samples, and compare with `frameDifferences()` in `core/tests/FrameDifference.hpp`. It gives the largest and the RMS difference of each field. `testBesideEngine` in `analysis_network_test.cpp` shows how.
2. Decide what difference is acceptable.

What such a test has to get right:

- **The same samples.** A network with an `audio` node must hear what the engine's detectors hear: after the halving of high rates, the DC filter, the automatic gain and the trim. That is what `feed()` writes to the ring. With raw samples, `rms` was off by up to 0.013 in the same test. A network on `engine` has this by itself.
- **The beat phases.** `beatPhase`, `barPhase` and `phrasePhase` are worked out again for each picture from the engine's beat clock (`Rhythm::Clock`). A channel that fills them is overwritten. They can move only together with that clock.
- **Starting over.** `reset()` with the engine's `reset()`. A new sample rate needs `configure()`.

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

`bash tools/host-tests.sh --only analysis_network_test` tests the runner and the file. `--only default_analysis_test` tests the default network. Both print what a hop costs. `analysis_network_asan` and `default_analysis_asan` are the same tests under the address and undefined behaviour checks.

# Sound nodes

A sound graph is a small file that says how the music moves the picture. Nodes are chained: pick a sound, shape it, send it to a control.

```
kick -> trigger -> multiply -> out (zoom)
```

It works the way Houdini's channel nodes do. The engine is in `core/viz/nodes`. Three examples are in `app/src/main/assets/sound_nodes`. No style uses a graph yet, and there is no editor yet. The flying particles (Customize › Effects, `core/viz/flying`) do: `flying_particles.json` moves them, as far as their "Follow the music" slider lets it.

## The file

```json
{
  "format": "geode-sound-nodes",
  "version": 1,
  "name": "Bass glow",
  "nodes": [
    {"id": "bass", "type": "band", "low": 30, "high": 160, "detect": "rms", "pos": [0, 0]},
    {"id": "slow", "type": "lag", "in": "bass", "rise": 0.1, "fall": 1.2, "pos": [200, 0]},
    {"id": "glow", "type": "out", "in": "slow", "target": "bloom", "amount": 0.35, "pos": [400, 0]}
  ]
}
```

- `id`: 1 to 32 letters, digits, `_` or `-`. Each id is used once. Keep it the same when the graph is edited.
- `in`: the id of the node it reads, or a list of ids. Nodes may be in any order in the file.
- `pos`: optional, where an editor drew the node. Nothing else reads it, and it is kept when the file is written back.
- A setting that is left out takes its default. A misspelt one is an error.

A bad file is refused with a message that names the node, such as `node "slow": rise is -1, outside 0 to 60 s`. Loops, missing nodes, unknown names and numbers out of range are all caught when the file is loaded.

## The nodes

Times are in seconds. The default is in brackets. For a choice, the first word is the default unless another is given.

| Type | Inputs | What it does | Settings |
|---|---|---|---|
| `source` | 0 | One value the sound engine hears | `source`: a field name in `core/sound/SoundFrame.h`, such as `kick`, `bassAtt`, `pitchHeight`, `drive`. `index` (0) for `eq`, `spectrum` and the `chroma` lists |
| `band` | 0 | How loud a range of the spectrum is, 0 to 1. Every octave counts the same | `low` (20), `high` (20000) in Hz. `detect`: `peak`, `rms` |
| `constant` | 0 | A fixed number | `value` (0) |
| `math` | 1 to 8 | Combines its inputs in order, then adds, multiplies and adds | `op`: `add`, `subtract`, `multiply`, `divide`, `min`, `max`, `average`. `preAdd` (0), `multiply` (1), `postAdd` (0). Dividing by 0 gives 0 |
| `remap` | 1 | Moves one range onto another | `fromLow` (0), `fromHigh` (1), `toLow` (0), `toHigh` (1), `clamp` (false) |
| `function` | 1 | One function | `function`: `abs`, `pow`, `sqrt`, `log`, `sin`. `exponent` (2), `base` (10). `sin` takes turns: 1 is a full circle. `pow` keeps the sign |
| `curve` | 1 | Reads a drawn curve | `points`: 2 to 16 `[x, y]` pairs, x rising. `shape`: `linear`, `smooth`, `hold`. Past the ends it keeps the end value |
| `lag` | 1 | Follows its input late | `rise` (0.1), `fall` (0.1): the time to cover 90% of a change. `overshootRise`, `overshootFall` (0): how far past it swings, 0.25 is a quarter of the change. `maxRise`, `maxFall` (0 = no limit): the most it moves in a second |
| `envelope` | 1 | The size of a signal around now | `detect`: `peak`, `power`. `method`: `window` (the most, or the power, over the width), `decay` (jumps up, falls 90% in the width). `width` (0.1, up to 1) |
| `trigger` | 1 | Plays delay, attack, peak, decay, sustain, release when its input passes a threshold | See below |
| `slope` | 1 | Change per second | |
| `filter` | 1 | Smooths, from the past only | `shape`: `gaussian`, `box`. `width` (0.2, up to 1), `effect` (1) |
| `limit` | 1 | Keeps a value in a range, then snaps it to steps | `mode`: `off`, `clamp` (default), `loop`, `zigzag`. `min` (0), `max` (1). `step` (0 = off), `offset` (0), `rounding`: `floor`, `round` (default), `ceil` |
| `hold` | 2 | Keeps the first input's value each time the second one triggers | `threshold` (0), `releaseThreshold` (same as threshold) |
| `spring` | 1 | Follows like a weight on a spring | `frequency` (2 Hz), `damping` (0.3; 1 does not swing) |
| `noise` | 0 | Random movement, -1 to 1, the same every time for the same play | `shape`: `smooth`, `step`. `period` (1), `seed` (0), `amplitude` (1) |
| `out` | 1 | Moves a control | `target`, `amount` (1, from -2 to 2), `mode`: `add`, `multiply` |

### Trigger

It fires when the input rises above `threshold` (0). It can fire again once the input is back at or below `releaseThreshold` (same as threshold). A hit such as `kick` is above 0 for one step only, so a threshold of 0 fits it.

- `on`: `rising`, `falling`. A falling trigger fires on the way down, and its release threshold is the higher one.
- `retriggerDelay` (0): how long after firing before it can fire again.
- `minLength` (0): the least time it counts as held.
- `delay` (0), `attack` (0), `peak` (1), `peakLength` (0), `decay` (0.2), `sustain` (0), `release` (0.2). `sustain` may not be above `peak`.
- `complete` (true): play the whole envelope even when the input drops at once. With false, it goes to the release as soon as the input drops.

A second hit starts from where the first one stands, so the picture never jumps down first.

### Out

`target` is a scene control by its field name in `core/viz/params/ParamTable.inc`: any that has a `GEODE_PARAM_MOD` row.

- `add`: control + amount × value × the control's step.
- `multiply`: control × value when amount is 1. Half the amount goes half the way. A hue can only be added to.

Every out is also scaled by Reaction strength and by how loud the music is, as the built-in reactions are. A hue is not, because a full turn has to stay a full turn: only Reaction strength 0 stops it. The result is kept inside the control's range. Then the flash and motion limits run, after the graph, so no graph can pass them. An out on a control that changes light also eases in and out (0.08 s up, 0.35 s down at least).

## Time

A graph moves one step for each step of the sound analysis, 512 samples or about 11 ms, not for each drawn frame. The drawn frame shows the value between the last two steps. So 30, 60 and 120 frames a second show exactly the same value at the same sample, on screen and in a video.

What to know:

- The picture is one step (about 11 ms) behind the graph. A video has no later step to look at, so the screen does not use one either.
- A graph starts from rest on a new play, a seek, a new sound source and at the first frame of a video. A video that starts in the middle of a song therefore differs from live playing at first, until the longest lag, spring or envelope has settled. Noise differs for as long as it plays.
- Analysis steps fall on different samples in two different runs, by up to one step.
- While live playback is paused the graph keeps hearing silence. A video has no pauses.
- The Bass, Mid and Treble gains change the named sources (`bass`, `low`, `fluxLow` and so on), as they do for reactions. They do not change `band`, `eq` or `spectrum`.

## Limits

64 nodes, 8 inputs a node, 16 outs, 16 points a curve, 16 envelopes and filters together, 64 KB of text. Loading allocates memory (about 29 KB for the running graph). Running does not, and takes no lock. With no graph loaded nothing runs.

## In code

```cpp
nodes::Loaded loaded = nodes::loadForParams(text);           // off the render thread
if (loaded.program) renderer.setSoundGraph(loaded.program);  // null takes it away
else show(loaded.error.text());
```

`parse()` and `write()` in `NodeGraph.hpp` are for an editor, and `nodeTypes()` in `NodeTypes.hpp` lists every node and setting with its range. Tests: `bash tools/host-tests.sh --only sound_nodes_test`.

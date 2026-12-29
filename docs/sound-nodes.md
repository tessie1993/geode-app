# Sound nodes

A sound graph is a small file that says how the music moves the picture. Nodes are chained: pick a sound, shape it, send it to a control.

```
kick -> trigger -> multiply -> out (zoom)
```

It works the way Houdini's channel nodes do. The engine is in `core/viz/nodes`. Four examples are in `app/src/main/assets/sound_nodes`. What the music moves in a style by itself is such a graph too (`sound_nodes/styles`, see [A style's own links](#a-styles-own-links)), and so is what moves the flying particles (Customize › Effects, `core/viz/flying`): `flying_particles.json`, as far as their "Follow the music" slider lets it. There is no editor yet.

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
| `source` | 0 | One value the sound engine hears | `source`: a field name in `core/sound/SoundFrame.h`, such as `kick`, `bassAtt`, `pitchHeight`, `drive`. Also `drums` and `notes`, see below. `index` (0) for `eq`, `spectrum`, `chroma`, `chromaFast` and `chromaSlow`, or `all` (false) for the whole list as a set |
| `band` | 0 | How loud a range of the spectrum is, 0 to 1, or where it sits between left and right | `low` (20), `high` (20000) in Hz. `detect`: `peak`, `rms`, `pan`. `level`: `relative`, `absolute`. `part`: `all`, `drums`, `notes`. See below |
| `bands` | 0 | A set of bands side by side, evenly spaced in pitch, the lowest first | `count` (16, up to 64), and the settings of `band`: `low` and `high` are the ends of them all |
| `channel` | 0 | What the music network hears: notes, slides, arps, runs, density. One value or a set | `channel`: a name from `core/sound/network/MusicChannels.inc`, with a place or a stretch of it: `run[height]`, `noteLevel[3]`, `noteLevel[0..5]`, `densityBands`. See below |
| `constant` | 0 | A fixed number | `value` (0) |
| `math` | 1 to 8 | Combines its inputs in order, then adds, multiplies and adds | `op`: `add`, `subtract`, `multiply`, `divide`, `min`, `max`, `average`. `preAdd` (0), `multiply` (1), `postAdd` (0). Dividing by 0 gives 0 |
| `remap` | 1 | Moves one range onto another | `fromLow` (0), `fromHigh` (1), `toLow` (0), `toHigh` (1), `clamp` (false) |
| `range` | 1 | Where its input stands between the least and the most it has been lately, 0 to 1 | `memory` (10): the seconds in which it forgets 90% of an old extreme. `least` (0.1): a range smaller than this counts as this, so near silence stays near 0. `from`: `lowest`, `zero` |
| `function` | 1 | One function | `function`: `abs`, `pow`, `sqrt`, `log`, `sin`. `exponent` (2), `base` (10). `sin` takes turns: 1 is a full circle. `pow` keeps the sign |
| `curve` | 1 | Reads a drawn curve | `points`: 2 to 16 `[x, y]` pairs, x rising. `shape`: `linear`, `smooth`, `hold`. Past the ends it keeps the end value |
| `lag` | 1 | Follows its input late | `rise` (0.1), `fall` (0.1): the time to cover 90% of a change. `overshootRise`, `overshootFall` (0): how far past it swings, 0.25 is a quarter of the change. `maxRise`, `maxFall` (0 = no limit): the most it moves in a second |
| `envelope` | 1 | The size of a signal around now | `detect`: `peak`, `power`. `method`: `window` (the most, or the power, over the width), `decay` (jumps up, falls 90% in the width). `width` (0.1, up to 1) |
| `trigger` | 1 | Plays delay, attack, peak, decay, sustain, release when its input passes a threshold | See below |
| `slope` | 1 | Change per second | |
| `filter` | 1 | Smooths, from the past only | `shape`: `gaussian`, `box`. `width` (0.2, up to 1), `effect` (1) |
| `limit` | 1 | Keeps a value in a range, then snaps it to steps | `mode`: `off`, `clamp` (default), `loop`, `zigzag`. `min` (0), `max` (1). `step` (0 = off), `offset` (0), `rounding`: `floor`, `round` (default), `ceil` |
| `hold` | 2 | Keeps the first input's value each time the second one triggers | `threshold` (0), `releaseThreshold` (same as threshold) |
| `spring` | 1 | Follows like a weight on a spring, or is pushed by its input | `frequency` (2 Hz), `damping` (0.3; 1 does not swing). `mode`: `follow`, `push`. See below |
| `noise` | 0 | Random movement, -1 to 1, the same every time for the same play | `shape`: `smooth`, `step`. `period` (1), `seed` (0), `amplitude` (1), `count` (1, up to 64): how many channels, each with its own pattern |
| `area` | 1 or 2 | Adds its input up over time, so loudness becomes speed | `speed` (1): how much an input of 1 adds in a second. `wrap` (0 = off): goes round from 0 up to this |
| `count` | 1 or 2 | Counts triggers | `threshold` (0), `releaseThreshold` (same as threshold), `step` (1), `wrap` (0 = off): 3 counts 0, 1, 2, 0 |
| `delay` | 1 | Its input as it was a set time ago, 0 before there was any | `time` (0.25, up to 2) |
| `echo` | 1 | Its input with repeats that fade | `time` (0.25, from 0.02 to 2), `feedback` (0.5, up to 0.9): how much of each repeat the next one keeps |
| `wave` | 0 or 1 | A steady wave | `shape`: `sine`, `triangle`, `ramp`, `square`, `pulse`. `timing`: `seconds`, `beats`. `frequency` (1 Hz), `beats` (1), `phase` (0, in turns), `width` (0.5). See below |
| `switch` | 3 to 8 | One of its inputs. The first input is the index, the rest are the values | An index of 0 to just under 1 is the first value, 1 the second. Past the ends it takes the end one |
| `blend` | 3 to 8 | Mixes neighbouring values by the index, laid out as for `switch` | 0.5 is half the first value and half the second |
| `logic` | 1 to 8 | On or off: 1 or 0 | `op`: `and`, `or`, `xor` (an odd number are on), `not` (1 input), `greater`, `less` (2 inputs: is the first above, or below, the second). An input is on above `threshold` (0.5) and off again at `releaseThreshold` (same as threshold). `greater` and `less` use neither. For a hit such as `kick`, set `threshold` to 0 |
| `spread` | 1 | One channel to a set, each channel later than the one before, for ripples | `count` (8, up to 64), `delay` (0.05): how much later. The last may be 2 s late at most |
| `merge` | 1 to 8 | Puts its inputs end to end as one set | |
| `select` | 1 | Some channels of a set | `first` (0): the place of the first one, counted from 0. `count` (1) |
| `combine` | 1 | A set to one channel | `op`: `max`, `min`, `average`, `sum`, `length` (the square root of the squares added up) |
| `knob` | 0 | A value a person turns | `label`, `min` (0), `max` (1), `default` (the same as min). See below |
| `out` | 1 | Moves a control | `target`, `amount` (1, from -2 to 2), `mode`: `add`, `multiply`. `level`: `sound`, `steady`. See below |

### Sets of channels

A wire carries one value or a set of them, up to 64. Each value is a channel. `bands`, `spread`, `merge`, a `noise` with a `count` and a `source` with `all` give a set. How many channels a wire has is fixed when the file is loaded.

- A node that reads a set works on each channel by itself and gives a set of the same size. A `lag`, `trigger` or `count` on 16 bands is 16 of them, each with its own memory.
- A node with more inputs pairs them up by place: channel 3 with channel 3. One channel goes to all of them.
- Any other mix is an error that names both sizes: `node "sum": sizes must match, or be 1: "eq" gives 16 channels and "chroma" gives 12 channels`.
- `spread` takes one channel, and so does an `out` on a control. Put a `combine` or a `select` before them. An `out` on a property of a style takes a set of up to as many as the property has.
- All channels share a node's settings. To treat them differently, `merge` a few `constant` nodes into a set and use it in a `math`.

A worked example: a glow that grows with how much of the music hits at once.

```json
{
  "format": "geode-sound-nodes",
  "version": 1,
  "name": "Busy glow",
  "nodes": [
    {"id": "bands", "type": "bands", "low": 60, "high": 10000, "count": 12},
    {"id": "hits", "type": "trigger", "in": "bands", "threshold": 0.6, "releaseThreshold": 0.4, "decay": 0.5},
    {"id": "share", "type": "combine", "in": "hits", "op": "average"},
    {"id": "glow", "type": "out", "in": "share", "target": "bloom", "amount": 0.4}
  ]
}
```

1. `bands` gives 12 channels, from 60 Hz to 10 kHz.
2. `hits` is 12 triggers. Each fires when its own band gets loud and fades over half a second. A hi-hat does not start the bass's again.
3. `share` is their average. One band's hit gives a twelfth, all of them at once give 1.
4. `glow` takes that one channel to the bloom.

### Band

Two bass notes read apart: a band around 45 Hz stays low while only 75 Hz plays.

- `level` at `relative`: against the loudest part of the spectrum in the last seconds, so a quiet song still moves the picture. A loud sound elsewhere makes the band smaller. `peak` takes the loudest point, `rms` the average with every octave counted the same.
- `level` at `absolute`: the band's own loudness, whatever the rest of the music does. 0 is 60 dB under full scale or less, 1 is a full-scale tone. `peak` takes the loudest point, `rms` adds up all the sound in the range. A microphone's automatic gain still moves it.
- `part`: only the drums, or only the held notes, in the range.
- `detect` at `pan`: -1 is all left, 1 is all right. 0 is the middle, a mono sound or silence. `level` does nothing here. It can jump from step to step, so put a `lag` after it.

A band under about 400 Hz rises some 10 ms later than a higher one.

### Channel

`channel` reads the music network (`core/sound/network/music-network.json`), a second analysis that hears music and not hits. It runs only while a graph uses it. What it publishes, with the places of each:

| Channel | Places | What it is |
|---|---|---|
| `notePitch`, `noteLevel`, `noteStart`, `noteAge`, `noteHeld` | 12 each | The notes that sound, each in a slot of its own: MIDI pitch with a fraction, loudness, 1 on the step it starts, seconds since then, whether it is held |
| `noteSet` | `count`, `lowest`, `highest`, `strongest` | How many sound, the lowest and the highest pitch, and how hard the strongest note that starts on this step is struck |
| `keysLow`, `keysHigh` | 36, 37 | How likely each of 73 keys sounds, the lowest first |
| `slide` | `amount`, `begin`, `end`, `direction`, `travel`, `velocity`, `target` | One note that glides to another |
| `noteSlide` | 12 | How fast each slot's note slides, in semitones a second |
| `arpActive`, `arpStep`, `arpPlace`, `arpHeight`, `arpDirection`, `arpRate`, `arpSize`, `arpSpan` | 1 each | A chord played as a repeating row of notes |
| `run` | `active`, `step`, `height`, `move`, `direction`, `travel`, `distance`, `pace`, `length` | Quick notes up or down a scale. `distance` only goes on, one for each note, so it can be a way travelled |
| `runTrail` | 8 | The last eight heights of the run |
| `density` | `now`, `slow`, `low`, `middle`, `high`, `change` | How full the spectrum is |
| `densityBands` | 24 | The same, band by band |

`docs/analysis-network.md` says how each is heard. How far to trust each, from 12 songs with known sounds hidden in them: density and which notes sound are solid, so are runs, though in a full mix a run is often the bass's. An arp is right two times in three and comes about a second late. A slide is right half the time. The start of a single note is the weakest: good for many small things, not for one big one.

Most of these do not run from 0 to 1, and a loud song keeps a fixed range at its top. Put a `range` after them: it follows the song.

### Drums and notes

`drums` and `notes` are how loud the drums and the held notes are, 0 to 1, against the loudest of the last seconds. A sound that is short and wide counts as drums, one that stays on its pitch counts as notes. Only sound that has already played is used.

It is a guess from the shape of the sound, not the real drum track:

- The start of a new note counts as drums for a moment. Held music with no drums reads about 0.15 to 0.2 on `drums`, not 0.
- A kick and a short bass note look much alike. The split works best from about 120 Hz to 7 kHz.
- Use `drums` for a level that swells with the drumming. For single hits, `kick`, `snare`, `hat` and `transient` are as good or better.

### Trigger

It fires when the input rises above `threshold` (0). It can fire again once the input is back at or below `releaseThreshold` (same as threshold). A hit such as `kick` is above 0 for one step only, so a threshold of 0 fits it.

- `on`: `rising`, `falling`. A falling trigger fires on the way down, and its release threshold is the higher one.
- `retriggerDelay` (0): how long after firing before it can fire again.
- `minLength` (0): the least time it counts as held.
- `delay` (0), `attack` (0), `peak` (1), `peakLength` (0), `decay` (0.2), `sustain` (0), `release` (0.2). `sustain` may not be above `peak`.
- `complete` (true): play the whole envelope even when the input drops at once. With false, it goes to the release as soon as the input drops.

A second hit starts from where the first one stands, so the picture never jumps down first.

### Reset

The last input of `area`, `count` and `wave` is a reset, and may be left out. While it is above 0, `area` and `count` give 0 and `wave` stands at its start. A hit that comes on the same step as a reset is not counted.

Use `wrap` for anything that runs for a whole song. Without it the value stops at 1,000,000, and a large one moves in coarse steps. When a wrapped value goes round, a hue moves on without a seam and so does the `sin` function. Any other control would run back to the start in one step.

### Delay and echo

Both work in whole analysis steps, so a hit comes back as one hit, up to half a step (about 6 ms) off its time. An input that stays at 1 makes an echo grow to 1 / (1 - `feedback`), at most 10.

### Wave

`sine`, `triangle` and `square` go from -1 to 1. `ramp` goes from 0 to 1. `pulse` is 1 for one step as each cycle starts, and 0 otherwise. `width` is the part of a cycle that `square` is up.

With `timing` at `seconds`, `frequency` sets the speed. With `beats`, one cycle lasts `beats` beats (0.25 to 256) of the song's own beat clock, `beatPhase`:

- A wave of 1 beat starts on each beat. A longer one starts at the beat it began on. To start it on the bar, connect a `source` of `downbeat` to its reset.
- While no beat is found, the engine counts each hit as one beat. The wave then moves on with each hit, and stands still when there are none. No tempo is made up.
- When the clock corrects itself, the wave waits for it or hurries after it, at up to 10 beats a second. It never runs backward.

### A pushed spring

With `mode` at `push` the input kicks the spring instead of being its target. Only a rise away from 0 pushes. A hit of 1 swings it out to 1, whatever the damping, and then it settles at 0. Holding the input or letting it go does nothing.

### Knob

A knob is known by the node's `id`, so keep that the same when the graph is edited. `label` is what a person reads, one line of up to 80 bytes. Without one it is the id. A turn eases in over about 0.1 s. A knob stays where it is over a seek and a new play. A new graph starts at its defaults.

There are two ways to use one:

- How much a sound moves something: multiply the two, and send them to an ordinary `out`.
- A plain slider for a control: send the knob to an `out` with `level` at `steady`. An ordinary `out` is scaled by how loud the music is, also when a knob is all that feeds it.

### Out

`target` is a scene control by its field name in `core/viz/params/ParamTable.inc`: any that has a `GEODE_PARAM_MOD` row.

- `add`: control + amount × value × the control's step.
- `multiply`: control × value when amount is 1. Half the amount goes half the way. A hue can only be added to.

Every out, unless it is steady (below), is also scaled by Reaction strength and by how loud the music is, as the built-in reactions are. A hue is not, because a full turn has to stay a full turn: only Reaction strength 0 stops it. The result is kept inside the control's range. Then the flash and motion limits run, after the graph, so no graph can pass them. An out on a control that changes light also eases in and out (0.08 s up, 0.35 s down at least).

### Steady

With `level` at `steady`, an out is a setting and not a reaction:

- It has its full reach in silence, in quiet and in loud music, and before the first sound. Reaction strength does not scale it.
- It moves on every drawn frame, at the knob's own easing, the same at 30, 60 and 120 frames a second. A seek or a new play does not disturb it.
- It goes into the look before the auto-director and the reactions. So a knob on `reactAmount` sets Reaction strength for that same frame.
- The flash and motion limits still run last. The slow easing that other outs on light have does not apply: the knob's own is all there is.

Nothing that hears or keeps time may feed it, however far back: no sound, no movement. It takes `knob`, `constant`, `math`, `remap`, `function`, `curve`, `limit`, `switch`, `blend`, `merge`, `select`, `combine`, and `logic` with one threshold. Anything else is an error that names the node, such as `node "size": a steady out takes only knobs, constants and maths that remembers nothing, and "kick" (source) feeds it`.

One graph may have both kinds of out, and one knob may feed both.

```json
{"id": "size", "type": "knob", "label": "Size", "min": -0.5, "max": 0.5, "default": 0},
{"id": "zoom", "type": "out", "in": "size", "target": "zoom", "level": "steady"}
```

## A style's own links

What the music moves in one style is a graph of its own: `app/src/main/assets/sound_nodes/styles/<style id>.json`. The renderer reads it with the style, whatever kind of style it is. A style without the file has none. To change which sound moves what, how far or how fast, edit that file and nothing else.

Its outs can go to two kinds of target:

- Any control an ordinary `out` can move, such as `zoom` or `warp`.
- The style's **properties**: named values that the style itself can have moved.

A fragment style declares its properties in its source, one uniform a line, with the least, the most and where it rests:

```glsl
uniform float uRise;      //#property -1 1 0
uniform float uGlowing;   //#property 0 1 0 light
uniform float uHue;       //#property 0 1 0 turns
uniform float uBars[16];  //#property 0 1 0
```

The name in the graph is the uniform's without its `u`: `rise`, `glowing`, `hue`, `bars`. An array takes a set, or one value for all of its places. `light` says that it changes how light the picture is, and `turns` that 1 is 0 again. Say `light` whenever it is true: it holds the property to the flash floors. A `light` array takes one value only.

A style drawn in C++ lists its properties in a table beside its scene, which `core/viz/styles/catalogue/StyleProperties.cpp` names. The scene reads them from what `Scene::setLinks()` gives it.

```json
{"id": "tune", "type": "channel", "channel": "noteSet[highest]"},
{"id": "high", "type": "range", "in": "tune", "memory": 12, "least": 12},
{"id": "slow", "type": "lag", "in": "high", "rise": 0.4, "fall": 0.8},
{"id": "up", "type": "out", "in": "slow", "target": "rise", "amount": 1}
```

What to know:

- A property is where it rests + amount × value, added up over its outs and kept in its range. Reaction strength and how loud the music is scale it, as every out. One that `turns` is not scaled.
- The links come in over their first 0.8 seconds, and the style asked for hears the song while it still builds.
- They take the place of the reactions a style is dealt by its id (`core/viz/modulation/ReactionDna.hpp`), most of which kick on the drums. Links that move only particles leave those reactions playing. A person's own reactions and song events (Customize › Music) still play, ahead of the links. A loaded sound graph comes after them. The flash and motion limits run after all of them, but see only the controls. What a property does to the picture is up to the shader.
- A steady `out` can move a property, and not a control: where a control stands without sound is the look's.
- A shader that declares properties has to have a file. A file has to move every property of its style. `bash tools/host-tests.sh --only style_links_test` checks this, and that every file loads.

## Particles

A style can have particles in its own scene, of any kind of style: a fragment style, a simulation, a scene drawn in C++. The same links file names them, beside the graph that moves them:

```json
"particles": [
  {"name": "embers", "effect": "motes", "light": 1.6, "rate": [0, 80], "lift": [-0.5, 0.7, 0.06], "end": [0, 2.5]}
],
"nodes": [
  {"id": "full", "type": "channel", "channel": "density[now]"},
  {"id": "place", "type": "range", "in": "full", "memory": 16},
  {"id": "eased", "type": "lag", "in": "place", "rise": 0.25, "fall": 0.8},
  {"id": "come", "type": "out", "in": "eased", "target": "embers.rate", "amount": 1}
]
```

Each entry is a stream: one kind of particle, up to 4 to a style. `effect` is a file in `app/src/main/assets/effects`: `streaks`, `splinters`, `motes`, `bubbles` or `grains`. Everything else is a job. A job is

- a number: it stays there, or
- `[at 0, at 1]`, with where it rests as a third number if that is not the first. Then it is a property of the style, `embers.rate`, and an out moves it: a value of 1 at `amount` 1 goes the whole way. The first number may be the larger one: `"life": [2, 0.5]` lets them live shorter the more there is. For a value that runs from -1 to 1, rest in the middle and give the out an `amount` of 0.5.

| Job | From, to (left out) | What it does |
|---|---|---|
| `rate` | 0, 240 (must be given) | How many puffs come a second. A puff is 1 to 3 sparks |
| `across`, `up` | -1, 1 (0) | Around which spot of the picture they come: left to right, bottom to top |
| `spread` | 0.05, 4 (4) | How far around it. 4 is everywhere |
| `near` | -1, 1 (0) | The far things first, or the near ones |
| `side`, `lean` | -1, 1 (0) | Which way they set out: 0 is off the surface, the ends are left or right, down or up |
| `speed`, `life`, `size` | 0.1 or 0.2, 4 (1) | Times the effect's own, from birth on. None changes the others |
| `white` | 0, 1 (0.25) | Their colour, from the picture's own where they come off to white |
| `light` | 0, 2 (1) | How bright those in the air are. Held to the flash floors |
| `flow` | 0, 3 (1) | How fast time runs for those in the air |
| `lift`, `wind` | -1, 1 (0) | What carries those in the air, in units a second: up or down, right or left. One unit is how far away the scene is |
| `end` | 0, 8 (0) | How many of those in the air end early, as a share a second. They fade in 0.3 s |

What to know:

- Everything runs on: the links are read anew each frame, so a sound that changes also changes the particles that fly. No beat or note throws a burst. Send a level that rises and falls to `rate`, and only for many small things a note's start.
- A style whose shader writes `gl_FragDepth` with `lib_depth` has them fly behind its shapes. Any other needs nothing in its source: its picture is taken for a relief, they leave the edges of what is bright, and nothing hides them.
- `noteSet[lowest]` and `noteSet[highest]` are 0 while no note sounds, so a range or a slope of them swings at every rest. Hold the last real note first, as `top_note`, `top_note_now` and `top_last` do in `foam_ember.json`.
- They come off bright places first. Not off black.
- There are at most 1200 sparks in the air. Over 70 % of that, fewer come than are asked for. As a rule, sparks in the air = `rate` x `life` x 1.8 for `streaks`, 2.3 for `splinters`, 3 for `grains`, 2.5 for `motes`, 2.8 for `bubbles`.
- They move on the style's own clock, so Speed is theirs too, and a stopped picture holds them.
- Settings, Performance's extra effects turns them all off. No style can turn them on.
- A new effect: add it to `tools/effects/make_particles.py`, run `tools/effects/export.sh`, and name it in `sparks_test`. The way a sprite turns says how it is drawn (`Shape` in `core/viz/sparks/SparkBursts.hpp`).

`bash tools/host-tests.sh --only style_links_test` checks that every file loads, that its effects exist and that every range is moved. Then look at it on real music.

## Time

A graph, its steady outs apart, moves one step for each step of the sound analysis, 512 samples or about 11 ms, not for each drawn frame. The drawn frame shows the value between the last two steps. So 30, 60 and 120 frames a second show exactly the same value at the same sample, on screen and in a video.

What to know:

- The picture is one step (about 11 ms) behind the graph. A video has no later step to look at, so the screen does not use one either.
- A graph starts from rest on a new play, a seek, a new sound source and at the first frame of a video. A video that starts in the middle of a song therefore differs from live playing at first, until the longest lag, spring or envelope has settled. Noise differs for as long as it plays.
- Analysis steps fall on different samples in two different runs, by up to one step.
- While live playback is paused the graph keeps hearing silence. A video has no pauses.
- `band`, `bands`, `channel`, `drums` and `notes` need extra sound analysis, which runs only while a graph uses them. Such a graph, set while a song plays, starts when the first step analysed for it is heard, up to about a second later. Until then the controls stand still, but for the steady ones.
- The drums/notes split takes a few seconds to settle after a seek and at the start of a video.
- The Bass, Mid and Treble gains change the named sources (`bass`, `low`, `fluxLow` and so on), as they do for reactions. They do not change `band`, `bands`, `channel`, `drums`, `notes`, `eq` or `spectrum`.

## Limits

64 nodes, 8 inputs a node, 24 outs, 16 points a curve, 16 envelopes and filters together, 8 delays and echoes together, 8 knobs, 64 KB of text.

Channels count too:

- 64 channels on a wire.
- 1024 channels in a graph, those of every node added up.
- 192 KB of remembered sound in a graph, for `envelope`, `filter`, `delay`, `echo` and `spread`. More channels and longer times take more: 64 channels delayed by 2 seconds take half of it.

Loading allocates memory: about 1 KB for a small graph, up to about 260 KB for the largest. Running does not, and takes no lock. With no graph loaded nothing runs. A graph with a `band`, `bands`, `channel`, `drums` or `notes` also keeps about 450 KB of extra analysis while it is loaded.

A set costs less than a node for each channel: 16 bands with a `lag` and a `spring` each take about two thirds of the time, and 5 nodes instead of 52.

## In code

```cpp
nodes::Loaded loaded = nodes::loadForParams(text);           // off the render thread
if (loaded.program) renderer.setSoundGraph(loaded.program);  // null takes it away
else show(loaded.error.text());
```

Knobs, from any thread:

```cpp
for (const auto& knob : loaded.program->knobs) list(knob.id, knob.label, knob.min, knob.max, knob.fallback);
renderer.setSoundKnob("speed", 0.7f);             // a finger, later a MIDI knob
exporter.setSoundGraph(renderer.soundGraph());    // the same graph, its knobs where the screen has them
```

An app that keeps the text and the knobs itself fills a `nodes::Setup` with the program, calls `turn(id, value)` for each knob it kept, and hands it to `setSoundGraph()`. Set an export's before its first frame.

`parse()`, `check()` and `write()` in `NodeGraph.hpp` are for an editor. `compile()` refuses a document that no file could hold, with the same messages. `write()` gives an empty string for one. `nodeTypes()` in `NodeTypes.hpp` lists every node and setting with its range. Tests: `bash tools/host-tests.sh --only sound_nodes_test`, and `sound_detail_test` for `band`, `drums` and `notes`.

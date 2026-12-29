# Flash check

Looks for strong flashing in finished pictures over time, with [EA IRIS](https://github.com/electronicarts/IRIS)
(BSD-3-Clause). A developer tool: nothing here is in the app, and IRIS and OpenCV are not in this repository.

**IRIS certifies nothing, and neither does this.** Its makers say it does not guarantee, certify or validate that a video
meets any rule. A pass means "IRIS found nothing in this clip", not "safe for people with photosensitive epilepsy". The
app's warning and the store text stay as they are whatever a run says.

## Use

```bash
sudo apt-get install --no-install-recommends cmake ninja-build g++ pkg-config git ffmpeg \
  libopencv-dev libavformat-dev libavcodec-dev nlohmann-json3-dev libspdlog-dev   # Ubuntu 24.04

python3 tools/flash_check/flash_check.py recording.mp4          # any video: a screen recording, an export
python3 tools/flash_check/flash_check.py --styles plasma,kifs   # draws a clip of each style first
python3 tools/flash_check/flash_check.py --self-test            # made-up clips with known answers
```

The first run builds IRIS at one commit in `~/.cache/geode-flash-check` (`build_iris.sh`, about half a minute). Drawing
styles also needs Node 22 and a Chromium (`MUSICVIZ_CHROMIUM`). Clips, IRIS's per-frame numbers and `report.txt` go to
`tools/flash_check/out`, or `--out`. Exit code: 0 no fail, 1 a fail, 2 a video could not be checked or the tool broke.

On GitHub: Actions › Flash check › Run workflow. It never runs by itself.

## What the words mean

IRIS counts a flash when the average brightness of the whole picture rises and falls by a tenth of white or more (or the
same for strong red), with at least a quarter of the picture changing.

| Result | Luminance or red flashes | Patterns |
|---|---|---|
| fail | more than 3 in a second, or 2 to 3 a second for more than 4 seconds | strong, regular stripes |
| warning | 2 to 3 in a second | |

The times are when IRIS's count of the last second was too high, so the flashing starts up to a second earlier.

## What it misses

- **Parts that flash against each other.** IRIS averages the whole picture. A clip whose left half is white while the
  right is black, swapping five times a second, passes. So does the top 30% of the picture flashing between black and a
  mid grey five times a second.
- **Many patterns.** Ten still stripes fail at 270 x 480 and pass at 216 x 384; 24 stripes pass at both. "None found"
  says little.
- **What the clips leave out.** `--styles` draws the style alone with every setting at its default. The app's composite,
  modulation, layers, transitions, feedback and touch are not in it. The sound is the real sound engine's reading of its
  own test song (`sound_rate_test --write`), but the spectrum texture is a stand-in. Only styles of the SHADER kind draw
  here; for the rest, and for what a user really sees, check a screen recording or an export.
- **Other music.** A clip is 7 s of one song: the end of a build, a drop with four kicks to the bar at 141 BPM, and the
  start of a silence. A warning there may be a fail on a longer or faster one.

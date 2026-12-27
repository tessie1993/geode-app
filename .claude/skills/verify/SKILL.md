---
name: verify
description: "Check a change to BeatRealms 3D by running the part of the app it touches and trying to break it: shader styles, sound engine, native code, the Kotlin and C++ bridge, screens. Use before every commit that changes what the app does, not for docs or tests alone."
user-invocable: true
---

Run the row your change touches, look at the result yourself, fix, and run it again until it holds.

| You changed | Run | Then try to break it |
|---|---|---|
| A shader style | `bash .claude/skills/verify/style.sh <style>` and open the picture: main above, yours below, over the test song | One sound at a time: `node tools/glslcheck/check.mjs --shader <style> --sound SND_KICK_ENV=1 --out /tmp/kick.png`, then the same with 0. Does the shape move, or only the light? |
| A shared `lib_*.glsl` | `python3 tools/check_shaders.py <glslc>` for all, `style.sh` for three styles that include it | The styles you did not mean to change |
| A simulation (fluid, silk, acid, life, cymatics, mycelium, curl flow) | Its shaders: `python3 tools/check_shaders.py <glslc> <file>...`, and for fluid `node tools/glslcheck/check.mjs --fluid-display`. Its C++: the row below | Nothing here draws these 61 styles in motion. Say so, and ask for a look on a phone |
| The sound engine | `bash tools/host-tests.sh --only sound_golden_test`, and `--only sound_bench` on main and on yours | Silence, one long note, a song with no drums |
| Any C++ | `bash .claude/skills/verify/native.sh`: Android's compiler over what you changed, the renderer included. Then its test: `bash tools/host-tests.sh --only <test>`, names in `core/tests/host-tests.txt`, `_tsan` ones for threads | Empty, huge, twice in a row, stopped halfway |
| A Kotlin `external fun` or its C++ side | `bash tools/jni-parity-gate.sh` | It compares names only: read both sides for types, order and list positions |
| Kotlin or a screen | `bash tools/ktlint-changed.sh`, push, and read Build and lint on the pull request | Rotate, back, no songs, a refused permission, large text. The Device check workflow walks the screens on an emulator |
| Speed | The number before and after, same command, same machine | The slowest style, not the one you tuned |

- `<glslc>` is `$(find $ANDROID_HOME/ndk -name glslc)`.
- Gradle builds and full test runs belong to GitHub, not to this machine (`SPEC.md`, Commands).
- `host-tests.sh` leaves its programs in the repo root. Delete them before you commit.
- `layer-gate.sh` and `no-bpm-bias-gate.sh` already fail on main. Compare with main before you blame your change.
- The pictures come from a software GPU. They say nothing about speed or precision on a Mali or an Adreno.

Report what you ran and what it showed, with the picture. Name what you could not check. If something did not build or start, give the error.

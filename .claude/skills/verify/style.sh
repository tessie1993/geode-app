#!/usr/bin/env bash
# Plays the test song through shader styles, on this checkout and on origin/main, and puts the pictures side by side.
#
#   bash .claude/skills/verify/style.sh <style>...     e.g. kifs plasma; the ids: node tools/glslcheck/check.mjs --list
#
# Each style gets <style>.png: main on top, this checkout below; left to right the verse, the build, the drop, and
# the verse again after a second of silence. Exits 1 when a style does not compile, or is black or blown out.
# OUT sets the folder (default /tmp/geode-verify).
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"
[ $# -gt 0 ] || { sed -n '2,8p' "$0"; exit 2; }

OUT="${OUT:-/tmp/geode-verify}"
SIZE=360
mkdir -p "$OUT"
base="$OUT/main"
trap 'git worktree remove --force "$base" 2>/dev/null || true' EXIT

glslc="$(command -v glslc || find "${ANDROID_HOME:-/opt/android-sdk}/ndk" -type f -name glslc -print -quit)"
python3 tools/check_shaders.py "$glslc" "${@/%/_frag.glsl}"

git fetch -q origin main
git worktree remove --force "$base" 2>/dev/null || true
git worktree add -q --detach "$base" origin/main

# The song, as numbers per frame. Each side hears its own sound engine, so a change there shows too.
play() { # <checkout> <name> <style>...
    local root="$1" name="$2"
    shift 2
    (cd "$root" && g++ -std=c++20 -O1 -Icore core/tests/sound_rate_test.cpp core/sound/*.cpp \
        $(ls core/sound/network/*.cpp 2>/dev/null) core/output/FrameClock.cpp -o "$OUT/$name.song" && "$OUT/$name.song" --write "$OUT/$name.frames.tsv" >/dev/null)
    local args=() style
    for style in "$@"; do args+=(--shader "$style"); done
    GEODE_SOUND_FRAMES="$OUT/$name.frames.tsv" node "$root/tools/glslcheck/check.mjs" "${args[@]}" \
        --stills "$OUT/$name.tsv" --still-size "$SIZE" --out "$OUT/$name.stills" | sed "s/^/$name: /"
}

old=()
for style in "$@"; do
    [ -f "$base/app/src/main/assets/shaders/${style}_frag.glsl" ] && old+=("$style")
done
rm -rf "$OUT/before.stills" "$OUT/after.stills"
play "$PWD" after "$@" &
after=$!
[ ${#old[@]} -eq 0 ] || play "$base" before "${old[@]}"
wait "$after"

for style in "$@"; do
    in=() n=0
    for still in "$OUT"/{before,after}.stills/"${style}"_t{4.0,9.5,12.0,18.5}.png; do
        [ -f "$still" ] || continue
        in+=(-i "$still")
        n=$((n + 1))
    done
    [ "$n" -gt 0 ] || continue
    ffmpeg -v error -y "${in[@]}" -filter_complex "concat=n=$n,tile=4x$((n / 4))" -frames:v 1 "$OUT/$style.png"
    echo "picture: $OUT/$style.png"
done

g++ -std=c++20 -O1 -Icore core/tests/visual_gate.cpp -o "$OUT/gate"
"$OUT/gate" core/tests/visual_gate_baseline.txt "$OUT/after.tsv"

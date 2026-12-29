#!/usr/bin/env bash
# Fetches EA IRIS (BSD-3-Clause, https://github.com/electronicarts/IRIS) at one commit and builds its console app in a
# cache outside this repository. Prints the path of the app; the build's own output goes to build.log there, and its end
# to stderr if it fails. A second run finds the finished build and returns at once. Nothing of IRIS or OpenCV goes into the app or this repo.
#
#   tools/flash_check/build_iris.sh
#
# Ubuntu 24.04 packages it needs:
#   sudo apt-get install --no-install-recommends cmake ninja-build g++ pkg-config git \
#     libopencv-dev libavformat-dev libavcodec-dev nlohmann-json3-dev libspdlog-dev
#
# FLASH_CHECK_CACHE moves the cache (default ~/.cache/geode-flash-check), FLASH_CHECK_JOBS the build jobs (default 2).
set -euo pipefail

URL=https://github.com/electronicarts/IRIS.git
COMMIT=6b901dee2a3c9f1f22f2ac3848154e9dc8853f48

here=$(cd "$(dirname "$0")" && pwd)
cache=${FLASH_CHECK_CACHE:-${XDG_CACHE_HOME:-$HOME/.cache}/geode-flash-check}
src=$cache/iris-$COMMIT
build=$src/build-geode
app=$build/example/IrisApp

if [ -f "$build/finished" ] && [ -x "$app" ]; then
  echo "$app"
  exit 0
fi

mkdir -p "$cache"
log=$cache/build.log
exec 3>&2
trap 'status=$?; [ "$status" = 0 ] || { echo "IRIS did not build; the end of $log:"; tail -n 40 "$log"; } >&3' EXIT
echo "building IRIS in $cache" >&3
{
  if [ "$(git -C "$src" rev-parse --verify -q HEAD 2>/dev/null)" != "$COMMIT" ]; then
    rm -rf "$src"
    mkdir -p "$src"
    git -C "$src" init -q
    git -C "$src" remote add origin "$URL"
    # Upstream's test/ is 175 MB of videos: neither downloaded nor written.
    git -C "$src" sparse-checkout set --no-cone '/*' '!/test/'
    git -C "$src" fetch -q --depth 1 --filter=blob:none origin "$COMMIT"
    git -C "$src" checkout -q --detach FETCH_HEAD
  fi
  cmake -S "$src" -B "$build" -G Ninja -DCMAKE_BUILD_TYPE=Release \
    -DBUILD_EXAMPLE_APP=ON -DBUILD_TESTS=OFF -DEXPORT_IRIS=OFF -DEXPORT_UTILS=OFF \
    "-DCMAKE_MODULE_PATH=$here"
  cmake --build "$build" --parallel "${FLASH_CHECK_JOBS:-2}"
  touch "$build/finished"
} > "$log" 2>&1
echo "$app"

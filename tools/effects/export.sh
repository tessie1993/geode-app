#!/usr/bin/env bash
# Writes every particle effect of the app anew: make_particles.py, then Effekseer's own exporter, into app/src/main/assets/effects.
#   tools/effects/export.sh <folder of Effekseer 1.80.8 for Linux>
# The tool: https://github.com/effekseer/Effekseer/releases/download/1808/Effekseer1.80.8Linux.zip (needs xvfb-run here).
set -euo pipefail
tool=$(find "$(realpath "$1")" -type f -name Effekseer | head -1)
[ -n "$tool" ] || { echo "no Effekseer in $1" >&2; exit 1; }
cd "$(dirname "$0")"
python3 make_particles.py
# Source and result in one folder: the exporter writes the way from one to the other into the file.
work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
cp ./*.efkproj "$work"
for f in "$work"/*.efkproj; do
    (cd "$(dirname "$tool")" && xvfb-run -a "$tool" -cui -in "$f" -e "${f%proj}") > "$work/log" 2>&1 || { cat "$work/log"; exit 1; }
    [ -s "${f%proj}" ] || { cat "$work/log"; echo "nothing exported for $f" >&2; exit 1; }
done
cp "$work"/*.efk ../../app/src/main/assets/effects/
ls -l ../../app/src/main/assets/effects/

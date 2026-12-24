#!/usr/bin/env bash
# Writes the test-build download page: build.sh <releases.json> <output directory>
# releases.json is GitHub's release list. The newest sideload APK is downloaded beside the page,
# because Google's Save to Drive button only reads files from the page's own site; older builds
# link to their GitHub release.
set -euo pipefail
releases=$1 out=$2
here=$(cd "$(dirname "$0")" && pwd)

# version, day, size in bytes, digest, file name, URL: newest version first.
builds=$(jq -r '
  [.[] | select(.draft | not) | .published_at as $day | .assets[]
    | select(.name | test("^BeatRealms3D-[0-9.]+-sideload\\.apk$"))
    | {version: (.name | ltrimstr("BeatRealms3D-") | rtrimstr("-sideload.apk")), day: $day[0:10], size, digest, name, url: .browser_download_url}]
  | sort_by(.version | split(".") | map(tonumber)) | reverse | .[0:11][]
  | [.version, .day, .size, .digest, .name, .url] | @tsv' "$releases")
[ -n "$builds" ] || { echo "::error::No published sideload APK in $releases"; exit 1; }

mb() { awk -v b="$1" 'BEGIN { printf "%.1f", b / 1000000 }'; }

IFS=$'\t' read -r version day size digest file url <<< "$builds"
[[ "$digest" =~ ^sha256:[0-9a-f]{64}$ ]] || { echo "::error::$file has no SHA-256 digest"; exit 1; }
mkdir -p "$out"
curl -fsSL --retry 3 -o "$out/$file" "$url"
echo "${digest#sha256:}  $out/$file" | sha256sum -c -

old=$(tail -n +2 <<< "$builds" | while IFS=$'\t' read -r v d s _ _ u; do
  [ -z "$v" ] || printf '    <li><a href="%s">%s <span>%s, %s MB</span></a></li>\n' "$u" "$v" "$d" "$(mb "$s")"
done)

page=$(< "$here/index.html")
page=${page//@VERSION@/"$version"}
page=${page//@DATE@/"$day"}
page=${page//@SIZE@/"$(mb "$size")"}
page=${page//@FILE@/"$file"}
page=${page//@OLD@/"$old"}
printf '%s\n' "$page" > "$out/index.html"
echo "Wrote $out/index.html for $version"

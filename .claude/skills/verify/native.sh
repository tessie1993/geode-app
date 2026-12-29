#!/usr/bin/env bash
# Type-checks the C++ this branch changed with Android's own compiler: the renderer, the stage and the Kotlin
# bridge too, which no host test builds. A changed header checks every file (about a minute).
#
#   bash .claude/skills/verify/native.sh [--all]
#
# Exits 1 on an error. A file that needs a library only the real build has is listed as skipped.
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"

CXX="$(find "${ANDROID_HOME:-/opt/android-sdk}/ndk" -name 'clang++' -path '*/bin/*' -print -quit)"
[ -n "$CXX" ] || { echo "no NDK under ANDROID_HOME" >&2; exit 2; }
export CXX
# The libraries that only the real build has: Prefab packages and the submodules.
export ELSEWHERE="fatal error: '((swappy|oboe|game-activity|encoder|transcoder|rtc|Jolt)/[^']*|meshoptimizer\.h|cgltf\.h|fileref\.h)' file not found"

sources() { git ls-files -co --exclude-standard 'core/*.cpp' 'app/src/main/cpp/*.cpp' | grep -v '^core/tests/'; }
base="$(git merge-base origin/main HEAD)"
changed="$(git diff --name-only --no-renames "$base"; git ls-files -o --exclude-standard)"
if [ "${1:-}" = --all ] || grep -qE '^(core|app/src/main/cpp)/.*\.(h|hpp|inc)$' <<<"$changed"; then
    files="$(sources)"
else
    files="$(sources | grep -Fxf <(echo "$changed") || true)"
fi
files="$(while read -r f; do [ ! -f "$f" ] || echo "$f"; done <<<"$files")"
[ -n "$files" ] || { echo "no C++ changed"; exit 0; }

# The warnings CMakeLists.txt turns into errors are errors here too.
check() {
    local log
    if log="$("$CXX" --target=aarch64-linux-android33 -std=c++20 -Wall -Wextra -Werror=return-type \
        -Werror=unguarded-availability -Icore -isystem third_party/effekseer -fsyntax-only "$1" 2>&1)"; then
        [ -z "$log" ] && echo "ok $1" || printf 'warn %s\n%s\n' "$1" "$log"
    elif [ "$(grep -cE '(error|fatal error): ' <<<"$log")" = 1 ] && grep -qE "$ELSEWHERE" <<<"$log"; then
        echo "skipped $1, GitHub builds it: $(grep -om1 "'.*' file not found" <<<"$log")"
    else
        printf 'FAIL %s\n%s\n' "$1" "$log"
    fi
}
export -f check
out="$(xargs -P "$(nproc)" -I{} bash -c 'check {}' <<<"$files")"
grep -v '^ok ' <<<"$out" || true
echo "$(grep -c '^ok ' <<<"$out" || true) of $(wc -l <<<"$files") files clean"
! grep -q '^FAIL ' <<<"$out"

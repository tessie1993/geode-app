#!/usr/bin/env bash
# Regression test for network-gate.sh, on throwaway source trees and local submodules: no network.
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
GATE="$ROOT/tools/network-gate.sh"
TMP=$(mktemp -d "${RUNNER_TEMP:-${TMPDIR:-/tmp}}/network-gate-test.XXXXXX")
trap 'rm -rf "$TMP"' EXIT

passes() { bash "$GATE" "$1" > "$TMP/out" 2>&1 || { cat "$TMP/out"; echo "expected a pass: $2" >&2; exit 1; }; }
fails() {
  if bash "$GATE" "$1" > "$TMP/out" 2>&1; then cat "$TMP/out"; echo "expected a failure: $2" >&2; exit 1; fi
  grep -qF "$3" "$TMP/out" || { cat "$TMP/out"; echo "$2: the failure does not name $3" >&2; exit 1; }
}
socket_user() {
  mkdir -p "$(dirname "$1")"
  printf 'package %s\n\nval s = java.net.Socket("example.invalid", 80)\n' "$2" > "$1"
}

# 1. Kotlin: only the real Cast source root may use sockets (#1525).
tree=$TMP/kotlin
java=$tree/app/src/main/java
socket_user "$java/dev/geode/cast/LiveLink.kt" dev.geode.cast
passes "$tree" "a socket in dev.geode.cast"
socket_user "$java/com/attacker/dev/geode/cast/Exfil.kt" com.attacker.dev.geode.cast
fails "$tree" "a socket under com/attacker/dev/geode/cast" "com/attacker/dev/geode/cast/Exfil.kt"
rm -r "$java/com"
socket_user "$java/dev/geode/library/Scan.kt" dev.geode.library
fails "$tree" "a socket in dev.geode.library" "dev/geode/library/Scan.kt"

# 2. Native: only core/cast/, by path prefix.
tree=$TMP/native
mkdir -p "$tree/core/cast" "$tree/core/other/core/cast"
echo '#include <sys/socket.h>' > "$tree/core/cast/LiveServer.cpp"
passes "$tree" "a socket header in core/cast"
echo '#include <sys/socket.h>' > "$tree/core/other/core/cast/Sneak.cpp"
fails "$tree" "a socket header under core/other/core/cast" "core/other/core/cast/Sneak.cpp"

# 3. Submodules: exactly the allowlisted path, URL and commit, nested ones included (#1534).
export GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=protocol.file.allow GIT_CONFIG_VALUE_0=always
export GIT_AUTHOR_NAME=Test GIT_AUTHOR_EMAIL=test@example.invalid
export GIT_COMMITTER_NAME=Test GIT_COMMITTER_EMAIL=test@example.invalid
repo() {
  git init -q --initial-branch=main "$1"
  git -C "$1" config user.name Test
  git -C "$1" config user.email test@example.invalid
}
commit() { echo "$2" >> "$1/file.txt"; git -C "$1" add -A; git -C "$1" commit -q -m "$2"; }
head_of() { git -C "$1" rev-parse HEAD; }
for name in inner outer extra; do repo "$TMP/$name"; commit "$TMP/$name" one; done
git -C "$TMP/outer" submodule --quiet add "$TMP/inner" deps/inner
commit "$TMP/outer" "add inner"
app=$TMP/app
repo "$app"
git -C "$app" submodule --quiet add "$TMP/outer" third_party/outer
git -C "$app" submodule --quiet update --init --recursive
mkdir "$app/tools"
allow() {
  {
    echo "# test allowlist"
    echo "third_party/outer $TMP/outer ${1:-$(head_of "$TMP/outer")}"
    echo "third_party/outer/deps/inner ${2:-$TMP/inner} $(head_of "$TMP/inner")"
  } > "$app/tools/submodule-allowlist.txt"
}
allow
commit "$app" "add outer"
passes "$app" "the allowlisted submodules"

allow 0000000000000000000000000000000000000000
fails "$app" "a submodule at another commit" "third_party/outer $TMP/outer $(head_of "$TMP/outer")"
allow "" "$TMP/elsewhere"
fails "$app" "a nested submodule from another URL" "third_party/outer/deps/inner $TMP/inner"
allow

# The parent still records the reviewed commit, but the working tree the build compiles has moved.
commit "$app/third_party/outer" "local change"
fails "$app" "a submodule checked out at another commit" "third_party/outer (checked-out-at)"
git -C "$app/third_party/outer" reset -q --hard HEAD~1
passes "$app" "the allowlisted submodules again"

git -C "$app" submodule --quiet add "$TMP/extra" third_party/extra
fails "$app" "a submodule that is not listed" "third_party/extra $TMP/extra"
git -C "$app" submodule --quiet deinit -f third_party/outer
fails "$app" "a submodule that is not checked out" "third_party/outer (not-checked-out)"

rm "$app/tools/submodule-allowlist.txt"
fails "$app" "no allowlist" "submodule-allowlist.txt"

echo "network-gate regression test passed"

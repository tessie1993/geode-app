#!/usr/bin/env bash
# After an R8 build: R8 ran, and kept what is reached by name and so invisible to it.
#
#   tools/r8-check.sh <variant> <apk-or-aab>
#   sideload  after :app:assembleSideload, by build-lint.yml (every pull request)
#   release   after :app:bundleRelease, by release.yml
#
# 1. mapping.txt renames classes, so the build was minified.
# 2. usage.txt (what R8 removed) does not list the classes built by reflection from their names, or
#    their no-argument constructors: WorkManager's Room database, the Cast options provider in the
#    manifest, Glance's ActionCallbacks. Without them the app dies at launch or on the first tap.
# 3. The JNI bridge, read from the dex and libgeode.so that ship: libgeode.so binds by name (no
#    RegisterNatives), so every native method left in dev.geode.* must still be called what its
#    Java_... function is called. A renamed class or method is an UnsatisfiedLinkError on first use.
#    Unused natives may be removed; the bridge classes that remain must keep their names.
# 4. GameActivity's native half, linked into libgeode.so, finds its Java members by name
#    (RegisterNatives, GetMethodID, GetFieldID) and aborts the process on a miss. The library marks
#    them @Keep; this proves the rules that honour @Keep were in force.
set -euo pipefail
variant=${1:?usage: tools/r8-check.sh <variant> <apk-or-aab>}
archive=${2:?usage: tools/r8-check.sh <variant> <apk-or-aab>}
mapping=app/build/outputs/mapping/$variant/mapping.txt
usage=app/build/outputs/mapping/$variant/usage.txt
fail() { echo "::error::$*"; exit 1; }

test -f "$archive" || fail "$archive was not produced"
test -s "$mapping" || fail "No R8 mapping at $mapping: the $variant build was not minified"
renamed=$(awk '/^[^ \t#].* -> .*:$/ { to = $NF; sub(/:$/, "", to); if ($1 != to) n++ } END { print n + 0 }' "$mapping")
[ "$renamed" -ge 100 ] || fail "$mapping renames only $renamed classes: R8 did not obfuscate the $variant build"
echo "R8 renamed $renamed classes."

test -f "$usage" || fail "No R8 usage.txt at $usage: the $variant build was not shrunk"
awk -v classes="androidx.work.impl.WorkDatabase_Impl dev.geode.cast.CastOptionsProvider dev.geode.widget.WidgetTransportAction dev.geode.widget.WidgetStyleAction" '
  BEGIN { split(classes, c, " "); for (i in c) want[c[i]] = 1 }
  /^[^ \t]/ { cls = $0; sub(/:$/, "", cls); if ($0 !~ /:$/ && cls in want) { print "::error::R8 removed " cls; bad = 1 } next }
  cls in want && /[ \t]<init>\(\)$/ { print "::error::R8 removed " cls ".<init>()"; bad = 1 }
  END { exit bad }' "$usage" || exit 1
echo "R8 kept the constructors WorkManager, Cast and Glance build by name."

moved=$(awk '$1 ~ /^dev\.geode\.engine\.bridge\.[A-Za-z0-9_]*Native$/ && $2 == "->" && $3 != $1 ":"' "$mapping")
[ -z "$moved" ] || fail "R8 renamed JNI bridge classes: $(echo "$moved" | paste -sd' ' -)"

SDK_ROOT="${ANDROID_HOME:-${ANDROID_SDK_ROOT:?Android SDK location not set}}"
DEXDUMP=$(find "$SDK_ROOT/build-tools" -maxdepth 2 -name dexdump | sort -V | tail -n 1)
test -n "$DEXDUMP" || fail "dexdump not found under $SDK_ROOT/build-tools"
NM=$(find "$SDK_ROOT/ndk" -path '*/toolchains/llvm/prebuilt/*/bin/llvm-nm' 2>/dev/null | sort -V | tail -n 1 || true)
NM=${NM:-$(command -v llvm-nm || command -v nm)}
work=$(mktemp -d "${RUNNER_TEMP:-${TMPDIR:-/tmp}}/r8-check.XXXXXX")
trap 'rm -rf "$work"' EXIT
# An APK holds classes*.dex and lib/<abi>/ at its root, a bundle under base/.
unzip -q -j "$archive" 'classes*.dex' 'base/dex/classes*.dex' 'lib/x86_64/libgeode.so' 'base/lib/x86_64/libgeode.so' -d "$work" 2>/dev/null || true
test -f "$work/libgeode.so" || fail "$archive has no x86_64 libgeode.so"
ls "$work"/classes*.dex >/dev/null 2>&1 || fail "$archive has no classes*.dex"

"$NM" -D --defined-only "$work/libgeode.so" | awk '$NF ~ /^Java_/ { print $NF }' | sort -u > "$work/symbols"
for dex in "$work"/classes*.dex; do "$DEXDUMP" "$dex"; done | awk '
  /^[ \t]+#[0-9]+[ \t]+: \(in L/ { cls = $0; sub(/^.*\(in L/, "", cls); sub(/;\).*$/, "", cls) }
  /^[ \t]+name[ \t]+: \047/ { name = $0; sub(/^[^\047]*\047/, "", name); sub(/\047.*$/, "", name) }
  /^[ \t]+access[ \t]+: 0x[0-9a-f]+ \(.*NATIVE.*\)/ && cls ~ /^dev\/geode\// { print cls " " name }' | sort -u > "$work/natives"

bridge=$(grep -c '^dev/geode/engine/bridge/[A-Za-z0-9_]*Native ' "$work/natives" || true)
[ "$bridge" -gt 0 ] || fail "No native method is left in dev.geode.engine.bridge.*Native: R8 renamed or removed the JNI bridge"

# The JNI name, as tools/jni-parity-gate.sh spells it out; an overload adds __<descriptor>.
python3 - "$work/natives" "$work/symbols" <<'PY'
import sys
ESC = {'/': '_', '_': '_1', ';': '_2', '[': '_3'}
def jni(text):
    return ''.join(c if c.isascii() and c.isalnum() else ESC.get(c, '_0%04x' % ord(c)) for c in text)
symbols = set(open(sys.argv[2]).read().split())
missing = []
natives = [line.split() for line in open(sys.argv[1]) if line.strip()]
for cls, method in natives:
    want = 'Java_' + jni(cls) + '_' + jni(method)
    if want not in symbols and not any(s.startswith(want + '__') for s in symbols):
        missing.append('%s.%s (no %s)' % (cls.replace('/', '.'), method, want))
if missing:
    print('::error::libgeode.so has no JNI function for %d native methods left by R8: %s'
          % (len(missing), ', '.join(missing[:20])))
    sys.exit(1)
print('JNI bridge: %d native methods in the dex, each with its Java_ function in libgeode.so' % len(natives))
PY

for dex in "$work"/classes*.dex; do "$DEXDUMP" "$dex"; done | awk '
  /^[ \t]+#[0-9]+[ \t]+: \(in Lcom\/google\/androidgamesdk\// { cls = $0; sub(/^.*\(in L/, "", cls); sub(/;\).*$/, "", cls) }
  /^[ \t]+#[0-9]+[ \t]+: \(in L/ && $0 !~ /androidgamesdk/ { cls = "" }
  /^[ \t]+name[ \t]+: \047/ && cls != "" { name = $0; sub(/^[^\047]*\047/, "", name); sub(/\047.*$/, "", name); print cls "." name }' | sort -u > "$work/gamesdk"
missing=""
for member in \
  GameActivity.{initializeNativeCode,terminateNativeCode,onStartNative,onResumeNative,onSaveInstanceStateNative,onPauseNative,onStopNative} \
  GameActivity.{onConfigurationChangedNative,onTrimMemoryNative,onWindowFocusChangedNative,onSurfaceCreatedNative,onSurfaceChangedNative} \
  GameActivity.{onSurfaceRedrawNeededNative,onSurfaceDestroyedNative,onTouchEventNative,onKeyDownNative,onKeyUpNative,onTextInputEventNative} \
  GameActivity.{setInputConnectionNative,onWindowInsetsChangedNative,onContentRectChangedNative,onSoftwareKeyboardVisibilityChangedNative} \
  GameActivity.{onEditorActionNative,setWindowFlags,getWindowInsets,getWaterfallInsets,setImeEditorInfoFields} \
  gametextinput/InputConnection.{setState,setSoftKeyboardActive,restartInput} \
  gametextinput/State.{text,selectionStart,selectionEnd,composingRegionStart,composingRegionEnd,"<init>"}; do
  grep -qxF "com/google/androidgamesdk/$member" "$work/gamesdk" || missing="$missing $member"
done
[ -z "$missing" ] || fail "R8 removed or renamed what GameActivity's native code finds by name:$missing"
echo "GameActivity: every Java member its native code looks up is in the dex under its own name."

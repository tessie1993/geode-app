#!/usr/bin/env bash
# Fails when the Rust engine's C ABI header and its exports have drifted apart:
#   - every `#[no_mangle] pub ... extern "C" fn NAME` in rust/geode-engine/src is declared in
#     rust/geode-engine/include/geode_engine.h, and
#   - every `geode_rs_*` function declared in the header is implemented there.
# A name alone is checked here; a wrong signature is a compile or link error where the C++ shim
# calls it (core/library/PlaylistRust.cpp), which includes the same header.
#
# Usage: tools/rust-header-gate.sh [repo-root]
#        tools/rust-header-gate.sh --self-test
set -euo pipefail

if [ "${1:-}" = "--self-test" ]; then
    self=$(cd "$(dirname "$0")" && pwd)/$(basename "$0")
    t=$(mktemp -d)
    trap 'rm -rf "${t:?}"' EXIT
    mkdir -p "$t/rust/geode-engine/src" "$t/rust/geode-engine/include"
    printf '%s\n' '#[no_mangle]' 'pub extern "C" fn geode_rs_one() {}' > "$t/rust/geode-engine/src/lib.rs"
    printf '%s\n' 'int32_t geode_rs_one(void);' > "$t/rust/geode-engine/include/geode_engine.h"
    bash "$self" "$t" >/dev/null || { echo "::error::rust header gate self-test: clean tree failed"; exit 1; }
    printf '%s\n' '#[no_mangle]' 'pub extern "C" fn geode_rs_two() {}' >> "$t/rust/geode-engine/src/lib.rs"
    if bash "$self" "$t" >/dev/null 2>&1; then echo "::error::rust header gate self-test: an undeclared export passed"; exit 1; fi
    printf '%s\n' 'int32_t geode_rs_two(void);' >> "$t/rust/geode-engine/include/geode_engine.h"
    printf '%s\n' 'int32_t geode_rs_three(void);' >> "$t/rust/geode-engine/include/geode_engine.h"
    if bash "$self" "$t" >/dev/null 2>&1; then echo "::error::rust header gate self-test: an unimplemented declaration passed"; exit 1; fi
    echo "rust-header-gate self-test: passed"
    exit 0
fi

root=${1:-.}
cd "$root"
src=rust/geode-engine/src
header=rust/geode-engine/include/geode_engine.h
[ -d "$src" ] && [ -f "$header" ] || { echo "::error::rust header gate: $src or $header is missing"; exit 1; }

# The exports: an extern "C" fn that follows a #[no_mangle] (the two may be separated by other
# attributes or a doc comment).
exports=$(awk '
    /^[[:space:]]*(#\[no_mangle\]|#\[unsafe\(no_mangle\)\])/ { no_mangle = 1; next }
    /^[[:space:]]*#\[/ { next }
    /^[[:space:]]*pub (unsafe )?extern "C" fn / {
        if (no_mangle) {
            line = $0
            sub(/.*extern "C" fn /, "", line)
            sub(/[^A-Za-z0-9_].*/, "", line)
            print line
        }
        no_mangle = 0
        next
    }
    /^[[:space:]]*pub / { no_mangle = 0 }
' $(find "$src" -name '*.rs' | sort) | sort -u)

# The declarations: every geode_rs_ name the header mentions (declarations and comments alike; a
# name in a comment with no declaration is a finding too, which is why the set is compared whole).
declared=$(grep -oE '\bgeode_rs_[A-Za-z0-9_]+' "$header" | sort -u)

fail=0
missing=$(comm -23 <(printf '%s\n' "$exports") <(printf '%s\n' "$declared"))
extra=$(comm -13 <(printf '%s\n' "$exports") <(printf '%s\n' "$declared"))
if [ -n "$missing" ] || [ -n "$extra" ]; then
    fail=1
    [ -z "$missing" ] || { echo "::error title=Rust header drift::Exported from Rust but not declared in $header:"; printf '  %s\n' $missing; }
    [ -z "$extra" ] || { echo "::error title=Rust header drift::Declared in $header but not exported from Rust:"; printf '  %s\n' $extra; }
fi

[ "$fail" = 0 ] || exit 1
echo "rust-header-gate: $(printf '%s\n' "$exports" | wc -l) export(s) match the header"

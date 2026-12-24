#!/usr/bin/env bash
# Regression test for native-network-gate.sh (#1534), on synthetic shared objects zipped as an APK and
# as an AAB: needs python3 only, no SDK and no build.
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
GATE="$ROOT/tools/native-network-gate.sh"
TMP=$(mktemp -d "${RUNNER_TEMP:-${TMPDIR:-/tmp}}/native-network-gate-test.XXXXXX")
trap 'rm -rf "$TMP"' EXIT

# archive <out> <prefix> <spec>...   spec: <abi>/<lib.so>:<needed,...>:<undefined symbol,...>
# A spec without colons is stored as a plain file with that name and the content "data".
archive() {
  python3 - "$@" <<'PY'
import struct
import sys
import zipfile


def shared_object(needed, undefined):
    """A minimal ELF64 .so: PT_DYNAMIC, .dynsym (one defined symbol, then the undefined ones), .dynstr."""
    strings = b"\0"
    def name(text):
        nonlocal strings
        at = len(strings)
        strings += text.encode() + b"\0"
        return at
    symbols = struct.pack("<IBBHQQ", 0, 0, 0, 0, 0, 0)
    symbols += struct.pack("<IBBHQQ", name("defined_here"), 0x12, 0, 1, 0x1000, 4)
    for symbol in undefined:
        symbols += struct.pack("<IBBHQQ", name(symbol), 0x12, 0, 0, 0, 0)
    needed_at = [name(library) for library in needed]

    phoff, phnum = 0x40, 1
    sym_at = phoff + 0x38 * phnum
    str_at = sym_at + len(symbols)
    dyn_at = str_at + len(strings)
    dynamic = b"".join(struct.pack("<qQ", 1, at) for at in needed_at)
    dynamic += struct.pack("<qQ", 5, str_at) + struct.pack("<qQ", 6, sym_at) + struct.pack("<qQ", 0, 0)
    shoff = dyn_at + len(dynamic)

    def section(sh_type, addr, size, link=0, entsize=0):
        return struct.pack("<IIQQQQIIQQ", 0, sh_type, 0, addr, addr, size, link, 0, 8, entsize)
    sections = section(0, 0, 0) + section(11, sym_at, len(symbols), 2, 0x18) + section(3, str_at, len(strings))
    header = b"\x7fELF" + bytes([2, 1, 1]) + bytes(9)
    header += struct.pack("<HHIQQQIHHHHHH", 3, 183, 1, 0, phoff, shoff, 0, 0x40, 0x38, phnum, 0x40, 3, 0)
    segment = struct.pack("<IIQQQQQQ", 2, 6, dyn_at, dyn_at, dyn_at, len(dynamic), len(dynamic), 8)
    return header + segment + symbols + strings + dynamic + sections


out, prefix, *specs = sys.argv[1:]
with zipfile.ZipFile(out, "w") as archive:
    for spec in specs:
        if ":" not in spec:
            archive.writestr(spec, "data")
            continue
        path, needed, undefined = spec.split(":")
        data = shared_object([n for n in needed.split(",") if n], [u for u in undefined.split(",") if u])
        archive.writestr(path if path.startswith("/") else prefix + path, data)
PY
}

passes() { bash "$GATE" "$1" "$MANIFEST" > "$TMP/out" 2>&1 || { cat "$TMP/out"; echo "expected a pass: $2" >&2; exit 1; }; }
fails() {
  if bash "$GATE" "$1" "$MANIFEST" > "$TMP/out" 2>&1; then cat "$TMP/out"; echo "expected a failure: $2" >&2; exit 1; fi
  grep -qF "$3" "$TMP/out" || { cat "$TMP/out"; echo "$2: the failure does not name '$3'" >&2; exit 1; }
}

MANIFEST=$TMP/manifest.txt
cat > "$MANIFEST" <<'EOF'
# test manifest
libapp.so needed libc.so
libapp.so needed liblog.so
libapp.so import socket   # the approved server socket
libapp.so import connect
libdep.so needed libc.so
EOF
# memcpy and fopen are not network-capable, so they need no approval.
app='libapp.so:libc.so,liblog.so:socket,connect,memcpy,fopen'
dep='libdep.so:libc.so:memcpy'

archive "$TMP/ok.apk" lib/ "arm64-v8a/$app" "arm64-v8a/$dep" "x86_64/$app" "x86_64/$dep" classes.dex
passes "$TMP/ok.apk" "the approved libraries in an APK"
archive "$TMP/ok.aab" base/lib/ "arm64-v8a/$app" "arm64-v8a/$dep" "x86_64/$app" "x86_64/$dep"
passes "$TMP/ok.aab" "the approved libraries in an AAB"
[ "$(bash "$GATE" --print "$TMP/ok.apk")" = "$(grep -v '^#' "$MANIFEST" | sed 's/ *#.*//' | LC_ALL=C sort)" ] \
  || { echo "--print does not reproduce the manifest" >&2; exit 1; }

archive "$TMP/needed.apk" lib/ "arm64-v8a/libapp.so:libc.so,liblog.so,libcurl.so:socket,connect" "arm64-v8a/$dep"
fails "$TMP/needed.apk" "an extra DT_NEEDED entry" "libapp.so loads the shared library libcurl.so"

# Approved for libapp.so does not approve it for libdep.so, and one ABI is enough to fail.
archive "$TMP/import.apk" lib/ "arm64-v8a/$app" "arm64-v8a/$dep" "x86_64/$app" "x86_64/libdep.so:libc.so:memcpy,socket"
fails "$TMP/import.apk" "a socket import in another library" "libdep.so imports the network-capable symbol socket"

for symbol in getaddrinfo recvfrom SSL_connect mbedtls_ssl_handshake curl_easy_perform syscall dlsym; do
  archive "$TMP/symbol.apk" lib/ "arm64-v8a/libapp.so:libc.so,liblog.so:socket,connect,$symbol" "arm64-v8a/$dep"
  fails "$TMP/symbol.apk" "an unapproved $symbol import" "libapp.so imports the network-capable symbol $symbol"
done

archive "$TMP/new.apk" lib/ "arm64-v8a/$app" "arm64-v8a/$dep" "arm64-v8a/libextra.so:libc.so:"
fails "$TMP/new.apk" "a library the manifest does not know" "libextra.so loads the shared library libc.so"

archive "$TMP/hidden.apk" lib/ "arm64-v8a/$app" "arm64-v8a/$dep" "/assets/payload.bin:libc.so:socket"
fails "$TMP/hidden.apk" "an ELF file outside lib/" "assets/payload.bin: ELF file outside lib/<abi>/"

# The symbol tables a release bundle carries for Play, which no phone receives.
symbols=BUNDLE-METADATA/com.android.tools.build.debugsymbols
bundle=("base/lib/arm64-v8a/$app" "base/lib/arm64-v8a/$dep")
archive "$TMP/symbols.aab" "" "${bundle[@]}" "$symbols/arm64-v8a/libapp.so.sym:libc.so:socket"
passes "$TMP/symbols.aab" "a packaged library's symbol table in an AAB"
archive "$TMP/orphan.aab" "" "${bundle[@]}" "$symbols/arm64-v8a/libother.so.sym:libc.so:socket"
fails "$TMP/orphan.aab" "a symbol table of no packaged library" "libother.so.sym: ELF file outside lib/<abi>/"
archive "$TMP/metadata.aab" "" "${bundle[@]}" "BUNDLE-METADATA/x/libapp.so.sym:libc.so:socket"
fails "$TMP/metadata.aab" "an ELF file elsewhere in the metadata" "BUNDLE-METADATA/x/libapp.so.sym: ELF file outside lib/<abi>/"

archive "$TMP/stale.apk" lib/ "arm64-v8a/libapp.so:libc.so,liblog.so:socket" "arm64-v8a/$dep"
fails "$TMP/stale.apk" "an approval nothing uses" "manifest entry 'libapp.so import connect' matches nothing"

archive "$TMP/empty.apk" lib/ classes.dex
fails "$TMP/empty.apk" "an artifact with no native library" "no native library found"

echo "native-network-gate regression test passed"

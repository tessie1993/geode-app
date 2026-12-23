#!/usr/bin/env bash
# Checks what the built artifact's native libraries can reach, not what the source tree says (#1534):
# every ELF file in the APK or AAB loads exactly the shared libraries (DT_NEEDED), and imports exactly
# the network-capable symbols, that tools/native-network-manifest.txt records for that library.
# This does not forbid networking: it makes a change to it a reviewed edit of the manifest.
# network-gate.sh pins the submodules; this reads what the linker produced from them, so a dependency
# that starts opening sockets, or pulls in a new library, cannot arrive unseen.
#
# A network-capable import is an undefined dynamic symbol that is
#   - the BSD socket API, name resolution or interface enumeration in bionic (NETWORK_SYMBOLS),
#   - a way to reach those without importing them: syscall, dlopen, dlsym (INDIRECT_SYMBOLS), or
#   - an entry point of a TLS, HTTP or resolver library that is another shared object
#     (NETWORK_PREFIXES).
# Code linked statically (libdatachannel, mbedTLS, libjuice in libgeode.so) shows up as the libc
# imports it ends in. Not seen from here: networking done in Java or Kotlin.
#
# A bundle also carries each library's symbol table for Play's crash reports, under BUNDLE-METADATA, which
# no phone receives (developer.android.com/guide/app-bundle/app-bundle-format). Those are skipped, but only
# as <abi>/<library>.so.sym beside a packaged library of that name.
#
# The manifest is exact: an approved entry that no packaged library uses any more fails too, so an
# approval cannot outlive its need and be picked up by a later change.
#
# Usage: tools/native-network-gate.sh [--print] [path/to/app.apk|app.aab] [manifest]
#   --print   write the manifest lines for the artifact to stdout instead of checking it
set -euo pipefail

mode=check
if [[ "${1:-}" == --print ]]; then mode=print; shift; fi
artifact=${1:-app/build/outputs/apk/sideload/app-sideload.apk}
manifest=${2:-$(cd "$(dirname "$0")" && pwd)/native-network-manifest.txt}
[[ -f "$artifact" ]] || { echo "::error::Native network gate: artifact not found: $artifact"; exit 1; }
[[ $mode == print || -f "$manifest" ]] || { echo "::error::Native network gate: manifest not found: $manifest"; exit 1; }

python3 - "$mode" "$artifact" "$manifest" <<'PY'
import re
import struct
import sys
import zipfile

mode, artifact, manifest_path = sys.argv[1:4]

NETWORK_SYMBOLS = frozenset("""
socket socketpair connect bind listen accept accept4 shutdown
send sendto sendmsg sendmmsg recv recvfrom recvmsg recvmmsg
__sendto_chk __recvfrom_chk __cmsg_nxthdr
getsockopt setsockopt getsockname getpeername
getaddrinfo freeaddrinfo gai_strerror getnameinfo
gethostbyname gethostbyname2 gethostbyname_r gethostbyname2_r gethostbyaddr gethostbyaddr_r gethostent
getservbyname getservbyport getservent getprotobyname getprotobynumber
getifaddrs freeifaddrs if_nametoindex if_indextoname if_nameindex if_freenameindex
inet_addr inet_aton inet_ntoa inet_ntop inet_pton inet_network inet_lnaof inet_netof inet_makeaddr
android_setsocknetwork android_setprocnetwork android_getaddrinfofornetwork
""".split())
INDIRECT_SYMBOLS = frozenset("syscall dlopen dlsym dlvsym android_dlopen_ext".split())
NETWORK_PREFIXES = (
    "res_", "__res_", "dn_", "android_res_",
    "SSL_", "TLS_", "DTLS_", "BIO_", "mbedtls_", "wolfSSL_", "gnutls_", "curl_", "nghttp2_",
)
LIBRARY_PATH = re.compile(r"(?:^|/)lib/([^/]+)/([^/]+\.so)$")
SYMBOLS_PATH = re.compile(r"^BUNDLE-METADATA/com\.android\.tools\.build\.debugsymbols/([^/]+)/([^/]+\.so)\.sym$")

PT_DYNAMIC, SHT_DYNSYM, SHT_STRTAB = 2, 11, 3
DT_NULL, DT_NEEDED, DT_STRTAB, DT_SYMTAB = 0, 1, 5, 6


def is_network(name):
    return name in NETWORK_SYMBOLS or name in INDIRECT_SYMBOLS or name.startswith(NETWORK_PREFIXES)


def unpack(fmt, data, offset, label):
    if offset < 0 or offset + struct.calcsize(fmt) > len(data):
        raise ValueError(f"{label}: truncated ELF at offset {offset}")
    return struct.unpack_from(fmt, data, offset)


def string_at(strings, offset, label):
    end = strings.find(b"\0", offset)
    if offset >= len(strings) or end < 0:
        raise ValueError(f"{label}: invalid string-table offset {offset}")
    return strings[offset:end].decode("ascii", errors="replace")


def needed_and_imports(data, label):
    """(DT_NEEDED names, network-capable undefined dynamic symbols) of one shared object."""
    if len(data) < 0x40 or data[:4] != b"\x7fELF" or data[4] != 2 or data[5] != 1:
        raise ValueError(f"{label}: expected a little-endian ELF64 file")
    phoff, shoff = unpack("<QQ", data, 0x20, label)
    phentsize, phnum, shentsize, shnum = unpack("<HHHH", data, 0x36, label)
    if phentsize < 0x38 or shentsize < 0x40 or not shnum:
        raise ValueError(f"{label}: missing or invalid ELF header tables")

    # The dynamic section through its program header: that is the one the loader reads.
    dynamic = None
    for index in range(phnum):
        at = phoff + index * phentsize
        if unpack("<I", data, at, label)[0] == PT_DYNAMIC:
            dynamic = unpack("<Q", data, at + 0x08, label)[0], unpack("<Q", data, at + 0x20, label)[0]
    if dynamic is None:
        raise ValueError(f"{label}: no PT_DYNAMIC segment")
    needed_offsets, strtab_addr, symtab_addr = [], None, None
    for at in range(dynamic[0], dynamic[0] + dynamic[1], 16):
        tag, value = unpack("<qQ", data, at, label)
        if tag == DT_NULL:
            break
        if tag == DT_NEEDED:
            needed_offsets.append(value)
        elif tag == DT_STRTAB:
            strtab_addr = value
        elif tag == DT_SYMTAB:
            symtab_addr = value

    sections = []
    for index in range(shnum):
        at = shoff + index * shentsize
        sh_type = unpack("<I", data, at + 0x04, label)[0]
        sh_addr, sh_offset, sh_size = unpack("<QQQ", data, at + 0x10, label)
        sh_link = unpack("<I", data, at + 0x28, label)[0]
        sh_entsize = unpack("<Q", data, at + 0x38, label)[0]
        sections.append((sh_type, sh_addr, sh_offset, sh_size, sh_link, sh_entsize))
    dynsyms = [section for section in sections if section[0] == SHT_DYNSYM]
    if len(dynsyms) != 1:
        raise ValueError(f"{label}: expected one dynamic-symbol section, found {len(dynsyms)}")
    _, sym_addr, sym_offset, sym_size, sym_link, sym_entsize = dynsyms[0]
    if sym_entsize < 0x18 or sym_link >= len(sections) or sections[sym_link][0] != SHT_STRTAB:
        raise ValueError(f"{label}: invalid dynamic-symbol section")
    _, str_addr, str_offset, str_size, _, _ = sections[sym_link]
    # The section headers are only trusted where they name the tables the loader uses.
    if sym_addr != symtab_addr or str_addr != strtab_addr:
        raise ValueError(f"{label}: section headers and the dynamic segment name different symbol tables")
    if sym_offset + sym_size > len(data) or str_offset + str_size > len(data):
        raise ValueError(f"{label}: dynamic-symbol tables extend past EOF")
    strings = data[str_offset:str_offset + str_size]

    needed = {string_at(strings, offset, label) for offset in needed_offsets}
    imports = set()
    for at in range(sym_offset, sym_offset + sym_size, sym_entsize):
        st_name = unpack("<I", data, at, label)[0]
        st_shndx = unpack("<H", data, at + 6, label)[0]
        if st_shndx == 0 and st_name:  # SHN_UNDEF: resolved from another object at load time
            name = string_at(strings, st_name, label)
            if is_network(name):
                imports.add(name)
    return needed, imports


problems = []
found = set()  # (library, kind, name), the union over the ABIs
with zipfile.ZipFile(artifact) as archive:
    packaged = {match.groups() for match in map(LIBRARY_PATH.search, archive.namelist()) if match}
    for entry in archive.infolist():
        if entry.is_dir():
            continue
        with archive.open(entry) as stream:
            is_elf = stream.read(4) == b"\x7fELF"
        match = LIBRARY_PATH.search(entry.filename)
        if not is_elf:
            if entry.filename.endswith(".so"):
                problems.append(f"{entry.filename}: named .so but not an ELF file")
            continue
        symbols = SYMBOLS_PATH.match(entry.filename)
        if symbols and symbols.groups() in packaged:
            continue
        if not match:
            problems.append(f"{entry.filename}: ELF file outside lib/<abi>/")
            continue
        abi, library = match.groups()
        try:
            needed, imports = needed_and_imports(archive.read(entry), f"{abi}/{library}")
        except ValueError as error:
            problems.append(str(error))
            continue
        found.add((library, "library", ""))
        found.update((library, "needed", name) for name in needed)
        found.update((library, "import", name) for name in imports)

lines = sorted(f"{library} {kind} {name}" for library, kind, name in found if kind != "library")
if mode == "print":
    if problems:
        sys.exit("\n".join(problems))
    print("\n".join(lines))
    sys.exit(0)

approved = set()
with open(manifest_path, encoding="utf-8") as manifest:
    for number, raw in enumerate(manifest, 1):
        fields = raw.split("#", 1)[0].split()
        if not fields:
            continue
        if len(fields) != 3 or fields[1] not in ("needed", "import"):
            problems.append(f"{manifest_path}:{number}: expected '<library> needed|import <name>'")
            continue
        approved.add(" ".join(fields))

if not any(kind == "library" for _, kind, _ in found):
    problems.append(f"{artifact}: no native library found; the gate has nothing to check")
for line in sorted(set(lines) - approved):
    library, kind, name = line.split()
    what = "loads the shared library" if kind == "needed" else "imports the network-capable symbol"
    problems.append(f"{library} {what} {name}, which the manifest does not approve")
for line in sorted(approved - set(lines)):
    problems.append(f"manifest entry '{line}' matches nothing in the artifact; remove the stale approval")

if problems:
    print(
        "::error title=Native dependency manifest::The artifact's native libraries differ from "
        "tools/native-network-manifest.txt. Update the manifest in the same change, after reviewing "
        "where each difference comes from (tools/native-network-gate.sh --print <artifact>)."
    )
    for problem in problems:
        print(f"::error::{problem}")
    sys.exit(1)
print(f"Native network gate passed: {artifact} ({len(lines)} approved entries in use).")
PY

#!/usr/bin/env bash
# Cast is the app's only internet use (owner, 2026-11-02), now with one native networking library, admitted on
# 2026-11-12 for "Show on a computer" over WebRTC and for nothing else: libdatachannel (third_party/libdatachannel,
# with its own libjuice, libsrtp and usrsctp) and Mbed TLS (third_party/mbedtls) for its DTLS. This gate holds the
# code to that, on every pull request (build-lint.yml):
#   1. Kotlin and Java: no socket or HTTP API outside dev.geode.cast.
#   2. Native (core/, app/src/main/cpp): no socket, address or resolver header, and no WebRTC, ICE or TLS-socket
#      header, outside core/cast/ (WebRtcLink, the one file that drives libdatachannel, and LiveServer, the
#      cast's HTTP server on plain sockets).
#   3. Submodules: no other networking, TLS, analytics or crash-reporting library under third_party/, and every
#      submodule, nested ones included, is at the URL and commit tools/submodule-allowlist.txt lists for it.
# The release build's Maven dependencies are checked by build-lint.yml (it needs Gradle). Usage: network-gate.sh [root]
set -uo pipefail
root=${1:-.}
fail=0

# Drops the grep hits whose file is under the given directory. A prefix of the path, not a pattern: a file under
# com/attacker/dev/geode/cast/ is not Cast's (#1525).
outside() { awk -v dir="$1" 'index($0, dir) != 1'; }

kotlin='java\.net\.(Socket|ServerSocket|DatagramSocket|HttpURLConnection|URL)([^A-Za-z]|$)|\.openConnection\(|javax\.net\.ssl\.HttpsURLConnection'
hits=$(grep -rnE "$kotlin" "$root"/app/src/main "$root"/engine/*/src/main --include=*.kt --include=*.java 2>/dev/null \
  | outside "$root/app/src/main/java/dev/geode/cast/" || true)
if [ -n "$hits" ]; then
  echo "$hits"
  echo "::error::Network APIs used outside dev.geode.cast; Cast (to a TV or a computer) is the only internet use."
  fail=1
fi

native='#[[:space:]]*include[[:space:]]*[<"](sys/socket\.h|netinet/|arpa/inet\.h|netdb\.h|ifaddrs\.h|net/if\.h|curl/|rtc/|juice/|srtp2?/|usrsctp\.h|mbedtls/net|mbedtls/ssl\.h|openssl/ssl\.h)'
hits=$(grep -rnE "$native" "$root"/core "$root"/app/src/main/cpp \
  --include=*.c --include=*.cc --include=*.cpp --include=*.h --include=*.hpp --include=*.inc 2>/dev/null \
  | outside "$root/core/cast/" || true)
if [ -n "$hits" ]; then
  echo "$hits"
  echo "::error::A socket or network header outside core/cast/; only core/cast/ (WebRtcLink, LiveServer) may reach the network natively."
  fail=1
fi

if [ -f "$root/.gitmodules" ]; then
  banned='curl|httplib|boost|asio|grpc|openssl|boringssl|wolfssl|gnutls|libwebsockets|websocketpp|uwebsockets|civetweb|mongoose|libnice|webrtc|gstreamer|sentry|crashpad|breakpad|firebase|bugsnag|amplitude|mixpanel|segmentio'
  hits=$(grep -E '^[[:space:]]*url[[:space:]]*=' "$root/.gitmodules" | grep -iE "$banned" || true)
  if [ -n "$hits" ]; then
    echo "$hits"
    echo "::error::A networking, TLS, analytics or crash-reporting submodule; libdatachannel and Mbed TLS (for Show on a computer) are the only ones allowed."
    fail=1
  fi

  # Prints "<path> <url> <commit>" for every submodule of the checkout in $1, nested ones after their parent.
  # The commit is the gitlink the parent records; a checkout at another commit, or none, is an error, because
  # the build compiles the working tree and a nested .gitmodules can only be read from one.
  submodules() {
    local dir=$1 prefix=$2 mode sha path url head
    while read -r mode sha _ path; do
      [ "$mode" = 160000 ] || continue
      url=$(git config -f "$dir/.gitmodules" --get-regexp '^submodule\..*\.path$' 2>/dev/null \
        | awk -v p="$path" '$2 == p { sub(/\.path$/, ".url", $1); print $1; exit }')
      [ -n "$url" ] && url=$(git config -f "$dir/.gitmodules" --get "$url" || true)
      echo "$prefix$path ${url:-(no-url)} $sha"
      head=$(git -C "$dir/$path" rev-parse --show-prefix HEAD 2>/dev/null | tr '\n' ' ')
      # An empty prefix: the directory is its own checkout, not a folder of the parent's.
      case "$head" in
        " $sha ") [ ! -f "$dir/$path/.gitmodules" ] || submodules "$dir/$path" "$prefix$path/" ;;
        " "?*) echo "$prefix$path (checked-out-at) ${head// /}" ;;
        *) echo "$prefix$path (not-checked-out) $sha" ;;
      esac
    done < <(git -C "$dir" ls-files -s)
  }

  allowlist=$root/tools/submodule-allowlist.txt
  if ! found=$(git -C "$root" rev-parse --is-inside-work-tree 2>&1) || [ ! -f "$allowlist" ]; then
    echo "::error::Cannot check the submodules: $root is not a git checkout or has no tools/submodule-allowlist.txt."
    fail=1
  else
    found=$(submodules "$root" "" | LC_ALL=C sort)
    wanted=$(grep -vE '^[[:space:]]*(#|$)' "$allowlist" | LC_ALL=C sort)
    if [ "$found" != "$wanted" ]; then
      diff <(echo "$wanted") <(echo "$found") | sed -n 's/^< /  listed:   /p; s/^> /  checkout: /p'
      echo "::error::The submodules are not exactly the ones in tools/submodule-allowlist.txt (path, URL, commit). Check out with --recurse-submodules; a new or moved dependency is reviewed there."
      fail=1
    fi
  fi
fi

[ "$fail" -eq 0 ] && echo "network gate: only cast/ reaches the network"
exit "$fail"

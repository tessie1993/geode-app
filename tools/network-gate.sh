#!/usr/bin/env bash
# Holds the native third-party code to what was reviewed (#1534), on every pull request (build-lint.yml):
# no networking, TLS, analytics or crash-reporting library under third_party/ beyond the ones already
# admitted (libdatachannel with its libjuice, libsrtp and usrsctp, and Mbed TLS for its DTLS), and every
# submodule, nested ones included, is at the URL and commit tools/submodule-allowlist.txt lists for it.
# Which first-party code may use the network is not this gate's business. What the built libraries link
# and import is checked on the artifact by native-network-gate.sh, and the release build's Maven
# dependencies by build-lint.yml (it needs Gradle). Usage: network-gate.sh [root]
set -uo pipefail
root=${1:-.}
fail=0

if [ -f "$root/.gitmodules" ]; then
  banned='curl|httplib|boost|asio|grpc|openssl|boringssl|wolfssl|gnutls|libwebsockets|websocketpp|uwebsockets|civetweb|mongoose|libnice|webrtc|gstreamer|sentry|crashpad|breakpad|firebase|bugsnag|amplitude|mixpanel|segmentio'
  hits=$(grep -E '^[[:space:]]*url[[:space:]]*=' "$root/.gitmodules" | grep -iE "$banned" || true)
  if [ -n "$hits" ]; then
    echo "$hits"
    echo "::error::A networking, TLS, analytics or crash-reporting submodule that was never admitted; libdatachannel and Mbed TLS are the only ones."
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

[ "$fail" -eq 0 ] && echo "network gate: the submodules are the reviewed ones"
exit "$fail"

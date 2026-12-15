#!/usr/bin/env bash
# Prints the release number N for a commit: pre-release N is versionName <base>.N, tag apk-v<base>.N.
#
#   tools/release-number.sh <base> <sha> reserve   merge-release.yml: highest existing N + 1
#   tools/release-number.sh <base> <sha> fresh [floor]
#                                                  release.yml: a new N above every existing one and at
#                                                  least floor, even when the commit already has one,
#                                                  since Play refuses a versionCode it has seen;
#                                                  also tags apk-v<base>.N-play in the same push
#   tools/release-number.sh <base> <sha>           the N this commit shipped as; fails when it never
#                                                  shipped, since any other number could repeat a versionCode
#
# Reserving pushes a lightweight tag before the build, and a push onto an existing tag fails, so two
# runs racing for the same N cannot both get it: the loser takes the next number. A re-run of the same
# commit gets the highest N already reserved for it, except a Play release's N (marked -play), which
# reserve never hands out: merge-release.yml would publish a debug pre-release under the Play version
# name, or delete the tag when its build fails. Needs push access to origin; authentication is
# supplied by the caller (tools/ci-git-auth.sh).
set -euo pipefail
base=$1 sha=$2 mode=${3:-} floor=${4:-0}
[[ "$sha" =~ ^[0-9a-f]{40}$ ]] || { echo "::error::$sha is not a full commit SHA" >&2; exit 1; }
[[ "$floor" =~ ^[0-9]+$ ]] || { echo "::error::floor '$floor' is not a number" >&2; exit 1; }

# Read the remote, not the local tag cache or the release count: releases may be deleted, other
# version bases may exist, and a failed run may have left a reserved tag without a release.
prefix="refs/tags/apk-v$base."
mine=0
max=0
owned=()
play=" "
# Listed first, on its own: a failed listing must stop the run, not read as "no tags yet" and hand out 1.
tags=$(git ls-remote --tags origin "refs/tags/apk-v$base.*")
while read -r object ref; do
  [ -n "$ref" ] || continue
  [[ "$ref" == "$prefix"* ]] || continue
  suffix=${ref#"$prefix"}
  if [[ "$suffix" =~ ^([0-9]+)-play$ ]]; then play+="$((10#${BASH_REMATCH[1]})) "; continue; fi
  [[ "$suffix" =~ ^[0-9]+$ ]] || continue
  n=$((10#$suffix))
  if [ "$n" -gt "$max" ]; then max=$n; fi
  if [ "$object" = "$sha" ]; then owned+=("$n"); fi
done <<< "$tags"
for n in ${owned[@]+"${owned[@]}"}; do
  if [ "$mode" = reserve ] && [[ "$play" == *" $n "* ]]; then continue; fi
  if [ "$n" -gt "$mine" ]; then mine=$n; fi
done

if [ "$mine" -gt 0 ] && [ "$mode" != fresh ]; then
  echo "$mine"
  exit 0
fi

if [ "$mode" != reserve ] && [ "$mode" != fresh ]; then
  # No guess: the latest number belongs to another commit, and Play refuses a versionCode it
  # has already been sent.
  echo "::error::$sha has no apk-v$base.N tag, so it has no release number. Run merge-release.yml on this commit first." >&2
  exit 1
fi

n=$((max + 1))
if [ "$mode" = fresh ] && [ "$n" -lt "$floor" ]; then n=$floor; fi
refusal=
for _ in $(seq 50); do
  refs=("$sha:refs/tags/apk-v$base.$n")
  if [ "$mode" = fresh ]; then refs+=("$sha:refs/tags/apk-v$base.$n-play"); fi
  if refusal=$(git push --quiet --atomic origin "${refs[@]}" 2>&1); then
    echo "$n"
    exit 0
  fi
  n=$((n + 1))
done
echo "::error::Could not reserve a release number for $sha (tried up to $n)." >&2
# A taken number says "already exists"; anything else here is why no number could be had.
printf 'The last push was refused with:\n%s\n' "$refusal" >&2
exit 1

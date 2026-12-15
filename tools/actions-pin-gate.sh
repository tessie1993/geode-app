#!/usr/bin/env bash
# Fails when a `uses:` in .github/workflows or .github/actions is not pinned to a full 40-hex commit SHA (#880).
# A tag or branch is mutable: a moved or compromised one would run in a job that can write to the
# repo. Local actions and reusable workflows (`./...`) are exempt. Dependabot keeps the pins fresh.
#
# Usage: tools/actions-pin-gate.sh [repo-root]. There is deliberately no override: pin the action.
set -euo pipefail

root=${1:-.}
cd "$root"

[ -d .github/workflows ] || { echo "::error::$PWD has no .github/workflows: nothing was checked."; exit 1; }

# Every way YAML can spell the key (quoted, in a flow map, a space before the colon) is found; only
# the plain `uses: owner/repo@<sha>  # vX` line is accepted, so the other spellings fail too.
dirs=(.github/workflows)
[ -d .github/actions ] && dirs+=(.github/actions)
hits=$(grep -rnE "(^|[[:space:]{,-])[\"']?uses[\"']?[[:space:]]*:" --include='*.yml' --include='*.yaml' "${dirs[@]}" \
    | grep -vE '^[^:]+:[0-9]+:[[:space:]]*#' \
    | grep -vE '^[^:]+:[0-9]+:[[:space:]]*(-[[:space:]]+)?uses:[[:space:]]*"?\./' \
    | grep -vE '^[^:]+:[0-9]+:[[:space:]]*(-[[:space:]]+)?uses:[[:space:]]*"?[^[:space:]@"]+@[0-9a-f]{40}"?([[:space:]]+#.*)?$' || true)

if [ -n "$hits" ]; then
    echo "::error title=Unpinned action::A uses: in .github/workflows or .github/actions is not pinned to a full 40-character commit SHA. Pin it and keep the version in a trailing comment."
    printf '%s\n' "$hits"
    exit 1
fi
echo "Actions pin gate passed: every uses: is a full commit SHA."

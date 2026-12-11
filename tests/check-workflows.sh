#!/usr/bin/env bash
# Tests of scripts/check-workflows.sh: the repository's workflows pass, and each kind of fault in a
# copy of one is refused (an action pinned by tag, a pin without its version, another secret,
# write permissions at the top).
#
#   tests/check-workflows.sh
set -euo pipefail

repo=$(cd "$(dirname "$0")/.." && pwd)
check="$repo/scripts/check-workflows.sh"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

bash "$check" "$repo/.github/workflows" >/dev/null

refused() {
  local name=$1 from=$2 to=$3
  rm -f "$work"/*.yml
  sed "s|$from|$to|" "$repo/.github/workflows/ci.yml" >"$work/ci.yml"
  if cmp -s "$work/ci.yml" "$repo/.github/workflows/ci.yml"; then echo "test $name: nothing replaced" >&2; exit 1; fi
  if bash "$check" "$work" >/dev/null 2>&1; then echo "test $name: not refused" >&2; exit 1; fi
}
refused "tag pin" "actions/checkout@[0-9a-f]*" "actions/checkout@v7"
refused "no version comment" " # v7.0.1" ""
refused "other secret" "just ci" "echo \${{ secrets.OTHER }}"
refused "write at the top" "contents: read" "contents: write"
echo "check-workflows: 5 cases pass"

#!/usr/bin/env bash
# GUI goldens of Moonie-AppBar, drawn by build/capture (`just capture-tool` first).
#
#   scripts/goldens.sh write <goldens>       draw every screen into <goldens>
#   scripts/goldens.sh check <goldens>       draw into build/, fail on any byte that differs,
#                                            on a missing screen or on a stale golden
#   scripts/goldens.sh stability <goldens>   draw twice into build/ and compare the two runs
#
# Folders are emptied and refilled in place, never deleted and recreated (SMB share rule).
set -euo pipefail

mode=${1:?usage: goldens.sh write|check|stability <goldens folder>}
goldens=${2:?usage: goldens.sh write|check|stability <goldens folder>}
repo=$(cd "$(dirname "$0")/.." && pwd)
capture="$repo/build/capture"

fresh() {
  mkdir -p "$1"
  find "$1" -maxdepth 1 -name '*.png' -delete
  "$capture" "$1"
}

same() {
  local a=$1 b=$2 failed=0
  for file in "$a"/*.png; do
    name=$(basename "$file")
    if [ ! -f "$b/$name" ]; then echo "missing in $b: $name" >&2; failed=1
    elif ! cmp -s "$file" "$b/$name"; then echo "differs: $name" >&2; failed=1
    fi
  done
  for file in "$b"/*.png; do
    [ -f "$a/$(basename "$file")" ] || { echo "missing in $a: $(basename "$file")" >&2; failed=1; }
  done
  return $failed
}

case $mode in
  write)
    fresh "$goldens"
    echo "goldens written to $goldens: look at them before committing" ;;
  check)
    fresh "$repo/build/goldens"
    same "$goldens" "$repo/build/goldens" && echo "goldens match" ;;
  stability)
    fresh "$repo/build/goldens-a"
    fresh "$repo/build/goldens-b"
    same "$repo/build/goldens-a" "$repo/build/goldens-b" && echo "two runs, same bytes" ;;
  *)
    echo "usage: goldens.sh write|check|stability <goldens folder>" >&2
    exit 2 ;;
esac

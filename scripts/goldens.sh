#!/usr/bin/env bash
# GUI goldens of Moonie-AppBar, drawn by build/capture (`just capture-tool` first).
#
#   scripts/goldens.sh write <goldens>       draw every screen into <goldens> and record the macOS they were
#                                            drawn on in <goldens>/MACOS_VERSION
#   scripts/goldens.sh check <goldens>       draw into build/, fail on any byte that differs,
#                                            on a missing screen or on a stale golden
#   scripts/goldens.sh stability <goldens>   draw twice into build/ and compare the two runs
#
# Native AppKit rendering changes between macOS versions, and the hosted CI runner is the reference machine
# (decision register). So `check` compares only on the macOS build the goldens were drawn on; elsewhere it says so
# and passes, unless GOLDENS_REQUIRED=1 (set by the hosted CI), where a different macOS fails.
#
# GOLDENS_CAPTURE and GOLDENS_WORK replace the capture tool and the build/ scratch folder (tests only).
# Folders are emptied and refilled in place, never deleted and recreated (SMB share rule).
set -euo pipefail

mode=${1:?usage: goldens.sh write|check|stability <goldens folder>}
goldens=${2:?usage: goldens.sh write|check|stability <goldens folder>}
repo=$(cd "$(dirname "$0")/.." && pwd)
capture=${GOLDENS_CAPTURE:-$repo/build/capture}
work=${GOLDENS_WORK:-$repo/build}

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

# The running macOS, as recorded in MACOS_VERSION: "<product version> <build version>", e.g. "26.6.2 25G83"
this_macos() {
  echo "$(sw_vers -productVersion) $(sw_vers -buildVersion)"
}

# "26.6.2 25G83" -> "macOS 26.6.2 (build 25G83)"
describe() {
  local product=${1%% *} build=${1#* }
  echo "macOS $product (build $build)"
}

case $mode in
  write)
    fresh "$goldens"
    this_macos >"$goldens/MACOS_VERSION"
    echo "goldens written to $goldens on $(describe "$(this_macos)"): look at them before committing" ;;
  check)
    current=$(this_macos)
    recorded=$(head -n 1 "$goldens/MACOS_VERSION" 2>/dev/null || true)
    if [ "$recorded" != "$current" ]; then
      if [ -n "$recorded" ]; then from="goldens were captured on $(describe "$recorded")"
      else from="goldens carry no $goldens/MACOS_VERSION"
      fi
      if [ "${GOLDENS_REQUIRED:-0}" = 1 ]; then
        echo "$from; this is $(describe "$current"): regenerate them on the runner with the goldens workflow (Actions > goldens > Run workflow), download its artifact into $goldens, look at the images and commit" >&2
        exit 1
      fi
      echo "$from; this is $(describe "$current"): comparison skipped, the hosted CI is the reference"
      exit 0
    fi
    fresh "$work/goldens"
    same "$goldens" "$work/goldens" && echo "goldens match ($(describe "$current"))" ;;
  stability)
    fresh "$work/goldens-a"
    fresh "$work/goldens-b"
    same "$work/goldens-a" "$work/goldens-b" && echo "two runs, same bytes" ;;
  *)
    echo "usage: goldens.sh write|check|stability <goldens folder>" >&2
    exit 2 ;;
esac

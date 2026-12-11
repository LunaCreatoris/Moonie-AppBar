#!/usr/bin/env bash
# Tests of scripts/goldens.sh, with a fake capture tool and a fake sw_vers: `write` records the macOS the goldens
# were drawn on; `check` compares byte for byte on any build of that macOS major.minor (patch and build may differ),
# skips (and passes) on another major.minor, and fails there when GOLDENS_REQUIRED=1; the hosted CI sets that flag
# and the goldens workflow does not.
#
#   tests/goldens.sh
set -euo pipefail

repo=$(cd "$(dirname "$0")/.." && pwd)
goldens_sh="$repo/scripts/goldens.sh"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

mkdir -p "$work/bin" "$work/goldens" "$work/build"
# Fake sw_vers: the macOS named by FAKE_PRODUCT and FAKE_BUILD
cat >"$work/bin/sw_vers" <<'FAKE'
#!/usr/bin/env bash
case $1 in -productVersion) echo "$FAKE_PRODUCT" ;; -buildVersion) echo "$FAKE_BUILD" ;; *) exit 2 ;; esac
FAKE
# Fake capture tool: two screens, the second one's bytes set by FAKE_SCREEN
cat >"$work/bin/capture" <<'FAKE'
#!/usr/bin/env bash
printf 'one' >"$1/one.png"
printf '%s' "${FAKE_SCREEN:-two}" >"$1/two.png"
FAKE
chmod +x "$work/bin/sw_vers" "$work/bin/capture"

export PATH="$work/bin:$PATH" GOLDENS_CAPTURE="$work/bin/capture" GOLDENS_WORK="$work/build"
export FAKE_PRODUCT=26.7.1 FAKE_BUILD=25H10 FAKE_SCREEN=two
unset GOLDENS_REQUIRED

cases=0
expect() {
  local name=$1 status=$2 text=$3 output got=0
  shift 3
  output=$("$@" 2>&1) || got=$?
  if [ "$got" != "$status" ]; then echo "test $name: exit $got, expected $status: $output" >&2; exit 1; fi
  case $output in *"$text"*) ;; *) echo "test $name: output lacks \"$text\": $output" >&2; exit 1 ;; esac
  cases=$((cases + 1))
}

expect "write" 0 "written to" bash "$goldens_sh" write "$work/goldens"
[ "$(cat "$work/goldens/MACOS_VERSION")" = "26.7.1 25H10" ] || { echo "test write: MACOS_VERSION is wrong" >&2; exit 1; }
[ -f "$work/goldens/one.png" ] && [ -f "$work/goldens/two.png" ] || { echo "test write: screens missing" >&2; exit 1; }

expect "same macOS, same bytes" 0 "goldens match on macOS 26.7 (this is macOS 26.7.1 (build 25H10)" \
  bash "$goldens_sh" check "$work/goldens"
GOLDENS_REQUIRED=1 expect "required, same macOS" 0 "goldens match" bash "$goldens_sh" check "$work/goldens"
FAKE_SCREEN=changed expect "same macOS, a byte differs" 1 "differs: two.png" bash "$goldens_sh" check "$work/goldens"
mv "$work/goldens/two.png" "$work/goldens/two.bak"
expect "same macOS, a golden missing" 1 "missing in $work/goldens: two.png" bash "$goldens_sh" check "$work/goldens"
mv "$work/goldens/two.bak" "$work/goldens/two.png"

# Same major.minor, another patch or build: compared, with the same strictness
FAKE_BUILD=25H20 GOLDENS_REQUIRED=1 expect "required, same version, other build" 0 \
  "goldens match on macOS 26.7 (this is macOS 26.7.1 (build 25H20); captured on macOS 26.7.1 (build 25H10))" \
  bash "$goldens_sh" check "$work/goldens"
FAKE_PRODUCT=26.7.3 FAKE_BUILD=25H42 GOLDENS_REQUIRED=1 expect "required, other patch" 0 \
  "goldens match on macOS 26.7 (this is macOS 26.7.3 (build 25H42)" bash "$goldens_sh" check "$work/goldens"
FAKE_PRODUCT=26.7 FAKE_BUILD=25H01 expect "other patch, no patch number" 0 "goldens match on macOS 26.7" \
  bash "$goldens_sh" check "$work/goldens"
FAKE_PRODUCT=26.7.3 FAKE_BUILD=25H42 FAKE_SCREEN=changed expect "other patch, a byte differs" 1 "differs: two.png" \
  bash "$goldens_sh" check "$work/goldens"
FAKE_PRODUCT=26.7.3 FAKE_BUILD=25H42 FAKE_SCREEN=changed GOLDENS_REQUIRED=1 \
  expect "required, other patch, a byte differs" 1 "differs: two.png" bash "$goldens_sh" check "$work/goldens"

# Another major.minor: skipped and passed, even when the bytes differ, unless the hosted CI requires the comparison
skip="goldens were captured on macOS 26.7.1 (build 25H10); this is macOS 26.6.2 (build 25G83): comparison skipped (goldens compare on macOS 26.7 only), the hosted CI is the reference"
FAKE_PRODUCT=26.6.2 FAKE_BUILD=25G83 FAKE_SCREEN=changed expect "other minor" 0 "$skip" bash "$goldens_sh" check "$work/goldens"
FAKE_PRODUCT=27.7.1 FAKE_BUILD=26A10 expect "other major, same minor" 0 "comparison skipped" \
  bash "$goldens_sh" check "$work/goldens"
FAKE_PRODUCT=26.70.1 FAKE_BUILD=25Z10 expect "minor that only shares a prefix" 0 "comparison skipped" \
  bash "$goldens_sh" check "$work/goldens"
FAKE_PRODUCT=26.6.2 FAKE_BUILD=25G83 GOLDENS_REQUIRED=1 \
  expect "required, other minor" 1 "this is macOS 26.6.2 (build 25G83): regenerate them on the runner with the goldens workflow" \
  bash "$goldens_sh" check "$work/goldens"
FAKE_PRODUCT=26.8 FAKE_BUILD=25J10 GOLDENS_REQUIRED=1 expect "required, next minor" 1 "regenerate them on the runner" \
  bash "$goldens_sh" check "$work/goldens"

# No recorded macOS: skipped locally, a failure on the hosted CI
rm "$work/goldens/MACOS_VERSION"
expect "no version file" 0 "goldens carry no $work/goldens/MACOS_VERSION; this is macOS 26.7.1 (build 25H10): comparison skipped" \
  bash "$goldens_sh" check "$work/goldens"
GOLDENS_REQUIRED=1 expect "required, no version file" 1 "regenerate them on the runner" bash "$goldens_sh" check "$work/goldens"

expect "stability" 0 "two runs, same bytes" bash "$goldens_sh" stability "$work/goldens"

# The hosted gate requires the comparison; the workflow that draws the goldens runs on the same runner image
grep -Eq '^ +GOLDENS_REQUIRED: "1"$' "$repo/.github/workflows/ci.yml" \
  || { echo "test ci.yml: GOLDENS_REQUIRED=1 not set" >&2; exit 1; }
if grep -q GOLDENS_REQUIRED "$repo/.github/workflows/goldens.yml"; then
  echo "test goldens.yml: must not require the comparison" >&2; exit 1
fi
[ "$(grep -h 'runs-on:' "$repo/.github/workflows/ci.yml")" = "$(grep -h 'runs-on:' "$repo/.github/workflows/goldens.yml")" ] \
  || { echo "test goldens.yml: not on the runner image of ci.yml" >&2; exit 1; }
cases=$((cases + 3))

echo "goldens: $cases cases pass"

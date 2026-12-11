#!/usr/bin/env bash
# Download the linters `just lint` runs, pinned by version and SHA-256, into a folder (build/tools):
# ShellCheck for the scripts, actionlint for the GitHub Actions workflows. The same binaries on a
# workstation and on the hosted runner; a download whose checksum differs is refused.
#
#   scripts/lint-tools.sh <folder>
set -euo pipefail

out=${1:?usage: lint-tools.sh <folder>}
shellcheck_version=0.11.0
actionlint_version=1.7.12
case $(uname -m) in
  arm64)
    shellcheck_arch=aarch64 actionlint_arch=arm64
    shellcheck_sha=339b930feb1ea764467013cc1f72d09cd6b869ebf1013296ba9055ab2ffbd26f
    actionlint_sha=aba9ced2dee8d27fecca3dc7feb1a7f9a52caefa1eb46f3271ea66b6e0e6953f ;;
  x86_64)
    shellcheck_arch=x86_64 actionlint_arch=amd64
    shellcheck_sha=c2c15e08df0e8fbc374c335b230a7ee958c313fa5714817a59aa59f1aa594f51
    actionlint_sha=5b44c3bc2255115c9b69e30efc0fecdf498fdb63c5d58e17084fd5f16324c644 ;;
  *)
    echo "lint-tools: no pinned linters for $(uname -m)" >&2
    exit 1 ;;
esac
stamp="shellcheck $shellcheck_version, actionlint $actionlint_version, $(uname -m)"
if [ -x "$out/shellcheck" ] && [ -x "$out/actionlint" ] && [ "$(cat "$out/versions" 2>/dev/null)" = "$stamp" ]; then
  exit 0
fi

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
fetch() {
  local url=$1 sha=$2 file
  file="$work/$(basename "$url")"
  curl -fsSL --retry 3 -o "$file" "$url"
  echo "$sha  $file" | /usr/bin/shasum -a 256 -c - >/dev/null \
    || { echo "lint-tools: $(basename "$url") does not match its pinned SHA-256" >&2; exit 1; }
  tar -xzf "$file" -C "$work"
}
fetch "https://github.com/koalaman/shellcheck/releases/download/v$shellcheck_version/shellcheck-v$shellcheck_version.darwin.$shellcheck_arch.tar.gz" "$shellcheck_sha"
fetch "https://github.com/rhysd/actionlint/releases/download/v$actionlint_version/actionlint_${actionlint_version}_darwin_$actionlint_arch.tar.gz" "$actionlint_sha"
mkdir -p "$out"
cp "$work/shellcheck-v$shellcheck_version/shellcheck" "$out/shellcheck"
cp "$work/actionlint" "$out/actionlint"
chmod 755 "$out/shellcheck" "$out/actionlint"
echo "$stamp" >"$out/versions"
echo "linters ready in $out: $stamp"

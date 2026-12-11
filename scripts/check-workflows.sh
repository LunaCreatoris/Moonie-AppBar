#!/usr/bin/env bash
# What actionlint does not check in the GitHub Actions workflows: every third-party action is pinned
# by its full commit with its version in a comment, every workflow starts with no or read-only
# permissions, and GITHUB_TOKEN is the only secret.
#
#   scripts/check-workflows.sh [workflows folder]
set -euo pipefail

dir=${1:-.github/workflows}
failed=0
for file in "$dir"/*.yml; do
  while IFS= read -r line; do
    echo "$line" | grep -Eq '^ *(- )?uses: \./' && continue
    if ! echo "$line" | grep -Eq '^ *(- )?uses: [A-Za-z0-9_.-]+/[A-Za-z0-9_./-]+@[0-9a-f]{40} # v[0-9]+(\.[0-9]+)*$'; then
      echo "$file: not pinned by full commit with its version: $line" >&2
      failed=1
    fi
  done < <(grep -E '^ *(- )?uses: ' "$file" || true)
  if grep -Eo 'secrets\.[A-Za-z0-9_]+' "$file" | grep -vx 'secrets.GITHUB_TOKEN' >/dev/null; then
    echo "$file: uses a secret other than GITHUB_TOKEN" >&2
    failed=1
  fi
  top=$(awk '/^permissions:/ { found = 1; text = $0; next } found && /^  / { text = text "|" $0; next } found { exit } END { print text }' "$file")
  if [ "$top" != "permissions: {}" ] && [ "$top" != "permissions:|  contents: read" ]; then
    echo "$file: the workflow must start with no permissions, or contents: read only" >&2
    failed=1
  fi
done
[ $failed -eq 0 ] && echo "workflows pinned, least privilege, GITHUB_TOKEN only"
exit $failed

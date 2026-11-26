#!/usr/bin/env bash
# Refuse private details in the tracked files before anything is published: the words of a
# local list (PRIVATE_WORDS_FILE, one per line, never committed and never printed), private
# network addresses and e-mail addresses. Prints only the files and line numbers that match.
#
#   PRIVATE_WORDS_FILE=<list> scripts/privacy-check.sh
set -euo pipefail

words=${PRIVATE_WORDS_FILE:?set PRIVATE_WORDS_FILE to the local list of private words}
repo=$(cd "$(dirname "$0")/.." && pwd)
cd "$repo"
found=0
while IFS= read -r file; do
  case $file in *.png | *.icns) continue ;; esac
  if grep -n -i -F -f "$words" -- "$file" >/dev/null 2>&1; then
    echo "private word in $file (line $(grep -n -i -F -f "$words" -- "$file" | head -1 | cut -d: -f1))" >&2
    found=1
  fi
  if grep -n -E '(^|[^0-9])(10|192\.168|172\.(1[6-9]|2[0-9]|3[01]))\.[0-9]+\.[0-9]+' -- "$file" >/dev/null 2>&1; then
    echo "private address in $file" >&2
    found=1
  fi
  if grep -n -E '[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}' -- "$file" | grep -v -E 'users\.noreply\.github\.com|@example\.' >/dev/null 2>&1; then
    echo "e-mail address in $file" >&2
    found=1
  fi
done < <(git ls-files)
[ $found -eq 0 ] && echo "no private detail in the tracked files"
exit $found

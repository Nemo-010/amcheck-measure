#!/usr/bin/env bash
# Write the SIZE and REQUIRES fields of one app file.
# Usage: write-app-fields.sh <app-file> [--size VALUE] [--requires WORDS]
#   --size VALUE     "N" or "N M" (download, install bytes). Replaces any SIZE line.
#   --requires WORDS space-separated REQUIRES words. Replaces any REQUIRES line.
#                    An empty WORDS removes the line: measured and nothing needed.
# A field whose flag is absent is left as it is.
# New lines go after the last "# KEY:" header line, SIZE before REQUIRES, the
# order pla-site-tool writes them in. Writes through a temp file and renames it.
set -euo pipefail

if [ "$#" -lt 1 ]; then
  echo "usage: write-app-fields.sh <app-file> [--size VALUE] [--requires WORDS]" >&2
  exit 2
fi
file=$1; shift
has_size=no has_req=no size="" req=""
while [ "$#" -gt 0 ]; do
  case "$1" in
    --size) has_size=yes; size=${2-}; shift 2 ;;
    --requires) has_req=yes; req=${2-}; shift 2 ;;
    *) echo "write-app-fields: unknown argument $1" >&2; exit 2 ;;
  esac
done
[ -f "$file" ] || { echo "write-app-fields: no file $file" >&2; exit 1; }

tmp=$(mktemp "${file}.XXXXXX")
trap 'rm -f "$tmp" "$tmp.rem"' EXIT

# drop the lines being replaced
pattern=""
[ "$has_size" = yes ] && pattern="^# SIZE: "
if [ "$has_req" = yes ]; then pattern="${pattern:+$pattern|}^# REQUIRES: "; fi
if [ -n "$pattern" ]; then
  grep -vE "$pattern" "$file" > "$tmp.rem" || true
else
  cp "$file" "$tmp.rem"
fi

last=$(grep -nE '^# [A-Z][A-Z_]*: ' "$tmp.rem" | tail -1 | cut -d: -f1 || true)
if [ -z "$last" ]; then
  echo "write-app-fields: $file has no '# KEY:' header line to insert after" >&2
  exit 3
fi

# SIZE goes before an existing REQUIRES line (hand-set or from an earlier run), so the order holds
split=$last
if [ "$has_size" = yes ] && [ -n "$size" ]; then
  req_at=$(grep -nE '^# REQUIRES: ' "$tmp.rem" | head -n 1 | cut -d: -f1 || true)
  if [ -n "$req_at" ]; then split=$((req_at - 1)); fi
fi
{
  head -n "$split" "$tmp.rem"
  [ "$has_size" = yes ] && [ -n "$size" ] && printf '# SIZE: %s\n' "$size"
  [ "$has_req" = yes ] && [ -n "$req" ] && printf '# REQUIRES: %s\n' "$req"
  tail -n +"$((split + 1))" "$tmp.rem"
} > "$tmp"

mv "$tmp" "$file"
trap - EXIT
rm -f "$tmp.rem"

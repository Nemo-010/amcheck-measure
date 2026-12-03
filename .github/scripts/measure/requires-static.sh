#!/usr/bin/env bash
# Static check, run inside the minimal base container.
# Usage: requires-static.sh <tree> <app> <work-dir>
# Prints each missing soname once, sorted. Exit 0 on success, 1 on bad input.
#   - AppImage: extract into <work-dir> first, then check the extracted tree.
#   - otherwise: check the executables in <tree>.
# Bundled libraries are on LD_LIBRARY_PATH, so a soname that the app ships
# is not reported.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=lib-main.sh
. "$here/lib-main.sh"

if [ "$#" -ne 3 ]; then
  echo "usage: requires-static.sh <tree> <app> <work-dir>" >&2
  exit 2
fi
tree=$1 app=$2 work=$3
[ -d "$tree" ] || { echo "requires-static: no tree $tree" >&2; exit 1; }
mkdir -p "$work" || exit 1

main=$(find_main "$tree" "$app") || { echo "requires-static: no main file for $app" >&2; exit 1; }
root=$tree
if is_appimage "$main"; then
  (cd "$work" && "$main" --appimage-extract >/dev/null 2>&1) || {
    echo "requires-static: --appimage-extract failed for $main" >&2
    exit 1
  }
  root="$work/squashfs-root"
fi

libdirs=$(find "$root" -type f -name '*.so*' -printf '%h\n' 2>/dev/null | sort -u | paste -sd: -)

exes=$(find "$root" -type f -perm -u+x 2>/dev/null | sort)
{
  while IFS= read -r exe; do
    [ -n "$exe" ] || continue
    is_elf "$exe" || continue
    LD_LIBRARY_PATH="$libdirs" ldd "$exe" 2>/dev/null | awk '/=> not found/ {print $1}'
  done <<< "$exes"
} | sort -u

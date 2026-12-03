#!/usr/bin/env bash
# Pass-through wrapper for wget and curl. The sweep installs it over
# /usr/bin/wget and /usr/bin/curl on the disposable runner, and keeps the
# real binaries in /var/lib/am-measure/bin. It has to sit in /usr/bin: AM runs
# install scripts with `sudo ./script`, and sudo resets PATH to secure_path,
# so a PATH entry would be dropped. sudo also clears most environment
# variables, so the log path is a fixed file, not an environment variable.
#
# After each call it records every regular file the call wrote in the
# current directory and newer than the call's start, as
#   <bytes><TAB><path><TAB><tool>
# appended to the log. Files written elsewhere (-O into another directory)
# are not recorded; AM install scripts write into their tmp dir.
#
# MEASURE_REAL and MEASURE_DLOG override the fixed paths. They are for the
# tests only; sudo removes them in real runs.
set -uo pipefail

tool=$(basename "$0")
real="${MEASURE_REAL:-/var/lib/am-measure/bin/$tool}"
log="${MEASURE_DLOG:-/var/lib/am-measure/dlog}"
if [ ! -x "$real" ]; then
  echo "download-shim: $real not found" >&2
  exit 127
fi

marker=$(mktemp "${RUNNER_TEMP:-/tmp}/dl-marker.XXXXXX") || exit 1
touch "$marker"
"$real" "$@"
rc=$?

if [ -n "$log" ]; then
  find . -maxdepth 1 -type f -cnewer "$marker" -print0 |
    while IFS= read -r -d '' f; do
      printf '%s\t%s\t%s\n' "$(stat -c %s -- "$f")" "$f" "$tool" >> "$log"
    done
fi
rm -f "$marker"
exit "$rc"

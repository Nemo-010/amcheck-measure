#!/usr/bin/env bash
# One launch of an extracted AppImage, run inside the GL container with Xvfb on DISPLAY.
# Usage: launch-once.sh <root> <seconds>
# Runs <root>/AppRun, samples after <seconds>, and prints two lines on stdout:
#   launched=<yes|no> loader_error=<yes|no> missing=<soname|->
#   opengl=<v> vulkan=<v> opengl_missing=<soname|-> vulkan_missing=<soname|->
# v is yes, no, needs_libraries_from_host or unknown. The rules are those of
# probe-inside.sh: a GL verdict needs a mapped libGL/libEGL/libGLX/libGLESv2, a Vulkan
# verdict needs libvulkan.so.1 and libvulkan_lvp (lavapipe loads at instance creation).
# The launch stderr goes to stderr (first lines) as evidence.
set -uo pipefail
if [ "$#" -ne 2 ]; then
  echo "usage: launch-once.sh <root> <seconds>" >&2
  exit 2
fi
root=$1 secs=$2
[ -x "$root/AppRun" ] || { echo "launch-once: no executable $root/AppRun" >&2; exit 1; }

err=$(mktemp)
APPDIR="$root" "$root/AppRun" >/dev/null 2>"$err" </dev/null &
top=$!

# every process whose ancestor chain reaches the top process
descendants() {
  local queue="$1" seen="" p s c ppid
  while [ -n "$queue" ]; do
    set -- $queue
    p=$1; shift; queue="$*"
    seen="$seen $p"
    for s in /proc/[0-9]*/stat; do
      c=${s#/proc/}; c=${c%/stat}
      ppid=$(sed 's/.*) //' "$s" 2>/dev/null | awk '{print $2}')
      if [ "$ppid" = "$p" ]; then queue="$queue $c"; fi
    done
  done
  echo $seen
}

sleep "$secs"
pids=$(descendants "$top")
alive=no
for p in $pids; do [ -d "/proc/$p" ] && alive=yes; done

loader_error=no
if grep -qE 'error while loading shared libraries|cannot open shared object file' "$err"; then loader_error=yes; fi
missing=$({ sed -n 's/.*error while loading shared libraries: \([^:]*\):.*/\1/p' "$err"
            sed -n 's/^\(lib[^:[:space:]]*\): cannot open shared object file.*/\1/p' "$err"; } | head -n 1)
missing=${missing:--}

libs=""
for p in $pids; do
  [ -r "/proc/$p/maps" ] || continue
  libs="$libs $(awk '{print $6}' "/proc/$p/maps" 2>/dev/null | grep '\.so' | xargs -r -n1 basename 2>/dev/null)"
done
libs=$(printf '%s\n' $libs | sort -u | paste -sd' ' -)

launched=yes
if [ "$alive" = no ] || [ "$loader_error" = yes ]; then launched=no; fi

has() { printf '%s\n' $libs | grep -qE "$1"; }
gv=unknown vv=unknown
if [ "$launched" = yes ]; then
  if has '^libGL\.so\.1(\.|$)|^libEGL\.so|^libGLX|^libGLESv2\.so'; then gv=yes; else gv=no; fi
  if has '^libvulkan\.so\.1(\.|$)' && has '^libvulkan_lvp\.so'; then vv=yes; else vv=no; fi
elif [ "$loader_error" = yes ]; then
  gv=needs_libraries_from_host vv=needs_libraries_from_host
fi
gm=-; vm=-
[ "$gv" = needs_libraries_from_host ] && gm=$missing
[ "$vv" = needs_libraries_from_host ] && vm=$missing

echo "launched=$launched loader_error=$loader_error missing=$missing"
echo "opengl=$gv vulkan=$vv opengl_missing=$gm vulkan_missing=$vm"
[ "$launched" = no ] && head -n 5 "$err" >&2
for p in $pids; do kill "$p" 2>/dev/null; done
sleep 1
for p in $pids; do kill -9 "$p" 2>/dev/null; done
wait "$top" 2>/dev/null
rm -f "$err"

#!/usr/bin/env bash
# Turn one app's measurements into site fields. Sourced, not run.
#
#   size_field <sizes-line>
#     "<app> dload=N install=X|- ..." -> "N" or "N X" (SIZE value, bytes).
#     Prints nothing when dload is 0 (no download was logged).
#
#   requires_words <raw-sonames-file> <probe-line> [fuse2] [ldd-missing]
#     Prints the REQUIRES words, space separated, features first:
#       OpenGL   when the probe says opengl=yes
#       Vulkan   when the probe says vulkan=yes
#       FUSE2    when fuse2=yes (fuse-check.sh: the AppImage needs libfuse.so.2)
#       then one entry per remaining soname (soname-name.sh rule).
#     A libfuse.so.* soname is dropped when FUSE2 is listed.
#     The Host_Libraries marker adds its entry only when that entry is not
#     already listed (the same soname can be in both places).
#     A soname the probe already covers is dropped: libGL/libEGL/libGLX/
#     libGLESv2 when opengl=yes, libvulkan.so.* when vulkan=yes.
#     Prints nothing when the list is empty.

_field_value() {  # _field_value <key> <record>
  local rec=$2 kv
  for kv in $rec; do
    case "$kv" in "$1="*) printf '%s\n' "${kv#"$1="}"; return 0 ;; esac
  done
  return 1
}

size_field() {
  local rec=$1 dload install
  dload=$(_field_value dload "$rec") || return 1
  install=$(_field_value install "$rec") || install="-"
  if [ "$dload" = 0 ] || [ -z "$dload" ]; then return 0; fi
  if [ "$install" = "-" ] || [ -z "$install" ]; then
    printf '%s\n' "$dload"
  else
    printf '%s %s\n' "$dload" "$install"
  fi
}

requires_words() {  # requires_words <raw-file> <probe-line>
  local raw=$1 probe=$2 fuse=${3:-no} ldd_missing=${4:-no} here
  here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
  local gl vk words="" s entry
  gl=$(_field_value opengl "$probe" || echo unknown)
  vk=$(_field_value vulkan "$probe" || echo unknown)
  [ "$gl" = yes ] && words="OpenGL"
  [ "$vk" = yes ] && words="${words:+$words }Vulkan"
  [ "$fuse" = yes ] && words="${words:+$words }FUSE2"
  # Host_Libraries: the app needs libraries from the host. That is an ldd miss
  # (ldd-missing=yes), or the probe stopping on a library outside its image.
  # A library the runtime check found missing is not a host need: the probe
  # image supplies GL and Vulkan. With a probe stop the marker follows the
  # first library the probe reported (opengl run first, then vulkan), as its
  # entry, e.g. "asound2 Host_Libraries".
  local glm vkm first=""
  glm=$(_field_value opengl_missing "$probe" || echo -)
  vkm=$(_field_value vulkan_missing "$probe" || echo -)
  if [ "$gl" = needs_libraries_from_host ] || [ "$vk" = needs_libraries_from_host ]; then
    if [ "$gl" = needs_libraries_from_host ] && [ "$glm" != - ]; then first=$glm
    elif [ "$vk" = needs_libraries_from_host ] && [ "$vkm" != - ]; then first=$vkm
    fi
  fi
  # the ldd check found missing libraries: the app needs the host
  local host_needed=$ldd_missing
  [ -f "$raw" ] || raw=/dev/null
  while IFS= read -r s; do
    [ -n "$s" ] || continue
    if [ "$gl" = yes ] && printf '%s\n' "$s" | grep -qE '^libGL\.so\.|^libEGL\.so|^libGLX|^libGLESv2\.so'; then continue; fi
    if [ "$vk" = yes ] && printf '%s\n' "$s" | grep -qE '^libvulkan\.so\.'; then continue; fi
    if [ "$fuse" = yes ] && printf '%s\n' "$s" | grep -qE '^libfuse\.so\.'; then continue; fi
    entry=$(bash "$here/soname-name.sh" "$s")
    words="${words:+$words }$entry"
  done < "$raw"
  if [ -n "$first" ]; then
    entry=$(bash "$here/soname-name.sh" "$first")
    # the entry is already listed when the sonames named it: list the marker only
    case " $words " in
      *" $entry "*) words="${words:+$words }Host_Libraries" ;;
      *) words="${words:+$words }$entry Host_Libraries" ;;
    esac
  elif [ "$gl" = needs_libraries_from_host ] || [ "$vk" = needs_libraries_from_host ] || [ "$host_needed" = yes ]; then
    words="${words:+$words }Host_Libraries"
  fi
  printf '%s\n' "$words"
}

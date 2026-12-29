#!/bin/bash
# check-libraries.sh ROOT PROGRAM...: are all libraries and symbol versions that the programs need in ROOT?
# Reads the files only, so it works for programs of any architecture.
root=$1; shift
dirs=("$root"/{,usr/}lib/arm-linux-gnueabihf "$root"/{,usr/}lib)
declare -A seen
queue=("$@"); bad=0

find_library() {
  local dir path
  for dir in "${dirs[@]}"; do
    path="$dir/$1"
    if [ -L "$path" ] && [[ "$(readlink "$path")" == /* ]]; then path="$root$(readlink "$path")"; fi
    [ -e "$path" ] && { echo "$path"; return 0; }
  done
  return 1
}

while [ ${#queue[@]} -gt 0 ]; do
  file=${queue[0]}; queue=("${queue[@]:1}")
  while read -r name; do
    if ! path=$(find_library "$name"); then
      echo "MISSING: $name (needed by ${file#"$root"})"; bad=1; continue
    fi
    # versions of this library that the file asks for
    provided=$(readelf -VW "$path" | sed -n '/^Version definition/,/^$/s/.*Name: //p')
    while read -r version; do
      grep -qxF -- "$version" <<<"$provided" ||
        { echo "WRONG VERSION: $name has no $version (needed by ${file#"$root"})"; bad=1; }
    done < <(readelf -VW "$file" | awk -v lib="$name" '
      /^Version needs/ { on = 1 } !on { next }
      / File: / { for (i = 1; i < NF; i++) if ($i == "File:") cur = $(i + 1); next }
      cur == lib { for (i = 1; i < NF; i++) if ($i == "Name:") v = $(i + 1); if (!/WEAK/) print v }')
    [ -n "${seen[$name]}" ] || { seen[$name]=1; queue+=("$path"); }
  done < <(readelf -dW "$file" 2>/dev/null | sed -n 's/.*(NEEDED).*\[\(.*\)\]/\1/p')
done
echo "${#seen[@]} libraries checked"
exit $bad

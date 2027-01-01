#! /usr/bin/env bash

if [ -n "${GUARD_UTIL_INCLUDED:-}" ]; then
  return
fi

GUARD_UTIL_INCLUDED=1

source "system.sh"

# Return the argument number without leading zeros
function trim_zeros() {
  local num="$1"
  echo $((10#$num)) # make sure to use base 10
}

# Generate and return a random password using pwgen (if installed) or /dev/urandom
function generate_pass() {
  local pass
  local length=64
  
  if is_installed pwgen; then
    pass=$(pwgen --secure "$length" 1)
  else
    pass=$(tr -cd '[:alnum:]' </dev/urandom | head -c"$length")
  fi

  if [ ${#pass} -ne "$length" ]; then
    echo "Something wrong happened - password expected to have $length chars" >&2
    return 1
  fi

  echo "$pass"
}

# Return the recommended dbcache (MiB) for this system: about a quarter of its memory, from 512 to 8192.
# The exact fraction is a bit bigger, as the system reports less memory than its nominal size.
function get_recommended_dbcache() {
  local limit=$(($(get_system_memory) * 2 / 7))
  local dbcache=512
  while [ "$dbcache" -lt 8192 ] && [ $((dbcache * 2)) -le "$limit" ]; do
    dbcache=$((dbcache * 2))
  done
  echo "$dbcache"
}

# Calculate height of box based on the number of lines in the message
function calc_box_height() {
  # local message=${1:-""}
  # local option_count=${2:-0}

  # local lines
  # lines=$(echo "$message" | grep -o '\\n' | wc -l)
  # lines=$((lines + option_count))

  # local height=$((lines * 3 + 5))
  # echo "$height"
  echo 20
}

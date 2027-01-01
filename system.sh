#! /usr/bin/env bash

if [ -n "${GUARD_SYSTEM_INCLUDED:-}" ]; then
  return
fi

GUARD_SYSTEM_INCLUDED=1

# Return the total system memory in mebibytes (MiB).
# Note: A return value of zero indicates that RAM could not be retrieved.
function get_system_memory() {
  local ram_kb
  ram_kb=$(grep MemTotal /proc/meminfo | tr -cd '[:digit:]')
  echo "$((ram_kb / 1024))"
}

# Return the available disk space in gigabytes (GB) for the given directory.
# Note: An empty return value indicates that it could not be retrieved.
function get_available_disk() {
  local directory="$1"
  df --output=avail --block-size=GB "$directory" 2>/dev/null | tr -cd '[:digit:]'
}

# Return whether a command/program is installed or not.
function is_installed() {
  local program="$1"
  command -v "$program" >/dev/null
}

function run_as_root() {
  if [ "$(id -u)" -eq 0 ]; then
    "$@"
  else
    sudo "$@"
  fi
}

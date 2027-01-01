#! /usr/bin/env bash

if [ -n "${GUARD_REQUIREMENTS_INCLUDED:-}" ]; then
  return
fi

GUARD_REQUIREMENTS_INCLUDED=1

source "system.sh"
source "settings.sh"
source "prompt.sh"

# The system reports less memory than its nominal size, so this is a bit less than the recommended 8 GB
MIN_MEMORY=7000

# Dojo's images are only available for these architectures.
# The one of the packages is used, as a 32-bit system can have a 64-bit kernel.
function check_architecture() {
  local architecture
  architecture=$(dpkg --print-architecture 2>/dev/null)
  case "$architecture" in
    amd64 | arm64) return 0 ;;
  esac

  msgbox "Unsupported System" "Dojo needs a 64-bit system (amd64 or arm64), based on Debian or Ubuntu.\n\nThis one is: ${architecture:-unknown}"
  return 1
}

function check_memory() {
  [ "$(get_network)" = "mainnet" ] || return 0

  local memory
  memory=$(get_system_memory)
  [ "$memory" -eq 0 ] || [ "$memory" -ge "$MIN_MEMORY" ] && return 0

  confirmbox --default-no "Low Memory" "This machine has about $(((memory + 512) / 1024)) GB of RAM. At least 8 GB is recommended for Dojo.\n\nWith less, the initial download can be very slow, and Dojo can stop working if the memory runs out.\n\nContinue anyway?"
}

# Return false only if the system says so, as it can't be known in all of them
function is_clock_synchronized() {
  [ "$(timedatectl show --property NTPSynchronized --value 2>/dev/null)" != "no" ]
}

# Tor can't connect if the clock is wrong
function check_clock() {
  is_clock_synchronized && return 0

  if confirmbox "Clock" "The clock of this machine isn't synchronized with the internet. Tor can't connect if it's wrong, so Dojo wouldn't work.\n\nSynchronize it now? This requires sudo access."; then
    echo "Synchronizing the clock..."
    if run_as_root timedatectl set-ntp true; then
      local attempt
      for attempt in {1..15}; do
        is_clock_synchronized && return 0
        sleep 2
      done
    fi
  fi

  confirmbox --default-no "Clock Not Synchronized" "The clock isn't synchronized. Its current time is:\n\n$(date)\n\nIs it correct? Otherwise, set it and run the installer again."
}

function check_requirements() {
  check_architecture && check_memory && check_clock
}

#! /usr/bin/env bash

if [ -n "${GUARD_CONTROL_INCLUDED:-}" ]; then
  return
fi

GUARD_CONTROL_INCLUDED=1

source "prompt.sh"
source "dojo-files.sh"
source "hatafuri.sh"
source "qr-codes.sh"
source "status.sh"
source "upgrade.sh"

# Run a command of dojo.sh, and let the user read its messages
function run_dojo_command() {
  local directory="$1"
  if (cd "$directory" && ./dojo.sh "$2"); then
    echo
    echo "$3"
  else
    echo
    echo "It failed. See the messages above for details." >&2
  fi
  pause
}

function show_logs() {
  local directory="$1"
  local options=("All" "  Every part of Dojo")
  if [ "$(get_conf "$directory/conf/docker-bitcoind.conf" BITCOIND_INSTALL)" = "on" ]; then
    options+=("Bitcoind" "  Bitcoin Core")
  fi
  if [ "$(get_conf "$directory/conf/docker-indexer.conf" INDEXER_INSTALL)" = "on" ]; then
    options+=("Indexer" "  Electrum server")
  fi
  if [ "$(get_conf "$directory/conf/docker-explorer.conf" EXPLORER_INSTALL)" = "on" ]; then
    options+=("Explorer" "  Block explorer")
  fi
  options+=(
    "Node" "  Dojo's own services"
    "Tor" "  Connections through Tor"
    "Nginx" "  Web server"
    "Db" "  Database"
  )

  local choice interrupted
  while choice=$(menubox "Logs" "The latest messages will be displayed, and then the new ones.\n\nPress Ctrl and C to go back." "${options[@]}"); do
    local service=("$choice")
    [ "$choice" != "all" ] || service=()
    interrupted=""
    trap 'interrupted=yes' INT
    (cd "$directory" && ./dojo.sh logs "${service[@]}")
    trap - INT
    [ -n "$interrupted" ] || pause # the messages end by themselves if it's stopped
  done
}

function control_upgrade() {
  if [ -z "$DOJO_VERSION" ] && ! find_latest_dojo; then
    msgbox "Upgrade" "The latest version of Dojo couldn't be found.\n\nCheck your internet connection and try again."
    return
  fi
  upgrade_dojo
}

# It exits after making changes, so it's run in another shell to come back here. 42 means that nothing was changed.
function control_hatafuri() {
  (
    read_hatafuri
    exit 42
  )
  [ $? -eq 42 ] || pause
}

# Control the Dojo installed in the given directory
function control_menu() {
  local directory="$1"
  local options choice

  while true; do
    options=(
      "1 QR Codes" "  Connect your wallets and open Dojo on your phone"
      "2 Refresh" "  Check the status again"
      "3 Logs" "  See what Dojo is doing"
      "4 Price Service" "  Calculate the price of Bitcoin with your node"
      "5 Upgrade" "  Install the latest version of Dojo"
    )
    if is_dojo_running; then
      options+=(
        "6 Stop" "  Do this before turning off the computer"
        "7 Restart" "  Stop and start Dojo"
      )
    else
      options+=("6 Start" "  Start Dojo")
    fi
    options+=("0 Exit" "  Exit, without stopping Dojo")

    echo "Checking your Dojo..."
    choice=$(menubox --exit "Dojo Control" "$(show_status "$directory")" "${options[@]}") || exit 0

    case "$choice" in
      1*) qr_menu "$directory" ;;
      2*) ;;
      3*) show_logs "$directory" ;;
      4*) control_hatafuri ;;
      5*) control_upgrade ;;
      "6 start") run_dojo_command "$directory" start "Dojo was started. It can take a few minutes until everything works." ;;
      6*)
        confirmbox "Stop" "Wallets can't use Dojo until you start it again.\n\nStop it?" &&
          run_dojo_command "$directory" stop "Dojo was stopped. You can now turn off the computer."
        ;;
      7*)
        confirmbox "Restart" "Wallets can't use Dojo until it starts again, which can take a few minutes.\n\nRestart it?" &&
          run_dojo_command "$directory" restart "Dojo was restarted. It can take a few minutes until everything works."
        ;;
      0*) exit 0 ;;
    esac
  done
}

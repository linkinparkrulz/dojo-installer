#! /usr/bin/env bash

if [ -n "${GUARD_QR_CODES_INCLUDED:-}" ]; then
  return
fi

GUARD_QR_CODES_INCLUDED=1

source "prompt.sh"
source "system.sh"
source "dojo-files.sh"
source "hatafuri.sh"
source "upgrade.sh"

function check_qrencode() {
  is_installed qrencode && return 0
  confirmbox "QR Codes" "The qrencode program is needed to display QR codes. They are created in this machine.\n\nInstall it?" || return 1
  if ! { run_as_root apt-get update && run_as_root apt-get install -y qrencode; }; then
    msgbox "QR Codes" "qrencode couldn't be installed."
    return 1
  fi
}

# Display a QR code in the whole terminal until Enter is pressed. If it doesn't fit, wait until the terminal is bigger.
# It uses the alternate screen of the terminal, so that the code doesn't stay there afterwards.
function show_qr() {
  local title="$1"
  local data="$2"
  local caption="$3"

  # The data isn't an argument of qrencode, as the other users of the machine could see it.
  # The colors are always the same, so it can also be scanned if the background of the terminal is white.
  local code=()
  mapfile -t code < <(printf '%s' "$data" | qrencode -t ANSIUTF8 -l L -m 2)
  if [ ${#code[@]} -eq 0 ]; then
    msgbox "QR Codes" "The QR code couldn't be created."
    return 1
  fi

  # Each row of text has two of the code, which is a square with an odd size
  local width=$((${#code[@]} * 2 - 1))
  local rows columns size="" previous="" margin line

  tput smcup
  tput civis
  stty -echo
  trap 'stty echo; tput cnorm; tput rmcup; exit 130' INT TERM
  while ! read -rt 0; do # only check if Enter was pressed, as reading with a time limit could miss it
    size=$(stty size)
    if [ "$size" != "$previous" ]; then
      previous="$size"
      read -r rows columns <<<"$size"
      local needed_rows=$((${#code[@]} + 2 + (${#caption} + columns - 1) / columns))
      clear
      if [ "$rows" -lt "$needed_rows" ] || [ "$columns" -lt "$width" ]; then
        printf '%s\n\n' "$title"
        printf '%s\n' "The QR code doesn't fit in this window." "" \
          "Make the window bigger, or the text smaller (usually Ctrl and -)." \
          "The code will be displayed when it fits." "" \
          "Needed: $width columns and $needed_rows rows" "Now: $columns columns and $rows rows" ""
      else
        margin=$(((columns - width) / 2))
        printf '\e[32m%s\e[0m\n' "$title"
        for line in "${code[@]}"; do
          printf '%*s%s\n' "$margin" "" "$line"
        done
        [ -z "$caption" ] || printf '%s\n' "$caption"
      fi
      printf '%s' "Press Enter to go back"
    fi
    sleep 0.3
  done
  read -r
  trap - INT TERM
  stty echo
  tput cnorm
  tput rmcup
}

function show_pairing_code() {
  confirmbox "Wallet Pairing" "This code contains the key and the address of your Dojo. Anyone who scans it can use your Dojo, so make sure that nobody else can see your screen.\n\nWallets only work properly when Bitcoin Core and the Electrum server are up to date.\n\nDisplay it?" || return
  echo "Getting the pairing code..."
  local code
  if ! code=$(docker exec --interactive nodejs node --input-type=module - <pairing.mjs 2>/dev/null) || [ -z "$code" ]; then
    msgbox "Wallet Pairing" "The pairing code isn't available.\n\nDojo may still be starting. Try again in a few minutes."
    return
  fi
  show_qr "Wallet Pairing: scan it with your wallet" "$code"
}

function show_admin_key() {
  confirmbox "Admin Key" "This is the password of the Maintenance Tool. Anyone who scans it and knows the address of your Dojo can control it, so make sure that nobody else can see your screen.\n\nDisplay it?" || return
  show_qr "Admin Key: scan it and paste it in the Maintenance Tool" "$(get_conf "$1/conf/docker-node.conf" NODE_ADMIN_KEY)"
}

# Display an onion address created by Tor. The text before and after the address is added to it.
function show_address() {
  local title="$1" container="$2" directory="$3" before="$4" after="$5"
  local address
  echo "Getting the address..."
  address=$(get_onion_address "$container" "$directory")
  if [ -z "$address" ]; then
    msgbox "QR Codes" "This address isn't available yet.\n\nTry again in a few minutes."
    return
  fi
  show_qr "$title" "$before$address$after" "$before$address$after"
}

function qr_menu() {
  local directory="$1"
  check_qrencode || return

  local options=(
    "1 Wallet Pairing" "  Connect a wallet such as Ashigaru"
    "2 Maintenance Tool" "  Open it in Tor Browser"
    "3 Admin Key" "  Log in to the Maintenance Tool"
  )
  if [ "$(get_conf "$directory/conf/docker-explorer.conf" EXPLORER_INSTALL)" = "on" ]; then
    options+=("4 Block Explorer" "  Open it in Tor Browser")
  fi
  if [ "$(get_conf "$directory/conf/docker-indexer.conf" INDEXER_INSTALL)" = "on" ]; then
    options+=("5 Electrum Server" "  Connect other wallets, with Tor")
  fi
  if is_hatafuri_installed && [ "$(get_hatafuri_conf COMPOSE_PROFILES)" = "tor" ]; then
    options+=("6 Price Service" "  Connect apps which support it, with Tor")
  fi

  local choice
  while choice=$(menubox "QR Codes" "Don't share these codes, except the one of the price service." "${options[@]}"); do
    case "${choice:0:1}" in
      1) show_pairing_code ;;
      2) show_address "Maintenance Tool: open it in Tor Browser" tor /var/lib/tor/hsv3dojo "http://" "/admin/" ;;
      3) show_admin_key "$directory" ;;
      4) show_address "Block Explorer: open it in Tor Browser" tor /var/lib/tor/hsv3explorer "http://" "" ;;
      5) show_address "Electrum Server: for wallets, with Tor and without SSL" tor /var/lib/tor/hsv3electrum "" ":50001:t" ;;
      6) show_address "Price Service: for apps, with Tor" hatafuri-tor /var/lib/tor/hatafuri "http://" "/price.json" ;;
    esac
  done
}

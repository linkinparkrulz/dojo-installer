#! /usr/bin/env bash

if [ -n "${GUARD_ELECTRUM_INCLUDED:-}" ]; then
  return
fi

GUARD_ELECTRUM_INCLUDED=1

source "prompt.sh"
source "settings.sh"
source "system.sh"

# Choose which wallets, other than the ones using Tor, can connect to Fulcrum
function read_electrum() {
  local opt=(
    "Tor" "  Only through Tor"
    "Computer" "  Also from this computer"
  )

  local address note
  address=$(get_private_address)
  if [ -n "$address" ]; then
    opt+=("Network" "  Also from your home network ($address)")
    note="For your home network, give this machine a fixed address in your router, as Fulcrum won't start if it changes. Anyone in that network will be able to connect."
  else
    note="Your home network can't be selected, as this machine doesn't have a private address."
  fi

  local choice
  choice=$(menubox "Electrum Server" "Wallets such as Sparrow can use Dojo's Electrum server (Fulcrum). Where should they be able to connect from?\n\n$note" "${opt[@]}") || return

  case "$choice" in
    tor) address="" ;;
    computer) address="127.0.0.1" ;;
  esac

  if [ -n "$address" ] && { is_port_used 50001 || is_port_used 50002; }; then
    msgbox "Electrum Server" "Another program of this machine is using port 50001 or 50002, which Fulcrum needs.\n\nStop it first, or keep using only Tor."
    return
  fi
  set_electrum_address "$address"
}

function describe_electrum() {
  local address
  address=$(get_electrum_address)
  case "$address" in
    "") echo "only through Tor" ;;
    127.0.0.1) echo "Tor and this computer" ;;
    *) echo "Tor and your home network ($address)" ;;
  esac
}

#! /usr/bin/env bash

if [ -n "${GUARD_EXPLORER_INCLUDED:-}" ]; then
  return
fi

GUARD_EXPLORER_INCLUDED=1

source "prompt.sh"
source "settings.sh"

function menu_explorer() {
  local opt=(
    "BTC-RPC-Explorer" "  Lightweight"
    "Mempool" "  More features, needs more resources"
    "None" "  Don't install a block explorer"
  )

  menubox "Block Explorer" "Select a block explorer:" "${opt[@]}"
}

function read_explorer() {
  local explorer
  if explorer=$(menu_explorer); then
    set_explorer "$explorer"
  fi
}

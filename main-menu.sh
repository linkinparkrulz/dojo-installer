#! /usr/bin/env bash

if [ -n "${GUARD_MAINMENU_INCLUDED:-}" ]; then
  return
fi

GUARD_MAINMENU_INCLUDED=1

source "prompt.sh"
source "review.sh"
source "upgrade.sh"
source "dbcache.sh"
source "network.sh"
source "explorer.sh"
source "paynym.sh"
source "dependencies.sh"

function main_menu() {
  local choice
  local options=(
    "1 Network" "  Select network"
    "2 Dependencies" "  Check if all dependencies are installed"
    "3 Settings" "  Adjust bitcoind settings"
    "4 Block Explorer" "  Choose block explorer"
    "5 PayNym" "  Use your PayNym to log in to the Maintenance Tool"
    "6 Install" "  Review settings and install"
    "7 Upgrade" "  Upgrade an existing Dojo"
    "8 Exit" "  Exit the installer"
  )

  while true; do
    choice=$(menubox --exit "Main Menu" "" "${options[@]}")
    choice=${choice:0:1}

    case "$choice" in
    1)
      read_network
      ;;
    2)
      check_dependencies_dialog
      ;;
    3)
      read_dbcache
      ;;
    4)
      read_explorer
      ;;
    5)
      setup_paynym_payment_code
      ;;
    6)
      confirm_installation && install_dojo
      ;;
    7)
      menu_upgrade
      ;;
    8)
      confirmbox "Exit" "Do you really want to exit the installer?" && exit
      ;;
    *)
      confirmbox "Exit" "Do you really want to exit the installer?" && exit
    esac
  done
}

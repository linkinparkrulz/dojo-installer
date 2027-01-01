#! /usr/bin/env bash

# All paths are relative to the installer's own directory
cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" || exit 1

source "splash.sh"
source "system.sh"
source "settings.sh"
source "prompt.sh"
source "main-menu.sh"
source "review.sh"
source "welcome.sh"
source "paynym.sh"
source "express-install.sh"

function check_environment() {
  if [ ! -t 0 ] || [ ! -t 1 ]; then
    echo "The installer is interactive and must be run from a terminal" >&2
    exit 1
  fi

  if ! is_installed whiptail; then
    echo "The installer requires whiptail, which will be installed now"
    if ! { run_as_root apt-get update && run_as_root apt-get install -y whiptail; }; then
      echo "whiptail couldn't be installed" >&2
      exit 1
    fi
  fi

  # dojo.sh doesn't quote its paths
  if [[ "$PWD" =~ [[:space:]] ]]; then
    echo "The installer can't be in a directory with spaces in its path: $PWD" >&2
    exit 1
  fi
}

function main() {
  check_environment
  setup_dark_theme

  show_splash
  welcome_dialog
  setup_paynym_payment_code

  if express_install && confirm_installation; then
    install_dojo
  fi

  # Reached if the user wants to change settings, or if the installation couldn't start
  main_menu
}

main

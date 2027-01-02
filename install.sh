#! /usr/bin/env bash

# All paths are relative to the installer's own directory
cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" || exit 1

source "splash.sh"
source "system.sh"
source "settings.sh"
source "prompt.sh"
source "main-menu.sh"
source "review.sh"
source "upgrade.sh"
source "welcome.sh"
source "dojo-files.sh"
source "paynym.sh"
source "express-install.sh"
source "control.sh"

function check_environment() {
  if [ ! -t 0 ] || [ ! -t 1 ]; then
    echo "The installer is interactive and must be run from a terminal" >&2
    exit 1
  fi

  if ! is_installed whiptail || ! is_installed git; then
    echo "The installer requires whiptail and git, which will be installed now"
    if ! { run_as_root apt-get update && run_as_root apt-get install -y whiptail git; }; then
      echo "whiptail and git couldn't be installed" >&2
      exit 1
    fi
  fi

  # An installed Dojo can also be controlled without an internet connection
  if ! find_latest_dojo && ! is_dojo_installed; then
    echo "The latest version of Dojo couldn't be found. Check your internet connection and run the installer again." >&2
    exit 1
  fi
}

function main() {
  check_environment
  setup_dark_theme

  show_splash

  if is_dojo_installed; then
    local directory
    if directory=$(find_dojo_dir); then
      control_menu "$directory"
    fi
    upgrade_dojo # it asks for the directory
    main_menu
  fi

  welcome_dialog

  setup_paynym_payment_code

  if express_install && confirm_installation; then
    install_dojo
  fi

  # Reached if the user wants to change settings, or if the installation couldn't start
  main_menu
}

main

#! /usr/bin/env bash

if [ -n "${GUARD_PROMPT_INCLUDED:-}" ]; then
  return
fi

GUARD_PROMPT_INCLUDED=1

source "util.sh"

# Dark theme color configuration for whiptail
function setup_dark_theme() {
  export NEWT_COLORS='
  root=black,black
  window=black,black
  border=green,black
  title=green,black
  textbox=white,black
  button=black,green
  compactbutton=white,black
  actbutton=green,black
  listbox=white,black
  actlistbox=black,green
  sellistbox=green,black
  actsellistbox=black,green
  entry=green,black
  '
}

# TODO: Also have a function to adjust the array options. For example: add spaces to the beginning of the right-hand (description) strings
# The second button is "Back", unless --exit is the first argument.
function menubox() {
  local cancel_button="Back"
  if [ "$1" = "--exit" ]; then
    cancel_button="Exit"
    shift
  fi

  local title=${1:-""}
  local message=${2:-""}
  local options=("${@:3}") # all args from 3rd till the end
  local option_count=$((${#options[@]} / 2))

  local lines=7
  if [ -n "$message" ]; then
    lines=$((lines + 1 + $(count_lines "$message")))
    message="\n$message" # whiptail has no margin above the message of this type of box
  fi

  local height
  height=$(calc_box_height "$option_count" "$lines")
  local list_height=$((height - lines)) # the list can be scrolled if it doesn't fit

  local choice
  choice=$(whiptail --title "$title" --menu "$message" --cancel-button "$cancel_button" "$height" "$BOX_WIDTH" "$list_height" "${options[@]}" 3>&1 1>&2 2>&3)
  [ -n "$choice" ] && echo "${choice,,}" || return 1
}

function inputbox() {
  local title=${1:-""}
  local message=${2:-""}
  local placeholder=${3:-""}
  local height
  height=$(calc_box_height "$(count_lines "$message")" 8)

  # whiptail has no margin above the message of this type of box
  local choice
  choice=$(whiptail --title "$title" --inputbox "\n$message" "$height" "$BOX_WIDTH" "$placeholder" 3>&1 1>&2 2>&3)
  echo "$choice"
}

function msgbox() {
  local title=${1:-""}
  local message=${2:-""}
  local height
  height=$(calc_box_height "$(count_lines "$message")" 6)

  whiptail --title "$title" --msgbox "$message" "$height" "$BOX_WIDTH" 3>&1 1>&2 2>&3
}

# Let the user read the messages of a command before displaying another box
function pause() {
  echo
  read -rp "Press Enter to go back"
}

# Ask a yes/no question. "Yes" is preselected, unless --default-no is the first argument.
function confirmbox() {
  local default_option=()
  if [ "$1" = "--default-no" ]; then
    default_option=("--defaultno")
    shift
  fi

  local title=${1:-""}
  local message=${2:-""}
  local height
  height=$(calc_box_height "$(count_lines "$message")" 6)

  whiptail --title "$title" "${default_option[@]}" --yesno "$message" "$height" "$BOX_WIDTH" 3>&1 1>&2 2>&3
}

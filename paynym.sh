#! /usr/bin/env bash

if [ -n "${GUARD_PAYNYM_INCLUDED:-}" ]; then
  return
fi

GUARD_PAYNYM_INCLUDED=1

source "prompt.sh"
source "settings.sh"

# Function to validate Paynym format
function validate_paynym() {
  local paynym="$1"
  
  # Check if paynym is not empty and contains only valid characters
  if [[ -z "$paynym" ]]; then
    return 1
  fi
  
  # Paynyms should be lowercase letters and numbers only, no spaces
  if [[ ! "$paynym" =~ ^[a-z0-9]+$ ]]; then
    return 1
  fi
  
  # Check reasonable length (3-30 characters)
  if [[ ${#paynym} -lt 3 || ${#paynym} -gt 30 ]]; then
    return 1
  fi
  
  return 0
}

# Function to fetch payment code from paynym.rs
function fetch_payment_code() {
  local paynym="$1"
  local payment_code

  # Fetch the payment code from paynym.rs
  payment_code=$(curl -s --max-time 30 -X POST "https://paynym.rs/api/v1/nym/?compact=true" --header "Content-Type: application/json" --data "{\"nym\": \"+$paynym\"}" | \
    sed -n 's/.*"code": *"\([^"]*\)".*/\1/p' | \
    head -n 1
  )
  
  validate_payment_code "$payment_code" && echo "$payment_code"
}

# Check the format of a BIP47 payment code
function validate_payment_code() {
  [[ "$1" =~ ^PM8T[1-9A-HJ-NP-Za-km-z]{112}$ ]]
}

# Ask for a PayNym or payment code, which can then be used to log in to the Maintenance Tool.
# Leaves the setting unchanged if the user skips it.
function setup_paynym_payment_code() {
  local msg_array=(
    "You can use your PayNym to log in to Dojo's Maintenance Tool, as an alternative to the admin key.\n\n"
    "Enter your PayNym without the + sign (example: stickydrawing36), or your payment code (PM8T...).\n\n"
    "A PayNym is looked up on paynym.rs, which will see your IP address. Nothing is sent if you enter a payment code.\n\n"
    "Leave it empty to skip this step."
  )

  local msg
  msg=$(printf "%s" "${msg_array[@]}")

  local input
  local payment_code
  while true; do
    input=$(inputbox "PayNym Setup" "$msg" "$input")

    if [ -z "$input" ]; then
      return
    elif validate_payment_code "$input"; then
      payment_code="$input"
    elif ! validate_paynym "$input"; then
      msgbox "Invalid PayNym" "'$input' is not valid.\n\nPayNyms have 3 to 30 characters, and only contain lowercase letters and numbers.\n\nPayment codes start with PM8T and have 116 characters."
      continue
    elif ! payment_code=$(fetch_payment_code "$input"); then
      msgbox "PayNym Not Found" "Could not get the payment code of +$input.\n\nPlease check the spelling and your internet connection. You can also enter your payment code instead."
      continue
    fi

    set_payment_code "$payment_code"
    msgbox "PayNym Setup" "This payment code will be able to log in to the Maintenance Tool:\n\n$payment_code"
    return
  done
}

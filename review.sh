#! /usr/bin/env bash

if [ -n "${GUARD_REVIEW_INCLUDED:-}" ]; then
  return
fi

GUARD_REVIEW_INCLUDED=1

source "prompt.sh"
source "dbcache.sh"
source "network.sh"
source "explorer.sh"
source "settings.sh"
source "dependencies.sh"
source "dojo-files.sh"
source "upgrade.sh"
source "electrum.sh"
source "hatafuri.sh"

function confirm_installation() {
  local payment_code
  payment_code=$(get_payment_code)

  local msg_array=(
    "Dojo will be installed with the following settings:\n\n"
    "Dojo version: $DOJO_VERSION\n"
    "Network: $(get_network)\n"
    "Electrum Server: Fulcrum\n"
    "Electrum Access: $(describe_electrum)\n"
    "Block Explorer: $(get_explorer)\n"
    "Price Service: $(describe_hatafuri)\n"
    "dbcache: $(get_dbcache) MiB\n"
    "PayNym payment code: ${payment_code:-none}\n"
    "\n"
    "Proceed with installation?"
  )

  local msg
  msg=$(printf "%s" "${msg_array[@]}")

  confirmbox "Confirm Installation" "$msg"
}

# Run Dojo's own install command
function run_dojo_install() (
  cd "$MY_DOJO_DIR" || exit 1

  # An image left by a failed attempt would make dojo.sh start by uninstalling Dojo
  local old_images
  mapfile -t old_images < <(docker image ls --quiet "samouraiwallet/dojo-db" | sort -u)
  if [ ${#old_images[@]} -ne 0 ]; then
    docker image rm --force "${old_images[@]}" || exit 1
  fi

  ./dojo.sh install --auto --nolog
)

function show_next_steps() {
  local onion_address
  onion_address=$(get_onion_address tor /var/lib/tor/hsv3dojo)

  echo
  echo "Dojo is installed and running."
  echo
  echo "Bitcoin Core now has to download the blockchain, and Fulcrum has to index it."
  echo "This usually takes between 2 and 7 days. Dojo can't be used with a wallet until it's finished."
  echo
  echo "Maintenance Tool (open it with Tor Browser, don't share this address):"
  if [ -n "$onion_address" ]; then
    echo "  http://$onion_address/admin"
  else
    echo "  Not available yet, run ./dojo.sh onion in a few minutes"
  fi
  echo "  It doesn't work if the security level of Tor Browser is set to Safest."
  echo
  echo "To see the admin key, needed to log in to the Maintenance Tool:"
  echo "  grep NODE_ADMIN_KEY $MY_DOJO_DIR/conf/docker-node.conf"
  echo
  echo "To control Dojo, see its progress and display QR codes for your wallet and phone, run the installer again:"
  echo "  $PWD/install.sh"
  echo
  echo "To pair your wallet, wait until everything is up to date there. Then, scan its Wallet Pairing code."
  echo
  if [ -n "$(get_electrum_address)" ]; then
    echo "Other wallets, such as Sparrow, will then be able to connect to this Electrum server with SSL:"
    echo "  $(get_electrum_address):50002"
    echo
  fi
  if is_hatafuri_installed; then
    show_hatafuri
    echo
  fi
  echo "Keep this directory, as it contains the configuration and passwords of your Dojo:"
  echo "  $DOJO_HOME"
  echo
  echo "Dojo can also be managed with its own script:"
  echo "  cd $MY_DOJO_DIR"
  echo "  ./dojo.sh logs bitcoind   # follow the blockchain download, Ctrl + C to exit"
  echo "  ./dojo.sh onion           # show the addresses of Dojo, the block explorer and the Electrum server"
  echo "  ./dojo.sh stop            # always do this before turning off the machine, to not damage the data"
  echo "  ./dojo.sh start"
}

function installation_failed() {
  echo >&2
  echo "Installation failed: $1" >&2
  echo "See the messages above for details. You can run the installer again to retry." >&2
  exit 1
}

# Only returns if the installation couldn't start. Exits otherwise.
function install_dojo() {
  check_dependencies || return 1

  if is_dojo_installed; then
    confirmbox "Dojo Already Installed" "Data from an existing Dojo was found in Docker, so it can't be installed again.\n\nDo you want to upgrade it instead?" && upgrade_dojo
    return 1
  fi

  create_dojo_home || installation_failed "couldn't create $DOJO_HOME"
  download_dojo || installation_failed "couldn't download Dojo"
  deploy_dojo || installation_failed "couldn't move Dojo to $DOJO_DIR"
  write_config_files || installation_failed "couldn't write the config files"

  msgbox "Starting Installation" "Dojo will now be built and started.\n\nThis can take a while, and a lot of messages will be displayed.\n\nPlease wait until the installer says that it's finished."
  run_dojo_install || installation_failed "couldn't build or start Dojo"

  local hatafuri_failed=""
  if [ "$(get_hatafuri)" != "none" ]; then
    install_hatafuri || hatafuri_failed="yes"
  fi

  # Only for the user, as the addresses must not be shared
  (umask 077 && show_next_steps | tee "$INSTRUCTIONS_FILE")
  echo
  echo "These instructions were saved in $INSTRUCTIONS_FILE"
  if [ -n "$hatafuri_failed" ]; then
    echo
    echo "Hatafuri couldn't be installed. Dojo works without it. To try again, run the installer and select Price Service." >&2
  fi
  exit
}

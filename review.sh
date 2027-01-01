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

# The address is created by Tor, shortly after its container starts
function get_onion_address() {
  local address
  local attempt
  for attempt in {1..30}; do
    address=$(docker exec tor cat /var/lib/tor/hsv3dojo/hostname 2>/dev/null) && break
    sleep 2
  done
  echo "$address"
}

function show_next_steps() {
  local onion_address
  onion_address=$(get_onion_address)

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
  echo "To pair your wallet, wait until everything is green in the Status page of the Maintenance Tool."
  echo "Then, scan the QR code in its Pairing page with your wallet."
  echo
  if [ -n "$(get_electrum_address)" ]; then
    echo "Other wallets, such as Sparrow, will then be able to connect to this Electrum server with SSL:"
    echo "  $(get_electrum_address):50002"
    echo
  fi
  echo "Keep this directory, as it contains the configuration and passwords of your Dojo:"
  echo "  $DOJO_HOME"
  echo
  echo "To manage Dojo:"
  echo "  cd $MY_DOJO_DIR"
  echo "  ./dojo.sh logs bitcoind   # follow the blockchain download, Ctrl + C to exit"
  echo "  ./dojo.sh onion           # show the addresses of Dojo, the block explorer and the Electrum server"
  echo "  ./dojo.sh stop            # always do this before turning off the machine, to not damage the data"
  echo "  ./dojo.sh start"
  echo
  echo "To upgrade Dojo when there's a new version, run the installer again."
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

  # Only for the user, as the addresses must not be shared
  (umask 077 && show_next_steps | tee "$INSTRUCTIONS_FILE")
  echo
  echo "These instructions were saved in $INSTRUCTIONS_FILE"
  exit
}

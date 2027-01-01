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

function confirm_installation() {
  local payment_code
  payment_code=$(get_payment_code)

  local msg_array=(
    "Dojo will be installed with the following settings:\n\n"
    "Dojo version: $DOJO_VERSION\n"
    "Network: $(get_network)\n"
    "Electrum Server: Fulcrum\n"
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

# Return whether Docker contains data (e.g. blockchain, database) from a Dojo installation
function is_dojo_installed() {
  docker volume ls --format '{{.Name}}' | grep -q '^my-dojo_data-'
}

# Dojo's build verifies Bitcoin Core's signatures with the latest version of its builders' keys, and fails if any of them
# is missing. That happens when a builder changes their key after the release, so use the keys from a fixed commit instead.
# All the signatures are still verified. This commit has the keys for Bitcoin Core 32.1, used by Dojo 1.30.0.
BITCOIN_BUILDER_KEYS_COMMIT="66a61b7eea6236fd3d38ee76cde3216771c8233c"
BITCOIN_DOCKERFILE="docker/my-dojo/bitcoin/Dockerfile"

function pin_bitcoin_builder_keys() {
  local file="samourai-dojo/$BITCOIN_DOCKERFILE"

  sed -i \
    -e "s|/guix.sigs/archive/refs/heads/main.tar.gz|/guix.sigs/archive/$BITCOIN_BUILDER_KEYS_COMMIT.tar.gz|" \
    -e "s|guix.sigs-main/|guix.sigs-$BITCOIN_BUILDER_KEYS_COMMIT/|" "$file"

  [ "$(grep -c "$BITCOIN_BUILDER_KEYS_COMMIT" "$file")" -eq 2 ]
}

# Get the version of Dojo which the installer was made for
function download_dojo() {
  echo "Downloading Dojo v$DOJO_VERSION..."

  # Undo the change made by a previous attempt, as it could prevent the update
  if [ -e samourai-dojo/.git ]; then
    git -C samourai-dojo checkout --quiet -- "$BITCOIN_DOCKERFILE" || return 1
  fi

  git submodule update --init samourai-dojo &&
    grep -qx "DOJO_VERSION_TAG=$DOJO_VERSION" "$MY_DOJO_DIR/.env" &&
    pin_bitcoin_builder_keys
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
  echo "This can take several days. Dojo can't be used with a wallet until it's finished."
  echo
  echo "Maintenance Tool (open it with Tor Browser, don't share this address):"
  if [ -n "$onion_address" ]; then
    echo "  http://$onion_address/admin"
  else
    echo "  Not available yet, run ./dojo.sh onion in a few minutes"
  fi
  echo
  echo "To see the admin key, needed to log in to the Maintenance Tool:"
  echo "  grep NODE_ADMIN_KEY $MY_DOJO_DIR/conf/docker-node.conf"
  echo
  echo "Keep this directory, as it contains the configuration and passwords of your Dojo:"
  echo "  $PWD"
  echo
  echo "To manage Dojo:"
  echo "  cd $MY_DOJO_DIR"
  echo "  ./dojo.sh logs bitcoind   # follow the blockchain download, Ctrl + C to exit"
  echo "  ./dojo.sh stop"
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
    msgbox "Dojo Already Installed" "Data from an existing Dojo was found in Docker.\n\nThe installer won't touch it, as reinstalling could delete the blockchain and database.\n\nTo start, stop or upgrade it, use the dojo.sh script in its docker/my-dojo directory."
    return 1
  fi

  download_dojo || installation_failed "couldn't download Dojo (the installer itself must be downloaded with git clone)"
  write_config_files || installation_failed "couldn't write the config files"

  msgbox "Starting Installation" "Dojo will now be built and started.\n\nThis can take a while, and a lot of messages will be displayed.\n\nPlease wait until the installer says that it's finished."
  run_dojo_install || installation_failed "couldn't build or start Dojo"

  show_next_steps
  exit
}

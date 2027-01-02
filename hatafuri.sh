#! /usr/bin/env bash

if [ -n "${GUARD_HATAFURI_INCLUDED:-}" ]; then
  return
fi

GUARD_HATAFURI_INCLUDED=1

source "prompt.sh"
source "settings.sh"
source "system.sh"
source "util.sh"
source "dojo-files.sh"

HATAFURI_REPOSITORY="https://github.com/hatafuri/hatafuri.git"
HATAFURI_DIR="$DOJO_HOME/hatafuri"

# The only methods of Bitcoin Core which it uses. They can't change anything.
HATAFURI_RPC_METHODS="getblockcount,getblockhash,getblockheader,getblock,getbestblockhash,getblockchaininfo"

function is_hatafuri_installed() {
  [ -f "$HATAFURI_DIR/docker-compose.yml" ]
}

function is_bitcoind_running() {
  [ "$(docker inspect --format '{{.State.Running}}' bitcoind 2>/dev/null)" = "true" ]
}

function hatafuri_compose() (
  cd "$HATAFURI_DIR" && docker compose "$@"
)

# Print a value of the settings of the installed Hatafuri
function get_hatafuri_conf() {
  sed -n "s/^$1=//p" "$HATAFURI_DIR/.env" 2>/dev/null
}

# Print the port of this computer where the price is available. It doesn't change after installing it.
function choose_hatafuri_port() {
  local port
  port=$(get_hatafuri_conf HATAFURI_PORT)
  if [ -z "$port" ]; then
    for port in {8090..8099}; do
      is_port_used "$port" || break
    done
  fi
  echo "$port"
}

# Change the login of Hatafuri in Bitcoin Core, which is only restarted if needed.
# Without methods, the login is removed.
function set_hatafuri_login() {
  local methods="$1"
  local result
  result=$(RPC_PASSWORD="$2" docker exec --interactive --env RPC_PASSWORD bitcoind \
    python3 - /home/bitcoin/.bitcoin/bitcoin.conf hatafuri "$methods" <bitcoind-login.py) || return 1
  [ "$result" = "changed" ] || return 0

  # It can need some minutes to save its data
  echo "Restarting Bitcoin Core..."
  docker restart -t 600 bitcoind >/dev/null
}

# Wait until Hatafuri answers. It reports problems until Bitcoin Core is synchronized, so only check that its login works.
function check_hatafuri() {
  local url answer attempt
  url="http://127.0.0.1:$(get_hatafuri_conf HATAFURI_PORT)/health"
  for attempt in {1..60}; do
    answer=$(curl --silent --max-time 5 "$url")
    if [[ "$answer" == *'"problems"'* || "$answer" == *'"ok"'* ]] && [[ "$answer" != *rpc_* && "$answer" != *node_status_unknown* ]]; then
      return 0
    fi
    sleep 2
  done
  echo "Hatafuri doesn't work: ${answer:-there is no answer}" >&2
  return 1
}

# Install the latest release of Hatafuri, or upgrade it. Dojo must be running.
function install_hatafuri() {
  if ! is_bitcoind_running; then
    echo "Hatafuri needs the Bitcoin Core of Dojo, which isn't running" >&2
    return 1
  fi
  local project
  project=$(docker inspect --format '{{index .Config.Labels "com.docker.compose.project"}}' hatafuri 2>/dev/null)
  if [ -n "$project" ] && ! is_hatafuri_installed; then
    echo "Hatafuri was already installed without this installer, so it wasn't changed" >&2
    return 1
  fi

  local version port
  version=$(get_latest_version "$HATAFURI_REPOSITORY") || return 1
  port=$(choose_hatafuri_port)

  echo "Downloading Hatafuri v$version..."
  mkdir -p "$HATAFURI_DIR" && chmod 700 "$HATAFURI_DIR" || return 1
  rm -rf "$HATAFURI_DIR/source"
  download_release "$HATAFURI_REPOSITORY" "$version" "$HATAFURI_DIR/source" || return 1

  local password
  password=$(sed -n 's/^BITCOIND_RPC_PASSWORD=//p' "$HATAFURI_DIR/hatafuri.conf" 2>/dev/null)
  if [ -z "$password" ]; then
    password=$(generate_pass) || return 1
  fi
  (
    umask 077
    printf '%s\n' "HATAFURI_VERSION=$version" "HATAFURI_PORT=$port" \
      "COMPOSE_PROFILES=$([ "$(get_hatafuri)" != "tor" ] || echo tor)" >"$HATAFURI_DIR/.env" &&
      printf '%s\n' "BITCOIND_RPC_HOST=bitcoind" "BITCOIND_RPC_PORT=28256" "BITCOIND_RPC_USER=hatafuri" \
        "BITCOIND_RPC_PASSWORD=$password" >"$HATAFURI_DIR/hatafuri.conf" &&
      cp hatafuri.yaml "$HATAFURI_DIR/docker-compose.yml"
  ) || return 1

  echo "Building Hatafuri v$version..."
  hatafuri_compose build || return 1
  set_hatafuri_login "$HATAFURI_RPC_METHODS" "$password" || return 1
  stop_hatafuri && hatafuri_compose up --detach && check_hatafuri
}

# Its data and onion address are kept in Docker
function stop_hatafuri() {
  hatafuri_compose --profile tor down
}

function remove_hatafuri() {
  stop_hatafuri && set_hatafuri_login "" "" && rm -rf "$HATAFURI_DIR"
}

function show_hatafuri() {
  echo "Bitcoin price in USD, calculated by Hatafuri from your own node once the blockchain is downloaded:"
  echo "  http://127.0.0.1:$(get_hatafuri_conf HATAFURI_PORT)/price.json (only from this computer)"
  if [ "$(get_hatafuri_conf COMPOSE_PROFILES)" = "tor" ]; then
    local address
    address=$(get_onion_address hatafuri-tor /var/lib/tor/hatafuri)
    echo "  http://${address:-"(not available yet)"}/price.json (with Tor, for wallets and other apps)"
    echo "  This onion address is only for the price, so it can be shared. It's not the one of your Dojo."
  fi
}

# Apply the selected option to a Dojo which is already installed. Only returns if nothing was changed.
function change_hatafuri() {
  if ! is_bitcoind_running; then
    msgbox "Price Service" "Your Dojo must be running, and use its own Bitcoin Core.\n\nStart it and try again."
    return
  fi

  if [ "$(get_hatafuri)" = "none" ]; then
    is_hatafuri_installed || return 0
    confirmbox --default-no "Price Service" "Hatafuri will be removed, and Bitcoin Core will be restarted.\n\nContinue?" || return 0
    if ! remove_hatafuri; then
      echo "Hatafuri couldn't be removed. See the messages above for details." >&2
      exit 1
    fi
    echo "Hatafuri was removed."
    exit
  fi

  confirmbox "Price Service" "The latest version of Hatafuri will be installed next to your Dojo.\n\nBitcoin Core will be restarted, which can take a few minutes.\n\nContinue?" || return 0
  if ! { create_dojo_home && install_hatafuri; }; then
    echo "Hatafuri couldn't be installed. See the messages above for details. Your Dojo is still installed." >&2
    exit 1
  fi
  echo
  show_hatafuri
  exit
}

function read_hatafuri() {
  local opt=(
    "None" "  Don't install it"
    "Computer" "  Only available from this computer"
    "Tor" "  Also available through Tor, with its own address"
  )

  local choice
  choice=$(menubox "Price Service" "Hatafuri calculates the price of Bitcoin in USD from the blocks of your own node, without asking anyone else. It's the average of about 24 hours. Wallets and other apps can use it if they support it.\n\nIt isn't part of Dojo, and it's a new project. It only gives a price on mainnet, once the blockchain is downloaded." "${opt[@]}") || return
  set_hatafuri "$choice"

  if is_installed docker && is_dojo_installed; then
    change_hatafuri
  fi
}

function describe_hatafuri() {
  case "$(get_hatafuri)" in
    none) echo "none" ;;
    computer) echo "Hatafuri, from this computer" ;;
    tor) echo "Hatafuri, from this computer and Tor" ;;
  esac
}

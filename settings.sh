#! /usr/bin/env bash

if [ -n "${GUARD_SETTINGS_INCLUDED:-}" ]; then
  return
fi

GUARD_SETTINGS_INCLUDED=1

source "util.sh"

# Version of Dojo to install, set by find_latest_dojo
DOJO_VERSION=""

# Dojo is installed here, and not in the installer's directory, as that one could be deleted by mistake
DOJO_HOME="/opt/dojo"
DOJO_DIR="$DOJO_HOME/samourai-dojo"
DOJO_STAGING_DIR="$DOJO_HOME/new"
MY_DOJO_DIR="$DOJO_DIR/docker/my-dojo"
INSTRUCTIONS_FILE="$DOJO_HOME/instructions.txt"

declare -A settings=(
  [network]="mainnet"
  [dbcache]=$(get_recommended_dbcache)
  [explorer]="btc-rpc-explorer"
  [electrum_address]=""
  [hatafuri]="none"
  [payment_code]=""
)

function set_network() {
  settings[network]="$1"
}

function get_network() {
  echo "${settings[network]}"
}

function set_explorer() {
  settings[explorer]="$1"
}

function get_explorer() {
  echo "${settings[explorer]}"
}

# Address of this machine in which Fulcrum accepts connections, or empty to only use Tor
function set_electrum_address() {
  settings[electrum_address]="$1"
}

function get_electrum_address() {
  echo "${settings[electrum_address]}"
}

# Where the price of Hatafuri is available: none (it isn't installed), computer or tor
function set_hatafuri() {
  settings[hatafuri]="$1"
}

function get_hatafuri() {
  echo "${settings[hatafuri]}"
}

function set_dbcache() {
  settings[dbcache]="$1"
}

function get_dbcache() {
  echo "${settings[dbcache]}"
}

function set_payment_code() {
  settings[payment_code]="$1"
}

function get_payment_code() {
  echo "${settings[payment_code]}"
}

# Return the approximate disk space (GB) needed by the selected network, with some room to grow
function get_required_disk() {
  if [ "$(get_network)" = "mainnet" ]; then
    echo 1200
  else
    echo 100
  fi
}

# Replace the value of an existing key in a config file
function set_conf() {
  local file="$1"
  local key="$2"
  local value="$3"

  if ! grep -q "^$key=" "$file"; then
    echo "$key not found in $file, is this version of Dojo supported?" >&2
    return 1
  fi

  sed -i "s/^$key=.*/$key=$value/" "$file"
}

# Same as above, but with a random password as the value
function set_conf_password() {
  local password
  password=$(generate_pass) && set_conf "$1" "$2" "$password"
}

# Create Dojo's config files from its templates and apply the settings to them.
# Must not be used on an installed Dojo, as the passwords would no longer match the ones in its database.
function write_config_files() {
  local conf_dir="$MY_DOJO_DIR/conf"

  local template file
  for template in "$conf_dir"/*.conf.tpl; do
    file="${template%.tpl}"
    if [ -f "$file" ]; then
      mv "$file" "$file.save" || return 1 # from a previous attempt, maybe with another version
    fi
    cp "$template" "$file" || return 1
    chmod 600 "$file" || return 1 # the files contain passwords
  done

  local explorer_install="on"
  local explorer_type="btc_rpc_explorer"
  case "$(get_explorer)" in
    none) explorer_install="off" ;;
    mempool) explorer_type="mempool_space" ;;
  esac

  local electrum_external="off"
  local electrum_address
  electrum_address=$(get_electrum_address)
  [ -z "$electrum_address" ] || electrum_external="on"

  set_conf "$conf_dir/docker-common.conf" COMMON_BTC_NETWORK "$(get_network)" &&
    set_conf "$conf_dir/docker-bitcoind.conf" BITCOIND_RPC_USER dojorpc &&
    set_conf_password "$conf_dir/docker-bitcoind.conf" BITCOIND_RPC_PASSWORD &&
    set_conf "$conf_dir/docker-bitcoind.conf" BITCOIND_DB_CACHE "$(get_dbcache)" &&
    set_conf_password "$conf_dir/docker-mysql.conf" MYSQL_ROOT_PASSWORD &&
    set_conf "$conf_dir/docker-mysql.conf" MYSQL_USER samourai &&
    set_conf_password "$conf_dir/docker-mysql.conf" MYSQL_PASSWORD &&
    set_conf_password "$conf_dir/docker-node.conf" NODE_API_KEY &&
    set_conf_password "$conf_dir/docker-node.conf" NODE_ADMIN_KEY &&
    set_conf_password "$conf_dir/docker-node.conf" NODE_JWT_SECRET &&
    set_conf "$conf_dir/docker-node.conf" NODE_PAYMENT_CODE "$(get_payment_code)" &&
    set_conf "$conf_dir/docker-node.conf" NODE_ACTIVE_INDEXER local_indexer &&
    set_conf "$conf_dir/docker-indexer.conf" INDEXER_INSTALL on &&
    set_conf "$conf_dir/docker-indexer.conf" INDEXER_TYPE fulcrum &&
    set_conf "$conf_dir/docker-indexer.conf" INDEXER_BATCH_SUPPORT active &&
    set_conf "$conf_dir/docker-indexer.conf" INDEXER_EXTERNAL "$electrum_external" &&
    set_conf "$conf_dir/docker-indexer.conf" INDEXER_EXTERNAL_IP "${electrum_address:-127.0.0.1}" &&
    set_conf "$conf_dir/docker-explorer.conf" EXPLORER_INSTALL "$explorer_install" &&
    set_conf "$conf_dir/docker-explorer.conf" EXPLORER_TYPE "$explorer_type" &&
    set_conf_password "$conf_dir/docker-explorer.conf" MEMPOOL_MYSQL_PASS
}

#! /usr/bin/env bash

if [ -n "${GUARD_STATUS_INCLUDED:-}" ]; then
  return
fi

GUARD_STATUS_INCLUDED=1

source "settings.sh"
source "system.sh"
source "dependencies.sh"
source "hatafuri.sh"
source "upgrade.sh"

function is_container_running() {
  [ "$(docker inspect --format '{{.State.Running}}' "$1" 2>/dev/null)" = "true" ]
}

# This is how dojo.sh decides if Dojo is running
function is_dojo_running() {
  is_container_running db
}

# Print the names of the parts of Dojo which should be running and aren't
function get_stopped_containers() {
  # mempool_db_init is expected to finish
  docker ps --all --filter label=com.docker.compose.project=my-dojo --format '{{.Names}} {{.State}}' |
    awk '$2 != "running" && $1 !~ /mempool_db_init/ { print $1 }'
}

function describe_dojo() {
  local version="$1"
  if ! is_dojo_running; then
    echo "v$version, stopped"
    return
  fi

  local stopped
  stopped=$(get_stopped_containers | xargs)
  if [ -n "$stopped" ]; then
    echo "v$version, with problems in: ${stopped// /, }"
  elif [ -n "$DOJO_VERSION" ] && is_older "$version" "$DOJO_VERSION"; then
    echo "v$version, running (v$DOJO_VERSION is available)"
  else
    echo "v$version, running"
  fi
}

# Print the value of a key in the JSON of Bitcoin Core, which has one in each line
function get_json_value() {
  sed -n "s/^ *\"$2\": \"\{0,1\}\([^\",]*\).*/\1/p" <<<"$1" | head -n 1
}

function describe_bitcoind() {
  if ! is_container_running bitcoind; then
    echo "stopped"
    return
  fi

  # The variables are the ones of the container
  local info
  # shellcheck disable=SC2016
  info=$(docker exec bitcoind sh -c 'printf "%s\n" "$BITCOIND_RPC_PASSWORD" | bitcoin-cli -stdinrpcpass -rpcclienttimeout=10 \
    -rpcconnect=bitcoind -rpcport="$BITCOIND_RPC_PORT" -rpcuser="$BITCOIND_RPC_USER" getblockchaininfo' 2>/dev/null)

  local blocks
  blocks=$(get_json_value "$info" blocks)
  if [ -z "$blocks" ]; then
    echo "starting"
  elif [ "$(get_json_value "$info" initialblockdownload)" = "false" ]; then
    echo "up to date (block $blocks)"
  else
    # Rounded down, to not display 100% before it's finished
    echo "downloading, $(get_json_value "$info" verificationprogress | awk '{ printf "%.1f", int($1 * 1000) / 10 }')% (block $blocks)"
  fi
}

function describe_indexer() {
  local container="$1"
  if ! is_container_running "$container"; then
    echo "stopped"
    return
  fi

  # It only accepts connections after indexing the blockchain
  local address
  address=$(docker inspect --format '{{range .NetworkSettings.Networks}}{{.IPAddress}} {{end}}' "$container" | cut -d ' ' -f 1)
  if timeout 3 bash -c "</dev/tcp/$address/50001" 2>/dev/null; then
    echo "ready"
    return
  fi

  local progress
  progress=$(docker logs --tail 30 "$container" 2>&1 | sed -n 's/.*Processed height: [0-9]*, \([0-9.]*%\).*/\1/p' | tail -n 1)
  if [ -n "$progress" ]; then
    echo "indexing the blockchain, $progress"
  else
    echo "waiting for Bitcoin Core"
  fi
}

function describe_price() {
  local answer price
  answer=$(curl --silent --max-time 5 "http://127.0.0.1:$(get_hatafuri_conf HATAFURI_PORT)/price.json")
  price=$(sed -n 's/.*"price":\([0-9]*\).*/\1/p' <<<"$answer")
  if [ -z "$answer" ]; then
    echo "stopped"
  elif [ -n "$price" ] && [[ "$answer" == *'"stale":false'* ]]; then
    echo "$price USD (24-hour average)"
  else
    echo "no price yet"
  fi
}

# Print the status of the installed Dojo, with a line for each part
function show_status() {
  local directory="$1"
  local indexer docker_dir

  echo "Dojo: $(describe_dojo "$(get_installed_version "$directory")")"
  if [ "$(get_conf "$directory/conf/docker-bitcoind.conf" BITCOIND_INSTALL)" = "on" ]; then
    echo "Bitcoin Core: $(describe_bitcoind)"
  fi
  if [ "$(get_conf "$directory/conf/docker-indexer.conf" INDEXER_INSTALL)" = "on" ]; then
    indexer=$(get_conf "$directory/conf/docker-indexer.conf" INDEXER_TYPE)
    echo "Electrum Server: $(describe_indexer "$indexer")"
  fi
  if is_hatafuri_installed; then
    echo "Price Service: $(describe_price)"
  fi
  docker_dir=$(get_docker_dir)
  echo "Free Disk Space: $(get_available_disk "$docker_dir") GB"
}

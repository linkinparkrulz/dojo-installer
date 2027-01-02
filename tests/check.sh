#! /usr/bin/env bash

# Check that the Dojo installed by install.exp is working

cd /opt/dojo/samourai-dojo/docker/my-dojo || exit 1

failures=0

# Retry a check for up to the given minutes (10 by default), as the services need some time to start
function check() {
  local description="$1"
  local attempts=$((${3:-10} * 6))
  for ((i = 0; i < attempts; i++)); do
    if "$2"; then
      echo "OK: $description"
      return
    fi
    sleep 10
  done
  echo "FAILED: $description"
  failures=$((failures + 1))
}

function get_conf() {
  grep "^$2=" "conf/$1" | cut -d '=' -f 2
}

function bitcoin_cli() {
  docker exec bitcoind bitcoin-cli -rpcconnect=bitcoind -rpcport=28256 \
    -rpcuser="$(get_conf docker-bitcoind.conf BITCOIND_RPC_USER)" \
    -rpcpassword="$(get_conf docker-bitcoind.conf BITCOIND_RPC_PASSWORD)" "$@" 2>/dev/null
}

function login() {
  docker exec nginx wget -q -O - --post-data "apikey=$1" http://127.0.0.1/test/v2/auth/login 2>/dev/null
}

function is_testnet() { bitcoin_cli getblockchaininfo | grep -q '"chain": "testnet4"'; }
function has_peers() { [ "$(bitcoin_cli getconnectioncount)" -gt 0 ] 2>/dev/null; }
function has_blocks() { [ "$(bitcoin_cli getblockcount)" -gt 0 ] 2>/dev/null; }
function has_onion_address() { docker exec tor cat /var/lib/tor/hsv3dojo/hostname 2>/dev/null | grep -q '\.onion$'; }
function has_maintenance_tool() { docker exec nginx wget -q -O - http://127.0.0.1/admin/ 2>/dev/null | grep -qi '<html'; }
function accepts_admin_key() { login "$(get_conf docker-node.conf NODE_ADMIN_KEY)" | grep -q access_token; }
function rejects_default_key() { ! login myAdminKey | grep -q access_token; }
function has_mempool() {
  docker exec nginx wget -q -O - http://mempool_web:8080/ 2>/dev/null | grep -qi '<html' &&
    docker exec nginx wget -q -O - http://mempool_web:8080/api/v1/backend-info 2>/dev/null | grep -q '"version"'
}


function can_connect() {
  timeout 5 bash -c "</dev/tcp/$1/50002" 2>/dev/null
}

# Fulcrum only accepts connections after indexing the blockchain. Until then, listen to its port in its place.
function reaches_fulcrum() {
  can_connect "$1" && return 0

  local image listener result=1
  image=$(docker inspect --format '{{.Config.Image}}' nginx)
  listener=$(docker run --detach --network container:fulcrum --entrypoint nc "$image" -lk -p 50002 -e true) || return 1
  sleep 2
  if [ "$(docker inspect --format '{{.State.Running}}' "$listener")" = "true" ]; then
    can_connect "$1" && result=0
  else
    # A connection made from the container can be using it, as its own port is random. It changes after a restart.
    echo "Port 50002 can't be used in Fulcrum's container, so it will be restarted: $(docker logs "$listener" 2>&1)"
    docker run --rm --network container:fulcrum --entrypoint netstat "$image" -tan
    docker restart fulcrum
  fi
  docker rm --force "$listener" >/dev/null
  return "$result"
}

# Fulcrum's ports must only be available in the selected address
function has_electrum_ports() {
  local address=""
  if [ "${TEST_ELECTRUM:-}" = "network" ]; then
    address=$(ip -4 route get 1.1.1.1 | sed -n 's/.* src \([0-9.]*\).*/\1/p')
    [ -n "$address" ] || return 1
  fi
  [ "$(docker port fulcrum | cut -d ' ' -f 3 | sort | xargs)" = "${address:+$address:50001 $address:50002}" ] || return 1
  [ -z "$address" ] || reaches_fulcrum "$address"
}

# Hatafuri only calculates prices on mainnet, so this checks that it's connected to bitcoind and says it's on testnet
function has_price_service() {
  curl -s --max-time 10 http://127.0.0.1:8090/price.json | grep -q '"wrong_chain:testnet4"'
}

function has_price_service_in_tor() {
  local address
  address=$(docker exec hatafuri-tor cat /var/lib/tor/hatafuri/hostname) || return 1
  curl -s --max-time 60 --socks5-hostname 172.28.1.4:9050 "http://$address/price.json" | grep -q '"wrong_chain:testnet4"'
}

function has_no_price_service() { ! docker inspect hatafuri >/dev/null 2>&1; }

function hatafuri_cli() {
  docker exec bitcoind bitcoin-cli -rpcconnect=bitcoind -rpcport=28256 -rpcuser=hatafuri \
    -rpcpassword="$(sed -n 's/^BITCOIND_RPC_PASSWORD=//p' /opt/dojo/hatafuri/hatafuri.conf)" "$@" 2>&1
}

function has_restricted_login() {
  hatafuri_cli getblockcount | grep -qE '^[0-9]+$' && hatafuri_cli getpeerinfo | grep -q 'HTTP error 403'
}

# Dojo's login uses methods which Hatafuri's can't
function has_dojo_login() { bitcoin_cli getpeerinfo | grep -q '^\['; }

# mempool_db_init is the only container which is expected to finish. It doesn't have a fixed name.
function is_everything_running() {
  local containers
  containers=$(docker ps --all --format '{{.Names}} {{.Status}}' | grep -v '^my-dojo-mempool_db_init-1 Exited (0) ')
  [ "$(wc -l <<<"$containers")" -ge 8 ] && ! grep -qv '^[a-z_-]* Up ' <<<"$containers"
}

check "bitcoind is running on testnet" is_testnet
check "the onion address was created" has_onion_address
check "bitcoind has peers" has_peers
# It gets the block headers from one peer before the blocks. If it stalls, which can happen with Tor, bitcoind only uses
# another one after about 17 minutes in testnet.
check "bitcoind is downloading blocks" has_blocks 30
check "the maintenance tool is served" has_maintenance_tool
check "the generated admin key is accepted" accepts_admin_key
check "the default admin key is rejected" rejects_default_key
if [ "${TEST_EXPLORER:-}" = "mempool" ]; then
  check "the Mempool explorer is served" has_mempool
fi
check "the Electrum server is only available where it was selected" has_electrum_ports
check "Dojo isn't restricted in bitcoind" has_dojo_login
if [ "${TEST_HATAFURI:-}" = "tor" ]; then
  check "the price service is connected to bitcoind" has_price_service
  check "the price service can only read from bitcoind" has_restricted_login
  check "the price service is available through Tor" has_price_service_in_tor 20
else
  check "the price service isn't installed" has_no_price_service
fi
check "all containers are running" is_everything_running

docker ps --all --format 'table {{.Names}}\t{{.Status}}'
docker ps --all --quiet | xargs docker inspect --format '{{.Name}} restarted {{.RestartCount}} times'
exit "$failures"

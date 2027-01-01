#! /usr/bin/env bash

# Install an old version of Dojo on testnet without the installer, and add some data to it, to test the upgrade.
# Usage: old-dojo.sh <version> <directory>

set -euo pipefail
version="$1"
directory="$2"

# Commits of bitcoin-core/guix.sigs with the keys which signed the version of Bitcoin Core used by each version of Dojo
declare -A builder_keys=(
  [1.28.2]=553883eccb14288364b8d8b4ba536566f84595f5
  [1.29.3]=3b667ee3ebb3dcd9e1990cf03e38a0935eec1683
)
keys=${builder_keys[$version]}

git clone --quiet --depth 1 --branch "v$version" https://github.com/Dojo-Open-Source-Project/samourai-dojo.git "$directory" 2>/dev/null
cd "$directory/docker/my-dojo"
sed -i -e "s|archive/refs/heads/main.tar.gz|archive/$keys.tar.gz|" -e "s|guix.sigs-main/|guix.sigs-$keys/|" bitcoin/Dockerfile

# The home directory of this old image isn't created anymore by the current version of its base image
if [ -f indexer/Dockerfile ]; then
  # shellcheck disable=SC2016
  sed -i 's|mkdir "$INDEXER_HOME/|install -d -o indexer -g indexer "$INDEXER_HOME" "$INDEXER_HOME/|' indexer/Dockerfile
  grep -q 'install -d' indexer/Dockerfile
fi

# The settings have to be in the templates until 1.28, which are copied by the install command
sed -i 's/^COMMON_BTC_NETWORK=.*/COMMON_BTC_NETWORK=testnet/' conf/docker-common.conf.tpl
sed -i 's/^BITCOIND_DB_CACHE=.*/BITCOIND_DB_CACHE=777/' conf/docker-bitcoind.conf.tpl
sed -i 's/^INDEXER_INSTALL=.*/INDEXER_INSTALL=on/' conf/docker-indexer.conf.tpl
sed -i 's/^NODE_ACTIVE_INDEXER=.*/NODE_ACTIVE_INDEXER=local_indexer/' conf/docker-node.conf.tpl

# The oldest version keeps the default indexer (since removed) and the default passwords
if [ "$version" != "1.28.2" ]; then
  sed -i 's/^INDEXER_TYPE=.*/INDEXER_TYPE=fulcrum/' conf/docker-indexer.conf.tpl
  sed -i 's/^EXPLORER_TYPE=.*/EXPLORER_TYPE=mempool_space/' conf/docker-explorer.conf.tpl
  sed -i -e 's/^NODE_API_KEY=.*/NODE_API_KEY=testApiKey/' -e 's/^NODE_ADMIN_KEY=.*/NODE_ADMIN_KEY=testAdminKey/' \
    -e 's/^NODE_JWT_SECRET=.*/NODE_JWT_SECRET=testJwtSecret/' conf/docker-node.conf.tpl
fi

./dojo.sh install --auto --nolog

echo "Waiting for the database and the blockchain..."
for _ in {1..240}; do # the peers can be very slow, as they are accessed through Tor
  height=$(docker exec bitcoind sh -c 'bitcoin-cli -rpcconnect=bitcoind -rpcport="$BITCOIND_RPC_PORT" -rpcuser="$BITCOIND_RPC_USER" -rpcpassword="$BITCOIND_RPC_PASSWORD" getblockcount' 2>/dev/null || echo 0)
  if [ "$height" -gt 1000 ] && docker exec db sh -c 'MYSQL_PWD="$MYSQL_ROOT_PASSWORD" mariadb -u root "$MYSQL_DATABASE" -e "
      CREATE TABLE IF NOT EXISTS upgrade_test (value VARCHAR(20)); INSERT INTO upgrade_test VALUES (\"still here\")"'; then
    break
  fi
  height=0
  sleep 5
done
[ "$height" -gt 1000 ]

grep -qx COMMON_BTC_NETWORK=testnet conf/docker-common.conf

# What upgraded.sh compares
mkdir -p ~/before
echo "$height" >~/before/height
docker exec tor cat /var/lib/tor/hsv3dojo/hostname >~/before/onion
docker volume inspect --format '{{.CreatedAt}}' my-dojo_data-bitcoind my-dojo_data-mysql my-dojo_data-tor >~/before/volumes
cp -r conf ~/before/conf
echo "OK: Dojo $version is running with $height blocks"

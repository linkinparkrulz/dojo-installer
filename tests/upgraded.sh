#! /usr/bin/env bash

# Check that the upgrade kept the data and settings of the Dojo installed by old-dojo.sh
# Usage: upgraded.sh <old version> <old directory>

version="$1"
directory="$2"
conf=/opt/dojo/samourai-dojo/docker/my-dojo/conf
# There may be several, as a failed upgrade also creates one
backup=$(find /opt/dojo/backups -maxdepth 1 -name "*-v$version" | sort | tail -n 1)
failures=0

function check() {
  if eval "$2"; then
    echo "OK: $1"
  else
    echo "FAILED: $1"
    failures=$((failures + 1))
  fi
}

function same_setting() {
  [ "$(grep "^$2=" "$conf/$1")" = "$(grep "^$2=" ~/before/conf/"$1")" ]
}

function get_height() {
  docker exec bitcoind sh -c 'bitcoin-cli -rpcconnect=bitcoind -rpcport="$BITCOIND_RPC_PORT" -rpcuser="$BITCOIND_RPC_USER" -rpcpassword="$BITCOIND_RPC_PASSWORD" getblockcount'
}

latest=$(git ls-remote --tags --refs https://github.com/Dojo-Open-Source-Project/samourai-dojo.git | grep -oE 'v[0-9]+\.[0-9]+\.[0-9]+$' | sort -V | tail -n 1)
check "the latest version is running" "docker inspect --format '{{.Config.Image}}' nodejs | grep -qxF 'samouraiwallet/dojo-nodejs:${latest#v}'"
check "it runs from /opt/dojo" "docker inspect --format '{{index .Config.Labels \"com.docker.compose.project.working_dir\"}}' db | grep -qx /opt/dojo/samourai-dojo/docker/my-dojo"
check "the volumes weren't replaced" "docker volume inspect --format '{{.CreatedAt}}' my-dojo_data-bitcoind my-dojo_data-mysql my-dojo_data-tor | cmp -s - ~/before/volumes"
check "the blocks were kept" "[ \$(get_height) -ge \$(cat ~/before/height) ]"
check "the onion address was kept" "docker exec tor cat /var/lib/tor/hsv3dojo/hostname | cmp -s - ~/before/onion"
check "the data in the database was kept" "docker exec db sh -c 'MYSQL_PWD=\"\$MYSQL_ROOT_PASSWORD\" mariadb -u root \"\$MYSQL_DATABASE\" -e \"SELECT * FROM upgrade_test\"' | grep -q 'still here'"
check "the database was saved" "zcat '$backup/database.sql.gz' | grep -q 'still here'"
check "the config was saved" "diff -r ~/before/conf '$backup/conf' >/dev/null"
check "the previous directory was kept" "[ -f '$directory/docker/my-dojo/conf/docker-node.conf' ]"
check "the dbcache was kept" "same_setting docker-bitcoind.conf BITCOIND_DB_CACHE"
check "the database passwords were kept" "same_setting docker-mysql.conf MYSQL_PASSWORD && same_setting docker-mysql.conf MYSQL_ROOT_PASSWORD"
check "the config is private" "[ -z \"\$(find $conf -name '*.conf' -perm /077)\" ]"
check "Fulcrum is running" "docker ps --format '{{.Names}}' | grep -qx fulcrum"

if [ "$version" = "1.28.2" ]; then
  check "the default passwords were replaced" "! same_setting docker-node.conf NODE_ADMIN_KEY && ! same_setting docker-node.conf NODE_API_KEY && ! same_setting docker-node.conf NODE_JWT_SECRET"
  check "the explorer is still installed" "docker ps --format '{{.Names}}' | grep -qx explorer"
  check "the removed indexer is gone" "! docker ps --all --format '{{.Names}}' | grep -q indexer"
else
  check "the passwords were kept" "same_setting docker-node.conf NODE_ADMIN_KEY && same_setting docker-node.conf NODE_API_KEY && same_setting docker-node.conf NODE_JWT_SECRET"
  check "the explorer is still Mempool" "docker ps --format '{{.Names}}' | grep -qx mempool_web"
fi
exit "$failures"

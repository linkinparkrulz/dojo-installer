#! /usr/bin/env bash

# Check the control screen of the installer. Dojo must be running.

cd "$(dirname "${BASH_SOURCE[0]}")" || exit 1
conf=/opt/dojo/samourai-dojo/docker/my-dojo/conf

function get_conf() {
  grep "^$2=" "$conf/$1" | cut -d '=' -f 2
}

function get_address() {
  docker exec "$1" cat "/var/lib/tor/$2/hostname"
}

output=$(mktemp)
./control.exp "$output" || exit 1

dojo=$(get_address tor hsv3dojo)
explorer=$(get_address tor hsv3explorer)
expected=(
  "{\"pairing\":{\"type\":\"dojo.api\",\"version\":\"$(docker inspect --format '{{.Config.Image}}' nodejs | cut -d ':' -f 2)\",\"apikey\":\"$(get_conf docker-node.conf NODE_API_KEY)\",\"url\":\"http://$dojo/test/v2\"},\"explorer\":{\"type\":\"explorer.$(get_conf docker-explorer.conf EXPLORER_TYPE)\",\"url\":\"http://$explorer\"}}"
  "http://$dojo/admin/"
  "$(get_conf docker-node.conf NODE_ADMIN_KEY)"
  "http://$explorer"
  "$(get_address tor hsv3electrum):50001:t"
)
if [ "${TEST_HATAFURI:-}" = "tor" ]; then
  expected+=("http://$(get_address hatafuri-tor hatafuri)/price.json")
fi

if ! diff <(printf '%s\n' "${expected[@]}") <(./read-qr.py "$output"); then
  echo "FAILED: the QR codes are different"
  exit 1
fi
echo "OK: the ${#expected[@]} QR codes can be read"

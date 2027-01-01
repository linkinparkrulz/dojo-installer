#! /usr/bin/env bash

# Check that Dojo's data is in the drive selected by install.exp, and that Docker needs it to start.
# The argument is the image file mounted in TEST_DRIVE. This simulates a reboot, with and without the drive.

image="$1"

function fail() {
  echo "FAILED: $1"
  exit 1
}

[ "$(docker info --format '{{.DockerRootDir}}')" = "$TEST_DRIVE/dojo-docker" ] || fail "Docker doesn't use the drive"
sudo test -d "$TEST_DRIVE/dojo-docker/volumes/my-dojo_data-bitcoind/_data" || fail "the blockchain isn't in the drive"
echo "OK: the blockchain is in the drive"

sudo systemctl stop docker.socket docker.service
sudo umount "$TEST_DRIVE"
sudo mv "$image" "$image.missing"
sudo systemctl start docker.service && fail "Docker started without the drive"
echo "OK: Docker doesn't start without the drive"

sudo mv "$image.missing" "$image"
sudo systemctl reset-failed
sudo systemctl start docker.service || fail "Docker didn't start with the drive"
mountpoint -q "$TEST_DRIVE" || fail "the drive wasn't mounted"
echo "OK: Docker starts with the drive"

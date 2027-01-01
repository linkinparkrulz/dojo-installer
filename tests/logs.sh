#! /usr/bin/env bash

# Show the state of the machine after a failed test

df -h / /var/lib/docker
docker ps --all
for container in $(docker ps --all --format '{{.Names}}'); do
  echo "::group::$container"
  docker logs --tail 60 "$container" 2>&1
  echo "::endgroup::"
done
journalctl --no-pager --unit docker.service --lines 40
true

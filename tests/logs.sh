#! /usr/bin/env bash

# Show the state of the machine after a failed test

df -h / /var/lib/docker
cat /etc/fstab
systemctl --failed --no-pager
docker ps --all
for container in $(docker ps --all --format '{{.Names}}'); do
  echo "::group::$container"
  docker logs --tail 60 "$container" 2>&1
  echo "::endgroup::"
done
journalctl --no-pager --boot --identifier systemd --priority warning --lines 40
journalctl --no-pager --unit docker.service --lines 40
true

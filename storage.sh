#! /usr/bin/env bash

if [ -n "${GUARD_STORAGE_INCLUDED:-}" ]; then
  return
fi

GUARD_STORAGE_INCLUDED=1

source "system.sh"
source "settings.sh"
source "prompt.sh"

DOCKER_CONFIG_FILE="/etc/docker/daemon.json"
DOCKER_MOUNT_FILE="/etc/systemd/system/docker.service.d/dojo-storage.conf"

# Whether the user already chose where to store Docker's data
storage_chosen=""

function get_docker_dir() {
  docker info --format '{{.DockerRootDir}}' 2>/dev/null
}

# Return whether Docker's data can be moved without hiding existing data or settings
function can_move_docker() {
  [ ! -e "$DOCKER_CONFIG_FILE" ] &&
    is_installed systemctl &&
    [ -z "$(docker ps --all --quiet)" ] &&
    [ -z "$(docker image ls --quiet)" ] &&
    [ -z "$(docker volume ls --quiet)" ]
}

# Print the mount points of the drives, other than the one used by Docker, which are mounted on every boot
function list_drives() {
  local docker_mount
  docker_mount=$(findmnt --noheadings --output TARGET --target "$(get_docker_dir)")

  local mount_point
  findmnt --real --raw --noheadings --options rw --types ext4,xfs,btrfs --output TARGET | sort -u |
    while read -r mount_point; do
      # Raw output escapes the spaces and other special characters, which are better avoided
      if [[ "$mount_point" != "$docker_mount" && "$mount_point" =~ ^/[A-Za-z0-9._/-]+$ && "$mount_point" != /boot* ]] &&
        findmnt --fstab --mountpoint "$mount_point" >/dev/null; then
        echo "$mount_point"
      fi
    done
}

function restart_docker() {
  run_as_root systemctl daemon-reload
  # Docker can't be restarted after several failures in a row. This returns an error if there's nothing to reset.
  run_as_root systemctl reset-failed docker.service 2>/dev/null
  run_as_root systemctl restart docker.service
}

# Make Docker store its data in the given drive
function move_docker() {
  local mount_point="$1"
  local directory="$mount_point/dojo-docker"

  # Without the mount requirement, Docker would start with no data if the drive failed to mount.
  # It also makes this fail if the drive depends on another entry of /etc/fstab which is broken (such as its parent
  # directory), which is intended: the drive is mounted now, but it wouldn't be after a reboot.
  run_as_root mkdir -p "$directory" "$(dirname "$DOCKER_CONFIG_FILE")" "$(dirname "$DOCKER_MOUNT_FILE")" &&
    echo "{ \"data-root\": \"$directory\" }" | run_as_root tee "$DOCKER_CONFIG_FILE" >/dev/null &&
    printf '[Unit]\nRequiresMountsFor=%s\n' "$mount_point" | run_as_root tee "$DOCKER_MOUNT_FILE" >/dev/null &&
    restart_docker &&
    [ "$(get_docker_dir)" = "$directory" ] &&
    return 0

  echo "Docker couldn't use $directory, restoring its configuration" >&2
  run_as_root rm -f "$DOCKER_CONFIG_FILE" "$DOCKER_MOUNT_FILE"
  restart_docker
  return 1
}

# Let the user choose the drive, if there's more than one and Docker isn't being used yet
function choose_storage() {
  [ -z "$storage_chosen" ] && can_move_docker || return 0

  local drives
  mapfile -t drives < <(list_drives)
  [ ${#drives[@]} -ne 0 ] || return 0

  # The options are numbered because menubox returns them in lowercase, which could break the paths
  local locations
  locations=("$(get_docker_dir)" "${drives[@]}")
  local options=()
  local i
  for i in "${!locations[@]}"; do
    options+=("$((i + 1))" "  ${locations[i]} ($(get_available_disk "${locations[i]}") GB available)")
  done

  local choice
  choice=$(menubox "Storage" "Where should the blockchain and the rest of Dojo's data be stored?\n\nAbout $(get_required_disk) GB is needed for $(get_network), preferably on an SSD. This is hard to change later.\n\nOnly drives which are mounted on every boot (listed in /etc/fstab) are displayed." "${options[@]}") || return 1

  local location="${locations[choice - 1]}"
  if [ "$choice" -ne 1 ] && ! move_docker "$location"; then
    msgbox "Storage" "Docker couldn't be configured to use $location.\n\nIts previous configuration was restored. Check that /etc/fstab has no broken entries, as they could prevent the drive from being mounted on the next boot."
    return 1
  fi
  storage_chosen="yes"
}

# Warn if the disk used by Docker looks too small for the selected network
function check_disk_space() {
  local docker_dir available_gb
  docker_dir=$(get_docker_dir)
  available_gb=$(get_available_disk "$docker_dir")
  [ -n "$available_gb" ] || return 0

  local required_gb
  required_gb=$(get_required_disk)
  [ "$available_gb" -ge "$required_gb" ] && return 0

  confirmbox --default-no "Low Disk Space" "Docker stores its data in $docker_dir, which has $available_gb GB available.\n\nAbout $required_gb GB is needed for $(get_network). If the disk fills up, Dojo will stop working.\n\nTo use another drive, mount it, add it to /etc/fstab and run the installer again.\n\nContinue anyway?"
}

#! /usr/bin/env bash

if [ -n "${GUARD_DOJO_FILES_INCLUDED:-}" ]; then
  return
fi

GUARD_DOJO_FILES_INCLUDED=1

source "settings.sh"
source "system.sh"

# Dojo's build verifies Bitcoin Core's signatures with the latest version of its builders' keys, and fails if any of them
# is missing. That happens when a builder changes their key after the release, so use the keys from a fixed commit instead.
# All the signatures are still verified. This commit has the keys for Bitcoin Core 32.1, used by Dojo 1.30.0.
BITCOIN_BUILDER_KEYS_COMMIT="66a61b7eea6236fd3d38ee76cde3216771c8233c"

function pin_bitcoin_builder_keys() {
  local file="$1"

  sed -i \
    -e "s|/guix.sigs/archive/refs/heads/main.tar.gz|/guix.sigs/archive/$BITCOIN_BUILDER_KEYS_COMMIT.tar.gz|" \
    -e "s|guix.sigs-main/|guix.sigs-$BITCOIN_BUILDER_KEYS_COMMIT/|" "$file"

  [ "$(grep -c "$BITCOIN_BUILDER_KEYS_COMMIT" "$file")" -eq 2 ]
}

# Remove the access control list (extra permissions) of a directory, which can be inherited from its parent directory.
# Otherwise, Dojo's files would also inherit it, and Docker copies it to the images, where it replaces the permissions set
# by the Dockerfiles. Dojo's containers can't start then, as their scripts aren't executable.
function remove_acl() {
  local directory="$1"
  local permissions
  permissions=$(ls -ld "$directory") || return 1
  [[ "$permissions" =~ ^[^\ ]*\+ ]] || return 0

  if ! is_installed setfacl; then
    run_as_root apt-get update && run_as_root apt-get install -y acl || return 1
  fi
  setfacl --remove-all "$directory"
}

# Create the directory where Dojo is installed, owned by the current user
function create_dojo_home() {
  if [ ! -d "$DOJO_HOME" ]; then
    run_as_root mkdir -p "$DOJO_HOME" && run_as_root chown "$(id -u):$(id -g)" "$DOJO_HOME" || return 1
  fi

  if [ ! -w "$DOJO_HOME" ]; then
    echo "$DOJO_HOME belongs to another user" >&2
    return 1
  fi
  remove_acl "$DOJO_HOME" && chmod 755 "$DOJO_HOME" || return 1
  mkdir -p "$DOJO_HOME/backups" && chmod 700 "$DOJO_HOME/backups"
}

# Create and print a new directory for a backup
function create_backup_dir() {
  local directory
  directory="$DOJO_HOME/backups/$(date +%Y%m%d-%H%M%S)-$1"
  mkdir "$directory" && echo "$directory"
}

# Put the version of Dojo which the installer was made for in $DOJO_STAGING_DIR.
# The files of the submodule aren't used directly or modified, as previous versions of the installer ran Dojo from there.
function download_dojo() {
  echo "Downloading Dojo v$DOJO_VERSION..."

  local commit
  commit=$(git rev-parse --verify --quiet HEAD:samourai-dojo) || return 1

  if [ ! -e samourai-dojo/.git ]; then
    git submodule update --init samourai-dojo || return 1
  fi
  if ! git -C samourai-dojo cat-file -e "$commit^{commit}" 2>/dev/null; then
    git -C samourai-dojo fetch --depth 1 origin "$commit" || return 1
  fi

  rm -rf "$DOJO_STAGING_DIR"
  mkdir "$DOJO_STAGING_DIR" || return 1
  (
    set -o pipefail
    git -C samourai-dojo archive "$commit" | tar -x -C "$DOJO_STAGING_DIR"
  ) &&
    grep -qx "DOJO_VERSION_TAG=$DOJO_VERSION" "$DOJO_STAGING_DIR/docker/my-dojo/.env" &&
    pin_bitcoin_builder_keys "$DOJO_STAGING_DIR/docker/my-dojo/bitcoin/Dockerfile"
}

# Move the files from $DOJO_STAGING_DIR to their final location. The existing ones, if any, are kept in the backups.
function deploy_dojo() {
  local backup_dir
  if [ -e "$DOJO_DIR" ]; then
    backup_dir=$(create_backup_dir replaced) && mv "$DOJO_DIR" "$backup_dir/" || return 1
  fi
  mv "$DOJO_STAGING_DIR" "$DOJO_DIR"
}

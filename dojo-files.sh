#! /usr/bin/env bash

if [ -n "${GUARD_DOJO_FILES_INCLUDED:-}" ]; then
  return
fi

GUARD_DOJO_FILES_INCLUDED=1

source "settings.sh"
source "system.sh"

DOJO_REPOSITORY="https://github.com/Dojo-Open-Source-Project/samourai-dojo.git"

# Find the latest release of Dojo, which is the one that will be installed
function find_latest_dojo() {
  echo "Looking for the latest version of Dojo..."

  local tags
  tags=$(GIT_TERMINAL_PROMPT=0 timeout 30 git ls-remote --tags --refs "$DOJO_REPOSITORY" "v*") || return 1
  DOJO_VERSION=$(sed -nE 's|.*\srefs/tags/v([0-9]+\.[0-9]+\.[0-9]+)$|\1|p' <<<"$tags" | sort -V | tail -n 1)
  [ -n "$DOJO_VERSION" ]
}

# Return whether the downloaded release was signed by Dojo's developers.
# Their key has the fingerprint published in https://dojo-osp.org/pgp: E53AD419B242822F19E23C6D3033D463D6E544F6
function verify_dojo() {
  if ! is_installed gpg; then
    run_as_root apt-get update && run_as_root apt-get install -y gpg || return 1
  fi

  # Use a temporary keyring, which only has that key
  local keyring result=1
  keyring=$(mktemp -d) || return 1
  gpg --homedir "$keyring" --batch --quiet --import dojocoder.asc &&
    GNUPGHOME="$keyring" git -C "$DOJO_STAGING_DIR" -c gpg.program=gpg verify-tag "v$DOJO_VERSION" &&
    result=0
  rm -rf "$keyring"
  return "$result"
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

# Put the latest release of Dojo in $DOJO_STAGING_DIR
function download_dojo() {
  echo "Downloading Dojo v$DOJO_VERSION..."

  rm -rf "$DOJO_STAGING_DIR"
  git -c advice.detachedHead=false clone --quiet --depth 1 --branch "v$DOJO_VERSION" "$DOJO_REPOSITORY" "$DOJO_STAGING_DIR" || return 1

  # The version is part of the signed files, so this also makes sure that it isn't another release with a different name
  if ! verify_dojo || ! grep -qx "DOJO_VERSION_TAG=$DOJO_VERSION" "$DOJO_STAGING_DIR/docker/my-dojo/.env"; then
    echo "The download isn't a release signed by Dojo's developers, so it won't be used" >&2
    rm -rf "$DOJO_STAGING_DIR"
    return 1
  fi
  rm -rf "$DOJO_STAGING_DIR/.git"
}

# Move the files from $DOJO_STAGING_DIR to their final location. The existing ones, if any, are kept in the backups.
function deploy_dojo() {
  local backup_dir
  if [ -e "$DOJO_DIR" ]; then
    backup_dir=$(create_backup_dir replaced) && mv "$DOJO_DIR" "$backup_dir/" || return 1
  fi
  mv "$DOJO_STAGING_DIR" "$DOJO_DIR"
}

#! /usr/bin/env bash

if [ -n "${GUARD_UPGRADE_INCLUDED:-}" ]; then
  return
fi

GUARD_UPGRADE_INCLUDED=1

source "prompt.sh"
source "settings.sh"
source "system.sh"
source "dependencies.sh"
source "dojo-files.sh"
source "hatafuri.sh"

# Older versions may need additional steps, and the upgrade hasn't been tested with them
MIN_UPGRADE_VERSION="1.28.0"

# Free space (GB) needed to build the new version
UPGRADE_DISK=20

# Return whether Docker contains data (e.g. blockchain, database) from a Dojo installation
function is_dojo_installed() {
  docker volume ls --format '{{.Name}}' 2>/dev/null | grep -q '^my-dojo_data-'
}

function is_dojo_dir() {
  [ -f "$1/dojo.sh" ] && [ -f "$1/conf/docker-node.conf" ]
}

# Print the docker/my-dojo directory of the installed Dojo, which Docker knows if its containers exist
function find_dojo_dir() {
  local directory
  for directory in \
    "$(docker inspect --format '{{index .Config.Labels "com.docker.compose.project.working_dir"}}' db 2>/dev/null)" \
    "$MY_DOJO_DIR" \
    "$PWD/samourai-dojo/docker/my-dojo"; do
    if [ -n "$directory" ] && is_dojo_dir "$directory"; then
      echo "$directory"
      return
    fi
  done
  return 1
}

# Print the version of the installed Dojo. The one of the container is preferred, as the files could have been updated.
function get_installed_version() {
  local directory="$1"
  local version
  version=$(docker inspect --format '{{.Config.Image}}' nodejs 2>/dev/null | sed -n 's|^samouraiwallet/dojo-nodejs:||p')
  [ -n "$version" ] || version=$(sed -n 's/^DOJO_VERSION_TAG=//p' "$directory/.env")
  echo "$version"
}

# Return whether the first version is older than the second one
function is_older() {
  [ "$1" != "$2" ] && [ "$(printf '%s\n' "$1" "$2" | sort -V | head -n 1)" = "$1" ]
}

# Print the value of a key in a config file
function get_conf() {
  sed -n "s/^$2=//p" "$1" | head -n 1
}

# Return whether the API of the installed Dojo has any of Dojo's default passwords.
# They can't be read from the installed templates, as users had to put their own passwords there until 1.28.
function has_default_passwords() {
  grep -qxE 'NODE_API_KEY=myApiKey|NODE_ADMIN_KEY=myAdminKey|NODE_JWT_SECRET=myJwtSecret' "$1/conf/docker-node.conf"
}

# Return whether the installed Dojo uses an indexer which was removed from Dojo
function has_removed_indexer() {
  local file="$1/conf/docker-indexer.conf"
  [ "$(get_conf "$file" INDEXER_INSTALL)" = "on" ] && [[ ! "$(get_conf "$file" INDEXER_TYPE)" =~ ^(fulcrum|electrs)$ ]]
}

# Save the config files and the database in the given directory
function backup_dojo() {
  local directory="$1"
  local backup_dir="$2"

  echo "Saving a backup in $backup_dir..."
  cp -a "$directory/conf" "$backup_dir/conf" || return 1

  if [ "$(docker inspect --format '{{.State.Running}}' db 2>/dev/null)" != "true" ]; then
    echo "The database wasn't saved, as Dojo isn't running"
    return 0
  fi

  # The commands are run by the shell of the container, which has the variables
  # shellcheck disable=SC2016
  (
    umask 077
    set -o pipefail
    docker exec db sh -c '
      dump=$(command -v mariadb-dump || command -v mysqldump) &&
        MYSQL_PWD="$MYSQL_ROOT_PASSWORD" "$dump" --user=root --single-transaction --quick "$MYSQL_DATABASE"
    ' | gzip >"$backup_dir/database.sql.gz"
  )
}

# Copy the settings of the installed Dojo to the new version, using Dojo's own function.
# dojo.sh also does it, but too late: it chooses the services to run before adding the new settings, so it would remove
# the block explorer when upgrading from 1.28.
function migrate_config() {
  local old_conf_dir="$1/conf"
  local new_dir="$DOJO_STAGING_DIR/docker/my-dojo"

  cp "$old_conf_dir"/*.conf "$new_dir/conf/" && chmod 600 "$new_dir"/conf/*.conf || return 1
  (
    cd "$new_dir" || exit 1
    source "install/upgrade-scripts.sh"
    update_config_files
  ) || return 1
  chmod 600 "$new_dir"/conf/*.conf*

  # Make sure that no setting was lost or changed
  local file name key value errors=0
  for file in "$old_conf_dir"/*.conf; do
    name=$(basename "$file")
    while IFS= read -r key; do
      value=$(get_conf "$file" "$key")
      if grep -q "^$key=" "$new_dir/conf/$name.tpl" && [ "$(get_conf "$new_dir/conf/$name" "$key")" != "$value" ]; then
        echo "$key in $name couldn't be copied, maybe because of its special characters" >&2
        errors=1
      fi
    done < <(sed -n 's/^\([A-Z0-9_]*\)=.*/\1/p' "$file")
  done
  return "$errors"
}

# Build the new version while the installed one is still running
function build_dojo() (
  cd "$DOJO_STAGING_DIR/docker/my-dojo" || exit 1
  # dojo.sh has no command to only build the images, but it can be sourced to use its functions
  bash -c 'source ./dojo.sh version && docker_build'
)

# Give a second name to the images of the installed Dojo, ending in "-installed".
# Some parts have the same version in the new Dojo, so building it moves their names to the new images. These would then
# be used the next time that the installed Dojo is started, and Docker can delete images which have no name.
function keep_images() {
  local containers id name
  mapfile -t containers < <(docker ps -aq --filter label=com.docker.compose.project=my-dojo)
  [ ${#containers[@]} -ne 0 ] || return 0

  while read -r id name; do
    docker tag "$id" "$name-installed" && kept_images+=("$name")
  done < <(docker inspect --format '{{.Image}} {{.Config.Image}}' "${containers[@]}" | grep ' samouraiwallet/')
}

# Undo the changes of the build to the names of the images
function restore_images() {
  local name
  for name in "${kept_images[@]}"; do
    docker tag "$name-installed" "$name" || echo "Couldn't restore the image $name" >&2
  done
  forget_images
}

function forget_images() {
  local name
  for name in "${kept_images[@]}"; do
    docker rmi "$name-installed" >/dev/null 2>&1 # Dojo may have already deleted it after upgrading
  done
  kept_images=()
}

# Make sure that the scripts which start the new containers can be run, before stopping the installed Dojo
function check_images() (
  cd "$DOJO_STAGING_DIR/docker/my-dojo" || exit 1

  local images image
  images=$(bash -c 'source ./dojo.sh version >/dev/null && eval "$docker_compose $(select_yaml_files) config --images"') || exit 1
  images=$(grep -E '/dojo-(bitcoind|electrs|fulcrum|soroban|tor):' <<<"$images") || exit 1
  for image in $images; do
    if ! docker run --rm --network none --entrypoint test "$image" -x /restart.sh; then
      echo "The containers of $image can't be started" >&2
      exit 1
    fi
  done
)

function stop_dojo() (
  cd "$1" && ./dojo.sh stop
)

function run_dojo_upgrade() (
  cd "$MY_DOJO_DIR" && ./dojo.sh upgrade --auto --nolog
)

# The installed Dojo hasn't been changed or stopped when this is used
function upgrade_cancelled() {
  trap - INT
  restore_images
  echo >&2
  echo "Upgrade failed: $1" >&2
  echo "See the messages above for details. Your Dojo wasn't changed, and is still running if it was before." >&2
  exit 1
}

function upgrade_failed() {
  echo >&2
  echo "Upgrade failed: $1" >&2
  echo "See the messages above for details. Your Dojo may be stopped, but its data is still in Docker." >&2
  echo "Run the installer again to retry. Don't start the previous version, as it may not support the upgraded data." >&2
  echo "The previous configuration is in $2" >&2
  exit 1
}

# Only returns if the upgrade couldn't start. Exits otherwise.
function upgrade_dojo() {
  check_docker_access || return 1

  local directory
  if ! directory=$(find_dojo_dir); then
    directory=$(inputbox "Upgrade" "The directory of your Dojo couldn't be found.\n\nEnter the path of its docker/my-dojo directory:" "")
    [ -n "$directory" ] || return 1
    if ! is_dojo_dir "$directory"; then
      msgbox "Upgrade" "There isn't an installed Dojo in that directory.\n\nIt must contain dojo.sh and your configuration, in conf/docker-node.conf."
      return 1
    fi
  fi

  local version
  version=$(get_installed_version "$directory")
  if [[ ! "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || is_older "$version" "$MIN_UPGRADE_VERSION"; then
    msgbox "Upgrade" "Your Dojo (version ${version:-unknown}) is too old for this installer, which can upgrade version $MIN_UPGRADE_VERSION or later.\n\nPlease follow Dojo's upgrade instructions instead."
    return 1
  fi
  if is_older "$DOJO_VERSION" "$version"; then
    msgbox "Upgrade" "Your Dojo (version $version) is newer than the latest release ($DOJO_VERSION), so there's nothing to upgrade."
    return 1
  fi

  if [ "$version" = "$DOJO_VERSION" ]; then
    confirmbox --default-no "Upgrade" "Your Dojo is up to date (version $version).\n\nInstall the same version again, keeping its data and settings? This can help if a previous upgrade failed." || return 1
  else
    confirmbox "Upgrade" "Dojo will be upgraded from version $version to $DOJO_VERSION.\n\nThe blockchain, database, onion addresses and settings are kept. Any changes that you made to Dojo's own files are not.\n\nIt will keep running while the new version is built, and will then be stopped for a few minutes. It can't be downgraded afterwards.\n\nCurrent directory: $directory\nNew directory: $MY_DOJO_DIR\n\nProceed with the upgrade?" || return 1
  fi

  local new_indexer=""
  if has_removed_indexer "$directory"; then
    confirmbox --default-no "Indexer" "Your Dojo uses $(get_conf "$directory/conf/docker-indexer.conf" INDEXER_TYPE), which was removed from Dojo.\n\nIt will be replaced by Fulcrum, which has to index the blockchain. This can take several days, and wallets may not work properly until it's finished. It also needs about 200 GB of disk space.\n\nContinue?" || return 1
    new_indexer="yes"
  fi

  local new_passwords=""
  if has_default_passwords "$directory"; then
    confirmbox "Default Passwords" "Your Dojo uses Dojo's default passwords, which are public. Anyone who knows its onion address can access it.\n\nReplace them with random ones?\n\nYou'll have to pair your wallets with Dojo again." && new_passwords="yes"
  fi

  local docker_dir available_gb
  docker_dir=$(get_docker_dir)
  available_gb=$(get_available_disk "$docker_dir")
  if [ -n "$available_gb" ] && [ "$available_gb" -lt "$UPGRADE_DISK" ]; then
    confirmbox --default-no "Low Disk Space" "Only $available_gb GB are available in $docker_dir, and the upgrade needs about $UPGRADE_DISK GB.\n\nContinue anyway?" || return 1
  fi

  local backup_dir
  create_dojo_home && backup_dir=$(create_backup_dir "v$version") || upgrade_cancelled "couldn't create $DOJO_HOME"
  if ! backup_dojo "$directory" "$backup_dir"; then
    confirmbox --default-no "Backup" "The configuration and database of your Dojo couldn't be saved.\n\nContinue without a backup?" || upgrade_cancelled "couldn't save a backup"
  fi

  local node_conf="$DOJO_STAGING_DIR/docker/my-dojo/conf/docker-node.conf"
  local indexer_conf="$DOJO_STAGING_DIR/docker/my-dojo/conf/docker-indexer.conf"
  download_dojo || upgrade_cancelled "couldn't download Dojo"
  migrate_config "$directory" || upgrade_cancelled "couldn't copy the settings"
  if [ -n "$new_indexer" ]; then
    set_conf "$indexer_conf" INDEXER_TYPE fulcrum &&
      set_conf "$indexer_conf" INDEXER_BATCH_SUPPORT active &&
      set_conf "$node_conf" NODE_ACTIVE_INDEXER local_indexer || upgrade_cancelled "couldn't change the indexer"
  fi
  if [ -n "$new_passwords" ]; then
    set_conf_password "$node_conf" NODE_API_KEY &&
      set_conf_password "$node_conf" NODE_ADMIN_KEY &&
      set_conf_password "$node_conf" NODE_JWT_SECRET || upgrade_cancelled "couldn't change the passwords"
  fi

  echo "Building Dojo v$DOJO_VERSION..."
  kept_images=()
  keep_images
  trap 'upgrade_cancelled "it was interrupted"' INT
  build_dojo || upgrade_cancelled "couldn't build the new version"
  check_images || upgrade_cancelled "the new version can't be started"
  trap - INT

  # From this point, the installed Dojo is changed
  if is_hatafuri_installed; then
    stop_hatafuri # it uses Dojo's network, which could have to be changed
  fi
  stop_dojo "$directory" || upgrade_failed "couldn't stop Dojo" "$backup_dir"
  deploy_dojo || upgrade_failed "couldn't move the new version to $DOJO_DIR" "$backup_dir"
  run_dojo_upgrade || upgrade_failed "couldn't start the new version" "$backup_dir"
  forget_images

  local hatafuri_failed=""
  if is_hatafuri_installed; then
    set_hatafuri "$([ "$(get_hatafuri_conf COMPOSE_PROFILES)" = "tor" ] && echo tor || echo computer)"
    install_hatafuri || hatafuri_failed="yes"
  fi

  echo
  echo "Dojo was upgraded to v$DOJO_VERSION and is running."
  echo
  echo "Its directory, which contains the configuration and passwords, is now:"
  echo "  $MY_DOJO_DIR"
  if [ "$directory" != "$MY_DOJO_DIR" ]; then
    echo
    echo "Don't use the dojo.sh script of the previous directory anymore, as it could damage the upgraded data:"
    echo "  $directory"
  fi
  if [ -n "$new_passwords" ]; then
    echo
    echo "The passwords were replaced, so you have to pair your wallets again. To see the new admin key:"
    echo "  grep NODE_ADMIN_KEY $MY_DOJO_DIR/conf/docker-node.conf"
  fi
  if is_older "$version" 1.30.0 && [ "$(get_conf "$MY_DOJO_DIR/conf/docker-bitcoind.conf" BITCOIND_INSTALL)" = "on" ]; then
    echo
    echo "Optionally, you can reduce the disk space used by Bitcoin Core. This stops Dojo for a moment, and some"
    echo "transactions may not be found until it's finished, which can take several hours:"
    echo "  cd $MY_DOJO_DIR"
    echo "  ./dojo.sh upgrade-txindex"
  fi
  echo
  if [ -n "$hatafuri_failed" ]; then
    echo "Hatafuri couldn't be upgraded. Dojo works without it. To try again, run the installer and select Price Service."
    echo
  fi
  echo "The previous configuration and database were saved in:"
  echo "  $backup_dir"
  exit
}

function menu_upgrade() {
  if is_installed docker; then
    check_docker_access || return 1
    if is_dojo_installed; then
      upgrade_dojo
      return
    fi
  fi
  msgbox "Upgrade" "There isn't a Dojo installed on this machine."
}

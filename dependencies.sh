#! /usr/bin/env bash

if [ -n "${GUARD_DEPENDENCIES_INCLUDED:-}" ]; then
  return
fi

GUARD_DEPENDENCIES_INCLUDED=1

source "system.sh"
source "settings.sh"
source "prompt.sh"
source "storage.sh"
source "requirements.sh"

DOCKER_DOCS_URL="https://docs.docker.com/engine/install/"

# Print the Docker repository which matches this system ("ubuntu" or "debian") and its codename.
# Derivatives, such as Linux Mint, have the codename of the distribution they're based on.
function get_docker_repository() (
  . /etc/os-release 2>/dev/null

  if [ "$ID" = "ubuntu" ] || [ -n "${UBUNTU_CODENAME:-}" ]; then
    echo "ubuntu ${UBUNTU_CODENAME:-$VERSION_CODENAME}"
  elif [ "$ID" = "debian" ]; then
    echo "debian $VERSION_CODENAME"
  elif [ -n "${DEBIAN_CODENAME:-}" ]; then
    echo "debian $DEBIAN_CODENAME"
  else
    exit 1
  fi
)

# Print the missing programs, one per line
function missing_dependencies() {
  local program
  for program in curl git; do
    is_installed "$program" || echo "$program"
  done

  if ! is_installed docker ||
    ! docker compose version >/dev/null 2>&1 ||
    ! docker buildx version >/dev/null 2>&1; then
    echo "docker"
  fi
}

# Install Docker from its official repository
function install_docker() {
  local distro codename
  read -r distro codename < <(get_docker_repository)
  [ -n "$codename" ] || return 1

  local keyring="/usr/share/keyrings/docker-archive-keyring.asc"
  local repository
  repository="deb [arch=$(dpkg --print-architecture) signed-by=$keyring] https://download.docker.com/linux/$distro $codename stable"

  run_as_root apt-get install -y ca-certificates curl &&
    run_as_root curl -fsSL "https://download.docker.com/linux/$distro/gpg" -o "$keyring" &&
    run_as_root chmod a+r "$keyring" &&
    echo "$repository" | run_as_root tee /etc/apt/sources.list.d/docker.list >/dev/null &&
    run_as_root apt-get update &&
    run_as_root apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin &&
    run_as_root systemctl enable --now docker
}

# Offer to install the missing programs. Return whether everything is installed.
function install_dependencies() {
  local missing
  mapfile -t missing < <(missing_dependencies)
  [ ${#missing[@]} -eq 0 ] && return 0

  confirmbox "Missing Dependencies" "The following programs are missing:\n\n${missing[*]}\n\nInstall them now? This requires sudo access.\n\nDocker will be installed from its official repository, which will be added to your system." || return 1

  run_as_root apt-get update

  local program
  for program in "${missing[@]}"; do
    echo "Installing $program..."
    if [ "$program" = "docker" ]; then
      install_docker
    else
      run_as_root apt-get install -y "$program"
    fi
  done

  mapfile -t missing < <(missing_dependencies)
  if [ ${#missing[@]} -ne 0 ]; then
    msgbox "Missing Dependencies" "These programs couldn't be installed:\n\n${missing[*]}\n\nPlease install them manually and run the installer again. The instructions for Docker are available at:\n$DOCKER_DOCS_URL"
    return 1
  fi
}

function check_docker_access() {
  local error
  error=$(docker info 2>&1 >/dev/null) && return 0

  if [[ "$error" != *"permission denied"* ]]; then
    msgbox "Docker Not Running" "Docker is installed, but it isn't running.\n\nStart it with this command and try again:\n\nsudo systemctl start docker"
    return 1
  fi

  confirmbox "Docker Permissions" "Your user isn't allowed to use Docker.\n\nAdd it to the docker group?\n\nNote: members of this group have root-level access to this machine." || return 1

  if run_as_root usermod -aG docker "$(id -un)"; then
    msgbox "Docker Permissions" "Your user was added to the docker group.\n\nPlease log out, log back in, and run the installer again."
    exit
  fi
  return 1
}

function check_dependencies() {
  check_requirements && install_dependencies && check_docker_access && choose_storage && check_disk_space
}

function check_dependencies_dialog() {
  check_dependencies && msgbox "Dependencies" "Everything needed to install Dojo is available."
}

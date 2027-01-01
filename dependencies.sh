#! /usr/bin/env bash

if [ -n "${GUARD_DEPENDENCIES_INCLUDED:-}" ]; then
  return
fi

GUARD_DEPENDENCIES_INCLUDED=1

source "system.sh"
source "settings.sh"
source "prompt.sh"

DOCKER_DOCS_URL="https://docs.docker.com/engine/install/"

# Detect Linux distribution
function detect_distro() {
  (. /etc/os-release 2>/dev/null && echo "${ID:-unknown}") || echo "unknown"
}

function run_as_root() {
  if [ "$(id -u)" -eq 0 ]; then
    "$@"
  else
    sudo "$@"
  fi
}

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
function install_docker_debian() {
  local distro="$1"
  local codename
  codename=$(. /etc/os-release && echo "${UBUNTU_CODENAME:-$VERSION_CODENAME}")

  local keyring="/usr/share/keyrings/docker-archive-keyring.asc"
  local repository
  repository="deb [arch=$(dpkg --print-architecture) signed-by=$keyring] https://download.docker.com/linux/$distro $codename stable"

  run_as_root apt-get update &&
    run_as_root apt-get install -y ca-certificates curl &&
    run_as_root curl -fsSL "https://download.docker.com/linux/$distro/gpg" -o "$keyring" &&
    run_as_root chmod a+r "$keyring" &&
    echo "$repository" | run_as_root tee /etc/apt/sources.list.d/docker.list >/dev/null &&
    run_as_root apt-get update &&
    run_as_root apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
}

function install_docker_rhel() {
  run_as_root yum install -y yum-utils &&
    run_as_root yum-config-manager --add-repo https://download.docker.com/linux/centos/docker-ce.repo &&
    run_as_root yum install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
}

function install_docker_fedora() {
  run_as_root curl -fsSL https://download.docker.com/linux/fedora/docker-ce.repo -o /etc/yum.repos.d/docker-ce.repo &&
    run_as_root dnf install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
}

function install_docker_arch() {
  run_as_root pacman -S --noconfirm docker docker-compose docker-buildx
}

function install_docker() {
  echo "Installing Docker..."
  case "$(detect_distro)" in
    debian) install_docker_debian debian ;;
    ubuntu | pop | linuxmint) install_docker_debian ubuntu ;;
    rhel | centos | rocky | almalinux) install_docker_rhel ;;
    fedora) install_docker_fedora ;;
    arch) install_docker_arch ;;
    *) return 1 ;;
  esac &&
    run_as_root systemctl enable --now docker
}

function install_package() {
  echo "Installing $1..."
  case "$(detect_distro)" in
    debian | ubuntu | pop | linuxmint) run_as_root apt-get update && run_as_root apt-get install -y "$1" ;;
    rhel | centos | rocky | almalinux) run_as_root yum install -y "$1" ;;
    fedora) run_as_root dnf install -y "$1" ;;
    arch) run_as_root pacman -S --noconfirm "$1" ;;
    *) return 1 ;;
  esac
}

# Offer to install the missing programs. Return whether everything is installed.
function install_dependencies() {
  local missing
  mapfile -t missing < <(missing_dependencies)
  [ ${#missing[@]} -eq 0 ] && return 0

  confirmbox "Missing Dependencies" "The following programs are missing:\n\n${missing[*]}\n\nInstall them now? This requires sudo access.\n\nDocker will be installed from its official repository, which will be added to your system." || return 1

  local program
  for program in "${missing[@]}"; do
    if [ "$program" = "docker" ]; then
      install_docker
    else
      install_package "$program"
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

# Warn if the disk used by Docker looks too small for the selected network
function check_disk_space() {
  local docker_dir available_gb
  docker_dir=$(docker info --format '{{.DockerRootDir}}' 2>/dev/null)
  available_gb=$(get_available_disk "$docker_dir")
  [ -n "$available_gb" ] || return 0

  local required_gb
  required_gb=$(get_required_disk)
  [ "$available_gb" -ge "$required_gb" ] && return 0

  confirmbox --default-no "Low Disk Space" "Docker stores its data in $docker_dir, which has $available_gb GB available.\n\nAbout $required_gb GB is needed for $(get_network). If the disk fills up, Dojo will stop working.\n\nContinue anyway?"
}

function check_dependencies() {
  install_dependencies && check_docker_access && check_disk_space
}

function check_dependencies_dialog() {
  check_dependencies && msgbox "Dependencies" "Everything needed to install Dojo is available."
}

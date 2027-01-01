#! /usr/bin/env bash

# Check that the installer downloads the latest release of Dojo, and only if it was signed by Dojo's developers

cd "$(dirname "$0")/.." || exit 1
source "dojo-files.sh"

directory=$(mktemp -d)
trap 'rm -rf "$directory"' EXIT
DOJO_STAGING_DIR="$directory/new"
failures=0

function check() {
  local expected="$1"
  local description="$2"
  local result="refused"
  download_dojo >"$directory/log" 2>&1 && result="accepted"
  [ "$result" = "accepted" ] || [ ! -e "$DOJO_STAGING_DIR" ] || result="refused but not deleted"

  if [ "$result" = "$expected" ]; then
    echo "OK: $description is $expected"
  else
    echo "FAILED: $description is $result"
    cat "$directory/log"
    failures=$((failures + 1))
  fi
}

if ! find_latest_dojo; then
  echo "FAILED: the latest version wasn't found"
  exit 1
fi
latest="$DOJO_VERSION"
check accepted "the latest release ($latest)"

# Make a copy of the repository with fake releases
repository="$directory/repository"
git clone --quiet --depth 1 --branch "v$latest" "$DOJO_REPOSITORY" "$repository" 2>/dev/null
export GNUPGHOME="$directory/gnupg"
mkdir -m 700 "$GNUPGHOME"
gpg --batch --quiet --passphrase "" --quick-generate-key "dojocoder@pm.me <dojocoder@pm.me>" ed25519 sign 2>/dev/null

function fake_git() {
  git -C "$repository" -c user.name="Dojo Coder" -c user.email="dojocoder@pm.me" "$@"
}

# These contain the version of their name, so they can only be refused because of their signature
function fake_release() {
  sed -i "s/^DOJO_VERSION_TAG=.*/DOJO_VERSION_TAG=$1/" "$repository/docker/my-dojo/.env"
  fake_git commit --quiet --all --message "Release v$1" && fake_git tag "${@:2}" "v$1"
}
fake_release 99.0.1
fake_release 99.0.2 --annotate --message "Release"
fake_release 99.0.3 --sign --message "Release"

# These have a real signature, but of another version
fake_git update-ref refs/tags/v99.0.10 "refs/tags/v$latest"
fake_git update-ref refs/tags/v99.1.0-beta "refs/tags/v$latest"

DOJO_REPOSITORY="file://$repository"
find_latest_dojo >/dev/null
if [ "$DOJO_VERSION" = "99.0.10" ]; then
  echo "OK: versions are compared as numbers, without the test releases"
else
  echo "FAILED: $DOJO_VERSION was selected as the latest version"
  failures=$((failures + 1))
fi

check refused "a release with the name of another version"
DOJO_VERSION=99.0.1 check refused "a release without an annotated tag"
DOJO_VERSION=99.0.2 check refused "a release without a signature"
DOJO_VERSION=99.0.3 check refused "a release signed with another key"

exit "$((failures > 0))"

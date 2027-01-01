# dojo-installer

An installer for vanilla Dojo.

## Usage

```bash
git clone https://github.com/linkinparkrulz/dojo-installer.git
```

```bash
./dojo-installer/install.sh
```

Requirements:

- Debian, Ubuntu, or a distribution based on them. The installer offers to install Docker if it's missing.
- At least 4 GB of RAM, 8 GB or more recommended.
- About 1.2 TB of free disk space for mainnet, preferably on an SSD. It can be on a separate drive,
  which must be formatted, mounted and listed in `/etc/fstab` before running the installer.

Dojo is downloaded to `samourai-dojo`, a submodule pinned to a release. Keep this directory after the installation,
as `samourai-dojo/docker/my-dojo/conf` contains the configuration and passwords of your Dojo.

The installer doesn't modify or upgrade an existing Dojo.

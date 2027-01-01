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

- Linux, with `whiptail` and `git` installed. The installer offers to install Docker if it's missing.
- About 1.2 TB of free disk space for mainnet, preferably on an SSD.

Dojo is downloaded to `samourai-dojo`, a submodule pinned to a release. Keep this directory after the installation,
as `samourai-dojo/docker/my-dojo/conf` contains the configuration and passwords of your Dojo.

The installer doesn't modify or upgrade an existing Dojo.

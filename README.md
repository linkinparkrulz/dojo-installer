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

Dojo is installed in `/opt/dojo`. Keep this directory, as `/opt/dojo/samourai-dojo/docker/my-dojo/conf` contains the
configuration and passwords of your Dojo. The installer's own directory isn't needed afterwards.

## Upgrade

Get the latest version of the installer and run it. It finds the installed Dojo (version 1.28.0 or later), even if it
wasn't installed with this installer, and offers to upgrade it:

- The blockchain, database, onion addresses and settings are kept. Changes made to Dojo's own files aren't.
- The configuration and a copy of the database are saved in `/opt/dojo/backups` first. They contain passwords.
- The new version is built while the installed one is running. If that fails, nothing is changed.
- The upgraded Dojo is moved to `/opt/dojo`. Its previous directory isn't deleted, but must not be used anymore.
- It's not possible to go back to the previous version.

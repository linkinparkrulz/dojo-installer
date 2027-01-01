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

- A computer which is always on, with a 64-bit processor (x86-64 or ARM).
- Debian, Ubuntu, or a distribution based on them. The installer offers to install Docker if it's missing.
- At least 8 GB of RAM.
- A 2 TB SSD is recommended, with at least 1.2 TB available. It can be a separate drive, which must be formatted,
  mounted and listed in `/etc/fstab` before running the installer.

The installer downloads the latest release of Dojo, and Docker if it's missing, directly, not through Tor.

Dojo is installed in `/opt/dojo`. Keep this directory, as `/opt/dojo/samourai-dojo/docker/my-dojo/conf` contains the
configuration and passwords of your Dojo. The installer's own directory is only needed to upgrade.

## After installing

Dojo keeps running in the background, and starts by itself when the computer is turned on. The installer displays how to
open its Maintenance Tool and pair your wallet, and saves these instructions in `/opt/dojo/instructions.txt`.

Dojo is managed with its own script, for example:

```bash
cd /opt/dojo/samourai-dojo/docker/my-dojo
```

```bash
./dojo.sh onion
```

Always run `./dojo.sh stop` before turning off the computer, as its data could be damaged otherwise.

## Upgrade

Run the installer again. It always gets the latest release of Dojo, after verifying that it was signed by its developers,
so the installer itself doesn't have to be updated. It finds the installed Dojo (version 1.28.0 or later), even if it
wasn't installed with this installer, and offers to upgrade it:

- The blockchain, database, onion addresses and settings are kept. Changes made to Dojo's own files aren't.
- The configuration and a copy of the database are saved in `/opt/dojo/backups` first. They contain passwords.
- The new version is built while the installed one is running. If that fails, nothing is changed.
- The upgraded Dojo is moved to `/opt/dojo`. Its previous directory isn't deleted, but must not be used anymore.
- It's not possible to go back to the previous version.

## Optional setups

- **Separate user**: for more security, run the installer as a user which is only used for Dojo. To create it:

  ```bash
  sudo useradd -s /bin/bash -m -G sudo dojo && sudo passwd dojo
  ```

- **Wallets such as Sparrow** can always connect to the Electrum server through Tor. To also connect without it, select
  this computer or your home network in the "Electrum Server" option of the installer.

These ones aren't available in the installer, but can be set up after installing Dojo. Use
`/opt/dojo/samourai-dojo/docker/my-dojo` where Dojo's documentation mentions its `docker/my-dojo` directory.

- [Tor bridges](https://dojo-osp.org/advanced/tor-network-testnet/), if Tor is blocked in your network
- [Using an external Bitcoin node](https://dojo-osp.org/advanced/bitcoind-setups/)
- [Copying the data of an existing node](https://github.com/Dojo-Open-Source-Project/samourai-dojo/blob/v1.30.0/doc/DOCKER_data_existing_node.md),
  to avoid downloading the blockchain
- [Turning off Soroban or its public announcement](https://dojo-osp.org/advanced/explorer-api-soroban-options/), which
  Dojo turns on by default

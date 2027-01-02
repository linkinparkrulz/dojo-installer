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
configuration and passwords of your Dojo. The installer's own directory is only needed to control and upgrade it.

## After installing

Dojo keeps running in the background, and starts by itself when the computer is turned on. The installer displays how to
open its Maintenance Tool and pair your wallet, and saves these instructions in `/opt/dojo/instructions.txt`.

## Controlling Dojo

Once Dojo is installed, running the installer again displays its control screen. It can also be used through SSH. It has:

- The status of Dojo, including the progress of the blockchain download
- QR codes to pair your wallet, open the Maintenance Tool on your phone (with Tor Browser), log in to it, and connect to
  the block explorer, the Electrum server and the price service. Except the last one, don't share them: the ones for
  pairing and logging in contain the keys of your Dojo. The biggest one needs a window with about 37 rows.
- The logs, and options to stop, start, restart and upgrade Dojo, and to add or remove the price service

Other settings can't be changed there yet. Dojo can also be managed with its own script, for example:

```bash
cd /opt/dojo/samourai-dojo/docker/my-dojo
```

```bash
./dojo.sh onion
```

Always select Stop, or run `./dojo.sh stop`, before turning off the computer, as its data could be damaged otherwise.

## Upgrade

Run the installer again and select Upgrade. It always gets the latest release of Dojo, after verifying that it was signed by its developers,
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

- **Price service**: [Hatafuri](https://github.com/hatafuri/hatafuri) calculates the price of Bitcoin in USD from the
  blocks of your own node. See below.

These ones aren't available in the installer, but can be set up after installing Dojo. Use
`/opt/dojo/samourai-dojo/docker/my-dojo` where Dojo's documentation mentions its `docker/my-dojo` directory.

- [Tor bridges](https://dojo-osp.org/advanced/tor-network-testnet/), if Tor is blocked in your network
- [Using an external Bitcoin node](https://dojo-osp.org/advanced/bitcoind-setups/)
- [Copying the data of an existing node](https://github.com/Dojo-Open-Source-Project/samourai-dojo/blob/v1.30.0/doc/DOCKER_data_existing_node.md),
  to avoid downloading the blockchain
- [Turning off Soroban or its public announcement](https://dojo-osp.org/advanced/explorer-api-soroban-options/), which
  Dojo turns on by default

## Price service

The "Price Service" option of the installer, and of its control screen, adds Hatafuri to a new or existing Dojo, or removes it. It isn't part of
Dojo, and wallets have to support it. Apps can get the price, as JSON, from:

- `http://127.0.0.1:8090/price.json` in the same computer
- `http://<address>.onion/price.json` through Tor, if selected. The address, which isn't the one of your Dojo, is in the
  QR codes of the control screen. Anyone who knows it can see the price, but nothing else.

It's the average of about 24 hours, and not the current price. Apps should only use it if `health` is `ok` and `stale` is
`false`. There is no price until the blockchain is downloaded, or on testnet.

The installer gets its latest release, and upgrades it when upgrading Dojo. As the releases aren't signed by its
developer, Hatafuri is restricted: it runs without privileges in its own container, and its login in Bitcoin Core can only
read blocks. It's installed in `/opt/dojo/hatafuri`.

If you set up Hatafuri by yourself, also add `rpcwhitelistdefault=0` to `bitcoin.conf`. Otherwise, its `rpcwhitelist`
option prevents Dojo from using Bitcoin Core.

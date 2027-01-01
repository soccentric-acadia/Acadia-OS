# Acadia-OS

Yocto build system for the Acadia Linux image on Raspberry Pi 5 and Compute Module 5.

Acadia-OS uses [kas](https://kas.readthedocs.io) in a Docker container to build flashable SD card images, cross-compilation SDKs and signed over-the-air (OTA) update packages. Your host needs Docker and Make, not a Yocto setup.

## Features

- Production and validation images from one command
- A/B system slots with OTA updates through SWUpdate
- Update packages signed with RSA-4096; an unsigned build has to be requested explicitly
- Every external layer pinned to a commit, checked before each build
- SDK and extensible SDK (eSDK), as installers or Docker images
- CVE report (`make cve-check`) and SHA-256 manifests for deployed images
- Post-boot validation suite that checks a running device over SSH

## Status

`make build` accepts only the two production boards, `rpi5` and `cm5`. This repository does not record build or boot results, so validate each image on your own hardware before shipping it.

## Supported boards

| Board | Yocto machine | Hardware | `make build` |
|---|---|---|---|
| `rpi5` (default) | `raspberrypi5` | Raspberry Pi 5 | Yes |
| `cm5` | `raspberrypi-cm5-io-board` | Compute Module 5 on the IO Board | Yes |
| Others in `kas/boards/` | | Raspberry Pi 1 to 4, Zero, CM1, CM3, CM4 | Blocked |

The other board files are kept as configuration only. `make build` and `make swu` stop with an error for them, because they are outside the production hardware matrix (`scripts/check-production-capability.sh`).

## Quick start

You need:

- A Linux host with Docker (usable without `sudo`), GNU Make, Git and curl
- `bmaptool` to flash the image (package `bmap-tools` on Ubuntu)
- Plenty of free disk space: a Yocto build can take 100 GB or more
- Network access; the first build downloads all sources and takes hours
- A card or disk of 32 GB or more

```bash
git clone https://github.com/soccentric-acadia/Acadia-OS.git
cd Acadia-OS
make setup          # check Docker and add missing plugins
make build rpi5
```

Find the name of your card or disk with `lsblk`, then write the production image to it. **This erases the device.**

```bash
make flash rpi5 DEVICE=/dev/sdX
```

Images are also copied to `deploy/images/rpi5_<timestamp>/`.

## Images

| Image | Use |
|---|---|
| `acadia-image-production` | For products; no validation client |
| `acadia-image-ivv` | Adds Acadia-Client for verification and validation |

Both images include Acadia-HAL, WebConfig, Instrumentation, SWUpdate, an SSH server, nftables and chrony. `make build` builds both. To build one, add `IMAGE_TARGET=acadia-image-production`.

### Logging in

The `rpi` and `operator` accounts are locked and have no password. Add an SSH key to log in.

### Disk layout

| # | Label | Size | Purpose |
|---|---|---|---|
| 1 | `boot` | 256 MiB | Kernel, device tree and boot configuration |
| 2 | `rootfs-a` | 8 GiB | System slot A, active after flashing |
| 3 | `rootfs-b` | 8 GiB | System slot B, written by updates |
| 4 | `pst` | 1 GiB | Persistent settings, kept by updates |
| 5 | `home` | 512 MiB | User data, kept by updates |

This layout is used by `rpi5` and `cm5`.

## OTA updates

`make swu` needs a private signing key and stops without one. Create the key pair after the first build has checked out the layer:

```bash
./scripts/generate-swu-keys.sh
make build rpi5                     # rebuild, so the image trusts the new key
make swu rpi5 SWU_VERSION=1.2.3
```

The private key is written to `meta/meta-acadia/swupdate/keys/swupdate-private.pem`. Never commit it. The package is copied to `deploy/swu/rpi5_<timestamp>/`. For a local experiment, `SWU_ALLOW_UNSIGNED=1` skips signing, but devices reject the result.

Check a package against the public key with `make verify-swu SWU_FILE=<file>`.

## Commands

| Command | Purpose |
|---|---|
| `make build rpi5` | Build and deploy the images (`make image` is the same) |
| `make rebuild-image rpi5` | Clean the image recipe and build again |
| `make shell rpi5` | Open a BitBake shell in the build container |
| `make sdk rpi5` | Build the SDK installer into `deploy/sdk/` |
| `make esdk rpi5` | Build the eSDK installer into `deploy/esdk/` |
| `make sdk-image rpi5` | Build the SDK and a Docker image that contains it |
| `make cve-check` | Build with a vulnerability report |
| `make verify` | Check a deploy folder against its SHA-256 manifest (`DEPLOY_DIR=`) |
| `make clean` | Remove `build/` |
| `make clean-all` | Remove `build/` and the download and build caches |
| `make help` | List every target |

The board name is optional and defaults to `rpi5`. `make completion` adds tab completion to Bash.

## Testing

```bash
make test          # Docker and curl are installed
make lint          # Makefile, YAML, source pins, update scripts, package list
make check-board   # every board file names a machine
make validate      # parse the BitBake metadata
```

To test a booted device, use the suite in [validation/](validation/README.md):

```bash
cd validation
make setup
make validate HOST=<device-ip>
```

## Repository layout

| Path | Contents |
|---|---|
| `kas/` | Board files, shared configuration and layer pins |
| `docker/` | Build, SDK and eSDK containers |
| `scripts/` | Flashing, signing, pinning and lint helpers |
| `validation/` | Post-boot validation suite |
| `release-sources.lock` | Approved source revisions |

`build/`, `deploy/`, `cache/` and the checked-out layers are created by the build and are not committed.

## How it fits

![How Acadia-OS fits in](docs/diagrams/system.drawio.svg)

The kas configuration pulls in [meta-acadia](https://github.com/soccentric-acadia/meta-acadia) at a pinned commit. That layer holds the image recipes and packages the other Acadia components.

## Documentation

- [Getting started](docs/getting-started.md)
- [Detailed reference](docs/overview.md)
- [Validation suite](validation/README.md)
- [Changelog](CHANGELOG.md)

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md). Report security problems as described in [SECURITY.md](SECURITY.md), not in a public issue.

## License

Dual licensed: AGPL-3.0-only ([LICENSE](LICENSE)) or a [proprietary license](LICENSE-PROPRIETARY.md). Third-party code keeps its own license.

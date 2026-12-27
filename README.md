# Acadia-OS

## Overview

Acadia-OS is a containerised Yocto build system, driven by kas, that produces Raspberry Pi SD card images, SDKs and SWUpdate packages. The default board is `rpi5`.

## How it fits

![How Acadia-OS fits in](docs/diagrams/system.drawio.svg)

Its kas configuration pulls in the meta-acadia layer at a pinned commit, which supplies the Acadia recipes for the image.

## Getting started

See [Getting started](docs/getting-started.md).

More detail: [overview](docs/overview.md).

## License

Dual licensed: AGPL-3.0-only (see [LICENSE](LICENSE)), or a production license for closed-source products (contact info@soccentric.com). Third-party code keeps its own license.

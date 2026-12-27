# Getting started with Acadia-OS

## Prerequisites

- Docker 20.10+, GNU Make 4.0+, curl.
- bmaptool for `make flash`.

## Build

```bash
make build rpi5
make sdk rpi5
make swu rpi5
```

## Run

```bash
make flash rpi5 DEVICE=/dev/sdX   # writes the SD card; check the device name
make shell rpi5
```

## Test

```bash
make test          # checks docker and curl are present
make check-board
make lint
make test-target   # bats tests, needs a booted target
```

## Troubleshooting

- `CONF_VERSION` mismatch: keep `CONF_VERSION = "2"` in `kas/common.yaml`.
- Pass commands to `kas shell` with `-c "..."`, not `--`.
- Stale Docker images: `make kas-image`.

More in [overview](overview.md).

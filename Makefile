# =============================================================================
# RPi Yocto Build System
# =============================================================================

# --- Image names -------------------------------------------------------------
# Per-board Docker image tags so multiple boards can co-exist (issue #112).
# Default is rpi5 (matching the BOARD default below).  Override the image
# name with a Make variable for non-rpi5 boards, e.g.:
#   make sdk-image rpi4-64 SDK_IMAGE=rpi4-64-sdk:latest
# but the conventional pattern is to let the board drive the name:
#   KAS_IMAGE  = $(BOARD)-kas:latest
#   SDK_IMAGE  = $(BOARD)-sdk:latest
#   ESDK_IMAGE = $(BOARD)-esdk:latest
.DEFAULT_GOAL := help

KAS_IMAGE        ?= $(BOARD)-kas:latest
SDK_IMAGE        ?= $(BOARD)-sdk:latest
ESDK_IMAGE       ?= $(BOARD)-esdk:latest

# Pin to a specific kas release — https://github.com/siemens/kas/releases
KAS_VERSION      ?= 4.5

# Yocto image recipe built by build / sdk / esdk / rebuild-image targets
IMAGE_TARGET     ?= acadia-image-production acadia-image-ivv
# Image that `make swu` packages (acadia-image-ivv for an IV&V update).
SWU_IMAGE        ?= acadia-image-production

# OTA package version.  If the user passes SWU_VERSION=… on the command
# line, use it verbatim; otherwise default to the same timestamp as
# DEPLOY_TS so the .swu filename and its deploy dir always match.
# `:=` (immediate) is intentional — it captures the value at parse
# time, so a single `make` invocation cannot re-evaluate it after
# sub-shells that touch the clock.  See issue #40.
SWU_VERSION      ?= $(DEPLOY_TS)

# --- Positional board argument -----------------------------------------------
# The board name is typed directly after the target — no BOARD= needed:
#   make image rpi5
#   make sdk   rpi4-64
#   make esdk  rpi3-64
#   make shell cm5
# This block MUST appear before the BOARD default and KAS_CONFIG / MACHINE
# definitions so those variables are derived from the correct board name.
_BOARD_TARGETS := image build rebuild-image sdk esdk sdk-image esdk-image shell swu flash

# `make image rpi5 SWU_VERSION=1.2.3` puts 'SWU_VERSION=1.2.3' in
# MAKECMDGOALS (it's a make-assignment, not an option).  Filter those
# out before testing for the board name — issue #64.  An assignment
# token is the only one that contains '='.
_NON_ASSIGN_GOALS := $(filter-out %=,$(_BOARD_TARGETS))

ifneq ($(filter $(_NON_ASSIGN_GOALS),$(firstword $(MAKECMDGOALS))),)
  _BOARD_ARG := $(word 2,$(MAKECMDGOALS))
  # If the user wrote `make image SWU_VERSION=1.2.3` (no board), the
  # second word is the assignment; skip — the default BOARD applies.
  ifneq ($(filter %=,$(_BOARD_ARG)),)
    _BOARD_ARG :=
  endif
  ifneq ($(_BOARD_ARG),)
    # Only apply when BOARD was not explicitly set on the command line
    ifeq ($(origin BOARD),undefined)
      BOARD := $(_BOARD_ARG)
    endif
    # Prevent make from treating the board name as a missing target
    $(eval $(_BOARD_ARG):;@true)
  endif
endif

# --- Board -------------------------------------------------------------------
# Select target board — must match a file in kas/boards/<BOARD>.yaml
# Boards: rpi5  rpi4-64  rpi4  rpi3-64  rpi3  rpi2
#         rpi0-2w-64  rpi0-2w  rpi0-wifi  rpi0  rpi1
#         rpi-armv7  rpi-armv8  cm1  cm3  cm5
BOARD            ?= rpi5
KAS_CONFIG       := kas/boards/$(BOARD).yaml

# Derive MACHINE automatically from the kas yaml
MACHINE          := $(shell grep '^machine:' $(KAS_CONFIG) 2>/dev/null | awk '{print $$2}')

# --- Per-board kernel/DTB filenames (issue #63) -----------------------------
# 'make swu' must copy the kernel and DTB into the .swu package so the
# OTA flow can update them — but the names differ by SoC:
#
#   SoC    Board             Kernel                  DTB
#   ----   ----------------  ---------------------   --------------------------------
#   2712   rpi5 / cm5        kernel_2712.img        bcm2712-rpi-5-b.dtb
#   2711   rpi4 / rpi4-64    kernel_2711.img        bcm2711-rpi-4-b.dtb
#   2711   cm4               kernel_2711.img        bcm2711-rpi-cm4-io.dtb
#   2710   rpi3 / rpi3-64    kernel_2710.img        bcm2710-rpi-3-b.dtb
#   2837   cm3               kernel.img             bcm2837-rpi-cm3.dtb
#   2835   cm1               kernel.img             bcm2835-rpi-cm.dtb
#   2708   rpi0 / rpi0-wifi  kernel.img             bcm2708-rpi-zero.dtb
#
# Boards NOT in the table (issue #111: rpi-armv7, rpi-armv8) fail
# closed with a clear error rather than silently building a broken
# .swu.  Override on the command line for these boards once you
# have verified the kernel/DTB filename in the deploy dir:
#   make swu rpi-armv7 SWU_KERNEL=... SWU_DTB=...
ifeq ($(BOARD),rpi5)
  SWU_KERNEL ?= kernel_2712.img
  SWU_DTB    ?= bcm2712-rpi-5-b.dtb
else ifeq ($(BOARD),cm5)
  SWU_KERNEL ?= kernel_2712.img
  SWU_DTB    ?= bcm2712-rpi-5-b.dtb
else ifeq ($(BOARD),cm4)
  SWU_KERNEL ?= kernel_2711.img
  SWU_DTB    ?= bcm2711-rpi-cm4-io.dtb
else ifneq ($(filter rpi4%,$(BOARD)),)
  SWU_KERNEL ?= kernel_2711.img
  SWU_DTB    ?= bcm2711-rpi-4-b.dtb
else ifneq ($(filter rpi3%,$(BOARD)),)
  SWU_KERNEL ?= kernel_2710.img
  SWU_DTB    ?= bcm2710-rpi-3-b.dtb
else ifeq ($(BOARD),cm3)
  SWU_KERNEL ?= kernel.img
  SWU_DTB    ?= bcm2837-rpi-cm3.dtb
else ifeq ($(BOARD),cm1)
  SWU_KERNEL ?= kernel.img
  SWU_DTB    ?= bcm2835-rpi-cm.dtb
else ifneq ($(filter rpi0%,$(BOARD)),)
  SWU_KERNEL ?= kernel.img
  SWU_DTB    ?= bcm2708-rpi-zero.dtb
else ifeq ($(BOARD),rpi2)
  SWU_KERNEL ?= kernel7.img
  SWU_DTB    ?= bcm2709-rpi-2-b.dtb
else ifeq ($(BOARD),rpi1)
  SWU_KERNEL ?= kernel.img
  SWU_DTB    ?= bcm2708-rpi-b.dtb
endif

# --- Directories -------------------------------------------------------------
BUILD_DIR        ?= $(CURDIR)/build
CACHE_DIR        ?= $(CURDIR)/cache
DL_DIR           ?= $(CACHE_DIR)/downloads
SSTATE_DIR       ?= $(CACHE_DIR)/sstate-cache
DEPLOY_DIR       ?= $(CURDIR)/deploy

# Single timestamp for the entire invocation — keeps all artifacts in the same
# snapshot directory and is passed explicitly to recursive make calls.
DEPLOY_TS        := $(shell date +%Y%m%d_%H%M%S)

# --- Deploy retention (task 012) ---------------------------------------------
# How many of the newest $(BOARD)_<timestamp> directories to keep per deploy
# type (images / sdk / esdk) after a successful deploy. The default of 1 keeps
# exactly the snapshot that was just written; older snapshots for the same
# board are deleted because no consumer ever reads them — every consumer
# (validation/tools/generate-manifest.sh, .github/workflows/build.yml, flash)
# selects the newest copy (ls -td … | head -1). deploy/swu/ is deliberately
# never pruned: task 012 keeps it out of scope. Override on the command line,
# e.g. `make image DEPLOY_KEEP=3` to keep a short history, or DEPLOY_KEEP=0 to
# keep only the fresh copy.
DEPLOY_KEEP      ?= 1

# SDK / eSDK install paths inside the Docker containers
SDK_INSTALL_DIR  ?= /opt/poky/sdk
ESDK_INSTALL_DIR ?= /opt/poky/esdk

# --- kas-container -----------------------------------------------------------
KAS_CONTAINER     := $(CURDIR)/kas-container
KAS_CONTAINER_URL  = https://raw.githubusercontent.com/siemens/kas/refs/tags/$(KAS_VERSION)/kas-container

# All KAS operations go through kas-container which handles Docker volume
# mounts, UID/GID remapping, and build-dir env vars automatically.
# Hosts without git: let kas-container still find the repo root.
KAS_NOGIT = $(if $(shell command -v git 2>/dev/null),,PATH="$(CURDIR)/scripts/nogit:$$PATH" KAS_REPO_ROOT=$(CURDIR))

KAS_ENV = \
	$(KAS_NOGIT) \
	KAS_CONTAINER_IMAGE=$(KAS_IMAGE) \
	KAS_BUILD_DIR=$(BUILD_DIR) \
	DL_DIR=$(DL_DIR) \
	SSTATE_DIR=$(SSTATE_DIR) \
	$(if $(wildcard $(HOME)/.ssh),KAS_SSH_DIR=$(HOME)/.ssh)

# kas refreshes the layer repos before building. Without --update it sees the
# local clone's master branch, skips the fetch and silently builds whatever
# layer commit it cloned first. Set KAS_UPDATE= to build offline.
KAS_UPDATE ?= --update

KAS_RUN = $(KAS_ENV) $(KAS_CONTAINER)

# --- Internal helpers --------------------------------------------------------
# Split IMAGE_NAME:TAG once so every sub-make call is consistent.
_KAS_IMAGE_NAME  := $(firstword $(subst :, ,$(KAS_IMAGE)))
_KAS_IMAGE_TAG   := $(lastword  $(subst :, ,$(KAS_IMAGE)))
_SDK_IMAGE_NAME  := $(firstword $(subst :, ,$(SDK_IMAGE)))
_SDK_IMAGE_TAG   := $(lastword  $(subst :, ,$(SDK_IMAGE)))
_ESDK_IMAGE_NAME := $(firstword $(subst :, ,$(ESDK_IMAGE)))
_ESDK_IMAGE_TAG  := $(lastword  $(subst :, ,$(ESDK_IMAGE)))

# =============================================================================
# Targets
# =============================================================================
.PHONY: all build rebuild-image \
        kas-image image ensure-image \
        sdk-image ensure-sdk-image \
        esdk-image ensure-esdk-image \
        kas-container-script shell test-wiring flash sdk esdk swu \
        deploy-images deploy-sdk deploy-esdk deploy-swu \
        checksums verify verify-swu release-evidence \
        clean clean-build clean-docker clean-all \
        completion help \
		lint lint-makefile lint-yaml lint-swupdate-sync lint-reproducibility lint-hardening \
        test validate check-board \
        test-target

all: build

# -----------------------------------------------------------------------------
# kas-container helper script
# -----------------------------------------------------------------------------

## Download the kas-container script (once, cached in project root)
kas-container-script:
	@if [ ! -f $(KAS_CONTAINER) ]; then \
	    echo "Downloading kas-container $(KAS_VERSION) ..."; \
	    curl -fsSL $(KAS_CONTAINER_URL) -o $(KAS_CONTAINER); \
	    chmod +x $(KAS_CONTAINER); \
	    echo "  Saved: $(KAS_CONTAINER)"; \
	fi

# -----------------------------------------------------------------------------
# Docker image targets
# -----------------------------------------------------------------------------

## Build (or rebuild) the KAS Yocto build container (docker/yocto/)
kas-image: ## Build/rebuild KAS build container  (docker/yocto/)
	$(MAKE) -C docker/yocto \
	    IMAGE_NAME=$(_KAS_IMAGE_NAME) \
	    IMAGE_TAG=$(_KAS_IMAGE_TAG) \
	    KAS_VERSION=$(KAS_VERSION)

## Build the KAS image only when it is absent (used internally by build/shell/sdk/esdk)
ensure-image: ## Build KAS image only when absent
	@command -v docker >/dev/null 2>&1 || { \
	    echo "ERROR: 'docker' not found in PATH.  Install Docker (or set KAS_CONTAINER_ENGINE=podman)."; \
	    exit 1; }
	@docker image inspect $(KAS_IMAGE) >/dev/null 2>&1 \
	    || { echo "KAS image $(KAS_IMAGE) not found — building ..."; \
	         $(MAKE) kas-image; }

## Build the Yocto SD card image for BOARD — alias for build
## Usage: make image rpi5
image: build ## Build Yocto SD card image for BOARD  (alias for build)

## Full chain: Yocto SDK build → stage installer → docker build → deploy
##   Step 1  ensure the KAS build container is present
##   Step 2  run bitbake populate_sdk inside the container
##   Step 3  locate and stage the SDK installer into docker/sdk/sdk.sh
##   Step 4  build the SDK Docker image
##   Step 5  deploy SDK artifacts to deploy/sdk/BOARD_TS/
sdk-image: ensure-image kas-container-script ## Full chain: SDK build → stage → docker build → deploy
	@echo ""
	@echo "======================================================================"
	@echo " sdk-image: building Yocto SDK + Docker image for $(SDK_IMAGE)"
	@echo "======================================================================"
	@mkdir -p $(BUILD_DIR) $(DL_DIR) $(SSTATE_DIR)
	@echo ""
	@echo "[1/4] Building Yocto SDK (bitbake populate_sdk) ..."
	$(KAS_RUN) shell $(KAS_UPDATE) $(KAS_CONFIG) -c "bitbake -c populate_sdk $(IMAGE_TARGET)"
	@echo ""
	@echo "[2/4] Staging SDK installer into docker/sdk/ ..."
	@_SDK_SH="$$(find $(BUILD_DIR)/tmp/deploy/sdk -maxdepth 1 \
	    -name '*.sh' ! -name '*-ext-*' 2>/dev/null | sort -V | tail -1)"; \
	 test -n "$$_SDK_SH" || { echo "ERROR: SDK installer (.sh) not found in $(BUILD_DIR)/tmp/deploy/sdk"; exit 1; }; \
	 echo "  Source : $$_SDK_SH"; \
	 echo "  Dest   : docker/sdk/sdk.sh"; \
	 cp "$$_SDK_SH" docker/sdk/sdk.sh && chmod +x docker/sdk/sdk.sh
	@echo ""
	@echo "[3/4] Building SDK Docker image $(SDK_IMAGE) ..."
	$(MAKE) -C docker/sdk \
	    IMAGE_NAME=$(_SDK_IMAGE_NAME) \
	    IMAGE_TAG=$(_SDK_IMAGE_TAG) \
	    SDK_INSTALL_DIR=$(SDK_INSTALL_DIR)
	@echo ""
	@echo "[4/4] Deploying SDK artifacts to deploy/sdk/ ..."
	@$(MAKE) --no-print-directory deploy-sdk DEPLOY_TS=$(DEPLOY_TS)
	@echo ""
	@echo "======================================================================"
	@echo " sdk-image: complete → $(SDK_IMAGE)"
	@echo "======================================================================"
	@echo ""

## Full chain: Yocto eSDK build → stage installer → docker build → deploy
##   Step 1  ensure the KAS build container is present
##   Step 2  run bitbake populate_sdk_ext inside the container
##   Step 3  locate and stage the eSDK installer into docker/esdk/esdk.sh
##   Step 4  build the eSDK Docker image
##   Step 5  deploy eSDK artifacts to deploy/esdk/BOARD_TS/
esdk-image: ensure-image kas-container-script ## Full chain: eSDK build → stage → docker build → deploy
	@echo ""
	@echo "======================================================================"
	@echo " esdk-image: building Yocto eSDK + Docker image for $(ESDK_IMAGE)"
	@echo "======================================================================"
	@mkdir -p $(BUILD_DIR) $(DL_DIR) $(SSTATE_DIR)
	@echo ""
	@echo "[1/4] Building Yocto eSDK (bitbake populate_sdk_ext) ..."
	$(KAS_RUN) shell $(KAS_UPDATE) $(KAS_CONFIG) -c "bitbake -c populate_sdk_ext $(IMAGE_TARGET)"
	@echo ""
	@echo "[2/4] Staging eSDK installer into docker/esdk/ ..."
	@_ESDK_SH="$$(find $(BUILD_DIR)/tmp/deploy/sdk -maxdepth 1 \
	    -name '*-ext-*.sh' 2>/dev/null | sort -V | tail -1)"; \
	 test -n "$$_ESDK_SH" || { echo "ERROR: eSDK installer (*-ext-*.sh) not found in $(BUILD_DIR)/tmp/deploy/sdk"; exit 1; }; \
	 echo "  Source : $$_ESDK_SH"; \
	 echo "  Dest   : docker/esdk/esdk.sh"; \
	 cp "$$_ESDK_SH" docker/esdk/esdk.sh && chmod +x docker/esdk/esdk.sh
	@echo ""
	@echo "[3/4] Building eSDK Docker image $(ESDK_IMAGE) ..."
	$(MAKE) -C docker/esdk \
	    IMAGE_NAME=$(_ESDK_IMAGE_NAME) \
	    IMAGE_TAG=$(_ESDK_IMAGE_TAG) \
	    ESDK_INSTALL_DIR=$(ESDK_INSTALL_DIR)
	@echo ""
	@echo "[4/4] Deploying eSDK artifacts to deploy/esdk/ ..."
	@$(MAKE) --no-print-directory deploy-esdk DEPLOY_TS=$(DEPLOY_TS)
	@echo ""
	@echo "======================================================================"
	@echo " esdk-image: complete → $(ESDK_IMAGE)"
	@echo "======================================================================"
	@echo ""

## Build the SDK Docker image only when it is absent
ensure-sdk-image: ## Run sdk-image chain only when image is absent
	@command -v docker >/dev/null 2>&1 || { \
	    echo "ERROR: 'docker' not found in PATH.  Install Docker (or set KAS_CONTAINER_ENGINE=podman)."; \
	    exit 1; }
	@docker image inspect $(SDK_IMAGE) >/dev/null 2>&1 \
	    || { echo "SDK image $(SDK_IMAGE) not found — running full sdk-image chain ..."; \
	         $(MAKE) sdk-image; }

## Build the eSDK Docker image only when it is absent
ensure-esdk-image: ## Run esdk-image chain only when image is absent
	@command -v docker >/dev/null 2>&1 || { \
	    echo "ERROR: 'docker' not found in PATH.  Install Docker (or set KAS_CONTAINER_ENGINE=podman)."; \
	    exit 1; }
	@docker image inspect $(ESDK_IMAGE) >/dev/null 2>&1 \
	    || { echo "eSDK image $(ESDK_IMAGE) not found — running full esdk-image chain ..."; \
	         $(MAKE) esdk-image; }

# -----------------------------------------------------------------------------
# Yocto build targets
# -----------------------------------------------------------------------------

## Build the Yocto image for the selected BOARD (default target)
release-preflight: meta-checkout lint-release-sources check-production-capability ## Verify immutable sources and supported production board

## Fetch the kas-pinned layers (kas checkout, inside the kas container) so the
## preflight can inspect them on a fresh clone. No host git needed.
.PHONY: meta-checkout
meta-checkout: ensure-image kas-container-script
	@[ -d meta/meta-acadia/.git ] || $(KAS_RUN) checkout $(KAS_CONFIG)

build: release-preflight ensure-image kas-container-script ## Build Yocto SD card image for BOARD
	@mkdir -p $(BUILD_DIR) $(DL_DIR) $(SSTATE_DIR)
	$(KAS_RUN) build $(KAS_UPDATE) $(KAS_CONFIG) $(foreach t,$(IMAGE_TARGET),--target $(t))
	@$(MAKE) --no-print-directory deploy-images DEPLOY_TS=$(DEPLOY_TS)

## Clean sstate for the image recipe then rebuild (use after adding packages)
rebuild-image: release-preflight ensure-image kas-container-script ## cleansstate image recipe, then rebuild
	$(KAS_RUN) shell $(KAS_CONFIG) -c "bitbake -c cleansstate $(IMAGE_TARGET)"
	$(KAS_RUN) build $(KAS_UPDATE) $(KAS_CONFIG) $(foreach t,$(IMAGE_TARGET),--target $(t))
	@$(MAKE) --no-print-directory deploy-images DEPLOY_TS=$(DEPLOY_TS)

## Interactive shell inside the KAS build container
shell: ensure-image kas-container-script ## Interactive kas shell in the build container
	$(KAS_RUN) shell $(KAS_CONFIG)

test-wiring: ensure-image kas-container-script ## Bitbake-build just WebConfig + Instrumentation (skips the full image)
	$(KAS_RUN) shell $(KAS_CONFIG) -c "bitbake -c cleansstate webconfigd instrumentation acadia-hal acadia-client"
	$(KAS_RUN) shell $(KAS_CONFIG) -c "bitbake webconfigd instrumentation acadia-hal acadia-client"


## Build the cross-toolchain SDK installer and deploy it (no Docker image)
## Use 'make sdk-image' to also build the SDK Docker image.
sdk: ensure-image kas-container-script ## Build cross-toolchain SDK → deploy/sdk/
	@mkdir -p $(BUILD_DIR) $(DL_DIR) $(SSTATE_DIR)
	$(KAS_RUN) shell $(KAS_UPDATE) $(KAS_CONFIG) -c "bitbake -c populate_sdk $(IMAGE_TARGET)"
	@$(MAKE) --no-print-directory deploy-sdk DEPLOY_TS=$(DEPLOY_TS)

## Build the extensible SDK installer and deploy it (no Docker image)
## Use 'make esdk-image' to also build the eSDK Docker image.
esdk: ensure-image kas-container-script ## Build extensible SDK     → deploy/esdk/
	@mkdir -p $(BUILD_DIR) $(DL_DIR) $(SSTATE_DIR)
	$(KAS_RUN) shell $(KAS_UPDATE) $(KAS_CONFIG) -c "bitbake -c populate_sdk_ext $(IMAGE_TARGET)"
	@$(MAKE) --no-print-directory deploy-esdk DEPLOY_TS=$(DEPLOY_TS)

## OS-015: build with the cve-check overlay and copy the CVE report next to
## the image. Slow on a cold NVD cache — the scheduled CI job runs it.
cve-check: ensure-image kas-container-script ## Build with cve-check; report -> deploy/images/BOARD_TS/
	@mkdir -p $(BUILD_DIR) $(DL_DIR) $(SSTATE_DIR)
	$(KAS_RUN) build $(KAS_UPDATE) $(KAS_CONFIG):kas/include/cve-check.yaml
	@$(MAKE) --no-print-directory deploy-images DEPLOY_TS=$(DEPLOY_TS)
	@src="$(BUILD_DIR)/tmp/deploy/images/$(MACHINE)"; out="$(DEPLOY_DIR)/images/$(BOARD)_$(DEPLOY_TS)"; \
	 rep="$$(ls "$$src"/$(IMAGE_TARGET)-$(MACHINE).rootfs.json 2>/dev/null | head -1)"; \
	 test -n "$$rep" || { echo "ERROR: no cve-check report in $$src"; exit 1; }; \
	 cp -L "$$rep" "$$out/$(IMAGE_TARGET)-$(MACHINE).cve.json"; \
	 echo "  CVE report: $$out/$(IMAGE_TARGET)-$(MACHINE).cve.json"

## Build a .swu OTA update package from the latest rootfs.ext4 image
## Usage: make swu   or   make swu SWU_VERSION=1.2.3
swu: build ## Build .swu OTA package  [SWU_VERSION=YYYYMMDDHHMM]
	# The bundled SWUpdate flow writes an inactive rootfs slot and is only
	# defined for boards that select sdimage-rpi5.wks.
	@case "$(BOARD)" in \
	    rpi5|cm5) ;; \
	    *) echo "ERROR: SWUpdate A/B bundles are supported only for BOARD=rpi5 or BOARD=cm5 (BOARD=$(BOARD))."; \
	       echo "  This board does not select the A/B WIC layout required by the bundled OTA scripts."; \
	       exit 1 ;; \
	esac
	# Issue #111: fail closed if the SWU_KERNEL/SWU_DTB table at the
	# top of this file does not have an entry for $(BOARD).  Building
	# a .swu without the kernel/DTB inclusion produces a package that
	# SWUpdate cannot install (rawfile 'file not found' — see sw-description
	# templating fix in issue #112).  The operator can override on the
	# command line once they have confirmed the kernel/DTB filename in
	# the deploy dir.
	@test -n "$(SWU_KERNEL)" || { \
	    echo "ERROR: SWU_KERNEL is undefined for BOARD=$(BOARD)."; \
	    echo "  Either: (a) add an entry to the per-board table near the top of this Makefile,"; \
	    echo "  Or:     (b) override on the command line:"; \
	    echo "             make swu $(BOARD) SWU_KERNEL=kernel*.img SWU_DTB=bcm*.dtb"; \
	    exit 1; }
	@test -n "$(SWU_DTB)" || { \
	    echo "ERROR: SWU_DTB is undefined for BOARD=$(BOARD)."; \
	    echo "  See SWU_KERNEL message above for resolution."; \
	    exit 1; }
	$(eval ROOTFS := $(shell find $(BUILD_DIR)/tmp/deploy/images/$(MACHINE) \
	    -name "$(SWU_IMAGE)-$(MACHINE)*.rootfs.ext4" \
	    -o -name "core-image-full-cmdline-$(MACHINE)*.rootfs.ext4" 2>/dev/null \
	    | sort -V | tail -1))
	@test -n "$(ROOTFS)" || \
	    { echo "ERROR: No .rootfs.ext4 found. Ensure 'ext4' is in IMAGE_FSTYPES."; exit 1; }
	@echo "Packaging OTA update from: $(ROOTFS)"
	@mkdir -p $(BUILD_DIR)/swu

	# --- rootfs ---
	@gzip -kfc "$(ROOTFS)" > "$(BUILD_DIR)/swu/rootfs.ext4.gz"

	# --- kernel + DTB (required for I3: kernel/DTB included in OTA) ---
	# Filenames are board-specific (see SWU_KERNEL / SWU_DTB table at
	# top of file).  Issue #63.
				$(eval KERNEL := $(shell if [ "$(BOARD)" = rpi5 ] || [ "$(BOARD)" = cm5 ]; then \
						find $(BUILD_DIR)/tmp/deploy/images/$(MACHINE) \( -name "$(SWU_KERNEL)" -o -name "Image-*.bin" \); \
					else \
						find $(BUILD_DIR)/tmp/deploy/images/$(MACHINE) -name "$(SWU_KERNEL)"; \
					fi 2>/dev/null | sort -V | tail -1))
	$(eval DTB := $(shell find $(BUILD_DIR)/tmp/deploy/images/$(MACHINE) \
	    -name "$(SWU_DTB)" 2>/dev/null | sort -V | tail -1))
	@test -n "$(KERNEL)" || \
	    { echo "ERROR: $(SWU_KERNEL) not found in the deploy directory for BOARD=$(BOARD)."; exit 1; }
	@test -n "$(DTB)" || \
	    { echo "ERROR: $(SWU_DTB) not found in the deploy directory for BOARD=$(BOARD)."; exit 1; }
	@cp "$(KERNEL)" "$(BUILD_DIR)/swu/$(SWU_KERNEL)"
	@cp "$(DTB)"    "$(BUILD_DIR)/swu/$(SWU_DTB)"

	# --- sw-description ---
	# Issue #113: sw-description is templated on the per-board
	# kernel/DTB filenames (in addition to the version).  Without
	# @@KERNEL@@/@@DTB@@ substitution the .swu would reference
	# filenames that don't exist in the cpio for any non-rpi5 board.
	@sed -e "s|@@VERSION@@|$(SWU_VERSION)|" \
	     -e "s|@@KERNEL@@|$(SWU_KERNEL)|g" \
	     -e "s|@@DTB@@|$(SWU_DTB)|g" \
	    meta/meta-acadia/swupdate/sw-description \
	    > "$(BUILD_DIR)/swu/sw-description"
	@cp meta/meta-acadia/swupdate/pre-install.sh  "$(BUILD_DIR)/swu/"
	@cp meta/meta-acadia/swupdate/post-install.sh "$(BUILD_DIR)/swu/"

	# --- RSA signing (C2 / Issue #21) ---
	# Production builds MUST ship a signed .swu: the target's swupdate
	# daemon is configured to verify signatures against
	# /etc/swupdate/swupdate-public.pem, and an unsigned package is
	# rejected on install.  Fail closed (exit 1) if the operator has
	# not provided a private key — a warning is not enough because
	# the resulting .swu is unusable on a production device.
	@if [ ! -f "meta/meta-acadia/swupdate/keys/swupdate-private.pem" ]; then \
	    echo "" >&2; \
	    echo "ERROR: SWUpdate private key missing." >&2; \
	    echo "  Expected: meta/meta-acadia/swupdate/keys/swupdate-private.pem" >&2; \
	    echo "  Generate: scripts/generate-swu-keys.sh" >&2; \
	    echo "  Or set    SWU_ALLOW_UNSIGNED=1 to build a dev-only .swu (target will reject it)." >&2; \
	    echo "" >&2; \
	    test "$(SWU_ALLOW_UNSIGNED)" = "1" || exit 1; \
	fi
	@if [ -f "meta/meta-acadia/swupdate/keys/swupdate-private.pem" ]; then \
	    echo "Signing sw-description with RSA-4096 ..."; \
	    openssl dgst -sha256 \
	        -sign "meta/meta-acadia/swupdate/keys/swupdate-private.pem" \
	        -out  "$(BUILD_DIR)/swu/sw-description.sig" \
	        "$(BUILD_DIR)/swu/sw-description"; \
	    cd "$(BUILD_DIR)/swu" && \
	        printf 'sw-description\nsw-description.sig\npre-install.sh\npost-install.sh\nrootfs.ext4.gz\n$(SWU_KERNEL)\n$(SWU_DTB)\n' | \
	        cpio -ov -H newc > "$(BUILD_DIR)/$(BOARD)-$(SWU_VERSION).swu"; \
	else \
	    echo "Building UNSIGNED .swu (SWU_ALLOW_UNSIGNED=1; target will REJECT it) ..."; \
	    cd "$(BUILD_DIR)/swu" && \
	        printf 'sw-description\npre-install.sh\npost-install.sh\nrootfs.ext4.gz\n$(SWU_KERNEL)\n$(SWU_DTB)\n' | \
	        cpio -ov -H newc > "$(BUILD_DIR)/$(BOARD)-$(SWU_VERSION).swu"; \
	fi
	@echo "OTA package: $(BUILD_DIR)/$(BOARD)-$(SWU_VERSION).swu"
	@$(MAKE) --no-print-directory deploy-swu DEPLOY_TS=$(DEPLOY_TS)


## Flash to SD card.  Usage: make flash rpi5 DEVICE=/dev/sdX
flash: ## Flash SD card  (requires DEVICE=/dev/sdX)
ifndef DEVICE
	$(error DEVICE is not set — example: make flash DEVICE=/dev/sdb)
endif
	@test -b "$(DEVICE)" || \
	    { echo "ERROR: '$(DEVICE)' is not a block device."; exit 1; }
	$(eval WIC := $(shell find $(BUILD_DIR)/tmp/deploy/images/$(MACHINE) \
	    -name "*.wic.bz2" 2>/dev/null | sort -V | tail -1))
	@test -n "$(WIC)" || \
	    { echo "ERROR: no .wic.bz2 found in $(BUILD_DIR)/tmp/deploy/images/$(MACHINE)"; exit 1; }
	@echo "Flashing $(WIC) → $(DEVICE)"
	bmaptool copy --bmap "$(WIC:.bz2=.bmap)" "$(WIC)" "$(DEVICE)"

# --- Deploy retention: prune old deploy snapshots (task 012) -----------------
# $(call deploy-prune,<type>) — after a successful deploy of one artifact
# type, delete older $(DEPLOY_DIR)/<type>/$(BOARD)_<TS> directories so only
# the newest $(DEPLOY_KEEP) remain. Invoked at the very end of deploy-images,
# deploy-sdk and deploy-esdk; never for deploy-swu (out of scope, task 012).
#
# Guarantees / invariants:
#   * Only the type directory passed as <type> is touched — the caller owns
#     it exclusively, so deploy/swu/ and the other types are out of reach
#     by construction, and nothing outside $(DEPLOY_DIR)/<type> is removed
#     (the glob is anchored at the full path, never at a cwd).
#   * Only directories named $(BOARD)_* are candidates — other boards'
#     snapshots are never matched, let alone removed.
#   * Newest-first ordering comes from the names themselves: DEPLOY_TS is
#     always YYYYMMDD_HHMMSS (fixed width), so plain lexicographic order is
#     chronological order — no dependence on directory mtimes.
#   * The directory just written by this invocation
#     ($(DEPLOY_DIR)/<type>/$(BOARD)_$(DEPLOY_TS)) is never removed, even
#     for DEPLOY_KEEP=0 — the fresh artifact always survives; keep=0 means
#     "keep only the one just deployed". The guard is enforced twice: the
#     awk filter drops the fresh path from the candidate list, and the rm
#     loop refuses to delete it again (defense in depth).
#   * The call is chained with && from the caller, so it runs only after the
#     copy (and, for images, the SHA-256 checksum manifest) succeeded; a
#     failed deploy leaves every existing snapshot untouched.
#
# Failure semantics: when the prune runs, the new artifact is already fully
# written (and verified for images), so a prune error can damage nothing —
# it would only leave stale copies behind. The prune is therefore
# best-effort: rm failures print a loud warning but do not fail the deploy
# (failing here would make a successful deploy look broken to CI while the
# artifact is actually safe on disk). A non-integer DEPLOY_KEEP is rejected
# up front and skips pruning entirely rather than guessing.
#
# Usage: $(call deploy-prune,images) / ,sdk) / ,esdk)
define deploy-prune
	keep='$(DEPLOY_KEEP)'; \
	case "$$keep" in ''|*[!0-9]*) \
	    echo "  WARNING: DEPLOY_KEEP='$$keep' is not a non-negative integer — skipping retention prune"; \
	    exit 0 ;; \
	esac; \
	fresh="$(DEPLOY_DIR)/$(1)/$(BOARD)_$(DEPLOY_TS)"; \
	stale=`ls -1d "$(DEPLOY_DIR)/$(1)/$(BOARD)_"* 2>/dev/null \
	    | LC_ALL=C sort -r \
	    | awk -v keep="$$keep" -v fresh="$$fresh" \
	          'NR > keep && $$0 != fresh { print }'`; \
	if [ -n "$$stale" ]; then \
	    echo "  Retention (DEPLOY_KEEP=$$keep): removing old $(1) snapshots for board $(BOARD):"; \
	    printf '%s\n' "$$stale" | while IFS= read -r old; do \
	        if [ "$$old" = "$$fresh" ]; then \
	            echo "    GUARD: refusing to remove the fresh snapshot $$old"; \
	            continue; \
	        fi; \
	        echo "    rm -rf $$old"; \
	        rm -rf -- "$$old" || echo "    WARNING: could not remove $$old — keeping it"; \
	    done; \
	fi
endef

# -----------------------------------------------------------------------------
# Artifact deployment (called automatically; can also be invoked manually)
# -----------------------------------------------------------------------------

## Copy .wic SD card images → deploy/images/BOARD_TS/
deploy-images: ## Copy .wic artifacts → deploy/images/BOARD_TS/; prune older (DEPLOY_KEEP)
	@src="$(BUILD_DIR)/tmp/deploy/images/$(MACHINE)"; \
	 out="$(DEPLOY_DIR)/images/$(BOARD)_$(DEPLOY_TS)"; \
	 test -d "$$src" || { echo "ERROR: No image artifacts at $$src"; exit 1; }; \
	 echo "Deploying SD card images → $$out ..."; \
	 mkdir -p "$$out"; \
	 find "$$src" -maxdepth 1 \( -type f -o -type l \) \
	     \( -name "*.wic.bz2" -o -name "*.wic.bmap" \) \
	     -exec cp -L {} "$$out/" \;; \
	 install -m 0755 scripts/flash-image.sh "$$out/flash-image.sh"; \
	  sbom="$$(ls "$$src"/$(IMAGE_TARGET)-$(MACHINE).rootfs.spdx.tar.zst 2>/dev/null | head -1)"; \
	 if [ -n "$$sbom" ]; then cp -L "$$sbom" "$$out/"; echo "  SBOM: $$(basename "$$sbom")"; \
	 else echo "  WARNING: no SPDX SBOM in $$src (OS-015)"; fi; \
	 echo "  Done: $$out"; \
	 $(MAKE) --no-print-directory checksums DEPLOY_DIR=$$out && \
	 $(call deploy-prune,images)

## Copy cross-toolchain SDK installer → deploy/sdk/BOARD_TS/
deploy-sdk: ## Copy SDK installer   → deploy/sdk/BOARD_TS/; prune older (DEPLOY_KEEP)
	@src="$(BUILD_DIR)/tmp/deploy/sdk"; \
	 out="$(DEPLOY_DIR)/sdk/$(BOARD)_$(DEPLOY_TS)"; \
	 test -d "$$src" || { echo "ERROR: No SDK artifacts at $$src"; exit 1; }; \
	 echo "Deploying SDK → $$out ..."; \
	 mkdir -p "$$out"; \
	 find "$$src" -maxdepth 1 \( -type f -o -type l \) \
	     -name '*.sh' ! -name '*-ext-*' \
	     -exec cp -L {} "$$out/" \;; \
	 install -m 0755 scripts/install-sdk.sh "$$out/install-sdk.sh"; \
	 echo "  Done: $$out" && \
	 $(call deploy-prune,sdk)

## Copy extensible SDK installer → deploy/esdk/BOARD_TS/
deploy-esdk: ## Copy eSDK installer  → deploy/esdk/BOARD_TS/; prune older (DEPLOY_KEEP)
	@src="$(BUILD_DIR)/tmp/deploy/sdk"; \
	 out="$(DEPLOY_DIR)/esdk/$(BOARD)_$(DEPLOY_TS)"; \
	 test -d "$$src" || { echo "ERROR: No eSDK artifacts at $$src"; exit 1; }; \
	 echo "Deploying eSDK → $$out ..."; \
	 mkdir -p "$$out"; \
	 find "$$src" -maxdepth 1 \( -type f -o -type l \) \
	     -name '*-ext-*.sh' \
	     -exec cp -L {} "$$out/" \;; \
	 install -m 0755 scripts/install-esdk.sh "$$out/install-esdk.sh"; \
	 echo "  Done: $$out" && \
	 $(call deploy-prune,esdk)

## Copy .swu OTA package → deploy/swu/BOARD_TS/
deploy-swu: ## Copy .swu package    → deploy/swu/BOARD_TS/
	@out="$(DEPLOY_DIR)/swu/$(BOARD)_$(DEPLOY_TS)"; \
	 echo "Deploying SWU → $$out ..."; \
	 mkdir -p "$$out"; \
	 cp -L "$(BUILD_DIR)/$(BOARD)-$(SWU_VERSION).swu" "$$out/"; \
	 install -m 0755 scripts/install-swu.sh "$$out/install-swu.sh"; \
	 echo "  Done: $$out"; \
	 $(MAKE) --no-print-directory checksums DEPLOY_DIR=$$out

## Verify the signature of a built .swu against the committed public key
## (task 44). Extracts sw-description + sw-description.sig from the cpio and
## runs openssl dgst -verify with the public key the target bakes in. Fails if
## the bundle is unsigned or its signature does not validate.
## Usage: make verify-swu SWU_FILE=build/rpi5-<ts>.swu
# The key the image trusts; overridable only to test the signing path with a
# throwaway pair.
SWU_PUBKEY ?= $(CURDIR)/meta/meta-acadia/recipes-swupdate/rpi5-swupdate-config/files/swupdate-public.pem

verify-swu: ## Verify a .swu signature against the committed public key (SWU_FILE=)
	@[ -n "$(SWU_FILE)" ] || { echo "error: SWU_FILE is required"; exit 1; }
	@test -f "$(SWU_FILE)" || { echo "error: $(SWU_FILE) not found"; exit 1; }
	@pub="$(SWU_PUBKEY)"; \
	 work="$$(mktemp -d)"; \
	 trap 'rm -rf "$$work"' EXIT; \
	 echo "Extracting signature bundle from $(SWU_FILE) ..."; \
	 cd "$$work" && cpio -id --quiet sw-description sw-description.sig < "$(abspath $(SWU_FILE))" 2>/dev/null \
	   || { echo "error: could not extract sw-description/sig"; exit 1; }; \
	 if [ ! -f sw-description.sig ]; then \
	   echo "error: $(SWU_FILE) is UNSIGNED (no sw-description.sig)"; exit 1; \
	 fi; \
	 if ! openssl dgst -sha256 -verify "$$pub" -signature sw-description.sig sw-description; then \
	   echo "error: signature verification FAILED against public key"; exit 1; fi; \
	 echo "OK: $(SWU_FILE) signature verified against swupdate-public.pem"

# -----------------------------------------------------------------------------
# Image verification (task 5)
# -----------------------------------------------------------------------------
## Write SHA-256 checksums for every artifact in a deploy directory into a
## SHA256SUMS manifest. This is the single canonical image-verification path:
## removable media (.wic.bz2/.bmap), OTA (.swu), and any staged installer
## share one mechanism (SHA-256 + published manifest) that preflight, QA, and
## acceptance all enforce.
## Usage: make checksums DEPLOY_DIR=deploy/images/rpi5_<TS>
checksums: ## Write SHA-256 manifest for a deploy dir (DEPLOY_DIR=)
	@[ -n "$(DEPLOY_DIR)" ] || { echo "ERROR: DEPLOY_DIR is required"; exit 1; }
	@test -d "$(DEPLOY_DIR)" || { echo "ERROR: $(DEPLOY_DIR) does not exist"; exit 1; }
	@echo "Writing SHA-256 manifest for $(DEPLOY_DIR)"
	@cd "$(DEPLOY_DIR)" && \
	  find . -maxdepth 1 -type f ! -name SHA256SUMS | sort | \
	  xargs -r sha256sum > SHA256SUMS
	@echo "  Manifest: $(DEPLOY_DIR)/SHA256SUMS"

## Verify a deploy directory against its SHA-256 manifest. Exits non-zero if
## any artifact is missing, modified, or if no manifest exists. This is the
## check preflight/QA/acceptance invoke to prove the image bytes are the
## exact ones produced by the build.
## Usage: make verify DEPLOY_DIR=deploy/images/BOARD_TS
verify: ## Verify a deploy dir against its SHA-256 manifest (DEPLOY_DIR=)
	@[ -n "$(DEPLOY_DIR)" ] || { echo "error: DEPLOY_DIR is required"; exit 1; }
	@test -f "$(DEPLOY_DIR)/SHA256SUMS" || { echo "FAIL: no SHA256SUMS manifest in $(DEPLOY_DIR)"; exit 1; }
	@echo "Verifying image integrity in $(DEPLOY_DIR) ..."
	@cd "$(DEPLOY_DIR)" && sha256sum -c SHA256SUMS
	@echo "OK: all artifacts match the SHA-256 manifest"

## Emit a release evidence manifest (task 55): source commit, board, checksums,
## SBOM presence, and rollback/verify pointers — what a release must retain so
## recovery/rollback is reproducible.
## Usage: make release-evidence DEPLOY_DIR=deploy/images/BOARD_TS [SWU_FILE=...]
release-evidence:
	@[ -n "$(DEPLOY_DIR)" ] || { echo "error: DEPLOY_DIR is required"; exit 1; }
	@test -d "$(DEPLOY_DIR)" || { echo "error: $(DEPLOY_DIR) does not exist"; exit 1; }
	@sha="$$(git rev-parse HEAD 2>/dev/null)"; \
	 ts="$$(date -u +%Y-%m-%dT%H:%M:%SZ)"; \
	 out="$(DEPLOY_DIR)/RELEASE.json"; \
	 echo "Writing release evidence -> $$out"; \
	 printf '{\n  "board": "$(BOARD)",\n' > "$$out"; \
	 printf '  "source_commit": "%s",\n' "$$sha" >> "$$out"; \
	 printf '  "timestamp": "%s",\n' "$$ts" >> "$$out"; \
	 printf '  "checksums": "SHA256SUMS",\n' >> "$$out"; \
	 sbom="$$(ls "$(DEPLOY_DIR)"/*.spdx.tar.zst 2>/dev/null | head -1)"; \
	 if [ -n "$$sbom" ]; then printf '  "sbom_spdx": "%s",\n' "$$(basename "$$sbom")" >> "$$out"; fi; \
	 cve="$$(ls "$(DEPLOY_DIR)"/*cve*.json 2>/dev/null | head -1)"; \
	 if [ -n "$$cve" ]; then printf '  "cve_report": "%s",\n' "$$(basename "$$cve")" >> "$$out"; fi; \
	 if [ -n "$(SWU_FILE)" ] && [ -f "$(SWU_FILE)" ]; then \
	   printf '  "swu": "%s",\n' "$(SWU_FILE)" >> "$$out"; \
	   printf '  "signature_verified": "see make verify-swu",\n' >> "$$out"; \
	 fi; \
	 printf '  "rollback": "boot-update-contract.md / ROLLBACK_VALIDATION.md"\n' >> "$$out"; \
	 printf '}\n' >> "$$out"; \
	 echo "  Done: $$out"

# -----------------------------------------------------------------------------
# Clean targets
# -----------------------------------------------------------------------------

## Remove build/  (alias for clean-build)
clean: clean-build ## Remove build/

## Remove the build output directory
clean-build:
	rm -rf $(BUILD_DIR)

## Remove all three Docker images (kas, sdk, esdk)
clean-docker: ## Remove kas/sdk/esdk Docker images
	docker rmi -f $(KAS_IMAGE) $(SDK_IMAGE) $(ESDK_IMAGE) 2>/dev/null || true

## Remove build/ and cache/downloads/ and cache/sstate-cache/
clean-all: clean-build ## Remove build/ and cache/downloads/ and cache/sstate-cache/
	rm -rf $(DL_DIR) $(SSTATE_DIR)

# -----------------------------------------------------------------------------
# Utilities
# -----------------------------------------------------------------------------

## Install bash tab-completion (appends a source line to ~/.bashrc)
completion: ## Install bash tab-completion into ~/.bashrc
	@RCFILE="$$HOME/.bashrc"; \
	 LINE="source \"$(CURDIR)/rpi-make-completion.bash\""; \
	 if grep -qF "$$LINE" "$$RCFILE" 2>/dev/null; then \
	     echo "Completion already enabled in $$RCFILE"; \
	 else \
	     printf '\n# rpi Makefile tab-completion\n%s\n' "$$LINE" >> "$$RCFILE"; \
	     echo "Added to $$RCFILE — run: source $$RCFILE"; \
	 fi

# -----------------------------------------------------------------------------
# Help
# -----------------------------------------------------------------------------
# Issue #116: assert the .swu-side copy of pre/post-install.sh in
# meta/meta-acadia/swupdate/ matches the recipe-side copy under
# meta/meta-acadia/recipes-swupdate/rpi5-swupdate-config/files/.
# The two copies exist because the Makefile packages the .swu
# directly from meta-acadia/swupdate/ while the recipe installs
# them to /usr/lib/swupdate/ via SRC_URI.  Per CLAUDE.md C1, drift
# between them silently regresses the rollback chain — only this
# target catches it.
lint-swupdate-sync: ## Assert .swu-side and recipe-side pre/post-install.sh match
	@set -e; \
	for script in pre-install.sh post-install.sh; do \
	    a="meta/meta-acadia/swupdate/$$script"; \
	    b="meta/meta-acadia/recipes-swupdate/rpi5-swupdate-config/files/$$script"; \
	    if [ ! -f "$$a" ]; then \
	        echo "ERROR: $$a missing"; exit 1; \
	    fi; \
	    if [ ! -f "$$b" ]; then \
	        echo "ERROR: $$b missing"; exit 1; \
	    fi; \
	    if ! diff -q "$$a" "$$b" >/dev/null; then \
	        echo "ERROR: $$script has drifted between .swu-side and recipe-side copies:"; \
	        echo "  .swu-side:    $$a"; \
	        echo "  recipe-side:  $$b"; \
	        echo "Fix: edit one and 'cp' it over the other, or rework the recipe to pull"; \
	        echo "     from meta/meta-acadia/swupdate/ directly (see issue #116)."; \
	        exit 1; \
	    fi; \
	    echo "  OK: $$script in sync"; \
	done

lint: lint-swupdate-sync lint-makefile lint-yaml lint-reproducibility lint-release-sources lint-image-packages ## Run all lint checks (Makefile syntax, YAML, release pins, swupdate sync, image packages)

## Reject AUTOREV in project recipes. Every active git recipe must use a
## reviewed 40-character SHA so builds are reproducible and metadata parsing
## does not perform a network lookup. The intentionally disabled
## acadia-client recipe uses a fixed zero SHA and is not matched here.
lint-image-packages: ## Static gate: every IMAGE_INSTALL token in acadia-image*.bb must have a provider recipe (OS-003)
	@bash scripts/check-image-packages.sh

lint-reproducibility: ## Reject AUTOREV source revisions
	@matches="$$(grep -R -nE '^[[:space:]]*SRCREV[^#]*=[^#]*\$\{AUTOREV\}' \
	    meta/meta-acadia/recipes-* --include='*.bb' --include='*.bbappend' 2>/dev/null || true)"; \
	if [ -n "$$matches" ]; then \
	    echo "ERROR: AUTOREV is not allowed in project recipes:"; \
	    echo "$$matches"; \
	    exit 1; \
	fi; \
	echo "  OK: no AUTOREV SRCREV values found"

lint-release-sources: ## Verify the complete production source lock (Task 014 P0-03)
	@bash scripts/check-release-sources.sh

check-production-capability: ## Reject boards outside the Acadia-Hardware production matrix
	@bash scripts/check-production-capability.sh "$(BOARD)" "$(KAS_CONFIG)"

## Production image hardening gate (task 53): debug tooling gated, no
## empty-root/debug-tweaks, sshd not permitting password/root login.
lint-hardening:
	@bash scripts/harden-image-check.sh

## Validate Makefile syntax — parses the full Makefile (all includes,
## conditionals, and variable expansions) without executing any recipe.
## feature.txt §12: "Makefile syntax validation through make lint".
lint-makefile: ## Validate Makefile syntax
	@$(MAKE) -pn >/dev/null 2>&1 \
	    && echo "  OK: Makefile syntax valid" \
	    || { echo "ERROR: Makefile failed to parse"; exit 1; }

## Validate YAML syntax for common, board, and repo kas configuration
## files (feature.txt §12: "YAML validation for common, target, and
## repository configuration files"). Runs inside the KAS container so
## PyYAML does not need to be installed on the host.
lint-yaml: ensure-image ## Validate kas YAML configuration syntax
	@echo "Validating YAML syntax (kas/common.yaml, kas/boards/*.yaml, kas/repos/*.yaml) ..."
	@docker run --rm -v $(CURDIR):/w -w /w $(KAS_IMAGE) \
	    python3 scripts/validate-yaml.py kas/common.yaml kas/boards/*.yaml kas/repos/*.yaml

## Check host prerequisites — Docker and curl (feature.txt §12:
## "Prerequisite checks for Docker and curl through make test").
test: ## Check host prerequisites (docker, curl)
	@echo "Checking prerequisites ..."
	@command -v docker >/dev/null 2>&1 \
	    && echo "  OK: docker found ($$(docker --version))" \
	    || { echo "  FAIL: docker not found in PATH"; exit 1; }
	@command -v curl >/dev/null 2>&1 \
	    && echo "  OK: curl found ($$(curl --version | head -1))" \
	    || { echo "  FAIL: curl not found in PATH"; exit 1; }
	@echo "All prerequisites satisfied."

## Target-required network integration tests (task 32). Run on a booted image;
## skips (target-required) on a host without the target link.
test-target: ## Run target-required network/modem bats tests against a booted image
	@if command -v bats >/dev/null 2>&1; then \
		bats meta/meta-acadia/recipes-connectivity/rpi5-connectivity/tests \
			meta/meta-acadia/recipes-swupdate/rpi5-swupdate-config/tests; \
	else \
		echo "bats not installed — target tests skipped (target-required)"; \
	fi

## Validate every board's kas configuration: the file exists and has a
## non-empty 'machine:' field (feature.txt §12: "Automatic validation of
## every target configuration and its MACHINE field" / "Target
## configuration validation through make check-board").
check-board: ## Validate every board's kas config has a MACHINE field
	@echo "Validating board configurations ..."
	@fail=0; \
	for f in kas/boards/*.yaml; do \
	    board=$$(basename "$$f" .yaml); \
	    m=$$(grep '^machine:' "$$f" 2>/dev/null | awk '{print $$2}'); \
	    if [ -z "$$m" ]; then \
	        echo "  FAIL: $$f has no 'machine:' field"; \
	        fail=1; \
	    else \
	        echo "  OK: $$board -> MACHINE=$$m"; \
	    fi; \
	done; \
	test "$$fail" -eq 0 || { echo "ERROR: one or more board configs failed validation"; exit 1; }

## Validate BitBake metadata (parse-only, no build) for the selected
## BOARD, plus a static check that the middleware/cloud/debug/SDK/ptest
## features (§6, §8) are wired into the image recipe.
## feature.txt §12: "BitBake metadata validation through make validate" /
## "Validation of middleware, cloud, debug, SDK, development-package,
## and ptest features".
validate: check-board ensure-image kas-container-script ## Parse BitBake metadata + check middleware/cloud/debug/ptest wiring
	@echo "Parsing BitBake metadata for BOARD=$(BOARD) (MACHINE=$(MACHINE)) ..."
	$(KAS_RUN) shell $(KAS_CONFIG) -c "bitbake -p"
	@echo ""
	@echo "Checking feature wiring in $(IMAGE_TARGET) recipe ..."
	@img="meta/meta-acadia/recipes-core/images/acadia-image.bb"; \
	 fail=0; \
	 for token in packagegroup-acadia-middleware packagegroup-acadia-cloud tools-debug ptest-pkgs; do \
	     grep -qF "$$token" "$$img" || { echo "  FAIL: $$token not referenced in $$img"; fail=1; }; \
	 done; \
	 if [ "$$fail" -eq 0 ]; then \
	     echo "  OK: middleware/cloud/debug/ptest features present"; \
	 else \
	     echo "ERROR: feature validation failed"; exit 1; \
	 fi

# ── Help ──────────────────────────────────────────────────────────────────────
# Targets are self-documenting: text after `## ` on a target line is picked up
# by `make help` automatically, so the listing can never drift from the rules.
.PHONY: help
version: ## Print the project version (CONV-004)
	@git describe --tags --always 2>/dev/null || echo "0.0.0"

help: ## Show this help
	@printf '\n  \033[1m%s\033[0m\n' 'Acadia-OS'
	@printf '  Usage: make <target> [VAR=value ...]\n'
	@printf '\n'
	@awk 'BEGIN {FS = ":.*?## "} /^[a-zA-Z0-9_.\/-]+:.*?## / { printf "    \033[36m%-24s\033[0m %s\n", $$1, $$2 }' $(MAKEFILE_LIST)
	@printf '\n'

# Host prerequisites. Never uses sudo: Docker must already be installed and
# the current user must be in the docker group. Everything else (buildx,
# emulation, toolchains) is fetched through Docker into $$HOME.
.PHONY: setup docker-install
setup: docker-install ## Prepare host: Docker access, buildx, emulation (no sudo)
	@docker buildx version >/dev/null 2>&1 || { \
		echo "Installing docker buildx plugin into $$HOME/.docker/cli-plugins..."; \
		mkdir -p "$$HOME/.docker/cli-plugins" && \
		c=$$(docker create docker/buildx-bin /buildx) && \
		docker cp "$$c:/buildx" "$$HOME/.docker/cli-plugins/docker-buildx" && \
		docker rm "$$c" >/dev/null; }
	@echo "Host is ready."

docker-install: ## Verify Docker is installed and usable without sudo
	@command -v docker >/dev/null 2>&1 || { echo "ERROR: Docker is not installed. Ask an admin to install it and add $$(id -un) to the docker group."; exit 1; }
	@docker info >/dev/null 2>&1 || { echo "ERROR: cannot reach the Docker daemon as $$(id -un). Add this user to the docker group."; exit 1; }

# Standard fleet target: run the same stages as .basecamp.yml locally.
.PHONY: ci
ci: ## Run the Basecamp pipeline stages locally (setup, build, test, lint)
	@./bootstrap.sh

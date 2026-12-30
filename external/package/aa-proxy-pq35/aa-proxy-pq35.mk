AA_PROXY_PQ35_VERSION = local
AA_PROXY_PQ35_SITE = /aa-proxy/aa-proxy-pq35
AA_PROXY_PQ35_SITE_METHOD = local

# obtain git hashes for aa-proxy-pq35 and buildroot
BUILDROOT_DIR = $(realpath $(TOPDIR)/..)
BUILDROOT_COMMIT = $(shell git config --global --add safe.directory $(BUILDROOT_DIR) && git -C $(BUILDROOT_DIR) rev-parse HEAD)
AA_PROXY_PQ35_COMMIT = $(shell git config --global --add safe.directory $(AA_PROXY_PQ35_SITE) && git -C $(AA_PROXY_PQ35_SITE) rev-parse HEAD)

define AA_PROXY_PQ35_INSTALL_TARGET_CMDS
	$(INSTALL) -D -m 0755 $(@D)/target/$(RUSTC_TARGET_NAME)/release/aa-proxy-pq35 $(TARGET_DIR)/usr/bin/aa-proxy-pq35
	$(INSTALL) -D -m 0644 $(@D)/contrib/aa-proxy-pq35.toml $(TARGET_DIR)/etc/aa-proxy-pq35.toml
	$(INSTALL) -D -m 0755 $(@D)/contrib/S95aa-proxy-pq35 $(TARGET_DIR)/etc/init.d/S95aa-proxy-pq35
	$(INSTALL) -D -m 0644 $(@D)/contrib/pq35_bridge.wasm $(TARGET_DIR)/usr/share/aa-proxy-pq35/pq35_bridge.wasm
endef

# Use KCONFIG_SET_OPT(...,y) so existing =m defconfig defaults (e.g. bcm2711 CONFIG_SPI_BCM2835=m)
# are promoted to built-in =y instead of being skipped by KCONFIG_ENABLE_OPT.
define AA_PROXY_PQ35_LINUX_CONFIG_FIXUPS
	$(call KCONFIG_SET_OPT,CONFIG_CAN,y)
	$(call KCONFIG_SET_OPT,CONFIG_CAN_RAW,y)
	$(call KCONFIG_SET_OPT,CONFIG_CAN_BCM,y)
	$(call KCONFIG_SET_OPT,CONFIG_CAN_DEV,y)
	$(call KCONFIG_SET_OPT,CONFIG_CAN_NETLINK,y)
	$(call KCONFIG_SET_OPT,CONFIG_CAN_CALC_BITTIMING,y)
	$(call KCONFIG_SET_OPT,CONFIG_CAN_MCP251X,y)
	$(call KCONFIG_SET_OPT,CONFIG_SPI,y)
	$(call KCONFIG_SET_OPT,CONFIG_SPI_BCM2835,y)
	$(call KCONFIG_SET_OPT,CONFIG_SERIAL_8250,y)
	$(call KCONFIG_SET_OPT,CONFIG_SERIAL_8250_BCM2835AUX,y)
endef

ifeq ($(BR2_PACKAGE_RPI_FIRMWARE),y)
AA_PROXY_PQ35_DEPENDENCIES += rpi-firmware
AA_PROXY_PQ35_INSTALL_IMAGES = YES

define AA_PROXY_PQ35_RPI_CAN_CONFIG
	if [ -f $(BINARIES_DIR)/rpi-firmware/config.txt ]; then \
		if grep -q "^[[:space:]]*dtoverlay=mcp2515-can0" $(BINARIES_DIR)/rpi-firmware/config.txt; then \
			$(SED) 's/^[[:space:]]*dtoverlay=mcp2515-can0.*/dtoverlay=mcp2515-can0,oscillator=16000000,interrupt=23/' $(BINARIES_DIR)/rpi-firmware/config.txt; \
			if ! grep -q "^[[:space:]]*dtparam=spi=on" $(BINARIES_DIR)/rpi-firmware/config.txt; then \
				printf '\n[all]\ndtparam=spi=on\n' >> $(BINARIES_DIR)/rpi-firmware/config.txt; \
			fi; \
			if grep -q "^[[:space:]]*enable_uart=" $(BINARIES_DIR)/rpi-firmware/config.txt; then \
				$(SED) 's/^[[:space:]]*enable_uart=.*/enable_uart=1/' $(BINARIES_DIR)/rpi-firmware/config.txt; \
			else \
				printf '\n[all]\nenable_uart=1\n' >> $(BINARIES_DIR)/rpi-firmware/config.txt; \
			fi; \
		else \
			printf '\n[all]\n# Waveshare 2-CH CAN HAT (Channel 0: MCP2515, 16MHz, INT GPIO23)\ndtparam=spi=on\ndtoverlay=mcp2515-can0,oscillator=16000000,interrupt=23\n' >> $(BINARIES_DIR)/rpi-firmware/config.txt; \
			if grep -q "^[[:space:]]*enable_uart=" $(BINARIES_DIR)/rpi-firmware/config.txt; then \
				$(SED) 's/^[[:space:]]*enable_uart=.*/enable_uart=1/' $(BINARIES_DIR)/rpi-firmware/config.txt; \
			else \
				printf 'enable_uart=1\n' >> $(BINARIES_DIR)/rpi-firmware/config.txt; \
			fi; \
		fi; \
	fi
endef
AA_PROXY_PQ35_POST_INSTALL_IMAGES_HOOKS += AA_PROXY_PQ35_RPI_CAN_CONFIG
endif

AA_PROXY_PQ35_CARGO_BUILD_OPTS = --package aa-proxy-pq35

# pass git hashes as env variables
AA_PROXY_PQ35_CARGO_ENV = \
	AA_PROXY_PQ35_COMMIT="$(AA_PROXY_PQ35_COMMIT)" \
	BUILDROOT_COMMIT="$(BUILDROOT_COMMIT)"

# use own toolchain only for RISC-V builds (milkv-duos)
ifeq ($(findstring milkv-duos,$(CONFIG_DIR)),milkv-duos)
# Add our own toolchain to path
AA_PROXY_PQ35_CARGO_ENV += PATH=/app/buildroot/output/milkv-duos/build/riscv/bin:$(BR_PATH)
endif

define AA_PROXY_PQ35_VENDOR_CONFIG
	mkdir -p $(BR_CARGO_HOME) && \
	cd $(@D) && \
	CARGO_HOME=$(BR_CARGO_HOME) $(HOST_DIR)/bin/cargo vendor \
		--manifest-path Cargo.toml --locked VENDOR >/dev/null && \
	mkdir -p .cargo && \
	printf '[source.crates-io]\nreplace-with = "vendored-sources"\n\n[source.vendored-sources]\ndirectory = "VENDOR"\n' > .cargo/config.toml
endef
AA_PROXY_PQ35_PRE_BUILD_HOOKS += AA_PROXY_PQ35_VENDOR_CONFIG

$(eval $(cargo-package))

# Caching für lokale Entwicklung deaktivieren: Bei jedem 'make' neu syncen und bauen.
# Alle drei Stamps müssen explizit invalidiert werden, da Buildroot zwischen
# rsync und configure eine order-only dependency (|) verwendet, die keine
# Timestamp-Propagation auslöst.
.PHONY: aa-proxy-pq35-force-build
$(AA_PROXY_PQ35_DIR)/.stamp_rsynced: aa-proxy-pq35-force-build
$(AA_PROXY_PQ35_DIR)/.stamp_built: aa-proxy-pq35-force-build
$(AA_PROXY_PQ35_DIR)/.stamp_target_installed: aa-proxy-pq35-force-build
$(AA_PROXY_PQ35_DIR)/.stamp_images_installed: aa-proxy-pq35-force-build

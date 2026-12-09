# OpenWrt NSS for JDCloud Houyi RE-CS-03

[中文](README.md) | [English](README_en.md)

OpenWrt NSS firmware and build scripts for the JDCloud Houyi AX3000 (**RE-CS-03**) with its stock eMMC partition layout. The image includes LuCI and board support for wired or wireless WAN, a separate LAN, and eMMC storage.

## 1. Download

Use `re-cs-03-nss-factory.bin` for installation. The build is **`r0-06b821c3`** with Linux `6.18.66`. Download its `.sha256` file and follow the [verification steps](firmware/README_en.md). [Project Releases](https://github.com/DeperTan/houyi-re-cs-03-openwrt/releases)

## 2. Install

1. Confirm the model and partition layout. Back up the boot partitions, ART, and data using the [backup guide](docs/en/recovery.md#pre-install-backup).
2. If you have compatible U-Boot, follow the [web installation steps](docs/en/install.md#3-flash-via-u-boot-web-ui). On stock firmware with a supported root maintenance shell, [install U-Boot first](docs/en/install.md#6-flash-u-boot-from-a-maintenance-shell).
3. After rebooting, reconnect to LAN, restore DHCP on the PC, and check the running version in LuCI.

## 3. Configure and verify

Follow [First-Time Setup](docs/en/configure.md) to configure the uplink and eMMC, then enable NSS. Hardware checks covered web installation, software reboot, cold boot, and bidirectional wireless NSS/ECM offload. Follow the [validation guide](docs/en/validation.md) to test your own setup.

## 4. Recover or upgrade

If the system is unreachable, follow the [recovery guide](docs/en/recovery.md) to reinstall through compatible U-Boot. The [image guide](firmware/README_en.md#2-older-recovery-image) also lists the tested Nwrt R25.6 recovery image and its checksum.

## 5. Build from source

Start with the [build guide](docs/en/build.md). The script pins upstream commits and exports the image, build configuration, package manifest, and checksum. [Upstream sources and licensing](docs/en/sources.md)

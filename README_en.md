# OpenWrt NSS for JDCloud Houyi RE-CS-03

[中文](README.md) | [English](README_en.md)

OpenWrt NSS firmware and build scripts for the JDCloud Houyi AX3000 (**RE-CS-03**) with its stock eMMC partition layout. The image includes LuCI and board support for wired or wireless WAN, a separate LAN, and eMMC storage.

**No disassembly required.** On stock firmware you can open a root Telnet shell from the admin web interface and write U-Boot directly; devices with compatible U-Boot can be flashed over Ethernet through the U-Boot web recovery page.

## 1. Download

Use `re-cs-03-nss-factory.bin` for installation. The build is **`r0-06b821c3`** with Linux `6.18.66`. Download its `.sha256` file and follow the [verification steps](firmware/README_en.md). [Project Releases](https://github.com/DeperTan/houyi-re-cs-03-openwrt/releases)

## 2. Install without disassembly

1. Confirm the model and partition layout. Back up the boot partitions, ART, and data using the [backup guide](docs/en/recovery.md#pre-install-backup).
2. On stock firmware, open a [root Telnet shell without disassembly](docs/en/install.md#2-get-a-root-telnet-shell-from-stock-firmware), [back up](docs/en/recovery.md#pre-install-backup), then [write U-Boot](docs/en/install.md#4-flash-u-boot-from-a-maintenance-shell). Devices with compatible U-Boot can go straight to the [web installation steps](docs/en/install.md#6-flash-via-u-boot-web-ui).
3. After rebooting, reconnect to LAN, restore DHCP on the PC, and check the running version in LuCI.

## 3. Configure and verify

Follow [First-Time Setup](docs/en/configure.md) to configure the uplink and eMMC, then enable NSS. Hardware checks covered web installation, software reboot, cold boot, and bidirectional wireless NSS/ECM offload. Follow the [validation guide](docs/en/validation.md) to test your own setup.

## 4. Recover or upgrade

If the system is unreachable, follow the [recovery guide](docs/en/recovery.md) to reinstall through compatible U-Boot. The [image guide](firmware/README_en.md#2-older-recovery-image) also lists the tested Nwrt R25.6 recovery image and its checksum.

## 5. Build from source

Start with the [build guide](docs/en/build.md). The script pins upstream commits and exports the image, build configuration, package manifest, and checksum. [Upstream sources and licensing](docs/en/sources.md)

## 6. Credits and support

Thanks to the OpenWrt and LuCI maintainers. pmyy-wt provided the initial Houyi port and board data. kuncy7 and upstream NSS maintainers provided IPQ50xx NSS/ECM support. cbywyz archived the older recovery image. This project builds on their work with the RE-CS-03 switch CPU port adjustment and hardware validation. [Original Houyi port](https://github.com/pmyy-wt/jdc_re-cs-03) · [Upstream NSS work](https://github.com/kuncy7/openwrt-nss-edma) · [Recovery archive](https://github.com/cbywyz/jdcloud-nezha-ax3000-rescue/releases/tag/v1.0-firmware)

If this project helped you install OpenWrt on your Houyi, consider giving it a **⭐ Star** so you can find the guide and firmware updates again. [Open the GitHub repository](https://github.com/DeperTan/houyi-re-cs-03-openwrt)

# OpenWrt NSS for JDCloud Houyi RE-CS-03

[中文](README.md) | [English](README_en.md)

OpenWrt NSS firmware and build scripts for the JDCloud Houyi AX3000 (model `RE-CS-03` on the bottom label).

Includes LuCI for configuring wired or 5 GHz wireless WAN, a separate downstream LAN, and eMMC storage. The test unit passed cold power cycles and eMMC persistence checks. Bidirectional NSS/ECM offload over 5 GHz at 160 MHz reached about 806 Mbps down and 586 Mbps up.

## Images

| Image | Kernel | Status |
| --- | --- | --- |
| `r0-06b821c3` (NSS) | Linux `6.18.66` | Main build. Tested on hardware: U-Boot web flash, eMMC read/write, soft reboot, cold boot, and bidirectional NSS offload over 5 GHz 160 MHz wireless WAN. |
| OpenWrt `25.12.6` Baseline | Linux `6.12.112` | Non-NSS baseline. Verified to flash via U-Boot and boot cleanly. Keep a copy around as a fallback/recovery image. |

Full test conditions, throughput numbers, and untested items are in [Hardware Validation](docs/en/validation.md).

## Getting Started

Before touching anything, make sure your device label says **RE-CS-03** and it still has the stock eMMC partition layout.

1. Grab the `factory.bin` and the baseline fallback image from [Firmware Selection](firmware/README_en.md) and check their SHA-256 hashes.
2. Back up your stock partitions and `ART` to your PC first—see [Backup & Recovery](docs/en/recovery.md#pre-install-backup) (`ART` is unique per device, don't lose it).
3. If you already have compatible U-Boot installed, follow the [web installation steps](docs/en/install.md#3-flash-via-u-boot-web-ui). On stock firmware with a supported root maintenance shell, [install U-Boot first](docs/en/install.md#6-flash-u-boot-from-a-maintenance-shell).
4. Once LuCI is up, follow [First-Time Setup](docs/en/configure.md) to configure WAN, mount eMMC, and turn on NSS (it's off by default on first boot to make troubleshooting easier).
5. For upgrades or unbricking, see [Backup, Recovery & Upgrades](docs/en/recovery.md).

## Building from Source

Check out the [Build Guide](docs/en/build.md) if you want to customize or rebuild it yourself.

All upstream commits are pinned in the build script. The board patch sets up QCA8337 CPU port 6, the 6 MiB FIT layout, and device support, and each build saves its `.config`, feeds, package manifest, and checksums. Upstream credits and licensing are in [Sources & Licensing](docs/en/sources.md).

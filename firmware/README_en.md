# Firmware Selection & Verification

[中文](README.md)

## 1. Installation image

### r2 Apps · Linux 6.18.66

Download the [offline ZIP](https://github.com/DeperTan/houyi-re-cs-03-openwrt/releases/download/r2-06b821c3/re-cs-03-nss-r2-offline.zip) and its [SHA-256](https://github.com/DeperTan/houyi-re-cs-03-openwrt/releases/download/r2-06b821c3/re-cs-03-nss-r2-offline.zip.sha256). Only use the original eMMC layout. Verify and extract it. Upload only `re-cs-03-nss-r2-apps-factory.bin` through U-Boot, then use [the offline installer](r2-06b821c3/INSTALL.txt) on your PC. The default LAN address is `192.168.69.1`. Existing OpenWrt addresses are preserved.

| File | Size in bytes | SHA-256 |
| --- | ---: | --- |
| ZIP | 84,421,337 | `c69fb3e49648e52109860bdf2618cd46d5da3c67f5976eefc40feafd43c6ef64` |
| BIN | 63,725,758 | `cd2dfbcb842b876a28d437629bb3c41cd0c7d1b58bb9dc6ab4b6b159b689226a` |

[Apps, build and validation](r2-06b821c3/) · [Package list](r2-06b821c3/r2.manifest) · [Source notes](r2-06b821c3/redistribution/)

### r1 Lite

Download `re-cs-03-nss-factory.bin` and its `.sha256` file from [Project Releases](https://github.com/DeperTan/houyi-re-cs-03-openwrt/releases/tag/r1-06b821c3). The build is `r1-06b821c3` with Linux `6.18.66`. Verify the download and flash through the compatible U-Boot `Firmware update` page. [Hardware validation](../docs/en/validation.md)

This image supports the **stock eMMC partition table only**. Do not flash it on devices repartitioned by the Enshan "big-partition U-Boot" tutorial (tid=8428102), where rootfs becomes a 256 MiB `p15`.

| Size (bytes) | SHA-256 |
| ---: | --- |
| 62,387,180 | `1eccd3716ab95af4b416a6345a53df126510256b7d6cc365eba9a9fcef3a1930` |

If you [build from source](../docs/en/build.md), use the image and checksum in `out/`. Build records for the verified image are in [`r1-06b821c3/`](r1-06b821c3/).

After flashing, try the wired DHCP gateway. Stock migration retains `192.168.68.1`. Clean defaults usually use `192.168.1.1`. [r0 archive](r0-06b821c3/)

## 2. Older recovery image

**Nwrt R25.6** (Linux `5.4.250`, QSDK) is available for recovery. The upstream release targets the Nezha RE-OS-03U. We flashed this exact file on a Houyi RE-CS-03 through the U-Boot `25.02.06` web interface and verified boot, LAN management, and a software reboot. [Upstream release](https://github.com/cbywyz/jdcloud-nezha-ax3000-rescue/releases/tag/v1.0-firmware)

| Upstream file | Size (bytes) | SHA-256 |
| --- | ---: | --- |
| [`nwrt-qsdk.bin`](https://github.com/cbywyz/jdcloud-nezha-ax3000-rescue/releases/download/v1.0-firmware/nwrt-qsdk.bin) | 52,444,982 | `43b6a8065cc1a12e88a52e0693e8ad6b08ff4abc8283bcc8629e146fefa6c99a` |

## 3. Verify downloads

Examples use r2. For r1, substitute `re-cs-03-nss-factory.bin` for the ZIP filename.

In PowerShell, compare the output with the SHA-256 listed for your file.

```powershell
Get-FileHash -Algorithm SHA256 -LiteralPath .\re-cs-03-nss-r2-offline.zip
```

On Linux, run this from the directory containing the installation image and checksum. For the older recovery image, use `sha256sum ./nwrt-qsdk.bin` and compare with the table above.

```sh
sha256sum -c re-cs-03-nss-r2-offline.zip.sha256
```

Confirm the model and checksum, then follow the [installation guide](../docs/en/install.md) or [recovery guide](../docs/en/recovery.md).

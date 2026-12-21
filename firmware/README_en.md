# Firmware Selection & Verification

[中文](README.md)

## 1. Installation image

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

In PowerShell, compare the output with the SHA-256 listed for your file.

```powershell
Get-FileHash -Algorithm SHA256 -LiteralPath .\re-cs-03-nss-factory.bin
```

On Linux, run this from the directory containing the installation image and checksum. For the older recovery image, use `sha256sum ./nwrt-qsdk.bin` and compare with the table above.

```sh
sha256sum -c re-cs-03-nss-factory.bin.sha256
```

Confirm the model and checksum, then follow the [installation guide](../docs/en/install.md) or [recovery guide](../docs/en/recovery.md).

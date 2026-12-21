# OpenWrt NSS for JDCloud Houyi RE-CS-03

[中文](README.md) | [English](README_en.md)

OpenWrt NSS firmware and build scripts for the JDCloud Houyi AX3000 (**RE-CS-03**) with its stock eMMC partition layout. The image includes LuCI and board support for wired or wireless WAN, a separate LAN, and eMMC storage.

**No disassembly required.** On stock firmware you can open a root Telnet shell from the admin web interface and write U-Boot directly; devices with compatible U-Boot can be flashed over Ethernet through the U-Boot web recovery page.

## 1. Download

Only for **RE-CS-03 with the original eMMC layout**. Do not flash devices converted to the community big-partition layout. [Check your download](firmware/README_en.md) before flashing.

| Edition | Download | Includes |
| --- | --- | --- |
| [r2 Apps](https://github.com/DeperTan/houyi-re-cs-03-openwrt/releases/tag/r2-06b821c3) | [Offline ZIP](https://github.com/DeperTan/houyi-re-cs-03-openwrt/releases/download/r2-06b821c3/re-cs-03-nss-r2-offline.zip) | Full KuCat menus, PassWall2, SmartDNS, package manager and automatic eMMC mounting |
| [r1 Lite](https://github.com/DeperTan/houyi-re-cs-03-openwrt/releases/tag/r1-06b821c3) | `re-cs-03-nss-factory.bin` | Choose your own extra apps |
| [r0 Archive](https://github.com/DeperTan/houyi-re-cs-03-openwrt/releases/tag/r0-06b821c3) | `re-cs-03-nss-factory.bin` | Same filename as r1. Verify the release tag and checksum |

**For r2**, extract the ZIP and upload only the `.bin` in U-Boot. After rebooting, use the [included installer](firmware/r2-06b821c3/INSTALL.txt) on your PC to add the Mihomo core over LAN. It works offline and keeps an existing core.

After installation, connect to LAN, enable DHCP and open the wired gateway in a browser. r1 usually uses `192.168.1.1` on a clean install and `192.168.68.1` with matching stock settings. r2 uses `192.168.69.1` for both cases and keeps an existing OpenWrt address.

## 2. Install without disassembly

The whole route needs **no disassembly and no TTL serial console**. It is five steps; full commands, checksums, and pitfalls live in the linked docs:

**Step 1 · Get a root Telnet shell from the stock web interface**
The stock management API's `set_port_forward` endpoint parses the `src-dport` port number and passes the remainder to a shell, so writing `1234;` plus a backtick-quoted command executes it: sign in via `session/login`, then inject `factory_hm info telnet 1` (enables and persists the Telnet switch) and `telnetd` (starts it now), and log in on port 23 as `root` with the admin password. Verified injectable versions: `4.3.1.r4318`, `4.5.3.r4532`, `4.5.3.r4546`; newer builds may be patched. Windows helper: [scripts/houyi-telnet.ps1](scripts/houyi-telnet.ps1). → [Install guide §2](docs/en/install.md#2-get-a-root-telnet-shell-from-stock-firmware)

**Step 2 · Back up the first ~277 MiB of eMMC (your rescue baseline)**
The first `566,818` 512-byte sectors cover the primary GPT, both `APPSBL` slots, `ART` calibration, the stock kernel and rootfs, and p22. Stream them back with `dd | gzip | nc` and verify byte count and SHA-256. **ART is unique per unit — never use someone else's.** Windows receiver: [scripts/houyi-backup-receiver.ps1](scripts/houyi-backup-receiver.ps1). → [Backup guide](docs/en/recovery.md#pre-install-backup)

**Step 3 · Write the third-party U-Boot (both slots, verify each)**
Verify pmyy's `uboot.mbn` (543,506 bytes), zero-pad it to 640 KiB, write the `p11` / `p12` `APPSBL` slots, and after each write run `sync` and compare the read-back SHA-256; only reboot once both slots pass. Do not touch GPT, BOOTCONFIG, or ART. Telnet transfer helper: [scripts/houyi-file-server.ps1](scripts/houyi-file-server.ps1). → [Install guide §4](docs/en/install.md#4-flash-u-boot-from-a-maintenance-shell)

**Step 4 · Flash the factory image from the U-Boot web page**
Connect the PC to the **WAN port** (the recovery page only listens on WAN) with static `192.168.1.2/24` and no gateway; power on while holding the physical **JOY button** (not the reset pinhole), open `http://192.168.1.1/`, and confirm the footer reads `uboot2.0 version:25.02.06`. Upload with `curl -F` — **PowerShell 7's `Invoke-WebRequest -Form` is reset instantly by the built-in lwIP service**. Keep power on after `UPDATE IN PROGRESS`, wait for the automatic reboot, then move the cable to a LAN port and enter LuCI. → [Install guide §5–7](docs/en/install.md#5-enter-u-boot-web-recovery)

**Step 5 · Enable NSS and validate**
NSS starts disabled by default on a fresh install: once LAN and internet work, enable NSS and Wi-Fi offload, disable flow offloading, then confirm traffic actually enters NSS with `iperf3` plus `ecm_dump.sh`. Measured on the test unit over a 5 GHz wireless uplink: 806.1 Mbps down / 586.1 Mbps up. → [First-Time Setup](docs/en/configure.md) · [Validation](docs/en/validation.md)

> Devices that already run a compatible U-Boot can skip steps 1–3 and start at step 4. If any checksum check fails, stop and follow the [recovery guide](docs/en/recovery.md).

**How this route compares** — the injection entry itself is a community-known method (sources in [Upstream Sources & Credits](docs/en/sources.md#community-method--credits)); this project's contribution is packaging it into a hardware-verified, end-to-end documented flow:

| Route | Disassembly | Partition table | Notes |
| --- | :---: | --- | --- |
| TTL serial (pmyy-wt / GWRT / Nwrt docs) | required | stock or big-partition | needs a screwdriver, TTL cable, and a serial terminal |
| Telnet + big-partition reflash (Enshan tid=8428102 etc.) | not required | GPT repartitioned (256 MiB rootfs) | needs matching big-partition firmware; incompatible with this image |
| **This project: Telnet + stock partitions** | **not required** | **stock GPT kept** | checksum-verified backup and writes, helper scripts, setup-wizard recovery, bilingual docs |

## 3. Configure and verify

Follow [First-Time Setup](docs/en/configure.md) to configure the uplink and eMMC, then enable NSS. Hardware checks covered web installation, software reboot, cold boot, and bidirectional wireless NSS/ECM offload. Follow the [validation guide](docs/en/validation.md) to test your own setup.

## 4. Recover or upgrade

If the system is unreachable, follow the [recovery guide](docs/en/recovery.md) to reinstall through compatible U-Boot. The [image guide](firmware/README_en.md#2-older-recovery-image) also lists the tested Nwrt R25.6 recovery image and its checksum.

## 5. Build from source

Start with the [build guide](docs/en/build.md). The script pins upstream commits and exports the image, build configuration, package manifest, and checksum. [Upstream sources and licensing](docs/en/sources.md)

DeperTan also offers the original documentation and standalone scripts under [MITNC-1.0](LICENSES/LicenseRef-MITNC-1.0.txt). OpenWrt-derived patches remain under [GPL-2.0-only](LICENSE). Firmware and third-party components keep their own licenses. See [licensing scope](docs/en/sources.md#licensing--redistribution).

## 6. Credits and support

Thanks to the OpenWrt and LuCI maintainers. pmyy-wt provided the initial Houyi port and board data. kuncy7 and upstream NSS maintainers provided IPQ50xx NSS/ECM support. cbywyz archived the older recovery image. This project builds on their work with the RE-CS-03 switch CPU port adjustment and hardware validation. [Original Houyi port](https://github.com/pmyy-wt/jdc_re-cs-03) · [Upstream NSS work](https://github.com/kuncy7/openwrt-nss-edma) · [Recovery archive](https://github.com/cbywyz/jdcloud-nezha-ax3000-rescue/releases/tag/v1.0-firmware)

If this project helped you install OpenWrt on your Houyi, consider giving it a **⭐ Star** so you can find the guide and firmware updates again. [Open the GitHub repository](https://github.com/DeperTan/houyi-re-cs-03-openwrt)

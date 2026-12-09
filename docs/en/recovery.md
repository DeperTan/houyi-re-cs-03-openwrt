# Backup, Recovery & Upgrades

## Pre-Install Backup

1. **Record partition info**: Over SSH, inspect `cat /proc/partitions`, `block info`, and `/sys/class/block/mmcblk0p*/uevent` against the [partition table](install.md#step-2-verify-the-partition-table). If `sgdisk` is available, save a GPT backup as well.
2. **Back up critical partitions**: On the stock layout, the first `566,818` 512-byte sectors cover the primary GPT, boot partitions, both `APPSBL` slots, `ART` calibration data, stock kernel/rootfs, and `p22`. Back up `p23` and any later data partitions separately (unmounted image or file-level backup).
3. **Pull the backup from a Linux PC.** Replace `ROUTER` with the authorized maintenance address. Set `HOUYI_BACKUP_DIR` to an existing private directory outside the repository.

```sh
(
  set -eu
  umask 077
  cd "${HOUYI_BACKUP_DIR:?Set HOUYI_BACKUP_DIR first}"
  backup=$(mktemp -d ./houyi-device-backup.XXXXXXXX)
  cd "$backup"
  ssh root@ROUTER 'dd if=/dev/mmcblk0 bs=512 count=566818' > emmc-head.img
  test "$(wc -c < emmc-head.img)" -eq 290210816
  sha256sum emmc-head.img > emmc-head.img.sha256
  sha256sum -c emmc-head.img.sha256
  printf 'Backup saved to: %s\n' "$PWD"
)
```

If you are already on OpenWrt, also export your config via **System → Backup / Flash Firmware** and back up any personal data on eMMC.

## Recovering from a Bad Flash

1. **Rule out LAN issues**: Make sure flashing finished, switch your PC back to DHCP, and test each LAN port. Try static `192.168.1.2/24` (no gateway) to reach `192.168.1.1` or your previous custom LAN IP.
2. **Enter U-Boot**: Unplug other cables, connect your PC to **WAN** with static IP `192.168.1.2/24` (no gateway). Power off, hold **JOY**, power on, release after blinking stops, and open `http://192.168.1.1/` (`uboot2.0 version:25.02.06`).
3. **Flash a known-good image.** Upload a verified [fallback image](../../firmware/README_en.md), such as the `25.12.6` baseline, once. After reboot, return to LAN with DHCP, check LuCI and the running version, and verify the actual mounts with `mount`. Data partitions were preserved in our hardware validation. Keep an off-device backup for your own restore.
4. **U-Boot unreachable**: Check power, Ethernet cable, WAN port, PC IP, and the JOY button. If both boot slots or GPT are corrupted, low-level recovery with **your own device's backup** is required (**never** flash another unit's `ART` partition).

> **Note:** `UPDATE IN PROGRESS` only means the upload succeeded. Flashing is only confirmed once the router boots, LAN management works, and the reported version matches.

## Upgrades

Back up your config and data first, and keep a fallback image ready.

* This repo currently builds `factory.bin` images (for U-Boot).
* For LuCI **System → Backup / Flash Firmware**, only use a `sysupgrade.bin` explicitly verified for RE-CS-03 and compatible with your current build. Stop if the compatibility check fails. See [OpenWrt LuCI sysupgrade](https://openwrt.org/docs/guide-quick-start/sysupgrade.luci).

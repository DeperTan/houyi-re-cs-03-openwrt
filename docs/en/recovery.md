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

With a Telnet-only maintenance shell (stock has no SSH), use `nc` to pull the backup to the PC. Start a listener on the PC (Linux/WSL, `192.168.68.198` is the example PC address; on Windows, the repo's [`scripts/houyi-backup-receiver.ps1`](../../scripts/houyi-backup-receiver.ps1) replaces `nc -l`):

```sh
nc -l -p 9000 > emmc-head.img.gz
```

Then run this in the router's Telnet session (replace with the actual PC address):

```sh
dd if=/dev/mmcblk0 bs=512 count=566818 | gzip -c | nc 192.168.68.198 9000
```

Verify afterwards: `gunzip -t emmc-head.img.gz` passes, `gunzip -c emmc-head.img.gz | wc -c` prints `290210816`, and record the SHA-256 of the decompressed image.

If you are already on OpenWrt, also export your config via **System → Backup / Flash Firmware** and back up any personal data on eMMC.

## Recovering from a Bad Flash

1. **Check LAN access first.** Connect to a LAN port and try DHCP. If the link is up, try the previous LAN address. Matching r1 migrations retain `192.168.68.1`, clean defaults usually use `192.168.1.1`. For static tests, choose an unused address on the corresponding subnet with no gateway.
2. **Enter U-Boot**: Unplug other cables, connect your PC to **WAN** with static IP `192.168.1.2/24` (no gateway). Power off, hold **JOY**, power on, release after blinking stops, and open `http://192.168.1.1/` (`uboot2.0 version:25.02.06`).
3. **Reinstall or recover.** Reinstall the verified `re-cs-03-nss-factory.bin` or use the [tested Nwrt recovery image](../../firmware/README_en.md#2-older-recovery-image) when needed. Upload once and wait for the reboot. Return to LAN with DHCP, confirm management access, and check the running version and mounts.
4. **U-Boot unreachable**: Check power, Ethernet cable, WAN port, PC IP, and the JOY button. If both boot slots or GPT are corrupted, low-level recovery with **your own device's backup** is required (**never** flash another unit's `ART` partition).

> **Note:** `UPDATE IN PROGRESS` only means the upload succeeded. Flashing is only confirmed once the router boots, LAN management works, and the reported version matches.

## Stock firmware: locked out after wiping rootfs_data

After the stock `rootfs_data` (p22) is wiped (e.g. an overlay wipe following another tutorial, then a reboot), the stock system returns to its first-initialization state: the web UI demands setup again, login with the old password returns `result:[6]`, and the Telnet password is rejected as well. Sign in with the **factory setup password `admin`** and set a new password:

```sh
# 1) Setup-session login (password is always "admin", timeout must be 0)
curl -s http://192.168.68.1/jdcapi \
  -H 'Content-Type: application/json' \
  -d '{"jsonrpc":"2.0","id":1,"method":"call","params":["00000000000000000000000000000000","session","login",{"username":"root","password":"admin","timeout":0}]}'

# 2) Set the admin password again with the returned <setup-session>
curl -s http://192.168.68.1/jdcapi \
  -H 'Content-Type: application/json' \
  -d '{"jsonrpc":"2.0","id":2,"method":"call","params":["<setup-session>","jdcapi.static","set_initialization_complete",{"sys_passwd":"<new-password>"}]}'
```

Once step 2 returns `[0,{"status":0}]`, the new password works for both the web UI and Telnet.

## Upgrades

Back up your config and data first, and keep a fallback image ready.

* This repo currently builds `factory.bin` images (for U-Boot).
* For LuCI **System → Backup / Flash Firmware**, only use a `sysupgrade.bin` explicitly verified for RE-CS-03 and compatible with your current build. Stop if the compatibility check fails. See [OpenWrt LuCI sysupgrade](https://openwrt.org/docs/guide-quick-start/sysupgrade.luci).

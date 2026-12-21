# Installation Guide (JDCloud Houyi RE-CS-03)

[中文](../install.md)

Sections follow the actual order of operations on real hardware. Devices that already run a compatible U-Boot can skip Sections 2–4 and start at Section 5.

## 1. Prerequisites

1. **Check the model.** Verify the label reads **`RE-CS-03`** and the device uses the stock eMMC partition layout. The original record started from `JDCOS-4.5.3.r4532`. The NSS web installation was retested with compatible U-Boot already installed. Verify other models and layouts separately. In particular, devices repartitioned by the Enshan "big-partition U-Boot" tutorial (tid=8428102) — where rootfs becomes a 256 MiB `p15` — are **incompatible** with this image and will not boot it; this image supports the stock partition table only.
2. **Download the firmware.** Get the r2 offline ZIP or r1 BIN and verify its SHA-256 using the [image guide](../../firmware/README_en.md). The [older recovery image](../../firmware/README_en.md#2-older-recovery-image) is available if needed.
3. **Prepare one Ethernet cable and a stable power supply**, and unplug all other cables from the router. The full backup of the stock partitions happens in [Section 3](#3-back-up-the-stock-partitions).

## 2. Get a root Telnet shell from stock firmware

This section explains how to obtain a root Telnet shell on the device using only the stock admin web interface — **no disassembly, no TTL serial console** — so you can complete [Section 3](#3-back-up-the-stock-partitions) and [Section 4](#4-flash-u-boot-from-a-maintenance-shell). **Operate on your own device only.**

The stock management API's `set_port_forward` endpoint parses the `src-dport` port number and passes the remainder of the field to a shell, so setting it to `1234;` followed by a backtick-quoted command executes that command. Versions verified injectable: `4.3.1.r4318`, `4.5.3.r4532`, `4.5.3.r4546` (on the test unit both slot A `4.5.3.r4532` and slot B `4.5.2.r4522` worked). Newer builds may be patched — whether the injection succeeds is itself the version check.

### Step 1: Sign in to the management API

Connect your PC to a **LAN** port and get an address from the router's DHCP. The management address is `http://192.168.68.1`. Replace `<admin-password>` with your own. Wrap the JSON in **single quotes** so the shell does not interpret the backticks:

```sh
curl -s http://192.168.68.1/jdcapi \
  -H 'Content-Type: application/json' \
  -d '{"jsonrpc":"2.0","id":1,"method":"call","params":["00000000000000000000000000000000","session","login",{"username":"root","password":"<admin-password>","timeout":600}]}'
```

`result[1].ubus_rpc_session` in the response is the session ID, referenced below as `<session>`.

### Step 2: Inject commands to enable Telnet

Run the two injections in order (replace `<session>`). The first, `factory_hm info telnet 1`, flips the system Telnet switch — this setting **persists across reboots**. The second, `telnetd`, starts the daemon immediately. Both respond with `"result":[0,{"status":1}]`:

```sh
curl -s http://192.168.68.1/jdcapi \
  -H 'Content-Type: application/json' \
  -d '{"jsonrpc":"2.0","id":2,"method":"call","params":["<session>","jdcapi.static","set_port_forward",{"on-off":1,"name":"t1","proto":"TCP","src-dport":"1234;`factory_hm info telnet 1`","ipaddr":"192.168.1.100","dest-port":"80","edit":1}]}'

curl -s http://192.168.68.1/jdcapi \
  -H 'Content-Type: application/json' \
  -d '{"jsonrpc":"2.0","id":3,"method":"call","params":["<session>","jdcapi.static","set_port_forward",{"on-off":1,"name":"t2","proto":"TCP","src-dport":"1234;`telnetd`","ipaddr":"192.168.1.100","dest-port":"80","edit":1}]}'
```

### Step 3: Log in over Telnet

Once port 23 is open, log in as `root` with the stock admin password. Windows ships no Telnet client; use PuTTY (connection type Telnet), `telnet` inside WSL, or the repo's [`scripts/houyi-telnet.ps1`](../../scripts/houyi-telnet.ps1) (handles Telnet negotiation; see its header comment for usage).

> **Notes:**
> - The injected port-forward entries stay in the stock config and are wiped together with the stock system once OpenWrt is installed; no manual cleanup is needed.
> - If the injection fails (a non-`[0,...]` response, or port 23 never opens), the current firmware is patched. Do not keep retrying; use a TTL serial console instead.

## 3. Back up the stock partitions

Once you have the root shell, complete the backup before writing anything. The full procedure (partition checks, the `566,818`-sector head backup, checksum verification) is in the [backup guide](recovery.md#pre-install-backup). Key points:

* The first `566,818` 512-byte sectors of the eMMC cover the primary GPT, boot partitions, both `APPSBL` slots, `ART` calibration data, the stock kernel and rootfs, and `p22` — your last-resort recovery image.
* With Telnet only, stream the backup to the PC with `nc` (commands in the backup guide); on Windows, the repo's [`scripts/houyi-backup-receiver.ps1`](../../scripts/houyi-backup-receiver.ps1) replaces `nc -l` on the PC side.

## 4. Flash U-Boot from a maintenance shell

The original installation used the stock management API to sign in. A root Telnet shell on the device fetched the image from the PC and wrote it locally to `0:APPSBL` (p11) and `0:APPSBL_1` (p12). Both read-back MD5 hashes matched the staged image. The management API then requested a reboot. OpenWrt was installed later through the U-Boot recovery page.

The steps below start with an **existing root maintenance shell** (see Section 2) and use SSH and file transfer as examples. Complete the [off-device backup](recovery.md#pre-install-backup) and confirm `dd` and `sha256sum` are available in the shell. Stop at the read-only checks if any partition value differs.

### Step 1: Prepare the 640 KiB U-Boot image on your PC

Prepare the pinned [`uboot.mbn`](https://raw.githubusercontent.com/pmyy-wt/jdc_re-cs-03/37753b786ba019e52815557971160b54b97e8f0b/uboot.mbn) (**543,506 bytes**) in an empty working directory on your PC. Verify the file, zero-pad it to **655,360 bytes (640 KiB)**, and transfer it to `/tmp/uboot-640k.bin` over your authorized file transfer channel.

```sh
(
  set -eu
  printf '%s\n' '8097946c587389c4b1c80d9f1779f3c454136188ca598b2cf8052c799d3ac996  uboot.mbn' | sha256sum -c -
  dd if=/dev/zero of=uboot-640k.bin bs=512 count=1280
  dd if=uboot.mbn of=uboot-640k.bin bs=512 conv=notrunc
  printf '%s\n' '61d6aba6522356cf8a51b0ddbf5236eb482902626e3bfa157bec4cf1bcefa53b  uboot-640k.bin' | sha256sum -c -
)
```

If the maintenance shell supports SCP, replace `ROUTER` and run `scp ./uboot-640k.bin root@ROUTER:/tmp/uboot-640k.bin` from your PC. With Telnet only, serve the file over HTTP temporarily (e.g. `python3 -m http.server 8000` on the PC, or [`scripts/houyi-file-server.ps1`](../../scripts/houyi-file-server.ps1) on Windows) and fetch it on the router with `wget -O /tmp/uboot-640k.bin http://<PC-IP>:8000/uboot-640k.bin` (stock busybox includes `wget`), then verify with `sha256sum` on the router.

### Step 2: Verify the partition table

In your SSH session on the router, confirm `mmcblk0` uses 512-byte logical sectors and check `/sys/class/block/mmcblk0pN/{start,size,uevent}` against this table. Every value must match:

| Device | GPT Name | Start Sector | Sector Count |
| --- | --- | ---: | ---: |
| `/dev/mmcblk0p11` | `0:APPSBL` | 5154 | 1280 |
| `/dev/mmcblk0p12` | `0:APPSBL_1` | 6434 | 1280 |
| `/dev/mmcblk0p18` | `0:HLOS` | 34338 | 12288 |
| `/dev/mmcblk0p19` | `0:HLOS_1` | 46626 | 12288 |
| `/dev/mmcblk0p20` | `rootfs` | 58914 | 122880 |
| `/dev/mmcblk0p21` | `rootfs_1` | 181794 | 122880 |

### Step 3: Back up both stock U-Boot slots

Complete the [backup](recovery.md#pre-install-backup), then make separate copies of both stock `APPSBL` slots from the maintenance shell. Copy both files and their checksums off the router. `/tmp` is cleared on reboot.

```sh
(
  set -eu
  cd /tmp
  dd if=/dev/mmcblk0p11 of=houyi-appsbl-original.bin bs=512 count=1280
  dd if=/dev/mmcblk0p12 of=houyi-appsbl-1-original.bin bs=512 count=1280
  sha256sum houyi-appsbl-original.bin houyi-appsbl-1-original.bin > houyi-appsbl-original.sha256
)
```

In the new backup directory on your PC, run `sha256sum -c houyi-appsbl-original.sha256`. Both entries must pass before you write either slot.

### Step 4: Write and verify both slots

Run the following from the device's maintenance shell. It checks both slots and the staged image, then writes, syncs, and verifies each slot in order. On a write or read-back error, **keep the device powered and the maintenance session open** while you check the backup and affected partition.

```sh
(
  set -eu
  image=/tmp/uboot-640k.bin
  expected=61d6aba6522356cf8a51b0ddbf5236eb482902626e3bfa157bec4cf1bcefa53b
  check_slot() {
    test -b "/dev/$1"
    test "$(cat "/sys/class/block/$1/start")" -eq "$2"
    test "$(cat "/sys/class/block/$1/size")" -eq 1280
    grep -Fxq "PARTNAME=$3" "/sys/class/block/$1/uevent"
  }
  test "$(id -u)" -eq 0
  test "$(cat /sys/class/block/mmcblk0/queue/logical_block_size)" -eq 512
  check_slot mmcblk0p11 5154 0:APPSBL
  check_slot mmcblk0p12 6434 0:APPSBL_1
  test "$(wc -c < "$image")" -eq 655360
  printf '%s  %s\n' "$expected" "$image" | sha256sum -c -
  for partition in /dev/mmcblk0p11 /dev/mmcblk0p12; do
    dd if="$image" of="$partition" bs=512 count=1280
    sync
    printf '%s  %s\n' "$expected" "$partition" | sha256sum -c -
  done
)
```

Once both slots pass verification, follow [Section 5](#5-enter-u-boot-web-recovery) to verify JOY power-on and the U-Boot recovery page version, then install OpenWrt. This procedure writes only the two `APPSBL` slots.

## 5. Enter U-Boot Web Recovery

1. Connect your PC directly to the router's **WAN** port.
2. Set your PC's Ethernet IPv4 address manually to `192.168.1.2`, subnet mask `255.255.255.0`, and leave the gateway blank.
3. Unplug power, hold the **JOY** button, and plug power back in. Release the button once the boot LED stops blinking.
4. Open `http://192.168.1.1/` in your browser. Confirm you see the `Firmware update` page with footer `uboot2.0 version:25.02.06`.

## 6. Flash via U-Boot Web UI

1. Select your verified **`factory.bin`** file in the `Firmware update` form and submit once.
2. Once `UPDATE IN PROGRESS` appears, **do not power off or refresh the page**. Wait for the router to finish flashing and reboot automatically.

For r2, extract the ZIP first. Upload only the BIN. For r1, substitute `re-cs-03-nss-factory.bin` in the following command.

```sh
curl -F "firmware=@re-cs-03-nss-r2-apps-factory.bin;type=application/octet-stream" http://192.168.1.1/
```

> **Note:** The multipart body produced by PowerShell 7's `Invoke-WebRequest -Form` is rejected (connection reset) by the lwIP upload service inside U-Boot. On Windows, use the built-in `curl.exe` instead.

## 7. First Boot

1. After the reboot, move your Ethernet cable from WAN to a **LAN** port and switch your PC back to DHCP.
2. Open the wired gateway in a browser. Check LuCI and set an admin password. Fresh r2 uses `192.168.69.1`. Existing OpenWrt settings take priority. For r2, follow the [offline instructions](../../firmware/r2-06b821c3/INSTALL.txt) to install the Mihomo core from your PC.
3. Verify LAN access and eMMC detection, then perform one clean reboot. Proceed to [First-Time Setup](configure.md) and [Validation](validation.md).

> The first LuCI login may take 1–2 minutes: the first boot loads NSS firmware and initializes services. Wait a moment and refresh the page.

## 8. Troubleshooting

* **Can't reach U-Boot**: Check that the cable is in the **WAN** port, your PC IP is `192.168.1.2/24` with no gateway, and the JOY button isn't stuck. Stop if the page or version doesn't match.
* **No DHCP after flashing.** Check the physical link on LAN first. For fresh r2 try `192.168.69.2/24` to reach `192.168.69.1`. For r1 try `192.168.68.2/24` to reach `192.168.68.1`, then `192.168.1.2/24` to reach `192.168.1.1`. Leave the gateway blank and restore DHCP afterwards. A custom subnet may still be in use. Do not clear the overlay to test this.
* **Still unreachable**: Follow the [Recovery Guide](recovery.md) to flash a known-good image via U-Boot.
* **Upload connection reset instantly**: This is PowerShell 7's `Invoke-WebRequest -Form` multipart being rejected by the lwIP service inside U-Boot. Use `curl` instead (see Section 6).
* **JOY does nothing**: Enter recovery with the physical **JOY button**, not the reset pinhole; the pinhole is only a last-resort fallback. Also note the U-Boot recovery page only listens on the **WAN** port — after flashing, move the cable back to a LAN port.
* **Solid blue LED after flashing but LAN/Wi-Fi silent**: The system booted but networking is not up. Confirm the cable is in a LAN port and the PC is back on DHCP. If you flashed another community build, the cause may also be a switch CPU-port mapping that does not match this board (this project's image is adjusted and validated on real hardware). If it stays silent, follow the [recovery guide](recovery.md).
* **Switching to this image from another OpenWrt build**: configuration left in `rootfs_data` by the old build is kept and may conflict with the 6.18 NSS stack. If you can reach the system, run `firstboot -y && reboot` in SSH to restore defaults; if not, reflash per the [recovery guide](recovery.md). Also note the 6.12 old stack (qca-nss-dp / qca-ssdk / EDMA) and the 6.18 new stack (qca-nss-drv / ECM) are mutually incompatible — do not import old `.ko` files or backup configs.

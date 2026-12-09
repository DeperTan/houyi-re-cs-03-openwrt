# Installation Guide (JDCloud Houyi RE-CS-03)

[中文](../install.md)

## 1. Prerequisites

1. **Check the model.** Verify the label reads **`RE-CS-03`** and the device uses the stock eMMC partition layout. The original record started from `JDCOS-4.5.3.r4532`. The NSS web installation was retested with compatible U-Boot already installed. Verify other models and layouts separately.
2. **Download the firmware.** Get `re-cs-03-nss-factory.bin` and verify its SHA-256 using the [image guide](../../firmware/README_en.md). The [older recovery image](../../firmware/README_en.md#2-older-recovery-image) is available if needed.
3. **Back up everything**: Follow the [Backup Guide](recovery.md#pre-install-backup) to save your stock partitions and data to your PC. Use a direct Ethernet cable and stable power; unplug all other cables from the router.

## 2. Enter U-Boot Web Recovery

1. Connect your PC directly to the router's **WAN** port.
2. Set your PC's Ethernet IPv4 address manually to `192.168.1.2`, subnet mask `255.255.255.0`, and leave the gateway blank.
3. Unplug power, hold the **JOY** button, and plug power back in. Release the button once the boot LED stops blinking.
4. Open `http://192.168.1.1/` in your browser. Confirm you see the `Firmware update` page with footer `uboot2.0 version:25.02.06`.

> If the router runs stock firmware and you have a supported root maintenance shell, follow [Section 6](#6-flash-u-boot-from-a-maintenance-shell). If you only have the stock web interface, obtain an authorized maintenance entry point from your device maintainer first.

## 3. Flash via U-Boot Web UI

1. Select your verified **`factory.bin`** file in the `Firmware update` form and submit once.
2. Once `UPDATE IN PROGRESS` appears, **do not power off or refresh the page**. Wait for the router to finish flashing and reboot automatically.

## 4. First Boot

1. After the reboot, move your Ethernet cable from WAN to a **LAN** port and switch your PC back to DHCP.
2. Confirm your PC gets a `192.168.1.x` IP, open `http://192.168.1.1/` to access LuCI, verify the firmware version, and set a root password.
3. Verify LAN access and eMMC detection, then perform one clean reboot. Proceed to [First-Time Setup](configure.md) and [Validation](validation.md).

## 5. Troubleshooting

* **Can't reach U-Boot**: Check that the cable is in the **WAN** port, your PC IP is `192.168.1.2/24` with no gateway, and the JOY button isn't stuck. Stop if the page or version doesn't match.
* **No DHCP on LAN after flashing**: Set your PC to static `192.168.1.2/24` (no gateway) and test each LAN port. An existing `/overlay` partition might have kept your old LAN subnet.
* **Still unreachable**: Follow the [Recovery Guide](recovery.md) to flash a known-good image via U-Boot.

## 6. Flash U-Boot from a maintenance shell

The original installation used the stock management API to sign in. A root Telnet shell on the device fetched the image from the PC and wrote it locally to `0:APPSBL` (p11) and `0:APPSBL_1` (p12). Both read-back MD5 hashes matched the staged image. The management API then requested a reboot. OpenWrt was installed later through the U-Boot recovery page.

The steps below start with an **existing, supported root maintenance shell** and use SSH and file transfer as examples. Complete the [off-device backup](recovery.md#pre-install-backup) and confirm `dd` and `sha256sum` are available in the shell. Stop at the read-only checks if any partition value differs.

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

If the maintenance shell supports SCP, replace `ROUTER` and run `scp ./uboot-640k.bin root@ROUTER:/tmp/uboot-640k.bin` from your PC.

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

Once both slots pass verification, follow [Section 2](#2-enter-u-boot-web-recovery) to verify JOY power-on and the U-Boot recovery page version, then install OpenWrt. This procedure writes only the two `APPSBL` slots.

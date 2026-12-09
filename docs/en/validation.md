# Hardware Validation

## Test Results (2026-12-09)

Tested on a Houyi RE-CS-03 running U-Boot `25.02.06`, flashed via web recovery with `r0-06b821c3` (Linux `6.18.66`), preserving existing config and data partitions. Exact file and checksum are listed in [Firmware Selection](../../firmware/README_en.md).

| Test | Result |
| --- | --- |
| **Web flash & boot** | U-Boot accepted the 62,108,460-byte image and rebooted. SHA-256 of the kernel area and the SquashFS payload each matched the corresponding part of the uploaded image. |
| **LAN & LuCI** | The PC obtained a LAN lease and reached the LuCI login page after both web flash and cold power-cycle. |
| **Soft reboot** | Version preserved; 5 GHz wireless WAN reconnected at 160 MHz; both eMMC mounts recovered automatically. |
| **eMMC persistence** | After cold power-cycle, `p23` auto-mounted to `/overlay` and `p26` to `/srv/houyi-data`. Pre-power-off test file read back with matching SHA-256. |
| **5 GHz Wireless WAN + NSS** | Auto-negotiated **160 MHz** after cold boot. A TCP stream of 512 MiB in each direction between a wired LAN client and an upstream server via IPv4 NAT achieved **~806 Mbps down / 586 Mbps up**. Both directions showed `nss_v4.ported.accel_mode=2`, with QCN6122 TX/RX offload counters incrementing. |
| **Pending** | Full installation retest from stock firmware, first boot with an empty overlay, `sysupgrade`, standalone wired WAN forwarding, and downstream Wi-Fi client performance. |

## Basic Checklist

1. **LAN & LuCI**: Connect via LAN (DHCP), confirm gateway is the Houyi, and check the version in **Status → Overview**.
2. **WAN**: Test wired or wireless WAN, confirm IP and internet access, and check band/channel/width if using wireless WAN.
3. **eMMC & soft reboot**: Verify mounts with `mount` and `df -h`, create a test file on your data partition, soft-reboot from LuCI, and verify everything comes back intact.
4. **Cold boot**: Run `sync`, pull power, and plug it back in (no buttons pressed). Confirm DHCP, LuCI, uplink, eMMC mounts, and your test file all recover.

## Verifying 5 GHz Wireless WAN NSS Offload

Enable NSS and Wi-Fi offload per [First-Time Setup](configure.md). Connect your test PC to **LAN**, and run `iperf3 -s` on a server on the **upstream side of the 5 GHz link**.

From your PC, run (replace `SERVER` with the server's IPv4 address; first command tests upload, second tests download):

```sh
iperf3 -4 -c SERVER -n 512M
iperf3 -4 -c SERVER -n 512M -R
```

While traffic is running, SSH into the router and:

1. Run `ecm_dump.sh`, locate your test flow, and verify `nss_v4.ported.accel_mode=2`.
2. Compare `/sys/kernel/debug/qca-nss-drv/stats/wifili` before and after to confirm QCN6122 TX/RX counters increase with traffic.

[Home](../../README_en.md) · [Install](install.md) · [Configure](configure.md) · [Recovery](recovery.md)

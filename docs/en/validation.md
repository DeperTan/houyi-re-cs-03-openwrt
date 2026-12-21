# Hardware Validation

See [r2 on-device validation](../../firmware/r2-06b821c3/README.md).

## r1-06b821c3 validation (2026-12-21)

One RE-CS-03 with the original partition layout was tested in separate stages.

| Check | Observed result |
| --- | --- |
| Reproduction | With the same kernel, address and DSA mode, restoring the old eth1 bridge dropped the PC link on LAN1 three times and cleared IFF_UP on all three LAN interfaces. A separate wired WAN test produced a driver Link Down event with the old eth0 binding. |
| Migration on boot | The D2 test image used a RAM overlay, a synthetic stock fixture and a substitute check for its RAM environment in place of the p22 check. The fallback did not run. LAN1 returned at 1 Gbit/s. DHCP and the LuCI login page worked at 192.168.68.1. WAN and WAN6 both used wan. Linux reported zero writes to the read-only p22 through p26. |
| Release artifact | U-Boot 25.02.06 accepted the 62,387,180-byte r1 factory file. FIT on p18/p19 and SquashFS on p20/p21 matched the upload. Both bootloader partitions matched the original backup. |
| Regression | The hook from the r1 image passed 24 isolated cases with the on-device UCI tools and a separate test using sanitized network, fstab and nss fixtures reconstructed from a stock backup. |
| Cold boot | A new boot ID, 1 Gbit/s on LAN1, DHCP, LuCI and automatic p23 and p26 mounts were observed. Migration skipped the existing extroot setup. Eight configuration files matched their backups once stable. Data files were intact with additions to the system log. |
| Wireless forwarding | The 5 GHz uplink recovered at 160 MHz. A 30 MiB transfer in each direction produced active ECM NSS IPv4 TCP connections and increasing NSS counters. This setup already had offloading enabled. Fresh installation defaults remain unchanged. |

To run the isolated regression suite on r1, copy the three files from [tests](../../tests/) into a temporary directory under `/tmp` and run `sh run-on-r1.sh` there. Run only the wrapper. The suite builds a disposable chroot with simulated sysfs entries and no real block devices.

The production hook only targets matching stock bindings on an active internal p22 overlay with DSA available. It skips custom topologies and extroot candidates. The DHCP gateway remains 192.168.68.1 after migration. The backup lives at `/etc/houyi-r1/network.before`. An actual first flash from an untouched stock system, other batches, individual cable tests on LAN2 and LAN3, wired WAN Internet access and sysupgrade remain unverified.

## r0 test results (2026-12-09)

Tested on a Houyi RE-CS-03 running U-Boot `25.02.06`, flashed via web recovery with `r0-06b821c3` (Linux `6.18.66`), preserving existing config and data partitions. Exact file and checksum are listed in [Firmware Selection](../../firmware/r0-06b821c3/redistribution/README.md).

| Test | Result |
| --- | --- |
| **Web flash & boot** | U-Boot accepted the 62,108,460-byte image and rebooted. SHA-256 of the kernel area and the SquashFS payload each matched the corresponding part of the uploaded image. |
| **LAN & LuCI** | The PC obtained a LAN lease and reached the LuCI login page after both web flash and cold power-cycle. |
| **Soft reboot** | Version preserved; 5 GHz wireless WAN reconnected at 160 MHz; both eMMC mounts recovered automatically. |
| **eMMC persistence** | After cold power-cycle, `p23` auto-mounted to `/overlay` and `p26` to `/srv/houyi-data`. Pre-power-off test file read back with matching SHA-256. |
| **5 GHz wireless WAN and NSS** | The wireless uplink recovered at 160 MHz after cold boot. In both directions, the wired LAN to wireless WAN IPv4 NAT flows showed `nss_v4.ported.accel_mode=2` and the QCN6122 offload counters increased with traffic. |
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

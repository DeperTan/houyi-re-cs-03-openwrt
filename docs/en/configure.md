# First-Time Setup

## 1. LuCI Login & LAN Subnet

1. Connect the PC to LAN, enable DHCP and open the wired gateway in a browser. Fresh r2 installations use `192.168.69.1`. r1 typically uses `192.168.1.1` or `192.168.68.1` after stock migration. Existing OpenWrt settings take priority. Set a password under **System → Administration**.
2. Under **Network → Interfaces → LAN**, check DHCP. If the LAN subnet overlaps the upstream network, change it to a free subnet, renew the lease and reopen LuCI.

## 2. Configure Uplink (Wired or Wireless WAN)

Pick whichever uplink fits your setup—both provide an isolated downstream LAN:

| Uplink Type | LuCI Configuration |
| --- | --- |
| **Wired WAN** | Plug the upstream cable into the **WAN** port. Go to **Network → Interfaces → WAN**, choose your protocol (usually DHCP Client behind a home router), and save & apply. |
| **Wireless WAN** | Go to **Network → Wireless**, click **Scan → Join Network** on the target radio (e.g., 5 GHz), enter the password, name the interface `wwan`, set protocol to DHCP Client, assign it to the `wan` firewall zone, and save & apply. |

Verify the uplink gets an IP, route, and DNS under **Network → Interfaces**, and test internet access from a client. For downstream Wi-Fi, add an AP under **Network → Wireless** bridged to `lan` (note: sharing a radio with wireless WAN locks the AP to the upstream channel). See the [OpenWrt Wi-Fi client guide](https://openwrt.org/docs/guide-user/network/wifi/connect_client_wifi).

## 3. Check & Mount eMMC Storage

On r2, check **System → eMMC** before creating manual mounts. The application volume is p23. Eligible p26 storage mounts read-only by default. Keep existing custom mounts. [Details](../../firmware/r2-06b821c3/)

Check partitions under **System → Mount Points** or via SSH:

```sh
block info
mount
df -h
```

On the test device, `p23` is mounted at `/overlay` and `p26` at `/srv/houyi-data`. Identify your own partitions by name, UUID, and size.

* **Data partition**: Add an existing ext4 partition by UUID under **System → Mount Points** and verify with `mount`.
* **Extroot**: Back up your data first, then follow the [OpenWrt extroot guide](https://openwrt.org/docs/guide-user/additional-software/extroot_configuration).

## 4. Enable NSS & Wi-Fi Offload

NSS is **disabled by default** on first boot so you can verify basic connectivity first. Once LAN and WAN work, SSH into the router and run:

```sh
uci set nss.general.enabled='1'
uci set nss.general.wifi_offload='1'
uci commit nss
uci set 'firewall.@defaults[0].flow_offloading=0'
uci set 'firewall.@defaults[0].flow_offloading_hw=0'
uci commit firewall
```

Reboot via **System → Reboot**. After rebooting, verify your uplink and mounts, then follow the [validation guide](validation.md) to check ECM offload.

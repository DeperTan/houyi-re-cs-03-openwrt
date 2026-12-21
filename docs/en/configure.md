# First-Time Setup

## 1. LuCI Login & LAN Subnet

1. Connect your PC to a **LAN** port with DHCP enabled. Open the wired gateway address in LuCI, typically `192.168.68.1` after stock migration or `192.168.1.1` with clean defaults. Set a password under **System → Administration**.
2. Under **Network → Interfaces → LAN**, confirm DHCP is enabled. If your upstream router also uses `192.168.1.0/24`, change the Houyi's LAN subnet (e.g., to `192.168.50.1/24`), save & apply, renew your PC's lease, and log in at the new gateway IP.

## 2. Configure Uplink (Wired or Wireless WAN)

Pick whichever uplink fits your setup—both provide an isolated downstream LAN:

| Uplink Type | LuCI Configuration |
| --- | --- |
| **Wired WAN** | Plug the upstream cable into the **WAN** port. Go to **Network → Interfaces → WAN**, choose your protocol (usually DHCP Client behind a home router), and save & apply. |
| **Wireless WAN** | Go to **Network → Wireless**, click **Scan → Join Network** on the target radio (e.g., 5 GHz), enter the password, name the interface `wwan`, set protocol to DHCP Client, assign it to the `wan` firewall zone, and save & apply. |

Verify the uplink gets an IP, route, and DNS under **Network → Interfaces**, and test internet access from a client. For downstream Wi-Fi, add an AP under **Network → Wireless** bridged to `lan` (note: sharing a radio with wireless WAN locks the AP to the upstream channel). See the [OpenWrt Wi-Fi client guide](https://openwrt.org/docs/guide-user/network/wifi/connect_client_wifi).

## 3. Check & Mount eMMC Storage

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

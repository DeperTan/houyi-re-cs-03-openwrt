# 首次配置指南

## 1. 登录后台与修改 LAN 网段

1. 电脑连接 LAN 口并启用 DHCP，打开有线网关登录 LuCI。r2 新装为 `192.168.69.1`。r1 空白配置为 `192.168.1.1`，匹配原厂迁移时为 `192.168.68.1`。已有 OpenWrt 网络配置优先。在「系统 → 管理权」设置管理员密码。
2. 在「网络 → 接口 → LAN」检查 DHCP。如果与上级网段重叠，先将 LAN 改到空闲网段，应用后重新获取地址并登录。

## 2. 配置上网（有线 WAN / 无线 WAN）

按自己的使用场景二选一即可，两种方式都能给下游提供独立的 LAN 网段：

| 上联方式 | LuCI 配置方法 |
| --- | --- |
| **有线 WAN** | 上级网线插实体 **WAN 口**，进入「网络 → 接口 → WAN」，按网络环境选协议（接上级路由一般选 DHCP 客户端），保存并应用。 |
| **无线 WAN** | 进入「网络 → 无线」，在目标频段（如 5 GHz）点「扫描 → 加入网络」，输入密码。新接口命名为 `wwan`，协议选 DHCP 客户端，防火墙区域选 `wan`，保存并应用。 |

配置好后，在「网络 → 接口」确认已经拿到 IP、网关和 DNS，并在电脑上随便打开一个网页测试联网。如果需要下游 Wi-Fi，在「网络 → 无线」新建接入点（AP）、绑定到 `lan` 并设置密码即可（注意：与无线 WAN 共用同一射频时，信道会跟随上级 Wi-Fi）。更多细节可参考 [OpenWrt 官方无线客户端文档](https://openwrt.org/docs/guide-user/network/wifi/connect_client_wifi)。

## 3. 检查与挂载 eMMC

r2 请先查看「System → eMMC」。p23 用于应用，符合条件的 p26 数据盘默认只读挂载。已有手动挂载优先，避免重复配置。[详细说明](../firmware/r2-06b821c3/)

在 LuCI「系统 → 挂载点」可以查看 eMMC 分区状态，也可以 SSH 登录后用以下命令核对 UUID、文件系统和剩余空间：

```sh
block info
mount
df -h
```

实测环境中，`p23` 挂载为 `/overlay`，`p26` 挂载为 `/srv/houyi-data`。首次配置请以你本机的实际分区名、UUID 和容量为准。

* **挂载数据盘**：在「系统 → 挂载点」按 UUID 添加已有 ext4 分区并指定挂载路径，启用后用 `mount` 确认。
* **迁移可写层 (extroot)**：务必先备份数据，再按 [OpenWrt 官方 extroot 教程](https://openwrt.org/docs/guide-user/additional-software/extroot_configuration)操作。

## 4. 开启 NSS 硬件加速与无线卸载

NSS 固件首次启动时**默认关闭 NSS**，方便先排查基础网络问题。确认 LAN 管理和外网都正常后，SSH 登录路由器执行以下命令开启 NSS，同时关闭软件/硬件流卸载（避免与 NSS 冲突）：

```sh
uci set nss.general.enabled='1'
uci set nss.general.wifi_offload='1'
uci commit nss
uci set 'firewall.@defaults[0].flow_offloading=0'
uci set 'firewall.@defaults[0].flow_offloading_hw=0'
uci commit firewall
```

在「系统 → 重启」执行一次正常重启。重启后确认网络和挂载点正常，再按[验收指南](validation.md)检查流量是否进入 ECM 加速。

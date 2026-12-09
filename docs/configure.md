# 首次配置

## 登录 LuCI 和设置 LAN

1. 电脑接后羿的 **LAN 口**，将有线接口设为自动获取地址。在浏览器打开电脑所获租约里的网关。新装默认地址为 `http://192.168.1.1/`。登录后在「系统 → 管理权」设置管理员密码。
2. 在「网络 → 接口 → LAN」确认 DHCP 服务器已启用。如果上级网络与 LAN 使用同一网段，先给 LAN 选另一个网段。例如，上级为 `192.168.1.0/24` 时，可把后羿 LAN 设为 `192.168.50.1/24`。保存后让电脑重新获取地址，用新的网关地址登录。

## 接入上级网络

先选自己使用的一种上联，下面两种都可以为下游设备提供独立的 LAN 网段。

| 上联方式 | 在 LuCI 中配置 |
| --- | --- |
| 有线 WAN | 将上级网线接实体 **WAN 口**。在「网络 → 接口 → WAN」按上级要求选择协议。连接家用路由器通常选 DHCP 客户端。保存并应用，查看接口获得的地址。 |
| 无线 WAN | 在「网络 → 无线」选择目标无线电，点击「扫描 → 加入网络」，输入该网络的密码。新接口可命名为 `wwan`，协议选 DHCP 客户端，防火墙区域选 `wan`。保存并应用，查看无线关联状态和 `wwan` 地址。 |

在「网络 → 接口」确认上联已取得合适的地址、路由和 DNS。从连接后羿的客户端打开一个外部网站，验证 DNS 和上网都正常。需要下游 Wi-Fi 时，在「网络 → 无线」添加接入点，绑定 `lan` 并设置无线密码。无线接入点与上联共用同一无线电时，二者共用信道。[OpenWrt 无线客户端设置](https://openwrt.org/docs/guide-user/network/wifi/connect_client_wifi)

## 检查 eMMC

在「系统 → 挂载点」查看 eMMC 分区和挂载信息。在路由器终端运行下列命令可核对分区的 UUID、文件系统、挂载点和剩余空间。

```sh
block info
mount
df -h
```

实测设备配置了 p23 作 `/overlay`，p26 作 `/srv/houyi-data`。首次安装时按本机的分区名、UUID 和大小辨认。需要将现有 ext4 数据分区挂载到固定目录时，在「系统 → 挂载点」按 UUID 添加数据分区和目标路径，启用后复查 `mount`。若要迁移系统可写层，先备份现有数据，再依照 OpenWrt 的 extroot 流程复制当前可写层并重启。[OpenWrt extroot 设置](https://openwrt.org/docs/guide-user/additional-software/extroot_configuration)

## 启用 NSS 和无线卸载

NSS 镜像首次启动时默认关闭 NSS。先确认 LAN 能管理、上联能上网，再从 LAN 登录路由器终端，执行以下命令。

```sh
uci set nss.general.enabled='1'
uci set nss.general.wifi_offload='1'
uci commit nss
uci set 'firewall.@defaults[0].flow_offloading=0'
uci set 'firewall.@defaults[0].flow_offloading_hw=0'
uci commit firewall
```

在「系统 → 重启」执行普通重启。重新登录 LuCI，检查上联和挂载点，并按[实机验收](validation.md)验证实际连接是否进入 ECM 加速。如使用无 NSS 基线镜像，可直接进行网络与存储验收。

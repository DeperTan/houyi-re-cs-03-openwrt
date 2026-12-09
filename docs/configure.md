# 首次配置应用版

先将电脑直连 LAN，登录 `http://192.168.1.1/`，在「系统 → 管理权」设置管理员密码。若侧栏只显示少数菜单，点击退出按钮旁的分类切换，选择全部菜单。小窗口中用左上角按钮展开侧栏。

## 1. 上联网与下游 LAN

1. 在「网络 → 接口」给 LAN 选一个与上级网不同的地址段。例如上级是 `192.168.1.0/24`，可将下游 LAN 改为 `192.168.40.1/24`。保持 LAN DHCP 启用。保存后，让电脑重新获取地址，并用新 LAN 地址登录。
2. 在「网络 → 无线」找到 5 GHz 无线电，点击「扫描」，在目标网络旁点击「加入网络」。填入自己的无线密码。新建逻辑接口 `wwan`，协议用 DHCP 客户端，放入 `wan` 防火墙区域。保留 LAN 客户端的数据由该区做源 NAT。
3. 在「网络 → 接口」确认 `wwan` 获得地址、默认路由和 DNS。先只接这一条上联，确认下游电脑能访问互联网。需要让下游设备也连 Wi-Fi 时，在「无线」添加 AP，绑定 `lan`，开启 WPA2/WPA3 并设置自己的密码。与 STA 共用一个无线电时，两者使用同信道。
4. 需要第二条上联时，把网线接实体 WAN 口，为 `wan` 配置适用协议。先分别验证单线。`MWAN3` 在「网络 → 负载均衡」，两条线上分别配成员和健康检查，再按源地址或连接设置策略。先完成[双 WAN 验收](validation.md)，再与 OpenClash TUN 联用。

无线 WAN 采用路由模式，下游设备由后羿分配地址。5 GHz 实际信道和带宽由上联 AP 协商得到。配置后在路由器终端用 `iw dev` 查看。[OpenWrt 无线客户端设置](https://openwrt.org/docs/guide-user/network/wifi/connect_client_wifi) · [MWAN3 参数](https://openwrt.org/docs/guide-user/network/wan/multiwan/mwan3)

## 2. 启用 NSS 无线卸载

从 LAN 确认管理和上网都稳定后，在路由器的授权 SSH 终端执行以下命令。首次启动保持 NSS 停用，便于先验证基础网络。保存后通过 LuCI 普通重启，再按[无线卸载验收](validation.md)复测。

```sh
uci set nss.general.enabled='1'
uci set nss.general.wifi_offload='1'
uci commit nss
uci set firewall.@defaults[0].flow_offloading='0'
uci set firewall.@defaults[0].flow_offloading_hw='0'
uci commit firewall
```

依次验证直连 IPv4 NAT 流的双向 ECM 记录和 `wifili` 计数。代理、Tailscale 和双 WAN 流量的路径另行验收。

## 3. 启用 OpenClash 与 Tailscale

1. 进「服务 → OpenClash」，导入自己的配置或订阅，选中已下载的配置，再启动服务。检查日志确认 Mihomo 已加载该配置，用一个客户端分别测试直连、代理和 DNS。
2. 进「VPN → Tailscale」，确认服务状态。首次接入可在授权 SSH 终端运行 `tailscale up`，用输出的登录提示把它加入自己的 tailnet。先验证基本节点访问，再按需启用子网路由或出口节点。[OpenClash 文档](https://github.com/vernesong/OpenClash/wiki) · [Tailscale 安装说明](https://tailscale.com/kb/1017/install)

## 4. 启用 eMMC 可写层和数据共享

先在授权终端运行 `block info`、`mount` 和 `df -h`。实机使用原布局的 `plugin`（p23）作 extroot、`storage`（p26）作数据盘。用分区名、大小和 UUID 三项确认，尤其确认当前 `/overlay` 和准备选作新 `/overlay` 的分区。优先沿用现有健康的 ext4 分区；其中有原厂数据或旧系统 overlay 时，先备份到设备之外。首次配置无需改 GPT。

1. **扩展可写层。** 在「系统 → 挂载点」新增计划用作 extroot 的 ext4 分区，按 UUID 指向 `/overlay`，同一挂载点只保留一个启用条目。保存配置，暂不立即挂载或重启。在授权终端按以下步骤把当前可写层复制过去。仅需要共享盘时可以跳过 extroot。 [OpenWrt extroot 设置](https://openwrt.org/docs/guide-user/additional-software/extroot_configuration)

   把下面的设备路径换成已核对目标。先确认它没有被挂载且不是当前 `/overlay`，再临时挂载。若有旧 `upper` 或 `work`，先卸载并转存旧数据，确认有足够空间后再处理，保留原有网络会话。

   ```sh
   target=/dev/mmcblk0p23
   mkdir -p /mnt/houyi-new-overlay
   mount "$target" /mnt/houyi-new-overlay
   ls -la /mnt/houyi-new-overlay
   ```

   确认临时挂载成功、目标没有旧系统可写层，再复制。若有任何复制错误，先修复并检查文件，随后再重启启用新挂载。

   ```sh
   tar -C /overlay -cf - . | tar -C /mnt/houyi-new-overlay -xf -
   sync
   umount /mnt/houyi-new-overlay
   ```

   重启后用 `mount` 确认新的 `/overlay` 挂载成功。未启用时，先核对 UUID 和日志，再处理数据盘。

2. **挂载共享盘。** 在「系统 → 挂载点」按数据盘 UUID 添加挂载点 `/srv/houyi-data`，选实际文件系统并勾选开机挂载。保存应用后用 `mount` 检查，确认路径位于数据分区上，再创建共享目录。
3. **开 Samba。** 在「服务 → 网络共享」新增该目录。指定自己的 Samba 用户与权限，保持接口限于 LAN。用下游电脑访问 `\\路由器LAN地址\共享名`，按预期测试读写。先确认共享盘已挂载，避免将数据写入系统可写层。
4. **重启检查。** 用 `df -h /overlay /srv/houyi-data` 确认两者各自位于预期分区。当前 `/overlay` 和预定的数据盘仍挂载时，请勿作格式化操作。 [Samba 配置参考](https://openwrt.org/docs/guide-user/services/nas/samba)

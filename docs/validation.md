# RE-CS-03 实机验收

以下记录来自一台京东云后羿 RE-CS-03。2026 年 12 月 9 日实测的软件版为 `r0-06b821c3`，内核 `6.18.66`。对照当时的镜像可以使用 SHA-256 `7ed7ab244f778242c0d596c624cbd36cf11bc5d42fe2d5e5e6af5c0b79a35036`。其他构建即使显示相同的版本号，也应按各自发布的 SHA-256 区分并重新验收。

## 已测到哪一步

| 项目 | 实机结果 | 仍待验证 |
| --- | --- | --- |
| 启动 | 软件版成功启动，随后从系统发起的普通重启已通过 | 断电后自动冷启动 |
| LuCI 和 Kucat | 普通重启后，登录可访问概览、Kucat 设置、OpenClash、Tailscale 和 Samba 页面，均返回 HTTP 200。此前已在浏览器确认 Kucat 渲染及服务、VPN 菜单入口 | 新版「首次访问默认全部菜单」在干净浏览器会话的实际显示 |
| OpenClash 和 Tailscale | Mihomo `1.19.34` 与官方 ARM64 二进制哈希一致，OpenClash 等待配置。Tailscale 服务已运行，等待登录 | 导入实际配置后通过代理访问、登录后与另一台 Tailscale 设备通信 |
| eMMC 与 Samba | 普通重启后，p23 自动挂载为 `/overlay`，p26 自动挂载为 `/srv/houyi-data`。Samba 端口可达，共享目录可读 | 按实际共享权限进行客户端写入，并在冷启动后读回 |
| 5 GHz 无线 WAN 与 NSS | 有线 LAN 客户端经 5 GHz 无线上联做 IPv4 NAT，160 MHz 下 TCP 单流各传 512 MiB，约 **931 Mbps 下行、815 Mbps 上行**。两个方向对应连接均进入 ECM 加速，QCN6122 收发计数随流量增长 | 下游无线客户端、有线 WAN、代理和双 WAN 各自的性能 |
| 双 WAN | 构建配方已选入 MWAN3 和 LuCI 管理页，默认停用 | 两线上线、分流、断线切换、线路恢复，以及与 OpenClash 同开 |

## 在自己的设备上复测

1. **登录并展开完整菜单。** 从 LAN 接入，用浏览器新建隐私窗口，打开路由器管理页并登录。打开「状态 → 概览」，确认页面有内容且 Kucat 样式已加载。若只显示少量项目，点退出按钮旁的菜单切换，选「全部菜单」。窄屏先点左上角展开侧栏。依次从侧栏打开 Kucat 设置、「服务 → OpenClash」、「VPN → Tailscale」、Samba 网络共享和 MWAN3（多 WAN 负载均衡）页面。可见入口、能打开且正文正常显示才算通过；记录实际缺少的菜单名。

2. **确认 eMMC 和共享。** 在路由器 SSH 中运行 `df -h /overlay /srv/houyi-data`，核对两行的设备、容量和挂载点。与这里相同的分区方案应分别落在 eMMC 的 p23 与 p26。自定义了挂载点的设备请使用自己的目录。在局域网电脑上打开 Samba 共享，读取一份文件。若配置为可写，再新建一个测试文件，稍后用于冷启动读回。

3. **分别验证两项应用。** 在路由器运行 `/etc/openclash/core/clash_meta -v` 确认核心可执行。导入自己的 OpenClash 配置后，从**下游客户端**访问一条明确走代理的规则，在 OpenClash 连接页核对目标和策略；再访问一个走直连的目标作对照。在「VPN → Tailscale」完成自己的登录，执行 `tailscale status`，再执行 `tailscale ping 对端名称`（将对端名称替换为同一网络中在线的设备）。没有订阅或暂未登录时，请把对应连通性记为「待测」。

4. **验证无线 WAN 和 NSS。** 用网线把测试电脑接入后羿 LAN，确保测试流量经后羿的 **5 GHz 无线 WAN** 到达上级网络中的测速服务。选择 IPv4 直连路径，检查电脑到测速目标的实际路由或绑定测试连接到 LAN 地址。按配置指南启用 NSS 和无线卸载，关闭与 ECM 争用连接的软件流量卸载。先查看无线状态里的实际协商带宽。上级设备运行 `iperf3 -s`，电脑运行以下两次测试，将 `SERVER` 替换为上级测速设备的 IPv4 地址。

   ```text
   iperf3 -4 -c SERVER -n 512M
   iperf3 -4 -c SERVER -n 512M -R
   ```

   第一条测上行，第二条测下行。流量运行时在路由器执行 `ecm_dump.sh`，按测试对端和端口找到对应连接，查看该连接的 `nss_v4.ported.accel_mode=2`。在测试前后分别读取 `/sys/kernel/debug/qca-nss-drv/stats/wifili`，比较 QCN6122 对应的收发计数。记录两项证据和上下行速率。单看协商速率、测速数字或模块已加载，均不足以判定这条连接得到硬件加速。

5. **验证无线 WAN 和有线 WAN 分流。** 先让两条上联各自独立联网，再启用 MWAN3。按计划让两台客户端使用不同上联，分别新建连接，在出口或上游设备核对它们走了指定线路。如果两条上联共用同一公网出口，可看接口计数或上游的连接记录。测试按连接均衡时，用多个独立连接观察两条线路。依次断开每条上联，验证新连接能按设定策略经剩余线路建立，再接回并确认两条恢复在线。

   如果同时使用 OpenClash TUN，分别在启动、重载 MWAN3 和线路恢复后检查 `ip -4 rule show`，并重复一次代理与直连测试。这版 MWAN3 重载会清理优先级 1000–3999 的规则，其中包括 OpenClash TUN 使用的 1887 和 1888。记录两个服务的启动顺序、规则以及实际断流情况，便于复现。[MWAN3 脚本](https://github.com/openwrt/packages/blob/f291e513814c4fa7109b222a432a815aaed6d886/net/mwan3/files/etc/init.d/mwan3) · [OpenClash TUN 路由规则](https://github.com/vernesong/OpenClash/blob/v0.48.002/luci-app-openclash/root/etc/init.d/openclash#L744-L762)

6. **验证冷启动。** 保存配置，结束测速和共享文件写入，在路由器执行 `sync`。正常断电后重新接电，不按任何按钮。确认电脑重新获得 LAN 地址、LuCI 可登录、5 GHz STA 自动关联，然后复查 eMMC 挂载和之前的共享文件。若已启用 NSS、代理、Tailscale 或双 WAN，分别复测一条实际连接。记录哪些功能自动恢复，哪些需要手动重启服务。

可返回[项目首页](../README.md)，或查阅[安装指南](install.md)、[配置指南](configure.md)和[恢复指南](recovery.md)。

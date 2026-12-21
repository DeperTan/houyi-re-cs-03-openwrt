# 京东云后羿 RE-CS-03 · r2 应用版

[下载离线包](https://github.com/DeperTan/houyi-re-cs-03-openwrt/releases/download/r2-06b821c3/re-cs-03-nss-r2-offline.zip) · [ZIP 校验值](re-cs-03-nss-r2-offline.zip.sha256) · [安装步骤 / English](INSTALL.txt) · [全部软件包](r2.manifest)

## 1. 安装

仅适用于原厂 eMMC 布局，已在 U-Boot 25.02.06 验证。请先备份。使用其他分区布局、特别是已经刷过大分区的设备，请勿直接刷入。

1. 校验并完整解压 ZIP。在 U-Boot 的 Firmware update 页面只上传 `re-cs-03-nss-r2-apps-factory.bin`。不要上传 ZIP 或 GZ。写入时保持供电。
2. 重启后将网线从 WAN 换到 LAN1，电脑恢复 DHCP。通过有线网关打开 LuCI 并设置管理员密码。全新配置或满足原厂迁移条件时默认为 [192.168.69.1/24](http://192.168.69.1/)。已有 OpenWrt 地址和语言选择会保留。
3. 在**电脑**的解压目录按 [INSTALL.txt](INSTALL.txt) 完成离线安装。Windows 用 `.\install-r2.ps1 -AppsOnly -Ethernet "以太网"`，网卡名按实际修改。Linux / macOS 用 `sh ./install-r2.sh 192.168.69.1`，地址换成实际网关。已有非空 Mihomo 核心会保留。失败时只需重试这一步。

也可从一开始用 Windows 的 `.\install-r2.ps1` 引导上传和安装。需要手动设置有线地址、换线并恢复 DHCP。网页与引导方式二选一。

**只刷 BIN 的区别**　PassWall2、Xray、SmartDNS、OpenClash 插件和 Tailscale 都已预装。原厂布局的 rootfs 每槽只有 60 MiB，U-Boot 网页写入范围不含 p23。首次使用 OpenClash 且没有现成核心时，还需上面的离线步骤把 ZIP 里的 Mihomo v1.19.34 写入 p23。无需路由器联网或下载其他包。

## 2. 默认设置和存储

- KuCat 默认使用英文和完整菜单，保留简体中文语言包。附带软件包管理、文件管理、权限管理、DDNS、Watchcat、Wi-Fi 定时、流量统计、UPnP 和 adblock-fast。
- PassWall2 26.12.1 配 Xray 26.11.9。SmartDNS 48.5 预设端口 6053，不自动接管 dnsmasq。新装默认关闭 PassWall2、SmartDNS、UPnP 和 adblock-fast，按需启用。请避免多个服务同时接管流量或 DNS。nlbwmon 默认启动。
- **p23 应用分区**（plugin，1 GiB）已用作 `/overlay` 时沿用现状。独立、空闲且检查通过的 ext4 分区会在开机时只读挂载至 `/mnt/houyi-apps/p23`。安装时短暂切换为读写，校验后将核心只读绑定到 OpenClash。此模式下请勿用插件在线覆盖核心。
- **p26 数据盘**（storage，约 55.2 GiB）满足条件时自动只读挂载到 `/srv/houyi-data`。在 **System → eMMC** 选择读写、只读或关闭，保存应用后重启。已有手动挂载优先。开启读写前请备份。
- 分区布局不符、文件系统异常或被其他配置占用时会跳过对应操作。不会重分区、格式化或自动扩展可写层。
- Linux 6.18.66 和 NSS/ECM 沿用 r1。全新安装按[首次配置](../../docs/configure.md)检查网络后开启加速。软件源为滚动快照，请避免整库升级或安装内核版本不匹配的模块。

## 3. 实机验收

| 项目 | 结果与范围 |
| --- | --- |
| 写入与冷启动 | 两次独立打包得到相同 SHA-256。通过 U-Boot 写入后，双槽内核和根文件系统读回匹配。断电再上电，LAN1 千兆、DHCP、2.4 GHz AP 和 5 GHz 无线上联均恢复。 |
| 存储 | 实机保留 p23 可写层和 p26 手动挂载。核对 628 个数据文件，只有运行日志正常追加。独立 p23 的首次挂载、安装、损坏文件拒绝及重挂载用同一设备上的隔离 ext4 测试卷验证。未清空整机做原厂首刷。 |
| LuCI 和应用 | 两次启动后各检查 14 个已登录页面，软件包管理器列出 329 个包。四个官方索引刷新成功。OpenClash 使用保留的核心运行，Tailscale 已运行。SmartDNS 通过本地解析测试，Xray 通过本地转发与两份规则数据加载测试，IPv4/IPv6 透明套接字规则检查通过。未使用外部代理订阅。 |
| 无线 NSS/ECM | 保留已开启的无线卸载配置。冷启动后经 LAN1 和 5 GHz 无线上联双向各传输 32 MiB，收发文件校验一致，两条连接均进入 ECM 加速状态，QCN6122 收发计数均增长。 |

另用解包后的成品和测试夹具覆盖 10 组 LAN、24 组迁移、38 组存储、23 组应用安装场景及语言和菜单选择。英文界面和默认网段使用新配置测试，升级验收保留原有配置。未逐口测试其他 LAN 或有线外网，未验证所有插件的公网业务。

## 4. 离线复现

在 Debian 12 安装 Python 3、squashfs-tools 4.5.1、fakeroot、qemu-user-static 和 xz-utils，测试另需 proot 与 Node.js。取 [r1 正式镜像](https://github.com/DeperTan/houyi-re-cs-03-openwrt/releases/tag/r1-06b821c3) 和 [r2 的缓存](https://github.com/DeperTan/houyi-re-cs-03-openwrt/releases/download/r2-06b821c3/r2-apk-cache.tar.xz)，放在本仓库根目录。缓存含 45 个 APK、5 份索引和构建时使用的公开验签文件。请使用同版缓存。

```sh
sha256sum -c firmware/r2-06b821c3/r2-apk-cache.tar.xz.sha256
mkdir -p out/r2-cache
tar -xJf r2-apk-cache.tar.xz -C out/r2-cache
(cd out/r2-cache && sha256sum -c ../../config/r2-apk.sha256)
bash scripts/repack-r2.sh re-cs-03-nss-factory.bin out/r2-cache re-cs-03-nss-r2-apps-factory.bin
sha256sum -c firmware/r2-06b821c3/re-cs-03-nss-r2-apps-factory.bin.sha256
bash tests/offline-r2.sh re-cs-03-nss-r2-apps-factory.bin
sh tests/houyi-apps.sh
node tests/storage-ui.cjs
```

要复现 ZIP，将离线包中的 `mihomo-linux-arm64-v1.19.34.gz` 放在生成的 BIN 旁边，执行 `python3 scripts/bundle-r2.py .` 后校验 [ZIP 哈希](re-cs-03-nss-r2-offline.zip.sha256)。

[内核模块与源码](../../config/r2-modules/) · [应用来源、许可与待核项](redistribution/) · [基础固件材料](../r0-06b821c3/redistribution/)

感谢 OpenWrt、LuCI、pmyy-wt、kuncy7 和各应用及驱动维护者。上游软件与数据保留原有许可和署名。GeoView、GeoSite、无线板级数据的许可范围及部分预编译组件的源码对应关系仍有未核实项，详见上述材料。

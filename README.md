# 京东云后羿 RE-CS-03 OpenWrt NSS

[中文](README.md) | [English](README_en.md)

京东云后羿 AX3000（**RE-CS-03**）的 OpenWrt NSS 固件与构建脚本，适用于原厂 eMMC 分区布局。固件包含 LuCI 和板级适配，可配置有线或无线 WAN、独立 LAN 和 eMMC 存储。

支持 **免拆刷机**。原厂系统可以从管理后台免拆开启 Telnet root 终端写入 U-Boot；已有兼容 U-Boot 的设备用网线连接电脑，从 U-Boot 网页恢复模式刷入固件。

## 1. 下载固件

仅适用于 **RE-CS-03 原厂 eMMC 分区表**。改过社区「大分区 U-Boot」布局的设备请勿刷入。下载后先[校验文件](firmware/README.md)。

| 版本 | 下载 | 选哪个 |
| --- | --- | --- |
| [r2 应用版](https://github.com/DeperTan/houyi-re-cs-03-openwrt/releases/tag/r2-06b821c3) | [下载离线 ZIP](https://github.com/DeperTan/houyi-re-cs-03-openwrt/releases/download/r2-06b821c3/re-cs-03-nss-r2-offline.zip) | 预装 PassWall2、SmartDNS、软件包管理等，默认完整菜单，支持 eMMC 自动挂载 |
| [r1 精简版](https://github.com/DeperTan/houyi-re-cs-03-openwrt/releases/tag/r1-06b821c3) | `re-cs-03-nss-factory.bin` | 适合自己选装应用 |
| [r0 历史版](https://github.com/DeperTan/houyi-re-cs-03-openwrt/releases/tag/r0-06b821c3) | `re-cs-03-nss-factory.bin` | 与 r1 同名，按 Release 标签和校验值区分 |

**r2** 解压后只把 `.bin` 上传到 U-Boot。重启后在电脑上按[包内说明](firmware/r2-06b821c3/INSTALL.txt)通过网线补齐 Mihomo 核心，全程无需联网，已有核心会保留。

刷完接 LAN 口，电脑恢复 DHCP，按有线网关地址打开 LuCI。r1 新装通常为 `192.168.1.1`，沿用原厂配置时为 `192.168.68.1`。r2 新装或匹配原厂配置时为 `192.168.69.1`，已有 OpenWrt 配置保留原地址。

## 2. 免拆刷机

全程**不需要拆机，也不需要 TTL 串口**。整条路线五步，每步的完整命令、校验值和注意事项在对应文档里：

**第 1 步 · 从原厂后台拿到 root Telnet 终端**
原厂管理 API 的 `set_port_forward` 接口在解析 `src-dport` 端口号后会把剩余内容交给 shell 处理，把字段写成 `1234;` 加反引号命令即可执行任意命令：先 `session/login` 拿会话，再注入 `factory_hm info telnet 1`（打开并持久化 Telnet 开关）和 `telnetd`（立即启动），然后以账号 `root`、后台密码登录 23 端口。实测可注入的版本：`4.3.1.r4318`、`4.5.3.r4532`、`4.5.3.r4546`，更新的版本可能已封堵。Windows 可用仓库自带的 [scripts/houyi-telnet.ps1](scripts/houyi-telnet.ps1)。→ [安装指南 §2](docs/install.md#2-从原厂后台开启免拆机-telnet-终端)

**第 2 步 · 备份 eMMC 前部约 277 MiB（救砖底线）**
前 `566,818` 个 512 字节扇区覆盖主 GPT、`APPSBL` 双槽、ART 无线校准、原厂内核与双 rootfs 及 p22，用 `dd | gzip | nc` 传回电脑并核对字节数与 SHA-256。**ART 每台机唯一，绝不能混用别人的备份。** Windows 接收端：[scripts/houyi-backup-receiver.ps1](scripts/houyi-backup-receiver.ps1)。→ [备份指南](docs/recovery.md#刷机前备份)

**第 3 步 · 写入第三方 U-Boot（双槽，逐槽回读校验）**
pmyy 的 `uboot.mbn`（543,506 字节）校验后补零到 640 KiB，写 `p11` / `p12` 两个 `APPSBL` 槽，每写一槽 `sync` 后读回比对 SHA-256，两个槽都通过再重启。GPT、BOOTCONFIG、ART 分区不要动。Telnet 传输可用 [scripts/houyi-file-server.ps1](scripts/houyi-file-server.ps1)。→ [安装指南 §4](docs/install.md#4-通过维护终端写入-u-boot)

**第 4 步 · 从 U-Boot 网页刷入 factory 固件**
电脑接 **WAN 口**（恢复页只监听 WAN），静态 `192.168.1.2/24`、网关留空；按住机身 **JOY 实体按键**上电（复位小孔不是这颗键），浏览器打开 `http://192.168.1.1/`，页脚应为 `uboot2.0 version:25.02.06`。上传用 `curl -F`——**PowerShell 7 的 `Invoke-WebRequest -Form` 会被内置 lwIP 服务立即重置**。看到 `UPDATE IN PROGRESS` 后保持供电，等自动重启后把网线换回 LAN 口进 LuCI。→ [安装指南 §5–7](docs/install.md#5-进入-u-boot-web-恢复页)

**第 5 步 · 开启 NSS 并验收**
NSS 固件首次启动默认关闭加速：确认 LAN 和外网正常后开启 NSS 与无线卸载、关闭 flow offloading，用 `iperf3` 配合 `ecm_dump.sh` 确认流量真的走了 NSS。实机 5 GHz 无线上联实测下行 806.1 / 上行 586.1 Mbps。→ [首次配置](docs/configure.md) · [验收指南](docs/validation.md)

> 已有兼容 U-Boot 的设备跳过第 1–3 步，直接从第 4 步开始。中途任何校验对不上就停下，按[恢复指南](docs/recovery.md)处理。

**与其他路线的对比**——注入入口本身是社区已知方法（来源见[上游与致谢](docs/sources.md#社区方法与致谢)），本项目的价值在于把它整理成经过实机验证的完整闭环：

| 路线 | 拆机 | 分区表 | 说明 |
| --- | :---: | --- | --- |
| TTL 串口（pmyy-wt / GWRT / Nwrt 文档主推） | 需要 | 不改或改大分区 | 需要螺丝刀、TTL 线与串口终端 |
| Telnet + 重划大分区（恩山 tid=8428102 等） | 免拆 | 重划 GPT（rootfs 256 MiB） | 需配套大分区固件，与本固件不兼容 |
| **本项目：Telnet + 保持原厂分区** | **免拆** | **保持原厂 GPT** | 备份与写入全程校验，配套脚本、初始化向导恢复法与中英文档 |

## 3. 配置与验收

按[首次配置](docs/configure.md)设置上联和 eMMC，再启用 NSS。实机已通过网页刷入、普通重启、断电冷启动和双向无线 NSS/ECM 检查。按[验收指南](docs/validation.md)复测自己的网络。

## 4. 恢复与升级

无法进入系统时，按[恢复指南](docs/recovery.md)从兼容 U-Boot 重装。需要使用旧版时，[镜像说明](firmware/README.md#2-旧版恢复镜像)提供已实测可启动的 Nwrt R25.6 及其校验值。

## 5. 自行编译

从[编译指南](docs/build.md)开始。脚本固定上游提交，输出固件、构建配置、软件清单和校验值。[上游来源与许可](docs/sources.md)

DeperTan 另以 [MITNC-1.0](LICENSES/LicenseRef-MITNC-1.0.txt) 授权原创说明文字和独立脚本。OpenWrt 派生补丁沿用 [GPL-2.0-only](LICENSE)，固件及第三方组件保留各自许可。详见[授权范围](docs/sources.md#开源协议与分发说明)。

## 6. 致谢与支持

感谢 OpenWrt 和 LuCI 的维护者。pmyy-wt 提供了初始的后羿适配和板数据，kuncy7 与 NSS 上游维护者提供了 IPQ50xx 的 NSS/ECM 支持，cbywyz 整理了旧版恢复镜像。本项目在这些工作的基础上调整了 RE-CS-03 的交换机 CPU 端口并完成实机验收。[后羿原始适配](https://github.com/pmyy-wt/jdc_re-cs-03) · [NSS 上游](https://github.com/kuncy7/openwrt-nss-edma) · [恢复镜像原发布](https://github.com/cbywyz/jdcloud-nezha-ax3000-rescue/releases/tag/v1.0-firmware)

如果这个项目帮你刷好了后羿，欢迎在仓库右上角点一个 **⭐ Star**，下次也方便找到安装指南和固件更新。[打开 GitHub 仓库](https://github.com/DeperTan/houyi-re-cs-03-openwrt)

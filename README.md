# 京东云后羿 RE-CS-03 OpenWrt NSS 固件

适用于机身铭牌为 **RE-CS-03** 的后羿 AX3000。固件包含中文 LuCI、Kucat、OpenClash 与 Mihomo、Tailscale、Samba 和 MWAN3，可配置 5 GHz 无线上联、独立下游 LAN 及 eMMC 数据共享。实机通过 160 MHz 无线 WAN 的双向 NSS/ECM 验收。

## 安装顺序

1. [确认型号、当前系统和安装入口](docs/install.md)。已有兼容 U-Boot 的设备可从恢复页开始。原厂设备需要设备维护方提供的授权维护入口。
2. [选择固件并校验 SHA-256](firmware/README.md)。先备好一份自己设备已知可启动的恢复镜像。
3. [进入 U-Boot 网页、安装并确认 LuCI 可访问](docs/install.md#3-通过-u-boot-网页安装)。已有 OpenWrt 的设备可先查[升级路径](docs/recovery.md#升级)。
4. [配置无线 WAN、NSS、OpenClash、Tailscale 和存储](docs/configure.md)。
5. [按验收清单测试、重启与复测](docs/validation.md)。出现启动或管理问题时，按[恢复指南](docs/recovery.md)操作。

## 当前镜像状态

| 项目 | 状态 |
| --- | --- |
| `r0-06b821c3` 应用版，Linux `6.18.66` | 同版系统已从 eMMC 启动并通过普通重启。用兼容 U-Boot 网页直接安装这份应用版 factory 文件仍待实机验证。 |
| 已验证的 U-Boot 网页恢复镜像 | `nwrt-qsdk.bin` 在本项目 RE-CS-03 样机刷入后成功启动。来源项目的目标机型是哪吒，适用组合和校验值见[镜像说明](firmware/README.md)。 |
| 首访显示完整菜单 | 构建脚本已设置默认显示全部菜单。现有本地成品早于这项改动，可在左栏切换。 |
| 冷启动、代理订阅、Tailscale 接入、双 WAN 联调 | 验收边界和复测方法见[实机记录](docs/validation.md)。 |

## 自行构建

从 [构建指南](docs/build.md) 开始。脚本固定所有上游提交，板级补丁定义了本机 QCA8337 的 CPU 端口、FIT 镜像布局和板卡支持。随本地成品保存了配置、feeds、包清单及校验值。 [上游与许可](docs/sources.md)

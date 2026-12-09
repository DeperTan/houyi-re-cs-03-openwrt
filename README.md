# 京东云后羿 RE-CS-03 OpenWrt NSS

[中文](README.md) | [English](README_en.md)

给京东云无线宝后羿 AX3000（机身背面铭牌 `RE-CS-03`）折腾的 OpenWrt NSS 固件和构建脚本。

自带中文 LuCI，可配置有线或 5 GHz 无线 WAN、独立下游 LAN 和 eMMC 存储。样机通过了 eMMC 读写、断电冷启动和 5 GHz 160 MHz 无线 WAN 验收，双向 NSS/ECM 加速实测约下行 806 Mbps、上行 586 Mbps。

## 目前可用的镜像

| 镜像 | 内核 | 状态 |
| --- | --- | --- |
| `r0-06b821c3` (NSS) | Linux `6.18.66` | 主力版本。U-Boot 网页刷机、eMMC 挂载读写、正常重启、断电冷启动、5 GHz 160 MHz 无线 WAN 双向 NSS 加速均已实测通过。 |
| OpenWrt `25.12.6` 基线 | Linux `6.12.112` | 无 NSS 的纯基线版，已测过 U-Boot 刷机和正常启动，建议留一份在电脑上当救砖/回退镜像。 |

详细的测速数据、测试环境和还没来得及测的项目都写在[实机测试记录](docs/validation.md)里。

## 怎么刷

刷机前先确认两件事：机身铭牌是 **RE-CS-03**，而且没改过原厂 eMMC 分区表。

1. 去[镜像说明](firmware/README.md)把 `factory.bin` 和基线回退镜像下下来，核对好 SHA-256。
2. 先按[备份指南](docs/recovery.md#刷机前备份)把原厂分区表、引导和 ART 备份到电脑（非常重要，ART 每台机子唯一）。
3. 已有兼容 U-Boot 的设备按[安装指南](docs/install.md#3-通过-u-boot-网页刷机)从网页刷入。仍在原厂系统且有受支持的 root 维护入口时，先按[引导分区写入步骤](docs/install.md#6-通过维护终端写入-u-boot)安装 U-Boot。
4. 首次进 LuCI 后，按[首次配置](docs/configure.md)配好上网、挂载 eMMC，再手动把 NSS 开关打开（默认是关的，方便先排错）。
5. 日常升级或者不小心刷挂了，看[备份、救砖与升级](docs/recovery.md)。

## 自己编译

想自己改配置或者从头复现一遍，直接看[编译指南](docs/build.md)。

脚本把所有上游仓库的 commit 都锁死了，板级补丁主要改了 QCA8337 交换机（CPU 端口 6）、6 MiB FIT 分区布局和本机适配，编译完会把 `.config`、feeds、包清单和校验值一起打出来。上游来源和协议说明见[上游与许可](docs/sources.md)。

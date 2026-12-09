# 京东云后羿 RE-CS-03 OpenWrt NSS 固件

适用于机身铭牌为 **RE-CS-03** 的后羿 AX3000。固件提供中文 LuCI，可配置有线或 5 GHz 无线上联、独立下游 LAN 和 eMMC 存储。实机通过 160 MHz 无线 WAN 的双向 NSS/ECM 验收。

## 安装顺序

1. [确认铭牌型号为 RE-CS-03](docs/install.md)，并核对当前系统与分区布局。
2. [取得对应的 factory 镜像和恢复镜像，核对 SHA-256](firmware/README.md)。
3. [备份本机系统、配置和数据](docs/recovery.md#安装前备份)，把备份保存到电脑。
4. [从兼容 U-Boot 网页安装](docs/install.md#3-通过-u-boot-网页安装)，首次启动后从 LAN 确认 LuCI 和版本。原厂设备先核对[可用入口](docs/install.md#2-确认-u-boot-恢复入口)。
5. [配置上联、NSS 和存储](docs/configure.md)，按[验收清单](docs/validation.md)测试并重启复测。
6. 后续升级或回退按[升级与恢复指南](docs/recovery.md)执行。

## 当前镜像状态

| 项目 | 状态 |
| --- | --- |
| `r0-06b821c3` NSS 固件，Linux `6.18.66` | 兼容 U-Boot 网页安装、eMMC 写入读回、普通重启、断电冷启动、5 GHz 无线 WAN 的双向 NSS/ECM 已通过。 |
| OpenWrt `25.12.6` 基线，Linux `6.12.112` | 已经兼容 U-Boot 网页安装和启动，可用作回退镜像。 |

[实机记录](docs/validation.md)列出了验证条件、结果和适用范围。

## 自行构建

从 [构建指南](docs/build.md) 开始。脚本固定所有上游提交，板级补丁定义了本机 QCA8337 的 CPU 端口、FIT 镜像布局和板卡支持。随本地成品保存了配置、feeds、包清单及校验值。 [上游与许可](docs/sources.md)

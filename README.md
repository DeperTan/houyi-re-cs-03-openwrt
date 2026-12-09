# 京东云后羿 RE-CS-03 OpenWrt NSS

[中文](README.md) | [English](README_en.md)

京东云后羿 AX3000（**RE-CS-03**）的 OpenWrt NSS 固件与构建脚本，适用于原厂 eMMC 分区布局。固件包含 LuCI 和板级适配，可配置有线或无线 WAN、独立 LAN 和 eMMC 存储。

## 1. 下载固件

安装请选择 `re-cs-03-nss-factory.bin`。版本为 **`r0-06b821c3`**，内核为 Linux `6.18.66`。下载时一并获取 `.sha256` 文件，按[镜像说明](firmware/README.md)校验。[项目 Releases](https://github.com/DeperTan/houyi-re-cs-03-openwrt/releases)

## 2. 安装

1. 确认机身铭牌和分区布局，按[备份指南](docs/recovery.md#刷机前备份)保存本机引导、ART 和数据。
2. 已有兼容 U-Boot 的设备按[网页刷机步骤](docs/install.md#3-通过-u-boot-网页刷机)安装。原厂系统若已有受支持的 root 维护入口，可先按[引导分区写入步骤](docs/install.md#6-通过维护终端写入-u-boot)安装 U-Boot。
3. 重启后把网线接回 LAN，恢复电脑 DHCP，打开 LuCI 核对版本。

## 3. 配置与验收

按[首次配置](docs/configure.md)设置上联和 eMMC，再启用 NSS。实机已通过网页刷入、普通重启、断电冷启动和双向无线 NSS/ECM 检查。按[验收指南](docs/validation.md)复测自己的网络。

## 4. 恢复与升级

无法进入系统时，按[恢复指南](docs/recovery.md)从兼容 U-Boot 重装。需要使用旧版时，[镜像说明](firmware/README.md#2-旧版恢复镜像)提供已实测可启动的 Nwrt R25.6 及其校验值。

## 5. 自行编译

从[编译指南](docs/build.md)开始。脚本固定上游提交，输出固件、构建配置、软件清单和校验值。[上游来源与许可](docs/sources.md)

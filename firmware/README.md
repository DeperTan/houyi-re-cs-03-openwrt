# 镜像选择与校验

[English](README_en.md)

## 1. 安装镜像

### r2 应用版 · Linux 6.18.66

下载[离线 ZIP](https://github.com/DeperTan/houyi-re-cs-03-openwrt/releases/download/r2-06b821c3/re-cs-03-nss-r2-offline.zip) 和[校验文件](https://github.com/DeperTan/houyi-re-cs-03-openwrt/releases/download/r2-06b821c3/re-cs-03-nss-r2-offline.zip.sha256)。仅适用于原厂 eMMC 布局。校验后完整解压，在 U-Boot 中只选 `re-cs-03-nss-r2-apps-factory.bin`。重启后用电脑按[包内说明](r2-06b821c3/INSTALL.txt)离线安装核心。默认地址为 `192.168.69.1`，已有 OpenWrt 地址会保留。

| 文件 | 大小（字节） | SHA-256 |
| --- | ---: | --- |
| ZIP | 84,421,337 | `c69fb3e49648e52109860bdf2618cd46d5da3c67f5976eefc40feafd43c6ef64` |
| BIN | 63,725,758 | `cd2dfbcb842b876a28d437629bb3c41cd0c7d1b58bb9dc6ab4b6b159b689226a` |

[应用、构建和实测](r2-06b821c3/) · [软件包清单](r2-06b821c3/r2.manifest) · [源码与署名](r2-06b821c3/redistribution/)

### r1 精简版

从 [项目 Releases](https://github.com/DeperTan/houyi-re-cs-03-openwrt/releases/tag/r1-06b821c3) 下载 `re-cs-03-nss-factory.bin` 和同名 `.sha256`。版本为 `r1-06b821c3`，内核为 Linux `6.18.66`。校验后从兼容 U-Boot 的 `Firmware update` 页面刷入。[实机验收](../docs/validation.md)

本镜像**仅适用于原厂 eMMC 分区表**；按恩山「大分区 U-Boot」教程（tid=8428102）重划过分区的设备（rootfs 为 256 MiB 的 p15 布局）请勿刷入。

| 文件大小（字节） | SHA-256 |
| ---: | --- |
| 62,387,180 | `1eccd3716ab95af4b416a6345a53df126510256b7d6cc365eba9a9fcef3a1930` |

[自行编译](../docs/build.md)时从 `out/` 取用镜像及当次生成的校验文件。已验证成品的构建记录见 [`r1-06b821c3/`](r1-06b821c3/)。

刷入后按有线 DHCP 网关访问。匹配原厂配置时保留 `192.168.68.1`，空白配置通常使用 `192.168.1.1`。[r0 历史记录](r0-06b821c3/)

## 2. 旧版恢复镜像

**Nwrt R25.6**（Linux `5.4.250`，QSDK）可用于恢复。原发布面向哪吒 RE-OS-03U。后羿 RE-CS-03 样机使用 U-Boot `25.02.06` 从网页刷入了下列确切文件，并验证了启动、LAN 管理和普通重启。[原发布](https://github.com/cbywyz/jdcloud-nezha-ax3000-rescue/releases/tag/v1.0-firmware)

| 上游文件 | 文件大小（字节） | SHA-256 |
| --- | ---: | --- |
| [`nwrt-qsdk.bin`](https://github.com/cbywyz/jdcloud-nezha-ax3000-rescue/releases/download/v1.0-firmware/nwrt-qsdk.bin) | 52,444,982 | `43b6a8065cc1a12e88a52e0693e8ad6b08ff4abc8283bcc8629e146fefa6c99a` |

## 3. 校验文件

以下以 r2 为例。校验 r1 时，将 ZIP 文件名换成 `re-cs-03-nss-factory.bin`。

Windows PowerShell 中运行以下命令，与对应文件的表中校验值比较。

```powershell
Get-FileHash -Algorithm SHA256 -LiteralPath .\re-cs-03-nss-r2-offline.zip
```

Linux 中把主镜像和校验文件放在同一目录，运行以下命令。校验旧版恢复镜像可用 `sha256sum ./nwrt-qsdk.bin`。

```sh
sha256sum -c re-cs-03-nss-r2-offline.zip.sha256
```

核对设备型号和校验值后，按[安装指南](../docs/install.md)或[恢复指南](../docs/recovery.md)操作。

# 上游源码、补丁与开源协议

## 锁定的上游仓库

| 组件 | 上游来源（固定 Commit） |
| --- | --- |
| OpenWrt NSS 平台源码 | [kuncy7/openwrt-nss-edma @ 06b821c3](https://github.com/kuncy7/openwrt-nss-edma/tree/06b821c32e235d921ccea387c2032f7aea570591) |
| RE-CS-03 板级适配与板数据 | [pmyy-wt/jdc_re-cs-03 @ 37753b78](https://github.com/pmyy-wt/jdc_re-cs-03/tree/37753b786ba019e52815557971160b54b97e8f0b) |
| NSS 驱动、ECM 与固件配方 | [kuncy7/nss-packages @ d52b55b9](https://github.com/kuncy7/nss-packages/tree/d52b55b982b8e1b61e7764aeb77faaf594ae4857) |
| OpenWrt Packages Feed | [openwrt/packages @ e33b91d7](https://github.com/openwrt/packages/tree/e33b91d7d0e47d646b9eabe930bfbfd885ba88ec) |
| LuCI | [openwrt/luci @ c6f2c57f](https://github.com/openwrt/luci/tree/c6f2c57fa2fb3e92418f4b531c874040f431e49a) |

附加软件包的版本清单见对应构建的 `.manifest` 文件，源码提交与二进制依赖校验见[`build.sh`](../build.sh)。

## 板级补丁说明

[`patches/0001-re-cs-03-board.patch`](../patches/0001-re-cs-03-board.patch) 基于 pmyy 的适配修改，主要改动包括：

* 将 QCA8337 交换机 CPU 端口调整为 `6`，保留实体 LAN 1/2/3 与独立 WAN 口；
* 定义 6 MiB FIT 分区与 `factory` 镜像布局；
* 保留无线驱动的地区合规限制。

编译时会自动从上游固定 commit 拉取两份板级数据并核对 SHA-256；无线校准数据由驱动直接从本机 `ART` 分区读取。

## 社区方法与致谢

免拆机 root 入口（`set_port_forward` 的 `src-dport` 注入）是社区对京东云系列设备（亚瑟/BE6500 等）的已有挖掘，在 RE-CS-03 上此前也有公开记录：

* [恩山 tid=8491313](https://www.right.com.cn/forum/thread-8491313-1-1.html)（mafangtian）：r4532 上的注入实测，用途为停 PCDN 与断外连；
* [恩山 tid=8492359](https://www.right.com.cn/forum/thread-8492359-1-1.html)（"矿佬"）：免拆开 Telnet 换 U-Boot 的公开教程。

本项目在其基础上的增量：实测 `4.5.3.r4532`（A/B 双槽）与 `4.5.3.r4546` 的可注入性、全程字节级校验的备份与写入流程、初始化向导恢复方法，以及开源的配套脚本。

## 开源协议与分发说明

* 本仓库的构建脚本与 OpenWrt 派生补丁采用 [**GPL-2.0-only**](../LICENSE) 协议，各上游组件保留其原有协议。
* DeperTan 对以下独立原创内容另行提供 [**MITNC-1.0**](../LICENSES/LicenseRef-MITNC-1.0.txt) 授权：`README.md`、`README_en.md` 和 `docs/` 下 Markdown 文档中的原创说明文字，以及 `build.sh` 和 `scripts/` 下脚本中可独立使用的原创代码。
* MITNC-1.0 是一项可选的源码可用许可。对同时按 GPL-2.0-only 授权的内容，使用者可任选其一。MITNC-1.0 对 Anthropic 等主体的限制仅在选择该许可时适用，既有授权不受影响。
* MITNC-1.0 不适用于 OpenWrt 派生补丁、固件镜像、板级数据、发行材料、引用内容或第三方作品。
* 公开分发二进制固件时，请一并提供对应的源码、补丁与构建配置，并遵守 NSS 与 ath11k 固件及板数据的分发条款。
* Qualcomm NSS 固件按该版本的上游许可提供。再分发须保留其版权声明、许可条件和免责条款。[Qualcomm NSS 固件许可](https://github.com/qosmio/qca-sdk-nss-fw/blob/v2025.05.01/LICENSE.md)
* 本仓库不镜像 `uboot.mbn`，请直接通过上游固定链接获取。

NSS 预编译镜像所用的原始声明和实际构建输入见 [`r0-06b821c3` 发行材料](../firmware/r0-06b821c3/redistribution/README.md)。

参考：[OpenWrt COPYING](https://github.com/openwrt/openwrt/blob/main/COPYING) · [U-Boot Licensing](https://github.com/u-boot/u-boot/blob/master/Licenses/README)

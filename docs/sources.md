# 上游、补丁与许可

| 组件 | 固定来源 |
| --- | --- |
| OpenWrt NSS 平台源码 | [kuncy7/openwrt-nss-edma @ 06b821c3](https://github.com/kuncy7/openwrt-nss-edma/tree/06b821c32e235d921ccea387c2032f7aea570591) |
| RE-CS-03 板级适配和板数据 | [pmyy-wt/jdc_re-cs-03 @ 37753b78](https://github.com/pmyy-wt/jdc_re-cs-03/tree/37753b786ba019e52815557971160b54b97e8f0b) |
| NSS 驱动、ECM 和固件配方 | [kuncy7/nss-packages @ d52b55b9](https://github.com/kuncy7/nss-packages/tree/d52b55b982b8e1b61e7764aeb77faaf594ae4857) |
| Tailscale、Samba、MWAN3 的包配方 | [openwrt/packages @ e33b91d7](https://github.com/openwrt/packages/tree/e33b91d7d0e47d646b9eabe930bfbfd885ba88ec) |
| LuCI | [openwrt/luci @ c6f2c57f](https://github.com/openwrt/luci/tree/c6f2c57fa2fb3e92418f4b531c874040f431e49a) |
| OpenClash | [vernesong/OpenClash @ e553e82e](https://github.com/vernesong/OpenClash/tree/e553e82e01c697aefbe1555261a503f425e00ccd) |
| Mihomo | [MetaCubeX/mihomo v1.19.34](https://github.com/MetaCubeX/mihomo/releases/tag/v1.19.34) |
| LuCI 主题及设置 | [Kucat @ 9a6d6edd](https://github.com/sirpdboy/luci-theme-kucat/tree/9a6d6edda6a50355adc6d5f50450acb3c92c332e) · [Kucat 设置 @ e51de5e4](https://github.com/sirpdboy/luci-app-kucat-config/tree/e51de5e4f9c98c234777c26948ff454a2ae3dc99) |

板级补丁以 pmyy 的适配为基础。此仓库调整 QCA8337 CPU 口为 6，保留真实 LAN 1/2/3 和独立 WAN，设置 6 MiB FIT 区及 factory 布局，并保留驱动的地区限制。两份上游板数据在编译时从匹配 SHA-256 的上游提交取用。机内 ART 的校准数据由设备驱动读取。 [板级补丁](../patches/0001-re-cs-03-board.patch)

本仓库的构建配方与 OpenWrt 派生补丁使用 [GPL-2.0-only](../LICENSE)。各组件保留上游许可。成品包清单和构建信息在[镜像目录](../firmware/README.md)。

公开发布二进制时，应随发行件准备对应源码、补丁及构建配置，核对 NSS 和 ath11k 固件及板数据的分发条款。原仓库中的 `uboot.mbn` 通过固定上游链接取得，当前仓库不镜像它。[OpenWrt COPYING](https://github.com/openwrt/openwrt/blob/main/COPYING) · [U-Boot Licensing](https://github.com/u-boot/u-boot/blob/master/Licenses/README)

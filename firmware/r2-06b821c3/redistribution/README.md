# R2 新增应用的来源、许可与复核方法

R2 在 r1 上增加 45 个 APK。37 个来自 OpenWrt 快照，8 个来自 PassWall 分发仓库，合计 29 个构建配方。[逐包清单](package-sources.tsv) 列出实际 APK 文件名和 SHA-256、许可标记、选取的上游提交和源码目录。源码补件名为 `r2-app-sources.zip`，APK 与签名索引见配套安装缓存。新增 APK 采用上游预编译文件，本项目没有重新编译这些 APK。

OpenClash 插件沿用原系统。Mihomo 核心原文件改为离线安装至本机 p23，继续使用 [Mihomo 对应源码材料](https://github.com/DeperTan/houyi-re-cs-03-openwrt/blob/r1-06b821c3/firmware/r0-06b821c3/redistribution/sources/mihomo/SOURCE.md)。原有软件、固件和无线板级数据的来源及待核事项见 [r0 发行材料](https://github.com/DeperTan/houyi-re-cs-03-openwrt/blob/r1-06b821c3/firmware/r0-06b821c3/redistribution/README.md)。本补件只覆盖新增软件。固件打包、默认配置和服务启用策略请查阅同版项目仓库的 `scripts/` 与 `config/`。

## 1. OpenWrt 官方包

[OpenWrt aarch64_cortex-a53 快照](https://downloads.openwrt.org/snapshots/packages/aarch64_cortex-a53/) 会滚动更新。ZIP 的 `snapshot/` 保存 2026-12-20 批次的 `feeds.conf`、原始校验清单和签名、三份 `Packages.manifest`。原始索引涵盖该仓库的所有包。实际采用的软件以本补件的清单为准。源码来自这批索引记录的 [OpenWrt e277c694](https://github.com/openwrt/openwrt/tree/e277c6947434395c6ecc870005320ade582d4fcb)、[Packages b772122b](https://github.com/openwrt/packages/tree/b772122b36b088ac7fcd157201d79b0e9c1c83b8) 和 [LuCI e1f0fb39](https://github.com/openwrt/luci/tree/e1f0fb3912d78784c8d2cb8007808bdc4a141722)。

| 组件 | 许可和材料 |
| --- | --- |
| `resolveip`、`ddns-scripts`、`ddns-scripts-services`、`watchcat` | GPL-2.0。见 `base/LICENSES/GPL-2.0` 与 `packages/LICENSE` |
| SmartDNS 48.5、其 LuCI 页面与中文包，coreutils 和 base64、nohup、timeout | GPL-3.0-or-later。见各自源码及 `dl/coreutils-9.12.tar.xz` 的 COPYING |
| adblock-fast 1.2.4、LuCI 页面与中文包 | AGPL-3.0-or-later。上游脚本与声明在 `packages/net/adblock-fast/` 和 `luci/applications/luci-app-adblock-fast/` |
| nlbwmon、miniupnpd-nftables | 分别为 ISC 与 BSD-3-Clause。见 `dl/` 源码里的 COPYING、LICENSE |
| LuCI 的 acl、ddns、filemanager、package-manager、watchcat、nlbwmon、upnp 及简体中文包 | Apache-2.0。见 `luci/LICENSE` 与 `luci/NOTICE` |
| wifischedule、LuCI 页面与中文包 | 后端元数据为 PRPL，[原文](https://github.com/openwrt/packages/blob/b772122b36b088ac7fcd157201d79b0e9c1c83b8/net/wifischedule/LICENSE) 采用 ISC 文本，前端标为 ISC。保留 [版权与许可声明](wifischedule-NOTICE.txt)，含脚本作者 Jan Chren 的署名 |
| libcap-ng、libuci-lua、lyaml、luci-lib-chartjs | 依次为 GPL-2.0-or-later 和 LGPL-2.1-or-later、LGPL-2.1、MIT、MIT。图表库以 LuCI 提供的压缩 JS 为准，附 Chart.js 早期 MIT 声明供对照，未确定原始 JS 的准确上游版本 |

## 2. PassWall2 与数据文件

[分发仓库](https://github.com/MoetaYuko/openwrt-passwall-build/tree/339843af6488b9b8e58d049d9b214fbe6233a290) 的 SNAPSHOT 路径为 `snapshots/packages/aarch64_cortex-a53/`。本补件保留 `passwall2` 与 `passwall_packages` 两个签名索引。取包时用 [固定提交的公开验签文件](https://github.com/MoetaYuko/openwrt-passwall-build/blob/339843af6488b9b8e58d049d9b214fbe6233a290/apk.pub) 核验两个 ADB 签名、8 份 APK 的元数据摘要和包内文件。该公钥 SHA-256 为 `52802b143489214e13b78f96599a147a638205cc22d9dd6d71229504e38ddc00`。源码 ZIP 不含验签文件。下述源码提交按版本和配方选取，分发索引未证明准确的构建提交。

| 包 | 来源和核对情况 |
| --- | --- |
| luci-app-passwall2 26.12.1-r1、简体中文包 | APK 的许可字段为空。[上游配方与 LICENSE](https://github.com/Openwrt-Passwall/openwrt-passwall2/tree/73964c0cc6e7adddfa96a728515c5a7eb936dd0c) 标明 GPLv3 |
| tcping 0.3、Xray 26.11.9 | GPL-2.0-only、MPL-2.0。见 [固定配方](https://github.com/Openwrt-Passwall/openwrt-passwall-packages/tree/c64fa3fe4454989e709855d18fd2a4392351fdf5) 和 `dl/` 内源码 |
| ChinaDNS-NG 2025.08.09 | AGPL-3.0-only。包内程序的版本字串含 `23af4b1` 与 wolfSSL 5.8.2，附对应源码和 wolfSSL 库源码、许可及构建文件。配方获取预制二进制，未验证重新编译后文件完全相同 |
| GeoView 0.2.9 | [配方](https://github.com/Openwrt-Passwall/openwrt-passwall-packages/blob/c64fa3fe4454989e709855d18fd2a4392351fdf5/geoview/Makefile) 标为 Apache-2.0。[对应源码标签](https://github.com/snowie2000/geoview/tree/0.2.9) 未找到项目许可文件。授权范围待确认。保留源码地址与核对过的哈希，暂未把 GeoView 本体源码放进 ZIP |
| GeoIP 202612100020.1 | [Loyalsoldier/geoip](https://github.com/Loyalsoldier/geoip/tree/879efbf6bdeff1068b3cb265811336f754c7f387) 项目有 CC-BY-SA-4.0 和 GPLv3 原文，配方将数据标为 CC-BY-SA-4.0。沿用上游数据，未修改 |
| GeoSite 202612102204.1 | [配方](https://github.com/Openwrt-Passwall/openwrt-passwall-packages/blob/c64fa3fe4454989e709855d18fd2a4392351fdf5/v2ray-geodata/Makefile) 标为 MIT，[实际数据发布项目](https://github.com/Loyalsoldier/v2ray-rules-dat/tree/9a1fbf47e0a1f673eac87ebe90178db5ecd7d21c) 根目录 LICENSE 为 GPLv3。具体数据及其组成来源的许可范围仍待确认 |

两份数据在 APK 中的 SHA-256 与上游配方逐字节校验一致，`geoip.dat` 为 `ac3e7bb90566c300e97c7f24028636391726958ee0d566410d7db27310517f68`，`geosite.dat` 为 `47af8437698219b249a615e2397a812b7845200a163a24ed866abd6fc264b155`。ZIP 附两份对应标签的生成项目源码，未镜像生成时抓取的全部外部数据。

## 3. 复核与重新获取

`dl/` 保存上游源码归档。见 [下载地址及 SHA-256](downloads.tsv)。`go-notices/` 依据 Xray、GeoView 二进制中嵌入的 Go 构建记录收集 47 个依赖模块版本的声明。[模块表](go-modules.tsv) 记录各版本和 Go h1 摘要。源码脚本下载模块、核验摘要并收录声明，未附整个 Go 模块缓存。附带的许可原文及原作者声明按各自条款保留。未完成全部组件的二进制复现或再分发范围核定。

在下载目录执行 `sha256sum -c r2-app-sources.zip.sha256`。解压后，在解压目录内执行 `sha256sum -c SHA256SUMS` 逐文件校验。中文翻译目录含两个上游符号链接，在 Linux 上解压可保留别名。

使用 Python 3.10+ 与 curl，可在相应版本的项目仓库根目录重新生成补件。建议传入已发布的 ZIP，脚本只从中读取固定快照索引，再经 HTTPS 下载校验上游源码。

```sh
python3 firmware/r2-06b821c3/redistribution/fetch-sources.py \
  --snapshot-from /path/to/r2-app-sources.zip \
  --output out/rebuilt/r2-app-sources.zip
```

可加 `--check-cache /path/to/extracted-apks` 核对五个子目录中的 45 个 APK。省略 `--snapshot-from` 时只接受仍与归档值匹配的滚动索引。该脚本核对已记录的摘要，不代替 APK 安装时的签名验证。

# r3 离线应用的来源和许可标注

[完整安装清单](../r3.manifest)共 438 个软件包。与 [r2 清单](../../r2-06b821c3/r2.manifest) 逐项比对，原有 329 项全部保留，另有 109 项来自离线包。[逐包来源表](package-sources.tsv)记录新增 APK 的文件名、SHA-256、包名、版本、架构、项目网址、许可字段与构建配方，共对应 76 个目录。Mihomo 核心单独分发，未计入 APK 数量。

## 1. 软件源与校验

- 逐包表的版本、许可、上游网址及 `origin` 取自每个 APK 的 ADB 元数据。109 个文件的摘要与 [r3 锁定清单](../../../config/r3-apk.sha256) 一致。表中的 `commit` 和 `source_directory` 记录所选构建配方，APK 自身未声明这些 Git 提交。
- 其中 108 个 APK 与 `base`、`luci`、`packages` 三份签名索引的摘要均与 r2 源码补件 `snapshot/sha256sums` 一致。快照给出的源树为 [OpenWrt e277c694](https://github.com/openwrt/openwrt/tree/e277c6947434395c6ecc870005320ade582d4fcb)、[LuCI e1f0fb39](https://github.com/openwrt/luci/tree/e1f0fb3912d78784c8d2cb8007808bdc4a141722) 和 [Packages b772122b](https://github.com/openwrt/packages/tree/b772122b36b088ac7fcd157201d79b0e9c1c83b8)。
- `libstdcpp6` 15.3.0-r5 来自 qualcommax/ipq50xx 的独立 `target` 索引。上表按同版本的 OpenWrt 工具链配方列出，通用快照的摘要清单不覆盖这个包。可核对 [GCC 源码摘要](../../r0-06b821c3/redistribution/sources/openwrt-build/download-cache.sha256)、[GNU GPLv3](../../r0-06b821c3/redistribution/notices/base-notices/GCC-COPYING3) 与 [GCC 运行库例外](../../r0-06b821c3/redistribution/notices/base-notices/GCC-COPYING.RUNTIME)。

## 2. 需结合上游材料阅读的字段

- `libffmpeg` 的包元数据列出多项许可。对应 APK 内的库报告 `GPL version 3 or later`，构建选项含 `--enable-gpl --enable-version3 --disable-nonfree`。见[提取的构建参数](ffmpeg-build.txt)。
- `libdeflate` 的包元数据把许可写成文件名 `COPYING`。附[上游 v1.27 原文](libdeflate-COPYING.txt)，来源为 [ebiggers/libdeflate](https://github.com/ebiggers/libdeflate/blob/v1.27/COPYING)。
- `pbr`、`luci-app-pbr`、`luci-app-https-dns-proxy` 及其对应的 LuCI 中文包标注 AGPL-3.0-or-later。后端 `https-dns-proxy` 单独标注 MIT。多许可字段沿用原文，具体文件以对应源码的声明为准。

## 3. AdGuard Home 依赖

从 `adguardhome-1.0.2-r1.apk` 中的 Go 构建信息提取并去重，得到 [45 个模块及其版本、h1 校验值和下载地址](go-modules.tsv)。发布附件 `r3-go-sources.zip` 收录这些模块的源文件和 69 份许可、版权或署名文件，附[压缩包摘要](r3-go-sources.zip.sha256)。所有模块在筛选文件前均已验证完整模块的 h1。原始模块 ZIP 可在清单的 URL 下载。

源码补件仅覆盖这些 Go 依赖，排除了测试样例、私钥内容和部分非源码资源。AdGuard Home 主项目及 OpenWrt 构建配方见下方应用源码补件。复核时可在本目录通过 Python 3 和 curl 重新下载，输出文件名须尚未占用。

```sh
python3 fetch-go.py r3-go-sources.zip
```

## 4. 新增应用的构建材料

[r3-app-sources.zip](https://github.com/DeperTan/houyi-re-cs-03-openwrt/releases/download/r3-06b821c3/r3-app-sources.zip) 及[校验值](r3-app-sources.zip.sha256)与当前发布配套。解压后可查阅 base、luci 和 packages 下的 76 个配方目录，以及 GCC 工具链配方和构建辅助文件。

[下载清单](downloads.tsv)列出 53 个上游文件的原始 SHA-256 和下载地址。全部与选定配方一致。51 个原始归档位于 `dl/`，包括 GCC 15.3.0 和 AdGuard Home 1.0.2。OpenSSL 与 libwebsockets 在 `source/` 中展开，去除了密钥、证书和包含私钥标记的文件，清单见 `excluded-fixtures.txt`。需要原始源码时可以按下载清单取回并复核。AriaNg 的 ZIP 为配方使用的 Web 资源，源代码见 [AriaNg 1.3.15](https://github.com/mayswind/AriaNg/tree/1.3.15)。

复核方法见 [collect-sources.py](collect-sources.py)。将上述三个 GitHub 仓库指定提交的 tar.gz 分别保存为 `CACHE/base.tgz`、`CACHE/luci.tgz` 和 `CACHE/packages.tgz`，将 53 个上游文件置于 `CACHE/dl/`，在本目录执行 `python3 collect-sources.py CACHE r3-app-sources.zip`。脚本使用仓库中 r2 的快照锁和 SHA-256 进行比对。压缩库版本差异可能改变生成的 ZIP 摘要。

## 5. 既有组件

原系统及离线核心的来源、署名和仍待确认项见 [r2 应用与 Mihomo](../../r2-06b821c3/redistribution/) 以及 [基础固件与板级数据](../../r0-06b821c3/redistribution/)。软件包元数据与校验值用于跟踪来源，不能单独证明全部上游授权及对应源码材料已经齐备。

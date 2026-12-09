# RE-CS-03 NSS `r0-06b821c3` 发布材料

本目录对应 `re-cs-03-nss-factory.bin`，大小 62,108,460 字节，SHA-256 为 `7ed7ab244f778242c0d596c624cbd36cf11bc5d42fe2d5e5e6af5c0b79a35036`。用于发行前审核。

## 1. 许可和署名

- [Qualcomm 固件原始许可与声明](notices/qualcomm/SOURCE.md)覆盖镜像中的 NSS 12.2、12.5 和 ath11k 固件。相应二进制已与固定上游归档或 Git 提交逐文件比对。分发这些固件时，应按各自许可保留许可和声明原文。
- 基础软件包和应用组件的原始许可分别保存在 [base-notices](notices/base-notices/) 和 [applications](notices/applications/)。安装包版本、构建配方位置和配方声明的许可见 [package-sources.tsv](sources/openwrt-build/package-sources.tsv)。
- [Mihomo 对应源码材料说明](sources/mihomo/SOURCE.md)记录了官方 ARM64 二进制的源码版本、vendor、构建工作流、工具链及实际嵌入的 CA 文件。对应源码补件随私有评审 Release 提供。
- OpenWrt、LuCI、pmyy-wt 的板型适配、kuncy7 等维护者的 NSS/ECM 工作及其他依赖贡献者，见[项目致谢](../../../README.md#6-致谢与支持)与[上游来源](../../../docs/sources.md)。

## 2. 成品的构建记录

从保存了同一 SHA-256 工厂镜像的构建树取得 [OpenWrt 构建记录](sources/openwrt-build/)。其中有源码和 feed 提交、实际额外改动、内核 `.config`、安装包索引及下载缓存哈希。镜像的 OpenWrt 配置、feed 清单、包清单和 SHA-256 在[固件记录目录](../)中。对应源码要求见 [GPLv2 第 3 节](https://www.gnu.org/licenses/old-licenses/gpl-2.0.html)及 [GPLv3 第 6 节](https://www.gnu.org/licenses/gpl-3.0.html)。

## 3. 发行前待确认

| 项目 | 已有证据与待补材料 |
| --- | --- |
| IPQ5018 `board-2.bin` | 镜像内 SHA-256 `626b6b95201857e9a3f6ed635e1573abbee200d6ae6b738bb2ab7af67a50619a` 与 pmyy-wt 固定补丁内的板数据一致。待确认原始权利来源及该文件的再分发许可。 |
| QCN6122 `board-2.bin` | 镜像内 SHA-256 `8f1a10c9c0b10755f07e00b02646bd112190c1a513190b74d778b826e0b76d26` 与 pmyy-wt 固定补丁内的板数据一致。待确认原始权利来源及该文件的再分发许可。 |
| 整份固件的对应源码 | 实际构建差异、配置和 285 个安装包的配方位置已归档。仍需确认整份镜像所含软件的完整对应源码，包括构建或安装脚本，能随发行件取得。 |

[固定 pmyy-wt 板级补丁](https://github.com/pmyy-wt/jdc_re-cs-03/blob/37753b786ba019e52815557971160b54b97e8f0b/patches/re-cs-03_nss-edma.patch)

## English summary

These review materials identify the exact factory image and its build inputs. They include original Qualcomm notices, verified application source references, and source records from the build tree. The two board-data binaries match the pinned pmyy-wt patch. Redistribution permission for those exact files and complete corresponding-source availability for the whole image are still pending verification.

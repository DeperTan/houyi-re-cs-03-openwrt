# `r0-06b821c3` 实际构建记录

此记录来自保存了同一 SHA-256 工厂镜像的构建树。OpenWrt 源码和各 feed 的实际提交见 `openwrt-commit.txt` 和 `revisions.tsv`，上游地址见[上游来源](../../../../../docs/sources.md)。

1. `patches/openwrt-built.patch` 是已跟踪源码的实际改动。`tree/` 保留了该次添加的 DTS、首次启动脚本和核心软件包配方。
2. `patches/kucat-config-built.patch` 和 `patches/openclash-built.patch` 分别应用于 `revisions.tsv` 所列的对应软件仓库。该成品的 Kucat 首访菜单沿用上游 `basic` 默认值。
3. `linux-6.18.66.config` 来自该次内核构建目录。OpenWrt 最终配置、feed 与二进制包清单在[镜像版本目录](../../../)。
4. `package-sources.tsv` 按成品清单列出 285 个包，并用构建系统的包名和 ABI 后缀核对来源。`declared_license` 记录配方声明。空值表示配方索引中缺少许可声明。
5. `download-cache.sha256` 记录现场下载缓存的文件哈希。`board-data.sha256` 记录两个实际打包的 BDF 文件。对应文件的再分发核验见[发行材料](../../README.md)。

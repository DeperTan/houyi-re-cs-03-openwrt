# 构建 RE-CS-03 应用版

## 1. 准备编译环境

使用 64 位 Ubuntu 24.04 或等效的 Linux。用普通账号运行构建，源码、构建目录和签名目录均放在 Linux 文件系统中，路径避免空格。构建需要从固定上游拉取源码和工具链，首次编译建议预留 60 GiB 可用空间及 16 GiB 内存。 [OpenWrt 构建系统依赖](https://openwrt.org/docs/guide-developer/toolchain/install-buildsystem)

```sh
sudo apt-get update
sudo apt-get install -y build-essential ca-certificates clang file flex bison \
  gawk gcc-multilib g++-multilib gettext git libelf-dev libncurses-dev \
  libssl-dev pkg-config python3 python3-setuptools rsync swig time unzip \
  wget xz-utils zlib1g-dev zstd
```

## 2. 拉取和构建

从仓库根目录运行。`CODEX_SECRETS_DIR` 指向你自己的仓库外目录，OpenWrt 在这里生成包签名私钥，成品里只有验证用公钥。可为不同构建目录生成独立的签名材料，旧目录复用原签名材料。

```sh
export CODEX_SECRETS_DIR="$HOME/.local/share/houyi-build-secrets"
bash ./build.sh "$HOME/houyi-openwrt-work" prepare
BUILD_JOBS=8 bash ./build.sh "$HOME/houyi-openwrt-work" build
```

`prepare` 拉取固定 OpenWrt 提交、校验上游板卡数据、应用本项目补丁和检查目标 Kconfig。`build` 再编译并检查 FIT、SquashFS、镜像大小、软件包清单、APK 验证公钥及 Mihomo 校验。生成结果在 `out/`。从空目录重新验证时，给同一命令传一个新的目录。依赖从公开来源下载并由 OpenWrt 配方核验原始哈希。

本地评审版已通过空 Linux 目录的 `prepare`，并核对生成的板级文件与实机版一致。此仓库整理后的完整 `build` 尚待重跑。现有实机成品来自此前的同版本构建，首次菜单默认值是在此次整理中沿用的后续配置。

## 3. 取用镜像

```sh
cd out
sha256sum -c *.sha256
```

同目录的 `*.config.buildinfo`、`*.feeds.buildinfo`、`*.version.buildinfo` 和 `*.manifest` 对应这一批镜像。固定提交保证来源可跟踪，工具链和签名材料不同会改变独立构建的字节。安装前按[设备入口](install.md)与[镜像说明](../firmware/README.md)核对，并保留可用的恢复镜像。

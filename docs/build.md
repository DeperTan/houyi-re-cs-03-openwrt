# 自行编译指南

复现 r2 应用版请使用 [r2 构建说明](../firmware/r2-06b821c3/README.md)。

## 复现 r1 发布文件

在 Debian 12 上安装 squashfs-tools 4.5.1、fakeroot 和 Python 3。检出本仓库的 r1 标签，取[已发布的 r0 工厂镜像](https://github.com/DeperTan/houyi-re-cs-03-openwrt/releases/tag/r0-06b821c3)作为输入，在仓库根目录用普通用户执行。

```sh
bash scripts/repack-r1.sh /path/to/r0.bin ./re-cs-03-nss-factory.bin
sha256sum -c firmware/r1-06b821c3/re-cs-03-nss-factory.bin.sha256
```

脚本锁定 r0 的 SHA-256，重新打包 SquashFS 和尾部元数据，保留 FIT 和软件包集合。下方的完整源码构建也安装相同的迁移脚本。由于软件包默认值、签名密钥等差异，从源码构建的文件哈希可能不同。

## 1. 准备编译环境

推荐使用 64 位 **Ubuntu 24.04**（或等效 Linux 发行版），使用**普通用户**操作（不要用 root）。源码、构建目录和签名目录都要放在 Linux 原生文件系统中，路径不要包含空格。首次编译建议预留至少 **60 GiB 磁盘空间**和 **16 GiB 内存**。参考 [OpenWrt 官方构建依赖](https://openwrt.org/docs/guide-developer/toolchain/install-buildsystem)。

```sh
sudo apt-get update
sudo apt-get install -y build-essential ca-certificates clang file flex bison \
  gawk gcc-multilib g++-multilib gettext git libelf-dev libncurses-dev \
  libssl-dev pkg-config python3 python3-setuptools rsync swig time unzip \
  wget xz-utils zlib1g-dev zstd
```

## 2. 拉取源码与编译

在仓库根目录执行。`CODEX_SECRETS_DIR` 用于存放本地生成的包签名私钥（放在仓库外面，不要提交到 Git），最终固件里只会打包用于验证的公钥：

```sh
export CODEX_SECRETS_DIR="$HOME/.local/share/houyi-build-secrets"
bash ./build.sh "$HOME/houyi-openwrt-work" prepare
BUILD_JOBS=8 bash ./build.sh "$HOME/houyi-openwrt-work" build
```

* **`prepare`**：拉取锁定版本的 OpenWrt 源码、校验上游板级数据、打上本项目补丁并检查 Kconfig。
* **`build`**：执行编译，并自动检查 FIT、SquashFS、镜像大小、软件包清单、APK 公钥及二进制依赖。编译产物输出到 `out/` 目录。

> **说明**：当前配方已在全新 Linux 目录中通过 `prepare` 验证，生成的板级文件与实机版一致；完整从零编译尚待复测。如需直接刷机，请使用已验证的[预编译固件](../firmware/README.md)。

## 3. 获取与校验产物

```sh
cd out
sha256sum -c re-cs-03-nss-factory.bin.sha256
```

`out/` 目录中同时附带了本次构建的 `*.config.buildinfo`、`*.feeds.buildinfo`、`*.version.buildinfo` 和 `*.manifest`。由于工具链环境和签名密钥不同，自行编译出的二进制哈希值会与预编译版略有差异。刷机前请先阅读[安装指南](install.md)并备好回退镜像。

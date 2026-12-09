# 自行编译指南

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

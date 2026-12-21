# Building from Source

Reproduce r2 Apps with the [r2 build instructions](../../firmware/r2-06b821c3/README.md).

## Reproduce the r1 release

On Debian 12 with squashfs-tools 4.5.1, fakeroot and Python 3, use the pinned [r0 factory image](https://github.com/DeperTan/houyi-re-cs-03-openwrt/releases/tag/r0-06b821c3) and check out the r1 tag. From the repository root, run the following commands as a regular user.

```sh
bash scripts/repack-r1.sh /path/to/r0.bin ./re-cs-03-nss-factory.bin
sha256sum -c firmware/r1-06b821c3/re-cs-03-nss-factory.bin.sha256
```

This rebuilds the SquashFS and footer, with the original FIT and package set. A full source build below installs the same migration hook. Its package defaults, keys and resulting bytes can differ.

## 1. Build Environment

Use 64-bit **Ubuntu 24.04** (or equivalent Linux) as a **non-root user**. Keep the repo, work directory, and secrets directory on a native Linux filesystem with no spaces in paths. Plan for at least **60 GiB free disk space** and **16 GiB RAM** for a first build. See [OpenWrt Build System Setup](https://openwrt.org/docs/guide-developer/toolchain/install-buildsystem).

```sh
sudo apt-get update
sudo apt-get install -y build-essential ca-certificates clang file flex bison \
  gawk gcc-multilib g++-multilib gettext git libelf-dev libncurses-dev \
  libssl-dev pkg-config python3 python3-setuptools rsync swig time unzip \
  wget xz-utils zlib1g-dev zstd
```

## 2. Fetch & Build

Run from the repository root. `CODEX_SECRETS_DIR` stores your local package-signing private key outside the repo (only the public key is embedded in the image):

```sh
export CODEX_SECRETS_DIR="$HOME/.local/share/houyi-build-secrets"
bash ./build.sh "$HOME/houyi-openwrt-work" prepare
BUILD_JOBS=8 bash ./build.sh "$HOME/houyi-openwrt-work" build
```

* **`prepare`**: Clones pinned OpenWrt sources, verifies upstream board data, applies patches, and checks Kconfig.
* **`build`**: Compiles the image and validates FIT, SquashFS, image size, package manifest, APK public key, and binary dependencies. Outputs land in `out/`.

> **Note:** `prepare` has been verified in a clean Linux directory and produces board files identical to the hardware-tested build. A full clean-room rebuild is pending re-verification. For ready-to-flash images, see [Firmware Selection](../../firmware/README_en.md).

## 3. Output Artifacts

```sh
cd out
sha256sum -c re-cs-03-nss-factory.bin.sha256
```

The `out/` directory also includes `*.config.buildinfo`, `*.feeds.buildinfo`, `*.version.buildinfo`, and `*.manifest`. Exact binary hashes will differ across independent builds due to toolchain and signing key differences. Always read the [Installation Guide](install.md) and keep a fallback image ready before flashing.

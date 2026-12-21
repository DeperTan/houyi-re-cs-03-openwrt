# RE-CS-03 r2 socket modules

The target is the 6.18.66 arm64 kernel in `re-cs-03-nss-r2-apps-factory.bin` with SHA-256 `cd2dfbcb842b876a28d437629bb3c41cd0c7d1b58bb9dc6ab4b6b159b689226a`. The build and verification tools operate offline. See the [r2 release checks](../../firmware/r2-06b821c3/README.md) for device tests.

| Module | Bytes | Module dependencies |
| --- | ---: | --- |
| `nf_socket_ipv4.ko` | 4,144 | Kernel only |
| `nf_socket_ipv6.ko` | 4,000 | Kernel only |
| `nft_socket.ko` | 7,344 | `nf_tables`, `nf_socket_ipv4`, `nf_socket_ipv6` |

The original OpenWrt [netfilter recipe](https://github.com/kuncy7/openwrt-nss-edma/blob/06b821c32e235d921ccea387c2032f7aea570591/package/kernel/linux/modules/netfilter.mk) groups the first two into `kmod-nf-socket` and the third into `kmod-nft-socket`. The latter depends on both `kmod-nft-core` and `kmod-nf-socket`.

## 1. Offline checks

Run `sha256sum -c SHA256SUMS` and `sha256sum -c sources.sha256` from this directory.

[verification.txt](verification.txt) records an earlier clean build against a development image with the same kernel. A second clean build reproduced all three modules and the report byte for byte. The release image was then checked separately. Its first 6 MiB, including the FIT, and all seven control modules matched the development image byte for byte. Its three added modules matched [SHA256SUMS](SHA256SUMS). To check the ten files extracted from the release, run the following in this directory.

```sh
checks="$PWD/release-modules.sha256"
tmp=$(mktemp -d)
unsquashfs -o 6291456 -d "$tmp/root" "$R2_IMAGE" lib/modules/6.18.66 &&
    (cd "$tmp/root/lib/modules/6.18.66" && sha256sum -c "$checks")
```

The offline build checks cover the following points.

- All 9,227 kernel export names decoded from the original FIT match the rebuilt kernel's export set.
- Seven existing modules match the reference image byte for byte, including `nf_tables`, `nf_conntrack` and `nft_tproxy`.
- Kbuild generated `6.18.66 SMP mod_unload aarch64` for all three modules. The script checks each imported symbol against the reference kernel or a provider module. The original configuration disables `CONFIG_MODVERSIONS`.
- The original GCC build identifies itself as `toolchain-3fa3b27d58`. The OpenWrt snapshot compiler identifies itself as `toolchain-23c02895aa`. Both use GCC 15.3.0 and binutils 2.46.1. The compiler text is the sole configuration difference after `olddefconfig`.

## 2. Reproduce

Use an x86-64 Linux build host with Bash, Git, GNU Make, GCC, binutils, Perl, Python 3, bc, m4, flex, bison, OpenSSL development headers, patch, tar, xz, zstd and unsquashfs. The script only builds in a fresh subdirectory. It does not install or load modules.

Required inputs are the firmware recipe repository, a checkout or bare copy of [openwrt-nss-edma at 06b821c3](https://github.com/kuncy7/openwrt-nss-edma/tree/06b821c32e235d921ccea387c2032f7aea570591), [Linux 6.18.66](https://cdn.kernel.org/pub/linux/kernel/v6.x/linux-6.18.66.tar.xz), the [OpenWrt ipq50xx toolchain](https://downloads.openwrt.org/snapshots/targets/qualcommax/ipq50xx/openwrt-toolchain-qualcommax-ipq50xx_gcc-15.3.0_musl.Linux-x86_64.tar.zst) and the reference r2 image above. The toolchain URL tracks a rolling snapshot. Preserve the archive matching SHA-256 `bd4c5f9a979c1b914e6556c5f7daf310b8fb2dd140b7d47ac2668c0edfd7f124`.

```sh
JOBS=8 bash build-socket.sh "$RECIPE_REPO" "$OPENWRT_GIT" \
    "$LINUX_TAR_XZ" "$TOOLCHAIN_TAR_ZST" "$R2_IMAGE"
```

The script applies the OpenWrt file overlays and 779 patches, retains the original kernel configuration and requests three extra objects through the kernel build system. It omits the separate initramfs input and uses the original OpenWrt `-fno-caller-saves` setting. It checks all seven rebuilt controls and the three socket modules against the release image before copying the socket modules to the result directory.

## 3. Source and license

The three unmodified Linux implementation files and GPL version 2 text are in [sources](sources/). The full matching kernel tree, OpenWrt patches, kernel configuration and build scripts are also needed for reproduction. Retain these inputs for any binary distribution. The compiler archive is a separate build input.

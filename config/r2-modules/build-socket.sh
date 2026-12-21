#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-only
# Offline reproduction. Operates in a new subdirectory of the current directory.
set -euo pipefail
[ "$#" = 5 ] || { echo "Usage: bash build-socket.sh RECIPE_REPO OPENWRT_GIT KERNEL_TAR_XZ TOOLCHAIN_TAR_ZST R2_IMAGE" >&2; exit 2; }
verify=$(realpath "$(dirname "$0")/verify-socket.py")
recipe=$(realpath "$1")/firmware/r0-06b821c3/redistribution/sources/openwrt-build
upstream=$(realpath "$2")
kernel_src=$(realpath "$3")
compiler=$(realpath "$4")
image=$(realpath "$5")
commit=06b821c32e235d921ccea387c2032f7aea570591
verify_hash() { echo "$1  $2" | sha256sum -c -; }
verify_hash ec20b4abccab56c0656ae93aa869d650b3436edb6a88cf557b66fb44911811a9 "$kernel_src"
verify_hash bd4c5f9a979c1b914e6556c5f7daf310b8fb2dd140b7d47ac2668c0edfd7f124 "$compiler"
verify_hash 91d5220994ba53433f58932443057d5861805f60935638268a05a89ec83435fc "$recipe/linux-6.18.66.config"
verify_hash 774d3b9f587be4c19899d42f00e64428fc3dc3cf9086f9b671952ccf4acc492f "$recipe/patches/openwrt-built.patch"
verify_hash cd2dfbcb842b876a28d437629bb3c41cd0c7d1b58bb9dc6ab4b6b159b689226a "$image"

work=$(mktemp -d "$PWD/houyi-socket.XXXXXXXX")
echo "Working directory $work"
cd "$work"
export LC_ALL=C TMPDIR="$work"
mkdir owrt kernel tool stripped result
git -C "$upstream" archive "$commit" scripts include target/linux/generic target/linux/qualcommax toolchain | tar -xf - -C owrt
tar --zstd -xf "$compiler" --strip-components=1 -C tool
tar -xf "$kernel_src" --strip-components=1 -C kernel
(
    cd owrt
    export GIT_CEILING_DIRECTORIES="$work"
    git apply --include='target/linux/*' "$recipe/patches/openwrt-built.patch"
    cp -a target/linux/generic/files/. target/linux/generic/files-6.18/. target/linux/qualcommax/files/. ../kernel/
    for d in target/linux/generic/{backport,pending,hack}-6.18 target/linux/qualcommax/patches-6.18; do
        ./scripts/patch-kernel.sh ../kernel "$d" >>../patch.log 2>&1
    done
    test "$(grep -c '^Applying ' ../patch.log)" = 779
)
export STAGING_DIR="$work/tool/toolchain-aarch64_cortex-a53_gcc-15.3.0_musl"
export PATH="$STAGING_DIR/bin:$PATH"
export ARCH=arm64 CROSS_COMPILE=aarch64-openwrt-linux-musl- CROSS=aarch64-openwrt-linux-musl-
export KBUILD_BUILD_USER=builder KBUILD_BUILD_HOST=openwrt KBUILD_HAVE_NLS=no KBUILD_BUILD_VERSION=0
export KBUILD_BUILD_TIMESTAMP='Tue Dec  8 14:33:23 2026' CONFIG_SHELL=/bin/bash
cp "$recipe/linux-6.18.66.config" kernel/.config
make -C kernel olddefconfig
# The official SDK has the same gcc and binutils versions and a different
# toolchain identifier. Any configuration drift beyond that must fail.
diff -u <(grep -v '^CONFIG_CC_VERSION_TEXT=' "$recipe/linux-6.18.66.config") <(grep -v '^CONFIG_CC_VERSION_TEXT=' kernel/.config)
# The archive records a separate initramfs image whose input tree is absent.
# Only kernel objects and modules are needed. Request the three extra objects
# from Kbuild without changing autoconf.h or overriding the kernel release.
make -C kernel -j"${JOBS:-8}" KCFLAGS=-fno-caller-saves cmd_syscalls= CONFIG_INITRAMFS_SOURCE= \
    CONFIG_NF_SOCKET_IPV4=m CONFIG_NF_SOCKET_IPV6=m CONFIG_NFT_SOCKET=m vmlinux modules
export NO_RENAME=1
for mod in nf_socket_ipv4 nf_socket_ipv6 nft_socket nf_tproxy_ipv4 nf_tproxy_ipv6 nft_tproxy nf_tables nf_conntrack nf_defrag_ipv4 nf_defrag_ipv6; do
    cp "$(find kernel/net -name "$mod.ko")" stripped/
    sh owrt/scripts/strip-kmod.sh "stripped/$mod.ko"
done
python3 "$verify" "$image" stripped kernel | tee verification.txt
cp stripped/{nf_socket_ipv4,nf_socket_ipv6,nft_socket}.ko verification.txt result/
(cd result && sha256sum *.ko > SHA256SUMS)
echo "Verified artifacts at $work/result"

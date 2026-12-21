#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-only
# Reference environment: Debian 12, squashfs-tools 4.5.1, fakeroot, Python 3.
# Set STAGING_DIR to the extracted toolchain-aarch64_cortex-a53_gcc-15.3.0_musl
# directory. Reference archive SHA-256 (see config/r2-modules/README.md):
# bd4c5f9a979c1b914e6556c5f7daf310b8fb2dd140b7d47ac2668c0edfd7f124
set -euo pipefail
if (( $# != 3 )); then
    echo "Usage: bash scripts/repack-r3.sh INPUT-R2.bin APK-CACHE OUTPUT-R3.bin" >&2
    exit 2
fi

here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)
staging=$(cd -- "${STAGING_DIR:?Set STAGING_DIR to the OpenWrt toolchain directory}" && pwd -P)
export STAGING_DIR="$staging" PATH="$staging/bin:$PATH"
export LC_ALL=C TZ=UTC
unset SOURCE_DATE_EPOCH
umask 022
exec fakeroot -- python3 -I -B "$here/repack-r3.py" "$1" "$2" "$3"

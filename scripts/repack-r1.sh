#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-only
# Reference environment: Debian 12, squashfs-tools 4.5.1, fakeroot, Python 3.
set -euo pipefail
if (( $# != 2 )); then
    echo "Usage: bash scripts/repack-r1.sh INPUT-R0.bin OUTPUT-R1.bin" >&2
    exit 2
fi

here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)
export LC_ALL=C TZ=UTC
unset SOURCE_DATE_EPOCH
umask 022
# Keep /dev/console and all other inode attributes in one fakeroot session.
exec fakeroot -- python3 -I -B "$here/repack-r1.py" "$1" "$2"

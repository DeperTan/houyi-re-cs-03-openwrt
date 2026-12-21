#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-only
# Debian 12, squashfs-tools 4.5.1, fakeroot, qemu-user-static, Python 3.
set -euo pipefail
here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)
export LC_ALL=C TZ=UTC
unset SOURCE_DATE_EPOCH
umask 022
exec fakeroot -- python3 -I -B "$here/repack-r2.py" "$@"

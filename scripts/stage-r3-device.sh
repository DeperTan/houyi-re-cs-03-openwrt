#!/bin/sh
# SPDX-License-Identifier: GPL-2.0-only
# Feed r3-apps.tar on stdin on a running RE-CS-03 before entering recovery.
# Never write partitions or mount an inactive volume.
set -eu
umask 077
export LC_ALL=C
fail() { echo "r3-stage: $*" >&2; exit 1; }
[ "$#" = 2 ] || fail 'expected SHA-256 and size'
hash=$1
size=$2
printf '%s\n' "$hash" | grep -Eq '^[a-f0-9]{64}$' || fail 'invalid checksum'
printf '%s\n' "$size" | grep -Eq '^[1-9][0-9]{5,8}$' || fail 'invalid length'
[ "$size" -le 100663296 ] || fail 'unexpected size'
[ "$(id -u)" = 0 ] && [ "$(cat /tmp/sysinfo/board_name)" = jdcloud,re-cs-03 ] || fail 'wrong system'
[ "$(cat /sys/class/block/mmcblk0/device/type)" = MMC ] || fail 'not eMMC'
check() {
    local p=/sys/class/block/mmcblk0p$1
    [ -b "/dev/mmcblk0p$1" ] && [ "$(cat "$p/partition")" = "$1" ] &&
        [ "$(cat "$p/start")" = "$2" ] && [ "$(cat "$p/size")" = "$3" ] &&
        grep -qx "PARTNAME=$4" "$p/uevent"
}
check 22 304674 262144 rootfs_data && check 23 566818 2097152 plugin || fail 'unknown layout'
p22=$(cat /sys/class/block/mmcblk0p22/dev)
p23=$(cat /sys/class/block/mmcblk0p23/dev)
awk -v a="$p22" -v b="$p23" '
    $5=="/overlay" {n++; if (($3==a || $3==b) && $4=="/" && $6~/^rw(,|$)/ && / - ext4 /) ok=1}
    $5=="/" && / - overlay / && /upperdir=\/overlay\/upper(,|$)/ {root=1}
    END {exit !(root && n==1 && ok)}' /proc/self/mountinfo || fail 'expected active p22/p23 overlay'
dest=/overlay/.houyi-r3-apps.tar
exists() { [ -e "$1" ] || [ -L "$1" ]; }
verified() {
    [ -f "$1" ] && [ ! -L "$1" ] && [ "$(wc -c <"$1")" = "$size" ] &&
        [ "$(sha256sum <"$1" | cut -d' ' -f1)" = "$hash" ]
}
if exists "$dest"; then
    verified "$dest" || fail 'different cache already present, keeping it'
    cat >/dev/null
    echo 'R3_CACHE_PRESENT'
    exit 0
fi
free=$(df -k /overlay | awk 'END {print $4}')
[ "$free" -ge "$(( (size+1023)/1024 + 32768 ))" ] || fail 'reserve at least 32 MiB'
tmp=$(mktemp /overlay/.houyi-transfer.XXXXXX)
trap 'rm -f "$tmp"' EXIT
trap 'exit 1' INT TERM HUP
head -c "$((size+1))" >"$tmp"
verified "$tmp" || fail 'truncated or corrupt offline archive'
sync
ln -T "$tmp" "$dest"
rm -f "$tmp"
sync
verified "$dest" || fail 'readback mismatch'
echo 'R3_CACHE_STAGED'

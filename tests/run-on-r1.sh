#!/bin/sh
# SPDX-License-Identifier: GPL-2.0-only
# Run from tests/ on an RE-CS-03 with r1 installed. No real devices, mounts,
# services or user configuration enter this throwaway regression environment.
here=$(cd "$(dirname "$0")" && pwd) || exit 1
set -eu
[ "$(cat /tmp/sysinfo/board_name)" = jdcloud,re-cs-03 ] && [ "$(cat /etc/openwrt_version)" = r1-06b821c3 ] || exit 3
awk '$2=="/tmp" && $3=="tmpfs" {f=1}END{exit !f}' /proc/mounts
umask 077
rootdir=$(mktemp -d /tmp/houyi-r1-audit.XXXXXX)
printf 'lab=%s\n' "$rootdir"
case "$rootdir" in /tmp/houyi-r1-audit.??????) ;; *) exit 77;; esac
trap 'cd /; rm -rf "$rootdir"' EXIT
cd "$rootdir"
mkdir -p bin sbin dev etc/config etc/board.d etc/uci-defaults lib/config lib/functions usr/lib usr/bin usr/sbin usr/share/libubox tmp/sysinfo tmp/.uci proc sys/bus/mdio_bus/drivers/qca8k var/run
: > dev/null
cp -a /rom/bin/busybox /rom/bin/board_detect /rom/bin/config_generate bin/
for a in sh ash echo cat sed grep awk cut sort wc tr uniq head tail logger expr basename dirname ls chmod mktemp mv cp mkdir touch ln true printf rm date sleep readlink rmdir cmp sync; do ln -s busybox "bin/$a"; done
cp -a /rom/sbin/uci sbin/
cp -a /rom/lib/ld-musl* /rom/lib/libc.so /rom/lib/libubox* /rom/lib/libuci* /rom/lib/libblobmsg* /rom/lib/libgcc_s* /rom/lib/functions.sh lib/
cp -a /rom/lib/config/uci.sh lib/config/
cp -a /rom/lib/functions/ipv4.sh /rom/lib/functions/system.sh /rom/lib/functions/uci-defaults.sh lib/functions/
cp -a /rom/usr/lib/libjson-c* usr/lib/
cp /rom/usr/bin/jshn /rom/usr/bin/jsonfilter usr/bin/
cp /rom/usr/share/libubox/jshn.sh usr/share/libubox/
cp /rom/etc/board.d/02_network /rom/etc/board.d/99-default_network etc/board.d/
cp /rom/etc/uci-defaults/11_network-migrate-bridges /rom/etc/uci-defaults/01-houyi-nss-host-first /rom/etc/uci-defaults/99-nss-topology etc/uci-defaults/
cp /rom/etc/config/nss etc/config/
echo jdcloud,re-cs-03 >tmp/sysinfo/board_name
echo 'JDCloud RE-CS-03' >tmp/sysinfo/model
echo 'config defaults' >etc/config/firewall
mkdir -p sys/bus/mdio_bus/drivers/qca8k/90000.mdio-1:11
for f in /bin/config_generate /etc/uci-defaults/11_network-migrate-bridges /etc/uci-defaults/99-nss-topology; do cmp "/rom$f" ".$f" || exit 2;done

cp /rom/etc/uci-defaults/98-nss-offload etc/uci-defaults/
cp /rom/etc/config/nss nss.base
echo 'houyi-uci-regression' >test-only
mkdir -p overlay/etc/config overlay/upper/etc/config sys/class/block/mmcblk0p22 sys/class/net/wan sys/class/net/eth1/dsa
for port in lan1 lan2 lan3;do mkdir -p sys/class/net/$port/lower_eth1;done
touch sys/class/net/eth1/dsa/tagging
printf 'PARTNAME=rootfs_data\n' >sys/class/block/mmcblk0p22/uevent
echo 304674 >sys/class/block/mmcblk0p22/start
echo 262144 >sys/class/block/mmcblk0p22/size
echo '/dev/mmcblk0p22 /overlay ext4 rw,relatime 0 0' >proc/mounts

cp /rom/etc/uci-defaults/14_migrate-dhcp-release etc/uci-defaults/
mkdir -p config tests
cp /rom/etc/uci-defaults/99-zz-houyi-r1-network config/firstboot-network.sh
cp "$here/stock.network" "$here/migration.sh" tests/
chroot "$rootdir" /bin/sh /tests/migration.sh

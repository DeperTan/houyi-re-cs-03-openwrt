#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-only
# Only run on trusted, locally built images. PRoot is not a security sandbox.
set -euo pipefail
here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)
image=$(realpath "${1:?usage: bash tests/offline-r2.sh r2.bin [lan|migration|storage|apps]}")
guest=$(mktemp -d /tmp/houyi-test-XXXXXXXX)
trap 'rm -rf -- "$guest"' EXIT
qemu=$(command -v qemu-aarch64-static)
proot_cmd=$(command -v proot)
umask 022
run_guest() {
    PATH=/usr/sbin:/usr/bin:/sbin:/bin "$proot_cmd" -q "$qemu" -r "$guest/root" -w / "$@"
}
cd "$guest"
fakeroot -- unsquashfs -quiet -no-progress -processors 2 -o 6291456 -d root "$image"
cd root
[ "$(cat etc/openwrt_version)" = r2-06b821c3 ]
# No device passthrough or active services. Fixtures are ordinary files.
: > dev/null
dd if=/dev/zero of=dev/zero bs=2048 count=1 status=none
mkdir -p config tests tmp/sysinfo tmp/.uci tmp/run sys/bus/mdio_bus/drivers/qca8k/90000.mdio-1:11 \
    overlay/etc/config overlay/upper/etc/config sys/class/block/mmcblk0p22 sys/class/net/{wan,eth1/dsa}
for port in lan1 lan2 lan3; do mkdir -p "sys/class/net/$port/lower_eth1"; done
echo jdcloud,re-cs-03 >tmp/sysinfo/board_name
echo 'JDCloud RE-CS-03' >tmp/sysinfo/model
touch sys/class/net/eth1/dsa/tagging
echo PARTNAME=rootfs_data >sys/class/block/mmcblk0p22/uevent
echo 304674 >sys/class/block/mmcblk0p22/start
echo 262144 >sys/class/block/mmcblk0p22/size
echo '/dev/mmcblk0p22 /overlay ext4 rw,relatime 0 0' >proc/mounts
echo houyi-uci-regression >test-only
cp etc/config/nss nss.base
cp etc/init.d/houyi-storage config/houyi-storage.init
cp etc/uci-defaults/99-zz-houyi-r1-network config/firstboot-network.sh
cp "$here"/{stock.network,migration.sh,lan.sh,storage.sh} tests/
mv etc/init.d/network disabled-network
mkdir -p tmp/lock
# Simulate empty bootloader environment instead of trying to read flash.
mv usr/sbin/fw_printenv disabled-fw_printenv
printf '#!/bin/sh\nexit 0\n' >usr/sbin/fw_printenv
chmod +x usr/sbin/fw_printenv
if [[ $# == 1 ]]; then set -- "$1" apps lan migration storage; fi
shift
for suite in "$@"; do
    case "$suite" in
        apps)
            run_guest /usr/bin/ucode -cmodule -o /dev/null /usr/share/ucode/luci/runtime.uc
            run_guest /usr/bin/xray version >"$guest/xray-version"
            grep -q 'Xray 26' "$guest/xray-version"
            run_guest /usr/sbin/smartdns -v >"$guest/smartdns-version" 2>&1
            grep -q 'smartdns 48' "$guest/smartdns-version"
            run_guest /bin/sh -n /usr/sbin/houyi-apps
            run_guest /usr/libexec/package-manager-call list-installed > "$guest/apps.json"
            python3 -I - "$guest/apps.json" <<'PY'
import json, sys
packages = json.load(open(sys.argv[1]))
required = {"luci-app-" + name for name in
            "package-manager acl filemanager ddns watchcat wifischedule smartdns nlbwmon upnp adblock-fast passwall2 openclash tailscale-community".split()}
if not (len(packages) == 329 and required <= {p["name"] for p in packages}):
    sys.exit("Unexpected LuCI package list")
print("PASS LuCI lists 329 packages including all eleven new apps")
PY
            ;;
        lan|storage|migration) run_guest /bin/sh "/tests/$suite.sh" ;;
        *) exit 2 ;;
    esac
done

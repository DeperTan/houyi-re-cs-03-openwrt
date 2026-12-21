#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-only
# Debian amd64, unprivileged user namespaces, qemu-user-static, busybox.
# Use the actual signed cache, APK DB, APK binary and offline setup scripts.
# No network, block devices or firmware writes. The test adapts the physical
# partition predicates only. The separate boot VM exercises the real pivot.
set -euo pipefail
unset LD_LIBRARY_PATH
if [[ ${1:-} != --guest ]]; then
    [[ $# -eq 2 && $(id -u) -ne 0 ]]
    root=$(realpath "$1")
    cache=$(realpath "$2")
    [[ -f $root/usr/sbin/houyi-offline && -f $cache ]]
    d=$(mktemp -d)
    trap 'rm -rf -- "$d"' EXIT
    unshare -Urmpnf --mount-proc --propagation private /bin/bash "$0" --guest "$root" "$cache" "$d"
    exit
fi
[[ $(id -u) -eq 0 && $$ -eq 1 && $# -eq 4 ]]
cd "$4"
[[ -z $(ls -A) ]]
mkdir lower scratch merged
cp -a "$2"/. lower/
cp -a lower/usr/bin/apk lower/usr/bin/apk.real
cp -a lower/bin/busybox lower/bin/busybox.arm
cp "$(command -v qemu-aarch64-static)" lower/bin/arm
cp /bin/busybox lower/bin/busybox
for f in $(ldd /bin/busybox | awk '{for (i=1;i<=NF;i++) if ($i~/^\//) print $i}'); do
    mkdir -p "lower$(dirname "$f")"
    cp -L "$f" "lower$f"
done
printf '#!/bin/sh\nexec /bin/arm /usr/bin/apk.real "$@"\n' >lower/usr/bin/apk
for cmd in bin/lock usr/bin/flock; do
    unlink "lower/$cmd"
    printf '#!/bin/sh\nexec /bin/arm -0 busybox /bin/busybox.arm %s "$@"\n' "${cmd##*/}" >"lower/$cmd"
    chmod +x "lower/$cmd"
done
sed -i '/^ready() {$/,/^}$/c\ready() { [ -f /tmp/p23 ]; }' lower/usr/sbin/houyi-offline
sed -i -e '/^partition() {$/,/^}$/c\partition() { return 0; }' \
    -e '/^system_disk() {$/,/^}$/c\system_disk() { [ -f /tmp/p23 ]; }' lower/usr/sbin/houyi-apps
mkdir -p lower/sys/class/block/mmcblk0p23
echo '7:23' >lower/sys/class/block/mmcblk0p23/dev
mkdir scratch/upper scratch/work
mount -t overlay overlay -o "lowerdir=$PWD/lower,upperdir=$PWD/scratch/upper,workdir=$PWD/scratch/work" merged
mount --bind lower merged/rom
mount -o remount,bind,ro merged/rom
mount --bind scratch merged/overlay
mount -t proc proc merged/proc
mount -t tmpfs tmpfs merged/tmp
for dev in null zero urandom; do
    touch "merged/dev/$dev"
    mount --bind "/dev/$dev" "merged/dev/$dev"
done
mkdir merged/tmp/sysinfo
echo jdcloud,re-cs-03 >merged/tmp/sysinfo/board_name
run() { PATH=/usr/sbin:/usr/bin:/sbin:/bin /usr/sbin/chroot merged /bin/sh /rom/usr/sbin/houyi-offline; }
trap 'tail -n14 merged/tmp/houyi-offline.log || true' ERR
echo partial >scratch/.houyi-r3-apps.tar
run
[[ ! -s merged/tmp/houyi-offline.log ]]
touch merged/tmp/p23
if run; then exit 2; fi
grep -q 'cache size or hash mismatch' merged/tmp/houyi-offline.log
cmp lower/lib/apk/db/installed merged/lib/apk/db/installed
echo 'PASS fallback skips and corrupt cache rejected'
cp "$3" scratch/.houyi-r3-apps.tar
run
grep -qx R3_OFFLINE_OK merged/tmp/houyi-offline.log
test -x scratch/upper/etc/openclash/core/clash_meta
test -s scratch/upper/lib/apk/db/installed
test -s scratch/upper/usr/bin/htop
diff -qr lower/etc/rc.d merged/etc/rc.d
before=$(sha256sum merged/lib/apk/db/installed)
grep -c '^P:' merged/lib/apk/db/installed
echo 'PASS offline install, ARM64 core, APK DB, no new autostarts'
run
grep -qx R3_OFFLINE_ALREADY_INSTALLED merged/tmp/houyi-offline.log
[[ $before == "$(sha256sum merged/lib/apk/db/installed)" ]]
echo 'PASS second invocation does not reinstall'
du -sh scratch/upper

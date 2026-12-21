#!/bin/sh
# SPDX-License-Identifier: GPL-2.0-only
# Runs inside bootvm.py only. Never execute on the host or router.
set -eu
[ "$(cat /lab/guest-only 2>/dev/null)" = houyi-disposable-disks ] || exit 125
[ "$(readlink /proc/self/ns/mnt)" != "$(readlink /proc/1/ns/mnt)" ] || exit 125
phase=$(sed -n 's/.*lab.phase=\([a-z]*\).*/\1/p' /proc/cmdline)
case "$phase" in request|switch|persist|missing) ;; *) exit 125 ;; esac
trap 'echo "FAIL $phase"; cat /proc/self/mounts 2>/dev/null || cat /mnt/proc/self/mounts; dmesg | tail -n 25' EXIT
mount -t tmpfs -o mode=1777 tmpfs /tmp
mkdir -p /tmp/.uci /tmp/lock /tmp/run /tmp/sysinfo
echo jdcloud,re-cs-03 >/tmp/sysinfo/board_name
touch /tmp/.preinit
export PREINIT=1
for i in $(seq 1 10); do
    if [ -b /dev/vda22 ] && { [ "$phase" = missing ] || [ -b /dev/vdb23 ]; }; then break; fi
    sleep 1
done
check_disk() {
    local b=/sys/class/block/$1
    [ -b "/dev/$1" ]
    grep -qx "PARTNAME=$2" "$b/uevent"
    [ "$(cat "$b/start")" = "$3" ]
    [ "$(cat "$b/size")" = "$4" ]
}
check_disk vda22 rootfs_data 304674 262144
if [ "$phase" = missing ]; then
    [ ! -e /dev/vdb ]
else
    check_disk vdb23 plugin 566818 2097152
fi
test -d /sys/class/ubi
[ -s /etc/houyi-r3.cache ]

# Keep p22 and p23 from the real block detect. The other partitions have
# disabled entries only, so no additional disks are needed. Paired SquashFS
# volumes can share an ID, and the running slot is listed as /rom.
placeholder() {
    printf "\nconfig mount\n\toption target '%s'\n\toption uuid '%s'\n\toption enabled '0'\n" "$1" "$2"
}
extra_volumes() {
    placeholder /mnt/mmcblk0p14 aaaaaaaa-00000000-11111111-22222222
    placeholder /mnt/mmcblk0p15 aaaaaaaa-00000000-11111111-22222222
    placeholder /mnt/mmcblk0p16 bbbbbbbb-00000000-11111111-22222222
    placeholder /mnt/mmcblk0p17 bbbbbbbb-00000000-11111111-22222222
    placeholder /rom cccccccc-00000000-11111111-22222222
    placeholder /mnt/mmcblk0p21 dddddddd-00000000-11111111-22222222
    placeholder /mnt/mmcblk0p24 eeeeeeee-1111-2222-3333-000000000024
    printf "\nconfig swap\n\toption device '/dev/mmcblk0p25'\n\toption enabled '0'\n"
    placeholder /mnt/mmcblk0p26 ffffffff-1111-2222-3333-000000000026
}
check_cache() {
    local file=/overlay/.houyi-r3-apps.tar digest
    [ -f "$file" ] && [ ! -L "$file" ] || exit 82
    cmp /rom/lab/fixture.tar "$file"
    digest=$(sha256sum < "$file" | cut -d' ' -f1)
    [ "$(cat /rom/etc/houyi-r3.cache)" = "$digest $(stat -c %s "$file")" ]
    [ ! -e /overlay/upper/.houyi-r3-apps.tar ]
    echo "PASS $phase verified offline cache on $expected"
}

# Leave mount and pivot entirely to the target fstools binary. Its exit
# status alone does not tell us whether mount_overlay actually worked.
case "$phase" in
    request|missing) expected=vda22 ;;
    switch|persist) expected=vdb23 ;;
esac
if [ "$phase" != request ]; then
    echo "Running guest migration hook ($phase)"
    /usr/sbin/houyi-extroot migrate
    awk '$1=="/dev/vda22" || $1=="/dev/vdb23" {exit 1}' /proc/self/mounts
fi
echo "Running ARM64 mount_root ($phase)"
/sbin/mount_root start ""
cd /
number=$(cat "/sys/class/block/$expected/dev")
awk -v n="$number" '
    $5=="/" && / - overlay / {root++; print}
    $5=="/overlay" && $3==n && $4=="/" && $6~/^rw(,|$)/ && / - ext4 / {disk++; print}
    $5=="/rom" && / - tmpfs / {rom++}
    END {exit !(root==1 && disk==1 && rom==1)}
' /proc/self/mountinfo
echo "PASS $phase real overlay pivot on $expected"
unset PREINIT
rm -f /tmp/.preinit

if [ "$phase" = request ]; then
    # Feed the actual r3 probe the target's auto-generated fstab.
    block detect | sed "s/delay_root.*$/delay_root '1'/" >/etc/config/fstab
    extra_volumes >>/etc/config/fstab
    cp /etc/config/fstab /etc/original-fstab
    cp /rom/lab/fixture.tar /overlay/.houyi-r3-apps.tar
    check_cache
    printf "config interface 'lan'\n\toption proto 'static'\n\toption device 'br-lan'\n" >/etc/config/network
    printf 'from-p22\n' >/etc/config/probe
    chmod 640 /etc/config/probe
    ln /etc/config/probe /etc/config/hard
    ln -s probe /etc/config/link
    setfattr -n user.probe -v preserved /etc/config/probe
    /rom/usr/sbin/houyi-extroot probe
    [ -s /tmp/.houyi-p23-checked ]
    /sbin/mount_root done
    [ "$(readlink /overlay/.fs_state)" = 2 ]
    oldid=$(block info /dev/vda22 | cut -d'"' -f2)
    newid=$(block info /dev/vdb23 | cut -d'"' -f2)
    [ "${#oldid}" = 36 ] && [ "${#newid}" = 36 ] && [ "$oldid" != "$newid" ] || exit 81
    /rom/usr/sbin/houyi-extroot commit
    [ -f /tmp/automatic-reboot ]
    [ "$(cat /overlay/.houyi-extroot-request)" = "$oldid $newid" ]
    echo 'PASS p22 ready, auto-migration request and reboot scheduled'
else
    [ "$(readlink /overlay/.fs_state)" = 2 ]
    [ ! -e /overlay/.houyi-extroot-request ]
    # The missing phase verifies that the original remained on p22, even
    # after booting twice on p23. No package installer runs in this guest.
    check_cache
    [ "$(cat /etc/config/link)" = from-p22 ]
    [ "$(stat -c '%a:%h' /etc/config/probe)" = 640:2 ]
    [ "$(stat -c %i /etc/config/probe)" = "$(stat -c %i /etc/config/hard)" ]
    [ "$(getfattr --absolute-names --only-values -n user.probe /etc/config/probe)" = preserved ]
    case "$phase" in
        switch)
            [ ! -e /p23-only ]
            /rom/usr/sbin/houyi-extroot probe
            [ ! -e /tmp/.houyi-p23-checked ]
            echo written-on-p23 >/p23-only
            [ "$(cat /overlay/upper/p23-only)" = written-on-p23 ]
            echo 'PASS cloned configuration and write through the p23 overlay' ;;
        persist)
            [ "$(cat /p23-only)" = written-on-p23 ]
            echo 'PASS p23-only write survived a new boot' ;;
        missing)
            [ ! -e /p23-only ]
            [ -f /overlay/.houyi-extroot-used ]
            echo fallback >/p22-only
            [ "$(cat /overlay/upper/p22-only)" = fallback ]
            echo 'PASS no external disk, fstools fell back to intact writable p22' ;;
    esac
    /sbin/mount_root done
fi
# The selector is appended after the original entries during migration.
head -c "$(stat -c %s /etc/original-fstab)" /etc/config/fstab >/tmp/fstab-prefix
cmp /etc/original-fstab /tmp/fstab-prefix
echo "PASS $phase disabled SquashFS and swap entries retained"
df -k /overlay | tail -n 1
sync
trap - EXIT

#!/bin/sh
# SPDX-License-Identifier: GPL-2.0-only
# Run exclusively under vm.py. The host never mounts a device.
set -eu
[ "$(cat /lab/guest-only 2>/dev/null)" = houyi-disposable-disks ] || exit 125
export PATH=/sbin:/bin:/usr/bin:/usr/sbin
. /lab/transaction.sh
umask 077
from=/tmp/overlay
to=/tmp/plugin
stop=$(cat /lab/case)
core_hash=$(printf 'fixture only\n' | sha256sum | cut -d' ' -f1)
if [ "${1:-}" = stage ]; then
    oldid=$2; newid=$3
    stage_and_select
    exit 0
fi
no_extroot() {
    result=0
    PREINIT=1 block extroot || result=$?
    case "$result" in
        254|255|1|2) echo "PASS block extroot declined, rc=$result" ;;
        *) echo "Unexpected extroot status $result"; exit 84 ;;
    esac
    if grep -q ' /tmp/extroot/overlay ' /proc/self/mounts; then exit 85; fi
}
phase=$(cat /tmp/phase)
if [ "$stop" = cycle ] && [ "$phase" != request ]; then
    mkdir -p /merged /lower /tmp/extroot "$from" "$to"
    mount -t ext4 /dev/vda "$from"
    [ "$(readlink "$from/.fs_state")" = 2 ]
    if [ "$phase" = switch ]; then
        oldid=$(block info /dev/vda | cut -d'"' -f2)
        newid=$(block info /dev/vdb | cut -d'"' -f2)
        mount -t ext4 /dev/vdb "$to"
        /bin/sh /guest.sh stage "$oldid" "$newid"
    fi
    [ -f "$from/.houyi-extroot-used" ]
    absent "$from/.houyi-extroot-request"
    if [ "$phase" = missing ]; then
        [ ! -b /dev/vdb ]
        no_extroot
        d="$from"
    else
        PREINIT=1 block extroot
        d=/tmp/extroot/overlay
        grep -q "^/dev/vdb $d ext4 rw" /proc/self/mounts
    fi
    mount -t overlay overlay -o "lowerdir=/lower,upperdir=$d/upper,workdir=$d/work" /merged
    [ "$(cat /merged/etc/config/probe)" = preserve ]
    case "$phase" in
        switch)
            echo 'written-to-plugin' >/merged/newfile
            echo 'PASS selected p23 and wrote through merged root' ;;
        persist)
            [ "$(cat /merged/newfile)" = written-to-plugin ]
            echo 'PASS guest powered off and p23 file persisted without migrating again' ;;
        missing)
            absent /merged/newfile
            echo 'PASS no p23 disk attached, internal p22 remains usable' ;;
        *) exit 88 ;;
    esac
    df -k /merged | tail -n1
    sync
    umount /merged
    [ "$phase" = missing ] || umount "$d"
    umount "$from"
    exit 0
fi
[ "$(cat /sys/block/vda/size)" = 262144 ]
[ "$(cat /sys/block/vdb/size)" = 2097152 ]
mkdir -p /overlay /tmp/extroot "$from" "$to" /lower/tags /merged /etc/config
printf 'old\n' >/lower/whiteout
printf 'obsolete\n' >/lower/tags/old
oldid=$(block info /dev/vda | cut -d'"' -f2)
newid=$(block info /dev/vdb | cut -d'"' -f2)
test "${#oldid}" = 36 && test "${#newid}" = 36
mount -t ext4 /dev/vda /overlay
mkdir -p /overlay/upper/etc/config /overlay/work /overlay/upper/etc/openclash/core
: >/overlay/upper/etc/openclash/core/clash_meta
ln -s 2 /overlay/.fs_state
# Reproduce OpenWrt block detect, including its disabled /overlay entry.
block detect >/overlay/upper/etc/config/fstab
cfg=/overlay/upper/etc/config
cp "$cfg/fstab" /tmp/original
printf "config interface 'lan'\n option proto 'static'\n option device 'br-lan'\n" >"$cfg/network"
printf 'preserve\n' >"$cfg/probe"
chmod 640 "$cfg/probe"
chown 17:19 "$cfg/probe"
ln "$cfg/probe" "$cfg/hard"
ln -s probe "$cfg/link"
mkdir /overlay/upper/tags
setfattr -n trusted.overlay.opaque -v y /overlay/upper/tags
setfattr -n user.probe -v verify "$cfg/probe"
mknod /overlay/upper/whiteout c 0 0
printf '%s\n' "$newid" > /overlay/.houyi-extroot-request
sync
umount /overlay
if [ "$phase" = request ]; then
    echo 'PASS p22 request written for next boot'
    exit 0
fi
mount -t ext4 /dev/vda "$from"
mount -t ext4 /dev/vdb "$to"
cfg=$from/upper/etc/config
echo "CASE $stop"
if [ "$stop" = normal ]; then
    source_ready
    echo 'PASS disabled placeholders from block detect'
    reject() {
        if allow_table "$oldid" "$newid" /mnt/vdb < /tmp/bad; then echo "incorrect acceptance $1"; exit 1; fi
        echo "PASS rejected $1"
    }
    sed "s|'/overlay'|'/custom'|" /tmp/input.uci >/tmp/bad; reject custom-internal
    sed "s|'/mnt/vdb'|'/myapps'|" /tmp/input.uci >/tmp/bad; reject custom-plugin
    sed "s|enabled='0'|enabled='1'|g" /tmp/input.uci >/tmp/bad; reject enabled
    sed "s|anon_mount='0'|anon_mount='1'|" /tmp/input.uci >/tmp/bad; reject anonymous
    sed "s|'/mnt/vdb'|'/overlay'|" /tmp/input.uci >/tmp/bad; reject competing-overlay
    if allow_table "$oldid" "$oldid" /mnt/vdb </tmp/input.uci; then exit 8; fi
    echo 'PASS duplicate UUID rejected'
    mv "$from/.fs_state" "$from/.save"
    if source_ready; then exit 9; fi
    mv "$from/.save" "$from/.fs_state"
    echo 'PASS missing READY state rejected'
    for item in unrelated upper work .extroot-uuid .houyi-preparing; do
        echo preserve >"$to/$item"
        if eligible_target; then exit 10; fi
        [ "$(cat "$to/$item")" = preserve ]
        mv "$to/$item" "/tmp/rejected-$item"
    done
    echo 'PASS occupied targets rejected'
    ln -s /tmp "$to/.houyi-apps-v1"
    if eligible_target; then exit 11; fi
    mv "$to/.houyi-apps-v1" /tmp/rejected-symlink
    echo 'PASS symbolic link rejected'
    mkdir "$to/.houyi-apps-v1"
    echo wrong >"$to/.houyi-apps-v1/clash_meta"
    chmod 755 "$to/.houyi-apps-v1/clash_meta"
    if eligible_target; then exit 12; fi
    echo 'PASS unknown core rejected'
    echo 'fixture only' >"$to/.houyi-apps-v1/clash_meta"
fi
if [ "$stop" = stock ]; then
    # Public shape only. All names specific to a unit and all file contents
    # are synthetic. Nothing here is taken from a live device.
    mkdir -p "$to/etc/init.d" "$to/etc/config" "$to/jdcbox" "$to/jd-firmware"
    : >"$to/etc/config/00000000000000000000000000000000"
    for name in joylink_info joylink_pin wan_net_flow joylink_backup \
            etc/init.d/jdc_snake etc/rate_val etc/aiec_config.flag; do
        printf 'synthetic %s\n' "$name" >"$to/$name"
    done
    chmod 600 "$to/joylink_backup"
    chmod 755 "$to/etc/init.d/jdc_snake"
    digest_files "$to" >/tmp/stock.sum
    eligible_target
    touch "$to/etc/config/fstab"
    if eligible_target; then exit 13; fi
    mv "$to/etc/config/fstab" /tmp/rejected-fstab
    ln -s /tmp "$to/etc/config/custom"
    if eligible_target; then exit 14; fi
    mv "$to/etc/config/custom" /tmp/rejected-link
    echo 'PASS stock structure recognized, extra fstab and link refused'
fi
rc=0
/bin/sh /guest.sh stage "$oldid" "$newid" || rc=$?
case "$stop:$rc" in
    copy:41) umount "$to" ;;
    select:42|normal:0|empty:0|stock:0) ;;
    *) echo "unexpected stage outcome $stop:$rc"; exit 80 ;;
esac
[ -f "$from/.houyi-extroot-used" ] && absent "$from/.houyi-extroot-request" || exit 81
sync
umount "$from"
mount -t ext4 /dev/vda "$from"
[ "$(readlink "$from/.fs_state")" = 2 ]
verify_overlay() {
    local disk=$1
    mount -t overlay overlay -o "lowerdir=/lower,upperdir=$disk/upper,workdir=$disk/work" /merged
    absent /merged/whiteout
    absent /merged/tags/old
    [ "$(cat /merged/etc/config/link)" = preserve ]
    [ "$(stat -c '%a:%u:%g:%h' /merged/etc/config/probe)" = 640:17:19:2 ]
    [ "$(stat -c %i /merged/etc/config/probe)" = "$(stat -c %i /merged/etc/config/hard)" ]
    [ "$(getfattr --absolute-names --only-values -n user.probe /merged/etc/config/probe)" = verify ]
    echo "PASS merged overlay files, permissions, links, whiteout and opaque directory"
}
case "$stop" in
    copy|select)
        cmp "$cfg/fstab" /tmp/original
        no_extroot
        verify_overlay "$from"
        echo "PASS interrupted at $stop, p22 retained, request consumed"
        umount /merged
        umount "$from"
        exit 0 ;;
esac
PREINIT=1 block extroot
d=/tmp/extroot/overlay
grep -q "^/dev/vdb $d ext4 rw" /proc/self/mounts
cmp "$cfg/fstab" "$d/upper/etc/config/fstab"
cmp "$cfg/network" "$d/upper/etc/config/network"
verify_overlay "$d"
if [ "$stop" = normal ]; then
    [ -x /merged/etc/openclash/core/clash_meta ]
    cmp /merged/etc/openclash/core/clash_meta "$d/.houyi-apps-v1/clash_meta"
    [ ! -s "$from/upper/etc/openclash/core/clash_meta" ]
    echo 'PASS separate core imported, originals untouched'
fi
if [ "$stop" = stock ]; then
    (cd "$d" && sha256sum -c /tmp/stock.sum >/dev/null)
    absent /merged/etc/init.d/jdc_snake
    absent /merged/joylink_info
    echo 'PASS stock files retained outside merged tree'
fi
df -k /merged | tail -n1
echo 'after-migration' >/merged/persistent
sync
umount /merged
umount "$d"
PREINIT=1 block extroot
verify_overlay "$d"
[ "$(cat /merged/persistent)" = after-migration ]
echo 'PASS persisted after second mount'
umount /merged
umount "$d"
# Change only the test UUID in the disposable internal disk to emulate
# a device that is no longer present. Keep the real block extroot code.
sed -i "s/$newid/aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa/g;s/delay_root.*$/delay_root '1'/" "$cfg/fstab"
no_extroot
verify_overlay "$from"
absent /merged/persistent
echo 'PASS missing UUID refused and p22 backup mounted'
umount /merged
umount "$from"

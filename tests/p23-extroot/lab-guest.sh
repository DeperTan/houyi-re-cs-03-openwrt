#!/bin/sh
# SPDX-License-Identifier: GPL-2.0-only
# Only run via isolated.c. Nothing is pivoted or rebooted. All three mounts
# here are disposable. Native mount_root fallback is tested in bootvm.py.
set -eu
[ "$$" = 1 ] && [ ! -e /sbin/reboot ] && [ ! -e /sbin/mount_root ] || exit 125
[ -r /lab/scenario ] && [ ! -e /dev/mmcblk0 ] && [ ! -e /etc/config ] || exit 125
scenario=$(cat /lab/scenario)
case "$scenario" in copy_error|migrate) ;; *) exit 125 ;; esac
export SRC="$1" DST="$2"
loops() {
    case "$1" in /dev/loop[0-9]*) ;; *) return 1 ;; esac
    [ -b "$1" ] && [ "$(cat "/sys/class/block/${1##*/}/size")" = "$2" ] &&
        grep -q '^7:' "/sys/class/block/${1##*/}/dev"
}
loops "$SRC" 262144 || exit 125
loops "$DST" 2097152 || exit 125
step=prepare
trap 'echo "FAIL $scenario at $step" >&2' EXIT
mkdir -p /tmp/.uci /tmp/lock /tmp/run /tmp/sysinfo /etc/init.d /overlay /lower /merged
echo jdcloud,re-cs-03 >/tmp/sysinfo/board_name
ln -s /proc/mounts /etc/mtab
ln -s / /rom
ln -s /overlay/upper/etc/config /etc/config
cp /lab/houyi-storage /etc/init.d/houyi-storage
# Adapt device identity, loop inventory, LAN readiness and reboot only.
# Run the current ROM's probe, commit, clone and selector publication logic.
sed '
    s@^    src=/dev/mmcblk0p22$@    src=$SRC@
    s@^    dst=/dev/mmcblk0p23$@    dst=$DST@
    /^layout() {$/,/^}$/c\
layout() { [ "$src" = "$SRC" ] \&\& [ "$dst" = "$DST" ]; }
    s@^    block info >@    { block info "$src"; block info "$dst"; } >@
    s@^        up=$(ubus .*@        up=true@
    s@/sys/class/net/br-lan@/sys/class/net/lo@
    s@^    /sbin/reboot$@    touch /tmp/reboot-requested@
' /usr/sbin/houyi-extroot >/tmp/run.sh
grep -q 'src=$SRC' /tmp/run.sh
grep -q 'dst=$DST' /tmp/run.sh
grep -q '/tmp/reboot-requested' /tmp/run.sh
run() { /bin/sh /tmp/run.sh "$1"; }
migrate() { PREINIT=1 /bin/sh /tmp/run.sh migrate; }
disk() { mount -t ext4 -o rw,noatime,nosuid,nodev,noexec "$1" "$2"; }
view() { mount -t overlay -o lowerdir=/lower,upperdir=/overlay/upper,workdir=/overlay/work overlay /merged; }
assert_unmounted() {
    awk -v a="$SRC" -v b="$DST" '$1==a || $1==b {exit 1}' /proc/mounts
}
expect_failure() {
    if "$@"; then echo "Unexpected success ($step)" >&2; exit 1; fi
}
old=$(block info "$SRC" | cut -d '"' -f2)
new=$(block info "$DST" | cut -d '"' -f2)
[ "${#old}" = 36 ] && [ "${#new}" = 36 ] && [ "$old" != "$new" ] || exit 125
echo lower >/lower/hidden
disk "$SRC" /overlay
ln -s 2 /overlay/.fs_state
mkdir /overlay/work /overlay/upper
view
mkdir -p /merged/etc/config
cat >/merged/etc/config/fstab <<EOF
config global
    option anon_mount '0'
config mount
    option target '/overlay'
    option uuid '$old'
    option enabled '0'
config mount
    option target '/mnt/${DST##*/}'
    option uuid '$new'
    option enabled '0'
EOF
printf "config interface 'lan'\n\toption proto 'static'\n\toption device 'br-lan'\n" >/merged/etc/config/network
echo from-p22 >/merged/test
ln /merged/test /merged/hard
ln -s test /merged/link
rm /merged/hidden
umount /merged
cp /etc/config/fstab /tmp/initial
step=unknown-file
disk "$DST" /mnt
echo protected >/mnt/keep
umount /mnt
expect_failure run probe
[ ! -e /tmp/.houyi-p23-checked ]
disk "$DST" /mnt
[ "$(cat /mnt/keep)" = protected ]
rm /mnt/keep
umount /mnt
echo 'PASS unknown file refused, preserved'
step=probe
run probe
[ "$(cat /tmp/.houyi-p23-checked)" = "$old $new" ]
step=commit
run commit
[ -f /tmp/reboot-requested ]
[ "$(cat /overlay/.houyi-extroot-request)" = "$old $new" ]
rm /tmp/.houyi-p23-checked
if [ "$scenario" = copy_error ]; then
    # Force clone verification to fail after the one-shot request is consumed.
    ln /overlay/upper/test /overlay/external-link
fi
umount /overlay
echo 'PASS probe, request, simulated LAN and reboot notification'
step=target-changed
disk "$DST" /mnt
echo new-owner >/mnt/keep
umount /mnt
expect_failure migrate
assert_unmounted
disk "$SRC" /overlay
cmp /tmp/initial /etc/config/fstab
[ -f /overlay/.houyi-extroot-request ]
umount /overlay
disk "$DST" /mnt
[ "$(cat /mnt/keep)" = new-owner ]
[ ! -e /mnt/upper ]
rm /mnt/keep
umount /mnt
echo 'PASS changed destination refused before consuming request'
if [ "$scenario" = copy_error ]; then
    step=copy-error
    expect_failure migrate
    assert_unmounted
    disk "$DST" /mnt
    [ -d /mnt/.houyi-preparing ]
    [ ! -e /mnt/upper ]
    umount /mnt
    step=no-retry
    migrate
    assert_unmounted
    disk "$SRC" /overlay
    cmp /tmp/initial /etc/config/fstab
    [ -f /overlay/.houyi-extroot-used ]
    [ ! -e /overlay/.houyi-extroot-request ]
    expect_failure run probe
    [ ! -e /tmp/.houyi-p23-checked ]
    view
    [ "$(cat /merged/link)" = from-p22 ]
    echo retained >/merged/fallback
    [ "$(cat /overlay/upper/fallback)" = retained ]
    umount /merged
    umount /overlay
    echo 'PASS failure during clone, original selector unchanged, p22 writable, no retry'
else
    step=migrate
    migrate
    assert_unmounted
    disk "$SRC" /overlay
    [ "$(uci -q get fstab.houyi_nss_extroot.uuid)" = "$new" ]
    [ -f /overlay/.houyi-extroot-used ]
    cp /etc/config/fstab /tmp/selector
    umount /overlay
    step=verify
    disk "$DST" /overlay
    cmp /etc/config/fstab /tmp/selector
    [ "$(readlink /overlay/.fs_state)" = 2 ]
    ls -i /overlay/upper/test /overlay/upper/hard | awk '
        NR==1 {ino=$1}
        NR==2 && $1==ino && ino+0>0 {ok=1}
        END {exit !(NR==2 && ok)}'
    [ "$(readlink /overlay/upper/link)" = test ]
    view
    [ ! -e /merged/hidden ]
    [ "$(cat /merged/link)" = from-p22 ]
    echo on-p23 >/merged/only
    umount /merged
    run probe
    [ ! -e /tmp/.houyi-p23-checked ]
    df -k /overlay | tail -n 1
    umount /overlay
    step=persist
    migrate
    assert_unmounted
    disk "$DST" /overlay
    view
    [ "$(cat /merged/only)" = on-p23 ]
    umount /merged
    umount /overlay
    disk "$SRC" /overlay
    [ ! -e /overlay/upper/only ]
    [ "$(cat /overlay/upper/test)" = from-p22 ]
    umount /overlay
    echo 'PASS migration, selector, links, whiteout, p23-only write, remount, p22 retained'
fi
assert_unmounted
trap - EXIT

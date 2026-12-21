#!/bin/sh
# SPDX-License-Identifier: GPL-2.0-only
# Run with "sh tests/storage.sh". All devices and files are fixtures.
set -eu
base=$(CDPATH= cd "$(dirname "$0")/.." && pwd)
. "$base/config/houyi-storage.init"
[ "$START" = 15 ]
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
storage_root="$scratch/root"
dev="$storage_root$storage_device"
target="$storage_root$storage_target"
sys="$storage_root/sys/class/block/mmcblk0p26"
etc="$storage_root/etc/config"
mounts="$storage_root/proc/self/mountinfo"
uuid=01234567-89ab-cdef-0123-456789abcdef
calls="$scratch/mount.calls"

# Mock every command which would touch router state, even on a host
# that happens to have the OpenWrt utilities installed.
storage_block() { [ "$1" = "$dev" ] && [ -f "$1" ] && [ ! -L "$1" ]; }
logger() { :; }
uci() {
    case "$*" in
        '-q get houyi.storage.mode') cat "$etc/houyi" ;;
        '-q show fstab') [ "$scenario" != bad-uci ] && cat "$etc/fstab" ;;
        *) exit 90 ;;
    esac
}
block() {
    [ "$*" = "info $dev" ] && printf '%s\n' "$probe"
}
mount() {
    printf '%s\n' "$*" >>"$calls"
    [ "$scenario" != fail ] || return 1
    printf '12 10 179:26 / %s ro - ext4 %s ro\n' "$storage_target" "$storage_device" >>"$mounts"
}
if ! command -v hexdump >/dev/null; then
    # Git Bash has od, while the firmware ships BusyBox hexdump.
    hexdump() {
        [ "$*" = "-v -s 1080 -n 180 -e 1/1 \"%u \" $dev" ] || return 91
        od -An -v -tu1 -j1080 -N180 "$dev" 2>/dev/null | tr '\n' ' '
    }
fi

put_byte() {
    printf '%b' "$2" | dd of="$dev" bs=1 seek="$((1024 + $1))" conv=notrunc 2>/dev/null
}
fixture() {
    rm -rf "$storage_root"
    mkdir -p "$storage_root/tmp/sysinfo" "$sys/holders" "$etc" \
        "$storage_root/dev" "$storage_root/proc/self" "$storage_root/srv"
    : >"$calls"
    echo 'jdcloud,re-cs-03' >"$storage_root/tmp/sysinfo/board_name"
    echo PARTNAME=storage >"$sys/uevent"
    echo 26 >"$sys/partition"
    echo 3974690 >"$sys/start"
    echo 115808701 >"$sys/size"
    echo 179:26 >"$sys/dev"
    echo '10 1 179:23 / /overlay rw - ext4 /dev/mmcblk0p23 rw' >"$mounts"
    echo 'Filename Type Size Used Priority' >"$storage_root/proc/swaps"
    dd if=/dev/zero of="$dev" bs=2048 count=1 2>/dev/null
    put_byte 56 '\0123\0357\0001\0000'
    probe="/dev/mmcblk0p26: UUID=\"$uuid\" LABEL=\"houyi-data\" VERSION=\"1.0\" TYPE=\"ext4\""
    cat >"$etc/fstab" <<EOF
fstab.@global[0]=global
fstab.@global[0].anon_mount='0'
fstab.@mount[0]=mount
fstab.@mount[0].target='/overlay'
fstab.@mount[0].device='/dev/mmcblk0p23'
fstab.@mount[0].enabled='1'
fstab.@mount[1]=mount
fstab.@mount[1].target='/mnt/mmcblk0p26'
fstab.@mount[1].uuid='$uuid'
fstab.@mount[1].enabled='0'
EOF
}

exercise() {
    scenario=$1
    fixture
    expected=skip
    case "$scenario" in
        stock) expected=ro ;;
        no-fstab) rm "$etc/fstab"; expected=ro ;;
        no-label) probe="/dev/mmcblk0p26: UUID=\"$uuid\" TYPE=\"ext4\""; expected=ro ;;
        ro|rw) echo "$scenario" >"$etc/houyi"; expected=$scenario ;;
        off|invalid) echo "$scenario" >"$etc/houyi" ;;
        board) echo jdcloud,other >"$storage_root/tmp/sysinfo/board_name" ;;
        name) echo PARTNAME=rootfs_data >"$sys/uevent" ;;
        number) echo 25 >"$sys/partition" ;;
        offset) echo 3974689 >"$sys/start" ;;
        size) echo 115808700 >"$sys/size" ;;
        missing) rm "$dev" ;;
        holder) touch "$sys/holders/dm-0" ;;
        swapped) echo '/dev/mmcblk0p26 partition 100 0 -1' >>"$storage_root/proc/swaps" ;;
        mounted) echo '12 10 179:26 / /data rw - ext4 /dev/root rw' >>"$mounts" ;;
        busy) echo '12 10 0:19 / /srv/houyi-data rw - tmpfs tmpfs rw' >>"$mounts" ;;
        hidden) mkdir "$target"; touch "$target/.keep" ;;
        symlink) ln -s "$storage_root/dev" "$target" ;;
        parent-link) rmdir "$storage_root/srv"; ln -s "$storage_root/dev" "$storage_root/srv" ;;
        bad-uci) : ;;
        custom) echo "fstab.@mount[1].options='noauto'" >>"$etc/fstab" ;;
        uuid|device|label|target)
            echo 'fstab.user=mount' >>"$etc/fstab"
            case "$scenario" in
                uuid) value=$uuid ;;
                device) value=$storage_device ;;
                label) value=houyi-data ;;
                target) value=$storage_target/ ;;
            esac
            echo "fstab.user.$scenario='$value'" >>"$etc/fstab" ;;
        unformatted) probe='' ;;
        wrongfs) probe="/dev/mmcblk0p26: UUID=\"$uuid\" TYPE=\"f2fs\"" ;;
        short) : >"$dev" ;;
        magic) put_byte 56 '\0000' ;;
        dirty) put_byte 58 '\0000' ;;
        errors) put_byte 58 '\0003' ;;
        replay) put_byte 96 '\0106' ;;
        orphan) put_byte 232 '\0001' ;;
        pending) put_byte 102 '\0001' ;;
        rw-dirty) echo rw >"$etc/houyi"; put_byte 96 '\0004' ;;
        readonly) echo rw >"$etc/houyi"; put_byte 101 '\0020' ;;
        fail) expected=fail ;;
        *) exit 2 ;;
    esac
    [ ! -e "$dev" ] || cp "$dev" "$scratch/original"
    [ ! -e "$etc/fstab" ] || cp "$etc/fstab" "$scratch/fstab"
    rc=0
    start || rc=$?
    if [ "$expected" = fail ]; then
        [ "$rc" = 1 ]
    else
        [ "$rc" = 0 ]
        [ "$expected" = skip ] || [ -s "$calls" ]
        start # Idempotent after a successful mount, skipped cases stay skipped.
    fi
    case "$expected" in
        skip) [ ! -s "$calls" ] ;;
        *)
            opts=ro,noload,nodev,nosuid,noexec
            [ "$expected" != rw ] || opts=rw,nodev,nosuid,noexec,noatime
            [ "$(cat "$calls")" = "-t ext4 -o $opts $dev $target" ] ;;
    esac
    [ ! -e "$dev" ] || cmp "$dev" "$scratch/original"
    [ ! -e "$etc/fstab" ] || cmp "$etc/fstab" "$scratch/fstab"
}

n=0
cases='stock no-fstab no-label ro rw off invalid board name number offset size missing
holder swapped mounted busy hidden bad-uci custom uuid device label target unformatted
wrongfs short magic dirty errors replay orphan pending rw-dirty readonly fail'
# Some Windows shells implement ln -s as a copy.
if ln -s "$scratch/root" "$scratch/link" 2>/dev/null && [ -L "$scratch/link" ]; then
    cases="$cases symlink parent-link"
fi
for scenario in $cases; do
    echo "testing $scenario"
    exercise "$scenario"
    n=$((n + 1))
done
echo "PASS $n storage cases"

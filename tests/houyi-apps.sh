#!/bin/sh
# SPDX-License-Identifier: GPL-2.0-only
# sh tests/houyi-apps.sh -- ordinary files only. All mount operations, device
# probes, locking and UCI are mocked. Never source or run a host init script.
set -eu
base=$(CDPATH= cd "$(dirname "$0")/.." && pwd)
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
sed '/^main "\$@"$/d' "$base/config/houyi-apps.sh" >"$scratch/lib"
. "$scratch/lib"

printf '#!/bin/false\nfake core for regression tests\n' >"$scratch/raw"
gzip -c <"$scratch/raw" >"$scratch/gzip"
GZ_SIZE=$(wc -c <"$scratch/gzip")
BIN_SIZE=$(wc -c <"$scratch/raw")
GZ_HASH=$(sha256sum <"$scratch/gzip" | cut -d ' ' -f1)
BIN_HASH=$(sha256sum <"$scratch/raw" | cut -d ' ' -f1)
fixture_uuid=11111111-2222-3333-4444-555555555555
if ! command -v hexdump >/dev/null; then
    hexdump() { od -An -v -tu1 -j1080 -N180 "$dev" | tr '\n' ' '; }
fi
flock() { [ "$*" = '-n 9' ]; }
sync() { :; }
uci() {
    [ "$1 $2 $4 $5" = '-q -c show fstab' ] || return 1
    cat "$3/fstab"
}
block() {
    [ "$*" = "info $ROOT/dev/mmcblk0p23" ] || return 1
    extra=
    [ ! -d "$ROOT/empty" ] || extra=' MOUNT="/mnt/houyi-apps/p23"'
    printf '/dev/mmcblk0p23: UUID="%s" LABEL="data" VERSION="1.0"%s TYPE="%s"\n' \
        "$fixture_uuid" "$extra" "$fs_type"
}
# The host uid and Windows permissions are unrelated to an OpenWrt rootfs.
ls() {
    if [ "$1" != -ldn ]; then command ls "$@"; return; fi
    if [ -d "$2" ]; then echo 'drwx------ 2 0 0 fixture'
    elif [ "$scenario" = insecure ]; then echo '-rw-r--r-- 1 123 123 fixture'
    else echo '-rw------- 1 0 0 fixture'; fi
}
mount() {
    echo "mount $*" >>"$ROOT/log"
    [ "$volume" = "$ROOT/mnt/houyi-apps/p23" ] || exit 80
    if [ "$1" = -o ]; then
        [ "$2" = bind ] && [ "$3" = "$volume/.houyi-apps-v1/clash_meta" ] &&
            [ "$4" = "$out" ] && [ ! -s "$4" ] || exit 81
        [ "$scenario" != bindfail ] || return 1
        cp "$3" "$4" || exit 82
        echo '12 1 179:23 /.houyi-apps-v1/clash_meta /etc/openclash/core/clash_meta ro,nosuid,nodev - ext4 /dev/mmcblk0p23 ro' >>"$mounts"
        return
    fi
    [ "$1 $2 $3" = '-t ext4 -o' ] && [ "$5" = "$ROOT/dev/mmcblk0p23" ] &&
        [ "$6" = "$volume" ] || exit 83
    case "$4" in
        ro,noload,nodev,nosuid) flags=ro,nosuid,nodev; mode=ro ;;
        rw,nodev,nosuid,noexec,noatime)
            [ "$scenario" != rwfail ] || return 1
            flags=rw,nosuid,nodev,noexec; mode=rw ;;
        *) exit 84 ;;
    esac
    mv "$volume" "$ROOT/empty" && mv "$ROOT/disk" "$volume" || exit 85
    echo "11 1 179:23 / /mnt/houyi-apps/p23 $flags - ext4 /dev/mmcblk0p23 $mode" >>"$mounts"
}
umount() {
    echo "umount $*" >>"$ROOT/log"
    [ "$1" = "$ROOT/mnt/houyi-apps/p23" ] || exit 86
    mv "$1" "$ROOT/disk" && mv "$ROOT/empty" "$1" || exit 87
    sed '/^11 /d' "$mounts" >"$ROOT/new"
    mv "$ROOT/new" "$mounts"
}

fixture() {
    scenario=$1
    echo "testing $scenario"
    ROOT="$scratch/root-$scenario"
    sys="$ROOT/sys/class/block"
    mounts="$ROOT/proc/self/mountinfo"
    out="$ROOT/etc/openclash/core/clash_meta"
    vol="$ROOT/mnt/houyi-apps/p23"
    flag="$ROOT/tmp/.houyi-apps-mount"
    fstab="$ROOT/etc/config/fstab"
    fs_type=ext4
    mkdir -p "$ROOT/dev" "$ROOT/mnt" "$ROOT/tmp/sysinfo" "$ROOT/etc/init.d" \
        "$ROOT/etc/config" "$ROOT/proc/self" "$ROOT/disk"
    echo jdcloud,re-cs-03 >"$ROOT/tmp/sysinfo/board_name"
    echo preserved >"$ROOT/disk/data"
    : >"$ROOT/log"
    echo '2 1 0:1 / /tmp rw,nodev - tmpfs tmpfs rw' >"$mounts"
    echo "3 1 179:$2 / /$3 rw,relatime - ext4 /dev/mmcblk0p$2 rw" >>"$mounts"
    for part in 22 23; do
        b="$sys/mmcblk0p$part"
        mkdir -p "$b/holders"
        echo "$part" >"$b/partition"
        echo "179:$part" >"$b/dev"
        if [ "$part" = 22 ]; then
            echo PARTNAME=rootfs_data >"$b/uevent"
            echo 304674 >"$b/start"
            echo 262144 >"$b/size"
        else
            echo PARTNAME=plugin >"$b/uevent"
            echo 566818 >"$b/start"
            echo 2097152 >"$b/size"
        fi
    done
    cp "$base/config/houyi-storage.init" "$ROOT/etc/init.d/houyi-storage"
    printf '\nstorage_block() { [ "$1" = "$ROOT/dev/mmcblk0p23" ] && [ -f "$1" ]; }\n' >>"$ROOT/etc/init.d/houyi-storage"
    dd if=/dev/zero of="$ROOT/dev/mmcblk0p23" bs=2048 count=1 2>/dev/null
    printf '%b' '\0123\0357\0001\0000' | dd of="$ROOT/dev/mmcblk0p23" bs=1 seek=1080 conv=notrunc 2>/dev/null
    cat >"$fstab" <<EOF
fstab.@mount[0]=mount
fstab.@mount[0].target='/mnt/mmcblk0p23'
fstab.@mount[0].uuid='$fixture_uuid'
fstab.@mount[0].enabled='0'
EOF
}

run() {
    rc=0
    (set +e; main "$2") <"$scratch/${3:-gzip}" >"$ROOT/output" 2>&1 || rc=$?
    if [ "$rc" != "$1" ]; then
        cat "$ROOT/output" "$ROOT/log"; echo "unexpected rc=$rc"; exit 1
    fi
    ! grep -q p26 "$ROOT/log" || exit 2
    [ -z "$(ls -A "$ROOT/tmp" | grep '^\.houyi-apps\.' || :)" ] || exit 3
}

for where in overlay ''; do
    fixture "system-$where" 23 "$where"
    run 0 restore
    [ ! -e "$out" ]
    run 0 install
    cmp "$scratch/raw" "$out"
    echo original >"$out"
    run 0 install
    grep -qx original "$out"
    [ ! -s "$ROOT/log" ]
done

head -c 3 "$scratch/gzip" >"$scratch/short"
cat "$scratch/gzip" "$scratch/gzip" >"$scratch/long"
for case_id in short long badhash wrongraw; do
    fixture "$case_id" 23 overlay
    case "$case_id" in
        short|long) run 1 install "$case_id" ;;
        badhash) (GZ_HASH=bad; run 1 install) ;;
        wrongraw) (BIN_HASH=bad; run 1 install) ;;
    esac
    [ ! -e "$out" ]
done

for case_id in board layout wrongfs manual swap holder mounted dirty; do
    fixture "$case_id" 22 overlay
    case "$case_id" in
        board) echo wrong >"$ROOT/tmp/sysinfo/board_name" ;;
        layout) echo 0 >"$sys/mmcblk0p23/start" ;;
        wrongfs) fs_type=f2fs ;;
        manual) echo "fstab.@mount[0].options='nosuid'" >>"$fstab" ;;
        swap) echo '/dev/mmcblk0p23 partition' >"$ROOT/proc/swaps" ;;
        holder) touch "$sys/mmcblk0p23/holders/dm-0" ;;
        mounted) echo '8 1 179:23 / /data rw - ext4 /dev/root rw' >>"$mounts" ;;
        dirty) printf '%b' '\0004' | dd of="$ROOT/dev/mmcblk0p23" bs=1 seek=1120 conv=notrunc 2>/dev/null ;;
    esac
    run 1 restore
    [ ! -s "$ROOT/log" ] && [ ! -e "$out" ] || exit 4
done

for case_id in stock retry existing tamper insecure newrule rwfail bindfail rawfail; do
    fixture "$case_id" 22 overlay
    case "$case_id" in
        retry) mkdir "$ROOT/disk/.houyi-apps-v1" ;;
        existing) mkdir -p "$ROOT/etc/openclash/core"; echo original >"$out" ;;
    esac
    run 0 restore
    [ -s "$flag" ] && [ -f "$vol/data" ] || exit 5
    case "$case_id" in
        stock|retry)
            run 0 install
            cmp "$scratch/raw" "$out"
            run 0 restore
            cmp "$vol/.houyi-apps-v1/clash_meta" "$out"
            # Reboot: clear volatile state and the simulated bind.
            mv "$vol" "$ROOT/disk"; mv "$ROOT/empty" "$vol"; rm "$flag"
            : >"$out"
            sed '/^1[12] /d' "$mounts" >"$ROOT/new"; mv "$ROOT/new" "$mounts"
            run 0 restore
            cmp "$scratch/raw" "$out" ;;
        existing) run 0 install; grep -qx original "$out" ;;
        tamper) echo changed >"$flag"; run 1 install ;;
        insecure) run 1 install ;;
        newrule) echo "fstab.@mount[0].options='ro'" >>"$fstab"; run 1 install ;;
        rawfail) (BIN_HASH=bad; run 1 install); run 0 install ;;
        *) run 1 install ;;
    esac
    case "$case_id" in
        existing|tamper|insecure|newrule) ! grep -q '^umount ' "$ROOT/log" || exit 6 ;;
    esac
    grep -qx preserved "$vol/data"
    grep -q '/mnt/houyi-apps/p23 ro,nosuid,nodev' "$mounts"
done
echo 'PASS 23 offline core installation and restore cases'

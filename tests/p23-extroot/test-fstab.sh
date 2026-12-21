#!/bin/sh
# SPDX-License-Identifier: GPL-2.0-only
# Run with sh tests/p23-extroot/test-fstab.sh [path/to/houyi-extroot].
# Only extract the UCI-output parser. Never run the boot script.
set -eu
script=${1:-$(dirname "$0")/../../config/p23/houyi-extroot.sh}
parser=$(sed -n '/^allow_table() {$/,/^}$/p' "$script")
[ -n "$parser" ]
eval "$parser"
src=aaaaaaaa-1111-2222-3333-000000000022
dst=bbbbbbbb-1111-2222-3333-000000000023
target=/mnt/mmcblk0p23
item() {
    printf 'fstab.@mount[%s]=mount\n' "$1"
    printf "fstab.@mount[%s].target='%s'\n" "$1" "$2"
    printf "fstab.@mount[%s].uuid='%s'\n" "$1" "$3"
    printf "fstab.@mount[%s].enabled='0'\n" "$1"
}
fixture() {
    echo 'fstab.@global[0]=global'
    echo "fstab.@global[0].anon_mount='0'"
    item 0 /mnt/mmcblk0p14 aaaaaaaa-00000000-11111111-22222222
    item 1 /mnt/mmcblk0p15 aaaaaaaa-00000000-11111111-22222222
    item 2 /mnt/mmcblk0p16 bbbbbbbb-00000000-11111111-22222222
    item 3 /mnt/mmcblk0p17 bbbbbbbb-00000000-11111111-22222222
    item 4 /rom cccccccc-00000000-11111111-22222222
    item 5 /mnt/mmcblk0p21 dddddddd-00000000-11111111-22222222
    item 6 /overlay "$src"
    item 7 "$target" "$dst"
    item 8 /mnt/mmcblk0p24 eeeeeeee-1111-2222-3333-000000000024
    echo 'fstab.@swap[0]=swap'
    echo "fstab.@swap[0].device='/dev/mmcblk0p25'"
    echo "fstab.@swap[0].enabled='0'"
    item 9 /mnt/mmcblk0p26 ffffffff-1111-2222-3333-000000000026
}
check() {
    actual=reject
    if fixture | sed "$3" | allow_table "$src" "$dst" "$target"; then actual=allow; fi
    if [ "$1" != "$actual" ]; then echo "FAIL $2: expected $1 got $actual" >&2; exit 1; fi
    echo "PASS $2"
}
check allow stock ''
check allow p26-mounted 's,/mnt/mmcblk0p26,/srv/houyi-data,'
check allow alternate-slot 's,/rom,/mnt/mmcblk0p20,;s,/mnt/mmcblk0p21,/rom,'
check allow only-overlay-pair '/@mount\[[0-59]\]/d;/@mount\[8\]/d;/@swap/d'
check reject swap-active "/@swap.*enabled/s/'0'/'1'/"
check reject swap-custom 's/@swap\[0\]/my_swap/g'
check reject swap-wrong 's/mmcblk0p25/mmcblk0p23/'
check reject swap-duplicate '/@swap/p'
check reject squash-active "/@mount\[0\].enabled/s/'0'/'1'/"
check reject squash-format 's/cccccccc-/ccccccc-/'
check reject squash-custom 's/@mount\[2\]/user/g'
check reject squash-path 's/p14/p22/'
check reject squash-root 's,/rom,/overlay,'
check reject squash-duplicate 's/p14/p15/'
check reject ext4-rom 's,/mnt/mmcblk0p26,/rom,'
check reject overlay-duplicate "s/eeeeeeee-1111-2222-3333-000000000024/$dst/"
check reject plugin-active "/@mount\[7\].enabled/s/'0'/'1'/"
check reject custom-target 's,/mnt/mmcblk0p23,/srv/my-apps,'
check reject anonymous "/anon_mount/s/'0'/'1'/"

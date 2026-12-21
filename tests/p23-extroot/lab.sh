#!/bin/sh
# SPDX-License-Identifier: GPL-2.0-only
# Place this script, lab-guest.sh and the compiled isolated helper in a private
# root-owned tmpfs directory. Run there with sh ./lab.sh on RE-CS-03 r3.
# No partition names, mount points or loop device numbers are inputs.
set -eu
umask 077
export PATH=/usr/sbin:/usr/bin:/sbin:/bin LC_ALL=C
[ "$#" -eq 0 ]
[ "$(id -u)" = 0 ]
[ "$(cat /tmp/sysinfo/board_name)" = jdcloud,re-cs-03 ]
[ -x ./isolated ] && [ -f ./lab-guest.sh ] || exit 125
[ -x /rom/usr/sbin/houyi-extroot ] && [ -x /rom/usr/libexec/houyi-clone-upper ] || exit 125
awk '$2=="/tmp" && $3=="tmpfs" {ok=1} END {exit !ok}' /proc/mounts
for tool in mkfs.ext4 losetup mktemp; do command -v "$tool" >/dev/null; done
exec_case() (
    set -eu
    awk '$1=="MemAvailable:" && $2>=98304 {ok=1} END {exit !ok}' /proc/meminfo
    df -k /tmp | awk 'END {exit !($4+0>=98304)}'
    run=$(mktemp -d /tmp/houyi-r3-XXXXXXXX)
    a= b=
    ours() {
        case "$1" in /dev/loop[0-9]*) ;; *) return 1 ;; esac
        [ -b "$1" ] && [ ! -L "$1" ] &&
            [ "$(cat "/sys/block/${1##*/}/loop/backing_file")" = "$run/$2.img" ]
    }
    detach() {
        if [ -n "$1" ]; then
            ours "$1" "$2" && losetup -d "$1" || return 1
        fi
    }
    finish() {
        rc=$?
        trap - EXIT
        ok=1
        detach "$b" p23 || ok=0
        detach "$a" p22 || ok=0
        if [ "$ok" = 0 ]; then
            echo "Refused unexpected loop mapping. Review $run" >&2
            exit 125
        fi
        rm -f "$run/p22.img" "$run/p23.img" "$run/files/guest.sh" "$run/files/scenario" "$run/files/houyi-storage"
        if [ -d "$run/files" ]; then rmdir "$run/files"; fi
        rmdir "$run"
        exit "$rc"
    }
    trap finish EXIT
    trap 'exit 125' HUP INT TERM
    mkdir "$run/files"
    cp ./lab-guest.sh "$run/files/guest.sh"
    cp /rom/etc/init.d/houyi-storage "$run/files/houyi-storage"
    chmod 600 "$run/files/guest.sh"
    echo "$1" > "$run/files/scenario"
    image() {
        file="$run/$1.img"
        (set -C; : > "$file")
        [ -f "$file" ] && [ ! -L "$file" ] || exit 125
        # Sparse tmpfs files only. The loop devices do not yet exist.
        dd if=/dev/zero of="$file" bs=4096 count=1 seek="$(($2*256-1))" 2>/dev/null
        [ "$(ls -ln "$file" | awk 'NR==1 {print $5}')" = "$(($2*1048576))" ]
        mkfs.ext4 -q -F -L "$3" -b 4096 -i 65536 -J size=4 \
            -E nodiscard,lazy_itable_init=1,lazy_journal_init=1 "$file"
    }
    image p22 128 rootfs_data
    image p23 1024 plugin
    a=$(losetup --find --show "$run/p22.img")
    ours "$a" p22
    b=$(losetup --find --show "$run/p23.img")
    ours "$b" p23
    [ "$a" != "$b" ]
    echo "RAM test $1 starting"
    ./isolated "$run" "$a" "$b"
)
exec_case copy_error
exec_case migrate
echo 'PASS isolated migration tests, temporary loops detached'

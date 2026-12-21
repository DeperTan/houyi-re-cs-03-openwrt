#!/bin/sh
# SPDX-License-Identifier: GPL-2.0-only
# Local signed APK cache only. Never fetch on first boot, enable daemons,
# change partitioning or install on the rescue overlay.
set -eu
export LC_ALL=C
umask 077
exists() { [ -e "$1" ] || [ -L "$1" ]; }
regular() { [ -f "$1" ] && [ ! -L "$1" ]; }
fail() { echo "houyi-offline: $*" >&2; exit 1; }

ready() {
    local p=/sys/class/block/mmcblk0p23
    [ "$(cat /tmp/sysinfo/board_name)" = jdcloud,re-cs-03 ] &&
        [ "$(cat /rom/etc/openwrt_version)" = r3-06b821c3 ] &&
        [ "$(cat /sys/class/block/mmcblk0/device/type)" = MMC ] &&
        [ -b /dev/mmcblk0p23 ] && [ ! -L /dev/mmcblk0p23 ] &&
        [ "$(cat "$p/partition")" = 23 ] && grep -qx PARTNAME=plugin "$p/uevent" &&
        [ "$(cat "$p/start")" = 566818 ] && [ "$(cat "$p/size")" = 2097152 ] &&
        awk -v d="$(cat "$p/dev")" '
          $5=="/overlay" {n++; if($3==d && $4=="/" && $6~/^rw(,|$)/ && / - ext4 /) ok=1}
          $5=="/" && / - overlay / && /upperdir=\/overlay\/upper(,|$)/ {root=1}
          END {exit !(root && n==1 && ok)}' /proc/self/mountinfo
}

accounts() (
    # Honor the packaged rusers entries without running generic post-install
    # scripts (which would enable all init scripts on a live system).
    set +eu
    . /lib/functions.sh
    root=
    for pkgname in adguardhome aria2 minidlna transmission-daemon video-support; do
        cmp "$work/users/$pkgname" "/lib/apk/packages/$pkgname.rusers" || exit 1
        add_group_and_user "$pkgname"
    done
    for u in adguardhome aria2 minidlna transmission; do
        user_exists "$u" && group_exists "$u" || exit 1
    done
    group_exists video && group_exists video-capture
)

apk_local() {
    /usr/bin/apk --repositories-file "$work/repos" --no-network "$@"
}
installed() {
    awk 'NR==FNR {want[$1]=$2; count++; next}
         /^P:/ {pkg=substr($0,3)}
         /^V:/ {if ((pkg in want) && want[pkg]==substr($0,3)) {found++; delete want[pkg]}}
         END {exit !(count>0 && found==count)}' "$work/installed" /lib/apk/db/installed
}
install() {
    local entry id
    [ "$(wc -c <"$archive")" = "$bytes" ] &&
        [ "$(sha256sum <"$archive" | cut -d' ' -f1)" = "$hash" ] || fail 'cache size or hash mismatch'
    [ "$(df -k /overlay | awk 'END{print $4}')" -ge 327680 ] || fail 'need 320 MiB free on p23'
    (umask 022; mkdir -p /var/lock /var/log)
    work=$(mktemp -d /overlay/.houyi-r3.XXXXXX)
    trap 'case "$work" in /overlay/.houyi-r3.??????) rm -rf "$work";; esac' EXIT
    trap 'exit 1' HUP INT TERM
    tar -xf "$archive" -C "$work"
    for feed in base luci packages target; do
        echo "$work/$feed/packages.adb"
    done >"$work/repos"
    apk_local verify "$work"/*/packages.adb
    # Generic init scripts are kept disabled. Never replace a local account.
    for entry in adguardhome:853 aria2:6800 transmission:224 video:40 video-capture:36; do
        id=${entry##*:}
        awk -F: -v name="${entry%:*}" -v id="$id" '
           ($1==name && $3!=id) || ($3==id && $1!=name) {exit 1}
        ' /etc/group || fail 'service group collision'
        case "$entry" in video*) continue ;; esac
        awk -F: -v name="${entry%:*}" -v id="$id" '
           ($1==name && ($3!=id || $4!=id)) || ($3==id && $1!=name) {exit 1}
        ' /etc/passwd || fail 'service user collision'
    done
    if ! installed; then
        cmp /rom/lib/apk/db/installed /lib/apk/db/installed &&
            cmp /rom/etc/apk/world /etc/apk/world || fail 'custom APK database, not replacing packages'
        set -f
        set -- $(cat "$work/requests")
        set +f
        apk_local add --simulate --no-scripts "$@"
        # Leave a one-shot guard before the first package write.
        (set -C; echo "$hash" >"$started")
        sync
        umask 022
        apk_local add --no-scripts "$@"
        installed || fail 'incomplete package installation'
    fi
    umask 022
    accounts || fail 'service account setup incomplete'
    if ! exists /etc/openclash/core/clash_meta; then
        /rom/usr/sbin/houyi-apps install <"$work/mihomo.gz"
    else
        echo 'Keeping existing Mihomo core.'
    fi
    umask 077
    sync
    (set -C; echo "$hash" >"$donefile")
    sync
    echo 'R3_OFFLINE_OK'
}

main() {
    [ ! -e /tmp/.failsafe ] && [ ! -e /tmp/sysupgrade.tar ] || return 0
    ready || return 0
    archive=/overlay/.houyi-r3-apps.tar
    read -r hash bytes </rom/etc/houyi-r3.cache
    donefile="/overlay/.houyi-r3-done-$hash"
    started="/overlay/.houyi-r3-started-$hash"
    if regular "$donefile" && [ "$(cat "$donefile")" = "$hash" ]; then
        echo 'R3_OFFLINE_ALREADY_INSTALLED'
        return 0
    fi
    if ! exists "$archive"; then echo 'R3_OFFLINE_NO_CACHE'; return 0; fi
    regular "$archive" || fail 'unsafe archive'
    ! exists "$donefile" && ! exists "$started" || fail 'incomplete previous installation, inspect before retry'
    exec 8</overlay
    flock -n 8 || fail 'busy'
    install
}
main "$@" >/tmp/houyi-offline.log 2>&1

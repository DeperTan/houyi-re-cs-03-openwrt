#!/bin/sh
# SPDX-License-Identifier: GPL-2.0-only
# RE-CS-03 only. A normal boot requests migration and a later preinit
# copies the quiescent upper before mount_root reads the internal fstab.
set -eu
umask 077
export LC_ALL=C
paths() {
    src=/dev/mmcblk0p22
    dst=/dev/mmcblk0p23
}
plain_dir() { [ -d "$1" ] && [ ! -L "$1" ]; }
plain_file() { [ -f "$1" ] && [ ! -L "$1" ]; }
absent() { [ ! -e "$1" ] && [ ! -L "$1" ]; }
note() { echo "houyi-extroot: $*"; }
partition() {
    local b="/sys/class/block/${1##*/}"
    [ -b "$1" ] && [ ! -L "$1" ] && [ "$(cat "$b/partition")" = "$2" ] &&
        grep -qx "PARTNAME=$3" "$b/uevent" && [ "$(cat "$b/start")" = "$4" ] &&
        [ "$(cat "$b/size")" = "$5" ] && [ "$(cat "$b/ro")" = 0 ] &&
        [ -d "$b/holders" ] && [ -z "$(ls -A "$b/holders")" ]
}
layout() {
    [ "$(cat /tmp/sysinfo/board_name)" = jdcloud,re-cs-03 ] &&
        [ "$(cat /sys/class/block/mmcblk0/device/type)" = MMC ] &&
        partition "$src" 22 rootfs_data 304674 262144 &&
        partition "$dst" 23 plugin 566818 2097152
}
devno() { cat "/sys/class/block/${1##*/}/dev"; }
mounted_on() {
    local num
    num=$(devno "$1") || return 1
    awk -v d="$num" -v path="$2" -v mode="$3" '
        $5==path {
            hits++
            if ($3==d && $4=="/" && index(","$6",", ","mode","))
                for(i=7;i<NF;i++) if($i=="-" && $(i+1)=="ext4") ok=1
        }
        END {exit !(hits==1 && ok)}' /proc/self/mountinfo
}
unused() {
    local num
    num=$(devno "$1") || return 1
    awk -v d="$num" '$3==d {exit 1}' /proc/self/mountinfo &&
        awk -v dev="$1" '$1==dev {exit 1}' /proc/swaps
}
clean() { storage_device=$1; storage_clean rw; }
id_of() {
    # Require exactly one occurrence of the UUID in the whole block inventory.
    local line id
    line=$(awk -v dev="$1:" '$1==dev{print}' "$scratch/devices") || return 1
    printf '%s\n' "$line" | grep -q ' TYPE="ext4"$' || return 1
    id=$(printf '%s\n' "$line" | cut -d '"' -f2) || return 1
    printf '%s\n' "$id" | grep -Eq '^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$' || return 1
    [ "$(grep -icF " UUID=\"$id\"" "$scratch/devices")" = 1 ] || return 1
    printf '%s\n' "$id"
}
inventory() {
    block info >"$scratch/devices"
    oldid=$(id_of "$src")
    newid=$(id_of "$dst")
    [ "$oldid" != "$newid" ]
}

# UCI output, not raw configuration text. A stock block detect always emits
# disabled placeholders, including one for the active internal /overlay.
# Accept only UUID-based extra volumes in addition to those.
allow_table() {
    awk -v src="$1" -v dst="$2" -v auto="$3" '
    function valid_id(s) {
        return length(s)==36 && s ~ /^[0-9a-f-]+$/ && split(s,a,"-")==5 &&
            length(a[1])==8 && length(a[2])==4 && length(a[3])==4 &&
            length(a[4])==4 && length(a[5])==12
    }
    # block detect uses four groups of eight hex digits for SquashFS.
    # Paired partitions can share an ID. Only the path must be unique.
    function squash_id(s) {
        return length(s)==35 && s ~ /^[0-9a-f-]+$/ && split(s,a,"-")==4 &&
            length(a[1])==8 && length(a[2])==8 &&
            length(a[3])==8 && length(a[4])==8
    }
    function flush(    id,t) {
        if (!kind) return
        if (section=="houyi_nss_extroot") bad=1
        if (kind=="global") {
            if (++globals>1 || (v["anon_mount"]!="" && v["anon_mount"]!="0")) bad=1
            return
        }
        if (kind=="swap") {
            if (section!~/^@swap\[[0-9]+\]$/ || n!=2 || v["enabled"]!~/^0$/ ||
                v["device"]!="/dev/mmcblk0p25" || ++swaps>1) bad=1
            return
        }
        id=tolower(v["uuid"]); t=v["target"]
        if (kind=="mount" && squash_id(v["uuid"])) {
            if (section!~/^@mount\[[0-9]+\]$/ || n!=3 || v["enabled"]!~/^0$/ ||
                (t!="/rom" && t!~/^\/mnt\/mmcblk0p(1[4-7]|2[01])$/) ||
                ++squash[t]>1) bad=1
            return
        }
        if (kind!="mount" || section=="houyi_nss_extroot" || !valid_id(id) ||
            v["label"]!="" || v["device"]!="") {bad=1; return}
        if (id==src || id==dst) {
            if (section!~/^@mount\[[0-9]+\]$/ || n!=3 || v["enabled"]!~/^0$/ ||
                ++seen[id]>1 || t!=(id==src?"/overlay":auto)) bad=1
            return
        }
        if (t!~/^\/(mnt|srv)\/[a-zA-Z0-9_-]+$/ || t==auto ||
            t=="/mnt/houyi-apps" || t=="/mnt/mmcblk0p23") bad=1
    }
    BEGIN {if (!valid_id(src) || !valid_id(dst) || src==dst) bad=1}
    NF {
        p=index($0,"="); count=split(substr($0,1,p-1),key,/[.]/)
        value=substr($0,p+1)
        if (!p || key[1]!="fstab" || count<2 || count>3) {bad=1; next}
        if (count==2) {
            flush()
            for(i in v) delete v[i]
            kind=value; section=key[2]; n=0
        } else {
            if (key[2]!=section || key[3] in v) bad=1
            q=sprintf("%c",39)
            if (substr(value,1,1)==q && substr(value,length(value),1)==q)
                value=substr(value,2,length(value)-2)
            v[key[3]]=value; n++
        }
    }
    END {flush(); exit (bad || !kind)}'
}

# Only the directory shape of one pre-migration backup is known. The
# regular files stay at the plugin volume root and are NEVER sourced or
# copied into upper. No recursion through links and no whitelist by prefix.
stock_shape() {
    local name leaf token count=0
    for name in jdcbox jd-firmware etc etc/init.d etc/config; do
        plain_dir "$to/$name" || return 1
    done
    for name in jdcbox jd-firmware; do
        [ -z "$(ls -A "$to/$name")" ] || return 1
    done
    for name in joylink_info joylink_pin wan_net_flow joylink_backup \
            etc/init.d/jdc_snake etc/rate_val etc/aiec_config.flag; do
        plain_file "$to/$name" || return 1
    done
    [ "$(cd "$to/etc" && ls -A | sort)" = "$(printf 'aiec_config.flag\nconfig\ninit.d\nrate_val')" ] &&
        [ "$(ls -A "$to/etc/init.d")" = jdc_snake ] || return 1
    for leaf in "$to/etc/config"/* "$to/etc/config"/.[!.]* "$to/etc/config"/..?*; do
        absent "$leaf" && continue
        token=${leaf##*/}
        case "$token" in *[!0-9a-fA-F]*) return 1 ;; esac
        [ "${#token}" = 32 ] && plain_file "$leaf" && [ ! -s "$leaf" ] || return 1
        count=$((count+1))
    done
    [ "$count" = 1 ]
}

eligible_target() {
    local e has_stock=0
    plain_dir "$to" || return 1
    for e in "$to"/* "$to"/.[!.]* "$to"/..?*; do
        absent "$e" && continue
        case "$e" in
            "$to/jdcbox"|"$to/jd-firmware"|"$to/etc"|"$to/joylink_info"|\
            "$to/joylink_pin"|"$to/wan_net_flow"|"$to/joylink_backup")
                has_stock=1 ;;
            "$to/lost+found")
                plain_dir "$e" && [ -z "$(ls -A "$e")" ] || return 1 ;;
            "$to/.houyi-apps-v1")
                plain_dir "$e" && [ "$(ls -A "$e")" = clash_meta ] &&
                    plain_file "$e/clash_meta" && [ -x "$e/clash_meta" ] &&
                    [ "$(sha256sum < "$e/clash_meta" | cut -d" " -f1)" = "$core_hash" ] || return 1 ;;
            *) return 1 ;;
        esac
    done
    [ "$has_stock" = 0 ] || stock_shape
}

source_ready() {
    local d
    for d in "$from/upper" "$from/upper/etc" "$from/upper/etc/config"; do
        plain_dir "$d" || return 1
    done
    absent "$from/etc" && absent "$from/sbin" && absent "$from/sysupgrade.tgz" &&
        absent "$from/upper/sbin/block" && absent "$from/.houyi-extroot-used" &&
        plain_file "$from/upper/etc/config/fstab" &&
        plain_file "$from/upper/etc/config/network" || return 1
    absent "$from/upper/etc/config/.houyi-selector" &&
        [ "$(uci -q -c "$from/upper/etc/config" get network.lan.proto)" = static ] &&
        [ "$(uci -q -c "$from/upper/etc/config" get network.lan.device)" = br-lan ] || return 1
    uci -q -c "$from/upper/etc/config" show fstab > "$scratch/input.uci" || return 1
    allow_table "$oldid" "$newid" "/mnt/${dst##*/}" < "$scratch/input.uci"
}

# A valid r2 separate core lived outside the old upper. Restore it only to
# the COPY. Leave the separate original and the internal overlay untouched.
carry_core() {
    local d f
    absent "$to/.houyi-apps-v1" && return 0
    d="$to/.houyi-preparing/upper/etc/openclash"
    if absent "$d"; then mkdir "$d"; fi
    plain_dir "$d" || return 1
    if absent "$d/core"; then mkdir "$d/core"; fi
    plain_dir "$d/core" || return 1
    f="$d/core/clash_meta"
    if ! absent "$f"; then
        plain_file "$f" && [ "$(ls -ldn "$f" | awk '{print $2}')" = 1 ] || return 1
        [ ! -s "$f" ] || return 0
    fi
    cp -a "$to/.houyi-apps-v1/clash_meta" "$f"
    cmp "$to/.houyi-apps-v1/clash_meta" "$f"
    [ -x "$f" ]
}


state_ready() {
    [ -L "$from/.fs_state" ] && [ "$(readlink "$from/.fs_state")" = 2 ]
}

# No deletion or resume of an interrupted staging tree. Do not change
# p22's selector until p23 is durable and no longer mounted here.
carry_archive() {
    local input="$from/.houyi-r3-apps.tar" output="$to/.houyi-r3-apps.tar" digest bytes
    absent "$input" && return 0
    plain_file "$input"
    read -r digest bytes </etc/houyi-r3.cache
    [ "$(wc -c <"$input")" = "$bytes" ]
    [ "$(sha256sum <"$input" | cut -d' ' -f1)" = "$digest" ]
    absent "$output"
    cp "$input" "$to/.houyi-preparing/cache"
    cmp "$input" "$to/.houyi-preparing/cache"
    mv -T "$to/.houyi-preparing/cache" "$output"
}

publish() {
    local cfg="$from/upper/etc/config" temp="$to/.houyi-preparing"
    local next="$temp/upper/etc/config/fstab" pending="$cfg/.houyi-selector"
    mkdir "$temp"
    /usr/libexec/houyi-clone-upper "$from/upper" "$temp/upper"
    carry_core
    carry_archive
    absent "$pending"
    (
        set -C
        {
            cat "$cfg/fstab"
            printf "\nconfig mount 'houyi_nss_extroot'\n"
            printf "\toption uuid '%s'\n\toption target '/overlay'\n\toption enabled '1'\n" "$newid"
        } >"$pending"
    )
    cp "$pending" "$temp/selector"
    mv -T "$temp/selector" "$next"
    cmp "$pending" "$next"
    [ "$(uci -q -c "$temp/upper/etc/config" get fstab.houyi_nss_extroot.uuid)" = "$newid" ]
    [ "$(uci -q -c "$temp/upper/etc/config" get fstab.houyi_nss_extroot.target)" = /overlay ]
    mkdir -m 755 "$to/work"
    ln -s 2 "$to/.fs_state"
    mv -T "$temp/upper" "$to/upper"
    rmdir "$temp"
    sync
    unmount_target
    clean "$dst"
    mv -T "$pending" "$cfg/fstab"
    sync
}

unmount_target() {
    umount "$to" || return 1
    target_mounted=0
}
unmount_source() {
    umount "$from" || return 1
    source_mounted=0
}
cleanup() {
    local rc=$?
    trap - EXIT
    if [ "$target_mounted" = 1 ]; then unmount_target || umount -l "$to" || rc=1; fi
    if [ "$source_mounted" = 1 ]; then unmount_source || umount -l "$from" || rc=1; fi
    rm -f "$scratch/input.uci" "$scratch/devices"
    rmdir "$scratch/from" "$to" "$scratch" 2>/dev/null || :
    exit "$rc"
}
inspect_target() {
    unused "$dst"
    clean "$dst"
    mount -t ext4 -o ro,noload,noatime,nosuid,nodev,noexec "$dst" "$to"
    target_mounted=1
    mounted_on "$dst" "$to" ro
    eligible_target
    # Enough for a full internal upper, the optional r2 core, and free space.
    df -k "$to" | awk 'END {exit !($4+0 >= 262144)}'
    unmount_target
}
ticket_ok() {
    plain_file "$1" && [ "$(cat "$1")" = "$oldid $newid" ]
}

migrate() {
    # No UCI, mounts or writes on an unrecognized board. A pending
    # journal on either partition is left to the usual boot path.
    unused "$src"
    clean "$src"
    mount -t ext4 -o ro,noload,noatime,nosuid,nodev,noexec "$src" "$from"
    source_mounted=1
    mounted_on "$src" "$from" ro
    if absent "$from/.houyi-extroot-request"; then return 0; fi
    state_ready
    inventory
    ticket_ok "$from/.houyi-extroot-request"
    source_ready
    inspect_target
    unmount_source
    unused "$src"
    clean "$src"
    mount -t ext4 -o rw,noatime,nosuid,nodev,noexec "$src" "$from"
    source_mounted=1
    mounted_on "$src" "$from" rw
    state_ready
    ticket_ok "$from/.houyi-extroot-request"
    source_ready
    # Consume before copying. A reset after this barrier never re-arms.
    mv -T "$from/.houyi-extroot-request" "$from/.houyi-extroot-used"
    sync
    unused "$dst"
    clean "$dst"
    mount -t ext4 -o rw,noatime,nosuid,nodev,noexec "$dst" "$to"
    target_mounted=1
    mounted_on "$dst" "$to" rw
    eligible_target
    publish
    unmount_source
    note 'Verified p23 copy complete. Handing off to mount_root.'
}

# S16 runs after the last factory UCI migration and before the separate
# r2 core service. S96 checks the READY state and actual LAN a second time.
boot_check() {
    from=/overlay
    if mounted_on "$dst" /overlay rw; then
        note 'p23 is already the writable overlay. Keeping it.'
        exit 0
    fi
    mounted_on "$src" /overlay rw
    absent "$from/.houyi-extroot-request"
    absent "$from/.houyi-extroot-used"
    absent /etc/uci-defaults/99-zz-houyi-r1-network
    absent /etc/uci-defaults/99-zzz-houyi-lan
    absent /tmp/.failsafe
    absent /tmp/sysupgrade.tar
    absent /sysupgrade.tgz
    inventory
    source_ready
    cmp /etc/config/fstab "$from/upper/etc/config/fstab"
    cmp /etc/config/network "$from/upper/etc/config/network"
}
probe() {
    boot_check
    inspect_target
    (set -C; printf '%s %s\n' "$oldid" "$newid" >"$flag")
    note 'Eligible p23 checked read-only.'
}
commit_request() {
    plain_file "$flag" || return 0
    boot_check
    ticket_ok "$flag"
    state_ready
    local i=0 up=
    while [ "$i" -lt 16 ]; do
        up=$(ubus -t 2 call network.interface.lan status 2>/dev/null | jsonfilter -e '@.up') || up=
        [ "$up" = true ] && break
        i=$((i+1)); sleep 1
    done
    [ "$up" = true ]
    [ -d /sys/class/net/br-lan ]
    # A hard link makes this publish atomic and non-replacing.
    local request="$from/.houyi-extroot-request"
    (set -C; cat "$flag" >"$from/.houyi-extroot-next")
    sync
    ln -T "$from/.houyi-extroot-next" "$request"
    rm "$from/.houyi-extroot-next"
    sync
    ticket_ok "$request"
    note 'LAN is up. One automatic reboot will apply p23 Extroot.'
    /sbin/reboot
}

main() {
    local action=${1:-}
    paths
    layout || exit 0
    [ ! -e /tmp/.failsafe ] && [ ! -e /tmp/sysupgrade.tar ] || exit 0
    case "$action" in
        migrate)
            [ "${PREINIT:-}" = 1 ] || exit 1
            . /etc/init.d/houyi-storage ;;
        probe|commit)
            [ -d /rom ] || exit 1
            . /rom/etc/init.d/houyi-storage ;;
        *) exit 1 ;;
    esac
    storage_root=
    flag=/tmp/.houyi-p23-checked
    core_hash=022da41e03ce70641a2f50c485b4f69ade8f1c7aeeece2cf1ec45c614a029441
    scratch=$(mktemp -d /tmp/houyi-extroot.XXXXXX)
    from="$scratch/from"
    to="$scratch/to"
    source_mounted=0
    target_mounted=0
    mkdir "$from" "$to"
    trap cleanup EXIT
    trap 'exit 1' INT TERM HUP
    case "$action" in
        migrate) migrate ;;
        probe) probe ;;
        commit) commit_request ;;
    esac
}
main "$@"

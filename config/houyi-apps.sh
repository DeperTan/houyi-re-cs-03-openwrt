#!/bin/sh
# SPDX-License-Identifier: GPL-2.0-only
# Offline Mihomo v1.19.34. No downloader, partition changes, or service enable.
# install receives one pinned gzip on stdin. restore mounts eligible p23
# read-only on small overlays and attaches an installed, verified core.
set -u
umask 077
ROOT=
GZ_SIZE=20684679
GZ_HASH=daaf78a6240a282cdfd75bcbf98fe321f6bd52765cc29e79f344191198f0b50f
BIN_SIZE=57344126
BIN_HASH=022da41e03ce70641a2f50c485b4f69ade8f1c7aeeece2cf1ec45c614a029441

fail() { echo "houyi-apps: $*" >&2; exit 1; }
exists() { [ -e "$1" ] || [ -L "$1" ]; }
regular() { [ -f "$1" ] && [ ! -L "$1" ]; }
directory() { [ -d "$1" ] && [ ! -L "$1" ]; }
checked() {
    local digest
    regular "$1" && [ "$(wc -c <"$1")" = "$2" ] || return 1
    digest=$(sha256sum <"$1") && [ "${digest%% *}" = "$3" ]
}

cleanup() {
    [ -z "$stage" ] || rm -f "$stage"
    [ -z "$archive" ] || rm -f "$archive"
    [ "$binding" = 0 ] || umount "$target"
    [ "$writable" = 0 ] || umount "$volume" || return 1
    if [ "$recover" = 1 ]; then
        unclaimed && attach_ro || echo 'houyi-apps: could not restore safe p23 mount' >&2
    fi
}

tmpfs() {
    awk '$5=="/tmp" {ok=0; for(i=7;i<NF;i++) if($i=="-") ok=($(i+1)=="tmpfs")}
         END {exit !ok}' "$mounts" || fail '/tmp is not tmpfs'
}

receive() {
    archive=$(mktemp "$ROOT/tmp/.houyi-apps.XXXXXX") || fail 'Cannot stage archive'
    head -c "$((GZ_SIZE+1))" >"$archive" || fail 'Cannot receive archive'
    checked "$archive" "$GZ_SIZE" "$GZ_HASH" || fail 'Wrong gzip size or SHA-256'
}

publish() {
    local dir="$1"
    stage=$(mktemp "$dir/.mihomo.XXXXXX") || fail 'Cannot stage core'
    gzip -dc <"$archive" >"$stage" || fail 'Decompression failed'
    checked "$stage" "$BIN_SIZE" "$BIN_HASH" || fail 'Wrong core size or SHA-256'
    chmod 755 "$stage" || fail 'Cannot set executable mode'
    # Same-filesystem link(2) publishes atomically, never replacing a file.
    ln -T "$stage" "$dir/clash_meta" || fail 'Core path occupied or not writable'
    rm -f "$stage" || fail 'Cannot remove temporary link'
    stage=
    sync || fail 'Cannot sync installed core'
}

partition() {
    local b="$ROOT/sys/class/block/mmcblk0p$1"
    grep -qx "PARTNAME=$2" "$b/uevent" &&
        [ "$(cat "$b/partition")" = "$1" ] &&
        [ "$(cat "$b/start")" = "$3" ] &&
        [ "$(cat "$b/size")" = "$4" ] &&
        grep -Eq '^[0-9]+:[0-9]+$' "$b/dev"
}

system_disk() {
    awk -v d="$1" '
        $3==d && $4=="/" && ($5=="/overlay" || $5=="/") && $6~/^rw(,|$)/ {
            for(i=7;i<NF;i++) if($i=="-" && $(i+1)=="ext4") ok=1
        }
        END {exit !ok}
    ' "$mounts"
}

unclaimed() {
    local entries info uuid label dir
    [ -d "$sys/holders" ] && [ -z "$(ls -A "$sys/holders")" ] || return 1
    awk -v d="$devno" -v w="/mnt/houyi-apps" -v allowed="${1:-}" '
        $0==allowed {next}
        $3==d || $5==w || index($5,w "/")==1 {exit 1}
    ' "$mounts" || return 1
    if [ -e "$ROOT/proc/swaps" ]; then
        awk '$1=="/dev/mmcblk0p23" {exit 1}' "$ROOT/proc/swaps" || return 1
    fi
    info=$(block info "$dev") || return 1
    if [ -n "${1:-}" ]; then
        info=$(printf '%s\n' "$info" | sed 's| MOUNT="/mnt/houyi-apps/p23"||')
    fi
    case "$info" in *'
'*) return 1 ;; esac
    printf '%s\n' "$info" | grep -Eq '^/dev/mmcblk0p23: UUID="[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}"( LABEL="[[:alnum:]_. -]+")?( VERSION="[0-9.]+")? TYPE="ext4"$' || return 1
    uuid=$(printf '%s\n' "$info" | cut -d '"' -f 2)
    label=$(printf '%s\n' "$info" | sed -n 's/.* LABEL="\([^"]*\)".*/\1/p')
    for dir in "$ROOT/etc/config" "$ROOT/overlay/etc/config" "$ROOT/overlay/upper/etc/config"; do
        exists "$dir/fstab" || continue
        regular "$dir/fstab" || return 1
        entries=$(uci -q -c "$dir" show fstab) || return 1
        # block detect creates one disabled, anonymous placeholder.
        printf '%s\n' "$entries" | awk -v id="$uuid" -v label="$label" '
            function check() {
                if (section~/^@mount\[[0-9]+\]$/ && n==3 && v["enabled"]=="0" &&
                    v["uuid"]==id && v["target"]=="/mnt/mmcblk0p23") return
                if (tolower(v["uuid"])==tolower(id) || (label!="" && v["label"]==label) ||
                    v["device"]~/^(\/dev\/)?mmcblk0p23$/ || v["device"]=="/dev/disk/by-partlabel/plugin" ||
                    v["device"]=="/dev/disk/by-uuid/" id ||
                    (label!="" && v["device"]=="/dev/disk/by-label/" label) ||
                    v["target"]~/^\/mnt\/houyi-apps(\/|$)/ || v["anon_mount"]=="1") busy=1
            }
            NF {
                p=index($0,"=")
                fields=split(substr($0,1,p-1),k,/[.]/)
                if(!p || k[1]!="fstab" || fields<2 || fields>3) exit 1
                if(fields==2) {
                    check(); for(i in v) delete v[i]
                    section=k[2]; n=0
                } else {
                    value=substr($0,p+1)
                    if(substr(value,1,1)==sprintf("%c",39)) value=substr(value,2,length(value)-2)
                    v[k[3]]=value; n++
                }
            }
            END {check(); if(busy) exit 1}
        ' || return 1
    done
    storage_clean rw
}

core_dir() {
    local d
    for d in "$ROOT/etc/openclash" "$core"; do
        exists "$d" || mkdir "$d" || fail 'Cannot create core directory'
        directory "$d" || fail 'Unsafe core directory'
    done
}

private_dir() {
    directory "$1" && ls -ldn "$1" | awk '$1=="drwx------" && $3=="0" {ok=1} END {exit !ok}'
}

# The mount ID and complete kernel record must match a private tmpfs
# receipt from this boot. An existing mount alone never authorizes umount.
mount_record() {
    awk -v d="$devno" '
        $5=="/mnt/houyi-apps/p23" {
            count++; opts="," $6 ","
            if ($3!=d || $4!="/" || opts!~/,ro,/ || opts!~/,nosuid,/ ||
                opts!~/,nodev,/ || opts~/,noexec,/) next
            for (i=7;i<NF;i++)
                if ($i=="-" && $(i+1)=="ext4" && $(i+2)=="/dev/mmcblk0p23" &&
                    $(i+3)~/^ro(,|$)/) { ok=1; print }
        }
        END {exit !(count==1 && ok)}
    ' "$mounts"
}

attach_ro() {
    local record
    ! exists "$marker" || return 1
    mount -t ext4 -o ro,noload,nodev,nosuid "$dev" "$volume" || return 1
    if record=$(mount_record) && (set -C; printf '%s\n' "$record" >"$marker"); then
        return 0
    fi
    umount "$volume"
    return 1
}

owned() {
    local record
    regular "$marker" &&
        ls -ldn "$marker" | awk '$1=="-rw-------" && $2==1 && $3=="0" {ok=1} END {exit !ok}' &&
        record=$(mount_record) && [ "$(cat "$marker")" = "$record" ] && unclaimed "$record"
}

available_store() {
    ! exists "$store" || { private_dir "$store" && [ -z "$(ls -A "$store")" ]; }
}

install_separate() {
    available_store && owned || fail 'Storage or mount ownership changed'
    umount "$volume" || fail 'p23 is in use'
    recover=1
    rm "$marker" || fail 'Cannot release mount receipt'
    unclaimed || fail 'p23 changed before installation'
    mount -t ext4 -o rw,nodev,nosuid,noexec,noatime "$dev" "$volume" || fail 'Cannot mount p23'
    writable=1
    available_store || fail 'Storage directory occupied'
    exists "$store" || mkdir "$store" || fail 'Cannot reserve storage directory'
    publish "$store"
    umount "$volume" || fail 'Cannot release writable p23'
    writable=0
    unclaimed && attach_ro || fail 'Cannot reattach clean p23'
    recover=0
}

separate_disk() {
    directory "$ROOT/mnt" || fail 'Invalid mount parent'
    if exists "$marker"; then
        private_dir "$work" && owned || fail 'Not an eligible managed p23 mount'
    else
        unclaimed || fail 'p23 is busy, not clean or not an eligible ext4 volume'
        exists "$work" || mkdir "$work" || fail 'Cannot create private mount parent'
        private_dir "$work" || fail 'Existing mount parent is not private'
        exists "$volume" || mkdir "$volume" || fail 'Cannot create mount point'
        private_dir "$volume" && [ -z "$(ls -A "$volume")" ] || fail 'Mount point occupied'
        attach_ro || fail 'Cannot attach p23 read-only'
        echo 'houyi-apps: mounted p23 read-only at /mnt/houyi-apps/p23'
    fi
    [ "$present" = 0 ] || return 0
    if available_store; then
        [ "$action" = install ] || return 0
        install_separate
    fi
    private_dir "$store" && checked "$store/clash_meta" "$BIN_SIZE" "$BIN_HASH" &&
        [ -x "$store/clash_meta" ] || fail 'Existing private core not trusted; left unchanged'
    core_dir
    if ! exists "$target"; then
        (set -C; : >"$target") || fail 'Cannot reserve bind target'
    fi
    regular "$target" && [ ! -s "$target" ] || fail 'Bind target occupied'
    # A bind inherits the read-only, nodev, nosuid ext4 mount flags.
    mount -o bind "$store/clash_meta" "$target" || fail 'Cannot attach core'
    binding=1
    awk -v d="$devno" '
        $3==d && $4=="/.houyi-apps-v1/clash_meta" && $5=="/etc/openclash/core/clash_meta" {
            opts="," $6 ","
            ok=(opts~/,ro,/ && opts~/,nodev,/ && opts~/,nosuid,/ && opts!~/,noexec,/)
        }
        END {exit !ok}
    ' "$mounts" && checked "$target" "$BIN_SIZE" "$BIN_HASH" ||
        fail 'Read-only bind verification failed'
    binding=0
    echo 'houyi-apps: verified read-only Mihomo core attached from p23'
}

main() {
    action=${1:-}
    case "$action" in install|restore) ;; *) fail 'Usage: houyi-apps install|restore' ;; esac
    [ "$(cat "$ROOT/tmp/sysinfo/board_name")" = jdcloud,re-cs-03 ] || fail 'Unexpected board'
    core="$ROOT/etc/openclash/core"
    target="$core/clash_meta"
    mounts="$ROOT/proc/self/mountinfo"
    sys="$ROOT/sys/class/block/mmcblk0p23"
    dev="$ROOT/dev/mmcblk0p23"
    work="$ROOT/mnt/houyi-apps"
    volume="$work/p23"
    store="$volume/.houyi-apps-v1"
    marker="$ROOT/tmp/.houyi-apps-mount"
    stage= archive= writable=0 binding=0 recover=0 present=0
    trap cleanup EXIT
    trap 'exit 1' INT TERM HUP
    exec 9<"$ROOT/etc"
    flock -n 9 || fail 'Another operation is in progress'
    for d in "$ROOT/etc/openclash" "$core"; do
        ! exists "$d" || directory "$d" || fail 'Unsafe OpenClash directory'
    done
    if exists "$target"; then
        regular "$target" || fail 'Not replacing a non-regular core'
        if [ -s "$target" ]; then
            echo 'houyi-apps: preserving existing core'
            present=1
            [ "$action" != install ] && ! exists "$marker" || return 0
        fi
    fi
    awk '$5=="/etc" || $5=="/etc/openclash" || $5~/^\/etc\/openclash\/core(\/|$)/ {exit 1}' \
        "$mounts" || fail 'OpenClash path already mounted'
    tmpfs
    partition 23 plugin 566818 2097152 || fail 'Unexpected p23 layout'
    devno=$(cat "$sys/dev") || fail 'No p23 device number'
    if system_disk "$devno"; then
        [ "$action" = install ] || return 0
        receive
        core_dir
        publish "$core"
        echo 'houyi-apps: installed verified Mihomo core on the p23 system volume'
        return 0
    fi
    partition 22 rootfs_data 304674 262144 &&
        system_disk "$(cat "$ROOT/sys/class/block/mmcblk0p22/dev")" || fail 'Unknown overlay layout'
    # Reuse only the read-only block and ext4 superblock checks from r2.
    . "$ROOT/etc/init.d/houyi-storage"
    storage_root=$ROOT
    storage_device=/dev/mmcblk0p23
    storage_block "$dev" || fail 'Not a real p23 block device'
    [ "$action" != install ] || receive
    separate_disk
}

main "$@"

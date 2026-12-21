#!/bin/sh
# SPDX-License-Identifier: GPL-2.0-only
# Offline research only. Never source this file on a real router.
[ "$(cat /lab/guest-only 2>/dev/null)" = houyi-disposable-disks ] || exit 125

arm() { /bin/qemu-aarch64-static -L /arm "/arm/$@"; }
plain_dir() { [ -d "$1" ] && [ ! -L "$1" ]; }
plain_file() { [ -f "$1" ] && [ ! -L "$1" ]; }
absent() { [ ! -e "$1" ] && [ ! -L "$1" ]; }

# UCI output, not raw configuration text. A stock block detect always emits
# disabled placeholders, including one for the active internal /overlay.
# For this lab, accept only UUID-based extra volumes in addition to those.
allow_table() {
    awk -v src="$1" -v dst="$2" -v auto="$3" '
    function valid_id(s) {
        return length(s)==36 && s ~ /^[0-9a-f-]+$/ && split(s,a,"-")==5 &&
            length(a[1])==8 && length(a[2])==4 && length(a[3])==4 &&
            length(a[4])==4 && length(a[5])==12
    }
    function flush(    id,t) {
        if (!kind) return
        if (kind=="global") {
            if (++globals>1 || (v["anon_mount"]!="" && v["anon_mount"]!="0")) bad=1
            return
        }
        id=tolower(v["uuid"]); t=v["target"]
        if (kind!="mount" || section=="houyi_nss_extroot" || !valid_id(id) ||
            v["label"]!="" || v["device"]!="") {bad=1; return}
        if (id==src || id==dst) {
            if (section!~/^@mount\[[0-9]+\]$/ || n!=3 || v["enabled"]!="0" ||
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
    [ -L "$from/.fs_state" ] && [ "$(readlink "$from/.fs_state")" = 2 ] || return 1
    for d in "$from/upper" "$from/upper/etc" "$from/upper/etc/config"; do
        plain_dir "$d" || return 1
    done
    absent "$from/etc" && absent "$from/sbin" && absent "$from/sysupgrade.tgz" &&
        absent "$from/upper/sbin/block" && absent "$from/.houyi-extroot-used" &&
        plain_file "$from/upper/etc/config/fstab" &&
        plain_file "$from/upper/etc/config/network" || return 1
    uci -q -c "$from/upper/etc/config" show fstab > /tmp/input.uci || return 1
    allow_table "$oldid" "$newid" /mnt/vdb < /tmp/input.uci
}

# P22 is quiescent here, before the overlay pivot. Never copy the live workdir.
dump_attrs() { (cd "$1" && arm usr/bin/getfattr -R -P -h -d -m - -e hex .); }
digest_files() {
    (set -o pipefail; cd "$1" && find . -type f -print0 |
        xargs -0 -r sha256sum | sort)
}
# The ARM setfattr --restore -P implementation uses openat2, unavailable
# under some user-mode emulators. Allow only known records and verify every
# copied path component offline instead of falling back to a logical walk.
restore_attrs() (
    set -eu
    cd "$1"
    file=
    while IFS= read -r row; do
        case "$row" in
            '# file: '*)
                file=${row#\# file: }
                case "$file" in
                    .) continue ;;
                    ''|/*|*[!A-Za-z0-9_./@+-]*|*//*) exit 20 ;;
                esac
                case "/$file/" in */../*|*/./*) exit 21 ;; esac
                d="$file"
                while [ "${d%/*}" != "$d" ]; do
                    d=${d%/*}
                    plain_dir "$d" || exit 22
                done
                plain_dir "$file" || plain_file "$file" || exit 23 ;;
            '') file= ;;
            trusted.overlay.opaque=0x79|trusted.overlay.opaque=0x78|user.*=0x*)
                [ -n "$file" ] || exit 24
                key=${row%%=*}; value=${row#*=}
                case "$key" in *[!A-Za-z0-9_.-]*) exit 25 ;; esac
                case "${value#0x}" in *[!0-9a-fA-F]*) exit 26 ;; esac
                arm usr/bin/setfattr -h -n "$key" -v "$value" -- "./$file" ;;
            *) exit 27 ;;
        esac
    done < /tmp/before.attr
)
copy_upper() {
    local old="$from/upper" new="$to/.houyi-preparing/upper"
    mkdir -m 700 "$to/.houyi-preparing"
    arm bin/cp -a "$old" "$new"
    dump_attrs "$old" >/tmp/before.attr
    if [ -s /tmp/before.attr ]; then
        restore_attrs "$new"
    fi
    dump_attrs "$new" >/tmp/after.attr
    # ext4 directory iteration order can differ across filesystems.
    for side in before after; do
        awk '/^# file: /{p=$0;next} NF{print p "\t" $0}' "/tmp/$side.attr" >"/tmp/$side.keys"
        sort "/tmp/$side.keys" >"/tmp/$side.sorted"
    done
    cmp /tmp/before.sorted /tmp/after.sorted
    digest_files "$old" >/tmp/before.sum
    digest_files "$new" >/tmp/after.sum
    cmp /tmp/before.sum /tmp/after.sum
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
    arm bin/cp -a "$to/.houyi-apps-v1/clash_meta" "$f"
    cmp "$to/.houyi-apps-v1/clash_meta" "$f"
    [ -x "$f" ]
}

# Executed as a separate process with errexit. Each barrier leaves either the
# original selector or an entirely written and verified external filesystem.
stage_and_select() {
    local cfg="$from/upper/etc/config" temp="$to/.houyi-preparing"
    local next="$temp/upper/etc/config/fstab" pending="$cfg/.houyi-selector"
    plain_file "$from/.houyi-extroot-request" &&
        [ "$(cat "$from/.houyi-extroot-request")" = "$newid" ] || return 9
    source_ready || return 10
    eligible_target || return 11
    absent "$pending" || return 12
    mv -T "$from/.houyi-extroot-request" "$from/.houyi-extroot-used"
    sync
    copy_upper
    carry_core
    [ "$stop" != copy ] || return 41
    # Preserve unrelated UCI sections. Appending a separate named section is
    # accepted by block even with a disabled p22 placeholder present.
    {
        cat "$cfg/fstab"
        printf "\nconfig mount 'houyi_nss_extroot'\n"
        printf "\toption uuid '%s'\n\toption target '/overlay'\n\toption enabled '1'\n" "$newid"
    } > "$pending"
    [ "$(uci -q -c "$cfg" get network.lan.proto)" = static ]
    [ "$(uci -q -c "$cfg" get network.lan.device)" = br-lan ]
    # Rename over the new file instead of following an old hard link.
    arm bin/cp "$pending" "$temp/selector"
    mv -T "$temp/selector" "$next"
    cmp "$pending" "$next"
    [ "$(uci -q -c "$temp/upper/etc/config" get fstab.houyi_nss_extroot.uuid)" = "$newid" ]
    mkdir "$to/work"
    ln -s 2 "$to/.fs_state"
    mv -T "$temp/upper" "$to/upper"
    rmdir "$temp"
    sync
    umount "$to"
    [ "$stop" != select ] || return 42
    mv -T "$pending" "$cfg/fstab"
    sync
}

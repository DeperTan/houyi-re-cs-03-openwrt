#!/bin/sh
# SPDX-License-Identifier: GPL-2.0-only
# S10boot sources each defaults file in its own subshell. This runs after
# 11_network-migrate-bridges and 99-nss-topology, before S19nss and netifd.
# A deliberately narrow match. Do not guess from the address or eth1 alone.
umask 077

internal_overlay() {
    local b=/sys/class/block/mmcblk0p22
    awk '$2=="/overlay" { n++; ok=($1=="/dev/mmcblk0p22" && $3=="ext4" && $4~/^rw(,|$)/) }
         END { exit !(n==1 && ok) }' /proc/mounts || return 1
    grep -qx 'PARTNAME=rootfs_data' "$b/uevent" &&
        [ "$(cat "$b/start")" = 304674 ] && [ "$(cat "$b/size")" = 262144 ]
}

no_extroot() {
    local dir entries
    # Also cover an extroot which failed to mount this time. Treat ambiguous
    # fstab files and even disabled root targets as a reason to abstain.
    for dir in /etc/config /overlay/etc/config /overlay/upper/etc/config; do
        [ ! -L "$dir/fstab" ] || return 1
        [ -s "$dir/fstab" ] || continue
        entries=$(uci -q -c "$dir" show fstab) || return 1
        if printf '%s\n' "$entries" | grep -Eq "\\.target='?/(overlay/?)?'?$"; then
            return 1
        fi
    done
    return 0
}

dsa_ready() {
    local port
    [ -e /sys/class/net/eth1/dsa/tagging ] && [ ! -e /sys/class/net/eth0 ] &&
        [ -d /sys/class/net/wan ] || return 1
    for port in lan1 lan2 lan3; do
        [ -d "/sys/class/net/$port/lower_eth1" ] || return 1
    done
    for port in /sys/bus/mdio_bus/drivers/qca8k/*mdio*; do
        [ -e "$port" ] && return 0
    done
    return 1
}

get_net() { uci -q get "network.$1" 2>/dev/null || :; }

stock_network() {
    local key port sections
    [ "$(get_net lan.proto)" = static ] &&
        [ "$(get_net lan.ipaddr)" = 192.168.68.1 ] &&
        [ "$(get_net lan.netmask)" = 255.255.255.0 ] &&
        [ "$(get_net wan.proto)" = dhcp ] &&
        [ "$(get_net wan.ifname)" = eth0 ] &&
        [ "$(get_net wan6.proto)" = dhcpv6 ] &&
        [ "$(get_net wan6.ifname)" = '@wan' ] &&
        [ -z "$(get_net wan.device)$(get_net wan6.device)" ] || return 1
    for port in lan wan wan6; do
        case "$(get_net "$port.auto")" in ''|1) ;; *) return 1 ;; esac
        case "$(get_net "$port.disabled")" in ''|0) ;; *) return 1 ;; esac
    done

    # Match the whole section set. In particular, no VLAN, second bridge,
    # extra interface, policy rule or user route may be present.
    sections=$(uci -q show network) || return 1
    if printf '%s\n' "$sections" | grep -E '^network\.[^.]+=' |
        grep -Eqv '^network\.((lan|wan|wan6|loopback)=interface|globals=globals|@switch\[[01]\]=switch|@switch_ext\[[012]\]=switch_ext|@device\[0\]=device)$'; then
        return 1
    fi
    [ "$(get_net lan)" = interface ] && [ "$(get_net wan)" = interface ] &&
        [ "$(get_net wan6)" = interface ] || return 1
    [ "$(get_net loopback)" = interface ] && [ "$(get_net globals)" = globals ] &&
        [ "$(get_net '@switch[0].name')" = switch0 ] &&
        [ "$(get_net '@switch[1].name')" = switch1 ] &&
        [ "$(get_net '@switch[1].enable_vlan')" = 0 ] || return 1
    for key in 0 1 2; do
        [ "$(get_net "@switch_ext[$key].device")" = switch1 ] &&
            [ "$(get_net "@switch_ext[$key].port_id")" = "$((key + 1))" ] || return 1
    done

    case "$(get_net lan.device)" in
        br-lan)
            [ -z "$(get_net lan.ifname)" ] &&
                [ "$(get_net '@device[0].type')" = bridge ] &&
                [ "$(get_net '@device[0].name')" = br-lan ] &&
                [ "$(get_net '@device[0].ports')" = eth1 ] &&
                [ -z "$(get_net '@device[0].ifname')" ] ;;
        '')
            # An old upper layer can hide the bridge conversion script.
            [ "$(get_net lan.type)" = bridge ] && [ "$(get_net lan.ifname)" = eth1 ] &&
                [ -z "$(get_net '@device[0]')" ] ;;
        *) return 1 ;;
    esac
}

[ "$(cat /tmp/sysinfo/board_name)" = jdcloud,re-cs-03 ] || exit 0
internal_overlay && no_extroot || exit 0
[ -f /etc/config/network ] && [ ! -L /etc/config/network ] || exit 0
stock_network || exit 0
if ! dsa_ready || [ "$(uci -q get nss.general.topology)" != dsa ]; then
    logger -t houyi-r1 'Stock network matched but DSA unavailable. Network left unchanged.'
    exit 1
fi

# Finish earlier defaults first. S10boot commits all pending UCI deltas even
# when a later script fails. Stage our own edits privately on the same fs.
uci commit network || exit 1
stage=$(mktemp -d /etc/.houyi-r1.XXXXXX) || exit 1
trap 'rm -f "$stage/network" "$stage/delta/network"; rmdir "$stage/delta" "$stage" 2>/dev/null || :' EXIT
mkdir "$stage/delta" || exit 1
cp /etc/config/network "$stage/network" || exit 1
chmod 600 "$stage/network" || exit 1
# -P disables committing on this UCI build. Re-open the saved file without
# the staging delta path so pending values can never mask a failed commit.
edit() { uci -q -c "$stage" -t "$stage/delta" "$@"; }
saved() { uci -q -c "$stage" get "$1"; }
if [ -z "$(get_net lan.device)" ]; then
    edit add network device >/dev/null || exit 1
    edit set 'network.@device[0].type=bridge' || exit 1
    edit set 'network.@device[0].name=br-lan' || exit 1
    edit delete network.lan.type || exit 1
    edit delete network.lan.ifname || exit 1
    edit set network.lan.device=br-lan || exit 1
else
    edit delete 'network.@device[0].ports' || exit 1
fi
for port in lan1 lan2 lan3; do
    edit add_list "network.@device[0].ports=$port" || exit 1
done
for port in wan wan6; do
    edit delete "network.$port.ifname" || exit 1
    edit set "network.$port.device=wan" || exit 1
done
edit commit network || exit 1
[ "$(saved 'network.@device[0].ports')" = 'lan1 lan2 lan3' ] || exit 1
[ "$(saved network.lan.device)" = br-lan ] || exit 1
[ "$(saved network.lan.ipaddr)" = 192.168.68.1 ] || exit 1
[ "$(saved network.wan.device)" = wan ] || exit 1
[ "$(saved network.wan6.device)" = wan ] || exit 1

backup=/etc/houyi-r1
if [ ! -e "$backup" ]; then
    mkdir -m 700 "$backup" || exit 1
fi
[ -d "$backup" ] && [ ! -L "$backup" ] || exit 1
if [ ! -e "$backup/network.before" ]; then
    (set -C; cat /etc/config/network >"$backup/network.before") || exit 1
fi
[ -f "$backup/network.before" ] && [ ! -L "$backup/network.before" ] || exit 1
cmp "$backup/network.before" /etc/config/network || exit 1
sync
mv -f "$stage/network" /etc/config/network || exit 1
logger -t houyi-r1 'Migrated stock RE-CS-03 LAN and WAN bindings. LAN remains 192.168.68.1.'
exit 0

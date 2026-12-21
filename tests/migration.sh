#!/bin/sh
# SPDX-License-Identifier: GPL-2.0-only
# Isolated test root only. This script resets the fixture between cases.
set -e
test -f /test-only && test "$(cat /test-only)" = houyi-uci-regression || exit 90
test ! -e /dev/mmcblk0 && test ! -e /proc/self && test ! -e /etc/init.d/network || exit 91
test -f /tests/stock.network && test -f /config/firstboot-network.sh || exit 92
export PATH=/usr/sbin:/usr/bin:/sbin:/bin

defaults() { ( set +e; . "/etc/uci-defaults/$1" ) >/dev/null; }
apply_r1() { ( . /config/firstboot-network.sh ); }
mount_line() { echo "/dev/mmcblk0p$1 /overlay ext4 rw,relatime 0 0" >/proc/mounts; }
legacy() {
    cp /tests/stock.network /etc/config/network
    echo 'config system' >/etc/config/system
}
assert_net() { [ "$(uci -q get "network.$1")" = "$2" ] || { echo "FAIL $scenario $1"; exit 1; }; }
exercise() {
    scenario=$1
    echo "testing $scenario"
    uci -q revert network || :
    uci -q revert nss || :
    rm -f /etc/config/network /etc/config/system /etc/config/fstab /etc/houyi-r1/network.before
    rm -f /overlay/etc/config/fstab /overlay/upper/etc/config/fstab
    echo 'config defaults' >/etc/config/firewall
    cp /nss.base /etc/config/nss
    echo jdcloud,re-cs-03 >/tmp/sysinfo/board_name
    echo 304674 >/sys/class/block/mmcblk0p22/start
    touch /sys/class/net/eth1/dsa/tagging
    mount_line 22
    case "$scenario" in
        clean) ;;
        *) legacy ;;
    esac
    /bin/config_generate >/dev/null
    defaults 01-houyi-nss-host-first
    case "$scenario" in raw) ;; *) defaults 11_network-migrate-bridges ;; esac
    case "$scenario" in
        pending) ;;
        *) defaults 14_migrate-dhcp-release ;;
    esac
    defaults 98-nss-offload
    defaults 99-nss-topology

    expected=skip
    case "$scenario" in
        stock|pending|raw) expected=repair ;;
        clean) assert_net '@device[0].ports' 'lan1 lan2 lan3' ;;
        custom) uci set network.lan.ipaddr=192.0.2.1 ;;
        p23) mount_line 23 ;;
        root) printf "config mount\n option target '/'\n option device '/dev/mmcblk0p23'\n" >/overlay/etc/config/fstab ;;
        overlay) printf "config mount\n option target '/overlay'\n option enabled '1'\n" >/overlay/upper/etc/config/fstab ;;
        disabled-mount) printf "config mount\n option target '/overlay'\n option enabled '0'\n" >/etc/config/fstab ;;
        bad-fstab) echo "garbage" >/etc/config/fstab ;;
        board) echo jdcloud,other >/tmp/sysinfo/board_name ;;
        wrong-layout) echo 1234 >/sys/class/block/mmcblk0p22/start ;;
        off) uci set network.wan.auto=0 ;;
        disabled) uci set network.wan6.disabled=1 ;;
        proto) uci set network.wan.proto=pppoe ;;
        alias) uci set network.wan6.ifname=eth0 ;;
        extra) uci set network.guest=interface ;;
        vlan) uci add network bridge-vlan >/dev/null ;;
        second-bridge) uci add network device >/dev/null ;;
        ports) uci add_list 'network.@device[0].ports=lan1' ;;
        missing-signature) uci delete 'network.@switch_ext[2]' ;;
        no-dsa) rm /sys/class/net/eth1/dsa/tagging; expected=retry ;;
        trunk) uci set nss.general.topology=lan-trunk; expected=retry ;;
        collision) mkdir -p /etc/houyi-r1; echo preserve >/etc/houyi-r1/network.before; expected=retry ;;
        *) exit 3 ;;
    esac
    uci export network >/tmp/before
    rc=0
    apply_r1 || rc=$?
    # Mimic S10boot even on failure. A partial LAN/WAN edit must not survive.
    uci commit
    uci export network >/tmp/after
    case "$expected" in
        repair)
            test "$rc" = 0
            assert_net '@device[0].ports' 'lan1 lan2 lan3'
            assert_net lan.device br-lan
            assert_net lan.ipaddr 192.168.68.1
            assert_net wan.device wan
            assert_net wan6.device wan
            for x in lan wan wan6; do
                if uci -q get network.$x.ifname >/dev/null;then exit 4;fi
            done
            grep -q 'eth1' /etc/houyi-r1/network.before
            cp /etc/houyi-r1/network.before /tmp/saved
            apply_r1
            uci commit
            uci export network >/tmp/twice
            cmp /tmp/twice /tmp/after
            cmp /tmp/saved /etc/houyi-r1/network.before ;;
        skip|retry)
            if [ "$expected" = retry ]; then test "$rc" != 0; else test "$rc" = 0; fi
            cmp /tmp/before /tmp/after
            if [ "$scenario" = collision ]; then
                grep -qx preserve /etc/houyi-r1/network.before
            else
                test ! -e /etc/houyi-r1/network.before
            fi ;;
    esac
}

n=0
for x in stock pending raw clean custom p23 root overlay disabled-mount bad-fstab board wrong-layout off disabled proto alias extra vlan second-bridge ports missing-signature no-dsa trunk collision; do
    exercise "$x"
    n=$((n + 1))
done
echo "PASS $n cases"

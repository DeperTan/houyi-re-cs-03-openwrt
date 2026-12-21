#!/bin/sh
# SPDX-License-Identifier: GPL-2.0-only
# Run in the disposable tests/run-on-r1.sh fixture with the three r2 hooks
# installed at their final paths. No live devices or mounted /proc allowed.
set -e
test -f /test-only && test "$(cat /test-only)" = houyi-uci-regression || exit 90
test ! -e /dev/mmcblk0 && test ! -e /proc/self && test ! -e /etc/init.d/network || exit 91
export PATH=/usr/sbin:/usr/bin:/sbin:/bin
board=/etc/board.d/99-z-houyi-lan
r1=/etc/uci-defaults/99-zz-houyi-r1-network
r2=/etc/uci-defaults/99-zzz-houyi-lan
marker=/tmp/houyi-r2-migrated
for file in "$board" "$r1" "$r2" /tests/stock.network /nss.base; do
    test -s "$file" || exit 92
done

run_hook() { ( set +e; . "$1" ) >/dev/null; }
assert_net() {
    test "$(uci -q get "network.$1")" = "$2" || { echo "FAIL $scenario $1"; exit 1; }
}
prepare() {
    uci -q revert network || :
    uci -q revert nss || :
    rm -f "$marker" /etc/board.json /etc/board-base.json /tmp/sysinfo/board.json /tmp/board.json
    rm -f /etc/config/network /etc/config/system /etc/config/fstab /etc/houyi-r1/network.before
    rm -f /overlay/etc/config/fstab /overlay/upper/etc/config/fstab
    echo jdcloud,re-cs-03 >/tmp/sysinfo/board_name
    echo 304674 >/sys/class/block/mmcblk0p22/start
    touch /sys/class/net/eth1/dsa/tagging
    echo '/dev/mmcblk0p22 /overlay ext4 rw,relatime 0 0' >/proc/mounts
    echo 'config defaults' >/etc/config/firewall
    cp /nss.base /etc/config/nss
    if [ "$scenario" != clean ]; then
        cp /tests/stock.network /etc/config/network
        echo 'config system' >/etc/config/system
    fi
    /bin/config_generate >/dev/null
    run_hook /etc/uci-defaults/01-houyi-nss-host-first
    if [ "$scenario" != raw ]; then
        run_hook /etc/uci-defaults/11_network-migrate-bridges
    fi
    run_hook /etc/uci-defaults/14_migrate-dhcp-release
    run_hook /etc/uci-defaults/98-nss-offload
    run_hook /etc/uci-defaults/99-nss-topology
}

exercise() {
    scenario=$1
    echo "testing LAN $scenario"
    prepare
    case "$scenario" in
        clean)
            assert_net lan.ipaddr 192.168.69.1/24
            assert_net '@device[0].ports' 'lan1 lan2 lan3'
            assert_net wan.device wan ;;
        custom) uci set network.lan.ipaddr=192.0.2.1 ;;
        p23) echo '/dev/mmcblk0p23 /overlay ext4 rw,relatime 0 0' >/proc/mounts ;;
        no-dsa) rm /sys/class/net/eth1/dsa/tagging ;;
        stock|raw|existing-r1|changed|wrong-board|missing-backup) ;;
        *) exit 3 ;;
    esac
    uci export network >/tmp/lan-original
    rc=0
    run_hook "$r1" || rc=$?
    if [ "$scenario" = no-dsa ]; then test "$rc" != 0; else test "$rc" = 0; fi
    case "$scenario" in
        clean|custom|p23|no-dsa)
            test ! -e "$marker"
            test ! -e /etc/houyi-r1/network.before
            uci export network >/tmp/lan-unchanged
            cmp /tmp/lan-original /tmp/lan-unchanged ;;
        *)
            test -f "$marker"
            assert_net lan.ipaddr 192.168.68.1
            assert_net '@device[0].ports' 'lan1 lan2 lan3'
            grep -q 192.168.68.1 /etc/houyi-r1/network.before
            cp /etc/houyi-r1/network.before /tmp/lan-backup ;;
    esac
    case "$scenario" in
        existing-r1)
            # Simulate the next boot with the migrated config and backup intact.
            rm "$marker"
            /bin/config_generate >/dev/null
            run_hook "$r1"
            test ! -e "$marker" ;;
        changed) uci set network.lan.ipaddr=192.0.2.17 ;;
        wrong-board)
            echo jdcloud,other >/tmp/sysinfo/board_name
            CFG=/tmp/lan-other-board
            rm -f "$CFG"
            run_hook "$board"
            test ! -e "$CFG" ;;
        missing-backup) rm /etc/houyi-r1/network.before ;;
    esac
    uci export network >/tmp/lan-before
    run_hook "$r2"
    uci commit
    test ! -e "$marker"
    uci export network >/tmp/lan-after
    case "$scenario" in
        stock|raw)
            assert_net lan.ipaddr 192.168.69.1
            assert_net lan.netmask 255.255.255.0
            sed "s/option ipaddr '192\.168\.68\.1'/option ipaddr '192.168.69.1'/" /tmp/lan-before >/tmp/lan-expected
            cmp /tmp/lan-expected /tmp/lan-after
            cmp /tmp/lan-backup /etc/houyi-r1/network.before ;;
        *) cmp /tmp/lan-before /tmp/lan-after ;;
    esac
    run_hook "$r2"
    uci commit
    uci export network >/tmp/lan-twice
    cmp /tmp/lan-after /tmp/lan-twice
}

n=0
for scenario in clean stock raw existing-r1 custom p23 no-dsa changed wrong-board missing-backup; do
    exercise "$scenario"
    n=$((n + 1))
done
echo "PASS $n LAN cases"

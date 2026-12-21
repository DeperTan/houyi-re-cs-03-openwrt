#!/bin/sh
# SPDX-License-Identifier: GPL-2.0-only
# Run on the host after U-Boot has finished and Ethernet is back on LAN.
set -eu
cd "$(dirname "$0")"
router=${1:-192.168.69.1}
case "$router" in ''|*[!0-9.]*) echo 'Use the LAN IPv4 address' >&2; exit 2;; esac
echo "$router" | awk -F. '
    NF!=4 {exit 2}
    {for(i=1;i<=4;i++) if($i !~ /^[0-9]+$/ || $i>255 || $i~/^0./) exit 2}
    $1==10 || ($1==192 && $2==168) || ($1==172 && $2>=16 && $2<=31) {ok=1}
    END{if(!ok) exit 2}'
file=mihomo-linux-arm64-v1.19.34.gz
hash=daaf78a6240a282cdfd75bcbf98fe321f6bd52765cc29e79f344191198f0b50f
if command -v sha256sum >/dev/null; then sum=$(sha256sum "$file")
else sum=$(shasum -a 256 "$file"); fi
[ "${sum%% *}" = "$hash" ] || { echo 'Unexpected application file' >&2; exit 1; }
set -- -T -o ConnectTimeout=10 -o ClearAllForwardings=yes
if [ -n "${CODEX_SECRETS_DIR:-}" ]; then
    set -- "$@" -o "UserKnownHostsFile=$CODEX_SECRETS_DIR/houyi-offline-known-hosts"
fi
set -- "$@" "root@$router"
status=$(ssh "$@" 'grep -qx jdcloud,re-cs-03 /tmp/sysinfo/board_name && grep -qx r2-06b821c3 /rom/etc/openwrt_version && test -x /rom/usr/sbin/houyi-apps || exit 7; if test -s /etc/openclash/core/clash_meta; then echo PRESERVE; else echo INSTALL; fi')
case "$status" in
    PRESERVE) echo 'Keeping the existing OpenClash core.' ;;
    INSTALL) ssh "$@" /rom/usr/sbin/houyi-apps install <"$file" ;;
    *) echo 'Unexpected router response' >&2; exit 1 ;;
esac

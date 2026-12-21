#!/bin/sh
# SPDX-License-Identifier: GPL-2.0-only
# Linux or macOS. Run from the extracted bundle before entering U-Boot.
# Usage: sh stage-r3.sh [ROUTER [ETHERNET [KEY_FILENAME]]] or --verify-only
set -eu
export LC_ALL=C
cd "$(dirname "$0")"
fail() { echo "$*" >&2; exit 1; }
sha() {
    if command -v sha256sum >/dev/null; then sha256sum "$1"
    else shasum -a 256 "$1"; fi
}
archive=r3-apps.tar
receiver=stage-r3-device.sh
[ -s "$archive" ] && [ -f "$archive" ] && [ -s "$receiver" ] && [ -f "$receiver" ] ||
    fail 'Missing archive or receiver'
size=$(wc -c < "$archive" | tr -d '[:space:]')
n=$(wc -c < "$receiver" | tr -d '[:space:]')
[ "$n" -le 65536 ] && ! grep -q "$(printf '\r')" "$receiver" || fail 'Expected an LF receiver script'
check=$(sha "$archive")
digest=${check%% *}
[ "$(sed 's/'"$(printf '\r')"'$//' "$archive.sha256")" = "$digest  $archive" ] ||
    fail 'Unexpected archive checksum'
check=$(sha "$receiver")
script_digest=${check%% *}
echo "Offline archive verified. SHA256 $digest"
[ "${1:-}" != --verify-only ] || exit 0
router=${1:-192.168.69.1}
ethernet=${2:-}
identity=${3:-}
case "$router" in ''|*[!0-9.]*) fail 'Use the router LAN IPv4 address';; esac
echo "$router" | awk -F. '
    NF!=4 {exit 2}
    {for(i=1;i<=4;i++) if($i !~ /^[0-9]+$/ || $i>255 || $i~/^0./) exit 2}
    $1==10 || ($1==192 && $2==168) || ($1==172 && $2>=16 && $2<=31) {ok=1}
    END{if(!ok) exit 2}' || fail 'Use a private LAN IPv4 address'
case "$(uname -s)" in
    Linux)
        route=$(ip -4 route get "$router") || fail 'No route'
        case " $route " in *" via "*) fail 'Use a direct wired link';; esac
        dev=$(echo "$route" | awk '{for(i=1;i<NF;i++) if($i=="dev"){print $(i+1);exit}}')
        src=$(echo "$route" | awk '{for(i=1;i<NF;i++) if($i=="src"){print $(i+1);exit}}')
        nic=/sys/class/net/$dev
        [ -d "$nic/device" ] && [ "$(cat "$nic/type")" = 1 ] &&
            [ ! -d "$nic/wireless" ] && [ ! -e "$nic/phy80211" ] || fail 'Use physical Ethernet'
        ;;
    Darwin)
        route=$(/sbin/route -n get "$router") || fail 'No route'
        case "$route" in *GATEWAY*) fail 'Use a direct wired link';; esac
        dev=$(echo "$route" | awk '$1=="interface:"{print $2;exit}')
        /sbin/ifconfig "$dev" | grep -q 'media: .*base' || fail 'Use physical Ethernet'
        src=$(/usr/sbin/ipconfig getifaddr "$dev")
        ;;
    *) fail 'Run on Linux, macOS or use stage-r3.ps1 for Windows';;
esac
[ -n "$dev" ] && [ -n "$src" ] && [ "${ethernet:-$dev}" = "$dev" ] || fail 'Wrong Ethernet route'
root=${CODEX_SECRETS_DIR:?Set CODEX_SECRETS_DIR to a private directory for known hosts}
case "$root" in *[[:space:]]*|*'%'*|*'$'*|*'"'*|*"'"*) fail 'Use a simple SSH secrets path';; esac
[ "${root#/}" != "$root" ] && [ -d "$root" ] || fail 'Use an absolute secrets directory'
key=none
if [ -n "$identity" ]; then
    case "$identity" in .*|*[!a-zA-Z0-9_.-]*) fail 'Use a key filename inside CODEX_SECRETS_DIR';; esac
    key=$root/$identity
    [ -f "$key" ] || fail 'Missing key'
fi
set -- -F none -T -b "$src" -o ConnectTimeout=10 -o ClearAllForwardings=yes \
    -o IdentityAgent=none -o IdentitiesOnly=yes -o "IdentityFile=$key" \
    -o GlobalKnownHostsFile=none -o StrictHostKeyChecking=ask \
    -o "UserKnownHostsFile=$root/houyi-offline-known-hosts" "root@$router"
echo "Staging on $router over $dev. Verify the SSH host fingerprint if prompted."
# Consume the first n bytes as the receiver. The binary archive follows on stdin.
cat "$receiver" "$archive" | ssh "$@" "set -eu; umask 077; f=\$(mktemp /tmp/houyi-stage.XXXXXX);
    trap 'rm -f \$f' EXIT; dd bs=1 count=$n >\$f 2>/dev/null;
    printf '$script_digest  %s\n' \$f | sha256sum -c - >/dev/null;
    sh \$f $digest $size" || fail 'Staging failed. Do not enter U-Boot yet.'
echo 'Staging complete. Proceed to U-Boot. Keep the overlay intact when flashing r3.'

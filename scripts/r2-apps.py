#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-only
"""Prepare offline application defaults. Do not start a second DNS or proxy service."""
import hashlib
from pathlib import Path
import subprocess

CONFIG = Path(__file__).resolve().parents[1] / 'config'


def put(tree, name, data, mode=0o644):
    dest = tree / name
    if dest.exists() or dest.is_symlink():
        raise ValueError(f'Unexpected file in base image: {name}')
    dest.write_bytes(data)
    dest.chmod(mode)


def apply(tree):
    # This build uses the standard LuCI/SmartDNS settings, with DNS capture
    # left to the administrator. Keep DHCP and the web server unchanged.
    smart = tree / 'etc/config/smartdns'
    original = smart.read_text()
    opt = "option 'enabled' '0'"
    if original.count(opt) != 1:
        raise ValueError('SmartDNS defaults changed')
    smart.write_text(original.replace(opt, opt +
                     "\n\toption 'port' '6053'\n\toption 'auto_set_dnsmasq' '0'", 1))
    pw = tree / 'etc/uci-defaults/luci-app-passwall2'
    content = pw.read_text()
    for pair in ('dhcp.@dnsmasq[0].localuse=1', 'uhttpd.main.max_requests=50'):
        name = pair.split('.')[0]
        old = f'\tset {pair}\n\tcommit {name}\n'
        if content.count(old) != 1:
            raise ValueError('PassWall2 defaults changed')
        content = content.replace(old, '')
    pw.write_text(content)
    subprocess.run(['/bin/sh', '-n', pw], check=True)
    # Only nlbwmon runs unconditionally. Its default database is in RAM.
    # Existing explicit enable settings, if any, are retained on upgrade.
    rc = tree / 'etc/rc.d'
    (rc / 'S60nlbwmon').symlink_to('../init.d/nlbwmon')
    for name in ('smartdns', 'passwall2', 'passwall2_server', 'adblock-fast', 'miniupnpd'):
        if list(rc.glob('S??' + name)):
            raise ValueError(f'Unexpected autostart: {name}')
    for name in ('usr/bin/xray', 'usr/bin/geoview', 'usr/share/v2ray/geoip.dat',
                 'usr/share/v2ray/geosite.dat', 'usr/share/passwall2/0_default_config',
                 'usr/lib/lua/luci/i18n/passwall2.zh-cn.lmo', 'usr/sbin/smartdns'):
        if not (tree / name).is_file():
            raise ValueError(f'Missing application file: {name}')
    # Stock layout gives U-Boot only 60 MiB for rootfs. The host transfers
    # the checksum-pinned Mihomo payload over SSH after the router boots.
    script = (CONFIG / 'houyi-apps.sh').read_bytes()
    subprocess.run(['/bin/sh', '-n'], input=script, check=True)
    put(tree, 'usr/sbin/houyi-apps', script, 0o755)
    put(tree, 'etc/init.d/houyi-apps', b"""#!/bin/sh /etc/rc.common
START=17
start() {
    /usr/sbin/houyi-apps restore || logger -t houyi-apps 'No offline core restored. See offline installation instructions.'
}
""", 0o755)
    (rc / 'S17houyi-apps').symlink_to('../init.d/houyi-apps')
    # Modules are built for this specific 6.18.66 kernel, never taken from
    # the rolling binary target feed. Refuse to emit an incomplete release.
    moddir = CONFIG / 'r2-modules'
    sums = dict(line.split()[::-1] for line in (moddir / 'SHA256SUMS').read_text().splitlines())
    for mod in ('nf_socket_ipv4', 'nf_socket_ipv6', 'nft_socket'):
        filename = mod + '.ko'
        data = (moddir / filename).read_bytes()
        if hashlib.sha256(data).hexdigest() != sums[filename] or b'vermagic=6.18.66 ' not in data:
            raise ValueError(f'Wrong module: {filename}')
        put(tree, 'lib/modules/6.18.66/' + filename, data)
    put(tree, 'etc/modules.d/nf-socket', b'nf_socket_ipv4\nnf_socket_ipv6\n')
    put(tree, 'etc/modules.d/nft-socket', b'nft_socket\n')

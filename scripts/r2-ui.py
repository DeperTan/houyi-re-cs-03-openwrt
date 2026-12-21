#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-only
"""Apply LuCI defaults to a trusted, unpacked Houyi r2 image."""
from pathlib import Path


# S10boot sources each hook once, then commits UCI and removes successful
# hooks. Never force a language on subsequent requests or subsequent boots.
LANGUAGE = """#!/bin/sh
# SPDX-License-Identifier: GPL-2.0-only
[ "$(uci -q get luci.main)" = core ] || exit 1
lang=$(uci -q get luci.main.lang) || lang=
case "$lang" in
    ''|auto) uci -q set luci.main.lang=en || exit 1 ;;
esac
exit 0
"""
CACHE = ("self.env.pkgs_update_time = stat('/lib/apk/db/installed')?.mtime ?? "
         "stat('/usr/lib/opkg/status')?.mtime ?? 0;")
CACHE_VERSION = 'self.env.pkgs_update_time = `${self.env.pkgs_update_time}-houyi-r2-ui1`;'


def apply(tree):
    """Set English and full menus by default without discarding user choices."""
    root = Path(tree)
    core = root / "etc/config/luci"
    menu = root / "www/luci-static/resources/menu-kucat.js"
    runtime = root / "usr/share/ucode/luci/runtime.uc"
    hook = root / "etc/uci-defaults/zz-houyi-r2-language"
    for path in (core, menu, runtime):
        if path.is_symlink() or not path.is_file():
            raise ValueError(f"Expected a regular file: {path}")
    if hook.is_symlink() or hook.exists():
        raise ValueError(f"Unexpected existing language hook: {hook}")

    config, js, uc = (path.read_text(encoding="utf-8") for path in (core, menu, runtime))
    if config.count("option lang 'auto'") != 1 or "config core 'main'" not in config:
        raise ValueError("Unexpected r2 LuCI defaults")
    if (js.count("currentCategory:'allmenu',") != 1 or
            js.count("'luci-menu-category'") != 2 or
            "getItem('luci-menu-category')" not in js or
            "setItem('luci-menu-category',category)" not in js):
        raise ValueError("Unexpected r2 KuCat preference code")
    if uc.count(CACHE) != 1 or CACHE_VERSION in uc:
        raise ValueError("Unexpected r2 LuCI cache version code")

    # Isolate both reads and writes. Leave the previous theme key intact,
    # and keep this key stable when the firmware is upgraded again.
    js = js.replace("'luci-menu-category'", "'houyi-menu-category-v1'")
    # Both images have reproducible (identical) mtimes. Keep APK-triggered
    # cache invalidation while giving clients a fresh URL for the new JS.
    uc = uc.replace(CACHE, CACHE + "\n\t" + CACHE_VERSION)
    core.write_bytes(config.replace("option lang 'auto'", "option lang 'en'").encode())
    menu.write_bytes(js.encode())
    runtime.write_bytes(uc.encode())
    hook.write_bytes(LANGUAGE.encode())
    hook.chmod(0o755)

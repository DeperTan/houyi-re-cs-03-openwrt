#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-only
"""Produce the Houyi r2 application edition offline, from the released r1."""
import hashlib
import json
import os
from pathlib import Path
import runpy
import shutil
import struct
import subprocess
import sys
import tempfile
import zlib

HERE = Path(__file__).resolve().parent
CONFIG = HERE.parent / "config"
r1 = runpy.run_path(str(HERE / "repack-r1.py"))
require, manifest = r1["require"], r1["manifest"]
OFFSET, R1, R2 = r1["OFFSET"], r1["R1"], b"r2-06b821c3"
SHA = "1eccd3716ab95af4b416a6345a53df126510256b7d6cc365eba9a9fcef3a1930"
APPS = ("acl", "ddns", "filemanager", "package-manager", "watchcat", "wifischedule",
        "smartdns", "nlbwmon", "upnp", "adblock-fast", "passwall2")
REQUEST = [pkg for x in APPS for pkg in ("luci-app-" + x, "luci-i18n-" + x + "-zh-cn")]
EXTRA = set(("watchcat wifischedule ddns-scripts ddns-scripts-services resolveip "
             "smartdns miniupnpd-nftables libcap-ng nlbwmon luci-lib-chartjs adblock-fast "
             "tcping geoview v2ray-geoip v2ray-geosite xray-core chinadns-ng coreutils "
             "coreutils-base64 coreutils-nohup coreutils-timeout libuci-lua lyaml").split())
CORE = "houyi-openclash-core"
STAGED = {"etc/openclash/core", "etc/openclash/core/clash_meta", "lib/apk/packages/" + CORE + ".list"}
LINKS = {"usr/lib/libcap-ng.so": "libcap-ng.so.0.0.0",
         "usr/lib/libcap-ng.so.0": "libcap-ng.so.0.0.0", "usr/sbin/nlbw": "nlbwmon"}
SCRIPTS = {
    "houyi-lan.board": "etc/board.d/99-z-houyi-lan",
    "houyi-lan.defaults": "etc/uci-defaults/99-zzz-houyi-lan",
    "houyi-storage.init": "etc/init.d/houyi-storage",
}


def replace(path, old, new):
    data = path.read_text()
    require(data.count(old) == 1, f"Unexpected pattern count for {path.name}")
    path.write_text(data.replace(old, new))


def versions(tree):
    packages = {}
    for entry in (tree / "lib/apk/db/installed").read_text().strip().split("\n\n"):
        parts = dict(line.split(":", 1) for line in entry.splitlines() if line[:2] in ("P:", "V:"))
        require(parts["P"] not in packages, "Duplicate package")
        packages[parts["P"]] = parts["V"]
    return packages


def install(target, cache, work):
    # Static QEMU cannot report inode replacement to host fakeroot. Work on a
    # disposable copy outside the fakeroot preload. Copy back only the known
    # APK database deltas and new package files, keeping original inodes.
    tree = work / "apk-root"
    subprocess.run(["cp", "-a", target, tree], check=True,
                   env={k: v for k, v in os.environ.items() if k != "LD_PRELOAD"})
    # Work exclusively from the locked subset. apk verifies the signed ADB
    # indexes with r1's own keys, and checks package identities against them.
    pkgdir = work / "verified"
    for line in (CONFIG / "r2-apk.sha256").read_text().splitlines():
        digest, filename = line.split()
        dest = pkgdir / filename
        dest.parent.mkdir(exist_ok=True, parents=True)
        data = (cache / filename).read_bytes()
        require(hashlib.sha256(data).hexdigest() == digest, f"Wrong SHA-256: {filename}")
        dest.write_bytes(data)
    # Keep the additional feed key in the disposable root only. Use the
    # matching vendor index first when multiple feeds share a version string.
    feeds = [pkgdir / name / "packages.adb" for name in
             ("passwall2", "passwall_packages", "base", "luci", "packages")]
    require(len(list(pkgdir.glob("*/*.apk"))) == 45, "Wrong cache")
    repos = work / "repositories"
    repos.write_text("".join(str(p) + "\n" for p in feeds))
    cmd = ["qemu-aarch64-static", "-U", "LD_PRELOAD", "-U", "LD_LIBRARY_PATH",
           "-L", tree, tree / "usr/bin/apk", "--root", tree,
           "--arch", "aarch64_cortex-a53", "--repositories-file", repos, "--no-network"]
    prev = versions(tree)
    before = manifest(tree)
    subprocess.run([*cmd, "verify", *feeds[2:]], check=True)
    key = tree / "etc/apk/keys/apk.pub"
    require(not key.exists(), "Third party key already present")
    shutil.copyfile(pkgdir / "apk.pub", key)
    subprocess.run([*cmd, "verify", *feeds[:2]], check=True)
    subprocess.run([*cmd, "del", "--no-scripts", CORE], check=True)
    subprocess.run([*cmd, "add", "--no-scripts", *REQUEST, "xray-core", "chinadns-ng",
                    "v2ray-geosite=202612102204.1", "v2ray-geoip=202612100020.1"], check=True)
    key.unlink()
    (tree / "lib/apk/db/lock").unlink(missing_ok=True)
    (tree / "tmp/log/apk.log").unlink(missing_ok=True)
    if (tree / "tmp/log").exists():
        (tree / "tmp/log").rmdir()
    after = manifest(tree)
    require(before.keys() - after.keys() == STAGED, "Unexpected removal")
    changed = {key for key in before.keys() & after.keys() if before[key] != after[key]}
    require(changed == {"etc/apk/world", "lib/apk/db/installed", "lib/apk/db/scripts.tar.gz"},
            f"Unexpected changes by apk: {sorted(changed)}")
    now = versions(tree)
    require(len(prev) == 285 and CORE in prev and CORE not in now, "Core relocation failed")
    del prev[CORE]
    require(len(now) == 329 and prev.items() <= now.items()
            and now.keys() - prev.keys() == set(REQUEST) | EXTRA, "Unexpected package change")
    for name in APPS:
        pkg = "luci-app-" + name
        if name == "passwall2":
            require((tree / "usr/lib/lua/luci/controller/passwall2.lua").is_file()
                    and (tree / "usr/share/rpcd/acl.d/luci-app-passwall2.json").is_file(),
                    "Missing Lua controller")
            continue
        menus = json.loads((tree / f"usr/share/luci/menu.d/{pkg}.json").read_text())
        acl = json.loads((tree / f"usr/share/rpcd/acl.d/{pkg}.json").read_text())
        require(acl and menus, "Missing ACL or menu")
        for entry in menus.values():
            action = entry.get("action", {})
            if action.get("type") == "view":
                require((tree / ("www/luci-static/resources/view/" + action["path"] + ".js")).is_file(),
                        f"Missing LuCI view: {name}")
        require((tree / f"usr/lib/lua/luci/i18n/{name}.zh-cn.lmo").stat().st_size > 0,
                f"Missing translation: {name}")
    require(not any(str(work).encode() in (tree / k).read_bytes()
                    for k in changed | (after.keys() - before.keys())
                    if not (tree / k).is_symlink() and (tree / k).is_file()), "Embedded build path")
    for key in sorted(STAGED, reverse=True):
        path = target / key
        path.rmdir() if path.is_dir() else path.unlink()
    for key in sorted(changed | (after.keys() - before.keys())):
        src, dest = tree / key, target / key
        require(not dest.is_symlink(), f"Unexpected destination symlink: {key}")
        if src.is_symlink():
            require(os.readlink(src) == LINKS.get(key), f"Unexpected APK symlink: {key}")
            dest.symlink_to(LINKS[key])
            continue
        if src.is_dir():
            dest.mkdir()
        else:
            require(src.is_file(), f"Unexpected APK inode: {key}")
            shutil.copyfile(src, dest)
        dest.chmod(src.stat().st_mode & 0o777)


def defaults(tree):
    for name in r1["VERSION_FILES"]:
        path = tree / name
        old = path.read_bytes()
        if name != "etc/banner":
            require(R1 in old, "Missing revision")
        path.write_bytes(old.replace(R1, R2))
    hook = tree / r1["HOOK"]
    require(hook.read_bytes() == (CONFIG / "firstboot-network.sh").read_bytes(), "Wrong r1 hook")
    replace(hook, "logger -t houyi-r1 'Migrated stock RE-CS-03 LAN and WAN bindings. LAN remains 192.168.68.1.'",
            "touch /tmp/houyi-r2-migrated || exit 1\nlogger -t houyi-r2 'Migrated stock LAN and WAN bindings.'")
    for name, dest in SCRIPTS.items():
        require(not (tree / dest).exists(), f"Duplicate overlay file {dest}")
        shutil.copyfile(CONFIG / name, tree / dest)
        (tree / dest).chmod(0o755)
    for f in [hook, *(tree / d for d in SCRIPTS.values())]:
        require(b"\r" not in f.read_bytes(), "Use LF endings")
        subprocess.run(["/bin/sh", "-n", f], check=True)
    (tree / "etc/config/houyi").write_text("config storage 'storage'\n\toption mode 'ro'\n")
    (tree / "etc/rc.d/S15houyi-storage").symlink_to("../init.d/houyi-storage")
    for name, dest in {
        "houyi-storage.menu.json": "usr/share/luci/menu.d/houyi-storage.json",
        "houyi-storage.acl.json": "usr/share/rpcd/acl.d/houyi-storage.json",
        "houyi-storage.js": "www/luci-static/resources/view/system/houyi-storage.js",
    }.items():
        src = CONFIG / "luci" / name
        if name.endswith(".json"):
            json.loads(src.read_text())
        require(not (tree / dest).exists(), f"Duplicate LuCI file {dest}")
        shutil.copyfile(src, tree / dest)
        (tree / dest).chmod(0o644)
    # No implicit ping_reboot rule and no automatic activation of new services.
    (tree / "etc/config/watchcat").write_text("# Configure a rule and enable the service explicitly.\n")
    for service in ("watchcat", "wifi_schedule", "ddns"):
        require(not list((tree / "etc/rc.d").glob("[SK]??" + service)), f"Autostart: {service}")
    # Prefer the full menu but let the browser remember the user's selection.
    replace(tree / "www/luci-static/resources/menu-kucat.js",
            "currentCategory:'basic',", "currentCategory:'allmenu',")
    replace(tree / "etc/apk/repositories.d/distfeeds.list",
            "https://downloads.openwrt.org/snapshots/packages/aarch64_cortex-a53/nss/packages.adb\n", "")


def build(source, cache, work):
    base = source.read_bytes()
    require(hashlib.sha256(base).hexdigest() == SHA, "Expected the released r1 factory.bin")
    epoch, start = r1["check_image"](base, R1)
    original, tree = work / "r1.bin", work / "root"
    original.write_bytes(base)
    r1["extract"](original, tree)
    install(tree, cache, work)
    defaults(tree)
    runpy.run_path(str(HERE / "r2-ui.py"))["apply"](tree)
    runpy.run_path(str(HERE / "r2-apps.py"))["apply"](tree)
    expected = manifest(tree)
    sq = work / "root.sq"
    subprocess.run(["mksquashfs", tree, sq, "-quiet", "-no-progress", "-noappend", "-all-root",
                    "-no-xattrs", "-nopad", "-comp", "xz", "-b", "262144", "-processors", "6",
                    "-all-time", str(epoch), "-mkfs-time", str(epoch)], check=True)
    meta = base[start:-16]
    require(meta.count(R1) == 1, "Unexpected revision")
    prefix = base[:OFFSET] + sq.read_bytes() + meta.replace(R1, R2)
    data = prefix + b"FWx0" + struct.pack(">I", zlib.crc32(prefix) ^ 0xffffffff) + base[-8:]
    require(r1["check_image"](data, R2) == (epoch, OFFSET + sq.stat().st_size)
            and base[:OFFSET] == data[:OFFSET], "Image verification failed")
    candidate, extracted = work / "r2.bin", work / "check"
    candidate.write_bytes(data)
    old, new = r1["image_modes"](original), r1["image_modes"](candidate)
    require(all(new.get(k) == v for k, v in old.items() if k.lstrip("/") not in STAGED),
            "Ownership or permissions changed")
    require(all(new[k][1] == "0/0" for k in new.keys() - old.keys()), "Wrong new owner")
    r1["extract"](candidate, extracted)
    actual = manifest(extracted)
    diff = [k for k in actual.keys() | expected.keys() if actual.get(k) != expected.get(k)]
    require(not diff, f"Read-back manifest mismatch: {sorted(diff)[:10]}")
    return data


def main():
    require(len(sys.argv) == 4 and os.environ.get("FAKEROOTKEY"),
            "Usage: bash scripts/repack-r2.sh INPUT-R1.bin APK-CACHE OUTPUT-R2.bin")
    source, cache, out = map(Path, sys.argv[1:])
    require(out.resolve() != source.resolve() and not out.is_symlink(), "Invalid output")
    with tempfile.TemporaryDirectory(prefix="houyi-r2-build-", dir="/tmp") as tmp:
        data = build(source, cache, Path(tmp))
    if not out.exists():
        with out.open("xb") as f:
            f.write(data)
    require(out.is_file() and out.read_bytes() == data, "Existing output differs, not overwritten")
    print(f"{hashlib.sha256(data).hexdigest()}  {out.name}")


if __name__ == "__main__":
    main()

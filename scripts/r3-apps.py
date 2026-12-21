#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-only
"""Install the locked OpenWrt additions on a disposable copy of the r2 root."""

import hashlib
import io
import tarfile
import os
from pathlib import Path, PurePosixPath
import re
import runpy
import shutil
import stat
import subprocess


HERE = Path(__file__).resolve().parent
CONFIG = HERE.parent / "config"
r1 = runpy.run_path(str(HERE / "repack-r1.py"))
require, manifest = r1["require"], r1["manifest"]
FEEDS = ("base", "luci", "packages", "target")
WORLD = "etc/apk/world"
INSTALLED = "lib/apk/db/installed"
DATABASE = {WORLD, INSTALLED, "lib/apk/db/scripts.tar.gz"}
ROOTS = {"bin", "sbin", "etc", "lib", "usr", "www"}
PROTECTED = ("etc/apk", "etc/rc.d", "etc/rc.local", "etc/inittab", "etc/preinit",
             "etc/modules.d", "etc/modules-boot.d", "lib/preinit", "lib/modules",
             "lib/apk/db")


def inputs(work, cache):
    requests = (CONFIG / "r3-packages.txt").read_text().splitlines()
    require(requests and len(requests) == len(set(requests))
            and all(re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9._+-]*", name) for name in requests),
            "Expected one unique package name per line in r3-packages.txt")
    # apk must only see files whose exact bytes matched the release lock.
    verified = work / "r3-verified"
    verified.mkdir()
    for feed in FEEDS:
        (verified / feed).mkdir()
    archives = set()
    for line in (CONFIG / "r3-apk.sha256").read_text().splitlines():
        digest, filename = line.split()
        feed, name = filename.split("/")
        require(feed in FEEDS and (name == "packages.adb" or
                re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9.+_~-]*\.apk", name)),
                f"Invalid r3 cache entry: {filename}")
        src = cache / filename
        require(not src.parent.is_symlink() and stat.S_ISREG(src.lstat().st_mode),
                f"Invalid cache file: {filename}")
        data = src.read_bytes()
        require(hashlib.sha256(data).hexdigest() == digest, f"Wrong SHA-256: {filename}")
        with (verified / filename).open("xb") as dest:
            dest.write(data)
        if name.endswith(".apk"):
            require(name not in archives, f"Duplicate archive: {name}")
            archives.add(name)
    indexes = [verified / feed / "packages.adb" for feed in FEEDS]
    require(archives and all(p.is_file() for p in indexes), "Incomplete r3 cache lock")
    return requests, archives, indexes


def packages(root):
    result = {}
    for entry in (root / INSTALLED).read_text().strip().split("\n\n"):
        fields = dict(line.split(":", 1) for line in entry.splitlines()
                      if line[:2] in ("P:", "V:", "C:", "A:"))
        name = fields["P"]
        require(name not in result, f"Duplicate package: {name}")
        # Retain the package identity and its file list, including the APK
        # checksums. A same-version replacement must not pass either.
        result[name] = (fields["V"], fields["C"], fields["A"], entry.partition("\nF:")[2])
    return result


def payload(entries):
    """Decode the OpenWrt APK installed DB directory, file and mode records."""
    dirs, files = {}, {}
    for version, identity, arch, listing in entries:
        require(version and identity and arch in ("noarch", "aarch64_cortex-a53"),
                "Unexpected package version, identity or architecture")
        for line in ("F:" + listing).splitlines():
            tag, _, value = line.partition(":")
            if tag == "F":
                directory = value
                dirs.setdefault(directory, 0o755)
            elif tag == "R":
                name = directory + "/" + value
                require("/" not in value and name not in files, f"Invalid APK file: {name}")
                files[name] = 0o644
            elif tag in ("M", "a"):
                uid, gid, mode = value.split(":")
                require(uid == gid == "0", f"Unsupported APK owner: {value}")
                if tag == "M":
                    dirs[directory] = int(mode, 8)
                else:
                    files[name] = int(mode, 8)
    return dirs, files


def check_link(name, paths, added):
    # Resolve inside the image manifest. Never follow a guest link on the host.
    seen = set()
    while stat.S_ISLNK(paths[name][0]):
        require(name not in seen, f"APK symlink cycle: {name}")
        seen.add(name)
        target = PurePosixPath(paths[name][1])
        require(not target.is_absolute(), f"Absolute APK link: {name} -> {target}")
        parts = list(PurePosixPath(name).parent.parts)
        for i, part in enumerate(target.parts):
            if part == "..":
                require(parts, f"Escaping APK link: {name} -> {target}")
                parts.pop()
            else:
                parts.append(part)
                if i + 1 < len(target.parts):
                    parent = "/".join(parts)
                    require(parent in paths and stat.S_ISDIR(paths[parent][0]),
                            f"Non-directory component in APK link: {name} -> {target}")
        name = "/".join(parts)
        require(name in added, f"Link outside the new APK payload: {name}")
    require(stat.S_ISREG(paths[name][0]), f"Unexpected APK link target: {name}")


def validate(stage, before, after, entries, work):
    removed = before.keys() - after.keys()
    changed = {k for k in before.keys() & after.keys() if before[k] != after[k]}
    added = after.keys() - before.keys()
    require(not removed, f"APK removed paths: {sorted(removed)[:10]}")
    require({WORLD, INSTALLED} <= changed <= DATABASE, f"Unexpected APK changes: {sorted(changed)}")
    for name in changed:
        require(stat.S_ISREG(before[name][0]) and before[name][0] == after[name][0],
                f"APK database mode changed: {name}")
    dirs, files = payload(entries)
    require(not (files.keys() & before.keys()), "A new package claims existing r2 files")
    expected = (dirs.keys() | files.keys()) - before.keys()
    require(added == expected, f"APK file list mismatch: {sorted(added ^ expected)[:10]}")
    for name in sorted(added):
        mode = after[name][0]
        # The signed LuCI statistics hook only registers collection of
        # its configuration for backups. Keep the exception byte-specific.
        statistics_hook = (name == "lib/upgrade/luci_statistics-add-conffiles.sh"
                           and stat.S_ISREG(mode) and after[name][1].hex()
                           == "c63a98186e51f0af12df2cb8f8b5b83c93c47a91f83e2fb29eeaea9601f4ce26")
        require(name.split("/")[0] in ROOTS and name.isprintable()
                and (not name.startswith("lib/upgrade/") or name.startswith("lib/upgrade/keep.d/")
                     or statistics_hook)
                and not any(name == p or name.startswith(p + "/") for p in PROTECTED),
                f"Unexpected APK path: {name}")
        permissions = stat.S_IMODE(mode)
        if stat.S_ISLNK(mode):
            require(files.get(name) == permissions == 0o777, f"Invalid APK symlink: {name}")
            check_link(name, after, added)
        else:
            require((stat.S_ISREG(mode) and files.get(name) == permissions
                     or stat.S_ISDIR(mode) and dirs.get(name) == permissions)
                    and not permissions & 0o7022, f"Unexpected APK type or mode: {name} {mode:o}")
    for name in added | changed:
        if stat.S_ISREG(after[name][0]):
            require(os.fsencode(work) not in (stage / name).read_bytes(), f"Build path in {name}")
    return added, changed


def verify_bundle(tree, work, cache, dest):
    """Build and test a standalone app archive. Never inject apps into ROM."""
    tree, work, cache = (Path(p).resolve(strict=True) for p in (tree, work, cache))
    requests, archives, indexes = inputs(work, cache)
    repos = work / "r3-repositories"
    repos.write_text("".join(str(index) + "\n" for index in indexes))
    # Static QEMU bypasses fakeroot. Keep its inode replacements away from
    # the actual SquashFS input, including the emulated /dev/console.
    stage = work / "r3-apk-root"
    require(not os.path.lexists(stage), "APK staging directory already exists")
    subprocess.run(["cp", "-a", tree, stage], check=True,
                   env={k: v for k, v in os.environ.items() if k != "LD_PRELOAD"})
    previous = packages(stage)
    world = set((stage / WORLD).read_text().splitlines())
    require(len(previous) == 329 and not (set(requests) & previous.keys()),
            "Expected the 329 r2 packages and a list of new requests")
    before = manifest(stage)
    cmd = ["qemu-aarch64-static", "-U", "LD_PRELOAD", "-U", "LD_LIBRARY_PATH",
           "-L", stage, stage / "usr/bin/apk", "--root", stage,
           "--arch", "aarch64_cortex-a53", "--repositories-file", repos, "--no-network"]
    # r2's own trust store authenticates every feed index. apk verifies
    # archive identities against those indexes while installing by name.
    subprocess.run([*cmd, "verify", *indexes], check=True)
    subprocess.run([*cmd, "add", "--no-scripts", *requests], check=True)
    for name in ("lib/apk/db/lock", "tmp/log/apk.log"):
        if name not in before:
            (stage / name).unlink(missing_ok=True)
    if "tmp/log" not in before and (stage / "tmp/log").is_dir():
        (stage / "tmp/log").rmdir()
    now = packages(stage)
    require(previous.items() <= now.items(), "APK altered or removed r2 packages")
    require(set((stage / WORLD).read_text().splitlines()) == world | set(requests),
            "Unexpected APK world changes")
    new = now.keys() - previous.keys()
    require(set(requests) <= new, f"Missing packages: {sorted(set(requests) - new)}")
    installed = {f"{name}-{now[name][0]}.apk" for name in new}
    require(installed == archives, f"Unexpected package versions: {sorted(installed ^ archives)}")
    after = manifest(stage)
    added, changed = validate(stage, before, after, (now[n] for n in sorted(new)), work)
    require(added and changed, "Empty offline payload")
    verified = work / "r3-verified"
    core = cache / "mihomo-linux-arm64-v1.19.34.gz"
    core_data = core.read_bytes()
    require(hashlib.sha256(core_data).hexdigest() ==
            "daaf78a6240a282cdfd75bcbf98fe321f6bd52765cc29e79f344191198f0b50f",
            "Missing or corrupt offline core")
    # Store the original signed indexes and packages verbatim. All contents
    # of this tar, including metadata, are pinned in the read-only image.
    def put(name, data):
        item = tarfile.TarInfo(name)
        item.mode = 0o600
        item.size = len(data)
        tar.addfile(item, io.BytesIO(data))
    with tarfile.open(dest, "x:", format=tarfile.USTAR_FORMAT) as tar:
        for path in sorted(verified.glob("*/*")):
            put(path.relative_to(verified).as_posix(), path.read_bytes())
        put("requests", ("\n".join(requests) + "\n").encode())
        put("installed", "".join(f"{n} {now[n][0]}\n" for n in sorted(new)).encode())
        for pkg in ("adguardhome", "aria2", "minidlna", "transmission-daemon", "video-support"):
            put("users/" + pkg, (stage / "lib/apk/packages" / (pkg + ".rusers")).read_bytes())
        put("mihomo.gz", core_data)
    print(f"Offline cache: {len(new)} APKs, {len(now)} packages after installation")
    return hashlib.sha256(dest.read_bytes()).hexdigest(), dest.stat().st_size

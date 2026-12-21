#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-only
"""Build the RE-CS-03 r3 extroot image offline from the released r2 image."""

import hashlib
import os
from pathlib import Path
import runpy
import stat
import struct
import subprocess
import sys
import tempfile
import zlib


HERE = Path(__file__).resolve().parent
CONFIG = HERE.parent / "config/p23"
r1 = runpy.run_path(str(HERE / "repack-r1.py"))
require, manifest = r1["require"], r1["manifest"]
OFFSET, TRAILER = r1["OFFSET"], r1["TRAILER"]
R2_SHA256 = "cd2dfbcb842b876a28d437629bb3c41cd0c7d1b58bb9dc6ab4b6b159b689226a"
R2, R3 = b"r2-06b821c3", b"r3-06b821c3"
SCRIPTS = (
    ("houyi-offline.sh", "usr/sbin/houyi-offline", 0o755),
    ("houyi-offline.init", "etc/init.d/houyi-offline", 0o755),
    ("houyi-extroot.sh", "usr/sbin/houyi-extroot", 0o755),
    ("79_houyi_extroot", "lib/preinit/79_houyi_extroot", 0o644),
    ("houyi-extroot.init", "etc/init.d/houyi-extroot", 0o755),
    ("houyi-extroot-commit.init", "etc/init.d/houyi-extroot-commit", 0o755),
)
HELPER = "usr/libexec/houyi-clone-upper"
STARTUP = (
    ("etc/rc.d/S09houyi-offline", "../init.d/houyi-offline"),
    ("etc/rc.d/S16houyi-extroot", "../init.d/houyi-extroot"),
    ("etc/rc.d/S96houyi-extroot-commit", "../init.d/houyi-extroot-commit"),
)


def compile_helper(work, epoch):
    cc = Path(os.environ["STAGING_DIR"]) / "bin/aarch64-openwrt-linux-musl-gcc"
    require(cc.is_file() and os.access(cc, os.X_OK), f"Missing OpenWrt compiler: {cc}")
    version = subprocess.check_output([cc, "-dumpfullversion"], text=True).strip()
    require(version == "15.3.0", f"Expected OpenWrt GCC 15.3.0, found {version}")
    binary = work / "houyi-clone-upper"
    subprocess.run([cc, "-Os", "-Wall", "-Wextra", "-Werror", f"-ffile-prefix-map={CONFIG}=.",
                    f"-ffile-prefix-map={work}=.", "-s", "-Wl,--build-id=none",
                    CONFIG / "clone-upper.c", "-o", binary], check=True, cwd=work,
                   env=dict(os.environ, SOURCE_DATE_EPOCH=str(epoch)))
    data = binary.read_bytes()
    require(len(data) >= 64 and data[:6] == b"\x7fELF\x02\x01"
            and struct.unpack_from("<HH", data, 16) in ((2, 183), (3, 183)),
            "Expected a little-endian AArch64 ELF executable")
    require(all(os.fsencode(path) not in data for path in (CONFIG, work)), "Embedded build path")
    return data


def put(tree, expected, name, data, mode):
    require(name not in expected, f"Duplicate overlay file: {name}")
    path = tree / name
    with path.open("xb") as f:
        f.write(data)
    path.chmod(mode)
    expected[name] = (stat.S_IFREG | mode, hashlib.sha256(data).digest())


def make_changes(tree, expected, helper):
    # Derive the expected read-back from r2, including its APK database,
    # app installer, existing startup links, and all configuration files.
    for name in r1["VERSION_FILES"]:
        mode = expected[name][0]
        require(stat.S_ISREG(mode), f"Invalid revision file: {name}")
        path = tree / name
        old = path.read_bytes()
        if name == "etc/banner" and R2 not in old:
            continue
        require(R2 in old, f"Missing r2 version in {name}")
        data = old.replace(R2, R3)
        path.write_bytes(data)
        expected[name] = (mode, hashlib.sha256(data).digest())

    for src, name, mode in SCRIPTS:
        data = (CONFIG / src).read_bytes()
        require(data.strip() and b"\r" not in data and b"\x00" not in data,
                f"Expected a nonempty shell script with LF line endings: {src}")
        subprocess.run(["/bin/sh", "-n"], input=data, check=True)
        put(tree, expected, name, data, mode)
    put(tree, expected, HELPER, helper, 0o755)
    for name, target in STARTUP:
        require(name not in expected, f"Duplicate startup link: {name}")
        (tree / name).symlink_to(target)
        expected[name] = (stat.S_IFLNK | 0o777, target)


def build(source, work, cache, archive):
    require(source.stat().st_size == 63725758, "Unexpected r2 image size")
    base = source.read_bytes()
    require(hashlib.sha256(base).hexdigest() == R2_SHA256, "Expected the released r2 factory.bin")
    epoch, start = r1["check_image"](base, R2)
    helper = compile_helper(work, epoch)
    original, tree = work / "r2.bin", work / "root"
    original.write_bytes(base)
    r1["extract"](original, tree)
    expected = manifest(tree)
    digest, size = runpy.run_path(str(HERE / "r3-apps.py"))["verify_bundle"](tree, work, cache, archive)
    require(manifest(tree) == expected, "Application verification modified the ROM")
    put(tree, expected, "etc/houyi-r3.cache", f"{digest} {size}\n".encode(), 0o644)
    make_changes(tree, expected, helper)

    squash = work / "r3.sq"
    subprocess.run(["mksquashfs", tree, squash, "-quiet", "-no-progress",
                    "-noappend", "-all-root", "-no-xattrs", "-nopad",
                    "-comp", "xz", "-b", "262144", "-processors", "6",
                    "-all-time", str(epoch), "-mkfs-time", str(epoch)], check=True)
    metadata = base[start:-TRAILER.size]
    require(metadata.count(R2) == 1, "Unexpected metadata revision count")
    prefix = base[:OFFSET] + squash.read_bytes() + metadata.replace(R2, R3)
    checksum = zlib.crc32(prefix) ^ 0xffffffff
    data = prefix + b"FWx0" + struct.pack(">I", checksum) + base[-8:]
    print("Rootfs and metadata:", len(data) - OFFSET, "bytes, free:", r1["MAX_IMAGE"] - len(data))
    require(r1["check_image"](data, R3) == (epoch, OFFSET + squash.stat().st_size)
            and data[:OFFSET] == base[:OFFSET], "Kernel area, timestamp or size changed")

    candidate, check = work / "r3.bin", work / "verify"
    candidate.write_bytes(data)
    modes = r1["image_modes"](original)
    modes["/etc/houyi-r3.cache"] = ["-rw-r--r--", "0/0"]
    for name in [HELPER, *(dest for _, dest, _ in SCRIPTS)]:
        modes["/" + name] = [stat.filemode(expected[name][0]), "0/0"]
    for name, target in STARTUP:
        modes[f"/{name} -> {target}"] = ["lrwxrwxrwx", "0/0"]
    require(r1["image_modes"](candidate) == modes, "Unexpected path, mode or owner change")
    r1["extract"](candidate, check)
    actual = manifest(check)
    changed = sorted(k for k in actual.keys() | expected.keys() if actual.get(k) != expected.get(k))
    require(not changed, f"Unexpected files after extraction: {changed[:10]}")
    return data


def main():
    require(len(sys.argv) == 4 and os.environ.get("FAKEROOTKEY"),
            "Usage: bash scripts/repack-r3.sh INPUT-R2.bin APK-CACHE OUTPUT-R3.bin")
    source, cache, output = map(Path, sys.argv[1:])
    require(source.resolve() != output.resolve() and not output.is_symlink(),
            "Choose a separate regular output file")
    with tempfile.TemporaryDirectory(prefix="houyi-r3-", dir="/tmp") as work:
        archive = Path(work) / "r3-apps.tar"
        data = build(source, Path(work), cache, archive)
        payload = archive.read_bytes()
    digest = hashlib.sha256(payload).hexdigest()
    for filename, content in (("r3-apps.tar", payload),
                              ("r3-apps.tar.sha256", f"{digest}  r3-apps.tar\n".encode())):
        dest = output.with_name(filename)
        require(not dest.is_symlink() and dest != output and dest.resolve() != source.resolve(),
                "Invalid offline output path")
        if not dest.exists():
            with dest.open("xb") as f:
                f.write(content)
        require(dest.read_bytes() == content, f"{filename} already exists and differs")
    print(f"{digest}  r3-apps.tar")
    if not output.exists():
        with output.open("xb") as f:
            f.write(data)
    require(output.is_file() and output.read_bytes() == data,
            "Output differs from verified image. An existing file was not replaced.")
    print(f"{hashlib.sha256(data).hexdigest()}  {output.name}")


if __name__ == "__main__":
    main()

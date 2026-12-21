#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-only
"""Build the RE-CS-03 r1 factory image from the exact released r0 image."""

import hashlib
import json
import os
from pathlib import Path
import stat
import struct
import subprocess
import sys
import tempfile
import zlib


R0_SHA256 = "7ed7ab244f778242c0d596c624cbd36cf11bc5d42fe2d5e5e6af5c0b79a35036"
R0, R1 = b"r0-06b821c3", b"r1-06b821c3"
OFFSET = 6 * 1024 * 1024
MAX_IMAGE = OFFSET + 60 * 1024 * 1024
TRAILER = struct.Struct(">4sIII")
VERSION_FILES = ("etc/openwrt_version", "etc/openwrt_release",
                 "etc/banner", "usr/lib/os-release")
HOOK = "etc/uci-defaults/99-zz-houyi-r1-network"
SOURCE = Path(__file__).resolve().parents[1] / "config/firstboot-network.sh"


def require(ok, message):
    if not ok:
        raise SystemExit(message)


def check_image(data, revision):
    require(OFFSET + 96 < len(data) <= MAX_IMAGE, "Image exceeds partition limits")
    magic, fit_size = struct.unpack_from(">II", data)
    require(magic == 0xd00dfeed and fit_size == 5815892 and not any(data[fit_size:OFFSET]),
            "Unexpected FIT or padding")
    magic, _, epoch, block, _, comp, log, _, _, major, minor, _, used = struct.unpack_from(
        "<4s4I6H2Q", data, OFFSET)
    require((magic, block, comp, log, major, minor) == (b"hsqs", 262144, 4, 18, 4, 0),
            "Expected SquashFS 4.0, XZ, 256 KiB blocks")
    magic, crc, kind, length = TRAILER.unpack_from(data, len(data) - TRAILER.size)
    start = len(data) - length
    require(magic == b"FWx0" and kind == 0x01000000 and length == 269
            and 96 <= used and OFFSET + used == start
            and data[start:start + 8] == bytes(8), "Invalid fwtool boundaries")
    require(crc == (zlib.crc32(data[:-TRAILER.size]) ^ 0xffffffff), "fwtool CRC mismatch")
    meta = json.loads(data[start + 8:-TRAILER.size])
    version = meta["version"]
    require(meta["supported_devices"] == ["jdcloud,re-cs-03"]
            and version["target"] == "qualcommax/ipq50xx"
            and version["board"] == "jdcloud_re-cs-03"
            and version["revision"] == revision.decode(), "Wrong board or revision")
    return epoch, start


def extract(image, tree):
    subprocess.run(["unsquashfs", "-quiet", "-no-progress", "-processors", "4",
                    "-o", str(OFFSET), "-d", tree, image], check=True)
    console = (tree / "dev/console").lstat()
    require(stat.S_ISCHR(console.st_mode) and console.st_rdev == os.makedev(5, 1),
            "Missing character device /dev/console (5, 1). Run repack-r1.sh with fakeroot.")


def image_modes(image):
    # Compare the encoded permissions as well as the extracted trees. Host
    # filesystem ACLs can otherwise affect both extractions in the same way.
    listing = subprocess.check_output(["unsquashfs", "-lln", "-o", str(OFFSET), image],
                                      text=True)
    modes = {}
    for line in listing.splitlines():
        attrs, marker, name = line.partition("squashfs-root")
        if marker:
            modes[name] = attrs.split()[:2]
    return modes


def manifest(tree):
    result = {}
    for path in tree.rglob("*"):
        info = path.lstat()
        if stat.S_ISREG(info.st_mode):
            value = hashlib.sha256(path.read_bytes()).digest()
        elif stat.S_ISLNK(info.st_mode):
            value = os.readlink(path)
        else:
            value = info.st_rdev
        result[path.relative_to(tree).as_posix()] = (info.st_mode, value)
    return result


def make_changes(tree, expected):
    for name in VERSION_FILES:
        file = tree / name
        require(stat.S_ISREG(file.lstat().st_mode), f"Invalid revision file: {name}")
        old = file.read_bytes()
        if name == "etc/banner" and R0 not in old:
            continue
        require(R0 in old, f"Missing r0 version in {name}")
        content = old.replace(R0, R1)
        expected[name] = (expected[name][0], hashlib.sha256(content).digest())
        file.write_bytes(content)

    require(HOOK not in expected, "Input already contains the r1 script")
    script = SOURCE.read_bytes()
    require(script.strip() and b"\r" not in script and b"\x00" not in script,
            "Expected a nonempty, LF-terminated network script")
    subprocess.run(["/bin/sh", "-n"], input=script, check=True)
    with (tree / HOOK).open("xb") as f:
        f.write(script)
    (tree / HOOK).chmod(0o755)
    expected[HOOK] = (stat.S_IFREG | 0o755, hashlib.sha256(script).digest())


def build(source, temp):
    require(source.stat().st_size == 62108460, "Unexpected r0 size")
    base = source.read_bytes()
    require(hashlib.sha256(base).hexdigest() == R0_SHA256, "Input is not the released r0")
    epoch, start = check_image(base, R0)
    # Unpack the verified bytes only, even if the caller replaces their input.
    original, tree = temp / "r0.bin", temp / "root"
    original.write_bytes(base)
    extract(original, tree)
    expected = manifest(tree)
    make_changes(tree, expected)
    squash = temp / "r1.sq"
    subprocess.run(["mksquashfs", tree, squash, "-quiet", "-no-progress",
                    "-noappend", "-all-root", "-no-xattrs", "-nopad",
                    "-comp", "xz", "-b", "262144", "-processors", "6",
                    "-all-time", str(epoch), "-mkfs-time", str(epoch)], check=True)

    # Keep the original eight reserved bytes, JSON formatting and fwtool fields.
    metadata = base[start:-TRAILER.size]
    require(metadata.count(R0) == 1, "Unexpected metadata revision count")
    prefix = base[:OFFSET] + squash.read_bytes() + metadata.replace(R0, R1)
    checksum = zlib.crc32(prefix) ^ 0xffffffff
    data = prefix + b"FWx0" + struct.pack(">I", checksum) + base[-8:]
    require(check_image(data, R1) == (epoch, OFFSET + squash.stat().st_size)
            and data[:OFFSET] == base[:OFFSET], "Kernel area, timestamp or size changed")
    candidate = temp / "r1.bin"
    candidate.write_bytes(data)
    modes = image_modes(original)
    require(len(modes) == len(expected), "Unexpected r0 listing length")
    modes["/" + HOOK] = ["-rwxr-xr-x", "0/0"]
    require(image_modes(candidate) == modes, "Unexpected path, mode or owner change")
    check = temp / "verify"
    extract(candidate, check)
    actual = manifest(check)
    changed = sorted(k for k in actual.keys() | expected.keys() if actual.get(k) != expected.get(k))
    require(not changed, f"Unexpected files after extraction: {changed[:10]}")
    return data


def main():
    require(len(sys.argv) == 3 and os.environ.get("FAKEROOTKEY"),
            "Usage: bash scripts/repack-r1.sh INPUT-R0.bin OUTPUT-R1.bin")
    source, output = map(Path, sys.argv[1:])
    require(source.resolve() != output.resolve() and not output.is_symlink(),
            "Choose a separate regular output file")
    with tempfile.TemporaryDirectory(prefix="houyi-r1-", dir="/tmp") as work:
        data = build(source, Path(work))
    if not output.exists():
        with output.open("xb") as f:
            f.write(data)
    require(output.is_file() and output.read_bytes() == data,
            "Output differs from verified image. An existing file was not replaced.")
    print(f"{hashlib.sha256(data).hexdigest()}  {output.name}")


if __name__ == "__main__":
    main()

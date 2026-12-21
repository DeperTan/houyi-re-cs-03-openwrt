#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-only
"""Debian amd64: python3 bootvm.py /path/to/unpacked-r3 [r3-apps.tar]

Four isolated boots using the firmware's ARM64 mount_root, block, uci and
copier. The only disks are temporary regular files. No host mounts, physical
devices, networking, host binfmt setup or elevated host privileges required.
"""
import gzip
import hashlib
import io
import os
from pathlib import Path
import re
import shutil
import stat
import struct
import subprocess
import sys
import tarfile
import tempfile
import threading
import uuid
import zlib

import vm


DISKS = ((22, 304674, 262144, "rootfs_data"), (23, 566818, 2097152, "plugin"))
HERE = Path(__file__).resolve().parent

# pivot_root cannot operate on the kernel's initial rootfs. Transfer PID 1
# to a genuine tmpfs mount first. Keep PID 1 in its own mount namespace so
# the guest's last reference to the test filesystems drops before poweroff.
INIT = r"""#!/bin/sh
set -eu
export PATH=/sbin:/bin:/usr/sbin:/usr/bin LC_ALL=C
mount -t devtmpfs devtmpfs /dev
exec </dev/console >/dev/console 2>&1
mount -t proc proc /proc
mount -t sysfs sysfs /sys
for module in /modules/*.ko; do
    [ -f "$module" ] || continue
    insmod "$module"
done
mount -t tmpfs -o mode=0755 rom /newroot
for tree in arm bin etc lab lib lib64 sbin usr var; do
    [ ! -e "/$tree" ] && [ ! -L "/$tree" ] && continue
    cp -a "/$tree" /newroot/
done
for dir in proc dev sys; do
    mkdir "/newroot/$dir"
    mount -o move "/$dir" "/newroot/$dir"
done
mkdir /newroot/tmp /newroot/mnt /newroot/overlay /newroot/rom /newroot/run
exec /bin/busybox switch_root /newroot /bin/sh /lab/supervisor
"""

SUPERVISOR = r"""#!/bin/sh
set -eu
rc=0
/bin/lab-unshare --mount --propagation private /bin/sh /lab/bootguest.sh || rc=$?
sync
sleep 1
printf '\nR3_VM_STATUS=%s\n' "$rc"
/bin/busybox poweroff -f
"""


def make_disk(path, number, start, count, name):
    """One GPT entry per sparse drive, so p23 alone can be unplugged."""
    sectors = start + count + 2048
    with path.open("xb") as disk:
        disk.truncate(sectors * 512)
    subprocess.run(["/sbin/mkfs.ext4", "-q", "-F", "-L", name, "-b", "4096",
                    "-E", f"offset={start * 512}", path, str(count // 8)], check=True)
    table = bytearray(128 * 128)
    linux = uuid.UUID("0fc63daf-8483-4772-8e79-3d69d8477de4")
    struct.pack_into("<16s16sQQQ72s", table, (number - 1) * 128, linux.bytes_le,
                     uuid.uuid4().bytes_le, start, start + count - 1, 0,
                     name.encode("utf-16-le"))
    disk_id = uuid.uuid4().bytes_le

    def header(current, other, entries):
        data = bytearray(512)
        struct.pack_into("<8sIIIIQQQQ16sQIII", data, 0, b"EFI PART", 0x10000, 92,
                         0, 0, current, other, 34, sectors - 34, disk_id, entries,
                         128, 128, zlib.crc32(table))
        struct.pack_into("<I", data, 16, zlib.crc32(data[:92]))
        return data

    mbr = bytearray(512)
    struct.pack_into("<B3sB3sII", mbr, 446, 0, b"\x00\x02\x00", 0xee,
                     b"\xff" * 3, 1, sectors - 1)
    mbr[510:] = b"\x55\xaa"
    with path.open("r+b") as disk:
        disk.seek(start * 512 + 1080)
        if disk.read(2) != b"\x53\xef":
            raise ValueError("Missing ext4 magic at the GPT partition offset")
        disk.seek(0)
        disk.write(mbr + header(1, sectors - 1, 2) + table)
        disk.seek((sectors - 33) * 512)
        disk.write(table + header(sectors - 1, 1, sectors - 33))
    return sectors * 512


def adapt_script(script):
    """Only the guest copy sees virtio names. Keep both physical checks in ROM."""
    return (script.replace("/sys/class/net/br-lan", "/sys/class/net/lo")
            .replace("mmcblk0p22", "vda22").replace("mmcblk0p23", "vdb23")
            .replace('[ "$(cat /sys/class/block/mmcblk0/device/type)" = MMC ]', '[ -d /sys/class/block/vda ]'))


def regular(root, name):
    path = root / name
    if path.resolve(strict=True) != path or not path.is_file():
        raise ValueError(f"Expected regular file in {root}: {name}")
    return path.read_bytes()


def cache_fixture(arc):
    """Use a deterministic test archive containing a single inert text file."""
    output = io.BytesIO()
    with tarfile.open(fileobj=output, mode="w") as tar:
        data = b"houyi r3 guest cache fixture\n"
        entry = tarfile.TarInfo("fixture.txt")
        entry.size = len(data)
        tar.addfile(entry, io.BytesIO(data))
    payload = output.getvalue()
    metadata = f"{hashlib.sha256(payload).hexdigest()} {len(payload)}\n".encode("ascii")
    arc.add("lab/fixture.tar", payload, stat.S_IFREG | 0o600)
    arc.add("etc/houyi-r3.cache", metadata, stat.S_IFREG | 0o644)


def initramfs(root, cache=None):
    with gzip.open("boot.gz", "xb", compresslevel=1) as output:
        arc = vm.Archive(output)
        for directory in ("proc", "sys", "dev", "newroot", "etc/config", "modules"):
            arc.directory(directory)
        arc.add("dev/console", mode=stat.S_IFCHR | 0o600, device=(5, 1))
        arc.link("etc/mtab", "/proc/mounts")
        arc.link("var", "/tmp")
        arc.add("init", INIT.encode())
        arc.add("lab/supervisor", SUPERVISOR.encode())
        arc.add("lab/guest-only", b"houyi-disposable-disks")
        arc.add("lab/bootguest.sh", regular(HERE, "bootguest.sh").replace(b"\r\n", b"\n"))
        if cache is None:
            cache_fixture(arc)
        else:
            lock = regular(root, "etc/houyi-r3.cache")
            digest, size = lock.decode().split()
            if not cache.is_file() or cache.stat().st_size != int(size) or int(size) > 96 << 20:
                raise ValueError("Unexpected offline package size")
            payload = cache.read_bytes()
            if hashlib.sha256(payload).hexdigest() != digest:
                raise ValueError("Wrong offline archive")
            arc.add("lab/fixture.tar", payload, stat.S_IFREG | 0o600)
            arc.add("etc/houyi-r3.cache", lock, stat.S_IFREG | 0o644)
            print(f"Verified real {len(payload)} byte archive", flush=True)
        vm.native(arc)
        vm.modules(arc)
        vm.firmware(arc, root)
        unshare = Path(shutil.which("unshare") or "/usr/bin/unshare")
        arc.add("bin/lab-unshare", unshare.read_bytes())
        deps = subprocess.check_output(["ldd", unshare], text=True)
        for dep in re.findall(r"\s(/\S+)\s+\(", deps):
            arc.add(dep, Path(dep).read_bytes())
        for command in ("switch_root", "hexdump", "awk", "sed", "grep", "flock"):
            if "bin/" + command not in arc.paths:
                raise ValueError(f"Missing guest command: {command}")
        for name in ("sbin/mount_root", "usr/libexec/houyi-clone-upper"):
            data = regular(root, name)
            if data[:4] != b"\x7fELF" or data[18:20] != b"\xb7\x00":
                raise ValueError(f"Expected ARM64 binary: {name}")
            arc.add("arm/" + name, data)
            wrapper = f'#!/bin/sh\nexec /bin/qemu-aarch64-static -L /arm /arm/{name} "$@"\n'
            if name == "usr/libexec/houyi-clone-upper":
                # -L /arm remaps open("/") and breaks dirfd-based traversal.
                wrapper = ('#!/bin/sh\nexec /bin/qemu-aarch64-static '
                           '/arm/lib/ld-musl-aarch64.so.1 --library-path /arm/lib:/arm/usr/lib '
                           '/arm/usr/libexec/houyi-clone-upper "$@"\n')
            arc.add(name, wrapper.encode())
        script = regular(root, "usr/sbin/houyi-extroot").decode()
        arc.add("lab/houyi-extroot", adapt_script(script).encode())
        arc.link("sbin/houyi-extroot", "/lab/houyi-extroot")
        arc.add("etc/init.d/houyi-storage", regular(root, "etc/init.d/houyi-storage"))
        # Guest has no network, so supply just the LAN readiness response.
        # A request to reboot ends this phase, never the host.
        arc.add("bin/ubus", b"#!/bin/sh\necho true\n")
        arc.add("bin/jsonfilter", b"#!/bin/sh\ncat\n")
        arc.add("sbin/reboot", b"#!/bin/sh\ntouch /tmp/automatic-reboot\n")
        arc.add("sbin/kmodloader", b"#!/bin/sh\nexit 0\n")  # modules loaded in INIT
        arc.add("TRAILER!!!", mode=0)


def run(kernel, disks, phase):
    args = ["qemu-system-x86_64", "-nodefaults", "-no-user-config", "-accel", "tcg",
            "-m", "1024", "-smp", "1", "-nic", "none", "-no-reboot", "-display", "none",
            "-monitor", "none", "-serial", "stdio", "-kernel", kernel, "-initrd", "boot.gz",
            "-append", "console=ttyS0,115200 rdinit=/init root=/dev/vda1 panic=1 "
                       f"quiet loglevel=3 lab.phase={phase}"]
    for n, (path, size) in disks.items():
        if phase == "missing" and n == 23:
            continue
        if path.is_symlink() or not path.is_file() or path.stat().st_size != size:
            raise ValueError("Unexpected guest disk")
        args += ["-drive", f"if=none,id=p{n},format=raw,file={path}",
                 "-device", f"virtio-blk-pci,drive=p{n},addr={n:#x}"]
    with subprocess.Popen(args, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
                          stderr=subprocess.STDOUT) as proc:
        timer = threading.Timer(600, proc.kill)
        timer.start()
        result = None
        try:
            for line in proc.stdout:
                sys.stdout.buffer.write(line)
                sys.stdout.buffer.flush()
                if b"Segmentation fault" in line or b"uncaught target signal" in line:
                    raise RuntimeError("Target process crashed")
                match = re.fullmatch(rb"R3_VM_STATUS=([0-9]+)", line.strip())
                if match:
                    result = int(match[1])
            if proc.wait() or result != 0:
                raise RuntimeError(f"Boot {phase} failed (qemu={proc.returncode}, guest={result})")
        finally:
            timer.cancel()
            if proc.poll() is None:
                proc.kill()


def main():
    if len(sys.argv) not in (2, 3):
        raise SystemExit(__doc__)
    root = Path(sys.argv[1]).resolve(strict=True)
    cache = Path(sys.argv[2]).resolve(strict=True) if len(sys.argv) == 3 else None
    kernel = Path("/boot") / f"vmlinuz-{os.uname().release}"
    if not kernel.is_file():
        raise FileNotFoundError(kernel)
    emulator = Path(shutil.which("qemu-aarch64-static") or "/usr/bin/qemu-aarch64-static")
    original = Path.cwd()
    with tempfile.TemporaryDirectory(prefix="houyi-boot-", dir=original) as work:
        os.chdir(work)
        try:
            os.environ.clear()
            os.environ.update(PATH="/usr/sbin:/usr/bin:/sbin:/bin:" + str(emulator.absolute().parent),
                              LC_ALL="C", HOME=work, TMPDIR=work, XDG_CACHE_HOME=work)
            initramfs(root, cache)
            disks = {}
            for n, start, count, name in DISKS:
                path = Path(f"p{n}.raw")
                disks[n] = path, make_disk(path, n, start, count, name)
            for phase in ("request", "switch", "persist", "missing"):
                print(f"BOOT {phase}", flush=True)
                run(kernel, disks, phase)
        finally:
            os.chdir(original)


if __name__ == "__main__":
    main()

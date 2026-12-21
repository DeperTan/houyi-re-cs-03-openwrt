#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-only
"""Debian 12 amd64: python3 vm.py /path/to/unpacked-r2-root [cycle|normal|empty|stock|copy|select]"""
import gzip
import lzma
import os
from pathlib import Path
import posixpath
import re
import shutil
import stat
import subprocess
import sys
import tempfile
import threading


INIT = r"""#!/bin/sh
export PATH=/sbin:/bin:/usr/sbin:/usr/bin LC_ALL=C
finish() {
    /bin/busybox sync
    printf '\nR3_VM_STATUS=%s\n' "$1"
    /bin/busybox poweroff -f
    /bin/busybox reboot -f
}
trap 'finish 125' EXIT
set -e
mount -t devtmpfs devtmpfs /dev
exec </dev/console >/dev/console 2>&1
mount -t proc proc /proc
mount -t sysfs sysfs /sys
mount -t tmpfs -o mode=1777 tmpfs /tmp
mkdir -p /tmp/.uci /tmp/run /tmp/lock
for module in /modules/*.ko; do
    [ -f "$module" ] || continue
    insmod "$module"
done
phase=$(sed -n 's/.*lab.phase=\([a-z]*\).*/\1/p' /proc/cmdline)
echo "$phase" >/tmp/phase
for i in $(seq 1 10); do
    if [ -b /dev/vda ] && { [ "$phase" = missing ] || [ -b /dev/vdb ]; }; then break; fi
    sleep 1
done
if [ "$(cat /sys/block/vda/size)" != 262144 ] ||
   { [ "$phase" != missing ] && [ "$(cat /sys/block/vdb/size)" != 2097152 ]; }; then
    echo 'Missing or misordered virtio disks'
    cat /proc/partitions
    exit 125
fi
test -d /sys/class/ubi
echo 'R3_VM_READY'
rc=0
/bin/sh /guest.sh || rc=$?
trap - EXIT
finish "$rc"
"""


class Archive:
    """Write newc directly, including a guest-only console node."""
    def __init__(self, output):
        self.output = output
        self.paths = set()

    def add(self, path, data=b"", mode=stat.S_IFREG | 0o755, device=(0, 0)):
        name = str(path).lstrip("/")
        if not name or name in self.paths:
            return
        if ".." in name.split("/"):
            raise ValueError(name)
        self.directory(posixpath.dirname(name))
        self.paths.add(name)
        filename = os.fsencode(name) + b"\0"
        fields = [len(self.paths), mode, 0, 0, 1, 0, len(data),
                  0, 0, *device, len(filename), 0]
        header = "070701" + "".join(f"{x:08x}" for x in fields)
        self.output.write(header.encode() + filename + bytes(-(110 + len(filename)) % 4))
        self.output.write(data)
        self.output.write(bytes(-len(data) % 4))

    def directory(self, name):
        self.add(name, mode=stat.S_IFDIR | 0o755)

    def link(self, name, target):
        self.add(name, os.fsencode(target), stat.S_IFLNK | 0o777)


def native(archive):
    commands = ("busybox cp stat getfattr setfattr diff flock find tar "
                "sha256sum findmnt readlink").split()
    for name in commands:
        binary = Path(shutil.which(name) or f"/bin/{name}")
        archive.add(f"bin/{name}", binary.read_bytes())
        # Run ldd only on trusted native Debian programs.
        deps = subprocess.check_output(["ldd", binary], text=True)
        if "not found" in deps:
            raise RuntimeError(deps)
        for dep in re.findall(r"\s(/\S+)\s+\(", deps):
            if dep.lstrip("/") not in archive.paths:
                archive.add(dep, Path(dep).read_bytes())
    emulator = Path(shutil.which("qemu-aarch64-static") or "/usr/bin/qemu-aarch64-static")
    archive.add("bin/qemu-aarch64-static", emulator.read_bytes())
    for name in subprocess.check_output(["/bin/busybox", "--list"], text=True).splitlines():
        archive.link(f"bin/{name}", "busybox")
    archive.link("bin/sh", "busybox")
    archive.link("usr/bin", "/bin")
    archive.link("usr/sbin", "/sbin")


def modules(archive):
    seen = set()
    # virtio_blk alone does not bring in the PCI transport.
    for module in ("virtio_pci", "virtio_blk", "ext4", "overlay", "ubi"):
        lines = subprocess.check_output(
            ["/sbin/modprobe", "--show-depends", module], text=True)
        for line in lines.splitlines():
            if not line.startswith("insmod "):
                continue
            path = Path(line.split()[1])
            if path in seen:
                continue
            seen.add(path)
            data = path.read_bytes()
            if path.suffix == ".xz":
                data = lzma.decompress(data)
            elif path.suffix != ".ko":
                raise ValueError(f"Unsupported module compression: {path}")
            archive.add(f"modules/{len(seen):04d}-{path.name.removesuffix('.xz')}", data)


def firmware(archive, root):
    def put(relative):
        path = root / relative
        if path.parent.resolve() != path.parent:
            raise ValueError(f"Unexpected symlink in firmware directory: {path.parent}")
        dest = f"arm/{relative}"
        if path.is_symlink():
            # Resolve link names in the firmware namespace only. Never dereference
            # an OpenWrt absolute symlink against the Debian host's filesystem.
            target = posixpath.normpath(posixpath.join("/", str(path.parent.relative_to(root)),
                                                       os.readlink(path)))
            archive.link(dest, "/arm/" + target.lstrip("/"))
        elif path.is_file():
            archive.add(dest, path.read_bytes())
        else:
            raise ValueError(f"Expected firmware file: {path}")

    for directory in ("lib", "usr/lib"):
        if (root / directory).resolve() != root / directory:
            raise ValueError(f"Unexpected firmware library directory: {directory}")
        for path in sorted((root / directory).glob("*.so*")):
            put(path.relative_to(root))
    for name in ("block", "uci"):
        put(f"sbin/{name}")
        wrapper = f'#!/bin/sh\nexec /bin/qemu-aarch64-static -L /arm /arm/sbin/{name} "$@"\n'
        archive.add(f"sbin/{name}", wrapper.encode())
    put("bin/busybox")
    for name in ("cp", "tar", "ash"):
        archive.link(f"arm/bin/{name}", "busybox")
    for name in ("getfattr", "setfattr"):
        put(f"usr/bin/{name}")


def initramfs(dest, root, script, case):
    with gzip.open(dest, "xb", compresslevel=1) as output:
        archive = Archive(output)
        for directory in ("proc", "sys", "dev", "tmp", "run", "etc/config", "mnt", "lab", "modules"):
            archive.directory(directory)
        archive.add("dev/console", mode=stat.S_IFCHR | 0o600, device=(5, 1))
        archive.link("etc/mtab", "/proc/mounts")
        archive.link("var", "/tmp")
        archive.add("init", INIT.encode())
        native(archive)
        modules(archive)
        firmware(archive, root)
        archive.add("lab/case", case.encode(), stat.S_IFREG | 0o444)
        archive.add("lab/guest-only", b"houyi-disposable-disks", stat.S_IFREG | 0o444)
        archive.add("guest.sh", script.read_bytes().replace(b"\r\n", b"\n"), stat.S_IFREG | 0o644)
        extra = script.parent / "guest-files"
        if extra.is_symlink():
            raise ValueError(f"Unexpected symlink: {extra}")
        for path in sorted(extra.rglob("*")):
            name = Path("lab") / path.relative_to(extra)
            if path.is_symlink():
                raise ValueError(f"Unexpected symlink: {path}")
            if path.is_dir():
                archive.directory(name)
            elif path.is_file():
                archive.add(name, path.read_bytes(), stat.S_IFREG | (path.stat().st_mode & 0o777))
            else:
                raise ValueError(f"Expected ordinary file or directory: {path}")
        archive.add("TRAILER!!!", mode=0)


def run(kernel, phase):
    args = ["qemu-system-x86_64", "-no-user-config", "-nodefaults",
            "-accel", "tcg", "-m", "1024", "-smp", "1", "-nic", "none",
            "-display", "none", "-monitor", "none", "-serial", "stdio", "-no-reboot",
            "-kernel", kernel, "-initrd", "initrd.gz",
            "-append", f"console=ttyS0,115200 rdinit=/init panic=1 quiet loglevel=3 lab.phase={phase}"]
    for num, size, label in [(22, 128, "rootfs_data"), (23, 1024, "plugin")]:
        disk = Path(f"p{num}.raw")
        if num == 23 and phase == "missing":
            continue
        if phase in ("once", "request"):
            with disk.open("xb") as image:
                image.truncate(size << 20)
            subprocess.run(["/sbin/mkfs.ext4", "-q", "-F", "-L", label, disk], check=True)
        if disk.is_symlink() or not disk.is_file() or disk.stat().st_size != size << 20:
            raise RuntimeError("Unexpected guest disk")
        args += ["-drive", f"if=none,id=p{num},format=raw,file={disk}",
                 "-device", f"virtio-blk-pci,drive=p{num},addr={num:#x}"]

    result = None
    with subprocess.Popen(args, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
                          stderr=subprocess.STDOUT) as vm:
        timer = threading.Timer(600, vm.kill)
        timer.start()
        try:
            for line in vm.stdout:
                sys.stdout.buffer.write(line)
                sys.stdout.buffer.flush()
                if b'Segmentation fault' in line or b'uncaught target signal' in line:
                    raise RuntimeError("Target process crashed")
                match = re.fullmatch(rb"R3_VM_STATUS=([0-9]+)", line.strip())
                if match:
                    result = int(match[1])
            if vm.wait() or result is None:
                raise RuntimeError(f"VM did not finish cleanly (qemu={vm.returncode})")
            return result
        finally:
            timer.cancel()
            if vm.poll() is None:
                vm.kill()


def main():
    if len(sys.argv) not in (2, 3):
        raise SystemExit(__doc__)
    case = sys.argv[2] if len(sys.argv) == 3 else "cycle"
    if case not in ("normal", "empty", "stock", "copy", "select", "cycle"):
        raise SystemExit(__doc__)
    root = Path(sys.argv[1]).resolve(strict=True)
    script = Path(__file__).resolve().parent / "guest.sh"
    if script.is_symlink() or not script.is_file():
        raise ValueError("Expected a regular guest script")
    kernel = Path("/boot") / f"vmlinuz-{os.uname().release}"
    if not kernel.is_file():
        raise FileNotFoundError(kernel)
    original = Path.cwd()
    qemu_dir = str(Path(shutil.which("qemu-aarch64-static") or "/usr/bin/qemu-aarch64-static").resolve(strict=True).parent)
    with tempfile.TemporaryDirectory(prefix="r3-vm-", dir=original) as work:
        os.chdir(work)
        try:
            os.environ.clear()
            os.environ.update(PATH="/usr/sbin:/usr/bin:/sbin:/bin:" + qemu_dir, LC_ALL="C",
                              HOME=work, TMPDIR=work, XDG_CACHE_HOME=work)
            initramfs("initrd.gz", root, script, case)
            phases = ("request", "switch", "persist", "missing") if case == "cycle" else ("once",)
            for phase in phases:
                print(f"BOOT {phase}", flush=True)
                rc = run(kernel, phase)
                if rc:
                    return rc
            return 0
        finally:
            os.chdir(original)


if __name__ == "__main__":
    sys.exit(main())

#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-only
"""Linux, no mounts or elevated privileges: python3 test-clone.py [clone-upper]"""
import os
from pathlib import Path
import stat
import subprocess
import sys
import tempfile
import unittest


SOURCE = Path(__file__).resolve().parents[2] / "config/p23/clone-upper.c"


def metadata(path):
    st = path.lstat()
    return (st.st_mode, st.st_uid, st.st_gid, st.st_atime_ns, st.st_mtime_ns,
            None if stat.S_ISDIR(st.st_mode) else (st.st_size, st.st_nlink))


class CloneTest(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.base = Path(tmp.name).resolve()
        self.src = self.base / "upper"
        self.src.mkdir()
        self.dst = self.base / "copy"

    def clone(self, src=None, dst=None, *, ok=False, cwd=None):
        result = subprocess.run([binary, src or self.src, dst or self.dst], cwd=cwd,
                                capture_output=True, timeout=15)
        self.assertEqual(result.returncode, 0 if ok else 1, result.stderr)
        if not ok:
            self.assertTrue(result.stderr)

    def test_files(self):
        directory = self.src / "dir"
        directory.mkdir()
        file = directory / "-spaced name\n"
        payload = bytes(range(256)) * 769 + b"end"
        file.write_bytes(payload)
        os.link(file, self.src / "alias")
        os.link(file, self.src / ".alias2")
        (directory / "empty").touch()
        os.setxattr(file, "user.binary", b"\xff\x00\x02\x00")
        os.setxattr(file, "user.empty", b"")
        os.setxattr(self.src, "user.root", b"root")
        file.chmod(0o440)
        directory.chmod(0o750)
        for item in (self.src, directory, file):
            os.utime(item, ns=(1700000000000000001, 1700000000000000002))
        expected = {p.relative_to(self.src): (metadata(p), p.lstat().st_ctime_ns)
                    for p in (self.src, directory, file, self.src / "alias",
                              self.src / ".alias2", directory / "empty")}
        self.clone(ok=True)
        for name, (info, ctime) in expected.items():
            self.assertEqual(metadata(self.src / name), info)
            self.assertEqual((self.src / name).lstat().st_ctime_ns, ctime)
            self.assertEqual(metadata(self.dst / name), info)
        out = self.dst / file.relative_to(self.src)
        self.assertTrue(out.samefile(self.dst / "alias"))
        self.assertTrue(out.samefile(self.dst / ".alias2"))
        self.assertFalse(out.samefile(file))
        self.assertEqual(out.read_bytes(), payload)
        self.assertEqual(os.getxattr(out, "user.binary"), b"\xff\x00\x02\x00")
        self.assertEqual(os.getxattr(out, "user.empty"), b"")
        self.assertEqual(os.getxattr(self.dst, "user.root"), b"root")

    def test_symlink(self):
        link = self.src / "link"
        link.symlink_to("../absent")
        original = metadata(link)
        noatime = bool(os.statvfs(self.src).f_flag & os.ST_NOATIME)
        self.clone(ok=noatime)
        self.assertEqual(metadata(link), original)
        if noatime:
            self.assertEqual(metadata(self.dst / "link"), original)
            self.assertEqual(os.readlink(self.dst / "link"), "../absent")
        self.assertFalse((self.base / "absent").exists())

    def test_existing_destination(self):
        self.dst.mkdir()
        sentinel = self.dst / "sentinel"
        sentinel.write_bytes(b"keep")
        self.clone()
        self.assertEqual(sentinel.read_bytes(), b"keep")
        alias = self.base / "alias"
        alias.symlink_to(self.dst)
        self.clone(dst=alias)
        self.clone(dst=alias / "child")
        self.assertTrue(alias.is_symlink())
        self.assertEqual(list(self.dst.iterdir()), [sentinel])

    def test_paths(self):
        sub = self.src / "sub"
        sub.mkdir()
        alias = self.base / "alias"
        alias.symlink_to(self.src)
        for path in (alias, alias / "sub", sub / "..", self.base / "missing"):
            self.clone(src=path)
            self.assertFalse(self.dst.exists())
        self.clone(dst=sub / "copy")
        self.clone(dst="copy", cwd=sub)
        self.assertFalse((sub / "copy").exists())

    def test_external_hard_link(self):
        outside = self.base / "origin"
        outside.write_bytes(b"preserve")
        os.link(outside, self.src / "reference")
        self.clone()
        self.assertEqual(outside.read_bytes(), b"preserve")
        self.assertEqual(outside.stat().st_nlink, 2)

    def test_unsupported_attribute(self):
        os.setxattr(self.src, "user.overlay.redirect", b"/lower")
        self.clone()

    def test_fifo(self):
        os.mkfifo(self.src / "fifo")
        self.clone()


if __name__ == "__main__":
    if len(sys.argv) > 2:
        raise SystemExit(__doc__)
    with tempfile.TemporaryDirectory() as build:
        if len(sys.argv) == 2:
            binary = Path(sys.argv.pop()).resolve(strict=True)
        else:
            binary = Path(build) / "clone-upper"
            subprocess.run(["cc", "-std=c11", "-Os", "-Wall", "-Wextra", "-Werror",
                            SOURCE, "-o", binary], check=True)
        unittest.main(verbosity=2)

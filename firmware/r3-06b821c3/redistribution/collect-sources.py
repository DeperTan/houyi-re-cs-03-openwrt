#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-only
"""python3 collect-sources.py CACHE OUTPUT.zip

CACHE/{base,packages,luci}.tgz are the pinned OpenWrt GitHub tarballs.
CACHE/dl/ holds the 53 original downloads. No local build tree is copied.
"""
import hashlib
import re
import runpy
import sys
import tarfile
import zipfile
from pathlib import Path

here = Path(__file__).resolve().parent
r2 = runpy.run_path(str(here.parents[1] / "r2-06b821c3/redistribution/fetch-sources.py"))
feeds = r2["FEEDS"]
sha = lambda data: hashlib.sha256(data).hexdigest()


def rows(name):
    return [s.split("\t") for s in (here / name).read_text(encoding="utf-8").splitlines()[1:]]


def main(cache, output):
    paths = {feed: set() for feed in feeds}
    for row in rows("package-sources.tsv"):
        feed, folder = row[4].split("/", 1)
        if row[3] != feeds[feed][1]:
            raise ValueError(row[0])
        paths[feed].add(folder)
    if sum(map(len, paths.values())) != 76:
        raise ValueError("Unexpected recipe set")
    locked = rows("downloads.tsv")
    if len(locked) != 53:
        raise ValueError("Unexpected download count")
    omitted = []
    with zipfile.ZipFile(output, "x", allowZip64=True) as z:
        def add(name, data, mode=0o644, store=False):
            if name.startswith("/") or ".." in name.split("/") or name in z.NameToInfo:
                raise ValueError(name)
            item = zipfile.ZipInfo(name, (2026, 12, 21, 0, 0, 0))
            item.create_system = 3
            item.external_attr = (0o100000 | (mode & 0o777)) << 16
            z.writestr(item, data, compress_type=zipfile.ZIP_STORED if store else zipfile.ZIP_DEFLATED)

        def source_files(archive, prefix, include):
            with tarfile.open(archive, "r|*") as t:
                for m in t:
                    name = m.name.partition("/")[2]
                    if not name or not m.isfile() or not include(name):
                        continue
                    data = t.extractfile(m).read()
                    if (name.lower().endswith((".key", ".pem", ".der", ".p12", ".pfx", ".jks"))
                            or re.search(rb"-----BEGIN [A-Z0-9 ]*PRIVATE KEY-----", data)):
                        omitted.append(prefix + name)
                        continue
                    add(prefix + name, data, m.mode)

        for feed, (repo, commit, checksum) in feeds.items():
            archive = cache / (feed + ".tgz")
            if sha(archive.read_bytes()) != checksum:
                raise ValueError(repo + "-" + commit)
            selected = set(r2["EXTRAS"][feed]) | {d + "/" for d in paths[feed]}
            if feed == "base":
                selected.add("toolchain/gcc/")
            prefixes = tuple(p for p in selected if p.endswith("/"))
            source_files(archive, feed + "/", lambda n: n in selected or n.startswith(prefixes))
            for p in paths[feed]:
                z.getinfo(feed + "/" + p + "/Makefile")
        for name, checksum, _ in locked:
            f = cache / "dl" / name
            if sha(f.read_bytes()) != checksum:
                raise ValueError(name)
            if name.startswith(("openssl-", "libwebsockets-")):
                source_files(f, "source/" + name.removesuffix(".tar.gz") + "/", lambda n: True)
            else:
                add("dl/" + name, f.read_bytes(), store=True)
        for name in ("package-sources.tsv", "downloads.tsv", "ffmpeg-build.txt", "libdeflate-COPYING.txt"):
            add(name, (here / name).read_bytes())
        add("excluded-fixtures.txt", ("\n".join(sorted(omitted)) + "\n").encode())
    with zipfile.ZipFile(output) as z:
        if z.testzip():
            raise ValueError("Invalid source archive CRC")
        print(len(z.namelist()), "entries,", len(omitted), "excluded files")
    print(sha(output.read_bytes()), " " + output.name)


if __name__ == "__main__":
    if len(sys.argv) != 3:
        raise SystemExit(__doc__)
    main(Path(sys.argv[1]), Path(sys.argv[2]))

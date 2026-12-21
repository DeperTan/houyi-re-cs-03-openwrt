#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-only
"""Fetch the AdGuard Home Go dependency sources used in the r3 offline APK."""
import base64
import concurrent.futures
import hashlib
import io
from pathlib import Path, PurePosixPath
import re
import subprocess
import sys
import zipfile

HERE = Path(__file__).resolve().parent
LOCK = HERE / "go-modules.tsv"
NOTICE = re.compile(r"^(?:licen[sc]e|notice|copying|copyright|authors|patents|contributors)(?:\b|_)", re.I)
SOURCE = {".go", ".h", ".c", ".cc", ".s", ".S", ".inc", ".syso", ".asm", ".m"}
PRIVATE = re.compile(rb"-----BEGIN [^\r\n-]*PRIVATE KEY-----")


def get(row):
    mod, version, checksum, url = row
    prefix = f"{mod}@{version}/"
    if not re.fullmatch(r"https://proxy\.golang\.org/[a-z0-9.!_/-]+/@v/[a-z0-9.!_+-]+\.zip", url):
        raise ValueError(url)
    body = subprocess.check_output(["curl", "-q", "-fsSL", "--proto", "=https",
                                    "--connect-timeout", "10", "--max-time", "85",
                                    "--retry", "2", url])
    files = {}
    digest = hashlib.sha256()
    notices = 0
    with zipfile.ZipFile(io.BytesIO(body)) as source:
        for name in sorted(source.namelist()):
            if not name.startswith(prefix) or ".." in name or "\\" in name:
                raise ValueError(name)
            data = source.read(name)
            digest.update(f"{hashlib.sha256(data).hexdigest()}  {name}\n".encode())
            path = PurePosixPath(name)
            notice = NOTICE.match(path.name)
            if not notice and (path.name.endswith("_test.go") or
                               set(path.parts) & {"testdata", "fixtures", "examples", "test", "tests"} or
                               (path.name not in {"go.mod", "go.sum", "Makefile"} and path.suffix not in SOURCE)):
                continue
            if PRIVATE.search(data) or b"\0" in data:
                continue
            if notice:
                notices += 1
            files["modules/" + name] = data
    if "h1:" + base64.b64encode(digest.digest()).decode() != checksum:
        raise ValueError("Mismatch for " + mod)
    print(mod, "OK", len(files), "notices", notices, flush=True)
    return files


def main(out):
    rows = [line.split("\t") for line in LOCK.read_text(encoding="utf8").splitlines()[1:]]
    if len(rows) != 45 or len(set(r[0] for r in rows)) != 45:
        raise ValueError("Unexpected Go module set")
    files = {"go-modules.tsv": LOCK.read_bytes().replace(b"\r\n", b"\n"),
             "fetch-go.py": Path(__file__).read_bytes().replace(b"\r\n", b"\n")}
    with concurrent.futures.ThreadPoolExecutor(12) as pool:
        for result in pool.map(get, rows):
            files.update(result)
    with zipfile.ZipFile(out, "x") as z:
        for name, data in sorted(files.items()):
            item = zipfile.ZipInfo(name, (2026, 12, 21, 0, 0, 0))
            item.create_system = 3
            item.external_attr = 0o100644 << 16
            z.writestr(item, data, compress_type=zipfile.ZIP_DEFLATED)
    print(hashlib.sha256(out.read_bytes()).hexdigest(), out.name)


if __name__ == "__main__":
    main(Path(sys.argv[1]))

#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-only
"""Create a matched PC-side offline distribution, using an explicit file list."""
import hashlib
from pathlib import Path
import runpy
import subprocess
import sys
import zipfile


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def main(folder):
    here = Path(__file__).resolve().parent
    tools = runpy.run_path(str(here / "repack-r1.py"))
    image = folder / "re-cs-03-nss-r3-extroot-factory.bin"
    payload = folder / "r3-apps.tar"
    tools["check_image"](image.read_bytes(), b"r3-06b821c3")
    lock = subprocess.check_output(["unsquashfs", "-cat", "-offset", str(tools["OFFSET"]),
                                    image, "etc/houyi-r3.cache"])
    if lock != f"{digest(payload)} {payload.stat().st_size}\n".encode():
        raise SystemExit("Firmware cache lock does not match payload")
    bundle = folder / "re-cs-03-nss-r3-offline.zip"
    files = [image, payload, here / "stage-r3.ps1", here / "stage-r3.sh",
             here / "stage-r3-device.sh", here.parent / "config/p23/README.md"]
    with zipfile.ZipFile(bundle, "x") as z:
        def put(name, data):
            entry = zipfile.ZipInfo(name, (2026, 12, 21, 0, 0, 0))
            entry.create_system = 3
            entry.external_attr = (0o100755 if name.endswith(".sh") else 0o100644) << 16
            z.writestr(entry, data)
        for path in files:
            data = path.read_bytes()
            if path in (image, payload):
                put(path.name + ".sha256", f"{digest(path)}  {path.name}\n".encode())
            else:
                data = data.replace(b"\r\n", b"\n")
            put(path.name, data)
    with zipfile.ZipFile(bundle) as z:
        if z.testzip() or len(z.namelist()) != 8:
            raise SystemExit("Invalid bundle")
    line = f"{digest(bundle)}  {bundle.name}\n"
    bundle.with_suffix(".zip.sha256").write_bytes(line.encode())
    print(line.strip())


if __name__ == "__main__":
    if len(sys.argv) != 2:
        raise SystemExit("Usage: python3 scripts/bundle-r3.py OUTPUT-DIR")
    main(Path(sys.argv[1]).resolve(strict=True))

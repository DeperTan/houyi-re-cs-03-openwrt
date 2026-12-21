#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-only
"""Build the offline distribution in the directory containing the two inputs."""
import hashlib
from pathlib import Path
import sys
import zipfile

repo = Path(__file__).resolve().parents[1]
docs = repo / "firmware/r2-06b821c3"
image = "re-cs-03-nss-r2-apps-factory.bin"
payload = "mihomo-linux-arm64-v1.19.34.gz"
bundle = "re-cs-03-nss-r2-offline.zip"


def digest(path):
    with path.open('rb') as src:
        return hashlib.sha256(src.read()).hexdigest()


def main(out):
    checksum = image + ".sha256"
    if (docs / checksum).read_text().strip() != digest(out / image) + "  " + image:
        raise SystemExit("Unexpected firmware")
    if digest(out / payload) != "daaf78a6240a282cdfd75bcbf98fe321f6bd52765cc29e79f344191198f0b50f":
        raise SystemExit("Unexpected Mihomo payload")
    files = [out / image, docs / checksum, out / payload,
             repo / "scripts/install-r2.ps1", repo / "scripts/install-r2.sh", docs / "INSTALL.txt"]
    archive = out / bundle
    with zipfile.ZipFile(archive, "w") as z:
        for source in files:
            info = zipfile.ZipInfo(source.name, (2026, 12, 21, 0, 0, 0))
            info.create_system = 3
            info.external_attr = (0o100755 if source.suffix == ".sh" else 0o100644) << 16
            data = source.read_bytes()
            if source.name not in (image, payload):
                data = data.replace(b"\r\n", b"\n")
            z.writestr(info, data)
    with zipfile.ZipFile(archive) as z:
        if z.testzip() is not None:
            raise SystemExit("Archive CRC error")
    line = digest(archive) + "  " + bundle
    (out / (bundle + ".sha256")).write_bytes((line + "\n").encode("ascii"))
    print(line)


if __name__ == "__main__":
    if len(sys.argv) != 2:
        raise SystemExit("Usage: python3 scripts/bundle-r2.py DIRECTORY")
    main(Path(sys.argv[1]).resolve(strict=True))

#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-only
"""Bundle the 45 added r2 packages from public, pinned OpenWrt snapshots."""
import argparse
import base64
import concurrent.futures
import hashlib
import io
from pathlib import Path
import re
import subprocess
import tarfile
import zipfile

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
FEEDS = {
    # component: (GitHub mirror, commit from feeds.conf, SHA-256 of tar.gz)
    "base": ("openwrt", "e277c6947434395c6ecc870005320ade582d4fcb",
             "f6e31b5d50f4f9cd92e62baee73f60d11ddc64c5ff4a93431d91fa622036c0be"),
    "packages": ("packages", "b772122b36b088ac7fcd157201d79b0e9c1c83b8",
                 "6f9e2747894de7bf14b0805de804d734dc69d791eaaf4cd0e43e42b972fcc15a"),
    "luci": ("luci", "e1f0fb3912d78784c8d2cb8007808bdc4a141722",
             "d28ba80deb8b26ec54e2ffcc3b9362c167ba2fdbee26be802d47c606e0dee61c"),
}
PW = {
    "passwall2": ("openwrt-passwall2", "73964c0cc6e7adddfa96a728515c5a7eb936dd0c",
                  "86eb3a24811ee5fc7fe49c645f37604676d38f417eafba1d7b41ebc3f582cb68"),
    "passwall_packages": ("openwrt-passwall-packages", "c64fa3fe4454989e709855d18fd2a4392351fdf5",
                          "a960b3921b890ae2d8c1d53d31450afd99f1c91a809c8d0decc5604f86cf54db"),
}
PW_INDEX = {
    "passwall2": "974af95aebdcd5ef208c053cfff7b0ea966ac7d000ddf7440240ada548eaa0c6",
    "passwall_packages": "32c28719432f1c0bc5bb21e9e39e49139aca47ac1038bfba61aca7a913381863",
}
MIRROR = "https://downloads.openwrt.org/snapshots/packages/aarch64_cortex-a53/"
META = {
    "sha256sums": "62b38166bcc07d697727d421de796a0b260f98c3f836d8f1148496d2d781c381",
    "sha256sums.asc": "2c8dcce68f2e37ad88477902b845c12c73e0b20ebad240d81c7f5897401829f1",
    "sha256sums.sig": "50ec8daf6253e942129b49d978c2ef83c0e043d83f7f7e1d5cba30ec1b150982",
}
EXTRAS = {
    "base": ("COPYING", "LICENSES/", "Makefile", "rules.mk", "include/", "scripts/",
             "Config.in", "config/", "package/Makefile", "scripts/feeds"),
    "packages": ("LICENSE",),
    "passwall2": ("LICENSE",),
    "passwall_packages": (),
    "luci": ("LICENSE", "NOTICE", "luci.mk", "build/", "modules/luci-base/src/"),
}


def check(ok, message):
    if not ok:
        raise ValueError(message)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def get(url):
    return subprocess.check_output(["curl", "-q", "--proto", "=https", "-fsSL",
                                    "--retry", "2", "--max-time", "180", url])


def evidence(archive):
    names = [*META, "feeds.conf", *(f"{k}/Packages.manifest" for k in FEEDS)]
    if archive:
        with zipfile.ZipFile(archive) as z:
            meta = {k: z.read("snapshot/" + k) for k in names}
    else:
        with concurrent.futures.ThreadPoolExecutor(4) as pool:
            meta = dict(zip(names, pool.map(get, [MIRROR + k for k in names])))
    checks = {p: h for h, p in (line.split(" *", 1)
                                for line in meta["sha256sums"].decode().splitlines())}
    for k, data in meta.items():
        check(sha(data) == META.get(k, checks.get(k)), f"Snapshot changed: {k}")
    for k, (_, commit, _) in FEEDS.items():
        check(any(row.startswith("src-git " + k + " ") and row.endswith("^" + commit)
                  for row in meta["feeds.conf"].decode().splitlines()), "Wrong feed " + k)
    for feed, digest in PW_INDEX.items():
        key = feed + "/packages.adb"
        if archive:
            with zipfile.ZipFile(archive) as z:
                meta[key] = z.read("snapshot/" + key)
        else:
            meta[key] = get("https://master.dl.sourceforge.net/project/openwrt-passwall-build/"
                            "snapshots/packages/aarch64_cortex-a53/" + key)
        check(sha(meta[key]) == digest, "Changed PassWall index: " + key)
    return meta, checks


def rows(filename):
    return (HERE / filename).read_text(encoding="utf-8").splitlines()[1:]


def package_paths(meta, checks):
    sources = {**FEEDS, **PW}
    paths = {k: set() for k in sources}
    lock = {}
    versions = {}
    for k in FEEDS:
        for entry in meta[k + "/Packages.manifest"].decode().split("\n\n"):
            d = dict(re.findall(r"^(Package|Version|Source|License): (.*)$", entry, re.M))
            if "Package" in d:
                versions[f"{k}/{d['Package']}-{d['Version']}.apk"] = d
    for row in rows("package-sources.tsv"):
        apk, digest, license_id, commit, directory = row.split("\t")
        feed, folder = directory.split("/", 1)
        check(apk.startswith(feed + "/") and apk not in lock, "Wrong feed: " + apk)
        check(commit == sources[feed][1], "Wrong revision for " + apk)
        if feed in FEEDS:
            d = versions[apk]
            recipe = ("package/" if feed == "base" else "") + d["Source"].split("/", 2)[2]
            check(checks[apk] == digest and recipe == folder and d["License"] == license_id, apk)
        paths[feed].add(folder)
        lock[apk] = digest
    check(len(lock) == 45 and sum(map(len, paths.values())) == 29, "Expected 45 APKs and 29 recipes")
    return paths, lock


def source(k, paths):
    repo, commit, expected = {**FEEDS, **PW}[k]
    org = "Openwrt-Passwall" if k in PW else "openwrt"
    body = get(f"https://codeload.github.com/{org}/{repo}/tar.gz/{commit}")
    check(sha(body) == expected, "Wrong upstream tarball: " + repo)
    selected = set(EXTRAS[k]) | {x + "/" for x in paths}
    prefixes = tuple(p for p in selected if p.endswith("/"))
    entries = {}
    with tarfile.open(fileobj=io.BytesIO(body), mode="r:gz") as t:
        for member in t:
            name = member.name.removeprefix(f"{repo}-{commit}/")
            if not (name.startswith(prefixes) or name in selected) or member.isdir():
                continue
            if member.issym() and k == "passwall2":
                check((name, member.linkname) in {
                    ("luci-app-passwall2/po/zh_Hans", "zh-cn"),
                    ("luci-app-passwall2/po/zh_Hant", "zh-tw"),
                }, "Unexpected language alias")
                entries[k + "/" + name] = (member.linkname.encode(), 0o120777)
                continue
            check(member.isfile() and ".." not in name.split("/"), "Unexpected member: " + name)
            entries[k + "/" + name] = (t.extractfile(member).read(), member.mode & 0o777)
    for path in paths:
        check(f"{k}/{path}/Makefile" in entries, f"Missing recipe {path}")
    return entries


def go_notices(row):
    _, mod, version, target = row.split("\t")
    suffix = f"{mod}@{version}/"
    remote = f"https://proxy.golang.org/{mod}/@v/{version}.zip"
    files = {}
    body = get(remote)
    with zipfile.ZipFile(io.BytesIO(body)) as z:
        digest = hashlib.sha256()
        for name in sorted(z.namelist()):
            check(name.startswith(suffix) and ".." not in name.split("/"), "Invalid Go path")
            b = z.read(name)
            digest.update(f"{sha(b)}  {name}\n".encode())
            if re.match(r"^(?:licen[cs]e|copying|notice|copyright|authors)(?:[.\-_].*)?$",
                        name.split("/")[-1], re.I) and not name.lower().endswith(".go"):
                files["go-notices/" + name] = (b, 0o644)
        check("h1:" + base64.b64encode(digest.digest()).decode() == target, "Wrong Go module: " + mod)
    check(files, "No license found: " + mod)
    return files


def download(row):
    name, digest, url = row.split("\t")
    # This version has no project LICENSE at the published source tag.
    if name.startswith("geoview-"):
        return {}
    data = get(url)
    check(sha(data) == digest, "Unexpected source digest: " + name)
    if not name.startswith("wolfssl-"):
        dest = "dl/" if ".tar." in name else "notices/"
        return {dest + name: (data, 0o644)}
    # Exclude the upstream TLS test keys and board examples.
    files = {}
    with tarfile.open(fileobj=io.BytesIO(data), mode="r|gz") as t:
        for m in t:
            short = m.name.partition("/")[2]
            if not m.isfile() or ".." in short.split("/"):
                continue
            if short in ("COPYING", "AUTHORS", "LICENSING", "README.md", "configure.ac", "autogen.sh",
                         "Makefile.am", "CMakeLists.txt") or short.startswith(
                             ("src/", "wolfcrypt/src/", "wolfssl/", "m4/", "cmake/")):
                if short.endswith((".pem", ".crt", ".der", ".key", ".p12", "certs_test.h")):
                    continue
                files["wolfssl-5.8.2/" + short] = (t.extractfile(m).read(), m.mode & 0o777)
    check("wolfssl-5.8.2/COPYING" in files, "Missing wolfSSL license")
    return files


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--snapshot-from", type=Path, help="Read rolling metadata from released ZIP")
    parser.add_argument("--output", type=Path, default=ROOT / "out/r2-06b821c3/r2-app-sources.zip")
    parser.add_argument("--check-cache", type=Path, help="Extracted r2 APK cache to verify against the table")
    args = parser.parse_args()
    meta, checks = evidence(args.snapshot_from)
    paths, lock = package_paths(meta, checks)
    if args.check_cache:
        for p, h in lock.items():
            check(sha((args.check_cache / p).read_bytes()) == h, "Wrong APK: " + p)
    data = {"snapshot/" + k: (v, 0o644) for k, v in meta.items()}
    for name in ("README.md", "fetch-sources.py", "wifischedule-NOTICE.txt",
                 "package-sources.tsv", "go-modules.tsv", "downloads.tsv"):
        data[name] = ((HERE / name).read_bytes(), 0o644)
    with concurrent.futures.ThreadPoolExecutor(6) as pool:
        for entries in pool.map(lambda key: source(key, paths[key]), paths):
            data.update(entries)
        for entries in pool.map(download, rows("downloads.tsv")):
            data.update(entries)
        for entries in pool.map(go_notices, rows("go-modules.tsv")):
            data.update(entries)
    # sha256sum follows symlinks. Both upstream language aliases target directories.
    sums = "".join(f"{sha(b)}  {k}\n" for k, (b, mode) in sorted(data.items()) if mode < 0o10000)
    data["SHA256SUMS"] = (sums.encode(), 0o644)
    out = args.output
    out.parent.mkdir(parents=True, exist_ok=True)
    with zipfile.ZipFile(out, "w") as z:
        for k, (body, mode) in sorted(data.items()):
            info = zipfile.ZipInfo(k)
            info.create_system = 3
            info.external_attr = (0o100000 | mode) << 16
            z.writestr(info, body, zipfile.ZIP_DEFLATED, compresslevel=6)
    with zipfile.ZipFile(out) as z:
        check(z.testzip() is None and all(z.read(k) == b for k, (b, _) in data.items()),
              "Archive verification failed")
    line = f"{sha(out.read_bytes())}  {out.name}\n"
    out.with_suffix(".zip.sha256").write_bytes(line.encode())
    print("45 packages, 29 recipes, 5 feeds and 47 Go module notices.")
    print(line, end="")


if __name__ == "__main__":
    main()

#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-only
"""Offline checks for the RE-CS-03 r2 arm64 socket modules.
Run after build-socket.sh, with unsquashfs, readelf and nm on PATH.
"""
import gzip
import hashlib
import struct
from pathlib import Path
import re
import subprocess as sp
import sys
import tempfile

FACTORY_SHA = "cd2dfbcb842b876a28d437629bb3c41cd0c7d1b58bb9dc6ab4b6b159b689226a"
NEW = ["nf_socket_ipv4", "nf_socket_ipv6", "nft_socket"]
CONTROLS = ["nf_tproxy_ipv4","nf_tproxy_ipv6","nft_tproxy","nf_tables",
            "nf_defrag_ipv4","nf_defrag_ipv6","nf_conntrack"]

def check(condition, message):
    if not condition:
        raise SystemExit(message)

def kernel_image(f):
    check(hashlib.sha256(f).hexdigest() == FACTORY_SHA, "wrong reference image")
    n, stab = struct.unpack_from(">II", f, 8)
    level = []
    while True:
        t = struct.unpack_from(">I", f, n)[0]
        n += 4
        if t == 1:
            end = f.index(0,n)
            level.append(f[n:end].decode())
            n = (end + 4) & ~3
        elif t == 2:
            level.pop()
        elif t == 3:
            length, k = struct.unpack_from(">II", f, n)
            n += 8
            prop = f[stab+k:f.index(0,stab+k)].decode()
            if level == ["", "images", "kernel-1"] and prop == "data":
                return gzip.decompress(f[n:n+length])
            n = (n + length + 3) & ~3
        elif t != 4:
            raise ValueError("kernel-1 image data missing")

def fit_exports(blob):
    """Decode Linux arm64 PREL32 export records. Look for complete runs
    of sorted records referring to actual NUL-terminated symbol names."""
    import array
    import re
    import sys
    values = array.array('i', blob[:len(blob)//4*4])
    if sys.byteorder != 'little':
        values.byteswap()
    valid_name = re.compile(rb'[A-Za-z_][A-Za-z_0-9.]{0,159}\0')
    ranges = []
    for i in range(1,len(values)-1):
        # Name/namespace follow the table. They use relative 32-bit offsets.
        if not 0 < values[i] < 1024 * 1024:
            continue
        if not 0 < values[i+1] < 1024 * 1024:
            continue
        if not valid_name.match(blob, i*4 + values[i]):
            continue
        ranges.append(i)
    groups = []
    selected = set(ranges)
    for i in ranges:
        if i-3 in selected:
            continue
        run = []
        while i in selected:
            run.append(valid_name.match(blob, i*4 + values[i])[0][:-1].decode())
            i += 3
        if len(run) > 64:
            # A tiny number of decreases are section boundaries (GPL vs non-GPL).
            if sum(1 for a,b in zip(run,run[1:]) if a >= b) > 2:
                raise ValueError('unexpected kernel symbol ordering')
            groups.append(run)
    return {sym for group in groups for sym in group}

def modinfo(ko):
    fields = sp.check_output(["readelf","-p",".modinfo",ko], text=True)
    return dict(re.findall(r'\]\s+(\w+)=(.*)', fields))

def imports(ko):
    undefined = sp.check_output(["nm","-u",ko], text=True)
    return {s.split()[-1] for s in undefined.splitlines() if s.strip()}

def exported_names(ko):
    data = sp.check_output(["readelf","-p","__ksymtab_strings",ko], text=True)
    return set(re.findall(r'\]\s+(\w+)',data))

def verify(image, destination, build, baseline):
    kernel = kernel_image(image.read_bytes())
    actual = fit_exports(kernel)
    print("reference FIT kernel SHA256", hashlib.sha256(kernel).hexdigest())
    print("reference FIT PREL32 exported symbols",len(actual))
    sp.run(["unsquashfs","-no-progress","-quiet","-o","6291456","-d",baseline,
            image,"lib/modules"], check=True)
    modules = baseline / "lib/modules/6.18.66"
    vmagic = modinfo(modules / "nft_tproxy.ko")["vermagic"]
    print("reference vermagic", vmagic.strip())
    check(vmagic.strip() == "6.18.66 SMP mod_unload aarch64", "unexpected vermagic")
    symvers = {}
    for line in (build / "Module.symvers").read_text().splitlines():
        _, sym, module, *_ = line.split()
        symvers[sym] = Path(module).name
    expected = {k for k,v in symvers.items() if v == "vmlinux"}
    print("reference FIT vs rebuilt kernel missing",len(expected-actual),"extra",len(actual-expected))
    check(expected == actual,"kernel export set differs")
    for mod in CONTROLS:
        fn = mod + ".ko"
        same = (modules / fn).read_bytes() == (destination / fn).read_bytes()
        print("control", fn, "identical" if same else "DIFFERENT")
        check(same, "control module failed to reproduce")
    for mod in NEW:
        path = destination / (mod + ".ko")
        check(path.read_bytes() == (modules / path.name).read_bytes(),
              f"{mod} differs from the released module")
        check(path.read_bytes()[:6] == b"\x7fELF\x02\x01" and
              struct.unpack_from("<H", path.read_bytes(),18)[0] == 183, "not aarch64")
        info = modinfo(path)
        check(info["name"] == mod and info["vermagic"] == vmagic and info["license"]=="GPL",
              "unexpected modinfo")
        required = set()
        for sym in sorted(imports(path)):
            provider = symvers[sym]
            if provider == "vmlinux":
                check(sym in actual, f"kernel missing {sym}")
            else:
                required.add(provider)
                library = (destination if provider in NEW else modules) / (provider + ".ko")
                check(sym in exported_names(library), f"{provider} missing {sym}")
            print(mod,sym,provider)
        check(required == set(filter(None,info["depends"].split(","))), "dependency mismatch")
        print("verified", mod, info["depends"] or "kernel only",path.stat().st_size,"bytes")
    print("PASS offline compatibility checks. No runtime loading performed.")

if __name__ == "__main__":
    check(len(sys.argv)==4,"usage: verify-socket.py R2-IMAGE STRIPPED-MODULE-DIR KERNEL-BUILD-DIR")
    with tempfile.TemporaryDirectory(prefix="houyi-check-", dir=".") as tmp:
        verify(*map(Path, sys.argv[1:]), Path(tmp)/"reference")

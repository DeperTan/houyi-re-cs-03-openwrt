#!/usr/bin/env python3
"""Extract the two upstream board-data sections of the pinned Git patch."""

import re
import sys


BOARD_DATA = {
    b"package/firmware/ipq-wifi/files/board-jdcloud_re-cs-03.ipq5018",
    b"package/firmware/ipq-wifi/files/board-jdcloud_re-cs-03.qcn6122",
}


def main():
    remaining = set(BOARD_DATA)
    board_sections = []
    patch = sys.stdin.buffer.read()
    for section in re.split(rb"(?=^diff --git )", patch, flags=re.MULTILINE):
        header = re.match(rb"diff --git a/(\S+) b/(\S+)\n", section)
        if not header or header[1] not in BOARD_DATA:
            continue
        path = header[1]
        if path != header[2] or path not in remaining or b"\nGIT binary patch\n" not in section:
            sys.exit(f"Invalid board data patch section: {path.decode()}")
        remaining.remove(path)
        board_sections.append(section)

    if remaining:
        sys.exit(f"Missing board data patch sections: {sorted(remaining)!r}")
    sys.stdout.buffer.write(b"".join(board_sections))


if __name__ == "__main__":
    main()

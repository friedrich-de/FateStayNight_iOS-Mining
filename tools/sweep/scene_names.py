"""Prints the names of the game's scene files, one a line: the scripts at the top of patch.xp3
(the Ultimate Edition's scenes: the days of the three routes, the prologue, the epilogues, the
last episode), without the trial version's.

    python3 tools/sweep/scene_names.py <game folder> > scenes.txt
"""
import os
import struct
import sys
import zlib


def names(archive):
    """The file names in an XP3 archive's index."""
    with open(archive, "rb") as f:
        if f.read(11) != b"XP3\r\n \n\x1a\x8b\x67\x01":
            raise SystemExit("not an XP3 archive: " + archive)
        (offset,) = struct.unpack("<Q", f.read(8))
        if offset == 0x17:  # an index behind a cushion header
            f.seek(19 + 4 + 1 + 8)
            (offset,) = struct.unpack("<Q", f.read(8))
        f.seek(offset)
        if f.read(1)[0] & 7 == 1:
            packed, size = struct.unpack("<QQ", f.read(16))
            index = zlib.decompress(f.read(packed))
        else:
            (size,) = struct.unpack("<Q", f.read(8))
            index = f.read(size)
    at = 0
    while at < len(index):
        tag = index[at:at + 4]
        (size,) = struct.unpack("<Q", index[at + 4:at + 12])
        chunk = index[at + 12:at + 12 + size]
        at += 12 + size
        if tag != b"File":
            continue
        inner = 0
        while inner < len(chunk):
            part = chunk[inner:inner + 4]
            (length,) = struct.unpack("<Q", chunk[inner + 4:inner + 12])
            if part == b"info":
                (count,) = struct.unpack("<H", chunk[inner + 12 + 20:inner + 12 + 22])
                yield chunk[inner + 12 + 22:inner + 12 + 22 + count * 2].decode("utf-16le")
            inner += 12 + length


def scenes(folder):
    found = []
    for name in names(os.path.join(folder, "patch.xp3")):
        name = name.replace("\\", "/")
        if "/" in name or not name.endswith(".ks") or name.startswith("体験版"):
            continue
        found.append(name)
    return sorted(found)


if __name__ == "__main__":
    for scene in scenes(sys.argv[1]):
        print(scene)

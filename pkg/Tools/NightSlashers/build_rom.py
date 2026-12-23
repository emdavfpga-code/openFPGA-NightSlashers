#!/usr/bin/env python3
"""Builds nslasheru.rom for the Night Slashers core from your own MAME ROM sets.

  build_rom.py nslasheru.zip nslasher.zip [-o out.rom]

nslasheru.zip holds the US program, nslasher.zip (the parent set) the graphics and samples.
A merged nslasher.zip works on its own. Needs Python 3 and nothing else.
The result is the same file the MRA describes: the chips joined in order, still encrypted.
"""
import argparse, hashlib, pathlib, sys, zipfile

SIZE, MD5 = 13959168, "5d24e4196f8b460d71abab0d96715c5a"
PROGRAM = [("00.f1", 0x944f3329), ("01.f2", 0xac12d18a)]          # the two halves of each 32-bit word
ORDER = [("mbh-01.9c", 0x1853dafc), ("mbh-00.8c", 0xa877f8a3), ("mbh-08.16e", 0xcdd7f8cb), ("mbh-09.18e", 0x33fa2121),
         None, ("mbh-10.14l", 0xc4d6b116), ("mbh-11.16l", 0x0ec40b6b), ("mbh-06.18c", 0x038c2127), ("mbh-02.14c", 0xb2f158a1),
         ("mbh-03.15c", 0x787787e3), ("mbh-04.16c", 0xeecfe06d), ("mbh-05.17c", 0x1d2b7c17), ("mbh-07.19c", 0xbbd22323),
         ("02.l18", 0x5e63bd91)]


def read_sets(paths):
    """Finds every chip by checksum, whatever its file name."""
    want = {c for _, c in PROGRAM + [x for x in ORDER if x]}; got = {}
    for p in paths:
        try:
            with zipfile.ZipFile(p) as z:
                for i in z.infolist():
                    if i.CRC in want and i.CRC not in got:
                        got[i.CRC] = z.read(i)
        except (OSError, zipfile.BadZipFile) as e:
            sys.exit(f"cannot read {p}: {e}")
    miss = [n for n, c in PROGRAM + [x for x in ORDER if x] if c not in got]
    if miss:
        sys.exit("missing or wrong chip(s): " + ", ".join(miss) + "\nGive both nslasheru.zip and nslasher.zip.")
    return got


def program(low, high):
    out = bytearray(2 * len(low))
    out[0::4] = low[0::2]; out[1::4] = low[1::2]; out[2::4] = high[0::2]; out[3::4] = high[1::2]
    return out


if __name__ == '__main__':
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument('sets', nargs='+', help='your MAME ZIP files'); ap.add_argument('-o', '--output')
    a = ap.parse_args(); r = read_sets(a.sets)
    img = b''.join(r[x[1]] if x else program(*(r[c] for _, c in PROGRAM)) for x in ORDER); md5 = hashlib.md5(img).hexdigest()
    if len(img) != SIZE or md5 != MD5:
        sys.exit(f"result is wrong ({len(img)} bytes, MD5 {md5}); nothing written")
    here = pathlib.Path(__file__).resolve().parent
    out = pathlib.Path(a.output) if a.output else here.parent.parent / 'Assets' / 'nslashers' / 'common' / 'nslasheru.rom'
    out.parent.mkdir(parents=True, exist_ok=True); out.write_bytes(img)
    print(f"OK: {out} ({len(img):,} bytes, MD5 {md5})")

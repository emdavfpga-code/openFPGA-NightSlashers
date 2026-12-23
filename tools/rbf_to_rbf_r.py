#!/usr/bin/env python3
"""Reverse the bits in every byte of a Quartus .rbf to make the Pocket's bitstream.rbf_r.

  rbf_to_rbf_r.py output_files/ap_core.rbf bitstream.rbf_r
"""
import pathlib
import sys

if len(sys.argv) != 3:
    sys.exit(__doc__)
table = bytes(int(f"{b:08b}"[::-1], 2) for b in range(256))
pathlib.Path(sys.argv[2]).write_bytes(pathlib.Path(sys.argv[1]).read_bytes().translate(table))

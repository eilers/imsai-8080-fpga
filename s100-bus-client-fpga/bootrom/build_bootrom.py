#!/usr/bin/env python3
"""Assemble the boot ROM loader and write the generated VHDL package.

    python3 s100-bus-client-fpga/bootrom/build_bootrom.py          # regenerate
    python3 s100-bus-client-fpga/bootrom/build_bootrom.py --check  # fail if the
                                                                    # committed files differ

Outputs (next to the sources, committed so a build needs no Python):
    ../bootrom_image_pkg.vhdl   ROM image, size, length, sum, xor
    hexloader.lst               listing
"""
import argparse
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import asm8080  # noqa: E402


def build():
    with open(os.path.join(HERE, "hexloader.asm"), encoding="utf-8") as f:
        src = f.read()
    asm = asm8080.Assembler()
    mem = asm.run(src)
    image = asm8080.image_bytes(mem, 256, 0x76)
    pkg = asm8080.vhdl_image_package("bootrom_image_pkg", image, "hexloader.asm", 0x76)
    return {
        os.path.join(HERE, "..", "bootrom_image_pkg.vhdl"): pkg,
        os.path.join(HERE, "hexloader.lst"): asm.listing_text(),
    }


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--check", action="store_true")
    args = ap.parse_args()
    bad = 0
    for path, text in build().items():
        path = os.path.normpath(path)
        if args.check:
            try:
                with open(path, encoding="ascii") as f:
                    same = f.read() == text
            except FileNotFoundError:
                same = False
            if not same:
                print(f"build_bootrom: {path} is out of date", file=sys.stderr)
                bad = 1
        else:
            with open(path, "w", encoding="ascii") as f:
                f.write(text)
    return bad


if __name__ == "__main__":
    sys.exit(main())

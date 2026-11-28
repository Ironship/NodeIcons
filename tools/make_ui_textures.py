"""Generates Media/Rounded.tga (16x16 32-bit TGA rounded rectangle for slider tracks).

    python tools/make_ui_textures.py
"""
import math
import struct
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "Media"
SIZE = 16
RADIUS = 5.0
SS = 8


def clamp(v, lo=0.0, hi=1.0):
    return lo if v < lo else hi if v > hi else v


def rounded_coverage(x, y):
    lo, hi = 1.0, SIZE - 1.0
    cx = min(max(x, lo + RADIUS), hi - RADIUS)
    cy = min(max(y, lo + RADIUS), hi - RADIUS)
    return clamp(RADIUS - math.hypot(x - cx, y - cy) + 0.5)


def write_tga(path):
    rows = []
    for py in range(SIZE):
        row = bytearray()
        for px in range(SIZE):
            a = 0.0
            for sy in range(SS):
                for sx in range(SS):
                    a += rounded_coverage(px + (sx + 0.5) / SS, py + (sy + 0.5) / SS)
            v = int(clamp(a / (SS * SS)) * 255 + 0.5)
            row += bytes((v, v, v, v))
        rows.append(row)
    header = struct.pack("<BBBHHBHHHHBB", 0, 0, 2, 0, 0, 0, 0, 0, SIZE, SIZE, 32, 0x28)
    path.write_bytes(header + b"".join(rows))
    print(f"{path.name}: {SIZE}x{SIZE}, {path.stat().st_size} bytes")


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    write_tga(OUT / "Rounded.tga")


if __name__ == "__main__":
    main()

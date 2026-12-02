#!/usr/bin/env python3
"""Novex wallpaper generator.

Draws the default Novex background with nothing but the Python standard
library: a dark vertical gradient, one warm accent glow, and a fainter violet
glow in the opposite corner.  Run it again to reproduce the shipped file:

    python3 assets/generate-wallpaper.py assets/wallpaper.png
"""

import math
import struct
import sys
import zlib

WIDTH = 1280
HEIGHT = 720

BASE = (0x14, 0x12, 0x1A)
SURFACE = (0x1D, 0x1A, 0x26)
ACCENT = (0xF0, 0xB2, 0x6B)
VIOLET = (0x8F, 0x7F, 0xF0)


def mix(a, b, t):
    t = max(0.0, min(1.0, t))
    return tuple(int(round(a[i] + (b[i] - a[i]) * t)) for i in range(3))


def glow(x, y, cx, cy, radius, strength):
    """Soft falloff, 0..strength."""
    dx = (x - cx) * (WIDTH / HEIGHT)
    dy = y - cy
    d = math.sqrt(dx * dx + dy * dy) / radius
    if d >= 1.0:
        return 0.0
    return strength * (1.0 - d) ** 3


def pixel(x, y):
    # Vertical gradient, subtly darker at the bottom.
    t = y / (HEIGHT - 1)
    colour = mix(BASE, SURFACE, t * 0.75)

    # Warm accent glow, lower right.
    g = glow(x, y, 0.74, 0.70, 0.62, 0.30)
    if g:
        colour = mix(colour, ACCENT, g)

    # Faint violet wash, upper left.
    g = glow(x, y, 0.12, 0.14, 0.55, 0.14)
    if g:
        colour = mix(colour, VIOLET, g)

    return colour


def write_png(path):
    rows = []
    for y in range(HEIGHT):
        ny = y / (HEIGHT - 1)
        raw = bytearray()
        raw.append(1)  # filter: Sub - keeps flat gradients small
        prev = (0, 0, 0)
        for x in range(WIDTH):
            r, g, b = pixel(x / (WIDTH - 1), ny)
            raw.extend(((r - prev[0]) & 0xFF, (g - prev[1]) & 0xFF, (b - prev[2]) & 0xFF))
            prev = (r, g, b)
        rows.append(bytes(raw))

    ihdr = struct.pack(">IIBBBBB", WIDTH, HEIGHT, 8, 2, 0, 0, 0)

    def chunk(kind, data):
        return (
            struct.pack(">I", len(data))
            + kind
            + data
            + struct.pack(">I", zlib.crc32(kind + data) & 0xFFFFFFFF)
        )

    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr)
    png += chunk(b"IDAT", zlib.compress(b"".join(rows), 9))
    png += chunk(b"IEND", b"")

    with open(path, "wb") as handle:
        handle.write(png)
    return len(png)


if __name__ == "__main__":
    target = sys.argv[1] if len(sys.argv) > 1 else "assets/wallpaper.png"
    print("%s: %d bytes" % (target, write_png(target)))

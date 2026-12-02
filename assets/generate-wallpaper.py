#!/usr/bin/env python3
"""Generate the Novex default wallpaper.

The image is drawn procedurally from the Novex palette, so the repository
does not need to carry a large binary asset that nobody can edit.  The output
is deterministic: the same script always produces byte-identical PNG data,
which the test suite relies on.

Usage:
    assets/generate-wallpaper.py [-o OUTPUT] [--width W] [--height H]
"""

from __future__ import annotations

import argparse
import math
import struct
import zlib
from pathlib import Path

# Novex palette (see docs/ARCHITECTURE.md).
BASE = (0x14, 0x12, 0x1A)
DEEP = (0x0E, 0x0C, 0x14)
SURFACE = (0x1D, 0x1A, 0x26)
ACCENT = (0xF0, 0xB2, 0x6B)  # amber
VIOLET = (0x8F, 0x7F, 0xF0)

DEFAULT_OUTPUT = Path(__file__).resolve().parent / "wallpapers" / "novex-dusk.png"


def _lerp(a: float, b: float, t: float) -> float:
    return a + (b - a) * t


def _blend(dst: list[float], src: tuple[int, int, int], amount: float) -> None:
    amount = max(0.0, min(1.0, amount))
    for i in range(3):
        dst[i] = _lerp(dst[i], float(src[i]), amount)


def _glow(x: float, y: float, cx: float, cy: float, radius: float) -> float:
    """Soft radial falloff, 1.0 at the centre and 0.0 beyond ``radius``."""
    dx = (x - cx) / radius
    dy = (y - cy) / radius
    d = math.hypot(dx, dy)
    if d >= 1.0:
        return 0.0
    return (1.0 - d) ** 2


def render(width: int, height: int) -> bytes:
    """Return raw RGB rows (no padding) for the wallpaper."""
    rows = bytearray()
    for y in range(height):
        v = y / max(1, height - 1)
        # Vertical fall: deep at the top, slightly lifted at the bottom.
        for x in range(width):
            u = x / max(1, width - 1)
            pixel = [
                _lerp(_lerp(DEEP[0], BASE[0], v), SURFACE[0], 0.35 * v),
                _lerp(_lerp(DEEP[1], BASE[1], v), SURFACE[1], 0.35 * v),
                _lerp(_lerp(DEEP[2], BASE[2], v), SURFACE[2], 0.35 * v),
            ]

            # Two off-screen glows: violet in the upper left, amber lower right.
            violet = _glow(u, v, 0.16, 0.10, 0.85)
            amber = _glow(u, v, 0.92, 0.96, 0.95)
            _blend(pixel, VIOLET, 0.30 * violet)
            _blend(pixel, ACCENT, 0.26 * amber)

            # Gentle vignette so panels and window borders stay readable.
            edge = min(u, 1.0 - u, v, 1.0 - v)
            _blend(pixel, (0, 0, 0), 0.35 * (1.0 - min(1.0, edge / 0.22)) ** 2)

            # Ordered dither keeps the gradients free of visible banding.
            dither = ((x * 3 + y * 5) % 4 - 1.5) * 0.9
            rows.extend(
                max(0, min(255, int(round(c + dither)))) for c in pixel
            )
    return bytes(rows)


def write_png(path: Path, width: int, height: int, raw: bytes) -> None:
    stride = width * 3
    filtered = bytearray()
    for y in range(height):
        filtered.append(0)  # filter type 0 (None)
        filtered.extend(raw[y * stride : (y + 1) * stride])

    def chunk(tag: bytes, payload: bytes) -> bytes:
        return (
            struct.pack(">I", len(payload))
            + tag
            + payload
            + struct.pack(">I", zlib.crc32(tag + payload) & 0xFFFFFFFF)
        )

    header = struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0)
    png = (
        b"\x89PNG\r\n\x1a\n"
        + chunk(b"IHDR", header)
        + chunk(b"IDAT", zlib.compress(bytes(filtered), 9))
        + chunk(b"IEND", b"")
    )
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(png)


def main() -> int:
    parser = argparse.ArgumentParser(description="Generate the Novex wallpaper.")
    parser.add_argument("-o", "--output", type=Path, default=DEFAULT_OUTPUT)
    parser.add_argument("--width", type=int, default=2560)
    parser.add_argument("--height", type=int, default=1440)
    args = parser.parse_args()

    if args.width < 16 or args.height < 16:
        parser.error("width and height must be at least 16 pixels")

    write_png(args.output, args.width, args.height, render(args.width, args.height))
    print(f"wrote {args.output} ({args.width}x{args.height})")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

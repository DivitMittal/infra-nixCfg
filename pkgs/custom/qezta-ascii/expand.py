"""Expand cells.npz into the files the players read.

OUT/wall.qwl       qezta-wall's loop, 96 x 48 cells
OUT/fetch/N.txt    areofyl/fetch's frames=, N columns wide
OUT/fetch/logo.txt the still that fetch spins where no N fits
"""

import argparse
import struct
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont

FPS = 10
FETCH = (24, 34, 44, 58)
# Ice from white to dark, then red from pink to dark.
COLORS = ("f2fbff", "bfe8f9", "8fdcf6", "5bb6da", "2c86ab", "17607d", "ff9db8", "ff3d74", "ff0052", "c4003f", "84002c")
ANSI = (97, 97, 96, 96, 36, 36, 97, 91, 91, 31, 31)
# fetch makes a relief from its own table of characters, in which @ % # * are nearly flat.
RELIEF = str.maketrans(".:-=+*#%@", ".:+soydNM")
# Pairs that terminal fonts draw as one wide sign.
LIGATURES = set(r".. .- .= :: := -- -| =: == =| ++ ** */ #: #= ## #_ %% __ /= /* // /\ \/ \\ |- || |=".split())


def rgb(color):
    return tuple(bytes.fromhex(COLORS[color]))


def wall(glyphs, cells, font_path, cell=9, fill=0.5):
    """qezta-wall's format (../qezta-wall/loop.h): one byte per cell and frame."""
    count, rows, cols = cells.shape
    zoom, height = 4, cell * 2
    font = ImageFont.truetype(font_path, int(height * zoom * 0.85))
    ascent, descent = font.getmetrics()
    at = ((cell * zoom - font.getlength("M")) / 2, (height * zoom - ascent - descent) / 2)
    atlas = b""
    for char in glyphs:
        tile = Image.new("L", (cell * zoom, height * zoom))
        ImageDraw.Draw(tile).text(at, char, 255, font)
        atlas += tile.resize((cell, height), Image.BOX).tobytes()
    head = struct.pack("<4s10H", b"QWL1", cols, rows, cell, height, round(rows / fill), count, FPS, len(glyphs), len(COLORS), 0)
    palette = b"".join(struct.pack("<I", r << 16 | g << 8 | b) for r, g, b in map(rgb, range(len(COLORS))))
    return head + palette + atlas + cells.tobytes()


def text(glyphs, cells, escape):
    """One frame as text; escape(colour, twin) starts a colour. Terminals only join characters
    of one colour, so the second half of a pair that would join gets the colour's twin."""
    lines = []
    for row in cells:
        line, started, color, twin, before = "", "", None, 0, ""
        for code in row:
            char = glyphs[code >> 4]
            if char != " ":
                twin = (twin if color == code & 15 else 0) ^ (before + char in LIGATURES)
                color = code & 15
                if escape(color, twin) != started:
                    started = escape(color, twin)
                    line += started
            line, before = line + char, char
        lines.append(line.rstrip() + ("\x1b[0m" if started else "") + "\n")
    return "".join(lines)


def truecolor(color, twin):
    r, g, b = rgb(color)
    return f"\x1b[38;2;{r};{g};{b ^ twin}m"


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("cells")
    parser.add_argument("out", type=Path)
    parser.add_argument("--font", required=True)
    args = parser.parse_args()

    data = np.load(args.cells)
    glyphs = data["glyphs"].tobytes().decode()
    loops = {int(name[1:]): np.ascontiguousarray(np.moveaxis(data[name], -1, 0)) for name in data if name != "glyphs"}

    (args.out / "fetch").mkdir(parents=True)
    (args.out / "wall.qwl").write_bytes(wall(glyphs, loops[96], args.font))
    for cols in FETCH:
        frames = (text(glyphs, cells, truecolor) for cells in loops[cols])
        (args.out / f"fetch/{cols}.txt").write_text("\f".join(frames))
    still = text(glyphs.translate(RELIEF), loops[44][0], lambda color, _: f"\x1b[{ANSI[color]}m")
    (args.out / "fetch/logo.txt").write_text(still)


if __name__ == "__main__":
    main()

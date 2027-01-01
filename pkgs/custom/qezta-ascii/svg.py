"""Draw the logo's ASCII loop as the README's pictures: OUT/qezta-ascii-{dark,light}.svg

Run by hand when cells.npz changes:

  svg.py cells.npz ../../../assets --font CascadiaCode-SemiBold.ttf

README text can't carry colour, so the characters go in an SVG with no background. Every character
has its own x, and the few glyphs it needs come along as a font, so the grid is the same everywhere.
Needs numpy, pillow and fonttools with brotli.
"""

import argparse
from base64 import b64encode
from collections import defaultdict
from io import BytesIO
from pathlib import Path

import numpy as np
from expand import COLORS, FPS
from fontTools import subset
from fontTools.ttLib import TTFont

COLS, CELL = 40, 10  # characters across, and the width of one; twice as tall
# expand.py's colours are for dark terminals. On white the same steps start from a deeper ice and red.
LIGHT = ("3aa9cd", "3aa9cd", "1787ad", "0f6687", "0a4760", "0a4760", "ff3d74", "ff1f63", "ff0052", "b80039", "84002c")


def embed(font_path, chars):
    """The glyphs of chars as a data URI, and the size at which one is CELL wide."""
    font = TTFont(font_path, recalcTimestamp=False)
    size = CELL * font["head"].unitsPerEm / font["hmtx"][font.getBestCmap()[ord("M")]][0]
    options = subset.Options(layout_features=[], hinting=False, name_IDs=[], notdef_outline=False)
    tool = subset.Subsetter(options)
    tool.populate(text=chars)
    tool.subset(font)
    font.flavor = "woff2"
    out = BytesIO()
    font.save(out)
    return "data:font/woff2;base64," + b64encode(out.getvalue()).decode(), size


def draw(cells, glyphs):
    """Text elements for (row, column, code) cells, one per row and colour."""
    runs = defaultdict(list)
    for row, col, code in sorted(cells):
        runs[code & 15, row].append((col, glyphs[code >> 4]))
    return "".join(
        f'<text class="c{color}" y="{row * 2 * CELL + 15}" x="{" ".join(str(col * CELL) for col, _ in run)}">{"".join(c for _, c in run)}</text>\n'
        for (color, row), run in sorted(runs.items())
    )


def animate(loop, glyphs):
    """Styles and text for the whole loop. Cells that show their character at the same times share
    one animation; with Reduce Motion the first frame stays."""
    count, groups = loop.shape[2], defaultdict(list)
    for row, col in np.argwhere(loop.any(2)):
        for code in np.unique(loop[row, col]):
            if code:
                groups[(loop[row, col] == code).tobytes()].append((int(row), int(col), int(code)))
    css, body = "", ""
    for shown, cells in groups.items():
        on = np.frombuffer(shown, bool)
        if on.all():
            body += draw(cells, glyphs)
            continue
        name = f"m{css.count('@keyframes')}"
        edges = [0, *(np.flatnonzero(on[1:] != on[:-1]) + 1)]
        steps = "".join(f"{100 * t / count:.4g}%{{opacity:{int(on[t])}}}" for t in edges)
        css += f"@keyframes {name}{{{steps}}}.{name}{{animation-name:{name}{'' if on[0] else ';opacity:0'}}}\n"
        body += f'<g class="{name}">{draw(cells, glyphs).rstrip()}</g>\n'
    css = f"g{{animation:{count / FPS:g}s step-end infinite}}\n" + css
    return css + "@media(prefers-reduced-motion:reduce){g{animation:none!important}}\n", body


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("cells")
    parser.add_argument("out", type=Path)
    parser.add_argument("--font", required=True)
    args = parser.parse_args()

    data = np.load(args.cells)
    glyphs, loop = data["glyphs"].tobytes().decode(), data[f"c{COLS}"]
    motion, body = animate(loop, glyphs)
    font, size = embed(args.font, glyphs.strip() + "™")
    width, height = COLS * CELL, len(loop) * 2 * CELL
    for theme, colors, ink in ("dark", COLORS, "f0f6fc"), ("light", LIGHT, "1f2328"):
        fills = "".join(f".c{i}{{fill:#{color}}}" for i, color in enumerate(colors))
        (args.out / f"qezta-ascii-{theme}.svg").write_text(
            f'<svg xmlns="http://www.w3.org/2000/svg" width="{width}" height="{height}" viewBox="0 0 {width} {height}" role="img">\n<title>Qezta</title>\n'
            f'<style>\n@font-face{{font-family:q;src:url({font})}}\n'
            f"text{{font:{size:.2f}px q,ui-monospace,Menlo,Consolas,monospace;white-space:pre}}\n{fills}\n{motion}</style>\n{body}"
            f'<text x="{width - CELL}" y="{height - 5}" fill="#{ink}">™</text>\n</svg>\n'
        )


if __name__ == "__main__":
    main()

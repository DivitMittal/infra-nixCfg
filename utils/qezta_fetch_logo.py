#!/usr/bin/env python3
"""Generate assets/qezta-fetch-logo.txt from assets/qezta.png.

16-colour SGR, plain ASCII glyphs, read by the Windows fastfetch/winfetch
configs (common/hosts/win/_qezta-logo.nix) and the spinning loop in
pkgs/custom/qezta-spin. areofyl/fetch has its own, from pkgs/custom/qezta-ascii.

Why not chafa: areofyl/fetch turns each glyph into a height for its spinning
3D relief (char_weight_utf8 in fetch.c).  chafa's '@' and '$' are not in that
table and fall back to 0.15, so a chafa rendering spins almost flat; chafa's
cursor hide/show codes also turn into stray "25l"/"25h" glyphs, since fetch's
escape parser stops at '?'.  Here the glyph comes from fetch's own weight
table by the torus's real height (a round tube), fins are drawn as thin
- / | \\ strokes, and colour is set per cell from the logo, written only when it
changes, which keeps lines well under fetch's 512-byte line buffer.

Usage (from the repo root):
  nix shell nixpkgs#python3Packages.pillow -c \
    python3 utils/qezta_fetch_logo.py assets/qezta.png > assets/qezta-fetch-logo.txt
"""
import colorsys, math, sys
from PIL import Image

W, H = 46, 23                    # cells; terminal cells are ~1:2, so this is square
ESC = "\x1b"

# fetch.c char_weight_utf8, ascending; the relief ramp for the tube's height
RAMP = [(" ", 0.0), ("`", 0.08), (".", 0.10), (":", 0.18), ("+", 0.22),
        ("s", 0.30), ("o", 0.38), ("y", 0.46), ("h", 0.56), ("d", 0.66),
        ("m", 0.76), ("N", 0.88), ("M", 1.00)]


def glyph(height):
    """Glyph whose fetch weight is nearest to height (0..1)."""
    return min(RAMP[1:], key=lambda g: abs(g[1] - height))[0]


def fin_glyph(deg):
    """A stroke along a radial fin at polar angle deg (logo space; cells are
    1:2, so 22-68 deg on screen is a '/').  These weigh 0.12-0.15 in fetch,
    so fins spin as thin blades rather than as part of the tube."""
    a = deg % 180
    if a < 22 or a >= 158:
        return "-"
    if a < 68:
        return "/"
    if a < 112:
        return "|"
    return "\\"


def ansi_from_rgb(r, g, b):
    """Map a logo colour to the 16-colour SGR code by hue family, so it reads
    right in any terminal theme, not only xterm's default palette."""
    h, s, v = colorsys.rgb_to_hsv(r / 255, g / 255, b / 255)
    deg = h * 360
    if s < 0.22:
        return 97 if v > 0.75 else 37 if v > 0.45 else 90
    bright = v > 0.62
    if deg < 15 or deg >= 335:
        return 91 if bright else 31          # coral / red
    if deg < 185:
        return 96 if bright else 36          # cyan
    if deg < 250:
        return 94 if bright else 34          # blue / indigo
    return 95 if bright else 35              # violet / magenta


def encode(rows):
    """rows: list of lists of (char, sgr or None).  SGR only on change."""
    out = []
    for row in rows:
        while row and row[-1][0] == " ":
            row = row[:-1]
        line, cur = [], None
        for ch, code in row:
            if ch != " " and code != cur:
                line.append(f"{ESC}[{code}m")
                cur = code
            line.append(ch)
        if cur is not None:
            line.append(f"{ESC}[0m")
        out.append("".join(line))
    while out and not out[-1].strip():
        out.pop()
    while out and not out[0].strip():
        out.pop(0)
    return "\n".join(out) + "\n"


def main_logo(png):
    """The main logo: silhouette and colour from qezta.png, relief from the
    torus geometry measured for the 2D drafts (ring centre and radii)."""
    im = Image.open(png).convert("RGBA")
    S = im.size[0]
    px = im.load()
    cx, cy, R, hole = 444.4 / 800 * S, 385.8 / 800 * S, 354.1 / 800 * S, 0.465
    rc, rt = (1 + hole) / 2, (1 - hole) / 2
    cw, chh = S / W, S / H
    rows = []
    for r in range(H):
        row = []
        for c in range(W):
            x0, y0 = c * cw, r * chh
            acc = [0.0] * 4
            n = 0
            for j in range(6):
                for i in range(3):
                    p = px[int(x0 + (i + 0.5) * cw / 3), int(y0 + (j + 0.5) * chh / 6)]
                    a = p[3] / 255
                    acc[0] += p[0] * a; acc[1] += p[1] * a; acc[2] += p[2] * a; acc[3] += a
                    n += 1
            cov = acc[3] / n
            xx, yy = (x0 + cw / 2 - cx) / R, (y0 + chh / 2 - cy) / R
            s = (math.hypot(xx, yy) - rc) / rt
            fin = abs(s) > 1.0
            if cov < (0.2 if fin else 0.3):
                row.append((" ", None))
                continue
            rgb = [v / acc[3] for v in acc[:3]]
            if fin:
                deg = math.degrees(math.atan2(-yy, xx))
                row.append((fin_glyph(deg), ansi_from_rgb(*rgb)))
                continue
            tube = math.sqrt(max(0.0, 1 - s * s))
            # fins poke past the tube: give them a mid height so they stand
            # out from the tube's edge in the spin
            hgt = max(tube, 0.42) if abs(s) <= 1.15 else 0.42
            hgt = 0.12 + 0.88 * hgt * min(1.0, (cov - 0.3) / 0.45)
            row.append((glyph(hgt), ansi_from_rgb(*rgb)))
        rows.append(row)
    return encode(rows)


if __name__ == "__main__":
    sys.stdout.write(main_logo(sys.argv[1]))

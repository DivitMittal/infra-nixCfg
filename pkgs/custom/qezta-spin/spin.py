"""Render the spinning ASCII Qezta logo as a seamless wallpaper loop.

Same point cloud, projection, lighting and glyph ramp as areofyl/fetch, with the
settings of home/tty/ascii/fetch.nix (spin xy, depth 2.0, light top-left), so the
wallpaper matches the logo fetch spins in the terminal.

  spin.py LOGO OUT.qwl --font FONT     qezta-wall (macOS, Sway)
  spin.py LOGO OUT.mp4 --font FONT     H.264 (Windows, Android)
"""

import argparse
import math
import re
import struct
import subprocess
from pathlib import Path

import numpy as np

RAMP = ".,-~:;=!*#$@"
# Glyph heights from fetch's char_weight_utf8().
WEIGHT = {
    "`": 0.08, ".": 0.10, "/": 0.12, "-": 0.14, ":": 0.18, "+": 0.22, "s": 0.30, "o": 0.38,
    "y": 0.46, "h": 0.56, "d": 0.66, "m": 0.76, "N": 0.88, "M": 1.0,
}  # fmt: skip
PALETTE = {
    31: (205, 49, 49), 34: (36, 114, 200), 35: (188, 63, 188), 36: (17, 168, 205), 37: (204, 204, 204),
    90: (102, 102, 102), 91: (241, 76, 76), 94: (59, 142, 234), 95: (214, 112, 214), 96: (41, 184, 219),
    97: (255, 255, 255),
}  # fmt: skip
DEPTH = 2.0
LIGHT = np.array([-0.41, 0.82, -0.41])
CAMERA = 5.5
SUBDIV = 3
LAYERS = 12
SX, SY = 0.07, 0.14


def load(path):
    rows = []
    for line in Path(path).read_text(encoding="utf-8").split("\n")[:-1]:
        row, color = [], 37
        for code, char in re.findall(r"\x1b\[(\d*)m|([^\x1b\n])", line):
            if char:
                row.append((char, color))
            else:
                color = int(code or 0)
        rows.append(row)
    heights = np.zeros((len(rows), max(map(len, rows))))
    colors = np.zeros(heights.shape, int)
    for y, row in enumerate(rows):
        for x, (char, color) in enumerate(row):
            if char != " ":
                heights[y, x] = WEIGHT.get(char, 0.15)
                colors[y, x] = color
    return heights, colors


def point_cloud(heights, colors):
    rows, cols = heights.shape
    pad = np.pad(heights, 1)
    slope_x = (pad[1:-1, 2:] - pad[1:-1, :-2]) / 2 / SX
    slope_y = (pad[2:, 1:-1] - pad[:-2, 1:-1]) / 2 / SY
    points, normals, shades = [], [], []
    for y, x in zip(*np.nonzero(heights)):
        around = pad[y : y + 3, x : x + 3]
        lower = around < heights[y, x]
        out = np.array([(lower * [-1, 0, 1]).sum(), (lower * [[1], [0], [-1]]).sum()], float)
        out /= max(np.hypot(*out), 1e-6)
        face = np.array([-slope_x[y, x], slope_y[y, x], 1.0])
        face /= np.linalg.norm(face)
        below, right = min(y + 1, rows - 1), min(x + 1, cols - 1)
        for sub in range(SUBDIV * SUBDIV):
            fy, fx = sub // SUBDIV / SUBDIV, sub % SUBDIV / SUBDIV
            height = (heights[y, x] * (1 - fx) + heights[y, right] * fx) * (1 - fy) + (
                heights[below, x] * (1 - fx) + heights[below, right] * fx
            ) * fy
            # Edge cells get a front and a back only; side layers leave tails.
            layers = 2 if (around <= 0).any() or height < 0.15 else LAYERS
            for layer in range(layers):
                t = 2 * layer / (layers - 1) - 1
                points.append(((x + fx - (cols - 1) / 2) * SX, ((rows - 1) / 2 - y - fy) * SY, t * height * 0.18 * DEPTH))
                if layer in (0, layers - 1):
                    normals.append((face[0], face[1], face[2] * t))
                else:
                    side = math.sqrt(1 - t * t)
                    normals.append((out[0] * side, out[1] * side, t))
                shades.append(colors[y, x])
    return np.array(points), np.array(normals), np.array(shades)


def render(cloud, cols, rows, count, turns, scale):
    points, normals, shades = cloud
    half = LIGHT + [0, 0, -1]
    half /= np.linalg.norm(half)
    for frame in range(count):
        a, b = (2 * math.pi * turn * frame / count for turn in turns)
        ca, sa, cb, sb = math.cos(a), math.sin(a), math.cos(b), math.sin(b)
        spin = np.array([[cb, sa * sb, ca * sb], [0, ca, -sa], [-sb, sa * cb, ca * cb]])
        p, n = points @ spin.T, normals @ spin.T
        near = 1 / (p[:, 2] + CAMERA)
        x = (cols / 2 + 2 * scale * p[:, 0] * near).astype(int)
        y = (rows / 2 - scale * p[:, 1] * near).astype(int)
        light = np.minimum(1, 0.08 + 0.62 * np.maximum(0, n @ LIGHT) + 0.30 * np.maximum(0, n @ half) ** 8)
        order = np.argsort(near, kind="stable")
        order = order[((x >= 0) & (x < cols) & (y >= 0) & (y < rows))[order]]
        cell = y[order] * cols + x[order]
        glyphs, colors = np.zeros(cols * rows, np.uint8), np.zeros(cols * rows, int)
        glyphs[cell] = 1 + (light[order] * (len(RAMP) - 1) + 0.5).astype(np.uint8)
        colors[cell] = shades[order]
        yield glyphs.reshape(rows, cols), colors.reshape(rows, cols)


def glyph_atlas(font_path, width, height):
    from PIL import Image, ImageDraw, ImageFont

    font = ImageFont.truetype(font_path, int(height * 0.8))
    atlas = np.zeros((len(RAMP) + 1, height, width), np.uint8)
    for index, char in enumerate(RAMP, 1):
        tile = Image.new("L", (width, height))
        ImageDraw.Draw(tile).text((width / 2, height * 0.76), char, 255, font, anchor="ms")
        atlas[index] = np.asarray(tile)
    return atlas


def write_qwl(path, frames, rows, fps, rgb, font_path, cell):
    """qezta-wall's format (loop.h): the logo's box only, one byte per cell and frame."""
    glyphs, colors = map(np.array, zip(*frames))
    # Trim to the cells the loop uses, evenly, so the logo keeps its centre.
    used = (glyphs > 0).any(0)
    top, left = (min(np.argmax(line), np.argmax(line[::-1])) for line in (used.any(1), used.any(0)))
    box = np.s_[:, top : used.shape[0] - top, left : used.shape[1] - left]
    glyphs, colors = glyphs[box], colors[box]
    codes, index = np.unique(colors, return_inverse=True)
    if len(codes) > 16:
        raise SystemExit("more than 16 colours")
    cells = np.where(glyphs, glyphs << 4 | index.reshape(glyphs.shape), 0).astype(np.uint8)
    count, height, width = cells.shape
    head = struct.pack("<4s10H", b"QWL1", width, height, cell, cell * 2, rows, count, fps, len(RAMP) + 1, len(codes), 0)
    palette = b"".join(struct.pack("<I", r << 16 | g << 8 | b) for r, g, b in rgb[codes].tolist())
    Path(path).write_bytes(head + palette + glyph_atlas(font_path, cell, cell * 2).tobytes() + cells.tobytes())


def write_mp4(path, frames, cols, rows, fps, rgb, font_path, cell):
    width, height = cell, cell * 2
    atlas = glyph_atlas(font_path, width, height).astype(np.float32) / 255
    ffmpeg = ["ffmpeg", "-v", "error", "-y", "-f", "rawvideo", "-pix_fmt", "rgb24"]
    ffmpeg += ["-s", f"{cols * width}x{rows * height}", "-r", str(fps), "-i", "-"]
    ffmpeg += ["-c:v", "libx264", "-preset", "slower", "-tune", "animation", "-crf", "25", "-pix_fmt", "yuv420p"]
    ffmpeg += ["-vf", "scale=out_color_matrix=bt709", "-colorspace", "bt709"]
    ffmpeg += ["-color_primaries", "bt709", "-color_trc", "bt709", "-movflags", "+faststart", path]
    with subprocess.Popen(ffmpeg, stdin=subprocess.PIPE) as encoder:
        for glyphs, colors in frames:
            ink = atlas[glyphs].transpose(0, 2, 1, 3).reshape(rows * height, cols * width, 1)
            paint = rgb[colors].repeat(height, 0).repeat(width, 1)
            encoder.stdin.write((ink * paint).astype(np.uint8).tobytes())
    if encoder.returncode:
        raise SystemExit(encoder.returncode)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("logo")
    parser.add_argument("out")
    parser.add_argument("--grid", default="160x45", help="columns x rows; cells are 1:2")
    parser.add_argument("--fill", type=float, default=0.5, help="logo size as a fraction of the screen")
    parser.add_argument("--fps", type=int, default=10)
    parser.add_argument("--frames", type=int, default=320)
    parser.add_argument("--turns", default="2,3", help="whole x,y turns per loop, so it closes")
    parser.add_argument("--cell", type=int, default=16, help="cell width in pixels")
    parser.add_argument("--font", required=True)
    args = parser.parse_args()

    cols, rows = map(int, args.grid.split("x"))
    heights, colors = load(args.logo)
    fit = min(rows / (heights.shape[0] * SY), cols / (heights.shape[1] * SX * 2))
    turns = tuple(map(int, args.turns.split(",")))
    frames = render(point_cloud(heights, colors), cols, rows, args.frames, turns, fit * args.fill * CAMERA)
    rgb = np.zeros((128, 3), np.uint8)
    for code, value in PALETTE.items():
        rgb[code] = value
    if args.out.endswith(".qwl"):
        write_qwl(args.out, frames, rows, args.fps, rgb, args.font, args.cell)
    else:
        write_mp4(args.out, frames, cols, rows, args.fps, rgb, args.font, args.cell)


if __name__ == "__main__":
    main()

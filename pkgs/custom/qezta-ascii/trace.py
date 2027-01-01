"""Trace the rendered Qezta loop into ASCII cells: writes cells.npz, which package.nix turns into loops.

Run by hand when the logo changes; the build only needs cells.npz.

  trace.py FRAMES FACETS --font CascadiaCode-Regular.ttf

FRAMES and FACETS are two renders of the same 127 frames (f000.png ...), 540 px square, kept with
the private brand files: the logo itself, and a pass that stores how the spikes are built (red: how much
the spot belongs to the spikes, green: 1 on a spike's ridge and 0 in the fold beside it, blue: which
of its two sides). The chrome's own reflections turn to noise at this size, so the spikes are lit from
that pass. The loop plays the frames forwards and back again, 15.8 s like the original GIF.
"""

import argparse
import math
from multiprocessing import Pool
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont

RAMP = ".:-=+*#%@"  # inside the shape, by brightness
EDGE = " .:-_'`/\\|"  # on its outline, by shape
GLYPHS = " " + "".join(sorted(set(RAMP + EDGE) - {" "}))
SIZES = (24, 34, 44, 58, 96)  # columns
LAST = 126  # last frame of the forward pass
STEPS = 158  # 10 fps
SX, SY = 10, 20  # samples per cell
BOX = (20, 22, 537, 534)  # the part of a frame that the logo ever covers
SOLID = 0.72  # cells covered more than this are inside the shape
FLOOR = 0.12  # even the darkest metal leaves some ink


def blur(a, sigma):
    """Gaussian over the last two axes."""
    reach = int(3 * sigma + 0.5)
    kernel = np.exp(-0.5 * (np.arange(-reach, reach + 1) / sigma) ** 2)
    kernel /= kernel.sum()
    for axis in (-1, -2):
        pad = [(0, 0)] * a.ndim
        pad[axis] = (reach, reach)
        wide, size = np.pad(a, pad), a.shape[axis]
        a = sum(w * np.take(wide, range(i, i + size), axis=axis) for i, w in enumerate(kernel))
    return a


def per_cell(a):
    rows, cols = a.shape[0] // SY, a.shape[1] // SX
    return a.reshape(rows, SY, cols, SX).mean((1, 3))


def read(folder, frame):
    return np.asarray(Image.open(Path(folder) / f"f{frame:03d}.png").convert("RGBA"), float) / 255


def resample(image, cols):
    """The logo's box, cols wide, as premultiplied RGBA samples."""
    x0, y0, x1, y1 = BOX
    rows, scale = math.ceil(cols * (y1 - y0) / (x1 - x0) / 2), (x1 - x0) / (cols * SX)
    flat = np.dstack([image[..., :3] * image[..., 3:], image[..., 3]]).astype(np.float32)
    move = (scale, 0, x0, 0, scale, y0)
    layers = [Image.fromarray(flat[..., i], "F").transform((cols * SX, rows * SY), Image.AFFINE, move, Image.BICUBIC) for i in range(4)]
    return np.clip(np.stack([np.asarray(layer) for layer in layers], -1), 0, 1)


def relight(image, facets, cols):
    """Light one side of every spike and shade the other, darkest in the fold between two."""
    mask, ridge, side = np.moveaxis(facets[..., :3], -1, 0)
    large = np.clip((cols - 50) / 40, 0, 1)  # with room for detail, the folds needn't be as dark
    lit = 0.40 + 0.20 * large + (0.62 - 0.16 * large) * ridge**1.2
    shade = 0.06 + 0.18 * large + (0.44 - 0.06 * large) * ridge**1.2
    on = (side > 0.5)[..., None]
    color = np.where(on, (1, 0, 0x52 / 255), (0xE0 / 255, 0, 0x3F / 255)) * np.where(on, lit[..., None], shade[..., None]) / 0.9
    color += (1 - color) * 0.55 * np.clip((ridge - 0.86) / 0.14, 0, 1)[..., None]
    share = 0.8 * np.clip(1.6 * mask, 0, 1)[..., None]
    out = image.copy()
    out[..., :3] = image[..., :3] * (1 - share) + np.clip(color, 0, 1) * share
    return out


def brightness(samples):
    alpha = samples[..., 3]
    color = samples[..., :3] / np.maximum(alpha, 1e-3)[..., None]
    r, g, b = np.moveaxis(color, -1, 0)
    value = np.where(r - np.maximum(g, b) > 0.1, 0.82 * r + 0.35 * g + 0.05 * b, 0.25 * r + 0.45 * g + 0.35 * b).clip(0, 1)
    around = blur(value * alpha, 5) / (blur(alpha, 5) + 1e-3)
    return color, np.clip(value + 1.3 * (value - around), 0, 1)  # local contrast, so highlights survive


def paint(samples, value, color):
    """Index into package.nix's palettes: 0-5 ice from white to dark, 6-10 red from pink to dark."""
    weight = samples[..., 3] * (0.15 + value)
    total = per_cell(weight) + 1e-9
    r, g, b = (per_cell(color[..., i] * weight) / total for i in range(3))
    light, heat, pale = 0.25 * r + 0.45 * g + 0.35 * b, 0.7 * r + 0.5 * np.minimum(g, b), np.minimum(g, b)
    ice, red = np.full(r.shape, 5), np.full(r.shape, 10)
    for index, level in ((4, 0.25), (3, 0.40), (2, 0.58), (1, 0.72), (0, 0.90)):
        ice[light > level] = index
    for index, level in ((9, 0.38), (8, 0.55), (7, 0.86), (6, 0.98)):
        red[heat > level] = index
    red[pale > 0.72] = 0
    return np.where(r > 1.08 * b, red, ice)


def edge_tiles(font_path):
    zoom = 4
    font = ImageFont.truetype(font_path, round(SY * zoom * 0.833))
    ascent, descent = font.getmetrics()
    at = ((SX * zoom - font.getlength("M")) / 2, (SY * zoom - ascent - descent) / 2)
    tiles = []
    for char in EDGE:
        tile = Image.new("L", (SX * zoom, SY * zoom))
        ImageDraw.Draw(tile).text(at, char, 255, font)
        tiles.append(np.asarray(tile.resize((SX, SY), Image.BOX), float) / 255)
    return blur(np.pad(np.array(tiles), ((0, 0), (4, 4), (4, 4))), 1.8)[:, 4:-4, 4:-4].reshape(len(EDGE), -1)


def measure(job):
    """What one frame asks of every cell."""
    frames, facets, font, cols, frame = job
    image, build = read(frames, frame), read(facets, frame)
    samples = resample(relight(image, build, cols), cols)
    color, value = brightness(samples)
    ink = samples[..., 3] * (FLOOR + (1 - FLOOR) * value**1.25)
    cover = per_cell(samples[..., 3])
    level = np.clip((per_cell(ink) / np.maximum(cover, 1e-6) - FLOOR) / 0.80, 0, 1) * (len(RAMP) - 1)
    # Spike tips are thinner than a character: give them more ink to be seen.
    spikes = per_cell(resample(build, cols)[..., 0]) / np.maximum(cover, 1e-6)
    boost = np.where((spikes > 0.35) & (cover < SOLID), 1.5, 1.0).repeat(SY, 0).repeat(SX, 1)
    rows = cover.shape[0]
    wanted = blur(np.clip(ink * boost, 0, 1.4) * 0.6, 1.8).reshape(rows, SY, cols, SX).swapaxes(1, 2).reshape(rows * cols, -1)
    tiles = edge_tiles(font)
    misfit = (tiles**2).sum(1) - 2 * wanted @ tiles.T + (wanted**2).sum(1)[:, None]
    colors = [paint(samples, np.clip(value + d, 0, 1), np.clip(color * (1 + d), 0, 1)) for d in (0, 0.05, -0.05)]
    return cover, misfit.reshape(rows, cols, -1), level, colors


def animate(frames, facets, font, cols):
    """Cells over the loop, glyph << 4 | colour. A cell only changes when the picture
    under it has clearly changed, so nothing flickers between two characters."""
    order = np.round(LAST - np.abs(np.arange(STEPS) * 2 / STEPS - 1) * LAST).astype(int)
    wanted = sorted(set(order))
    with Pool() as pool:
        shots = dict(zip(wanted, pool.map(measure, [(frames, facets, font, cols, int(f)) for f in wanted], chunksize=4)))
    ramp, edge = (np.array([GLYPHS.index(c) for c in chars]) for chars in (RAMP, EDGE))
    cover, misfit, level, colors = shots[order[0]]
    solid, step, stroke, tint = cover > SOLID, np.round(level), misfit.argmin(-1), colors[0]
    out = []
    for at in np.tile(order, 2):  # the first lap only settles the memory, so the loop closes
        cover, misfit, level, colors = shots[at]
        solid = np.where(np.abs(cover - SOLID) < 0.06, solid, cover > SOLID)
        step = np.where(np.abs(level - step) > 0.75, np.round(level), step)
        kept = np.take_along_axis(misfit, stroke[..., None], -1)[..., 0]
        stroke = np.where(misfit.min(-1) < 0.84 * kept, misfit.argmin(-1), stroke)
        tint = np.where(np.any([tint == c for c in colors], axis=0), tint, colors[0])
        glyph = np.where(solid, ramp[step.astype(int)], edge[stroke])
        out.append(np.where(glyph == 0, 0, glyph << 4 | tint))
    return np.array(out[STEPS:], np.uint8)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("frames")
    parser.add_argument("facets")
    parser.add_argument("--font", required=True)
    parser.add_argument("--out", default=Path(__file__).with_name("cells.npz"))
    args = parser.parse_args()
    # Time last: most cells never change, so the file packs to a few bytes per cell.
    loops = {f"c{cols}": np.moveaxis(animate(args.frames, args.facets, args.font, cols), 0, -1) for cols in SIZES}
    np.savez_compressed(args.out, glyphs=np.frombuffer(GLYPHS.encode(), np.uint8), **loops)


if __name__ == "__main__":
    main()

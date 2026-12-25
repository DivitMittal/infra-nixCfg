// A pre-rendered character loop (spin.py's .qwl): header, palette, glyph
// atlas, then one byte per cell and frame, glyph << 4 | colour. The file is
// mapped, so only the frame on screen is resident.
#include <fcntl.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <sys/stat.h>
#include <unistd.h>

struct loop {
  char magic[4];
  uint16_t cols, rows, cell_w, cell_h, grid_rows, frames, fps, glyphs, colors, pad;
  uint32_t palette[];
};

// Pixels plus the cells they show, so a repaint touches changed cells only.
struct canvas {
  uint32_t *pixels;
  size_t stride; // in pixels
  uint8_t *cells;
};

static const struct loop *loop_open(const char *path) {
  struct stat st;
  int fd = open(path, O_RDONLY | O_CLOEXEC);
  if (fd < 0 || fstat(fd, &st)) {
    perror(path);
    exit(1);
  }
  const struct loop *l = NULL;
  if ((size_t)st.st_size > sizeof *l) l = mmap(NULL, st.st_size, PROT_READ, MAP_PRIVATE, fd, 0);
  close(fd);
  if (!l || l == MAP_FAILED || memcmp(l->magic, "QWL1", 4) || !l->fps || !l->frames ||
      (size_t)st.st_size != sizeof *l + l->colors * 4u + (size_t)l->glyphs * l->cell_w * l->cell_h +
                                (size_t)l->frames * l->cols * l->rows) {
    fprintf(stderr, "%s: not a .qwl loop\n", path);
    exit(1);
  }
  return l;
}

static inline int loop_width(const struct loop *l) { return l->cols * l->cell_w; }
static inline int loop_height(const struct loop *l) { return l->rows * l->cell_h; }

static void canvas_init(struct canvas *c, const struct loop *l, uint32_t *pixels, size_t stride) {
  size_t count = (size_t)l->cols * l->rows;
  *c = (struct canvas){pixels, stride, malloc(count)};
  if (!c->cells) abort();
  memset(c->cells, 0xff, count); // matches no cell, so the first paint is full
}

static inline const uint8_t *loop_atlas(const struct loop *l) { return (const uint8_t *)(l->palette + l->colors); }
static inline const uint8_t *loop_cells(const struct loop *l, unsigned frame) {
  return loop_atlas(l) + (size_t)l->glyphs * l->cell_w * l->cell_h + (size_t)frame * l->cols * l->rows;
}

static void canvas_paint(struct canvas *c, const struct loop *l, unsigned frame) {
  size_t cell_size = (size_t)l->cell_w * l->cell_h;
  const uint8_t *atlas = loop_atlas(l), *next = loop_cells(l, frame);
  uint8_t *shown = c->cells;
  for (int row = 0; row < l->rows; row++, next += l->cols, shown += l->cols)
    for (int col = 0; col < l->cols; col++) {
      if (next[col] == shown[col]) continue;
      shown[col] = next[col];
      const uint8_t *ink = atlas + (next[col] >> 4) * cell_size;
      uint32_t color = l->palette[next[col] & 15], rb = color & 0xff00ff, g = color & 0x00ff00;
      uint32_t *out = c->pixels + (size_t)row * l->cell_h * c->stride + (size_t)col * l->cell_w;
      for (int y = 0; y < l->cell_h; y++, out += c->stride, ink += l->cell_w)
        for (int x = 0; x < l->cell_w; x++) {
          uint32_t a = ink[x] + (ink[x] >> 7); // 0..256
          out[x] = 0xff000000 | (rb * a >> 8 & 0xff00ff) | (g * a >> 8 & 0x00ff00);
        }
    }
}

// Plays a .qwl loop on the background layer of every output (wlr-layer-shell).
// The surface is only as big as the logo; the compositor centres it on black.
// Stops drawing while no output shows it, and on battery.
#define _GNU_SOURCE
#include "loop.h"
#include "viewporter.h"
#include "wlr-layer-shell-unstable-v1.h"
#include <glob.h>
#include <poll.h>
#include <sys/timerfd.h>
#include <time.h>
#include <wayland-client.h>

enum { BATTERY_CHECK = 30 }; // seconds

struct output {
  struct output *next;
  uint32_t name;
  struct wl_output *output;
  struct wl_surface *surface;
  struct zwlr_layer_surface_v1 *layer;
  struct wp_viewport *viewport;
  struct wl_callback *frame;
  bool sized, ready;
};

static const struct loop *loop;
static struct wl_compositor *compositor;
static struct wl_shm *shm;
static struct zwlr_layer_shell_v1 *shell;
static struct wp_viewporter *viewporter;
static struct output *outputs;
static bool unseen; // no output has shown the last frame yet

// GPU compositors copy a buffer and hand it straight back, so one is enough.
// Software ones keep it until the next, which is when the second gets made.
static struct buffer {
  struct canvas canvas;
  struct wl_buffer *wl;
  bool busy;
} buffers[2], *front;

static void released(void *data, struct wl_buffer *wl) { ((struct buffer *)data)->busy = false; }
static const struct wl_buffer_listener buffer_listener = {released};

static void buffer_init(struct buffer *b) {
  int width = loop_width(loop), height = loop_height(loop);
  size_t size = (size_t)width * height * 4;
  int fd = memfd_create("qezta-wall", MFD_CLOEXEC);
  uint32_t *pixels = MAP_FAILED;
  if (fd >= 0 && !ftruncate(fd, size)) pixels = mmap(NULL, size, PROT_READ | PROT_WRITE, MAP_SHARED, fd, 0);
  if (pixels == MAP_FAILED) {
    perror("memfd");
    exit(1);
  }
  struct wl_shm_pool *pool = wl_shm_create_pool(shm, fd, size);
  b->wl = wl_shm_pool_create_buffer(pool, 0, width, height, width * 4, WL_SHM_FORMAT_XRGB8888);
  wl_buffer_add_listener(b->wl, &buffer_listener, b);
  wl_shm_pool_destroy(pool);
  close(fd);
  canvas_init(&b->canvas, loop, pixels, width);
}

static void frame_done(void *data, struct wl_callback *cb, uint32_t time) {
  wl_callback_destroy(cb);
  ((struct output *)data)->frame = NULL;
  unseen = false;
}
static const struct wl_callback_listener frame_listener = {frame_done};

// Damage is what differs from the frame on screen, whichever buffer held it.
static void damage(struct output *o, unsigned from, unsigned to) {
  const uint8_t *old = loop_cells(loop, from), *new = loop_cells(loop, to);
  for (int row = 0; row < loop->rows; row++, old += loop->cols, new += loop->cols) {
    int first = 0, last = loop->cols;
    while (first < last && old[first] == new[first]) first++;
    while (last > first && old[last - 1] == new[last - 1]) last--;
    if (first < last)
      wl_surface_damage_buffer(o->surface, first * loop->cell_w, row * loop->cell_h, (last - first) * loop->cell_w,
                               loop->cell_h);
  }
}

static void show(struct output *o) {
  if (!o->frame) {
    o->frame = wl_surface_frame(o->surface);
    wl_callback_add_listener(o->frame, &frame_listener, o);
  }
  wl_surface_attach(o->surface, front->wl, 0, 0);
  wl_surface_commit(o->surface);
  front->busy = unseen = true;
}

static void configure(void *data, struct zwlr_layer_surface_v1 *layer, uint32_t serial, uint32_t w, uint32_t h) {
  struct output *o = data;
  zwlr_layer_surface_v1_ack_configure(layer, serial);
  if (!o->sized) {
    // Anchored to all edges, the first configure is the output's size.
    double scale = (double)h / (loop->grid_rows * loop->cell_h);
    int width = loop_width(loop) * scale, height = loop_height(loop) * scale;
    zwlr_layer_surface_v1_set_anchor(layer, 0);
    zwlr_layer_surface_v1_set_size(layer, width, height);
    wp_viewport_set_destination(o->viewport, width, height);
    wl_surface_commit(o->surface);
    o->sized = true;
  } else if (!o->ready) {
    o->ready = true;
    wl_surface_damage_buffer(o->surface, 0, 0, INT32_MAX, INT32_MAX);
    show(o);
  }
}

static void output_stop(struct output *o) {
  if (o->frame) wl_callback_destroy(o->frame);
  if (o->layer) zwlr_layer_surface_v1_destroy(o->layer);
  if (o->viewport) wp_viewport_destroy(o->viewport);
  if (o->surface) wl_surface_destroy(o->surface);
  o->frame = NULL, o->layer = NULL, o->viewport = NULL, o->surface = NULL, o->ready = false;
  unseen = false; // its callback may have been the only one due
}

static void closed(void *data, struct zwlr_layer_surface_v1 *layer) { output_stop(data); }
static const struct zwlr_layer_surface_v1_listener layer_listener = {configure, closed};

static void output_start(struct output *o) {
  o->surface = wl_compositor_create_surface(compositor);
  struct wl_region *none = wl_compositor_create_region(compositor);
  wl_surface_set_input_region(o->surface, none);
  wl_region_destroy(none);
  o->viewport = wp_viewporter_get_viewport(viewporter, o->surface);
  o->layer = zwlr_layer_shell_v1_get_layer_surface(shell, o->surface, o->output, ZWLR_LAYER_SHELL_V1_LAYER_BACKGROUND,
                                                   "wallpaper");
  zwlr_layer_surface_v1_set_anchor(o->layer, 15);
  zwlr_layer_surface_v1_set_exclusive_zone(o->layer, -1);
  zwlr_layer_surface_v1_add_listener(o->layer, &layer_listener, o);
  wl_surface_commit(o->surface);
}

static void global(void *data, struct wl_registry *reg, uint32_t name, const char *iface, uint32_t version) {
  if (!strcmp(iface, wl_compositor_interface.name))
    compositor = wl_registry_bind(reg, name, &wl_compositor_interface, 4);
  else if (!strcmp(iface, wl_shm_interface.name))
    shm = wl_registry_bind(reg, name, &wl_shm_interface, 1);
  else if (!strcmp(iface, zwlr_layer_shell_v1_interface.name))
    shell = wl_registry_bind(reg, name, &zwlr_layer_shell_v1_interface, 1);
  else if (!strcmp(iface, wp_viewporter_interface.name))
    viewporter = wl_registry_bind(reg, name, &wp_viewporter_interface, 1);
  else if (!strcmp(iface, wl_output_interface.name)) {
    struct output *o = calloc(1, sizeof *o);
    if (!o) abort();
    o->name = name;
    o->output = wl_registry_bind(reg, name, &wl_output_interface, 1);
    o->next = outputs;
    outputs = o;
    if (front) output_start(o);
  }
}

static void global_remove(void *data, struct wl_registry *reg, uint32_t name) {
  for (struct output **p = &outputs; *p; p = &(*p)->next)
    if ((*p)->name == name) {
      struct output *o = *p;
      *p = o->next;
      output_stop(o);
      wl_output_destroy(o->output);
      free(o);
      return;
    }
}
static const struct wl_registry_listener registry_listener = {global, global_remove};

// True when there are mains adapters and none is plugged in.
static bool on_battery(void) {
  glob_t g;
  int adapters = 0, online = 0;
  if (!glob("/sys/class/power_supply/*/online", 0, NULL, &g))
    for (size_t i = 0; i < g.gl_pathc; i++) {
      FILE *f = fopen(g.gl_pathv[i], "re");
      if (!f) continue;
      adapters++;
      online += fgetc(f) == '1';
      fclose(f);
    }
  globfree(&g);
  return adapters && !online;
}

int main(int argc, char **argv) {
  if (argc != 2) {
    fprintf(stderr, "usage: %s LOOP.qwl\n", argv[0]);
    return 2;
  }
  loop = loop_open(argv[1]);
  struct wl_display *display = wl_display_connect(NULL);
  if (!display) {
    fputs("no Wayland display\n", stderr);
    return 1;
  }
  wl_registry_add_listener(wl_display_get_registry(display), &registry_listener, NULL);
  wl_display_roundtrip(display);
  if (!compositor || !shm || !shell || !viewporter) {
    fputs("the compositor lacks wlr-layer-shell or viewporter\n", stderr);
    return 1;
  }

  front = buffers;
  buffer_init(front);
  canvas_paint(&front->canvas, loop, 0);
  for (struct output *o = outputs; o; o = o->next) output_start(o);

  int timer = timerfd_create(CLOCK_MONOTONIC, TFD_CLOEXEC);
  long period = 1000000000L / loop->fps;
  struct timespec every = {period / 1000000000L, period % 1000000000L};
  timerfd_settime(timer, 0, &(struct itimerspec){every, every}, NULL);

  unsigned frame = 0;
  bool battery = false;
  time_t checked = -BATTERY_CHECK;
  for (;;) {
    struct timespec now;
    clock_gettime(CLOCK_MONOTONIC, &now);
    if (now.tv_sec - checked >= BATTERY_CHECK) battery = on_battery(), checked = now.tv_sec;

    bool run = !unseen && !battery;
    struct pollfd fds[] = {{wl_display_get_fd(display), POLLIN, 0}, {run ? timer : -1, POLLIN, 0}};
    wl_display_flush(display);
    if (poll(fds, 2, battery ? BATTERY_CHECK * 1000 : -1) < 0) return 1;
    if (fds[0].revents && wl_display_dispatch(display) < 0) return 1;
    if (!(fds[1].revents & POLLIN)) continue;
    uint64_t ticks;
    if (read(timer, &ticks, sizeof ticks) < 0) continue;
    bool visible = false;
    for (struct output *o = outputs; o; o = o->next) visible |= o->ready;
    struct buffer *b = buffers[0].busy ? &buffers[1] : &buffers[0];
    if (!visible || b->busy) continue;
    if (!b->wl) buffer_init(b);
    front = b;
    unsigned last = frame;
    frame = (frame + 1) % loop->frames;
    canvas_paint(&front->canvas, loop, frame);
    for (struct output *o = outputs; o; o = o->next)
      if (o->ready) damage(o, last, frame), show(o);
  }
}

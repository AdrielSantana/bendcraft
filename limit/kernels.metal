// LANE_CAM: the camera from a place only the lane knows (lane: the camera, then zeros), as a Bend task holds it, so that
// Metal cannot take what follows from it alone out of the lanes.
#ifdef LANE_CAM
#define CAMERA(cam, lane, at) (*(const device render_Cam*)(lane + lane[64 + (at.x & 1023)]))
#else
#define CAMERA(cam, lane, at) cam
#endif

template<int what> inline uint drawn(CTXD RING W, render_Cam c, screen_Grid g, uint x, uint y) {
  return what == 0 ? screen_corner(CTX W, c, g, x, y) : what == 1 ? screen_dry(CTX W, c, g, x, y) : screen_wet(CTX W, c, g, x, y);
}

// ---- the frame as src/ draws it ----
// What the host does before it: no block of the pixels nor of the corners taken yet (Screen.fresh).
kernel void ready(device uint* next [[buffer(3)]], uint at [[thread_position_in_grid]]) {
  for (uint i = 0; i < 64; i++) next[i] = 0;
}

// The first turn: 128 groups of 128 lanes, each with a place in the blocks of its 32, take the pixels' blocks one after
// another, then the corners' (Frame.shares, Screen.lane), each pixel a word of the world's array.
template<int what> inline void take(CTXD RING W, render_Cam c, screen_Grid g, uint p, device atomic_uint* next) {
  const uint all = g.wide_ * g.high_;
  for (uint f = 0; f < all; f++) {
    const uint b = atomic_fetch_add_explicit(next + p, 1, memory_order_relaxed);
    if (b >= all) break;
    const uint x = b % g.wide_ * 8 + p % 8, y = b / g.wide_ * 4 + p / 8;
    WRITE(screen_place(CTX g, x, y), drawn<what>(CTX W, c, g, x, y));
  }
}
kernel void lanes(WORLD W [[buffer(0)]], constant render_Cam& cam [[buffer(1)]], device atomic_uint* next [[buffer(3)]], const device uint* lane [[buffer(4)]],
                  uint2 at [[thread_position_in_grid]]) {
  const render_Cam c = CAMERA(cam, lane, at);
  const screen_Grid g = screen_pixels(CTX c.rw_, c.rh_);
  const uint p = at.x % 32;
  if (c.wet_ > 0.0f) take<2>(CTX W, c, g, p, next); else take<1>(CTX W, c, g, p, next);
  if (shafts_on(CTX c.fl_, c.base_, c.ly_)) take<0>(CTX W, c, screen_corners(CTX g), p, next + 32);
}

// The second: a tile of 4x4 pixels read back, under its haze and its rain, to a plain image and no tree
kernel void image(WORLD W [[buffer(0)]], constant render_Cam& cam [[buffer(1)]], device uint* out [[buffer(2)]], const device uint* lane [[buffer(4)]],
                  uint2 at [[thread_position_in_grid]]) {
  const render_Cam c = CAMERA(cam, lane, at);
  const screen_Grid g = screen_pixels(CTX c.rw_, c.rh_), k = screen_corners(CTX g);
  const uint x = at.x * 4, y = at.y * 4;
  const screen_Sheet s = {g, c, shafts_haze(CTX shafts_on(CTX c.fl_, c.base_, c.ly_), c.weather_, c.ly_),
    util_four(CTX W, screen_place(CTX k, at.x, at.y), screen_place(CTX k, at.x, at.y + 1)), render_drops_about(CTX W, c, x, y)};
  for (uint i = 0; i < 16; i++) {
    const uint px = x + i % 4, py = y + i / 4;
    if (px < c.rw_ && py < c.rh_) out[py * c.rw_ + px] = screen_lit(CTX W, s, px, py);
  }
}

// ---- the same, a lane a pixel, dealt by Metal ----
kernel void corners(WORLD W [[buffer(0)]], constant render_Cam& cam [[buffer(1)]], uint2 at [[thread_position_in_grid]]) {
  const render_Cam c = cam;
  const screen_Grid g = screen_corners(CTX screen_pixels(CTX c.rw_, c.rh_));
  if (shafts_on(CTX c.fl_, c.base_, c.ly_)) WRITE(screen_place(CTX g, at.x, at.y), screen_corner(CTX W, c, g, at.x, at.y));
}
kernel void pixels(WORLD W [[buffer(0)]], constant render_Cam& cam [[buffer(1)]], uint2 at [[thread_position_in_grid]]) {
  const render_Cam c = cam;
  const screen_Grid g = screen_pixels(CTX c.rw_, c.rh_);
  WRITE(screen_place(CTX g, at.x, at.y), c.wet_ > 0.0f ? screen_wet(CTX W, c, g, at.x, at.y) : screen_dry(CTX W, c, g, at.x, at.y));
}

// the least any frame pays: a pixel that reads its camera and writes a word
kernel void empty_px(constant render_Cam& cam [[buffer(1)]], device uint* out [[buffer(2)]], uint2 at [[thread_position_in_grid]]) {
  out[at.y * cam.rw_ + at.x] = (at.x * 65536 + at.y) ^ cam.clock_;
}

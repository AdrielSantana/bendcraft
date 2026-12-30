// ---- the fast programs: the pixel under its haze and its rain in one dispatch, after the corners' ----
kernel void drops(WORLD W [[buffer(0)]], constant render_Cam& cam [[buffer(1)]], device rain_Drops* mid [[buffer(3)]], uint2 at [[thread_position_in_grid]]) {
  uint A = 0;
  if (RAINY) mid[at.y * 1024 + at.x] = render_drops_about(CTX W, cam, at.x * 4, at.y * 4);
}
kernel void corners(WORLD W [[buffer(0)]], constant render_Cam& cam [[buffer(1)]], uint2 at [[thread_position_in_grid]]) {
  uint A = 0;
  const render_Cam c = cam;
  const screen_Grid g = screen_corners(CTX screen_pixels(CTX c.rw_, c.rh_));
  if (shafts_on(CTX c.fl_, c.base_, c.ly_)) W[screen_place(CTX g, at.x, at.y)] = screen_corner(CTX W, c, g, at.x, at.y);
}
kernel void whole(WORLD W [[buffer(0)]], constant render_Cam& cam [[buffer(1)]], device uint* out [[buffer(2)]], const device rain_Drops* mid [[buffer(3)]],
                  uint2 at [[thread_position_in_grid]]) {
  uint A = 0;
  const render_Cam c = cam;
  const screen_Grid g = screen_pixels(CTX c.rw_, c.rh_), k = screen_corners(CTX g);
  const uint colour = RAINY && c.wet_ > 0.0f ? screen_wet(CTX W, c, g, at.x, at.y) : screen_dry(CTX W, c, g, at.x, at.y), air = A;
  screen_Sheet s = {g, c, shafts_haze(CTX shafts_on(CTX c.fl_, c.base_, c.ly_), c.weather_, c.ly_),
    util_four(CTX W, screen_place(CTX k, at.x / 4, at.y / 4), screen_place(CTX k, at.x / 4, at.y / 4 + 1)), rain_none(CTX0)};
  if (RAINY) s.d_ = mid[at.y / 4 * 1024 + at.x / 4];
  out[at.y * c.rw_ + at.x] = screen_lit_fin(CTX W, s, at.x, at.y, colour, air);
}
// the rays alone: the window's walk to its hit, and the far map's after it
kernel void rays(WORLD W [[buffer(0)]], constant render_Cam& cam [[buffer(1)]], device uint* out [[buffer(2)]], uint2 at [[thread_position_in_grid]]) {
  uint A = 0;
  const render_Cam c = cam;
  const render_Aim a = render_aim(CTX c.yaw_, c.pit_, render_p2f(CTX at.x, c.rw_, c.rh_), render_p2f(CTX at.y, c.rh_, c.rh_));
  const render_Ray r = render_walk_from<true, false>(CTX W, 60, c.base_, c.fl_, c.clock_, c.px_, c.py_, c.pz_, a.dx_, a.dy_, a.dz_, 0.0f);
  uint k = r.hit_;
  if ((k & 3) == 0)
    k = render_run_far(CTX W, 128, c.far_, c.px_, c.py_, c.pz_, a.dx_, a.dy_, a.dz_, min(r.t_, render_window_exit(CTX c.px_, c.pz_, a.dx_, a.dz_)), 120.0f, true, r.water_).word_;
  out[at.y * c.rw_ + at.x] = k;
}

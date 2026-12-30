// Appended to what Bend writes for test/limit.bend (bend -o x.c, Metal's program too): the two turns of the frame as
// Bend's compiler spells them, under the plain dispatches of limit/kernels.metal, with none of its runtime's rings and
// turns and no tree. H is its heap: PAD bytes of zeros (its error word among them), then the world's array.
// ONE: the dry program alone in the kernel, not both. CONST_CAM: a bit for each of the camera's 17 numbers that comes from a constant buffer,
// where Metal finds what follows from it alone once for all lanes, and not from the array.
#ifdef __METAL_VERSION__
#ifdef HOLD
#define HOLD_ TG u32* vote [[threadgroup(0)]],
#else
#define HOLD_
#endif
#ifndef CONST_CAM
#define CONST_CAM 0
#endif
#define FIELD(k) ((CONST_CAM >> k & 1) ? cam[k] : (u32)q[1 + k])
#define CAM17 FIELD(0), FIELD(1), FIELD(2), FIELD(3), FIELD(4), FIELD(5), FIELD(6), FIELD(7), FIELD(8), FIELD(9), FIELD(10), FIELD(11), FIELD(12), FIELD(13), \
  FIELD(14), FIELD(15), FIELD(16)
#define CAMERA Term q[18]; if (spin____src_render_cam_get(e, q, w, loc) == 0) return;
#define FRAME \
  Env e = { H, H + (1 << 16) }; \
  const u64 loc = PAD / 8; \
  const Term w = term_blk(false, 22, loc); \
  CAMERA

// what the host does before the `!`: the camera in the array (Render.cam_put), no block taken (Screen.fresh)
kernel void bend_ready(DEV u64* H [[buffer(0)]], constant u32* cam [[buffer(1)]], uint at [[thread_position_in_grid]]) {
  Env e = { H, H + (1 << 16) };
  const u64 loc = PAD / 8;
  const Term w = term_blk(false, 22, loc);
  Term a[1], b[1];
  if (spin____src_screen_fresh(e, a, cam[8], cam[9], w, loc) == 0) return;
  if (spin____src_render_cam_put(e, b, a[0], loc, cam[0], cam[1], cam[2], cam[3], cam[4], cam[5], cam[6], cam[7], cam[8], cam[9], cam[10], cam[11],
    cam[12], cam[13], cam[14], cam[15], cam[16]) == 0) return;
}

kernel void bend_lanes(DEV u64* H [[buffer(0)]], constant u32* cam [[buffer(1)]], HOLD_ uint2 at [[thread_position_in_grid]]) {
  FRAME
  const u32 i = at.x * 128 + at.y;
  Term o[1];
#ifdef HOLD
  a32_store(vote, 0);
#endif
#ifndef ONE
  if (as_type<float>(cam[15]) > 0.0f) spin____src_frame_lane_2(e, o, i, w, loc, CAM17);
  else
#endif
    spin____src_frame_lane_1(e, o, i, w, loc, CAM17);
}

kernel void bend_image(DEV u64* H [[buffer(0)]], constant u32* cam [[buffer(1)]], device u32* out [[buffer(2)]], uint2 at [[thread_position_in_grid]]) {
  FRAME
  const u32 x = at.x * 4, y = at.y * 4;
  Term g[3], on[1], h[2], k[3], a[1], b[1], s[5], d[7];
  if (spin____src_screen_pixels(e, g, cam[8], cam[9]) == 0) return;
  if (spin____src_shafts_on(e, on, cam[7], cam[5], cam[11]) == 0) return;
  if (spin____src_shafts_haze(e, h, (u32)on[0], cam[14], cam[11]) == 0) return;
  if (spin____src_screen_corners(e, k, (u32)g[0], (u32)g[1], (u32)g[2]) == 0) return;
  if (spin____src_screen_place(e, a, (u32)k[0], (u32)k[1], (u32)k[2], at.x, at.y) == 0) return;
  if (spin____src_screen_place(e, b, (u32)k[0], (u32)k[1], (u32)k[2], at.x, at.y + 1) == 0) return;
  if (spin____src_util_four(e, s, w, loc, (u32)a[0], (u32)b[0]) == 0) return;
  if (spin____src_render_drops_about(e, d, CAM17, w, loc, x, y) == 0) return;
  for (u32 i = 0; i < 16; i++) {
    const u32 px = x + i % 4, py = y + i / 4;
    if (px >= cam[8] || py >= cam[9]) continue;
    Term r[2];
    if (spin____src_screen_lit(e, r, (u32)g[0], (u32)g[1], (u32)g[2], CAM17, (u32)h[0], (u32)h[1], (u32)s[1], (u32)s[2], (u32)s[3], (u32)s[4],
      (u32)d[1], (u32)d[2], (u32)d[3], (u32)d[4], (u32)d[5], (u32)d[6], px, py, w, loc) == 0) return;
    out[py * cam[8] + px] = (u32)r[1];
  }
}
#endif

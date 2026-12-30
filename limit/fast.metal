// What a Metal programmer changes of the port and the picture does not show. The fast programs find the corners and the
// drops first, so a pixel lays its own haze and rain on (fast_kernels.metal), and a def here takes the place of the
// port's of the same name, each switch an idea alone (programs.txt):
// SPEC    function constants: no rain, no torch, no night where the frame has none
// HALVES  a colour's three channels mixed as one vector of halves
// HOP     the grass's walk hops to the next cell with blades, and only then tests them
#ifdef SPEC
constant bool RAINY [[function_constant(0)]];
constant bool LIT [[function_constant(1)]];
constant bool NIGHT [[function_constant(2)]];
#define OWN_torch_held
NEAR bool torch_held(CTXD uint base) { return LIT && (base & 67108864u) > 0u; }
#define OWN_torch_lights
NEAR bool torch_lights(CTXD uint base) { return LIT; }
#define OWN_sky_moonlit
NEAR bool sky_moonlit(CTXD float sy) { return NIGHT && sy < -0.02f; }
#define OWN_sky_moonsky
NEAR sky_Tint sky_moonsky(CTXD bool on, sky_Tint c, float dx, float dy, float dz, float sx, float sy, float sz) {
  if (!NIGHT) return c;
  const float k = clamp((0.0f - sy - 0.02f) * 5.0f, 0.0f, 1.0f);
  const float d = clamp(0.0f - (dx * sx + dy * sy + dz * sz), 0.0f, 1.0f) - 1.0f;
  return sky_blend(CTX sky_blend(CTX c, sky_Tint{48.0f, 68.0f, 116.0f}, 0.5f * k), sky_Tint{160.0f, 176.0f, 206.0f}, clamp(0.35f * EXP(d * 10.0f) * k, 0.0f, 1.0f));
}
#else
#define RAINY true
#endif

#ifdef HALVES
#define OWN_util_mix
NEAR uint util_mix(CTXD uint a, uint b, float f) { return pack_half_to_unorm4x8(mix(unpack_unorm4x8_to_half(a), unpack_unorm4x8_to_half(b), half(f))); }
#define OWN_util_dim
NEAR uint util_dim(CTXD uint c, float k) { return pack_half_to_unorm4x8(min(unpack_unorm4x8_to_half(c) * half(k), 1.0h)); }
#endif

#ifdef HOP
struct Hop { float ix, iz, mx, mz, lv; grass_Patch p; };
#define OWN_grass_walk
template<bool rain> FAR grass_Meadow grass_walk(CTXD RING W, uint fuel, bool go, grass_Level lvl, float ix, float iz, float mx, float mz, float ux, float uz, float lv,
    uint base, uint fm, uint ck, float wet, float ox, float oy, float oz, float dx, float dy, float dz, float t1, float qh, float qr, grass_Meadow acc, grass_Patch r) {
  const float sz = lvl.sz_, jx = dx > 0.0f ? 1.0f : -1.0f, jz = dz > 0.0f ? 1.0f : -1.0f;
  Hop h = {ix, iz, mx, mz, lv, r};
  float next = 0.0f;
  const auto on = [&](thread Hop& h) {
    const float bx = floor(h.ix * sz), bz = floor(h.iz * sz);
    if (h.mx < h.mz) { h.mx += ux; h.ix += jx; } else { h.mz += uz; h.iz += jz; }
    const float nlv = grass_level(CTX grass_lowest(CTX oy, dy, next, min(min(h.mx, h.mz), t1))), nbx = floor(h.ix * sz), nbz = floor(h.iz * sz);
    if (bx != nbx || bz != nbz || nlv != h.lv) h.p = grass_patch(CTX W, base, nbx, nbz, nlv, fm, ck, wet, next);
    h.lv = nlv;
  };
  uint i = 0;
  for (bool more = true; more;) {
    bool near = false;
    for (;;) {
      next = min(h.mx, h.mz);
      near = h.p.y_ >= 0.0f && grass_lowest(CTX oy, dy, max(h.mx - ux, h.mz - uz), min(next, t1)) - h.p.y_ < h.p.tall_ * 1.2f + 0.07f;
      more = next < t1 && ++i < fuel;
      if (near || !more) break;
      on(h);
    }
    if (near) {
      const float f = util_smooth(CTX clamp((next - lvl.fi_) * 0.5f, 0.0f, 1.0f)) * (1.0f - util_smooth(CTX clamp((next - lvl.fo_) * lvl.fk_, 0.0f, 1.0f)));
      acc = grass_blades(CTX true, acc, f, h.p.hue_, fm, lvl.per_, lvl.seed_, h.ix, h.iz, clamp((next - lvl.q0_) * 0.5f, 0.0f, 1.0f), lvl.wm_, sz, h.ix * sz, h.iz * sz,
        h.p.y_, h.p.tall_, h.p.itall_, h.p.dense_, h.p.wind_, h.p.rate_, rain, h.p.soak_, ck, ox, oy, oz, dx, dy, dz, t1, h.p.ifp_, qh, qr);
      more = more && acc.tr_ > 0.05f;
    }
    if (more) on(h);
  }
  return acc;
}
#endif

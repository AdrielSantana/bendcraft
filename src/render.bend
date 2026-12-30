import Base
import ./util.bend as Util
import ./world.bend as World
import ./day.bend as Day
import ./sky.bend as Sky
import ./inventory.bend as Inventory
import ./water.bend as Water
import ./clouds.bend as Clouds
import ./rain.bend as Rain
import ./wet.bend as Wet
import ./grass.bend as Grass
import ./lens.bend as Lens
import ./shafts.bend as Shafts
import ./torch.bend as Torch

# THE RENDER: a ray per pixel through the ring of columns, on the GPU.
#
# RESOLUTION is a runtime value: the camera carries the render's width and
# height, and src/screen.bend deals its pixels to the lanes. The window may be
# bigger than the render by a power of two: its shader stops at the first Pix
# it meets, so a coarser image scales up by itself.

# value noise: a hash on a lattice, blended smoothly. The texture's hash
# is a product, fine at the eight tile coordinates; the terrain's mixes
# its bits, since a product is a ramp along each axis at any distance.
def h01(+i: U32, +j: U32) -> F32:
  (Util.u2f((U32.xor((i * 73856093 : U32), (j * 19349663 : U32)) / 256 % 256 : U32)) / 255.0 : F32)

def vnoise(+u: F32, +v: F32) -> F32:
  +i = Util.f2u(u)
  +j = Util.f2u(v)
  +fu = Util.smooth((u - Util.u2f(i) : F32))
  +fv = Util.smooth((v - Util.u2f(j) : F32))
  +a = h01(i, j)
  +b = h01((i + 1 : U32), j)
  +c = h01(i, (j + 1 : U32))
  +d = h01((i + 1 : U32), (j + 1 : U32))
  ((a * (1.0 - fu) + b * fu) * (1.0 - fv) + (c * (1.0 - fu) + d * fu) * fv : F32)

# ---------- DDA over the array ----------

# whether a column is in a map of n columns a side, the window's 128 or
# the far map's 256
def inside(+n: F32, +cx: F32, +cz: F32) -> Bool:
  (cx >= 0.0 : F32) && (cx < n : F32) && (cz >= 0.0 : F32) && (cz < n : F32)

# A column of the window and how far the walk is from the window's sides,
# in one word that a step moves by one sum: bits 0..13 the column's place
# in the ring, 14 and 15 its carry, 16..22 and 23..29 the columns left
# along x and along z, over 64 while the walk is inside.
def left(in: Bool, up: Bool, +x: U32) -> U32:
  Bool.pick(U32, in, (64 + U32.min(Bool.pick(U32, up, (127 - x : U32), x), 63) : U32), 63)

def place(+in: Bool, ux: Bool, uz: Bool, +base: U32, +x: U32, +z: U32) -> U32:
  ((((base + x * 128 + z) .&. 16383) + 16384) + (left(in, ux, x) + left(in, uz, z) * 128) * 65536 : U32)

def go_x(up: Bool) -> U32: Bool.pick(U32, up, (128 - 65536 : U32), (0 - 128 - 65536 : U32))
def go_z(up: Bool) -> U32: Bool.pick(U32, up, (1 - 8388608 : U32), (0 - 1 - 8388608 : U32))

def within(+q: U32) -> Bool: U32.is_eq((q .&. 541065216 : U32), 541065216)

def slot_of(+q: U32) -> U32: ((q .&. 16383) * 16 : U32)

# The leaves' holes: a leaf block's face is an 8x8 tile of texels, as its
# texture is, and `open` in a hundred of them are open; a walk that enters
# a leaf block through an open one goes on through the block (pierced),
# so a canopy shows the sky and what stands behind it through its gaps.
# The texel is where the walk came into the cell, whose coordinates along
# the face come from the distances to the cell's next sides (m) and the
# walk's rate along each axis (a). The sun sees more gaps than the eye:
# under a canopy its ray enters three or four leaf blocks, and at the
# eye's 30 a tree's shadow held almost no fleck of light, at 55 it was
# lost among them.
def gaps() -> U32: 30

def sun_gaps(+fl: U32) -> U32: Bool.pick(U32, Util.on(fl, 8192), 40, 0)

def hole(+axis: F32, +a: F32, +b: F32, +open: U32) -> Bool:
  +i = Util.f2u(F32.min((a * 8.0 : F32), 7.0))
  +j = Util.f2u(F32.min((b * 8.0 : F32), 7.0))
  (Sky.star_hash((i + j * 8 + Util.f2u(axis) * 64 : U32), 4201) % 100 < open : U32)

# where in its cell a ray of rate d along an axis is at t, m to the next side
def along(+d: F32, +m: F32, +t: F32) -> F32:
  +a = F32.max(Util.absf(d), 0.00001)
  Bool.pick(F32, (d > 0.0 : F32), (1.0 - (m - t) * a : F32), ((m - t) * a : F32))

# The wind sways the leaves: a leaf block's texels slide along the wind,
# and less up and across, with the gusts that push the grass
# (Grass.gusting), up to two texels, quivering at the block's own phase
# (Grass.quiver); wind is the clock, 0 for still leaves. The gusts run
# over the column's slot s, x·128 + z of the world whatever the window,
# so the sway never jumps as the window moves.
def wind_of(+fl: U32, ck: Clouds.Now) -> U32: Bool.pick(U32, Util.on(fl, 16384), Clouds.clock(ck), 0)

def swayed(moving: Bool, +wind: U32, +open: U32, +s: U32, +vy: F32, +axis: F32, +a: F32, +b: F32) -> Bool:
  match moving:
    case False{}:
      hole(axis, a, b, open)
    case True{}:
      +d = (Grass.gusting((U32.to_f32(s) * 0.0078125 : F32), wind, (1.7 * F32.sin((U32.to_f32((s % 128 : U32)) * 0.23 : F32)) : F32))
        * Grass.quiver(wind, (U32.to_f32((Sky.star_hash((s + Util.f2u(vy) * 16384 : U32), 4211) % 64 : U32)) * 0.015625 : F32)) * 0.2 : F32)
      hole(axis, Util.fracf((a - Bool.pick(F32, (axis < 0.5 : F32), 0.4, 1.0) * d : F32)), Util.fracf((b - Bool.pick(F32, (axis > 1.5 : F32), 0.4, 0.6) * d : F32)), open)

# whether the texel at (fx, fy, fz) of the cell at height y of the column
# at s in the ring is open, on the face across axis
def open_texel(+open: U32, +wind: U32, +s: U32, +y: F32, +axis: F32, +fx: F32, +fy: F32, +fz: F32) -> Bool:
  swayed((wind > 0 : U32), wind, open, s, y, axis, Bool.pick(F32, (axis < 0.5 : F32), fy, fx), Bool.pick(F32, (axis > 1.5 : F32), fy, fz))

# the height whose bit is m
def height(+m: U32) -> F32:
  F32.from_nat(U32.log2(m))

# A cell of the leaf plane the eye's walk comes into: a leaf block, open
# where its texel is with the leaves' look on, or a torch's cell (not
# solid), whose stick the walk crosses from where it came in
# (Torch.stick) or passes: how far on from where it came in the walk
# stops, under 0 where it goes on. A match of its own in the step cost 1
# to 5 ms at 1470 x 796 with no torch in view; under the leaves' match it
# costs nothing a step.
def through(some: Bool, solid: Bool, +leaf: Bool, +wind: U32, +q: U32, +m: U32, +axis: U32, +t: F32, +mx: F32, +my: F32, +mz: F32,
            +dx: F32, +dy: F32, +dz: F32, +ex: F32, +ey: F32, +ez: F32) -> F32:
  match some:
    case False{}:
      (0.0 - 1.0 : F32)
    case True{}:
      match solid:
        case True{}:
          Bool.pick(F32, leaf && open_texel(gaps(), wind, (q .&. 16383 : U32), height(m), Util.u2f((axis - 1 : U32)), along(dx, mx, t), along(dy, my, t), along(dz, mz, t)), (0.0 - 1.0 : F32), 0.0)
        case False{}:
          Torch.stick(dx, dy, dz, along(dx, mx, t), along(dy, my, t), along(dz, mz, t), ex, ey, ez)

# The column a ray is in: its solid cells, its water, its leaves and
# torches (World.leaf_at), all of one line of memory, read as the ray
# enters each cell. The dry specialization keeps the water's load out of
# the profile's off row. With partial water in the window (~partial, bit 29
# of the base) it reads the partial mask too (slot + 15): bit y says the
# cell holds less than 255 units, so it is water only under its plane, and
# the loop clips the wet segment to it. Only such a cell, rare, reads its
# amount; the clip rides as two distances, lo and hi, the wet segment
# being [max(t, lo), min(next, hi)). Without partial water the loop is the
# full-cell one, its segment [t, next).
type Column is Data:
  Column{solid: U32, water: U32, leaf: U32, lo: F32, hi: F32}

def inf() -> F32: 1000000000.0

# The plane of a partial cell is `frac` above the cell's floor, which a
# descending ray meets at my, and 1 - frac under its top, which a rising
# one meets at my; ey is the distance a unit of height costs. A level
# ray descends by the DDA's sign, its my huge, and the sign of my -
# frac * ey says which side of the plane it runs on. A descending ray
# is wet from the plane on (lo), a rising one up to it (hi). The plane
# entry of a descending ray is a top entry, as a top face's is
# (Water.crossed_top).
def plane_fin(solid: U32, water: U32, leaf: U32, +y: U32, +up: Bool, +my: F32, +ey: F32, r: Array<U32> & U32) -> Array<U32> & Column:
  (w, word) = r
  +frac = (Util.u2f(World.byte_get(word, y)) / 255.0 : F32)
  +sp = (my - Bool.pick(F32, up, (1.0 - frac : F32), frac) * ey : F32)
  (w, Column{solid, water, leaf, Bool.pick(F32, up, (0.0 - inf() : F32), sp), Bool.pick(F32, up, sp, inf())})

def plane_if(part: Bool, w: Array<U32>, solid: U32, water: U32, leaf: U32, +slot: U32, +m: U32, +up: Bool, +my: F32, +ey: F32) -> Array<U32> & Column:
  match part:
    case False{}:
      (w, Column{solid, water, leaf, (0.0 - inf() : F32), inf()})
    case True{}:
      +y = U32.from_nat(U32.log2(m))
      plane_fin(solid, water, leaf, y, up, my, ey, Array.get(U32, w, (slot + 6 + y / 4 : U32)))

def partial_fin(solid: U32, +water: U32, leaf: U32, +slot: U32, +m: U32, +up: Bool, +my: F32, +ey: F32, r: Array<U32> & U32) -> Array<U32> & Column:
  (w, partial) = r
  plane_if(Util.on((partial .&. water : U32), m), w, solid, water, leaf, slot, m, up, my, ey)

def water_fin(partial: Bool, solid: U32, leaf: U32, +slot: U32, +m: U32, +up: Bool, +my: F32, +ey: F32, r: Array<U32> & U32) -> Array<U32> & Column:
  match partial:
    case False{}:
      (w, water) = r
      (w, Column{solid, water, leaf, (0.0 - inf() : F32), inf()})
    case True{}:
      (w, water) = r
      partial_fin(solid, water, leaf, slot, m, up, my, ey, Array.get(U32, w, (slot + 15 : U32)))

def leaf_fin(water: Bool, partial: Bool, solid: U32, +slot: U32, +m: U32, +up: Bool, +my: F32, +ey: F32, r: Array<U32> & U32) -> Array<U32> & Column:
  match water:
    case False{}:
      (w, leaf) = r
      (w, Column{solid, 0, leaf, (0.0 - inf() : F32), inf()})
    case True{}:
      (w, leaf) = r
      water_fin(partial, solid, leaf, slot, m, up, my, ey, Array.get(U32, w, (slot + 5 : U32)))

def solid_fin(water: Bool, partial: Bool, +slot: U32, +m: U32, +up: Bool, +my: F32, +ey: F32, r: Array<U32> & U32) -> Array<U32> & Column:
  (w, solid) = r
  leaf_fin(water, partial, solid, slot, m, up, my, ey, Array.get(U32, w, World.leaf_at(slot)))

# the column at a slot as the ray enters the cell of it whose bit is m
def column_words(~water: Bool, ~partial: Bool, w: Array<U32>, +slot: U32, +m: U32, +up: Bool, +my: F32, +ey: F32) -> Array<U32> & Column:
  solid_fin(water, partial, slot, m, up, my, ey, Array.get(U32, w, slot))

# The water bit of the cell the ray just left rides in the hit word's bit
# 9, only while the window holds partial water (Water.crossed_top's
# from_water).
def came_wet(partial: Bool, +c: U32) -> Bool:
  match partial:
    case False{}: False{}
    case True{}: Util.on(c, 512)

def keep_wet(partial: Bool, +c: U32, +wet_here: Bool) -> U32:
  match partial:
    case False{}: c
    case True{}: ((c .&. 4294966783) .|. Bool.pick(U32, wet_here, 512, 0) : U32)

# the wet segment's ends: the cell's, clipped to its plane with partial water
def seg_start(partial: Bool, +t: F32, +lo: F32) -> F32:
  match partial:
    case False{}: t
    case True{}: F32.max(t, lo)

def seg_end(partial: Bool, +next: F32, +hi: F32) -> F32:
  match partial:
    case False{}: next
    case True{}: F32.min(next, hi)

# rim: where the ray first came into air over a solid block low enough to
# meet its grass (Grass.top; under 0 none), and rim_end where it last
# left such air: the meadow's grass stands between (rimmed)
type Ray is Data:
  Ray{hit: U32, t: F32, rim: F32, rim_end: F32, water: Water.Trace}

# The hit word: bits 0 and 1 the face met, 0 none, 1 an x side, 2 a top
# or an underside, 3 a z side; bit 8 the water's top met first
# (Water.top); bit 10 a torch's stick, t then where the walk meets the
# stick, inside the cell, so the meadow's blades before it stand over it.
def dda_end(c: U32, t: F32, rim: F32, rim_end: F32, tr: Water.Trace, r: Array<U32> & Column) -> Array<U32> & Ray:
  (w, words) = r
  (w, Ray{c, t, rim, rim_end, tr})

# A step a cell, 60 at most: the loop ends where the walk does, at its hit
# or out of the window. The 32 lanes of a SIMD group draw one block of 8x4
# pixels (Screen.lane) and leave it close together. Its state, which every
# step carries, is the column's place (place), the distances to the next
# sides and the bit of the height the ray is at, m, which moves one bit a
# step up or down and is 0 once the walk is over.
def dda(~water: Bool, ~partial: Bool, fuel: Nat, go: Bool, +qx: U32, +qz: U32, +dx: F32, +dy: F32, +dz: F32, +ex: F32, +ey: F32, +ez: F32, +leafy: Bool, +wind: U32,
        +q: U32, +mx: F32, +my: F32, +mz: F32, +m: U32, +axis: U32, +c: U32, +t: F32, +rim: F32, +rim_end: F32, +tr: Water.Trace, r: Array<U32> & Column) -> Array<U32> & Ray:
  match fuel:
    case 0n:
      dda_end(c, t, rim, rim_end, tr, r)
    case 1n+f:
      match go:
        case False{}:
          dda_end(c, t, rim, rim_end, tr, r)
        case True{}:
          (w, words) = r
          Column{+solid, +wets, +leaf, +lo, +hi} = words
          +up = (dy > 0.0 : F32)
          +block = Util.on(solid, m)
          +stop = through(Util.on((solid .|. leaf : U32), m), block, leafy && Util.on(leaf, m), wind, q, m, axis, t, mx, my, mz, dx, dy, dz, ex, ey, ez)
          +here = (stop >= 0.0 : F32)
          +ux = (mx < my : F32) && (mx < mz : F32)
          +uy = Bool.not(ux) && (my < mz : F32)
          +nq = (q + Bool.pick(U32, ux, qx, Bool.pick(U32, uy, 0, qz)) : U32)
          +nmy = Bool.pick(F32, uy, (my + ey : F32), my)
          +nm = Bool.pick(U32, here || Bool.not(within(nq)), 0, Bool.pick(U32, uy, Bool.pick(U32, up, U32.shl(m), U32.shr(m)), m))
          +nt = Bool.pick(F32, here, (t + stop : F32), F32.min(mx, F32.min(my, mz)))
          +ws = seg_start(partial, t, lo)
          +we = seg_end(partial, nt, hi)
          +wet = Util.on(wets, m) && (ws < we : F32)
          +over = Util.on(((solid * 2) .&. U32.not(solid) : U32), m)
            && Bool.pick(Bool, up, ((my - t : F32) > ((1.0 - Grass.top()) * ey : F32) : F32), ((my - nt : F32) < (Grass.top() * ey : F32) : F32))
          dda(~water, ~partial, f, (nm > 0 : U32), qx, qz, dx, dy, dz, ex, ey, ez, leafy, wind, nq,
              Bool.pick(F32, ux, (mx + ex : F32), mx), nmy, Bool.pick(F32, ux || uy, mz, (mz + ez : F32)), nm, Bool.pick(U32, ux, 1, Bool.pick(U32, uy, 2, 3)),
              Water.crossed_top(water, wet, t, ws, we, U32.is_eq(axis, 2) && Bool.not(up), tr, came_wet(partial, c),
                keep_wet(partial, Bool.pick(U32, here, (c .|. axis .|. Bool.pick(U32, block, 0, 1024) : U32), c), Util.on(wets, m))),
              nt, Bool.pick(F32, over && (rim < 0.0 : F32), t, rim), Bool.pick(F32, over, nt, rim_end),
              Water.crossed(water, wet, ws, we, tr), column_words(~water, ~partial, w, slot_of(nq), nm, up, nmy, ey))

# The walk of a ray from p, t0 along it from its origin o (p = o + d t0):
# the eye's from the eye, the mirror's from the water's surface. Its
# crossings and its rim are distances from o.
def walk_from(~water: Bool, ~partial: Bool, fuel: Nat, w: Array<U32>, +base: U32, +fl: U32, wind: U32,
              +px: F32, +py: F32, +pz: F32, +dx: F32, +dy: F32, +dz: F32, +t0: F32) -> Array<U32> & Ray:
  +vx = F32.floor(F32.max(px, 0.0))
  +vy = F32.floor(F32.max(py, 0.0))
  +vz = F32.floor(F32.max(pz, 0.0))
  +up = (dy > 0.0 : F32)
  +ax = F32.max(Util.absf(dx), 0.00001)
  +ay = F32.max(Util.absf(dy), 0.00001)
  +az = F32.max(Util.absf(dz), 0.00001)
  +my = (t0 + Bool.pick(F32, up, (vy + 1.0 - py : F32), (py - vy : F32)) / ay : F32)
  +in = inside(128.0, vx, vz)
  +m = Bool.pick(U32, in, U32.shln(1, U32.to_nat(Util.f2u(vy))), 0)
  +q = place(in, (dx > 0.0 : F32), (dz > 0.0 : F32), base, Util.f2u(vx), Util.f2u(vz))
  dda(~water, ~partial, fuel, True{}, go_x((dx > 0.0 : F32)), go_z((dz > 0.0 : F32)), dx, dy, dz, (1.0 / ax : F32), (1.0 / ay : F32), (1.0 / az : F32), Util.on(fl, 4096), wind, q,
    (t0 + Bool.pick(F32, (dx > 0.0 : F32), (vx + 1.0 - px : F32), (px - vx : F32)) / ax : F32), my,
    (t0 + Bool.pick(F32, (dz > 0.0 : F32), (vz + 1.0 - pz : F32), (pz - vz : F32)) / az : F32), m, 2, 0, t0, (0.0 - 1.0 : F32), 0.0, Water.Trace{0.0, 0.0},
    column_words(~water, ~partial, w, slot_of(q), m, up, my, (1.0 / ay : F32)))

# ---------- the hit's look: sun, texture, ambient occlusion, fog ----------
# The hit point is o + d t, on a face of the voxel V; the cell before the
# face, O, is air. A face turned to the sun is lit if a glance towards it
# (run_glance) meets nothing; a face turned away is in shadow. The
# point's two coordinates along the face, u and w, sample a value noise
# (two octaves, continuous across blocks) that brightens or darkens the
# block's colour; a grass block's sides are dirt
# under a green band. The four cells beside O along the face each darken
# the half of the face they touch, more towards their edge: the ambient
# occlusion, four column reads through the handle the ray brought back.
# Distance haze and low mist blend into the atmosphere along the ray.

# a tile of 8x8 texels, the same on every block: each texel is one of four
# shades, from a smooth noise sampled at its centre, so the shades come in
# patches, as pixel art does
def texture(+u: F32, +v: F32) -> F32:
  +i = (Util.u2f(Util.f2u((Util.fracf(u) * 8.0 : F32))) + 0.5 : F32)
  +j = (Util.u2f(Util.f2u((Util.fracf(v) * 8.0 : F32))) + 0.5 : F32)
  +n = (0.6 * vnoise((i * 0.55 : F32), (j * 0.55 : F32)) + 0.4 * vnoise((i * 1.3 + 5.0 : F32), (j * 1.3 + 9.0 : F32)) : F32)
  (0.76 + 0.12 * Util.u2f(Util.f2u((n * 3.99 : F32))) : F32)

# grass green, dirt brown, stone grey; a grass block's side is dirt below
# the top quarter
# the colour of a block type: 0 grass (dirt on the sides under a green
# band), 1 dirt, 2 stone, 3 sand, 4 wood (rings on top), 5 leaves,
# 6 brick, 7 snow
def blockcol(+what: U32, +side: Bool, +yf: F32) -> U32:
  +grass_side = side && (yf <= 0.72 : F32)
  Bool.pick(U32, (what < 4 : U32),
    Bool.pick(U32, (what < 2 : U32),
      Bool.pick(U32, U32.is_eq(what, 0), Bool.pick(U32, grass_side, Util.rgb(134, 96, 67), Util.rgb(117, 176, 73)), Util.rgb(134, 96, 67)),
      Bool.pick(U32, U32.is_eq(what, 2), Util.rgb(130, 130, 130), Util.rgb(219, 205, 150))),
    Bool.pick(U32, (what < 6 : U32),
      Bool.pick(U32, U32.is_eq(what, 4), Bool.pick(U32, side, Util.rgb(107, 76, 44), Util.rgb(160, 130, 80)), Util.rgb(58, 125, 42)),
      Bool.pick(U32, U32.is_eq(what, 6), Util.rgb(160, 70, 55), Bool.pick(U32, side, Util.rgb(210, 220, 230), Util.rgb(240, 245, 250)))))

# ---------- the glance: the sun's walk over the solid bits ----------
# The walk towards the sun, or the moon once it has set, for a shadow and
# the shafts. It always climbs, so a step crosses a column: the heights
# the ray passes in it are a run of bits, and the way is closed if a block
# stands in that run, but for the leaves' open texels (open in a hundred;
# 0 opens none). Every ray of the frame climbs at one rate, so the walk
# takes the steps the cells of its reach need (columns), the same in every
# lane, whatever it meets. It says whether the way is closed.
type Glance is Data:
  Glance{bits: U32, leaf: U32}

# the columns that n cells of a ray cross, the first and one more with them
def columns(+n: F32, +dx: F32, +dy: F32, +dz: F32) -> Nat:
  +h = (Util.absf(dx) + Util.absf(dz) : F32)
  U32.to_nat(U32.min(Util.f2u((2.0 + n * h / (h + dy) : F32)), 32))

def looked_fin(+in: Bool, +open: U32, bits: U32, r: Array<U32> & U32) -> Array<U32> & Glance:
  (w, leaf) = r
  (w, Glance{Bool.pick(U32, in, bits, 0), Bool.pick(U32, in && (open > 0 : U32), leaf, 0)})

def looked_leaf(+in: Bool, +slot: U32, +open: U32, r: Array<U32> & U32) -> Array<U32> & Glance:
  (w, bits) = r
  looked_fin(in, open, bits, Array.get(U32, w, World.leaf_at(slot)))

# the next column's blocks and leaves, none past the window's sides
def looked(+q: U32, +open: U32, w: Array<U32>) -> Array<U32> & Glance:
  looked_leaf(within(q), slot_of(q), open, Array.get(U32, w, slot_of(q)))

# whether a leaf cell of the run (cells) closes the way: the ray comes into
# the lowest by its floor, or by the side the walk came into the column by
def leaves_shut(n: Nat, more: Bool, +shut: Bool, +cells: U32, +t0: F32, +side: F32, +s: U32, +mx: F32, +mz: F32,
                +oy: F32, +dx: F32, +dy: F32, +dz: F32, +open: U32, +wind: U32) -> Bool:
  match n:
    case 0n:
      shut
    case 1n+k:
      match more:
        case False{}:
          shut
        case True{}:
          +y = F32.from_nat(U32.log2((cells .&. (0 - cells) : U32)))
          +tp = ((y - oy) / dy : F32)
          +t = F32.max(tp, t0)
          +rest = (cells .&. (cells - 1) : U32)
          +closed = Bool.not(open_texel(open, wind, s, y, Bool.pick(F32, (tp >= t0 : F32) || (t0 <= 0.0 : F32), 1.0, side),
            along(dx, mx, t), F32.clamp((oy + dy * t - y : F32), 0.0, 1.0), along(dz, mz, t)))
          leaves_shut(k, (rest > 0 : U32) && Bool.not(closed), closed, rest, t0, side, s, mx, mz, oy, dx, dy, dz, open, wind)

def shut_by(some: Bool, +cells: U32, +q: U32, +mx: F32, +mz: F32, +ex: F32, +ez: F32,
            +oy: F32, +dx: F32, +dy: F32, +dz: F32, +open: U32, +wind: U32) -> Bool:
  match some:
    case False{}:
      False{}
    case True{}:
      leaves_shut(32n, True{}, False{}, cells, F32.max(F32.max((mx - ex : F32), (mz - ez : F32)), 0.0), Bool.pick(F32, (mx - ex > mz - ez : F32), 0.0, 2.0),
        (q .&. 16383 : U32), mx, mz, oy, dx, dy, dz, open, wind)

def glance_end(shut: Bool, r: Array<U32> & Glance) -> Array<U32> & Bool:
  (w, l) = r
  (w, shut)

def glance(fuel: Nat, +qx: U32, +qz: U32, +ex: F32, +ez: F32, +oy: F32, +dx: F32, +dy: F32, +dz: F32, +open: U32, +wind: U32,
           +q: U32, +mx: F32, +mz: F32, +low: U32, +shut: Bool, r: Array<U32> & Glance) -> Array<U32> & Bool:
  match fuel:
    case 0n:
      glance_end(shut, r)
    case 1n+f:
      (w, l) = r
      Glance{+bits, +leaf} = l
      +ux = (mx < mz : F32)
      +top = U32.shln(1, U32.to_nat(F32.to_u32((oy + dy * F32.min(mx, mz) : F32))))
      +run = (bits .&. (top * 2 - low) : U32)
      +hard = ((run .&. U32.not(leaf)) > 0 : U32)
      +closed = shut || hard || shut_by((run > 0 : U32) && Bool.not(hard || shut), run, q, mx, mz, ex, ez, oy, dx, dy, dz, open, wind)
      +nq = (q + Bool.pick(U32, ux, qx, qz) : U32)
      glance(f, qx, qz, ex, ez, oy, dx, dy, dz, open, wind, nq, Bool.pick(F32, ux, (mx + ex : F32), mx), Bool.pick(F32, ux, mz, (mz + ez : F32)), top, closed,
        looked(nq, open, w))

# the glance over n cells from o
def run_glance(+n: F32, w: Array<U32>, +base: U32, +ox: F32, +oy: F32, +oz: F32,
               +dx: F32, +dy: F32, +dz: F32, +open: U32, +wind: U32) -> Array<U32> & Bool:
  +vx = F32.floor(ox)
  +vz = F32.floor(oz)
  +ex = (1.0 / F32.max(Util.absf(dx), 0.00001) : F32)
  +ez = (1.0 / F32.max(Util.absf(dz), 0.00001) : F32)
  +q = place(inside(128.0, vx, vz), (dx > 0.0 : F32), (dz > 0.0 : F32), base, Util.f2u(vx), Util.f2u(vz))
  glance(columns(n, dx, dy, dz), go_x((dx > 0.0 : F32)), go_z((dz > 0.0 : F32)), ex, ez, oy, dx, dy, dz, open, wind, q,
         (Bool.pick(F32, (dx > 0.0 : F32), (vx + 1.0 - ox : F32), (ox - vx : F32)) * ex : F32),
         (Bool.pick(F32, (dz > 0.0 : F32), (vz + 1.0 - oz : F32), (oz - vz : F32)) * ez : F32), U32.shln(1, U32.to_nat(Util.f2u(oy))), False{},
         looked(q, open, w))

# ---------- the far walk: the columns beyond the window ----------
# A ray the window let go on continues over the far map (World.far_at),
# 128 steps at most: over a cell whose highest top it stays above, a
# step crosses the cell; else it crosses a column. It stops at its hit,
# at the map's edge, once it climbs over the world's top, and at its
# end: where the fog is whole for a pixel's ray (Sky.reach), where the
# window's shadow glance ends for a far block's shadow (shadow_if). So
# a lane of open sky walks a few steps or none. A column is solid from the floor to its
# solid top (World.far_solid_top), and in its canopy's slab; the ray
# meets a side where it enters a column inside either, a top where it
# drops through one, the canopy's underside where it climbs into it. The
# sea over a column is not solid: with the water on, the walk adds the
# ray's path under its plane to the window's trace, as the window's walk
# does (Water.crossed), and stops where the water's fog is whole.
# end is where the ray leaves the map, climbs over the world's top or falls
# under its floor too: a hole dug through the last block shows the sky.
# The walk starts where the window's walk stopped, so the window's blocks
# show to there and the map's columns from there. It runs in the map's
# coordinates, the window's plus 64 and the corner's remainders plus
# 256, where a column and its cell are floors; a step moves the column
# by one on the axis it crossed, or past the cell's edge after a skip: a
# position found again from the distance would stay put where the ray
# runs along an axis, the float's step over a column being larger than
# the ray's. The hit: 1 an x side, 2 a top or an underside, 3 a z side,
# 0 nothing; with it the column's word. Only a sky pixel's lane pays for
# it: a tile of ground alone skips it.
type Far is Data:
  Far{hit: U32, word: U32, t: F32, water: Water.Trace}

def far_read(w: Array<U32>, +cx: F32, +cz: F32) -> Array<U32> & U32:
  Array.get(U32, w, World.far_at(Util.f2u(cx), Util.f2u(cz)))

def far_end(+hit: U32, +word: U32, t: F32, tr: Water.Trace, r: Array<U32> & U32) -> Array<U32> & Far:
  (w, x) = r
  (w, Far{hit, word, t, tr})

# the column a skip lands in along the axis it did not cross: the
# ray's, kept inside the cell it crossed, the float's error aside
def clamp4(+k: F32, +p: F32) -> F32:
  F32.clamp(F32.floor(p), k, (k + 3.0 : F32))

# a step from the column (cx, cz) the ray is in at t: the distances to
# the column's and the cell's far planes along x and z (ix, iz the
# inverse steps, px1, pz1 one where the step is positive)
def far(fuel: Nat, go: Bool, +fox: F32, +foz: F32, +dx: F32, +dz: F32, +ix: F32, +iz: F32, +px1: F32, +pz1: F32,
        +oy: F32, +dy: F32, +iy: F32, +end: F32, +t: F32, +on: Bool, +tr: Water.Trace, +ax: U32, +hit: U32, +hw: U32, +cx: F32, +cz: F32, r: Array<U32> & U32) -> Array<U32> & Far:
  match fuel:
    case 0n:
      far_end(hit, hw, t, tr, r)
    case 1n+f:
      match go:
        case False{}:
          far_end(hit, hw, t, tr, r)
        case True{}:
          (w, +word) = r
          +sea = World.far_sea(word)
          +run = Util.u2f(World.far_solid_top(word))
          +lb = Util.u2f(World.field(word, 10n))
          +lt = Util.u2f(World.field(word, 15n))
          +kx = (F32.floor((cx * 0.25 : F32)) * 4.0 : F32)
          +kz = (F32.floor((cz * 0.25 : F32)) * 4.0 : F32)
          +tcx = ((cx + px1 - fox) * ix : F32)
          +tcz = ((cz + pz1 - foz) * iz : F32)
          +tkx = ((kx + 4.0 * px1 - fox) * ix : F32)
          +tkz = ((kz + 4.0 * pz1 - foz) * iz : F32)
          +tc = F32.min(tcx, tcz)
          +tk = F32.min(tkx, tkz)
          +y0 = (oy + dy * t : F32)
          +y1 = (oy + dy * tc : F32)
          +skip = (F32.min(y0, (oy + dy * tk : F32)) >= Util.u2f(World.field(word, 20n)) : F32)
          +side = Bool.not(skip) && ((y0 < run : F32) || ((y0 >= lb : F32) && (y0 < lt : F32)))
          +free = Bool.not(skip) && Bool.not(side)
          +roof = free && (y0 >= lt : F32) && (y1 < lt : F32) && (lt > lb : F32)
          +under = free && (y0 < lb : F32) && (y1 >= lb : F32) && (lt > lb : F32)
          +flat = roof || under || (free && (y1 < run : F32))
          +nt = Bool.pick(F32, skip, tk, Bool.pick(F32, side, t, Bool.pick(F32, flat, ((Bool.pick(F32, roof, lt, Bool.pick(F32, under, lb, run)) - oy) * iy : F32), tc)))
          +t12 = ((12.0 - oy) * iy : F32)
          +ws = Bool.pick(F32, (y0 < 12.0 : F32), t, t12)
          +wn = Bool.pick(F32, ((oy + dy * nt : F32) < 12.0 : F32), nt, t12)
          +ntr = Water.crossed(on, sea && (ws < wn : F32), ws, wn, tr)
          +ux = Bool.pick(Bool, skip, (tkx < tkz : F32), (tcx < tcz : F32))
          +ncx = Bool.pick(F32, ux, Bool.pick(F32, skip, (kx - 1.0 + 5.0 * px1 : F32), (cx - 1.0 + 2.0 * px1 : F32)), Bool.pick(F32, skip, clamp4(kx, (fox + dx * tk : F32)), cx))
          +ncz = Bool.pick(F32, ux, Bool.pick(F32, skip, clamp4(kz, (foz + dz * tk : F32)), cz), Bool.pick(F32, skip, (kz - 1.0 + 5.0 * pz1 : F32), (cz - 1.0 + 2.0 * pz1 : F32)))
          far(f, Bool.not(side || flat) && (nt < end : F32) && Water.clear(ntr),
              fox, foz, dx, dz, ix, iz, px1, pz1, oy, dy, iy, end, nt, on, ntr, Bool.pick(U32, ux, 1, 3), Bool.pick(U32, side, ax, Bool.pick(U32, flat, 2, 0)), word, ncx, ncz, far_read(w, ncx, ncz))

# where a ray leaves the window's columns by a side: a walk in the window
# goes on over the far map from there, since past it the window holds
# nothing, and a block near the side would lose what lies beyond it
def window_exit(+ox: F32, +oz: F32, +dx: F32, +dz: F32) -> F32:
  +px = (dx > 0.0 : F32)
  +pz = (dz > 0.0 : F32)
  F32.min((Bool.pick(F32, px, (128.0 - ox : F32), (0.0 - ox : F32)) / Bool.pick(F32, px, F32.max(dx, 0.00001), F32.min(dx, (0.0 - 0.00001 : F32))) : F32),
    (Bool.pick(F32, pz, (128.0 - oz : F32), (0.0 - oz : F32)) / Bool.pick(F32, pz, F32.max(dz, 0.00001), F32.min(dz, (0.0 - 0.00001 : F32))) : F32))

# how far along a ray lie the blocks it crosses, counted along the axes
def reach_of(+blocks: F32, +dx: F32, +dy: F32, +dz: F32) -> F32:
  (blocks / (Util.absf(dx) + Util.absf(dy) + Util.absf(dz)) : F32)

# how far a coordinate lies from the grid's nearest plane
def off_grid(+q: F32) -> F32:
  Util.absf((q - F32.floor((q + 0.5 : F32)) : F32))

# from the window's walk's end, a hair on: the map's coordinates of the
# eye and of the point's column. The window's walk ends on the plane it
# last crossed, into a cell it did not test: the far walk may start
# inside a block, and names the face it came in through by that plane
# (ax: 2 y, 1 x, 0 z), a top where the ray came down onto it
def run_far(fuel: Nat, w: Array<U32>, +fw: U32, +ox: F32, +oy: F32, +oz: F32, +dx: F32, +dy: F32, +dz: F32, +t0: F32, +end: F32, +on: Bool, tr: Water.Trace) -> Array<U32> & Far:
  +t = (t0 + 0.001 : F32)
  +bx = Util.u2f((U32.shrn(fw, 8n) + 256 : U32))
  +bz = Util.u2f(((fw .&. 255) + 256 : U32))
  +fox = (ox + 64.0 + bx : F32)
  +foz = (oz + 64.0 + bz : F32)
  +cx = F32.floor((fox + dx * (t + 0.002) : F32))
  +cz = F32.floor((foz + dz * (t + 0.002) : F32))
  +px1 = Bool.pick(F32, (dx > 0.0 : F32), 1.0, 0.0)
  +pz1 = Bool.pick(F32, (dz > 0.0 : F32), 1.0, 0.0)
  +ix = (1.0 / Bool.pick(F32, (dx > 0.0 : F32), F32.max(dx, 0.00001), F32.min(dx, (0.0 - 0.00001 : F32))) : F32)
  +iz = (1.0 / Bool.pick(F32, (dz > 0.0 : F32), F32.max(dz, 0.00001), F32.min(dz, (0.0 - 0.00001 : F32))) : F32)
  +iy = (1.0 / Bool.pick(F32, (dy > 0.0 : F32), F32.max(dy, 0.00001), F32.min(dy, (0.0 - 0.00001 : F32))) : F32)
  +last = F32.min(F32.min(end, ((Bool.pick(F32, (dy > 0.0 : F32), 32.0, 0.0) - oy) * iy : F32)),
    F32.min(((256.0 * px1 + bx - fox) * ix - 0.001 : F32), ((256.0 * pz1 + bz - foz) * iz - 0.001 : F32)))
  +ex = off_grid((fox + dx * t0 : F32))
  +ey = off_grid((oy + dy * t0 : F32))
  +ez = off_grid((foz + dz * t0 : F32))
  far(fuel, (t < last : F32) && inside(256.0, (cx - bx : F32), (cz - bz : F32)), fox, foz, dx, dz, ix, iz, px1, pz1, oy, dy, iy, last, t, on, tr,
      Bool.pick(U32, (ey < F32.min(ex, ez) : F32), 2, Bool.pick(U32, (ex < ez : F32), 1, 3)), 0, 0, cx, cz, far_read(w, cx, cz))

# ---------- a face ----------
# The hit point p = o + d t lies on a face of the block h; the cell before
# the face, c, is air: the floor of p, except along the face's axis, where
# p sits on the boundary and c is the side the ray came from, h the other.
# u runs along z on an x face and along x otherwise, w along z on a y face
# and along y otherwise; the face's tone is 0.8 on x, 1.0 on top, 0.7 on
# z; da is the ray's step along the face's axis, so the face looks at the
# sun when the ray came against the sun's (`facing`).
type Face is Data:
  Face{px: F32, py: F32, pz: F32, ax: Bool, ay: Bool, hx: F32, hy: F32, hz: F32, cx: F32, cy: F32, cz: F32, da: F32, u: F32, wf: F32, tone: F32}

def face(+axis: U32, +ox: F32, +oy: F32, +oz: F32, +dx: F32, +dy: F32, +dz: F32, +t: F32) -> Face:
  +px = (ox + dx * t : F32)
  +py = (oy + dy * t : F32)
  +pz = (oz + dz * t : F32)
  +ax = U32.is_eq(axis, 0)
  +ay = U32.is_eq(axis, 1)
  +az = U32.is_eq(axis, 2)
  +bx = F32.floor((px + 0.5 : F32))
  +by = F32.floor((py + 0.5 : F32))
  +bz = F32.floor((pz + 0.5 : F32))
  +cx = Bool.pick(F32, ax, Bool.pick(F32, (dx > 0.0 : F32), (bx - 1.0 : F32), bx), F32.floor(px))
  +cy = Bool.pick(F32, ay, Bool.pick(F32, (dy > 0.0 : F32), (by - 1.0 : F32), by), F32.floor(py))
  +cz = Bool.pick(F32, az, Bool.pick(F32, (dz > 0.0 : F32), (bz - 1.0 : F32), bz), F32.floor(pz))
  Face{px, py, pz, ax, ay,
       Bool.pick(F32, ax, Bool.pick(F32, (dx > 0.0 : F32), bx, (bx - 1.0 : F32)), cx),
       Bool.pick(F32, ay, Bool.pick(F32, (dy > 0.0 : F32), by, (by - 1.0 : F32)), cy),
       Bool.pick(F32, az, Bool.pick(F32, (dz > 0.0 : F32), bz, (bz - 1.0 : F32)), cz),
       cx, cy, cz, Bool.pick(F32, ax, dx, Bool.pick(F32, ay, dy, dz)),
       Bool.pick(F32, ax, pz, px), Bool.pick(F32, ay, pz, py), Bool.pick(F32, ax, 0.8, Bool.pick(F32, ay, 1.0, 0.7))}

# the cosine of the body's angle to the face's normal (l, the sun or the
# moon, Sky.side), 0 for a face turned from it or with it under the horizon
def facing(+da: F32, +ax: Bool, +ay: Bool, +lx: F32, +ly: F32, +lz: F32) -> F32:
  +l = Bool.pick(F32, ax, lx, Bool.pick(F32, ay, ly, lz))
  Bool.pick(F32, (ly > 0.0 : F32) && ((da * l : F32) < 0.0 : F32), Util.absf(l), 0.0)

# the word holding the type of the block h: one read through the handle
def type_word(w: Array<U32>, +base: U32, +hx: F32, +hy: F32, +hz: F32) -> Array<U32> & U32:
  Array.get(U32, w, (World.col_at(base, Util.f2u(hx), Util.f2u(hz)) + 1 + Util.f2u(hy) / 8 : U32))

# A block of the far map (distant) is shaded as the window's are: its
# type from its column's word (World.far_type), its occlusion's cells
# and its shadow's walk read from the far map, in the window's
# coordinates plus 64 and the corner's remainders (fm, Cam.far). A far
# cell is solid under its column's solid top (World.far_solid_top) and in
# its canopy.
def far_solid(+y: F32, +word: U32) -> Bool:
  (y < Util.u2f(World.far_solid_top(word)) : F32)
    || ((y >= Util.u2f(World.field(word, 10n)) : F32) && (y < Util.u2f(World.field(word, 15n)) : F32))

def solid_word(+far: Bool, +y: F32, r: Array<U32> & U32) -> Array<U32> & Bool:
  (w, +word) = r
  (w, Bool.pick(Bool, far, far_solid(y, word), (y >= 0.0 : F32) && (y < 32.0 : F32) && Util.on(word, U32.shln(1, U32.to_nat(Util.f2u(y))))))

# a cell past the window's side is the far map's, for a block near it too
def solid_in(distant: Bool, w: Array<U32>, +base: U32, +fm: U32, +x: F32, +y: F32, +z: F32) -> Array<U32> & Bool:
  +far = distant || Bool.not(inside(128.0, x, z))
  solid_word(far, y, Array.get(U32, w, Bool.pick(U32, far,
    World.far_at(Util.f2u((x + 320.0 + Util.u2f((fm / 256 : U32)) : F32)), Util.f2u((z + 320.0 + Util.u2f((fm % 256 : U32)) : F32))),
    World.col_at(base, Util.f2u(x), Util.f2u(z)))))

# the word that holds the block's type: the window's, or the far column's own
def type_fin(+distant: Bool, +word: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (w, own) = r
  (w, Bool.pick(U32, distant, word, own))

def type_of(+distant: Bool, w: Array<U32>, +base: U32, +word: U32, +hx: F32, +hy: F32, +hz: F32) -> Array<U32> & U32:
  type_fin(distant, word, type_word(w, base, hx, hy, hz))

# the shadow: a glance over 23 cells towards the sun from a hair before the
# face, the far walk for a far block and past the window's side, to where
# the glance surely reaches (reach_of 21); a face turned away from the sun
# is in shadow without a walk, and with the shadow flag off every face is
# lit
def far_shadow(r: Array<U32> & Far) -> Array<U32> & Bool:
  (w, fr) = r
  Far{hit, word, t, tr} = fr
  (w, (hit > 0 : U32))

def shadow_past(past: Bool, shut: Bool, w: Array<U32>, +fm: U32, +ox: F32, +oy: F32, +oz: F32, +lx: F32, +ly: F32, +lz: F32, +t0: F32, +end: F32) -> Array<U32> & Bool:
  match past:
    case False{}:
      (w, shut)
    case True{}:
      far_shadow(run_far(24n, w, fm, ox, oy, oz, lx, ly, lz, t0, end, False{}, Water.Trace{0.0, 0.0}))

# a glance that met nothing goes on over the far map where its reach lies
# past the window's side, and a far block's starts there
def shadow_fin(+distant: Bool, +fm: U32, +ox: F32, +oy: F32, +oz: F32, +lx: F32, +ly: F32, +lz: F32, r: Array<U32> & Bool) -> Array<U32> & Bool:
  (w, +shut) = r
  +t = reach_of(21.0, lx, ly, lz)
  shadow_past(Bool.not(shut) && (distant || Bool.not(inside(128.0, (ox + lx * t : F32), (oz + lz * t : F32)))), shut, w, fm, ox, oy, oz, lx, ly, lz,
    Bool.pick(F32, distant, 0.0, window_exit(ox, oz, lx, lz)), t)

def glance_near(distant: Bool, w: Array<U32>, +base: U32, +ox: F32, +oy: F32, +oz: F32, +lx: F32, +ly: F32, +lz: F32, +open: U32, +wind: U32) -> Array<U32> & Bool:
  match distant:
    case False{}:
      run_glance(23.0, w, base, ox, oy, oz, lx, ly, lz, open, wind)
    case True{}:
      (w, False{})

def shadow_if(on: Bool, sunny: Bool, +distant: Bool, w: Array<U32>, +base: U32, +fm: U32,
              +ox: F32, +oy: F32, +oz: F32, +lx: F32, +ly: F32, +lz: F32, +open: U32, +wind: U32) -> Array<U32> & Bool:
  match on:
    case False{}:
      (w, False{})
    case True{}:
      match sunny:
        case False{}:
          (w, True{})
        case True{}:
          shadow_fin(distant, fm, ox, oy, oz, lx, ly, lz, glance_near(distant, w, base, ox, oy, oz, lx, ly, lz, open, wind))

# The eight cells around c along the face, one read each, as bits of m:
# 1 +u, 2 -u, 4 +w, 8 -w, 16 +u+w, 32 -u+w, 64 +u-w, 128 -u-w, the cell
# of bit i being c + su(i) u + sw(i) w. A vertex of the face is lit by its
# two sides and its corner: 3 steps of light, none when both sides are
# solid; the face blends its four vertices.
def su(+i: U32) -> F32:
  Bool.pick(F32, (i < 2 : U32) || (i >= 4 : U32), Bool.pick(F32, U32.is_eq((i % 2 : U32), 0), 1.0, (0.0 - 1.0 : F32)), 0.0)

def sw(+i: U32) -> F32:
  Bool.pick(F32, (i < 2 : U32), 0.0, Bool.pick(F32, U32.is_eq(i, 2) || U32.is_eq(i, 4) || U32.is_eq(i, 5), 1.0, (0.0 - 1.0 : F32)))

def vao(+s1: Bool, +s2: Bool, c: Bool) -> F32:
  +n = (Bool.pick(U32, s1, 1, 0) + Bool.pick(U32, s2, 1, 0) + Bool.pick(U32, c, 1, 0) : U32)
  Bool.pick(F32, s1 && s2, 0.4, (1.0 - 0.2 * Util.u2f(n) : F32))

# The placed torches' light (World.light_at): the level of the cell
# before a face and of the eight around it, in the order of the
# occlusion's bits; a vertex takes the mean of its open cells, the
# corner's unless both sides close it, and the face blends its four as
# the occlusion does. A cell outside the window holds none. The levels
# read are nibbles of a word, from o along u and e: the eight around it
# after o + u, or the four from o (four) at a point.
def level_fin(+in: Bool, +y: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (w, +word) = r
  (w, Bool.pick(U32, in, World.nib_get(word, y), 0))

def level_at(w: Array<U32>, +base: U32, +x: F32, +y: F32, +z: F32) -> Array<U32> & U32:
  +yi = U32.min(Util.f2u(y), 31)
  level_fin(World.inside(x, y, z), yi, Array.get(U32, w, (World.light_at(World.col_at(base, Util.f2u(x), Util.f2u(z))) + yi / 8 : U32)))

def levels(n: Nat, +four: Bool, +base: U32, +acc: U32, +i: U32, +ox: F32, +oy: F32, +oz: F32, +ux: F32, +uy: F32, +uz: F32, +ex: F32, +ey: F32, +ez: F32,
           r: Array<U32> & U32) -> Array<U32> & U32:
  match n:
    case 0n:
      (w, +l) = r
      (w, (acc + U32.shln(l, World.nib_shift(i)) : U32))
    case 1n+k:
      (w, +l) = r
      +j = (i + 1 : U32)
      +a = Bool.pick(F32, four, Util.u2f((j % 2 : U32)), su(j))
      +b = Bool.pick(F32, four, Util.u2f((j / 2 : U32)), sw(j))
      levels(k, four, base, (acc + U32.shln(l, World.nib_shift(i)) : U32), j, ox, oy, oz, ux, uy, uz, ex, ey, ez,
        level_at(w, base, (ox + a * ux + b * ex : F32), (oy + a * uy + b * ey : F32), (oz + a * uz + b * ez : F32)))

def vertex(+lc: U32, +ls: U32, +a: U32, +b: U32, +c: U32, +sa: Bool, +sb: Bool, +sc: Bool) -> F32:
  +corner = Bool.not(sc || (sa && sb))
  (Util.u2f((lc + World.nib_get(ls, a) + World.nib_get(ls, b) + Bool.pick(U32, corner, World.nib_get(ls, c), 0) : U32))
    / Util.u2f((1 + Bool.pick(U32, sa, 0, 1) + Bool.pick(U32, sb, 0, 1) + Bool.pick(U32, corner, 1, 0) : U32)) : F32)

def glow_fin(+lc: U32, +m8: U32, +fu: F32, +fw: F32, r: Array<U32> & U32) -> Array<U32> & F32:
  (w, +ls) = r
  +pp = vertex(lc, ls, 0, 2, 4, Util.on(m8, 1), Util.on(m8, 4), Util.on(m8, 16))
  +mp = vertex(lc, ls, 1, 2, 5, Util.on(m8, 2), Util.on(m8, 4), Util.on(m8, 32))
  +pm = vertex(lc, ls, 0, 3, 6, Util.on(m8, 1), Util.on(m8, 8), Util.on(m8, 64))
  +mm = vertex(lc, ls, 1, 3, 7, Util.on(m8, 2), Util.on(m8, 8), Util.on(m8, 128))
  (w, Torch.glow(((mm * (1.0 - fu) + pm * fu) * (1.0 - fw) + (mp * (1.0 - fu) + pp * fu) * fw : F32)))

# a cell before the face at level 0 has none over 1 around it: no light
def glow_lit(lit: Bool, w: Array<U32>, +base: U32, +lc: U32, +m8: U32, +fu: F32, +fw: F32,
             +ox: F32, +oy: F32, +oz: F32, +ux: F32, +uy: F32, +uz: F32, +ex: F32, +ey: F32, +ez: F32) -> Array<U32> & F32:
  match lit:
    case False{}:
      (w, 0.0)
    case True{}:
      glow_fin(lc, m8, fu, fw, levels(7n, False{}, base, 0, 0, ox, oy, oz, ux, uy, uz, ex, ey, ez, level_at(w, base, (ox + ux : F32), (oy + uy : F32), (oz + uz : F32))))

def glow_read(+on: Bool, +base: U32, +m8: U32, +fu: F32, +fw: F32,
              +ox: F32, +oy: F32, +oz: F32, +ux: F32, +uy: F32, +uz: F32, +ex: F32, +ey: F32, +ez: F32, r: Array<U32> & U32) -> Array<U32> & F32:
  (w, +lc) = r
  glow_lit(on && (lc > 0 : U32), w, base, lc, m8, fu, fw, ox, oy, oz, ux, uy, uz, ex, ey, ez)

# The same light at a point, the meadow's blades or the water's top: its
# cell's level says whether to read the four cells whose centres are
# around it, blended as the face's vertices are.
def quad_fin(+fx: F32, +fz: F32, r: Array<U32> & U32) -> Array<U32> & F32:
  (w, +ls) = r
  (w, Torch.glow(((Util.u2f(World.nib_get(ls, 0)) * (1.0 - fx) + Util.u2f(World.nib_get(ls, 1)) * fx) * (1.0 - fz)
    + (Util.u2f(World.nib_get(ls, 2)) * (1.0 - fx) + Util.u2f(World.nib_get(ls, 3)) * fx) * fz : F32)))

def glow_quad(lit: Bool, w: Array<U32>, +base: U32, +x: F32, +y: F32, +z: F32) -> Array<U32> & F32:
  match lit:
    case False{}:
      (w, 0.0)
    case True{}:
      +bx = F32.floor((x - 0.5 : F32))
      +bz = F32.floor((z - 0.5 : F32))
      quad_fin((x - 0.5 - bx : F32), (z - 0.5 - bz : F32), levels(3n, True{}, base, 0, 0, bx, y, bz, 1.0, 0.0, 0.0, 0.0, 0.0, 1.0, level_at(w, base, bx, y, bz)))

def glow_gate(+base: U32, +x: F32, +y: F32, +z: F32, r: Array<U32> & U32) -> Array<U32> & F32:
  (w, +l) = r
  glow_quad((l > 0 : U32), w, base, x, y, z)

def glow_at(on: Bool, w: Array<U32>, +base: U32, +x: F32, +y: F32, +z: F32) -> Array<U32> & F32:
  match on:
    case False{}:
      (w, 0.0)
    case True{}:
      glow_gate(base, x, y, z, level_at(w, base, x, y, z))

# the colour under the sun a, the hand's torch (lamp) and the placed
# ones' g, which unit weighs as the day leaves it over the day's level
def lit_fin(held: Bool, +v: U32, +col: U32, +f: F32, +a: F32, +tint: Sky.Tint, +ao: F32, +lamp: F32, +unit: F32, r: Array<U32> & F32) -> Array<U32> & U32:
  (w, +g) = r
  (w, Util.mix(Torch.lit(held || (g > 0.0 : F32), col, a, tint, (ao * F32.max(lamp, (g * unit : F32)) : F32)), v, f))

def ao_fin(held: Bool, +v: U32, +col: U32, +f: F32, +sun: F32, +tint: Sky.Tint, +lamp: F32, +unit: F32, +base: U32, +m: U32, +fu: F32, +fw: F32,
           +ox: F32, +oy: F32, +oz: F32, +ux: F32, +uy: F32, +uz: F32, +ex: F32, +ey: F32, +ez: F32, r: Array<U32> & Bool) -> Array<U32> & U32:
  (w, s) = r
  +m8 = Bool.pick(U32, s, (m .|. 128 : U32), m)
  +pp = vao(Util.on(m8, 1), Util.on(m8, 4), Util.on(m8, 16))
  +mp = vao(Util.on(m8, 2), Util.on(m8, 4), Util.on(m8, 32))
  +pm = vao(Util.on(m8, 1), Util.on(m8, 8), Util.on(m8, 64))
  +mm = vao(Util.on(m8, 2), Util.on(m8, 8), Util.on(m8, 128))
  +ao = ((mm * (1.0 - fu) + pm * fu) * (1.0 - fw) + (mp * (1.0 - fu) + pp * fu) * fw : F32)
  lit_fin(held, v, col, f, (ao * sun : F32), tint, ao, lamp, unit,
    glow_read(Torch.lights(base), base, m8, fu, fw, ox, oy, oz, ux, uy, uz, ex, ey, ez, level_at(w, base, ox, oy, oz)))

def ao(n: Nat, +distant: Bool, +v: U32, +col: U32, +f: F32, +sun: F32, +tint: Sky.Tint, +lamp: F32, +unit: F32, +base: U32, +fm: U32, +m: U32, +bit: U32, +i: U32,
       +ox: F32, +oy: F32, +oz: F32, +ux: F32, +uy: F32, +uz: F32, +ex: F32, +ey: F32, +ez: F32, +fu: F32, +fw: F32,
       r: Array<U32> & Bool) -> Array<U32> & U32:
  match n:
    case 0n:
      ao_fin(Torch.held(base), v, col, f, sun, tint, lamp, unit, base, m, fu, fw, ox, oy, oz, ux, uy, uz, ex, ey, ez, r)
    case 1n+k:
      (w, s) = r
      +j = (i + 1 : U32)
      +sj = su(j)
      +wj = sw(j)
      ao(k, distant, v, col, f, sun, tint, lamp, unit, base, fm, Bool.pick(U32, s, (m .|. bit : U32), m), (bit * 2 : U32), j, ox, oy, oz, ux, uy, uz, ex, ey, ez, fu, fw,
         solid_in(distant, w, base, fm, (ox + sj * ux + wj * ex : F32), (oy + sj * uy + wj * ey : F32), (oz + sj * uz + wj * ez : F32)))

# after the sun: the first neighbour read, or none with the occlusion off;
# the sun the face takes and the light's colour from it (hue, bit 17)
def after_sun(+distant: Bool, +v: U32, +col: U32, +f: F32, +base: U32, +fm: U32, +ox: F32, +oy: F32, +oz: F32,
              +ux: F32, +uy: F32, +uz: F32, +ex: F32, +ey: F32, +ez: F32, +fu: F32, +fw: F32,
              +hue: Bool, +ndl: F32, +ly: F32, +lamp: F32, +unit: F32, aon: Bool, r: Array<U32> & F32) -> Array<U32> & U32:
  match aon:
    case True{}:
      (w, lit) = r
      +sun = Sky.sunned(hue, lit, ndl)
      ao(7n, distant, v, col, f, sun, Sky.light(hue, sun, ly), lamp, unit, base, fm, 0, 1, 0, ox, oy, oz, ux, uy, uz, ex, ey, ez, fu, fw,
         solid_in(distant, w, base, fm, (ox + ux : F32), (oy + uy : F32), (oz + uz : F32)))
    case False{}:
      (w, lit) = r
      +sun = Sky.sunned(hue, lit, ndl)
      ao_fin(Torch.held(base), v, col, f, sun, Sky.light(hue, sun, ly), lamp, unit, base, 0, fu, fw, ox, oy, oz, ux, uy, uz, ex, ey, ez, (w, False{}))

def tex_if(on: Bool, +u: F32, +wf: F32) -> F32:
  match on:
    case True{}:
      texture(u, wf)
    case False{}:
      1.0

# ---------- the mirror: the world seen in the water's top ----------
# A glance from where the ray met the water or a puddle, along its
# mirrored direction, 32 steps. What it meets gets the block's colour, its
# texture and its face's tone, with no occlusion and no shadow ray:
# ripples and fog blur the rest, and it fades into the sky towards the end
# of the walk's reach. Only a pixel that shows a water top or a puddle
# pays for it. The mirror shows the world where its ray met a block,
# fogged into the sky behind it, and that sky alone where it met none: the
# same arithmetic as before the world was in it, so a miss is the same
# byte.

# a block's colour, lit by tone and textured by tex, but for a grass top
# with the meadow on: the meadow seen from afar at (x, z), t from the eye
def meadow_top(meadow: Bool, +fm: U32, +x: F32, +z: F32, +t: F32, +c: U32, +tone: F32, +tex: F32) -> U32:
  match meadow:
    case True{}:
      Util.dim(Grass.afar(fm, x, z, t), tone)
    case False{}:
      Util.dim(c, (tone * tex : F32))

# The meadow the ray passed from its rim (Ray) to what it met
# (src/grass.bend), lit where it met the blades or else the floor under
# them: in the sun or the shadow of what stands between, fogged and wet
# as there, the fog seen from the eye at height eye; a torch in hand lights
# them as it lights a face it meets square, and the placed ones' g.
def rim_lit(+base: U32, +fw: U32, +ck: Clouds.Now, +fl: U32, +eye: F32, +ox: F32, +oy: F32, +oz: F32, +dx: F32, +dy: F32, +dz: F32, +v: U32,
            +lx: F32, +ly: F32, +lz: F32, +c: U32, +at: F32, +g: F32, lw: Grass.Meadow, r: Array<U32> & F32) -> Array<U32> & U32:
  (w, +sun) = r
  +sg = Sky.side(Sky.moon_on(fl), ly)
  +level = Sky.level(Sky.moon_on(fl), ly)
  (w, Grass.over(c, v, Sky.fog(fl, at, eye, (oy + dy * at : F32)), sun,
    Torch.lamp(Torch.held(base) || (g > 0.0 : F32), Sky.light(Util.on(fl, 131072), sun, ly),
      (F32.max(Torch.over(Torch.held(base), Clouds.clock(ck), at, 1.0, (level * 0.8 : F32)), (g / (level * 0.8) : F32)) * Torch.night(ly) : F32)), level,
    Wet.wetness(Util.on(fl, 1024), ck), Grass.dryness(fw, (ox + dx * at : F32), (oz + dz * at : F32)), dx, dy, dz, (sg * lx : F32), (sg * ly : F32), (sg * lz : F32), lw))

def rim_shade(+base: U32, +fw: U32, +ck: Clouds.Now, +fl: U32, +eye: F32, +ox: F32, +oy: F32, +oz: F32, +dx: F32, +dy: F32, +dz: F32, +v: U32,
              +lx: F32, +ly: F32, +lz: F32, +c: U32, +at: F32, lw: Grass.Meadow, r: Array<U32> & F32) -> Array<U32> & U32:
  (w, +g) = r
  +sg = Sky.side(Sky.moon_on(fl), ly)
  rim_lit(base, fw, ck, fl, eye, ox, oy, oz, dx, dy, dz, v, lx, ly, lz, c, at, g, lw,
    Clouds.shade(Util.on(fl, 256), fw, ck, (ox + dx * at : F32), (oy + dy * at : F32), (oz + dz * at : F32), (sg * lx : F32), (sg * ly : F32), (sg * lz : F32),
      shadow_if(Util.on(fl, 1), ((sg * ly : F32) > 0.0 : F32), False{}, w, base, fw, (ox + dx * at : F32), (oy + dy * at : F32), (oz + dz * at : F32), (sg * lx : F32), (sg * ly : F32), (sg * lz : F32), sun_gaps(fl), wind_of(fl, ck))))

def rim_seen(seen: Bool, +base: U32, +fw: U32, +ck: Clouds.Now, +fl: U32, +eye: F32, +ox: F32, +oy: F32, +oz: F32, +dx: F32, +dy: F32, +dz: F32, +v: U32,
             +lx: F32, +ly: F32, +lz: F32, +c: U32, +at: F32, lw: Grass.Meadow, w: Array<U32>) -> Array<U32> & U32:
  match seen:
    case False{}:
      (w, c)
    case True{}:
      rim_shade(base, fw, ck, fl, eye, ox, oy, oz, dx, dy, dz, v, lx, ly, lz, c, at, lw,
        glow_at(Torch.lights(base), w, base, (ox + dx * at : F32), (oy + dy * at : F32), (oz + dz * at : F32)))

# the word the image lays the sun's shafts over the pixel from (Shafts.air),
# at spot in the array, none for a mirror's ray (0)
def aired(on: Bool, +spot: U32, +air: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  match on:
    case False{}:
      r
    case True{}:
      (w, c) = r
      (Array.set(U32, w, spot, air), c)

# how much of the pixel shows what the ray met, at reach, through the
# blades at the distance at
def air_of(+spot: U32, +oy: F32, +dx: F32, +dy: F32, +dz: F32, +lx: F32, +ly: F32, +lz: F32, +tr: F32, +reach: F32, +at: F32, r: Array<U32> & U32) -> Array<U32> & U32:
  aired((spot > 0 : U32), spot,
    Shafts.air((Sky.side(True{}, ly) * (dx * lx + dy * ly + dz * lz) : F32), tr, F32.min(reach, Shafts.open_air(oy, dy)), at), r)

def rim_met(+base: U32, +fw: U32, +ck: Clouds.Now, +fl: U32, +eye: F32, +ox: F32, +oy: F32, +oz: F32, +dx: F32, +dy: F32, +dz: F32, +v: U32,
            +lx: F32, +ly: F32, +lz: F32, +c: U32, +t1: F32, +spot: U32, +reach: F32, r: Array<U32> & Grass.Meadow) -> Array<U32> & U32:
  (w, lw) = r
  Grass.Meadow{+tr, +n, +lit, +s, +head, +heart, +t, +hue, +low} = lw
  +at = ((t + 0.001 * t1) / (n + 0.001) : F32)
  air_of(spot, oy, dx, dy, dz, lx, ly, lz, tr, reach, at,
    rim_seen((tr < 0.999 : F32) || (low > 0.0 : F32), base, fw, ck, fl, eye, ox, oy, oz, dx, dy, dz, v, lx, ly, lz, c, at,
      Grass.Meadow{tr, n, lit, s, head, heart, t, hue, low}, w))

# the meadow over what the ray met (where on)
def rimmed(on: Bool, +base: U32, +fw: U32, +ck: Clouds.Now, +fl: U32, +eye: F32, +ox: F32, +oy: F32, +oz: F32, +dx: F32, +dy: F32, +dz: F32,
           +rim: F32, +t1: F32, +v: U32, +lx: F32, +ly: F32, +lz: F32, +spot: U32, +reach: F32, r: Array<U32> & U32) -> Array<U32> & U32:
  match on:
    case False{}:
      air_of(spot, oy, dx, dy, dz, lx, ly, lz, 1.0, reach, reach, r)
    case True{}:
      (w, +c) = r
      +wet = Wet.wetness(Util.on(fl, 1024), ck)
      rim_met(base, fw, ck, fl, eye, ox, oy, oz, dx, dy, dz, v, lx, ly, lz, c, t1, spot, reach,
        Grass.march(Util.on(fl, 1024), w, base, fw, Clouds.clock(ck), wet, ox, oy, oz, dx, dy, dz, rim, t1))

# the block the mirror's ray met: its type's colour, the texture (a grass
# top the meadow seen from afar), the face's tone, darker when the face
# is turned from the sun, and the placed torches' light, flat, from the
# cell before the face; over far water the ray walks the far map, to the
# walk's reach
def glance_lit(lit: Bool, +top: Bool, +fm: U32, +x: F32, +z: F32, +t: F32, +c: U32, +tone: F32, +sun: F32, +tex: F32, +tint: Sky.Tint, +k: F32) -> U32:
  match lit:
    case False{}:
      Sky.tinted(meadow_top(top, fm, x, z, t, c, (tone * sun : F32), tex), tint)
    case True{}:
      Torch.lit(True{}, meadow_top(top, fm, x, z, t, c, tone, tex), sun, tint, k)

def glance_typed(+distant: Bool, +sky: U32, +fl: U32, +fm: U32, +hy: U32, +side: Bool, +yf: F32, +u: F32, +wf: F32, +x: F32, +z: F32, +t: F32,
                 +tone: F32, +sun: F32, +tint: Sky.Tint, +g: F32, +unit: F32, +f: F32, r: Array<U32> & U32) -> Array<U32> & U32:
  (w, +word) = r
  +what = Bool.pick(U32, distant, World.far_type(word, hy), World.nib_get(word, hy))
  (w, Util.mix(glance_lit((g > 0.0 : F32), Util.on(fl, 2048) && U32.is_eq(what, 0) && Bool.not(side), fm, x, z, t, blockcol(what, side, yf), tone, sun,
    tex_if(Util.on(fl, 4), u, wf), tint, (g * unit : F32)), sky, f))

def glance_fin(+distant: Bool, +word: U32, +sky: U32, +fl: U32, +base: U32, +fm: U32, +hx: F32, +hy: F32, +hz: F32, +py: F32, +side: Bool, +u: F32, +wf: F32,
               +px: F32, +pz: F32, +t: F32, +tone: F32, +sun: F32, +tint: Sky.Tint, +unit: F32, +f: F32, r: Array<U32> & U32) -> Array<U32> & U32:
  (w, +lc) = r
  glance_typed(distant, sky, fl, fm, Util.f2u(hy), side, Util.fracf(py), u, wf, px, pz, t, tone, sun, tint,
    Bool.pick(F32, Torch.lights(base) && (lc > 0 : U32), Torch.glow(Util.u2f(lc)), 0.0), unit, f, type_of(distant, w, base, word, hx, hy, hz))

def glance_face(+distant: Bool, +word: U32, +sky: U32, +fl: U32, +base: U32, +fm: U32, +dx: F32, +dy: F32, +dz: F32,
                +far: F32, +eye: F32, +lx: F32, +ly: F32, +lz: F32, +t: F32, w: Array<U32>, fc: Face) -> Array<U32> & U32:
  Face{+px, +py, +pz, +ax, +ay, +hx, +hy, +hz, +cx, +cy, +cz, +da, u, wf, +tone} = fc
  +sg = Sky.side(Sky.moon_on(fl), ly)
  +ndl = facing(da, ax, ay, (sg * lx : F32), (sg * ly : F32), (sg * lz : F32))
  +sun = Sky.sunned(Util.on(fl, 131072), Bool.pick(F32, (ndl <= 0.0 : F32), 0.6, 1.0), ndl)
  +level = Sky.level(Sky.moon_on(fl), ly)
  glance_fin(distant, word, sky, fl, base, fm, hx, hy, hz, py, Bool.not(ay), u, wf, px, pz, t, (tone * level : F32), sun, Sky.light(Util.on(fl, 131072), sun, ly), (Torch.night(ly) / level : F32),
    F32.max(Sky.fog(fl, t, eye, py), Water.reach((t - far : F32), dx, dy, dz)), level_at(w, base, cx, cy, cz))

# a torch the walk met at p: its look there, in the fog f towards the
# colour v; its flame flickers at a phase of its column's slot, which the
# window's moves keep
def torch_seen(+base: U32, +ck: Clouds.Now, +v: U32, +f: F32, +px: F32, +py: F32, +pz: F32, +dx: F32, +dy: F32, +dz: F32) -> U32:
  Util.mix(Torch.look((Clouds.clock(ck) + World.col_at(base, Util.f2u(px), Util.f2u(pz)) * 61 : U32), px, py, pz, dx, dy, dz), v, f)

def torch_or(torch: Bool, +base: U32, +ck: Clouds.Now, +v: U32, +f: F32, +ox: F32, +oy: F32, +oz: F32, +dx: F32, +dy: F32, +dz: F32, +t: F32, r: Array<U32> & U32) -> Array<U32> & U32:
  match torch:
    case False{}:
      r
    case True{}:
      (w, c) = r
      (w, torch_seen(base, ck, v, f, (ox + dx * t : F32), (oy + dy * t : F32), (oz + dz * t : F32), dx, dy, dz))

def glance_look(got: Bool, +distant: Bool, +word: U32, +sky: U32, +fl: U32, +base: U32, +fm: U32,
                +ox: F32, +oy: F32, +oz: F32, +dx: F32, +dy: F32, +dz: F32,
                +far: F32, +eye: F32, +lx: F32, +ly: F32, +lz: F32, +c: U32, +t: F32, w: Array<U32>) -> Array<U32> & U32:
  match got:
    case False{}:
      (w, sky)
    case True{}:
      glance_face(distant, word, sky, fl, base, fm, dx, dy, dz, far, eye, lx, ly, lz, t, w, face((c - 1 : U32), ox, oy, oz, dx, dy, dz, t))

# what a walk met, in the window or over the far map (distant): the hit's
# face as the hit word has it, the far column's word, the distance
type Met is Data:
  Met{distant: Bool, word: U32, hit: U32, t: F32, water: Water.Trace}

def far_met(r: Array<U32> & Far) -> Array<U32> & Met:
  (w, fr) = r
  Far{hit, word, t, tr} = fr
  (w, Met{True{}, word, hit, t, tr})

# The mirror's ray: the eye's own seen in the water, from the eye's image
# o under it, walked from the surface on, far along it, so its distances
# are the eye's and the meadow, the fog and a pixel's width read them as
# the eye's ray's. Past the window's side the far walk takes it on (from
# t0), and over far water from the surface.
def glance_past(past: Bool, +fm: U32, +ox: F32, +oy: F32, +oz: F32, +dx: F32, +dy: F32, +dz: F32, +far: F32, +t0: F32, +c: U32, +t: F32, w: Array<U32>) -> Array<U32> & Met:
  match past:
    case False{}:
      (w, Met{False{}, 0, c, t, Water.Trace{0.0, 0.0}})
    case True{}:
      far_met(run_far(32n, w, fm, ox, oy, oz, dx, dy, dz, t0, (far + reach_of(28.0, dx, dy, dz) : F32), False{}, Water.Trace{0.0, 0.0}))

def mirror_met(+torch: Bool, +sky: U32, +fl: U32, +base: U32, +fm: U32, +ck: Clouds.Now,
               +ox: F32, +oy: F32, +oz: F32, +dx: F32, +dy: F32, +dz: F32,
               +far: F32, +eye: F32, +lx: F32, +ly: F32, +lz: F32, r: Array<U32> & Met) -> Array<U32> & U32:
  (w, m) = r
  Met{+distant, +word, +hit, +t, tr} = m
  torch_or(torch, base, ck, sky, F32.max(Sky.fog(fl, t, eye, (oy + dy * t : F32)), Water.reach((t - far : F32), dx, dy, dz)), ox, oy, oz, dx, dy, dz, t,
    glance_look((hit > 0 : U32) && Bool.not(torch), distant, word, sky, fl, base, fm, ox, oy, oz, dx, dy, dz, far, eye, lx, ly, lz, hit, t, w))

# the mirror's walk: what it met, and the meadow it passed over (bit 16),
# without the blades' shadows or the shafts in the air
def mirror_open(+distant: Bool, +sky: U32, +fl: U32, +base: U32, +fm: U32, +ck: Clouds.Now,
                +ox: F32, +oy: F32, +oz: F32, +dx: F32, +dy: F32, +dz: F32,
                +far: F32, +eye: F32, +lx: F32, +ly: F32, +lz: F32, r: Array<U32> & Ray) -> Array<U32> & U32:
  (w, ray) = r
  Ray{+code, +t, +rim, +rim_end, tr} = ray
  +c = (code % 4 : U32)
  rimmed(Util.on(fl, 2048) && Util.on(fl, 65536) && (rim >= 0.0 : F32), (base .&. 3221225471 : U32), fm, ck, (fl .&. 4294967294 : U32), eye, ox, oy, oz, dx, dy, dz,
    rim, F32.min(t, rim_end), sky, lx, ly, lz, 0, 0.0,
    mirror_met(Util.on(code, 1024), sky, fl, base, fm, ck, ox, oy, oz, dx, dy, dz, far, eye, lx, ly, lz,
      glance_past((c < 1 : U32) && (distant || Bool.not(inside(128.0, (ox + dx * t : F32), (oz + dz * t : F32)))), fm, ox, oy, oz, dx, dy, dz, far,
        (far + Bool.pick(F32, distant, 0.0, window_exit((ox + dx * far : F32), (oz + dz * far : F32), dx, dz)) : F32), c, t, w)))

# over far water the window has nothing to walk
def mirror_near(distant: Bool, w: Array<U32>, +base: U32, +fl: U32, +ck: Clouds.Now, +px: F32, +py: F32, +pz: F32, +rx: F32, +ry: F32, +rz: F32, +far: F32) -> Array<U32> & Ray:
  match distant:
    case False{}:
      walk_from(~False{}, ~False{}, 32n, w, base, fl, wind_of(fl, ck), px, py, pz, rx, ry, rz, far)
    case True{}:
      (w, Ray{0, far, (0.0 - 1.0 : F32), 0.0, Water.Trace{0.0, 0.0}})

def mirror_walk(+distant: Bool, +sky: U32, +fl: U32, +base: U32, +fm: U32, +ck: Clouds.Now, +px: F32, +py: F32, +pz: F32,
                +rx: F32, +ry: F32, +rz: F32, +far: F32, +eye: F32, +lx: F32, +ly: F32, +lz: F32, w: Array<U32>) -> Array<U32> & U32:
  mirror_open(distant, sky, fl, base, fm, ck, (px - rx * far : F32), (py - ry * far : F32), (pz - rz * far : F32), rx, ry, rz, far, eye, lx, ly, lz,
    mirror_near(distant, w, base, fl, ck, px, py, pz, rx, ry, rz, far))

def framed(bottom: U32, m: Water.Reflection, r: Array<U32> & U32) -> Array<U32> & Water.Mirror:
  (w, colour) = r
  (w, Water.Mirror{bottom, m, colour})

# the world in the mirror is a look of its own (bit 27 of the camera's
# base); its walk starts a hair over the water, in the air the ray came through
def mirror_world(world: Bool, +distant: Bool, +fm: U32, +ck: Clouds.Now, +fl: U32, +base: U32, +px: F32, +py: F32, +pz: F32,
                 +far: F32, +eye: F32, +lx: F32, +ly: F32, +lz: F32, +m: Water.Reflection, bottom: U32,
                 r: Array<U32> & U32) -> Array<U32> & Water.Mirror:
  match world:
    case False{}:
      framed(bottom, m, r)
    case True{}:
      Water.Reflection{+rx, +ry, +rz, cosine} = m
      (w, sky) = r
      framed(bottom, m, mirror_walk(distant, sky, fl, base, fm, ck, px, (py + 0.01 : F32), pz, rx, ry, rz, far, eye, lx, ly, lz, w))

# the sky behind the mirror at p, along its ray m
def behind(world: Bool, +distant: Bool, +fm: U32, +ck: Clouds.Now, +fl: U32, +base: U32, +px: F32, +py: F32, +pz: F32,
           +far: F32, +eye: F32, +lx: F32, +ly: F32, +lz: F32, m: Water.Reflection, r: Array<U32> & U32) -> Array<U32> & Water.Mirror:
  Water.Reflection{+rx, +ry, +rz, +cosine} = m
  (w, bottom) = r
  mirror_world(world, distant, fm, ck, fl, base, px, py, pz, far, eye, lx, ly, lz, Water.Reflection{rx, ry, rz, cosine}, bottom,
    Clouds.mirrored(w, fl, fm, ck, px, py, pz, rx, ry, rz, lx, ly, lz))

# the water's top at p under the rain, whose rings reach it only where no
# block of its column (mask) is over its cell, as the wet reaches a face
def sheltered(+distant: Bool, +fm: U32, +ck: Clouds.Now, +rain: F32, +fl: U32, +base: U32, +px: F32, +py: F32, +pz: F32,
              +dx: F32, +dy: F32, +dz: F32, +entry: F32, +oy: F32, +lx: F32, +ly: F32, +lz: F32, +bottom: U32,
              r: Array<U32> & U32) -> Array<U32> & Water.Mirror:
  (w, mask) = r
  behind(Water.mirror_on(base), distant, fm, ck, fl, base, px, py, pz, entry, oy, lx, ly, lz,
    Water.reflected(Water.ripples_on(fl), base, Clouds.clock(ck), Wet.reached(distant, rain, F32.floor((py - 0.01 : F32)), mask), px, pz, entry, dx, dy, dz),
    (w, bottom))

def mirrored(go: Bool, +distant: Bool, +fm: U32, +ck: Clouds.Now, +rain: F32, +fl: U32, +base: U32, +ox: F32, +oy: F32, +oz: F32, +dx: F32, +dy: F32, +dz: F32,
             +entry: F32, +lx: F32, +ly: F32, +lz: F32, r: Array<U32> & U32) -> Array<U32> & Water.Mirror:
  match go:
    case False{}:
      (w, bottom) = r
      (w, Water.Mirror{bottom, Water.flat(dx, dy, dz), 0})
    case True{}:
      (w, bottom) = r
      +px = (ox + dx * entry : F32)
      +pz = (oz + dz * entry : F32)
      sheltered(distant, fm, ck, rain, fl, base, px, (oy + dy * entry : F32), pz, dx, dy, dz, entry, oy, lx, ly, lz, bottom,
        Array.get(U32, w, World.col_at(base, Util.f2u(px), Util.f2u(pz))))

# ---------- the wet: what the rain leaves on a face (src/wet.bend) ----------
# The air cell's column tells whether the rain reaches the face; a
# puddle's mirror walks the world as the lake's does, with the world in
# the mirror (bit 27 of the base), and any other face mirrors the sky.

def sheened(+v: U32, +f: F32, +soak: F32, +pud: F32, r: Array<U32> & Water.Mirror) -> Array<U32> & U32:
  (w, mi) = r
  Water.Mirror{c, m, shown} = mi
  Water.Reflection{x, y, z, cosine} = m
  (w, Wet.sheen(c, v, f, soak, pud, cosine, shown))

# its mirror stands where the ray met a puddle, and in the air cell's
# middle for the sky alone; the rain's rings fade over 32 blocks, as the
# lake's ripples do
def soaked(+distant: Bool, +wet: F32, +base: U32, +fm: U32, +ck: Clouds.Now, +cx: F32, +cy: F32, +cz: F32, +puddly: Bool, +x: F32, +z: F32,
           +t: F32, +oy: F32, m: Water.Reflection, +v: U32, +f: F32, +fl: U32, +lx: F32, +ly: F32, +lz: F32, +c: U32,
           r: Array<U32> & U32) -> Array<U32> & U32:
  (w, mask) = r
  +soak = Wet.reached(distant, wet, cy, mask)
  +pud = Bool.pick(F32, puddly, Wet.puddle(fm, x, z, soak), 0.0)
  sheened(v, f, soak, pud,
    behind((pud > 0.0 : F32) && Water.mirror_on(base), distant, fm, ck, fl, base,
      Bool.pick(F32, puddly, x, (cx + 0.5 : F32)), Bool.pick(F32, puddly, cy, (cy + 0.5 : F32)), Bool.pick(F32, puddly, z, (cz + 0.5 : F32)),
      t, oy, lx, ly, lz,
      Wet.mirror_of(puddly, base, Clouds.clock(ck), Rain.falling(Util.on(fl, 512), ck), x, z, (0.15 * pud * (1.0 - F32.clamp((t / 32.0 : F32), 0.0, 1.0)) : F32), m),
      (w, c)))

# the face soaked, or as it was in a dry world, whose air is not read
def soak(on: Bool, +distant: Bool, +wet: F32, +base: U32, +fm: U32, +ck: Clouds.Now, +cx: F32, +cy: F32, +cz: F32, +puddly: Bool,
         +x: F32, +z: F32, +t: F32, +oy: F32, m: Water.Reflection, +v: U32, +f: F32, +fl: U32, +lx: F32, +ly: F32, +lz: F32,
         r: Array<U32> & U32) -> Array<U32> & U32:
  match on:
    case False{}:
      r
    case True{}:
      (w, c) = r
      soaked(distant, wet, base, fm, ck, cx, cy, cz, puddly, x, z, t, oy, m, v, f, fl, lx, ly, lz, c,
        Array.get(U32, w, World.col_at(base, Util.f2u(cx), Util.f2u(cz))))

def facing_up(m: Water.Reflection) -> Bool:
  Water.Reflection{x, y, z, cosine} = m
  (y > 0.0 : F32)

# the type read: one word through the handle, then the look, soaked in
# a wet world; the ground's tops (grass, dirt, stone, sand, brick) hold
# puddles
def typed(+distant: Bool, +v: U32, +fl: U32, +base: U32, +fm: U32, +ck: Clouds.Now, +hy: U32, +side: Bool, +yf: F32, +u: F32, +wf: F32, +tone: F32, +f: F32,
          +cx: F32, +cy: F32, +cz: F32, +ux: F32, +uz: F32, +ey: F32, +ez: F32, +fu: F32, +fw: F32,
          +lx: F32, +ly: F32, +lz: F32, +ndl: F32, +sx: F32, +sy: F32, +sz: F32, +t: F32, +oy: F32, +lamp: F32, +unit: F32, +m: Water.Reflection,
          r: Array<U32> & U32) -> Array<U32> & U32:
  (w, +word) = r
  +sg = Sky.side(Sky.moon_on(fl), ly)
  +what = Bool.pick(U32, distant, World.far_type(word, hy), World.nib_get(word, hy))
  +col = meadow_top(Util.on(fl, 2048) && U32.is_eq(what, 0) && Bool.not(side), fm, sx, sz, t, blockcol(what, side, yf), tone, tex_if(Util.on(fl, 4), u, wf))
  +wet = Wet.wetness(Util.on(fl, 1024), ck)
  soak(Util.on(fl, 1024), distant, wet, base, fm, ck, cx, cy, cz,
    Bool.not(side) && ((what < 4 : U32) || U32.is_eq(what, 6)) && facing_up(m), u, wf, t, oy, m, v, f, fl, lx, ly, lz,
    after_sun(distant, v, col, f, base, fm, cx, cy, cz, ux, 0.0, uz, 0.0, ey, ez, fu, fw,
              Util.on(fl, 131072), ndl, ly, lamp, unit, Util.on(fl, 2),
              Clouds.shade(Util.on(fl, 256), fm, ck, sx, sy, sz, (sg * lx : F32), (sg * ly : F32), (sg * lz : F32), shadow_if(Util.on(fl, 1), (ndl > 0.0 : F32), distant, w, base, fm, sx, sy, sz, (sg * lx : F32), (sg * ly : F32), (sg * lz : F32), sun_gaps(fl), wind_of(fl, ck)))))

# the look of the block behind the face: its unit steps of u and w in
# space, where on the face for the blend of the four vertices, the
# shadow ray's start a hair before the face, in c, and the ray mirrored
# by the face, with how flat it meets it
def shade_face(+distant: Bool, w: Array<U32>, +base: U32, +fm: U32, +ck: Clouds.Now, +word: U32, +v: U32, +oy: F32, +t: F32, +fl: U32,
               +dx: F32, +dy: F32, +dz: F32, +lx: F32, +ly: F32, +lz: F32, fc: Face) -> Array<U32> & U32:
  Face{+px, +py, +pz, +ax, +ay, +hx, +hy, +hz, +cx, +cy, +cz, +da, +u, +wf, +tone} = fc
  +nudge = Bool.pick(F32, (da > 0.0 : F32), (0.0 - 0.01 : F32), 0.01)
  +sg = Sky.side(Sky.moon_on(fl), ly)
  +level = Sky.level(Sky.moon_on(fl), ly)
  typed(distant, v, fl, base, fm, ck, Util.f2u(hy), Bool.not(ay), Util.fracf(py), u, wf, (tone * level : F32), Sky.fog(fl, t, oy, py),
        cx, cy, cz, Bool.pick(F32, ax, 0.0, 1.0), Bool.pick(F32, ax, 1.0, 0.0), Bool.pick(F32, ay, 0.0, 1.0), Bool.pick(F32, ay, 1.0, 0.0),
        Util.fracf(u), Util.fracf(wf), lx, ly, lz, facing(da, ax, ay, (sg * lx : F32), (sg * ly : F32), (sg * lz : F32)),
        Bool.pick(F32, ax, (px + nudge : F32), px),
        Bool.pick(F32, ay, (py + nudge : F32), py),
        Bool.pick(F32, Bool.not(ax) && Bool.not(ay), (pz + nudge : F32), pz),
        t, oy, (Torch.over(Torch.held(base), Clouds.clock(ck), t, da, level) * Torch.night(ly) : F32), (Torch.night(ly) / level : F32), Water.Reflection{Bool.pick(F32, ax, (0.0 - dx : F32), dx), Bool.pick(F32, ay, (0.0 - dy : F32), dy),
          Bool.pick(F32, Bool.not(ax) && Bool.not(ay), (0.0 - dz : F32), dz), Util.absf(da)},
        type_of(distant, w, base, word, hx, hy, hz))

def shade_go(sky: Bool, +distant: Bool, +word: U32, w: Array<U32>, +base: U32, +fw: U32, +ck: Clouds.Now, +v: U32, +ox: F32, +oy: F32, +oz: F32,
             +dx: F32, +dy: F32, +dz: F32, +c: U32, +t: F32, +fl: U32, +lx: F32, +ly: F32, +lz: F32) -> Array<U32> & U32:
  match sky:
    case True{}:
      Clouds.above(w, fl, fw, ck, v, ox, oy, oz, dx, dy, dz, lx, ly, lz)
    case False{}:
      shade_face(distant, w, base, fw, ck, word, v, oy, t, fl, dx, dy, dz, lx, ly, lz, face((c - 1 : U32), ox, oy, oz, dx, dy, dz, t))

# the sides the ray crosses from p to where it is a hair before t, and
# the one at t: the steps of its walk there
def sides(+p: F32, +d: F32, +t: F32) -> U32:
  Util.f2u(Util.absf((F32.floor((p + d * (t - 0.0005) : F32)) - F32.floor(p) : F32)))

def steps_to(+ox: F32, +oy: F32, +oz: F32, +dx: F32, +dy: F32, +dz: F32, +t: F32) -> U32:
  (1 + sides(ox, dx, t) + sides(oy, dy, t) + sides(oz, dz, t) : U32)

# the profile's pixels: the steps to the hit (flag 32), or 1 on a hit (64)
def shade_mode(steps: Bool, hits: Bool, sky: Bool, +distant: Bool, +word: U32, w: Array<U32>, +base: U32, +fw: U32, +ck: Clouds.Now, +v: U32,
               +ox: F32, +oy: F32, +oz: F32, +dx: F32, +dy: F32, +dz: F32,
               +c: U32, +t: F32, +fl: U32, +lx: F32, +ly: F32, +lz: F32) -> Array<U32> & U32:
  match steps:
    case True{}:
      (w, steps_to(ox, oy, oz, dx, dy, dz, t))
    case False{}:
      match hits:
        case True{}:
          (w, Bool.pick(U32, sky, 0, 1))
        case False{}:
          shade_go(sky, distant, word, w, base, fw, ck, v, ox, oy, oz, dx, dy, dz, c, t, fl, lx, ly, lz)

# the water over the bed: the wet path's height for an eye in the air,
# whole for a submerged one (its path starts at the eye, not the surface)
def thickness(+entry: F32, +depth: F32, +dy: F32) -> F32:
  Bool.pick(F32, (entry > 0.0 : F32), (depth * Util.absf(dy) : F32), 9.0)

# the bed's light under the water: the caustic, on a block a wet ray met,
# a look of its own (bit 28 of the camera's base). At night its factor is
# 1.0 (Sky.daylight is 0 from 0.12 under the horizon), and the sun's
# height is the same for every pixel, so skipping it there costs no
# divergence and changes no byte.
def bed(on: Bool, +base: U32, +ck: Clouds.Now, +x: F32, +z: F32, +drop: F32, +dy: F32, +ly: F32, +thick: F32, r: Array<U32> & U32) -> Array<U32> & U32:
  match on:
    case False{}: r
    case True{}:
      (w, c) = r
      (w, Util.dim(c, Water.caustic(base, Clouds.clock(ck), x, z, drop, dy, ly, thick)))

# ---------- the surface seen from under the water ----------
# A ray from a submerged eye that leaves the water up, with the look on
# (Cam.fl bit 15), shows the surface where it leaves, not what its straight
# walk met: Snell's window, the world out of the water along the bent ray
# as the lake's mirror walks it (`behind`), the rain falling in it, and
# past the window the underside's mirror, the world under the water seen
# in it. Fresnel weighs the two, a mirror at the window's edge. A ray
# that met a block under the water has a wet path its hit's distance long,
# less a rounding of its sum: it left the water only 0.01 short of the hit.
def rises(+fl: U32, +dy: F32, +t: F32, +entry: F32, +depth: F32) -> Bool:
  Util.on(fl, 32768) && (depth > 0.0 : F32) && (entry <= 0.0 : F32) && (dy > 0.0 : F32) && ((depth + 0.01 : F32) < t : F32)

def shown(r: Array<U32> & Water.Mirror) -> Array<U32> & U32:
  (w, m) = r
  Water.Mirror{bottom, x, colour} = m
  (w, colour)

def weighed(+f: F32, +ink: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (w, c) = r
  (w, Util.mix(c, ink, f))

# the underside's mirror: a glance down from the surface, what it met
# lit as deep as it lies and fogged by the water it went through, the
# deep water's colour where it met nothing
def under_lit(+light: F32, +fog: F32, +ink: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (w, c) = r
  (w, Util.mix(Util.dim(c, light), ink, fog))

def underside(+fl: U32, +base: U32, +fm: U32, +px: F32, +py: F32, +pz: F32, +rx: F32, +ry: F32, +rz: F32,
              +lx: F32, +ly: F32, +lz: F32, r: Array<U32> & Ray) -> Array<U32> & U32:
  (w, ray) = r
  Ray{+code, +t, rim, rim_end, tr} = ray
  +c = (code % 4 : U32)
  +down = Water.drop((py + ry * t : F32))
  +ink = Water.colour(ly)
  under_lit(Water.light(down), Water.opacity(False{}, t), Water.ink_at(ink, ly, down),
    glance_look((c > 0 : U32), False{}, 0, ink, (fl .&. 2147483639 : U32), base, fm, px, py, pz, rx, ry, rz, 0.0, py, lx, ly, lz, c, t, w))

# the rain past the surface over a submerged eye, about the bent ray
def rained(+ck: Clouds.Now, +base: U32, +px: F32, +py: F32, +pz: F32, +tx: F32, +ty: F32, +tz: F32, +ly: F32, +c: U32,
           r: Array<U32> & Rain.Drops) -> Array<U32> & U32:
  (w, +d) = r
  (w, Rain.fall(Rain.some(d), d, Clouds.clock(ck), base, px, py, pz, tx, ty, tz, 12.0, 12.0, 1.0, ly, c))

def raining(+fm: U32, +ck: Clouds.Now, +rain: F32, +base: U32, +px: F32, +py: F32, +pz: F32, +tx: F32, +ty: F32, +tz: F32, +ly: F32,
            r: Array<U32> & U32) -> Array<U32> & U32:
  (w, c) = r
  rained(ck, base, px, py, pz, tx, ty, tz, ly, c, Rain.about((rain > 0.0 : F32), w, rain, ck, fm, base, px, py, pz, tx, ty, tz, 0.0))

def window(inside: Bool, +fm: U32, +ck: Clouds.Now, +rain: F32, +fl: U32, +base: U32, +px: F32, +py: F32, +pz: F32,
           +lx: F32, +ly: F32, +lz: F32, +tx: F32, +ty: F32, +tz: F32, +ct: F32, r: Array<U32> & U32) -> Array<U32> & U32:
  match inside:
    case False{}:
      r
    case True{}:
      (w, +mirror) = r
      weighed(Water.fresnel(Water.fresnel_on(fl), ct), mirror,
        raining(fm, ck, rain, base, px, py, pz, tx, ty, tz, ly,
          shown(behind(Water.mirror_on(base), False{}, fm, ck, fl, base, px, py, pz, 0.0, py, lx, ly, lz,
            Water.Reflection{tx, ty, tz, ct}, (w, 0)))))

def looked_out(+fm: U32, +ck: Clouds.Now, +rain: F32, +fl: U32, +base: U32, +px: F32, +py: F32, +pz: F32,
               +lx: F32, +ly: F32, +lz: F32, u: Water.Underside, w: Array<U32>) -> Array<U32> & U32:
  Water.Underside{+tx, +ty, +tz, +ct, +rx, +ry, +rz} = u
  window((ct > 0.0 : F32), fm, ck, rain, fl, base, px, py, pz, lx, ly, lz, tx, ty, tz, ct,
    underside(fl, base, fm, px, py, pz, rx, ry, rz, lx, ly, lz, walk_from(~False{}, ~False{}, 24n, w, base, 0, 0, px, (py - 0.01 : F32), pz, rx, ry, rz, 0.0)))

# the rain's rings reach the surface where no block of its column (mask)
# is over it, as over the lake
def surfaced(+fm: U32, +ck: Clouds.Now, +rain: F32, +fl: U32, +base: U32, +px: F32, +py: F32, +pz: F32,
             +dx: F32, +dy: F32, +dz: F32, +depth: F32, +lx: F32, +ly: F32, +lz: F32, r: Array<U32> & U32) -> Array<U32> & U32:
  (w, mask) = r
  looked_out(fm, ck, rain, fl, base, px, py, pz, lx, ly, lz,
    Water.refracted(Water.ripples_on(fl), base, Clouds.clock(ck), Wet.reached(False{}, rain, F32.floor((py - 0.01 : F32)), mask), px, pz, depth, dx, dy, dz), w)

# what the ray showed past its water: the surface over a submerged eye,
# or what its walk met
def beyond(out: Bool, +rain: F32, +fl: U32, +depth: F32, steps: Bool, hits: Bool, sky: Bool, +distant: Bool, +word: U32, w: Array<U32>,
           +base: U32, +fw: U32, +ck: Clouds.Now, +v: U32, +ox: F32, +oy: F32, +oz: F32, +dx: F32, +dy: F32, +dz: F32,
           +c: U32, +t: F32, +gl: U32, +lx: F32, +ly: F32, +lz: F32) -> Array<U32> & U32:
  match out:
    case False{}:
      shade_mode(steps, hits, sky, distant, word, w, base, fw, ck, v, ox, oy, oz, dx, dy, dz, c, t, gl, lx, ly, lz)
    case True{}:
      +px = (ox + dx * depth : F32)
      +pz = (oz + dz * depth : F32)
      surfaced(fw, ck, rain, fl, base, px, (oy + dy * depth : F32), pz, dx, dy, dz, depth, lx, ly, lz,
        Array.get(U32, w, World.col_at(base, Util.f2u(px), Util.f2u(pz))))

# What the ray met, under the water it went through: the window's hit or
# the far walk's (distant), the water's surface met by either, and its
# mirror walked where the surface was met.
def seen_lit(+distant: Bool, +mirror_far: Bool, +word: U32, +hitw: U32, +top: Bool, +v: U32, +fl: U32, +lx: F32, +ly: F32, +lz: F32,
             +base: U32, +fw: U32, +ck: Clouds.Now, +ox: F32, +oy: F32, +oz: F32, +dx: F32, +dy: F32, +dz: F32, +t: F32, tr: Water.Trace, r: Array<U32> & F32) -> Array<U32> & U32:
  Water.Trace{+entry, +depth} = tr
  (w, +g) = r
  +wet = (depth > 0.0 : F32) && Bool.not(Util.on(fl, 96))
  +out = wet && rises(fl, dy, t, entry, depth)
  +ground_flags = Bool.pick(U32, wet, (fl .&. 2147482615 : U32), fl)
  +rain = Rain.falling(Util.on(fl, 512), ck)
  Water.shade(wet, fl, v, Torch.ink(Torch.held(base) || (g > 0.0 : F32), Water.colour(ly), Water.colour(1.0), (F32.max(Torch.over(Torch.held(base), Clouds.clock(ck), entry, 1.0, 1.0), g) * Torch.night(ly) : F32)), oy, dy, ly, top, t, (hitw > 0 : U32) && Bool.not(out), Water.Trace{entry, depth},
    mirrored(wet && top && Water.reflection_on(fl), mirror_far, fw, ck, rain, fl, base, ox, oy, oz, dx, dy, dz, entry, lx, ly, lz,
      bed(wet && (hitw > 0 : U32) && Water.caustic_on(base) && (ly > (0.0 - 0.12 : F32) : F32), base, ck, (ox + dx * t : F32), (oz + dz * t : F32), Water.drop((oy + dy * t : F32)), dy, ly, thickness(entry, depth, dy),
        beyond(out, rain, fl, depth, Util.on(fl, 32), Util.on(fl, 64), (hitw < 1 : U32), distant, word, w, base, fw, ck, v, ox, oy, oz, dx, dy, dz, hitw, t, ground_flags, lx, ly, lz))))

# the placed torches' light on the water's top, where the ray went in
def seen(+distant: Bool, +mirror_far: Bool, +word: U32, +hitw: U32, +top: Bool, +v: U32, +fl: U32, +lx: F32, +ly: F32, +lz: F32,
         +base: U32, +fw: U32, +ck: Clouds.Now, +ox: F32, +oy: F32, +oz: F32, +dx: F32, +dy: F32, +dz: F32, +t: F32, tr: Water.Trace, w: Array<U32>) -> Array<U32> & U32:
  Water.Trace{+entry, +depth} = tr
  +e = (F32.max(entry, 0.0) + 0.01 : F32)
  seen_lit(distant, mirror_far, word, hitw, top, v, fl, lx, ly, lz, base, fw, ck, ox, oy, oz, dx, dy, dz, t, Water.Trace{entry, depth},
    glow_at(Torch.lights(base) && (depth > 0.0 : F32), w, base, (ox + dx * e : F32), (oy + dy * e : F32), (oz + dz * e : F32)))

# what the ray met past the window's walk, which left it at t0 with the
# trace of its water: the far walk's hit, under the water both crossed. A
# miss's distance is t0: the far walk's says nothing, and the water's ink
# is read at it.
def from_far(+t0: F32, r: Array<U32> & Met) -> Array<U32> & Met:
  (w, m) = r
  Met{distant, word, +hit, +t, tr} = m
  (w, Met{distant, word, hit, Bool.pick(F32, (hit > 0 : U32), t, t0), tr})

# the profile's renders stay in the window, and so does the surface over
# a submerged eye; a ray the window's walk let go on walks the far map
def after_walk(near: Bool, +c: U32, +fl: U32, +fw: U32, +ox: F32, +oy: F32, +oz: F32, +dx: F32, +dy: F32, +dz: F32, +t: F32, tr: Water.Trace, w: Array<U32>) -> Array<U32> & Met:
  match near:
    case True{}:
      (w, Met{False{}, 0, (c % 4 : U32), t, tr})
    case False{}:
      from_far(t, far_met(run_far(128n, w, fw, ox, oy, oz, dx, dy, dz, F32.min(t, window_exit(ox, oz, dx, dz)), Sky.reach(), Util.on(fl, 2097152), tr)))

# the look of what the ray met, a torch's stick before the rest; the
# water's surface is the far walk's where the window's stayed dry (dry)
def met_look(+dry: Bool, +c: U32, +v: U32, +fl: U32, +lx: F32, +ly: F32, +lz: F32, +base: U32, +fw: U32, +ck: Clouds.Now,
             +ox: F32, +oy: F32, +oz: F32, +dx: F32, +dy: F32, +dz: F32, r: Array<U32> & Met) -> Array<U32> & U32:
  (w, m) = r
  Met{+distant, +word, +hit, +t, tr} = m
  torch_or(Util.on(c, 1024), base, ck, v, Sky.fog(fl, t, oy, (oy + dy * t : F32)), ox, oy, oz, dx, dy, dz, t,
    seen(distant, distant && dry, word, hit, Water.top(c) || (distant && dry), v, fl, lx, ly, lz, base, fw, ck, ox, oy, oz, dx, dy, dz, t, tr, w))

# The grass stands from the rim to its end, what the ray met or the
# water it went into, which hides what it holds. A ray that met nothing has
# no end: its t is only where the walk let it go.
def shade_fin(+v: U32, +fl: U32, +lx: F32, +ly: F32, +lz: F32, +base: U32, +fw: U32, +ck: Clouds.Now, +ox: F32, +oy: F32, +oz: F32, +dx: F32, +dy: F32, +dz: F32,
              +c: U32, +t: F32, +rim: F32, +rim_end: F32, +spot: U32, w: Array<U32>, tr: Water.Trace) -> Array<U32> & U32:
  Water.Trace{+entry, +depth} = tr
  +met = ((c % 4 : U32) > 0 : U32)
  +end = Bool.pick(F32, (depth > 0.0 : F32), entry, Bool.pick(F32, met, t, Sky.reach()))
  rimmed(Util.on(fl, 2048) && (rim >= 0.0 : F32),
    base, fw, ck, fl, oy, ox, oy, oz, dx, dy, dz, rim, F32.min(rim_end, end), v, lx, ly, lz, spot, end,
    met_look((depth <= 0.0 : F32), c, v, fl, lx, ly, lz, base, fw, ck, ox, oy, oz, dx, dy, dz,
      after_walk(met || Util.on(fl, 96) || rises(fl, dy, t, entry, depth), c, fl, fw, ox, oy, oz, dx, dy, dz, t, Water.Trace{entry, depth}, w)))

def shade(+v: U32, +fl: U32, +lx: F32, +ly: F32, +lz: F32, w: Array<U32>, +base: U32, +fw: U32, +ck: Clouds.Now, +ox: F32, +oy: F32, +oz: F32, +dx: F32, +dy: F32, +dz: F32,
          +spot: U32, ct: Ray) -> Array<U32> & U32:
  Ray{+c, +t, +rim, +rim_end, tr} = ct
  shade_fin(v, fl, lx, ly, lz, base, fw, ck, ox, oy, oz, dx, dy, dz, c, t, rim, rim_end, spot, w, tr)

def finish(+v: U32, +fl: U32, +lx: F32, +ly: F32, +lz: F32, +base: U32, +fw: U32, +ck: Clouds.Now, +ox: F32, +oy: F32, +oz: F32, +dx: F32, +dy: F32, +dz: F32,
           +spot: U32, r: Array<U32> & Ray) -> Array<U32> & U32:
  (w, ct) = r
  shade(v, fl, lx, ly, lz, w, base, fw, ck, ox, oy, oz, dx, dy, dz, spot, ct)

# the walk of the window, a copy of it for each of its waters: none,
# full cells alone, and partial ones too
def walked(on: Bool, part: Bool, w: Array<U32>, +base: U32, +fl: U32, +ck: Clouds.Now, +ox: F32, +oy: F32, +oz: F32, +dx: F32, +dy: F32, +dz: F32) -> Array<U32> & Ray:
  match on:
    case False{}:
      walk_from(~False{}, ~False{}, 60n, w, base, fl, wind_of(fl, ck), ox, oy, oz, dx, dy, dz, 0.0)
    case True{}:
      match part:
        case False{}:
          walk_from(~True{}, ~False{}, 60n, w, base, fl, wind_of(fl, ck), ox, oy, oz, dx, dy, dz, 0.0)
        case True{}:
          walk_from(~True{}, ~True{}, 60n, w, base, fl, wind_of(fl, ck), ox, oy, oz, dx, dy, dz, 0.0)

def run_water(on: Bool, w: Array<U32>, +base: U32, +fw: U32, +ck: Clouds.Now, +ox: F32, +oy: F32, +oz: F32,
              +dx: F32, +dy: F32, +dz: F32, +v: U32, +fl: U32, +lx: F32, +ly: F32, +lz: F32, +spot: U32) -> Array<U32> & U32:
  finish(v, fl, lx, ly, lz, base, fw, ck, ox, oy, oz, dx, dy, dz, spot, walked(on, Util.on(base, 536870912), w, base, fl, ck, ox, oy, oz, dx, dy, dz))

def blank(+counts: Bool, r: Array<U32> & U32) -> Array<U32> & U32:
  (w, c) = r
  (w, Bool.pick(U32, counts, 0, c))

# A ray that never comes under the world's top reads the world zero times
# but for the clouds' map (and counts no step and no hit under the
# profile's flags).
def shoot(go: Bool, w: Array<U32>, +base: U32, +fw: U32, +ck: Clouds.Now, +ox: F32, +oy: F32, +oz: F32,
          +dx: F32, +dy: F32, +dz: F32, +v: U32, +fl: U32, +lx: F32, +ly: F32, +lz: F32, +spot: U32) -> Array<U32> & U32:
  match go:
    case False{}:
      blank(((fl .&. 96) > 0 : U32), aired(True{}, spot, 0, Clouds.above(w, fl, fw, ck, v, ox, oy, oz, dx, dy, dz, lx, ly, lz)))
    case True{}:
      run_water(Util.on(fl, 2097152), w, base, fw, ck, ox, oy, oz, dx, dy, dz, v, fl, lx, ly, lz, spot)

# From over the world's top a ray starts where it comes down to it. The eye
# is always over the window's middle, so no other side of it is in the way.
def clipped(w: Array<U32>, +base: U32, +fw: U32, +ck: Clouds.Now, +ox: F32, +oy: F32, +oz: F32,
            +dx: F32, +dy: F32, +dz: F32, +v: U32, +fl: U32, +lx: F32, +ly: F32, +lz: F32, +spot: U32) -> Array<U32> & U32:
  +s = (F32.max(((32.0 - oy) / F32.min(dy, (0.0 - 0.00001 : F32)) : F32), 0.0) + 0.002 : F32)
  shoot((oy < 32.0 : F32) || (dy < 0.0 : F32), w, base, fw, ck, (ox + dx * s : F32), (oy + dy * s : F32), (oz + dz * s : F32), dx, dy, dz, v, fl, lx, ly, lz, spot)

# ---------- the player ----------

# The camera is Data, shared down the fork; the world is the array, threaded.
# `v` down the leaf is the ray's atmospheric colour, ready for the fog. `fl` is the
# flags: 1 shadow, 2 occlusion, 4 texture, 8 fog (the game passes
# Render.looks()); 32 makes the pixel the ray's steps to its hit, 64 makes it 1 on a
# hit and 0 on sky: `make profile` renders with each and prints what costs
# what. Bit 7 is the clouds, 8 their shadows, 9 the rain, 10 the wet, 11 the meadow, 12 the leaves' holes, 13 the sun through them,
# 14 the leaves in the wind, 15 the surface from under the water, 16 the meadow in the
# mirrors, 17 the light's colour, 18 the sun's halo, 19 the lens; bit 20 enables ripples. Bits 21..24
# hold water (21), water fog (22), Fresnel (23) and sky reflection (24). Bits 25..31 enable the day cycle, sky
# gradient, sun disc, horizon glow, stars, moon and height fog, respectively.
# base keeps the ring's low 14 bits; far the far map's base
# (World.far_cam); clock the game's, whose milliseconds the ripples
# follow; weather and wet what the clock says of them (Clouds.Now); seen
# how much of the sun, or the moon, the eye sees (sighted), for the lens.
type Cam is Data:
  Cam{px: F32, py: F32, pz: F32, yaw: F32, pit: F32, base: U32, far: U32, fl: U32, rw: U32, rh: U32, lx: F32, ly: F32, lz: F32, clock: U32, weather: F32, wet: F32, seen: F32}

# Bit 25 selects the clock's sun; disabled, the profile uses the old sun.
def looks() -> U32: 4294967183

# the looks that ride in the camera's base, bits 27..31: 27 the world in
# the water's mirror, 28 the caustic on its bed; 29 says the window holds
# a cell of partial water, so the rays clip to planes (Frame.view_w
# sets it from the world's count); 30 the sun's light in the haze
# (Shafts); 31 the torches' light (Torch), whose bit 26 says the eye
# holds one
def looks_base() -> U32: 3623878656

# the looks that only a wet world shows, the rain's and the wet's: the
# camera leaves them out of a dry one's
def rainy() -> U32: 1536

def with_partial(+more: U32, some: Bool) -> U32:
  Bool.pick(U32, some, (more .|. 536870912 : U32), more)

def camera(px: F32, py: F32, pz: F32, yaw: F32, pit: F32, base: U32, far: U32, more: U32, sel: U32,
           +fl: U32, rw: U32, rh: U32, +clock: U32) -> Cam:
  +cycle = Util.on(fl, 33554432)
  +wet = Wet.left(clock)
  Cam{px, py, pz, yaw, pit, Torch.in_hand(Water.with_looks(base, more), sel), far, Bool.pick(U32, (wet > 0.0 : F32), fl, (fl .&. U32.not(rainy()) : U32)), rw, rh,
      Bool.pick(F32, cycle, Day.sun_x(clock), 0.48),
      Bool.pick(F32, cycle, Day.sun_y(clock), 0.8),
      Bool.pick(F32, cycle, Day.sun_z(clock), 0.36), clock, Clouds.weather(clock), wet, 0.0}

# A frame's camera is words of the world's array, 32 from here, which every
# task of the frame reads for itself: a word more that a task hands on is
# written and read again at each of the splits down to it.
def cam_word() -> U32: 606208

def cam_put(w: Array<U32>, cam: Cam) -> Array<U32>:
  Cam{px, py, pz, yaw, pit, base, far, fl, rw, rh, lx, ly, lz, clock, weather, wet, seen} = cam
  Array.set(U32, Util.put_four(Util.put_four(Util.put_four(Util.put_four(w,
    cam_word(), Util.Four{Util.wide(px), Util.wide(py), Util.wide(pz), Util.wide(Util.wrap(yaw))}),
    (cam_word() + 4 : U32), Util.Four{Util.fine(pit), base, far, fl}),
    (cam_word() + 8 : U32), Util.Four{rw, rh, Util.fine(lx), Util.fine(ly)}),
    (cam_word() + 12 : U32), Util.Four{Util.fine(lz), clock, Util.fine(weather), Util.fine(wet)}),
    (cam_word() + 16 : U32), Util.fine(seen))

def cam_e(a: Util.Four, b: Util.Four, c: Util.Four, d: Util.Four, r: Array<U32> & U32) -> Array<U32> & Cam:
  Util.Four{px, py, pz, yaw} = a
  Util.Four{pit, base, far, fl} = b
  Util.Four{rw, rh, lx, ly} = c
  Util.Four{lz, clock, weather, wet} = d
  (w, seen) = r
  (w, Cam{Util.unwide(px), Util.unwide(py), Util.unwide(pz), Util.unwide(yaw), Util.unfine(pit), base, far, fl, rw, rh,
    Util.unfine(lx), Util.unfine(ly), Util.unfine(lz), clock, Util.unfine(weather), Util.unfine(wet), Util.unfine(seen)})

def cam_d(a: Util.Four, b: Util.Four, c: Util.Four, r: Array<U32> & Util.Four) -> Array<U32> & Cam:
  (w, d) = r
  cam_e(a, b, c, d, Array.get(U32, w, (cam_word() + 16 : U32)))

def cam_c(a: Util.Four, b: Util.Four, r: Array<U32> & Util.Four) -> Array<U32> & Cam:
  (w, c) = r
  cam_d(a, b, c, Util.four(w, (cam_word() + 12 : U32), (cam_word() + 14 : U32)))

def cam_b(a: Util.Four, r: Array<U32> & Util.Four) -> Array<U32> & Cam:
  (w, b) = r
  cam_c(a, b, Util.four(w, (cam_word() + 8 : U32), (cam_word() + 10 : U32)))

def cam_a(r: Array<U32> & Util.Four) -> Array<U32> & Cam:
  (w, a) = r
  cam_b(a, Util.four(w, (cam_word() + 4 : U32), (cam_word() + 6 : U32)))

def cam_get(w: Array<U32>) -> Array<U32> & Cam:
  cam_a(Util.four(w, cam_word(), (cam_word() + 2 : U32)))

# ---------- the sun as the eye sees it ----------
# How much of the sun, or of the moon once it has set (Sky.side), the eye
# sees, for the lens (src/lens.bend), found on the host once a frame:
# thirteen rays from the eye, to the body's middle and to two rings of six
# points within its disc, each walked as a pixel's ray is, through the
# window, the leaves' gaps and the water, and on over the far map; a ray
# that meets a block or water hides its share, so the body fades in steps
# of a thirteenth as it goes behind an edge. The clouds the sky shows on
# its line dim what is left (Clouds.unveiled), and it sets and rises
# (Sky.strength).
def wet_path(tr: Water.Trace) -> Bool:
  Water.Trace{entry, +depth} = tr
  (depth > 0.0 : F32)

def clear_far(r: Array<U32> & Far) -> Array<U32> & F32:
  (w, fr) = r
  Far{+hit, word, t, tr} = fr
  (w, Bool.pick(F32, (hit > 0 : U32), 0.0, 1.0))

def clear_past(met: Bool, w: Array<U32>, +fw: U32, +ox: F32, +oy: F32, +oz: F32, +dx: F32, +dy: F32, +dz: F32, +t: F32) -> Array<U32> & F32:
  match met:
    case True{}:
      (w, 0.0)
    case False{}:
      clear_far(run_far(128n, w, fw, ox, oy, oz, dx, dy, dz, F32.min(t, window_exit(ox, oz, dx, dz)), Sky.reach(), False{}, Water.Trace{0.0, 0.0}))

def clear_ray(+fw: U32, +ox: F32, +oy: F32, +oz: F32, +dx: F32, +dy: F32, +dz: F32, r: Array<U32> & Ray) -> Array<U32> & F32:
  (w, ray) = r
  Ray{+code, +t, rim, rim_end, tr} = ray
  clear_past(((code % 4 : U32) > 0 : U32) || wet_path(tr), w, fw, ox, oy, oz, dx, dy, dz, t)

def added(+sum: F32, r: Array<U32> & F32) -> Array<U32> & F32:
  (w, +s) = r
  (w, (sum + s : F32))

# the ray to the body's middle (i 0), then to six points 0.013 off it and
# six 0.027 off it between them, along a and b across its line; the disc
# is 0.036 across its middle, the moon's 0.047
def body_rays(n: Nat, +base: U32, +fw: U32, +fl: U32, +ck: Clouds.Now, +ox: F32, +oy: F32, +oz: F32, +lx: F32, +ly: F32, +lz: F32,
              +ax: F32, +az: F32, +bx: F32, +by: F32, +bz: F32, +i: U32, r: Array<U32> & F32) -> Array<U32> & F32:
  match n:
    case 0n:
      r
    case 1n+k:
      (w, +sum) = r
      +ring = Bool.pick(F32, (i < 1 : U32), 0.0, Bool.pick(F32, (i < 7 : U32), 0.013, 0.027))
      +angle = (U32.to_f32(i) * 1.0471976 + Bool.pick(F32, (i < 7 : U32), 0.0, 0.5235988) : F32)
      +sa = (ring * F32.cos(angle) : F32)
      +sb = (ring * F32.sin(angle) : F32)
      +dx = (lx + sa * ax + sb * bx : F32)
      +dy = (ly + sb * by : F32)
      +dz = (lz + sa * az + sb * bz : F32)
      body_rays(k, base, fw, fl, ck, ox, oy, oz, lx, ly, lz, ax, az, bx, by, bz, (i + 1 : U32),
        added(sum, clear_ray(fw, ox, oy, oz, dx, dy, dz, walk_from(~True{}, ~False{}, 60n, w, base, fl, wind_of(fl, ck), ox, oy, oz, dx, dy, dz, 0.0))))

def seen_fin(+k: F32, r: Array<U32> & F32) -> Array<U32> & F32:
  (w, s) = r
  (w, (s * k : F32))

def seen_of(+fl: U32, +fw: U32, +ck: Clouds.Now, +ox: F32, +oy: F32, +oz: F32, +lx: F32, +ly: F32, +lz: F32, +k: F32, r: Array<U32> & F32) -> Array<U32> & F32:
  (w, rays) = r
  seen_fin((rays / 13.0 * k : F32), Clouds.unveiled(Util.on(fl, 128), w, fw, ck, ox, oy, oz, lx, ly, lz))

# the body l, as bright as k
def sight(on: Bool, w: Array<U32>, +base: U32, +fw: U32, +fl: U32, +ck: Clouds.Now, +ox: F32, +oy: F32, +oz: F32, +lx: F32, +ly: F32, +lz: F32, +k: F32) -> Array<U32> & F32:
  match on:
    case False{}:
      (w, 0.0)
    case True{}:
      +al = F32.max(F32.sqrt((lx * lx + lz * lz : F32)), 0.0001)
      +ax = (lz / al : F32)
      +az = ((0.0 - lx) / al : F32)
      seen_of(fl, fw, ck, ox, oy, oz, lx, ly, lz, k,
        body_rays(13n, base, fw, fl, ck, ox, oy, oz, lx, ly, lz, ax, az, (0.0 - az * ly : F32), (az * lx - ax * lz : F32), (ax * ly : F32), 0, (w, 0.0)))

def with_seen(cam: Cam, +s: F32) -> Cam:
  Cam{px, py, pz, yaw, pit, base, far, fl, rw, rh, lx, ly, lz, clock, weather, wet, seen} = cam
  Cam{px, py, pz, yaw, pit, base, far, fl, rw, rh, lx, ly, lz, clock, weather, wet, s}

def seen_into(+cam: Cam, r: Array<U32> & F32) -> Array<U32> & Cam:
  (w, +s) = r
  (w, with_seen(cam, s))

# the camera with the sun or the moon it sees, the lens on (Cam.fl bit 19)
def sighted(w: Array<U32>, +cam: Cam) -> Array<U32> & Cam:
  Cam{+px, +py, +pz, yaw, pit, +base, +far, +fl, rw, rh, +lx, +ly, +lz, clock, weather, wet, seen} = cam
  +ck = {Clouds.Now{clock, weather, wet} : Clouds.Now}
  +s = Sky.side(Sky.moon_on(fl), ly)
  seen_into(cam, sight(Util.on(fl, 524288), w, base, far, fl, ck, px, py, pz, (s * lx : F32), (s * ly : F32), (s * lz : F32), Sky.strength(Sky.moon_on(fl), ly)))

def look_x(+yaw: F32, +pit: F32) -> F32: (F32.cos(pit) * F32.sin(yaw) : F32)
def look_y(+pit: F32) -> F32: F32.sin(pit)
def look_z(+yaw: F32, +pit: F32) -> F32: (F32.cos(pit) * F32.cos(yaw) : F32)

def norm3(+x: F32, +y: F32, +z: F32) -> F32:
  F32.sqrt((x * x + y * y + z * z : F32))

# the screen in the camera's units: the height spans -1..1, the width by
# its aspect
def p2f(+p: U32, +size: U32, +rh: U32) -> F32:
  ((U32.to_f32((p * 2 : U32)) - U32.to_f32(size)) / U32.to_f32(rh) : F32)

# the eye's ray through the screen's point (u, v), normalised, with the
# camera's forward f, its level right r (f across the world's up) and its
# up e (r across f), which the lens reads
type Aim is Data:
  Aim{dx: F32, dy: F32, dz: F32, fx: F32, fy: F32, fz: F32, rx: F32, rz: F32, ex: F32, ey: F32, ez: F32}

def aim(+yaw: F32, +pit: F32, +u: F32, +v: F32) -> Aim:
  +fx = look_x(yaw, pit)
  +fy = look_y(pit)
  +fz = look_z(yaw, pit)
  +rl = F32.max(norm3(fz, 0.0, (0.0 - fx : F32)), 0.00001)
  +rx = (fz / rl : F32)
  +rz = ((0.0 - fx) / rl : F32)
  +ex = (0.0 - rz * fy : F32)
  +ey = (rz * fx - rx * fz : F32)
  +ez = (rx * fy : F32)
  +dx = (fx + 0.9 * u * rx + 0.9 * v * ex : F32)
  +dy = (fy + 0.9 * v * ey : F32)
  +dz = (fz + 0.9 * u * rz + 0.9 * v * ez : F32)
  +n = F32.max(norm3(dx, dy, dz), 0.00001)
  Aim{(dx / n : F32), (dy / n : F32), (dz / n : F32), fx, fy, fz, rx, rz, ex, ey, ez}

def lensed(+seen: F32, +u: F32, +v: F32, +dx: F32, +dy: F32, +dz: F32, +fx: F32, +fy: F32, +fz: F32,
           +rx: F32, +rz: F32, +ex: F32, +ey: F32, +ez: F32, +lx: F32, +ly: F32, +lz: F32, r: Array<U32> & U32) -> Array<U32> & U32:
  (w, +c) = r
  (w, Lens.through(c, seen, u, v, dx, dy, dz, fx, fy, fz, rx, rz, ex, ey, ez, lx, ly, lz))

def shade_aim(+ox: F32, +oy: F32, +oz: F32, +base: U32, +far: U32, +fl: U32, +lx: F32, +ly: F32, +lz: F32, +ck: Clouds.Now, +seen: F32,
              +u: F32, +v: F32, +spot: U32, w: Array<U32>, a: Aim) -> Array<U32> & U32:
  Aim{+dx, +dy, +dz, +fx, +fy, +fz, +rx, +rz, +ex, +ey, +ez} = a
  lensed(seen, u, v, dx, dy, dz, fx, fy, fz, rx, rz, ex, ey, ez, lx, ly, lz,
    clipped(w, base, far, ck, ox, oy, oz, dx, dy, dz, Clouds.sky(fl, ck, dx, dy, dz, lx, ly, lz), fl, lx, ly, lz, spot))

# the camera with the game's own looks but for `less`, spelt out for the
# compiler, which leaves out of the GPU's program what only another look
# would run
def plain(+less: U32, cam: Cam) -> Cam:
  Cam{px, py, pz, yaw, pit, base, far, fl, rw, rh, lx, ly, lz, clock, weather, wet, seen} = cam
  Cam{px, py, pz, yaw, pit, (base .|. looks_base() : U32), far, (looks() .&. U32.not(less) : U32), rw, rh, lx, ly, lz, clock, weather, wet, seen}

# the pixel's colour, and at spot the word its shafts are laid from (aired)
def shade_px(+cam: Cam, w: Array<U32>, +pxi: U32, +pyi: U32, +spot: U32) -> Array<U32> & U32:
  Cam{ox, oy, oz, yaw, pit, base, far, +fl, +rw, +rh, +lx, +ly, +lz, clock, weather, wet, +seen} = cam
  +ck = {Clouds.Now{clock, weather, wet} : Clouds.Now}
  +u = p2f(pxi, rw, rh)
  +v = p2f(pyi, rh, rh)
  shade_aim(ox, oy, oz, base, far, fl, lx, ly, lz, ck, seen, u, v, spot, w, aim(yaw, pit, u, v))

# ---------- the rain in the air ----------
# The rain falls before all a tile of 4x4 pixels shows, so the image lays
# it on (Screen.lit_fin): its drops are found about the tile's middle, its
# rays under 3.9 pixels apart, and a pixel's ray shows those it passes
# before its end, and behind the blades as much as it sees through them,
# as its air says (Shafts.air).
def drops_fin(+fl: U32, +base: U32, +fm: U32, +ck: Clouds.Now, +ox: F32, +oy: F32, +oz: F32, +spread: F32, w: Array<U32>, a: Aim) -> Array<U32> & Rain.Drops:
  Aim{dx, dy, dz, fx, fy, fz, rx, rz, ex, ey, ez} = a
  +rain = Rain.falling(Util.on(fl, 512), ck)
  Rain.about((rain > 0.0 : F32), w, rain, ck, fm, base, ox, oy, oz, dx, dy, dz, spread)

def drops_about(+cam: Cam, w: Array<U32>, +x: U32, +y: U32) -> Array<U32> & Rain.Drops:
  Cam{ox, oy, oz, yaw, pit, base, far, fl, +rw, +rh, lx, ly, lz, clock, weather, wet, seen} = cam
  +k = (1.0 / U32.to_f32(rh) : F32)
  drops_fin(fl, base, far, Clouds.Now{clock, weather, wet}, ox, oy, oz, (3.82 * k : F32), w, aim(yaw, pit, (p2f(x, rw, rh) + 3.0 * k : F32), (p2f(y, rh, rh) + 3.0 * k : F32)))

def drops_met(d: Rain.Drops, +base: U32, +ck: U32, +ox: F32, +oy: F32, +oz: F32, +ly: F32, +air: U32, +c: U32, a: Aim) -> U32:
  Aim{dx, dy, dz, fx, fy, fz, rx, rz, ex, ey, ez} = a
  Rain.fall((air > 0 : U32), d, ck, base, ox, oy, oz, dx, dy, dz, Shafts.far(air), Shafts.far(U32.shrn(air, 16n)), Shafts.share(air), ly, c)

def drops_over(some: Bool, +cam: Cam, d: Rain.Drops, +x: U32, +y: U32, +air: U32, +c: U32) -> U32:
  match some:
    case False{}:
      c
    case True{}:
      Cam{ox, oy, oz, yaw, pit, base, far, fl, +rw, +rh, lx, ly, lz, clock, weather, wet, seen} = cam
      drops_met(d, base, clock, ox, oy, oz, ly, air, c, aim(yaw, pit, p2f(x, rw, rh), p2f(y, rh, rh)))

# ---------- the sun's shafts in the air ----------
# The shafts at a corner of the pixels' tiles of 4x4 (src/shafts.bend), once
# for the four tiles around it (Screen.corners): along the ray through it,
# how much of the sun reaches each of eight points (Shafts.at): the clouds'
# shadow, and within the window's reach a glance over 15 cells towards the
# sun, the leaves' gaps and their wind as the ground's shadow sees them; a
# nibble a point. A point inside a block, past the ray's hit, counts as
# lit: a pixel beside it looks past the block, and a shadow there would
# ring the block's outline.
def clear(r: Array<U32> & Bool) -> Array<U32> & F32:
  (w, shut) = r
  (w, Bool.pick(F32, shut, 0.0, 1.0))

def from_air(air: Bool, w: Array<U32>, +base: U32, +open: U32, +wind: U32, +x: F32, +y: F32, +z: F32,
             +lx: F32, +ly: F32, +lz: F32) -> Array<U32> & F32:
  match air:
    case False{}:
      (w, 1.0)
    case True{}:
      clear(run_glance(15.0, w, base, x, y, z, lx, ly, lz, open, wind))

def in_air(+near: Bool, +base: U32, +open: U32, +wind: U32, +x: F32, +y: F32, +z: F32, +lx: F32, +ly: F32, +lz: F32, r: Array<U32> & U32) -> Array<U32> & F32:
  (w, solid) = r
  from_air(near && Bool.not(Util.on(solid, U32.shln(1, U32.to_nat(Util.f2u(y))))), w, base, open, wind, x, y, z, lx, ly, lz)

def sunlit(+near: Bool, w: Array<U32>, +base: U32, +open: U32, +wind: U32, +x: F32, +y: F32, +z: F32,
           +lx: F32, +ly: F32, +lz: F32) -> Array<U32> & F32:
  in_air(near && (y < 32.0 : F32) && inside(128.0, x, z), base, open, wind, x, y, z, lx, ly, lz, Array.get(U32, w, World.col_at(base, Util.f2u(x), Util.f2u(z))))

def beamed(+q: U32, +bits: U32, +sun: F32, r: Array<U32> & F32) -> Array<U32> & U32:
  (w, +cloud) = r
  (w, (bits + q * Util.near((sun * cloud * 15.0 : F32)) : U32))

def clouded(+q: U32, +bits: U32, +fm: U32, +ck: Clouds.Now, on: Bool, +x: F32, +y: F32, +z: F32, +lx: F32, +ly: F32, +lz: F32, r: Array<U32> & F32) -> Array<U32> & U32:
  (w, +sun) = r
  beamed(q, bits, sun, Clouds.through(on, w, fm, ck, x, y, z, lx, ly, lz))

def beam(n: Nat, +base: U32, +fm: U32, +ck: Clouds.Now, +clouds: Bool, +open: U32, +wind: U32, +ox: F32, +oy: F32, +oz: F32,
         +dx: F32, +dy: F32, +dz: F32, +lx: F32, +ly: F32, +lz: F32, +i: U32, +q: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  match n:
    case 0n:
      r
    case 1n+k:
      (w, +bits) = r
      +t = Shafts.at(i)
      +x = (ox + dx * t : F32)
      +y = (oy + dy * t : F32)
      +z = (oz + dz * t : F32)
      beam(k, base, fm, ck, clouds, open, wind, ox, oy, oz, dx, dy, dz, lx, ly, lz, (i + 1 : U32), (q * 16 : U32),
        clouded(q, bits, fm, ck, clouds && (y < Clouds.middle() : F32), x, y, z, lx, ly, lz,
          sunlit((i < 6 : U32), w, base, open, wind, x, y, z, lx, ly, lz)))

def beam_aim(+base: U32, +fm: U32, +ck: Clouds.Now, +clouds: Bool, +open: U32, +wind: U32, +ox: F32, +oy: F32, +oz: F32,
             +lx: F32, +ly: F32, +lz: F32, w: Array<U32>, a: Aim) -> Array<U32> & U32:
  Aim{+dx, +dy, +dz, fx, fy, fz, rx, rz, ex, ey, ez} = a
  +sg = Sky.side(True{}, ly)
  beam(8n, base, fm, ck, clouds, open, wind, ox, oy, oz, dx, dy, dz, (sg * lx : F32), (sg * ly : F32), (sg * lz : F32), 0, 1, (w, 0))

def corner(+cam: Cam, w: Array<U32>, +cx: U32, +cy: U32) -> Array<U32> & U32:
  Cam{ox, oy, oz, yaw, pit, base, far, +fl, +rw, +rh, lx, ly, lz, clock, weather, wet, seen} = cam
  +ck = {Clouds.Now{clock, weather, wet} : Clouds.Now}
  beam_aim(base, far, ck, Util.on(fl, 256), sun_gaps(fl), wind_of(fl, ck), ox, oy, oz, lx, ly, lz, w, aim(yaw, pit, p2f(cx, rw, rh), p2f(cy, rh, rh)))

import Base
import ./util.bend as Util
import ./world.bend as World
import ./water.bend as Water
import ./clouds.bend as Clouds
import ./grass.bend as Grass
import ./torch.bend as Torch
import ./leaves.bend as Leaves
import ./looks.bend as Looks
import ./layout.bend as Layout
import ./heights.bend as Heights

# THE WALKS: what a ray meets. The eye's goes cell by cell through the
# window (dda), the glance towards the sun column by column (glance), and
# past the window's side both go on over the far map (run_far). None knows
# a colour.

# ---------- DDA over the array ----------

# whether a column is in a map of n columns a side, the window's 128 or
# the far map's 256
def inside(+n: F32, +cx: F32, +cz: F32) -> Bool:
  (cx >= 0.0 : F32) && (cx < n : F32) && (cz >= 0.0 : F32) && (cz < n : F32)

# A section of the window and how far the walk is from the window's sides,
# in one word that a step moves by one sum: bits 0..7 and 8..15 the columns
# left along x and along z, over 128 while the walk is inside, 16 and 17 the
# section, from the floor up, and 18..31 the column's place in the ring,
# which comes round as the word does.
def left(in: Bool, up: Bool, +x: U32) -> U32:
  Bool.pick(U32, in, (128 + Bool.pick(U32, up, (127 - x : U32), x) : U32), 127)

def place(+in: Bool, ux: Bool, uz: Bool, +base: U32, +x: U32, +y: U32, +z: U32) -> U32:
  ((base + x * 128 + z) * 262144 + (y .&. 96) * 2048 + left(in, uz, z) * 256 + left(in, ux, x) : U32)

def go_x(up: Bool) -> U32: Bool.pick(U32, up, (33554432 - 1 : U32), (0 - 33554432 - 1 : U32))
def go_y(up: Bool) -> U32: Bool.pick(U32, up, 65536, (0 - 65536 : U32))
def go_z(up: Bool) -> U32: Bool.pick(U32, up, (262144 - 256 : U32), (0 - 262144 - 256 : U32))

def within(+q: U32) -> Bool: U32.is_eq((q .&. 32896 : U32), 32896)

def column_of(+q: U32) -> U32: (q / 262144 : U32)

def slot_of(+q: U32) -> U32: (column_of(q) * 32 + (q .&. 196608) * 8 : U32)

# the first height of its section
def low_of(+q: U32) -> U32: ((q .&. 196608) / 2048 : U32)

# whether a step up or down to q went over the world's top or under its floor
def round(+q: U32, +up: Bool) -> Bool: U32.is_eq(low_of(q), Bool.pick(U32, up, 0, 96))

# the gaps the sun sees between the leaves, and the clock that moves them: none
# of the one with the leaves' light off, 0 of the other with still leaves
def sun_gaps(+fl: U32) -> U32: Bool.pick(U32, Util.on(fl, Looks.leaf_light()), Leaves.sun_gaps(), 0)

def wind_of(+fl: U32, ck: Clouds.Now) -> U32: Bool.pick(U32, Util.on(fl, Looks.leaf_wind()), Clouds.clock(ck), 0)

# where in its cell a ray of rate d along an axis is at t, m to the next side
def along(+d: F32, +m: F32, +t: F32) -> F32:
  +a = Util.pace(d)
  Bool.pick(F32, (d > 0.0 : F32), (1.0 - (m - t) * a : F32), ((m - t) * a : F32))

# A cell with something in it that the eye's walk comes into: a block, which
# stops it, or a torch's cell (not solid), whose stick the walk crosses from
# where it came in (Torch.stick) or passes: how far on from there the walk
# stops, under 0 where it goes on.
def stopped(some: Bool, solid: Bool, +t: F32, +mx: F32, +my: F32, +mz: F32,
            +dx: F32, +dy: F32, +dz: F32, +ex: F32, +ey: F32, +ez: F32) -> F32:
  match some:
    case False{}:
      (0.0 - 1.0 : F32)
    case True{}:
      match solid:
        case True{}:
          0.0
        case False{}:
          Torch.stick(dx, dy, dz, along(dx, mx, t), along(dy, my, t), along(dz, mz, t), ex, ey, ez)

# The section a ray is in: its solid cells, its water, its leaves and
# torches (Layout.leaf_at), its air over a solid block (Layout.floor_at),
# all of one line of memory, read as the ray enters each cell. The dry specialization keeps the water's load out of
# the profile's off row. With partial water in the window (~partial,
# Looks.partial) it reads the partial mask too: bit y says the cell holds less than 255 units, so it is water only under its plane, and
# the loop clips the wet segment to it. Only such a cell, rare, reads its
# amount; the clip rides as two distances, lo and hi, the wet segment
# being [max(t, lo), min(next, hi)). Without partial water the loop is the
# full-cell one, its segment [t, next).
type Column is Data:
  Column{solid: U32, water: U32, leaf: U32, floor: U32, lo: F32, hi: F32}

def inf() -> F32: 1000000000.0

# a column whose cell here is water whole, or not at all
def whole(solid: U32, water: U32, leaf: U32, floor: U32) -> Column:
  Column{solid, water, leaf, floor, (0.0 - inf() : F32), inf()}

# The plane of a partial cell is `frac` above the cell's floor, which a
# descending ray meets at my, and 1 - frac under its top, which a rising
# one meets at my; ey is the distance a unit of height costs. A level
# ray descends by the DDA's sign, its my huge, and the sign of my -
# frac * ey says which side of the plane it runs on. A descending ray
# is wet from the plane on (lo), a rising one up to it (hi). The plane
# entry of a descending ray is a top entry, as a top face's is
# (Water.crossed_top).
def plane_fin(solid: U32, water: U32, leaf: U32, floor: U32, +y: U32, +up: Bool, +my: F32, +ey: F32, r: Array<U32> & U32) -> Array<U32> & Column:
  (w, word) = r
  +frac = (U32.to_f32(World.byte_get(word, y)) / 255.0 : F32)
  +sp = (my - Bool.pick(F32, up, (1.0 - frac : F32), frac) * ey : F32)
  (w, Column{solid, water, leaf, floor, Bool.pick(F32, up, (0.0 - inf() : F32), sp), Bool.pick(F32, up, sp, inf())})

def plane_if(part: Bool, w: Array<U32>, solid: U32, water: U32, leaf: U32, floor: U32, +slot: U32, +m: U32, +up: Bool, +my: F32, +ey: F32) -> Array<U32> & Column:
  match part:
    case False{}:
      (w, whole(solid, water, leaf, floor))
    case True{}:
      +y = U32.from_nat(U32.log2(m))
      plane_fin(solid, water, leaf, floor, y, up, my, ey, Array.get(U32, w, Layout.amount_at(slot, y)))

def partial_fin(solid: U32, +water: U32, leaf: U32, floor: U32, +slot: U32, +m: U32, +up: Bool, +my: F32, +ey: F32, r: Array<U32> & U32) -> Array<U32> & Column:
  (w, partial) = r
  plane_if(Util.on((partial .&. water : U32), m), w, solid, water, leaf, floor, slot, m, up, my, ey)

def water_fin(partial: Bool, solid: U32, leaf: U32, floor: U32, +slot: U32, +m: U32, +up: Bool, +my: F32, +ey: F32, r: Array<U32> & U32) -> Array<U32> & Column:
  match partial:
    case False{}:
      (w, water) = r
      (w, whole(solid, water, leaf, floor))
    case True{}:
      (w, water) = r
      partial_fin(solid, water, leaf, floor, slot, m, up, my, ey, Array.get(U32, w, Layout.partial_at(slot)))

def floor_fin(water: Bool, partial: Bool, solid: U32, leaf: U32, +slot: U32, +m: U32, +up: Bool, +my: F32, +ey: F32, r: Array<U32> & U32) -> Array<U32> & Column:
  match water:
    case False{}:
      (w, floor) = r
      (w, whole(solid, 0, leaf, floor))
    case True{}:
      (w, floor) = r
      water_fin(partial, solid, leaf, floor, slot, m, up, my, ey, Array.get(U32, w, Layout.water_at(slot)))

def leaf_fin(water: Bool, partial: Bool, solid: U32, +slot: U32, +m: U32, +up: Bool, +my: F32, +ey: F32, r: Array<U32> & U32) -> Array<U32> & Column:
  (w, leaf) = r
  floor_fin(water, partial, solid, leaf, slot, m, up, my, ey, Array.get(U32, w, Layout.floor_at(slot)))

def solid_fin(water: Bool, partial: Bool, +slot: U32, +m: U32, +up: Bool, +my: F32, +ey: F32, r: Array<U32> & U32) -> Array<U32> & Column:
  (w, solid) = r
  leaf_fin(water, partial, solid, slot, m, up, my, ey, Array.get(U32, w, Layout.leaf_at(slot)))

# the section at a slot as the ray enters the cell of it whose bit is m
def column_words(~water: Bool, ~partial: Bool, w: Array<U32>, +slot: U32, +m: U32, +up: Bool, +my: F32, +ey: F32) -> Array<U32> & Column:
  solid_fin(water, partial, slot, m, up, my, ey, Array.get(U32, w, slot))

# A ray that has gone into the ice sees none of it: ice is not solid to its
# walk, and counts as the water it has gone through (Water.Trace). A lake it
# comes down on out of the air (met) is a block to it: seen through a wall of
# ice it would be as black as it is deep.
def melted(met: Bool, solid: U32, water: U32, leaf: U32, floor: U32, lo: F32, hi: F32, r: Array<U32> & U32) -> Array<U32> & Column:
  (w, all) = r
  +ice = Bool.pick(U32, met, 0, all)
  (w, Column{(solid .&. U32.not(ice) : U32), (water .|. ice : U32), leaf, floor, lo, hi})

def clear_of(clear: Bool, met: Bool, +slot: U32, r: Array<U32> & Column) -> Array<U32> & Column:
  match clear:
    case False{}:
      r
    case True{}:
      (w, words) = r
      Column{solid, water, leaf, floor, lo, hi} = words
      melted(met, solid, water, leaf, floor, lo, hi, Array.get(U32, w, Layout.ice_at(slot)))

# A leaf block the ray comes into between its leaves (src/leaves.bend) is air
# to it: its bit leaves the section's words, which are read again cell by cell.
def parted(solid: U32, water: U32, leaf: U32, floor: U32, lo: F32, hi: F32, +m: U32, r: Array<U32> & U32) -> Array<U32> & Column:
  (w, word) = r
  +keep = U32.not(Bool.pick(U32, Leaves.open(word, Leaves.gaps()), m, 0))
  (w, Column{(solid .&. keep : U32), water, (leaf .&. keep : U32), floor, lo, hi})

def parted_if(leaf_here: Bool, w: Array<U32>, solid: U32, water: U32, leaf: U32, floor: U32, lo: F32, hi: F32, +wind: U32, +q: U32, +m: U32, +axis: U32, +t: F32,
              +mx: F32, +my: F32, +mz: F32, +dx: F32, +dy: F32, +dz: F32) -> Array<U32> & Column:
  match leaf_here:
    case False{}:
      (w, Column{solid, water, leaf, floor, lo, hi})
    case True{}:
      parted(solid, water, leaf, floor, lo, hi, m, Array.get(U32, w, Leaves.word_at(Leaves.level(t),
        Leaves.under(wind, column_of(q), (low_of(q) + U32.from_nat(U32.log2(m)) : U32), (axis - 1 : U32), along(dx, mx, t), along(dy, my, t), along(dz, mz, t)))))

def leafed(+leafy: Bool, +wind: U32, +q: U32, +m: U32, +axis: U32, +t: F32, +mx: F32, +my: F32, +mz: F32, +dx: F32, +dy: F32, +dz: F32,
           r: Array<U32> & Column) -> Array<U32> & Column:
  (w, words) = r
  Column{+solid, water, +leaf, floor, lo, hi} = words
  parted_if(leafy && Util.on((solid .&. leaf : U32), m), w, solid, water, leaf, floor, lo, hi, wind, q, m, axis, t, mx, my, mz, dx, dy, dz)

# The water bit of the cell the ray just left rides in the hit word's bit
# 3, only while the window holds partial water (Water.crossed_top's
# from_water).
def came_wet(partial: Bool, +c: U32) -> Bool:
  match partial:
    case False{}: False{}
    case True{}: Util.on(c, 8)

def keep_wet(partial: Bool, +c: U32, +wet_here: Bool) -> U32:
  match partial:
    case False{}: c
    case True{}: ((c .&. 4294967287) .|. Bool.pick(U32, wet_here, 8, 0) : U32)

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

# The hit word, the window's walk's and the far one's: bits 0 and 1 the face
# met, 0 none, 1 an x side, 2 a top or an underside, 3 a z side; bit 2 the
# water's top met first (Water.top); bit 4 a torch's stick, t then where the
# walk meets the stick, inside the cell, so the meadow's blades before it
# stand over it; and from bit 5 the cell met (cell_word). The point of the hit
# does not say which cell that is: by an edge a float's last bit puts it in
# the one beside.
def side_met(+c: U32) -> U32: (c % 4 : U32)
def torch_met(+c: U32) -> Bool: Util.on(c, 16)

# a cell of the window or of the far map, whose columns lie from 64 west and
# north of the window's on
def cell_word(+x: U32, +y: U32, +z: U32) -> U32:
  ((((x + 64) * 128 + y) * 256 + z + 64) * 32 : U32)

# the cell's height, and its column from there
def y_met(+c: U32) -> U32: (c / 8192 % 128 : U32)
def x_met(+c: U32) -> U32: (c / 1048576 : U32)
def z_met(+c: U32) -> U32: (c / 32 % 256 : U32)

# the column along an axis whose count of the columns left a place holds
def counted(up: Bool, +count: U32) -> U32:
  (Bool.pick(U32, up, U32.not(count), count) .&. 127 : U32)

def dda_end(c: U32, +q: U32, +m: U32, +dx: F32, +dz: F32, t: F32, rim: F32, rim_end: F32, tr: Water.Trace, r: Array<U32> & Column) -> Array<U32> & Ray:
  (w, words) = r
  (w, Ray{(c + cell_word(counted((dx > 0.0 : F32), q), (low_of(q) + U32.from_nat(U32.log2(m)) : U32), counted((dz > 0.0 : F32), (q / 256 : U32))) : U32), t, rim, rim_end, tr})

# A step a cell: the loop ends where the walk does, at its hit or out of the
# window. The 32 lanes of a SIMD group draw one block of 8x4
# pixels (Screen.lane) and leave it close together. Its state, which every
# step carries, is the section's place (place), the distances to the next
# sides and the bit of the height the ray is at, m, which moves one bit a
# step up or down, round into the next section, and is 0 once the walk is
# over with nothing met: at a hit the place and the height stay the cell's.
def dda(~water: Bool, ~partial: Bool, ~clear: Bool, fuel: Nat, go: Bool, +end: F32, +qx: U32, +qz: U32, +dx: F32, +dy: F32, +dz: F32, +ex: F32, +ey: F32, +ez: F32, +leafy: Bool, +wind: U32,
        +q: U32, +mx: F32, +my: F32, +mz: F32, +m: U32, +axis: U32, +c: U32, +t: F32, +rim: F32, +rim_end: F32, +tr: Water.Trace, r: Array<U32> & Column) -> Array<U32> & Ray:
  match fuel:
    case 0n:
      dda_end(c, q, m, dx, dz, t, rim, rim_end, tr, r)
    case 1n+f:
      match go:
        case False{}:
          dda_end(c, q, m, dx, dz, t, rim, rim_end, tr, r)
        case True{}:
          (w, words) = r
          Column{+solid, +wets, +leaf, +floor, +lo, +hi} = words
          +up = (dy > 0.0 : F32)
          +block = Util.on(solid, m)
          +stop = stopped(Util.on((solid .|. leaf : U32), m), block, t, mx, my, mz, dx, dy, dz, ex, ey, ez)
          +here = (stop >= 0.0 : F32)
          +ux = (mx < my : F32) && (mx < mz : F32)
          +uy = Bool.not(here || ux) && (my < mz : F32)
          +rm = Bool.pick(U32, up, (m * 2 + m / 2147483648 : U32), (m / 2 + m * 2147483648 : U32))
          +past = uy && Util.on(rm, Bool.pick(U32, up, 1, 2147483648))
          +nq = (q + Bool.pick(U32, here, 0, Bool.pick(U32, ux, qx, Bool.pick(U32, uy, Bool.pick(U32, past, go_y(up), 0), qz))) : U32)
          +nmy = Bool.pick(F32, uy, (my + ey : F32), my)
          +out = past && round(nq, up)
          +nt = Bool.pick(F32, here, (t + stop : F32), F32.min(mx, F32.min(my, mz)))
          +nm = Bool.pick(U32, out || Bool.not(within(nq)) || (nt >= end : F32), 0, Bool.pick(U32, uy, rm, m))
          +ws = seg_start(partial, t, lo)
          +we = seg_end(partial, nt, hi)
          +wet = Util.on(wets, m) && (ws < we : F32)
          +over = Util.on(floor, m)
            && Bool.pick(Bool, up, ((my - t : F32) > ((1.0 - Grass.top()) * ey : F32) : F32), ((my - nt : F32) < (Grass.top() * ey : F32) : F32))
          +nmx = Bool.pick(F32, ux, (mx + ex : F32), mx)
          +nmz = Bool.pick(F32, ux || uy, mz, (mz + ez : F32))
          +side = Bool.pick(U32, ux, 1, Bool.pick(U32, uy, 2, 3))
          dda(~water, ~partial, ~clear, f, Bool.not(here) && (nm > 0 : U32), end, qx, qz, dx, dy, dz, ex, ey, ez, leafy, wind, nq, nmx, nmy, nmz, nm, side,
              Water.crossed_top(water, wet, t, ws, we, U32.is_eq(axis, 2) && Bool.not(up), tr, came_wet(partial, c),
                keep_wet(partial, Bool.pick(U32, here, (c .|. axis .|. Bool.pick(U32, block, 0, 16) : U32), c), Util.on(wets, m))),
              nt, Bool.pick(F32, over && (rim < 0.0 : F32), t, rim), Bool.pick(F32, over, nt, rim_end),
              Water.crossed(water, wet, ws, we, tr),
              leafed(leafy && Bool.not(here), wind, nq, nm, side, nt, nmx, nmy, nmz, dx, dy, dz, clear_of(clear, U32.is_eq(side, 2) && Bool.not(up || Util.on(wets, m)), slot_of(nq), column_words(~water, ~partial, w, slot_of(nq), nm, up, nmy, ey))))

# where a ray leaves the window's columns by a side: a walk in the window
# goes on over the far map from there, since past it the window holds
# nothing, and a block near the side would lose what lies beyond it
def side_exit(+o: F32, +d: F32) -> F32:
  (Bool.pick(F32, (d > 0.0 : F32), (128.0 - o : F32), (0.0 - o : F32)) / Util.rate(d) : F32)

def window_exit(+ox: F32, +oz: F32, +dx: F32, +dz: F32) -> F32:
  F32.min(side_exit(ox, dx), side_exit(oz, dz))

# ---------- the span: where the window may hold what a ray meets ----------
# The ring's squares of 8 x 8 places each know how high their columns reach
# (World.crest_at). Square by square along the ray, lo is where it first
# dips under a crest and hi where it last rises over one, for one that
# climbs; a ray that goes down may meet something all the way from lo, and
# one that never dips walks nothing at all.
type Span is Data:
  Span{lo: F32, hi: F32}

def crest_read(w: Array<U32>, +base: U32, +cx: F32, +cz: F32) -> Array<U32> & U32:
  Array.get(U32, w, World.crest_at((base + F32.to_u32(cx) * 128 + F32.to_u32(cz) : U32)))

def span_end(lo: F32, hi: F32, r: Array<U32> & U32) -> Array<U32> & Span:
  (w, crest) = r
  (w, Span{lo, hi})

# a step from the column (cx, cz) the ray is in at t, across its square:
# the square's first column is its place's multiple of 8 on each axis
def span(fuel: Nat, go: Bool, +base: U32, +ln: Util.Line, +ix: F32, +iz: F32, +cx: F32, +cz: F32, +t: F32, +lo: F32, +hi: F32, r: Array<U32> & U32) -> Array<U32> & Span:
  match fuel:
    case 0n:
      span_end(lo, hi, r)
    case 1n+f:
      match go:
        case False{}:
          span_end(lo, hi, r)
        case True{}:
          Util.Line{ox, +oy, oz, +dx, +dy, +dz} = ln
          (w, crest) = r
          +place = (base + F32.to_u32(cx) * 128 + F32.to_u32(cz) : U32)
          +kx = (cx - U32.to_f32((place / 128 % 8 : U32)) : F32)
          +kz = (cz - U32.to_f32((place % 8 : U32)) : F32)
          +tx = ((kx + Bool.pick(F32, (dx > 0.0 : F32), 8.0, 0.0) - ox) * ix : F32)
          +tz = ((kz + Bool.pick(F32, (dz > 0.0 : F32), 8.0, 0.0) - oz) * iz : F32)
          +ux = (tx < tz : F32)
          +nt = F32.min(tx, tz)
          +y1 = (oy + dy * nt : F32)
          +low = (F32.min((oy + dy * t : F32), y1) < U32.to_f32(crest) : F32)
          +nx = Bool.pick(F32, ux, (kx + Bool.pick(F32, (dx > 0.0 : F32), 8.0, (0.0 - 1.0 : F32)) : F32), F32.clamp(F32.floor((ox + dx * nt : F32)), kx, (kx + 7.0 : F32)))
          +nz = Bool.pick(F32, ux, F32.clamp(F32.floor((oz + dz * nt : F32)), kz, (kz + 7.0 : F32)), (kz + Bool.pick(F32, (dz > 0.0 : F32), 8.0, (0.0 - 1.0 : F32)) : F32))
          +on = inside(128.0, nx, nz) && Bool.pick(Bool, (dy > 0.0 : F32), (y1 < Heights.roof() : F32), Bool.not(low))
          span(f, on, base, ln, ix, iz, nx, nz, nt, Bool.pick(F32, low, F32.min(lo, t), lo), Bool.pick(F32, low, Bool.pick(F32, (dy > 0.0 : F32), nt, inf()), hi),
            crest_read(w, base, Bool.pick(F32, on, nx, 0.0), Bool.pick(F32, on, nz, 0.0)))

def spanned(w: Array<U32>, +base: U32, +ln: Util.Line) -> Array<U32> & Span:
  Util.Line{+ox, +oy, +oz, +dx, +dy, +dz} = ln
  +cx = F32.floor(ox)
  +cz = F32.floor(oz)
  span(40n, True{}, base, ln, (1.0 / Util.rate(dx) : F32), (1.0 / Util.rate(dz) : F32), cx, cz, 0.0, inf(), (0.0 - 1.0 : F32), crest_read(w, base, cx, cz))

# The walk of a ray from p, t0 along it from its origin o (p = o + d t0):
# the eye's from the eye, the mirror's from the water's surface. Its
# crossings and its rim are distances from o, and it goes no further than end.
def walk_to(~water: Bool, ~partial: Bool, ~clear: Bool, fuel: Nat, w: Array<U32>, +base: U32, +fl: U32, wind: U32,
              +ln: Util.Line, +t0: F32, +end: F32) -> Array<U32> & Ray:
  Util.Line{px, py, pz, dx, dy, dz} = ln
  +vx = F32.floor(px)
  +vy = F32.floor(F32.max(py, 0.0))
  +vz = F32.floor(pz)
  +ax = Util.pace(dx)
  +ay = Util.pace(dy)
  +az = Util.pace(dz)
  +my = (t0 + Util.to_side(dy, py, vy) / ay : F32)
  +in = inside(128.0, vx, vz)
  +m = Bool.pick(U32, in, Util.bit(F32.to_u32(vy)), 0)
  +q = place(in, (dx > 0.0 : F32), (dz > 0.0 : F32), base, F32.to_u32(vx), F32.to_u32(vy), F32.to_u32(vz))
  dda(~water, ~partial, ~clear, fuel, True{}, end, go_x((dx > 0.0 : F32)), go_z((dz > 0.0 : F32)), dx, dy, dz, (1.0 / ax : F32), (1.0 / ay : F32), (1.0 / az : F32), Util.on(fl, Looks.holes()), wind, q,
    (t0 + Util.to_side(dx, px, vx) / ax : F32), my,
    (t0 + Util.to_side(dz, pz, vz) / az : F32), m, 2, 0, t0, (0.0 - 1.0 : F32), 0.0, Water.no_water(),
    clear_of(clear, False{}, slot_of(q), column_words(~water, ~partial, w, slot_of(q), m, (dy > 0.0 : F32), my, (1.0 / ay : F32))))

def walk_from(~water: Bool, ~partial: Bool, ~clear: Bool, fuel: Nat, w: Array<U32>, +base: U32, +fl: U32, wind: U32, ln: Util.Line, +t0: F32) -> Array<U32> & Ray:
  walk_to(~water, ~partial, ~clear, fuel, w, base, fl, wind, ln, t0, inf())

# The eye's walk, over its span, with steps for 65 columns each way, the
# window's half, and for its 128 heights: a ray that ran out of them inside
# the window would see the far map, which no edit reaches, where a wall
# stands. Past the span the window holds nothing for the ray, which is then
# at the window's side.
def over_span(+hi: F32, +ln: Util.Line, r: Array<U32> & Ray) -> Array<U32> & Ray:
  Util.Line{ox, oy, oz, dx, dy, dz} = ln
  (w, ray) = r
  Ray{+c, +t, rim, rim_end, tr} = ray
  (w, Ray{c, Bool.pick(F32, U32.is_eq(side_met(c), 0) && (t >= hi : F32), window_exit(ox, oz, dx, dz), t), rim, rim_end, tr})

def eye_if(~water: Bool, ~partial: Bool, some: Bool, +lo: F32, +hi: F32, w: Array<U32>, +base: U32, +fl: U32, +wind: U32, +ln: Util.Line) -> Array<U32> & Ray:
  match some:
    case False{}:
      Util.Line{ox, oy, oz, dx, dy, dz} = ln
      (w, Ray{0, window_exit(ox, oz, dx, dz), (0.0 - 1.0 : F32), 0.0, Water.no_water()})
    case True{}:
      Util.Line{ox, oy, oz, dx, dy, dz} = ln
      +t0 = F32.max((lo - 0.01 : F32), 0.0)
      over_span(hi, ln, walk_to(~water, ~partial, ~False{}, 260n, w, base, fl, wind,
        Util.Line{(ox + dx * t0 : F32), (oy + dy * t0 : F32), (oz + dz * t0 : F32), dx, dy, dz}, t0, hi))

def eye_in(~water: Bool, ~partial: Bool, +base: U32, +fl: U32, wind: U32, ln: Util.Line, r: Array<U32> & Span) -> Array<U32> & Ray:
  (w, s) = r
  Span{+lo, +hi} = s
  eye_if(~water, ~partial, (lo < inf() : F32), lo, hi, w, base, fl, wind, ln)

def eye(~water: Bool, ~partial: Bool, w: Array<U32>, +base: U32, +fl: U32, wind: U32, +ln: Util.Line) -> Array<U32> & Ray:
  eye_in(~water, ~partial, base, fl, wind, ln, spanned(w, base, ln))

# ---------- the glance: the sun's walk over the solid bits ----------
# The walk towards the sun, or the moon once it has set, for a shadow and
# the shafts. It always climbs, and under 32 cells, so a step crosses a
# column, seen as the 32 heights from the one the ray starts at (low): the
# heights the ray passes in it are a run of bits, and the way is closed if
# a block stands in that run, but for the leaves' holes (Leaves.open; 0 opens
# none). Every ray of the frame climbs at one rate, so the walk
# takes the steps the cells of its reach need (columns), the same in every
# lane, whatever it meets. It ends n cells on, a side or a floor crossed
# into each: end is the last's place over low in the column, one less a
# column on. It says whether the way is closed.

# What it keeps to all its way: the height it starts from, in its cell and the
# cell, its rates, how far along it a column is each way, how high the leaves'
# holes reach and the clock that moves them.
type Climb is Data:
  Climb{low: U32, oy: F32, dx: F32, dy: F32, dz: F32, ex: F32, ez: F32, open: U32, wind: U32}

# the columns that n cells of a ray cross, the first and one more with them
def columns(+n: F32, +dx: F32, +dy: F32, +dz: F32) -> Nat:
  +h = (F32.abs(dx) + F32.abs(dz) : F32)
  U32.to_nat(F32.to_u32((1.0 + F32.min((1.0 + n * h / (h + dy) : F32), n) : F32)))

# 32 heights from the kth of a section on, out of its mask and of the next's
def spliced(+mask: U32, +over: U32, +k: U32) -> U32:
  (U32.shrn(mask, U32.to_nat(k)) .|. U32.shln(over, U32.to_nat((32 - k : U32))) : U32)

# The word of the leaves' skin where the ray comes into the lowest of the cells of
# the run: by its floor, or by the side the walk came into the column by, at t0.
def leaf_word(k: Climb, +cells: U32, +t0: F32, +axis: U32, +s: U32, +mx: F32, +mz: F32) -> U32:
  Climb{low, +oy, +dx, +dy, +dz, ex, ez, open, wind} = k
  +h = (low + U32.from_nat(U32.log2((cells .&. (0 - cells) : U32))) : U32)
  +y = U32.to_f32(h)
  +tp = ((y - oy) / dy : F32)
  +t = F32.max(tp, t0)
  Leaves.word_at(3, Leaves.under(wind, s, h, Bool.pick(U32, (tp >= t0 : F32) || (t0 <= 0.0 : F32), 1, axis),
    along(dx, mx, t), F32.clamp((oy + dy * t - y : F32), 0.0, 1.0), along(dz, mz, t)))

# whether a leaf cell of the run closes the way
def leaves_shut(n: Nat, more: Bool, +shut: Bool, +k: Climb, +cells: U32, +t0: F32, +axis: U32, +s: U32, +mx: F32, +mz: F32, r: Array<U32> & U32) -> Array<U32> & Bool:
  match n:
    case 0n:
      (w, word) = r
      (w, shut)
    case 1n+m:
      match more:
        case False{}:
          (w, word) = r
          (w, shut)
        case True{}:
          Climb{low, oy, dx, dy, dz, ex, ez, open, wind} = k
          (w, word) = r
          +closed = Bool.not(Leaves.open(word, open))
          +rest = (cells .&. (cells - 1) : U32)
          leaves_shut(m, (rest > 0 : U32) && Bool.not(closed), closed, k, rest, t0, axis, s, mx, mz, Array.get(U32, w, leaf_word(k, rest, t0, axis, s, mx, mz)))

def shut_by(leaves: Bool, hard: Bool, +k: Climb, +cells: U32, +q: U32, +mx: F32, +mz: F32, w: Array<U32>) -> Array<U32> & Bool:
  match leaves:
    case False{}:
      (w, hard)
    case True{}:
      Climb{low, oy, dx, dy, dz, +ex, +ez, open, wind} = k
      +t0 = F32.max(F32.max((mx - ex : F32), (mz - ez : F32)), 0.0)
      +axis = Bool.pick(U32, (mx - ex > mz - ez : F32), 0, 2)
      leaves_shut(32n, True{}, False{}, k, cells, t0, axis, column_of(q), mx, mz, Array.get(U32, w, leaf_word(k, cells, t0, axis, column_of(q), mx, mz)))

def looked_fin(+go: Bool, +k: Climb, +q: U32, +run: U32, +mx: F32, +mz: F32, r: Array<U32> & Util.Four) -> Array<U32> & Bool:
  Climb{+low, oy, dx, dy, dz, ex, ez, +open, wind} = k
  (w, f) = r
  Util.Four{bits, leaf, over, over_leaf} = f
  +at = (low % 32 : U32)
  +cells = Bool.pick(U32, go && within(q), (spliced(bits, over, at) .&. run : U32), 0)
  +hard = ((cells .&. U32.not(Bool.pick(U32, (open > 0 : U32), spliced(leaf, over_leaf, at), 0))) > 0 : U32)
  shut_by((cells > 0 : U32) && Bool.not(hard), hard, k, cells, q, mx, mz, w)

# whether the blocks of the column at q close the way, those of the run of
# heights the ray passes there, none past the window's sides
def looked(+go: Bool, +k: Climb, +q: U32, +run: U32, +mx: F32, +mz: F32, w: Array<U32>) -> Array<U32> & Bool:
  looked_fin(go, k, q, run, mx, mz, Util.fours(w, slot_of(q), Layout.leaf_at(slot_of(q)), Layout.over_at(slot_of(q)), (Layout.over_at(slot_of(q)) + 1 : U32)))

# the bit of the height at which the ray leaves the column, the cell `end` over
# low at the most
def left_at(k: Climb, +mx: F32, +mz: F32, +end: U32) -> U32:
  Climb{low, oy, dx, dy, dz, ex, ez, open, wind} = k
  Util.bit(U32.min((F32.to_u32((oy + dy * F32.min(mx, mz) : F32)) - low : U32), end))

def kept_shut(shut: Bool, r: Array<U32> & Bool) -> Array<U32> & Bool:
  (w, here) = r
  (w, shut || here)

def glance(fuel: Nat, +qx: U32, +qz: U32, +k: Climb, +q: U32, +mx: F32, +mz: F32, +top: U32, +end: U32, r: Array<U32> & Bool) -> Array<U32> & Bool:
  match fuel:
    case 0n:
      r
    case 1n+f:
      Climb{low, oy, dx, dy, dz, ex, ez, open, wind} = k
      (w, +shut) = r
      +ux = (mx < mz : F32)
      +nq = (q + Bool.pick(U32, ux, qx, qz) : U32)
      +nmx = Bool.pick(F32, ux, (mx + ex : F32), mx)
      +nmz = Bool.pick(F32, ux, mz, (mz + ez : F32))
      +next = left_at(k, nmx, nmz, end)
      glance(f, qx, qz, k, nq, nmx, nmz, next, (end - 1 : U32), kept_shut(shut, looked(Bool.not(shut), k, nq, (next * 2 - top : U32), nmx, nmz, w)))

# the glance over n cells from o
def run_glance(+n: F32, w: Array<U32>, +base: U32, +ln: Util.Line, +open: U32, +wind: U32) -> Array<U32> & Bool:
  Util.Line{ox, oy, oz, dx, dy, dz} = ln
  +vx = F32.floor(ox)
  +vz = F32.floor(oz)
  +ex = (1.0 / Util.pace(dx) : F32)
  +ez = (1.0 / Util.pace(dz) : F32)
  +low = F32.to_u32(oy)
  +q = place(inside(128.0, vx, vz) && (low < Heights.top() : U32), (dx > 0.0 : F32), (dz > 0.0 : F32), base, F32.to_u32(vx), low, F32.to_u32(vz))
  +mx = (Util.to_side(dx, ox, vx) * ex : F32)
  +mz = (Util.to_side(dz, oz, vz) * ez : F32)
  +end = (F32.to_u32((oy + n : F32)) - low : U32)
  +k : Climb = Climb{low, oy, dx, dy, dz, ex, ez, open, wind}
  +top = left_at(k, mx, mz, end)
  glance(columns(n, dx, dy, dz), go_x((dx > 0.0 : F32)), go_z((dz > 0.0 : F32)), k, q, mx, mz, top, (end - 1 : U32),
    looked(True{}, k, q, (top * 2 - 1 : U32), mx, mz, w))

# how far along a ray lie the blocks it crosses, counted along the axes
def reach_of(+blocks: F32, +dx: F32, +dy: F32, +dz: F32) -> F32:
  (blocks / (F32.abs(dx) + F32.abs(dy) + F32.abs(dz)) : F32)

# The sun's way from o, out of a cell so dark of the sky (src/dark.bend):
# none from one its light does not come to. The glance climbs some eleven
# blocks by the morning's sun, and a cave's mouth or a pit under a roof may be
# higher: from a cell further from the sky than a canopy's leaves are (over
# 3), a second one goes on from where the first surely reached.
def way_on(on: Bool, shut: Bool, +t: F32, w: Array<U32>, +base: U32, +ln: Util.Line, +open: U32, +wind: U32) -> Array<U32> & Bool:
  match on:
    case False{}:
      (w, shut)
    case True{}:
      Util.Line{ox, oy, oz, +lx, +ly, +lz} = ln
      run_glance(23.0, w, base, Util.Line{(ox + lx * t : F32), (oy + ly * t : F32), (oz + lz * t : F32), lx, ly, lz}, open, wind)

def way_fin(+deep: Bool, +n: F32, +base: U32, +ln: Util.Line, +open: U32, +wind: U32, r: Array<U32> & Bool) -> Array<U32> & Bool:
  Util.Line{ox, oy, oz, lx, ly, lz} = ln
  (w, +shut) = r
  way_on(deep && Bool.not(shut), shut, reach_of((n - 2.0 : F32), lx, ly, lz), w, base, ln, open, wind)

def way_in(lit: Bool, +n: F32, +deep: Bool, w: Array<U32>, +base: U32, +ln: Util.Line, +open: U32, +wind: U32) -> Array<U32> & Bool:
  match lit:
    case False{}:
      (w, True{})
    case True{}:
      way_fin(deep, n, base, ln, open, wind, run_glance(n, w, base, ln, open, wind))

# whether the way is closed, over n cells and more
def way(+n: F32, +base: U32, +ln: Util.Line, +open: U32, +wind: U32, r: Array<U32> & U32) -> Array<U32> & Bool:
  (w, +m) = r
  way_in((m < 15 : U32), n, (m > 3 : U32), w, base, ln, open, wind)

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
# the ray's. With the hit word, the column's.

# what a walk met, in the window or over the far map (distant): the hit
# word, the far column's, the distance
type Met is Data:
  Met{distant: Bool, word: U32, hit: U32, t: F32, water: Water.Trace}

def far_read(w: Array<U32>, +cx: F32, +cz: F32) -> Array<U32> & U32:
  Array.get(U32, w, World.far_at(F32.to_u32(cx), F32.to_u32(cz)))

# The cell met is of the column (cx, cz), counted from the map's corner (a
# cell too), and of the height y of a side; a top's or an underside's is past
# the plane the ray came to.
def far_end(+hit: U32, +corner: U32, +cx: F32, +cz: F32, +dy: F32, +y: F32, +t: F32, tr: Water.Trace, r: Array<U32> & U32) -> Array<U32> & Met:
  (w, word) = r
  +past = Bool.pick(F32, U32.is_eq(hit, 2), (0.5 * Util.sign(dy) : F32), 0.0)
  (w, Met{True{}, word, (hit + cell_word(F32.to_u32(cx), F32.to_u32((y + past : F32)), F32.to_u32(cz)) - corner : U32), t, tr})

# the column a skip lands in along the axis it did not cross: the
# ray's, kept inside the cell it crossed, the float's error aside
def clamp4(+k: F32, +p: F32) -> F32:
  F32.clamp(F32.floor(p), k, (k + 3.0 : F32))

# a step from the column (cx, cz) the ray is in at t: the distances to
# the column's and the cell's far planes along x and z (ix, iz the
# inverse steps, px1, pz1 one where the step is positive)
def far(fuel: Nat, go: Bool, +fox: F32, +foz: F32, +dx: F32, +dz: F32, +ix: F32, +iz: F32, +px1: F32, +pz1: F32,
        +oy: F32, +dy: F32, +iy: F32, +corner: U32, +end: F32, +t: F32, +on: Bool, +tr: Water.Trace, +ax: U32, +hit: U32, +cx: F32, +cz: F32, r: Array<U32> & U32) -> Array<U32> & Met:
  match fuel:
    case 0n:
      far_end(hit, corner, cx, cz, dy, (oy + dy * t : F32), t, tr, r)
    case 1n+f:
      match go:
        case False{}:
          far_end(hit, corner, cx, cz, dy, (oy + dy * t : F32), t, tr, r)
        case True{}:
          (w, +word) = r
          +sea = World.far_sea(word)
          +run = U32.to_f32(World.far_solid_top(word))
          +lb = U32.to_f32(World.far_low(word))
          +lt = U32.to_f32(World.far_top(word))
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
          +skip = (F32.min(y0, (oy + dy * tk : F32)) >= U32.to_f32(World.far_cell(word)) : F32)
          +side = Bool.not(skip) && ((y0 < run : F32) || ((y0 >= lb : F32) && (y0 < lt : F32)))
          +free = Bool.not(skip) && Bool.not(side)
          +roof = free && (y0 >= lt : F32) && (y1 < lt : F32) && (lt > lb : F32)
          +under = free && (y0 < lb : F32) && (y1 >= lb : F32) && (lt > lb : F32)
          +flat = roof || under || (free && (y1 < run : F32))
          +nt = Bool.pick(F32, skip, tk, Bool.pick(F32, side, t, Bool.pick(F32, flat, ((Bool.pick(F32, roof, lt, Bool.pick(F32, under, lb, run)) - oy) * iy : F32), tc)))
          +ts = ((Heights.level() - oy) * iy : F32)
          +ws = Bool.pick(F32, (y0 < Heights.level() : F32), t, ts)
          +wn = Bool.pick(F32, ((oy + dy * nt : F32) < Heights.level() : F32), nt, ts)
          +ntr = Water.crossed(on, sea && (ws < wn : F32), ws, wn, tr)
          +ux = Bool.pick(Bool, skip, (tkx < tkz : F32), (tcx < tcz : F32))
          +met = side || flat
          +ncx = Bool.pick(F32, met, cx, Bool.pick(F32, ux, Bool.pick(F32, skip, (kx - 1.0 + 5.0 * px1 : F32), (cx - 1.0 + 2.0 * px1 : F32)), Bool.pick(F32, skip, clamp4(kx, (fox + dx * tk : F32)), cx)))
          +ncz = Bool.pick(F32, met, cz, Bool.pick(F32, ux, Bool.pick(F32, skip, clamp4(kz, (foz + dz * tk : F32)), cz), Bool.pick(F32, skip, (kz - 1.0 + 5.0 * pz1 : F32), (cz - 1.0 + 2.0 * pz1 : F32))))
          far(f, Bool.not(met) && (nt < end : F32) && Water.clear(ntr),
              fox, foz, dx, dz, ix, iz, px1, pz1, oy, dy, iy, corner, end, nt, on, ntr, Bool.pick(U32, ux, 1, 3), Bool.pick(U32, side, ax, Bool.pick(U32, flat, 2, 0)), ncx, ncz, far_read(w, ncx, ncz))

# how far a coordinate lies from the grid's nearest plane
def off_grid(+q: F32) -> F32:
  F32.abs((q - F32.floor((q + 0.5 : F32)) : F32))

# from the window's walk's end: the map's coordinates of the
# eye and of the column a hair on. The window's walk ends on the plane it
# last crossed, into a cell it did not test: the far walk may start
# inside a block, and names the face it came in through by that plane
# (2 y, 1 x, 3 z, as its hit word has it), a top where the ray came down onto it
def run_far(fuel: Nat, w: Array<U32>, +fm: U32, +ln: Util.Line, +t0: F32, +end: F32, +on: Bool, tr: Water.Trace) -> Array<U32> & Met:
  Util.Line{ox, oy, oz, dx, dy, dz} = ln
  +bx = U32.to_f32((fm / 256 + 256 : U32))
  +bz = U32.to_f32((fm % 256 + 256 : U32))
  +fox = (ox + 64.0 + bx : F32)
  +foz = (oz + 64.0 + bz : F32)
  +cx = F32.floor((fox + dx * (t0 + 0.003) : F32))
  +cz = F32.floor((foz + dz * (t0 + 0.003) : F32))
  +px1 = Bool.pick(F32, (dx > 0.0 : F32), 1.0, 0.0)
  +pz1 = Bool.pick(F32, (dz > 0.0 : F32), 1.0, 0.0)
  +ix = (1.0 / Util.rate(dx) : F32)
  +iz = (1.0 / Util.rate(dz) : F32)
  +iy = (1.0 / Util.rate(dy) : F32)
  +last = F32.min(F32.min(end, ((Bool.pick(F32, (dy > 0.0 : F32), Heights.roof(), 0.0) - oy) * iy : F32)),
    F32.min(((256.0 * px1 + bx - fox) * ix - 0.001 : F32), ((256.0 * pz1 + bz - foz) * iz - 0.001 : F32)))
  +ex = off_grid((fox + dx * t0 : F32))
  +ey = off_grid((oy + dy * t0 : F32))
  +ez = off_grid((foz + dz * t0 : F32))
  far(fuel, (t0 < last : F32) && inside(256.0, (cx - bx : F32), (cz - bz : F32)), fox, foz, dx, dz, ix, iz, px1, pz1, oy, dy, iy, cell_word((fm / 256 + 256 : U32), 0, (fm % 256 + 256 : U32)), last, t0, on, tr,
      Bool.pick(U32, (ey < F32.min(ex, ez) : F32), 2, Bool.pick(U32, (ex < ez : F32), 1, 3)), 0, cx, cz, far_read(w, cx, cz))

def far_shadow(r: Array<U32> & Met) -> Array<U32> & Bool:
  (w, m) = r
  Met{distant, word, hit, t, tr} = m
  (w, (side_met(hit) > 0 : U32))

def shadow_past(past: Bool, shut: Bool, fuel: Nat, w: Array<U32>, +fm: U32, +ln: Util.Line, +t0: F32, +end: F32) -> Array<U32> & Bool:
  match past:
    case False{}:
      (w, shut)
    case True{}:
      far_shadow(run_far(fuel, w, fm, ln, t0, end, False{}, Water.no_water()))

# a glance that met nothing goes on over the far map where its reach lies
# past the window's side, and a far block's starts there
def shadow_fin(+distant: Bool, +fm: U32, +ln: Util.Line, r: Array<U32> & Bool) -> Array<U32> & Bool:
  Util.Line{ox, oy, oz, lx, ly, lz} = ln
  (w, +shut) = r
  +t = reach_of(21.0, lx, ly, lz)
  shadow_past(Bool.not(shut) && (distant || Bool.not(inside(128.0, (ox + lx * t : F32), (oz + lz * t : F32)))), shut, 24n, w, fm, ln,
    Bool.pick(F32, distant, 0.0, window_exit(ox, oz, lx, lz)), t)

# how much of the sun a walk towards it lets through
def clear(r: Array<U32> & Bool) -> Array<U32> & F32:
  (w, shut) = r
  (w, Bool.pick(F32, shut, 0.0, 1.0))

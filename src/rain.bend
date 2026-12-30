import Base
import ./util.bend as Util
import ./sky.bend as Sky
import ./world.bend as World
import ./water.bend as Water
import ./clouds.bend as Clouds

# RAIN: under a heavy sky, from the cloud over the eye, drops fall in the
# world, three a column: thin vertical streaks at places in the column its
# hashes choose, falling with the clock. A ray walks the columns about the
# eye and shows the drops it passes close to, in front of what it met or
# of the water's surface, and only under the open sky: a block anywhere
# over a drop keeps it dry. Being in the world, a drop is wide near the
# eye and thin far from it, and the eye walks past it.

# how hard it rains: none under a weather of 0.62, all of it from 0.9
def amount(+wx: F32) -> F32:
  F32.clamp(((wx - 0.62) * 3.5 : F32), 0.0, 1.0)

# how hard it rains, with the look on
def falling(on: Bool, +ck: Clouds.Now) -> F32:
  match on:
    case False{}:
      0.0
    case True{}:
      amount(Clouds.heavy(ck))

# A drop as a word, 0 for none, else bit 0, its place i among its column's
# three (bits 1..2), the column in the window (3..9 its z, 10..16 its x)
# and the height of the column's highest block, which keeps dry what is
# under it (17..21, 0 in a column with none).
def word(+i: U32, +cx: U32, +cz: U32, +top: U32) -> U32:
  (1 + i * 2 + cz * 8 + cx * 1024 + top * 131072 : U32)

def nth(+drop: U32) -> U32: (drop / 2 % 4 : U32)

def row(+drop: U32) -> U32: (drop / 8 % 128 : U32)

def col(+drop: U32) -> U32: (drop / 1024 % 128 : U32)

def roof(+drop: U32) -> U32: (drop / 131072 : U32)

# The drops a ray may meet, or a tile's rays, the six nearest, the last
# met first.
type Drops is Data:
  Drops{a: U32, b: U32, c: U32, d: U32, e: U32, f: U32}

def none() -> Drops: Drops{0, 0, 0, 0, 0, 0}

def push(on: Bool, d: Drops, +word: U32) -> Drops:
  Drops{+a, +b, +c, +e, +f, +g} = d
  +put = on && U32.is_eq(g, 0)
  Drops{Bool.pick(U32, put, word, a), Bool.pick(U32, put, a, b), Bool.pick(U32, put, b, c), Bool.pick(U32, put, c, e), Bool.pick(U32, put, e, f),
    Bool.pick(U32, put, f, g)}

# where a drop hashed h falls in its column's row of c, off its middle
def place(+c: U32, +h: U32) -> F32:
  (U32.to_f32(c) + 0.1 + U32.to_f32((h % 256 : U32)) * 0.0031372549 : F32)

# where in its 3 blocks between two drops a line is at the height y: a drop
# is a streak 0.9 long
def turn(+y: F32, +h: U32) -> F32:
  Util.fracf((y * 0.33333334 + U32.to_f32((h / 65536 % 256 : U32)) * 0.0039215689 : F32))

# whether the rays about one, `spread` of a block apart a block along it,
# can show the drop hashed h of the column (cx, cz): there if h's top byte
# falls under `much`, on its line under the open sky (top the highest
# block's height)
def close(+h: U32, +cx: U32, +cz: U32, +ox: F32, +oy: F32, +oz: F32, +dx: F32, +dy: F32, +dz: F32,
          +inv: F32, +fall: F32, +much: F32, +top: F32, +spread: F32) -> Bool:
  +qx = place(cx, h)
  +qz = place(cz, (h / 256 : U32))
  +s = (((qx - ox) * dx + (qz - oz) * dz) * inv : F32)
  +ex = (ox + dx * s - qx : F32)
  +ez = (oz + dz * s - qz : F32)
  +wide = (0.02 + spread * s : F32)
  +tall = (spread * s * inv : F32)
  +y = (oy + dy * s : F32)
  (s > 0.8 : F32) && (s < 11.77 : F32) && ((ex * ex + ez * ez : F32) < (wide * wide : F32) : F32)
    && (turn((y + fall + tall : F32), h) < (0.3 + tall * 0.6666667 : F32) : F32)
    && (top < (y + tall + 1.0 : F32) : F32) && (U32.to_f32((h / 16777216 : U32)) * 0.00390625 < much : F32)

# the column's three drops, those close to the ray kept
def column(+key: U32, +cx: U32, +cz: U32, +ox: F32, +oy: F32, +oz: F32, +dx: F32, +dy: F32, +dz: F32,
           +inv: F32, +fall: F32, +much: F32, +spread: F32, d: Drops, +mask: U32) -> Drops:
  +high = U32.from_nat(U32.log2(mask))
  +top = U32.to_f32(high)
  push(close(Sky.star_hash(key, 103), cx, cz, ox, oy, oz, dx, dy, dz, inv, fall, much, top, spread),
    push(close(Sky.star_hash(key, 102), cx, cz, ox, oy, oz, dx, dy, dz, inv, fall, much, top, spread),
      push(close(Sky.star_hash(key, 101), cx, cz, ox, oy, oz, dx, dy, dz, inv, fall, much, top, spread), d, word(0, cx, cz, high)), word(1, cx, cz, high)), word(2, cx, cz, high))

# the columns the ray crosses from the eye's, as the render's walk does in
# three: tx and tz the ray's distance to the next side along x and along
# z, ux and uz the distance between sides, stx and stz the step (1, or -1
# as a word); each column's mask is read for its drops' roof
def walk(fuel: Nat, +cx: U32, +cz: U32, +tx: F32, +tz: F32, +ux: F32, +uz: F32, +stx: U32, +stz: U32, +base: U32,
         +ox: F32, +oy: F32, +oz: F32, +dx: F32, +dy: F32, +dz: F32, +inv: F32, +fall: F32, +much: F32, +spread: F32,
         d: Drops, r: Array<U32> & U32) -> Array<U32> & Drops:
  match fuel:
    case 0n:
      (w, mask) = r
      (w, column(Water.lattice(base, cx, cz), cx, cz, ox, oy, oz, dx, dy, dz, inv, fall, much, spread, d, mask))
    case 1n+f:
      (w, mask) = r
      nd = column(Water.lattice(base, cx, cz), cx, cz, ox, oy, oz, dx, dy, dz, inv, fall, much, spread, d, mask)
      +xs = (tx < tz : F32)
      +nx = Bool.pick(U32, xs, (cx + stx : U32), cx)
      +nz = Bool.pick(U32, xs, cz, (cz + stz : U32))
      walk(f, nx, nz, Bool.pick(F32, xs, (tx + ux : F32), tx), Bool.pick(F32, xs, tz, (tz + uz : F32)), ux, uz, stx, stz, base,
        ox, oy, oz, dx, dy, dz, inv, fall, much, spread, nd, Array.get(U32, w, World.col_at(base, nx, nz)))

# how far the drops have fallen by the clock ck
def fell(+ck: U32) -> F32:
  (U32.to_f32((ck % 2500 : U32)) * 0.012 : F32)

def level(+dx: F32, +dz: F32) -> F32:
  (1.0 / F32.max((dx * dx + dz * dz : F32), 0.0025) : F32)

def about_fin(+rain: F32, +ck: U32, +base: U32, +ox: F32, +oy: F32, +oz: F32, +dx: F32, +dy: F32, +dz: F32, +spread: F32, r: Array<U32> & F32) -> Array<U32> & Drops:
  (w, +cloud) = r
  +fx = F32.floor(ox)
  +fz = F32.floor(oz)
  +ux = (1.0 / F32.max(Util.absf(dx), 0.0001) : F32)
  +uz = (1.0 / F32.max(Util.absf(dz), 0.0001) : F32)
  +cx = Util.f2u(fx)
  +cz = Util.f2u(fz)
  walk(10n, cx, cz,
    (Bool.pick(F32, (dx > 0.0 : F32), (fx + 1.0 - ox : F32), (ox - fx : F32)) * ux : F32),
    (Bool.pick(F32, (dz > 0.0 : F32), (fz + 1.0 - oz : F32), (oz - fz : F32)) * uz : F32),
    ux, uz, Bool.pick(U32, (dx > 0.0 : F32), 1, 4294967295), Bool.pick(U32, (dz > 0.0 : F32), 1, 4294967295), base,
    ox, oy, oz, dx, dy, dz, level(dx, dz), fell(ck), (rain * F32.clamp((cloud * 2.5 : F32), 0.0, 1.0) : F32), spread, none(),
    Array.get(U32, w, World.col_at(base, cx, cz)))

# the drops about a ray, in the 11 columns it crosses first, as many as
# the cloud over where it starts holds of how hard it rains
def about(on: Bool, w: Array<U32>, +rain: F32, +ck: Clouds.Now, +fm: U32, +base: U32, +ox: F32, +oy: F32, +oz: F32, +dx: F32, +dy: F32, +dz: F32,
          +spread: F32) -> Array<U32> & Drops:
  match on:
    case False{}:
      (w, none())
    case True{}:
      about_fin(rain, Clouds.clock(ck), base, ox, oy, oz, dx, dy, dz, spread, Clouds.cover(w, fm, ck, ox, oz, 0.0, 0.0))

# how much of a drop the ray shows: a streak 0.04 of a block
# wide where the ray passes nearest to its line, s along it, if that is in
# front of the ray's end; past front, as much of it as the ray sees through
# what stands there (seen)
def drop(+w: U32, +base: U32, +ox: F32, +oy: F32, +oz: F32, +dx: F32, +dy: F32, +dz: F32,
         +inv: F32, +fall: F32, +reach: F32, +front: F32, +seen: F32) -> F32:
  +cz = row(w)
  +cx = col(w)
  +h = Sky.star_hash(Water.lattice(base, cx, cz), (101 + nth(w) : U32))
  +qx = place(cx, h)
  +qz = place(cz, (h / 256 : U32))
  +s = (((qx - ox) * dx + (qz - oz) * dz) * inv : F32)
  +ex = (ox + dx * s - qx : F32)
  +ez = (oz + dz * s - qz : F32)
  +y = (oy + dy * s : F32)
  +across = F32.clamp((1.0 - (ex * ex + ez * ez) * 2500.0 : F32), 0.0, 1.0)
  +along = F32.clamp(((0.3 - turn((y + fall : F32), h)) * 12.0 : F32), 0.0, 1.0)
  +near = (F32.clamp(((s - 0.8) * 2.0 : F32), 0.0, 1.0) * F32.clamp((1.0 - s * 0.085 : F32), 0.0, 1.0) : F32)
  +open = (s < reach : F32) && (U32.to_f32(roof(w)) < (F32.floor(y) + 1.0 : F32) : F32)
  Bool.pick(F32, open, (across * along * near * Bool.pick(F32, (s < front : F32), 1.0, seen) : F32), 0.0)

# the drop the ray shows most of
def most(n: Nat, go: Bool, d: Drops, +base: U32, +ox: F32, +oy: F32, +oz: F32, +dx: F32, +dy: F32, +dz: F32,
         +inv: F32, +fall: F32, +reach: F32, +front: F32, +seen: F32, +wt: F32) -> F32:
  match n:
    case 0n:
      wt
    case 1n+k:
      match go:
        case False{}:
          wt
        case True{}:
          Drops{a, +b, c, e, f, g} = d
          most(k, (b > 0 : U32), Drops{b, c, e, f, g, 0}, base, ox, oy, oz, dx, dy, dz, inv, fall, reach, front, seen,
            F32.max(wt, drop(a, base, ox, oy, oz, dx, dy, dz, inv, fall, reach, front, seen)))

def some(d: Drops) -> Bool:
  Drops{a, b, c, e, f, g} = d
  (a > 0 : U32)

# the rain over what the ray met, reach blocks out, of the drops about it
# (where on, some): grey streaks, lighter by day; past front, what stands
# there (the meadow's blades) leaves seen of it
def fall(on: Bool, d: Drops, +ck: U32, +base: U32, +ox: F32, +oy: F32, +oz: F32, +dx: F32, +dy: F32, +dz: F32,
         +reach: F32, +front: F32, +seen: F32, +ly: F32, +c: U32) -> U32:
  match on:
    case False{}:
      c
    case True{}:
      Util.mix(c, Util.mix(Util.rgb(52, 58, 70), Util.rgb(190, 198, 210), Sky.daylight(ly)),
        (0.45 * most(6n, True{}, d, base, ox, oy, oz, dx, dy, dz, level(dx, dz), fell(ck), reach, front, seen, 0.0) : F32))

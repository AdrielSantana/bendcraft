import Base
import ../src/walk.bend as Walk
import ../src/util.bend as Util
import ./lib.bend as Lib
import ../src/world.bend as World
import ../src/layout.bend as Layout
import ../src/leaves.bend as Leaves
import ../src/skins.bend as Skins
import ../src/water.bend as Water

def ring_of(w: World.World) -> Array<U32>:
  World.W{ring, meta} = w
  ring

# a leaf block at (64, 10, 64), and one with stone two blocks over it
def leaf() -> World.World:
  World.edit(Lib.empty(0), 64, 64, 10, True{}, 5)

# a leaf skin of squares of an eighth of a block, one in four of them a hole
def squares(+u: F32, +v: F32) -> U32:
  Bool.pick(U32, U32.is_eq((Util.hash(F32.to_u32((u * 16.0 : F32)), F32.to_u32((v * 16.0 : F32)), 5) % 4 : U32), 0), 0, 4278190080)

def skinned(w: Array<U32>) -> Array<U32>: Skins.lay(w, 5, Skins.made(~squares, Leaves.gaps(), 0))

def ring() -> Array<U32>:
  skinned(ring_of(World.edit(leaf(), 64, 64, 12, True{}, 2)))

def rayed(r: Array<U32> & Walk.Ray) -> F32:
  (w, hit) = r
  Walk.Ray{code, t, rim, rim_end, tr} = hit
  t

# where a walk straight up from y 8.5, through the texel at (u, v) of the
# leaf's lower face, meets a block: 1.5 on the leaf, 3.5 on the stone;
# wind is the clock, 0 for still leaves
def up_ray(+u: F32, +v: F32, +leafy: Bool, +wind: U32) -> F32:
  rayed(Walk.walk_from(~False{}, ~False{}, ~False{}, 60n, ring(), 0, Bool.pick(U32, leafy, 20480, 0), wind, Util.Line{(64.0 + u : F32), 8.5, (64.0 + v : F32), 0.0, 1.0, 0.0}, 0.0))

# whether a glance along the same way meets the leaf block, with no stone
# over it, and what the walk's distance says of it
def closed(r: Array<U32> & Bool) -> U32:
  (w, shut) = r
  Bool.pick(U32, shut, 1, 0)

def shut_glance(+u: F32, +v: F32, +open: U32, +wind: U32) -> U32:
  closed(Walk.run_glance(23.0, skinned(ring_of(leaf())), 0, Util.Line{(64.0 + u : F32), 8.5, (64.0 + v : F32), 0.0, 1.0, 0.0}, open, wind))

def shut(+t: F32) -> U32: Bool.pick(U32, (t < 2.0 : F32), 1, 0)

# whether the leaf block's skin is open at (u, v) of its lower face
def hole(+u: F32, +v: F32) -> Bool:
  Leaves.open(Lib.word(Array.get(U32, skinned([0 : U32^Layout.depth()]), Leaves.word_at(0, Leaves.under(0, 8256, 10, 1, u, 0.0, v)))), Leaves.gaps())

# Through each of 8 x 8 places k = i + 8 j of the leaf's lower face, the eye's
# walk and a glance that sees the eye's gaps pass where the skin is open, and
# walks that pierce nothing stop at the leaf; the count of open places, and
# whether all agreed.
def texels(n: Nat, +k: U32, +open: U32, +ok: Bool) -> U32 & Bool:
  match n:
    case 0n:
      (open, ok)
    case 1n+m:
      +u = ((U32.to_f32((k % 8 : U32)) + 0.5) / 8.0 : F32)
      +v = ((U32.to_f32((k / 8 : U32)) + 0.5) / 8.0 : F32)
      +gap = hole(u, v)
      +met = Bool.pick(F32, gap, 3.5, 1.5)
      texels(m, (k + 1 : U32), (open + Bool.pick(U32, gap, 1, 0) : U32),
        ok && F32.is_eq(up_ray(u, v, True{}, 0), met) && U32.is_eq(shut_glance(u, v, Leaves.gaps(), 0), shut(met))
          && F32.is_eq(up_ray(u, v, False{}, 0), 1.5) && U32.is_eq(shut_glance(u, v, 0, 0), 1))

# Through the same places at a clock of the wind, the count whose walk
# goes otherwise than through still leaves, and whether the eye's walk
# and its glance agreed on each.
def blown(n: Nat, +k: U32, +wind: U32, +moved: U32, +ok: Bool) -> U32 & Bool:
  match n:
    case 0n:
      (moved, ok)
    case 1n+m:
      +u = ((U32.to_f32((k % 8 : U32)) + 0.5) / 8.0 : F32)
      +v = ((U32.to_f32((k / 8 : U32)) + 0.5) / 8.0 : F32)
      +met = up_ray(u, v, True{}, wind)
      blown(m, (k + 1 : U32), wind, (moved + Bool.pick(U32, F32.is_eq(met, up_ray(u, v, True{}, 0)), 0, 1) : U32),
        ok && U32.is_eq(shut_glance(u, v, Leaves.gaps(), wind), shut(met)))

def swayed(r: U32 & Bool) -> Bool:
  (+moved, ok) = r
  ok && (moved > 0 : U32) && (moved < 64 : U32)

def agreed(r: U32 & Bool) -> Bool:
  (+open, ok) = r
  ok && (open > 5 : U32) && (open < 30 : U32)

# A walk through ice: where it ends, and where it went into what it can see
# through and how far. Up from y 8.5 to a block of ice at y 10 with stone two
# blocks over it; and out of a wall of ice, down on a lake's.
def iced_fin(+t: F32, +entry: F32, +depth: F32, r: Array<U32> & Walk.Ray) -> Bool:
  (w, hit) = r
  Walk.Ray{code, far, rim, rim_end, Water.Trace{e, d}} = hit
  F32.is_eq(far, t) && Lib.near(e, entry, 0.001) && Lib.near(d, depth, 0.001)

def iced(~clear: Bool, +t: F32, +entry: F32, +depth: F32) -> Bool:
  iced_fin(t, entry, depth, Walk.walk_from(~True{}, ~False{}, ~clear, 60n, ring_of(World.edit(World.edit(Lib.empty(0), 64, 64, 10, True{}, 12), 64, 64, 12, True{}, 2)), 0, 0, 0,
    Util.Line{64.3, 8.5, 64.7, 0.0, 1.0, 0.0}, 0.0))

def paned() -> Bool:
  iced_fin(2.5, 0.0, 0.625, Walk.walk_from(~True{}, ~False{}, ~True{}, 60n, ring_of(World.edit(World.edit(Lib.empty(0), 64, 64, 12, True{}, 12), 66, 64, 10, True{}, 12)), 0, 0, 0,
    Util.Line{64.5, 12.5, 64.7, 0.8, (0.0 - 0.6 : F32), 0.0}, 0.0))

def main() -> IO(Unit):
  do IO<Unit>:
    Lib.expect(U32.is_eq(Lib.word(Array.get(U32, ring(), Layout.leaf_at(World.sec_at(0, 64, 0, 64)))), 1024),
      "a column's leaf mask lies in the leaf plane: the leaf block's bit, not the stone's")
    Lib.expect(agreed(texels(64n, 0, 0, True{})),
      "the eye's walk and its glance pass a leaf block where its skin is open, some 25 in a hundred, and walks that pierce nothing stop at it")
    Lib.expect(swayed(blown(64n, 0, 154747, 0, True{})),
      "the wind moves a leaf block's holes, the same for the eye's walk and its glance")
    Lib.expect(U32.is_eq(shut_glance(0.3, 0.7, 256, 154747), 0)
      && U32.is_eq(closed(Walk.run_glance(23.0, ring(), 0, Util.Line{64.3, 8.5, 64.7, 0.0, 1.0, 0.0}, 256, 154747)), 1),
      "a glance that every leaf lets by passes the leaf block and stops at the stone")
    Lib.expect(iced(~False{}, 1.5, 0.0, 0.0) && iced(~True{}, 3.5, 1.5, 1.0),
      "the eye's walk stops at a block of ice, and the one from its face goes through, the ice counted as water, to the stone")
    Lib.expect(paned(), "and the one that leaves a wall of ice for the air stops at the next ice it comes down on")

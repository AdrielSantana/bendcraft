import Base
import ./lib.bend as Lib
import ../src/util.bend as Util
import ../src/sky.bend as Sky
import ../src/world.bend as World
import ../src/layout.bend as Layout
import ../src/walk.bend as Walk
import ../src/water.bend as Water
import ../src/looks.bend as Looks
import ../src/flow.bend as Flow

# The world stands in sections of 32 heights, and nothing that is done in
# it may tell where one ends: the same blocks, the same rays and the same
# water, raised by some heights, give the same answers.

# ---------- a heap of blocks, 40 high from the height k ----------
# a third of the cells solid, a third of those leaves, a tenth of the
# others water of some amount
def cell_hash(+x: U32, +y: U32, +z: U32) -> U32:
  Sky.star_hash((x * 128 + z : U32), (y + 77 : U32))

def what_of(+in: Bool, +h: U32) -> U32:
  +solid = (h % 3 : U32)
  Bool.pick(U32, Bool.not(in), 0, Bool.pick(U32, U32.is_eq(solid, 0), Bool.pick(U32, U32.is_eq((h / 64 % 3 : U32), 0), 5, 2),
    Bool.pick(U32, U32.is_eq((h / 64 % 10 : U32), 0), 8, 0)))

def amount_of(+h: U32) -> U32: (1 + h / 4096 % 255 : U32)

# a section's 32 cells from its first height, one edit each
def filled(n: Nat, +x: U32, +low: U32, +z: U32, +k: U32, +c: World.Col) -> World.Col:
  match n:
    case 0n:
      c
    case 1n+ +m:
      +y = (low + U32.from_nat(m) : U32)
      +h = cell_hash(x, (y - k : U32), z)
      +what = what_of((y >= k : U32) && (y < k + 40 : U32), h)
      filled(m, x, low, z, k, Bool.pick(World.Col, U32.is_eq(what, 8), World.pour_col(c, y, amount_of(h)), World.edit_col(c, y, (what > 0 : U32), what)))

def put(w: World.World, +x: U32, +y: U32, +z: U32, +k: U32) -> World.World:
  World.W{ring, +meta} = w
  World.Meta{m, ox, oz, q, +np, gone} = meta
  World.put_fin(meta, World.put_col(ring, World.sec_at(0, x, y, z), filled(32n, x, y, z, k, World.col6(0, 0, 0, 0, 0, 0)), np))

# the columns 56 to 71 each way
def heap(n: Nat, +k: U32, +i: U32, w: World.World) -> World.World:
  match n:
    case 0n:
      w
    case 1n+m:
      heap(m, k, (i + 1 : U32), put(w, (56 + i / 64 : U32), (i % 4 * 32 : U32), (56 + i / 4 % 16 : U32), k))

def raised(+k: U32) -> World.World:
  heap(1024n, k, 0, World.bare(Layout.depth(), 0, 0))

# ---------- the rays ----------
# A ray that meets nothing goes on to the world's top or its floor, which
# are as near as the heap is high, so only a hit's distance is kept.
def part(+h: U32, +k: Nat) -> F32:
  ((U32.to_f32((U32.shrn(h, k) .&. 255 : U32)) - 127.5) / 128.0 : F32)

def ray(+i: U32, +k: U32) -> Util.Line:
  +h = Sky.star_hash(i, 5)
  +g = Sky.star_hash(i, 9)
  Util.Line{(64.0 + part(g, 0n) * 7.0 : F32), (U32.to_f32(k) + 20.0 + U32.to_f32((g / 65536 % 64 : U32)) * 0.25 : F32), (64.0 + part(g, 8n) * 7.0 : F32), part(h, 0n), part(h, 8n), part(h, 16n)}

def more(+acc: U32, +v: U32) -> U32: Sky.star_hash((acc + v : U32), 3)

def walk_sum(+acc: U32, r: Array<U32> & Walk.Ray) -> Array<U32> & U32:
  (w, ray) = r
  Walk.Ray{+hit, t, rim, rim_end, tr} = ray
  Water.Trace{depth, entry} = tr
  (w, more(more(more(more(more(more(acc, hit), Util.wide(Bool.pick(F32, (Walk.side_met(hit) > 0 : U32), t, 0.0))), Util.wide(rim)), Util.wide(rim_end)), Util.wide(depth)), Util.wide(entry)))

def walks(n: Nat, +k: U32, +i: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  match n:
    case 0n:
      r
    case 1n+m:
      (w, acc) = r
      walks(m, k, (i + 1 : U32), walk_sum(acc, Walk.walk_from(~True{}, ~True{}, 60n, w, 0, Looks.holes(), 0, ray(i, k), 0.0)))

def lit_sum(+acc: U32, r: Array<U32> & Bool) -> Array<U32> & U32:
  (w, shut) = r
  (w, (acc * 2 + Bool.pick(U32, shut, 1, 0) + acc / 2147483648 : U32))

# the same rays as the sun's, which climb
def climbs(l: Util.Line) -> Util.Line:
  Util.Line{ox, oy, oz, dx, dy, dz} = l
  Util.Line{ox, oy, oz, dx, (F32.abs(dy) + 0.05 : F32), dz}

def glances(n: Nat, +k: U32, +i: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  match n:
    case 0n:
      r
    case 1n+m:
      (w, acc) = r
      glances(m, k, (i + 1 : U32), lit_sum(acc, Walk.run_glance(23.0, w, 0, climbs(ray((i + 1000 : U32), k)), 60, 0)))

def snd(r: Array<U32> & U32) -> U32:
  (w, v) = r
  v

def ring_of(w: World.World) -> Array<U32>:
  World.W{ring, meta} = w
  ring

def seen(+k: U32) -> U32: snd(walks(300n, k, 0, (ring_of(raised(k)), 1)))
def shaded(+k: U32) -> U32: snd(glances(32n, k, 0, (ring_of(raised(k)), 0)))

# ---------- what a section knows of the others ----------
def got(r: World.World & U32) -> U32:
  (w, v) = r
  v

def placed(w: World.World, +y: U32, +what: U32) -> World.World:
  World.edit(w, 64, 64, y, True{}, what)

def word(w: World.World, +y: U32, +at: U32) -> U32: got(World.word_at(w, 64, y, 64, at))

def roof(w: World.World) -> U32: word(w, 0, Layout.roof_at(0))

# ---------- water, light and a torch over an edge ----------
def ticks(n: Nat, +at: U32, w: World.World) -> World.World:
  match n:
    case 0n:
      w
    case 1n+k:
      ticks(k, (at + 1 : U32), Flow.tick(w, Util.on(at, 1), 256n))

# a well of stone around (64, 64) from the height y up, nine deep
def well(n: Nat, +y: U32, w: World.World) -> World.World:
  match n:
    case 0n:
      placed(w, y, 2)
    case 1n+ +k:
      +h = (y + U32.from_nat(k) + 1 : U32)
      well(k, y, World.edit(World.edit(World.edit(World.edit(w, 65, 64, h, True{}, 2), 63, 64, h, True{}, 2), 64, 65, h, True{}, 2), 64, 63, h, True{}, 2))

def fallen(+y: U32) -> U32:
  got(World.amount_at(ticks(12n, 0, World.edit(well(9n, y, World.bare(Layout.depth(), 0, 0)), 64, 64, (y + 8 : U32), True{}, 8)), 64, (y + 1 : U32), 64))

def lit(+y: U32, +at: U32) -> U32:
  got(World.light(placed(placed(World.bare(Layout.depth(), 0, 0), (y - 1 : U32), 2), y, 9), 64, at, 64))

def torch_left(+y: U32) -> U32:
  got(World.voxel(World.edit(placed(placed(World.bare(Layout.depth(), 0, 0), (y - 1 : U32), 2), y, 9), 64, 64, (y - 1 : U32), False{}, 0), 64, y, 64))

# a stone dropped on a full cell: where its water went
def shoved(+y: U32) -> U32:
  got(World.amount_at(placed(placed(World.bare(Layout.depth(), 0, 0), y, 8), y, 2), 64, (y + 1 : U32), 64))

def main() -> IO(Unit):
  do IO<Unit>:
    Lib.expect(U32.is_eq(seen(0), seen(17)) && U32.is_eq(seen(0), seen(53)) && U32.is_eq(seen(0), seen(85)),
      "300 rays through a heap of stone, leaves and water meet the same, as far, through as much water, whatever heights the heap stands at")
    Lib.expect(U32.is_eq(shaded(0), shaded(17)) && U32.is_eq(shaded(0), shaded(53)) && U32.is_eq(shaded(0), shaded(85)) && Bool.not(U32.is_eq(shaded(0), 0)),
      "32 glances towards the sun are as open or shut, whatever heights the heap stands at")
    Lib.expect(U32.is_eq(roof(World.bare(Layout.depth(), 0, 0)), 0) && U32.is_eq(roof(placed(World.bare(Layout.depth(), 0, 0), 31, 2)), 32) && U32.is_eq(roof(placed(World.bare(Layout.depth(), 0, 0), 32, 2)), 33)
      && U32.is_eq(roof(placed(placed(World.bare(Layout.depth(), 0, 0), 127, 2), 5, 2)), 128) && U32.is_eq(roof(World.edit(placed(placed(World.bare(Layout.depth(), 0, 0), 127, 2), 5, 2), 64, 64, 127, False{}, 0)), 6),
      "a column's roof is over its highest block, in any section, and comes down when it goes")
    Lib.expect(U32.is_eq(word(placed(World.bare(Layout.depth(), 0, 0), 31, 2), 32, Layout.floor_at(0)), 1) && U32.is_eq(word(placed(placed(World.bare(Layout.depth(), 0, 0), 31, 2), 32, 2), 32, Layout.floor_at(0)), 2)
      && U32.is_eq(word(placed(placed(World.bare(Layout.depth(), 0, 0), 32, 2), 31, 2), 32, Layout.floor_at(0)), 2) && U32.is_eq(word(placed(World.bare(Layout.depth(), 0, 0), 31, 2), 0, Layout.floor_at(0)), 0),
      "a section's first cell stands on the block under it, which is the other section's")
    Lib.expect(U32.is_eq(fallen(10), 255) && U32.is_eq(fallen(27), 255) && U32.is_eq(fallen(31), 255) && U32.is_eq(fallen(90), 255), "water falls down a well from a section into the one under it, whole")
    Lib.expect(U32.is_eq(lit(32, 32), 14) && U32.is_eq(lit(32, 36), 10) && U32.is_eq(lit(34, 36), 12) && U32.is_eq(lit(30, 36), 8), "a torch's light climbs into the next section, one less a step")
    Lib.expect(U32.is_eq(torch_left(20), 0) && U32.is_eq(torch_left(32), 0) && U32.is_eq(torch_left(64), 0), "the block under a torch takes it along, from another section too")
    Lib.expect(U32.is_eq(shoved(10), 255) && U32.is_eq(shoved(31), 255) && U32.is_eq(shoved(63), 255), "a stone in water shoves it up, over a section's edge too")
    IO.pure(Unit, Unit{})

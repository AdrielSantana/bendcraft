import Base
import ./lib.bend as Lib
import ../src/world.bend as World
import ../src/layout.bend as Layout
import ../src/heights.bend as Heights
import ../src/util.bend as Util

# The sky's light and the torches' over a mountain and its caves, after
# the birth, and after edits and moves one at a time on the light the ones
# before left. Only one world of light keeps the rule at every cell: a cell
# holds what its light says, a block 15, and any other one more than its least
# neighbour, since a chain of ever less ends at a light. So the rule is asked
# of each cell, by reads that know nothing of src/dark.bend.

def cx() -> U32: 1048316
def cz() -> U32: 1048266

# a cell's dark in the sky's plane or the torches', from a world's reads
def turned(r: World.World & U32) -> World.World & U32:
  (w, level) = r
  (w, (15 - level : U32))

def dark_in(sky: Bool, w: World.World, +x: U32, +y: U32, +z: U32) -> World.World & U32:
  match sky:
    case True{}:
      World.dark(w, x, y, z)
    case False{}:
      turned(World.light(w, x, y, z))

def ended(v: U32, w: World.World) -> World.World & U32:
  (w, v)

# the same past the world too: over it the sky is open, under it and past the
# window's sides there is no light to read
def dark_at(in: Bool, +sky: Bool, w: World.World, +x: U32, +y: U32, +z: U32) -> World.World & U32:
  match in:
    case True{}:
      dark_in(sky, w, x, y, z)
    case False{}:
      ended(Bool.pick(U32, sky && U32.is_eq(y, Heights.top()), 0, 15), w)

# the ith of a cell's six neighbours
def beside(+i: U32, +sky: Bool, w: World.World, +x: U32, +y: U32, +z: U32) -> World.World & U32:
  +d = (1 - i % 2 * 2 : U32)
  +nx = (x + Bool.pick(U32, U32.is_eq((i / 2 : U32), 0), d, 0) : U32)
  +ny = (y + Bool.pick(U32, U32.is_eq((i / 2 : U32), 1), d, 0) : U32)
  +nz = (z + Bool.pick(U32, U32.is_eq((i / 2 : U32), 2), d, 0) : U32)
  dark_at((nx < 128 : U32) && (ny < Heights.top() : U32) && (nz < 128 : U32), sky, w, nx, ny, nz)

def least(n: Nat, +sky: Bool, +x: U32, +y: U32, +z: U32, +i: U32, +best: U32, r: World.World & U32) -> World.World & U32:
  match n:
    case 0n:
      (w, v) = r
      (w, U32.min(best, v))
    case 1n+k:
      (w, v) = r
      least(k, sky, x, y, z, (i + 1 : U32), U32.min(best, v), beside((i + 1 : U32), sky, w, x, y, z))

# the cells that break the rule, and those that are lit under a roof or
# beside a torch
type Tally is Data:
  Tally{wrong: U32, lit: U32}

type Seen is Type:
  Seen{w: World.World, t: Tally}

def count(t: Tally, +bad: Bool, +lit: Bool) -> Tally:
  Tally{+a, +b} = t
  Tally{(a + Bool.pick(U32, bad, 1, 0) : U32), (b + Bool.pick(U32, lit, 1, 0) : U32)}

# Within 14 columns of the window's side a cell may keep a light that came
# from a column gone, which it still has in the world.
def near_side(+x: U32) -> Bool: (x < 14 : U32) || (x >= 114 : U32)

def judge(t: Tally, +got: U32, +side: Bool, r: World.World & U32) -> Seen:
  (w, +m) = r
  +want = U32.min((m + 1 : U32), 15)
  Seen{w, count(t, Bool.pick(Bool, side, (got > want : U32), U32.is_ne(got, want)), (got < 15 : U32))}

def ruled(fixed: Bool, +want: U32, t: Tally, +got: U32, +sky: Bool, +x: U32, +y: U32, +z: U32, w: World.World) -> Seen:
  match fixed:
    case True{}:
      Seen{w, count(t, U32.is_ne(got, want), False{})}
    case False{}:
      judge(t, got, near_side(x) || near_side(z), least(5n, sky, x, y, z, 0, 15, beside(0, sky, w, x, y, z)))

# a cell by its block (what) and whether only open cells are over it; leaves
# let light by, and water as the air does
def stone(+what: U32, +solid: Bool) -> Bool:
  solid && U32.is_ne(what, 5)

def cell_got(+open: Bool, +what: U32, +solid: Bool, t: Tally, +sky: Bool, +x: U32, +y: U32, +z: U32, r: World.World & U32) -> Seen:
  (w, +got) = r
  +lamp = Bool.pick(Bool, sky, open && Bool.not(solid), U32.is_eq(what, 9))
  ruled(lamp || stone(what, solid), Bool.pick(U32, lamp, Bool.pick(U32, sky, 0, 1), 15), t, got, sky, x, y, z, w)

type Cell is Data:
  Cell{what: U32, solid: Bool}

type Here is Type:
  Here{s: Seen, open: Bool}

def cell_seen(+open: Bool, t: Tally, +sky: Bool, +x: U32, +y: U32, +z: U32, r: World.World & Cell) -> Here:
  (w, c) = r
  Cell{+what, +solid} = c
  Here{cell_got(open, what, solid, t, sky, x, y, z, dark_in(sky, w, x, y, z)), open && Bool.not(solid)}

def known(what: U32, r: World.World & U32) -> World.World & Cell:
  (w, mask) = r
  (w, Cell{what, U32.is_eq(mask, 256)})

def block(r: World.World & U32, +x: U32, +y: U32, +z: U32) -> World.World & Cell:
  (w, what) = r
  known(what, World.probe(w, x, y, z))

def cells(n: Nat, +sky: Bool, +x: U32, +z: U32, h: Here) -> Seen:
  match n:
    case 0n:
      Here{s, open} = h
      s
    case 1n+ +k:
      Here{s, +open} = h
      Seen{w, t} = s
      +y = U32.from_nat(k)
      cells(k, sky, x, z, cell_seen(open, t, sky, x, y, z, block(World.voxel(w, x, y, z), x, y, z)))

def columns(n: Nat, +sky: Bool, s: Seen) -> Seen:
  match n:
    case 0n:
      s
    case 1n+ +k:
      +i = U32.from_nat(k)
      columns(k, sky, cells(U32.to_nat(Heights.top()), sky, (i / 128 : U32), (i % 128 : U32), Here{s, True{}}))

# ---------- edits and moves ----------

def rnd(+i: U32, +k: U32) -> U32: Util.hash(i, k, 4021)

# Thirty edits in a row fall within 12 columns of each other and 20 heights
# of the ground, so they build roofs, dig pits and open caves: a block, a
# torch or a hole.
def put(+i: U32, +lx: U32, +lz: U32, r: World.World & U32) -> World.World:
  (w, roof) = r
  +what = (rnd(i, 6) % 4 : U32)
  World.edit(w, lx, lz, (roof + 3 - rnd(i, 5) % 20 : U32), U32.is_eq((rnd(i, 0) % 2 : U32), 0), Bool.pick(U32, U32.is_eq(what, 0), 5, Bool.pick(U32, U32.is_eq(what, 1), 9, 2)))

def edited(+i: U32, w: World.World) -> World.World:
  +lx = (16 + rnd((i / 30 : U32), 1) % 84 + rnd(i, 2) % 12 : U32)
  +lz = (16 + rnd((i / 30 : U32), 3) % 84 + rnd(i, 4) % 12 : U32)
  put(i, lx, lz, World.word_at(w, lx, 0, lz, Layout.roof_at(0)))

# two steps of every seventeen move the window along an axis
def stepped(move: Bool, +i: U32, w: World.World) -> World.World:
  match move:
    case True{}:
      World.shift(U32.is_eq((rnd(i, 8) % 2 : U32), 0), U32.is_eq((rnd(i, 7) % 2 : U32), 0), w)
    case False{}:
      edited(i, w)

def steps(n: Nat, +i: U32, w: World.World) -> World.World:
  match n:
    case 0n:
      w
    case 1n+k:
      steps(k, (i + 1 : U32), stepped((i % 17 < 2 : U32), i, w))

def said(+what: String, +some: U32, s: Seen) -> IO(World.World):
  Seen{w, t} = s
  Tally{+wrong, +lit} = t
  do IO<World.World>:
    IO.print("  " ++ U32.show(wrong) ++ " cells wrong, " ++ U32.show(lit) ++ " lit")
    Lib.expect(U32.is_eq(wrong, 0) && (lit >= some : U32), what)
    IO.pure(World.World, w)

def check(+sky: Bool, w: World.World) -> Seen:
  columns(16384n, sky, Seen{w, Tally{0, 0}})

def spent(w: World.World) -> IO(Unit):
  World.W{ring, meta} = w
  IO.pure(Unit, Unit{})

def main() -> IO(Unit):
  do IO<Unit>:
    a : World.World <- said("the sky's light keeps the rule at every cell of a new window", 10000, check(True{}, World.load_world(World.bare(Layout.depth(), cx(), cz()))))
    b : World.World <- said("and after 300 edits and 40 moves", 10000, check(True{}, steps(340n, 0, a)))
    c : World.World <- said("the torches' light keeps it too", 1000, check(False{}, b))
    spent(c)

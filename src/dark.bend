import Base
import ./util.bend as Util
import ./layout.bend as Layout

# THE DARK: how far each cell lies from a light, 0 to 15, which is 15 less
# Minecraft's level: 0 in a cell with nothing but the sky over it, 1 in a
# torch's, one more a step through the cells that let light by, 15 where no
# light comes and in the blocks that stop it. The sky's and the torches'
# (~sky or not) are two planes of one machine.
#
# Leaves let light by, a step like the air's, and water as the air does: only
# what is solid and no leaf stops it. A cell's dark is a fact of itself and of
# its six neighbours alone (settled), whatever happened: the world's birth,
# a row that came into view and an edit each name the words that may be
# wrong, and a word that changes names its neighbours (settle).

# ---------- where a word is ----------
# A word holds eight heights of a column, a nibble each, and has a number:
# its column's place in the window, lx * 128 + lz, times the words of a
# column, plus its place from the ground up. A mask holds four words'
# heights, a section's.

def masks() -> Nat: 4n

def high() -> U32: 16

# the slot of a word's section, and the word
def slot_of(+base: U32, +at: U32) -> U32:
  (((base + at / high()) .&. 16383) * 32 + at % high() / 4 * 524288 : U32)

def word_at(~sky: Bool, +base: U32, +at: U32) -> U32:
  Layout.level_at(Bool.pick(U32, sky, Layout.dark(), Layout.light()), slot_of(base, at), (at % 4 * 8 : U32))

# a word's byte of its mask
def byte_of(+mask: U32, +at: U32) -> U32:
  (U32.shrn(mask, U32.to_nat((at % 4 * 8 : U32))) .&. 255 : U32)

# ---------- eight nibbles at once ----------

# 15 where a bit of the byte b is set
def spread(+b: U32) -> U32: (Util.spread(b) * 15 : U32)

# 15 where x is y or more: by the top bits, and by the rest where those are
# alike
def reaches(+x: U32, +y: U32) -> U32:
  +rest = (((x .|. 2290649224) - (y .&. 2004318071)) .&. (x .|. U32.not(y)) : U32)
  ((((x .&. U32.not(y)) .|. rest) .&. 2290649224) / 8 * 15 : U32)

def least(+x: U32, +y: U32) -> U32:
  (x .^. ((x .^. y) .&. reaches(x, y)) : U32)

# one more, up to 15
def more(+x: U32) -> U32:
  (x + 286331153 - (x .&. (x / 2) .&. (x / 4) .&. (x / 8) .&. 286331153) : U32)

# The rule: a cell is one darker than its least neighbour (near), and a cell
# of the light's own (lamp) as dark as the light says. It is kept
# by two passes, each of which moves a cell one way: first what a light that
# is gone had lit goes to 15 (dims), a cell whose neighbours no longer say as
# little as it holds (own), and then what is too dark is lit. In one pass two
# cells that lost their light would lend it to each other, a step darker a
# turn.
def settled(~sky: Bool, +dims: Bool, +stone: U32, +lamp: U32, +own: U32, +near: U32) -> U32:
  +x = more(near)
  +lit = reaches(own, x)
  Bool.pick(U32, dims, (own .|. U32.not((lit .|. lamp : U32)) .|. stone : U32),
    (((own .^. ((own .^. x) .&. lit)) .|. stone) .&. U32.not(lamp) .|. (lamp .&. Bool.pick(U32, sky, 0, 286331153)) : U32))

# the bits over the highest one of a mask
def over(+mask: U32) -> U32:
  +a = (mask .|. (mask / 2) : U32)
  +b = (a .|. (a / 4) : U32)
  +c = (b .|. (b / 16) : U32)
  +d = (c .|. (c / 256) : U32)
  U32.not((d .|. (d / 65536) : U32))

# ---------- a word's neighbours ----------
# The six of them: over it and under it, then at its four sides. The word's
# own place among the ith one's is i with its last bit turned.

def step(+i: U32) -> U32:
  Bool.pick(U32, (i < 2 : U32), (1 - i * 2 : U32),
    (Bool.pick(U32, (i < 4 : U32), (128 * high() : U32), high()) * (1 - i % 2 * 2) : U32))

def within(+at: U32, +i: U32) -> Bool:
  +k = (at % high() : U32)
  +z = (at / high() % 128 : U32)
  Bool.pick(Bool, (i < 2 : U32), Bool.pick(Bool, U32.is_eq(i, 0), (k + 1 < high() : U32), (k > 0 : U32)),
    Bool.pick(Bool, (i < 4 : U32), Bool.pick(Bool, U32.is_eq(i, 2), (at < 127 * 128 * high() : U32), (at >= 128 * high() : U32)),
      Bool.pick(Bool, U32.is_eq(i, 4), (z < 127 : U32), (z > 0 : U32))))

# what the ith neighbour's word x lends the word beside it: at each height
# the cell that touches it, 15 where none does
def beside(+i: U32, +x: U32) -> U32:
  Bool.pick(U32, U32.is_eq(i, 0), (x * 268435456 .|. 268435455 : U32), Bool.pick(U32, U32.is_eq(i, 1), (x / 268435456 .|. 4294967280 : U32), x))

# the same of a word's own heights
def along(+x: U32) -> U32:
  least((x / 16 .|. 4026531840 : U32), (x * 16 .|. 15 : U32))

# The sky's plane holds its dark, so that a world of no blocks is one of
# zeros and what is open to the sky asks for no word; the torches' holds its
# level, 15 less the dark, for the same of a world of no torches.
def told(~sky: Bool, +x: U32) -> U32: Bool.pick(U32, sky, x, U32.not(x))

def read_fin(~sky: Bool, r: Array<U32> & U32) -> Array<U32> & U32:
  (w, x) = r
  (w, told(~sky, x))

def read(~sky: Bool, w: Array<U32>, +base: U32, +at: U32) -> Array<U32> & U32:
  read_fin(~sky, Array.get(U32, w, word_at(~sky, base, at)))

def write(~sky: Bool, w: Array<U32>, +base: U32, +at: U32, +x: U32) -> Array<U32>:
  Array.set(U32, w, word_at(~sky, base, at), told(~sky, x))

# the word x read for the ith neighbour, or where there is none the sky over
# the world's top, and the dark under it and past the window's sides
def there(~sky: Bool, +at: U32, +i: U32, +x: U32) -> U32:
  Bool.pick(U32, within(at, i), x, Bool.pick(U32, sky && U32.is_eq(i, 0), 0, 4294967295))

# the least of m and of what the neighbours from the ith to the last lend
def near(~sky: Bool, n: Nat, +base: U32, +at: U32, +i: U32, +m: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  match n:
    case 0n:
      (w, +x) = r
      (w, least(m, beside(i, there(~sky, at, i, x))))
    case 1n+k:
      (w, +x) = r
      +j = (i + 1 : U32)
      near(~sky, k, base, at, j, least(m, beside(i, there(~sky, at, i, x))), read(~sky, w, base, (at + step(j) : U32)))

# the numbers of the words that may be wrong
def due_if(go: Bool, +at: U32, jobs: List<&2, U32>) -> List<&2, U32>:
  match go:
    case False{}:
      jobs
    case True{}:
      at <> jobs

# whether the neighbour x may be wrong now that the word beside it lends it
# new where it lent own: in the pass that dims, a cell that could lean on
# own and not on new; in the one that lights, a cell darker than new
def wrong(+dims: Bool, +own: U32, +new: U32, +x: U32) -> Bool:
  U32.is_ne(Bool.pick(U32, dims, (reaches(x, own) .&. U32.not(reaches(x, new)) : U32), U32.not(reaches(new, x))), 0)

# a word that changed, and those of its neighbours that may be wrong for it
def around(~sky: Bool, n: Nat, +dims: Bool, +base: U32, +at: U32, +own: U32, +new: U32, +i: U32, jobs: List<&2, U32>, r: Array<U32> & U32) -> Array<U32> & List<&2, U32>:
  match n:
    case 0n:
      (w, x) = r
      (w, at <> jobs)
    case 1n+k:
      (w, +x) = r
      +j = (i + 1 : U32)
      +back = (i .^. 1 : U32)
      around(~sky, k, dims, base, at, own, new, j, due_if(within(at, i) && wrong(dims, beside(back, own), beside(back, new), x), (at + step(i) : U32), jobs), read(~sky, w, base, (at + step(j) : U32)))

# ---------- a word settled ----------

def changed(~sky: Bool, same: Bool, +dims: Bool, +base: U32, +at: U32, +own: U32, +new: U32, jobs: List<&2, U32>, w: Array<U32>) -> Array<U32> & List<&2, U32>:
  match same:
    case True{}:
      (w, jobs)
    case False{}:
      around(~sky, 6n, dims, base, at, own, new, 0, jobs, read(~sky, write(~sky, w, base, at, new), base, (at + step(0) : U32)))

def settled_in(~sky: Bool, +dims: Bool, +base: U32, +at: U32, +stone: U32, +lamp: U32, +own: U32, jobs: List<&2, U32>, r: Array<U32> & U32) -> Array<U32> & List<&2, U32>:
  (w, +m) = r
  +new = settled(~sky, dims, spread(stone), spread(lamp), own, m)
  changed(~sky, U32.is_eq(new, own), dims, base, at, own, new, jobs, w)

# a word all stone or all lamps asks its other neighbours nothing
def asked(~sky: Bool, alone: Bool, +dims: Bool, +base: U32, +at: U32, +stone: U32, +lamp: U32, +own: U32, +over: U32, jobs: List<&2, U32>, w: Array<U32>) -> Array<U32> & List<&2, U32>:
  match alone:
    case True{}:
      settled_in(~sky, dims, base, at, stone, lamp, own, jobs, (w, over))
    case False{}:
      settled_in(~sky, dims, base, at, stone, lamp, own, jobs, near(~sky, 4n, base, at, 1, least(along(own), beside(0, over)), read(~sky, w, base, (at + step(1) : U32))))

# The sky comes into a word if the cell over it is open to it, and goes down
# to its highest block. A torch is on the leaf plane and not solid.
def under(~sky: Bool, +dims: Bool, +base: U32, +at: U32, +solid: U32, +leaf: U32, +own: U32, jobs: List<&2, U32>, r: Array<U32> & U32) -> Array<U32> & List<&2, U32>:
  (w, +x) = r
  +up = there(~sky, at, 0, x)
  +stone = byte_of((solid .&. U32.not(leaf) : U32), at)
  +lamp = Bool.pick(U32, sky, Bool.pick(U32, U32.is_eq((up % 16 : U32), 0), (over(byte_of(solid, at)) .&. 255 : U32), 0), byte_of((leaf .&. U32.not(solid) : U32), at))
  asked(~sky, U32.is_eq(stone, 255) || U32.is_eq(lamp, 255), dims, base, at, stone, lamp, own, up, jobs, w)

def owned(~sky: Bool, +dims: Bool, +base: U32, +at: U32, +solid: U32, +leaf: U32, jobs: List<&2, U32>, r: Array<U32> & U32) -> Array<U32> & List<&2, U32>:
  (w, +own) = r
  under(~sky, dims, base, at, solid, leaf, own, jobs, read(~sky, w, base, (at + step(0) : U32)))

# the two masks over a word, read beside what is due
type Masks is Type:
  Masks{w: Array<U32>, jobs: List<&2, U32>, solid: U32, leaf: U32}

# ice lets light by as a leaf does, and is asked with them
def ice_read(solid: U32, leaf: U32, jobs: List<&2, U32>, r: Array<U32> & U32) -> Masks:
  (w, ice) = r
  Masks{w, jobs, solid, (leaf .|. ice : U32)}

def leaf_read(+slot: U32, +solid: U32, jobs: List<&2, U32>, r: Array<U32> & U32) -> Masks:
  (w, leaf) = r
  ice_read(solid, leaf, jobs, Array.get(U32, w, Layout.ice_at(slot)))

def solid_read(+slot: U32, jobs: List<&2, U32>, r: Array<U32> & U32) -> Masks:
  (w, +solid) = r
  leaf_read(slot, solid, jobs, Array.get(U32, w, Layout.leaf_at(slot)))

def masked(+slot: U32, r: Array<U32> & List<&2, U32>) -> Masks:
  (w, jobs) = r
  solid_read(slot, jobs, Array.get(U32, w, slot))

def visited(~sky: Bool, +dims: Bool, +base: U32, +at: U32, r: Masks) -> Array<U32> & List<&2, U32>:
  Masks{w, jobs, +solid, +leaf} = r
  owned(~sky, dims, base, at, solid, leaf, jobs, read(~sky, w, base, at))

def round(~sky: Bool, f: List<&2, U32>, +dims: Bool, +base: U32, r: Array<U32> & List<&2, U32>) -> Array<U32> & List<&2, U32>:
  match f:
    case []:
      r
    case +at <> t:
      round(~sky, t, dims, base, visited(~sky, dims, base, at, masked(slot_of(base, at), r)))

# The words due are lit, and then those they made due, until none is. The sky
# comes down a word a round and the light goes 14 steps from it: the fuel is
# over their sum.
def light(~sky: Bool, n: Nat, +base: U32, r: Array<U32> & List<&2, U32>) -> Array<U32>:
  match n:
    case 0n:
      (w, jobs) = r
      w
    case 1n+k:
      (w, jobs) = r
      match jobs:
        case []:
          w
        case at <> t:
          light(~sky, k, base, round(~sky, at <> t, False{}, base, (w, [])))

# The words due are dimmed, and then those they made due; once none is, each
# of them is lit.
def settle(~sky: Bool, n: Nat, +base: U32, r: Array<U32> & List<&2, U32>) -> Array<U32>:
  match n:
    case 0n:
      (w, jobs) = r
      w
    case 1n+k:
      (w, +jobs) = r
      match jobs:
        case []:
          w
        case +at <> +t:
          light(~sky, 64n, base, (settle(~sky, k, base, round(~sky, at <> t, True{}, base, (w, []))), at <> t))

# a block placed or broken at a cell, and the torch on it with it
def edited(~sky: Bool, w: Array<U32>, +base: U32, +x: U32, +y: U32, +z: U32) -> Array<U32>:
  +at = ((x * 128 + z) * high() : U32)
  settle(~sky, 64n, base, (w, [(at + y / 8 : U32), (at + U32.min((y / 8 + 1 : U32), (high() - 1 : U32)) : U32)]))

# ---------- columns that came in ----------

# A column new to the window holds 0 where the sky comes down to and 15
# elsewhere. Of its words those are due that have a cell which lets light by
# and is not lit, and of the columns beside it those under the sky's reach:
# the torches' light goes on into them from the words it changes.
def fresh(~sky: Bool, new: Bool, +base: U32, +at: U32, +lamp: U32, w: Array<U32>) -> Array<U32>:
  match new:
    case False{}:
      w
    case True{}:
      write(~sky, w, base, at, U32.not(spread(byte_of(lamp, at))))

def words(~sky: Bool, n: Nat, +new: Bool, +base: U32, +at: U32, +lamp: U32, +pass: U32, r: Array<U32> & List<&2, U32>) -> Array<U32> & List<&2, U32>:
  match n:
    case 0n:
      r
    case 1n+k:
      (w, jobs) = r
      words(~sky, k, new, base, (at + 1 : U32), lamp, pass, (fresh(~sky, new, base, at, lamp, w), due_if((byte_of(pass, at) > 0 : U32), at, jobs)))

# a column from its top mask, whose first word is at, down; open: the sky
# comes into it
def column(~sky: Bool, n: Nat, +new: Bool, +base: U32, +at: U32, open: Bool, r: Masks) -> Array<U32> & List<&2, U32>:
  match n:
    case 0n:
      Masks{w, jobs, solid, leaf} = r
      (w, jobs)
    case 1n+k:
      Masks{w, jobs, +solid, +leaf} = r
      +lamp = Bool.pick(U32, sky && open, over(solid), 0)
      column(~sky, k, new, base, (at - 4 : U32), U32.is_eq(U32.not(lamp), 0),
        masked(slot_of(base, (at - 4 : U32)), words(~sky, 4n, new, base, at, lamp, Bool.pick(U32, sky || new, ((U32.not(solid) .|. leaf) .&. U32.not(lamp) : U32), 0), (w, jobs))))

# n columns of a box nz deep from (x0, z0), the ith on, new in [nx0, nx1) x
# [nz0, nz1)
def columns(~sky: Bool, n: Nat, +base: U32, +x0: U32, +z0: U32, +nz: U32, +i: U32, +nx0: U32, +nx1: U32, +nz0: U32, +nz1: U32,
            r: Array<U32> & List<&2, U32>) -> Array<U32> & List<&2, U32>:
  match n:
    case 0n:
      r
    case 1n+k:
      +x = (x0 + i / nz : U32)
      +z = (z0 + i % nz : U32)
      +at = ((x * 128 + z + 1) * high() - 4 : U32)
      columns(~sky, k, base, x0, z0, nz, (i + 1 : U32), nx0, nx1, nz0, nz1,
        column(~sky, masks(), (x >= nx0 : U32) && (x < nx1 : U32) && (z >= nz0 : U32) && (z < nz1 : U32), base, at, True{}, masked(slot_of(base, at), r)))

# the columns [x0, x1) x [z0, z1) are new to the window
def came(~sky: Bool, w: Array<U32>, +base: U32, +x0: U32, +x1: U32, +z0: U32, +z1: U32) -> Array<U32>:
  +ex = (x0 - U32.min(x0, 1) : U32)
  +ez = (z0 - U32.min(z0, 1) : U32)
  +nz = (U32.min((z1 + 1 : U32), 128) - ez : U32)
  light(~sky, 64n, base, columns(~sky, U32.to_nat(((U32.min((x1 + 1 : U32), 128) - ex) * nz : U32)), base, ex, ez, nz, 0, x0, x1, z0, z1, (w, [])))

# ---------- the render's ----------

# how much of the day's light a cell takes, of the mean dark m around it:
# all of it a step from the sky, next to none from 14 on, which lets a ray
# that reads 0 or 15 before a face leave the cells around it unread. Between
# them it falls as Minecraft's light does at its middle brightness, within
# 0.03 of it: 0.73 of the day 4 steps in, 0.5 at 7, 0.29 at 10.
def share(+m: F32) -> F32:
  +x = F32.clamp(((14.0 - m) / 13.0 : F32), 0.0, 1.0)
  (0.06 + 0.94 * x * (0.7 + 0.3 * x) : F32)

# The haze before what a ray met t blocks on is as bright as the cell it met
# (its share s): nothing glows in a cave. Seen from the day, a cave is dark
# for its last 15 blocks at most, and the haze before them is the day's, as
# much as the air about the eye is (air): or a cave's mouth would be a hole
# in the mist before it.
def before(+air: F32, +t: F32) -> F32:
  (air * F32.max((1.0 - 15.0 / F32.max(t, 15.0) : F32), 0.0) : F32)

def haze(+s: F32, +air: F32) -> F32: (s + (1.0 - s) * air : F32)

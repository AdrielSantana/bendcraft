import Base
import ./util.bend as Util
import ./layout.bend as Layout
import ./heights.bend as Heights
import ./clouds.bend as Clouds
import ./meadow.bend as Meadow

# THE WORLD: endless, seeded, and one array of it shared by every pixel.
#
# `Array` in Bend is a `Type`: one owner. Since Bend 2.0.22 an `@unsafe` def
# may hand one array to both sides of a fork anyway (two handles to one
# block, `Array.join` gives it back), so the columns around the player live
# in an `Array<U32>` (src/layout.bend), each in four sections of 32 heights.
# A ray reads a section's masks through its handle at every step, the type
# once, at the hit, and the amount where it is in a cell not full of water;
# an edit is a few `Array.set` on the host; a built world costs what an
# untouched one does. 32 heights in one word is what makes this cheap: the
# ray reads a section as a machine word, and break/place is one bit.

# the terrain's noise
def seed() -> U32: 7

def hmix(+i: U32, +j: U32) -> F32:
  (U32.to_f32((Util.hash(i, j, seed()) % 256 : U32)) / 255.0 : F32)

def tnoise(+u: F32, +v: F32) -> F32:
  +i = F32.to_u32(u)
  +j = F32.to_u32(v)
  +fu = Util.smooth((u - U32.to_f32(i) : F32))
  +fv = Util.smooth((v - U32.to_f32(j) : F32))
  +a = hmix(i, j)
  +b = hmix((i + 1 : U32), j)
  +c = hmix(i, (j + 1 : U32))
  +d = hmix((i + 1 : U32), (j + 1 : U32))
  Util.across(a, b, c, d, fu, fv)

# ---------- the world ----------

# A seeded noise says the terrain of any column; a Map keeps the columns
# the player edited, a section at a time (key "x,z,s"); a ring of 128 x 128 columns holds the ones
# around the player. Everything the renderer and the physics see is local
# to the ring's corner (ox, oz), which follows the player one column at a
# time, loading the row that came into view. World column (x, z) is the
# (x * 128 + z) mod 2^14 th of the ring, its sections 2^19 words apart
# (sec_at), so the loaded window is one-to-one with the slots and local
# column (lx, lz) is the (base + lx * 128 + lz) th, base = ox * 128 + oz:
# the one word a reader carries. A flow's mark, which no ray reads: bit y
# says cell y is due a step, and the section's slot is then in the world's
# queue, once, until the flow pops it. The
# partial mask, bit y set when 0 < amount < 255, is written with the
# amounts; the world counts these cells over the window (partials), and a
# frame with none walks the ray as if every wet cell were full.

# where the section of local column (x, z) that holds the height y starts
def sec_at(+base: U32, +x: U32, +y: U32, +z: U32) -> U32:
  (((base + x * 128 + z) .&. 16383) * 32 + (y .&. 96) * 16384 : U32)

# a slot's first height, and the slots of the sections under it and over it
def low_of(+slot: U32) -> U32: (slot / 524288 * 32 : U32)
def under(+slot: U32) -> U32: (slot - 524288 : U32)
def over(+slot: U32) -> U32: (slot + 524288 : U32)

# a local cell as one word, (lx * top + y) * 128 + lz, and back: the
# pick's (Player.aim) and the light's rounds'
def pk_u(+x: U32, +y: U32, +z: U32) -> U32:
  ((x * Heights.top() + y) * 128 + z : U32)

def ix_x(+i: U32) -> U32: (i / 128 / Heights.top() : U32)
def ix_y(+i: U32) -> U32: (i / 128 % Heights.top() : U32)
def ix_z(+i: U32) -> U32: (i % 128 : U32)

# the block types: 0 grass, 1 dirt, 2 stone, 3 sand, 4 wood, 5 leaves,
# 6 brick, 7 snow; 8 is water, held in a separate non-solid mask; 9 a
# torch, in neither mask: its nibble in a cell that is not solid
def nib_shift(+y: U32) -> Nat:
  U32.to_nat(((y .&. 7) * 4 : U32))

def nib_set(+word: U32, +y: U32, +what: U32) -> U32:
  ((word .&. U32.not(U32.shln(15, nib_shift(y)))) .|. U32.shln(what, nib_shift(y)) : U32)

def nib_get(+word: U32, +y: U32) -> U32:
  (U32.shrn(word, nib_shift(y)) .&. 15 : U32)

# hills, three octaves of the noise
def terrain(+x: U32, +z: U32) -> U32:
  +fx = U32.to_f32(x)
  +fz = U32.to_f32(z)
  +n = (0.55 * tnoise((fx * 0.031 : F32), (fz * 0.031 : F32))
        + 0.3 * tnoise((fx * 0.09 + 17.0 : F32), (fz * 0.09 + 5.0 : F32))
        + 0.15 * tnoise((fx * 0.23 + 3.0 : F32), (fz * 0.23 + 11.0 : F32)) : F32)
  F32.to_u32(F32.clamp((3.0 + 24.0 * n : F32), 2.0, 27.0))

# The top is sand up to the height sand(), dirt from there to the sea,
# grass on dry ground and snow from snow() on; three of dirt under it,
# stone below.
def sand() -> U32: (Heights.sea() - 6 : U32)

def snow() -> U32: (Heights.sea() + 13 : U32)

def tnib(+y: U32, +h: U32) -> U32:
  +cap = Bool.pick(U32, (h <= sand() : U32), 3,
    Bool.pick(U32, (h < Heights.sea() : U32), 1, Bool.pick(U32, (h >= snow() : U32), 7, 0)))
  Bool.pick(U32, U32.is_eq((y + 1 : U32), h), cap, Bool.pick(U32, ((y + 4 : U32) >= h : U32), 1, 2))

def tree_ground(+h: U32) -> Bool:
  (h >= Heights.sea() : U32) && (h < snow() : U32)

# Trees. A dry column of grass grows one when its hash
# says so, about one in eighty: a trunk of four wood on the top, two of
# leaves above it, and a canopy on the columns around: three layers one
# column out, two layers two columns out, none on the far corners. A
# column takes its wood and leaf bits from the trees of the 25 columns
# around it, so a canopy crosses columns without anyone writing across.
def tree_at(+x: U32, +z: U32) -> Bool:
  +h = (x * 2654435761 + z * 2246822519 + seed() * 3266489917 : U32)
  +g = (U32.xor(h, (h / 65536 : U32)) * 2654435761 : U32)
  U32.is_eq((U32.xor(g, (g / 8192 : U32)) % 80 : U32), 0)

type Masks is Data:
  Masks{wood: U32, leaf: U32}

# a pattern of cells from the height h up, as a mask of the 32 heights from
# low on
def risen(+cells: U32, +h: U32, +low: U32) -> U32:
  Bool.pick(U32, (h >= low : U32), U32.shln(cells, U32.to_nat((h - low : U32))), U32.shrn(cells, U32.to_nat((low - h : U32))))

# the tree at (tx, tz), d columns away: its bits in this column's 32 heights
# from low on, none where its ground holds no tree
def tree_bits(grows: Bool, +low: U32, +tx: U32, +tz: U32, +d: U32, +corner: Bool, m: Masks) -> Masks:
  match grows:
    case False{}:
      m
    case True{}:
      Masks{+wood, +leaf} = m
      +th = terrain(tx, tz)
      +one = Bool.pick(U32, tree_ground(th), 1, 0)
      Masks{(wood .|. risen(Bool.pick(U32, U32.is_eq(d, 0), (one * 15 : U32), 0), th, low) : U32),
            (leaf .|. risen((one * Bool.pick(U32, U32.is_eq(d, 0), 48, Bool.pick(U32, U32.is_eq(d, 1), 28, Bool.pick(U32, corner, 0, 12))) : U32), th, low) : U32)}

def tree_here(+low: U32, +tx: U32, +tz: U32, +d: U32, +corner: Bool, m: Masks) -> Masks:
  tree_bits(tree_at(tx, tz), low, tx, tz, d, corner, m)

def canopy(n: Nat, +low: U32, +x: U32, +z: U32, +i: U32, m: Masks) -> Masks:
  match n:
    case 0n:
      m
    case 1n+k:
      +dx = (i / 5 : U32)
      +dz = (i % 5 : U32)
      +ax = Util.apart(dx, 2)
      +az = Util.apart(dz, 2)
      canopy(k, low, x, z, (i + 1 : U32),
             tree_here(low, (x + dx - 2 : U32), (z + dz - 2 : U32), U32.max(ax, az), U32.is_eq(ax, 2) && U32.is_eq(az, 2), m))

# the type at height y: wood or leaves where a tree is, the terrain's else
def tnib2(+y: U32, +ybit: U32, +h: U32, +wood: U32, +leaf: U32) -> U32:
  Bool.pick(U32, Util.on(wood, ybit), 4, Bool.pick(U32, Util.on(leaf, ybit), 5, tnib(y, h)))

# the word of eight nibbles from height y down, so height y - 7 lands in
# the low nibble
def tword(n: Nat, +y: U32, +ybit: U32, +h: U32, +wood: U32, +leaf: U32, +acc: U32) -> U32:
  match n:
    case 0n:
      acc
    case 1n+k:
      tword(k, (y - 1 : U32), U32.shr(ybit), h, wood, leaf, (acc * 16 + tnib2(y, ybit, h, wood, leaf) : U32))

# the kth eight of a column's heights, whose section's wood and leaves these
# are
def types_word(+k: U32, +h: U32, +wood: U32, +leaf: U32) -> U32:
  tword(8n, (k * 8 + 7 : U32), Util.bit((k * 8 + 7 : U32)), h, wood, leaf, 0)

# a section's heights under h, from its first height
def below(+h: U32, +low: U32) -> U32:
  Bool.pick(U32, (h <= low : U32), 0, (U32.shln(1, U32.to_nat((h - low : U32))) - 1 : U32))

# Water fills low terrain to the sea. Keeping its mask separate lets physics,
# picking, shadows and occlusion read the solid word alone.
def flood(+low: U32, +h: U32, +solid: U32) -> U32:
  (below(Heights.sea(), low) .&. U32.not((below(h, low) .|. solid : U32)) : U32)

# The amount of water in each cell, 0 to 255 units in a byte, eight words
# a column, four cells a word: the water mask's bit y is set exactly when
# the amount at y is over zero, so the ray keeps walking the mask. A unit
# is 1/255 of a block: the flow rests at a unit's difference between
# neighbours, and that slope must not show (an eighth did). A column is
# born full wherever its mask has a bit.
def full() -> U32: 255

type Levels is Data:
  Levels{l0: U32, l1: U32, l2: U32, l3: U32, l4: U32, l5: U32, l6: U32, l7: U32}

# the byte of height y in its word
def byte_shift(+y: U32) -> Nat:
  U32.to_nat(((y .&. 3) * 8 : U32))

def byte_set(+word: U32, +y: U32, +v: U32) -> U32:
  ((word .&. U32.not(U32.shln(255, byte_shift(y)))) .|. U32.shln(v, byte_shift(y)) : U32)

def byte_get(+word: U32, +y: U32) -> U32:
  (U32.shrn(word, byte_shift(y)) .&. 255 : U32)

# the four bytes of a word, 255 under each of the four mask bits: the
# bits spread a byte apart by a product, then each becomes its byte
def full_word(+bits: U32) -> U32:
  ((((bits .&. 15) * 2113665) .&. 16843009) * 255 : U32)

def full_levels(+water: U32) -> Levels:
  Levels{full_word(water), full_word((water / 16 : U32)), full_word((water / 256 : U32)), full_word((water / 4096 : U32)),
         full_word((water / 65536 : U32)), full_word((water / 1048576 : U32)), full_word((water / 16777216 : U32)), full_word((water / 268435456 : U32))}

def level_word(+lv: Levels, +k: U32) -> U32:
  Levels{l0, l1, l2, l3, l4, l5, l6, l7} = lv
  Bool.pick(U32, (k < 4 : U32),
    Bool.pick(U32, (k < 2 : U32), Bool.pick(U32, U32.is_eq(k, 0), l0, l1), Bool.pick(U32, U32.is_eq(k, 2), l2, l3)),
    Bool.pick(U32, (k < 6 : U32), Bool.pick(U32, U32.is_eq(k, 4), l4, l5), Bool.pick(U32, U32.is_eq(k, 6), l6, l7)))

def amount(+lv: Levels, +y: U32) -> U32:
  byte_get(level_word(lv, (y / 4 % 8 : U32)), y)

type Col is Data:
  Col{mask: U32, t0: U32, t1: U32, t2: U32, t3: U32, water: U32, lv: Levels}

# a section from its six words, full wherever there is water
def col6(m: U32, a: U32, b: U32, c: U32, d: U32, +water: U32) -> Col:
  Col{m, a, b, c, d, water, full_levels(water)}

def masks(c: Col) -> U32 & U32:
  Col{m, a, b, cc, d, water, lv} = c
  (m, water)

def levels(c: Col) -> Levels:
  Col{m, a, b, cc, d, water, lv} = c
  lv

def section_fin(+low: U32, +h: U32, m: Masks) -> Col:
  Masks{+wood, +leaf} = m
  +solid = (below(h, low) .|. wood .|. leaf : U32)
  +k = (low / 8 : U32)
  col6(solid,
       types_word(k, h, wood, leaf), types_word((k + 1 : U32), h, wood, leaf), types_word((k + 2 : U32), h, wood, leaf), types_word((k + 3 : U32), h, wood, leaf), flood(low, h, solid))

# the terrain's section of the column (x, z) from the height low on
def section(+low: U32, +x: U32, +z: U32) -> Col:
  section_fin(low, terrain(x, z), canopy(25n, low, x, z, 0, Masks{0, 0}))

# the partial bits of a levels word, gathered into a nibble: a byte is
# partial exactly when it is neither 0 nor 255
def partial_nibble(+word: U32) -> U32:
  +nz = ((((word .&. 2139062143) + 2139062143) .|. word) .&. 2155905152 : U32)
  +t1 = (word .&. ((word / 16 : U32) .&. 252645135) : U32)
  +t2 = (t1 .&. ((t1 / 4 : U32) .&. 50529027) : U32)
  +all = (t2 .&. ((t2 / 2 : U32) .&. 16843009) : U32)
  +p = (((nz / 128 : U32) .&. U32.not(all)) .&. 16843009 : U32)
  +q = ((p .|. (p / 128 : U32)) .&. 196611 : U32)
  ((q .|. (q / 16384 : U32)) .&. 15 : U32)

def partial_mask(+lv: Levels) -> U32:
  Levels{+l0, +l1, +l2, +l3, +l4, +l5, +l6, +l7} = lv
  (partial_nibble(l0) .|. (partial_nibble(l1) * 16 : U32) .|. (partial_nibble(l2) * 256 : U32) .|. (partial_nibble(l3) * 4096 : U32)
    .|. (partial_nibble(l4) * 65536 : U32) .|. (partial_nibble(l5) * 1048576 : U32) .|. (partial_nibble(l6) * 16777216 : U32)
    .|. (partial_nibble(l7) * 268435456 : U32) : U32)

# the bits of a type word's eight blocks that are of the kind what
def kind_byte(n: Nat, +word: U32, +what: U32, +i: U32, +acc: U32) -> U32:
  match n:
    case 0n:
      acc
    case 1n+k:
      kind_byte(k, word, what, (i + 1 : U32), (acc + Bool.pick(U32, U32.is_eq(nib_get(word, i), what), Util.bit(i), 0) : U32))

def kind(+what: U32, +a: U32, +b: U32, +c: U32, +d: U32) -> U32:
  Clouds.quad(kind_byte(8n, a, what, 0, 0), kind_byte(8n, b, what, 0, 0), kind_byte(8n, c, what, 0, 0), kind_byte(8n, d, what, 0, 0))

# the leaf plane: the solid leaves and the torches, in cells neither
# solid nor wet
def plane(c: Col) -> U32:
  Col{+m, +a, +b, +cc, +d, +water, lv} = c
  ((m .&. kind(5, a, b, cc, d)) .|. (U32.not((m .|. water : U32)) .&. kind(9, a, b, cc, d)) : U32)

# A section's fourteen words in the ring's order are the record's fields
# in order, so a read or a write walks them by turning the record: the
# first field falls off and the new word comes in last.
def first(c: Col) -> U32:
  Col{m, a, b, cc, d, water, lv} = c
  m

def turned(c: Col, +x: U32) -> Col:
  Col{m, a, b, cc, d, water, lv} = c
  Levels{l0, l1, l2, l3, l4, l5, l6, l7} = lv
  Col{a, b, cc, d, water, l0, Levels{l1, l2, l3, l4, l5, l6, l7, x}}

def get_go(n: Nat, +slot: U32, +i: U32, c: Col, r: Array<U32> & U32) -> Array<U32> & Col:
  match n:
    case 0n:
      (ring, x) = r
      (ring, turned(c, x))
    case 1n+k:
      (ring, +x) = r
      get_go(k, slot, (i + 1 : U32), turned(c, x), Array.get(U32, ring, (slot + i + 1 : U32)))

def get_col(ring: Array<U32>, +slot: U32) -> Array<U32> & Col:
  get_go(13n, slot, 0, col6(0, 0, 0, 0, 0, 0), Array.get(U32, ring, slot))

# the partial word replaced, and the window's count of partial cells kept
def put_partial(+np: U32, +slot: U32, +mask: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (ring, +old) = r
  (Array.set(U32, ring, Layout.partial_at(slot), mask), (np - U32.from_nat(U32.popcount(old)) + U32.from_nat(U32.popcount(mask)) : U32))

# Two sections, one over the other, told of each other: the lower its
# neighbour's blocks and leaves, for the glance that climbs out of it, the
# upper which of its first cells stands on a block
def told_leaf(+lo: U32, +hi: U32, +down: U32, +up: U32, r: Array<U32> & U32) -> Array<U32>:
  (ring, leaf) = r
  Array.set(U32, Array.set(U32, Array.set(U32, ring, Layout.over_at(lo), up), (Layout.over_at(lo) + 1 : U32), leaf),
    Layout.floor_at(hi), ((up * 2 + down / 2147483648) .&. U32.not(up) : U32))

def told_up(+lo: U32, +hi: U32, +down: U32, r: Array<U32> & U32) -> Array<U32>:
  (ring, +up) = r
  told_leaf(lo, hi, down, up, Array.get(U32, ring, Layout.leaf_at(hi)))

def told_down(+lo: U32, +hi: U32, r: Array<U32> & U32) -> Array<U32>:
  (ring, down) = r
  told_up(lo, hi, down, Array.get(U32, ring, hi))

def told(both: Bool, +lo: U32, +hi: U32, ring: Array<U32>) -> Array<U32>:
  match both:
    case False{}:
      ring
    case True{}:
      told_down(lo, hi, Array.get(U32, ring, lo))

# one over the highest block of a section, 0 for none
def height_over(+mask: U32, +slot: U32) -> U32:
  Bool.pick(U32, U32.is_eq(mask, 0), 0, (low_of(slot) + U32.from_nat(U32.log2(mask)) + 1 : U32))

# the column's roof, from its sections down: one over its highest block
def roofed(n: Nat, +slot: U32, +roof: U32, r: Array<U32> & U32) -> Array<U32>:
  match n:
    case 0n:
      (ring, mask) = r
      Array.set(U32, ring, Layout.roof_at(slot), U32.max(roof, height_over(mask, slot)))
    case 1n+k:
      (ring, mask) = r
      roofed(k, under(slot), U32.max(roof, height_over(mask, slot)), Array.get(U32, ring, under(slot)))

def roof(+slot: U32, ring: Array<U32>) -> Array<U32>:
  roofed(3n, slot, 0, Array.get(U32, ring, slot))

def put_go(n: Nat, ring: Array<U32>, +slot: U32, +i: U32, +c: Col) -> Array<U32>:
  match n:
    case 0n:
      ring
    case 1n+k:
      put_go(k, Array.set(U32, ring, (slot + i : U32), first(c)), slot, (i + 1 : U32), turned(c, 0))

# a section written at a slot: the ring, and the count of partial cells
def put_col(ring: Array<U32>, +slot: U32, +c: Col, +np: U32) -> Array<U32> & U32:
  +m = first(c)
  put_partial(np, slot, partial_mask(levels(c)),
    Array.get(U32, roof((slot % 524288 + 1572864 : U32), told((slot < 1572864 : U32), slot, over(slot), told((slot >= 524288 : U32), under(slot), slot,
      put_go(14n, Array.set(U32, Array.set(U32, ring, Layout.leaf_at(slot), plane(c)), Layout.floor_at(slot), ((m * 2) .&. U32.not(m) : U32)), slot, 0, c)))),
      Layout.partial_at(slot)))

# The world is its ring and the rest beside it: the edited columns, the
# corner, the flow's queue of marked slots, the window's count of partial
# cells, and the units its films dried. The rest is Data, shared and read
# where a reader needs a field; a writer takes it apart and puts it
# together.
type Meta is Data:
  Meta{edits: Map<&2, Col>, ox: U32, oz: U32, queue: List<&2, U32>, partials: U32, gone: U32}

type World is Type:
  W{ring: Array<U32>, meta: Meta}

# the ring's base word: the corner's column
def base(meta: Meta) -> U32:
  Meta{m, +ox, +oz, q, np, gone} = meta
  (ox * 128 + oz : U32)

# a world from a written column: its count of partial cells follows
def put_fin(meta: Meta, r: Array<U32> & U32) -> World:
  Meta{m, ox, oz, q, old, gone} = meta
  (ring, np) = r
  W{ring, Meta{m, ox, oz, q, np, gone}}

# a world with no block and no edit, its corner at (ox, oz), in an array of
# 2^depth words
def bare(depth: Nat, ox: U32, oz: U32) -> World:
  W{[0 : U32^depth], Meta{Map.new(&2, Col), ox, oz, Nil{}, 0, 0}}

# the section of the column (x, z) that holds the height y, as the edits and
# the save name it
def key(+x: U32, +y: U32, +z: U32) -> String:
  U32.show(x) ++ "," ++ U32.show(z) ++ "," ++ U32.show((y / 32 : U32))

# ---------- the flow's marks ----------

# A mark says the flow steps these cells of the section next tick; the
# first mark on a section queues its slot. Marks are on slots, so a mark
# on a column that has left the window is spent on the one that took
# its slot, harmlessly, and never lost.
def queue_if(first: Bool, +slot: U32, q: List<&2, U32>) -> List<&2, U32>:
  match first:
    case False{}:
      q
    case True{}:
      Con{slot, q}

def mark_fin(meta: Meta, +slot: U32, +bits: U32, r: Array<U32> & U32) -> World:
  Meta{m, ox, oz, q, np, gone} = meta
  (ring, +had) = r
  W{Array.set(U32, ring, Layout.marks_at(slot), (had .|. bits : U32)), Meta{m, ox, oz, queue_if(U32.is_eq(had, 0), slot, q), np, gone}}

def mark_in(ok: Bool, w: World, +lx: U32, +y: U32, +lz: U32, +bits: U32) -> World:
  match ok:
    case False{}:
      w
    case True{}:
      W{ring, +meta} = w
      +slot = sec_at(base(meta), lx, y, lz)
      mark_fin(meta, slot, bits, Array.get(U32, ring, Layout.marks_at(slot)))

# the cells `bits` of the section that holds the height y of a local column;
# outside the window or the world's heights, nothing
def mark(w: World, +lx: U32, +y: U32, +lz: U32, +bits: U32) -> World:
  mark_in((lx < 128 : U32) && (lz < 128 : U32) && (y < Heights.top() : U32), w, lx, y, lz, bits)

# the four sides of a section, or of a cell of it
def mark_sides(w: World, +lx: U32, +y: U32, +lz: U32, +bits: U32) -> World:
  mark(mark(mark(mark(w, (lx + 1 : U32), y, lz, bits), (lx - 1 : U32), y, lz, bits), lx, y, (lz + 1 : U32), bits), lx, y, (lz - 1 : U32), bits)

# what a change at a cell may set flowing: the cell, the one above it,
# and its four sides
def mark_around(w: World, +lx: U32, +y: U32, +lz: U32) -> World:
  +up = (y + 1 : U32)
  mark_sides(mark(mark(w, lx, y, lz, Util.bit(y)), lx, up, lz, Util.bit(up)), lx, y, lz, Util.bit(y))

# ---------- the blocks' light ----------
# A cell's light from the torches, 0 to 14, as Minecraft's block light: a
# torch's cell holds 14, and the light spreads through the cells that are
# not solid, one less a step; a cell holds the most any path brings it.
# A nibble a height, as the types are.

# the nibbles of 14 under a byte's torches
def lit_byte(n: Nat, +bits: U32, +i: U32, +acc: U32) -> U32:
  match n:
    case 0n:
      acc
    case 1n+k:
      lit_byte(k, bits, (i + 1 : U32), (acc + Bool.pick(U32, Util.on(bits, Util.bit(i)), nib_set(0, i, 14), 0) : U32))

# a section's own light: 14 in a torch's cell, none elsewhere
def own_fin(+slot: U32, +solid: U32, r: Array<U32> & U32) -> Array<U32>:
  (ring, +plane) = r
  +t = (plane .&. U32.not(solid) : U32)
  +a = Layout.light_at(slot, 0)
  Array.set(U32, Array.set(U32, Array.set(U32, Array.set(U32, ring,
    a, lit_byte(8n, (t % 256 : U32), 0, 0)), (a + 1 : U32), lit_byte(8n, (t / 256 % 256 : U32), 0, 0)),
    (a + 2 : U32), lit_byte(8n, (t / 65536 % 256 : U32), 0, 0)), (a + 3 : U32), lit_byte(8n, (t / 16777216 : U32), 0, 0))

def own(+slot: U32, r: Array<U32> & U32) -> Array<U32>:
  (ring, +solid) = r
  own_fin(slot, solid, Array.get(U32, ring, Layout.leaf_at(slot)))

# n sections of a box nz deep from local (x0, z0), four a column, the ith on
def owned(n: Nat, ring: Array<U32>, +base: U32, +x0: U32, +z0: U32, +nz: U32, +i: U32) -> Array<U32>:
  match n:
    case 0n:
      ring
    case 1n+k:
      +j = (i / 4 : U32)
      +slot = sec_at(base, (x0 + j / nz : U32), (i % 4 * 32 : U32), (z0 + j % nz : U32))
      owned(k, own(slot, Array.get(U32, ring, slot)), base, x0, z0, nz, (i + 1 : U32))

# A lit cell is a seed: its word (pk_u) times 16, plus its level.
def seeds_word(n: Nat, +word: U32, +id: U32, +i: U32, acc: List<&2, U32>) -> List<&2, U32>:
  match n:
    case 0n:
      acc
    case 1n+k:
      +l = nib_get(word, i)
      seeds_word(k, word, id, (i + 1 : U32), queue_if((l > 0 : U32), ((id + i * 128) * 16 + l : U32), acc))

def seeds_of(+id: U32, acc: List<&2, U32>, r: Array<U32> & U32) -> Array<U32> & List<&2, U32>:
  (ring, +word) = r
  (ring, seeds_word(8n, word, id, 0, acc))

def seeds_col(n: Nat, +a: U32, +id: U32, r: Array<U32> & List<&2, U32>) -> Array<U32> & List<&2, U32>:
  match n:
    case 0n:
      r
    case 1n+k:
      (ring, acc) = r
      seeds_col(k, (a + 1 : U32), (id + 1024 : U32), seeds_of(id, acc, Array.get(U32, ring, a)))

def gathered(n: Nat, +base: U32, +x0: U32, +z0: U32, +nz: U32, +i: U32, r: Array<U32> & List<&2, U32>) -> Array<U32> & List<&2, U32>:
  match n:
    case 0n:
      r
    case 1n+k:
      +j = (i / 4 : U32)
      +x = (x0 + j / nz : U32)
      +y = (i % 4 * 32 : U32)
      +z = (z0 + j % nz : U32)
      gathered(k, base, x0, z0, nz, (i + 1 : U32), seeds_col(4n, Layout.light_at(sec_at(base, x, y, z), 0), pk_u(x, y, z), r))

# a cell gives l to its neighbour n, in the window (ok), not solid and
# holding less, and n joins the next round
def give_set(go: Bool, +n: U32, +y: U32, +a: U32, +word: U32, +l: U32, next: List<&2, U32>, ring: Array<U32>) -> Array<U32> & List<&2, U32>:
  match go:
    case False{}:
      (ring, next)
    case True{}:
      (Array.set(U32, ring, a, nib_set(word, y, l)), n <> next)

def give_word(+open: Bool, +n: U32, +y: U32, +a: U32, +l: U32, next: List<&2, U32>, r: Array<U32> & U32) -> Array<U32> & List<&2, U32>:
  (ring, +word) = r
  give_set(open && (nib_get(word, y) < l : U32), n, y, a, word, l, next, ring)

def give_solid(+ok: Bool, +n: U32, +y: U32, +a: U32, +l: U32, next: List<&2, U32>, r: Array<U32> & U32) -> Array<U32> & List<&2, U32>:
  (ring, +solid) = r
  give_word(ok && Bool.not(Util.on(solid, Util.bit(y))), n, y, a, l, next, Array.get(U32, ring, a))

def give(+ok: Bool, +n: U32, +base: U32, +l: U32, r: Array<U32> & List<&2, U32>) -> Array<U32> & List<&2, U32>:
  (ring, next) = r
  +slot = sec_at(base, ix_x(n), ix_y(n), ix_z(n))
  give_solid(ok, n, ix_y(n), Layout.light_at(slot, ix_y(n)), l, next, Array.get(U32, ring, slot))

def spread(+id: U32, +base: U32, +l: U32, r: Array<U32> & List<&2, U32>) -> Array<U32> & List<&2, U32>:
  +x = ix_x(id)
  +y = ix_y(id)
  +z = ix_z(id)
  give((x < 127 : U32), (id + pk_u(1, 0, 0) : U32), base, l, give((x > 0 : U32), (id - pk_u(1, 0, 0) : U32), base, l,
    give((y + 1 < Heights.top() : U32), (id + 128 : U32), base, l, give((y > 0 : U32), (id - 128 : U32), base, l,
      give((z < 127 : U32), (id + 1 : U32), base, l, give((z > 0 : U32), (id - 1 : U32), base, l, r))))))

def round(f: List<&2, U32>, +base: U32, +l: U32, r: Array<U32> & List<&2, U32>) -> Array<U32> & List<&2, U32>:
  match f:
    case []:
      r
    case id <> t:
      round(t, base, l, spread(id, base, l, r))

# the seeds at level l, into the frontier f
def picked(s: List<&2, U32>, +l: U32, f: List<&2, U32>) -> List<&2, U32>:
  match s:
    case []:
      f
    case +h <> t:
      picked(t, l, queue_if(U32.is_eq((h % 16 : U32), l), (h / 16 : U32), f))

# the rounds from level 14 down to 2: a round's frontier is the cells the
# one before lit and the seeds at its level, each giving one less
def rounds(n: Nat, +base: U32, +seeds: List<&2, U32>, +l: U32, r: Array<U32> & List<&2, U32>) -> Array<U32>:
  match n:
    case 0n:
      (ring, f) = r
      ring
    case 1n+k:
      (ring, f) = r
      rounds(k, base, seeds, (l - 1 : U32), round(picked(seeds, l, f), base, (l - 1 : U32), (ring, [])))

def relit(+base: U32, r: Array<U32> & List<&2, U32>) -> Array<U32>:
  (ring, +seeds) = r
  rounds(13n, base, seeds, 14, (ring, []))

# The window's columns [x0, x1) x [z0, z1) hold their own light again,
# and the rounds spread it from their torches and from the lit cells of
# the columns around them, which a change inside cannot have reached.
def relight(w: World, +x0: U32, +x1: U32, +z0: U32, +z1: U32) -> World:
  W{ring, +meta} = w
  +b = base(meta)
  +ex = (x0 - U32.min(x0, 1) : U32)
  +ez = (z0 - U32.min(z0, 1) : U32)
  +nz = (U32.min((z1 + 1 : U32), 128) - ez : U32)
  W{relit(b, gathered(U32.to_nat(((U32.min((x1 + 1 : U32), 128) - ex) * nz * 4 : U32)), b, ex, ez, nz, 0,
      (owned(U32.to_nat(((x1 - x0) * (z1 - z0) * 4 : U32)), ring, b, x0, z0, (z1 - z0 : U32), 0), []))), meta}

# the light a change at a column can reach: 13 columns each way
def relight_near(w: World, +lx: U32, +lz: U32) -> World:
  relight(w, (lx - U32.min(lx, 13) : U32), U32.min((lx + 14 : U32), 128), (lz - U32.min(lz, 13) : U32), U32.min((lz + 14 : U32), 128))

# the roof over a column, for the rain and what it wets
def roof_of(w: Array<U32>, +base: U32, +x: U32, +z: U32) -> Array<U32> & U32:
  Array.get(U32, w, Layout.roof_at(sec_at(base, x, 0, z)))

# ---------- loading ----------

# a section comes back from the edits if the player ever touched it, else
# from the terrain; one from the edits is stepped once, wherever it holds
# water, and so are its four sides and the one over it, whatever they hold
def load_put(ring: Array<U32>, meta: Meta, +x: U32, +y: U32, +z: U32, r: Map<&2, Col> & Col) -> World:
  Meta{old, +ox, +oz, q, +np, gone} = meta
  (m, +c) = r
  Col{sm, ta, tb, tc, td, +water, lv} = c
  +lx = (x - ox : U32)
  +lz = (z - oz : U32)
  mark_sides(mark(mark(put_fin(Meta{m, ox, oz, q, np, gone}, put_col(ring, sec_at(0, x, y, z), c, np)),
    lx, y, lz, water), lx, (y + 32 : U32), lz, 4294967295), lx, y, lz, 4294967295)

def load_had(had: Bool, ring: Array<U32>, m: Map<&2, Col>, meta: Meta, +x: U32, +y: U32, +z: U32) -> World:
  match had:
    case True{}:
      load_put(ring, meta, x, y, z, Map.get(Col, col6(0, 0, 0, 0, 0, 0), m, key(x, y, z)))
    case False{}:
      Meta{old, ox, oz, q, +np, gone} = meta
      put_fin(Meta{m, ox, oz, q, np, gone}, put_col(ring, sec_at(0, x, y, z), section(y, x, z), np))

def load_go(ring: Array<U32>, meta: Meta, +x: U32, +y: U32, +z: U32, r: Map<&2, Col> & Bool) -> World:
  (m, had) = r
  load_had(had, ring, m, meta, x, y, z)

# the section from the height y on
def load_sec(w: World, +x: U32, +y: U32, +z: U32) -> World:
  W{ring, meta} = w
  Meta{m, ox, oz, q, np, gone} = meta
  load_go(ring, Meta{Map.new(&2, Col), ox, oz, q, np, gone}, x, y, z, Map.has(&2, Col, m, key(x, y, z)))

# a column, from its floor up
def load(w: World, +x: U32, +z: U32) -> World:
  load_sec(load_sec(load_sec(load_sec(w, x, 0, z), x, 32, z), x, 64, z), x, 96, z)

# ---------- the far map: the terrain beyond the window, a word a column ----------
# Past the window a ray goes on over a map of 256 x 256 columns around
# it, a part of the array of its own (Walk.run_far): a column's shape,
# as Distant Horizons keeps its nearest level, not its blocks. A word:
# bits 0..6 the ground's height h, the types under it as tnib gives them;
# bits 7..13 the top of the solid run from the floor, h, or the trunk's
# wood over it, or the sea's plane over a bed under it; bits 14..17 how far
# over that run the leaves start and 18..20 how many cells of them there
# are, none for no leaves; bits 21..27 the highest top of the column's cell,
# the 4 x 4 columns from a multiple of four, so a ray over it skips the
# cell. World column (x, z) is the (x mod 256) * 256 + z mod 256 th: the
# map's corner is the window's less 64 on each axis, and the render finds a
# column from the corner's remainders by 256 (far_cam). Edits do not
# reach it.
def far_corner(+o: U32) -> U32:
  (o - 64 : U32)

def far_at(+x: U32, +z: U32) -> U32:
  (Layout.far() + (x .&. 255) * 256 + (z .&. 255) : U32)

# a column's word from its ground, its run and its leaves, from lb up to lt
def far_word(+h: U32, +run: U32, +lb: U32, +lt: U32) -> U32:
  (h + 128 * run + 16384 * (lb - run) + 262144 * (lt - lb) : U32)

def far_ground(+word: U32) -> U32: (word .&. 127 : U32)
def far_run(+word: U32) -> U32: (U32.shrn(word, 7n) .&. 127 : U32)
def far_low(+word: U32) -> U32: (far_run(word) + (U32.shrn(word, 14n) .&. 15) : U32)
def far_cell(+word: U32) -> U32: (U32.shrn(word, 21n) .&. 127 : U32)

# a column's word without its cell's top, and with it
def far_own(+word: U32) -> U32: (word % 2097152 : U32)
def far_under(+word: U32, +top: U32) -> U32: (far_own(word) + 2097152 * top : U32)

# the highest solid top of a column: its leaves' or, with none, its run's
def far_top(+word: U32) -> U32:
  (far_low(word) + (U32.shrn(word, 18n) .&. 7) : U32)

# a far column the sea is over: its run is the sea's plane over its
# ground, so a map of zeros, never loaded, holds no sea
def far_sea(+word: U32) -> Bool:
  +h = far_ground(word)
  (h < Heights.sea() : U32) && (h < far_run(word) : U32)

# the top of a far column's solid run: its ground under the sea, whose
# water is not solid, its run elsewhere
def far_solid_top(+word: U32) -> U32:
  Bool.pick(U32, far_sea(word), far_ground(word), far_run(word))

# the type at height y of a far column: leaves in the canopy, the sea or
# the trunk above the ground, the ground's own under it
def far_type(+word: U32, +y: U32) -> U32:
  +h = far_ground(word)
  Bool.pick(U32, (y >= far_low(word) : U32) && (y < far_top(word) : U32), 5,
    Bool.pick(U32, (y >= h : U32), Bool.pick(U32, far_sea(word), 8, 4), tnib(y, h)))

# the type at height y of a block whose types' word is word: a far column's
# (distant) or the window's
def type_in(+distant: Bool, +word: U32, +y: U32) -> U32:
  Bool.pick(U32, distant, far_type(word, y), nib_get(word, y))

# a column's word from its height and its trees, from that height up: the
# trunk is the only wood, four over the ground; leaves inside the run are
# the run's
def far_fin(+h: U32, m: Masks) -> U32:
  Masks{+wood, +leaf} = m
  +run = Bool.pick(U32, (h < Heights.sea() : U32), Heights.sea(), Bool.pick(U32, (wood > 0 : U32), (h + 4 : U32), h))
  +lb = U32.max((h + U32.from_nat(U32.ctz(leaf)) : U32), run)
  +lt = (h + U32.from_nat(U32.log2(leaf)) + 1 : U32)
  +slab = (lt > lb : U32)
  far_word(h, run, Bool.pick(U32, slab, lb, run), Bool.pick(U32, slab, lt, run))

def far_grown(+h: U32, +x: U32, +z: U32) -> U32:
  far_fin(h, canopy(25n, h, x, z, 0, Masks{0, 0}))

def far_col(+x: U32, +z: U32) -> U32:
  far_grown(terrain(x, z), x, z)

def load_far(ring: Array<U32>, +x: U32, +z: U32) -> Array<U32>:
  Array.set(U32, ring, far_at(x, z), far_col(x, z))

# a cell: the highest top of its sixteen columns, from (x, z) a multiple
# of four, then that top into each column's word. A cell at the
# map's edge shares its slots with the one 256 columns across, whose
# columns fill the ones it lacks: its top is the highest of both, never
# under a column's
def cell_top(n: Nat, +x: U32, +z: U32, +i: U32, +best: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  match n:
    case 0n:
      (w, +word) = r
      (w, U32.max(best, far_top(word)))
    case 1n+k:
      (w, +word) = r
      cell_top(k, x, z, (i + 1 : U32), U32.max(best, far_top(word)), Array.get(U32, w, far_at((x + (i + 1) / 4 : U32), (z + (i + 1) % 4 : U32))))

def cell_set(+slot: U32, +top: U32, r: Array<U32> & U32) -> Array<U32>:
  (w, +word) = r
  Array.set(U32, w, slot, far_under(word, top))

def cell_put(n: Nat, ring: Array<U32>, +x: U32, +z: U32, +i: U32, +top: U32) -> Array<U32>:
  match n:
    case 0n:
      ring
    case 1n+k:
      +slot = far_at((x + i / 4 : U32), (z + i % 4 : U32))
      cell_put(k, cell_set(slot, top, Array.get(U32, ring, slot)), x, z, (i + 1 : U32), top)

def cell_fin(+x: U32, +z: U32, r: Array<U32> & U32) -> Array<U32>:
  (w, +top) = r
  cell_put(16n, w, x, z, 0, top)

def load_cell(ring: Array<U32>, +x: U32, +z: U32) -> Array<U32>:
  cell_fin(x, z, cell_top(15n, x, z, 0, 0, Array.get(U32, ring, far_at(x, z))))

# every cell of the map, from its columns
def load_grid(ring: Array<U32>) -> Array<U32>:
  Util.lines(~Array<U32>, ~load_cell, 64n, 64n, ring, 0, 0, 4)

# the window, the far map around it, the clouds' map and the meadow's,
# from a corner
def load_world(w: World, +x: U32, +z: U32) -> World:
  W{ring, meta} = w
  relight(Util.lines(~World, ~load, 128n, 128n,
    W{Meadow.load(Clouds.load(256n, load_grid(Util.lines(~Array<U32>, ~load_far, 256n, 256n, ring, far_corner(x), far_corner(z), 1)), 0)), meta}, x, z, 1), 0, 128, 0, 128)

# the far map for the render: its corner's remainders by 256, x's over z's
def far_cam(meta: Meta) -> U32:
  Meta{m, +ox, +oz, q, np, gone} = meta
  (far_corner(ox) % 256 * 256 + far_corner(oz) % 256 : U32)

# the corner moves one column along an axis, up (pos) or down, and the
# row that came into view loads, the window's, and the far map's with
# its line of cells; the light spreads into the row and from it
def edge(+pos: Bool) -> U32: Bool.pick(U32, pos, 127, 0)

def shift_x(+pos: Bool, w: World) -> World:
  W{ring, meta} = w
  Meta{m, +ox, +oz, q, np, gone} = meta
  +nox = Bool.pick(U32, pos, (ox + 1 : U32), (ox - 1 : U32))
  +fx = (far_corner(nox) + Bool.pick(U32, pos, 255, 0) : U32)
  relight(Util.line(~World, ~load, 128n, W{Util.line(~Array<U32>, ~load_cell, 64n, Util.line(~Array<U32>, ~load_far, 256n, ring, fx, far_corner(oz), 0, 1), (fx - fx % 4 : U32), 0, 0, 4), Meta{m, nox, oz, q, np, gone}},
    Bool.pick(U32, pos, (ox + 128 : U32), nox), oz, 0, 1), edge(pos), (edge(pos) + 1 : U32), 0, 128)

def shift_z(+pos: Bool, w: World) -> World:
  W{ring, meta} = w
  Meta{m, +ox, +oz, q, np, gone} = meta
  +noz = Bool.pick(U32, pos, (oz + 1 : U32), (oz - 1 : U32))
  +fz = (far_corner(noz) + Bool.pick(U32, pos, 255, 0) : U32)
  relight(Util.line(~World, ~load, 128n, W{Util.line(~Array<U32>, ~load_cell, 64n, Util.line(~Array<U32>, ~load_far, 256n, ring, far_corner(ox), fz, 1, 0), 0, (fz - fz % 4 : U32), 4, 0), Meta{m, ox, noz, q, np, gone}},
    ox, Bool.pick(U32, pos, (oz + 128 : U32), noz), 1, 0), 0, 128, edge(pos), (edge(pos) + 1 : U32))

def shift(along_x: Bool, pos: Bool, w: World) -> World:
  match along_x:
    case True{}:
      shift_x(pos, w)
    case False{}:
      shift_z(pos, w)

# the player keeps local column 64: n columns past it, n shifts
def follow(n: Nat, +along_x: Bool, +pos: Bool, w: World) -> World:
  match n:
    case 0n:
      w
    case 1n+k:
      follow(k, along_x, pos, shift(along_x, pos, w))

def setbit(+b: U32, +ybit: U32, set: Bool) -> U32:
  Bool.pick(U32, set, (b .|. ybit : U32), (b .&. U32.not(ybit) : U32))

# A torch goes where the water comes into its cell. Its nibble at y cleared,
# the rest of the section kept.
def unlit(+word: U32, +y: U32) -> U32:
  Bool.pick(U32, U32.is_eq(nib_get(word, y), 9), nib_set(word, y, 0), word)

def unlit_col(go: Bool, c: Col, +y: U32) -> Col:
  match go:
    case False{}:
      c
    case True{}:
      Col{m, +a, +b, +cc, +d, water, lv} = c
      +k = (y / 8 % 4 : U32)
      Col{m, Bool.pick(U32, U32.is_eq(k, 0), unlit(a, y), a), Bool.pick(U32, U32.is_eq(k, 1), unlit(b, y), b),
        Bool.pick(U32, U32.is_eq(k, 2), unlit(cc, y), cc), Bool.pick(U32, U32.is_eq(k, 3), unlit(d, y), d), water, lv}

# an edit: the height's bit in the mask for a solid, its type in the
# nibble, and the section is remembered; water placed is a full cell, and a
# cell that stops being water holds no amount. Water cannot erase a bank; a
# solid placement can displace water.
def edit_levels(+lv: Levels, +y: U32, +k: U32, +amt: U32) -> Levels:
  Levels{+l0, +l1, +l2, +l3, +l4, +l5, +l6, +l7} = lv
  Levels{Bool.pick(U32, U32.is_eq(k, 0), byte_set(l0, y, amt), l0),
         Bool.pick(U32, U32.is_eq(k, 1), byte_set(l1, y, amt), l1),
         Bool.pick(U32, U32.is_eq(k, 2), byte_set(l2, y, amt), l2),
         Bool.pick(U32, U32.is_eq(k, 3), byte_set(l3, y, amt), l3),
         Bool.pick(U32, U32.is_eq(k, 4), byte_set(l4, y, amt), l4),
         Bool.pick(U32, U32.is_eq(k, 5), byte_set(l5, y, amt), l5),
         Bool.pick(U32, U32.is_eq(k, 6), byte_set(l6, y, amt), l6),
         Bool.pick(U32, U32.is_eq(k, 7), byte_set(l7, y, amt), l7)}

def edit_col(c: Col, +y: U32, +set: Bool, +what: U32) -> Col:
  Col{+m, +a, +b, +cc, +d, +water, +lv} = c
  +k = (y / 8 % 4 : U32)
  +bit = Util.bit(y)
  +wet = U32.is_eq(what, 8)
  +blocked = set && wet && Util.on(m, bit)
  +poured = set && wet && Bool.not(blocked)
  Col{Bool.pick(U32, blocked, m, setbit(m, bit, set && (what < 8 : U32))),
      Bool.pick(U32, Bool.not(blocked) && U32.is_eq(k, 0), nib_set(a, y, what), a),
      Bool.pick(U32, Bool.not(blocked) && U32.is_eq(k, 1), nib_set(b, y, what), b),
      Bool.pick(U32, Bool.not(blocked) && U32.is_eq(k, 2), nib_set(cc, y, what), cc),
      Bool.pick(U32, Bool.not(blocked) && U32.is_eq(k, 3), nib_set(d, y, what), d),
      setbit(water, bit, poured),
      Bool.pick(Levels, blocked, lv, edit_levels(lv, y, (y / 4 % 8 : U32), Bool.pick(U32, poured, full(), 0)))}

# The amount at a cell, set, the mask's bit following it (set exactly
# when the amount is over zero); a solid cell holds none, 255 is the most
# a cell holds, and water puts out a torch, and its light. The flow's
# one write.
def pour_col(c: Col, +y: U32, +a: U32) -> Col:
  Col{+m, ta, tb, tc, td, +water, +lv} = c
  +bit = Util.bit(y)
  +amt = Bool.pick(U32, Util.on(m, bit), 0, U32.min(a, full()))
  unlit_col((amt > 0 : U32), Col{m, ta, tb, tc, td, setbit(water, bit, (amt > 0 : U32)), edit_levels(lv, y, (y / 4 % 8 : U32), amt)}, y)

# an edited section written over the height y of (x, z), and remembered
def write_col(ring: Array<U32>, meta: Meta, +x: U32, +y: U32, +z: U32, +c: Col) -> World:
  Meta{m, ox, oz, q, +np, gone} = meta
  put_fin(Meta{Map.set(&2, Col, m, key(x, y, z), c), ox, oz, q, np, gone}, put_col(ring, sec_at(0, x, y, z), c, np))

def relit_if(go: Bool, w: World, +lx: U32, +lz: U32) -> World:
  match go:
    case False{}:
      w
    case True{}:
      relight_near(w, lx, lz)

def pour_fin(+meta: Meta, +x: U32, +z: U32, +lx: U32, +lz: U32, +y: U32, +a: U32, r: Array<U32> & Col) -> World:
  (ring, +c) = r
  relit_if((a > 0 : U32) && Util.on((plane(c) .&. U32.not(first(c)) : U32), Util.bit(y)),
    write_col(ring, meta, x, y, z, pour_col(c, y, a)), lx, lz)

def pour(w: World, +lx: U32, +y: U32, +lz: U32, +a: U32) -> World:
  W{ring, +meta} = w
  Meta{m, +ox, +oz, q, np, gone} = meta
  +x = (ox + lx : U32)
  +z = (oz + lz : U32)
  pour_fin(meta, x, z, lx, lz, y, a, get_col(ring, sec_at(0, x, y, z)))

def inside(+vx: F32, +vy: F32, +vz: F32) -> Bool:
  (vx > (0.0 - 0.5) : F32) && (vx < 127.5 : F32) &&
  (vz > (0.0 - 0.5) : F32) && (vz < 127.5 : F32) &&
  (vy > (0.0 - 0.5) : F32) && (vy < Heights.roof() - 0.5 : F32)

def solid_bit(+ybit: U32, r: Array<U32> & U32) -> Array<U32> & Bool:
  (w, b) = r
  (w, Util.on(b, ybit))

def solid_at(ok: Bool, w: Array<U32>, +base: U32, +x: U32, +y: U32, +z: U32) -> Array<U32> & Bool:
  match ok:
    case False{}:
      (w, False{})
    case True{}:
      solid_bit(Util.bit(y), Array.get(U32, w, sec_at(base, x, y, z)))

def solid(w: Array<U32>, +base: U32, +vx: F32, +vy: F32, +vz: F32) -> Array<U32> & Bool:
  solid_at(inside(vx, vy, vz), w, base, F32.to_u32(vx), F32.to_u32(F32.max(vy, 0.0)), F32.to_u32(vz))

# the same, on the world
def whole(-T: Type, meta: Meta, r: Array<U32> & T) -> World & T:
  (ring, s) = r
  (W{ring, meta}, s)

def wsolid(w: World, +x: F32, +y: F32, +z: F32) -> World & Bool:
  W{ring, +meta} = w
  whole(Bool, meta, solid(ring, base(meta), x, y, z))

# the type of the block at a local cell: 8 where the water mask has the
# bit, the type's nibble where the solid mask has it or it is a torch's,
# 0 (air) where neither, whatever the nibble holds from before
def voxel_fin(meta: Meta, +y: U32, +solid: U32, water: U32, r: Array<U32> & U32) -> World & U32:
  (ring, word) = r
  +bit = Util.bit(y)
  +nib = nib_get(word, y)
  (W{ring, meta}, Bool.pick(U32, Util.on(water, bit), 8, Bool.pick(U32, Util.on(solid, bit) || U32.is_eq(nib, 9), nib, 0)))

def voxel_water(meta: Meta, +y: U32, +slot: U32, +solid: U32, r: Array<U32> & U32) -> World & U32:
  (ring, water) = r
  voxel_fin(meta, y, solid, water, Array.get(U32, ring, Layout.type_at(slot, y)))

def voxel_solid(meta: Meta, +y: U32, +slot: U32, r: Array<U32> & U32) -> World & U32:
  (ring, solid) = r
  voxel_water(meta, y, slot, solid, Array.get(U32, ring, Layout.water_at(slot)))

def voxel(w: World, +lx: U32, +y: U32, +lz: U32) -> World & U32:
  W{ring, +meta} = w
  +slot = sec_at(base(meta), lx, y, lz)
  voxel_solid(meta, y, slot, Array.get(U32, ring, slot))

# a word of the section that holds the height y of a local column, by where
# it is in it (src/layout.bend, from the slot 0)
def word_at(w: World, +lx: U32, +y: U32, +lz: U32, +off: U32) -> World & U32:
  W{ring, +meta} = w
  whole(U32, meta, Array.get(U32, ring, (sec_at(base(meta), lx, y, lz) + off : U32)))

# the amount of water at a local cell, 0 to 255
def amount_fin(+y: U32, r: World & U32) -> World & U32:
  (w, word) = r
  (w, byte_get(word, y))

def amount_at(w: World, +lx: U32, +y: U32, +lz: U32) -> World & U32:
  amount_fin(y, word_at(w, lx, y, lz, Layout.amount_at(0, y)))

# the light of a local cell, 0 to 14
def light_fin(+y: U32, r: World & U32) -> World & U32:
  (w, word) = r
  (w, nib_get(word, y))

def light(w: World, +lx: U32, +y: U32, +lz: U32) -> World & U32:
  light_fin(y, word_at(w, lx, y, lz, Layout.light_at(0, y)))

# the units that dried (Flow.settle) or found no room (shove), counted
def dry(w: World, +k: U32) -> World:
  W{ring, meta} = w
  Meta{m, ox, oz, q, np, gone} = meta
  W{ring, Meta{m, ox, oz, q, np, (gone + k : U32)}}

# ---------- an edit ----------
# (after the reads it needs: defs come before their use)

# what a cell holding b takes of a: its room, none where the probe says 256
def fits(+a: U32, +b: U32) -> U32:
  U32.min(a, (full() - U32.min(b, full()) : U32))

# the amount at a cell, or 256 where water cannot go: a solid cell, one
# outside the ring, one over or under the world (the flow's probe too)
def probe_fin(+y: U32, +mask: U32, r: World & U32) -> World & U32:
  (w, a) = r
  (w, Bool.pick(U32, Util.on(mask, Util.bit(y)), 256, a))

def probe_mask(+lx: U32, +y: U32, +lz: U32, r: World & U32) -> World & U32:
  (w, mask) = r
  probe_fin(y, mask, amount_at(w, lx, y, lz))

def probe_in(ok: Bool, w: World, +lx: U32, +y: U32, +lz: U32) -> World & U32:
  match ok:
    case False{}:
      (w, 256)
    case True{}:
      probe_mask(lx, y, lz, word_at(w, lx, y, lz, 0))

def probe(w: World, +lx: U32, +y: U32, +lz: U32) -> World & U32:
  probe_in((lx < 128 : U32) && (lz < 128 : U32) && (y < Heights.top() : U32), w, lx, y, lz)

# A solid placed in water shoves the water up its column, into the first
# cells with room, each marked so the flow takes it from there (a lake
# rises by what the block took); what finds no room under a ceiling or
# the world's top is gone, counted. One def, the fuel first: r is the
# probe of the cell at y, and the loop ends by spending its fuel.
def shove_put(open: Bool, +lx: U32, +y: U32, +lz: U32, +b: U32, +give: U32, w: World) -> World:
  match open:
    case False{}:
      w
    case True{}:
      mark_around(pour(w, lx, y, lz, (b + give : U32)), lx, y, lz)

def shove_next(open: Bool, +lx: U32, +y: U32, +lz: U32, +b: U32, +give: U32, w: World) -> World & U32:
  probe(shove_put(open, lx, y, lz, b, give, w), lx, (y + 1 : U32), lz)

def shove_fin(n: Nat, done: Bool, +lx: U32, +y: U32, +lz: U32, +a: U32, r: World & U32) -> World:
  match n:
    case 0n:
      (w, b) = r
      dry(w, a)
    case 1n+k:
      match done:
        case True{}:
          (w, b) = r
          dry(w, a)
        case False{}:
          (w, +b) = r
          +open = (b < 256 : U32)
          +give = fits(a, b)
          +rest = (a - give : U32)
          shove_fin(k, Bool.not(open) || U32.is_eq(rest, 0), lx, (y + 1 : U32), lz, rest, shove_next(open, lx, y, lz, b, give, w))

def shove_if(some: Bool, w: World, +lx: U32, +y: U32, +lz: U32, +a: U32) -> World:
  match some:
    case False{}:
      w
    case True{}:
      shove_fin(U32.to_nat(Heights.top()), False{}, lx, (y + 1 : U32), lz, a, probe(w, lx, (y + 1 : U32), lz))

def shove(w: World, +lx: U32, +y: U32, +lz: U32, +a: U32) -> World:
  shove_if((a > 0 : U32), w, lx, y, lz, a)

# the water a solid placed at y would shove: the cell's amount, where a
# solid is placed on water
def shoved(c: Col, +y: U32, set: Bool, +what: U32) -> Col & U32:
  Col{m, a, b, cc, d, +water, +lv} = c
  +bit = Util.bit(y)
  +solid = set && (what < 8 : U32)
  (Col{m, a, b, cc, d, water, lv}, Bool.pick(U32, solid && Util.on(water, bit), amount(lv, y), 0))

def edit_put(meta: Meta, +x: U32, +z: U32, +lx: U32, +lz: U32, +y: U32, set: Bool, +what: U32, ring: Array<U32>, r: Col & U32) -> World:
  (c, +out) = r
  shove(mark_around(write_col(ring, meta, x, y, z, edit_col(c, y, set, what)), lx, y, lz), lx, y, lz, out)

def edit_fin(meta: Meta, +x: U32, +z: U32, +lx: U32, +lz: U32, +y: U32, +set: Bool, +what: U32, r: Array<U32> & Col) -> World:
  (ring, c) = r
  edit_put(meta, x, z, lx, lz, y, set, what, ring, shoved(c, y, set, what))

def edit_cell(w: World, +lx: U32, +lz: U32, +y: U32, set: Bool, +what: U32) -> World:
  W{ring, +meta} = w
  Meta{m, +ox, +oz, q, np, gone} = meta
  +x = (ox + lx : U32)
  +z = (oz + lz : U32)
  edit_fin(meta, x, z, lx, lz, y, set, what, get_col(ring, sec_at(0, x, y, z)))

# a break takes the torch that stood on the block
def topple_if(torch: Bool, w: World, +lx: U32, +lz: U32, +y: U32) -> World:
  match torch:
    case False{}:
      w
    case True{}:
      edit_cell(w, lx, lz, y, False{}, 0)

def topple_fin(+lx: U32, +lz: U32, +y: U32, +loose: Bool, r: World & U32) -> World:
  (w, what) = r
  topple_if(loose && U32.is_eq(what, 9), w, lx, lz, y)

def topple(+loose: Bool, w: World, +lx: U32, +lz: U32, +y: U32) -> World:
  topple_fin(lx, lz, y, loose, voxel(w, lx, y, lz))

def edit(w: World, +lx: U32, +lz: U32, +y: U32, +set: Bool, +what: U32) -> World:
  relight_near(topple(Bool.not(set) && (y + 1 < Heights.top() : U32), edit_cell(w, lx, lz, y, set, what), lx, lz, (y + 1 : U32)), lx, lz)

# ---------- a point in water ----------
# whether a point is in water: its cell holds some, and the point is under
# the cell's plane (the player's physics, at the waist)
def wet_fin(+y: F32, r: World & U32) -> World & Bool:
  (w, +a) = r
  (w, (a > 0 : U32) && (Util.fracf(y) * 255.0 < U32.to_f32(a) : F32))

def wet_in(ok: Bool, w: World, +x: F32, +y: F32, +z: F32) -> World & Bool:
  match ok:
    case False{}:
      (w, False{})
    case True{}:
      wet_fin(y, amount_at(w, F32.to_u32(x), F32.to_u32(y), F32.to_u32(z)))

def wet_at(w: World, +x: F32, +y: F32, +z: F32) -> World & Bool:
  wet_in(inside(x, y, z), w, x, y, z)

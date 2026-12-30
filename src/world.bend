import Base
import ./util.bend as Util
import ./clouds.bend as Clouds
import ./meadow.bend as Meadow

# THE WORLD: endless, seeded, and one array of it shared by every pixel.
#
# `Array` in Bend is a `Type`: one owner. Since Bend 2.0.22 an `@unsafe` def
# may hand one array to both sides of a fork anyway (two handles to one
# block, `Array.join` gives it back), so the columns around the player live
# in an `Array<U32>`: sixteen words a column, the first a mask whose bit
# y says "there is a solid at height y", the next four the types of the
# 32 blocks, four bits each, then a non-solid water mask at slot + 5, at
# slots 6..13 the amount of water in each cell, 0 to 255 units in a
# byte, at slot + 14 the leaves and the torches, at + 15 the cells
# holding less than 255 units. Every primary ray with water enabled reads
# both masks through its handle, once per column it crosses, the type
# once, at the hit, and the amount once, where it first enters water; an
# edit is a few `Array.set` on the host; a built world costs what an
# untouched one does. 32 heights in one word is what makes this cheap:
# the ray reads a column as a machine word, and break/place is one bit.

# The terrain's noise. Its hash mixes its bits: a product is a ramp along
# each axis at any distance (the texture's hash, in render.bend, is a
# product, fine at the eight tile coordinates).
def seed() -> U32: 7

def hmix(+i: U32, +j: U32) -> F32:
  +h = (i * 374761393 + j * 668265263 + seed() * 2246822519 : U32)
  +g = (U32.xor(h, (h / 8192 : U32)) * 1274126177 : U32)
  (Util.u2f((U32.xor(g, (g / 65536 : U32)) % 256 : U32)) / 255.0 : F32)

def tnoise(+u: F32, +v: F32) -> F32:
  +i = Util.f2u(u)
  +j = Util.f2u(v)
  +fu = Util.smooth((u - Util.u2f(i) : F32))
  +fv = Util.smooth((v - Util.u2f(j) : F32))
  +a = hmix(i, j)
  +b = hmix((i + 1 : U32), j)
  +c = hmix(i, (j + 1 : U32))
  +d = hmix((i + 1 : U32), (j + 1 : U32))
  ((a * (1.0 - fu) + b * fu) * (1.0 - fv) + (c * (1.0 - fu) + d * fu) * fv : F32)

# ---------- the world ----------

# A seeded noise says the terrain of any column; a Map keeps the columns
# the player edited (key "x,z"); a ring of 128 x 128 columns holds the ones
# around the player. Everything the renderer and the physics see is local
# to the ring's corner (ox, oz), which follows the player one column at a
# time, loading the row that came into view. World column (x, z) sits at
# slot (x * 128 + z) * 16 mod 2^18 (the array's low 2^18 words; the far
# ring lives above them), so the loaded window is one-to-one with the
# slots and local column (lx, lz) is at (base + lx * 128 + lz) * 16, base
# = ox * 128 + oz: the one word a reader
# carries. Slot + 0 is the mask, + 1 + y / 8 the word with the type of
# height y, in its nibble y % 8. Slot + 5 holds water occupancy, and
# + 6 + y / 4 the amount of water at height y, in its byte. Slot + 14
# is the leaf plane (leaf_at). The flow's mark, which no ray reads, lies
# apart (mark_at): bit y says cell y is due a step, and the column's slot
# is then in the world's queue, once, until the flow pops it. Slot
# + 15 is the partial mask, bit y set when 0 < amount < 255, written with
# the amounts; the world counts these cells over the window (partials),
# and a frame with none walks the ray as if every wet cell were full.

def col_at(+base: U32, +x: U32, +z: U32) -> U32:
  (((base + x * 128 + z) * 16) .&. 262143 : U32)

# a local cell as one word, (lx * 32 + y) * 128 + lz, and back: the
# pick's (Player.aim) and the light's rounds'
def pk_u(+x: U32, +y: U32, +z: U32) -> U32:
  ((x * 32 + y) * 128 + z : U32)

def ix_x(+i: U32) -> U32: (i / 4096 : U32)
def ix_y(+i: U32) -> U32: (i / 128 % 32 : U32)
def ix_z(+i: U32) -> U32: (i % 128 : U32)

# the leaf plane of the column at a slot: bit y where its block is leaves,
# or a torch where it is not solid; a ray reads it from the line of
# memory the solid mask came in
def leaf_at(+slot: U32) -> U32:
  (slot + 14 : U32)

# the flow's mark of the column at a slot: a word a column from 2^19 on,
# past the meadow's map
def mark_at(+slot: U32) -> U32:
  (524288 + slot / 16 : U32)

# the block types: 0 grass, 1 dirt, 2 stone, 3 sand, 4 wood, 5 leaves,
# 6 brick, 7 snow; 8 is water, held in a separate non-solid mask; 9 a
# torch, in neither mask: its nibble in a cell that is not solid
def nib_set(+word: U32, +y: U32, +what: U32) -> U32:
  +sh = U32.shln(1, U32.to_nat((y % 8 * 4 : U32)))
  ((word .&. U32.not((sh * 15 : U32))) .|. (sh * what : U32) : U32)

def nib_get(+word: U32, +y: U32) -> U32:
  (word / U32.shln(1, U32.to_nat((y % 8 * 4 : U32))) % 16 : U32)

# the same read for the device, which never shifts by a variable: 16^i as
# a select
def pow16(+i: U32) -> U32:
  Bool.pick(U32, (i < 4 : U32),
    Bool.pick(U32, (i < 2 : U32), Bool.pick(U32, U32.is_eq(i, 0), 1, 16), Bool.pick(U32, U32.is_eq(i, 2), 256, 4096)),
    Bool.pick(U32, (i < 6 : U32), Bool.pick(U32, U32.is_eq(i, 4), 65536, 1048576), Bool.pick(U32, U32.is_eq(i, 6), 16777216, 268435456)))

def nib_at(+word: U32, +y: U32) -> U32:
  (word / pow16((y % 8 : U32)) % 16 : U32)

# hills, three octaves of the noise
def terrain(+x: U32, +z: U32) -> U32:
  +fx = Util.u2f(x)
  +fz = Util.u2f(z)
  +n = (0.55 * tnoise((fx * 0.031 : F32), (fz * 0.031 : F32))
        + 0.3 * tnoise((fx * 0.09 + 17.0 : F32), (fz * 0.09 + 5.0 : F32))
        + 0.15 * tnoise((fx * 0.23 + 3.0 : F32), (fz * 0.23 + 11.0 : F32)) : F32)
  F32.to_u32(F32.clamp((3.0 + 24.0 * n : F32), 2.0, 27.0))

# Water's surface also sets where grass and trees can grow.
def sea() -> U32: 12

# The top is sand when low, dirt under water, grass on dry ground and
# snow when high; three of dirt under it, stone below.
def tnib(+y: U32, +h: U32) -> U32:
  +cap = Bool.pick(U32, (h <= 6 : U32), 3,
    Bool.pick(U32, (h < sea() : U32), 1, Bool.pick(U32, (h >= 25 : U32), 7, 0)))
  Bool.pick(U32, U32.is_eq((y + 1 : U32), h), cap, Bool.pick(U32, ((y + 4 : U32) >= h : U32), 1, 2))

def tree_ground(+h: U32) -> Bool:
  (h >= sea() : U32) && (h >= 7 : U32) && (h <= 24 : U32)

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

# the tree at (tx, tz), d columns away: its bits in this column
def tree_bits(grows: Bool, +d: U32, +corner: Bool, +th: U32, m: Masks) -> Masks:
  match grows:
    case False{}:
      m
    case True{}:
      Masks{+wood, +leaf} = m
      +low = U32.shln(1, U32.to_nat(th))
      Masks{Bool.pick(U32, U32.is_eq(d, 0), (wood .|. (low * 15 : U32) : U32), wood),
            (leaf .|. Bool.pick(U32, U32.is_eq(d, 0), (low * 48 : U32),
                       Bool.pick(U32, U32.is_eq(d, 1), (low * 28 : U32),
                       Bool.pick(U32, corner, 0, (low * 12 : U32)))) : U32)}

def tree_here(+tx: U32, +tz: U32, +d: U32, +corner: Bool, m: Masks) -> Masks:
  +th = terrain(tx, tz)
  tree_bits(tree_at(tx, tz) && tree_ground(th), d, corner, th, m)

def canopy(n: Nat, +x: U32, +z: U32, +i: U32, m: Masks) -> Masks:
  match n:
    case 0n:
      m
    case 1n+k:
      +dx = (i / 5 : U32)
      +dz = (i % 5 : U32)
      +ax = Bool.pick(U32, (dx > 2 : U32), (dx - 2 : U32), (2 - dx : U32))
      +az = Bool.pick(U32, (dz > 2 : U32), (dz - 2 : U32), (2 - dz : U32))
      canopy(k, x, z, (i + 1 : U32),
             tree_here((x + dx - 2 : U32), (z + dz - 2 : U32), U32.max(ax, az), U32.is_eq(ax, 2) && U32.is_eq(az, 2), m))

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

def types_word(+k: U32, +h: U32, +wood: U32, +leaf: U32) -> U32:
  tword(8n, (k * 8 + 7 : U32), U32.shln(128, U32.to_nat((k * 8 : U32))), h, wood, leaf, 0)

# Water fills low terrain to y=12. Keeping its mask separate lets physics,
# picking, shadows and occlusion read exactly the same solid word as before.
def flood(+h: U32, +solid: U32) -> U32:
  ((U32.shln(1, U32.to_nat(sea())) - 1) .&. U32.not(((U32.shln(1, U32.to_nat(h)) - 1) .|. solid : U32)) : U32)

# The amount of water in each cell, 0 to 255 units in a byte, eight words
# a column, four cells a word: the water mask's bit y is set exactly when
# the amount at y is over zero, so the ray keeps walking the mask. A unit
# is 1/255 of a block: the flow rests at a unit's difference between
# neighbours, and that slope must not show (an eighth did). A column is
# born full wherever its mask has a bit, as is one from a save that
# predates the amounts.
def full() -> U32: 255

type Levels is Data:
  Levels{l0: U32, l1: U32, l2: U32, l3: U32, l4: U32, l5: U32, l6: U32, l7: U32}

# the byte of height y in its word (host: a variable shift)
def byte_shift(+y: U32) -> Nat:
  U32.to_nat((y % 4 * 8 : U32))

def byte_set(+word: U32, +y: U32, +v: U32) -> U32:
  ((word .&. U32.not(U32.shln(255, byte_shift(y)))) .|. U32.shln(v, byte_shift(y)) : U32)

def byte_get(+word: U32, +y: U32) -> U32:
  (U32.shrn(word, byte_shift(y)) .&. 255 : U32)

# the same on the device, without a variable shift
def pow256(+i: U32) -> U32:
  Bool.pick(U32, (i < 2 : U32), Bool.pick(U32, U32.is_eq(i, 0), 1, 256), Bool.pick(U32, U32.is_eq(i, 2), 65536, 16777216))

def byte_at(+word: U32, +y: U32) -> U32:
  (word / pow256((y % 4 : U32)) % 256 : U32)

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
  byte_get(level_word(lv, (y / 4 : U32)), y)

type Col is Data:
  Col{mask: U32, t0: U32, t1: U32, t2: U32, t3: U32, water: U32, lv: Levels}

# a column from its six words, full wherever there is water
def col6(m: U32, a: U32, b: U32, c: U32, d: U32, +water: U32) -> Col:
  Col{m, a, b, c, d, water, full_levels(water)}

def masks(c: Col) -> U32 & U32:
  Col{m, a, b, cc, d, water, lv} = c
  (m, water)

def levels(c: Col) -> Levels:
  Col{m, a, b, cc, d, water, lv} = c
  lv

def column_fin(+h: U32, m: Masks) -> Col:
  Masks{+wood, +leaf} = m
  +solid = ((U32.shln(1, U32.to_nat(h)) - 1) .|. wood .|. leaf : U32)
  col6(solid,
       types_word(0, h, wood, leaf), types_word(1, h, wood, leaf), types_word(2, h, wood, leaf), types_word(3, h, wood, leaf), flood(h, solid))

def column(+x: U32, +z: U32) -> Col:
  column_fin(terrain(x, z), canopy(25n, x, z, 0, Masks{0, 0}))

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

def pop(+x: U32) -> U32:
  +a = (x - ((x / 2 : U32) .&. 1431655765) : U32)
  +b = ((a .&. 858993459) + ((a / 4 : U32) .&. 858993459) : U32)
  +c = ((b + (b / 16 : U32)) .&. 252645135 : U32)
  ((c * 16843009) / 16777216 : U32)

# the bits of a type word's eight blocks that are of the kind what
def kind_byte(n: Nat, +word: U32, +what: U32, +i: U32, +acc: U32) -> U32:
  match n:
    case 0n:
      acc
    case 1n+k:
      kind_byte(k, word, what, (i + 1 : U32), (acc + Bool.pick(U32, U32.is_eq(nib_get(word, i), what), U32.shln(1, U32.to_nat(i)), 0) : U32))

def kind(+what: U32, +a: U32, +b: U32, +c: U32, +d: U32) -> U32:
  (kind_byte(8n, a, what, 0, 0) + kind_byte(8n, b, what, 0, 0) * 256 + kind_byte(8n, c, what, 0, 0) * 65536 + kind_byte(8n, d, what, 0, 0) * 16777216 : U32)

# the leaf plane: the solid leaves and the torches, in cells neither
# solid nor wet
def plane(c: Col) -> U32:
  Col{+m, +a, +b, +cc, +d, +water, lv} = c
  ((m .&. kind(5, a, b, cc, d)) .|. (U32.not((m .|. water : U32)) .&. kind(9, a, b, cc, d)) : U32)

# A column's fourteen words in the ring's order are the record's fields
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
  (Array.set(U32, ring, (slot + 15 : U32), mask), (np - pop(old) + pop(mask) : U32))

def put_go(n: Nat, ring: Array<U32>, +slot: U32, +i: U32, +c: Col) -> Array<U32>:
  match n:
    case 0n:
      ring
    case 1n+k:
      put_go(k, Array.set(U32, ring, (slot + i : U32), first(c)), slot, (i + 1 : U32), turned(c, 0))

# a column written at a slot: the ring, and the count of partial cells
def put_col(ring: Array<U32>, +slot: U32, +c: Col, +np: U32) -> Array<U32> & U32:
  put_partial(np, slot, partial_mask(levels(c)),
    Array.get(U32, put_go(14n, Array.set(U32, ring, leaf_at(slot), plane(c)), slot, 0, c), (slot + 15 : U32)))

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

def edits(meta: Meta) -> Map<&2, Col>:
  Meta{m, ox, oz, q, np, gone} = meta
  m

# a world from a written column: its count of partial cells follows
def put_fin(meta: Meta, r: Array<U32> & U32) -> World:
  Meta{m, ox, oz, q, old, gone} = meta
  (ring, np) = r
  W{ring, Meta{m, ox, oz, q, np, gone}}

def key(+x: U32, +z: U32) -> String:
  U32.show(x) ++ "," ++ U32.show(z)

# ---------- the flow's marks ----------

# A mark says the flow steps these cells of the column next tick; the
# first mark on a column queues its slot. Marks are on slots, so a mark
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
  W{Array.set(U32, ring, mark_at(slot), (had .|. bits : U32)), Meta{m, ox, oz, queue_if(U32.is_eq(had, 0), slot, q), np, gone}}

def mark_in(ok: Bool, w: World, +lx: U32, +lz: U32, +bits: U32) -> World:
  match ok:
    case False{}:
      w
    case True{}:
      W{ring, +meta} = w
      +slot = col_at(base(meta), lx, lz)
      mark_fin(meta, slot, bits, Array.get(U32, ring, mark_at(slot)))

# the cells `bits` of a local column; outside the window, nothing
def mark(w: World, +lx: U32, +lz: U32, +bits: U32) -> World:
  mark_in((lx < 128 : U32) && (lz < 128 : U32), w, lx, lz, bits)

# what a change at a cell may set flowing: the cell, the one above it,
# and its four sides
def mark_around(w: World, +lx: U32, +y: U32, +lz: U32) -> World:
  +bit = U32.shln(1, U32.to_nat(y))
  mark(mark(mark(mark(mark(w, lx, lz, U32.shln(3, U32.to_nat(y))),
    (lx + 1 : U32), lz, bit), (lx - 1 : U32), lz, bit), lx, (lz + 1 : U32), bit), lx, (lz - 1 : U32), bit)

# ---------- the blocks' light ----------
# A cell's light from the torches, 0 to 14, as Minecraft's block light: a
# torch's cell holds 14, and the light spreads through the cells that are
# not solid, one less a step; a cell holds the most any path brings it.
# A nibble a height, as the types are, four words a column from 540672
# on, past the flow's marks.
def light_at(+slot: U32) -> U32:
  (540672 + slot / 4 : U32)

# the nibbles of 14 under a byte's torches
def lit_byte(n: Nat, +bits: U32, +i: U32, +acc: U32) -> U32:
  match n:
    case 0n:
      acc
    case 1n+k:
      lit_byte(k, bits, (i + 1 : U32), (acc + Bool.pick(U32, Util.on(bits, U32.shln(1, U32.to_nat(i))), nib_set(0, i, 14), 0) : U32))

# a column's own light: 14 in a torch's cell, none elsewhere
def own_fin(+slot: U32, +solid: U32, r: Array<U32> & U32) -> Array<U32>:
  (ring, +plane) = r
  +t = (plane .&. U32.not(solid) : U32)
  +a = light_at(slot)
  Array.set(U32, Array.set(U32, Array.set(U32, Array.set(U32, ring,
    a, lit_byte(8n, (t % 256 : U32), 0, 0)), (a + 1 : U32), lit_byte(8n, (t / 256 % 256 : U32), 0, 0)),
    (a + 2 : U32), lit_byte(8n, (t / 65536 % 256 : U32), 0, 0)), (a + 3 : U32), lit_byte(8n, (t / 16777216 : U32), 0, 0))

def own(+slot: U32, r: Array<U32> & U32) -> Array<U32>:
  (ring, +solid) = r
  own_fin(slot, solid, Array.get(U32, ring, leaf_at(slot)))

# n columns of a box nz deep from local (x0, z0), the ith on
def owned(n: Nat, ring: Array<U32>, +base: U32, +x0: U32, +z0: U32, +nz: U32, +i: U32) -> Array<U32>:
  match n:
    case 0n:
      ring
    case 1n+k:
      +slot = col_at(base, (x0 + i / nz : U32), (z0 + i % nz : U32))
      owned(k, own(slot, Array.get(U32, ring, slot)), base, x0, z0, nz, (i + 1 : U32))

# A lit cell is a seed: its word (pk_u) times 16, plus its level.
def seeds_word(n: Nat, +word: U32, +id: U32, +i: U32, +acc: List<&2, U32>) -> List<&2, U32>:
  match n:
    case 0n:
      acc
    case 1n+k:
      +l = nib_get(word, i)
      seeds_word(k, word, id, (i + 1 : U32), Bool.pick(List<&2, U32>, (l > 0 : U32), (((id + i * 128) * 16 + l : U32) <> acc), acc))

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
      +x = (x0 + i / nz : U32)
      +z = (z0 + i % nz : U32)
      gathered(k, base, x0, z0, nz, (i + 1 : U32), seeds_col(4n, light_at(col_at(base, x, z)), pk_u(x, 0, z), r))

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
  give_word(ok && Bool.not(Util.on(solid, U32.shln(1, U32.to_nat(y)))), n, y, a, l, next, Array.get(U32, ring, a))

def give(+ok: Bool, +n: U32, +base: U32, +l: U32, r: Array<U32> & List<&2, U32>) -> Array<U32> & List<&2, U32>:
  (ring, next) = r
  +slot = col_at(base, ix_x(n), ix_z(n))
  give_solid(ok, n, ix_y(n), (light_at(slot) + ix_y(n) / 8 : U32), l, next, Array.get(U32, ring, slot))

def spread(+id: U32, +base: U32, +l: U32, r: Array<U32> & List<&2, U32>) -> Array<U32> & List<&2, U32>:
  +x = ix_x(id)
  +y = ix_y(id)
  +z = ix_z(id)
  give((x < 127 : U32), (id + 4096 : U32), base, l, give((x > 0 : U32), (id - 4096 : U32), base, l,
    give((y < 31 : U32), (id + 128 : U32), base, l, give((y > 0 : U32), (id - 128 : U32), base, l,
      give((z < 127 : U32), (id + 1 : U32), base, l, give((z > 0 : U32), (id - 1 : U32), base, l, r))))))

def round(f: List<&2, U32>, +base: U32, +l: U32, r: Array<U32> & List<&2, U32>) -> Array<U32> & List<&2, U32>:
  match f:
    case []:
      r
    case id <> t:
      round(t, base, l, spread(id, base, l, r))

# the seeds at level l, into the frontier f
def picked(s: List<&2, U32>, +l: U32, +f: List<&2, U32>) -> List<&2, U32>:
  match s:
    case []:
      f
    case +h <> t:
      picked(t, l, Bool.pick(List<&2, U32>, U32.is_eq((h % 16 : U32), l), ((h / 16 : U32) <> f), f))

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
  W{relit(b, gathered(U32.to_nat(((U32.min((x1 + 1 : U32), 128) - ex) * nz : U32)), b, ex, ez, nz, 0,
      (owned(U32.to_nat(((x1 - x0) * (z1 - z0) : U32)), ring, b, x0, z0, (z1 - z0 : U32), 0), []))), meta}

# the light a change at a column can reach: 13 columns each way
def relight_near(w: World, +lx: U32, +lz: U32) -> World:
  relight(w, (lx - U32.min(lx, 13) : U32), U32.min((lx + 14 : U32), 128), (lz - U32.min(lz, 13) : U32), U32.min((lz + 14 : U32), 128))

# ---------- loading ----------

# a column comes back from the edits if the player ever touched it, else
# from the terrain; one from the edits is stepped once, wherever it holds
# water, and so are its four sides, whatever they hold
def load_put(ring: Array<U32>, meta: Meta, +x: U32, +z: U32, r: Map<&2, Col> & Col) -> World:
  Meta{old, +ox, +oz, q, +np, gone} = meta
  (m, c) = r
  Col{sm, ta, tb, tc, td, +water, lv} = c
  +lx = (x - ox : U32)
  +lz = (z - oz : U32)
  mark(mark(mark(mark(mark(put_fin(Meta{m, ox, oz, q, np, gone}, put_col(ring, col_at(0, x, z), Col{sm, ta, tb, tc, td, water, lv}, np)),
    lx, lz, water), (lx + 1 : U32), lz, 4294967295), (lx - 1 : U32), lz, 4294967295),
    lx, (lz + 1 : U32), 4294967295), lx, (lz - 1 : U32), 4294967295)

def load_had(had: Bool, ring: Array<U32>, m: Map<&2, Col>, meta: Meta, +x: U32, +z: U32) -> World:
  match had:
    case True{}:
      load_put(ring, meta, x, z, Map.get(Col, col6(0, 0, 0, 0, 0, 0), m, key(x, z)))
    case False{}:
      Meta{old, ox, oz, q, +np, gone} = meta
      put_fin(Meta{m, ox, oz, q, np, gone}, put_col(ring, col_at(0, x, z), column(x, z), np))

def load_go(ring: Array<U32>, meta: Meta, +x: U32, +z: U32, r: Map<&2, Col> & Bool) -> World:
  (m, had) = r
  load_had(had, ring, m, meta, x, z)

def load(w: World, +x: U32, +z: U32) -> World:
  W{ring, +meta} = w
  load_go(ring, meta, x, z, Map.has(&2, Col, edits(meta), key(x, z)))

# n columns from (x, z) a step of (dx, dz) apart: a row, and a whole window
def load_line(n: Nat, w: World, +x: U32, +z: U32, +dx: U32, +dz: U32) -> World:
  match n:
    case 0n:
      w
    case 1n+k:
      load_line(k, load(w, x, z), (x + dx : U32), (z + dz : U32), dx, dz)

def load_all(n: Nat, w: World, +x: U32, +z: U32) -> World:
  match n:
    case 0n:
      w
    case 1n+k:
      load_all(k, load_line(128n, w, x, z, 0, 1), (x + 1 : U32), z)

# ---------- the far map: the terrain beyond the window, a word a column ----------
# Past the window a ray goes on over a map of 256 x 256 columns around
# it, at the array's word 2^18 and on (Render.run_far): a column's shape,
# as Distant Horizons keeps its nearest level, not its blocks. A word:
# bits 0..4 the ground's height h, the types under it as tnib gives them;
# bits 5..9 the top of the solid run from the floor, h, or the trunk's
# wood over it, or the sea's plane over a bed under it; bits 10..14 and
# 15..19 the bottom and the top of the leaves over that run, none when
# equal; bits 20..24 the highest top of the column's cell, the 4 x 4
# columns from a multiple of four, so a ray over it skips the cell. World
# column (x, z) sits at 2^18 + (x mod 256) * 256 + z mod 256: the map's
# corner is the window's less 64 on each axis, and the render finds a
# column from the corner's remainders by 256 (far_cam). Edits do not
# reach it.
def far_corner(+o: U32) -> U32:
  (o - 64 : U32)

def far_at(+x: U32, +z: U32) -> U32:
  (262144 + (x .&. 255) * 256 + (z .&. 255) : U32)

def far_word(+h: U32, +run: U32, +lb: U32, +lt: U32) -> U32:
  (h + 32 * run + 1024 * lb + 32768 * lt : U32)

# a height of a far column's word, from its bit k on
def field(+word: U32, +k: Nat) -> U32:
  (U32.shrn(word, k) .&. 31 : U32)

# the highest solid top of a column: its run's or its canopy's
def far_top(+word: U32) -> U32:
  U32.max(field(word, 5n), field(word, 15n))

# a far column the sea is over: its run is the sea's plane over its
# ground, so a map of zeros, never loaded, holds no sea
def far_sea(+word: U32) -> Bool:
  +h = (word .&. 31 : U32)
  (h < sea() : U32) && (h < field(word, 5n) : U32)

# the top of a far column's solid run: its ground under the sea, whose
# water is not solid, its run elsewhere
def far_solid_top(+word: U32) -> U32:
  Bool.pick(U32, far_sea(word), (word .&. 31 : U32), field(word, 5n))

# the type at height y of a far column: leaves in the canopy, the sea or
# the trunk above the ground, the ground's own under it
def far_type(+word: U32, +y: U32) -> U32:
  +h = (word .&. 31 : U32)
  Bool.pick(U32, (y >= field(word, 10n) : U32) && (y < field(word, 15n) : U32), 5,
    Bool.pick(U32, (y >= h : U32), Bool.pick(U32, far_sea(word), 8, 4), tnib(y, h)))

# the lowest set bit of a mask and one past the highest, lo + 64 * hi;
# 32 for none
def span(n: Nat, +m: U32, +y: U32, +lo: U32, +hi: U32) -> U32:
  match n:
    case 0n:
      (lo + 64 * hi : U32)
    case 1n+k:
      +on = Util.on(m, U32.shln(1, U32.to_nat(y)))
      span(k, m, (y + 1 : U32), Bool.pick(U32, on, U32.min(lo, y), lo), Bool.pick(U32, on, (y + 1 : U32), hi))

# a column's word from its height and its trees: the trunk is the only
# wood, four over the ground; leaves inside the run are the run's
def far_fin(+h: U32, m: Masks) -> U32:
  Masks{+wood, +leaf} = m
  +run = Bool.pick(U32, (h < sea() : U32), sea(), Bool.pick(U32, (wood > 0 : U32), (h + 4 : U32), h))
  +s = span(32n, leaf, 0, 32, 0)
  +lb = U32.max((s % 64 : U32), run)
  +lt = (s / 64 : U32)
  +slab = (lt > lb : U32)
  far_word(h, run, Bool.pick(U32, slab, lb, 0), Bool.pick(U32, slab, lt, 0))

def far_col(+x: U32, +z: U32) -> U32:
  far_fin(terrain(x, z), canopy(25n, x, z, 0, Masks{0, 0}))

# a line of n columns from (x, z) a step of (dx, dz) apart, and the map
def load_far_line(n: Nat, ring: Array<U32>, +x: U32, +z: U32, +dx: U32, +dz: U32) -> Array<U32>:
  match n:
    case 0n:
      ring
    case 1n+k:
      load_far_line(k, Array.set(U32, ring, far_at(x, z), far_col(x, z)), (x + dx : U32), (z + dz : U32), dx, dz)

# a cell: the highest top of its sixteen columns, from (x, z) a multiple
# of four, then that top into each column's bits 20..24. A cell at the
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
  Array.set(U32, w, slot, (word % 1048576 + 1048576 * top : U32))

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

# n cells from the one at (x, z), a step of (dx, dz) cells apart
def load_cells(n: Nat, ring: Array<U32>, +x: U32, +z: U32, +dx: U32, +dz: U32) -> Array<U32>:
  match n:
    case 0n:
      ring
    case 1n+k:
      load_cells(k, load_cell(ring, x, z), (x + 4 * dx : U32), (z + 4 * dz : U32), dx, dz)

# the whole map, its columns then its cells
def load_far(n: Nat, ring: Array<U32>, +x: U32, +z: U32) -> Array<U32>:
  match n:
    case 0n:
      ring
    case 1n+k:
      load_far(k, load_far_line(256n, ring, x, z, 0, 1), (x + 1 : U32), z)

def load_grid(n: Nat, ring: Array<U32>, +x: U32) -> Array<U32>:
  match n:
    case 0n:
      ring
    case 1n+k:
      load_grid(k, load_cells(64n, ring, x, 0, 0, 1), (x + 4 : U32))

# the window, the far map around it, the clouds' map and the meadow's,
# from a corner
def load_world(w: World, +x: U32, +z: U32) -> World:
  W{ring, meta} = w
  relight(load_all(128n, W{Meadow.load(256n, Clouds.load(256n, load_grid(64n, load_far(256n, ring, far_corner(x), far_corner(z)), 0), 0), 0), meta}, x, z), 0, 128, 0, 128)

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
  relight(load_line(128n, W{load_cells(64n, load_far_line(256n, ring, fx, far_corner(oz), 0, 1), (fx - fx % 4 : U32), 0, 0, 1), Meta{m, nox, oz, q, np, gone}},
    Bool.pick(U32, pos, (ox + 128 : U32), nox), oz, 0, 1), edge(pos), (edge(pos) + 1 : U32), 0, 128)

def shift_z(+pos: Bool, w: World) -> World:
  W{ring, meta} = w
  Meta{m, +ox, +oz, q, np, gone} = meta
  +noz = Bool.pick(U32, pos, (oz + 1 : U32), (oz - 1 : U32))
  +fz = (far_corner(noz) + Bool.pick(U32, pos, 255, 0) : U32)
  relight(load_line(128n, W{load_cells(64n, load_far_line(256n, ring, far_corner(ox), fz, 1, 0), 0, (fz - fz % 4 : U32), 1, 0), Meta{m, ox, noz, q, np, gone}},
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

# A torch goes where its cell is taken from it: from the block under it
# broken, or by the water that comes in. Its nibble at y cleared, the
# rest of the column kept.
def unlit(+word: U32, +y: U32) -> U32:
  Bool.pick(U32, U32.is_eq(nib_get(word, y), 9), nib_set(word, y, 0), word)

def unlit_col(go: Bool, c: Col, +y: U32) -> Col:
  match go:
    case False{}:
      c
    case True{}:
      Col{m, +a, +b, +cc, +d, water, lv} = c
      +k = (y / 8 : U32)
      Col{m, Bool.pick(U32, U32.is_eq(k, 0), unlit(a, y), a), Bool.pick(U32, U32.is_eq(k, 1), unlit(b, y), b),
        Bool.pick(U32, U32.is_eq(k, 2), unlit(cc, y), cc), Bool.pick(U32, U32.is_eq(k, 3), unlit(d, y), d), water, lv}

# an edit: the height's bit in the mask for a solid, its type in the
# nibble, and the column is remembered; water placed is a full cell, a
# cell that stops being water holds no amount, and a break takes the
# torch standing on the block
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
  +k = (y / 8 : U32)
  +bit = U32.shln(1, U32.to_nat(y))
  +wet = U32.is_eq(what, 8)
  +blocked = set && wet && Util.on(m, bit)
  +poured = set && wet && Bool.not(blocked)
  # Water cannot erase a bank; a solid placement can displace water.
  unlit_col(Bool.not(set), Col{Bool.pick(U32, blocked, m, setbit(m, bit, set && (what < 8 : U32))),
      Bool.pick(U32, Bool.not(blocked) && U32.is_eq(k, 0), nib_set(a, y, what), a),
      Bool.pick(U32, Bool.not(blocked) && U32.is_eq(k, 1), nib_set(b, y, what), b),
      Bool.pick(U32, Bool.not(blocked) && U32.is_eq(k, 2), nib_set(cc, y, what), cc),
      Bool.pick(U32, Bool.not(blocked) && U32.is_eq(k, 3), nib_set(d, y, what), d),
      setbit(water, bit, poured),
      Bool.pick(Levels, blocked, lv, edit_levels(lv, y, (y / 4 : U32), Bool.pick(U32, poured, full(), 0)))}, (y + 1 : U32))


# The amount at a cell, set, the mask's bit following it (set exactly
# when the amount is over zero); a solid cell holds none, 255 is the most
# a cell holds, and water puts out a torch, and its light. The flow's
# one write.
def pour_col(c: Col, +y: U32, +a: U32) -> Col:
  Col{+m, ta, tb, tc, td, +water, +lv} = c
  +bit = U32.shln(1, U32.to_nat(y))
  +amt = Bool.pick(U32, Util.on(m, bit), 0, U32.min(a, full()))
  unlit_col((amt > 0 : U32), Col{m, ta, tb, tc, td, setbit(water, bit, (amt > 0 : U32)), edit_levels(lv, y, (y / 4 : U32), amt)}, y)

def relit_if(go: Bool, w: World, +lx: U32, +lz: U32) -> World:
  match go:
    case False{}:
      w
    case True{}:
      relight_near(w, lx, lz)

def pour_fin(meta: Meta, +x: U32, +z: U32, +y: U32, +a: U32, r: Array<U32> & Col) -> World:
  Meta{m, +ox, +oz, q, +np, gone} = meta
  (ring, +c) = r
  +nc = pour_col(c, y, a)
  relit_if((a > 0 : U32) && Util.on((plane(c) .&. U32.not(first(c)) : U32), U32.shln(1, U32.to_nat(y))),
    put_fin(Meta{Map.set(&2, Col, m, key(x, z), nc), ox, oz, q, np, gone}, put_col(ring, col_at(0, x, z), nc, np)), (x - ox : U32), (z - oz : U32))

def pour(w: World, +lx: U32, +y: U32, +lz: U32, +a: U32) -> World:
  W{ring, +meta} = w
  Meta{m, +ox, +oz, q, np, gone} = meta
  +x = (ox + lx : U32)
  +z = (oz + lz : U32)
  pour_fin(meta, x, z, y, a, get_col(ring, col_at(0, x, z)))

def inside(+vx: F32, +vy: F32, +vz: F32) -> Bool:
  (vx > (0.0 - 0.5) : F32) && (vx < 127.5 : F32) &&
  (vz > (0.0 - 0.5) : F32) && (vz < 127.5 : F32) &&
  (vy > (0.0 - 0.5) : F32) && (vy < 31.5 : F32)

def solid_bit(+ybit: U32, r: Array<U32> & U32) -> Array<U32> & Bool:
  (w, b) = r
  (w, Util.on(b, ybit))

def solid_at(ok: Bool, w: Array<U32>, +base: U32, +x: U32, +z: U32, +ybit: U32) -> Array<U32> & Bool:
  match ok:
    case False{}:
      (w, False{})
    case True{}:
      solid_bit(ybit, Array.get(U32, w, col_at(base, x, z)))

def solid(w: Array<U32>, +base: U32, +vx: F32, +vy: F32, +vz: F32) -> Array<U32> & Bool:
  solid_at(inside(vx, vy, vz), w, base, Util.f2u(vx), Util.f2u(vz), U32.shln(1, F32.to_nat(F32.max(vy, 0.0))))

# the same, on the world
def wsolid_fin(meta: Meta, r: Array<U32> & Bool) -> World & Bool:
  (ring, s) = r
  (W{ring, meta}, s)

def wsolid(w: World, +x: F32, +y: F32, +z: F32) -> World & Bool:
  W{ring, +meta} = w
  wsolid_fin(meta, solid(ring, base(meta), x, y, z))

# the type of the block at a local cell: 8 where the water mask has the
# bit, the type's nibble where the solid mask has it or it is a torch's,
# 0 (air) where neither, whatever the nibble holds from before
def voxel_fin(meta: Meta, +y: U32, +solid: U32, water: U32, r: Array<U32> & U32) -> World & U32:
  (ring, word) = r
  +bit = U32.shln(1, U32.to_nat(y))
  +nib = nib_get(word, y)
  (W{ring, meta}, Bool.pick(U32, Util.on(water, bit), 8, Bool.pick(U32, Util.on(solid, bit) || U32.is_eq(nib, 9), nib, 0)))

def voxel_water(meta: Meta, +y: U32, +slot: U32, +solid: U32, r: Array<U32> & U32) -> World & U32:
  (ring, water) = r
  voxel_fin(meta, y, solid, water, Array.get(U32, ring, (slot + 1 + y / 8 : U32)))

def voxel_solid(meta: Meta, +y: U32, +slot: U32, r: Array<U32> & U32) -> World & U32:
  (ring, solid) = r
  voxel_water(meta, y, slot, solid, Array.get(U32, ring, (slot + 5 : U32)))

def voxel(w: World, +lx: U32, +y: U32, +lz: U32) -> World & U32:
  W{ring, +meta} = w
  +slot = col_at(base(meta), lx, lz)
  voxel_solid(meta, y, slot, Array.get(U32, ring, slot))

# a word of a local column: 0 the solid mask, 5 the water mask, 6 + y / 4
# the amounts, 14 the leaf plane, 15 the partial mask (for the tests and
# the flow)
def word_fin(meta: Meta, r: Array<U32> & U32) -> World & U32:
  (ring, word) = r
  (W{ring, meta}, word)

def word_at(w: World, +lx: U32, +lz: U32, +off: U32) -> World & U32:
  W{ring, +meta} = w
  word_fin(meta, Array.get(U32, ring, (col_at(base(meta), lx, lz) + off : U32)))

# the amount of water at a local cell, 0 to 255
def amount_fin(+y: U32, r: World & U32) -> World & U32:
  (w, word) = r
  (w, byte_get(word, y))

def amount_at(w: World, +lx: U32, +y: U32, +lz: U32) -> World & U32:
  amount_fin(y, word_at(w, lx, lz, (6 + y / 4 : U32)))

# the light of a local cell, 0 to 14
def light_fin(+y: U32, r: World & U32) -> World & U32:
  (w, word) = r
  (w, nib_get(word, y))

def light(w: World, +lx: U32, +y: U32, +lz: U32) -> World & U32:
  W{ring, +meta} = w
  light_fin(y, word_fin(meta, Array.get(U32, ring, (light_at(col_at(base(meta), lx, lz)) + y / 8 : U32))))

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
  (w, Bool.pick(U32, Util.on(mask, U32.shln(1, U32.to_nat(y))), 256, a))

def probe_mask(+lx: U32, +y: U32, +lz: U32, r: World & U32) -> World & U32:
  (w, mask) = r
  probe_fin(y, mask, amount_at(w, lx, y, lz))

def probe_in(ok: Bool, w: World, +lx: U32, +y: U32, +lz: U32) -> World & U32:
  match ok:
    case False{}:
      (w, 256)
    case True{}:
      probe_mask(lx, y, lz, word_at(w, lx, lz, 0))

def probe(w: World, +lx: U32, +y: U32, +lz: U32) -> World & U32:
  probe_in((lx < 128 : U32) && (lz < 128 : U32) && (y < 32 : U32), w, lx, y, lz)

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
      shove_fin(32n, False{}, lx, (y + 1 : U32), lz, a, probe(w, lx, (y + 1 : U32), lz))

def shove(w: World, +lx: U32, +y: U32, +lz: U32, +a: U32) -> World:
  shove_if((a > 0 : U32), w, lx, y, lz, a)

# the water a solid placed at y would shove: the cell's amount, where a
# solid is placed on water
def shoved(c: Col, +y: U32, set: Bool, +what: U32) -> Col & U32:
  Col{m, a, b, cc, d, +water, +lv} = c
  +bit = U32.shln(1, U32.to_nat(y))
  +solid = set && (what < 8 : U32)
  (Col{m, a, b, cc, d, water, lv}, Bool.pick(U32, solid && Util.on(water, bit), amount(lv, y), 0))

def edit_put(meta: Meta, +x: U32, +z: U32, +y: U32, set: Bool, +what: U32, ring: Array<U32>, r: Col & U32) -> World:
  Meta{m, +ox, +oz, q, +np, gone} = meta
  (c, +out) = r
  +nc = edit_col(c, y, set, what)
  shove(mark_around(put_fin(Meta{Map.set(&2, Col, m, key(x, z), nc), ox, oz, q, np, gone}, put_col(ring, col_at(0, x, z), nc, np)), (x - ox : U32), y, (z - oz : U32)),
    (x - ox : U32), y, (z - oz : U32), out)

def edit_fin(meta: Meta, +x: U32, +z: U32, +y: U32, +set: Bool, +what: U32, r: Array<U32> & Col) -> World:
  (ring, c) = r
  edit_put(meta, x, z, y, set, what, ring, shoved(c, y, set, what))

def edit(w: World, +lx: U32, +lz: U32, +y: U32, set: Bool, +what: U32) -> World:
  W{ring, +meta} = w
  Meta{m, +ox, +oz, q, np, gone} = meta
  +x = (ox + lx : U32)
  +z = (oz + lz : U32)
  relight_near(edit_fin(meta, x, z, y, set, what, get_col(ring, col_at(0, x, z))), lx, lz)

# ---------- a point in water ----------
# whether a point is in water: its cell holds some, and the point is under
# the cell's plane (the player's physics, at the waist)
def wet_fin(+y: F32, r: World & U32) -> World & Bool:
  (w, +a) = r
  (w, (a > 0 : U32) && (Util.fracf(y) * 255.0 < Util.u2f(a) : F32))

def wet_in(ok: Bool, w: World, +x: F32, +y: F32, +z: F32) -> World & Bool:
  match ok:
    case False{}:
      (w, False{})
    case True{}:
      wet_fin(y, amount_at(w, Util.f2u(x), Util.f2u(y), Util.f2u(z)))

def wet_at(w: World, +x: F32, +y: F32, +z: F32) -> World & Bool:
  wet_in(inside(x, y, z), w, x, y, z)

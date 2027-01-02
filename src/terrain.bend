import Base
import ./util.bend as Util
import ./heights.bend as Heights

# THE TERRAIN: what the world holds at (x, z) before anyone touches it, a
# pure function of it and the seed, in whole numbers from end to end.
#
# The ground is a density of rock in the air, known at the points of a
# lattice four blocks apart each way and blended between them: a height that
# broad noises give, less the height asked, and where the land is wild a 3D
# noise over it, strong enough to fold the ground over itself into cliffs,
# ledges and arches. Two more noises on the lattice carve the caves, and two
# give a climate. What is asked is a plot, the 4 x 4 columns between four
# points of the lattice: its levels are computed once, and its columns,
# near or far, read them (column).

def seed() -> U32: 18063

# ---------- noise ----------
# Two noises at a time, from the two halves of one hash: 0 to 65535 each,
# over a lattice turned out of the axes. x and z are sixteenths of a block;
# (a, b) is the lattice's step, 65536 over the blocks a cell is long, turned.
# A word holds the cell in its high twelve bits, so the noise goes around
# after 4096 cells without a seam, and no float ever sees a coordinate.
type Two is Data:
  Two{a: U32, b: U32}

def fst(t: Two) -> U32:
  Two{a, b} = t
  a

def snd(t: Two) -> U32:
  Two{a, b} = t
  b

# 0 to 4096 to the same, flat at both ends
def smooth(+f: U32) -> U32:
  (f * f / 4096 * (12288 - 2 * f) / 4096 : U32)

# from a to b by w, 0 to 4096
def mix(+a: U32, +b: U32, +w: U32) -> U32:
  ((a * (4096 - w) + b * w) / 4096 : U32)

def across(+a: U32, +b: U32, +c: U32, +d: U32, +u: U32, +v: U32) -> U32:
  mix(mix(a, b, u), mix(c, d, u), v)

def low(+h: U32) -> U32: (h % 65536 : U32)
def high(+h: U32) -> U32: (h / 65536 : U32)

def halves(+a: U32, +b: U32, +c: U32, +d: U32, +u: U32, +v: U32) -> Two:
  Two{across(low(a), low(b), low(c), low(d), u, v), across(high(a), high(b), high(c), high(d), u, v)}

def corners(+i: U32, +j: U32, +u: U32, +v: U32, +s: U32) -> Two:
  +k = ((i + 1) % 4096 : U32)
  +l = ((j + 1) % 4096 : U32)
  halves(Util.hash(i, j, s), Util.hash(k, j, s), Util.hash(i, l, s), Util.hash(k, l, s), u, v)

# the seed of a noise or a hash of its own number
def sown(+s: U32) -> U32: (s + seed() * 4096 : U32)

def noise(+x: U32, +z: U32, +a: U32, +b: U32, +s: U32) -> Two:
  +u = (x * a + z * b : U32)
  +v = (z * a - x * b : U32)
  corners((u / 1048576 : U32), (v / 1048576 : U32), smooth((u / 256 % 4096 : U32)), smooth((v / 256 % 4096 : U32)), sown(s))

# the same in the air, in cells `tall` blocks tall, a power of two
def noise3_mix(p: Two, q: Two, +f: U32) -> Two:
  Two{pa, pb} = p
  Two{qa, qb} = q
  Two{mix(pa, qa, f), mix(pb, qb, f)}

def noise3(~tall: U32, +x: U32, +y: U32, +z: U32, +a: U32, +b: U32, +s: U32) -> Two:
  +k = (s + 64 * (y / tall) : U32)
  noise3_mix(noise(x, z, a, b, k), noise(x, z, a, b, (k + 64 : U32)), smooth((y % tall * (4096 / tall) : U32)))

# a thousandth of a noise, near enough
def th(+k: U32) -> U32: (k * 65 : U32)

# x's way from lo to hi: 0 to 4096 by a smoothstep, and y0 to y1 straight
def ease(+x: U32, +lo: U32, +hi: U32) -> U32:
  smooth(((U32.clamp(x, lo, hi) - lo) * 4096 / (hi - lo) : U32))

def ramp(+x: U32, +lo: U32, +hi: U32, +y0: U32, +y1: U32) -> U32:
  (y0 + (U32.clamp(x, lo, hi) - lo) * (y1 - y0) / (hi - lo) : U32)

# 65535 where the noise crosses its middle, 0 at its ends
def ridge(+n: U32) -> U32:
  U32.min((2 * n : U32), (131070 - 2 * n : U32))

# what of h is over a floor, k 4096ths of it
def sunk(+h: U32, +floor: U32, +k: U32) -> U32:
  (U32.min(h, floor) + (U32.max(h, floor) - floor) * k / 4096 : U32)

# ---------- the land ----------
# At a point of the lattice: h the ground's height in 256ths of a block; w
# how far the wild moves it, 32 times it at the most, in 256ths; t the
# temperature, u the humidity; m how mountainous it is, 0 to 4096; c how far
# inland, all three noises'.
type Corner is Data:
  Corner{h: U32, w: U32, t: U32, u: U32, m: U32, c: U32}

# world blocks as the noises take them, in sixteenths, moved so that the
# game's start, 2^20 each way, is where one wants to begin
def east(+x: U32) -> U32: ((x + 8364) * 16 : U32)
def south(+z: U32) -> U32: ((z + 470) * 16 : U32)

# steps eleven blocks tall, four of each flat, three the riser
def stepped(+h: U32) -> U32:
  (h / 2816 * 2816 + ease((h % 2816 : U32), 1024, 1792) * 11 / 16 : U32)

def steps(+h: U32, +k: U32) -> U32:
  +q = (U32.max(h, 16896) - 16896 : U32)
  (U32.min(h, 16896) + mix(q, stepped(q), k) : U32)

# three octaves of crests, sharpened
def crests(+r: U32) -> U32: (r * r / 65536 * r / 65536 : U32)

def corner_at(+x: U32, +z: U32) -> Corner:
  +clime = noise(x, z, 195, 38, 3)
  +clime2 = noise(x, z, 738, 576, 4)
  +land1 = noise(x, z, 101, 31, 5)
  +land2 = noise(x, z, 179, 221, 6)
  +land3 = noise(x, z, 687, 446, 7)
  +land4 = noise(x, z, 2106, 184, 8)
  +river = noise(x, z, 153, 99, 9)
  +river2 = noise(x, z, 289, 521, 10)
  +chain = noise(x, z, 260, 226, 11)
  +chain2 = noise(x, z, 848, 211, 12)
  +t = ((13 * fst(clime) + 3 * fst(clime2)) / 16 : U32)
  +u = ((13 * snd(clime) + 3 * snd(clime2)) / 16 : U32)
  +c = ((16 * fst(land1) + 10 * fst(land2) + 5 * fst(land3) + fst(land4)) / 32 : U32)
  +e = ((8 * snd(land1) + 5 * snd(land2) + 3 * snd(land3)) / 16 : U32)
  +f = ((3 * snd(river) + snd(chain2)) / 4 : U32)
  +land = ease(c, th(395), th(460))
  +m = (ease(e, th(520), th(640)) * land / 4096 : U32)
  +wild = ease(f, th(480), th(640))
  +hills = (ramp(e, th(410), th(560), 12, 224) * land / 4096 : U32)
  +r = crests(((9 * ridge(fst(chain)) + 5 * ridge(fst(chain2)) + 2 * ridge(fst(land4))) / 16 : U32))
  +base = (ramp(c, th(260), th(375), 8704, 13824) + ramp(c, th(375), th(425), 0, 3072) + ramp(c, th(425), th(690), 0, 2816) : U32)
  +rise = ((11 * snd(river2) + 5 * snd(land4)) / 16 * hills / 4096 + m * (1024 + r * 84 / 256) / 4096 - m * wild / 4096 * 2560 / 4096 : U32)
  +mesa = (ease(t, th(590), th(630)) * (4096 - ease(u, th(430), th(460))) / 4096 : U32)
  +h = sunk(steps((base + rise : U32), U32.max(mesa, (4096 - ease(f, th(330), th(380)) : U32))), 27136, 1536)
  +w = (m * (144 + wild * 640 / 4096) / 4096 + ease(f, th(630), th(730)) * land / 4096 * 416 / 4096 + hills / 8 : U32)
  +v = (65535 - ridge(((3 * fst(river) + fst(river2)) / 4 : U32)) : U32)
  +valley = ease(v, th(20), th(260))
  +lake = (ease(((7 * snd(chain) + snd(land4)) / 8 : U32), th(770), th(860)) * (4096 - m) / 4096 : U32)
  +bed = (ease(v, th(6), th(30)) * (4096 - lake) / 4096 : U32)
  Corner{sunk(sunk(h, 16640, valley), 14848, bed), (w * valley / 4096 * bed / 4096 : U32), t, u, m, c}

# the land is read through a warp, which bends every shape of it
def warped(+x: U32, +z: U32) -> Corner:
  +p = noise(x, z, 389, 198, 1)
  +q = noise(x, z, 804, 1578, 2)
  corner_at((x + fst(p) / 64 + fst(q) / 256 : U32), (z + snd(p) / 64 + snd(q) / 256 : U32))

def corner(+x: U32, +z: U32) -> Corner:
  warped(east(x), south(z))

# a plot's four, from its low corner: at it, along x, along z, along both
type Tile is Data:
  Tile{p: Corner, q: Corner, r: Corner, s: Corner}

def tile(+x: U32, +z: U32) -> Tile:
  Tile{corner(x, z), corner((x + 4 : U32), z), corner(x, (z + 4 : U32)), corner((x + 4 : U32), (z + 4 : U32))}

# the low corner of a column's plot, each way
def low_of(+x: U32) -> U32: (x - x % 4 : U32)

# sixteen times the blend of four corners at a plot's column (a, b)
def blend(f: Util.Four, +a: U32, +b: U32) -> U32:
  Util.Four{p, q, r, s} = f
  ((p * (4 - a) + q * a) * (4 - b) + (r * (4 - a) + s * a) * b : U32)

def blend16(+p: U32, +q: U32, +r: U32, +s: U32, +a: U32, +b: U32) -> U32:
  (blend(Util.Four{p, q, r, s}, a, b) / 16 : U32)

# the four as one, at a column
def between(t: Tile, +a: U32, +b: U32) -> Corner:
  Tile{p, q, r, s} = t
  Corner{h0, w0, t0, u0, m0, c0} = p
  Corner{h1, w1, t1, u1, m1, c1} = q
  Corner{h2, w2, t2, u2, m2, c2} = r
  Corner{h3, w3, t3, u3, m3, c3} = s
  Corner{blend16(h0, h1, h2, h3, a, b), blend16(w0, w1, w2, w3, a, b), blend16(t0, t1, t2, t3, a, b),
         blend16(u0, u1, u2, u3, a, b), blend16(m0, m1, m2, m3, a, b), blend16(c0, c1, c2, c3, a, b)}

# ---------- the density ----------
# At a lattice level, four blocks each: over 65536 is rock, 256 more a block
# deeper. Level 0 is always rock and the levels from 31 up always air, so
# the world has a floor and a ceiling whatever the noise; from height 104 up
# the ground thins out. The 3D noise is asked only where it could change what
# the height says.
def stirred(go: Bool, +d: U32, +w: U32, +x: U32, +y: U32, +z: U32) -> U32:
  match go:
    case False{}:
      d
    case True{}:
      +n = ((5 * fst(noise3(~32, x, y, z, 1371, 582, 21)) + 3 * fst(noise3(~8, x, y, z, 2866, 3297, 22))) / 8 : U32)
      (d + n * w / 1024 - 32 * w : U32)

def density_in(+d: U32, +w: U32, +x: U32, +l: U32, +z: U32) -> U32:
  stirred((d + 20 * w > 65536 : U32) && (d < 65536 + 20 * w : U32) && (l < 31 : U32), d, w, x, (4 * l : U32), z)

def density(c: Corner, +x: U32, +l: U32, +z: U32) -> U32:
  Corner{h, w, t, u, m, c2} = c
  Bool.pick(U32, U32.is_eq(l, 0), 131072, Bool.pick(U32, (l > 30 : U32), 0,
    density_in((65536 + h - 1024 * l - 4096 * (U32.max(l, 26) - 26) : U32), w, east(x), l, south(z))))

def densities(t: Tile, +x: U32, +l: U32, +z: U32) -> Util.Four:
  Tile{p, q, r, s} = t
  Util.Four{density(p, x, l, z), density(q, (x + 4 : U32), l, z), density(r, x, l, (z + 4 : U32)), density(s, (x + 4 : U32), l, (z + 4 : U32))}

# the highest level a plot's rock can reach
def reach(c: Corner) -> U32:
  Corner{h, w, t, u, m, c2} = c
  U32.min(((h + 20 * w) / 1024 + 1 : U32), 31)

def reaches(t: Tile) -> U32:
  Tile{p, q, r, s} = t
  U32.max(U32.max(reach(p), reach(q)), U32.max(reach(r), reach(s)))

# the level from which down it is rock whatever the 3D noise says
def firm(c: Corner) -> U32:
  Corner{+h, +w, t, u, m, c2} = c
  ((U32.max(h, (20 * w : U32)) - 20 * w) / 1024 : U32)

def firms(t: Tile) -> U32:
  Tile{p, q, r, s} = t
  U32.min(U32.min(firm(p), firm(q)), U32.min(firm(r), firm(s)))

# ---------- the caves ----------
# A tunnel runs where two noises both cross their middles, p and q, as wide
# as a third says, o: none under 0.4 of it, and rooms over 0.62. Each has a
# value every sixteen heights at the lattice's points. With them goes d, the
# density, once a level's own is known.
type Pore is Data:
  Pore{d: U32, o: U32, p: U32, q: U32}

def bore_of(+r: U32, n: Two, m: Two) -> Pore:
  Two{pa, qa} = n
  Two{pb, qb} = m
  Pore{0, (ramp(r, th(400), th(480), 0, 3584) + ramp(r, th(620), th(800), 0, 3840) : U32), ((3 * pa + pb) / 4 : U32), ((3 * qa + qb) / 4 : U32)}

# at the height 16 k
def bore(+x: U32, +k: U32, +z: U32) -> Pore:
  bore_of(fst(noise(east(x), south(z), 476, 733, (33 + 64 * k : U32))), noise(east(x), south(z), 1511, 520, (31 + 64 * k : U32)), noise(east(x), south(z), 2982, 2088, (32 + 64 * k : U32)))

def risen(+d: U32, lo: Pore, hi: Pore, +f: U32) -> Pore:
  Pore{d0, o0, p0, q0} = lo
  Pore{d1, o1, p1, q1} = hi
  Pore{d, mix(o0, o1, f), mix(p0, p1, f), mix(q0, q1, f)}

# ---------- a plot ----------
# A level of the lattice at a plot's four corners. A plot is its corners and
# its levels, from the highest its rock can reach down to the floor; where it
# is asked only for its columns' tops (far ones, a tree's root) they end at
# the first that is rock for sure, with no tunnel, and the rest is taken for
# solid.
type Level is Data:
  Level{p: Pore, q: Pore, r: Pore, s: Pore}

type Plot is Data:
  Plot{tile: Tile, top: U32, levels: List<&2, Level>}

def bores(+x: U32, +k: U32, +z: U32) -> Level:
  Level{bore(x, k, z), bore((x + 4 : U32), k, z), bore(x, k, (z + 4 : U32)), bore((x + 4 : U32), k, (z + 4 : U32))}

def level_of(d: Util.Four, lo: Level, hi: Level, +f: U32) -> Level:
  Util.Four{d0, d1, d2, d3} = d
  Level{p0, q0, r0, s0} = lo
  Level{p1, q1, r1, s1} = hi
  Level{risen(d0, p0, p1, f), risen(d1, q0, q1, f), risen(d2, r0, r1, f), risen(d3, s0, s1, f)}

def sealed(v: Pore) -> Bool:
  Pore{d, o, p, q} = v
  U32.is_eq(o, 0)

def shut(v: Level) -> Bool:
  Level{p, q, r, s} = v
  sealed(p) && sealed(q) && sealed(r) && sealed(s)

# the caves' values under and over the level under l, from those of l
def lower(new: Bool, lo: Level, hi: Level, +x: U32, +l: U32, +z: U32) -> Level & Level:
  match new:
    case False{}:
      (lo, hi)
    case True{}:
      (bores(x, (l / 4 - 1 : U32), z), lo)

def levels(n: Nat, done: Bool, +sure: U32, +t: Tile, +x: U32, +z: U32, +l: U32, r: Level & Level) -> List<&2, Level>:
  match n:
    case 0n:
      Nil{}
    case 1n+k:
      match done:
        case True{}:
          Nil{}
        case False{}:
          (+lo, +hi) = r
          +v = level_of(densities(t, x, l, z), lo, hi, smooth((l % 4 * 1024 : U32)))
          v <> levels(k, (l <= sure : U32) && shut(v), sure, t, x, z, (l - 1 : U32), lower((l > 0 : U32) && U32.is_eq((l % 4 : U32), 0), lo, hi, x, l, z))

def plot_in(whole: Bool, +t: Tile, +x: U32, +z: U32) -> Plot:
  +top = reaches(t)
  Plot{t, top, levels(U32.to_nat((top + 1 : U32)), False{}, Bool.pick(U32, whole, 0, firms(t)), t, x, z, top, (bores(x, (top / 4 : U32), z), bores(x, (top / 4 + 1 : U32), z)))}

# the plot whose low corner is (x, z)
def plot(whole: Bool, +x: U32, +z: U32) -> Plot:
  plot_in(whole, tile(x, z), x, z)

# ---------- the look ----------
# What a column is, one number of sixteen, which says its blocks: a climate's own 0..9,
# plains, forest, grove, taiga, savanna, jungle, tundra, snowy taiga, desert
# and badlands; then what height and slope make of one: 10 bare stone, 11
# a snowed peak, 12 the shore, 13 a butte of sandstone, 14 the deep bed, 15
# a frozen sea.
def climate(+t: U32, +u: U32, +m: U32) -> U32:
  Bool.pick(U32, (t < th(410) : U32),
    Bool.pick(U32, (t < th(360) : U32), Bool.pick(U32, (u < th(500) : U32), 6, 7), Bool.pick(U32, (u < th(480) : U32), 0, 3)),
    Bool.pick(U32, (t < th(600) : U32),
      Bool.pick(U32, (u < th(470) : U32), 0, Bool.pick(U32, (u < th(630) : U32), 1, 2)),
      Bool.pick(U32, (u < th(445) : U32), Bool.pick(U32, (m < 1000 : U32), 8, 9), Bool.pick(U32, (u < th(590) : U32), 4, 5))))

# a column's look from its climate, its height h and how steep it is, and a
# hash that frays the borders; the snow lies from a line the warmth raises
def look_of(+t: U32, +u: U32, +m: U32, +c: U32, +h: U32, +steepness: U32, +g: U32) -> U32:
  +kind = climate(t, u, m)
  Bool.pick(U32, (h < Heights.sea() : U32), Bool.pick(U32, (t < th(360) : U32), 15, Bool.pick(U32, (h > 56 : U32), 12, 14)),
    Bool.pick(U32, (h < Heights.sea() + 3 : U32) && (c < th(440) : U32) && (m < 1000 : U32), 12,
      Bool.pick(U32, U32.is_eq(kind, 9), 9,
        Bool.pick(U32, (h > ramp(t, th(340), th(560), 88, 122) : U32), Bool.pick(U32, (steepness < 14000 : U32), 11, 10),
          Bool.pick(U32, (steepness + g / 1048576 % 512 > 5400 : U32), Bool.pick(U32, U32.is_eq(kind, 8), 13, 10), kind)))))

def look(c: Corner, +h: U32, +steepness: U32, +g: U32) -> U32:
  Corner{h2, w, t, u, m, c2} = c
  look_of((t + g % 256 : U32), (u + g / 512 % 256 : U32), m, c2, h, steepness, g)

# the type of a look's highest cell, of the three under it, and of the
# eleven under those; stone below
def top_type(+look: U32) -> U32: Util.nibble16(1996488704, 3248714451, look)
def under_type(+look: U32) -> U32: Util.nibble16(1997607185, 295903955, look)
def deep_type(+look: U32) -> U32: Util.nibble16(572662306, 581051098, look)

# the badlands' layers by height, the same every 32: sandstone and brick
# between the red rock
def sandy() -> U32: 25168897
def bricky() -> U32: 1074266208

# the look whose top is what lies under another's, `deep` cells down
def bared(+look: U32, +deep: U32) -> U32:
  Bool.pick(U32, (deep < 4 : U32), Util.nibble16(3152998126, 4007439000, look), Util.nibble16(2863311530, 2866457245, look))

# the type at height y, `deep` cells under the ground's highest
def type_at(+look: U32, +deep: U32, +y: U32) -> U32:
  +what = Bool.pick(U32, (deep < 4 : U32), Bool.pick(U32, U32.is_eq(deep, 0), top_type(look), under_type(look)), Bool.pick(U32, (deep < 15 : U32), deep_type(look), 2))
  Bool.pick(U32, U32.is_eq(what, 13), Bool.pick(U32, Util.on(sandy(), Util.bit(y)), 10, Bool.pick(U32, Util.on(bricky(), Util.bit(y)), 6, 13)), what)

# ---------- a column's ground ----------
# four words of bits, a section each, the lowest first: one over the highest
# bit, the lowest bit, and a section's word, 0 over the top
def highest(+q: Util.Four) -> U32:
  Util.Four{+a, +b, +c, +d} = q
  Bool.pick(U32, (d > 0 : U32), (97 + U32.from_nat(U32.log2(d)) : U32), Bool.pick(U32, (c > 0 : U32), (65 + U32.from_nat(U32.log2(c)) : U32),
    Bool.pick(U32, (b > 0 : U32), (33 + U32.from_nat(U32.log2(b)) : U32), Bool.pick(U32, (a > 0 : U32), (1 + U32.from_nat(U32.log2(a)) : U32), 0))))

def lowest(+q: Util.Four) -> U32:
  Util.Four{+a, +b, +c, +d} = q
  Bool.pick(U32, (a > 0 : U32), U32.from_nat(U32.ctz(a)), Bool.pick(U32, (b > 0 : U32), (32 + U32.from_nat(U32.ctz(b)) : U32),
    Bool.pick(U32, (c > 0 : U32), (64 + U32.from_nat(U32.ctz(c)) : U32), (96 + U32.from_nat(U32.ctz(d)) : U32))))

def part(q: Util.Four, +s: U32) -> U32:
  Util.Four{a, b, c, d} = q
  Bool.pick(U32, (s < 2 : U32), Bool.pick(U32, U32.is_eq(s, 0), a, b), Bool.pick(U32, U32.is_eq(s, 2), c, Bool.pick(U32, U32.is_eq(s, 3), d, 0)))

# a level at a column, sixteen times each of its numbers
def pore(v: Level, +a: U32, +b: U32) -> Pore:
  Level{p, q, r, s} = v
  Pore{d0, o0, p0, q0} = p
  Pore{d1, o1, p1, q1} = q
  Pore{d2, o2, p2, q2} = r
  Pore{d3, o3, p3, q3} = s
  Pore{blend(Util.Four{d0, d1, d2, d3}, a, b), blend(Util.Four{o0, o1, o2, o3}, a, b), blend(Util.Four{p0, p1, p2, p3}, a, b), blend(Util.Four{q0, q1, q2, q3}, a, b)}

def dense(v: Pore) -> U32:
  Pore{d, o, p, q} = v
  d

# the four cells from a level up, a bit each, from the blended densities
# there and at the level above
def one(c: Bool) -> U32: Bool.pick(U32, c, 1, 0)

def cells(+lo: U32, +hi: U32) -> U32:
  (one((4 * lo > 4194304 : U32)) + 2 * one((3 * lo + hi > 4194304 : U32))
    + 4 * one((2 * lo + 2 * hi > 4194304 : U32)) + 8 * one((lo + 3 * hi > 4194304 : U32)) : U32)

# Whether a cave takes the cell at height y, i over the level lo, where the
# wild reaches w. Under 68 a cave keeps a lid of density between it and any
# air, so that no sea, lake or river finds it, thicker where the density falls
# faster; over that a tunnel narrows in the last four blocks under calm
# ground, and only the widest come out, and is open in the wild's cliffs.
def taken(+lo: Pore, +hi: Pore, +i: U32, +y: U32, +w: U32) -> Bool:
  Pore{ld, lo2, lp, lq} = lo
  Pore{hd, ho, hp, hq} = hi
  +j = (4 - i : U32)
  +s = (U32.max((ld * j + hd * i : U32), 4194304) - 4194304 : U32)
  +lid = ((65536 - U32.clamp(s, 32768, 65536)) / 2048 * (256 - U32.min(w, 256)) : U32)
  +wide = (U32.max(((lo2 * j + ho * i) / 64 : U32), lid) - lid : U32)
  +p = Util.apart(((lp * j + hp * i) / 64 : U32), 32768)
  +q = Util.apart(((lq * j + hq * i) / 64 : U32), 32768)
  (s > Bool.pick(U32, (y > 67 : U32), 0, (98304 + 256 * w : U32)) : U32) && (y > 2 : U32) && (p * p + q * q < wide * wide : U32)

def bite_in(go: Bool, +lo: Pore, +hi: Pore, +y: U32, +w: U32) -> U32:
  match go:
    case False{}:
      0
    case True{}:
      (one(taken(lo, hi, 0, y, w)) + 2 * one(taken(lo, hi, 1, (y + 1 : U32), w))
        + 4 * one(taken(lo, hi, 2, (y + 2 : U32), w)) + 8 * one(taken(lo, hi, 3, (y + 3 : U32), w)) : U32)

def bite(+lo: Pore, +hi: Pore, +y: U32, +w: U32) -> U32:
  Pore{d, o, p, q} = lo
  Pore{e, r, s, t} = hi
  bite_in((o + r > 0 : U32), lo, hi, y, w)

# the bits of four sections, as a walk down a column finds them: every
# eighth level a word is whole and comes in first
def pushed(whole: Bool, x: U32, q: Util.Four) -> Util.Four:
  match whole:
    case False{}:
      q
    case True{}:
      Util.Four{a, b, c, d} = q
      Util.Four{x, a, b, c}

# a column's rock and the caves through it, n levels from l down
def dug(n: Nat, ls: List<&2, Level>, +l: U32, +a: U32, +b: U32, +w: U32, +hi: Pore, +rock: U32, +open: U32, solids: Util.Four, opens: Util.Four) -> Util.Four & Util.Four:
  match n:
    case 0n:
      (solids, opens)
    case 1n+k:
      match ls:
        case []:
          +rock2 = (rock * 16 + 15 : U32)
          +open2 = (open * 16 : U32)
          dug(k, Nil{}, (l - 1 : U32), a, b, w, hi, rock2, open2, pushed(U32.is_eq((l % 8 : U32), 0), rock2, solids), pushed(U32.is_eq((l % 8 : U32), 0), open2, opens))
        case v <> rest:
          +lo = pore(v, a, b)
          +rock2 = (rock * 16 + cells(dense(lo), dense(hi)) : U32)
          +open2 = (open * 16 + bite(lo, hi, (4 * l : U32), w) : U32)
          dug(k, rest, (l - 1 : U32), a, b, w, lo, rock2, open2, pushed(U32.is_eq((l % 8 : U32), 0), rock2, solids), pushed(U32.is_eq((l % 8 : U32), 0), open2, opens))

# How steep the ground is at a level, n under the highest: what the density
# loses in four blocks, the more of the two ways, four times.
def steep(v: Level, +a: U32, +b: U32) -> U32:
  Level{p0, q0, r0, s0} = v
  +p = dense(p0)
  +q = dense(q0)
  +r = dense(r0)
  +s = dense(s0)
  U32.max(Util.apart((p * (4 - b) + r * b : U32), (q * (4 - b) + s * b : U32)), Util.apart((p * (4 - a) + q * a : U32), (r * (4 - a) + s * a : U32)))

def steep_at(ls: List<&2, Level>, n: Nat, +a: U32, +b: U32) -> U32:
  match ls:
    case []:
      0
    case v <> rest:
      match n:
        case 0n:
          steep(v, a, b)
        case 1n+k:
          steep_at(rest, k, a, b)

# The colour of the grass, between four by how warm and how humid it is, so
# that no step shows where a look ends. In the heat the dry reaches further,
# over the savanna.
def green_of(+t: U32, +u: U32) -> U32:
  +hot = ease(t, th(540), th(610))
  +wet = (U32.to_f32(ramp(u, (th(400) + th(140) * hot / 4096 : U32), (th(620) + th(20) * hot / 4096 : U32), 0, 4096)) / 4096.0 : F32)
  Util.mix(Util.mix(Util.rgb(82, 168, 66), Util.rgb(72, 150, 78), wet), Util.mix(Util.rgb(180, 168, 72), Util.rgb(72, 178, 46), wet), (U32.to_f32(ramp(t, th(360), th(640), 0, 4096)) / 4096.0 : F32))

def green(c: Corner) -> U32:
  Corner{h, w, t, u, m, c2} = c
  green_of(t, u)

# h the height of the ground before the caves, 2 to 123; its look and the
# green of its grass; the bits of its rock and of the caves through it
type Ground is Data:
  Ground{h: U32, look: U32, green: U32, rock: Util.Four, open: Util.Four}

def ground_fin(+h: U32, +c: Corner, +steepness: U32, +x: U32, +z: U32, rock: Util.Four, open: Util.Four) -> Ground:
  Ground{h, look(c, h, steepness, Util.hash(x, z, sown(42))), green(c), rock, open}

def ground_of(c: Corner, +top: U32, ls: List<&2, Level>, +x: U32, +z: U32, r: Util.Four & Util.Four) -> Ground:
  (+rock, open) = r
  +h = highest(rock)
  ground_fin(h, c, steep_at(ls, U32.to_nat((top - (h - 1) / 4 : U32)), (x % 4 : U32), (z % 4 : U32)), x, z, rock, open)

def ground_in(+c: Corner, +top: U32, +ls: List<&2, Level>, +x: U32, +z: U32) -> Ground:
  Corner{h, w, t, u, m, c2} = c
  ground_of(c, top, ls, x, z, dug(U32.to_nat((top + 1 : U32)), ls, top, (x % 4 : U32), (z % 4 : U32), w, Pore{0, 0, 0, 0}, 0, 0, Util.Four{0, 0, 0, 0}, Util.Four{0, 0, 0, 0}))

# the ground of a plot's column (x, z) of the world
def ground(p: Plot, +x: U32, +z: U32) -> Ground:
  Plot{t, top, ls} = p
  ground_in(between(t, (x % 4 : U32), (z % 4 : U32)), top, ls, x, z)

# ---------- the trees ----------
# A plot holds one tree at the most, where its hash and its look say: its
# root is one of the plot's columns, and its crown reaches three columns
# out, so a column's leaves are those of the trees of the nine plots around
# it. kind: 1 oak, 2 birch, 3 pine, 4 acacia, 5 a jungle's giant, 6 cactus.
type Tree is Data:
  Tree{kind: U32, x: U32, z: U32, h: U32, tall: U32}

# how many of 1024 plots of a climate hold one: a wood, a taiga, thins
# towards the dry; the others a byte each, in fours
def odds(+look: U32, +u: U32) -> U32:
  Bool.pick(U32, U32.is_eq(look, 1) || U32.is_eq(look, 3) || U32.is_eq(look, 7), ramp(u, th(470), th(600), 40, 310),
    (U32.shrn(Bool.pick(U32, (look < 4 : U32), 4915203, Bool.pick(U32, (look < 8 : U32), 218378, 1542)), U32.to_nat((look % 4 * 8 : U32))) % 256 * 4 : U32))

# which kind: a third of a grove's and of a jungle's are oaks
def tree_kind(+look: U32, +g: U32) -> U32:
  Bool.pick(U32, (U32.is_eq(look, 2) || U32.is_eq(look, 5)) && U32.is_eq((g / 65536 % 3 : U32), 0), 1, Util.nibble16(861155857, 102, look))

# a trunk's blocks, from a kind's least, e a die of sixteen
def trunk(+kind: U32, +e: U32) -> U32:
  (Util.nibble(43349568, kind) + e % Util.nibble(37888561, kind) : U32)

# a crown's layers, the lowest first, a nibble each: one more than the
# square of the radius it reaches; and the layers under its trunk's top
def layers(+kind: U32) -> U32:
  Bool.pick(U32, (kind < 3 : U32), 9062, Bool.pick(U32, U32.is_eq(kind, 3), 573793126,
    Bool.pick(U32, U32.is_eq(kind, 4), 107, Bool.pick(U32, U32.is_eq(kind, 5), 158646, 0))))

def skirt(+kind: U32) -> U32: Util.nibble(2118176, kind)

def planted(ok: Bool, tree: Tree, ts: List<&2, Tree>) -> List<&2, Tree>:
  match ok:
    case False{}:
      ts
    case True{}:
      tree <> ts

# a tree on the ground of its root, if that is its climate's own (no beach,
# no cliff, no peak), low enough for it and not the mouth of a cave
def rooted(g: Ground, +look: U32, +kind: U32, +x: U32, +z: U32, +e: U32, ts: List<&2, Tree>) -> List<&2, Tree>:
  Ground{+h, own, green, rock, open} = g
  planted(U32.is_eq(own, look) && (h < 113 : U32) && Bool.not(Util.on(part(open, ((h - 1) / 32 : U32)), Util.bit((h - 1 : U32)))),
    Tree{kind, x, z, h, trunk(kind, e)}, ts)

def rooted_if(go: Bool, +look: U32, +x: U32, +z: U32, +g: U32, ts: List<&2, Tree>) -> List<&2, Tree>:
  match go:
    case False{}:
      ts
    case True{}:
      rooted(ground(plot(False{}, low_of(x), low_of(z)), x, z), look, tree_kind(look, g), x, z, (g / 16384 % 16 : U32), ts)

def sprout(c: Corner, +x: U32, +z: U32, +g: U32, ts: List<&2, Tree>) -> List<&2, Tree>:
  Corner{h, w, t, +u, m, c2} = c
  +look = climate(t, u, m)
  rooted_if((g % 1024 < odds(look, u) : U32), look, x, z, g, ts)

def sprout_if(go: Bool, +x: U32, +z: U32, +g: U32, ts: List<&2, Tree>) -> List<&2, Tree>:
  match go:
    case False{}:
      ts
    case True{}:
      sprout(corner(low_of(x), low_of(z)), x, z, g, ts)

# how far x lies from the four columns from lo on
def beside(+x: U32, +lo: U32) -> U32: Util.apart(x, U32.clamp(x, lo, (lo + 3 : U32)))

def tree(+x: U32, +z: U32, +tx: U32, +tz: U32, +g: U32, ts: List<&2, Tree>) -> List<&2, Tree>:
  +rx = (tx + g / 1024 % 4 : U32)
  +rz = (tz + g / 4096 % 4 : U32)
  +dx = beside(rx, x)
  +dz = beside(rz, z)
  sprout_if((g % 1024 < 340 : U32) && (dx * dx + dz * dz < 11 : U32), rx, rz, g, ts)

# the trees over the plot at (x, z), its own and those of the eight around it
def trees(n: Nat, +x: U32, +z: U32, +i: U32, ts: List<&2, Tree>) -> List<&2, Tree>:
  match n:
    case 0n:
      ts
    case 1n+k:
      +tx = (x + i / 3 * 4 - 4 : U32)
      +tz = (z + i % 3 * 4 - 4 : U32)
      trees(k, x, z, (i + 1 : U32), tree(x, z, tx, tz, Util.hash((tx / 4 : U32), (tz / 4 : U32), sown(41)), ts))

# what grows in a column: the wood and the leaves, a word of bits a section
type Growth is Data:
  Growth{wood: Util.Four, leaf: Util.Four}

# how far h is over a floor, no more than a word's 32
def past(+h: U32, +floor: U32) -> Nat:
  U32.to_nat(U32.min((U32.max(h, floor) - floor : U32), 32))

# the bits of a pattern that stands at height h, in the 32 heights from floor
def stood(+bits: U32, +h: U32, +floor: U32) -> U32:
  U32.shrn(U32.shln(bits, past(h, floor)), past(floor, h))

def stand(q: Util.Four, +bits: U32, +h: U32) -> Util.Four:
  Util.Four{a, b, c, d} = q
  Util.Four{(a .|. stood(bits, h, 0) : U32), (b .|. stood(bits, h, 32) : U32), (c .|. stood(bits, h, 64) : U32), (d .|. stood(bits, h, 96) : U32)}

# the leaves over a column r, squared, from the trunk, from its foot up
def crown(n: Nat, +word: U32, +r: U32, +bit: U32, +acc: U32) -> U32:
  match n:
    case 0n:
      acc
    case 1n+k:
      crown(k, (word / 16 : U32), r, (bit * 2 : U32), (acc + Bool.pick(U32, (r < word % 16 : U32), bit, 0) : U32))

def grown_in(near: Bool, +kind: U32, +h: U32, +tall: U32, +r: U32, g: Growth) -> Growth:
  match near:
    case False{}:
      g
    case True{}:
      Growth{wood, leaf} = g
      Growth{stand(wood, Bool.pick(U32, U32.is_eq(r, 0), (U32.shln(1, U32.to_nat(tall)) - 1 : U32), 0), h),
        stand(leaf, crown(8n, layers(kind), r, U32.shln(1, U32.to_nat((tall - skirt(kind) : U32))), 0), h)}

def grown(ts: List<&2, Tree>, +x: U32, +z: U32, g: Growth) -> Growth:
  match ts:
    case []:
      g
    case Tree{+kind, +tx, +tz, +h, +tall} <> rest:
      +dx = Util.apart(x, tx)
      +dz = Util.apart(z, tz)
      +r = (dx * dx + dz * dz : U32)
      grown(rest, x, z, grown_in((r < 11 : U32), kind, h, tall, r, g))

# ---------- a column ----------
type Column is Data:
  Column{ground: Ground, growth: Growth}

# a column of the world from its plot, p, and the trees over it, ts
def column(p: Plot, ts: List<&2, Tree>, +x: U32, +z: U32) -> Column:
  Column{ground(p, x, z), grown(ts, x, z, Growth{Util.Four{0, 0, 0, 0}, Util.Four{0, 0, 0, 0}})}

def trees_of(+x: U32, +z: U32) -> List<&2, Tree>:
  trees(9n, x, z, 0, Nil{})

# where the looks wear snow, on the ground and on the trees
def snowy(+look: U32) -> Bool: U32.is_eq(top_type(look), 7)

# a dry land's trunks are its cacti
def trunk_type(+look: U32) -> U32: Bool.pick(U32, U32.is_eq(look, 8) || U32.is_eq(look, 9), 11, 4)

# ---------- a section ----------
# 32 heights of a column: the bits of what is solid and of the water, all of
# it full, and the types, a nibble a height
type Section is Data:
  Section{solid: U32, water: U32, types: Util.Four}

# the cells with one of `bits` in the one to fifteen cells over them, by
# doubling: in one, four and fifteen
def over(+lo: U32, +hi: U32, +k: Nat) -> U32:
  (U32.shrn(lo, k) .|. U32.shln(hi, Nat.sub(32n, k)) : U32)

type Under is Data:
  Under{one: U32, four: U32, many: U32}

def under_many(+one: U32, +lo: U32, +hi: U32) -> Under:
  +lo8 = (lo .|. over(lo, hi, 4n) : U32)
  +hi8 = (hi .|. U32.shrn(hi, 4n) : U32)
  Under{one, lo, (lo8 .|. over(lo8, hi8, 7n) : U32)}

def under_four(+one: U32, +lo: U32, +hi: U32) -> Under:
  under_many(one, (lo .|. over(lo, hi, 2n) : U32), (hi .|. U32.shrn(hi, 2n) : U32))

def under_two(+lo: U32, +hi: U32) -> Under:
  under_four(lo, (lo .|. over(lo, hi, 1n) : U32), (hi .|. U32.shr(hi) : U32))

def under(+bits: U32, +above: U32) -> Under:
  under_two(over(bits, above, 1n), U32.shr(above))

# the types as four planes of bits, a section each: m's cells become of type k
def paint(p: Util.Four, +m: U32, +k: U32) -> Util.Four:
  Util.Four{a, b, c, d} = p
  +n = U32.not(m)
  Util.Four{((a .&. n) .|. m * (k % 2) : U32), ((b .&. n) .|. m * (k / 2 % 2) : U32), ((c .&. n) .|. m * (k / 4 % 2) : U32), ((d .&. n) .|. m * (k / 8 % 2) : U32)}

# a byte's bits, a nibble apart
def spread4(+x: U32) -> U32: ((x .|. x * 8) .&. 286331153 : U32)
def spread2(+x: U32) -> U32: spread4(((x .|. x * 64) .&. 50529027 : U32))
def spread(+x: U32) -> U32: spread2(((x .|. x * 4096) .&. 983055 : U32))

def nibbles(+p: Util.Four, +k: Nat) -> U32:
  Util.Four{a, b, c, d} = p
  (spread((U32.shrn(a, k) .&. 255 : U32)) + 2 * spread((U32.shrn(b, k) .&. 255 : U32))
    + 4 * spread((U32.shrn(c, k) .&. 255 : U32)) + 8 * spread((U32.shrn(d, k) .&. 255 : U32)) : U32)

def woven(+p: Util.Four) -> Util.Four:
  Util.Four{nibbles(p, 0n), nibbles(p, 8n), nibbles(p, 16n), nibbles(p, 24n)}

# Ore: of the boxes of 4 x 8 x 4 two in sixteen hold coal and, under height
# 16, one more diamond: half the cells of a cube of three a side. The bits of
# the kth box up, coal in the first and diamond in the second.
def vein_in(+q: U32, +k: U32, +dx: U32, +dz: U32) -> Two:
  +bits = (U32.shln((U32.shrn(q, U32.to_nat(((5 + dx * 9 + dz * 3) % 32 : U32))) .&. 7 : U32), U32.to_nat((q / 64 % 4 : U32)))
    * one((dx < 3 : U32) && (dz < 3 : U32)) : U32)
  Two{(bits * one((q % 16 < 2 : U32)) : U32), (bits * one(U32.is_eq((q % 16 : U32), 2) && (k < 2 : U32)) : U32)}

def vein(+x: U32, +z: U32, +k: U32) -> Two:
  +q = Util.hash((x / 4 : U32), (z / 4 : U32), sown((128 + k : U32)))
  vein_in(q, k, (x % 4 - q / 16 % 2 : U32), (z % 4 - q / 32 % 2 : U32))

def veins(n: Nat, +x: U32, +z: U32, +k: U32, +coal: U32, +gem: U32) -> Two:
  match n:
    case 0n:
      Two{coal, gem}
    case 1n+m:
      +v = vein(x, z, (k - 1 : U32))
      veins(m, x, z, (k - 1 : U32), (coal * 256 + fst(v) : U32), (gem * 256 + snd(v) : U32))

# m where a type is stone
def if_stone(+k: U32, +m: U32) -> U32: (m * one(U32.is_eq(k, 2)) : U32)

# the heights under h, in the 32 from floor
def below(+h: U32, +floor: U32) -> U32:
  (U32.shln(1, past(h, floor)) - 1 : U32)

# a ground's types from the look, `wet` the cells with a sea's over them,
# where the soil is the top too
def ground_types(+rock: U32, +open: U32, +wet: U32, +look: U32, u: Under, +ore: Two) -> Util.Four:
  Under{+one1, +four, +many} = u
  +top = (rock .&. one1 .&. U32.not(wet) : U32)
  +sub = (rock .&. four .&. U32.not(top) : U32)
  +deep = (rock .&. many .&. U32.not(four) : U32)
  +tt = top_type(look)
  +ut = under_type(look)
  +dt = deep_type(look)
  +clay = (Bool.pick(U32, U32.is_eq(look, 9), rock, 0) .&. many : U32)
  +stone = ((rock .&. U32.not(many)) .|. if_stone(tt, top) .|. if_stone(ut, sub) .|. if_stone(dt, deep) : U32)
  paint(paint(paint(paint(paint(paint(paint(paint(paint(Util.Four{0, 0, 0, 0}, rock, 2), top, tt), sub, ut), deep, dt),
    (clay .&. sandy() : U32), 10), (clay .&. bricky() : U32), 6), (stone .&. fst(ore) : U32), 14), (stone .&. snd(ore) : U32), 15), open, 0)

# water fills what the rock leaves under the sea's surface, and freezes at it
# over a frozen sea; a tree takes only air, and wears the snow of its ground
def section_fin(+rock: U32, +open: U32, +wood: U32, +leaf: U32, +tip: U32, +look: U32, +ice: U32, +water: U32, types: Util.Four) -> Section:
  +free = ((U32.not(rock) .|. open) .&. U32.not((water .|. ice : U32)) : U32)
  +w = (wood .&. free : U32)
  +l = (leaf .&. free .&. U32.not(wood) : U32)
  Section{((rock .&. U32.not(open)) .|. w .|. l .|. ice : U32), water,
    woven(paint(paint(paint(paint(types, w, trunk_type(look)), l, 5), (l .&. tip : U32), 7), ice, 12))}

def section_in(+rock: U32, +above: U32, +open: U32, +wood: U32, +leaf: U32, +tip: U32, +look: U32, +x: U32, +z: U32, +s: U32) -> Section:
  +wet = (U32.not(rock) .&. below(Heights.sea(), (s * 32 : U32)) : U32)
  +ice = (wet .&. 2147483648 * one(U32.is_eq(look, 15) && U32.is_eq(s, 1)) : U32)
  section_fin(rock, open, wood, leaf, tip, look, ice, U32.xor(wet, ice),
    ground_types(rock, open, below((Heights.sea() - 1 : U32), (s * 32 : U32)), look, under(U32.not(rock), U32.not(above)), veins(4n, x, z, (4 * s + 4 : U32), 0, 0)))

# the bit of the section s that holds the cell under the height y
def tip_of(on: Bool, +y: U32, +s: U32) -> U32:
  Bool.pick(U32, on && U32.is_eq(((y - 1) / 32 : U32), s), Util.bit((y - 1 : U32)), 0)

# the section s, 0 to 3, of the column (x, z)
def section(c: Column, +x: U32, +z: U32, +s: U32) -> Section:
  Column{g, growth} = c
  Ground{h, +look, green, +rock, open} = g
  Growth{wood, +leaf} = growth
  section_in(part(rock, s), part(rock, (s + 1 : U32)), part(open, s), part(wood, s), part(leaf, s), tip_of(snowy(look), highest(leaf), s), look, x, z, s)

# ---------- a far column ----------
# What the far map keeps of a column: the height its ground ends at, the
# caves dug; the top of its solid run from the floor, the ground, the trunk
# over it or the sea's plane over a bed; what hangs over that from low to
# high, none where they are equal, its leaves or (rock 1) the ground's own
# ledge or arch, if it is under sixteen thick, else the ground is taken for
# solid up to it; its look, bared where a cave has taken the top; the green
# of its grass. A frozen sea is its ice.
type Far is Data:
  Far{ground: U32, run: U32, low: U32, high: U32, rock: U32, look: U32, green: U32}

def lacking(q: Util.Four, r: Util.Four) -> Util.Four:
  Util.Four{a, b, c, d} = q
  Util.Four{e, f, g, h} = r
  Util.Four{(a .&. U32.not(e) : U32), (b .&. U32.not(f) : U32), (c .&. U32.not(g) : U32), (d .&. U32.not(h) : U32)}

# the heights under h, in four sections
def belows(+h: U32) -> Util.Four:
  Util.Four{below(h, 0), below(h, 32), below(h, 64), below(h, 96)}

def far_fin(+h: U32, +top: U32, +foot: U32, +ledge: U32, +look: U32, +green: U32, +wood: U32, +leaf: Util.Four) -> Far:
  +hung = (foot < h : U32) && (h - ledge < 16 : U32)
  +ground = Bool.pick(U32, hung, foot, top)
  +sea = Bool.pick(U32, (Bool.pick(U32, hung, foot, h) < Heights.sea() : U32), Heights.sea(), 0)
  +run = U32.max(U32.max(ground, sea), Bool.pick(U32, hung, 0, wood))
  +low = U32.max(Bool.pick(U32, hung, ledge, lowest(leaf)), run)
  +high = Bool.pick(U32, hung, top, highest(leaf))
  +some = (high > low : U32)
  Far{Bool.pick(U32, U32.is_eq(look, 15), sea, ground), run, Bool.pick(U32, some, low, run), Bool.pick(U32, some, high, run), one(hung), Bool.pick(U32, (top < h : U32) && (Bool.not(hung) || (top > ledge : U32)), bared(look, (h - top : U32)), look), green}

def far_in(+h: U32, +look: U32, +green: U32, +rock: Util.Four, open: Util.Four, +foot: U32, wood: Util.Four, leaf: Util.Four) -> Far:
  far_fin(h, highest(lacking(rock, open)), foot, lowest(lacking(rock, belows(foot))), look, green, highest(wood), leaf)

def far(c: Column) -> Far:
  Column{g, growth} = c
  Ground{h, look, green, +rock, open} = g
  Growth{wood, leaf} = growth
  far_in(h, look, green, rock, open, lowest(lacking(belows(128), rock)), wood, leaf)

# one column alone, whole or only its top
def column_at(whole: Bool, +x: U32, +z: U32) -> Column:
  column(plot(whole, low_of(x), low_of(z)), trees_of(low_of(x), low_of(z)), x, z)

def ground_end(f: Far) -> U32:
  Far{ground, run, low, high, rock, look, green} = f
  Bool.pick(U32, U32.is_eq(rock, 1), high, ground)

# the height a column's ground ends at, its ledge's with one
def height(+x: U32, +z: U32) -> U32:
  ground_end(far(column_at(False{}, x, z)))

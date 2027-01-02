import Base
import ./util.bend as Util
import ./noise.bend as Noise

# THE ROCKS' SKINS: the grey stone and the ores bedded in it, the red rock and
# the sandstone. A rock is broken planes; it cracks where two of them meet, and
# along lines that run through the tile from side to side.

# a hash's low half as -0.5 to 0.5
def odd(+h: U32) -> F32: (Noise.low(h) - 0.5 : F32)

# how far x is from a whole number
def joint(+x: F32) -> F32: F32.abs((x - F32.floor((x + 0.5 : F32)) : F32))

# 1 at the bottom of a cleft this far away and 0 past its lips, which narrow to
# nothing as `open` goes to 0
def crack(+far: F32, +wide: F32, +open: F32) -> F32:
  (open * Noise.step(1.0, 0.0, (far / (wide * open + 0.0001) : F32)) : F32)

# how much of its own a part keeps this far from its edge: half of it there, all
# of it `soft` farther in
def keeps(+soft: F32, +far: F32) -> F32:
  (0.5 + 0.5 * Noise.step((0.0 - soft : F32), soft, far) : F32)

# ---------- broken planes ----------
# Noise's cells, each of them a plane that leans its own way and stands its own
# height, both about -1 to 1. Where two meet the one runs into the other, so an
# edge shows only as far as the two differ.
type Plane is Data:
  Plane{lean: F32, stand: F32, edge: F32, who: U32}

# which two of the nine cells around have the nearest points, one and two, and how
# far those are, in squares
type Rank is Data:
  Rank{one: U32, far: F32, two: U32, far2: F32}

def nearer(+k: U32, +d: F32, r: Rank) -> Rank:
  Rank{+one, +far, two, +far2} = r
  +first = (d < far : F32)
  Rank{Bool.pick(U32, first, k, one), Bool.pick(F32, first, d, far), Bool.pick(U32, first, one, Bool.pick(U32, (d < far2 : F32), k, two)), Bool.pick(F32, first, far, F32.min(far2, d))}

# how far the texel is past the point of the kth of the nine (Noise.around),
# along u by the cell's hash's low half and along v by its high
def past_u(+k: U32, +h: U32, +fu: F32) -> F32: (fu + 1.0 - U32.to_f32((k / 3 : U32)) - Noise.low(h) : F32)
def past_v(+k: U32, +h: U32, +fv: F32) -> F32: (fv + 1.0 - U32.to_f32((k % 3 : U32)) - Noise.high(h) : F32)

def nearest(n: Nat, +k: U32, +i: U32, +j: U32, +fu: F32, +fv: F32, +nu: U32, +nv: U32, +seed: U32, r: Rank) -> Rank:
  match n:
    case 0n: r
    case 1n+m:
      +h = Noise.around(k, i, j, nu, nv, seed)
      +x = past_u(k, h, fu)
      +y = past_v(k, h, fv)
      nearest(m, (k + 1 : U32), i, j, fu, fv, nu, nv, seed, nearer(k, (x * x + y * y : F32), r))

# how high a cell's plane stands over its point's level where the texel is, g the
# plane's hash
def leaning(+k: U32, +h: U32, +g: U32, +fu: F32, +fv: F32) -> F32:
  (2.0 * odd(g) * past_u(k, h, fu) + 2.0 * (Noise.high(g) - 0.5) * past_v(k, h, fv) : F32)

def planes_fin(+i: U32, +j: U32, +fu: F32, +fv: F32, +nu: U32, +nv: U32, +seed: U32, +soft: F32, r: Rank) -> Plane:
  Rank{+one, far, +two, far2} = r
  +h = Noise.around(one, i, j, nu, nv, seed)
  +h2 = Noise.around(two, i, j, nu, nv, seed)
  +g = Util.hash(h, (h / 512 : U32), (seed + 1 : U32))
  +g2 = Util.hash(h2, (h2 / 512 : U32), (seed + 1 : U32))
  +edge = (F32.sqrt(far2) - F32.sqrt(far) : F32)
  +w = keeps(soft, edge)
  Plane{F32.lerp(leaning(two, h2, g2, fu, fv), leaning(one, h, g, fu, fv), w), (2.0 * F32.lerp(odd((g2 / 256 : U32)), odd((g / 256 : U32)), w) : F32), edge, g}

def planes_in(a: Noise.Place, b: Noise.Place, +nu: U32, +nv: U32, +seed: U32, +soft: F32) -> Plane:
  Noise.Place{+i, p, +fu} = a
  Noise.Place{+j, q, +fv} = b
  planes_fin(i, j, fu, fv, nu, nv, seed, soft, nearest(9n, 0, i, j, fu, fv, nu, nv, seed, Rank{0, 81.0, 0, 81.0}))

def planes(+u: F32, +v: F32, +nu: U32, +nv: U32, +seed: U32, +soft: F32) -> Plane:
  planes_in(Noise.place(u, nu), Noise.place(v, nv), nu, nv, seed, soft)

# ---------- beds ----------
# A pile of n beds of uneven thickness to the tile: how hard the bed at a height
# is, 0 to 1, running into the next one's over `soft` of a mean bed; how far the
# nearest of its two faces is, in mean beds; its hash.
type Bed is Data:
  Bed{hard: F32, near: F32, who: U32}

def face(+j: U32, +n: U32, +seed: U32) -> F32:
  (U32.to_f32(j) + 0.84 * odd(Util.hash((j % n : U32), 0, seed)) : F32)

def bed_hash(+j: U32, +n: U32, +seed: U32) -> U32: Util.hash((j % n : U32), 0, (seed + 1 : U32))

def bed(+x: F32, +k: U32, +n: U32, +seed: U32, +soft: F32) -> Bed:
  +lo = (x - face(k, n, seed) : F32)
  +hi = (face((k + 1 : U32), n, seed) - x : F32)
  +g = bed_hash(k, n, seed)
  +own = Noise.low(g)
  Bed{(F32.lerp(Noise.low(bed_hash((k - 1 : U32), n, seed)), own, keeps(soft, lo)) + (Noise.low(bed_hash((k + 1 : U32), n, seed)) - own) * (1.0 - keeps(soft, hi)) : F32), F32.min(lo, hi), g}

def beds(+t: F32, +n: U32, +seed: U32, +soft: F32) -> Bed:
  +x = ((Util.fracf(t) + 1.0) * U32.to_f32(n) : F32)
  +k = F32.to_u32(x)
  bed(x, (k + Bool.pick(U32, (x < face((k + 1 : U32), n, seed) : F32), 0, 1) - Bool.pick(U32, (x < face(k, n, seed) : F32), 1, 0) : U32), n, seed, soft)

# ---------- the grey stone and its ores ----------
# its height and colour, and what the ores take of it again: its bent place, its
# middle planes' height and its fine noise
type Rock is Data:
  Rock{high: F32, tint: Noise.Rgb, x: F32, y: F32, mid: F32, fine: F32}

def cool(+t: F32) -> Noise.Rgb:
  Noise.on(Noise.on(Noise.of(Util.rgb(50, 52, 54)), t, 0.0, 0.5, Util.rgb(118, 121, 122)), t, 0.5, 1.0, Util.rgb(184, 187, 186))

def warm(+t: F32) -> Noise.Rgb:
  Noise.on(Noise.on(Noise.of(Util.rgb(54, 51, 47)), t, 0.0, 0.5, Util.rgb(128, 124, 116)), t, 0.5, 1.0, Util.rgb(194, 190, 180))

# the quartz in two sets of joints: a and b how far theirs are, some and few how
# much of each shows here
def vein(+wide: F32, +a: F32, +b: F32, +some: F32, +few: F32) -> F32:
  F32.max((Noise.step((0.95 * wide : F32), (0.45 * wide : F32), a) * some : F32), (0.6 * Noise.step((0.6 * wide : F32), (0.2 * wide : F32), b) * few : F32))

def rock_fin(+u: F32, +v: F32, +x: F32, +y: F32, +big: F32, +bend: F32, +fine: F32, a: Plane, b: Plane, c: Plane) -> Rock:
  Plane{lean, stand, edge, who} = a
  Plane{lean2, stand2, edge2, +who2} = b
  Plane{lean3, stand3, edge3, who3} = c
  +m = Noise.value(u, v, 6, 6, 63)
  +stain = Noise.value(x, y, 5, 7, 67)
  +open = Noise.value(u, v, 2, 4, 66)
  +speck = Noise.value(u, v, 128, 128, 71)
  +rough = (0.45 + 0.9 * m : F32)
  +slab = (lean + 0.4 * stand : F32)
  +mid = (rough * (lean2 + 0.3 * stand2) : F32)
  +deep = crack(joint((u + 2.0 * v + 0.25 * bend + 0.04 * mid + 0.02 * fine : F32)), 0.042, Noise.step(0.35, 0.75, open))
  +seam = crack((edge + 0.05 * fine : F32), 0.24, Noise.step(0.62, 0.95, m))
  +hair = (Noise.step(0.05, 0.0, edge2) * Noise.step(0.38, 0.2, m) : F32)
  +tone = (0.5 + 0.02 * big + 0.08 * slab + 0.32 * fine + 0.14 * odd(who2) + 0.16 * odd(who3) + 0.06 * odd(who) - 0.32 * deep - 0.3 * seam - 0.2 * hair + 0.3 * (speck - 0.5) : F32)
  Rock{(0.55 + 0.08 * big + 0.36 * slab + 0.11 * mid + 0.05 * rough * (lean3 + 0.3 * stand3) + 0.11 * fine - 0.32 * deep - 0.22 * seam - 0.06 * hair : F32),
    Noise.blend(Noise.blend(cool(tone), warm(tone), Noise.step(0.0, 1.0, (stain + 0.6 * fine + 0.3 * odd((who2 / 32 : U32)) : F32))),
      Noise.lit(Noise.of(Util.rgb(197, 194, 186)), (0.78 + 0.3 * speck + 0.25 * fine : F32)),
      (0.95 * (1.0 - deep) * vein((0.014 + 0.032 * Noise.value(u, v, 9, 9, 73) : F32), joint((u - 2.0 * v + 0.22 * big + 0.05 * mid + 0.04 * fine + 0.1 : F32)), joint((u + 3.0 * v - 0.25 * bend + 0.05 * fine + 0.6 : F32)), Noise.step(0.56, 0.44, open), Noise.step(0.55, 0.65, stain)) : F32)),
    x, y, mid, fine}

def rock_bent(+u: F32, +v: F32, +big: F32, +bend: F32) -> Rock:
  +x = (u + 0.05 * big : F32)
  +y = (v + 0.05 * bend : F32)
  rock_fin(u, v, x, y, big, bend, Noise.fbm(~4n, u, v, 20, 20, 51, 0.7), planes(x, y, 4, 6, 26, 0.22), planes((x + 0.025 * bend : F32), y, 13, 17, 31, 0.18), planes((u + 0.015 * big : F32), v, 41, 47, 33, 0.25))

def rock(+u: F32, +v: F32) -> Rock:
  rock_bent(u, v, Noise.fbm(~3n, u, v, 3, 3, 1007, 0.5), Noise.fbm(~3n, u, v, 3, 3, 1084, 0.5))

def stone_in(r: Rock) -> U32:
  Rock{high, tint, x, y, mid, fine} = r
  Noise.word(high, tint)

def stone(+u: F32, +v: F32) -> U32: stone_in(rock(u, v))

def black(+t: F32) -> Noise.Rgb:
  Noise.on(Noise.on(Noise.on(Noise.of(Util.rgb(25, 25, 28)), t, 0.0, 0.35, Util.rgb(38, 39, 42)), t, 0.35, 0.65, Util.rgb(54, 56, 61)), t, 0.65, 1.0, Util.rgb(100, 104, 112))

# the coal shows where `body` is over 0, cleft in flat blocks, and dirties the
# stone around it
def coal_fin(+high: F32, tint: Noise.Rgb, +fine: F32, +body: F32, p: Plane) -> U32:
  Plane{+lean, stand, +edge, who} = p
  +r = Noise.low((who / 8 : U32))
  +at = Noise.step((0.0 - 0.05 : F32), 0.05, body)
  Noise.word(F32.lerp(high, (0.6 + 0.26 * lean + 0.12 * (r - 0.5) + 0.08 * fine - 0.08 * Noise.step(0.2, 0.0, edge) : F32), at),
    Noise.blend(Noise.lit(tint, (1.0 - 0.35 * Noise.step((0.0 - 0.22 : F32), 0.04, body) : F32)), black((0.32 + 0.75 * r * r * r * r + 0.35 * lean + 0.35 * fine - 0.12 * Noise.step(0.15, 0.0, edge) : F32)), at))

def coal_in(+u: F32, +v: F32, r: Rock) -> U32:
  Rock{high, tint, +x, +y, mid, +fine} = r
  +lump = Noise.fbm(~3n, x, y, 2, 5, 1378, 0.6)
  coal_fin(high, tint, fine, (lump - 0.01 - 0.9 * joint((u + 2.0 * v + 0.5 * lump + 0.3 : F32)) + 0.22 * mid + 0.07 * fine : F32), planes((x + 0.4 * (y - v) : F32), y, 15, 27, 107, 0.26))

# lenses of coal strung along the bedding, thick and thin
def coal(+u: F32, +v: F32) -> U32: coal_in(u, v, rock(u, v))

def blue(+t: F32) -> Noise.Rgb:
  Noise.on(Noise.on(Noise.on(Noise.on(Noise.of(Util.rgb(34, 46, 56)), t, (0.0 - 0.2 : F32), 0.1, Util.rgb(58, 90, 112)), t, 0.1, 0.4, Util.rgb(104, 144, 168)), t, 0.4, 0.75, Util.rgb(168, 202, 220)), t, 0.75, 1.0, Util.rgb(234, 247, 252))

# a crystal is a ridge along its plane's middle, one face of it bright and the
# other dark
def diamond_fin(+high: F32, tint: Noise.Rgb, +mid: F32, +fine: F32, c: Noise.Near, p: Plane) -> U32:
  Noise.Near{far, edge0, who0} = c
  Plane{+lean, stand, +edge, +who} = p
  +near = (1.0 - far / (0.13 + 0.12 * Noise.low((who0 / 512 : U32))) + 0.8 * mid + 0.2 * fine : F32)
  +pocket = Noise.step((0.0 - 0.35 : F32), 0.15, near)
  +gem = (Noise.step(0.0, 0.3, near) * Noise.step(0.06, 0.12, Noise.low(who)) : F32)
  Noise.word(F32.lerp(F32.lerp(high, (0.26 + 0.15 * fine : F32), pocket), (0.56 + 0.12 * odd((who / 4096 : U32)) - 0.4 * F32.abs(lean) - 0.1 * Noise.step(0.3, 0.0, edge) : F32), gem),
    Noise.blend(Noise.lit(tint, (1.0 - 0.5 * pocket : F32)),
      blue((0.35 * Noise.low((who / 64 : U32)) + 0.5 * Noise.step((0.0 - 0.06 : F32), 0.06, lean) + 0.25 * (1.0 - F32.abs(lean)) + 0.2 * fine - 0.55 * Noise.step(0.14, 0.0, edge) : F32)), Noise.step(0.25, 0.6, gem)))

def diamond_in(+u: F32, +v: F32, r: Rock) -> U32:
  Rock{high, tint, x, y, +mid, fine} = r
  diamond_fin(high, tint, mid, fine, Noise.cells((u + 0.03 * mid : F32), (v + 0.02 * mid : F32), 2, 3, 1658, 0.8), planes(u, v, 18, 18, 137, 0.0001))

# six pockets to a tile, and crystals standing in them
def diamond(+u: F32, +v: F32) -> U32: diamond_in(u, v, rock(u, v))

# ---------- the bedded rocks ----------
# A side cuts through the pile of beds and a top is one bed's own face, 9 beds
# from any gap: each is made of the texel's place, how far the beds wave there,
# the fine noise, the broad one and the broken plane.
def Face() -> Type: @+u: F32 -> @+v: F32 -> @+wave: F32 -> @+fine: F32 -> @+big: F32 -> @+p: Plane -> U32

def red(+t: F32) -> Noise.Rgb:
  Noise.on(Noise.on(Noise.on(Noise.on(Noise.of(Util.rgb(92, 57, 45)), t, 0.0, 0.35, Util.rgb(143, 91, 70)), t, 0.35, 0.6, Util.rgb(172, 117, 92)), t, 0.6, 0.8, Util.rgb(192, 147, 120)), t, 0.8, 1.05, Util.rgb(212, 180, 155))

def red_pit(+m: F32, c: Noise.Near) -> F32:
  Noise.Near{far, edge, who} = c
  +size = Noise.step(0.8, 1.1, (Noise.low((who / 16 : U32)) + 0.35 * (m - 0.5) : F32))
  (Noise.step((0.12 + 0.36 * size : F32), (0.25 * size : F32), far) * Noise.step(0.0, 0.2, size) : F32)

# lam is the leaves it splits in, and split its cracks
def red_fin(+u: F32, +v: F32, +w: F32, +fine: F32, +big: F32, +lam: F32, +split: F32, p: Plane, b: Bed) -> U32:
  Plane{lean, stand, edge, who} = p
  Bed{+hard, near, +bed} = b
  +m = Noise.value(u, v, 4, 6, 215)
  +pit = red_pit(m, Noise.cells(u, w, 14, 28, 217, 1.0))
  +slit = crack((near + 0.1 * fine : F32), 0.26, Noise.step(0.75, 0.3, m))
  +tone = (0.54 + 0.22 * lam + 0.34 * odd((bed / 128 : U32)) + 0.08 * (hard - 0.5) + 0.1 * big + 0.26 * fine + 0.1 * odd(who) + 0.2 * (Noise.value(u, v, 128, 128, 219) - 0.5) - 0.12 * pit - 0.14 * slit - 0.25 * split : F32)
  Noise.word((0.36 + 0.34 * hard + 0.16 * (lean + 0.8 * stand) + 0.12 * lam + 0.06 * big + 0.1 * fine - 0.2 * pit - 0.12 * slit - 0.26 * split : F32),
    Noise.blend(red(tone), Noise.lit(Noise.of(Util.rgb(168, 134, 122)), (0.4 + 1.2 * tone : F32)), (0.45 * Noise.step(0.15, 0.4, odd((bed / 8 : U32))) : F32)))

def loose(+u: F32, +v: F32) -> F32: Noise.value(u, v, 3, 4, 223)

def red_bedded(+u: F32, +v: F32, +w: F32, +fine: F32, +big: F32, +lean: F32, p: Plane, +b: Bed) -> U32:
  Bed{hard, near, bed} = b
  red_fin(u, v, w, fine, big, Noise.fbm(~3n, u, w, 4, 34, 207, 0.65),
    crack(joint((2.0 * u + 0.16 * big + 0.1 * odd((bed / 128 : U32)) + 0.03 * fine + 0.05 * lean : F32)), 0.018, Noise.step(0.5, 0.75, loose(u, v))), p, b)

def red_side(+u: F32, +v: F32, +wave: F32, +fine: F32, +big: F32, +p: Plane) -> U32:
  Plane{+lean, stand, edge, who} = p
  +w = (v + 0.04 * wave + 0.006 * lean : F32)
  red_bedded(u, v, w, fine, big, lean, p, beds(w, 12, 205, 0.3))

def red_up(+u: F32, +v: F32, +wave: F32, +fine: F32, +big: F32, +p: Plane) -> U32:
  Plane{lean, stand, edge, who} = p
  +w = (v + 0.04 * wave + 0.006 * lean : F32)
  red_fin(u, v, w, fine, big, Noise.fbm(~3n, u, w, 9, 9, 207, 0.6),
    (0.5 * crack((edge + 0.08 * fine : F32), 0.18, Noise.step(0.58, 0.95, loose(u, v))) : F32), p, Bed{0.6, 9.0, Util.hash(0, 0, 206)})

def red_face(~face: Face(), +u: F32, +v: F32) -> U32:
  +wave = Noise.fbm(~3n, u, v, 2, 2, 201, 0.5)
  face(u, v, wave, Noise.fbm(~4n, u, v, 24, 24, 211, 0.7), Noise.fbm(~2n, u, v, 3, 3, 213, 0.5), planes((u + 0.02 * wave : F32), (v + 0.02 * wave : F32), 6, 9, 203, 0.2))

def redrock(+u: F32, +v: F32) -> U32: red_face(~red_side, u, v)

def redrock_top(+u: F32, +v: F32) -> U32: red_face(~red_up, u, v)

def pale(+t: F32) -> Noise.Rgb:
  Noise.on(Noise.on(Noise.of(Util.rgb(150, 129, 100)), t, 0.0, 0.5, Util.rgb(203, 185, 154)), t, 0.5, 1.0, Util.rgb(232, 219, 195))

def rust(+t: F32) -> Noise.Rgb:
  Noise.on(Noise.on(Noise.of(Util.rgb(132, 99, 70)), t, 0.0, 0.5, Util.rgb(190, 156, 119)), t, 0.5, 1.0, Util.rgb(221, 193, 157))

def sand_pit(+big: F32, c: Noise.Near) -> F32:
  Noise.Near{far, edge, who} = c
  +size = (0.8 * Noise.step(1.0, 1.5, (Noise.low((who / 16 : U32)) + 1.1 * big : F32)) : F32)
  (Noise.step((0.1 + 0.4 * size : F32), (0.2 * size : F32), far) * Noise.step(0.0, 0.15, size) : F32)

# thin is its strata, the gaps between its beds open with m, and rusty is how
# far its colour goes from pale to rust
def sand_fin(+u: F32, +v: F32, +fine: F32, +big: F32, +thin: F32, +m: F32, +rusty: F32, p: Plane, b: Bed) -> U32:
  Plane{lean, stand, edge, who} = p
  Bed{hard, near, bed} = b
  +pit = sand_pit(big, Noise.cells(u, v, 28, 34, 313, 1.0))
  +gap = crack((near + 0.06 * fine : F32), 0.13, Noise.step(0.3, 0.75, m))
  +grain = (Noise.value(u, v, 128, 128, 317) - 0.5 : F32)
  +tone = (0.5 + 0.2 * thin + 0.3 * fine + 0.4 * grain + 0.16 * odd(bed) + 0.08 * odd(who) - 0.22 * pit - 0.18 * gap : F32)
  Noise.word((0.58 + 0.15 * thin + 0.2 * (hard - 0.5) + 0.1 * big + 0.16 * (lean + 0.4 * stand) + 0.15 * fine + 0.04 * grain - 0.26 * pit - 0.26 * gap : F32),
    Noise.blend(pale(tone), rust(tone), (0.65 * Noise.step(0.25, 1.1, (rusty + 0.5 * thin + 0.35 * big : F32)) : F32)))

# each bed's strata were laid by another wind, and the next bed cuts them off
def strata(+a: F32, +v: F32, +w: F32, +fine: F32) -> F32:
  Noise.fbm(~3n, a, (w + 0.022 * Noise.grad(a, v, 2, 3, 304) + 0.001 * fine : F32), 3, 22, 303, 0.7)

def sand_bedded(+u: F32, +v: F32, +w: F32, +fine: F32, +big: F32, p: Plane, +b: Bed) -> U32:
  Bed{hard, near, +bed} = b
  sand_fin(u, v, fine, big, strata((u + Noise.low((bed / 32 : U32)) : F32), v, w, fine), Noise.value(u, v, 2, 7, 309), Noise.low((bed / 512 : U32)), p, b)

def sand_side(+u: F32, +v: F32, +wave: F32, +fine: F32, +big: F32, +p: Plane) -> U32:
  +w = (v + 0.03 * wave : F32)
  sand_bedded(u, v, w, fine, big, p, beds(w, 7, 306, 0.12))

def sand_up(+u: F32, +v: F32, +wave: F32, +fine: F32, +big: F32, +p: Plane) -> U32:
  +m = Noise.value(u, v, 3, 3, 309)
  sand_fin(u, v, fine, big, Noise.fbm(~3n, u, v, 7, 7, 303, 0.7), m, m, p, Bed{0.5, 9.0, Util.hash(0, 0, 302)})

def sand_face(~face: Face(), +u: F32, +v: F32) -> U32:
  +wave = Noise.fbm(~3n, u, v, 2, 2, 301, 0.45)
  face(u, v, wave, Noise.fbm(~4n, u, v, 30, 30, 307, 0.75), Noise.fbm(~2n, u, v, 3, 3, 311, 0.5), planes((u + 0.015 * wave : F32), (v + 0.03 * wave : F32), 4, 7, 315, 0.15))

def sandstone(+u: F32, +v: F32) -> U32: sand_face(~sand_side, u, v)

def sandstone_top(+u: F32, +v: F32) -> U32: sand_face(~sand_up, u, v)

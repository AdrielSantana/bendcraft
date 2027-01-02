import Base
import ./util.bend as Util
import ./layout.bend as Layout
import ./noise.bend as Noise

# THE SKINS: what a block's faces are made of. A skin is a tile of 256 x 256
# texels, a word each: the relief's height in the top byte, 255 the block's own
# face, over the colour's three. After the finest come its halved levels, down
# to one texel, then the skin's card. A skin is a pure function of a texel,
# run once when the world is born (src/skins.bend); a pixel reads the level
# whose texels are as large as it is.

# ---------- where a skin lies ----------
def stride() -> U32: 87382

# how many texels a side a level has, and where it starts in its skin
def side(+l: U32) -> U32: U32.shrn(256, U32.to_nat(l))

def start(+l: U32) -> U32: (87381 - U32.shrn(87381, U32.to_nat((l * 2 : U32))) : U32)

def base(+skin: U32) -> U32: (Layout.skins() + skin * stride() : U32)

def card_at(+skin: U32) -> U32: (base(skin) + 87381 : U32)

# the first word of a skin's level
def begin(+skin: U32, +l: U32) -> U32: (base(skin) + start(l) : U32)

# the word of a level's texel i along u and j along v, which go around, by
# where it begins and its side, or by the skin and the level
def texel(+from: U32, +n: U32, +i: U32, +j: U32) -> U32:
  (from + (j .&. (n - 1)) * n + (i .&. (n - 1)) : U32)

def texel_of(+skin: U32, +l: U32, +i: U32, +j: U32) -> U32: texel(begin(skin, l), side(l), i, j)

# the level whose texels are as wide as a pixel that spans so many of the finest
def level(+wide: F32) -> U32:
  U32.min(U32.from_nat(U32.log2(F32.to_u32((F32.max(wide, 1.0) * 1.41421 : F32)))), 8)

def height(+word: U32) -> F32: (U32.to_f32((word / 16777216 : U32)) * 0.003921569 : F32)

def colour(+word: U32) -> U32: (word .&. 16777215 : U32)

# ---------- the card ----------
# What a skin is all over: how deep its relief goes and what it mirrors seen
# straight on, in 1024ths; how tight its glint is, a power of two; how round its
# edges are, in 128ths of a block; how much light comes through it where it is
# thin, in fifteenths. Whether a tile is one block or
# two, and how it is laid: as it stands (0), its pieces taken by whole bricks
# (1), from anywhere along u (2), or from anywhere in it (3). And what
# the climate's green colours of it: nothing, all, or what stands over 0.6.
def card(+depth: U32, +gloss: U32, +tight: U32, +round: U32, +glow: U32, +small: U32, +laid: U32, +green: U32) -> U32:
  (depth + gloss * 256 + tight * 65536 + round * 524288 + small * 8388608 + glow * 16777216 + laid * 268435456 + green * 1073741824 : U32)

def depth(+c: U32) -> F32: (U32.to_f32((c % 256 : U32)) * 0.0009765625 : F32)
def gloss(+c: U32) -> F32: (U32.to_f32((c / 256 % 256 : U32)) * 0.0009765625 : F32)
def tight(+c: U32) -> F32: U32.to_f32(U32.shln(1, U32.to_nat((c / 65536 % 8 : U32))))
def round(+c: U32) -> F32: (U32.to_f32((c / 524288 % 16 : U32)) * 0.0078125 : F32)
def small(+c: U32) -> Bool: Util.on(c, 8388608)
def glow(+c: U32) -> F32: (U32.to_f32((c / 16777216 % 16 : U32)) * 0.06666667 : F32)
def laid(+c: U32) -> U32: (c / 268435456 % 4 : U32)
def green(+c: U32) -> U32: (c / 1073741824 : U32)

# a grey, 128 the whole of it, in the climate's green
def tinged(+rgb: U32, +green: U32) -> U32:
  Util.rgb(Util.scale((rgb / 65536 : U32), (U32.to_f32((green / 65536 : U32)) * 0.0078125 : F32)), Util.scale((rgb / 256 % 256 : U32), (U32.to_f32((green / 256 % 256 : U32)) * 0.0078125 : F32)),
    Util.scale((rgb % 256 : U32), (U32.to_f32((green % 256 : U32)) * 0.0078125 : F32)))

# whether the climate's green colours what stands this high
def leafy(+c: U32, +high: F32) -> Bool:
  U32.is_eq(green(c), 1) || (U32.is_eq(green(c), 2) && (high >= 0.6 : F32))

# a skin's colour with the climate's green in it, where its card says so
def greened(+rgb: U32, +card: U32, +high: F32, +green: U32) -> U32:
  Bool.pick(U32, leafy(card, high), tinged(rgb, green), rgb)

# The skin of a block's face, by the block's type and how much the face looks
# up, 1, 0 or -1. The types: 0 grass, 1 dirt, 2 stone, 3 sand, 4 wood, 5 leaves,
# 6 brick, 7 snow, 8 water, 9 the torch, 10 sandstone, 11 cactus, 12 ice, 13
# red rock, 14 coal and 15 diamond, in stone. A type's skin has its number, and
# water's and the torch's, which have none, are the clear ice's two
# (src/glass.bend); after them come the tops unlike their sides, 16 grass's, 17
# wood's, 18 snow's, 19 sandstone's, 20 cactus's, 21 red rock's and 22 sand's.
# Under its grass a block is dirt.
def of(+what: U32, +up: F32) -> U32:
  +top = Util.nibble16(805466113, 6312960, what)
  Bool.pick(U32, F32.is_eq(up, 0.0) || U32.is_eq(top, 0), what, Bool.pick(U32, U32.is_eq(what, 0) && (up < 0.0 : F32), 1, (15 + top : U32)))

# ---------- no two alike ----------
# A tile laid over and over shows its grid from afar. So a noise of some four
# blocks cuts every face in pieces, and each reads the tile from a place of its
# own; two meet where the relief of one stands over the other's, as stones do.
# A wider one stains the ground lighter and darker, warmer and colder. Both are
# asked at a point of the world that moves along every face, and come around
# every 256 blocks.
def cell(+p: F32, +mask: U32) -> Noise.Place:
  +i = F32.to_u32(p)
  Noise.Place{(i .&. mask : U32), ((i + 1) .&. mask : U32), (p - U32.to_f32(i) : F32)}

def wide(+p: F32, +q: F32, +mask: U32, +seed: U32) -> F32: Noise.value_in(cell(p, mask), cell(q, mask), seed)

# where piece k's tile starts along an axis of it, in tiles: one of n places
def moved(+h: U32, +n: F32) -> F32: (F32.floor((Noise.low(h) * n : F32)) / n : F32)

def along_u(+laid: U32) -> F32: Bool.pick(F32, (laid > 1 : U32), 256.0, Bool.pick(F32, (laid > 0 : U32), 3.0, 1.0))
def along_v(+laid: U32) -> F32: Bool.pick(F32, U32.is_eq(laid, 3), 256.0, Bool.pick(F32, U32.is_eq(laid, 1), 4.0, 1.0))

# ---------- a pixel's read ----------
# Where a face is seen: (u, v) the point on it in blocks, v up a side; (du, dv)
# the ray along it, cosine how squarely it meets it and t how far from the eye;
# (lu, lv) the light along it and ndl how squarely that falls; (p, q) the
# world's point for the wide noises; how many texels a pixel spans; and which
# of the world's planes the face lies in.
type Spot is Data:
  Spot{u: F32, v: F32, du: F32, dv: F32, cosine: F32, t: F32, lu: F32, lv: F32, ndl: F32, p: F32, q: F32, grain: F32, plane: U32}

# The same with the skin turned and mirrored on its block, one way of eight by
# the hash h: the rings of a log's end would show the same crack in every log.
def turned(on: Bool, +h: U32, +s: Spot) -> Spot:
  match on:
    case False{}:
      s
    case True{}:
      Spot{+u, +v, +du, +dv, cosine, t, +lu, +lv, ndl, p, q, grain, plane} = s
      +x = Util.on(h, 1)
      +i = Bool.pick(F32, Util.on(h, 2), 1.0, (0.0 - 1.0 : F32))
      +j = Bool.pick(F32, Util.on(h, 4), 1.0, (0.0 - 1.0 : F32))
      Spot{(1024.0 + i * Bool.pick(F32, x, u, v) : F32), (1024.0 + j * Bool.pick(F32, x, v, u) : F32), (i * Bool.pick(F32, x, du, dv) : F32), (j * Bool.pick(F32, x, dv, du) : F32), cosine, t,
        (i * Bool.pick(F32, x, lu, lv) : F32), (j * Bool.pick(F32, x, lv, lu) : F32), ndl, p, q, grain, plane}

# What is seen there: the colour, the relief's height and its slopes along u
# and v, how much of the light the relief itself lets by, and the card.
type Seen is Data:
  Seen{rgb: U32, high: F32, su: F32, sv: F32, sun: F32, card: U32}

# its slopes along the face, of a skin that was turned on its block
def righted(on: Bool, +h: U32, r: Array<U32> & Seen) -> Array<U32> & Seen:
  match on:
    case False{}:
      r
    case True{}:
      (w, s) = r
      Seen{rgb, high, +su, +sv, sun, card} = s
      +x = Util.on(h, 1)
      +a = Bool.pick(F32, Util.on(h, 2), su, (0.0 - su : F32))
      +b = Bool.pick(F32, Util.on(h, 4), sv, (0.0 - sv : F32))
      (w, Seen{rgb, high, Bool.pick(F32, x, a, b), Bool.pick(F32, x, b, a), sun, card})

# how near a face must be for the ray to go down into its relief, 0 to 1
def nearness(+t: F32) -> F32: F32.clamp(((14.0 - t) * 0.16666667 : F32), 0.0, 1.0)

# a level as a pixel reads it: where it starts, its side, its texels a block,
# and how deep its relief is drawn there, in those
type Level is Data:
  Level{from: U32, side: U32, scale: F32, deep: F32}

# a place on a level, in texels
type At is Data:
  At{u: F32, v: F32}

def word_of(l: Level, +u: F32, +v: F32) -> U32:
  Level{from, +side, scale, deep} = l
  texel(from, side, F32.to_u32(u), F32.to_u32(v))

# the four texels around a place, which lies between their middles
def corners(w: Array<U32>, +from: U32, +side: U32, +u: F32, +v: F32) -> Array<U32> & Util.Four:
  +i = F32.to_u32((u - 0.5 : F32))
  +j = F32.to_u32((v - 0.5 : F32))
  Util.fours(w, texel(from, side, i, j), texel(from, side, (i + 1 : U32), j), texel(from, side, i, (j + 1 : U32)), texel(from, side, (i + 1 : U32), (j + 1 : U32)))

# how far along an axis from the lower middle
def part(+x: F32) -> F32: Util.fracf((x - 0.5 : F32))

# the relief between them
def between_fin(+fu: F32, +fv: F32, r: Array<U32> & Util.Four) -> Array<U32> & F32:
  (w, f) = r
  Util.Four{a, b, c, d} = f
  (w, Util.across(height(a), height(b), height(c), height(d), fu, fv))

def between(w: Array<U32>, l: Level, +u: F32, +v: F32) -> Array<U32> & F32:
  Level{from, side, scale, deep} = l
  between_fin(part(u), part(v), corners(w, from, side, u, v))

# ---------- the relief's own shadow ----------
# what is left of the light past a stone of this height where its way is at h
def past(+left: F32, +stone: F32, +h: F32) -> F32:
  F32.min(left, (1.0 - F32.clamp(((stone - h) * 6.0 : F32), 0.0, 1.0) : F32))

# the way to the light out of the relief, n steps of (su, sv) up by up
def lit(n: Nat, +l: Level, +u: F32, +v: F32, +h: F32, +su: F32, +sv: F32, +up: F32, +left: F32, r: Array<U32> & F32) -> Array<U32> & F32:
  match n:
    case 0n:
      (w, stone) = r
      (w, past(left, stone, h))
    case 1n+k:
      (w, stone) = r
      +nu = (u + su : F32)
      +nv = (v + sv : F32)
      lit(k, l, nu, nv, (h + up : F32), su, sv, up, past(left, stone, h), between(w, l, nu, nv))

def lit_from(+l: Level, +u: F32, +v: F32, +h: F32, +su: F32, +sv: F32, +up: F32, w: Array<U32>) -> Array<U32> & F32:
  lit(5n, l, (u + su : F32), (v + sv : F32), (h + up : F32), su, sv, up, 1.0, between(w, l, (u + su : F32), (v + sv : F32)))

def lit_if(go: Bool, w: Array<U32>, +l: Level, +s: Spot, +u: F32, +v: F32, +h: F32) -> Array<U32> & F32:
  match go:
    case False{}:
      (w, 1.0)
    case True{}:
      Level{from, side, scale, deep} = l
      Spot{pu, pv, du, dv, cosine, t, lu, lv, ndl, p, q, grain, plane} = s
      +up = ((1.0 - h) * 0.16666667 : F32)
      +k = (up * deep / F32.max(ndl, 0.15) : F32)
      lit_from(l, u, v, h, (lu * k : F32), (lv * k : F32), up, w)

# ---------- the four texels around it ----------
# What the read of a piece needs: the card, the level, the spot, and the stain
# the world's place gives it, how light and how warm.
type Read is Data:
  Read{card: U32, l: Level, s: Spot, tone: F32, warm: F32}

def stained(+c: U32, +k: F32, +warm: F32) -> U32:
  Util.rgb(Util.scale((c / 65536 : U32), (k * (1.0 + warm) : F32)), Util.scale((c / 256 % 256 : U32), k), Util.scale((c % 256 : U32), (k * (1.0 - warm) : F32)))

def seen_fin(+rgb: U32, +high: F32, +su: F32, +sv: F32, +card: U32, r: Array<U32> & F32) -> Array<U32> & Seen:
  (w, sun) = r
  (w, Seen{rgb, high, su, sv, sun, card})

def blend(k: Read, +u: F32, +v: F32, r: Array<U32> & Util.Four) -> Array<U32> & Seen:
  Read{+card, +l, +s, tone, warm} = k
  Level{from, side, +scale, deep} = l
  Spot{pu, pv, du, dv, cosine, t, lu, lv, +ndl, p, q, grain, plane} = s
  (w, f) = r
  Util.Four{+a, +b, +c, +d} = f
  +fu = part(u)
  +fv = part(v)
  +ha = height(a)
  +hb = height(b)
  +hc = height(c)
  +hd = height(d)
  +high = Util.across(ha, hb, hc, hd, fu, fv)
  +rate = (scale * depth(card) : F32)
  seen_fin(stained(Util.mix(Util.mix(colour(a), colour(b), fu), Util.mix(colour(c), colour(d), fu), fv), tone, warm), high,
    (Util.rise(ha, hb, hc, hd, fv) * rate : F32), (Util.rise(ha, hc, hb, hd, fu) * rate : F32), card,
    lit_if((deep > 0.0 : F32) && (ndl > 0.0 : F32), w, l, s, u, v, high))

# A side with a fringe (green 2) is read in its own block alone: under its foot
# hangs the next one's, and at its top the texel over is not read, its foot.
# foot is where the block begins along v, in texels.
def inside(+card: U32, +scale: F32, +foot: F32, +v: F32) -> F32:
  Bool.pick(F32, U32.is_eq(green(card), 2), F32.max(F32.min(v, (foot + scale - 0.52 : F32)), (foot + 0.5 : F32)), v)

def around(+k: Read, +foot: F32, r: Array<U32> & At) -> Array<U32> & Seen:
  Read{card, Level{from, side, scale, deep}, s, tone, warm} = k
  (w, at) = r
  At{+u, +to} = at
  +v = inside(card, scale, foot, to)
  blend(k, u, v, corners(w, from, side, u, v))

# ---------- the ray in the relief ----------
# Down from the face a step of (su, sv) at a time, z from 1 to 0, until the
# relief stands over the ray: there, or where the last step crossed it. before
# is how far over the relief the ray was a step ago.
def down(n: Nat, done: Bool, +l: Level, +u: F32, +v: F32, +z: F32, +su: F32, +sv: F32, +before: F32, r: Array<U32> & F32) -> Array<U32> & At:
  match n:
    case 0n:
      (w, high) = r
      (w, At{u, v})
    case 1n+k:
      match done:
        case True{}:
          (w, high) = r
          (w, At{u, v})
        case False{}:
          (w, high) = r
          +gap = (z - high : F32)
          +met = (gap <= 0.0 : F32)
          +go = Bool.pick(F32, met, (0.0 - gap / F32.min((gap - before : F32), (0.0 - 0.0001 : F32)) : F32), 1.0)
          +nu = (u + su * go : F32)
          +nv = (v + sv * go : F32)
          down(k, met, l, nu, nv, (z - 0.083333336 : F32), su, sv, gap, between(w, l, nu, nv))

def down_if(go: Bool, w: Array<U32>, +l: Level, +s: Spot, +u: F32, +v: F32) -> Array<U32> & At:
  match go:
    case False{}:
      (w, At{u, v})
    case True{}:
      Level{from, side, scale, deep} = l
      Spot{pu, pv, du, dv, cosine, t, lu, lv, ndl, p, q, grain, plane} = s
      +k = (deep * 0.083333336 / F32.max(cosine, 0.2) : F32)
      down(13n, False{}, l, u, v, 1.0, (du * k : F32), (dv * k : F32), 0.0, between(w, l, u, v))

# the piece whose relief stands higher here, the more surely the deeper in it
def chosen(+k: Read, +lean: F32, +au: F32, +av: F32, +bu: F32, +bv: F32, r: Array<U32> & Util.Four) -> Array<U32> & Seen:
  Read{card, +l, s, tone, warm} = k
  Level{from, side, +scale, deep} = l
  (w, f) = r
  Util.Four{a, b, c, d} = f
  +first = ((lean + (height(b) - height(a)) * 1.5 : F32) <= 0.0 : F32)
  +v = Bool.pick(F32, first, av, bv)
  around(k, (F32.floor((v / scale : F32)) * scale : F32), down_if((deep > 0.0 : F32), w, l, s, Bool.pick(F32, first, au, bu), v))

def pieced(+card: U32, +l: Level, +s: Spot, w: Array<U32>) -> Array<U32> & Seen:
  Level{from, +side, +scale, deep} = l
  Spot{+u, +v, du, dv, cosine, t, lu, lv, ndl, +p, +q, grain, plane} = s
  +k = wide((p * 0.25 : F32), (q * 0.25 : F32), 63, 901)
  +far = wide((p * 0.0625 : F32), (q * 0.0625 : F32), 15, 77)
  +i = F32.to_u32((k * 8.0 : F32))
  +ga = Util.hash(i, plane, 31)
  +gb = Util.hash((i + 1 : U32), plane, 31)
  +n = U32.to_f32(side)
  +nu = along_u(laid(card))
  +nv = along_v(laid(card))
  +au = ((moved(ga, nu) + 1.0) * n + u * scale : F32)
  +av = ((moved((ga / 65536 : U32), nv) + 1.0) * n + v * scale : F32)
  +bu = ((moved(gb, nu) + 1.0) * n + u * scale : F32)
  +bv = ((moved((gb / 65536 : U32), nv) + 1.0) * n + v * scale : F32)
  +pa = word_of(l, au, av)
  +pb = word_of(l, bu, bv)
  chosen(Read{card, l, s, (1.0 + 0.16 * (k - 0.5) + 0.36 * (far - 0.5) : F32), (0.1 * (far - 0.5) - 0.06 * (k - 0.5) : F32)},
    ((k * 8.0 - U32.to_f32(i) - 0.5) * 4.0 : F32), au, av, bu, bv, Util.fours(w, pa, pb, pb, pb))

# the same, but by the place: two levels meet in a scatter of their texels, or
# a line between sharp and soft would walk the ground before the eye
def scattered(+wide: F32, +texels: F32, +u: F32, +v: F32) -> U32:
  +cells = (texels / U32.to_f32(U32.shln(1, U32.log2(F32.to_u32(F32.max(wide, 1.0))))) : F32)
  level((wide * (0.85 + 0.7 * Noise.low(Util.hash(F32.to_u32((u * cells : F32)), F32.to_u32((v * cells : F32)), 5))) : F32))

# With no relief the card says it is as deep as nothing. A side with a fringe
# is read no coarser than it has one.
def leveled(+relief: Bool, +skin: U32, +s: Spot, r: Array<U32> & U32) -> Array<U32> & Seen:
  Spot{+u, +v, du, dv, +cosine, +t, lu, lv, ndl, p, q, +grain, plane} = s
  (w, +whole) = r
  +card = Bool.pick(U32, relief, whole, (whole .&. 4294967040 : U32))
  +texels = Bool.pick(F32, small(card), 256.0, 128.0)
  +l = U32.min(scattered((t * grain * texels * 0.0078125 / F32.sqrt(F32.max(cosine, 0.05)) : F32), texels, u, v), Bool.pick(U32, U32.is_eq(green(card), 2), 5, 8))
  +scale = (texels * U32.to_f32(side(l)) * 0.00390625 : F32)
  pieced(card, Level{begin(skin, l), side(l), scale, (depth(card) * nearness(t) * scale : F32)}, s, w)

# a skin with no relief: this texel of it, flat
def flat(card: U32, r: Array<U32> & U32) -> Array<U32> & Seen:
  (w, +word) = r
  (w, Seen{colour(word), height(word), 0.0, 0.0, 1.0, card})

# its one colour, all its texels' mean
def plain_fin(+skin: U32, r: Array<U32> & U32) -> Array<U32> & Seen:
  (w, card) = r
  flat(card, Array.get(U32, w, begin(skin, 8)))

def plain(w: Array<U32>, +skin: U32) -> Array<U32> & Seen: plain_fin(skin, Array.get(U32, w, card_at(skin)))

# a face of this skin as the eye sees it, its relief too, or its one colour
def look(w: Array<U32>, on: Bool, +relief: Bool, +skin: U32, +s: Spot) -> Array<U32> & Seen:
  match on:
    case True{}:
      leveled(relief, skin, s, Array.get(U32, w, card_at(skin)))
    case False{}:
      plain(w, skin)

# the same in the water's mirror: the nearest texel of a coarser level
def glimpsed(+skin: U32, +u: F32, +v: F32, +t: F32, +grain: F32, r: Array<U32> & U32) -> Array<U32> & Seen:
  (w, +card) = r
  +l = U32.min(U32.from_nat(U32.log2(F32.to_u32(F32.max((t * grain * 4.0 : F32), 1.0)))), 8)
  +k = (U32.to_f32(side(l)) * Bool.pick(F32, small(card), 1.0, 0.5) : F32)
  flat(card, Array.get(U32, w, texel_of(skin, l, F32.to_u32((u * k : F32)), F32.to_u32((v * k : F32)))))

def glimpse(w: Array<U32>, on: Bool, +skin: U32, +u: F32, +v: F32, +t: F32, +grain: F32) -> Array<U32> & Seen:
  match on:
    case True{}:
      glimpsed(skin, u, v, t, grain, Array.get(U32, w, card_at(skin)))
    case False{}:
      plain(w, skin)

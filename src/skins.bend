import Base
import ./util.bend as Util
import ./skin.bend as Skin
import ./brick.bend as Brick
import ./ice.bend as Ice
import ./plant.bend as Plant
import ./rock.bend as Rock
import ./soil.bend as Soil
import ./world.bend as World
import ./meadow.bend as Meadow
import ./hud.bend as Hud

# THE SKINS' MAKING: each skin is drawn in its place in the world's array
# (src/skin.bend), one after another: a fork on the host would bring every
# frame's image home from a page's GPU.

# a skin as it is drawn: its word at (u, v), 0 to 1 over the tile
def Drawn() -> Type: @+u: F32 -> @+v: F32 -> U32

def draw(~skin: Drawn(), n: Nat, +at: U32, w: Array<U32>, +k: U32) -> Array<U32>:
  match n:
    case 0n:
      w
    case 1n+m:
      draw(~skin, m, at, Array.set(U32, w, (at + k : U32), skin(((U32.to_f32((k % 256 : U32)) + 0.5) * 0.00390625 : F32), ((U32.to_f32((k / 256 : U32)) + 0.5) * 0.00390625 : F32))), (k + 1 : U32))

# ---------- the halved levels ----------
# A texel of a level is the mean of the four under it. Where a height of `cut`
# parts two things, turf over earth or a leaf over nothing, it is the mean of
# the more of them alone, the n of the four on the side `most`.
def kept(+x: U32, +cut: U32, +most: Bool) -> U32:
  Bool.pick(U32, Bool.pick(Bool, most, (x / 16777216 >= cut : U32), (x / 16777216 < cut : U32)), x, 0)

def mean(a: U32, b: U32, c: U32, d: U32, +n: U32, +part: U32) -> U32:
  ((a / part % 256 + b / part % 256 + c / part % 256 + d / part % 256 + n / 2) / n * part : U32)

def means(+a: U32, +b: U32, +c: U32, +d: U32, +n: U32) -> U32:
  (mean(a, b, c, d, n, 16777216) + mean(a, b, c, d, n, 65536) + mean(a, b, c, d, n, 256) + mean(a, b, c, d, n, 1) : U32)

def over(+x: U32, +cut: U32) -> U32: Bool.pick(U32, (x / 16777216 >= cut : U32), 1, 0)

def parted(+cut: U32, f: Util.Four) -> U32:
  Util.Four{+a, +b, +c, +d} = f
  +up = (over(a, cut) + over(b, cut) + over(c, cut) + over(d, cut) : U32)
  +most = (up >= 2 : U32)
  means(kept(a, cut, most), kept(b, cut, most), kept(c, cut, most), kept(d, cut, most), Bool.pick(U32, most, up, (4 - up : U32)))

# The colour has a cut of its own, a leaf's none: what a canopy's gaps hold, the
# dark between leaves, stays in its mean, or a tree would pale with distance.
def halved(+cut: U32, +tint: U32, +f: Util.Four) -> U32:
  ((parted(cut, f) .&. 4278190080) + Skin.colour(parted(tint, f)) : U32)

def halve_put(+to: U32, +cut: U32, +tint: U32, r: Array<U32> & Util.Four) -> Array<U32>:
  (w, f) = r
  Array.set(U32, w, to, halved(cut, tint, f))

# the kth texel and the n after it of the level l, a side of s, of the skin at
# `at`
def halve(n: Nat, +at: U32, +l: U32, +s: U32, +cut: U32, +tint: U32, w: Array<U32>, +k: U32) -> Array<U32>:
  match n:
    case 0n:
      w
    case 1n+m:
      +under = (at + Skin.start((l - 1 : U32)) + k / s * s * 4 + k % s * 2 : U32)
      halve(m, at, l, s, cut, tint, halve_put((at + Skin.start(l) + k : U32), cut, tint, Util.four(w, under, (under + s * 2 : U32))), (k + 1 : U32))

def halves(n: Nat, +at: U32, +cut: U32, +tint: U32, w: Array<U32>, +l: U32) -> Array<U32>:
  match n:
    case 0n:
      w
    case 1n+k:
      halves(k, at, cut, tint, halve(U32.to_nat((Skin.side(l) * Skin.side(l) : U32)), at, l, Skin.side(l), cut, tint, w, 0), (l + 1 : U32))

def made(~design: Drawn(), +skin: U32, +cut: U32, +card: U32, w: Array<U32>) -> Array<U32>:
  +at = Skin.base(skin)
  Array.set(U32, halves(8n, at, cut, Bool.pick(U32, U32.is_eq(Skin.green(card), 1), 0, cut), draw(~design, 65536n, at, w, 0), 1), Skin.card_at(skin), card)

# ---------- the skins ----------
# each in its place (Skin.of), with its card
def load(w: Array<U32>) -> Array<U32>:
  w = made(~Soil.grass_side, 0, 153, Skin.card(102, 31, 0, 4, 0, 0, 2, 2), w)
  w = made(~Soil.dirt, 1, 0, Skin.card(72, 31, 0, 6, 0, 0, 3, 0), w)
  w = made(~Rock.stone, 2, 0, Skin.card(77, 41, 1, 5, 0, 0, 3, 0), w)
  w = made(~Soil.sand_side, 3, 0, Skin.card(51, 31, 0, 6, 0, 0, 2, 0), w)
  w = made(~Plant.bark, 4, 0, Skin.card(74, 31, 0, 3, 0, 0, 2, 0), w)
  w = made(~Plant.leaves, 5, 56, Skin.card(36, 36, 2, 0, 6, 0, 0, 1), w)
  w = made(~Brick.brick, 6, 0, Skin.card(61, 41, 1, 1, 0, 0, 1, 0), w)
  w = made(~Soil.snow_side, 7, 0, Skin.card(102, 31, 0, 10, 5, 0, 2, 0), w)
  w = made(~Ice.deep, 8, 0, 0, w)
  w = made(~Ice.surface, 9, 0, 0, w)
  w = made(~Rock.sandstone, 10, 0, Skin.card(61, 31, 0, 5, 0, 0, 2, 0), w)
  w = made(~Plant.cactus, 11, 0, Skin.card(82, 51, 5, 6, 2, 1, 0, 0), w)
  w = made(~Ice.packed, 12, 0, Skin.card(46, 61, 6, 4, 8, 0, 3, 0), w)
  w = made(~Rock.redrock, 13, 0, Skin.card(82, 31, 0, 5, 0, 0, 2, 0), w)
  w = made(~Rock.coal, 14, 0, Skin.card(77, 41, 1, 5, 0, 0, 3, 0), w)
  w = made(~Rock.diamond, 15, 0, Skin.card(77, 41, 1, 5, 0, 0, 3, 0), w)
  w = made(~Soil.turf, 16, 0, Skin.card(36, 31, 1, 6, 4, 0, 3, 1), w)
  w = made(~Plant.log, 17, 0, Skin.card(41, 31, 1, 3, 0, 1, 0, 0), w)
  w = made(~Soil.snow, 18, 0, Skin.card(133, 31, 0, 10, 5, 0, 3, 0), w)
  w = made(~Rock.sandstone_top, 19, 0, Skin.card(61, 31, 0, 5, 0, 0, 3, 0), w)
  w = made(~Plant.cactus_top, 20, 0, Skin.card(72, 51, 5, 6, 2, 1, 0, 0), w)
  w = made(~Rock.redrock_top, 21, 0, Skin.card(72, 31, 0, 5, 0, 0, 3, 0), w)
  w = made(~Soil.sand, 22, 0, Skin.card(51, 31, 0, 6, 0, 0, 3, 0), w)
  w

# the world with the skins laid in its array
def clad(w: World.World) -> World.World:
  World.W{ring, meta} = w
  World.W{load(ring), meta}

# ---------- the hotbar's pictures ----------
# A type's side as the hotbar shows it, 16 dots by 16 from the level of as many
# texels a block, with a mild climate's green: the sixteen pictures are one
# tree, four levels of it a picture, and the two over them say which.

# the even bits of k side by side
def even(+k: U32) -> U32: ((k .&. 1) + (k / 2 .&. 2) + (k / 4 .&. 4) + (k / 8 .&. 8) : U32)

# the word of the dot k of them all, from the tile's second block, where the
# coal shows; a cactus's tile is one block
def dot_at(+k: U32) -> U32:
  +l = Bool.pick(U32, U32.is_eq((k / 256 : U32), 11), 4, 3)
  Skin.texel_of((k / 256 : U32), l, (even(k) + 16 : U32), (15 - even((k / 2 : U32)) : U32))

def dot(+word: U32, +what: U32, +green: U32) -> U32:
  Bool.pick(U32, U32.is_eq(what, 5) || (U32.is_eq(what, 0) && (Skin.height(word) >= 0.6 : F32)), Skin.tinged(Skin.colour(word), green), Skin.colour(word))

def dots(n: Nat, +k: U32, ds: List<&2, Hud.Art>, r: Array<U32> & U32) -> Array<U32> & List<&2, Hud.Art>:
  match n:
    case 0n:
      (w, word) = r
      (w, ds)
    case 1n+m:
      (w, word) = r
      dots(m, (k - 1 : U32), Con{Hud.Dot{dot(word, (k / 256 : U32), Meadow.temperate())}, ds}, Array.get(U32, w, dot_at((k - 1 : U32))))

# every four of them one
def quads(ds: List<&2, Hud.Art>) -> List<&2, Hud.Art>:
  match ds:
    case Con{a, Con{b, Con{c, Con{d, rest}}}}:
      Con{Hud.Arts{a, b, c, d}, quads(rest)}
    case rest:
      Nil{}

def whole(ds: List<&2, Hud.Art>) -> Hud.Art:
  match ds:
    case Con{a, rest}:
      a
    case Nil{}:
      Hud.Dot{0}

def pictures_fin(meta: World.Meta, r: Array<U32> & List<&2, Hud.Art>) -> World.World & Hud.Art:
  (w, ds) = r
  (World.W{w, meta}, whole(quads(quads(quads(quads(quads(quads(ds))))))))

def pictures(w: World.World) -> World.World & Hud.Art:
  World.W{ring, meta} = w
  pictures_fin(meta, dots(4096n, 4095, Nil{}, Array.get(U32, ring, dot_at(4095))))

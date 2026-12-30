import Base
import ./util.bend as Util
import ./shafts.bend as Shafts
import ./render.bend as Render
import ./rain.bend as Rain

# THE SCREEN: the frame's pixels while they are drawn, words of the world's
# array past the light's plane, so that the lane that draws a pixel and the
# tile of the image that shows it are apart, and what one lane found, a
# corner's shafts, reaches the pixels of others.
#
# The GPU runs its lanes 32 at a time, and the 32 wait for the slowest at
# every loop and take every branch any of them takes. A lane that drew a
# tile of its own ran beside tiles up to sixty pixels away; here the 32 draw
# the 32 pixels of a block of 8x4, whose rays meet the same things. A
# SIMD group done with a block takes the next one, whatever the last one
# cost, so none ends more than a block after the others.

# A grid of blocks of 8x4 words, `wide` of them across and `high` down, its
# rows one after another from the word `at`. The 32 words before it count,
# for each place in a block, the blocks taken there.
type Grid is Data:
  Grid{at: U32, wide: U32, high: U32}

# past the camera's words (Render.cam_put)
def pixels(+rw: U32, +rh: U32) -> Grid:
  Grid{606272, ((rw + 7) / 8 : U32), ((rh + 3) / 4 : U32)}

# The other two grids stand past the pixels' and a row of blocks more, which
# no lane writes and the image's last tiles of 8x8 may reach: a word a pixel
# of its air (Shafts.air), and the corners of the pixels' tiles of 4x4, one
# more than the tiles across and down.
def airs(g: Grid) -> Grid:
  Grid{+at, +wide, +high} = g
  Grid{(at + wide * (high + 1) * 32 : U32), wide, high}

def corners(g: Grid) -> Grid:
  Grid{+at, +wide, +high} = g
  Grid{(at + wide * (high + 1) * 64 + 32 : U32), (wide / 4 + 1 : U32), ((high + 1) / 4 + 1 : U32)}

def past(g: Grid) -> U32:
  Grid{at, wide, high} = g
  (at + wide * high * 32 : U32)

def place(g: Grid, +x: U32, +y: U32) -> U32:
  Grid{at, wide, high} = g
  (at + y * wide * 8 + x : U32)

def untaken(n: Nat, +at: U32, w: Array<U32>) -> Array<U32>:
  match n:
    case 0n:
      w
    case 1n+m:
      untaken(m, (at + 1 : U32), Array.set(U32, w, at, 0))

# a frame's grids, none of their blocks taken
def fresh(+rw: U32, +rh: U32, w: Array<U32>) -> Array<U32>:
  +g = pixels(rw, rh)
  untaken(32n, (place(g, 0, 0) - 32 : U32), untaken(32n, (place(corners(g), 0, 0) - 32 : U32), w))

# the depth of the world's array that holds a render's grids too: 2^21
# words to 735x462, 2^22 to 1470x924
def room(+rw: U32, +rh: U32) -> Nat:
  U32.to_nat(Util.levels(11n, 1048576, past(corners(pixels(rw, rh))), 20))

# ---------- the lanes' work ----------

# finds what the word (x, y) of the grid g holds, in the array
def Draw() -> Type:
  @+cam: Render.Cam -> @+g: Grid -> @+x: U32 -> @+y: U32 -> Array<U32> -> Array<U32> & U32

def corner(+cam: Render.Cam, +g: Grid, +x: U32, +y: U32, w: Array<U32>) -> Array<U32> & U32:
  Render.corner(cam, w, (x * 4 : U32), (y * 4 : U32))

def pixel(+cam: Render.Cam, +g: Grid, +x: U32, +y: U32, w: Array<U32>) -> Array<U32> & U32:
  Render.shade_px(cam, w, x, y, place(airs(g), x, y))

# the game's own, whose looks the compiler knows: a program for a wet world
# and one for a dry one (Render.rainy)
def wet(+cam: Render.Cam, +g: Grid, +x: U32, +y: U32, w: Array<U32>) -> Array<U32> & U32:
  pixel(Render.plain(0, cam), g, x, y, w)

def dry(+cam: Render.Cam, +g: Grid, +x: U32, +y: U32, w: Array<U32>) -> Array<U32> & U32:
  pixel(Render.plain(Render.rainy(), cam), g, x, y, w)

def kept(+at: U32, r: Array<U32> & U32) -> Array<U32>:
  (w, c) = r
  Array.set(U32, w, at, c)

def taken(~draw: Draw(), on: Bool, +cam: Render.Cam, +g: Grid, +gx: U32, +gy: U32, w: Array<U32>) -> Array<U32>:
  match on:
    case False{}:
      w
    case True{}:
      kept(place(g, gx, gy), draw(cam, g, gx, gy, w))

# The word (x, y) of the block r found next, and of each it takes after.
# Lanes of one place never get one block twice, and what a word holds does
# not know which lane drew it, so the frame is the same whoever comes first.
def take(~draw: Draw(), n: Nat, go: Bool, +cam: Render.Cam, +g: Grid, +wide: U32, +all: U32, +x: U32, +y: U32, +next: U32, r: Array<U32> & U32) -> Array<U32>:
  match n:
    case 0n:
      (w, b) = r
      w
    case 1n+m:
      match go:
        case False{}:
          (w, b) = r
          w
        case True{}:
          (w, +b) = r
          +on = (b < all : U32)
          take(~draw, m, on, cam, g, wide, all, x, y, next,
            Array.atomic.add(taken(~draw, on, cam, g, (b % wide * 8 + x : U32), (b / wide * 4 + y : U32), w), next, 1))

# the lane i of the frame's: its group in the low seven bits, its place there
# in the rest, 32 to a SIMD group, each with a word of the block they draw
def lane(~draw: Draw(), +cam: Render.Cam, +g: Grid, w: Array<U32>, +i: U32) -> Array<U32>:
  Grid{+at, +wide, +high} = g
  +all = (wide * high : U32)
  +place = (i / 128 % 32 : U32)
  +next = (at - 32 + place : U32)
  take(~draw, U32.to_nat(all), True{}, cam, g, wide, all, (place % 8 : U32), (place / 8 : U32), next, Array.atomic.add(w, next, 1))

# ---------- the image's tile, straight-line ----------
# 8x8 pixels of the grid g, each read back with its air, lit by the
# frame's haze, whose shafts it weighs from its tile's corners b by its
# place, and under the tile's drops d of rain; a 2x2 of one colour is one Pix.
type Sheet is Data:
  Sheet{g: Grid, cam: Render.Cam, haze: Shafts.Haze, b: Util.Four, d: Rain.Drops}

def lit_fin(+s: Sheet, +x: U32, +y: U32, +c: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  Sheet{g, cam, haze, b, +d} = s
  (w, +air) = r
  (w, Render.drops_over(Rain.some(d), cam, d, x, y, air, Shafts.over(haze, Shafts.profile(b, (x % 4 : U32), (y % 4 : U32)), air, c)))

def lit_air(+s: Sheet, +x: U32, +y: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  Sheet{g, cam, haze, b, d} = s
  (w, c) = r
  lit_fin(s, x, y, c, Array.get(U32, w, place(airs(g), x, y)))

def lit(+s: Sheet, +x: U32, +y: U32, w: Array<U32>) -> Array<U32> & U32:
  Sheet{g, cam, haze, b, d} = s
  lit_air(s, x, y, Array.get(U32, w, place(g, x, y)))

def one4(same: Bool, +k0: U32, +k1: U32, +k2: U32, +k3: U32) -> Image:
  match same:
    case True{}:
      Pix{k0}
    case False{}:
      Qua{Pix{k0}, Pix{k1}, Pix{k2}, Pix{k3}}

def t2d(+k0: U32, +k1: U32, +k2: U32, r: Array<U32> & U32) -> Array<U32> & Image:
  (w, +k3) = r
  (w, one4(U32.is_eq(k0, k1) && U32.is_eq(k1, k2) && U32.is_eq(k2, k3), k0, k1, k2, k3))

def t2c(+s: Sheet, +x: U32, +y: U32, +k0: U32, +k1: U32, r: Array<U32> & U32) -> Array<U32> & Image:
  (w, k2) = r
  t2d(k0, k1, k2, lit(s, (x + 1 : U32), (y + 1 : U32), w))

def t2b(+s: Sheet, +x: U32, +y: U32, +k0: U32, r: Array<U32> & U32) -> Array<U32> & Image:
  (w, k1) = r
  t2c(s, x, y, k0, k1, lit(s, x, (y + 1 : U32), w))

def t2a(+s: Sheet, +x: U32, +y: U32, r: Array<U32> & U32) -> Array<U32> & Image:
  (w, k0) = r
  t2b(s, x, y, k0, lit(s, (x + 1 : U32), y, w))

def t2(+s: Sheet, +x: U32, +y: U32, w: Array<U32>) -> Array<U32> & Image:
  t2a(s, x, y, lit(s, x, y, w))

# four tiles of `side` pixels, the array passed from one to the next
def Tile() -> Type:
  @+s: Sheet -> @+x: U32 -> @+y: U32 -> Array<U32> -> Array<U32> & Image

def four_d(a: Image, b: Image, c: Image, r: Array<U32> & Image) -> Array<U32> & Image:
  (w, d) = r
  (w, Qua{a, b, c, d})

def four_c(~tile: Tile(), +side: U32, +s: Sheet, +x: U32, +y: U32, a: Image, b: Image, r: Array<U32> & Image) -> Array<U32> & Image:
  (w, c) = r
  four_d(a, b, c, tile(s, (x + side : U32), (y + side : U32), w))

def four_b(~tile: Tile(), +side: U32, +s: Sheet, +x: U32, +y: U32, a: Image, r: Array<U32> & Image) -> Array<U32> & Image:
  (w, b) = r
  four_c(~tile, side, s, x, y, a, b, tile(s, x, (y + side : U32), w))

def four_a(~tile: Tile(), +side: U32, +s: Sheet, +x: U32, +y: U32, r: Array<U32> & Image) -> Array<U32> & Image:
  (w, a) = r
  four_b(~tile, side, s, x, y, a, tile(s, (x + side : U32), y, w))

def t4_lit(+s: Sheet, +x: U32, +y: U32, w: Array<U32>) -> Array<U32> & Image:
  four_a(~t2, 2, s, x, y, t2(s, x, y, w))

def t4_drops(+s: Sheet, +x: U32, +y: U32, b: Util.Four, r: Array<U32> & Rain.Drops) -> Array<U32> & Image:
  Sheet{g, cam, haze, b0, d0} = s
  (w, d) = r
  t4_lit(Sheet{g, cam, haze, b, d}, x, y, w)

def t4_of(+s: Sheet, +x: U32, +y: U32, r: Array<U32> & Util.Four) -> Array<U32> & Image:
  Sheet{g, cam, haze, b0, d0} = s
  (w, b) = r
  t4_drops(s, x, y, b, Render.drops_about(cam, w, x, y))

def t4(+s: Sheet, +x: U32, +y: U32, w: Array<U32>) -> Array<U32> & Image:
  Sheet{+g, cam, haze, b, d} = s
  t4_of(s, x, y, Util.four(w, place(corners(g), (x / 4 : U32), (y / 4 : U32)), place(corners(g), (x / 4 : U32), (y / 4 + 1 : U32))))

def t8(+s: Sheet, +x: U32, +y: U32, w: Array<U32>) -> Array<U32> & Image:
  four_a(~t4, 4, s, x, y, t4(s, x, y, w))

def tile(w: Array<U32>, +cam: Render.Cam, haze: Shafts.Haze, +x: U32, +y: U32) -> Array<U32> & Image:
  Render.Cam{px, py, pz, yaw, pit, base, far, fl, rw, rh, lx, ly, lz, clock, weather, wet, seen} = cam
  t8(Sheet{pixels(rw, rh), cam, haze, Util.Four{0, 0, 0, 0}, Rain.none()}, x, y, w)

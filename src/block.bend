import Base
import ./util.bend as Util

# THE BLOCKS' LOOK: the colour of each type and the texture over it.

# value noise: a hash on a lattice, blended smoothly. The texture's hash
# is a product, fine at its few coordinates; the terrain's mixes
# its bits, since a product is a ramp along each axis at any distance.
def h01(+i: U32, +j: U32) -> F32:
  (U32.to_f32((U32.xor((i * 73856093 : U32), (j * 19349663 : U32)) / 256 % 256 : U32)) / 255.0 : F32)

def vnoise(+u: F32, +v: F32) -> F32:
  +i = F32.to_u32(u)
  +j = F32.to_u32(v)
  +fu = Util.smooth((u - U32.to_f32(i) : F32))
  +fv = Util.smooth((v - U32.to_f32(j) : F32))
  +a = h01(i, j)
  +b = h01((i + 1 : U32), j)
  +c = h01(i, (j + 1 : U32))
  +d = h01((i + 1 : U32), (j + 1 : U32))
  Util.across(a, b, c, d, fu, fv)

# a face is 8 x 8 texels: each is one of four shades, from a smooth noise
# sampled at its centre, so the shades come in patches, as pixel art does. A
# block's lot, a hash of its place in the world, says where in the noise its
# faces lie, one of 256, so that two beside each other are seldom alike
def texture(+u: F32, +v: F32, +lot: U32) -> F32:
  +i = (U32.to_f32((F32.to_u32((Util.fracf(u) * 8.0 : F32)) + lot % 16 * 8 : U32)) + 0.5 : F32)
  +j = (U32.to_f32((F32.to_u32((Util.fracf(v) * 8.0 : F32)) + lot / 16 % 16 * 8 : U32)) + 0.5 : F32)
  +n = (0.6 * vnoise((i * 0.55 : F32), (j * 0.55 : F32)) + 0.4 * vnoise((i * 1.3 + 5.0 : F32), (j * 1.3 + 9.0 : F32)) : F32)
  (0.76 + 0.12 * U32.to_f32(F32.to_u32((n * 3.99 : F32))) : F32)

# the colour of a block type, the grass's and the leaves' by their column's
# green: 0 grass (dirt on the sides under a green band), 1 dirt, 2 stone,
# 3 sand, 4 wood (rings on top), 5 leaves, 6 brick, 7 snow, 10 sandstone,
# 11 cactus, 12 ice, 13 red rock, 14 coal and 15 diamond, their gems (spot)
# in stone
def first8(+what: U32, +side: Bool, +yf: F32, +green: U32) -> U32:
  +grass_side = side && (yf <= 0.72 : F32)
  Bool.pick(U32, (what < 4 : U32),
    Bool.pick(U32, (what < 2 : U32),
      Bool.pick(U32, U32.is_eq(what, 0), Bool.pick(U32, grass_side, Util.rgb(134, 96, 67), green), Util.rgb(134, 96, 67)),
      Bool.pick(U32, U32.is_eq(what, 2), Util.rgb(130, 130, 130), Util.rgb(219, 205, 150))),
    Bool.pick(U32, (what < 6 : U32),
      Bool.pick(U32, U32.is_eq(what, 4), Bool.pick(U32, side, Util.rgb(107, 76, 44), Util.rgb(160, 130, 80)), Util.dim(green, 0.7)),
      Bool.pick(U32, U32.is_eq(what, 6), Util.rgb(160, 70, 55), Bool.pick(U32, side, Util.rgb(210, 220, 230), Util.rgb(240, 245, 250)))))

# where the texel of an ore's face is the gem, by a drawing of 8 x 8 bits
def gem(+u: F32, +v: F32) -> Bool:
  +j = F32.to_u32((Util.fracf(v) * 8.0 : F32))
  Util.on(Bool.pick(U32, (j < 4 : U32), 74335744, 103248480), Util.bit((j % 4 * 8 + F32.to_u32((Util.fracf(u) * 8.0 : F32)) : U32)))

def last6(+what: U32, +spot: Bool) -> U32:
  Bool.pick(U32, (what < 12 : U32), Bool.pick(U32, U32.is_eq(what, 10), Util.rgb(222, 198, 138), Util.rgb(78, 124, 48)),
    Bool.pick(U32, (what < 14 : U32), Bool.pick(U32, U32.is_eq(what, 12), Util.rgb(160, 196, 236), Util.rgb(184, 98, 52)),
      Bool.pick(U32, spot, Bool.pick(U32, U32.is_eq(what, 14), Util.rgb(40, 40, 44), Util.rgb(104, 228, 232)), Util.rgb(130, 130, 130))))

def blockcol(+what: U32, +side: Bool, +yf: F32, +spot: Bool, +green: U32) -> U32:
  Bool.pick(U32, (what < 8 : U32), first8(what, side, yf, green), last6(what, spot))

def tex_if(on: Bool, +u: F32, +wf: F32, +lot: U32) -> F32:
  match on:
    case True{}:
      texture(u, wf, lot)
    case False{}:
      1.0

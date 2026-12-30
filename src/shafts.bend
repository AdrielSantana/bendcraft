import Base
import ./util.bend as Util
import ./sky.bend as Sky
import ./clouds.bend as Clouds

# THE SHAFTS: the sun's light in the haze (Cam's base bit 30). Eight
# points along the rays through a 4x4 tile's corners, out to 96 blocks and
# denser near the eye, are tested against the sun (Render.corner): how much
# of it reaches each, a nibble a point. A pixel weighs its tile's corners
# by its place into a profile, and the haze it looks through to what it
# met glows in the sun's colour where the sun reaches it, the far dimmed
# by the near, most towards the sun and as it sets: the shade of a canopy,
# a hill or a cloud cuts darker air out of it.

def reach() -> F32: 96.0

# where the i-th point's stretch of the ray starts
def edge(+i: U32) -> F32:
  (reach() * U32.to_f32((i * i : U32)) / 64.0 : F32)

# the i-th point, in the middle of its stretch
def at(+i: U32) -> F32:
  ((edge(i) + edge((i + 1 : U32))) * 0.5 : F32)

# the tile's four corners, a nibble a point, the first point the low one
type Beams is Data:
  Beams{tl: U32, tr: U32, bl: U32, br: U32}

# The points of four corners weighed in sixteenths, a byte a point, so four
# points a word: a byte holds the 15 * 16 a full point comes to and the 8
# that rounds it to the nearest
def weighed(+tl: U32, +tr: U32, +bl: U32, +br: U32, +fx: U32, +fy: U32) -> U32:
  (U32.shrn(((tl * (4 - fx) + tr * fx) * (4 - fy) + (bl * (4 - fx) + br * fx) * fy + 134744072 : U32), 4n) .&. 252645135 : U32)

# the first, third, fifth and seventh points of a corner
def half(+c: U32) -> U32: (c .&. 252645135 : U32)

def other(+c: U32) -> U32: half(U32.shrn(c, 4n))

# the profile of the pixel (fx, fy) of its tile
def profile(b: Beams, +fx: U32, +fy: U32) -> U32:
  Beams{+tl, +tr, +bl, +br} = b
  (weighed(half(tl), half(tr), half(bl), half(br), fx, fy) + weighed(other(tl), other(tr), other(bl), other(br), fx, fy) * 16 : U32)

# the haze the eye sees to d is 24 less 24 times what is left of the light
# there, the far dimmed by the near
def left(+d: F32) -> F32:
  F32.exp((0.0 - d / 24.0 : F32))

# the light from the point whose nibble starts at bit k, over the stretch
# from where a is left to where b is, as much of it as lies before x
def stretch(+prof: U32, +k: Nat, +x: F32, +a: F32, +b: F32) -> F32:
  (U32.to_f32((U32.shrn(prof, k) .&. 15 : U32)) * (F32.max(x, a) - F32.max(x, b)) : F32)

# of the haze to where x is left, what the sun reaches: the numbers are
# left(edge(i))
def lit(+prof: U32, +x: F32) -> F32:
  (1.6 * (stretch(prof, 0n, x, 1.0, 0.9394131) + stretch(prof, 4n, x, 0.9394131, 0.7788008)
    + stretch(prof, 8n, x, 0.7788008, 0.5697828) + stretch(prof, 12n, x, 0.5697828, 0.3678794)
    + stretch(prof, 16n, x, 0.3678794, 0.2096114) + stretch(prof, 20n, x, 0.2096114, 0.1053992)
    + stretch(prof, 24n, x, 0.1053992, 0.0467706) + stretch(prof, 28n, x, 0.0467706, 0.0183156)) : F32)

# the haze scatters the sun's light forward: most towards it, some aside
def phase(+mu: F32) -> F32:
  (0.12 + 1.5 * F32.exp(((mu - 1.0) * 5.0 : F32)) : F32)

# the phase towards the body, of which a pixel's layers hold shares
def most() -> F32: 1.62

# What the image needs of a pixel to lay the haze's light over it: a layer
# for what its ray met and one for the blades before it, each a byte of how
# much of the light the pixel takes there and one of what is left at its
# distance d. The ray meets the body at the cosine mu, and tr of the pixel
# shows through the blades.
def layer(+k: F32, +d: F32) -> U32:
  (Util.near((k * 255.0 : F32)) * 256 + Util.near((left(d) * 255.0 : F32)) : U32)

# how far a layer lies, and how much of a pixel the ray's end is of the
# two layers it has
def far(+l: U32) -> F32:
  (0.0 - 24.0 * F32.log((U32.to_f32((l .&. 255 : U32)) / 255.0 : F32)) : F32)

def share(+air: U32) -> F32:
  +k = U32.to_f32((U32.shrn(air, 8n) .&. 255 : U32))
  (k / (k + U32.to_f32(U32.shrn(air, 24n))) : F32)

def air(+mu: F32, +tr: F32, +d: F32, +blades: F32) -> U32:
  +k = (phase(mu) / most() : F32)
  (layer((k * tr : F32), d) + layer((k * (1.0 - tr) : F32), blades) * 65536 : U32)

# The frame's haze: how brightly it glows, 0 with the look off, and in the
# colour of the body (Sky.side: the sun, or the moon once it has set):
# thicker as it sets, rising with it, and a heavy sky veils it
type Haze is Data:
  Haze{glow: F32, colour: U32}

def haze(on: Bool, wx: F32, +ly: F32) -> Haze:
  match on:
    case False{}:
      Haze{0.0, 0}
    case True{}:
      +up = Sky.up(True{}, ly)
      Haze{(0.008 * most() * F32.clamp((up * 10.0 : F32), 0.0, 1.0) * (2.5 - 1.5 * F32.clamp((up * 2.5 : F32), 0.0, 1.0))
        * (1.0 - Clouds.gloom(wx)) * Sky.strength(True{}, ly) * Bool.pick(F32, Sky.moonlit(ly), 2.0, 1.0) : F32), Sky.body_colour(ly)}

# the light of a layer
def of_layer(+prof: U32, +l: U32) -> F32:
  (U32.to_f32((U32.shrn(l, 8n) .&. 255 : U32)) * lit(prof, (U32.to_f32((l .&. 255 : U32)) / 255.0 : F32)) / 255.0 : F32)

# the haze's light over the colour c of a pixel
def over(h: Haze, +prof: U32, +air: U32, +c: U32) -> U32:
  Haze{glow, +s} = h
  +a = (glow * (of_layer(prof, air) + of_layer(prof, U32.shrn(air, 16n))) / 255.0 : F32)
  Util.rgb(Util.screen((c / 65536 : U32), (a * U32.to_f32((s / 65536 : U32)) : F32)),
    Util.screen((c / 256 % 256 : U32), (a * U32.to_f32((s / 256 % 256 : U32)) : F32)),
    Util.screen((c % 256 : U32), (a * U32.to_f32((s % 256 : U32)) : F32)))

# the look is on while the sun or the moon is up, and not for the
# profile's counts
def on(+fl: U32, +base: U32, +ly: F32) -> Bool:
  Util.on(base, 1073741824) && Bool.not(Util.on(fl, 96)) && (Sky.up(Sky.moon_on(fl), ly) > 0.0 : F32)

# how far a ray the window's walk let go on crosses the haze: to the
# clouds, or as far as the points reach
def open_air(+oy: F32, +dy: F32) -> F32:
  F32.min(reach(), ((Clouds.middle() - oy) / F32.max(dy, 0.001) : F32))

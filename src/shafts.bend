import Base
import ./util.bend as Util
import ./world.bend as World
import ./heights.bend as Heights
import ./sky.bend as Sky
import ./clouds.bend as Clouds
import ./walk.bend as Walk
import ./camera.bend as Camera
import ./looks.bend as Looks
import ./layout.bend as Layout

# THE SHAFTS: the sun's light in the haze (Cam's base bit 30). Eight
# points along the rays through a 4x4 tile's corners, out to 96 blocks and
# denser near the eye, are tested against the sun (corner): how much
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

# The points of four corners weighed in sixteenths, a byte a point, so four
# points a word: a byte holds the 15 * 16 a full point comes to and the 8
# that rounds it to the nearest
def weighed(+tl: U32, +tr: U32, +bl: U32, +br: U32, +fx: U32, +fy: U32) -> U32:
  (U32.shrn(((tl * (4 - fx) + tr * fx) * (4 - fy) + (bl * (4 - fx) + br * fx) * fy + 134744072 : U32), 4n) .&. 252645135 : U32)

# the first, third, fifth and seventh points of a corner
def half(+c: U32) -> U32: (c .&. 252645135 : U32)

def other(+c: U32) -> U32: half(U32.shrn(c, 4n))

# the profile of the pixel (fx, fy) of its tile, whose corners, the top two
# and the low two, hold a nibble a point, the first point the low one
def profile(b: Util.Four, +fx: U32, +fy: U32) -> U32:
  Util.Four{+tl, +tr, +bl, +br} = b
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
  Sky.screened(c, (glow * (of_layer(prof, air) + of_layer(prof, U32.shrn(air, 16n))) / 255.0 : F32), Sky.tint(s))

# the look is on while the sun or the moon is up, and not for the
# profile's counts
def on(+fl: U32, +base: U32, +ly: F32) -> Bool:
  Util.on(base, Looks.shafts()) && (Sky.up(Sky.moon_on(fl), ly) > 0.0 : F32)

# how far a ray the window's walk let go on crosses the haze: to the
# clouds, or as far as the points reach
def open_air(+oy: F32, +dy: F32) -> F32:
  F32.min(reach(), ((Clouds.middle() - oy) / F32.max(dy, 0.001) : F32))

# ---------- the sun's shafts in the air ----------
# The shafts at a corner of the pixels' tiles of 4x4 (src/shafts.bend), once
# for the four tiles around it (Screen.corners): along the ray through it,
# how much of the sun reaches each of eight points (at): the clouds'
# shadow, and within the window's reach the sun's way over 15 cells
# (Walk.way), the leaves' gaps and their wind as the ground's shadow sees
# them; a nibble a point. A point inside a block, past the ray's hit, counts
# as lit: a pixel beside it looks past the block, and a shadow there would
# ring the block's outline. But where the point before it was dark (before),
# as in a cave, it is too, or the haze on a cave's walls would glow.
def from_air(air: Bool, +else: F32, w: Array<U32>, +base: U32, +open: U32, +wind: U32, +ln: Util.Line) -> Array<U32> & F32:
  match air:
    case False{}:
      (w, else)
    case True{}:
      Util.Line{x, y, z, lx, ly, lz} = ln
      Walk.clear(Walk.way(15.0, base, ln, open, wind, World.level_at(w, Layout.dark(), base, x, y, z)))

def in_air(+near: Bool, +before: Bool, +base: U32, +open: U32, +wind: U32, +ln: Util.Line, r: Array<U32> & U32) -> Array<U32> & F32:
  Util.Line{x, +y, z, lx, ly, lz} = ln
  (w, solid) = r
  from_air(near && Bool.not(Util.on(solid, Util.bit(F32.to_u32(y)))), Bool.pick(F32, near && Bool.not(before), 0.0, 1.0), w, base, open, wind, ln)

def sunlit(+near: Bool, +before: Bool, w: Array<U32>, +base: U32, +open: U32, +wind: U32, +ln: Util.Line) -> Array<U32> & F32:
  Util.Line{+x, +y, +z, lx, ly, lz} = ln
  in_air(near && (y < Heights.roof() : F32) && Walk.inside(128.0, x, z), before, base, open, wind, ln, Array.get(U32, w, World.sec_at(base, F32.to_u32(x), F32.to_u32(y), F32.to_u32(z))))

def beamed(+q: U32, +bits: U32, +sun: F32, r: Array<U32> & F32) -> Array<U32> & U32:
  (w, +cloud) = r
  (w, (bits + q * Util.near((sun * cloud * 15.0 : F32)) : U32))

def clouded(+q: U32, +bits: U32, +fm: U32, +ck: Clouds.Now, on: Bool, +x: F32, +y: F32, +z: F32, +lx: F32, +ly: F32, +lz: F32, r: Array<U32> & F32) -> Array<U32> & U32:
  (w, +sun) = r
  beamed(q, bits, sun, Clouds.through(on, w, fm, ck, x, y, z, lx, ly, lz))

def beam(n: Nat, +base: U32, +fm: U32, +ck: Clouds.Now, +clouds: Bool, +open: U32, +wind: U32, +ln: Util.Line, +lx: F32, +ly: F32, +lz: F32, +i: U32,
         +q: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  match n:
    case 0n:
      r
    case 1n+k:
      Util.Line{ox, oy, oz, dx, dy, dz} = ln
      (w, +bits) = r
      +t = at(i)
      +x = (ox + dx * t : F32)
      +y = (oy + dy * t : F32)
      +z = (oz + dz * t : F32)
      beam(k, base, fm, ck, clouds, open, wind, ln, lx, ly, lz, (i + 1 : U32), (q * 16 : U32),
        clouded(q, bits, fm, ck, clouds && (y < Clouds.middle() : F32), x, y, z, lx, ly, lz,
          sunlit((i < 6 : U32), (bits >= q / 16 : U32), w, base, open, wind, Util.Line{x, y, z, lx, ly, lz})))

def beam_aim(cam: Camera.Cam, w: Array<U32>, a: Camera.Aim) -> Array<U32> & U32:
  Camera.Cam{ox, oy, oz, yaw, pit, rw, rh, seen, Camera.Scene{+fl, base, fm, +ck, +lx, +ly, +lz}} = cam
  Camera.Aim{dx, dy, dz, fx, fy, fz, rx, rz, ex, ey, ez} = a
  +sg = Sky.side(True{}, ly)
  beam(8n, base, fm, ck, Util.on(fl, Looks.cloud_shadow()), Walk.sun_gaps(fl), Walk.wind_of(fl, ck), Util.Line{ox, oy, oz, dx, dy, dz}, (sg * lx : F32), (sg * ly : F32), (sg * lz : F32), 0, 1, (w, 0))

def corner(+cam: Camera.Cam, w: Array<U32>, +cx: U32, +cy: U32) -> Array<U32> & U32:
  Camera.Cam{px, py, pz, yaw, pit, rw, rh, seen, sc} = cam
  beam_aim(cam, w, Camera.aim(yaw, pit, Camera.p2f(cx, rw, rh), Camera.p2f(cy, rh, rh)))

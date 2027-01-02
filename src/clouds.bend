import Base
import ./util.bend as Util
import ./heights.bend as Heights
import ./looks.bend as Looks
import ./layout.bend as Layout
import ./sky.bend as Sky

# CLOUDS: cumulus in a slab over the world. A coverage over the ground's
# plane, a value noise of four octaves that repeats every 256 columns,
# raises each cloud's top from its flat base: a cloud is
# where the height in the slab is under the coverage. A sky pixel's ray
# marches the slab in 16 steps, each a read of the coverage from the
# world's map of it (map_at) and, where there is cloud, one more a few
# blocks towards the sun, which lights the side the sun sees; the ground
# reads it once, where the sun's line from it crosses the slab's middle. The
# clouds sit on the world's columns, not the window's: the far map's base holds
# the window's corner mod 256. The weather, 0 clear to 1
# overcast, from the clock's days, sets how much of the sky they cover and
# how heavy they are, and greys the sky; the wind moves them along x.

def bottom() -> F32: (Heights.roof() + 2.0 : F32)

def top() -> F32: (bottom() + 16.0 : F32)

# the slab's height's inverse, and its middle
def per() -> F32: 0.0625

def middle() -> F32: (bottom() + 8.0 : F32)

# how grey a heavy sky is, and how much of the sun, the moon and the
# stars it veils
def gloom(+wx: F32) -> F32:
  (0.8 * F32.clamp(((wx - 0.3) * 1.4 : F32), 0.0, 1.0) : F32)

# how much light a block of cloud stops, heavier as the weather turns
def sigma(+wx: F32) -> F32: (0.35 + 0.65 * wx : F32)

# the coverage under which no cloud forms: lower, more sky covered
def bias(+wx: F32) -> F32: (0.52 - 0.3 * wx : F32)

def wrap(+x: F32) -> F32:
  (x - 256.0 * F32.floor((x * 0.00390625 : F32)) : F32)

# a lattice point's value in 0..1, by the stars' hash, which mixes its bits
def at(+i: U32, +j: U32) -> F32:
  (U32.to_f32((Sky.star_hash(i, j) % 1024 : U32)) * 0.0009775171 : F32)

# the weather, 0 clear to 1 overcast: a noise over half days, squared so
# that fair days are the most; it repeats with the clock's word, every
# 4096 days, and its seed makes the first day fair with some clouds
def weather(+t: U32) -> F32:
  +f = Util.smooth((U32.to_f32((t % 524288 : U32)) * 0.0000019073486 : F32))
  +v = (at((t / 524288 : U32), 45) * (1.0 - f) + at(((t / 524288 + 1) % 8192 : U32), 45) * f : F32)
  (v * v : F32)

# a frame's moment: the game's clock and what it says, found on the host
# once a frame (Camera.camera): the weather, how wet the world is, and how
# much of the day's light the air about the eye takes (Render.breathed)
type Now is Data:
  Now{clock: U32, weather: F32, wet: F32, air: F32}

def clock(n: Now) -> U32:
  Now{ck, wx, wet, air} = n
  ck

def near(n: Now) -> F32:
  Now{ck, wx, wet, air} = n
  air

def heavy(n: Now) -> F32:
  Now{ck, wx, wet, air} = n
  wx

# the window's corner in the world's columns, mod 256
def corner_x(+fm: U32) -> F32: U32.to_f32(((fm / 256 + 64) % 256 : U32))

def corner_z(+fm: U32) -> F32: U32.to_f32(((fm % 256 + 64) % 256 : U32))

# the world's column, mod 256, where the window's x or z lies, from 256 under
# its corner on
def column_of(+corner: F32, +x: F32) -> U32: (F32.to_u32((x + 256.0 + corner : F32)) % 256 : U32)

# the corner in the clouds' columns: less the way the wind carried them
# along x, their 256 columns in a half day
def blown(+fm: U32, +t: U32) -> F32:
  (corner_x(fm) - U32.to_f32((t % 524288 : U32)) * 0.00048828125 : F32)

# a value v and how fast it rises a block along x and along z
type Slope is Data:
  Slope{v: F32, gx: F32, gz: F32}

def value(s: Slope) -> F32:
  Slope{v, gx, gz} = s
  v

# value noise over cells of 1/k columns, n of them to the 256, so that it
# repeats with the columns, with its slope; x and z in 0..256
def slope(+x: F32, +z: F32, +k: F32, +n: U32, +seed: U32) -> Slope:
  +u = (x * k : F32)
  +v = (z * k : F32)
  +fu = F32.floor(u)
  +fv = F32.floor(v)
  +i = F32.to_u32(fu)
  +j = F32.to_u32(fv)
  +i0 = (i % n + seed : U32)
  +i1 = ((i + 1) % n + seed : U32)
  +j0 = (j % n : U32)
  +j1 = ((j + 1) % n : U32)
  +ru = (u - fu : F32)
  +rv = (v - fv : F32)
  +su = Util.smooth(ru)
  +sv = Util.smooth(rv)
  +a = at(i0, j0)
  +b = at(i1, j0)
  +c = at(i0, j1)
  +d = at(i1, j1)
  Slope{Util.across(a, b, c, d, su, sv),
    (((b - a) * (1.0 - sv) + (d - c) * sv) * 6.0 * ru * (1.0 - ru) * k : F32),
    (((c - a) * (1.0 - su) + (d - b) * su) * 6.0 * rv * (1.0 - rv) * k : F32)}

def lattice(+x: F32, +z: F32, +k: F32, +n: U32, +seed: U32) -> F32:
  value(slope(x, z, k, n, seed))

# the coverage's two broad octaves, and its two fine ones, whose mean is
# 0.115
def broad(+a: F32, +b: F32) -> F32:
  (0.5 * lattice(a, b, 0.03125, 8, 0) + 0.27 * lattice(a, b, 0.0625, 16, 101) : F32)

def fine(+a: F32, +b: F32) -> F32:
  (0.15 * lattice(a, b, 0.125, 32, 211) + 0.08 * lattice(a, b, 0.25, 64, 307) : F32)

# how high the clouds over a column reach in the slab, 0..1
def height(+n: F32, +b: F32) -> F32:
  F32.clamp(((n - b) * 3.5 : F32), 0.0, 1.0)

# The map: the march's reads, filled at the world's birth, above the ring
# and the far map: a word a column of the clouds' columns (mod 256) holds
# the broad octaves' byte at its corner and at the three after it along x
# and z, so that one read is a cell to blend; the fine octaves' words are
# 2^16 further. A byte is 330 a unit: the broad reach 0.77.
def map_at(+x: U32, +z: U32) -> U32:
  (Layout.clouds() + x % 256 * 256 + z % 256 : U32)

# the fine octaves' word of a column, from its broad ones'
def fine_of(+i: U32) -> U32: (i + Layout.fine() - Layout.clouds() : U32)

def byte(+v: F32) -> U32:
  Util.near((v * 330.0 : F32))

def quad(+a: U32, +b: U32, +c: U32, +d: U32) -> U32:
  (a + b * 256 + c * 65536 + d * 16777216 : U32)

def broad_at(+x: U32, +z: U32) -> U32:
  byte(broad(U32.to_f32(x), U32.to_f32(z)))

def fine_at(+x: U32, +z: U32) -> U32:
  byte(fine(U32.to_f32(x), U32.to_f32(z)))

# a line of the map along z from z, each word's bytes at z handed on
# from the word before: the octaves repeat, so 256 reads as 0
def load_line(n: Nat, w: Array<U32>, +x: U32, +z: U32, +b0: U32, +b1: U32, +f0: U32, +f1: U32) -> Array<U32>:
  match n:
    case 0n:
      w
    case 1n+k:
      +b2 = broad_at(x, (z + 1 : U32))
      +b3 = broad_at((x + 1 : U32), (z + 1 : U32))
      +f2 = fine_at(x, (z + 1 : U32))
      +f3 = fine_at((x + 1 : U32), (z + 1 : U32))
      load_line(k, Array.set(U32, Array.set(U32, w, map_at(x, z), quad(b0, b1, b2, b3)), fine_of(map_at(x, z)), quad(f0, f1, f2, f3)),
        x, (z + 1 : U32), b2, b3, f2, f3)

def load(n: Nat, w: Array<U32>, +x: U32) -> Array<U32>:
  match n:
    case 0n:
      w
    case 1n+k:
      load(k, load_line(256n, w, x, 0, broad_at(x, 0), broad_at((x + 1 : U32), 0), fine_at(x, 0), fine_at((x + 1 : U32), 0)), (x + 1 : U32))

# a word's cell blended at (u, v), in the coverage's units
def blend(+word: U32, +u: F32, +v: F32) -> F32:
  +fu = (u - F32.floor(u) : F32)
  +fv = (v - F32.floor(v) : F32)
  +a = U32.to_f32((word % 256 : U32))
  +b = U32.to_f32((word / 256 % 256 : U32))
  +c = U32.to_f32((word / 65536 % 256 : U32))
  +d = U32.to_f32((word / 16777216 : U32))
  (((a + (b - a) * fu) * (1.0 - fv) + (c + (d - c) * fu) * fv) * 0.0030303030 : F32)

# what the ray still sees through (tr), and the light it met, weighed by
# what each step hid (w, wl)
type Puff is Data:
  Puff{tr: F32, w: F32, wl: F32}

# the density's ramp under a cloud's top, clamp(e, 0, 1): its
# antiderivative, and its mean along a step whose ends are a and b
def ramp(+e: F32) -> F32:
  +c = F32.clamp(e, 0.0, 1.0)
  (c * c * 0.5 + F32.max((e - 1.0 : F32), 0.0) : F32)

def span(+a: F32, +b: F32) -> F32:
  Bool.pick(F32, (F32.abs((b - a : F32)) < 0.001 : F32), F32.clamp((0.5 * (a + b) : F32), 0.0, 1.0), ((ramp(b) - ramp(a)) / (b - a) : F32))

def cover_fin(+u: F32, +v: F32, +b: F32, r: Array<U32> & U32) -> Array<U32> & F32:
  (w, +word) = r
  (w, height(blend(word, u, v), b))

# how high the cloud over the column at (x, z), or a way (ax, az) from it,
# reaches in the slab, 0 in the open, from the broad octaves alone
def cover(w: Array<U32>, +fm: U32, +ck: Now, +x: F32, +z: F32, +ax: F32, +az: F32) -> Array<U32> & F32:
  +u = wrap((x + blown(fm, clock(ck)) + ax : F32))
  +v = wrap((z + corner_z(fm) + az : F32))
  cover_fin(u, v, bias(heavy(ck)), Array.get(U32, w, map_at(F32.to_u32(u), F32.to_u32(v))))

# A march step's cloud at the clouds' (x, z), h up the slab: how far under
# its top the step ends (e, 1 a twelfth of the slab), and where the step
# met it, how much of the ray it stops (a) and its light at the end: what
# the cloud over it lets through from above, and more on the side the sun
# sees, where the cloud thins a way (ax, az) towards the sun. The density
# along it is the ramp at its end and where it began (e0) averaged, since
# a flat ray's step spans many columns and one read of it showed the slab
# in layers. The broad octaves are read at every step, and the fine ones,
# which fade as the step grows (detail), since a step over many columns
# aliases them; the broad a way towards the sun where there is a cloud to
# light.
type Cover is Data:
  Cover{e: F32, a: F32, lit: F32}

def lighted(+n: F32, +c: F32, +e: F32, +e0: F32, +h: F32, +k: F32, +b: F32, +su: F32, +sv: F32, r: Array<U32> & U32) -> Array<U32> & Cover:
  (w, +word) = r
  (w, Cover{e, (1.0 - F32.exp((0.0 - span(e0, e) * k : F32)) : F32),
    F32.clamp((0.25 + 0.75 * F32.exp((F32.min((h - c : F32), 0.0) * 3.0 : F32)) + 1.2 * (height(n, b) - height(blend(word, su, sv), b)) : F32), 0.0, 1.0)})

def dense(on: Bool, w: Array<U32>, +n: F32, +c: F32, +e: F32, +e0: F32, +h: F32, +k: F32, +b: F32, +su: F32, +sv: F32) -> Array<U32> & Cover:
  match on:
    case False{}:
      (w, Cover{e, 0.0, 0.0})
    case True{}:
      lighted(n, c, e, e0, h, k, b, su, sv, Array.get(U32, w, map_at(F32.to_u32(su), F32.to_u32(sv))))

def covered_fine(+n: F32, +u: F32, +v: F32, +ax: F32, +az: F32, +h: F32, +k: F32, +detail: F32, +b: F32, +e0: F32, r: Array<U32> & U32) -> Array<U32> & Cover:
  (w, +word) = r
  +c = height((n + detail * (blend(word, u, v) - 0.115) : F32), b)
  +e = ((c - h) * 12.0 : F32)
  dense((F32.max(e, e0) > 0.0 : F32), w, n, c, e, e0, h, k, b, wrap((u + ax : F32)), wrap((v + az : F32)))

def covered_broad(+u: F32, +v: F32, +ax: F32, +az: F32, +h: F32, +k: F32, +detail: F32, +b: F32, +e0: F32, +i: U32, r: Array<U32> & U32) -> Array<U32> & Cover:
  (w, +word) = r
  covered_fine(blend(word, u, v), u, v, ax, az, h, k, detail, b, e0, Array.get(U32, w, fine_of(i)))

def coverage(w: Array<U32>, +x: F32, +z: F32, +ax: F32, +az: F32, +h: F32, +k: F32, +detail: F32, +b: F32, +e0: F32) -> Array<U32> & Cover:
  +u = wrap(x)
  +v = wrap(z)
  +i = map_at(F32.to_u32(u), F32.to_u32(v))
  covered_broad(u, v, ax, az, h, k, detail, b, e0, i, Array.get(U32, w, i))

# the steps, a block up the slab each, from the step (r) met at (x, z),
# h up it, each reading the next one's cloud
def march(fuel: Nat, +x: F32, +h: F32, +z: F32, +sx: F32, +sz: F32, +ax: F32, +az: F32, +k: F32, +detail: F32, +b: F32,
          +tr: F32, +hid: F32, +wl: F32, r: Array<U32> & Cover) -> Array<U32> & Puff:
  match fuel:
    case 0n:
      (w, cv) = r
      (w, Puff{tr, hid, wl})
    case 1n+f:
      (w, cv) = r
      Cover{+e, +a, +lit} = cv
      +g = (tr * a : F32)
      march(f, (x + sx : F32), (h + per() : F32), (z + sz : F32), sx, sz, ax, az, k, detail, b, (tr - g : F32), (hid + g : F32), (wl + g * lit : F32),
        coverage(w, (x + sx : F32), (z + sz : F32), ax, az, (h + per() : F32), k, detail, b, e))

# the clouds' colour over the sky: white to the sun by day, rose and gold
# at its rising and setting, grey-blue at night, silver where the moon
# (sg, Sky.side) lights them, greyer as the weather turns; far clouds fade
# into the horizon's haze
def puffed(+v: U32, +sky: U32, +t0: F32, +wx: F32, +dx: F32, +dy: F32, +dz: F32, +lx: F32, +ly: F32, +lz: F32, +sg: F32, p: Puff) -> U32:
  Puff{+tr, +w, +wl} = p
  +day = Sky.daylight(ly)
  +moon = ((1.0 - sg) * 0.5 : F32)
  +warm = F32.clamp((1.0 - F32.abs(ly) * 3.0 : F32), 0.0, 1.0)
  +toward = F32.clamp((sg * (dx * lx + dy * ly + dz * lz) : F32), 0.0, 1.0)
  bright = Sky.blend(Sky.blend(Sky.blend(Sky.blend(Sky.Tint{58.0, 66.0, 92.0}, Sky.Tint{150.0, 162.0, 190.0}, moon), Sky.Tint{255.0, 253.0, 248.0}, day),
    Sky.blend(Sky.Tint{120.0, 62.0, 96.0}, Sky.Tint{255.0, 176.0, 118.0}, day), (warm * 0.8 : F32)), Sky.Tint{150.0, 156.0, 166.0}, (wx * 0.45 : F32))
  dark = Sky.blend(Sky.blend(Sky.blend(Sky.Tint{20.0, 24.0, 38.0}, Sky.Tint{40.0, 48.0, 72.0}, moon), Sky.Tint{104.0, 114.0, 138.0}, day), Sky.Tint{40.0, 44.0, 54.0}, (wx * 0.6 : F32))
  +light = F32.clamp((wl / F32.max(w, 0.0001) + 0.3 * toward * toward : F32), 0.0, 1.0)
  +fade = (1.0 - Util.ease(((t0 - 180.0) * 0.004 : F32)) : F32)
  Sky.packed(Sky.blend(Sky.tint(sky), Sky.blend(Sky.blend(dark, bright, light), Sky.tint(v), F32.clamp((t0 * 0.0018 : F32), 0.0, 0.6)), ((1.0 - tr) * fade : F32)))

def marched(+v: U32, +sky: U32, +t0: F32, +wx: F32, +dx: F32, +dy: F32, +dz: F32, +lx: F32, +ly: F32, +lz: F32, +sg: F32, r: Array<U32> & Puff) -> Array<U32> & U32:
  (w, p) = r
  (w, puffed(v, sky, t0, wx, dx, dy, dz, lx, ly, lz, sg, p))

# a sky pixel's clouds, over the sky it shows with its heavens, marched
# from the slab's bottom, whose first read ends no step (e0 far under the
# ramp); a ray too flat to reach the slab near enough has faded before it
def over(on: Bool, w: Array<U32>, +fm: U32, +ck: Now, +v: U32, +ln: Util.Line, +lx: F32, +ly: F32, +lz: F32, +sg: F32, +sky: U32) -> Array<U32> & U32:
  match on:
    case False{}:
      (w, sky)
    case True{}:
      Util.Line{ox, oy, oz, dx, dy, dz} = ln
      +wx = heavy(ck)
      +up = F32.max(dy, 0.02)
      +t0 = ((bottom() - oy) / up : F32)
      +dt = (1.0 / up : F32)
      +x = (ox + blown(fm, clock(ck)) + dx * t0 : F32)
      +z = (oz + corner_z(fm) + dz * t0 : F32)
      +ax = (sg * lx * 5.0 : F32)
      +az = (sg * lz * 5.0 : F32)
      +k = (dt * sigma(wx) : F32)
      +detail = F32.clamp((1.6 - dt * 0.15 : F32), 0.0, 1.0)
      marched(v, sky, t0, wx, dx, dy, dz, lx, ly, lz, sg,
        march(17n, x, 0.0, z, (dx * dt : F32), (dz * dt : F32), ax, az, k, detail, bias(wx), 1.0, 0.0, 0.0,
          coverage(w, x, z, ax, az, 0.0, k, detail, bias(wx), (0.0 - 1000000.0 : F32))))

def through_fin(+k: F32, r: Array<U32> & F32) -> Array<U32> & F32:
  (w, c) = r
  (w, F32.exp((0.0 - k * c : F32)))

# the share of the sun's light the cloud over (x, y, z) lets through along
# the sun's line, through its whole height
def through(on: Bool, w: Array<U32>, +fm: U32, +ck: Now, +x: F32, +y: F32, +z: F32, +lx: F32, +ly: F32, +lz: F32) -> Array<U32> & F32:
  match on:
    case False{}:
      (w, 1.0)
    case True{}:
      +t = ((middle() - y) / F32.max(ly, 0.05) : F32)
      through_fin((sigma(heavy(ck)) * (top() - bottom()) * 0.25 / F32.max(ly, 0.3) : F32), cover(w, fm, ck, x, z, (lx * t : F32), (lz * t : F32)))

def shade_fin(dark: Bool, r: Array<U32> & F32) -> Array<U32> & F32:
  (w, s) = r
  (w, Bool.pick(F32, dark, 0.6, (0.55 + 0.45 * s : F32)))

# the sun's light on a point under the clouds: 0.6 in a shadow (dark),
# else over the light a block's shadow leaves: a thin cloud dims it a
# little, a heavy one more than a block does
def shade(on: Bool, +fm: U32, +ck: Now, +x: F32, +y: F32, +z: F32, +lx: F32, +ly: F32, +lz: F32, r: Array<U32> & Bool) -> Array<U32> & F32:
  (w, +dark) = r
  shade_fin(dark, through(on && Bool.not(dark), w, fm, ck, x, y, z, lx, ly, lz))

def unveiled_fin(+wx: F32, +t: F32, r: Array<U32> & F32) -> Array<U32> & F32:
  (w, s) = r
  (w, ((1.0 - (1.0 - s) * (1.0 - Util.ease(((t - 180.0) * 0.004 : F32)))) * (1.0 - gloom(wx)) : F32))

# the share of the sun the clouds leave an eye at (x, y, z): what the
# cloud on its line lets through, as much as the sky shows that cloud (it
# fades into the haze from 180 blocks), under a heavy sky's veil
def unveiled(on: Bool, w: Array<U32>, +fm: U32, +ck: Now, +x: F32, +y: F32, +z: F32, +lx: F32, +ly: F32, +lz: F32) -> Array<U32> & F32:
  match on:
    case False{}:
      (w, 1.0)
    case True{}:
      unveiled_fin(heavy(ck), ((middle() - y) / F32.max(ly, 0.02) : F32), through(True{}, w, fm, ck, x, y, z, lx, ly, lz))

# the sky and its fog under the weather: a heavy one greys them, by day
# and by night
def overcast(on: Bool, +ck: Now, +ly: F32, c: Sky.Tint) -> Sky.Tint:
  match on:
    case False{}:
      c
    case True{}:
      Sky.blend(c, Sky.blend(Sky.Tint{24.0, 26.0, 32.0}, Sky.Tint{158.0, 164.0, 172.0}, Sky.daylight(ly)), gloom(heavy(ck)))

# the sky seen along (dx, dy, dz), and the fog's colour that way
def sky(+fl: U32, +ck: Now, +dx: F32, +dy: F32, +dz: F32, +lx: F32, +ly: F32, +lz: F32) -> U32:
  Sky.packed(overcast(Util.on(fl, Looks.clouds()), ck, ly, Sky.atmosphere(fl, dx, dy, dz, lx, ly, lz)))

# the sun, the moon and the stars on the sky s along (dx, dy, dz), which
# a heavy sky veils
def heavens(on: Bool, +fl: U32, +ck: Now, +s: U32, +dx: F32, +dy: F32, +dz: F32, +lx: F32, +ly: F32, +lz: F32) -> U32:
  match on:
    case False{}:
      Sky.bodies(fl, s, dx, dy, dz, lx, ly, lz)
    case True{}:
      Util.mix(Sky.bodies(fl, s, dx, dy, dz, lx, ly, lz), s, gloom(heavy(ck)))

# what a sky pixel shows: v, the sky that way, with its heavens and clouds
def above(w: Array<U32>, +fl: U32, +fm: U32, +ck: Now, +v: U32, +ln: Util.Line, +lx: F32, +ly: F32, +lz: F32) -> Array<U32> & U32:
  Util.Line{ox, oy, oz, dx, dy, dz} = ln
  over(Util.on(fl, Looks.clouds()) && ((bottom() - oy : F32) < (430.0 * F32.max(dy, 0.02) : F32) : F32), w, fm, ck, v, ln, lx, ly, lz, Sky.side(Sky.moon_on(fl), ly), heavens(Util.on(fl, Looks.clouds()), fl, ck, v, dx, dy, dz, lx, ly, lz))

# the clouds a mirror at (ox, oy, oz) shows along (dx, dy, dz), over the
# sky it shows: one read of their broad coverage where the ray crosses
# the slab's middle, through the cloud's height along the ray and lit
# halfway, in place of the sixteen steps a sky pixel marches
def glimpse_fin(+wx: F32, +v: U32, +up: F32, +t0: F32, +dx: F32, +dy: F32, +dz: F32, +lx: F32, +ly: F32, +lz: F32, +sg: F32, +sky: U32,
                r: Array<U32> & F32) -> Array<U32> & U32:
  (w, c) = r
  +tr = F32.exp((0.0 - sigma(wx) * c * (top() - bottom()) / up : F32))
  (w, puffed(v, sky, t0, wx, dx, dy, dz, lx, ly, lz, sg, Puff{tr, (1.0 - tr : F32), (0.6 * (1.0 - tr) : F32)}))

def glimpsed(on: Bool, w: Array<U32>, +fm: U32, +ck: Now, +v: U32, +ln: Util.Line, +lx: F32, +ly: F32, +lz: F32, +sg: F32, +sky: U32) -> Array<U32> & U32:
  match on:
    case False{}:
      (w, sky)
    case True{}:
      Util.Line{ox, oy, oz, dx, dy, dz} = ln
      +up = F32.max(dy, 0.02)
      +t0 = ((middle() - oy) / up : F32)
      glimpse_fin(heavy(ck), v, up, t0, dx, dy, dz, lx, ly, lz, sg, sky, cover(w, fm, ck, ox, oz, (dx * t0 : F32), (dz * t0 : F32)))

# what a mirror at (ox, oy, oz) shows of the sky along (dx, dy, dz): the
# sky, its heavens and a glimpse of the clouds
def mirrored(w: Array<U32>, +fl: U32, +fm: U32, +ck: Now, +ln: Util.Line, +lx: F32, +ly: F32, +lz: F32) -> Array<U32> & U32:
  Util.Line{ox, oy, oz, dx, dy, dz} = ln
  +s = sky(fl, ck, dx, dy, dz, lx, ly, lz)
  glimpsed(Util.on(fl, Looks.clouds()), w, fm, ck, s, ln, lx, ly, lz, Sky.side(Sky.moon_on(fl), ly), heavens(Util.on(fl, Looks.clouds()), fl, ck, s, dx, dy, dz, lx, ly, lz))

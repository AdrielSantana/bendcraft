import Base
import ./util.bend as Util
import ./heights.bend as Heights
import ./looks.bend as Looks

# Colours are functions of world ray direction and sun height, so turning
# the camera never drags the horizon or the stars along with the screen.
def daylight(+sy: F32) -> F32:
  Util.ease(((sy + 0.12) * 3.4 : F32))

# Colours in floats, a channel a word, 0 to 255 or a factor of one: a
# chain of mixes packs its colour once, at its end (packed)
type Tint is Data:
  Tint{r: F32, g: F32, b: F32}

def blend(a: Tint, b: Tint, +f: F32) -> Tint:
  Tint{+ar, +ag, +ab} = a
  Tint{+br, +bg, +bb} = b
  Tint{(ar + (br - ar) * f : F32), (ag + (bg - ag) * f : F32), (ab + (bb - ab) * f : F32)}

def tint(+c: U32) -> Tint:
  Tint{U32.to_f32((c / 65536 : U32)), U32.to_f32((c / 256 % 256 : U32)), U32.to_f32((c % 256 : U32))}

def packed(t: Tint) -> U32:
  Tint{r, g, b} = t
  Util.rgb(Util.near(r), Util.near(g), Util.near(b))

def gradient(on: Bool, +dy: F32, +sy: F32) -> Tint:
  match on:
    case False{}:
      Tint{130.0, 170.0, 235.0}
    case True{}:
      +day = daylight(sy)
      blend(blend(Tint{18.0, 24.0, 44.0}, Tint{185.0, 212.0, 236.0}, day), blend(Tint{5.0, 9.0, 24.0}, Tint{65.0, 125.0, 206.0}, day),
        F32.sqrt(F32.clamp(dy, 0.0, 1.0)))

# the sun's colour, orange as it sets, warm white overhead
def sunshine(+sy: F32) -> Tint:
  blend(Tint{255.0, 164.0, 83.0}, Tint{255.0, 247.0, 216.0}, F32.clamp((sy * 2.0 : F32), 0.0, 1.0))

def sun_colour(+sy: F32) -> U32: packed(sunshine(sy))

# THE BODY that lights the world: the sun, or once it has set the moon
# (with the moon's look on, Looks.moon), from opposite it
def moon_on(+fl: U32) -> Bool: Util.on(fl, Looks.moon())

def moonlit(+sy: F32) -> Bool: (sy < (0.0 - 0.02) : F32)

# the body's direction is the sun's times this
def side(moon: Bool, +sy: F32) -> F32: Bool.pick(F32, moon && moonlit(sy), (0.0 - 1.0 : F32), 1.0)

# the body's height over the horizon
def up(moon: Bool, +sy: F32) -> F32: (side(moon, sy) * sy : F32)

# how bright the body is as it sets or rises, the moon a third of the sun
def strength(moon: Bool, +sy: F32) -> F32:
  (F32.clamp(((sy + 0.02) * 25.0 : F32), 0.0, 1.0) + Bool.pick(F32, moon, 0.35, 0.0) * F32.clamp(((0.0 - sy - 0.02) * 5.0 : F32), 0.0, 1.0) : F32)

# its light's colour, the moon's a cool white
def body_colour(+sy: F32) -> U32: Bool.pick(U32, moonlit(sy), Util.rgb(196, 212, 240), sun_colour(sy))

# how brightly the world is lit, of the day's: the moon lifts the night
def level(moon: Bool, +sy: F32) -> F32:
  +day = daylight(sy)
  (0.18 + 0.82 * day + Bool.pick(F32, moon, 0.3, 0.0) * (1.0 - day) : F32)

def glow(on: Bool, c: Tint, +dx: F32, +dy: F32, +dz: F32,
         +sx: F32, +sy: F32, +sz: F32) -> Tint:
  match on:
    case False{}:
      c
    case True{}:
      +h = F32.clamp((1.0 - F32.abs(dy) * 4.0 : F32), 0.0, 1.0)
      +warm = F32.clamp((1.0 - F32.abs(sy) * 3.0 : F32), 0.0, 1.0)
      +toward = F32.clamp((0.5 + 0.5 * (dx * sx + dz * sz) : F32), 0.0, 1.0)
      blend(c, blend(Tint{90.0, 38.0, 58.0}, Tint{255.0, 153.0, 83.0}, daylight(sy)), (h * h * warm * (0.18 + 0.72 * toward * toward) : F32))

# The sun's halo in the air (bit 18): the light the haze scatters to the
# eye around the sun, a tight glare and a wide glow, fading as it sets.
# The fog takes it too, so what stands against the sun melts into a
# bright haze.
def halo(on: Bool, c: Tint, +dx: F32, +dy: F32, +dz: F32,
         +sx: F32, +sy: F32, +sz: F32) -> Tint:
  match on:
    case False{}:
      c
    case True{}:
      +d = (F32.clamp((dx * sx + dy * sy + dz * sz : F32), 0.0, 1.0) - 1.0 : F32)
      +up = F32.clamp(((sy + 0.06) * 8.0 : F32), 0.0, 1.0)
      blend(blend(c, sunshine(sy), F32.clamp((0.35 * F32.exp((d * 14.0 : F32)) * up : F32), 0.0, 1.0)),
        Tint{255.0, 246.0, 226.0}, F32.clamp((0.75 * F32.exp((d * 900.0 : F32)) * up : F32), 0.0, 1.0))

# The full moon's sky (with the moon on): the night's blue lifted and a
# wide glow around the moon, which the fog takes too.
def moonsky(on: Bool, c: Tint, +dx: F32, +dy: F32, +dz: F32, +sx: F32, +sy: F32, +sz: F32) -> Tint:
  match on:
    case False{}:
      c
    case True{}:
      +k = F32.clamp(((0.0 - sy - 0.02) * 5.0 : F32), 0.0, 1.0)
      +d = (F32.clamp((0.0 - (dx * sx + dy * sy + dz * sz) : F32), 0.0, 1.0) - 1.0 : F32)
      blend(blend(c, Tint{48.0, 68.0, 116.0}, (0.5 * k : F32)), Tint{160.0, 176.0, 206.0}, F32.clamp((0.35 * F32.exp((d * 10.0 : F32)) * k : F32), 0.0, 1.0))

# The fog samples this atmosphere alone, never a sun, moon or star disc.
def atmosphere(+fl: U32, +dx: F32, +dy: F32, +dz: F32, +sx: F32, +sy: F32, +sz: F32) -> Tint:
  moonsky(moon_on(fl), halo(Util.on(fl, Looks.halo()), glow(Util.on(fl, Looks.horizon()), gradient(Util.on(fl, Looks.gradient()), dy, sy), dx, dy, dz, sx, sy, sz), dx, dy, dz, sx, sy, sz),
    dx, dy, dz, sx, sy, sz)

# The light's colour (bit 17), a factor a channel of a lit colour: the
# body's, the sun's warm white overhead and gold to orange as it sets or
# the moon's silver, and the sky's in the shade, blue by day, violet at
# dusk, deeper under the moon,
# weighed by the sun a face takes (0.6, the shade, to 1, full sun). Each
# keeps about the brightness the light had: it changes colour, not
# strength.
def direct(+sy: F32) -> Tint:
  blend(blend(Tint{1.3, 1.06, 0.72}, Tint{1.05, 1.0, 0.93}, Util.ease((sy * 2.5 : F32))), Tint{0.84, 0.95, 1.2}, Bool.pick(F32, moonlit(sy), 1.0, 0.0))

def skylight(+sy: F32) -> Tint:
  blend(blend(Tint{0.78, 0.88, 1.26}, Tint{0.9, 0.97, 1.14}, daylight(sy)), Tint{0.95, 0.9, 1.1},
    (0.7 * F32.clamp((1.0 - F32.abs(sy) * 3.0 : F32), 0.0, 1.0) : F32))

def light(on: Bool, +sun: F32, +sy: F32) -> Tint:
  match on:
    case False{}:
      Tint{1.0, 1.0, 1.0}
    case True{}:
      blend(skylight(sy), direct(sy), F32.clamp(((sun - 0.6) * 2.5 : F32), 0.0, 1.0))

def tinted(+c: U32, t: Tint) -> U32:
  Tint{+r, +g, +b} = t
  Util.rgb(Util.scale((c / 65536 : U32), r), Util.scale((c / 256 % 256 : U32), g), Util.scale((c % 256 : U32), b))

# k of the light t over a colour c, as a screen adds it (Util.screen)
def screened(+c: U32, +k: F32, t: Tint) -> U32:
  Tint{r, g, b} = t
  Util.rgb(Util.screen((c / 65536 : U32), (k * r : F32)), Util.screen((c / 256 % 256 : U32), (k * g : F32)), Util.screen((c % 256 : U32), (k * b : F32)))

# the sun a face takes: of what reaches it (lit, a shadow's 0.6 or the
# clouds' share), with the light's colour on, less where the sun grazes
# the face (ndl, the cosine of its angle to the face's normal)
def sunned(on: Bool, +lit: F32, +ndl: F32) -> F32:
  Bool.pick(F32, on, (0.6 + (lit - 0.6) * F32.clamp((0.4 + ndl * 1.5 : F32), 0.0, 1.0) : F32), lit)

def sun(on: Bool, +c: U32, +dot: F32, +dy: F32, +sy: F32) -> U32:
  match on:
    case False{}:
      c
    case True{}:
      +disc = F32.clamp(((dot - 0.99935) * 16000.0 : F32), 0.0, 1.0)
      +above = F32.clamp((dy * 500.0 : F32), 0.0, 1.0)
      Util.mix(c, sun_colour(sy), (disc * above : F32))

# A hash of a stereographic sky lattice gives fixed, sparse stars without
# a seam at an azimuth wrap. Jitter keeps the lattice out of the picture.
def star_hash(+i: U32, +j: U32) -> U32:
  Util.hash(i, j, 1)

def stars(on: Bool, +c: U32, +dx: F32, +dy: F32, +dz: F32, +sy: F32) -> U32:
  match on:
    case False{}:
      c
    case True{}:
      +u = ((dx / (1.0 + F32.max(dy, 0.0)) + 1.0) * 110.0 : F32)
      +v = ((dz / (1.0 + F32.max(dy, 0.0)) + 1.0) * 110.0 : F32)
      +h = star_hash(F32.to_u32(u), F32.to_u32(v))
      +x = (Util.fracf(u) - (0.2 + 0.6 * U32.to_f32((h / 32 % 256 : U32)) / 255.0) : F32)
      +y = (Util.fracf(v) - (0.2 + 0.6 * U32.to_f32((h / 8192 % 256 : U32)) / 255.0) : F32)
      +spot = F32.clamp((1.0 - (x * x + y * y) * 32.0 : F32), 0.0, 1.0)
      +fade = (F32.clamp(((0.0 - sy - 0.08) * 4.0 : F32), 0.0, 1.0) * F32.clamp((dy * 8.0 : F32), 0.0, 1.0) : F32)
      +lit = Bool.pick(F32, U32.is_eq((h % 23 : U32), 0), (spot * fade : F32), 0.0)
      Util.mix(c, Util.rgb(210, 223, 245), lit)

def moon(on: Bool, +c: U32, +dot: F32, +dx: F32, +dy: F32, +dz: F32, +sy: F32) -> U32:
  match on:
    case False{}:
      c
    case True{}:
      +disc = F32.clamp(((0.0 - dot - 0.9989) * 12000.0 : F32), 0.0, 1.0)
      +above = F32.clamp((dy * 500.0 : F32), 0.0, 1.0)
      +night = F32.clamp(((0.0 - sy) * 5.0 : F32), 0.0, 1.0)
      +mark = star_hash(F32.to_u32(((dx + 1.0) * 180.0 : F32)), F32.to_u32(((dz + 1.0) * 180.0 : F32)))
      +colour = Util.mix(Util.rgb(153, 173, 196), Util.rgb(224, 231, 240), (U32.to_f32((mark % 256 : U32)) / 255.0 : F32))
      Util.mix(c, colour, (disc * above * night : F32))

def bodies(+fl: U32, +c: U32, +dx: F32, +dy: F32, +dz: F32, +sx: F32, +sy: F32, +sz: F32) -> U32:
  +dot = (dx * sx + dy * sy + dz * sz : F32)
  +field = stars(Util.on(fl, Looks.stars()) && (sy < (0.0 - 0.08) : F32), c, dx, dy, dz, sy)
  +sunlit = sun(Util.on(fl, Looks.sun()), field, dot, dy, sy)
  moon(moon_on(fl) && (sy < 0.0 : F32), sunlit, dot, dx, dy, dz, sy)

# how thick the low mist is at a height: whole from 8 blocks under the sea,
# none from 12 over it
def mist(y: F32) -> F32:
  F32.clamp(((Heights.level() + 12.0 - y) / 20.0 : F32), 0.0, 1.0)

# The average endpoint density approximates the mist. Its amount
# and distance haze compose as transmittances, staying in [0,1]. A 120-block
# fade hides the far walk's end: the walk stops there (Walk.far).
def height_fog(on: Bool, +t: F32, +oy: F32, +hy: F32) -> F32:
  match on:
    case False{}:
      0.0
    case True{}:
      F32.clamp((t * (mist(oy) + mist(hy)) / 90.0 : F32), 0.0, 1.0)

# the distance at which the fog is whole: a far walk ends there
def reach() -> F32: 120.0

def fog(+fl: U32, +t: F32, +oy: F32, +hy: F32) -> F32:
  +d = Bool.pick(F32, Util.on(fl, Looks.fog()), F32.clamp((t / reach() : F32), 0.0, 1.0), 0.0)
  +h = height_fog(Util.on(fl, Looks.height_fog()), t, oy, hy)
  (1.0 - (1.0 - d * d) * (1.0 - h) : F32)

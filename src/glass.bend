import Base
import ./util.bend as Util
import ./noise.bend as Noise
import ./skin.bend as Skin

# THE ICE AS THE EYE SEES IT: into it. Everything here is in the frame of the
# face the ray met, u and v along it as a skin's are and n out of it, in blocks.
# The ray bends at the surface and goes on through the ice and the water under
# it to what is solid (Walk.walk_from, ~clear), whose colour the ice drinks;
# on the way it meets what stands in the ice, read from a skin at three
# depths: the cracks' sheets, where a signed distance changes sign between two,
# and the bubbles, a cone cut by each. Over them lie the cracks' mouths, a
# little snow, the world's mirror and the sun's glint.

type Vec is Data:
  Vec{u: F32, v: F32, n: F32}

def dot(a: Vec, b: Vec) -> F32:
  Vec{u, v, n} = a
  Vec{x, y, z} = b
  (u * x + v * y + n * z : F32)

def unit(a: Vec) -> Vec:
  Vec{+u, +v, +n} = a
  +k = (1.0 / F32.sqrt(F32.max((u * u + v * v + n * n : F32), 0.000001)) : F32)
  Vec{(u * k : F32), (v * k : F32), (n * k : F32)}

def up(a: Vec) -> F32:
  Vec{u, v, n} = a
  F32.max(n, 0.0)

# a + b k
def plus(a: Vec, b: Vec, +k: F32) -> Vec:
  Vec{u, v, n} = a
  Vec{x, y, z} = b
  Vec{(u + x * k : F32), (v + y * k : F32), (n + z * k : F32)}

# the face the ray met: where on it, in the world's blocks, the ray, the light,
# how far from the eye, how wide a pixel is there, and whether it is a top
# (1) or a side (0)
type Pane is Data:
  Pane{pu: F32, pv: F32, d: Vec, l: Vec, t: F32, wide: F32, lake: F32}

# ---------- a read of a skin, all four of its bytes ----------
type Tap is Data:
  Tap{r: F32, g: F32, b: F32, h: F32}

def byte(+word: U32, +part: U32) -> F32: U32.to_f32((word / part % 256 : U32))

def channel(f: Util.Four, +part: U32, +fu: F32, +fv: F32) -> F32:
  Util.Four{a, b, c, d} = f
  (Util.across(byte(a, part), byte(b, part), byte(c, part), byte(d, part), fu, fv) * 0.003921569 : F32)

# its slopes along u and v, a texel
def slope_u(f: Util.Four, +part: U32, +fv: F32) -> F32:
  Util.Four{a, b, c, d} = f
  (Util.rise(byte(a, part), byte(b, part), byte(c, part), byte(d, part), fv) * 0.003921569 : F32)

def slope_v(f: Util.Four, +part: U32, +fu: F32) -> F32:
  Util.Four{a, b, c, d} = f
  (Util.rise(byte(a, part), byte(c, part), byte(b, part), byte(d, part), fu) * 0.003921569 : F32)

def tap(+f: Util.Four, +fu: F32, +fv: F32) -> Tap:
  Tap{channel(f, 65536, fu, fv), channel(f, 256, fu, fv), channel(f, 1, fu, fv), channel(f, 16777216, fu, fv)}

# the four words about (u, v), in tiles, of a skin's level l, and where among
# them it is
type Patch is Data:
  Patch{f: Util.Four, fu: F32, fv: F32}

def patch_fin(+fu: F32, +fv: F32, r: Array<U32> & Util.Four) -> Array<U32> & Patch:
  (w, f) = r
  (w, Patch{f, fu, fv})

def patch(w: Array<U32>, +skin: U32, +l: U32, +u: F32, +v: F32) -> Array<U32> & Patch:
  +n = U32.to_f32(Skin.side(l))
  +x = ((u + 8.0) * n : F32)
  +y = ((v + 8.0) * n : F32)
  patch_fin(Skin.part(x), Skin.part(y), Skin.corners(w, Skin.begin(skin, l), Skin.side(l), x, y))

def tapped(p: Patch) -> Tap:
  Patch{f, fu, fv} = p
  tap(f, fu, fv)

# ---------- the surface ----------
# how far from an edge the frost may reach, in blocks
def edge() -> F32: 0.05

# What the face is like there: (qu, qv) where its skins are read, pushed by a
# wide field k so that no two tiles look alike; how strong each family of cracks
# is; the snow on it, with a thin frost by an edge that meets the air (rim, 1 at
# the edge), and its lines; and its normals, the long waves' alone,
# which bends the ray, and with the grit, which the light and the mirror see.
type Face is Data:
  Face{qu: F32, qv: F32, sa: F32, sb: F32, k: F32, dust: F32, frost: F32, lines: F32, smooth: Vec, rough: Vec}

def field_at(p: Pane, w: Array<U32>) -> Array<U32> & Patch:
  Pane{pu, pv, d, l, t, +wide, lake} = p
  patch(w, 9, Skin.level((wide * 8.0 : F32)), (pv * 0.03125 : F32), (pu * 0.03125 : F32))

def field(f: Patch) -> F32:
  Patch{f4, +fu, +fv} = f
  channel(f4, 1, fu, fv)

def pushed_u(+pu: F32, +k: F32) -> F32: (pu + 4.0 * (k - 0.5) : F32)
def pushed_v(+pv: F32, +k: F32) -> F32: (pv + 9.0 * (k - 0.5) * (k - 0.5) : F32)

# the white along an edge, whose width the dust says: `away` of a block from it
def rime(+away: F32, +dust: F32, +wide: F32) -> F32:
  +w = (0.008 + 0.03 * dust : F32)
  (F32.clamp(((w - away) / F32.max(wide, 0.01) + 0.5 : F32), 0.0, 1.0) * F32.clamp((2.0 * w / wide : F32), 0.0, 1.0) : F32)

def face_fin(p: Pane, +rim: F32, +k: F32, +n: F32, +f: Util.Four, +fu: F32, +fv: F32, s: Tap) -> Face:
  Pane{+pu, +pv, d, l, t, +wide, +lake} = p
  Tap{+dust, lines, blue, high} = s
  +band = F32.abs((2.0 * Util.fracf((3.0 * k : F32)) - 1.0 : F32))
  +frost = F32.max(Noise.step(0.0, 0.4, (4.0 * (k - F32.lerp(0.76, 0.63, lake)) + 1.2 * (dust - 0.5) : F32)), (0.6 * rime((edge() * (1.0 - rim) : F32), dust, wide) : F32))
  +wave = (F32.lerp(0.045, 0.0014, lake) * n : F32)
  +grit = (0.015 * F32.lerp(0.05, 0.9, frost) * n : F32)
  +wu = (slope_u(f, 1, fv) * wave : F32)
  +wv = (slope_v(f, 1, fu) * wave : F32)
  Face{pushed_u(pu, k), pushed_v(pv, k), Noise.step(0.05, 0.6, band), Noise.step(0.05, 0.6, (1.0 - band : F32)), k, dust, frost, lines,
    unit(Vec{(0.0 - wu : F32), (0.0 - wv : F32), 1.0}),
    unit(Vec{(0.0 - wu - slope_u(f, 16777216, fv) * grit : F32), (0.0 - wv - slope_v(f, 16777216, fu) * grit : F32), 1.0})}

def face(p: Pane, +rim: F32, +k: F32, +l: U32, f: Patch) -> Face:
  Patch{+f4, +fu, +fv} = f
  face_fin(p, rim, k, U32.to_f32(Skin.side(l)), f4, fu, fv, tap(f4, fu, fv))

# the ray bent into the ice, 1.31 to 1
def bent(d: Vec, s: Vec) -> Vec:
  Vec{+x, +y, +z} = d
  Vec{+a, +b, +c} = s
  +cn = F32.clamp((0.0 - (x * a + y * b + z * c) : F32), 0.02, 1.0)
  unit(plus(Vec{(x * 0.7633588 : F32), (y * 0.7633588 : F32), (z * 0.7633588 : F32)}, Vec{a, b, c}, (cn * 0.7633588 - F32.sqrt((1.0 - (1.0 - cn * cn) * 0.5827 : F32)) : F32)))

# ---------- what stands in it ----------
# all that is white in it and on it
def white() -> Noise.Rgb: Noise.Rgb{188.0, 209.0, 228.0}

def drunk(c: Noise.Rgb, +x: F32) -> Noise.Rgb:
  Noise.Rgb{r, g, b} = c
  Noise.Rgb{(r * F32.exp((0.0 - 0.26 * x : F32)) : F32), (g * F32.exp((0.0 - 0.105 * x : F32)) : F32), (b * F32.exp((0.0 - 0.08 * x : F32)) : F32)}

def times(a: Noise.Rgb, b: Noise.Rgb) -> Noise.Rgb:
  Noise.Rgb{r, g, bl} = a
  Noise.Rgb{x, y, z} = b
  Noise.Rgb{(r * x : F32), (g * y : F32), (bl * z : F32)}

def added(a: Noise.Rgb, b: Noise.Rgb, +k: F32) -> Noise.Rgb:
  Noise.Rgb{r, g, bl} = a
  Noise.Rgb{x, y, z} = b
  Noise.Rgb{(r + x * k : F32), (g + y * k : F32), (bl + z * k : F32)}

# A sheet of a family that leans, between the depths z0 and z1, the ray `run`
# long between them and a and b from it at each: laid white over the colour,
# the whiter the nearer to edge on.
def sheet(c: Noise.Rgb, +white: Noise.Rgb, +a0: F32, +b0: F32, +lean: F32, +z0: F32, +z1: F32, +va: F32, +vb: F32, +strong: F32, +cosr: F32, +deepest: F32) -> Noise.Rgb:
  +a = (a0 - 0.5 - lean * z0 : F32)
  +b = (b0 - 0.5 - lean * z1 : F32)
  +k = (a / Util.rate((a - b : F32)) : F32)
  +at = (z0 + (z1 - z0) * k : F32)
  +v = (va + (vb - va) * k : F32)
  +run = (0.05 * (z1 - z0) / cosr : F32)
  +hide = F32.clamp((1.6 * run / F32.max(F32.abs((a - b : F32)), run) * strong * (0.35 + 1.1 * v) * Noise.step(0.0, 0.35, (1.1 * v - at + 0.1 : F32)) : F32), 0.0, 0.9)
  Noise.blend(c, drunk(white, (at / cosr : F32)), Bool.pick(F32, (k >= 0.0 : F32) && (k < 1.0 : F32) && (at < deepest : F32), hide, 0.0))

# the bubbles the depth z cuts, c how high up their cones
def disc(col: Noise.Rgb, +white: Noise.Rgb, +cone: F32, +c: F32, +few: F32, +veil: F32, +z: F32, +cosr: F32, +deepest: F32, +near: F32) -> Noise.Rgb:
  +x = (cone - c - few : F32)
  +rim = (1.0 - Noise.step(0.0, 0.22, x) : F32)
  +hide = (F32.clamp((Noise.step(0.0, 0.06, x) * (0.3 + 0.25 * rim + 0.45 * F32.clamp((2.0 * cone - 1.0 : F32), 0.0, 1.0) + 0.5 * veil) * (1.0 - 0.3 * z) : F32), 0.0, 0.95) * near : F32)
  Noise.blend(col, Noise.lit(drunk(white, (1.2 * z / cosr : F32)), (0.84 + 0.1 * rim - 0.15 * z : F32)), Bool.pick(F32, (z < deepest : F32), hide, 0.0))

# where the ray is z under the face, in tiles of the deep skin, four blocks
def sunk(+q: F32, +r: F32, +z: F32) -> F32: ((q + r * z) * 0.25 : F32)

def z0() -> F32: 0.04
def z1() -> F32: 0.36
def z2() -> F32: 0.85

# what is read of it at the three
type Core is Data:
  Core{a: Tap, b: Tap, c: Tap}

def core_fin(a: Tap, b: Tap, r: Array<U32> & Patch) -> Array<U32> & Core:
  (w, c) = r
  (w, Core{a, b, tapped(c)})

def core_go(+l: U32, +qu: F32, +qv: F32, +ru: F32, +rv: F32, a: Tap, r: Array<U32> & Patch) -> Array<U32> & Core:
  (w, b) = r
  core_fin(a, tapped(b), patch(w, 8, l, sunk(qu, ru, z2()), sunk(qv, rv, z2())))

def core_on(+l: U32, +qu: F32, +qv: F32, +ru: F32, +rv: F32, r: Array<U32> & Patch) -> Array<U32> & Core:
  (w, a) = r
  core_go(l, qu, qv, ru, rv, tapped(a), patch(w, 8, l, sunk(qu, ru, z1()), sunk(qv, rv, z1())))

# the first of them alone
def crust(p: Pane, fc: Face, w: Array<U32>) -> Array<U32> & Patch:
  Pane{pu, pv, d, l, t, wide, lake} = p
  Face{qu, qv, sa, sb, k, dust, frost, lines, smooth, rough} = fc
  patch(w, 8, Skin.level((wide * 64.0 : F32)), (qu * 0.25 : F32), (qv * 0.25 : F32))

# how steeply a ray goes down
def steep(r: Vec) -> F32:
  Vec{u, v, n} = r
  F32.max((0.0 - n : F32), 0.01)

def core(p: Pane, fc: Face, +r: Vec, w: Array<U32>) -> Array<U32> & Core:
  Pane{pu, pv, d, l, t, wide, lake} = p
  Face{+qu, +qv, sa, sb, k, dust, frost, lines, smooth, rough} = fc
  Vec{u, v, n} = r
  +along = (1.0 / steep(r) : F32)
  +ru = (u * along : F32)
  +rv = (v * along : F32)
  +lod = Skin.level((wide * 64.0 : F32))
  core_on(lod, qu, qv, ru, rv, patch(w, 8, lod, sunk(qu, ru, z0()), sunk(qv, rv, z0())))

# the colour `end` the ray ends at, after `wet` blocks of ice, water twice, and
# `in` of ice alone, and what stood before it, the deepest first. Whole
# stretches of the ice hold no bubbles (few, by the field k).
def within(end: Noise.Rgb, +e: Noise.Rgb, +wet: F32, +in: F32, +cosr: F32, +t: F32, +k: F32, +sa: F32, +sb: F32, +lake: F32, a: Tap, b: Tap, c: Tap) -> Noise.Rgb:
  Tap{+a0, +b0, +c0, +v0} = a
  Tap{+a1, +b1, +c1, +v1} = b
  Tap{+a2, +b2, +c2, +v2} = c
  +white = times(white(), e)
  +deepest = (in * cosr : F32)
  +few = (0.5 * Noise.step(0.3, 0.7, F32.abs((2.0 * Util.fracf((5.0 * k : F32)) - 1.0 : F32))) + 0.15 * (1.0 - lake) : F32)
  +near = F32.clamp(((24.0 - t) * 0.1 : F32), 0.0, 1.0)
  +inked = (1.0 - F32.exp((0.0 - 0.12 * wet : F32)) : F32)
  +milk = (1.0 - F32.exp((0.0 - F32.min(in, 1.5) * (0.04 + 0.4 * Noise.step(0.35, 1.0, v1) * sa) : F32)) : F32)
  disc(sheet(sheet(disc(sheet(sheet(disc(
    Noise.blend(added(drunk(end, wet), times(Noise.Rgb{7.0, 29.0, 35.0}, e), inked), times(Noise.Rgb{98.0, 124.0, 133.0}, e), milk),
      white, c2, 0.04, few, v2, z2(), cosr, deepest, near),
      white, a1, a2, 0.55, z1(), z2(), v1, v2, sa, cosr, deepest), white, b1, b2, (0.0 - 0.35 : F32), z1(), z2(), v1, v2, sb, cosr, deepest),
      white, c1, 0.2, few, v1, z1(), cosr, deepest, near),
      white, a0, a1, 0.55, z0(), z1(), v0, v1, sa, cosr, deepest), white, b0, b1, (0.0 - 0.35 : F32), z0(), z1(), v0, v1, sb, cosr, deepest),
      white, c0, 0.42, few, v0, z0(), cosr, deepest, near)

# ---------- the skin over it ----------
# A crack's mouth, white and as wide as its sheet is thick; where the veil is
# thin it closes, and the crack goes on under the face alone.
def mouth(+wide: F32, +thin: F32, +a: F32, +strong: F32, +veil: F32) -> F32:
  +core = (F32.clamp(((thin - a) / wide + 0.5 : F32), 0.0, 1.0) * F32.clamp((6.0 * thin / wide : F32), 0.15, 1.0) + 0.22 * F32.clamp((1.0 - a / (5.0 * thin) : F32), 0.0, 1.0) : F32)
  F32.clamp((Noise.step(0.35, 0.65, veil) * (0.2 + 0.8 * strong) * (0.5 + 0.7 * veil) * core : F32), 0.0, 0.92)

def mouths(p: Pane, fc: Face, a: Tap) -> F32:
  Pane{pu, pv, d, l, +t, +wide, lake} = p
  Face{qu, qv, +sa, +sb, k, +dust, frost, +lines, smooth, rough} = fc
  Tap{a0, b0, c0, +veil} = a
  +thin = ((0.003 + 0.024 * veil * veil) * dust * dust : F32)
  +off = (0.03 * (dust - 0.5) : F32)
  (F32.clamp(((56.0 - t) * 0.045454547 : F32), 0.0, 1.0) * F32.max((0.6 * lines : F32), F32.max(mouth(wide, thin, F32.abs((a0 - 0.5 - 0.022 + off : F32)), sa, veil), mouth(wide, thin, F32.abs((b0 - 0.5 + 0.014 + off : F32)), sb, veil))) : F32)

# The ice's colour but for its mirror: what the eye sees in it, past 34 blocks
# what all of it comes to, and the cracks' mouths.
def skin(col: Noise.Rgb, +e: Noise.Rgb, +mouths: F32, +k: F32, +t: F32) -> Noise.Rgb:
  Noise.blend(Noise.blend(Noise.lit(times(Noise.Rgb{36.0, 66.0, 76.0}, e), (1.0 + 0.6 * (k - 0.5) : F32)), col, F32.clamp(((34.0 - t) * 0.071428575 : F32), 0.0, 1.0)), times(white(), e), mouths)

# the ray the face sends back, kept over it as the water's is
def lifted(m: Vec) -> Vec:
  Vec{u, v, n} = m
  unit(Vec{u, v, F32.max(n, 0.02)})

def back(+d: Vec, +rough: Vec) -> Vec:
  lifted(plus(d, rough, (0.0 - 2.0 * dot(rough, d) : F32)))

def power(+x: F32, +k: F32) -> F32: F32.exp((k * F32.log(F32.max(x, 0.0001)) : F32))

# the mirror over it, the snow, and the sun's glint, `sun` of it let by
def over(col: Noise.Rgb, seen: Noise.Rgb, +e: Noise.Rgb, +frost: F32, +mouths: F32, +d: Vec, +rough: Vec, +l: Vec, +sun: F32) -> Noise.Rgb:
  +snow = F32.clamp(((0.5 + F32.max(dot(rough, l), 0.0) * sun) / (0.5 + up(l) * sun) : F32), 0.0, 2.0)
  +cn = F32.clamp((1.0 + dot(rough, d) : F32), 0.0, 1.0)
  +h = F32.clamp(dot(rough, unit(plus(l, d, (0.0 - 1.0 : F32)))), 0.0, 1.0)
  added(Noise.blend(Noise.blend(col, seen, ((0.02 + 0.98 * cn * cn * cn) * (1.0 - 0.9 * frost) * (1.0 - 0.5 * mouths) : F32)),
      Noise.lit(times(white(), e), snow), (0.94 * frost : F32)),
    Noise.lit(e, 255.0), (sun * (1.0 - frost) * (3.0 * power(h, 900.0) + 0.12 * power(h, 60.0)) : F32))

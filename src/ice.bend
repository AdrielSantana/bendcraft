import Base
import ./util.bend as Util
import ./noise.bend as Noise

# THE ICE'S SKINS. Two are not colours but what the clear ice is made of where
# a ray asks (src/glass.bend): its surface, and what stands in it. The third is
# packed ice, which no ray goes into, a skin like the other blocks'.

# ---------- the surface ----------
# A straight scratch in some of the cells laid along (0 - b, a), n across and m
# along, each with a slant, two ends and a depth of its own: h and g its
# hashes, (x, y) the place in the cell from its middle.
def stroke(+h: U32, +g: U32, +x: F32, +y: F32, +size: F32, +some: F32) -> F32:
  +far = (F32.abs((x - 0.9 * (Noise.low(h) - 0.5) * y - 0.4 * (Noise.high(h) - 0.5) : F32)) / size : F32)
  +end = (0.1 + 0.4 * Noise.low(g) * Noise.low(g) : F32)
  ((1.0 - Noise.step(0.0006, 0.0042, far)) * (1.0 - Noise.step((0.3 * end : F32), end, F32.abs(y))) * F32.clamp((1.0 - (1.0 - Noise.high(g)) / some : F32), 0.0, 1.0) : F32)

def strokes(+u: F32, +v: F32, +a: F32, +b: F32, +n: U32, +m: U32, +seed: U32, +some: F32) -> F32:
  +p = ((a * u + b * v) * U32.to_f32(n) : F32)
  +q = ((a * v - b * u) * U32.to_f32(m) : F32)
  +i = Noise.cell(p, n)
  +j = Noise.cell(q, m)
  stroke(Util.hash(i, j, seed), Util.hash(i, j, (seed + 1 : U32)), (Util.fracf(p) - 0.5 : F32), (Util.fracf(q) - 0.5 : F32), (U32.to_f32(n) * F32.sqrt((a * a + b * b : F32)) : F32), some)

def surface_fin(+frost: F32, +grain: F32, +cover: F32, +rub: F32, +some: F32, n: Noise.Near) -> U32:
  Noise.Near{far, edge, who} = n
  +hair = ((1.0 - Noise.step(0.0, 0.022, edge)) * some : F32)
  Noise.word((0.6 + 0.25 * (frost - 0.5) + 0.1 * (grain - 0.5) - 0.25 * hair - 0.1 * rub : F32),
    Noise.Rgb{(255.0 * frost : F32), (255.0 * F32.max((0.6 * hair : F32), (0.14 * rub : F32)) : F32), (255.0 * cover : F32)})

# red where a little snow lies first, green its hairlines and scratches, blue a
# smooth field, and its grit the relief
def surface(+u: F32, +v: F32) -> U32:
  +grain = Noise.value(u, v, 128, 128, 47)
  +a = (u + 0.05 * Noise.fbm(~3n, u, v, 5, 5, 61, 0.5) : F32)
  +b = (v + 0.05 * Noise.fbm(~3n, u, v, 5, 5, 138, 0.5) : F32)
  surface_fin((0.5 + 0.8 * Noise.fbm(~6n, u, v, 4, 7, 41, 0.8) + 0.25 * (grain - 0.5) : F32), grain,
    (0.5 + 0.55 * Noise.fbm(~3n, u, v, 3, 3, 31, 0.5) + 0.35 * Noise.grad((2.0 * u + v : F32), (2.0 * v - u : F32), 1, 3, 5) : F32),
    F32.max(F32.max(strokes(u, v, 2.0, 1.0, 6, 1, 71, 0.6), strokes(u, v, 1.0, 2.0, 9, 2, 73, 0.5)), strokes(u, v, 3.0, (0.0 - 1.0 : F32), 5, 2, 79, 0.6)),
    Noise.step(0.45, 0.65, Noise.value(a, b, 7, 7, 67)), Noise.cells(a, b, 4, 4, 63, 1.0))

# ---------- what stands in it ----------
# How far, in blocks, the nearest crack of a family is, whose sheets cross the
# tile k times along u and m along v: under 0 on its other side, so that two
# reads on a ray tell that it went through one, and where.
def folded(+x: F32) -> F32:
  Bool.pick(F32, (x < 0.5 : F32), x, Bool.pick(F32, (x < 1.5 : F32), (1.0 - x : F32), (x - 2.0 : F32)))

def sheets(+u: F32, +v: F32, +k: F32, +m: F32, +bend: F32, +seed: U32) -> F32:
  +at = (k * u + m * v + bend * Noise.grad(u, v, 2, 2, seed) + 0.22 * bend * Noise.fbm(~4n, u, v, 7, 7, (seed + 9 : U32), 0.55) : F32)
  (4.0 / F32.sqrt((k * k + m * m : F32)) * folded((Util.fracf((at * 0.5 : F32)) * 2.0 : F32)) : F32)

# A cone on a bubble's middle, 0 at its rim and cut flat at a height of its
# own, half or more: the lower, the thinner its white. n cells a side, some of
# them with one, few of them as wide as `big` blocks.
def bubble(+n: F32, +big: F32, +some: F32, c: Noise.Near) -> F32:
  Noise.Near{far, edge, +who} = c
  +r = Noise.low(who)
  +rare = (Noise.high(who) / some : F32)
  Bool.pick(F32, (rare < 1.0 : F32), F32.clamp((1.0 - far / (big * (0.2 + 0.8 * r * r * r) * n * 0.25) : F32), 0.0, (0.5 + 0.5 * rare : F32)), 0.0)

# red and green how far the two families' cracks are, half a block either way
# from the middle; blue the bubbles; the relief a veil, how white a sheet is
def deep(+u: F32, +v: F32) -> U32:
  +p = (u + 0.02 * Noise.fbm(~4n, u, v, 9, 9, 89, 0.5) : F32)
  +q = (v + 0.02 * Noise.fbm(~4n, u, v, 9, 9, 166, 0.5) : F32)
  +place = Noise.value(u, v, 4, 4, 95)
  Noise.word((0.5 + 0.45 * Noise.fbm(~4n, (u + 0.2 * Noise.fbm(~2n, u, v, 3, 3, 111, 0.5) : F32), v, 7, 7, 113, 0.65) + 0.5 * Noise.grad(u, v, 3, 3, 117) : F32),
    Noise.Rgb{(127.5 + 255.0 * sheets(u, v, 2.0, 2.0, 0.55, 11) : F32), (127.5 + 255.0 * sheets(u, v, 2.0, (0.0 - 4.0 : F32), 0.6, 23) : F32),
      (255.0 * F32.max((bubble(8.0, 0.22, 0.55, Noise.cells(p, q, 8, 8, 97, 0.9)) * Noise.step(0.6, 0.7, place) : F32), (bubble(34.0, 0.065, 0.9, Noise.cells(p, q, 34, 34, 101, 0.9)) * Noise.step(0.45, 0.75, place) : F32)) : F32)})

# ---------- packed ----------
# a pale band on one side of a break, hard at it and soft away from it
def band(+far: F32, +wide: F32) -> F32:
  +x = F32.clamp((1.0 - far / wide : F32), 0.0, 1.0)
  (x * x : F32)

# the white line of a break
def seam(+far: F32, +wide: F32) -> F32: (1.0 - Noise.step(0.001, wide, far) : F32)

# a bead of air in some of the cells, the more of them where `bare` is high
def bead(+bare: F32, c: Noise.Near) -> F32:
  Noise.Near{far, edge, +who} = c
  +r = Noise.low(who)
  ((1.0 - Noise.step(0.1, 0.3, (far / (0.4 + r * r) : F32))) * Noise.step(0.6, 0.8, (0.8 * bare + 0.6 * (Noise.high(who) - 0.3) : F32)) : F32)

def frozen(+tone: F32) -> Noise.Rgb:
  Noise.on(Noise.on(Noise.of(3301254), tone, 0.1, 0.5, 5669540), tone, 0.5, 0.9, 9416648)

# its height and its colour: a film of snow, this old, over ice of this tone,
# with its lines and its beads
def packed_fin(+high: F32, +tone: F32, +fine: F32, +line: F32, +bead: F32, +old: F32, +grain: F32) -> U32:
  +snow = (0.45 * Noise.step(0.35, 0.9, old) : F32)
  Noise.word((0.5 + 0.3 * snow * old + 0.25 * fine + high + 0.05 * grain * snow - 0.05 * line : F32),
    Noise.blend(Noise.blend(frozen(tone), Noise.of(12506086), F32.clamp((0.72 * line + 0.5 * bead : F32), 0.0, 1.0)), Noise.of(12110559), (0.9 * snow : F32)))

# The ice is broken into large facets, each showing the clouds of a place of its
# own, as the planes inside ice do, and every other one (two) is broken again.
def facets(+u: F32, +v: F32, +some: F32, +fine: F32, +bead: F32, +old: F32, big: Noise.Near, small: Noise.Near) -> U32:
  Noise.Near{f, edge, +who} = big
  Noise.Near{g, rift, +bit} = small
  +a = (edge * 0.5 : F32)
  +b = (rift * 0.2 : F32)
  +c = Noise.low(who)
  +d = Noise.high(who)
  +two = Noise.step(0.4, 0.5, d)
  +cloud = (Noise.value((u + c : F32), (v + d : F32), 4, 4, 533) - 0.5 : F32)
  +rim = F32.max((band(a, (0.02 + 0.1 * c : F32)) * Noise.step(0.3, 0.6, d) : F32), (0.7 * band(b, 0.05) * two * Noise.step(0.5, 0.6, Noise.high(bit)) : F32))
  packed_fin((0.3 * cloud * Noise.step(0.0, 0.03, a) : F32),
    (0.45 + 0.52 * cloud * Noise.step(0.0, 0.008, a) + 0.32 * (Noise.low(bit) - 0.5) * two * Noise.step(0.0, 0.008, b) + 0.22 * fine + 0.27 * rim : F32), fine,
    F32.max((Noise.step(0.42, 0.72, some) * seam(a, (0.004 + 0.005 * c : F32)) : F32), (0.7 * Noise.step(0.58, 0.28, some) * two * seam(b, 0.006) : F32)),
    bead, old, (Noise.value(u, v, 128, 128, 133) - 0.5 : F32))

def packed(+u: F32, +v: F32) -> U32:
  +p = (u + 0.035 * Noise.fbm(~3n, u, v, 5, 5, 540, 0.5) : F32)
  +q = (v + 0.035 * Noise.fbm(~3n, u, v, 5, 5, 617, 0.5) : F32)
  +some = Noise.value(u, v, 5, 5, 219)
  facets(u, v, some, Noise.fbm(~4n, p, q, 5, 5, 489, 0.6), bead((1.0 - some : F32), Noise.cells(p, q, 52, 34, 168, 1.0)),
    (0.5 + 0.6 * Noise.fbm(~5n, p, q, 3, 3, 359, 0.62) : F32), Noise.cells(p, q, 2, 2, 905, 1.0), Noise.cells(p, q, 5, 4, 214, 1.0))

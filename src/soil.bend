import Base
import ./util.bend as Util
import ./noise.bend as Noise

# THE SOIL'S SKINS, tiles of two blocks: earth with its crumbs, stones and
# roots; turf, grey for the climate's green to colour, and its fringe over the
# earth; sand and snow as they lie and as they are cut.

# a skin before it is a word: how high it stands and its colour
type Face is Data:
  Face{h: F32, c: Noise.Rgb}

def drawn(f: Face) -> U32:
  Face{h, c} = f
  Noise.word(h, c)

def one_if(+b: Bool) -> F32: Bool.pick(F32, b, 1.0, 0.0)

# ---------- strands ----------
# A cell of n across by m along holds one strand that runs along it, each
# column slid by a hash of its own: how far off its middle the texel is, in
# cells, how far along it, 0 to 1, and its hash.
type Strand is Data:
  Strand{off: F32, along: F32, who: U32}

def strand_in(+i: U32, +off: F32, +y: F32, +m: U32, +seed: U32) -> Strand:
  Strand{off, Util.fracf(y), Util.hash(i, Noise.cell(y, m), (seed + 1 : U32))}

def strand(+p: F32, +q: F32, +n: U32, +m: U32, +seed: U32) -> Strand:
  +x = (p * U32.to_f32(n) : F32)
  +i = Noise.cell(x, n)
  strand_in(i, (Util.fracf(x) - 0.5 : F32), (q * U32.to_f32(m) + Noise.low(Util.hash(i, 0, seed)) : F32), m, seed)

# ---------- earth ----------
# what the crumbs have built so far: its height and its tone
type Heap is Data:
  Heap{h: F32, tone: F32}

# a layer of crumbs, a cell each, of which `keep` are there, from `low` to
# `high` tall: each lies on the bed more than on what is under it
def crumb(+keep: F32, +low: F32, +high: F32, +vary: F32, +bed: F32, +rough: F32, under: Heap, n: Noise.Near) -> Heap:
  Heap{+h, tone} = under
  Noise.Near{far, edge, +who} = n
  +r = (far / F32.lerp(0.45, 0.75, Noise.low(who)) : F32)
  +d = (F32.sqrt(F32.max((1.0 - r * r : F32), 0.0)) * F32.clamp((edge * 4.0 : F32), 0.0, 1.0) : F32)
  +top = (F32.lerp(bed, h, 0.2) + F32.lerp(low, high, Noise.high(who)) * d + rough : F32)
  +seen = (Noise.low((who / 128 : U32)) < keep : F32) && (d > 0.0 : F32) && (top > h : F32)
  Heap{Bool.pick(F32, seen, top, h), Bool.pick(F32, seen, F32.lerp(0.5, Noise.low((who / 2048 : U32)), vary), tone)}

def rusty(c: Noise.Rgb, +red: F32) -> Noise.Rgb:
  Noise.Rgb{r, g, b} = c
  Noise.Rgb{(r * (1.0 + 0.08 * red) : F32), g, (b * (1.0 - 0.16 * red) : F32)}

def soil(+u: F32, +v: F32, +fine: F32, +g: F32, heap: Heap) -> Face:
  Heap{+h, +tone} = heap
  +x = (0.07 + 0.74 * h + 0.4 * (tone - 0.5) + 0.2 * (Noise.value(u, v, 13, 13, 62) - 0.5) + 0.22 * (g - 0.5) + 0.1 * fine : F32)
  Face{h, rusty(Noise.on(Noise.on(Noise.on(Noise.on(Noise.of(2366486), x, 0.0, 0.25, 4930093), x, 0.25, 0.5, 7823180), x, 0.5, 0.75, 10125417), x, 0.75, 1.0, 11836548),
    (Noise.value(u, v, 9, 9, 63) - 0.5 + 0.5 * (tone - 0.5) : F32))}

# a stone in a third of the cells, half sunk, its rim stained by the earth
def stone(+rough: F32, +g: F32, under: Face, n: Noise.Near) -> Face:
  Face{+h, +c} = under
  Noise.Near{far, edge, +who} = n
  +r = Noise.low((who / 32 : U32))
  +x = Noise.low((who / 8192 : U32))
  +d = F32.clamp((1.0 - far / F32.lerp(0.12, 0.46, (r * r : F32)) : F32), 0.0, 1.0)
  +top = (0.5 * h + 0.16 + 0.28 * F32.min((d * 2.2 : F32), (0.8 + 0.2 * d : F32)) + 0.04 * rough : F32)
  +w = one_if((Noise.low(who) < 0.32 : F32) && (d > 0.0 : F32) && (top > h : F32))
  +bare = Noise.lit(Noise.on(Noise.on(Noise.on(Noise.of(7366234), x, 0.0, 0.4, 8549474), x, 0.4, 0.7, 8150600), x, 0.7, 1.0, 5260604), (0.6 + 0.45 * rough + 0.2 * g : F32))
  Face{F32.lerp(h, top, w), Noise.blend(c, bare, (w * (1.0 - F32.clamp((1.1 - 2.5 * d : F32), 0.0, 0.8)) : F32))}

# how round a root is under the texel, 0 where there is none
def thread(s: Strand) -> F32:
  Strand{off, +along, +who} = s
  +x = (off * 36.0 / F32.max((F32.lerp(0.8, 1.5, Noise.low((who / 256 : U32))) * (1.0 - along * along * along) * Noise.step(0.0, 0.1, along) : F32), 0.01) : F32)
  (one_if((Noise.low(who) < 0.22 : F32)) * F32.sqrt(F32.max((1.0 - x * x : F32), 0.0)) : F32)

def rooted(+root: F32, under: Face) -> Face:
  Face{+h, c} = under
  +top = (0.46 + 0.12 * root : F32)
  +w = one_if((root > 0.0 : F32) && (top > h : F32))
  Face{F32.lerp(h, top, w), Noise.blend(c, Noise.lit(Noise.of(8941653), (0.6 + 0.4 * root : F32)), (0.75 * w : F32))}

def roots(+u: F32, +v: F32) -> F32:
  +bend = (0.1 * Noise.grad(u, v, 3, 3, 81) + 0.03 * Noise.grad(u, v, 9, 9, 82) : F32)
  F32.max(thread(strand((u + v + bend : F32), (v - u : F32), 5, 2, 83)), thread(strand((v - u + bend : F32), (u + v : F32), 5, 2, 85)))

# crumbs of four sizes, the large first, on a bed that rolls
def crumbs(+a: F32, +b: F32, +mid: F32, +mud: F32, +bed: F32, +rough: F32) -> Heap:
  +clods = crumb(0.3, 0.14, 0.26, 0.5, bed, rough, Heap{bed, (0.25 + 0.1 * mid : F32)}, Noise.cells((a + 0.022 * mud : F32), (b - 0.022 * mid : F32), 9, 9, 51, 1.0))
  +lumps = crumb(0.5, 0.12, 0.27, 1.0, bed, rough, clods, Noise.cells((a + 0.002 * mud : F32), (b - 0.002 * mid : F32), 21, 21, 52, 1.0))
  crumb(0.65, 0.05, 0.15, 1.0, bed, rough, crumb(0.6, 0.08, 0.22, 1.0, bed, rough, lumps, Noise.cells(a, b, 47, 47, 53, 1.0)), Noise.cells(a, b, 101, 101, 54, 1.0))

def earth_in(+u: F32, +v: F32, +g: F32, +fine: F32, +mid: F32, +mud: F32) -> Face:
  +a = (u + 0.006 * mid + 0.002 * fine : F32)
  +b = (v + 0.006 * mud - 0.002 * fine : F32)
  +bed = (0.324 + 0.084 * Noise.fbm(~2n, u, v, 4, 4, 31, 0.5) + 0.035 * mid + 0.035 * fine + 0.056 * (g - 0.5) : F32)
  rooted(roots(u, v), stone(Noise.value(u, v, 90, 90, 73), g, soil(u, v, fine, g, crumbs(a, b, mid, mud, bed, (0.05 * mud + 0.03 * fine : F32))), Noise.cells(a, b, 11, 11, 72, 0.9)))

def earth(+u: F32, +v: F32, +g: F32) -> Face:
  earth_in(u, v, g, Noise.grad(u, v, 64, 64, 41), Noise.grad(u, v, 21, 21, 42), Noise.grad(u, v, 21, 21, 43))

# the earth's finest grain, which its fringe of turf has too
def grain(+u: F32, +v: F32) -> F32: Noise.value(u, v, 256, 256, 44)

def dirt(+u: F32, +v: F32) -> U32: drawn(earth(u, v, grain(u, v)))

# ---------- turf ----------
# the blade that is seen so far, or the thatch under them: its height, its
# tone, and how far it goes from grey to straw
type Blade is Data:
  Blade{h: F32, tone: F32, straw: F32}

# a blade in five is dry, and no two are of one hue
def straw(+who: U32) -> F32:
  (0.22 * Noise.step(0.8, 1.0, Noise.low((who / 32 : U32))) + 0.14 * (Noise.low((who / 2048 : U32)) - 0.5) : F32)

def higher(a: Blade, b: Blade) -> Blade:
  Blade{+h, t, s} = a
  Blade{+h2, t2, s2} = b
  +w = (h > h2 : F32)
  Blade{Bool.pick(F32, w, h, h2), Bool.pick(F32, w, t, t2), Bool.pick(F32, w, s, s2)}

def grey(+k: F32, +straw: F32) -> Noise.Rgb:
  Noise.Rgb{(k * (1.0 + straw) : F32), (k * (1.0 + 0.2 * straw) : F32), (k * (1.0 - 0.4 * straw) : F32)}

# a layer's blade at the texel, as it lies `up` there: under all where the
# strand is no blade
def blade(+up: F32, +g: F32, s: Strand) -> Blade:
  Strand{off, +l, +who} = s
  +x = ((off + 0.3 * (Noise.low((who / 8 : U32)) - 0.5)) / F32.max((F32.lerp(0.24, 0.38, Noise.low((who / 64 : U32))) * (1.0 - l * l) * Noise.step((0.0 - 0.15 : F32), 0.3, l) : F32), 0.01) : F32)
  +rise = (F32.lerp(0.1, 0.5, Noise.high(who)) + 0.25 * l - 0.2 * l * l * l : F32)
  Blade{Bool.pick(F32, (F32.abs(x) < 1.0 : F32), (0.2 + rise + up + 0.07 * (Noise.low((who / 8192 : U32)) - 0.5) * x - 0.06 * x * x : F32), (0.0 - 1.0 : F32)),
    (0.47 + 0.3 * l + 0.38 * (Noise.low((who / 512 : U32)) - 0.5) + 0.12 * Util.sign(x) * (1.0 - 0.5 * F32.abs(x)) + 0.12 * (g - 0.5) + 0.3 * rise : F32), straw(who)}

# The fourteen ways the layers' blades run, whole steps along u and along v, a
# nibble each and 3 over what it says.
def way_u(+k: U32) -> F32: (U32.to_f32(Util.nibble16(337978420, 271170, k)) - 3.0 : F32)
def way_v(+k: U32) -> F32: (U32.to_f32(Util.nibble16(1096041539, 4596259, k)) - 3.0 : F32)

# a layer that runs along (c, s), combed the way the patch leans, (wx, wy)
def layer(+k: U32, +a: F32, +b: F32, +tuft: F32, +g: F32, +wx: F32, +wy: F32, +c: F32, +s: F32) -> Blade:
  +size = F32.sqrt((c * c + s * s : F32))
  blade((tuft + 0.25 * (c * wy - s * wx) / size : F32), g,
    strand((c * a + s * b : F32), (c * b - s * a : F32), Util.near((72.0 / size : F32)), Util.near((8.0 / size : F32)), (110 + 2 * k : U32)))

def layers(n: Nat, +k: U32, +a: F32, +b: F32, +tuft: F32, +g: F32, +wx: F32, +wy: F32, top: Blade) -> Blade:
  match n:
    case 0n: top
    case 1n+m: layers(m, (k + 1 : U32), a, b, tuft, g, wx, wy, higher(layer(k, a, b, tuft, g, wx, wy, way_u(k), way_v(k)), top))

def turf_fin(top: Blade) -> U32:
  Blade{+h, tone, straw} = top
  Noise.word(h, grey((128.0 * F32.clamp(tone, 0.2, 1.5) * (0.66 + 0.66 * h) : F32), straw))

def turf_in(+u: F32, +v: F32, +tuft: F32, +g: F32) -> U32:
  turf_fin(layers(14n, 0, (u + 0.03 * Noise.grad(u, v, 5, 5, 101) + 0.008 * Noise.grad(u, v, 15, 15, 102) : F32), (v + 0.03 * Noise.grad(u, v, 5, 5, 103) + 0.008 * Noise.grad(u, v, 15, 15, 104) : F32),
    tuft, g, Noise.grad(u, v, 5, 5, 107), Noise.grad(u, v, 5, 5, 108), Blade{(0.16 + tuft + 0.1 * g : F32), (0.3 + 0.1 * g : F32), 0.185625}))

def turf(+u: F32, +v: F32) -> U32:
  turf_in(u, v, (0.16 * Noise.grad(u, v, 9, 9, 105) : F32), Noise.value(u, v, 256, 256, 106))

# ---------- turf over earth ----------
# how the nine layers of the fringe lean, in hundredths, a byte each and 18
# over what it says
def lean(+k: U32) -> F32:
  (U32.to_f32((U32.shrn(Util.nth(Util.Four{237115142, 304480284, 10, 0}, (k / 4 : U32)), U32.to_nat((k % 4 * 8 : U32))) .&. 255 : U32)) * 0.01 - 0.18 : F32)

# a strand y under the block's edge, x across its layer's cells, where the
# turf hangs this far: no lower than 0.61, for the cut between turf and earth
# (Skins.halved)
def hung(+k: U32, +x: F32, +y: F32, +hang: F32, +g: F32, +who: U32) -> Blade:
  +r = Noise.low(who)
  +l = ((y + 0.01 - 0.02 * U32.to_f32(k) * Noise.low((who / 4096 : U32))) / F32.max((hang * F32.lerp(0.55, 2.0, (r * r * r : F32)) : F32), 0.01) : F32)
  +m = F32.clamp(l, 0.0, 1.0)
  +o = (Util.fracf(x) - 0.5 + 0.3 * (Noise.low((who / 8 : U32)) - 0.5) : F32)
  +q = (F32.abs(o) / F32.max((0.36 * (1.0 - m * m) : F32), 0.01) : F32)
  Blade{Bool.pick(F32, (q < 1.0 : F32) && (l > 0.0 : F32) && (l < 1.0 : F32), F32.max((0.62 + (F32.lerp(0.05, 0.18, Noise.high(who)) + 0.18 * m) * (1.0 - m * m) - 0.12 * q * q : F32), 0.61), (0.0 - 1.0 : F32)),
    (0.53 + 0.34 * l + 0.42 * (Noise.low((who / 512 : U32)) - 0.5) + 0.08 * Util.sign(o) * (1.0 - 0.5 * q) + 0.1 * (g - 0.5) : F32), straw(who)}

def hanging(+k: U32, +n: U32, +x: F32, +row: U32, +y: F32, +hang: F32, +g: F32) -> Blade:
  hung(k, x, y, hang, g, Util.hash(Noise.cell(x, n), row, (140 + k : U32)))

def fringe(n: Nat, +k: U32, +u: F32, +sway: F32, +row: U32, +y: F32, +hang: F32, +g: F32, top: Blade) -> Blade:
  match n:
    case 0n: top
    case 1n+m:
      +wide = (62 + 8 * (k % 3) : U32)
      fringe(m, (k + 1 : U32), u, sway, row, y, hang, g, higher(hanging(k, wide, ((u + lean(k) * sway) * U32.to_f32(wide) + 0.37 * U32.to_f32(k) : F32), row, y, hang, g), top))

# the turf where there is some; the earth, held up by its roots, where not
def parted(+under: F32, top: Blade, soil: Face) -> U32:
  Blade{+h, tone, straw} = top
  Face{low, c} = soil
  +w = (h > 0.0 : F32)
  Noise.word(Bool.pick(F32, w, h, F32.min((0.7 * low + 0.07 + 0.13 * under : F32), 0.58)),
    Bool.pick(Noise.Rgb, w, grey((128.0 * F32.clamp(tone, 0.2, 1.4) * (0.36 + 0.86 * h) : F32), straw), Noise.lit(c, (1.0 - 0.4 * under : F32))))

def grass_in(+u: F32, +v: F32, +g: F32, +w: F32, +row: U32, +y: F32, +hang: F32) -> U32:
  parted(Noise.step((1.9 * hang : F32), (0.8 * hang : F32), y),
    fringe(9n, 0, (u + 0.004 * w : F32), (y * (1.0 + Noise.grad(u, v, 7, 7, 131)) : F32), row, y, hang, g,
      Blade{Bool.pick(F32, (y < 0.75 * hang + 0.03 * w : F32), (0.64 + 0.05 * g : F32), (0.0 - 1.0 : F32)), (0.2 + 0.2 * g : F32), 0.11}),
    earth(u, v, g))

def grass_at(+u: F32, +v: F32, +w: F32, +long: F32) -> U32:
  +y = (v * 2.0 : F32)
  grass_in(u, v, grain(u, v), w, F32.to_u32(y), (1.0 - Util.fracf(y) : F32), (0.05 + 0.15 * long * long + 0.02 * w : F32))

def grass_side(+u: F32, +v: F32) -> U32:
  grass_at(u, v, Noise.grad(u, v, 19, 19, 132), Noise.value(u, v, 11, 2, 133))

# ---------- sand ----------
# the colour at k of sand's own, with a few dark, pale and rusty grains strewn
def strewn(+u: F32, +v: F32, +k: F32) -> Noise.Rgb:
  +s = Noise.low(Util.hash(F32.to_u32((u * 256.0 : F32)), F32.to_u32((v * 256.0 : F32)), 211))
  Noise.blend(Noise.blend(Noise.blend(Noise.on(Noise.on(Noise.on(Noise.of(9205333), k, 0.0, 0.35, 12100218), k, 0.35, 0.6, 13679506), k, 0.6, 1.0, 15128242),
    Noise.of(6048830), (0.6 * one_if((s > 0.97 : F32)) : F32)), Noise.of(15788248), (0.6 * one_if((s < 0.03 : F32)) : F32)), Noise.of(11567714), (0.5 * one_if((s > 0.5 : F32) && (s < 0.54 : F32)) : F32))

# a grain, fine and coarse, and the sand's unevenness
def fine(+u: F32, +v: F32, +seed: U32) -> F32: (Noise.value(u, v, 256, 256, seed) - 0.5 : F32)
def coarse(+u: F32, +v: F32, +seed: U32) -> F32: (Noise.value((u + v : F32), (v - u : F32), 90, 90, seed) - 0.5 : F32)
def uneven(+u: F32, +v: F32) -> F32: Noise.fbm(~2n, u, v, 20, 20, 207, 0.5)

# a ripple at x of its way, steeper behind
def ripple(+x: F32) -> F32:
  Util.smooth(Bool.pick(F32, (x < 0.66 : F32), (x / 0.66 : F32), ((1.0 - x) / 0.34 : F32)))

def sand_in(+u: F32, +v: F32, +x: F32, +g: F32, +g2: F32, +mid: F32) -> U32:
  +wave = ((0.06 + 0.12 * Noise.step(0.1, 0.8, Noise.value(u, v, 5, 5, 205))) * (ripple(Util.fracf(x)) - 0.5) + 0.07 * mid + 0.06 * g + 0.04 * g2 : F32)
  Noise.word((0.55 + 0.08 * Noise.grad(u, v, 3, 3, 206) + wave : F32), strewn(u, v, (0.5 + 0.5 * wave + 0.42 * g + 0.2 * g2 + 0.12 * mid : F32)))

def sand(+u: F32, +v: F32) -> U32:
  +a = (u + 0.035 * Noise.fbm(~2n, u, v, 3, 3, 201, 0.5) : F32)
  +b = (v + 0.045 * Noise.fbm(~2n, u, v, 3, 3, 203, 0.5) + 0.012 * Noise.grad(u, v, 8, 10, 208) : F32)
  sand_in(u, v, (b * 11.0 + 2.0 * a : F32), fine(u, v, 209), coarse(u, v, 210), uneven(u, v))

# a pebble in a few of the cells, in more where it is damp
def pebble(+damp: F32, +h: F32, c: Noise.Rgb, n: Noise.Near) -> U32:
  Noise.Near{far, edge, +who} = n
  +r = Noise.low((who / 32 : U32))
  +x = Noise.low((who / 8192 : U32))
  +d = (F32.clamp((1.0 - far / F32.lerp(0.07, 0.3, (r * r * r : F32)) : F32), 0.0, 1.0) * one_if((Noise.low(who) < 0.02 + 0.16 * damp : F32)) : F32)
  Noise.word((h + 0.16 * Util.smooth(F32.min((1.6 * d : F32), 1.0)) : F32),
    Noise.blend(c, Noise.lit(Noise.on(Noise.on(Noise.of(6840408), x, 0.0, 0.5, 9861730), x, 0.5, 1.0, 12892326), (0.85 + 0.3 * d : F32)), (0.9 * Noise.step(0.0, 0.3, d) : F32)))

# the beds it was laid in, y up through them: some damp, some thin
def bank(+u: F32, +v: F32, +y: F32, +g: F32, +g2: F32, +mid: F32) -> U32:
  +damp = Noise.step(0.55, 0.85, Noise.value(u, y, 1, 9, 222))
  +thin = ((Noise.value(u, y, 2, 43, 223) - 0.5) * Noise.step(0.2, 0.7, Noise.value(u, y, 3, 7, 225)) : F32)
  +big = Noise.fbm(~3n, u, y, 4, 9, 212, 0.5)
  pebble(damp, (0.58 + 0.17 * big + 0.09 * thin + 0.06 * mid + 0.06 * g + 0.04 * g2 : F32),
    Noise.lit(strewn(u, v, (0.5 + 0.22 * big + 0.32 * thin + 0.42 * g + 0.2 * g2 + 0.12 * mid : F32)), (1.0 - 0.08 * damp : F32)),
    Noise.cells((u + 0.012 * mid : F32), (v + 0.008 * g2 : F32), 21, 29, 224, 1.0))

def bank_at(+u: F32, +v: F32, +mid: F32) -> U32:
  bank(u, v, (v + 0.025 * Noise.fbm(~2n, u, v, 3, 3, 221, 0.5) + 0.003 * mid : F32), fine(u, v, 209), coarse(u, v, 210), mid)

def sand_side(+u: F32, +v: F32) -> U32: bank_at(u, v, uneven(u, v))

# ---------- snow ----------
def flake(+loose: F32, n: Noise.Near) -> F32:
  Noise.Near{far, edge, +who} = n
  +x = Noise.low((who / 16 : U32))
  +r = F32.lerp(0.2, 0.65, (x * x : F32))
  (Util.smooth(F32.clamp((1.0 - far / r : F32), 0.0, 1.0)) * r * one_if((Noise.low(who) < 0.1 + 0.6 * loose : F32)) : F32)

# its grain's height: crystals, g, everywhere, and crumbs where it lies loose
def powder_in(+u: F32, +v: F32, +g: F32, +loose: F32, +coarse: F32, +f: F32) -> F32:
  (0.045 * flake(loose, Noise.cells((u + 0.006 * f : F32), (v + 0.008 * coarse : F32), 41, 41, 307, 1.0)) + 0.014 * f + (0.2 + 0.8 * loose) * 0.018 * coarse + 0.022 * g : F32)

def powder(+u: F32, +v: F32, +g: F32, +lie: F32) -> F32:
  powder_in(u, v, g, Noise.step((0.0 - 0.1 : F32), 0.6, (Noise.grad(u, v, 7, 7, 316) + 0.5 * lie : F32)), coarse(u, v, 308), Noise.grad(u, v, 23, 23, 310))

def snow_fin(+low: F32, +p: F32, +g: F32) -> U32:
  +drift = (1.0 - low * low : F32)
  +x = (0.625 + 0.08 * drift + p + 0.2 * g : F32)
  Noise.word((0.52 + 0.25 * drift + p : F32), Noise.on(Noise.on(Noise.on(Noise.of(11582932), x, 0.3, 0.5, 13095136), x, 0.5, 0.7, 14147049), x, 0.7, 0.9, 15067633))

# drifts with broad round tops, and hollows with no crease
def snow_in(+u: F32, +v: F32, +a: F32, +b: F32, +x: F32, +g: F32) -> U32:
  snow_fin(Noise.step((0.0 - 1.15 : F32), 1.15, (0.0 - 1.2 * x - 0.7 * Noise.grad((a + 0.1 * x : F32), (b + 0.1 * x : F32), 5, 8, 372) : F32)), powder(u, v, g, x), g)

def snow_at(+u: F32, +v: F32, +a: F32, +b: F32) -> U32:
  snow_in(u, v, a, b, Noise.grad(a, b, 3, 4, 371), fine(u, v, 309))

def snow(+u: F32, +v: F32) -> U32:
  snow_at(u, v, (u + 0.05 * Noise.fbm(~2n, u, v, 4, 4, 301, 0.5) : F32), (v + 0.05 * Noise.fbm(~2n, u, v, 4, 4, 378, 0.5) : F32))

# the falls it lay down in, y up through them, and fewer crumbs
def falls(+u: F32, +v: F32, +y: F32, +m: F32, +p: F32, +g: F32) -> U32:
  +thin = ((Noise.value(u, (y + 0.003 * m : F32), 2, 23, 324) - 0.5) * Noise.step(0.3, 0.8, Noise.value(u, v, 3, 5, 326)) : F32)
  +h = (0.74 + 0.13 * (Noise.value(u, y, 1, 7, 323) - 0.5) + 0.07 * thin + 0.8 * p : F32)
  +x = (h + 0.2 * g : F32)
  Noise.word((h + 0.2 * Noise.fbm(~3n, u, y, 3, 5, 327, 0.5) : F32), Noise.on(Noise.on(Noise.on(Noise.of(11451347), x, 0.5, 0.66, 13095136), x, 0.66, 0.8, 14212842), x, 0.8, 0.95, 15067633))

def falls_at(+u: F32, +v: F32, +w: F32, +m: F32, +g: F32) -> U32:
  falls(u, v, (v + 0.03 * w + 0.004 * m : F32), m, powder(u, v, g, (0.6 * w - 0.25 : F32)), g)

def snow_side(+u: F32, +v: F32) -> U32:
  falls_at(u, v, Noise.fbm(~2n, u, v, 3, 3, 321, 0.5), Noise.grad(u, v, 9, 9, 325), fine(u, v, 309))

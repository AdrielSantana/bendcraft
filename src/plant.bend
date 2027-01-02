import Base
import ./util.bend as Util
import ./noise.bend as Noise

# THE PLANTS' SKINS: a trunk's bark and its cut end, a crown's leaves, and the
# cactus from the side and from above.

# ---------- the bark ----------
def furrow_at(+a: F32, +v: F32, +nu: U32, +nv: U32, +lean: F32, +seed: U32) -> F32:
  Noise.grad(a, (v + lean * a : F32), nu, nv, seed)

# How far across the trunk, in cells, the line is where a noise and off cancel:
# lines that run up, split and join, each as wide all along. The noise's rows
# lean that many tiles up a tile across, since a row of a lattice is where its
# lines would lie flat.
def furrow(+a: F32, +v: F32, +nu: U32, +nv: U32, +lean: F32, +seed: U32, +off: F32) -> F32:
  +n = furrow_at(a, v, nu, nv, lean, seed)
  (F32.abs((n + off : F32)) / (F32.abs((furrow_at((a + 0.2 / U32.to_f32(nu) : F32), v, nu, nv, lean, seed) - n : F32)) * 5.0 + 0.04) : F32)

def rind(+t: F32) -> Noise.Rgb:
  Noise.on(Noise.on(Noise.on(Noise.on(Noise.of(3680283), t, 0.15, 0.38, 5783853), t, 0.38, 0.6, 8019780), t, 0.6, 0.8, 9927516), t, 0.8, 1.0, 11309683)

# plates between two sizes of furrows, split finer and across, with fibres on
# the furrows' walls and a little moss
def bark(+u: F32, +v: F32) -> U32:
  +a = (u + 0.014 * Noise.grad(u, v, 3, 2, 1) + 0.009 * Noise.grad(u, v, 9, 5, 2) + 0.003 * Noise.grad(u, v, 30, 24, 3) : F32)
  +b = (v + 0.13 + 0.02 * Noise.grad(u, v, 7, 4, 4) : F32)
  +off = (0.18 * Noise.grad((u + 0.1 : F32), (v + 0.31 : F32), 6, 4, 5) : F32)
  +rag = Noise.fbm(~4n, a, (v + 0.07 : F32), 28, 14, 11, 0.68)
  +plate = F32.min(Noise.step(0.03, 0.25, (furrow(a, b, 11, 2, 2.0, 47, off) + 0.1 * rag : F32)),
    (0.22 + 0.78 * Noise.step(0.0, 0.2, (furrow(a, b, 16, 4, (0.0 - 3.0 : F32), 131, off) + 0.09 * rag : F32)) : F32))
  +fine = Noise.step(0.0, 0.2, (furrow(a, v, 31, 10, 5.0, 41, off) + 0.1 * rag : F32))
  +cut = Noise.step(0.0, 0.12, (F32.abs((Noise.grad((a + 0.03 : F32), (v + 0.22 + 0.01 * rag : F32), 17, 19, 51) + off : F32)) + 0.1 * rag : F32))
  +fibre = Noise.grad(a, v, 110, 14, 61)
  +wall = (1.0 - plate : F32)
  +h = (0.26 + plate * (0.46 + 0.06 * fine + 0.1 * cut) + 0.19 * rag * (0.8 + 0.2 * plate) + (0.03 + 0.05 * wall) * fibre : F32)
  +moss = (Noise.step(0.05, 0.45, Noise.fbm(~3n, u, v, 5, 5, 71, 0.6)) * Noise.step(0.45, 0.75, h) : F32)
  Noise.word(h, Noise.blend(rind((h + (0.1 + 0.15 * wall) * fibre + (0.14 + 0.2 * wall) * rag : F32)),
    Noise.lit(Noise.of(8685674), (0.8 + 0.3 * h + 0.2 * rag : F32)), (0.5 * moss : F32)))

# ---------- the log's end ----------
# how far (x, y) is from the middle, by squares with round corners
def squarish(+x: F32, +y: F32) -> F32: F32.sqrt(F32.sqrt((x * x * x * x + y * y * y * y : F32)))

# A check of the wood, from where its hash says to where it says, that opens
# and closes along its way: far from the heart, and off its sector's middle, in
# tenths of a turn. One is as wide as the log.
def check(+wide: Bool, +g: U32, +far: F32, +off: F32) -> F32:
  +run = F32.clamp(((far - 0.3 * Noise.low(g) * Noise.low(g)) / (0.1 + 0.28 * Noise.high(g)) : F32), 0.0, 1.0)
  +slim = (2.0 * F32.sqrt((run * (1.0 - run) : F32)) : F32)
  +gap = (F32.abs((off - 0.8 * (Noise.low((g / 256 : U32)) - 0.5) : F32)) * 0.62831853 * far : F32)
  +deep = Noise.low((g / 32 : U32))
  Bool.pick(F32, wide, Noise.step(1.3, 0.0, (gap / (0.008 + 0.018 * far) : F32)),
    (Noise.step((0.005 + 0.009 * slim : F32), 0.002, gap) * F32.min((1.5 * slim : F32), 1.0) * (0.1 + 0.75 * deep * deep) : F32))

# the bark cut across, whose living side, next to the wood, is red
def cut_bark(+rough: F32, +lip: F32, +notch: F32) -> Noise.Rgb:
  +t = (0.25 * notch + 0.42 + 0.6 * rough : F32)
  Noise.lit(Noise.blend(Noise.on(Noise.on(Noise.of(3680800), t, 0.0, 0.45, 6508350), t, 0.45, 1.0, 9996148),
    Noise.of(8017470), (0.8 * Noise.step(0.02, 0.046, (lip + 0.012 * rough : F32)) : F32)), (0.66 + 0.34 * notch : F32))

# the wood at (x, y) from the block's middle, h its relief, within a rim of
# bark that the trunk's furrows notch
def rimmed(+u: F32, +v: F32, +x: F32, +y: F32, +h: F32, wood: Noise.Rgb) -> U32:
  +edge = (0.5 - F32.max(F32.abs(x), F32.abs(y)) : F32)
  +rough = Noise.fbm(~4n, u, v, 20, 20, 24, 0.65)
  +lip = (edge + 0.014 * Noise.grad(u, v, 9, 9, 20) + 0.006 * Noise.grad(u, v, 27, 27, 21) : F32)
  +side = (F32.abs(x) > F32.abs(y) : F32)
  +past = Bool.pick(F32, (Bool.pick(F32, side, x, y) > 0.0 : F32), 0.25, 0.0)
  +notch = Noise.step(0.0, 0.2, (F32.abs(Noise.grad(Bool.pick(F32, side, v, u), (Bool.pick(F32, side, 0.1, 0.6) + past : F32), 10, 4, 23)) + 0.3 * rough - 0.1 * Noise.step(0.05, 0.0, edge) : F32))
  Noise.word(F32.lerp(h, (0.44 + 0.3 * notch + 0.32 * rough : F32), Noise.step(0.07, 0.042, lip)),
    Noise.blend(wood, cut_bark(rough, lip, notch), Noise.step(0.062, 0.05, lip)))

# rings about a heart off the middle, each as dark at its end as its hash says,
# rays and ten checks across them, and the saw's strokes
def log(+u: F32, +v: F32) -> U32:
  +x = (u - 0.45 : F32)
  +y = (v - 0.535 : F32)
  +w = Noise.fbm(~3n, u, v, 3, 3, 1, 0.45)
  +far = F32.sqrt((x * x + y * y : F32))
  +q = (1.4 * far + 0.6 * squarish(x, y) + 0.032 * w : F32)
  +n = (q * 13.0 + 0.6 * Noise.grad(q, 0.0, 7, 1, 5) + 0.1 * Noise.grad(u, v, 24, 24, 3) : F32)
  +own = Noise.low(Util.hash((F32.to_u32((F32.floor(n) + 1.0 : F32)) - 1 : U32), 0, 6))
  +late = (Noise.step(0.25, 0.95, Util.fracf(n)) * (0.5 + 0.5 * own) * (1.0 - Noise.step(0.95, 1.0, Util.fracf(n))) : F32)
  +turn = (F32.atan2(y, x) * 0.15915494 + 0.5 : F32)
  +t = ((turn + 0.006 * Noise.grad(u, v, 10, 10, 12) + 0.004 * Noise.grad(u, v, 23, 23, 13)) * 10.0 + 10.0 : F32)
  +who = (F32.to_u32(t) % 10 : U32)
  +wide = U32.is_eq(who, 6)
  +crack = check(wide, Util.hash(who, 0, 14), far, (Util.fracf(t) - 0.5 : F32))
  +grain = Noise.fbm(~3n, u, v, 40, 40, 12, 0.7)
  +saw = Noise.grad((u * 0.8 + v * 0.6 : F32), (v * 0.8 - u * 0.6 : F32), 5, 60, 17)
  +tone = (q + 0.08 * (own - 0.5) : F32)
  +wood = Noise.blend(Noise.on(Noise.on(Noise.of(12490860), tone, 0.0, 0.5, 12227944), tone, 0.5, 1.0, 13282175),
    Noise.of(9200451), (0.7 * Noise.step(0.54, 0.38, (q + 0.08 * w + 0.08 * own : F32)) : F32))
  rimmed(u, v, (u - 0.5 : F32), (v - 0.5 : F32),
    (0.92 - 0.03 * late - Bool.pick(F32, wide, 0.4, 0.3) * crack + 0.05 * grain + 0.02 * saw : F32),
    Noise.blend(Noise.lit(wood, (0.98 - 0.36 * late + 0.09 * grain + 0.05 * Noise.grad(turn, q, 90, 3, 11) + 0.05 * saw + 0.12 * w : F32)), Noise.of(3811356), (0.85 * crack : F32)))

# ---------- the leaves ----------
# a byte of a hash, from the bit whose worth is `part`, as 0 to 1
def byte(+g: U32, +part: U32) -> F32: (U32.to_f32((g / part % 256 : U32)) * 0.003921569 : F32)

# An oak leaf's half width at t of its length and b off its rib, in lengths:
# round lobes with narrow bays between them, all leaning to the tip, as its
# hash's byte g says.
def lobe(+t: F32, +b: F32, +g: F32) -> F32:
  +bay = (1.0 - F32.abs(F32.sin(((t - 0.45 * b + 0.3 * g) * (3.2 + 0.9 * g) * 3.1415927 : F32))) : F32)
  F32.max((0.64 * F32.pow(t, 0.8) * F32.sqrt((1.0 - t : F32)) * (1.0 - 0.55 * bay * bay) : F32), Bool.pick(F32, (t < 0.9 : F32), 0.035, 0.0))

# The highest leaf so far at a texel: its height, 0 where there is none, the
# place along and across it, in its lengths, and its hash.
type Leaf is Data:
  Leaf{top: F32, along: F32, across: F32, who: U32}

def higher(+new: Bool, +z: F32, +a: F32, +b: F32, +o: U32, t: Leaf) -> Leaf:
  Leaf{top, along, across, who} = t
  Leaf{Bool.pick(F32, new, z, top), Bool.pick(F32, new, a, along), Bool.pick(F32, new, b, across), Bool.pick(U32, new, o, who)}

# the leaf of hash o, as long as `long` in cells and z high, at r from its foot
# and b off its rib
def leaf(may: Bool, +o: U32, +long: F32, +z: F32, +r: F32, +b: F32, l: Leaf) -> Leaf:
  match may:
    case False{}: l
    case True{}:
      +t = (F32.sqrt(F32.max((r * r - b * b : F32), 0.0)) / long : F32)
      higher((F32.abs(b) < lobe(F32.min(t, 1.0), (F32.abs(b) / long : F32), byte(o, 256)) * long : F32), z, t, (b / long : F32), o, l)

# no need to draw a leaf that is missing, falls short of r or lies under the
# highest so far
def leaf_if(+o: U32, +long: F32, +z: F32, +r: F32, +b: F32, l: Leaf) -> Leaf:
  Leaf{+top, along, across, who} = l
  leaf(Bool.and(Bool.and((r < long : F32), (z > top : F32)), (byte(o, 32) > 0.15 : F32)), o, long, z, r, b, Leaf{top, along, across, who})

# the nearest of a twig's five leaves, t of them round from the first
def leaf_by(+h: U32, +g: U32, +r: F32, +t: F32, +deep: F32, l: Leaf) -> Leaf:
  +k = F32.round(t)
  +o = Util.hash(Noise.cell(k, 5), (g % 65536 : U32), 5)
  +b = (r * F32.sin(((t - k + 0.62 * (byte(o, 16777216) - 0.5)) * 1.2566371 : F32)) : F32)
  leaf_if(o, ((0.5 + 0.54 * byte(o, 1)) * (0.84 + 0.3 * F32.cos((k * 1.2566371 : F32))) : F32),
    (deep * (0.8 + 0.14 * byte(h, 256) - 0.3 * r * byte(g, 256) + 0.12 * byte(o, 65536) + 0.35 * F32.abs(b)) : F32), r, b, l)

# a twig of hash h, (dx, dy) from its end: seen aslant, it is narrower one way
def twig(may: Bool, +h: U32, +seed: U32, +dx: F32, +dy: F32, +deep: F32, l: Leaf) -> Leaf:
  match may:
    case False{}: l
    case True{}:
      +g = Util.hash(h, (h / 128 : U32), (seed + 1 : U32))
      +way = (Noise.low(g) * 6.2831853 : F32)
      +c = F32.cos(way)
      +s = F32.sin(way)
      +e = (c * dx + s * dy : F32)
      +f = ((c * dy - s * dx) / (0.55 + 0.45 * byte(g, 65536)) : F32)
      leaf_by(h, g, F32.sqrt((e * e + f * f : F32)), (F32.atan2(f, e) * 0.79577472 : F32), deep, l)

# The twig of the cell of hash h, whose corner is (x, y) away. A leaf reaches
# 1.19 cells at the most, and stands 0.24 over the twig's own height.
def twig_if(+h: U32, +x: F32, +y: F32, +seed: U32, +bare: F32, +deep: F32, l: Leaf) -> Leaf:
  Leaf{+top, along, across, who} = l
  +dx = (x - Noise.low(h) : F32)
  +dy = (y - Noise.high(h) : F32)
  twig(Bool.and(Bool.and((dx * dx + dy * dy < 1.42 : F32), (Noise.low((h / 8 : U32)) > bare : F32)), (deep * (1.04 + 0.14 * byte(h, 256)) > top : F32)),
    h, seed, dx, dy, deep, Leaf{top, along, across, who})

# Noise.cells with a twig's end for a point, five leaves about it, the longer
# ones the way it grows: the highest here of the nine cells', bare the share of
# them without a twig, and deep how high this layer of them lies.
def sprigs_go(n: Nat, +k: U32, +i: U32, +j: U32, +fu: F32, +fv: F32, +side: U32, +seed: U32, +bare: F32, +deep: F32, l: Leaf) -> Leaf:
  match n:
    case 0n: l
    case 1n+m: sprigs_go(m, (k + 1 : U32), i, j, fu, fv, side, seed, bare, deep,
      twig_if(Noise.around(k, i, j, side, side, seed), (fu + 1.0 - U32.to_f32((k / 3 : U32)) : F32), (fv + 1.0 - U32.to_f32((k % 3 : U32)) : F32), seed, bare, deep, l))

def sprigs_in(a: Noise.Place, b: Noise.Place, +side: U32, +seed: U32, +bare: F32, +deep: F32, l: Leaf) -> Leaf:
  Noise.Place{i, p, fu} = a
  Noise.Place{j, q, fv} = b
  sprigs_go(9n, 0, i, j, fu, fv, side, seed, bare, deep, l)

def sprigs(+u: F32, +v: F32, +side: U32, +seed: U32, +bare: F32, +deep: F32, l: Leaf) -> Leaf:
  sprigs_in(Noise.place(u, side), Noise.place(v, side), side, seed, bare, deep, l)

# a leaf's tone, its two halves' apart, darker at its veins and lighter at its
# rib; a hole's is the dark between leaves that it is from afar
def tone(+z: F32, +a: F32, +b: F32, +g: U32, +warm: F32, +grain: F32) -> F32:
  +vein = (F32.abs((Util.fracf(((a - 0.6 * F32.abs(b)) * 5.0 : F32)) - 0.5 : F32)) * 2.0 : F32)
  Bool.pick(F32, (z > 0.0 : F32), ((0.26 + 0.65 * z) * (0.74 + 0.44 * byte(g, 16777216)) * (1.0 + Util.sign(b) * 0.26 * (byte(g, 262144) - 0.5))
    * (1.0 - 0.1 * Noise.step(0.6, 1.0, vein) + 0.14 * Noise.step(0.07, 0.0, F32.abs(b))) * (1.0 + 0.22 * warm) * (1.0 + 0.08 * grain) : F32), 0.22)

def leaves_fin(+u: F32, +v: F32, l: Leaf) -> U32:
  Leaf{+z, +a, +b, +g} = l
  +warm = (byte(g, 1048576) - 0.5 : F32)
  +old = (Noise.step(0.93, 0.97, byte(g, 2048)) * Noise.step(0.2, 0.9, (a + 0.3 * Noise.grad(u, v, 30, 30, 9) : F32)) : F32)
  Noise.word(z, Noise.lit(Noise.Rgb{(128.0 + 30.0 * warm + 44.0 * old : F32), (128.0 - 14.0 * old : F32), (125.0 - 20.0 * warm + 4.0 * old : F32)}, tone(z, a, b, g, warm, Noise.grad(u, v, 50, 50, 3))))

# Three layers of twigs, one under another, in greys that the climate's green
# is laid over: about one leaf in twenty is browned towards its tip. The relief
# is 0 where there is no leaf.
def leaves(+u: F32, +v: F32) -> U32:
  leaves_fin(u, v, sprigs(u, v, 13, 61246, 0.04, 0.5, sprigs(u, v, 12, 38461, 0.1, 0.76, sprigs(u, v, 11, 20870, 0.24, 1.0, Leaf{0.0, 0.0, 0.0, 0}))))

# ---------- the cactus ----------
# A tuft, d across the rib and e along it, in blocks: its wool, and its nine
# spines, each as long as a hash of g's says.
def wool_at(+d: F32, +e: F32) -> F32:
  Noise.step(0.015, 0.005, F32.sqrt((d * d + e * e : F32)))

def spines_at(+d: F32, +e: F32, +g: U32) -> F32:
  +r = F32.sqrt((d * d + e * e : F32))
  +t = (F32.atan2(e, d) * 1.4323945 + Noise.low(g) : F32)
  +k = F32.round(t)
  +own = Noise.low(Util.hash(Noise.cell(k, 9), (g % 1024 : U32), 3))
  +along = (r / (0.024 + 0.044 * own) : F32)
  (Noise.step(0.007, 0.0015, (F32.abs(F32.sin(((t - k) * 0.6981317 : F32))) * r + 0.003 * along : F32)) * Noise.step(1.0, 0.6, along) * (0.6 + 0.4 * own) : F32)

# a rib's height at d ribs from its crest: round above, steep to the groove
def hill(+d: F32) -> F32: (1.0 - F32.pow((2.0 * F32.abs(d) : F32), 1.7) : F32)

def flesh(+rib: F32, +n: F32, +fine: F32, +wool: F32, +spine: F32, +shade: F32) -> Noise.Rgb:
  +t = (rib + 0.12 * n : F32)
  +green = Noise.on(Noise.on(Noise.on(Noise.of(3558193), t, 0.0, 0.45, 5270340), t, 0.45, 0.85, 7112278), t, 0.85, 1.1, 8951912)
  +skin = Noise.blend(Noise.lit(green, (1.0 + 0.16 * n + 0.07 * fine : F32)), Noise.of(9864808), (0.5 * Noise.step(0.35, 0.7, n) * Noise.step(0.3, 0.8, rib) : F32))
  Noise.lit(Noise.blend(Noise.blend(skin, Noise.of(9862748), (0.85 * wool : F32)), Noise.of(14733484), (0.9 * spine * (1.0 - 0.5 * wool) : F32)), shade)

def spots(+u: F32, +v: F32) -> F32: Noise.fbm(~4n, u, v, 5, 5, 20, 0.55)
def grit(+u: F32, +v: F32) -> F32: Noise.grad(u, v, 60, 60, 30)

def cactus_fin(+d: F32, +y: F32, +e: F32, +g: U32, +n: F32, +fine: F32) -> U32:
  +rib = hill(d)
  +knob = (0.5 - 0.5 * F32.cos((y * 6.2831853 : F32)) : F32)
  +wool = wool_at((d * 0.125 : F32), e)
  +spine = spines_at((d * 0.125 : F32), e, g)
  Noise.word((0.2 + rib * (0.53 + 0.09 * knob) + 0.04 * n + 0.012 * fine + 0.08 * wool + 0.1 * spine * (1.0 - 0.5 * rib) : F32),
    flesh(rib, n, fine, wool, spine, (0.9 + 0.1 * knob : F32)))

# eight ribs a block, a crest on the block's corner, and six tufts up each
def cactus(+u: F32, +v: F32) -> U32:
  +x = ((u + 0.01 * Noise.grad(u, v, 2, 2, 1) + 0.003 * Noise.grad(u, v, 9, 7, 2)) * 8.0 : F32)
  +i = Noise.cell(F32.round(x), 8)
  +y = (v * 6.0 + Noise.low(Util.hash(i, 0, 5)) : F32)
  +g = Util.hash(i, (F32.to_u32(y) % 6 : U32), 9)
  cactus_fin((x - F32.round(x) : F32), Util.fracf(y), ((Util.fracf(y) - 0.5 + 0.4 * (Noise.high(g) - 0.5)) * 0.16666667 : F32), g, spots(u, v), grit(u, v))

# The place around the block, in 32 ribs with a crest on each corner: the ribs
# start out as a star's and come to the sides' own places.
def around(+x: F32, +y: F32, +m: F32) -> F32:
  +flat = (F32.abs(x) > F32.abs(y) : F32)
  +s = (Bool.pick(F32, flat, (y * Util.sign(x) : F32), (0.0 - x * Util.sign(y) : F32)) / m : F32)
  +side = Bool.pick(F32, flat, Bool.pick(F32, (x > 0.0 : F32), 0.0, 2.0), Bool.pick(F32, (y > 0.0 : F32), 1.0, 3.0))
  (4.0 * F32.lerp((F32.atan2(s, 1.0) * 1.2732395 : F32), s, Noise.step(0.12, 0.5, m)) + 4.0 + 8.0 * side : F32)

def off_crest(+a: F32) -> F32: (a - F32.round(a) : F32)

# the crown falls away to the sides, and more to the corners
def brim(+x: F32, +y: F32) -> F32:
  F32.clamp(((squarish(x, y) - 0.34) * 6.25 : F32), 0.0, 1.4)

def top_fin(+u: F32, +v: F32, +r: F32, +rib: F32, +wool: F32, +spine: F32) -> U32:
  +n = spots(u, v)
  +tuft = Noise.fbm(~3n, u, v, 30, 30, 40, 0.7)
  +heart = Noise.step(0.12, 0.07, (r + 0.016 * tuft : F32))
  +fall = brim((u - 0.5 : F32), (v - 0.5 : F32))
  Noise.word(F32.lerp((0.3 + 0.22 * Noise.step(0.0, 0.24, r) + rib * 0.36 * Noise.step(0.04, 0.2, r) + 0.05 * wool + 0.07 * spine + 0.04 * n - 0.27 * fall * fall : F32), (0.5 + 0.34 * tuft : F32), heart),
    Noise.blend(flesh(rib, n, grit(u, v), wool, spine, 1.0), Noise.lit(Noise.of(12891278), (0.9 + 0.4 * tuft : F32)), heart))

# the tufts on the crests of a rib of `wide` of the 32, a its place around and
# m how far out it is
def top_tufts(+u: F32, +v: F32, +r: F32, +a: F32, +m: F32, +wide: U32) -> U32:
  +at = (a / U32.to_f32(wide) : F32)
  +i = (F32.to_u32(F32.round(at)) * wide % 32 : U32)
  +q = (r * 7.0 + Noise.low(Util.hash(i, 0, 5)) : F32)
  +g = Util.hash(i, F32.to_u32(q), 9)
  +d = (off_crest(at) * U32.to_f32(wide) * m * 0.25 : F32)
  +e = ((Util.fracf(q) - 0.5 + 0.3 * (Noise.high(g) - 0.5)) * 0.14285715 : F32)
  top_fin(u, v, r, F32.lerp(hill(off_crest(a)), hill(off_crest((a * 0.5 : F32))), Noise.step(0.38, 0.2, r)),
    wool_at(d, e), (spines_at(d, e, g) * (1.0 - 0.5 * Noise.step(0.3, 0.38, r)) : F32))

# the ribs leave a heart of wool sixteen and fork to the sides' thirty-two
def cactus_top(+u: F32, +v: F32) -> U32:
  +x = (u - 0.5 + 0.008 * Noise.grad(u, v, 3, 3, 1) : F32)
  +y = (v - 0.5 + 0.008 * Noise.grad(u, v, 3, 3, 2) : F32)
  +m = F32.max(F32.max(F32.abs(x), F32.abs(y)), 0.001)
  +r = F32.sqrt((x * x + y * y : F32))
  top_tufts(u, v, r, around(x, y, m), m, Bool.pick(U32, (r < 0.29 : F32), 2, 1))

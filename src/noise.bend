import Base
import ./util.bend as Util

# THE NOISES the blocks' skins are made of (src/skin.bend). Each is a
# function of a place (u, v) of a tile, 0 to 1 a side, and of how many cells
# the tile has each way, whole numbers, so that it goes on over the tile's
# sides as if there were none.

# a place among the cells: the cell, the next, and where in the cell
type Place is Data:
  Place{i: U32, p: U32, f: F32}

def place(+u: F32, +n: U32) -> Place:
  +x = (Util.fracf(u) * U32.to_f32(n) : F32)
  +i = F32.to_u32(x)
  Place{(i % n : U32), ((i + 1) % n : U32), (x - U32.to_f32(i) : F32)}

# which of n cells x is in, x over -8 n
def cell(+x: F32, +n: U32) -> U32:
  (F32.to_u32((F32.floor(x) + U32.to_f32((n * 8 : U32)) : F32)) % n : U32)

# the hash of the kth of the nine cells around (i, j), itself the fifth
def around(+k: U32, +i: U32, +j: U32, +nu: U32, +nv: U32, +seed: U32) -> U32:
  Util.hash(((i + nu + k / 3 - 1) % nu : U32), ((j + nv + k % 3 - 1) % nv : U32), seed)

# a hash's low half as 0 to 1, and its high half
def low(+h: U32) -> F32: (U32.to_f32((h .&. 65535 : U32)) * 0.000015259022 : F32)
def high(+h: U32) -> F32: (U32.to_f32((h / 65536 : U32)) * 0.000015259022 : F32)

# ---------- value noise, 0 to 1 ----------
def value_in(a: Place, b: Place, +seed: U32) -> F32:
  Place{+i, +p, +fu} = a
  Place{+j, +q, +fv} = b
  Util.across(low(Util.hash(i, j, seed)), low(Util.hash(p, j, seed)), low(Util.hash(i, q, seed)), low(Util.hash(p, q, seed)), Util.smooth(fu), Util.smooth(fv))

def value(+u: F32, +v: F32, +nu: U32, +nv: U32, +seed: U32) -> F32:
  value_in(place(u, nu), place(v, nv), seed)

# ---------- gradient noise, about -1 to 1 ----------
# the slope a corner's hash says, one of eight ways, at (x, y) from it
def slope(+h: U32, +x: F32, +y: F32) -> F32:
  +k = (h / 536870912 : U32)
  +a = Bool.pick(F32, Util.on(k, 1), (0.0 - x : F32), x)
  Bool.pick(F32, (k < 4 : U32), Bool.pick(F32, (k < 2 : U32), a, Bool.pick(F32, Util.on(k, 1), (0.0 - y : F32), y)),
    (0.7071 * (a + Bool.pick(F32, (k < 6 : U32), y, (0.0 - y : F32))) : F32))

def grad_in(a: Place, b: Place, +seed: U32) -> F32:
  Place{+i, +p, +fu} = a
  Place{+j, +q, +fv} = b
  +gu = (fu - 1.0 : F32)
  +gv = (fv - 1.0 : F32)
  (1.5 * Util.across(slope(Util.hash(i, j, seed), fu, fv), slope(Util.hash(p, j, seed), gu, fv), slope(Util.hash(i, q, seed), fu, gv), slope(Util.hash(p, q, seed), gu, gv), Util.smooth(fu), Util.smooth(fv)) : F32)

def grad(+u: F32, +v: F32, +nu: U32, +nv: U32, +seed: U32) -> F32:
  grad_in(place(u, nu), place(v, nv), seed)

# octaves of it, each twice as fine as the last and gain as strong; s the
# sum so far and t its weights'
def octaves(n: Nat, +u: F32, +v: F32, +nu: U32, +nv: U32, +seed: U32, +gain: F32, +a: F32, +s: F32, +t: F32) -> F32:
  match n:
    case 0n:
      (s / t : F32)
    case 1n+k:
      octaves(k, u, v, (nu * 2 : U32), (nv * 2 : U32), (seed + 1 : U32), gain, (a * gain : F32), (s + a * grad(u, v, nu, nv, seed) : F32), (t + a : F32))

def fbm(~n: Nat, +u: F32, +v: F32, +nu: U32, +nv: U32, +seed: U32, +gain: F32) -> F32:
  octaves(n, u, v, nu, nv, seed, gain, 1.0, 0.0, 0.0)

# ---------- cells ----------
# a point somewhere in each cell: how far the nearest is, how much farther
# the next (0 on the line between the two), and the nearest's hash
type Near is Data:
  Near{far: F32, edge: F32, who: U32}

# the same as the nine cells around are gone through, in squares
type Two is Data:
  Two{one: F32, two: F32, who: U32}

def nearer(+sub: Bool, +d: F32, +h: U32, +one: F32, +two: F32, +who: U32) -> Two:
  Two{Bool.pick(F32, sub, d, one), Bool.pick(F32, sub, one, F32.min(two, d)), Bool.pick(U32, sub, h, who)}

def cells_at(+k: U32, +i: U32, +j: U32, +fu: F32, +fv: F32, +nu: U32, +nv: U32, +seed: U32, +jit: F32, t: Two) -> Two:
  Two{+one, two, who} = t
  +h = around(k, i, j, nu, nv, seed)
  +dx = (U32.to_f32((k / 3 : U32)) - 0.5 + jit * (low(h) - 0.5) - fu : F32)
  +dy = (U32.to_f32((k % 3 : U32)) - 0.5 + jit * (high(h) - 0.5) - fv : F32)
  +d = (dx * dx + dy * dy : F32)
  nearer((d < one : F32), d, h, one, two, who)

def cells_go(n: Nat, +k: U32, +i: U32, +j: U32, +fu: F32, +fv: F32, +nu: U32, +nv: U32, +seed: U32, +jit: F32, t: Two) -> Two:
  match n:
    case 0n: t
    case 1n+m: cells_go(m, (k + 1 : U32), i, j, fu, fv, nu, nv, seed, jit, cells_at(k, i, j, fu, fv, nu, nv, seed, jit, t))

def cells_fin(t: Two) -> Near:
  Two{one, two, who} = t
  +f = F32.sqrt(one)
  Near{f, (F32.sqrt(two) - f : F32), who}

def cells_in(a: Place, b: Place, +nu: U32, +nv: U32, +seed: U32, +jit: F32) -> Near:
  Place{i, p, fu} = a
  Place{j, q, fv} = b
  cells_fin(cells_go(9n, 0, i, j, fu, fv, nu, nv, seed, jit, Two{81.0, 81.0, 0}))

def cells(+u: F32, +v: F32, +nu: U32, +nv: U32, +seed: U32, +jit: F32) -> Near:
  cells_in(place(u, nu), place(v, nv), nu, nv, seed, jit)

# ---------- shaping ----------
# x's way from a to b, 0 to 1, flat at both ends
def step(+a: F32, +b: F32, +x: F32) -> F32:
  Util.ease(((x - a) / (b - a) : F32))

# ---------- colours ----------
type Rgb is Data:
  Rgb{r: F32, g: F32, b: F32}

def of(+c: U32) -> Rgb:
  Rgb{U32.to_f32((c / 65536 : U32)), U32.to_f32((c / 256 % 256 : U32)), U32.to_f32((c % 256 : U32))}

def blend(a: Rgb, b: Rgb, +k: F32) -> Rgb:
  Rgb{r, g, b2} = a
  Rgb{x, y, z} = b
  Rgb{F32.lerp(r, x, k), F32.lerp(g, y, k), F32.lerp(b2, z, k)}

def lit(c: Rgb, +k: F32) -> Rgb:
  Rgb{r, g, b} = c
  Rgb{(r * k : F32), (g * k : F32), (b * k : F32)}

# A ramp of colours is its first and then `on` a step: on to the colour c as x
# goes from a to b, and c past it.
def on(from: Rgb, +x: F32, +a: F32, +b: F32, c: U32) -> Rgb:
  blend(from, of(c), F32.clamp(((x - a) / (b - a) : F32), 0.0, 1.0))

def level(+x: F32) -> U32: Util.near(F32.clamp(x, 0.0, 255.0))

def packed(c: Rgb) -> U32:
  Rgb{r, g, b} = c
  Util.rgb(level(r), level(g), level(b))

# a texel's word, of its relief's height, 0 to 1, and its colour
def word(+h: F32, c: Rgb) -> U32:
  (level((h * 255.0 : F32)) * 16777216 + packed(c) : U32)

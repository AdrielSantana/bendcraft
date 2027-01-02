import Base

# Little helpers shared by every module: bits, the start of a walk, the
# noises' smoothstep and blend, colours as one word, and loops over columns.

def on(+mask: U32, +bit: U32) -> Bool:
  ((mask .&. bit) > 0 : U32)

# how far apart two words are
def apart(+a: U32, +b: U32) -> U32:
  (U32.max(a, b) - U32.min(a, b) : U32)

# the bit of a height in its section's masks
def bit(+y: U32) -> U32:
  U32.shln(1, U32.to_nat((y .&. 31 : U32)))

def fracf(+x: F32) -> F32:
  (x - F32.floor(x) : F32)

def sign(+d: F32) -> F32: Bool.pick(F32, (d > 0.0 : F32), 1.0, (0.0 - 1.0 : F32))

# A ray's rate d along an axis as a walk divides by it: how fast it goes
# either way, and the rate itself, neither ever 0
def pace(+d: F32) -> F32: F32.max(F32.abs(d), 0.00001)

def rate(+d: F32) -> F32: Bool.pick(F32, (d > 0.0 : F32), F32.max(d, 0.00001), F32.min(d, (0.0 - 0.00001 : F32)))

# how far a point at p, in a cell that starts at lo, lies from the side a
# ray of rate d leaves the cell by
def to_side(+d: F32, +p: F32, +lo: F32) -> F32: Bool.pick(F32, (d > 0.0 : F32), (lo + 1.0 - p : F32), (p - lo : F32))

# a line of sight: from o along d
type Line is Data:
  Line{ox: F32, oy: F32, oz: F32, dx: F32, dy: F32, dz: F32}

# an angle modulo a turn
def wrap(+a: F32) -> F32:
  (a - F32.floor((a / 6.2831853 : F32)) * 6.2831853 : F32)

def smooth(+f: F32) -> F32:
  (f * f * (3.0 - 2.0 * f) : F32)

# the same from 0 under 0 to 1 over 1
def ease(+f: F32) -> F32:
  smooth(F32.clamp(f, 0.0, 1.0))

# the four corners of a cell, a at (0, 0), b a step along u, c along v and d
# along both, blended at (u, v)
def across(+a: F32, +b: F32, +c: F32, +d: F32, +u: F32, +v: F32) -> F32:
  ((a * (1.0 - u) + b * u) * (1.0 - v) + (c * (1.0 - u) + d * u) * v : F32)

# how much higher they are a cell along u, at v
def rise(+a: F32, +b: F32, +c: F32, +d: F32, +v: F32) -> F32:
  ((b - a) * (1.0 - v) + (d - c) * v : F32)

# a lattice point's hash, whose bits are mixed: a product is a ramp along
# each axis at any distance
def hash(+i: U32, +j: U32, +seed: U32) -> U32:
  +h = (i * 374761393 + j * 668265263 + seed * 2246822519 : U32)
  +g = (U32.xor(h, (h / 8192 : U32)) * 1274126177 : U32)
  U32.xor(g, (g / 65536 : U32))

def rgb(r: U32, g: U32, b: U32) -> U32:
  (r * 65536 + g * 256 + b : U32)

# the integer nearest a float: cut off instead, a colour's level falls
# one under whenever a mix lands a last bit short of it
def near(+v: F32) -> U32:
  F32.to_u32((v + 0.5 : F32))

def lerp(+x: U32, +y: U32, +f: F32) -> U32:
  near((U32.to_f32(x) * (1.0 - f) + U32.to_f32(y) * f : F32))

def mix(+a: U32, +b: U32, +f: F32) -> U32:
  rgb(lerp((a / 65536 : U32), (b / 65536 : U32), f),
      lerp((a / 256 % 256 : U32), (b / 256 % 256 : U32), f),
      lerp((a % 256 : U32), (b % 256 : U32), f))

def scale(+c: U32, +k: F32) -> U32:
  near(F32.min((U32.to_f32(c) * k : F32), 255.0))

# light a added over a channel c as a screen does: toward white, never past it
def screen(+c: U32, +a: F32) -> U32:
  near((U32.to_f32(c) + (255.0 - U32.to_f32(c)) * F32.clamp(a, 0.0, 1.0) : F32))

def dim(+c: U32, +k: F32) -> U32:
  rgb(scale((c / 65536 : U32), k), scale((c / 256 % 256 : U32), k), scale((c % 256 : U32), k))

# the halvings from a square that covers `side` down to one of m, a power of
# two
def levels(+m: U32, +side: U32) -> Nat:
  Nat.sub(U32.log2((U32.max(side, m) * 2 - 1 : U32)), U32.log2(m))

# A float as a word of the world's array: its sign the top bit, the rest how
# many of its parts of a whole it is. Bend tells a float's own bits, and
# makes no float of them.
def word(+one: F32, +x: F32) -> U32:
  (F32.to_u32((F32.abs(x) * one : F32)) + Bool.pick(U32, (x < 0.0 : F32), 2147483648, 0) : U32)

def unword(+one: F32, +x: U32) -> F32:
  (U32.to_f32((x .&. 2147483647 : U32)) * Bool.pick(F32, on(x, 2147483648), (0.0 - 1.0 / one : F32), (1.0 / one : F32)) : F32)

# one up to 256, by 2^23 to the whole, which one over 1 comes back from as
# it was; and one up to 2, by 2^30, as it was from a hundredth up
def wide(+x: F32) -> U32: word(8388608.0, x)

def unwide(+x: U32) -> F32: unword(8388608.0, x)

def fine(+x: F32) -> U32: word(1073741824.0, x)

def unfine(+x: U32) -> F32: unword(1073741824.0, x)

# four words of the array, each at its own place
type Four is Data:
  Four{a: U32, b: U32, c: U32, d: U32}

def four_d(+a: U32, +b: U32, +c: U32, r: Array<U32> & U32) -> Array<U32> & Four:
  (w, d) = r
  (w, Four{a, b, c, d})

def four_c(+s: U32, +a: U32, +b: U32, r: Array<U32> & U32) -> Array<U32> & Four:
  (w, c) = r
  four_d(a, b, c, Array.get(U32, w, s))

def four_b(+r: U32, +s: U32, +a: U32, got: Array<U32> & U32) -> Array<U32> & Four:
  (w, b) = got
  four_c(s, a, b, Array.get(U32, w, r))

def four_a(+q: U32, +r: U32, +s: U32, got: Array<U32> & U32) -> Array<U32> & Four:
  (w, a) = got
  four_b(r, s, a, Array.get(U32, w, q))

def fours(w: Array<U32>, +p: U32, +q: U32, +r: U32, +s: U32) -> Array<U32> & Four:
  four_a(q, r, s, Array.get(U32, w, p))

# at p and the word after it, at q and the one after
def four(w: Array<U32>, +p: U32, +q: U32) -> Array<U32> & Four:
  fours(w, p, (p + 1 : U32), q, (q + 1 : U32))

# the kth of four, 0 past them, and the four with x in its place
def nth(f: Four, +k: U32) -> U32:
  Four{a, b, c, d} = f
  Bool.pick(U32, (k < 2 : U32), Bool.pick(U32, U32.is_eq(k, 0), a, b), Bool.pick(U32, U32.is_eq(k, 2), c, Bool.pick(U32, U32.is_eq(k, 3), d, 0)))

def with_nth(f: Four, +k: U32, +x: U32) -> Four:
  Four{a, b, c, d} = f
  Four{Bool.pick(U32, U32.is_eq(k, 0), x, a), Bool.pick(U32, U32.is_eq(k, 1), x, b), Bool.pick(U32, U32.is_eq(k, 2), x, c), Bool.pick(U32, U32.is_eq(k, 3), x, d)}

def put_four(w: Array<U32>, +p: U32, f: Four) -> Array<U32>:
  Four{a, b, c, d} = f
  Array.set(U32, Array.set(U32, Array.set(U32, Array.set(U32, w, p, a), (p + 1 : U32), b), (p + 2 : U32), c), (p + 3 : U32), d)

# the kth nibble of a row of eight, and of one of sixteen
def nibble(+row: U32, +k: U32) -> U32:
  (U32.shrn(row, U32.to_nat((k * 4 : U32))) .&. 15 : U32)

def nibble16(+lo: U32, +hi: U32, +k: U32) -> U32:
  nibble(Bool.pick(U32, (k < 8 : U32), lo, hi), (k % 8 : U32))

# the bits of a byte, a nibble apart
def spread(+b: U32) -> U32:
  +x = ((b .|. b * 4096) .&. 983055 : U32)
  +y = ((x .|. x * 64) .&. 50529027 : U32)
  ((y .|. y * 8) .&. 286331153 : U32)

# what writes an array's map, or the world, at the column (x, z)
def Put(-W: Type) -> Type:
  W -> @+x: U32 -> @+z: U32 -> W

# n columns from (x, z), a step of (dx, dz) apart
def line(~W: Type, ~put: Put(W), n: Nat, w: W, +x: U32, +z: U32, +dx: U32, +dz: U32) -> W:
  match n:
    case 0n:
      w
    case 1n+k:
      line(~W, ~put, k, put(w, x, z), (x + dx : U32), (z + dz : U32), dx, dz)

# n lines of m columns from (x, z), a step of s apart both ways
def lines(~W: Type, ~put: Put(W), n: Nat, +m: Nat, w: W, +x: U32, +z: U32, +s: U32) -> W:
  match n:
    case 0n:
      w
    case 1n+k:
      lines(~W, ~put, k, m, line(~W, ~put, m, w, x, z, 0, s), (x + s : U32), z, s)

import Base

# Little helpers shared by every module: float and integer conversions,
# bit tests, the smoothstep of the two noises, and colours as one word.

def absf(+x: F32) -> F32:
  F32.max(x, (0.0 - x : F32))

def f2u(+x: F32) -> U32:
  F32.to_u32(F32.max(x, 0.0))

def u2f(+x: U32) -> F32:
  U32.to_f32(x)

def on(+mask: U32, +bit: U32) -> Bool:
  ((mask .&. bit) > 0 : U32)

def fracf(+x: F32) -> F32:
  (x - F32.floor(x) : F32)

# an angle modulo a turn
def wrap(+a: F32) -> F32:
  (a - F32.floor((a / 6.2831853 : F32)) * 6.2831853 : F32)

def smooth(+f: F32) -> F32:
  (f * f * (3.0 - 2.0 * f) : F32)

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

# the halvings from a square that covers `side` down to one of m
def levels(fuel: Nat, +m: U32, +side: U32, +k: U32) -> U32:
  match fuel:
    case 0n:
      k
    case 1n+f:
      Bool.pick(U32, (m >= side : U32), k, levels(f, (m * 2 : U32), side, (k + 1 : U32)))

# A float as a word of the world's array: its sign the top bit, the rest how
# many of its parts of a whole it is. Bend tells a float's own bits, and
# makes no float of them.
def word(+one: F32, +x: F32) -> U32:
  (F32.to_u32((absf(x) * one : F32)) + Bool.pick(U32, (x < 0.0 : F32), 2147483648, 0) : U32)

def unword(+one: F32, +x: U32) -> F32:
  (U32.to_f32((x .&. 2147483647 : U32)) * Bool.pick(F32, on(x, 2147483648), (0.0 - 1.0 / one : F32), (1.0 / one : F32)) : F32)

# one up to 256, by 2^23 to the whole, which one over 1 comes back from as
# it was; and one up to 2, by 2^30, as it was from a hundredth up
def wide(+x: F32) -> U32: word(8388608.0, x)

def unwide(+x: U32) -> F32: unword(8388608.0, x)

def fine(+x: F32) -> U32: word(1073741824.0, x)

def unfine(+x: U32) -> F32: unword(1073741824.0, x)

# four words of the array: at p and the word after it, at q and the one after
type Four is Data:
  Four{a: U32, b: U32, c: U32, d: U32}

def four_d(+a: U32, +b: U32, +c: U32, r: Array<U32> & U32) -> Array<U32> & Four:
  (w, d) = r
  (w, Four{a, b, c, d})

def four_c(+q: U32, +a: U32, +b: U32, r: Array<U32> & U32) -> Array<U32> & Four:
  (w, c) = r
  four_d(a, b, c, Array.get(U32, w, (q + 1 : U32)))

def four_b(+q: U32, +a: U32, r: Array<U32> & U32) -> Array<U32> & Four:
  (w, b) = r
  four_c(q, a, b, Array.get(U32, w, q))

def four_a(+p: U32, +q: U32, r: Array<U32> & U32) -> Array<U32> & Four:
  (w, a) = r
  four_b(q, a, Array.get(U32, w, (p + 1 : U32)))

def four(w: Array<U32>, +p: U32, +q: U32) -> Array<U32> & Four:
  four_a(p, q, Array.get(U32, w, p))

def put_four(w: Array<U32>, +p: U32, f: Four) -> Array<U32>:
  Four{a, b, c, d} = f
  Array.set(U32, Array.set(U32, Array.set(U32, Array.set(U32, w, p, a), (p + 1 : U32), b), (p + 2 : U32), c), (p + 3 : U32), d)

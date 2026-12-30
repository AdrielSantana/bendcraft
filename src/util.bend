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

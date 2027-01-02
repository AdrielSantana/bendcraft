import Base
import ./util.bend as Util
import ./noise.bend as Noise

# THE BRICKS' SKIN: a tile of three bricks by eight courses, every second one
# half a brick on, each brick of its own colour and a little out of true,
# chipped, pitted, and with lime on it, in a mortar of sand.

# a brick's place in its course and its own hash; where in it the texel is, in
# blocks from its low corner, and how far from its nearest sides
type Lay is Data:
  Lay{i: U32, j: U32, g: U32, dx: F32, dy: F32}

def lay_fin(+i: U32, +j: U32, +g: U32, +fx: F32, +fy: F32) -> Lay:
  +x = (fx + 0.012 * (Noise.low(g) - 0.5) : F32)
  +y = (fy + 0.01 * (Noise.high(g) - 0.5) + 0.016 * (Noise.low(Util.hash(g, (g / 512 : U32), 3)) - 0.5) * (x - 0.33) : F32)
  Lay{i, j, g, F32.min(x, (0.6666667 - x : F32)), F32.min(y, (0.25 - y : F32))}

def lay(+a: F32, +b: F32) -> Lay:
  +y = ((b + 1.0) * 8.0 : F32)
  +j = F32.to_u32(y)
  +x = ((a + 1.0) * 3.0 + 0.5 * U32.to_f32((j % 2 : U32)) : F32)
  +i = F32.to_u32(x)
  lay_fin((i % 3 : U32), (j % 8 : U32), Util.hash((i % 3 : U32), (j % 8 : U32), 7), ((x - U32.to_f32(i)) * 0.6666667 : F32), ((y - U32.to_f32(j)) * 0.25 : F32))

# a brick's round-cornered slab, over 0 inside it
def slab(+dx: F32, +dy: F32, +n: F32, +chip: F32) -> F32:
  +qx = F32.max((0.035 - dx : F32), 0.0)
  +qy = F32.max((0.035 - dy : F32), 0.0)
  (0.035 - F32.sqrt((qx * qx + qy * qy : F32)) + 0.009 * n - 0.016 * chip : F32)

def pit(n: Noise.Near) -> F32:
  Noise.Near{far, edge, +who} = n
  +r = Noise.low(who)
  (1.0 - Noise.step(0.4, 1.0, (far / (0.02 + 0.34 * r * r * r * r * r) : F32)) : F32)

def clay(+t: F32) -> Noise.Rgb:
  Noise.on(Noise.on(Noise.on(Noise.on(Noise.on(Noise.of(6833211), t, (0.0 - 0.2 : F32), 0.1, 8145982), t, 0.1, 0.35, 9589824), t, 0.35, 0.65, 10510666), t, 0.65, 0.9, 11302492), t, 0.9, 1.2, 8806482)

def brick_fin(+u: F32, +v: F32, +n: F32, +pit: F32, l: Lay) -> U32:
  Lay{i, j, +g, +dx, +dy} = l
  +d = slab(dx, dy, n, Noise.step(0.25, 0.65, Noise.grad(u, v, 13, 15, 21)))
  +body = Noise.step(0.012, 0.024, d)
  +drag = Noise.grad(u, v, 34, 80, 31)
  +k = (U32.to_f32(i) * 0.707 + U32.to_f32(j) * 0.738 + 0.15 * Noise.low(g) : F32)
  +grit = Noise.fbm(~2n, u, v, 56, 56, 40, 0.8)
  +mortar = Noise.lit(Noise.of(11182482), (0.92 + 0.22 * grit + 0.18 * n : F32))
  +face = Noise.lit(clay((Util.fracf(k) + 0.3 * n : F32)), (0.95 + 0.15 * (Noise.high(g) - 0.5) + 0.22 * n + 0.05 * drag - 0.32 * pit : F32))
  +lime = (0.45 * Noise.step(0.1, 0.6, (Noise.grad(u, v, 9, 11, 51) + 0.5 * grit : F32)) * (1.0 - Noise.step(0.02, 0.05, d)) + 0.1 : F32)
  Noise.word(F32.lerp((0.48 + 0.22 * n + 0.1 * grit : F32), (0.86 + 0.12 * (Noise.low(g) - 0.5) + 0.09 * n - 0.16 * pit + 0.03 * drag : F32), body),
    Noise.blend(mortar, Noise.blend(face, mortar, lime), body))

def brick(+u: F32, +v: F32) -> U32:
  brick_fin(u, v, Noise.fbm(~5n, u, v, 18, 18, 11, 0.62), pit(Noise.cells(u, v, 34, 34, 32, 1.0)),
    lay((u + 0.003 * Noise.grad(u, v, 7, 9, 1) : F32), (v + 0.0035 * Noise.grad(u, v, 7, 16, 2) : F32)))

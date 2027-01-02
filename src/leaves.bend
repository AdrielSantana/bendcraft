import Base
import ./util.bend as Util
import ./grass.bend as Grass
import ./skin.bend as Skin
import ./noise.bend as Noise

# THE LEAVES: where their skin lies on a block's face as the wind moves it, for
# the walks that go through its holes and for the face that shows it. A leaf
# block's skin starts at a place of its own, so that no two blocks are alike,
# and where the relief is under gaps() there is no leaf: a walk that comes into
# the block there goes on as through air, so a canopy shows the sky, and lets
# the sun down, between its leaves.

# the height under which the eye goes through, of 255, and the sun: under a
# canopy its ray enters three or four leaf blocks, and through the eye's gaps
# alone a tree's shadow holds almost no fleck of light
def gaps() -> U32: 56
def sun_gaps() -> U32: 120

# Where the skin lies under a point of a face, in blocks of its tile of two:
# (fx, fy, fz) the point in its cell, axis 0, 1 or 2 the face's, s the column's
# slot and y the cell's height. The gusts that push the grass slide it along the
# wind, and less up and across, each block quivering at a phase of its own; wind
# is the clock, 0 for still leaves. The gusts run over the column's slot,
# x * 128 + z of the world whatever the window, so that the sway never jumps as
# the window moves.
def under(+wind: U32, +s: U32, +y: U32, +axis: U32, +fx: F32, +fy: F32, +fz: F32) -> Skin.At:
  +h = Util.hash(s, y, 4211)
  +d = Bool.pick(F32, (wind > 0 : U32), (Grass.gusting((U32.to_f32(s) * 0.0078125 : F32), wind, (1.7 * F32.sin((U32.to_f32((s % 128 : U32)) * 0.23 : F32)) : F32)) * Grass.quiver(wind, Noise.low(h)) * 0.2 : F32), 0.0)
  +x = U32.is_eq(axis, 0)
  +top = U32.is_eq(axis, 1)
  Skin.At{(Bool.pick(F32, x, (fz - 0.6 * d : F32), (fx - d : F32)) + 2.0 * Noise.low(h) + 2.0 : F32),
    (Bool.pick(F32, top, (fz - 0.6 * d : F32), (fy - 0.4 * d : F32)) + 2.0 * Noise.high(h) + 2.0 : F32)}

# the array's word of the skin there, of the level l
def word_at(+l: U32, p: Skin.At) -> U32:
  Skin.At{u, v} = p
  +k = (U32.to_f32(Skin.side(l)) * 0.5 : F32)
  Skin.texel_of(5, l, F32.to_u32((u * k : F32)), F32.to_u32((v * k : F32)))

# the level whose holes a ray sees at t
def level(+t: F32) -> U32: U32.min(U32.from_nat(U32.log2(F32.to_u32(F32.max((t * 0.5 : F32), 1.0)))), 4)

def open(+word: U32, +gap: U32) -> Bool: (word / 16777216 < gap : U32)

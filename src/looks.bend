import Base

# THE LOOKS: what a pixel can do without, a bit each, so that the profile
# (test/profile.bend) turns each off alone. Most are bits of the scene's
# fl and the rest high bits of its base, whose low 14 address the ring
# (Camera.Scene): a look's def says which by where it stands. Test one with
# Util.on.

# ---------- of Scene.fl ----------
def shadow() -> U32: 1
def occlusion() -> U32: 2
def texture() -> U32: 4
def fog() -> U32: 8

# the eye sees into the ice
def ice() -> U32: 32

# what a skin's relief does: the ray that goes down into it, the light on its
# slopes and its shadow on itself
def relief() -> U32: 64

# the climate's green in the grass and the leaves
def greens() -> U32: 16

def clouds() -> U32: 128
def cloud_shadow() -> U32: 256
def rain() -> U32: 512
def wet() -> U32: 1024
def meadow() -> U32: 2048

# the leaves' holes, the sun through them, their sway in the wind
def holes() -> U32: 4096
def leaf_light() -> U32: 8192
def leaf_wind() -> U32: 16384

# the surface seen from under the water
def underside() -> U32: 32768

# the meadow in the water's mirrors
def mirror_meadow() -> U32: 65536

# the light's colour, the sun's halo, the sun in the lens
def hue() -> U32: 131072
def halo() -> U32: 262144
def lens() -> U32: 524288

def ripples() -> U32: 1048576
def water() -> U32: 2097152
def water_fog() -> U32: 4194304
def fresnel() -> U32: 8388608
def sky_mirror() -> U32: 16777216

# the clock's sun; off, a sun that stands still
def day() -> U32: 33554432
def gradient() -> U32: 67108864
def sun() -> U32: 134217728
def horizon() -> U32: 268435456
def stars() -> U32: 536870912
def moon() -> U32: 1073741824
def height_fog() -> U32: 2147483648

def all() -> U32: 4294967295

# what only a wet world shows: the camera leaves it out of a dry one's
def rainy() -> U32: 1536

# ---------- of Scene.base ----------
# what the frame knows of the world: the torch in the eye's hand, and a
# cell of partial water in the window, so the rays clip to planes
def held() -> U32: 67108864
def partial() -> U32: 536870912

# the world in the water's mirror, the caustic on its bed, the sun's light
# in the haze, the torches' light
def world_mirror() -> U32: 134217728
def caustic() -> U32: 268435456
def shafts() -> U32: 1073741824
def torches() -> U32: 2147483648

def all_base() -> U32: 3623878656

# the camera's base: the ring's corner, whose low 14 bits a world's load
# needs, and the looks `more` asks for, bits 27..31, which change no load
def in_base(base: U32, more: U32) -> U32:
  ((base .&. 16383) .|. (more .&. 4160749568) : U32)

def with_partial(+more: U32, some: Bool) -> U32:
  Bool.pick(U32, some, (more .|. partial() : U32), more)

import Base

# THE HEIGHTS: what the vertical is measured from. A leaf of the modules, so
# that the sky and the clouds, which the world reads, may read it too.

# the first height over the sea: water fills the open cells under it
def sea() -> U32: 12

# its surface
def level() -> F32: U32.to_f32(sea())

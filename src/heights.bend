import Base

# THE HEIGHTS: what the vertical is measured from. A leaf of the modules, so
# that the sky and the clouds, which the world reads, may read it too.

# a column's heights are 0 to top() - 1, and the plane over them
def top() -> U32: 128
def roof() -> F32: U32.to_f32(top())

# the first height over the sea: water fills the open cells under it
def sea() -> U32: 12

# its surface
def level() -> F32: U32.to_f32(sea())

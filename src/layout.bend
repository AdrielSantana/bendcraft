import Base

# THE ARRAY: what each word of the world's one array holds, the parts one
# after another. A part's first word is the one before its end, so a part
# that grows moves those after it. All of them lie in 2^depth() words; only a
# render's grids, the last, make the array deeper (Screen.room).
def depth() -> Nat: 20n

# the columns around the player, sixteen words each (World.col_at)
def far() -> U32: 262144

# the terrain beyond them, a word a column mod 256 (World.far_at)
def clouds() -> U32: (far() + 65536 : U32)

# the clouds' coverage, its broad octaves and its fine ones (Clouds.map_at)
def fine() -> U32: (clouds() + 65536 : U32)

# the meadow (Meadow.map_at)
def meadow() -> U32: (fine() + 65536 : U32)

# the flow's marks, a word a column of the window (World.mark_at)
def marks() -> U32: (meadow() + 65536 : U32)

# the torches' light, four words a column (World.light_at)
def light() -> U32: (marks() + 16384 : U32)

# a frame's camera, 32 words (Camera.cam_put), then 32 that count the blocks
# taken and the pixels, as many as the render needs (Screen.room)
def camera() -> U32: (light() + 65536 : U32)
def pixels() -> U32: (camera() + 64 : U32)

# ---------- a column's sixteen words, from its slot ----------
# the solid mask at the slot; the types, a nibble a height; the water's
# mask; its amounts, a byte a height; the leaf plane, bit y where the block
# is leaves, or a torch where it is not solid; the cells of partial water. A
# ray reads the masks from one line of memory
def type_at(+slot: U32, +y: U32) -> U32: (slot + 1 + y / 8 : U32)
def water_at(+slot: U32) -> U32: (slot + 5 : U32)
def amount_at(+slot: U32, +y: U32) -> U32: (slot + 6 + y / 4 : U32)
def leaf_at(+slot: U32) -> U32: (slot + 14 : U32)
def partial_at(+slot: U32) -> U32: (slot + 15 : U32)

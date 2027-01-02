import Base

# THE ARRAY: what each word of the world's one array holds, the parts one
# after another. A part's first word is the one before its end, so a part
# that grows moves those after it. All of them lie in 2^depth() words; only a
# render's grids, the last, make the array deeper (Screen.room).
def depth() -> Nat: 23n

# First the columns around the player, 128 heights each, in four sections of
# 32 one over another: a ring of 16384 sections of the floor, then those over
# them (World.sec_at). Thirty-two words a section.

# the terrain beyond them, a word a column mod 256 (World.far_at)
def far() -> U32: 2097152

# the clouds' coverage, its broad octaves and its fine ones (Clouds.map_at)
def clouds() -> U32: (far() + 65536 : U32)
def fine() -> U32: (clouds() + 65536 : U32)

# the meadow (Meadow.map_at)
def meadow() -> U32: (fine() + 65536 : U32)

# the grass's greens, a word a column mod 256 (Meadow.green_at)
def greens() -> U32: (meadow() + 65536 : U32)

# over each 8 x 8 places of the ring, how high anything of its columns
# reaches (World.crest_at)
def crests() -> U32: (greens() + 65536 : U32)

# the blocks' skins, 87382 words each, with room for 24 (src/skin.bend)
def skins() -> U32: (crests() + 256 : U32)

# a frame's camera, 32 words (Camera.cam_put), then 32 that count the blocks
# taken and the pixels, as many as the render needs (Screen.room)
def camera() -> U32: (skins() + 2097168 : U32)
def pixels() -> U32: (camera() + 64 : U32)

# ---------- a section's thirty-two words, from its slot ----------
# What an edit changes is the first fourteen: the solid mask at the slot,
# the types, a nibble a height, the water's mask, and its amounts, a byte a
# height. The rest follows from them or from the neighbours, so that a ray
# finds all it asks of a cell in one line of memory: the leaf plane, bit y
# where the block is leaves, or a torch where it is not solid; the cells of
# partial water; the air over a solid block, of this section or the one
# under it; the solid mask and the leaf plane of the section over it. Then
# the flow's marks; in the lowest section alone the column's roof, one over
# its highest block, and its top, one over its highest block, water or torch;
# in every one where its ice is; one to spare; then the torches' light and how
# far each cell lies from the open sky (src/dark.bend), a nibble a height each.
def type_at(+slot: U32, +y: U32) -> U32: (slot + 1 + y / 8 % 4 : U32)
def water_at(+slot: U32) -> U32: (slot + 5 : U32)
def amount_at(+slot: U32, +y: U32) -> U32: (slot + 6 + y / 4 % 8 : U32)
def leaf_at(+slot: U32) -> U32: (slot + 14 : U32)
def partial_at(+slot: U32) -> U32: (slot + 15 : U32)
def floor_at(+slot: U32) -> U32: (slot + 16 : U32)
def over_at(+slot: U32) -> U32: (slot + 17 : U32)
def marks_at(+slot: U32) -> U32: (slot + 19 : U32)
def roof_at(+slot: U32) -> U32: (slot + 20 : U32)
def top_at(+slot: U32) -> U32: (slot + 21 : U32)
def ice_at(+slot: U32) -> U32: (slot + 22 : U32)
# the two lights' words, alike but for their plane
def light() -> U32: 24
def dark() -> U32: 28
def level_at(+plane: U32, +slot: U32, +y: U32) -> U32: (slot + plane + y / 8 % 4 : U32)

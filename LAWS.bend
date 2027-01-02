# LAWS.bend: the rules of Bendcraft the checker proves. A human writes this
# file; PROOF.bend closes each law, and `bend PROOF.bend` is the gate.
#
# What belongs here is what the checker can decide: integer and bit rules,
# stated on the values the game actually uses. The float physics (a player
# never inside a block, a jump that lands) is checked by test/physics.bend
# and test/play.bend, not proved.

import Base
import ./src/camera.bend as Camera
import ./src/walk.bend as Walk
import ./src/util.bend as Util
import ./src/layout.bend as Layout
import ./src/skin.bend as Skin
import ./src/looks.bend as Looks
import ./src/terrain.bend as Terrain
import ./src/world.bend as World
import ./src/heights.bend as Heights
import ./src/dark.bend as Dark
import ./src/player.bend as Player
import ./src/day.bend as Day
import ./src/inventory.bend as Inventory
import ./src/water.bend as Water
import ./src/flow.bend as Flow
import ./src/meadow.bend as Meadow
import ./src/hud.bend as Hud
import ./src/screen.bend as Screen
import ./src/shafts.bend as Shafts
import ./src/rain.bend as Rain

# --- a cell as one word: (lx * top + y) * 128 + lz, and back --------------
# The pick's. The checker computes integers, not floats: the law is on the
# integer packing, and Player.pk is that packing of the floored coordinates.
# It holds for every cell of the window, x and z under 128 and y under the
# top.

law cell_reads_back:
  for +x: U32
  for +y: U32
  for +z: U32
  for hx: {(x < 128 : U32) == True{} : Bool}
  for hy: {(y < Heights.top() : U32) == True{} : Bool}
  for hz: {(z < 128 : U32) == True{} : Bool}
  {(World.ix_x(World.pk_u(x, y, z)), (World.ix_y(World.pk_u(x, y, z)), World.ix_z(World.pk_u(x, y, z)))) == (x, (y, z)) : U32 & (U32 & U32)}

# The world's floor stands: no block of the lowest height breaks, and every
# one over it does.

law the_world_s_floor_stands:
  for +x: U32
  for +z: U32
  for hx: {(x < 128 : U32) == True{} : Bool}
  for hz: {(z < 128 : U32) == True{} : Bool}
  {Player.breaks(World.pk_u(x, 0, z)) == False{} : Bool}

law a_block_over_the_floor_breaks:
  {List.map(~U32, ~Bool, ~(+y => Player.breaks(World.pk_u(64, y, 64))), [1, 2, 31, 32, 64, 127]) == [True{}, True{}, True{}, True{}, True{}, True{}] : List<Bool>}

# --- the ring: a 128x128 window falls one-to-one on the 16384 columns ------
# world column (x, z) is the (x * 128 + z) mod 2^14 th of the ring, 32 words
# a section and its four sections 2^19 words apart; the far corner of a
# window is 16383 columns after the near one, and the column after the end
# of a row is the next one, so the window's 16384 columns are the 16384
# slots of a height, each once

law ring_window_spans_the_slots:
  {((World.sec_at((1048512 * 128 + 1048512 : U32), 127, 0, 127) - World.sec_at((1048512 * 128 + 1048512 : U32), 0, 0, 0)) .&. 524287 : U32) == (16383 * 32 : U32) : U32}

law ring_rows_are_consecutive:
  {(World.sec_at((1048512 * 128 + 1048512 : U32), 1, 0, 0) - World.sec_at((1048512 * 128 + 1048512 : U32), 0, 0, 127) : U32) == 32 : U32}

law a_column_s_sections_stand_one_over_another:
  {List.map(~U32, ~U32, ~(+y => (World.sec_at(7, 5, y, 9) - World.sec_at(7, 5, 0, 9) : U32)), [0, 31, 32, 63, 64, 95, 96, 127])
    == [0, 0, 524288, 524288, 1048576, 1048576, 1572864, 1572864] : List<U32>}

law a_section_knows_its_first_height:
  {List.map(~U32, ~U32, ~(+y => World.low_of(World.sec_at(7, 127, y, 127))), [0, 31, 32, 63, 64, 95, 96, 127])
    == [0, 0, 32, 32, 64, 64, 96, 96] : List<U32>}

# --- an edit is one bit ----------------------------------------------------

law place_sets_the_bit:
  {World.setbit(1023, 1048576, True{}) == 1049599 : U32}

law break_clears_the_bit:
  {World.setbit(1049599, 1048576, False{}) == 1023 : U32}

law break_of_air_is_nothing:
  {World.setbit(1023, 1048576, False{}) == 1023 : U32}

# --- a block's type: four bits in a section's words ------------------------
# nib_set writes one nibble and keeps the others; nib_get reads it back

law nib_roundtrip:
  {World.nib_get(World.nib_set(0, 5, 7), 5) == 7 : U32}

law nib_keeps_the_one_below:
  {World.nib_get(World.nib_set(4294967295, 5, 0), 4) == 15 : U32}

law nib_keeps_the_one_above:
  {World.nib_get(World.nib_set(4294967295, 5, 0), 6) == 15 : U32}

law nib_top_of_the_word:
  {World.nib_get(World.nib_set(0, 7, 9), 7) == 9 : U32}

# --- what the terrain is made of ---------------------------------------------
# A column's look says its blocks: its top, the three under it, the eleven
# under those, and stone. What a cave leaves on top of one is the top of
# another, so that the far map, which keeps a look and no cave, shows it.

def at_depths(looks: List<&2, U32>, +k: U32, +cave: Bool) -> List<U32>:
  match looks:
    case []: Nil{}
    case +look <> rest:
      Bool.pick(U32, cave, Terrain.type_at(Terrain.bared(look, k), 0, 71), Terrain.type_at(look, k, 71)) <> at_depths(rest, k, cave)

# the sixteen looks' blocks k deep at height 71, or what they show there once
# a cave has taken the k over them
def at_depth(+k: U32, +cave: Bool) -> List<U32>:
  at_depths([0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15], k, cave)

law a_look_says_its_blocks:
  {(at_depth(0, False{}), at_depth(3, False{}), at_depth(14, False{})) ==
    ([0, 0, 0, 0, 0, 0, 7, 7, 3, 13, 2, 7, 3, 10, 1, 12], [1, 1, 1, 1, 1, 1, 7, 7, 3, 13, 2, 2, 3, 10, 1, 1], [2, 2, 2, 2, 2, 2, 2, 2, 10, 13, 2, 2, 2, 10, 2, 2])
    : List<U32> & (List<U32> & List<U32>)}

law under_fifteen_blocks_all_is_stone:
  {at_depth(15, False{}) == [2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2] : List<U32>}

law the_badlands_lie_in_layers:
  {List.map(~U32, ~U32, ~(+y => Terrain.type_at(9, 0, y)), [64, 65, 69, 74, 79, 96, 101]) == [10, 13, 6, 10, 13, 10, 6] : List<U32>}

law what_a_cave_bares_is_a_look_s_top:
  {(at_depth(1, True{}), at_depth(4, True{})) == (at_depth(1, False{}), at_depth(4, False{})) : List<U32> & List<U32>}

# a column of ground h high of a look, the caves `open` through the heights
# 32 to 63 of it, under the trees ts, at the world's column (8, 8)
def land(+h: U32, +look: U32, +open: U32, ts: List<&2, Terrain.Tree>) -> Terrain.Column:
  Terrain.Column{Terrain.Ground{h, look, 0, Terrain.belows(h), Util.Four{0, open, 0, 0}}, Terrain.growth(ts, 8, 8)}

def sect(c: Terrain.Column, +y: U32) -> World.Col: World.section(c, 8, y, 8)

# its types at the eight heights from y, a multiple of eight, on
def nibs(n: Nat, +word: U32) -> List<U32>:
  match n:
    case 0n: Nil{}
    case 1n+k: (word % 16 : U32) <> nibs(k, (word / 16 : U32))

def types_in(c: World.Col, +y: U32) -> List<U32>:
  World.Col{m, types, water, lv} = c
  nibs(8n, Util.nth(types, (y / 8 % 4 : U32)))

def types(c: Terrain.Column, +y: U32) -> List<U32>:
  types_in(sect(c, y), y)

law a_soil_goes_on_under_a_section_s_edge:
  {types(land(65, 0, 0, Nil{}), 56) == [2, 2, 2, 2, 2, 1, 1, 1] : List<U32>}

law the_sea_fills_what_the_rock_leaves_under_it:
  {(World.masks(sect(land(60, 14, 0, Nil{}), 32)), World.masks(sect(land(60, 14, 0, Nil{}), 64))) == ((268435455, 4026531840), (0, 0)) : (U32 & U32) & (U32 & U32)}

law a_frozen_sea_wears_ice_and_its_bed_soil:
  {(World.masks(sect(land(60, 15, 0, Nil{}), 32)), types(land(60, 15, 0, Nil{}), 56)) == ((2415919103, 1879048192), [1, 1, 1, 1, 0, 0, 0, 12]) : (U32 & U32) & List<U32>}

law a_cave_holds_air:
  {World.masks(sect(land(60, 0, 65280, Nil{}), 32)) == (268370175, 4026531840) : U32 & U32}

# A pine six blocks tall on snow 91 high: its trunk and, over it, its
# leaves, in the two sections it stands in, the last of them the snow its
# ground wears.
law a_tree_stands_over_a_section_s_edge:
  {(types(land(91, 7, 0, Terrain.Tree{3, 8, 8, 91, 6} <> Nil{}), 88), types(land(91, 7, 0, Terrain.Tree{3, 8, 8, 91, 6} <> Nil{}), 96))
    == ([7, 7, 7, 4, 4, 4, 4, 4], [4, 5, 5, 7, 0, 0, 0, 0]) : List<U32> & List<U32>}

# The top of a jungle's column with the tallest tree of a kind on ground h
# high, if one grows there: none ends over 124, the highest top a far cell
# tells, and over that one the far walk would see through the hill.
def treetop(+h: U32, +kind: U32) -> U32:
  World.far_top(World.far_fin(Terrain.far(land(h, 5, 0, Terrain.rooted(Terrain.Ground{h, 5, 0, Terrain.belows(h), Util.Four{0, 0, 0, 0}}, 5, kind, 8, 8, 11, Nil{})))))

law no_tree_ends_over_what_a_far_cell_tells:
  {(List.map(~U32, ~U32, ~(+kind => treetop(109, kind)), [1, 2, 3, 4, 5, 6]), List.map(~U32, ~U32, ~(+kind => treetop(110, kind)), [1, 2, 3, 4, 5, 6]))
    == ([117, 118, 120, 117, 124, 112], [110, 110, 110, 110, 110, 110]) : List<U32> & List<U32>}

# --- the keys: one the game does not know sets no bit --------------------

law unknown_key_is_no_bit:
  {Player.kmask(65) == 0 : U32}

# --- the wheel: the choice goes around the sixteen slots ------------------

law wheel_goes_around:
  {(Player.roll(15, 1), Player.roll(0, 15)) == (0, 15) : U32 & U32}

# --- the readout: a word of its own --------------------------------------
# the numbers read back; past their room they stop at 99.9 and 255; zeros
# are the game's frame, and a frame a second shows

law stat_reads_back:
  {(Hud.stat_ms(Hud.stat_of(164, 60)), Hud.stat_fps(Hud.stat_of(164, 60))) == (164, 60) : U32 & U32}

law stat_stops_at_its_room:
  {(Hud.stat_ms(Hud.stat_of(5000, 900)), Hud.stat_fps(Hud.stat_of(5000, 900))) == (999, 255) : U32 & U32}

law stat_zero_is_the_game:
  {Hud.stat_on(Hud.stat_of(0, 0)) == False{} : Bool}

law a_frame_a_second_shows:
  {Hud.stat_on(Hud.stat_of(0, 1)) == True{} : Bool}

# The integer phase is the sole input to the sun's trigonometry. A whole
# turn returns it for every clock word, including U32 wrap.

law day_wraps_to_dawn:
  {Day.phase(Day.advance(1048575, 1)) == 0 : U32}

law day_returns_after_a_full_turn:
  for t: U32
  {Day.phase(Day.advance(t, Day.length())) == Day.phase(t) : U32}

# H and G, held, run the clock 64 times as fast, G back and no further
# than the first dawn; with neither held it is the clock.
law the_clock_runs_as_ever_with_no_key:
  for t: U32
  for ms: U32
  {Day.run(t, ms, False{}, False{}) == Day.advance(t, ms) : U32}

law h_runs_the_clock_64_times_as_fast:
  {Day.run(1000, 16, True{}, False{}) == 2024 : U32}

law g_runs_it_back_no_further_than_dawn:
  {(Day.run(5000, 16, False{}, True{}), Day.run(1000, 16, False{}, True{})) == (3976, 0) : U32 & U32}

# A cell and its inventory count keep the same total after every action,
# and after any list of actions, including attempts to spend from zero.
law inventory_transfer_conserves:
  for put: Bool
  for solid: Bool
  for n: Nat
  {Inventory.stock(Inventory.transfer(put, solid, n)) == Inventory.stock(Inventory.Transfer{solid, n, False{}}) : Nat}

law inventory_trace_conserves:
  for actions: List<Bool>
  for m: Inventory.Transfer
  {Inventory.stock(Inventory.trace(actions, m)) == Inventory.stock(m) : Nat}

law inventory_zero_cannot_place:
  {Inventory.transfer(True{}, False{}, 0n) == Inventory.Transfer{False{}, 0n, False{}} : Inventory.Transfer}

law inventory_air_gives_nothing:
  for n: Nat
  {Inventory.transfer(False{}, False{}, n) == Inventory.Transfer{False{}, n, False{}} : Inventory.Transfer}

law inventory_occupied_cannot_spend:
  for n: Nat
  {Inventory.transfer(True{}, True{}, n) == Inventory.Transfer{True{}, n, False{}} : Inventory.Transfer}

law inventory_break_place_restores:
  for n: Nat
  {Inventory.again(True{}, Inventory.transfer(False{}, True{}, n)) == Inventory.Transfer{True{}, n, True{}} : Inventory.Transfer}

law inventory_keeps_slot_count:
  for xs: List<&2, Nat>
  for i: Nat
  for +put: Bool
  for +solid: Bool
  {List.length(&2, Nat, Inventory.edited(Inventory.edit(xs, i, put, solid))) == List.length(&2, Nat, xs) : Nat}

# The HUD's counts are seven bits each, four a word: boundary and mixed
# packings, the bucket's 510 units shown as its two full cells.
def hud_sample() -> List<&2, Nat>:
  [0n, 1n, 9n, 10n, 99n, 100n, 1001n, 42n, 510n, 0n, 5n, 6n, 7n, 8n, 12n, 101n]

def hud_sample_at(n: Nat, +i: U32) -> List<U32>:
  match n:
    case 0n: Nil{}
    case 1n+k: Con{Inventory.hud_count(Inventory.hud(hud_sample()), i), hud_sample_at(k, (i + 1 : U32))}

law inventory_hud_slots_read_back:
  {hud_sample_at(Inventory.slots(), 0) == [0, 1, 9, 10, 99, 100, 100, 42, 2, 0, 5, 6, 7, 8, 12, 100] : List<U32>}

law inventory_hud_empty_is_zero:
  {Inventory.hud(Inventory.empty()) == Util.Four{0, 0, 0, 0} : Util.Four}

law save_and_quit_survive_the_step:
  {Player.io_edges(65535) == 4352 : U32}

# A cell's water never makes it a solid, whatever is placed.
law water_place_is_not_solid:
  {World.masks(World.edit_col(World.col6(0, 0, 0, 0, 0, 0), 31, True{}, 8)) == (0, 2147483648) : U32 & U32}

law solid_displaces_water:
  {World.masks(World.edit_col(World.col6(0, 0, 0, 0, 0, 1024), 10, True{}, 6)) == (1024, 0) : U32 & U32}

law water_edit_keeps_neighbors:
  {World.masks(World.edit_col(World.col6(16, 0, 0, 0, 0, 32), 10, True{}, 8)) == (16, 1056) : U32 & U32}

law draining_water_keeps_solids:
  {World.masks(World.edit_col(World.col6(16, 0, 0, 0, 0, 1056), 10, False{}, 0)) == (16, 32) : U32 & U32}

law water_cannot_replace_a_bank:
  {World.edit_col(World.col6(1024, 0, 1536, 0, 0, 2048), 10, True{}, 8) == World.col6(1024, 0, 1536, 0, 0, 2048) : World.Col}

# --- the amount of water in a cell: a byte, 0 to 255 -------------------------
# A column born of the terrain or of an edit is full wherever its mask
# has a bit; the mask's bit follows the amount; a solid cell holds none.
# The byte of height y is byte y % 4 of word y / 4; the host and the
# device read the same byte; a cell is partial exactly between 0 and 255.

law full_levels_follow_the_mask:
  {World.full_levels(1056) == World.Levels{0, 65280, 16711680, 0, 0, 0, 0, 0} : World.Levels}

law full_levels_of_a_dry_column:
  {World.full_levels(0) == World.Levels{0, 0, 0, 0, 0, 0, 0, 0} : World.Levels}

law amount_reads_its_byte:
  {World.amount(World.Levels{0, 0, 255, 0, 0, 0, 0, 0}, 10) == 0 : U32}

law amount_reads_its_byte_up:
  {World.amount(World.Levels{0, 0, 255, 0, 0, 0, 0, 0}, 8) == 255 : U32}

law a_byte_reads_back:
  {World.byte_get(World.byte_set(4294967295, 7, 200), 7) == 200 : U32}

law a_byte_set_keeps_the_others:
  {World.byte_set(4294967295, 7, 200) == 3372220415 : U32}

law water_placed_is_a_full_cell:
  {World.levels(World.edit_col(World.col6(0, 0, 0, 0, 0, 0), 10, True{}, 8)) == World.Levels{0, 0, 16711680, 0, 0, 0, 0, 0} : World.Levels}

law solid_placed_holds_no_water:
  {World.levels(World.edit_col(World.col6(0, 0, 0, 0, 0, 1024), 10, True{}, 6)) == World.Levels{0, 0, 0, 0, 0, 0, 0, 0} : World.Levels}

law pour_sets_the_amount_and_the_bit:
  {World.masks(World.pour_col(World.col6(0, 0, 0, 0, 0, 0), 10, 3)) == (0, 1024) : U32 & U32}

law pour_keeps_the_amount:
  {World.levels(World.pour_col(World.col6(0, 0, 0, 0, 0, 0), 10, 3)) == World.Levels{0, 0, 196608, 0, 0, 0, 0, 0} : World.Levels}

law pour_of_nothing_clears_the_bit:
  {World.masks(World.pour_col(World.col6(0, 0, 0, 0, 0, 1024), 10, 0)) == (0, 0) : U32 & U32}

law pour_is_capped_at_255:
  {World.levels(World.pour_col(World.col6(0, 0, 0, 0, 0, 0), 10, 300)) == World.Levels{0, 0, 16711680, 0, 0, 0, 0, 0} : World.Levels}

law a_poured_cell_is_partial:
  {World.partial_mask(World.levels(World.pour_col(World.col6(0, 0, 0, 0, 0, 0), 10, 3))) == 1024 : U32}

law a_full_cell_is_not_partial:
  {World.partial_mask(World.full_levels(1056)) == 0 : U32}

law pour_into_a_solid_is_nothing:
  {World.pour_col(World.col6(1024, 0, 1536, 0, 0, 0), 10, 5) == World.col6(1024, 0, 1536, 0, 0, 0) : World.Col}

# --- the bucket: the ninth slot moves water, never makes it ------------------
# What it takes from a cell is all the cell holds, nothing from a solid or
# from outside the window (the probe's 256); what it pours is what the
# cell lacks, 255 into air, nothing into a full cell or a solid; and the
# HUD shows the full cells it holds.

law the_bucket_takes_the_cell_whole:
  {Player.pail_take(False{}, 100) == 100 : U32}

law the_bucket_takes_nothing_from_a_solid:
  {Player.pail_take(False{}, 256) == 0 : U32}

law a_pour_is_what_the_cell_lacks:
  {Player.pail_take(True{}, 100) == 155 : U32}

law a_pour_into_air_is_a_full_cell:
  {Player.pail_take(True{}, 0) == 255 : U32}

law a_pour_into_a_full_cell_is_nothing:
  {Player.pail_take(True{}, 255) == 0 : U32}

law a_pour_into_a_solid_is_nothing:
  {Player.pail_take(True{}, 256) == 0 : U32}

law the_bucket_shows_its_full_cells:
  {(Inventory.pail(254n), Inventory.pail(765n), Inventory.pail(99999n)) == (0, 3, 100) : U32 & (U32 & U32)}

# --- the far map: a word a column past the window ----------------------------
# The window's slots wrap in the array's low 2^21 words; the far map's
# columns live above them, at their coordinates mod 256; its corner is
# the window's less 64, so the render's read of a window column, in the
# map's coordinates over far_cam's remainders, is the host's write of
# that world column. A column's word is its run from the floor and what
# hangs over it, leaves or a ledge of the ground, and its top the higher of
# the two, the cell's skip's measure; its types are the window's: the
# ground's by depth, the trunk's wood, the sea over its bed, the leaves.

law the_window_wraps_under_the_far_map:
  {((World.sec_at(16383, 127, 127, 127) + 31 : U32) < World.far_at(0, 0) : U32) && ((World.sec_at(16383, 0, 127, 0) + 32 : U32) <= World.far_at(0, 0) : U32) == True{} : Bool}

law far_columns_live_above_the_window:
  {(World.far_at(0, 0), World.far_at(255, 255), World.far_at(259, 511)) == (2097152, 2162687, 2098175) : U32 & (U32 & U32)}

law the_render_reads_what_the_host_wrote:
  {World.far_at((World.far_cam(World.Meta{Map.new(&2, World.Col), 1048513, 1048514, Nil{}, 0, 0}) / 256 + 256 + 5 + 64 : U32),
                (World.far_cam(World.Meta{Map.new(&2, World.Col), 1048513, 1048514, Nil{}, 0, 0}) % 256 + 256 + 127 + 64 : U32))
     == World.far_at((1048513 + 5 : U32), (1048514 + 127 : U32)) : U32}

def parts(+word: U32) -> List<U32>:
  [World.far_ground(word), World.far_run(word), World.far_low(word), World.far_top(word), World.far_look(word), Bool.pick(U32, World.far_rock(word), 1, 0)]

law a_far_word_reads_back:
  {(parts(World.far_word(70, 75, 80, 95, 5, 1)), parts(World.far_under(World.far_word(127, 127, 127, 127, 15, 0), 121)), World.far_cell(World.far_under(World.far_word(127, 127, 127, 127, 15, 1), 121)))
    == ([70, 75, 80, 95, 5, 1], [127, 127, 127, 127, 15, 0], 124) : List<U32> & (List<U32> & U32)}

law a_far_column_is_its_run_and_its_crown:
  {(World.far_fin(Terrain.far(land(70, 0, 0, Nil{}))), World.far_fin(Terrain.far(land(70, 1, 0, Terrain.Tree{1, 8, 8, 70, 5} <> Nil{}))), World.far_fin(Terrain.far(land(70, 1, 0, Terrain.Tree{1, 8, 10, 70, 5} <> Nil{}))))
    == (World.far_word(70, 70, 70, 70, 0, 0), World.far_word(70, 75, 75, 77, 1, 0), World.far_word(70, 70, 73, 75, 1, 0)) : U32 & (U32 & U32)}

law a_far_bed_lies_under_the_sea_s_plane:
  {(World.far_fin(Terrain.far(land(50, 14, 0, Nil{}))), World.far_fin(Terrain.far(land(50, 15, 0, Nil{})))) == (World.far_word(50, 64, 64, 64, 14, 0), World.far_word(64, 64, 64, 64, 15, 0)) : U32 & U32}

# rock to 64 and a ledge from `low` to 90 over it
def ledge(+low: U32) -> Terrain.Column:
  Terrain.Column{Terrain.Ground{90, 1, 0, Terrain.lacking(Util.Four{4294967295, 4294967295, 67108863, 0}, Terrain.lacking(Terrain.belows(low), Terrain.belows(64))), Util.Four{0, 0, 0, 0}}, Terrain.growth(Nil{}, 8, 8)}

law a_far_ledge_hangs_and_a_thick_one_is_the_ground:
  {(World.far_fin(Terrain.far(ledge(78))), World.far_fin(Terrain.far(ledge(74)))) == (World.far_word(64, 64, 78, 90, 1, 1), World.far_word(90, 90, 90, 90, 1, 0)) : U32 & U32}

law a_far_ground_is_grass_dirt_and_stone:
  {List.map(~U32, ~U32, ~(+y => World.far_type(World.far_word(70, 70, 70, 70, 0, 0), y)), [69, 66, 65]) == [0, 1, 2] : List<U32>}

law a_far_trunk_is_wood_under_its_leaves:
  {(List.map(~U32, ~U32, ~(+y => World.far_type(World.far_word(70, 75, 75, 77, 1, 0), y)), [71, 75, 76]), List.map(~U32, ~U32, ~(+y => World.far_type(World.far_word(70, 75, 75, 77, 7, 0), y)), [69, 75, 76]))
    == ([4, 5, 5], [7, 5, 7]) : List<U32> & List<U32>}

law a_far_ledge_is_the_ground_s_own:
  {List.map(~U32, ~U32, ~(+y => World.far_type(World.far_word(64, 64, 78, 90, 1, 1), y)), [89, 87, 78, 63]) == [0, 1, 2, 0] : List<U32>}

law the_far_sea_is_water_over_its_bed:
  {(World.far_type(World.far_word(61, 64, 64, 64, 14, 0), 63), World.far_type(World.far_word(61, 64, 64, 64, 14, 0), 60)) == (8, 1) : U32 & U32}

# the far walk goes through the sea to its bed: a sea column is solid to
# its ground, a trunk's to its wood's top, a hill's to its own
law the_far_sea_is_not_solid:
  {(World.far_solid_top(World.far_word(61, 64, 64, 64, 14, 0)), World.far_solid_top(World.far_word(72, 76, 76, 78, 1, 0)), World.far_solid_top(World.far_word(64, 64, 64, 64, 0, 0))) == (61, 76, 64) : U32 & (U32 & U32)}

# the sea is its plane over a lower ground, so a map never loaded holds none
law the_far_sea_is_a_plane_over_its_bed:
  {(World.far_sea(World.far_word(61, 64, 64, 64, 14, 0)), World.far_sea(World.far_word(72, 76, 76, 78, 1, 0)), World.far_sea(0)) == (True{}, False{}, False{}) : Bool & (Bool & Bool)}

# --- a solid placed in water shoves the water up ------------------------------
# What a cell holding b takes of a is what fits, and the shove's probe says
# 256 for a solid, the amount for water, so the loop stops at a ceiling.

law what_fits_is_the_room:
  {World.fits(255, 200) == 55 : U32}

law what_fits_is_all_of_less:
  {World.fits(10, 0) == 10 : U32}

law nothing_fits_in_full:
  {World.fits(10, 255) == 0 : U32}

law nothing_fits_in_a_solid:
  {World.fits(255, 256) == 0 : U32}

law a_solid_placed_on_water_shoves_its_amount:
  {World.shoved(World.pour_col(World.col6(0, 0, 0, 0, 0, 0), 10, 100), 10, True{}, 2) == 100 : U32}

law water_placed_shoves_nothing:
  {World.shoved(World.pour_col(World.col6(0, 0, 0, 0, 0, 0), 10, 100), 10, True{}, 8) == 0 : U32}

law a_break_shoves_nothing:
  {World.shoved(World.pour_col(World.col6(0, 0, 0, 0, 0, 0), 10, 100), 10, False{}, 0) == 0 : U32}

law water_fog_has_its_own_flag:
  {Water.fog_on(2097152) == False{} : Bool}

law water_fog_is_on_by_default:
  {Water.fog_on(Looks.all()) == True{} : Bool}

# Every hit word the eye's walk can hold, a face's code in bits 0 and 1,
# whether the ray came wet in bit 3 and a torch in bit 4: the water-top
# bit reads back, stays once marked, and leaves the rest as it was.
def surface_code_checks(n: Nat, +i: U32) -> Bool:
  match n:
    case 0n: True{}
    case 1n+k:
      +code = (i % 4 + i / 4 * 8 : U32)
      +marked = Water.mark_top(code, True{})
      Water.top(marked) && Water.top(Water.mark_top(marked, False{})) && U32.is_eq((marked - 4 : U32), code)
        && U32.is_eq(Water.mark_top(code, False{}), code) && Bool.not(Water.top(code))
        && surface_code_checks(k, (i + 1 : U32))

law water_top_is_a_bit_of_its_own:
  {surface_code_checks(16n, 0) == True{} : Bool}

law water_reflection_has_its_own_flag:
  {(Water.reflection_on(16777216), Water.reflection_on(8388608)) == (True{}, False{}) : Bool & Bool}

law water_fresnel_has_its_own_flag:
  {(Water.fresnel_on(8388608), Water.fresnel_on(16777216)) == (True{}, False{}) : Bool & Bool}

law water_surface_looks_are_on_by_default:
  {(Water.reflection_on(Looks.all()), Water.fresnel_on(Looks.all())) == (True{}, True{}) : Bool & Bool}

law ripple_clock_returns_after_a_turn:
  for t: U32
  {Water.phase((t + 8192 : U32)) == Water.phase(t) : U32}

law ripple_clock_wraps_with_the_day:
  {(Water.phase((Day.length() - 1 : U32)), Water.phase(Day.advance((Day.length() - 1 : U32), 1))) == (8191, 0) : U32 & U32}

law ripple_lattice_follows_recentering:
  {(Water.lattice(16383, 65, 64), Water.lattice((16383 + 129 : U32), 64, 63)) == (8383, 8383) : U32 & U32}

law ripple_flag_is_independent:
  {(Water.ripples_on(1048576), Water.ripples_on(25165824), Water.ripples_on(Looks.all())) == (True{}, False{}, True{}) : Bool & (Bool & Bool)}

# --- the world in the water's mirror ------------------------------------------
# Its look rides in bit 27 of the camera's base: it reads back, it is off
# when not asked for whatever the address held, and it does not touch the
# ring's address.

law mirror_look_reads_back:
  {Water.mirror_on(Looks.in_base(16383, Looks.all_base())) == True{} : Bool}

law mirror_look_is_off_unasked:
  {Water.mirror_on(Looks.in_base(4294967295, 0)) == False{} : Bool}

law mirror_look_keeps_the_ring:
  {World.sec_at(Looks.in_base(4294967295, 4294967295), 127, 127, 127) == World.sec_at(4294967295, 127, 127, 127) : U32}

law caustic_look_reads_back:
  {Water.caustic_on(Looks.in_base(16383, Looks.all_base())) == True{} : Bool}

law caustic_look_is_off_unasked:
  {Water.caustic_on(Looks.in_base(4294967295, 134217728)) == False{} : Bool}

# --- the flow: one transfer ----------------------------------------------
# (what moves is a function of two amounts, down what fits (World.fits
# above), and the move is two pours, a - k and b + k, so the volume is kept
# by construction: pour's laws above; the tests in test/flow.bend sum a
# basin over ticks)

law a_side_takes_half_the_difference:
  {Flow.side_take(255, 1) == 127 : U32}

law a_side_never_takes_past_the_giver:
  {Flow.side_take(7, 0) == 3 : U32}

law a_side_takes_nothing_from_less:
  {Flow.side_take(3, 5) == 0 : U32}

law a_lone_unit_stays:
  {Flow.side_take(1, 0) == 0 : U32}

law a_side_of_a_solid_takes_nothing:
  {Flow.side_take(255, 256) == 0 : U32}

law the_sides_reverse_on_an_odd_tick:
  {Flow.side_of(0, True{}) == 3 : U32}

law a_tick_every_256_ms:
  {Flow.due(255, 1) == 1 : U32}

law the_tick_grid_survives_the_wrap:
  {Flow.due(1048575, 1) == 1 : U32}

law a_queued_slot_decodes_to_its_column:
  {Flow.lz_of(World.sec_at(135258048, 5, 70, 100), 1048512) == 100 : U32}

law a_queued_slot_decodes_to_its_column_x:
  {Flow.lx_of(World.sec_at(135258048, 5, 70, 100), 1048512, 1048512, 100) == 5 : U32}

# --- the meadow's map: a word a column, 2^16 past the clouds' map --------
# The grass's patch reads a column's word at its coordinates mod 256,
# past the far map and the clouds' map; the word holds how wild the
# meadow grows in its low byte, the flower in its next bits, the wind's
# phase above.

law the_meadows_map_wraps_in_its_words:
  {(Meadow.map_at(0, 0), Meadow.map_at(255, 255), Meadow.map_at(259, 511)) == (2293760, 2359295, 2294783) : U32 & (U32 & U32)}

law a_meadow_word_reads_back:
  {((Meadow.pack(255, 4, 255) % 256 : U32), Meadow.flower(Meadow.pack(255, 4, 255)), Meadow.phase(Meadow.pack(255, 4, 255))) == (255, 4, 255) : U32 & (U32 & U32)}

# --- the leaf plane: a section's leaves and torches ------------------------
# The walks read one of a section's words for them: bit y where its block y
# is leaves and solid, or a torch in a cell neither solid nor wet.

# A walk's place, moved by one sum a step, against the column (x, z) that
# the steps (sx, sz) reach: the slot of its section over y, the column, and
# whether it is in the window, which each of the four walks here crosses
# whole.
def place_checks(n: Nat, +up: Bool, +q: U32, +go: U32, +base: U32, +y: U32, +x: U32, +z: U32, +sx: U32, +sz: U32) -> Bool:
  match n:
    case 0n: True{}
    case 1n+k:
      +in = (x < 128 : U32) && (z < 128 : U32)
      Bool.not(Bool.xor(Walk.within(q), in)) && (Bool.not(in) || U32.is_eq(Walk.slot_of(q), World.sec_at(base, x, y, z)) && U32.is_eq(Walk.low_of(q), (y .&. 96 : U32)) && U32.is_eq(Walk.counted(up, q), x) && U32.is_eq(Walk.counted(up, (q / 256 : U32)), z))
        && place_checks(k, up, (q + go : U32), go, base, y, (x + sx : U32), (z + sz : U32), sx, sz)

def place_check(+up: Bool, +along_x: Bool, +base: U32, +x: U32, +y: U32, +z: U32) -> Bool:
  +s = Bool.pick(U32, up, 1, (0 - 1 : U32))
  place_checks(129n, up, Walk.place(True{}, up, up, base, x, y, z), Bool.pick(U32, along_x, Walk.go_x(up), Walk.go_z(up)), base, y, x, z,
    Bool.pick(U32, along_x, s, 0), Bool.pick(U32, along_x, 0, s))

law a_walk_s_place_is_its_column_s_slot_to_the_window_s_side:
  {(place_check(True{}, True{}, 16300, 0, 0, 3), place_check(False{}, True{}, 5, 127, 40, 127), place_check(True{}, False{}, 16300, 97, 95, 0), place_check(False{}, False{}, 5, 0, 127, 127))
    == (True{}, True{}, True{}, True{}) : Bool & Bool & Bool & Bool}

# the cell a hit word holds, of the window or of the far map, whose columns
# go from 64 before the window's to 63 past them
def cell_back(+x: U32, +y: U32, +z: U32) -> U32 & U32 & U32:
  +c = (Walk.cell_word((x - 64 : U32), y, (z - 64 : U32)) + 31 : U32)
  (Walk.x_met(c), Walk.y_met(c), Walk.z_met(c))

law a_hit_word_holds_its_cell:
  {(cell_back(0, 127, 255), cell_back(255, 0, 0), cell_back(255, 127, 255), cell_back(130, 64, 5)) == ((0, 127, 255), (255, 0, 0), (255, 127, 255), (130, 64, 5))
    : (U32 & U32 & U32) & (U32 & U32 & U32) & (U32 & U32 & U32) & (U32 & U32 & U32)}

law a_leaf_mask_marks_the_solid_leaves:
  {World.plane(World.col6(270, 349264, 5, 0, 0, 0)) == 266 : U32}

# --- the torch: type 9, standing in a cell it leaves open ------------------
# It is in neither mask and rides the leaf plane; its break leaves nothing,
# the block's under it breaks it too (World.edit, test/torch.bend), and
# water that comes into its cell puts it out.

law a_torch_is_not_solid:
  {World.masks(World.edit_col(World.col6(1, 0, 0, 0, 0, 0), 1, True{}, 9)) == (1, 0) : U32 & U32}

law a_torch_rides_the_leaf_plane:
  {World.plane(World.edit_col(World.col6(1, 0, 0, 0, 0, 0), 1, True{}, 9)) == 2 : U32}

law a_torch_s_break_leaves_nothing:
  {World.edit_col(World.edit_col(World.col6(1, 0, 0, 0, 0, 0), 1, True{}, 9), 1, False{}, 0) == World.col6(1, 0, 0, 0, 0, 0) : World.Col}

law water_puts_a_torch_out:
  {World.plane(World.pour_col(World.edit_col(World.col6(1, 0, 0, 0, 0, 0), 1, True{}, 9), 1, 255)) == 0 : U32}

# where a skin's texels end, its levels one after another from the lth, which
# is to begin at `at`; 0 where one does not
def skin_end(n: Nat, +l: U32, +at: U32) -> U32:
  match n:
    case 0n:
      at
    case 1n+m:
      skin_end(m, (l + 1 : U32), Bool.pick(U32, U32.is_eq(Skin.start(l), at), (at + Skin.side(l) * Skin.side(l) : U32), 0))

# The skins lie past the crests: each level of one begins where the finer one
# ends, the last, a texel, before its card, and the 24th, which is to spare,
# ends where the camera's words begin.
law the_skins_follow_the_crests:
  {(Skin.base(0), skin_end(9n, 0, 0), Skin.card_at(0), (Skin.card_at(23) + 1 : U32))
    == ((Layout.crests() + 256 : U32), 87381, (Skin.base(0) + 87381 : U32), Camera.cam_word()) : U32 & U32 & U32 & U32}

# The numbers of a skin's card have bits of their own: at their largest they
# fill the word but for the one that no green takes.
law a_card_holds_each_number_apart:
  {(Skin.card(255, 255, 7, 15, 15, 1, 3, 2), Skin.laid(4294967295), Skin.green(4294967295)) == (3221225471, 3, 3) : U32 & U32 & U32}

# The frame's camera lies past the skins, 32 words, its pixels past
# it and the 32 that count their blocks, their air past them and a row of
# blocks more, the corners of their tiles past as many again and 32 of their
# own, and the array has room for all: 2^23 words, at the player's 735x462 and
# with a ray for every point of the same screen.
law the_screen_follows_the_maps:
  {(Camera.cam_word(), Screen.place(Screen.pixels(735, 462), 0, 0), Screen.place(Screen.airs(Screen.pixels(735, 462)), 0, 0), Screen.place(Screen.corners(Screen.pixels(735, 462)), 0, 0))
    == (Layout.camera(), (Camera.cam_word() + 64 : U32), Screen.place(Screen.pixels(735, 462), 0, 468), (Screen.place(Screen.airs(Screen.pixels(735, 462)), 0, 468) + 32 : U32)) : U32 & U32 & U32 & U32}

law the_array_holds_the_screen:
  {(Screen.room(735, 462), Screen.room(1470, 924)) == (23n, 23n) : Nat & Nat}

# --- the two lights: a nibble a cell ---------------------------------------
# The torches' level, 15 less their dark, and how dark the sky leaves a cell
# (src/dark.bend). The rule works on eight nibbles of a word at once: that it
# is right for every pair of nibbles is proved here, and that every cell of a
# world is left obeying it is asked by test/dark.bend, after edits and moves.

law the_lights_are_a_section_s_last_words:
  {(Dark.word_at(~False{}, 0, 0), Dark.word_at(~True{}, 0, 5), Dark.word_at(~True{}, 0, 262143)) == (24, 524317, (Layout.far() - 1 : U32)) : U32 & U32 & U32}

# eight nibbles from b up, each with a: what f makes of them as a word
def row(~f: @+a: U32 -> @+b: U32 -> U32, n: Nat, +a: U32, +b: U32, +acc: U32) -> U32:
  match n:
    case 0n: acc
    case 1n+k: row(~f, k, a, (b - 1 : U32), (acc * 16 + f(a, b) : U32))

# all the pairs, eight a word: the word a holds a, the word b the nibbles
# 0 to 7, and then 8 to 15
def all(~rule: @+a: U32 -> @+b: U32 -> @+top: U32 -> Bool, n: Nat, +i: U32) -> Bool:
  match n:
    case 0n: True{}
    case 1n+k:
      +half = (i % 2 : U32)
      rule((i / 2 : U32), (1985229328 + half * 2290649224 : U32), (half * 8 + 7 : U32)) && all(~rule, k, (i + 1 : U32))

def least(+a: U32, +b: U32) -> U32: U32.min(a, b)

def least_rule(+a: U32, +b: U32, +top: U32) -> Bool:
  U32.is_eq(Dark.least((a * 286331153 : U32), b), row(~least, 8n, a, top, 0))

law the_least_of_two_words_is_each_nibble_s:
  {all(~least_rule, 32n, 0) == True{} : Bool}

# air at b beside a cell at a: lit by it, or dimmed where b could not lean
# on it
def lit(+a: U32, +b: U32) -> U32: U32.min((a + 1 : U32), b)

def dimmed(+a: U32, +b: U32) -> U32: Bool.pick(U32, (U32.min((a + 1 : U32), 15) <= b : U32), b, 15)

def air_rule(+a: U32, +b: U32, +top: U32) -> Bool:
  U32.is_eq(Dark.settled(~True{}, False{}, 0, 0, b, (a * 286331153 : U32)), row(~lit, 8n, a, top, 0))
    && U32.is_eq(Dark.settled(~True{}, True{}, 0, 0, b, (a * 286331153 : U32)), row(~dimmed, 8n, a, top, 0))

law a_cell_is_one_darker_than_its_least_neighbour:
  {all(~air_rule, 32n, 0) == True{} : Bool}

# a block holds 15 and a cell under the open sky 0, whatever is beside them
def fixed_rule(+a: U32, +b: U32, +top: U32) -> Bool:
  U32.is_eq(Dark.settled(~True{}, False{}, 4042322160, 252645135, b, (a * 286331153 : U32)), 4042322160)

law a_block_is_dark_and_the_open_sky_is_not:
  {all(~fixed_rule, 32n, 0) == True{} : Bool}

# the sky comes down to the highest block, and to the ground where there is none
law the_sky_stops_at_the_highest_block:
  {(Dark.over(0), (Dark.over(1), (Dark.over(5242881), Dark.over(2147483648)))) == (4294967295, (4294967294, (4286578688, 0))) : U32 & (U32 & (U32 & U32))}

# two torches' cells hold a level of 14 among six of none, and the air beside
# a word of torches 13
law a_torch_lights_its_cell_fourteen:
  {(Dark.told(~False{}, Dark.settled(~False{}, False{}, 0, 255, 4294967295, 4294967295)), Dark.told(~False{}, Dark.settled(~False{}, False{}, 0, 0, 4294967295, 286331153)))
    == (238, 3722304989) : U32 & U32}

law no_torch_no_light:
  {Dark.told(~False{}, 4294967295) == 0 : U32}

# a word is its neighbour's neighbour
law a_step_and_back_is_none:
  {((Dark.step(0) + Dark.step(1) : U32), ((Dark.step(2) + Dark.step(3) : U32), (Dark.step(4) + Dark.step(5) : U32))) == (0, (0, 0)) : U32 & (U32 & U32)}

# --- the shafts: a pixel among its tile's corners --------------------------
# Four corners alike are the pixel's own profile wherever it stands among
# them, the full points too, and a quarter of a full one rounds to 4 of 15.

def like_corners(n: Nat, +i: U32, +c: U32) -> Bool:
  match n:
    case 0n: True{}
    case 1n+k:
      U32.is_eq(Shafts.profile(Util.Four{c, c, c, c}, (i % 4 : U32), (i / 4 : U32)), c) && like_corners(k, (i + 1 : U32), c)

law a_pixel_weighs_its_tile_s_corners:
  {(like_corners(16n, 0, 4294967295), like_corners(16n, 0, 19088743), Shafts.profile(Util.Four{0, 4294967295, 0, 0}, 1, 0)) == (True{}, True{}, 1145324612) : Bool & Bool & U32}

# --- the rain: a drop as a word --------------------------------------------

law a_drop_s_word_reads_back:
  {(Rain.nth(Rain.word(2, 127, 5, 31)), Rain.col(Rain.word(2, 127, 5, 31)), Rain.row(Rain.word(2, 5, 127, 31)), Rain.roof(Rain.word(2, 127, 127, 31)))
    == (2, 127, 127, 31) : U32 & U32 & U32 & U32}

# --- the HUD's image: solid where it draws, clear where the scene shows ----

law the_hud_is_solid_or_clear:
  {(Hud.ink(0), Hud.ink(16777215)) == (0, 4294967295) : U32 & U32}

# the bar is 380 pixels, and the screen of no window is narrower
law the_hud_s_screen_holds_its_bar:
  {List.map(~U32, ~U32, ~(+w => Hud.across(w)), [200, 379, 512, 735, 1469, 1470, 2940]) == [380, 380, 512, 735, 1469, 735, 735] : List<U32>}

# --- the steps a second ----------------------------------------------------
# The player moves by steps, sixty a second of the clock whatever the frames.

law a_second_is_sixty_steps:
  {Day.tick_of(1000n) == 60n : Nat}

law a_long_frame_takes_six_steps:
  {(Day.due(0n, 100n), Day.due(0n, 1000n)) == (6n, 6n) : Nat & Nat}

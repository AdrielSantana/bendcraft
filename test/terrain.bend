import Base
import ../src/camera.bend as Camera
import ./lib.bend as Lib
import ../src/world.bend as World
import ../src/terrain.bend as Terrain
import ../src/heights.bend as Heights
import ../src/layout.bend as Layout
import ../src/looks.bend as Looks
import ../src/util.bend as Util
import ../src/render.bend as Render
import ../src/sky.bend as Sky
import ../src/wet.bend as Wet
import ../src/day.bend as Day
import ../src/water.bend as Water

def look_in(c: Terrain.Column) -> U32:
  Terrain.Column{g, growth} = c
  Terrain.Ground{h, look, green, rock, open} = g
  look

# ---------- a column, cell by cell ----------
# The cell's types as the window holds them: its type where it is solid, 8
# for water, 32 for air.
def cell(c: World.Col, +y: U32) -> U32:
  World.Col{m, a, b, cc, d, water, lv} = c
  Bool.pick(U32, Util.on(water, Util.bit(y)), 8, Bool.pick(U32, Util.on(m, Util.bit(y)),
    World.nib_get(Terrain.part(Util.Four{a, b, cc, d}, (y / 8 % 4 : U32)), y), 32))

def either(r: U32 & U32) -> U32:
  (m, water) = r
  (m .|. water : U32)

def filled(+c: Terrain.Column, +x: U32, +z: U32, +s: U32) -> U32:
  either(World.masks(World.section(c, x, (s * 32 : U32), z)))

# one over the highest block or water of a column, and what it is
def top_of(+c: Terrain.Column, +x: U32, +z: U32) -> U32:
  Terrain.highest(Util.Four{filled(c, x, z, 0), filled(c, x, z, 1), filled(c, x, z, 2), filled(c, x, z, 3)})

def topped(+c: Terrain.Column, +word: U32, +h: U32, +x: U32, +z: U32) -> Bool:
  U32.is_eq(h, World.far_top(word)) && U32.is_eq(cell(World.section(c, x, (h - 1 : U32), z), (h - 1 : U32)), World.far_type(word, (h - 1 : U32)))

# a column's far word, without its cell's top
def far_col(+x: U32, +z: U32) -> U32:
  World.far_fin(Terrain.far(Terrain.column_at(False{}, x, z)))

# columns whose far word shows another block on top than the window
def strange(k: U32, +c: Terrain.Column, +x: U32, +z: U32) -> U32:
  (k + Bool.pick(U32, topped(c, far_col(x, z), top_of(c, x, z), x, z), 0, 1) : U32)

def strangers(+x: U32, +z: U32) -> U32:
  World.sown(~U32, ~strange, ~True{}, 0, x, z, 128, 128)

# Down a column from y = n - 1, `deep` cells of rock over it: each cell the
# ground keeps, no tree's and no cave's, is its look's by that depth alone,
# whichever section either lies in, or ore in its stone; a bed wears its
# soil to the top.
def layered(n: Nat, +c: Terrain.Column, +look: U32, +rock: Util.Four, +open: Util.Four, +deep: U32, +x: U32, +z: U32, ok: Bool) -> Bool:
  match n:
    case 0n:
      ok
    case 1n+ +m:
      +y = U32.from_nat(m)
      +bit = Util.bit(y)
      +here = Util.on(Terrain.part(rock, (y / 32 : U32)), bit)
      +want = Terrain.type_at(look, Bool.pick(U32, (y < Heights.sea() - 1 : U32), U32.max(deep, 1), deep), y)
      +got = cell(World.section(c, x, y, z), y)
      layered(m, c, look, rock, open, Bool.pick(U32, here, (deep + 1 : U32), 0), x, z,
        ok && (Bool.not(here) || Util.on(Terrain.part(open, (y / 32 : U32)), bit) || U32.is_eq(got, want) || (U32.is_eq(want, 2) && (got > 13 : U32) && (got < 16 : U32))))

def layers_of(+c: Terrain.Column, +x: U32, +z: U32) -> Bool:
  Terrain.Column{g, growth} = c
  Terrain.Ground{h, look, green, rock, open} = g
  layered(128n, c, look, rock, open, 0, x, z, True{})

def sorted(ok: Bool, +c: Terrain.Column, +x: U32, +z: U32) -> Bool:
  ok && layers_of(c, x, z)

def sorts(+x: U32, +z: U32) -> Bool:
  World.sown(~Bool, ~sorted, ~True{}, True{}, x, z, 24, 24)

# ---------- the trees ----------
# every leaf and every block of a trunk a tree has over the column (x, z) is
# in that column, but where the ground or the water is
def has(+want: U32, +c: Terrain.Column, +x: U32, +z: U32, +s: U32) -> Bool:
  U32.is_eq((want .&. U32.not(filled(c, x, z, s)) : U32), 0)

def whole_in(g: Terrain.Growth, +c: Terrain.Column, +x: U32, +z: U32) -> Bool:
  Terrain.Growth{wood, leaf} = g
  Util.Four{a, b, cc, d} = wood
  Util.Four{e, f, g2, h} = leaf
  has((a .|. e : U32), c, x, z, 0) && has((b .|. f : U32), c, x, z, 1) && has((cc .|. g2 : U32), c, x, z, 2) && has((d .|. h : U32), c, x, z, 3)

def whole(n: Nat, +t: Terrain.Tree, +x: U32, +z: U32, ok: Bool) -> Bool:
  match n:
    case 0n:
      ok
    case 1n+ +k:
      +cx = (x + U32.from_nat(k) / 7 : U32)
      +cz = (z + U32.from_nat(k) % 7 : U32)
      whole(k, t, x, z, ok && whole_in(Terrain.grown(Con{t, Nil{}}, cx, cz, Terrain.Growth{Util.Four{0, 0, 0, 0}, Util.Four{0, 0, 0, 0}}),
        Terrain.column_at(True{}, cx, cz), cx, cz))

# the trees of a list rooted in the plot at (x, z), a cut one counted 65536
def rooted(ts: List<&2, Terrain.Tree>, +x: U32, +z: U32, acc: U32) -> U32:
  match ts:
    case []:
      acc
    case Terrain.Tree{+kind, +tx, +tz, +h, +tall} <> rest:
      rooted(rest, x, z, (acc + Bool.pick(U32, U32.is_eq(Terrain.low_of(tx), x) && U32.is_eq(Terrain.low_of(tz), z),
        Bool.pick(U32, whole(49n, Terrain.Tree{kind, tx, tz, h, tall}, (tx - 3 : U32), (tz - 3 : U32), True{}), 1, 65536), 0) : U32))

def tallied(acc: U32, +x: U32, +z: U32) -> U32:
  rooted(Terrain.trees_of(x, z), x, z, acc)

# the trees of the 64 x 64 columns from (x, z)
def trees(+x: U32, +z: U32) -> U32:
  Util.lines(~U32, ~tallied, 16n, 16n, 0, x, z, 4)

# ---------- the water ----------
# What of a column lies under the sea's surface and holds neither rock nor
# water is a cave's: no water beside it, over it or under it. A column's four
# words are its two low sections', the solid mask and the water of each.
def dry(+m: U32, +water: U32) -> U32: U32.not((m .|. water : U32))

def beside(c: Util.Four, e: Util.Four) -> Bool:
  Util.Four{+m, +w, +n, +v} = c
  Util.Four{+m2, +w2, +n2, +v2} = e
  U32.is_eq(((w .&. dry(m2, w2)) .|. (w2 .&. dry(m, w)) .|. (v .&. dry(n2, v2)) .|. (v2 .&. dry(n, v)) : U32), 0)

def upright(c: Util.Four) -> Bool:
  Util.Four{+m, +w, +n, +v} = c
  +d = dry(m, w)
  +e = dry(n, v)
  U32.is_eq(((U32.shrn(w, 1n) .&. d) .|. (U32.shrn(d, 1n) .&. w) .|. (U32.shrn(v, 1n) .&. e) .|. (U32.shrn(e, 1n) .&. v) : U32), 0)
    && U32.is_eq(((U32.shrn(w, 31n) .&. e) .|. (U32.shrn(d, 31n) .&. v) : U32), 0)

def lows(ring: Array<U32>, +x: U32, +z: U32) -> Array<U32> & Util.Four:
  +a = World.sec_at(0, x, 0, z)
  +b = World.sec_at(0, x, 32, z)
  Util.fours(ring, a, Layout.water_at(a), b, Layout.water_at(b))

def sealed_z(ok: Bool, +c: Util.Four, r: Array<U32> & Util.Four) -> Array<U32> & Bool:
  (ring, s) = r
  (ring, ok && upright(c) && beside(c, s))

def sealed_x(ok: Bool, +c: Util.Four, +x: U32, +z: U32, r: Array<U32> & Util.Four) -> Array<U32> & Bool:
  (ring, e) = r
  sealed_z(ok && beside(c, e), c, lows(ring, x, (z + 1 : U32)))

def sealed_in(ok: Bool, +x: U32, +z: U32, r: Array<U32> & Util.Four) -> Array<U32> & Bool:
  (ring, +c) = r
  sealed_x(ok, c, x, z, lows(ring, (x + 1 : U32), z))

def sealed(r: Array<U32> & Bool, +x: U32, +z: U32) -> Array<U32> & Bool:
  (ring, ok) = r
  sealed_in(ok, x, z, lows(ring, x, z))

def sealed_of(r: Array<U32> & Bool) -> Bool:
  (ring, ok) = r
  ok

def seals_in(w: World.World, +x: U32, +z: U32) -> Bool:
  World.W{ring, meta} = w
  sealed_of(Util.lines(~(Array<U32> & Bool), ~sealed, 127n, 127n, (ring, True{}), x, z, 1))

def seals(+x: U32, +z: U32) -> Bool:
  seals_in(World.load(World.bare(Layout.depth(), x, z), x, z, 128, 128), x, z)

# ---------- the land ----------
# The looks within 1400 blocks of the start, a bit each, and the lowest and
# the highest ground, from a column every 40 blocks.
type Land is Data:
  Land{looks: U32, low: U32, high: U32}

def surveyed(l: Land, +x: U32, +z: U32) -> Land:
  Land{looks, low, high} = l
  +c = Terrain.column_at(False{}, x, z)
  +h = Terrain.ground_end(Terrain.far(c))
  Land{(looks .|. Util.bit(look_in(c)) : U32), U32.min(low, h), U32.max(high, h)}

def survey(+n: Nat, +x: U32, +z: U32, +s: U32) -> Land:
  Util.lines(~Land, ~surveyed, n, n, Land{0, 127, 0}, x, z, s)

def varied(l: Land) -> Bool:
  Land{looks, low, high} = l
  U32.is_eq(looks, 65535) && (low < 40 : U32) && (high > 110 : U32)

# plains, nowhere under the shore's top, and nearly level
def meadow(l: Land) -> Bool:
  Land{looks, +low, high} = l
  U32.is_eq(looks, 1) && (low > 66 : U32) && (high - low < 5 : U32)

def heights(l: Land) -> String:
  Land{looks, low, high} = l
  U32.show(low) ++ " to " ++ U32.show(high)

# the steps of the ground along x, those over a plot's side apart from the
# three inside it
def stepped(k: Terrain.Two, +x: U32, +z: U32) -> Terrain.Two:
  Terrain.Two{a, b} = k
  +d = Util.apart(Terrain.height(x, z), Terrain.height((x + 1 : U32), z))
  +side = U32.is_eq((x % 4 : U32), 3)
  Terrain.Two{(a + Bool.pick(U32, side, d, 0) : U32), (b + Bool.pick(U32, side, 0, d) : U32)}

def even(k: Terrain.Two) -> Bool:
  Terrain.Two{+a, +b} = k
  (a * 5 > b : U32) && (b * 5 > a * 11 : U32)

def steps(k: Terrain.Two) -> String:
  Terrain.Two{a, b} = k
  U32.show(a) ++ " over the sides, " ++ U32.show(b) ++ " inside"

# the far map: the start's columns and the line a move brings into view
def start() -> World.World:
  World.load_world(World.bare(Layout.depth(), 1048512, 1048512))

def far_read(r: Array<U32> & U32) -> U32:
  (ring, word) = r
  word

def far_of(w: World.World, +x: U32, +z: U32) -> U32:
  World.W{ring, meta} = w
  far_read(Array.get(U32, ring, World.far_at(x, z)))

# the highest top of the cell of the column (x, z), from the noise
def cell_of(n: Nat, +x: U32, +z: U32, +i: U32, +best: U32) -> U32:
  match n:
    case 0n:
      best
    case 1n+k:
      cell_of(k, x, z, (i + 1 : U32), U32.max(best, World.far_top(far_col((x - x % 4 + i / 4 : U32), (z - z % 4 + i % 4 : U32)))))

# the map's word for (x, z) is the column's, with its cell's top in fours
def far_is(w: World.World, +x: U32, +z: U32) -> Bool:
  +word = far_of(w, x, z)
  U32.is_eq(World.far_own(word), far_col(x, z)) && U32.is_eq(World.far_cell(word), ((cell_of(16n, x, z, 0, 0) + 3) / 4 * 4 : U32))

# at the map's edge a cell's slots also hold columns from across the
# map: the column is exact, and its cell's top covers it
def far_covers(w: World.World, +x: U32, +z: U32) -> Bool:
  +word = far_of(w, x, z)
  U32.is_eq(World.far_own(word), far_col(x, z)) && (World.far_cell(word) >= World.far_top(far_col(x, z)) : U32)

# the far look against the window's: rays from the start's eye, each
# shaded by the window's walk and look, then by the far walk's from the
# eye over the far map, with the game's looks and the mirror but the
# ripples, the meadow's blades and the leaves' holes, gone past 32 and 40
# blocks and solid where the far walk begins; the count of rays whose
# colours part by more than 4 a channel
def apart(+a: U32, +b: U32) -> U32:
  Bool.pick(U32, (a > b : U32), (a - b : U32), (b - a : U32))

def part(+a: U32, +b: U32) -> U32:
  U32.max(U32.max(apart((a / 65536 : U32), (b / 65536 : U32)), apart((a / 256 % 256 : U32), (b / 256 % 256 : U32))), apart((a % 256 : U32), (b % 256 : U32)))

def looks() -> U32: (Looks.all() .&. U32.not((1048576 + 2048 + 4096 + 8192 : U32)) : U32)

def eye_base() -> U32: ((1048512 * 128 + 1048512 : U32) .&. 16383 .|. 134217728 : U32)

def eye_far() -> U32: (World.far_corner(1048512) % 256 * 256 + World.far_corner(1048512) % 256 : U32)

def far_then(+acc: U32, +near: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (ring, +far) = r
  (ring, (acc + Bool.pick(U32, (part(near, far) > 4 : U32), 1, 0) : U32))

def near_then(+acc: U32, +dx: F32, +dy: F32, +dz: F32, +v: U32, +lx: F32, +ly: F32, +lz: F32, r: Array<U32> & U32) -> Array<U32> & U32:
  (ring, +near) = r
  far_then(acc, near, Render.met_look(True{}, 0, v, Camera.Scene{looks(), eye_base(), eye_far(), Wet.now(0), lx, ly, lz}, Util.Line{64.5, 90.0, 64.5, dx, dy, dz},
    Render.after_walk(False{}, 0, looks(), eye_far(), Util.Line{64.5, 90.0, 64.5, dx, dy, dz}, 0.0, Water.Trace{0.0, 0.0}, ring)))

def look_both(ring: Array<U32>, +acc: U32, +dx: F32, +dy: F32, +dz: F32, +lx: F32, +ly: F32, +lz: F32) -> Array<U32> & U32:
  +v = Sky.packed(Sky.atmosphere(looks(), dx, dy, dz, lx, ly, lz))
  near_then(acc, dx, dy, dz, v, lx, ly, lz, Render.shoot(ring, Camera.Scene{looks(), eye_base(), eye_far(), Wet.now(0), lx, ly, lz}, Util.Line{64.5, 90.0, 64.5, dx, dy, dz}, v, 0))

# ray i: 24 headings, eight pitches from 0.08 to 0.5 down
def look_ray(ring: Array<U32>, +acc: U32, +yaw: F32, +pit: F32) -> Array<U32> & U32:
  look_both(ring, acc, (F32.cos(pit) * F32.sin(yaw) : F32), F32.sin(pit), (F32.cos(pit) * F32.cos(yaw) : F32),
    Day.sun_x(Day.morning()), Day.sun_y(Day.morning()), Day.sun_z(Day.morning()))

def parted(n: Nat, +i: U32, r: Array<U32> & U32) -> U32:
  match n:
    case 0n:
      (ring, +acc) = r
      acc
    case 1n+k:
      (ring, +acc) = r
      parted(k, (i + 1 : U32), look_ray(ring, acc, (U32.to_f32((i / 8 : U32)) * 0.2618 : F32), (0.0 - 0.08 - U32.to_f32((i % 8 : U32)) * 0.06 : F32)))

def parted_in(w: World.World) -> U32:
  World.W{ring, meta} = w
  parted(192n, 0, (ring, 0))

# a section that was edited is the save's, whatever the noise says
def built(r: Array<U32> & World.Col) -> Bool:
  (ring, c) = r
  World.Col{m, a, b, cc, d, water, lv} = c
  U32.is_eq(m, 511) && U32.is_eq(b, 4) && U32.is_eq(water, 3584)

def saved(w: World.World) -> Bool:
  World.W{ring, meta} = w
  built(World.get_col(ring, World.sec_at(0, 1048543, 64, 1048592)))

def main() -> IO(Unit):
  do IO<Unit>:
    +start_odd : U32 = strangers(1048512, 1048512)
    +arches : U32 = strangers(1048356, 1047896)
    +reds : U32 = strangers(1048069, 1048812)
    +pines : U32 = strangers(1049364, 1048154)
    +peaks : U32 = strangers(1049096, 1048376)
    Lib.expect((start_odd + arches + reds + pines + peaks < 1639 : U32),
      "the far map shows the block on top that the window does, in five windows of 16384 columns, in all but " ++ U32.show(start_odd) ++ " at the start, "
        ++ U32.show(arches) ++ " over a jungle's arches, " ++ U32.show(reds) ++ " in the badlands, " ++ U32.show(pines) ++ " in a taiga and " ++ U32.show(peaks) ++ " on snowed peaks: ore, and leaves over a ledge")
    Lib.expect(sorts(1048566, 1048654) && sorts(1048410, 1047950) && sorts(1048123, 1048866) && sorts(1049150, 1048430) && sorts(1048120, 1048916),
      "a column's types are its look's by the depth under the rock's top alone, over a section's edge too, on a mount, on arches, in badlands, on peaks and in a desert")
    Lib.expect(seals(1048356, 1047896) && seals(1048069, 1048812) && seals(1049096, 1048376),
      "no cave under the sea's surface has water beside it, over it or under it, in three windows of hills and lakes")
    +oaks : U32 = trees(1048556, 1048860)
    +giants : U32 = trees(1048168, 1047948)
    +spruces : U32 = trees(1049396, 1048188)
    Lib.expect((oaks > 20 : U32) && (oaks < 65536 : U32) && (giants > 20 : U32) && (giants < 65536 : U32) && (spruces > 20 : U32) && (spruces < 65536 : U32),
      "trees are whole over the plots' sides and the sections' edges: " ++ U32.show(oaks) ++ " of a wood, " ++ U32.show(giants) ++ " of a jungle and " ++ U32.show(spruces) ++ " of a taiga, 64 x 64 columns each")
    +near : Land = survey(33n, 1048560, 1048560, 1)
    Lib.expect(meadow(near), "the start is a meadow on dry land, its ground from " ++ heights(near) ++ " within 16 blocks")
    +about : Land = survey(71n, 1047176, 1047176, 40)
    Lib.expect(varied(about), "all sixteen looks lie within 1400 blocks of it, on ground from " ++ heights(about))
    +walk : Terrain.Two = Util.line(~Terrain.Two, ~stepped, 4096n, Terrain.Two{0, 0}, 1046528, 1048400, 1, 0)
    Lib.expect(even(walk), "the plots leave no seam: 4096 columns of ground step " ++ steps(walk) ++ " the plots, a fourth of them")
    Lib.expect(far_is(start(), 1048448, 1048448) && far_is(start(), 1048703, 1048703) && far_is(start(), 1048576, 1048576),
      "the far map holds the start's columns, 64 around the window on each side, each with its cell's highest top")
    Lib.expect(far_covers(World.follow(1n, True{}, True{}, start()), 1048704, 1048500)
      && far_covers(World.follow(1n, True{}, False{}, start()), 1048447, 1048500)
      && far_covers(World.follow(1n, False{}, True{}, start()), 1048500, 1048704)
      && far_covers(World.follow(1n, False{}, False{}, start()), 1048500, 1048447)
      && far_is(World.follow(4n, True{}, True{}, start()), 1048707, 1048500)
      && far_is(World.follow(4n, True{}, False{}, start()), 1048444, 1048500)
      && far_is(World.follow(4n, False{}, True{}, start()), 1048500, 1048707)
      && far_is(World.follow(4n, False{}, False{}, start()), 1048500, 1048444),
      "a move of a column loads the far map's line that came into view, on either axis, either way, under its cell's top; four moves, and the new line's cell is whole and its top exact")
    Lib.expect(U32.is_eq(parted_in(start()), 0),
      "the far look is the window's: 192 rays from over the start are the same colour within 4 a channel over the far map")
    Lib.expect(saved(World.load(World.W{[0 : U32^Layout.depth()],
      World.Meta{Map.set(&2, World.Col, Map.new(&2, World.Col), World.key(1048543, 64, 1048592), World.col6(511, 0, 4, 0, 0, 3584)),
      1048512, 1048512, Nil{}, 0, 0}}, 1048543, 1048592, 1, 1)), "a section that was edited is loaded as it was saved, whatever the noise says")
    IO.pure(Unit, Unit{})

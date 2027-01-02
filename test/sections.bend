import Base
import ./lib.bend as Lib
import ../src/util.bend as Util
import ../src/sky.bend as Sky
import ../src/heights.bend as Heights
import ../src/world.bend as World
import ../src/layout.bend as Layout
import ../src/torch.bend as Torch
import ../src/grass.bend as Grass
import ../src/walk.bend as Walk
import ../src/water.bend as Water
import ../src/looks.bend as Looks
import ../src/flow.bend as Flow

# The world stands in sections of 32 heights, half a section's words follow
# from the other half or from its neighbours', and the eye's walk leaps what
# the crests say is empty. Here a player plays at random, and the plain
# truth is asked: does the same play, raised by some heights, leave the same
# world; does every word that follows from others follow; and does the eye
# meet what a walk from cell to cell meets.

# ---------- the play ----------
# the columns from (x, z), side each way, and the heights from y, high of them
type Box is Data:
  Box{x: U32, y: U32, z: U32, side: U32, high: U32}

def window() -> Box: Box{0, 0, 0, 128, 128}

type Place is Data:
  Place{x: U32, y: U32, z: U32}

# a fourth of the places lie at the box's sides, and half of the heights by
# a section's floor
def across(+h: U32, +side: U32) -> U32:
  (Bool.pick(U32, U32.is_eq((h % 4 : U32), 0), (127 + h / 4 % 2 : U32), (h / 4 : U32)) % side : U32)

def spot(+i: U32, b: Box) -> Place:
  Box{x, y, z, +side, high} = b
  +h = Sky.star_hash(i, 31)
  +g = Sky.star_hash(i, 32)
  Place{(x + across(h, side) : U32), (y + Bool.pick(U32, U32.is_eq((g % 2 : U32), 0), (g / 2 % 16 / 4 * 32 + 30 + g / 2 % 4 : U32), (g / 2 : U32)) % high : U32), (z + across((h / 65536 : U32), side) : U32)}

def stood_if(torch: Bool, w: World.World, +x: U32, +y: U32, +z: U32) -> World.World:
  match torch:
    case False{}:
      w
    case True{}:
      World.edit(w, x, z, (y - 1 : U32), True{}, 2)

# of ten things four are a block of some type, two a break, and one each a
# torch on a stone, a cell of water, some water poured and the bucket
def done(pours: Bool, +k: U32, +h: U32, +x: U32, +y: U32, +z: U32, w: World.World) -> World.World:
  match pours:
    case True{}:
      World.mark_around(World.pour(w, x, y, z, Bool.pick(U32, U32.is_eq(k, 8), (h % 256 : U32), 0)), x, y, z)
    case False{}:
      +block = (h % 14 : U32)
      World.edit(stood_if(U32.is_eq(k, 6) && (y > 0 : U32), w, x, y, z), x, z, y, (k < 4 : U32) || (k > 5 : U32),
        Bool.pick(U32, (k < 4 : U32), (block + Bool.pick(U32, (block < 8 : U32), 0, 2) : U32), Bool.pick(U32, U32.is_eq(k, 6), 9, Bool.pick(U32, U32.is_eq(k, 7), 8, 0))))

def act(+i: U32, p: Place, w: World.World) -> World.World:
  Place{x, y, z} = p
  +h = Sky.star_hash(i, 33)
  done((h % 10 > 7 : U32), (h % 10 : U32), (h / 10 : U32), x, y, z, w)

def flowed(now: Bool, +i: U32, w: World.World) -> World.World:
  match now:
    case False{}:
      w
    case True{}:
      Flow.tick(w, Util.on((i / 10 : U32), 1), Flow.budget())

# n things done from the ith on, and a tick of the water every ten
def played(n: Nat, +b: Box, +i: U32, w: World.World) -> World.World:
  match n:
    case 0n:
      w
    case 1n+k:
      played(k, b, (i + 1 : U32), flowed(U32.is_eq((i % 10 : U32), 9), i, act(i, spot(i, b), w)))

# ---------- the same play at some height ----------
def slab(n: Nat, +y: U32, w: World.World) -> World.World:
  match n:
    case 0n:
      w
    case 1n+ +k:
      +i = U32.from_nat(k)
      slab(k, y, World.edit(w, (48 + i / 32 : U32), (48 + i % 32 : U32), y, True{}, 2))

def raised(+k: U32) -> World.World:
  played(800n, Box{56, (k + 1 : U32), 56, 16, 40}, 0, slab(1024n, k, Lib.empty(0)))

# A ray that meets nothing goes on to the world's top or its floor, which
# are as near as the box is high, so only a hit's distance is kept.
def part(+h: U32, +k: Nat) -> F32:
  ((U32.to_f32((U32.shrn(h, k) .&. 255 : U32)) - 127.5) / 128.0 : F32)

def ray(+i: U32, +k: U32) -> Util.Line:
  +h = Sky.star_hash(i, 5)
  +g = Sky.star_hash(i, 9)
  Util.Line{(64.0 + part(g, 0n) * 7.0 : F32), (U32.to_f32(k) + 20.0 + U32.to_f32((g / 65536 % 64 : U32)) * 0.25 : F32), (64.0 + part(g, 8n) * 7.0 : F32), part(h, 0n), part(h, 8n), part(h, 16n)}

def more(+acc: U32, +v: U32) -> U32: Sky.star_hash((acc + v : U32), 3)

def walk_sum(+acc: U32, r: Array<U32> & Walk.Ray) -> Array<U32> & U32:
  (w, ray) = r
  Walk.Ray{+hit, t, rim, rim_end, tr} = ray
  Water.Trace{depth, entry} = tr
  (w, more(more(more(more(more(more(acc, (hit % 32 : U32)), Util.wide(Bool.pick(F32, (Walk.side_met(hit) > 0 : U32), t, 0.0))), Util.wide(rim)), Util.wide(rim_end)), Util.wide(depth)), Util.wide(entry)))

def walks(n: Nat, +k: U32, +i: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  match n:
    case 0n:
      r
    case 1n+m:
      (w, acc) = r
      walks(m, k, (i + 1 : U32), walk_sum(acc, Walk.walk_from(~True{}, ~True{}, ~False{}, 60n, w, 0, Looks.holes(), 0, ray(i, k), 0.0)))

def lit_sum(+acc: U32, r: Array<U32> & Bool) -> Array<U32> & U32:
  (w, shut) = r
  (w, more(acc, Bool.pick(U32, shut, 1, 0)))

# the same rays as the sun's, which climb
def climbs(l: Util.Line) -> Util.Line:
  Util.Line{ox, oy, oz, dx, dy, dz} = l
  Util.Line{ox, oy, oz, dx, (F32.abs(dy) + 0.05 : F32), dz}

def glances(n: Nat, +k: U32, +i: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  match n:
    case 0n:
      r
    case 1n+m:
      (w, acc) = r
      glances(m, k, (i + 1 : U32), lit_sum(acc, Walk.run_glance(23.0, w, 0, climbs(ray(i, k)), 60, 0)))

# the words of a cell: its bit in the solid mask, its type, its water and
# its two lights
def word_of(+j: U32, +y: U32) -> U32:
  Bool.pick(U32, U32.is_eq(j, 0), 0, Bool.pick(U32, U32.is_eq(j, 1), Layout.type_at(0, y), Bool.pick(U32, U32.is_eq(j, 2), Layout.amount_at(0, y), Bool.pick(U32, U32.is_eq(j, 3), Layout.level_at(Layout.light(), 0, y), Layout.level_at(Layout.dark(), 0, y)))))

def cell_of(+j: U32, +y: U32, +word: U32) -> U32:
  Bool.pick(U32, U32.is_eq(j, 0), Bool.pick(U32, Util.on(word, Util.bit(y)), 1, 0), Bool.pick(U32, U32.is_eq(j, 2), World.byte_get(word, y), World.nib_get(word, y)))

# the box's 10240 cells, a word each of five
def cells(n: Nat, +k: U32, +i: U32, +acc: U32, r: World.World & U32) -> U32:
  match n:
    case 0n:
      (w, word) = r
      acc
    case 1n+m:
      (w, word) = r
      +j = (i + 1 : U32)
      +y = (k + 1 + j / 80 % 40 : U32)
      cells(m, k, j, more(acc, cell_of((i % 5 : U32), (k + 1 + i / 80 % 40 : U32), word)), World.word_at(w, (56 + j / 3200 : U32), y, (56 + j / 5 % 16 : U32), word_of((j % 5 : U32), y)))

def stands(+k: U32, meta: World.Meta, r: Array<U32> & U32) -> U32:
  (ring, acc) = r
  cells(51200n, k, 0, acc, World.word_at(World.W{ring, meta}, 56, (k + 1 : U32), 56, 0))

def told(+k: U32, w: World.World) -> U32:
  World.W{ring, meta} = w
  stands(k, meta, glances(300n, k, 0, walks(300n, k, 0, (ring, 1))))

# ---------- the words that follow from others ----------
# what the blocks, the types and the amounts of a section say of its cells,
# a bit each: the solid, the leaves and the torches, the wet, the partly wet,
# the ice
type Facts is Data:
  Facts{solid: U32, leaf: U32, wet: U32, partial: U32, ice: U32}

def bit_if(+y: U32, yes: Bool) -> U32: Bool.pick(U32, yes, Util.bit(y), 0)

def facts(n: Nat, +c: World.Col, f: Facts) -> Facts:
  match n:
    case 0n:
      f
    case 1n+ +k:
      World.Col{solid, types, water, lv} = c
      Facts{had, leaf, wet, partial, ice} = f
      +y = U32.from_nat(k)
      +block = Util.on(solid, Util.bit(y))
      +what = World.typed(types, y)
      +amount = World.amount(lv, y)
      facts(k, c, Facts{(had .|. bit_if(y, block) : U32),
        (leaf .|. bit_if(y, (block && U32.is_eq(what, 5)) || (Bool.not(block) && U32.is_eq(amount, 0) && U32.is_eq(what, 9))) : U32),
        (wet .|. bit_if(y, Bool.not(block) && (amount > 0 : U32)) : U32), (partial .|. bit_if(y, (amount > 0 : U32) && (amount < 255 : U32)) : U32),
        (ice .|. bit_if(y, block && U32.is_eq(what, 12)) : U32)})

# a column's sections from the one at a slot down, the lowest first
def tower(n: Nat, +slot: U32, fs: List<&2, Facts>, r: Array<U32> & World.Col) -> Array<U32> & List<&2, Facts>:
  match n:
    case 0n:
      (ring, c) = r
      (ring, facts(32n, c, Facts{0, 0, 0, 0, 0}) <> fs)
    case 1n+k:
      (ring, c) = r
      tower(k, World.under(slot), facts(32n, c, Facts{0, 0, 0, 0, 0}) <> fs, World.get_col(ring, World.under(slot)))

# a word of the array, and what it must be
type Want is Data:
  Want{at: U32, word: U32}

# the blocks, or the leaves and the torches, of the lowest of some sections
def lowest(leaves: Bool, fs: List<&2, Facts>) -> U32:
  match fs:
    case Nil{}:
      0
    case Con{Facts{solid, leaf, wet, partial, ice}, rest}:
      Bool.pick(U32, leaves, leaf, solid)

# the words that follow in the sections from a slot up, whose first cell is
# over a block (below), and in the lowest one the roof and the top
def wants(fs: List<&2, Facts>, +low: U32, +slot: U32, +below: U32, +roof: U32, +top: U32) -> List<&2, Want>:
  match fs:
    case Nil{}:
      Want{Layout.roof_at(low), roof} <> Want{Layout.top_at(low), top} <> Nil{}
    case Con{Facts{+solid, +leaf, +wet, partial, ice}, +rest}:
      Want{Layout.ice_at(slot), ice} <> Want{Layout.leaf_at(slot), leaf} <> Want{Layout.partial_at(slot), partial} <> Want{Layout.water_at(slot), wet}
        <> Want{Layout.floor_at(slot), ((solid * 2 + below) .&. U32.not(solid) : U32)} <> Want{Layout.over_at(slot), lowest(False{}, rest)} <> Want{(Layout.over_at(slot) + 1 : U32), lowest(True{}, rest)}
        <> wants(rest, low, World.over(slot), (solid / 2147483648 : U32), U32.max(roof, World.height_over(solid, slot)), U32.max(top, World.height_over((solid .|. leaf .|. wet : U32), slot)))

# the array, how many of its words are wrong, and its cells of partial water
type Sound is Type:
  Sound{ring: Array<U32>, wrong: U32, partials: U32}

def wrong_if(+a: U32, +b: U32) -> U32: Bool.pick(U32, U32.is_eq(a, b), 0, 1)

def asked(xs: List<&2, Want>, +want: U32, +wrong: U32, +partials: U32, r: Array<U32> & U32) -> Sound:
  match xs:
    case Nil{}:
      (ring, word) = r
      Sound{ring, (wrong + wrong_if(want, word) : U32), partials}
    case Con{Want{at, next}, rest}:
      (ring, word) = r
      asked(rest, next, (wrong + wrong_if(want, word) : U32), partials, Array.get(U32, ring, at))

def partly(fs: List<&2, Facts>, +acc: U32) -> U32:
  match fs:
    case Nil{}:
      acc
    case Con{Facts{solid, leaf, wet, partial, ice}, rest}:
      partly(rest, (acc + U32.from_nat(U32.popcount(partial)) : U32))

def column_fin(+low: U32, +wrong: U32, +partials: U32, r: Array<U32> & List<&2, Facts>) -> Sound:
  (ring, +fs) = r
  asked(wants(fs, low, low, 0, 0, 0), 0, wrong, partly(fs, partials), (ring, 0))

def column(s: Sound, +x: U32, +z: U32) -> Sound:
  Sound{ring, +wrong, +partials} = s
  +high = World.sec_at(0, x, 96, z)
  column_fin(World.sec_at(0, x, 0, z), wrong, partials, tower(3n, high, Nil{}, World.get_col(ring, high)))

# the crest of the square of places from the column (x, z), one over the
# highest top of its columns
def crest_go(n: Nat, +x: U32, +z: U32, +top: U32, +wrong: U32, +partials: U32, r: Array<U32> & U32) -> Sound:
  match n:
    case 0n:
      (ring, best) = r
      asked(Want{World.crest_at((x * 128 + z : U32)), (U32.max(best, top) + 1 : U32)} <> Nil{}, 0, wrong, partials, (ring, 0))
    case 1n+ +k:
      (ring, best) = r
      +i = U32.from_nat(k)
      crest_go(k, x, z, U32.max(best, top), wrong, partials, Array.get(U32, ring, Layout.top_at(World.sec_at(0, (x + i / 8 : U32), 0, (z + i % 8 : U32)))))

def crest(s: Sound, +x: U32, +z: U32) -> Sound:
  Sound{ring, +wrong, +partials} = s
  crest_go(64n, x, z, 0, wrong, partials, (ring, 0))

def sound_fin(meta: World.Meta, s: Sound) -> World.World & U32:
  World.Meta{m, ox, oz, q, +np, gone} = meta
  Sound{ring, wrong, partials} = s
  (World.W{ring, World.Meta{m, ox, oz, q, np, gone}}, (wrong + wrong_if(np, partials) : U32))

# the world, and how many of the words that follow do not
def sound(w: World.World) -> World.World & U32:
  World.W{ring, meta} = w
  sound_fin(meta, Util.lines(~Sound, ~crest, 16n, 16n, Util.lines(~Sound, ~column, 128n, 128n, Sound{ring, 0, 0}, 0, 0, 1), 0, 0, 8))

# sixty moves of the window, twenty up z and x and ten back down each, and
# four things done after each
def moved(n: Nat, +i: U32, w: World.World) -> World.World:
  match n:
    case 0n:
      w
    case 1n+k:
      moved(k, (i + 1 : U32), played(4n, window(), (400 + i * 4 : U32), World.shift(U32.is_eq((i / 20 : U32), 1) || (i >= 50 : U32), (i < 40 : U32), w)))

# ---------- the eye's walk ----------
# a cell as the world's own questions tell it: what stands in it, how much
# water, and whether a block is under it
type Cell is Data:
  Cell{solid: Bool, torch: Bool, amount: U32, floor: Bool}

def cell_fin(+a: U32, torch: Bool, +y: U32, r: World.World & U32) -> World.World & Cell:
  (w, under) = r
  (w, Cell{U32.is_eq(a, 256), torch, a, U32.is_eq(under, 256) && (y > 0 : U32)})

def cell_typed(+x: U32, +y: U32, +z: U32, +a: U32, r: World.World & U32) -> World.World & Cell:
  (w, what) = r
  cell_fin(a, U32.is_eq(what, 9), y, World.probe(w, x, (y - 1 : U32), z))

def cell_probed(+x: U32, +y: U32, +z: U32, r: World.World & U32) -> World.World & Cell:
  (w, a) = r
  cell_typed(x, y, z, a, World.voxel(w, x, y, z))

def cell(w: World.World, +x: U32, +y: U32, +z: U32) -> World.World & Cell:
  cell_probed(x, y, z, World.probe(w, x, y, z))

# from cell to cell, as Walk.dda says it goes, and nothing leapt or packed
def plain(fuel: Nat, go: Bool, +ln: Util.Line, +ex: F32, +ey: F32, +ez: F32, +x: U32, +y: U32, +z: U32, +mx: F32, +my: F32, +mz: F32,
          +axis: U32, +t: F32, +wet: Bool, ray: Walk.Ray, r: World.World & Cell) -> World.World & Walk.Ray:
  match fuel:
    case 0n:
      (w, c) = r
      (w, ray)
    case 1n+f:
      match go:
        case False{}:
          (w, c) = r
          (w, ray)
        case True{}:
          Util.Line{+ox, +oy, +oz, +dx, +dy, +dz} = ln
          Walk.Ray{+hit, was, +rim, +rim_end, Water.Trace{+entry, +depth}} = ray
          (w, c) = r
          Cell{+solid, +torch, +amount, +floor} = c
          +up = (dy > 0.0 : F32)
          +stick = Torch.stick(dx, dy, dz, (ox + dx * t - U32.to_f32(x) : F32), (oy + dy * t - U32.to_f32(y) : F32), (oz + dz * t - U32.to_f32(z) : F32), ex, ey, ez)
          +met = solid || (torch && (stick >= 0.0 : F32))
          +nt = Bool.pick(F32, solid, t, Bool.pick(F32, met, (t + stick : F32), F32.min(mx, F32.min(my, mz))))
          +grass = Bool.not(solid) && floor && (F32.min((oy + dy * t : F32), (oy + dy * nt : F32)) - U32.to_f32(y) < Grass.top() : F32)
          +plane = ((U32.to_f32(y) + U32.to_f32(amount) / 255.0 - oy) / dy : F32)
          +part = (amount < 255 : U32)
          +from = Bool.pick(F32, part && Bool.not(up), F32.max(t, plane), t)
          +to = Bool.pick(F32, part && up, F32.min(nt, plane), nt)
          +in = Bool.not(solid) && (amount > 0 : U32) && (from < to : F32)
          +first = in && (depth <= 0.0 : F32)
          +ux = (mx < my : F32) && (mx < mz : F32)
          +uy = Bool.not(ux) && (my < mz : F32)
          +nx = Bool.pick(U32, ux, Bool.pick(U32, (dx > 0.0 : F32), (x + 1 : U32), (x - 1 : U32)), x)
          +ny = Bool.pick(U32, uy, Bool.pick(U32, up, (y + 1 : U32), (y - 1 : U32)), y)
          +nz = Bool.pick(U32, ux || uy, z, Bool.pick(U32, (dz > 0.0 : F32), (z + 1 : U32), (z - 1 : U32)))
          plain(f, Bool.not(met) && (nx < 128 : U32) && (ny < Heights.top() : U32) && (nz < 128 : U32), ln, ex, ey, ez, nx, ny, nz,
            Bool.pick(F32, ux, (mx + ex : F32), mx), Bool.pick(F32, uy, (my + ey : F32), my), Bool.pick(F32, ux || uy, mz, (mz + ez : F32)),
            Bool.pick(U32, ux, 1, Bool.pick(U32, uy, 2, 3)), nt, (amount > 0 : U32),
            Walk.Ray{(hit .|. Bool.pick(U32, met, axis, 0) .|. Bool.pick(U32, met && Bool.not(solid), 16, 0) .|. Bool.pick(U32, met, Walk.cell_word(x, y, z), 0)
                .|. Bool.pick(U32, first && (from > 0.0 : F32) && ((U32.is_eq(axis, 2) && Bool.not(up)) || (from > t : F32) || wet), 4, 0) : U32),
              nt, Bool.pick(F32, grass && (rim < 0.0 : F32), t, rim), Bool.pick(F32, grass, nt, rim_end),
              Water.Trace{Bool.pick(F32, first, from, entry), (depth + Bool.pick(F32, in, (to - from : F32), 0.0) : F32)}},
            cell(w, nx, ny, nz))

def plainly(w: World.World, +ln: Util.Line) -> World.World & Walk.Ray:
  Util.Line{+ox, +oy, +oz, +dx, +dy, +dz} = ln
  +ex = (1.0 / Util.pace(dx) : F32)
  +ey = (1.0 / Util.pace(dy) : F32)
  +ez = (1.0 / Util.pace(dz) : F32)
  +x = F32.to_u32(ox)
  +y = F32.to_u32(oy)
  +z = F32.to_u32(oz)
  plain(400n, True{}, Util.Line{ox, oy, oz, dx, dy, dz}, ex, ey, ez, x, y, z, (Util.to_side(dx, ox, U32.to_f32(x)) * ex : F32), (Util.to_side(dy, oy, U32.to_f32(y)) * ey : F32), (Util.to_side(dz, oz, U32.to_f32(z)) * ez : F32),
    2, 0.0, False{}, Walk.Ray{0, 0.0, (0.0 - 1.0 : F32), 0.0, Water.no_water()}, cell(w, x, y, z))

def near(a: F32, b: F32) -> Bool: Lib.near(a, b, 0.002)

# what the walks compared tell of a hit: its face, the surface, a torch, and
# the cell of what was met
def parts(+hit: U32) -> U32:
  (hit .&. Bool.pick(U32, (Walk.side_met(hit) > 0 : U32), 4294967287, 7) : U32)

# the same parts, as far, through as much water, and grass in the same place
def alike(p: Walk.Ray, q: Walk.Ray) -> Bool:
  Walk.Ray{+hit, t, rim, rim_end, Water.Trace{entry, depth}} = p
  Walk.Ray{+hit2, t2, rim2, rim_end2, Water.Trace{entry2, depth2}} = q
  U32.is_eq(parts(hit), parts(hit2)) && (U32.is_eq(Walk.side_met(hit), 0) || near(t, t2))
    && near(rim, rim2) && near(rim_end, rim_end2) && near(entry, entry2) && near(depth, depth2)

# The ith ray: from over the window's middle, three in four above the
# column's roof, most of them near it, and the rest at any height, towards
# where the ith thing was done; one in six runs along a plane.
def aimed(+i: U32, +roof: F32, p: Place) -> Util.Line:
  Place{x, y, z} = p
  +h = Sky.star_hash(i, 41)
  +g = Sky.star_hash(i, 42)
  +ox = (64.0 + U32.to_f32((h % 1000 + 1 : U32)) * 0.000999 : F32)
  +oz = (64.0 + U32.to_f32((h / 1024 % 1000 + 1 : U32)) * 0.000999 : F32)
  +u = (U32.to_f32((g % 1000 + 1 : U32)) * 0.000999 : F32)
  +oy = Bool.pick(F32, (g / 1024 % 4 > 0 : U32), (roof + (127.5 - roof) * u * u * u : F32), (127.5 * u : F32))
  +flat = (g / 4096 % 18 : U32)
  +dx = Bool.pick(F32, U32.is_eq(flat, 0), 0.0, (U32.to_f32(x) + 0.31 - ox : F32))
  +dy = Bool.pick(F32, U32.is_eq(flat, 1), 0.0, (U32.to_f32(y) + 0.47 - oy : F32))
  +dz = Bool.pick(F32, U32.is_eq(flat, 2), 0.0, (U32.to_f32(z) + 0.63 - oz : F32))
  +k = (1.0 / F32.sqrt((dx * dx + dy * dy + dz * dz : F32)) : F32)
  Util.Line{ox, oy, oz, (dx * k : F32), (dy * k : F32), (dz * k : F32)}

def eye(w: World.World, +ln: Util.Line) -> World.World & Walk.Ray:
  World.W{ring, +meta} = w
  World.whole(Walk.Ray, meta, Walk.eye(~True{}, ~True{}, ring, World.base(meta), 0, 0, ln))

def compared(p: Walk.Ray, +bad: U32, r: World.World & Walk.Ray) -> World.World & U32:
  (w, q) = r
  (w, (bad + Bool.pick(U32, alike(p, q), 0, 1) : U32))

def both(+ln: Util.Line, +bad: U32, r: World.World & Walk.Ray) -> World.World & U32:
  (w, p) = r
  compared(p, bad, plainly(w, ln))

def eyes(n: Nat, +i: U32, +roof: F32, r: World.World & U32) -> World.World & U32:
  match n:
    case 0n:
      r
    case 1n+k:
      (w, +bad) = r
      +ln = aimed(i, roof, spot(i, window()))
      eyes(k, (i + 1 : U32), roof, both(ln, bad, eye(w, ln)))

def looked(r: World.World & U32) -> World.World & U32:
  (w, roof) = r
  eyes(3000n, 0, U32.to_f32(roof), (w, 0))

# the world, if nothing was wrong with it
def right(name: String, r: World.World & U32) -> IO(World.World):
  (w, wrong) = r
  do IO<World.World>:
    Lib.expect(U32.is_eq(wrong, 0), name)
    IO.pure(World.World, w)

def main() -> IO(Unit):
  do IO<Unit>:
    +first : U32 = told(3, raised(3))
    Lib.expect(U32.is_eq(told(17, raised(17)), first) && U32.is_eq(told(53, raised(53)), first) && U32.is_eq(told(86, raised(86)), first),
      "the same 800 things done at other heights leave the same cells, as lit, and the same rays and glances through them")
    born : World.World <- right("in the window over a mountain with caves every word that follows from the blocks and the water follows, and every crest", sound(World.load_world(World.bare(Layout.depth(), 1048316, 1048266))))
    after : World.World <- right("the same after 400 things done in it, half of them by a section's edge", sound(played(400n, window(), 0, born)))
    there : World.World <- right("the same after 60 moves of the window, things done and water flowing between them", sound(moved(60n, 0, after)))
    last : World.World <- right("3000 rays of the eye's walk there meet what a walk from cell to cell meets, as far, through as much water and as much grass", looked(World.word_at(there, 64, 0, 64, Layout.roof_at(0))))
    IO.pure(Unit, Unit{})

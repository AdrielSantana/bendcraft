import Base
import ./camera.bend as Camera
import ./walk.bend as Walk
import ./util.bend as Util
import ./terrain.bend as Terrain
import ./world.bend as World
import ./heights.bend as Heights
import ./flow.bend as Flow
import ./render.bend as Render
import ./day.bend as Day
import ./inventory.bend as Inventory
import ./torch.bend as Torch
import ./wet.bend as Wet
import ./screen.bend as Screen

# THE PLAYER: the game state, the events, the tick, the edits.
#
#   W A S D  move   space  jump   arrows  look   1-8  choose a block   9  the bucket
#   0  the torch   P  save   Esc  quit (and save)
#   mouse: look (the window holds it), left click breaks, right click places (or J / L),
#   the wheel chooses

# all of the game but its world: Data, so a def that only reads it takes it
# whole
type Me is Data:
  Me{px: F32, py: F32, pz: F32, yaw: F32, pit: F32, vy: F32,
     held: U32, edge: U32, sel: U32, res: U32, clock: U32, bag: List<&2, Nat>}

type Game is Type:
  G{w: World.World, me: Me}

# the render's size, width above height in one word; 512 x 512 by default
def res_of(+rw: U32, +rh: U32) -> U32:
  (rw * 65536 + rh : U32)

def res512() -> U32:
  res_of(512, 512)

# Time advances at the IO edge: main.bend reads the clock, advances the day
# by it here and takes the steps it owes (steps, Day.due).
# The water flows on the same clock (Flow.advance), at its own pace when
# H or G runs the day (Day.run).
def advance(g: Game, +ms: U32) -> Game:
  G{w, Me{px, py, pz, yaw, pit, vy, +held, edge, sel, res, +clock, bag}} = g
  G{Flow.advance(w, clock, ms), Me{px, py, pz, yaw, pit, vy, held, edge, sel, res, Day.run(clock, ms, Util.on(held, 32768), Util.on(held, 16384)), bag}}

# ---------- input ----------
# Keys are a bitmask in `held` (kmask) and the edge of a press in `edge`. The
# window holds the mouse (main.bend), so its motion comes as looks; a left
# press breaks, a right press places.

def kbit(+c: U32, +code: U32, +bit: U32) -> U32:
  Bool.pick(U32, U32.is_eq(c, code), bit, 0)

def kmask(+c: U32) -> U32:
  (kbit(c, 119, 1) .|. kbit(c, 97, 2) .|. kbit(c, 115, 4) .|. kbit(c, 100, 8)
    .|. kbit(c, 63232, 16) .|. kbit(c, 63233, 32)
    .|. kbit(c, 63234, 64) .|. kbit(c, 63235, 128)
    .|. kbit(c, 106, 1024) .|. kbit(c, 108, 2048) .|. kbit(c, 112, 256) .|. kbit(c, 102, 512)
    .|. kbit(c, 27, 4096) .|. kbit(c, 32, 8192) .|. kbit(c, 103, 16384) .|. kbit(c, 104, 32768) .|. kbit(c, 116, 65536) : U32)

# the digits 1..8 choose the block to place, 9 the bucket, 0 the torch;
# C turns the weather (Wet.turn_key)
def on_key(g: Game, +code: U32, +down: Bool) -> Game:
  G{w, Me{px, py, pz, yaw, pit, vy, +held, edge, +sel, res, clock, bag}} = g
  +lower = Bool.pick(U32, ((code >= 65) && (code <= 90) : U32), (code + 32 : U32), code)
  +digit = down && (code >= 48 : U32) && (code <= 57 : U32)
  +m = kmask(lower)
  G{w, Me{px, py, pz, yaw, pit, vy, Bool.pick(U32, down, (held .|. m : U32), (held .&. U32.not(m) : U32)),
    (edge .|. Bool.pick(U32, down, (m .&. U32.not(held) : U32), 0) : U32),
    Bool.pick(U32, digit, ((code - 39) % 10 : U32), sel), res, Wet.turn_key(down && U32.is_eq(lower, 99), clock), bag}}

# button 0 is the left one, 2 the right one
def on_button(g: Game, +b: U32, +down: Bool) -> Game:
  G{w, Me{px, py, pz, yaw, pit, vy, held, edge, sel, res, clock, bag}} = g
  G{w, Me{px, py, pz, yaw, pit, vy, held,
    (edge .|. Bool.pick(U32, U32.is_eq(b, 0) && down, 1024, 0) .|. Bool.pick(U32, U32.is_eq(b, 2) && down, 2048, 0) : U32),
    sel, res, clock, bag}}

# the wheel moves the choice d slots on, around the sixteen
def roll(+sel: U32, +d: U32) -> U32:
  ((sel + d) % 16 : U32)

# a scroll up chooses the slot before, down the slot after, one an event
# whatever its size, as a trackpad's points would spin the hotbar
def on_scroll(g: Game, +dy: F32) -> Game:
  G{w, Me{px, py, pz, yaw, pit, vy, held, edge, sel, res, clock, bag}} = g
  G{w, Me{px, py, pz, yaw, pit, vy, held, edge,
    roll(sel, Bool.pick(U32, (dy > 0.0 : F32), 15, Bool.pick(U32, (dy < 0.0 : F32), 1, 0))), res, clock, bag}}

# the mouse turns the camera, 0.0045 rad a point; y grows downwards
def on_look(g: Game, dx: F32, dy: F32) -> Game:
  G{w, Me{px, py, pz, yaw, pit, vy, held, edge, sel, res, clock, bag}} = g
  G{w, Me{px, py, pz, (yaw + 0.0045 * dx : F32), F32.clamp((pit - 0.0045 * dy : F32), (0.0 - 1.45 : F32), 1.45),
    vy, held, edge, sel, res, clock, bag}}

# takes the keys of the mask that went down since it was last asked: a frame
# may take no step, which clears the rest (main.bend's switches, F and T)
def pressed(g: Game, +bits: U32) -> Game & U32:
  G{w, Me{px, py, pz, yaw, pit, vy, held, +edge, sel, res, clock, bag}} = g
  (G{w, Me{px, py, pz, yaw, pit, vy, held, (edge .&. U32.not(bits) : U32), sel, res, clock, bag}}, (edge .&. bits : U32))

def quit_now(g: Game) -> Game:
  G{w, Me{px, py, pz, yaw, pit, vy, held, edge, sel, res, clock, bag}} = g
  G{w, Me{px, py, pz, yaw, pit, vy, held, (edge .|. 4096 : U32), sel, res, clock, bag}}

def feed(evs: List<Event>, g: Game) -> Game:
  match evs:
    case Nil{}:
      g
    case Con{Key{code, down}, rest}:
      feed(rest, on_key(g, code, down))
    case Con{Press{id, tool, x, y, time, b, down}, rest}:
      feed(rest, on_button(g, b, down))
    case Con{Look{dx, dy}, rest}:
      feed(rest, on_look(g, dx, dy))
    case Con{Scroll{x, y, dx, dy}, rest}:
      feed(rest, on_scroll(g, dy))
    case Con{Close{}, rest}:
      feed(rest, quit_now(g))
    case Con{e, rest}:
      feed(rest, g)

# ---------- picking the block under the crosshair ----------
# The eye's walk, 40 steps (Walk.walk_from), which meets a torch's stick
# and no leaf's hole: the block hit and the air cell before it
# (Render.face), as words, one over World.pk_u's, 0 for none; a
# cell past the window is none, so nothing is placed there, and neither
# is anything against a torch, met inside its cell.

def pk(+x: F32, +y: F32, +z: F32) -> U32:
  World.pk_u(F32.to_u32(x), F32.to_u32(y), F32.to_u32(z))

def cell(+x: F32, +y: F32, +z: F32) -> U32:
  Bool.pick(U32, World.inside(x, y, z), (1 + pk(x, y, z) : U32), 0)

def aim_face(got: Bool, torch: Bool, w: Array<U32>, fc: Render.Face) -> Array<U32> & (U32 & U32):
  match got:
    case False{}:
      (w, (0, 0))
    case True{}:
      Render.Face{px, py, pz, ax, ay, hx, hy, hz, cx, cy, cz, da, u, wf, tone} = fc
      (w, (Bool.pick(U32, torch, 0, cell(cx, cy, cz)), cell(hx, hy, hz)))

def aim_fin(+ln: Util.Line, r: Array<U32> & Walk.Ray) -> Array<U32> & (U32 & U32):
  (w, ray) = r
  Walk.Ray{+code, t, rim, rim_end, tr} = ray
  aim_face((Walk.side_met(code) > 0 : U32), Walk.torch_met(code), w, Render.face(code, ln, t))

def aim(w: World.World, +ln: Util.Line) -> World.World & (U32 & U32):
  World.W{ring, +meta} = w
  World.whole(U32 & U32, meta, aim_fin(ln, Walk.walk_from(~False{}, ~False{}, ~False{}, 40n, ring, World.base(meta), 0, 0, ln, 0.0)))

def write_block(act: Bool, w: World.World, +idx: U32, set: Bool, +what: U32) -> World.World:
  match act:
    case False{}:
      w
    case True{}:
      World.edit(w, World.ix_x(idx), World.ix_z(idx), World.ix_y(idx), set, what)

# The receipt changes the ring and the count together. A break credits the
# actual voxel type, and a place can only debit an empty cell's chosen type.
# A torch is no item: a break takes it and credits nothing.
def edit_commit(w: World.World, idx: U32, set: Bool, what: U32, gone: Bool, e: Inventory.Edit) -> World.World & List<&2, Nat>:
  Inventory.Edit{bag, changed} = e
  (write_block(changed || gone, w, idx, set, what), bag)

def edit_type(+set: Bool, +what: U32, idx: U32, bag: List<&2, Nat>, solid: Bool, r: World.World & U32) -> World.World & List<&2, Nat>:
  (w, +actual) = r
  edit_commit(w, idx, set, Bool.pick(U32, set, what, 0), Bool.not(set) && U32.is_eq(actual, Torch.slot()),
    Inventory.edit(bag, U32.to_nat(Bool.pick(U32, set, what, actual)), set, solid))

def edit_solid(set: Bool, what: U32, +idx: U32, bag: List<&2, Nat>, r: World.World & Bool) -> World.World & List<&2, Nat>:
  (w, solid) = r
  edit_type(set, what, idx, bag, solid, World.voxel(w, World.ix_x(idx), World.ix_y(idx), World.ix_z(idx)))

def edit_if(act: Bool, +idx: U32, set: Bool, what: U32, r: World.World & List<&2, Nat>) -> World.World & List<&2, Nat>:
  match act:
    case False{}:
      r
    case True{}:
      (w, bag) = r
      edit_solid(set, what, idx, bag, World.wsolid(w, U32.to_f32(World.ix_x(idx)), U32.to_f32(World.ix_y(idx)), U32.to_f32(World.ix_z(idx))))

# whether the block of a cell breaks: the world's floor does not, since under
# it is no ground to stand on, and the sky shows
def breaks(+idx: U32) -> Bool:
  (World.ix_y(idx) > 0 : U32)

def edit_world(act: Bool, +idx: U32, set: Bool, what: U32, r: World.World & List<&2, Nat>) -> World.World & List<&2, Nat>:
  edit_if(act && (idx < World.pk_u(128, 0, 0) : U32), idx, set, what, r)

# ---------- the torch ----------
# The tenth slot's torch costs nothing: a right click stands one in the
# cell before the face aimed at, if that cell is open and dry and a solid
# block is under it; the player may stand in it, since it is not solid.
def torch_fin(+idx: U32, bag: List<&2, Nat>, +open: U32, r: World.World & Bool) -> World.World & List<&2, Nat>:
  (w, under) = r
  (write_block(under && U32.is_eq(open, 0), w, idx, True{}, Torch.slot()), bag)

def torch_open(+idx: U32, bag: List<&2, Nat>, r: World.World & U32) -> World.World & List<&2, Nat>:
  (w, open) = r
  torch_fin(idx, bag, open, World.wsolid(w, U32.to_f32(World.ix_x(idx)), (U32.to_f32(World.ix_y(idx)) - 1.0 : F32), U32.to_f32(World.ix_z(idx))))

def torch_put(act: Bool, +idx: U32, r: World.World & List<&2, Nat>) -> World.World & List<&2, Nat>:
  match act:
    case False{}:
      r
    case True{}:
      (w, bag) = r
      torch_open(idx, bag, World.probe(w, World.ix_x(idx), World.ix_y(idx), World.ix_z(idx)))

# ---------- the bucket ----------
# The ninth slot moves water instead of a block. A left click takes all
# the water of the cell before the face aimed at into the bucket, a
# partial cell for what it holds; a right click fills that cell from the
# bucket, if the bucket holds what the cell lacks (255 for air). The
# units only move: the world, the bucket and what dried sum to the same.
# The bucket's units are the bag's ninth count.

# what moves: the cell's amount out, or the room the cell has in; nothing
# where the probe says 256 (a solid, or outside the window)
def pail_take(put: Bool, +a: U32) -> U32:
  Bool.pick(U32, put, World.fits(World.full(), a), Bool.pick(U32, (a < 256 : U32), a, 0))

def pail_move(ok: Bool, w: World.World, +lx: U32, +y: U32, +lz: U32, +amt: U32, bag: List<&2, Nat>, left: Nat) -> World.World & List<&2, Nat>:
  match ok:
    case False{}:
      (w, bag)
    case True{}:
      (World.mark_around(World.pour(w, lx, y, lz, amt), lx, y, lz), List.set(&2, Nat, bag, 8n, left))

def pail_fin(+put: Bool, +lx: U32, +y: U32, +lz: U32, +bag: List<&2, Nat>, r: World.World & U32) -> World.World & List<&2, Nat>:
  (w, a) = r
  +k = U32.to_nat(pail_take(put, a))
  +had = Inventory.count(bag, 8n)
  pail_move(Nat.is_gt(k, 0n) && (Bool.not(put) || Nat.is_le(k, had)), w, lx, y, lz, Bool.pick(U32, put, World.full(), 0), bag,
    Bool.pick(Nat, put, Nat.sub(had, k), Nat.add(had, k)))

def pail(act: Bool, put: Bool, +idx: U32, r: World.World & List<&2, Nat>) -> World.World & List<&2, Nat>:
  match act:
    case False{}:
      r
    case True{}:
      (w, bag) = r
      pail_fin(put, World.ix_x(idx), World.ix_y(idx), World.ix_z(idx), bag, World.probe(w, World.ix_x(idx), World.ix_y(idx), World.ix_z(idx)))

# ---------- one tick ----------
# The player is 1.8 blocks tall with the eye at 1.6, so they stand in the
# block of `py - 1.6` and the one of `py + 0.2`. Walking tests the body
# per axis and stops at a wall (the feet test sits 0.05 up, so the block
# under the feet never counts). Gravity pulls `vy`; landing snaps the feet
# onto the block; space pushes off it. Then the world's corner follows
# (step_bump), so the player is back in local column 64, and the
# crosshair's block is found. A block is never placed on the player.
# Every test reads the world, so the tick is a chain that passes it along.

def eye() -> F32: 1.6

# the body is asked at its feet, its waist and its head: under a block apart,
# or one that hangs between two of them would be walked into
def blocked_at(n: Nat, +x: F32, +y: F32, +z: F32, hit: Bool, r: World.World & Bool) -> World.World & Bool:
  match n:
    case 0n:
      (w, block) = r
      (w, hit || block)
    case 1n+k:
      (w, block) = r
      blocked_at(k, x, (y + 0.875 : F32), z, hit || block, World.wsolid(w, x, (y + 0.875 : F32), z))

def blocked(w: World.World, +x: F32, +y: F32, +z: F32) -> World.World & Bool:
  blocked_at(2n, x, (y - 1.55 : F32), z, False{}, World.wsolid(w, x, (y - 1.55 : F32), z))

def ax2(+held: U32, +negbit: U32, +posbit: U32) -> F32:
  (Bool.pick(F32, Util.on(held, posbit), 1.0, 0.0)
   - Bool.pick(F32, Util.on(held, negbit), 1.0, 0.0) : F32)

# Save and quit reach the IO edge after the edit; action edges are consumed.
def io_edges(edge: U32) -> U32:
  (edge .&. 4352 : U32)

def step_done(me: Me, r: World.World & List<&2, Nat>) -> Game:
  Me{px, py, pz, yaw, pit, vy, held, edge, sel, res, clock, had} = me
  (w, bag) = r
  G{w, Me{px, py, pz, yaw, pit, vy, held, io_edges(edge), sel, res, clock, bag}}

def step_edit(+me: Me, w: World.World, ph: U32 & U32) -> Game:
  Me{+px, +py, +pz, yaw, pit, vy, held, +edge, +sel, res, clock, bag} = me
  (+prev, +hit) = ph
  +got = (hit > 0 : U32)
  +tgt = (prev - 1 : U32)
  +onme = U32.is_eq(World.ix_x(tgt), F32.to_u32(px)) && U32.is_eq(World.ix_z(tgt), F32.to_u32(pz))
    && (World.ix_y(tgt) >= F32.to_u32((py - eye() : F32)) : U32) && (World.ix_y(tgt) <= F32.to_u32((py + 0.2 : F32)) : U32)
  +pail_on = U32.is_eq(sel, 8)
  +brk = got && Util.on(edge, 1024)
  +use = got && (prev > 0 : U32) && Util.on(edge, 2048)
  +put = use && Bool.not(onme)
  step_done(me,
    edit_world(put && World.is_block(sel), tgt, True{}, sel,
      torch_put(use && U32.is_eq(sel, Torch.slot()), tgt,
        edit_world(brk && Bool.not(pail_on) && breaks((hit - 1 : U32)), (hit - 1 : U32), False{}, 0,
          pail(pail_on && (brk || put), put, tgt, (w, bag))))))

def step_aim(me: Me, r: World.World & (U32 & U32)) -> Game:
  (w, ph) = r
  step_edit(me, w, ph)

def step_bump(me: Me, +npx: F32, +npz: F32, +ty: F32, below: Bool, bank: Bool, r: World.World & Bool) -> Game:
  Me{px, +py, pz, +yaw, +pit, +vy, +held, edge, sel, res, clock, bag} = me
  (w, above) = r
  +land = (vy < 0.0 : F32) && below
  +bump = (vy > 0.0 : F32) && above
  +feet = (ty - eye() : F32)
  +npy = F32.min(Bool.pick(F32, land, (F32.floor(feet) + 1.0 + eye() : F32),
                             Bool.pick(F32, bump, py, ty)), (Heights.roof() - 2.0 + eye() : F32))
  +nvy = Bool.pick(F32, bank, 0.22, Bool.pick(F32, land && Util.on(held, 8192), 0.2,
                   Bool.pick(F32, land || bump, 0.0, vy)))
  +cx = F32.to_u32(npx)
  +cz = F32.to_u32(npz)
  +lx = (npx - U32.to_f32(cx) + 64.0 : F32)
  +lz = (npz - U32.to_f32(cz) + 64.0 : F32)
  step_aim(Me{lx, npy, lz, yaw, pit, nvy, held, edge, sel, res, clock, bag},
           aim(World.follow(U32.to_nat(Util.apart(cz, 64)), False{}, (cz > 64 : U32),
                World.follow(U32.to_nat(Util.apart(cx, 64)), True{}, (cx > 64 : U32), w)),
                Util.Line{lx, npy, lz, Camera.look_x(yaw, pit), Camera.look_y(pit), Camera.look_z(yaw, pit)}))

def step_land(me: Me, +npx: F32, +npz: F32, +ty: F32, bank: Bool, r: World.World & Bool) -> Game:
  (w, below) = r
  step_bump(me, npx, npz, ty, below, bank, World.wsolid(w, npx, (ty + 0.2 : F32), npz))

def step_z(+me: Me, +npx: F32, +tz: F32, swim: Bool, bx: Bool, r: World.World & Bool) -> Game:
  Me{px, +py, +pz, yaw, pit, +vy, held, edge, sel, res, clock, bag} = me
  (w, +bz) = r
  +npz = Bool.pick(F32, bz, pz, tz)
  +ty = (py + vy : F32)
  step_land(me, npx, npz, ty, swim && (bx || bz), World.wsolid(w, npx, (ty - eye() : F32), npz))

def step_x(+me: Me, +tx: F32, +tz: F32, swim: Bool, r: World.World & Bool) -> Game:
  Me{+px, +py, pz, yaw, pit, vy, held, edge, sel, res, clock, bag} = me
  (w, +bx) = r
  +npx = Bool.pick(F32, bx, px, tx)
  step_z(me, npx, tz, swim, bx, blocked(w, npx, py, tz))

# In water at the waist the player swims: the water's lift nearly balances
# gravity, so they sink slowly and the water drags; space swims up, to a
# bob at the surface with the eye over it; a stroke is half a step; and a
# wall met swimming is a bank: the player pushes off it a little harder than
# off the ground, a push the water's clamp holds down until the waist is out,
# where it carries them over a bank a block over the water, as a hole's in
# the ice is. Out of water, the walk and the fall.
def step_swim(me: Me, r: World.World & Bool) -> Game:
  Me{+px, +py, +pz, yaw, pit, +vy, +held, edge, sel, res, clock, bag} = me
  (w, +swim) = r
  +nyaw = (yaw + 0.055 * ax2(held, 64, 128) : F32)
  +npit = F32.clamp((pit + 0.045 * ax2(held, 32, 16) : F32), (0.0 - 1.45 : F32), 1.45)
  +sy = F32.sin(nyaw)
  +cy = F32.cos(nyaw)
  +fw = ax2(held, 4, 1)
  +st = ax2(held, 2, 8)
  +stride = Bool.pick(F32, swim, 0.04, 0.08)
  +tx = (px + stride * (fw * sy + st * cy) : F32)
  +tz = (pz + stride * (fw * cy - st * sy) : F32)
  +vy1 = Bool.pick(F32, swim,
    F32.clamp((vy * 0.85 + Bool.pick(F32, Util.on(held, 8192), 0.008, (0.0 - 0.003 : F32)) : F32), (0.0 - 0.08 : F32), 0.06),
    F32.max((vy - 0.012 : F32), (0.0 - 0.9 : F32)))
  step_x(Me{px, py, pz, nyaw, npit, vy1, held, edge, sel, res, clock, bag}, tx, tz, swim, blocked(w, tx, py, pz))

def step(g: Game) -> Game:
  G{w, +me} = g
  Me{+px, +py, +pz, yaw, pit, vy, held, edge, sel, res, clock, bag} = me
  step_swim(me, World.wet_at(w, px, (py - 0.8 : F32), pz))

# where the player stands, or stood
type Spot is Data:
  Spot{x: F32, y: F32, z: F32}

def spot(me: Me) -> Spot:
  Me{px, py, pz, yaw, pit, vy, held, edge, sel, res, clock, bag} = me
  Spot{px, py, pz}

# n steps, and where the player stood before the last of them
def steps(n: Nat, from: Spot, g: Game) -> Spot & Game:
  match n:
    case 0n:
      (from, g)
    case 1n+m:
      G{w, +me} = g
      steps(m, spot(me), step(G{w, me}))

# x or z a part `a` of the way from the last step's start to its end; a step
# is under half a block, and one that crossed into the next column took the
# window along, a whole block back
def along(+from: F32, +to: F32, +a: F32) -> F32:
  +d = (to - from : F32)
  (to - (1.0 - a) * (d - F32.floor((d + 0.5 : F32))) : F32)

def between(from: Spot, to: Spot, +a: F32) -> Spot:
  Spot{x, +y, z} = from
  Spot{tx, +ty, tz} = to
  Spot{along(x, tx, a), (ty - (1.0 - a) * (ty - y) : F32), along(z, tz, a)}

def moved(me: Me, at: Spot) -> Me:
  Me{px, py, pz, yaw, pit, vy, held, edge, sel, res, clock, bag} = me
  Spot{x, y, z} = at
  Me{x, y, z, yaw, pit, vy, held, edge, sel, res, clock, bag}

# the world's array, its words past the maps enough for a render's pixels
def room_for(+res: U32) -> Nat:
  Screen.room((res / 65536 : U32), (res % 65536 : U32))

# the world's corner starts far from zero, so walking west never wraps it
def start_at(+res: U32) -> Game:
  G{World.load_world(World.bare(room_for(res), 1048512, 1048512)),
    Me{64.5, (U32.to_f32(Terrain.height(1048576, 1048576)) + 3.0 : F32), 64.5, 0.0, (0.0 - 0.1 : F32), 0.0, 0, 0, 0, res, Day.morning(), Inventory.empty()}}

def start() -> Game:
  start_at(res512())

import Base
import ../src/camera.bend as Camera
import ../src/util.bend as Util
import ./lib.bend as Lib
import ../src/world.bend as World
import ../src/player.bend as Player

# The game without a window: synthetic events through `feed` and `step`,
# the state printed after each. The md5 of the lines is the gate's physics
# hash (AGENTS.md).

def show_w(+px: F32, +py: F32, +pz: F32, +yaw: F32, +pit: F32, +vy: F32, +held: U32, +edge: U32, +sel: U32, res: U32, clock: U32, bag: List<&2, Nat>,
           w: World.World) -> Player.Game & String:
  World.W{ring, +meta} = w
  World.Meta{m, +ox, +oz, q, np, gone} = meta
  (Player.G{World.W{ring, meta}, Player.Me{px, py, pz, yaw, pit, vy, held, edge, sel, res, clock, bag}},
   "p=(" ++ F32.show(px) ++ ", " ++ F32.show(py) ++ ", " ++ F32.show(pz) ++ ") yaw=" ++ F32.show(yaw) ++ " pit=" ++ F32.show(pit) ++ " vy=" ++ F32.show(vy) ++ " held=" ++ U32.show(held) ++ " edge=" ++ U32.show(edge) ++ " sel=" ++ U32.show(sel) ++ " corner=" ++ U32.show(ox) ++ "," ++ U32.show(oz))

def show(g: Player.Game) -> Player.Game & String:
  Player.G{w, Player.Me{px, py, pz, yaw, pit, vy, held, edge, sel, res, clock, bag}} = g
  show_w(px, py, pz, yaw, pit, vy, held, edge, sel, res, clock, bag, w)

def wcol_fin(meta: World.Meta, r: Array<U32> & U32) -> World.World & U32:
  (ring, c) = r
  (World.W{ring, meta}, c)

def wcol(w: World.World, +lx: U32, +lz: U32) -> World.World & U32:
  World.W{ring, +meta} = w
  wcol_fin(meta, Array.get(U32, ring, World.sec_at(World.base(meta), lx, 0, lz)))

def target_typ(px: F32, py: F32, pz: F32, yaw: F32, pit: F32, vy: F32, held: U32, edge: U32, sel: U32, res: U32, clock: U32, bag: List<&2, Nat>,
               +prev: U32, +got: U32, +h: U32, +c: U32, r: World.World & U32) -> Player.Game & String:
  (w, t) = r
  (Player.G{w, Player.Me{px, py, pz, yaw, pit, vy, held, edge, sel, res, clock, bag}},
   "hit=" ++ U32.show(got) ++ " prev=" ++ U32.show(prev) ++ " block=(" ++ U32.show(World.ix_x(h)) ++ "," ++ U32.show(World.ix_y(h)) ++ "," ++ U32.show(World.ix_z(h)) ++ ") column=" ++ U32.show(c) ++ " type=" ++ U32.show(t))

def target_col(px: F32, py: F32, pz: F32, yaw: F32, pit: F32, vy: F32, held: U32, edge: U32, sel: U32, res: U32, clock: U32, bag: List<&2, Nat>,
               +prev: U32, +got: U32, +h: U32, r: World.World & U32) -> Player.Game & String:
  (w, c) = r
  target_typ(px, py, pz, yaw, pit, vy, held, edge, sel, res, clock, bag, prev, got, h, c,
             World.voxel(w, World.ix_x(h), World.ix_y(h), World.ix_z(h)))

def target_ph(px: F32, py: F32, pz: F32, yaw: F32, pit: F32, vy: F32, held: U32, edge: U32, sel: U32, res: U32, clock: U32, bag: List<&2, Nat>,
              w: World.World, ph: U32 & U32) -> Player.Game & String:
  (+prev, +got) = ph
  +h = (got - 1 : U32)
  target_col(px, py, pz, yaw, pit, vy, held, edge, sel, res, clock, bag, prev, got, h, wcol(w, World.ix_x(h), World.ix_z(h)))

def target_hit(px: F32, py: F32, pz: F32, yaw: F32, pit: F32, vy: F32, held: U32, edge: U32, sel: U32, res: U32, clock: U32, bag: List<&2, Nat>,
               r: World.World & (U32 & U32)) -> Player.Game & String:
  (w, ph) = r
  target_ph(px, py, pz, yaw, pit, vy, held, edge, sel, res, clock, bag, w, ph)

def target(g: Player.Game) -> Player.Game & String:
  Player.G{w, Player.Me{+px, +py, +pz, +yaw, +pit, vy, held, edge, sel, res, clock, bag}} = g
  target_hit(px, py, pz, yaw, pit, vy, held, edge, sel, res, clock, bag,
             Player.aim(w, Util.Line{px, py, pz, Camera.look_x(yaw, pit), Camera.look_y(pit), Camera.look_z(yaw, pit)}))

# an edit survives its column leaving the ring and coming back: the bit
# and the type
def persist_typ(+c: U32, r: World.World & U32) -> String:
  (w, t) = r
  "column 64,64 after 130 shifts away and back = " ++ U32.show(c) ++ " (bit 20 = 1048576 must be set), type at 20 = " ++ U32.show(t) ++ " (must be 6, brick)"

def persist_fin(r: World.World & U32) -> String:
  (w, c) = r
  persist_typ(c, World.voxel(w, 64, 20, 64))

def persist(g: Player.Game) -> String:
  Player.G{w, Player.Me{px, py, pz, yaw, pit, vy, held, edge, sel, res, clock, bag}} = g
  persist_fin(wcol(World.follow(130n, False{}, False{}, World.follow(130n, False{}, True{}, World.edit(w, 64, 64, 20, True{}, 6))), 64, 64))

# Keep the historical physics scenario's one sand placement funded. The
# inventory tests exercise the real empty start and rejected placements.
def supplied(g: Player.Game) -> Player.Game:
  Player.G{w, Player.Me{px, py, pz, yaw, pit, vy, held, edge, sel, res, clock, bag}} = g
  Player.G{w, Player.Me{px, py, pz, yaw, pit, vy, held, edge, sel, res, clock, [0n, 0n, 0n, 1n, 0n, 0n, 0n, 0n, 0n]}}

# the player set down in the lake west of the spawn (local 45.5, 66.5 at
# the start's corner: full water at heights 8 to 11, the surface at 12),
# the eye half a block over the surface, facing +z
def dunk(g: Player.Game) -> Player.Game:
  Player.G{w, Player.Me{px, py, pz, yaw, pit, vy, held, edge, sel, res, clock, bag}} = g
  Player.G{w, Player.Me{45.5, 12.5, 66.5, 0.0, 0.0, 0.0, held, edge, sel, res, clock, bag}}

def main() -> IO(Unit):
  do IO<Unit>:
    IO.print("terrain at the corner: " ++ U32.show(World.terrain(1048512, 1048512)) ++ " " ++ U32.show(World.terrain(1048576, 1048576)) ++ " " ++ U32.show(World.terrain(1048600, 1048530)))
    g0 : Player.Game <- Lib.say("start      ", show(supplied(Player.start())))
    g1 : Player.Game <- Lib.say("fall       ", show(Lib.ticks(200n, g0)))
    g2 : Player.Game <- Lib.say("jump 1     ", show(Player.step(Player.feed(Lib.one(Key{32, True{}}), g1))))
    g3 : Player.Game <- Lib.say("jump 17    ", show(Lib.ticks(16n, Player.feed(Lib.one(Key{32, False{}}), g2))))
    g4 : Player.Game <- Lib.say("landed     ", show(Lib.ticks(60n, g3)))
    g5 : Player.Game <- Lib.say("look       ", show(Player.step(Player.feed(Con{Move{0, Tool.Mouse{}, 356.0, 256.0, 0}, Con{Look{100.0, 0.0}, Lib.one(Look{0.0, 50.0})}}, g4))))
    g6 : Player.Game <- Lib.say("aim        ", target(g5))
    g7 : Player.Game <- Lib.say("click      ", show(Player.step(Player.feed(Con{Press{0, Tool.Mouse{}, 256.0, 256.0, 0, 0, True{}}, Lib.one(Press{0, Tool.Mouse{}, 256.0, 256.0, 0, 0, False{}})}, g6))))
    g8 : Player.Game <- Lib.say("aim        ", target(g7))
    g9 : Player.Game <- Lib.say("key 4      ", show(Player.step(Player.feed(Con{Key{52, True{}}, Lib.one(Key{52, False{}})}, g8))))
    g9b : Player.Game <- Lib.say("right      ", show(Player.step(Player.feed(Lib.one(Press{0, Tool.Mouse{}, 256.0, 256.0, 0, 2, True{}}), g9))))
    g10 : Player.Game <- Lib.say("aim        ", target(g9b))
    g11 : Player.Game <- Lib.say("walk W 60  ", show(Lib.ticks(60n, Player.feed(Lib.one(Key{119, True{}}), g10))))
    g12 : Player.Game <- Lib.say("walk W 600 ", show(Lib.ticks(600n, g11)))
    g13 : Player.Game <- Lib.say("walk S 1200", show(Lib.ticks(1200n, Player.feed(Con{Key{119, False{}}, Lib.one(Key{115, True{}})}, g12))))
    IO.print(persist(g13))
    s0 : Player.Game <- Lib.say("dunk       ", show(dunk(Player.start())))
    s1 : Player.Game <- Lib.say("sink 60    ", show(Lib.ticks(60n, s0)))
    s2 : Player.Game <- Lib.say("on the bed ", show(Lib.ticks(340n, s1)))
    s3 : Player.Game <- Lib.say("swim up 60 ", show(Lib.ticks(60n, Player.feed(Lib.one(Key{32, True{}}), s2))))
    s4 : Player.Game <- Lib.say("bob 200    ", show(Lib.ticks(140n, s3)))
    s5 : Player.Game <- Lib.say("stroke 120 ", show(Lib.ticks(120n, Player.feed(Con{Key{32, False{}}, Lib.one(Key{119, True{}})}, s4))))
    s6 : Player.Game <- Lib.say("back 600   ", show(Lib.ticks(600n, Player.feed(Con{Key{119, False{}}, Lib.one(Key{115, True{}})}, s5))))
    IO.pure(Unit, Unit{})

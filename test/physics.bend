import Base
import ../src/camera.bend as Camera
import ../src/util.bend as Util
import ./lib.bend as Lib
import ../src/terrain.bend as Terrain
import ../src/world.bend as World
import ../src/player.bend as Player
import ../src/layout.bend as Layout
import ../src/heights.bend as Heights
import ../src/inventory.bend as Inventory
import ../src/day.bend as Day

# The game without a window: synthetic events through `feed` and `step`,
# the state printed after each. The md5 of the lines is the gate's physics
# hash (AGENTS.md).

def cell(+i: U32) -> String: U32.show(World.ix_x(i)) ++ "," ++ U32.show(World.ix_y(i)) ++ "," ++ U32.show(World.ix_z(i))

def show(g: Player.Game) -> Player.Game & String:
  Player.G{World.W{ring, +meta}, +me} = g
  World.Meta{m, ox, oz, q, np, gone} = meta
  Player.Me{px, py, pz, yaw, pit, vy, held, edge, sel, res, clock, bag} = me
  (Player.G{World.W{ring, meta}, me},
   "p=(" ++ F32.show(px) ++ ", " ++ F32.show(py) ++ ", " ++ F32.show(pz) ++ ") yaw=" ++ F32.show(yaw) ++ " pit=" ++ F32.show(pit) ++ " vy=" ++ F32.show(vy) ++ " held=" ++ U32.show(held) ++ " edge=" ++ U32.show(edge) ++ " sel=" ++ U32.show(sel) ++ " corner=" ++ U32.show(ox) ++ "," ++ U32.show(oz))

def target_typ(me: Player.Me, +prev: U32, +h: U32, r: World.World & U32) -> Player.Game & String:
  (w, t) = r
  (Player.G{w, me}, "before=(" ++ cell(prev) ++ ") block=(" ++ cell(h) ++ ") type=" ++ U32.show(t))

def target_hit(me: Player.Me, r: World.World & (U32 & U32)) -> Player.Game & String:
  (w, (+prev, got)) = r
  +h = (got - 1 : U32)
  target_typ(me, prev, h, World.voxel(w, World.ix_x(h), World.ix_y(h), World.ix_z(h)))

# the block aimed at and the cell before it
def target(g: Player.Game) -> Player.Game & String:
  Player.G{w, +me} = g
  Player.Me{px, py, pz, +yaw, +pit, vy, held, edge, sel, res, clock, bag} = me
  target_hit(me, Player.aim(w, Util.Line{px, py, pz, Camera.look_x(yaw, pit), Camera.look_y(pit), Camera.look_z(yaw, pit)}))

# an edit survives its column leaving the ring and coming back
def persist_fin(r: World.World & U32) -> String:
  (w, t) = r
  "a brick in the rock at 64, 20, 64, after 130 shifts away and back: type " ++ U32.show(t) ++ " (6 is brick)"

def persist(g: Player.Game) -> String:
  Player.G{w, me} = g
  persist_fin(World.voxel(World.follow(130n, False{}, False{}, World.follow(130n, False{}, True{}, World.edit(w, 64, 64, 20, True{}, 6))), 64, 20, 64))

# the start with one sand in the bag, for the one placement
def supplied(g: Player.Game) -> Player.Game:
  Player.G{w, Player.Me{px, py, pz, yaw, pit, vy, held, edge, sel, res, clock, bag}} = g
  Player.G{w, Player.Me{px, py, pz, yaw, pit, vy, held, edge, sel, res, clock, [0n, 0n, 0n, 1n, 0n, 0n, 0n, 0n, 0n]}}

# the player over a lake east of the start, five deep, its shore 23 blocks
# ahead, along z; the eye half a block over the surface
def dunk() -> Player.Game:
  Player.G{World.load_world(World.bare(Layout.depth(), 1048779, 1048130)),
    Player.Me{64.5, (Heights.level() + 0.5 : F32), 64.5, 0.0, 0.0, 0.0, 0, 0, 0, Player.res512(), Day.morning(), Inventory.empty()}}

def main() -> IO(Unit):
  do IO<Unit>:
    IO.print("terrain at the corner: " ++ U32.show(Terrain.height(1048512, 1048512)) ++ " " ++ U32.show(Terrain.height(1048576, 1048576)) ++ " " ++ U32.show(Terrain.height(1048600, 1048530)))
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
    s0 : Player.Game <- Lib.say("dunk       ", show(dunk()))
    s1 : Player.Game <- Lib.say("sink 60    ", show(Lib.ticks(60n, s0)))
    s2 : Player.Game <- Lib.say("on the bed ", show(Lib.ticks(340n, s1)))
    s3 : Player.Game <- Lib.say("swim up 60 ", show(Lib.ticks(60n, Player.feed(Lib.one(Key{32, True{}}), s2))))
    s4 : Player.Game <- Lib.say("bob 200    ", show(Lib.ticks(140n, s3)))
    s5 : Player.Game <- Lib.say("stroke 120 ", show(Lib.ticks(120n, Player.feed(Con{Key{32, False{}}, Lib.one(Key{119, True{}})}, s4))))
    s6 : Player.Game <- Lib.say("back 600   ", show(Lib.ticks(600n, Player.feed(Con{Key{119, False{}}, Lib.one(Key{115, True{}})}, s5))))
    IO.pure(Unit, Unit{})

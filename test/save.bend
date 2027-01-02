import Base
import ./lib.bend as Lib
import ../src/world.bend as World
import ../src/player.bend as Player
import ../src/save.bend as Save

# Save and load without a window: place a brick, walk a bit, save to a
# file under build/, load it back, and print what came back: the position
# and the brick. Then a file that is not there, and one whose numbers for the
# player's place are lost or wrong: the window stays where it stood.

def spot(g: Player.Game) -> Player.Game & String:
  Player.G{World.W{ring, +meta}, +me} = g
  World.Meta{m, ox, oz, q, np, gone} = meta
  Player.Me{px, py, pz, yaw, pit, vy, held, edge, sel, res, clock, bag} = me
  (Player.G{World.W{ring, meta}, me},
   "p=(" ++ F32.show(px) ++ ", " ++ F32.show(py) ++ ", " ++ F32.show(pz) ++ ") yaw=" ++ F32.show(yaw) ++ " pit=" ++ F32.show(pit) ++ " sel=" ++ U32.show(sel) ++ " corner=" ++ U32.show(ox) ++ "," ++ U32.show(oz))

# the brick sits at world column (1048572, 1048572): local (60, 60) at
# the start, (60, 57) once the walk has moved the corner three columns
def brick_fin(me: Player.Me, +lz: U32, r: World.World & U32) -> Player.Game & String:
  (w, t) = r
  (Player.G{w, me}, "type at local (60, 25, " ++ U32.show(lz) ++ ") = " ++ U32.show(t) ++ " (6 is brick)")

def brick(g: Player.Game, +lz: U32) -> Player.Game & String:
  Player.G{w, me} = g
  brick_fin(me, lz, World.voxel(w, 60, 25, lz))

def place(g: Player.Game) -> Player.Game:
  Player.G{w, me} = g
  Player.G{World.edit(w, 60, 60, 25, True{}, 6), me}

def main() -> IO(Unit):
  do IO<Unit>:
    g0 : Player.Game <- Lib.say("start   ", spot(Lib.ticks(200n, Player.feed(Lib.one(Key{55, True{}}), Player.start()))))
    g1 : Player.Game <- Lib.say("placed  ", brick(place(g0), 60))
    g2a : Player.Game <- Lib.say("walked  ", spot(Lib.ticks(40n, Player.feed(Lib.one(Key{119, True{}}), g1))))
    g2 : Player.Game <- Lib.say("walked  ", brick(g2a, 57))
    g3 : Player.Game <- Save.save_to("build/test.save", g2)
    g4 : Player.Game <- Save.load_from("build/test.save", Player.res512())
    g5 : Player.Game <- Lib.say("loaded  ", spot(g4))
    g6 : Player.Game <- Lib.say("loaded  ", brick(g5, 57))
    g7 : Player.Game <- Save.load_from("build/no_such_file.save", Player.res512())
    g8 : Player.Game <- Lib.say("missing ", spot(g7))
    g9 : Player.Game <- Lib.say("torn    ", spot(Lib.ticks(1n, Save.parse("bendcraft 2 1048512 1048512 ? 1072600 4294967295 1000000 1000000 0 0" <> Nil{}, Player.res512()))))
    IO.pure(Unit, Unit{})

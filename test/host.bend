import Base
import ./lib.bend as Lib
import ../src/world.bend as World
import ../src/player.bend as Player
import ../src/flow.bend as Flow
import ../src/util.bend as Util
import ../src/skins.bend as Skins

# What the host pays: the world's birth, its skins, a step of the window, an edit, a step
# among many edits, and a turn of the flow with a lake falling. `make host`.

def o() -> U32: 1048512

def taken(tag: String, +n: U32, +t0: Nat, +t1: Nat, w: World.World) -> IO(World.World):
  do IO<World.World>:
    IO.print(tag ++ ": " ++ Nat.show(Nat.div(Nat.mul((t1 - t0 : Nat), 1000n), U32.to_nat(n))) ++ " us each, n " ++ U32.show(n))
    IO.pure(World.World, w)

def shifts(n: Nat, +x: Bool, +pos: Bool, w: World.World) -> World.World:
  match n:
    case 0n: w
    case 1n+m: shifts(m, x, pos, World.shift(x, pos, w))

def edits(n: Nat, +i: U32, +set: Bool, w: World.World) -> World.World:
  match n:
    case 0n: w
    case 1n+m: edits(m, (i + 1 : U32), set, World.edit(w, (4 + i % 120 : U32), (4 + i / 120 % 120 : U32), 90, set, 6))

# a lake 24 x 24 and three deep, poured in the air
def lake(n: Nat, w: World.World) -> World.World:
  match n:
    case 0n: w
    case 1n+ +k:
      +i = U32.from_nat(k)
      lake(k, World.mark_around(World.pour(w, (52 + i / 72 : U32), (100 + i % 3 : U32), (52 + i / 3 % 24 : U32), 255), (52 + i / 72 : U32), (100 + i % 3 : U32), (52 + i / 3 % 24 : U32)))

def ticks(n: Nat, +at: U32, w: World.World) -> World.World:
  match n:
    case 0n: w
    case 1n+k: ticks(k, (at + 1 : U32), Flow.tick(w, Util.on(at, 1), Flow.budget()))

def bar(tag: String, +n: U32, w: World.World, f: World.World -> World.World) -> IO(World.World):
  do IO<World.World>:
    +t0 : Nat <- IO.now()
    w2 : World.World = f(w)
    +t1 : Nat <- IO.now()
    taken(tag, n, t0, t1, w2)

def main() -> IO(Unit):
  do IO<Unit>:
    a : World.World <- bar("birth", 1, World.bare(Player.room_for(Player.res512()), o(), o()), w => World.load_world(w))
    b : World.World <- bar("birth again", 1, a, w => World.load_world(w))
    s : World.World <- bar("skins", 1, b, w => Skins.clad(w))
    c : World.World <- bar("shift x", 200, s, w => shifts(200n, True{}, True{}, w))
    d : World.World <- bar("shift z", 200, c, w => shifts(200n, False{}, True{}, w))
    e : World.World <- bar("edit", 2000, d, w => edits(2000n, 0, True{}, w))
    f : World.World <- bar("break", 2000, e, w => edits(2000n, 0, False{}, w))
    g : World.World <- bar("shift x, 2000 edits", 200, f, w => shifts(200n, True{}, True{}, w))
    h : World.World <- bar("a lake poured", 1728, g, w => lake(1728n, w))
    i : World.World <- bar("flow, a turn", 200, h, w => ticks(200n, 0, w))
    Lib.spent(i)

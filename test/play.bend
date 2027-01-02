import Base
import ./lib.bend as Lib
import ../src/day.bend as Day
import ../src/inventory.bend as Inventory
import ../src/layout.bend as Layout
import ../src/player.bend as Player
import ../src/util.bend as Util
import ../src/world.bend as World

# A player who walks, jumps and swims at random where the land hangs over
# itself: the pines of a taiga, a sea's ice, a cave. At no step is any of the
# body in a block. One who digs down where they stand comes to rest on the
# world's floor, one who falls through the ice comes out again, and one who
# walks at the world's top meets the blocks there.

# the eye at height y over the column (x, z) from the start's
def at(+x: U32, +z: U32, +y: F32, +pit: F32) -> Player.Game:
  Player.G{World.load_world(World.bare(Layout.depth(), (x + 1048512 : U32), (z + 1048512 : U32))),
    Player.Me{64.5, y, 64.5, 0.0, pit, 0.0, 0, 0, 0, Player.res512(), Day.morning(), Inventory.empty()}}

# a key is down a third of the time, 24 steps and more on end
def held(+i: U32, +seed: U32, +code: U32) -> Event:
  Key{code, U32.is_eq((Util.hash((i / 24 : U32), code, seed) % 3 : U32), 0)}

def moved(+i: U32, +seed: U32) -> List<Event>:
  [held(i, seed, 119), held(i, seed, 97), held(i, seed, 100), held(i, seed, 32),
    Look{(U32.to_f32((Util.hash((i / 40 : U32), 1, seed) % 41 : U32)) - 20.0 : F32), 0.0}]

def wall(n: Nat, +x: F32, +y: F32, +z: F32, hit: Bool, r: World.World & Bool) -> World.World & Bool:
  match n:
    case 0n:
      (w, block) = r
      (w, hit || block)
    case 1n+k:
      (w, block) = r
      wall(k, x, (y + 0.43 : F32), z, hit || block, World.wsolid(w, x, (y + 0.43 : F32), z))

def stuck_fin(+me: Player.Me, +bad: U32, r: World.World & Bool) -> Player.Game & U32:
  (w, hit) = r
  (Player.G{w, me}, (bad + Bool.pick(U32, hit, 1, 0) : U32))

# the steps with some of the body in a block: asked at five heights of it, the
# feet's as far up as the game's own
def stuck(+bad: U32, g: Player.Game) -> Player.Game & U32:
  Player.G{w, +me} = g
  Player.Me{+px, +py, +pz, yaw, pit, vy, held, edge, sel, res, clock, bag} = me
  stuck_fin(me, bad, wall(4n, px, (py - 1.54 : F32), pz, False{}, World.wsolid(w, px, (py - 1.54 : F32), pz)))

def wander(n: Nat, +i: U32, +seed: U32, r: Player.Game & U32) -> Player.Game & U32:
  match n:
    case 0n:
      r
    case 1n+k:
      (g, bad) = r
      wander(k, (i + 1 : U32), seed, stuck(bad, Player.step(Player.feed(moved(i, seed), g))))

def free(r: Player.Game & U32) -> Bool:
  (g, bad) = r
  U32.is_eq(bad, 0)

def roams(+x: U32, +z: U32, +y: F32, +seed: U32) -> Bool:
  free(wander(2000n, 0, seed, (at(x, z, y, 0.0), 0)))

# a click every ten steps
def dig(n: Nat, g: Player.Game) -> Player.Game:
  match n:
    case 0n:
      g
    case 1n+k:
      dig(k, Lib.ticks(10n, Player.feed(Lib.one(Press{0, Tool.Mouse{}, 0.0, 0.0, 0, 0, True{}}), g)))

def press(+code: U32, +down: Bool, +n: Nat, g: Player.Game) -> Player.Game:
  Lib.ticks(n, Player.feed(Lib.one(Key{code, down}), g))

# the eye's height
def stands(g: Player.Game) -> Player.Game & F32:
  Player.G{w, +me} = g
  Player.Me{px, py, pz, yaw, pit, vy, held, edge, sel, res, clock, bag} = me
  (Player.G{w, me}, py)

def risen(r: Player.Game & F32) -> F32:
  (g, y) = r
  y

# on the world's floor, and over it eight steps into a jump
def jumps(r: Player.Game & F32) -> Bool:
  (g, +y) = r
  Lib.near(y, 2.6, 0.001) && (risen(stands(press(32, True{}, 8n, g))) > 3.6 : F32)

# a hole in a frozen sea's ice under the player, who falls in, swims up with
# space held and then forward
def through_ice(g: Player.Game) -> Player.Game:
  Player.G{w, me} = g
  press(32, False{}, 200n, press(119, True{}, 300n, press(32, True{}, 200n, Player.G{World.edit(w, 64, 64, 63, False{}, 0), me})))

# a shelf two blocks under the world's top, five long, and a block at the top
# over its fourth
def shelf(n: Nat, w: World.World) -> World.World:
  match n:
    case 0n:
      World.edit(w, 64, 67, 127, True{}, 2)
    case 1n+ +k:
      shelf(k, World.edit(w, 64, (64 + U32.from_nat(k) : U32), 125, True{}, 2))

def under_the_top(g: Player.Game) -> Player.Game:
  Player.G{w, me} = g
  press(119, True{}, 200n, Player.G{shelf(5n, w), me})

def main() -> IO(Unit):
  do IO<Unit>:
    Lib.expect(roams(690, 4294967129, 84.0, 34), "2000 steps under the pines of a taiga, and the body is never in a block")
    Lib.expect(roams(642, 4294967158, 64.6, 36), "nor in and out of a frozen inlet's water")
    Lib.expect(roams(4294967294, 4294967259, 40.6, 5), "nor in a cave")
    Lib.expect(jumps(stands(dig(80n, at(4294967294, 4294967259, 40.6, (0.0 - 1.45 : F32))))),
      "a player who digs down comes to the world's floor, which does not break, and jumps from it")
    Lib.expect(Lib.near(risen(stands(through_ice(at(1196, 4294966420, 65.6, 0.0)))), 65.6, 0.001),
      "nor is a hole in a frozen sea's ice, a block over the water, a trap: a swimmer comes out on it")
    Lib.expect(Lib.near(risen(stands(under_the_top(at(0, 0, 127.6, 0.0)))), 127.6, 0.001),
      "a block at the world's top height stops the head that walks into it, as any does")

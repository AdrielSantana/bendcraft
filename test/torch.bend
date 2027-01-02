import Base
import ../src/walk.bend as Walk
import ./lib.bend as Lib
import ../src/inventory.bend as Inventory
import ../src/player.bend as Player
import ../src/world.bend as World
import ../src/layout.bend as Layout
import ../src/save.bend as Save
import ../src/torch.bend as Torch
import ../src/util.bend as Util

# stone at (64, 9, 65) with a torch on it, and stone two cells behind
def lit() -> World.World:
  World.edit(World.edit(World.edit(Lib.empty(0), 64, 65, 9, True{}, 2), 64, 65, 10, True{}, 9), 64, 67, 10, True{}, 2)

def plane(w: World.World) -> U32:
  World.W{ring, meta} = w
  Lib.word(Array.get(U32, ring, Layout.leaf_at(World.sec_at(0, 64, 0, 65))))

# what a walk from (x, 10.3, 63.5) along z meets: its code and distance
def walked_fin(r: Array<U32> & Walk.Ray) -> U32 & F32:
  (ring, ray) = r
  Walk.Ray{code, t, rim, rim_end, tr} = ray
  (code, t)

def walked_in(+x: F32, w: World.World) -> U32 & F32:
  World.W{ring, meta} = w
  walked_fin(Walk.walk_from(~False{}, ~False{}, ~False{}, 60n, ring, 0, 0, 0, Util.Line{x, 10.3, 63.5, 0.0, 0.0, 1.0}, 0.0))

def walked(+x: F32) -> U32 & F32:
  walked_in(x, lit())

def met(r: U32 & F32) -> Bool:
  (+code, +t) = r
  Walk.torch_met(code) && U32.is_eq(Walk.side_met(code), 3) && F32.is_eq(t, 1.9375)

def passed(r: U32 & F32) -> Bool:
  (+code, +t) = r
  Bool.not(Walk.torch_met(code)) && U32.is_eq(Walk.side_met(code), 3) && F32.is_eq(t, 3.5)

# the player at (64.5, 10.5, 64.5) looking along z at the sand two cells
# on, stone under the cell before it
def fixture(+sel: U32) -> Player.Game:
  Player.G{World.edit(World.edit(Lib.empty(0), 64, 66, 10, True{}, 3), 64, 65, 9, True{}, 2),
    Player.Me{64.5, 10.5, 64.5, 0.0, 0.0, 0.0, 0, 0, sel, Player.res512(), 786432, Inventory.empty()}}

def cell(g: Player.Game, +x: U32, +y: U32, +z: U32) -> U32:
  Lib.cell(World.voxel(Lib.world(g), x, y, z))

def spent(g: Player.Game) -> Bool:
  Player.G{w, Player.Me{px, py, pz, yaw, pit, vy, held, edge, sel, res, clock, +bag}} = g
  Bool.not(Nat.is_eq(Inventory.count(bag, 2n), 0n) && Nat.is_eq(Inventory.count(bag, 3n), 0n))

def main() -> IO(Unit):
  do IO<Unit>:
    Lib.expect(U32.is_eq(Lib.cell(World.voxel(lit(), 64, 10, 65)), 9) && Bool.not(Lib.solid(World.wsolid(lit(), 64.5, 10.5, 65.5)))
      && U32.is_eq(plane(lit()), 1024), "a torch stands in its cell, not solid, on the leaf plane")
    Lib.expect(U32.is_eq(Lib.cell(World.voxel(World.edit(lit(), 64, 65, 9, False{}, 0), 64, 10, 65)), 0)
      && U32.is_eq(plane(World.edit(lit(), 64, 65, 9, False{}, 0)), 0), "the block under a torch broken takes it")
    Lib.expect(U32.is_eq(Lib.cell(World.voxel(World.pour(lit(), 64, 10, 65, 255), 64, 10, 65)), 8)
      && U32.is_eq(Lib.cell(World.voxel(World.pour(World.pour(lit(), 64, 10, 65, 255), 64, 10, 65, 0), 64, 10, 65)), 0)
      && U32.is_eq(plane(World.pour(lit(), 64, 10, 65, 255)), 0), "water puts a torch out, and it does not come back when the water goes")
    Lib.expect(met(walked(64.5)), "a walk at the stick meets it at its side, inside the torch's cell, marked a torch's")
    Lib.expect(passed(walked(64.2)) && passed(walked(64.8)), "a walk beside the stick goes through the torch's cell to the stone behind")
    Lib.expect(U32.is_eq(cell(Lib.press(108, fixture(9)), 64, 10, 65), 9) && Bool.not(spent(Lib.press(108, fixture(9)))),
      "the torch in hand stands one on the block under the cell before the face, for nothing")
    Lib.expect(U32.is_eq(cell(Lib.press(108, fixture(9)), 64, 10, 64), 0)
      && U32.is_eq(cell(Lib.press(108, Player.G{World.edit(Lib.empty(0), 64, 66, 10, True{}, 3), Player.Me{64.5, 10.5, 64.5, 0.0, 0.0, 0.0, 0, 0, 9, Player.res512(), 786432, Inventory.empty()}}), 64, 10, 65), 0),
      "no torch stands on air")
    Lib.expect(U32.is_eq(cell(Lib.press(106, Lib.press(108, fixture(9))), 64, 10, 65), 0) && U32.is_eq(cell(Lib.press(106, Lib.press(108, fixture(9))), 64, 10, 66), 3)
      && Bool.not(spent(Lib.press(106, Lib.press(108, fixture(9))))), "a click on the torch takes it, not the sand behind, and gives nothing")
    Lib.expect(U32.is_eq(cell(Lib.restored(Save.text(Lib.press(108, fixture(9)))), 64, 10, 65), 9), "a torch saves and loads")
    Lib.expect((Torch.look(1.0, 64.5, 10.55, 65.4375, 0.0, 0.0, 1.0) > Torch.look(1.0, 64.5, 10.1, 65.4375, 0.0, 0.0, 1.0) : U32)
      && U32.is_ne(Torch.look(1.0, 64.45, 10.1, 65.4375, 0.0, 0.0, 1.0), Torch.look(1.0, 64.55, 10.1, 65.4375, 0.0, 0.0, 1.0)),
      "a torch's flame is brighter than the stick's foot, whose two texels differ")
    Lib.expect((Torch.burning(200, 0.0) > Torch.burning(700, 0.0) + 0.1 : F32) && (Torch.burning(200, 0.0) > Torch.burning(200, 16.0) + 0.1 : F32)
      && Lib.near(Torch.burning(200, 1.0), Torch.burning(200, 0.0), 0.06) && Lib.near(Torch.burning(0, 256.0), Torch.burning(0, 0.0), 0.06),
      "a placed torch's light flickers, not together with one apart, and steps nowhere on the ground")

import Base
import ../src/skins.bend as Skins
import ../src/world.bend as World
import ../src/player.bend as Player
import ../src/inventory.bend as Inventory
import ../src/terrain.bend as Terrain
import ../src/heights.bend as Heights
import ../src/looks.bend as Looks
import ../src/torch.bend as Torch
import ../src/util.bend as Util
import ../src/frame.bend as Frame
import ../src/save.bend as Save
import ./lib.bend as Lib
import ./profile.bend as Profile

# Any place of the world, drawn or timed; test/tour.py knows the places and
# writes these words:
#   tour W H shots PREFIX PLACE...    a picture a place, PREFIX<name>.tree
#   tour W H time SKIP N PLACE...     microseconds a frame, the camera turning,
#                                     N timed after SKIP, and the last one's hash
#   tour W H profile _ PLACE...       what each look costs there (test/profile.bend)
# A place is ten words: its name; X and Z, 4096 at the start; UP, tenths of a
# block over its ground, or from 10000 on over the world's floor; the yaw and
# the pitch in hundredths, 150 level and less looks down; the clock; WITH,
# what the place holds more (with); and the bits of the looks turned off, of
# the scene's and of the base's.

def num(s: String) -> U32: Save.num(s)

# ---------- a place ----------

# five torches on the ground before the eye
def lamps(n: Nat, w: World.World, +x: U32, +z: U32) -> World.World:
  match n:
    case 0n: w
    case 1n+ +k:
      +lx = (58 + 3 * U32.from_nat(k) : U32)
      +lz = (69 + 5 * (U32.from_nat(k) % 2) : U32)
      lamps(k, World.edit(w, lx, lz, Terrain.height((x + lx - 64 : U32), (z + lz - 64 : U32)), True{}, 9), x, z)

# a pool of 8 x 8 cells sunk in the ground before the eye, two deep: its
# top cells a stair of amounts, an eighth more a row
def sunk(n: Nat, w: World.World, +lx: U32, +lz: U32, +y: U32) -> World.World:
  match n:
    case 0n: w
    case 1n+ +k: sunk(k, World.edit(w, lx, lz, (y + 5 - U32.from_nat(k) : U32), False{}, 0), lx, lz, y)

def pool(n: Nat, w: World.World, +y: U32) -> World.World:
  match n:
    case 0n: w
    case 1n+ +k:
      +i = U32.from_nat(k)
      +lx = (60 + i / 8 : U32)
      +lz = (67 + i % 8 : U32)
      pool(k, World.pour(World.pour(sunk(8n, w, lx, lz, y), lx, (y - 2 : U32), lz, 255), lx, (y - 1 : U32), lz, U32.min(((i % 8 + 1) * 32 : U32), 255)), y)

# every solid type two blocks by two in a wall at a height where nothing else
# is, seven side by side over seven, and a floor before it of the lower ones
def yard(n: Nat, w: World.World) -> World.World:
  match n:
    case 0n: w
    case 1n+ +k:
      +i = (U32.from_nat(k) / 9 : U32)
      +j = (U32.from_nat(k) % 9 : U32)
      +t = (i / 2 + Bool.pick(U32, (j < 4 : U32), (j / 2 * 7 : U32), 0) : U32)
      yard(k, World.edit(w, (57 + i : U32), Bool.pick(U32, (j < 4 : U32), 70, (61 + j : U32)), Bool.pick(U32, (j < 4 : U32), (110 + j : U32), 109), True{}, Bool.pick(U32, (t < 8 : U32), t, (t + 2 : U32))))

def built(on: Bool, w: World.World) -> World.World:
  match on:
    case False{}: w
    case True{}: yard(126n, w)

def holding(pooled: Bool, w: World.World, +x: U32, +z: U32) -> World.World:
  match pooled:
    case False{}: w
    case True{}: pool(64n, w, Terrain.height(x, z))

# what the place holds more: 1 the torch in the hand, 2 five torches on the
# ground, 4 the pool, 8 the yard
def with(lit: Bool, +pooled: Bool, w: World.World, +x: U32, +z: U32) -> World.World:
  match lit:
    case False{}: holding(pooled, w, x, z)
    case True{}: holding(pooled, lamps(5n, w, x, z), x, z)

def eye(+x: U32, +z: U32, +up: U32) -> F32:
  F32.min(Bool.pick(F32, (up >= 10000 : U32), (U32.to_f32((up - 10000 : U32)) / 10.0 : F32), (U32.to_f32(Terrain.height(x, z)) + U32.to_f32(up) / 10.0 : F32)),
    (Heights.roof() - 0.6 : F32))

def at(+res: U32, +x: U32, +z: U32, +up: U32, +yaw: U32, +pit: U32, +clock: U32, +extra: U32) -> Player.Game:
  Player.G{built(Util.on(extra, 8), with(Util.on(extra, 2), Util.on(extra, 4), Skins.clad(World.load_world(World.bare(Player.room_for(res), (x - 64 : U32), (z - 64 : U32)))), x, z)),
    Player.Me{64.5, eye(x, z, up), 64.5, (U32.to_f32(yaw) / 100.0 : F32), (U32.to_f32(pit) / 100.0 - 1.5 : F32), 0.0, 0, 0,
      Bool.pick(U32, Util.on(extra, 1), Torch.slot(), 0), res, clock, Inventory.empty()}}

def frame(+off: U32, +more: U32, old: Image, g: Player.Game) -> Player.Game & Image:
  Frame.view_more(old, g, (Looks.all() .&. U32.not(off) : U32), (Looks.all_base() .&. U32.not(more) : U32))

# ---------- drawn ----------

def tree(img: Image) -> String:
  match img:
    case Pix{c}:
      "P " ++ U32.show(c) ++ "\n"
    case Qua{tl, tr, bl, br}:
      "Q\n" ++ tree(tl) ++ tree(tr) ++ tree(bl) ++ tree(br)

def written(g: Player.Game, r: File & Result<&1, &1, U32 & String, Unit>) -> IO(Player.Game):
  (f, result) = r
  do IO<Player.Game>:
    IO.try(Unit, IO.pure(Result<&1, &1, U32 & String, Unit>, result))
    File.close(f)
    IO.pure(Player.Game, g)

def save(path: String, r: Player.Game & Image) -> IO(Player.Game):
  (g, img) = r
  do IO<Player.Game>:
    f : File <- IO.try(File, File.open(path, "w"))
    result : File & Result<&1, &1, U32 & String, Unit> <- File.write(f, tree(img))
    written(g, result)

# ---------- timed ----------

law frames:
  for n: Nat
  for +all: Nat
  for +off: U32
  for +more: U32
  for +ms: Nat
  for old: Image
  for g: Player.Game
  IO(Player.Game)

@unsafe
def frames_fin(+n: Nat, +all: Nat, +off: U32, +more: U32, +ms: Nat, +t0: Nat, +t1: Nat, r: Player.Game & Image) -> IO(Player.Game):
  (g, img) = r
  frames(n, all, off, more, Bool.pick(Nat, (n < all : Nat), (ms + (t1 - t0 : Nat) : Nat), 0n), img, Lib.turned(16, g))

@unsafe
def frames(n, all, off, more, ms, old, g):
  match n:
    case 0n:
      do IO<Player.Game>:
        IO.print("us " ++ Nat.show(Nat.div(Nat.mul(ms, 1000n), all)) ++ " hash " ++ U32.show(Lib.hash(12n, old)))
        IO.pure(Player.Game, g)
    case 1n+m:
      do IO<Player.Game>:
        +t0 : Nat <- IO.now()
        r : Player.Game & Image = frame(off, more, old, g)
        +t1 : Nat <- IO.now()
        frames_fin(m, all, off, more, ms, t0, t1, r)

# ---------- the words ----------

# what a place is for: drawn to a file, n frames timed after skip, or its
# looks turned off one by one
type Task is Data:
  Shot{to: String}
  Time{skip: Nat, n: Nat}
  Cost{}

def done(task: Task, +name: String, +res: U32, +off: U32, +more: U32, g: Player.Game) -> IO(Player.Game):
  match task:
    case Shot{to}: save((to ++ name ++ ".tree"), frame(off, more, Pix{0}, g))
    case Time{skip, +n}:
      do IO<Player.Game>:
        IO.write("view " ++ name ++ " ")
        frames((skip + n : Nat), n, off, more, 0n, Pix{0}, g)
    case Cost{}: Profile.profiled(name, res, g)

def places(n: Nat, +task: Task, +res: U32, xs: List<String>) -> IO(Unit):
  match n:
    case 0n: IO.pure(Unit, Unit{})
    case 1n+k:
      match xs:
        case Con{name, Con{x, Con{z, Con{up, Con{yaw, Con{pit, Con{clock, Con{extra, Con{off, Con{more, rest}}}}}}}}}}:
          do IO<Unit>:
            g : Player.Game <- done(task, name, res, num(off), num(more), at(res, (num(x) + 1044480 : U32), (num(z) + 1044480 : U32), num(up), num(yaw), num(pit), num(clock), num(extra)))
            Lib.spent(Lib.world(g))
            places(k, task, res, rest)
        case r: IO.pure(Unit, Unit{})

def usage() -> IO(Unit): IO.print("tour W H shots PREFIX PLACE... | time SKIP N PLACE... | profile _ PLACE...")

def timed(+res: U32, +skip: Nat, rest: List<String>) -> IO(Unit):
  match rest:
    case Con{n, xs}: places(99n, Time{skip, U32.to_nat(num(n))}, res, xs)
    case r: usage()

def asked(time: Bool, +cost: Bool, +res: U32, +to: String, xs: List<String>) -> IO(Unit):
  match time:
    case True{}: timed(res, U32.to_nat(num(to)), xs)
    case False{}: places(99n, Bool.pick(Task, cost, Cost{}, Shot{to}), res, xs)

def words(xs: List<String>) -> IO(Unit):
  match xs:
    case Con{p, Con{w, Con{h, Con{+what, Con{to, rest}}}}}: asked(String.eq(what, "time"), String.eq(what, "profile"), Player.res_of(num(w), num(h)), to, rest)
    case r: usage()

def main() -> IO(Unit):
  do IO<Unit>:
    xs : List<String> <- IO.args()
    words(xs)

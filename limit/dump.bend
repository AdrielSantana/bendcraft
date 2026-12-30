import Base
import ../src/world.bend as World
import ../src/render.bend as Render
import ../src/player.bend as Player
import ../src/save.bend as Save
import ../test/limit.bend as Limit

# What the port by hand renders, as the game would: for each of the bench's
# eight views the world's array (PREFIX<view>.world, 2^20 words, little
# end first) and the cameras of its first N frames, the camera turning, as
# printed lines: view, name, frame, then Render.Cam's seventeen words in
# order, the floats as their bits.
#   dump PREFIX W H N

def spelled(+x: U32, rest: List<&2, U32>) -> List<&2, U32>:
  Con{(x % 256 : U32), Con{(x / 256 % 256 : U32), Con{(x / 65536 % 256 : U32), Con{(x / 16777216 : U32), rest}}}}

def words(n: Nat, +at: U32, acc: List<&2, U32>, r: Array<U32> & U32) -> Array<U32> & List<&2, U32>:
  match n:
    case 0n:
      (w, x) = r
      (w, spelled(x, acc))
    case 1n+k:
      (w, x) = r
      words(k, (at - 1 : U32), spelled(x, acc), Array.get(U32, w, (at - 1 : U32)))

def chunk(w: Array<U32>, +from: U32) -> Array<U32> & List<&2, U32>:
  words(4095n, (from + 4095 : U32), Nil{}, Array.get(U32, w, (from + 4095 : U32)))

law chunks:
  for n: Nat
  for +from: U32
  for f: File
  for w: Array<U32>
  IO(Array<U32>)

@unsafe
def next(n: Nat, +from: U32, w: Array<U32>, r: File & Result<&1, &1, U32 & String, Unit>) -> IO(Array<U32>):
  (f, result) = r
  do IO<Array<U32>>:
    IO.try(Unit, IO.pure(Result<&1, &1, U32 & String, Unit>, result))
    chunks(n, (from + 4096 : U32), f, w)

@unsafe
def chunk_out(n: Nat, +from: U32, f: File, r: Array<U32> & List<&2, U32>) -> IO(Array<U32>):
  (w, bytes) = r
  do IO<Array<U32>>:
    done : File & Result<&1, &1, U32 & String, Unit> <- File.write_bytes(f, bytes)
    next(n, from, w, done)

@unsafe
def chunks(n, from, f, w):
  match n:
    case 0n:
      do IO<Array<U32>>:
        File.close(f)
        IO.pure(Array<U32>, w)
    case 1n+k:
      chunk_out(k, from, f, chunk(w, from))

def real(x: F32) -> String: U32.show(F32.bits(x)) ++ " "

def word(x: U32) -> String: U32.show(x) ++ " "

def spelt(cam: Render.Cam) -> String:
  Render.Cam{px, py, pz, yaw, pit, base, far, fl, rw, rh, lx, ly, lz, clock, weather, wet, seen} = cam
  real(px) ++ real(py) ++ real(pz) ++ real(yaw) ++ real(pit) ++ word(base) ++ word(far) ++ word(fl) ++ word(rw) ++ word(rh)
    ++ real(lx) ++ real(ly) ++ real(lz) ++ word(clock) ++ real(weather) ++ real(wet) ++ real(seen)

def camera_line(+i: U32, +k: U32, meta: World.Meta, r: Array<U32> & Render.Cam) -> World.World & String:
  (ring, cam) = r
  (World.W{ring, meta}, "cam " ++ Limit.name(i) ++ " " ++ U32.show(k) ++ " " ++ spelt(cam))

# the camera Frame.view_w makes of the world, and the world back
def camera_of(+i: U32, +k: U32, +px: F32, +py: F32, +pz: F32, +yaw: F32, +pit: F32, +sel: U32, +res: U32, +clock: U32, w: World.World) -> World.World & String:
  World.W{ring, +meta} = w
  World.Meta{m, ox, oz, q, +np, gone} = meta
  camera_line(i, k, meta, Render.sighted(ring, Render.camera(px, py, pz, yaw, pit, World.base(meta), World.far_cam(meta),
    Render.with_partial(Render.looks_base(), (np > 0 : U32)), sel, Render.looks(), (res / 65536 : U32), (res % 65536 : U32), clock)))

def restored(px: F32, py: F32, pz: F32, yaw: F32, pit: F32, vy: F32, held: U32, edge: U32, sel: U32, res: U32, clock: U32, bag: List<&2, Nat>,
             r: World.World & String) -> Player.Game & String:
  (w, s) = r
  (Player.G{w, px, py, pz, yaw, pit, vy, held, edge, sel, res, clock, bag}, s)

def camera_line_of(+i: U32, +k: U32, g: Player.Game) -> Player.Game & String:
  Player.G{w, +px, +py, +pz, +yaw, +pit, vy, held, edge, +sel, +res, +clock, bag} = g
  restored(px, py, pz, yaw, pit, vy, held, edge, sel, res, clock, bag, camera_of(i, k, px, py, pz, yaw, pit, sel, res, clock, w))

def cameras_fin(r: Player.Game & String) -> IO(Player.Game):
  (g, s) = r
  do IO<Player.Game>:
    IO.print(s)
    IO.pure(Player.Game, Limit.turn(g))

def cameras(n: Nat, +i: U32, +k: U32, g: Player.Game) -> IO(Player.Game):
  match n:
    case 0n:
      IO.pure(Player.Game, g)
    case 1n+m:
      do IO<Player.Game>:
        h : Player.Game <- cameras_fin(camera_line_of(i, k, g))
        cameras(m, i, (k + 1 : U32), h)

def world_out(+to: String, +i: U32, g: Player.Game) -> IO(Unit):
  Player.G{w, px, py, pz, yaw, pit, vy, held, edge, sel, res, clock, bag} = g
  World.W{ring, meta} = w
  do IO<Unit>:
    f : File <- IO.try(File, File.open((to ++ Limit.name(i) ++ ".world"), "w"))
    done : Array<U32> <- chunks(256n, 0, f, ring)
    IO.pure(Unit, Unit{})

def views(n: Nat, +i: U32, +to: String, +w: U32, +h: U32, +frames: U32) -> IO(Unit):
  match n:
    case 0n: IO.pure(Unit, Unit{})
    case 1n+m:
      do IO<Unit>:
        g : Player.Game <- cameras(U32.to_nat(frames), i, 0, Limit.view(i, Player.start_at(Player.res_of(w, h))))
        world_out(to, i, g)
        views(m, (i + 1 : U32), to, w, h, frames)

def asked(xs: List<String>) -> IO(Unit):
  match xs:
    case Con{p, Con{to, Con{w, Con{h, Con{n, rest}}}}}: views(8n, 0, to, Save.num(w), Save.num(h), Save.num(n))
    case r: IO.print("dump PREFIX W H N")

def main() -> IO(Unit):
  do IO<Unit>:
    xs : List<String> <- IO.args()
    asked(xs)

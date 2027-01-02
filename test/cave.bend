import Base
import ./lib.bend as Lib
import ../src/camera.bend as Camera
import ../src/dark.bend as Dark
import ../src/layout.bend as Layout
import ../src/looks.bend as Looks
import ../src/render.bend as Render
import ../src/util.bend as Util
import ../src/walk.bend as Walk
import ../src/wet.bend as Wet
import ../src/world.bend as World

# What the render makes of a cave by day, windowless: a hill of stone 96 tall
# and 48 wide with a hall in it from the world's floor up, which opens at its
# east side or not, and a pool in the hall. `bend test/cave.bend`.

# a section of stone but for the bits of a mask
def stone(+open: U32) -> World.Col:
  World.col6(U32.not(open), 572662306, 572662306, 572662306, 572662306, 0)

def dug(+hall: Bool, +bits: U32) -> World.Col: stone(Bool.pick(U32, hall, bits, 0))

def put(w: World.World, +x: U32, +y: U32, +z: U32, +c: World.Col) -> World.World:
  World.W{ring, +meta} = w
  World.Meta{m, ox, oz, q, +np, gone} = meta
  World.put_fin(meta, World.put_col(ring, World.sec_at(0, x, y, z), c, np))

# the columns of the hill, its hall 20 tall and 20 long, out to the side x1
def hill(n: Nat, +x1: U32, w: World.World) -> World.World:
  match n:
    case 0n:
      w
    case 1n+ +k:
      +i = U32.from_nat(k)
      +x = (40 + i / 48 : U32)
      +z = (40 + i % 48 : U32)
      hill(k, x1, put(put(put(w, x, 0, z, dug((x >= 54 : U32) && (x < x1 : U32) && (z >= 54 : U32) && (z < 74 : U32), 1048575)), x, 32, z, stone(0)), x, 64, z, stone(0)))

# a world of put sections as its birth leaves it: the columns' tops, the
# squares' crests and the lights
def roofed(w: World.World, +x: U32, +z: U32) -> World.World: World.on_ring(~World.crown, w, x, z)

def lit(w: World.World) -> World.World:
  World.relight(Util.lines(~World.World, ~World.crested, 16n, 16n, Util.lines(~World.World, ~roofed, 128n, 128n, w, 0, 0, 1), 0, 0, 8), 0, 128, 0, 128)

def closed() -> World.World: lit(hill(2304n, 74, World.bare(Layout.depth(), 0, 0)))

def open() -> World.World: lit(hill(2304n, 88, World.bare(Layout.depth(), 0, 0)))

# the hall with its floor two blocks up, the upper of them water
def pool(n: Nat, w: World.World) -> World.World:
  match n:
    case 0n:
      w
    case 1n+ +k:
      +i = U32.from_nat(k)
      pool(k, put(w, (54 + i / 20 : U32), 0, (54 + i % 20 : U32), World.col6(4293918721, 572662306, 572662306, 572662306, 572662306, 2)))

def shown(r: Array<U32> & U32) -> U32:
  (w, +c) = r
  (c / 65536 + c / 256 % 256 + c % 256 : U32)

def scene(+fl: U32) -> Camera.Scene:
  Camera.Scene{fl, Looks.all_base(), 0, Wet.now(0), 0.48, 0.8, 0.36}

# how bright what the eye sees by day along d from (x, y, 64.5) in the hall is,
# its three channels' sum
def sees(+fl: U32, w: World.World, +x: F32, +y: F32, +dx: F32, +dy: F32, +dz: F32) -> U32:
  World.W{ring, meta} = w
  shown(Render.shoot(ring, scene(fl), Util.Line{x, y, 64.5, dx, dy, dz}, Util.rgb(130, 170, 235), 0))

def plain() -> U32: (Looks.all() .&. U32.not((Looks.texture() .|. Looks.fog() .|. Looks.height_fog() : U32)) : U32)

def shut(r: Array<U32> & Bool) -> Bool:
  (w, s) = r
  s

# whether the sun is hid from the floor at x, by its way and by a glance of
# as many cells
def way(w: World.World, +x: F32) -> Bool:
  World.W{ring, meta} = w
  shut(Walk.way(23.0, 0, Util.Line{x, 0.01, 64.5, 0.48, 0.8, 0.36}, 0, 0, World.level_at(ring, Layout.dark(), 0, x, 0.0, 64.5)))

def glance(w: World.World, +x: F32) -> Bool:
  World.W{ring, meta} = w
  shut(Walk.run_glance(23.0, ring, 0, Util.Line{x, 0.01, 64.5, 0.48, 0.8, 0.36}, 0, 0))

def main() -> IO(Unit):
  do IO<Unit>:
    Lib.expect(way(open(), 74.5) && Bool.not(glance(open(), 74.5)) && Bool.not(way(open(), 80.5)),
      "no sun comes in under a roof higher than a glance goes, and it lights the floor by the mouth")
    Lib.expect((sees(plain(), open(), 82.5, 1.5, 0.0, (0.0 - 0.14 : F32), (0.0 - 0.99 : F32)) <= sees(plain(), open(), 82.5, 1.5, 0.0, 0.0, (0.0 - 1.0 : F32)) : U32),
      "the foot of a wall on the world's floor is no brighter than the wall")
    Lib.expect((sees(Looks.all(), pool(400n, closed()), 64.5, 3.5, 0.9, (0.0 - 0.3 : F32), 0.3) < 60 : U32) && (sees(Looks.all(), pool(400n, closed()), 64.5, 3.5, 0.5, (0.0 - 0.8 : F32), 0.3) < 60 : U32)
      && (sees(Looks.all(), pool(400n, closed()), 64.5, 1.7, 0.3, 0.9, 0.3) < 60 : U32),
      "a pool in a closed cave mirrors no sky and is black by day, from over it and from under")
    Lib.expect(F32.is_eq(Dark.haze(1.0, 0.0), 1.0) && (Dark.haze(Dark.share(15.0), Dark.before(1.0, 47.0)) > 0.6 : F32)
      && (Dark.haze(Dark.share(15.0), Dark.before(Dark.share(15.0), 47.0)) < 0.11 : F32) && (Dark.haze(Dark.share(15.0), Dark.before(1.0, 12.0)) < 0.07 : F32),
      "the mist lies before a cave's mouth seen from afar by day, and not in a cave seen from within it or from its mouth")

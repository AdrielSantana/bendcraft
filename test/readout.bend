import Base
import ../src/inventory.bend as Inventory
import ../src/hud.bend as Hud
import ./lib.bend as Lib

# The HUD's image, windowless: with "16.4 MS  60 FPS" asked for, its top
# left corner printed a character a pixel: # a lit dot, . the box, a blank
# where the scene shows. `bend test/readout.bend`.

def look(img: Image, top: Bool, left: Bool, +h: U32, +x: U32, +y: U32) -> U32:
  match img:
    case Pix{c}:
      c
    case Qua{tl, tr, bl, br}:
      match top:
        case True{}:
          match left:
            case True{}:
              look(tl, (y < (h / 2) : U32), (x < (h / 2) : U32), (h / 2 : U32), x, y)
            case False{}:
              look(tr, (y < (h / 2) : U32), ((x - h) < (h / 2) : U32), (h / 2 : U32), (x - h : U32), y)
        case False{}:
          match left:
            case True{}:
              look(bl, ((y - h) < (h / 2) : U32), (x < (h / 2) : U32), (h / 2 : U32), x, (y - h : U32))
            case False{}:
              look(br, ((y - h) < (h / 2) : U32), ((x - h) < (h / 2) : U32), (h / 2 : U32), (x - h : U32), (y - h : U32))

def mark(+c: U32) -> String:
  Bool.pick(String, U32.is_eq(c, Hud.ink(16777215)), "#", Bool.pick(String, U32.is_eq(c, Hud.ink(1052696)), ".", " "))

def row(n: Nat, +img: Image, +x: U32, +y: U32) -> String:
  match n:
    case 0n:
      ""
    case 1n+m:
      mark(look(img, (y < 256 : U32), (x < 256 : U32), 256, x, y)) ++ row(m, img, (x + 1 : U32), y)

def rows(n: Nat, +img: Image, +y: U32) -> IO(Unit):
  match n:
    case 0n:
      IO.pure(Unit, Unit{})
    case 1n+m:
      do IO<Unit>:
        IO.print(row(130n, img, 0, y))
        rows(m, img, (y + 1 : U32))

# a HUD with everything on: the torch chosen and in the hand, counts, the
# readout
def full(w: U32, h: U32) -> Hud.Hud:
  Hud.Hud{w, h, 9, Inventory.Shown{1234567, 7654321, 42, 99}, Hud.stat_of(164, 60), 2}

# how many of n pixels spread over the HUD of 735 x 462 are solid, or a
# number past them all if its tree and Hud.colour part at one
def solid(n: Nat, +img: Image, +i: U32, +sum: U32) -> U32:
  match n:
    case 0n:
      sum
    case 1n+m:
      +x = (i * 37 % 735 : U32)
      +y = (i * 13 % 462 : U32)
      +c = look(img, (y < 512 : U32), (x < 512 : U32), 512, x, y)
      solid(m, img, (i + 1 : U32), (sum + Bool.pick(U32, U32.is_eq(c, Hud.ink(Hud.colour(full(735, 462), x, y))), Bool.pick(U32, (c > 0 : U32), 1, 0), 1000000) : U32))

def between(+n: U32, low: U32, high: U32) -> Bool:
  (n > low : U32) && (n < high : U32)

def packing_ok(ok: Bool) -> IO(Unit):
  match ok:
    case True{}: IO.pure(Unit, Unit{})
    case False{}: IO.die(Unit, 1, "readout packing changed a number")

def packing(n: Nat, +fps: U32) -> IO(Unit):
  match n:
    case 0n: IO.pure(Unit, Unit{})
    case 1n+m:
      do IO<Unit>:
        +stat : U32 = Hud.stat_of(5000, fps)
        packing_ok(U32.is_eq(Hud.stat_ms(stat), 999) && U32.is_eq(Hud.stat_fps(stat), U32.min(fps, 255)))
        packing(m, (fps + 1 : U32))

def main() -> IO(Unit):
  do IO<Unit>:
    packing(257n, 0)
    rows(19n, Hud.image(full(512, 512)), 0)
    Lib.expect(between(solid(16170n, Hud.image(full(735, 462)), 0, 0), 300, 16170), "the HUD's tree leaves no part of it out")

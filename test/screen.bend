import Base
import ../src/camera.bend as Camera
import ./lib.bend as Lib
import ../src/screen.bend as Screen
import ../src/frame.bend as Frame
import ../src/player.bend as Player
import ../src/layout.bend as Layout

# The screen, windowless: whatever the render's size, the image shows every
# pixel its lane drew at the pixel's own place. `bend test/screen.bend`.

# a pixel whose colour is its place
def named(+cam: Camera.Cam, +g: Screen.Grid, +x: U32, +y: U32, w: Array<U32>) -> Array<U32> & U32:
  (w, (y * 4096 + x + 1 : U32))

# a frame of them over the image old, with neither haze nor rain
def framed(+rw: U32, +rh: U32, old: Image) -> Array<U32> & Image:
  Frame.cast(~named, Camera.camera(0.0, 0.0, 0.0, 0.0, 0.0, 0, 0, 0, 0, 0, rw, rh, 0), old, Player.ring_for(Player.res_of(rw, rh)))

# the names of the image's square of side 2h at (x, y) that lie elsewhere,
# of the pixels inside the render
def lost(n: Nat, img: Image, +rw: U32, +rh: U32, +h: U32, +x: U32, +y: U32) -> U32:
  match n:
    case 0n:
      match img:
        case Pix{c}:
          Bool.pick(U32, (x < rw : U32) && (y < rh : U32) && U32.is_ne(c, (y * 4096 + x + 1 : U32)), 1, 0)
        case Qua{a, b, c, d}:
          1
    case 1n++m:
      match img:
        case Pix{c}:
          Bool.pick(U32, (x < rw : U32) && (y < rh : U32), 1, 0)
        case Qua{a, b, c, d}:
          +half = (h / 2 : U32)
          (lost(m, a, rw, rh, half, x, y) + lost(m, b, rw, rh, half, (x + h : U32), y)
            + lost(m, c, rw, rh, half, x, (y + h : U32)) + lost(m, d, rw, rh, half, (x + h : U32), (y + h : U32)) : U32)

def shown(+rw: U32, +rh: U32, r: Array<U32> & Image) -> Bool:
  (w, img) = r
  +d = Frame.depth(rw, rh)
  U32.is_eq(lost((d + 3n : Nat), img, rw, rh, U32.shln(4, d), 0, 0), 0)

def image(r: Array<U32> & Image) -> Image:
  (w, img) = r
  img

def whole(+rw: U32, +rh: U32) -> Bool:
  shown(rw, rh, framed(rw, rh, Pix{0}))

# a pixel that counts how often it was drawn
def counted(r: Array<U32> & U32) -> Array<U32> & U32:
  (w, c) = r
  (w, (c + 1 : U32))

def count_px(+cam: Camera.Cam, +g: Screen.Grid, +x: U32, +y: U32, w: Array<U32>) -> Array<U32> & U32:
  counted(Array.get(U32, w, Screen.place(g, x, y)))

def draw_lanes(n: Nat, +cam: Camera.Cam, +g: Screen.Grid, +i: U32, w: Array<U32>) -> Array<U32>:
  match n:
    case 0n: w
    case 1n+m: draw_lanes(m, cam, g, (i + 128 : U32), Screen.lane(~count_px, cam, g, w, i))

def all_once(n: Nat, +at: U32, ok: Bool, r: Array<U32> & U32) -> Bool:
  match n:
    case 0n:
      (w, c) = r
      ok
    case 1n+m:
      (w, c) = r
      all_once(m, (at + 1 : U32), ok && U32.is_eq(c, 8), Array.get(U32, w, (at + 1 : U32)))

# two SIMD groups draw every word of 13 blocks by 7 once, over sevens
def drawn_once(+cam: Camera.Cam) -> Bool:
  +g = Screen.pixels(99, 26)
  +at = Screen.place(g, 0, 0)
  all_once(2912n, at, True{}, Array.get(U32, draw_lanes(64n, cam, g, 5, Screen.fresh(99, 26, [7 : U32^Layout.depth()])), at))

def main() -> IO(Unit):
  do IO<Unit>:
    Lib.expect(whole(735, 462) && whole(64, 64) && whole(8, 8), "the image shows each pixel at its place")
    Lib.expect(whole(1, 1) && whole(7, 5) && whole(9, 4) && whole(33, 17) && whole(17, 33) && whole(3, 100) && whole(100, 3) && whole(257, 129),
      "at sizes no block, no tile and no square divides too")
    Lib.expect(shown(33, 17, framed(33, 17, image(framed(100, 3, Pix{0})))) && shown(100, 3, framed(100, 3, image(framed(17, 33, Pix{0})))),
      "and over a last image of another size")
    Lib.expect(drawn_once(Camera.camera(64.5, 20.0, 64.5, 0.0, 0.0, 0, 0, 0, 0, 0, 99, 26, 0)), "the lanes draw every pixel once")

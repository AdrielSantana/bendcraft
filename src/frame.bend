import Base
import ./world.bend as World
import ./render.bend as Render
import ./util.bend as Util
import ./screen.bend as Screen
import ./shafts.bend as Shafts
import ./player.bend as Player

# THE FRAME: the one `!` a frame, and the game's view through it. Its tree
# hands the ring to both halves of every fork (`+w`, given back by
# `Array.join`), which only an `@unsafe` def may do; nothing else in the
# game relies on unsafe code, and the laws import none of this, so their
# verdict stays ALL PROOFS CHECK.

# A task for each of the GPU's 2^14 lanes: the first split is the low bit
# of the lane's index, since the runtime deals the tasks of one split in
# turn (Screen.lane).
@unsafe
def lanes(~draw: @+cam: Render.Cam -> @+g: Screen.Grid -> @+x: U32 -> @+y: U32 -> Array<U32> -> Array<U32> & U32,
          +n: Nat, +cam: Render.Cam, +g: Screen.Grid, +w: Array<U32>, +i: U32, +k: U32) -> Array<U32>:
  match n:
    case 0n:
      Screen.lane(~draw, cam, g, w, i)
    case 1n+m:
      a b = lanes(~draw, m, cam, g, w, i, (k * 2 : U32)) lanes(~draw, m, cam, g, w, (i + k : U32), (k * 2 : U32))
      Array.join(U32, a, b)

# the shafts at the tiles' corners, with the sun or the moon up
def shafts(on: Bool, +cam: Render.Cam, +g: Screen.Grid, w: Array<U32>) -> Array<U32>:
  match on:
    case False{}:
      w
    case True{}:
      lanes(~Screen.corner, 14n, cam, Screen.corners(g), w, 0, 1)

def pixels(+cam: Render.Cam, +g: Screen.Grid, w: Array<U32>) -> Array<U32>:
  Render.Cam{px, py, pz, yaw, pit, +base, far, +fl, rw, rh, lx, +ly, lz, clock, seen} = cam
  lanes(~Screen.pixel, 14n, cam, g, shafts(Shafts.on(fl, base, ly), cam, g, w), 0, 1)

def pair(l: Array<U32> & Image, r: Array<U32> & Image) -> Array<U32> & Image:
  (wl, p) = l
  (wr, q) = r
  (Array.join(U32, wl, wr), Qua{p, q, Pix{0}, Pix{0}})

def solo(l: Array<U32> & Image) -> Array<U32> & Image:
  (wl, p) = l
  (wl, Qua{p, Pix{0}, Pix{0}, Pix{0}})

def merge_fin(p: Image, q: Image, j: Image) -> Image:
  match j:
    case Qua{r, s, c, d}:
      Qua{p, q, r, s}
    case Pix{z}:
      Qua{p, q, Pix{0}, Pix{0}}

def merge(i: Image, j: Image) -> Image:
  match i:
    case Qua{p, q, a, b}:
      merge_fin(p, q, j)
    case Pix{c}:
      Pix{c}

def quad2(t: Array<U32> & Image, b: Array<U32> & Image) -> Array<U32> & Image:
  (wt, i) = t
  (wb, j) = b
  (Array.join(U32, wt, wb), merge(i, j))

def top(t: Array<U32> & Image) -> Array<U32> & Image:
  (wt, i) = t
  (wt, merge(i, Pix{0}))

# The image of the pixels, by a binary tree: a node at f = 2k is a square of
# 2h = 8 * 2^k pixels and splits into its top and bottom rows, a row (f odd)
# into its left and right squares of half h. A node exists only if its corner
# is inside the render, and v says whether its second half is: a node with
# one half inside runs that half in place, without a fork. The runtime grows
# a frontier of tasks two-way until every lane holds one: a two-way tree
# fills it with tasks of one size. Four-way, it took half as long again.
@unsafe
def fork(+f: Nat, +wide: Bool, v: Bool, +w: Array<U32>, +rw: U32, +rh: U32, +h: U32, +x: U32, +y: U32) -> Array<U32> & Image:
  match f:
    case 0n:
      Screen.tile(w, Screen.pixels(rw, rh), x, y)
    case 1n+g:
      match wide:
        case True{}:
          match v:
            case True{}:
              +h2 = (h / 2 : U32)
              +vy = ((y + h2 : U32) < rh : U32)
              l r = fork(g, False{}, vy, w, rw, rh, h2, x, y) fork(g, False{}, vy, w, rw, rh, h2, (x + h : U32), y)
              pair(l, r)
            case False{}:
              +h2 = (h / 2 : U32)
              solo(fork(g, False{}, ((y + h2 : U32) < rh : U32), w, rw, rh, h2, x, y))
        case False{}:
          match v:
            case True{}:
              +vx = ((x + h : U32) < rw : U32)
              t b = fork(g, True{}, vx, w, rw, rh, h, x, y) fork(g, True{}, vx, w, rw, rh, h, x, (y + h : U32))
              quad2(t, b)
            case False{}:
              top(fork(g, True{}, ((x + h : U32) < rw : U32), w, rw, rh, h, x, y))

# the halvings from the square that covers the render to a tile of 8x8
def depth(+rw: U32, +rh: U32) -> Nat:
  U32.to_nat(Util.levels(11n, 8, U32.max(rw, rh), 0))

# The frame: one `!`, whose turns are the shafts at the tiles' corners, the
# pixels, and the image of them. The camera is shared as Data, the array by
# the lanes, which write words of their own.
@unsafe
def turns(+cam: Render.Cam, w: Array<U32>, +rw: U32, +rh: U32) -> Array<U32> & Image:
  +d = depth(rw, rh)
  +h = U32.shln(4, d)
  fork((d + d : Nat), False{}, (h < rh : U32), pixels(cam, Screen.pixels(rw, rh), w), rw, rh, h, 0, 0)

@unsafe
def cast(+cam: Render.Cam, w: Array<U32>, +rw: U32, +rh: U32) -> Array<U32> & Image:
  turns!(cam, w, rw, rh)

# the frame of a camera that saw the sun (Render.sighted)
def cast_seen(r: Array<U32> & Render.Cam, +rw: U32, +rh: U32) -> Array<U32> & Image:
  (ring, cam) = r
  cast(cam, ring, rw, rh)

def view_fin(px: F32, py: F32, pz: F32, yaw: F32, pit: F32, vy: F32,
             held: U32, edge: U32, sel: U32, res: U32, clock: U32, bag: List<&2, Nat>, meta: World.Meta,
             r: Array<U32> & Image) -> Player.Game & Image:
  (ring, img) = r
  (Player.G{World.W{ring, meta}, px, py, pz, yaw, pit, vy, held, edge, sel, res, clock, bag}, img)

def view_w(+px: F32, +py: F32, +pz: F32, +yaw: F32, +pit: F32, vy: F32,
           held: U32, edge: U32, +sel: U32, +res: U32, +clock: U32, +bag: List<&2, Nat>, +fl: U32, more: U32, w: World.World) -> Player.Game & Image:
  World.W{ring, +meta} = w
  World.Meta{m, ox, oz, q, +np, gone} = meta
  +rw = (res / 65536 : U32)
  +rh = (res % 65536 : U32)
  view_fin(px, py, pz, yaw, pit, vy, held, edge, sel, res, clock, bag, meta,
           cast_seen(Render.sighted(ring, Render.camera(px, py, pz, yaw, pit, World.base(meta), World.far_cam(meta), Render.with_partial(more, (np > 0 : U32)), sel, fl, rw, rh, clock)), rw, rh))

# the frame with the render's flags (Render.Cam), all looks on for the game;
# `more` holds the looks the flags word has no room for (Render.looks_base)
def view_more(g: Player.Game, +fl: U32, more: U32) -> Player.Game & Image:
  Player.G{w, px, py, pz, yaw, pit, vy, held, edge, sel, res, clock, bag} = g
  view_w(px, py, pz, yaw, pit, vy, held, edge, sel, res, clock, bag, fl, more, w)

def view_with(g: Player.Game, fl: U32) -> Player.Game & Image:
  view_more(g, fl, Render.looks_base())

def view(g: Player.Game) -> Player.Game & Image:
  view_with(g, Render.looks())

def back(at: Player.Spot, r: Player.Game & Image) -> Player.Game & Image:
  (g, img) = r
  (Player.put(g, at), img)

# the game's frame, seen a part `a` of the way from the last step's start to
# its end
def view_between(from: Player.Spot, +a: F32, r: Player.Game & Player.Spot) -> Player.Game & Image:
  (g, +at) = r
  back(at, view(Player.put(g, Player.between(from, at, a))))

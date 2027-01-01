import Base
import ./clouds.bend as Clouds
import ./world.bend as World
import ./looks.bend as Looks
import ./render.bend as Render
import ./util.bend as Util
import ./screen.bend as Screen
import ./shafts.bend as Shafts
import ./player.bend as Player
import ./wet.bend as Wet

# THE FRAME: the one `!` a frame, and the game's view through it. Its tree
# hands the ring to both halves of every fork (`+w`, given back by
# `Array.join`), which only an `@unsafe` def may do; nothing else in the
# game relies on unsafe code, and the laws import none of this, so their
# verdict stays ALL PROOFS CHECK.

# What a lane draws: its share of the pixels, and of the corners' shafts
# with the sun or the moon up.
def shares(~draw: Screen.Draw(), on: Bool, +cam: Render.Cam, +g: Screen.Grid, w: Array<U32>, +i: U32) -> Array<U32>:
  match on:
    case False{}:
      Screen.lane(~draw, cam, g, w, i)
    case True{}:
      Screen.lane(~Screen.corner, cam, Screen.corners(g), Screen.lane(~draw, cam, g, w, i), i)

def lane(~draw: Screen.Draw(), +i: U32, r: Array<U32> & Render.Cam) -> Array<U32>:
  (w, +cam) = r
  Render.Cam{px, py, pz, yaw, pit, +rw, +rh, seen, Render.Scene{+fl, +base, fm, Clouds.Now{clock, weather, wet}, lx, +ly, lz}} = cam
  shares(~draw, Shafts.on(fl, base, ly), cam, Screen.pixels(rw, rh), w, i)

# The lanes that draw, in six splits, 2, 8 and 8 ways and again: the runtime
# grows the tasks to 128 and then each of those to a group of 128, and every
# round of it costs what the one before did, so eight ways take fewer. It
# deals the tasks of one split in turn, so 32 lanes in a row of a group take
# 32 places in a row (Screen.lane), as long as the tasks that split last are
# lanes of one SIMD group, 16 here: 32 or 64 straddle two, and those deal out
# of turn. Half of the 128 stay idle: the lanes take what there is to draw,
# and 64 groups are more than the GPU runs at once. k, the tasks there are
# before a split, is what its parts lie apart.
@unsafe
def lanes(~draw: Screen.Draw(), +n: Nat, idle: Bool, two: Bool, +w: Array<U32>, +i: U32, +k: U32) -> Array<U32>:
  match n:
    case 0n:
      lane(~draw, i, Render.cam_get(w))
    case 1n+m:
      match idle:
        case True{}:
          w
        case False{}:
          match two:
            case True{}:
              +k2 = (k * 2 : U32)
              a b = lanes(~draw, m, False{}, False{}, w, i, k2) lanes(~draw, m, False{}, False{}, w, (i + k : U32), k2)
              Array.join(U32, a, b)
            case False{}:
              +t = U32.is_eq(k, 16)
              +k8 = (k * 8 : U32)
              a b c d p q r s = lanes(~draw, m, False{}, t, w, i, k8) lanes(~draw, m, False{}, t, w, (i + k : U32), k8) lanes(~draw, m, False{}, t, w, (i + k * 2 : U32), k8) lanes(~draw, m, False{}, t, w, (i + k * 3 : U32), k8) lanes(~draw, m, t, t, w, (i + k * 4 : U32), k8) lanes(~draw, m, t, t, w, (i + k * 5 : U32), k8) lanes(~draw, m, t, t, w, (i + k * 6 : U32), k8) lanes(~draw, m, t, t, w, (i + k * 7 : U32), k8)
              Array.join(U32, Array.join(U32, Array.join(U32, a, b), Array.join(U32, c, d)), Array.join(U32, Array.join(U32, p, q), Array.join(U32, r, s)))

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

# The last frame's image at a node of the next one's tree: a square's four
# parts, a row's two in the first two. A tile lets its own go, so that each
# lane frees what stood where it builds, and no `!` of its own does it.
type Old is Data:
  Old{tl: Image, tr: Image, bl: Image, br: Image}

def opened(old: Image) -> Old:
  match old:
    case Pix{c}:
      Old{Pix{0}, Pix{0}, Pix{0}, Pix{0}}
    case Qua{a, b, c, d}:
      Old{a, b, c, d}

def tile(+x: U32, +y: U32, r: Array<U32> & Render.Cam) -> Array<U32> & Image:
  (w, +cam) = r
  Render.Cam{px, py, pz, yaw, pit, rw, rh, seen, Render.Scene{+fl, +base, fm, Clouds.Now{clock, weather, wet}, lx, +ly, lz}} = cam
  Screen.tile(w, cam, Shafts.haze(Shafts.on(fl, base, ly), weather, ly), x, y)

# The image of the pixels, by a binary tree: a node at f = 2k is a square of
# 2h = 8 * 2^k pixels and splits into its top and bottom rows, a row (f odd)
# into its left and right squares of half h. A node exists only if its corner
# is inside the render, and v says whether its second half is: a node with
# one half inside runs that half in place, without a fork. The runtime grows
# a frontier of tasks two-way until every lane holds one: a two-way tree
# fills it with tasks of one size. Four-way, it took half as long again.
@unsafe
def fork(+f: Nat, +wide: Bool, v: Bool, old: Old, +w: Array<U32>, +rw: U32, +rh: U32, +h: U32, +x: U32, +y: U32) -> Array<U32> & Image:
  match f:
    case 0n:
      tile(x, y, Render.cam_get(w))
    case 1n+g:
      match wide:
        case True{}:
          match v:
            case True{}:
              Old{a, b, c, d} = old
              +h2 = (h / 2 : U32)
              +vy = ((y + h2 : U32) < rh : U32)
              l r = fork(g, False{}, vy, opened(a), w, rw, rh, h2, x, y) fork(g, False{}, vy, opened(b), w, rw, rh, h2, (x + h : U32), y)
              pair(l, r)
            case False{}:
              Old{a, b, c, d} = old
              +h2 = (h / 2 : U32)
              solo(fork(g, False{}, ((y + h2 : U32) < rh : U32), opened(a), w, rw, rh, h2, x, y))
        case False{}:
          match v:
            case True{}:
              Old{a, b, c, d} = old
              +vx = ((x + h : U32) < rw : U32)
              top_row low_row = fork(g, True{}, vx, Old{a, b, Pix{0}, Pix{0}}, w, rw, rh, h, x, y) fork(g, True{}, vx, Old{c, d, Pix{0}, Pix{0}}, w, rw, rh, h, x, (y + h : U32))
              quad2(top_row, low_row)
            case False{}:
              Old{a, b, c, d} = old
              top(fork(g, True{}, ((x + h : U32) < rw : U32), Old{a, b, Pix{0}, Pix{0}}, w, rw, rh, h, x, y))

# the halvings from the square that covers the render to a tile of 8x8
def depth(+rw: U32, +rh: U32) -> Nat:
  Util.levels(8, U32.max(rw, rh))

# The frame: one `!`, whose turns are the pixels, with the shafts at their
# tiles' corners, and the image of both over the last one, `old`. The array,
# with the camera in it, is shared by the lanes, which write words of their
# own.
@unsafe
def turns(~draw: Screen.Draw(), +rw: U32, +rh: U32, old: Image, w: Array<U32>) -> Array<U32> & Image:
  +d = depth(rw, rh)
  +h = U32.shln(4, d)
  fork((d + d : Nat), False{}, (h < rh : U32), opened(old), lanes(~draw, 6n, False{}, True{}, w, 0, 1), rw, rh, h, 0, 0)

@unsafe
def cast(~draw: Screen.Draw(), +cam: Render.Cam, old: Image, w: Array<U32>) -> Array<U32> & Image:
  Render.Cam{px, py, pz, yaw, pit, +rw, +rh, seen, Render.Scene{fl, base, fm, Clouds.Now{clock, weather, wet}, lx, ly, lz}} = cam
  turns!(~draw, rw, rh, old, Render.cam_put(Screen.fresh(rw, rh, w), cam))

# the frame of a camera that saw the sun (Render.sighted)
def cast_seen(~draw: Screen.Draw(), old: Image, r: Array<U32> & Render.Cam) -> Array<U32> & Image:
  (ring, cam) = r
  cast(~draw, cam, old, ring)

def view_fin(px: F32, py: F32, pz: F32, yaw: F32, pit: F32, vy: F32,
             held: U32, edge: U32, sel: U32, res: U32, clock: U32, bag: List<&2, Nat>, meta: World.Meta,
             r: Array<U32> & Image) -> Player.Game & Image:
  (ring, img) = r
  (Player.G{World.W{ring, meta}, px, py, pz, yaw, pit, vy, held, edge, sel, res, clock, bag}, img)

def view_w(~draw: Screen.Draw(), old: Image, +px: F32, +py: F32, +pz: F32, +yaw: F32, +pit: F32, vy: F32,
           held: U32, edge: U32, +sel: U32, +res: U32, +clock: U32, +bag: List<&2, Nat>, +fl: U32, more: U32, w: World.World) -> Player.Game & Image:
  World.W{ring, +meta} = w
  World.Meta{m, ox, oz, q, +np, gone} = meta
  +rw = (res / 65536 : U32)
  +rh = (res % 65536 : U32)
  view_fin(px, py, pz, yaw, pit, vy, held, edge, sel, res, clock, bag, meta,
           cast_seen(~draw, old, Render.sighted(ring, Render.camera(px, py, pz, yaw, pit, World.base(meta), World.far_cam(meta), Looks.with_partial(more, (np > 0 : U32)), sel, fl, rw, rh, clock))))

# the frame with the render's flags (Render.Cam), all looks on for the game;
# `more` holds the looks the flags word has no room for (Looks.all_base).
# `old` is the image it takes the place of, given back to the heap
def view_more(old: Image, g: Player.Game, +fl: U32, more: U32) -> Player.Game & Image:
  Player.G{w, px, py, pz, yaw, pit, vy, held, edge, sel, res, clock, bag} = g
  view_w(~Screen.pixel, old, px, py, pz, yaw, pit, vy, held, edge, sel, res, clock, bag, fl, more, w)

def view_with(g: Player.Game, fl: U32) -> Player.Game & Image:
  view_more(Pix{0}, g, fl, Looks.all_base())

def view_in(wet: Bool, old: Image, g: Player.Game) -> Player.Game & Image:
  match wet:
    case False{}:
      Player.G{w, px, py, pz, yaw, pit, vy, held, edge, sel, res, clock, bag} = g
      view_w(~Screen.dry, old, px, py, pz, yaw, pit, vy, held, edge, sel, res, clock, bag, Looks.all(), Looks.all_base(), w)
    case True{}:
      Player.G{w, px, py, pz, yaw, pit, vy, held, edge, sel, res, clock, bag} = g
      view_w(~Screen.wet, old, px, py, pz, yaw, pit, vy, held, edge, sel, res, clock, bag, Looks.all(), Looks.all_base(), w)

# the game's own, over the last image
def view_over(old: Image, g: Player.Game) -> Player.Game & Image:
  Player.G{w, px, py, pz, yaw, pit, vy, held, edge, sel, res, +clock, bag} = g
  view_in((Wet.left(clock) > 0.0 : F32), old, Player.G{w, px, py, pz, yaw, pit, vy, held, edge, sel, res, clock, bag})

def view(g: Player.Game) -> Player.Game & Image:
  view_over(Pix{0}, g)

def back(at: Player.Spot, r: Player.Game & Image) -> Player.Game & Image:
  (g, img) = r
  (Player.put(g, at), img)

# the game's frame, seen a part `a` of the way from the last step's start to
# its end, over the last image
def view_between(old: Image, from: Player.Spot, +a: F32, r: Player.Game & Player.Spot) -> Player.Game & Image:
  (g, +at) = r
  back(at, view_over(old, Player.put(g, Player.between(from, at, a))))

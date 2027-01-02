import Base
import ./util.bend as Util
import ./inventory.bend as Inventory
import ./player.bend as Player
import ./torch.bend as Torch

# THE HUD: what lies over the scene, an image of its own that the window
# shows above the frames (Window.overlay): as sharp at every scale of the
# render, and no ray pays for it. A pixel is 0 where the scene shows, else
# its colour. main.bend draws it again when a word of it changes.

# the blocks' pictures, a tree as an Image is but none: where a program's host
# opens an Image, a page brings every frame's home from its GPU
type Art is Data:
  Dot{c: U32}
  Arts{a: Art, b: Art, c: Art, d: Art}

# the screen it is laid out on, w x h; the choice; the counts; the readout's
# numbers (stat_of); the torch in the hand (Torch.flame); and the blocks'
# pictures (Skins.pictures)
type Hud is Data:
  Hud{w: U32, h: U32, sel: U32, items: Util.Four, stat: U32, flame: U32, art: Art}

# the hotbar: a slot a type, water's the bucket, in a row along the bottom,
# 20 px each 4 apart, the chosen one framed in white
def bar() -> U32: 380
def bar_x(+rw: U32) -> U32: ((rw - bar()) / 2 : U32)

# how many pixels lie across a window `wide` points wide: one a point of a
# small window and one every few whole points of a wide one, so that the
# hotbar keeps its size on the glass, and no fewer than the bar is long
def across(+wide: U32) -> U32:
  U32.max((wide / U32.max((wide / 735 : U32), 1) : U32), bar())

# a screen over a render w x h shown `wide` points across, with nothing on it
# yet, a choice no game makes
def blank(+w: U32, +h: U32, +wide: U32) -> Hud:
  Hud{across(wide), (h * across(wide) / w : U32), 16, Util.Four{0, 0, 0, 0}, 0, 0, Dot{0}}

def pictured(hud: Hud, art: Art) -> Hud:
  Hud{w, h, sel, items, stat, flame, none} = hud
  Hud{w, h, sel, items, stat, flame, art}

def same(a: Hud, b: Hud) -> Bool:
  Hud{w, h, sel, Util.Four{i, j, k, l}, stat, flame, art} = a
  Hud{x, y, sel2, Util.Four{i2, j2, k2, l2}, stat2, flame2, art2} = b
  U32.is_eq(sel, sel2) && U32.is_eq(i, i2) && U32.is_eq(j, j2) && U32.is_eq(k, k2) && U32.is_eq(l, l2) && U32.is_eq(stat, stat2) && U32.is_eq(flame, flame2)

# a crosshair straight over the middle
def cross_at(+pxi: U32, +pyi: U32, +rw: U32, +rh: U32) -> Bool:
  +dx = Util.apart(pxi, (rw / 2 : U32))
  +dy = Util.apart(pyi, (rh / 2 : U32))
  ((dx < 1 : U32) && (dy < 5 : U32)) || ((dy < 1 : U32) && (dx < 5 : U32))

def slot_at(+pxi: U32, +pyi: U32, +rw: U32, +rh: U32) -> U32:
  +x0 = bar_x(rw)
  +y0 = (rh - 30 : U32)
  +inx = (pxi >= x0 : U32) && (pxi < (x0 + bar() : U32) : U32)
  +iny = (pyi >= y0 : U32) && (pyi < (y0 + 20 : U32) : U32)
  +inslot = ((pxi - x0) % 24 < 20 : U32)
  Bool.pick(U32, inx && iny && inslot, ((pxi - x0) / 24 + 1 : U32), 0)

# ---------- the readout: a frame's work in milliseconds and the frames a second ----------
# The two numbers ride in the word `stat` (main.bend measures them): bits 0..9 the tenths of a millisecond, to 99.9, bits 10..17 the
# frames a second, to 255. Zeros hide the readout. "16.4 MS  60 FPS" in
# the top left corner, glyphs of 3 x 5 drawn 2 px a dot, a bit a dot from
# the top left: 0-9, then . blank M F P and + (S is the 5).

def stat_of(+ms10: U32, +fps: U32) -> U32:
  (U32.min(ms10, 999) + 1024 * U32.min(fps, 255) : U32)

def stat_ms(+stat: U32) -> U32: (stat % 1024 : U32)
def stat_fps(+stat: U32) -> U32: (stat / 1024 % 256 : U32)

def stat_on(+stat: U32) -> Bool: (stat > 0 : U32)

def glyph(+i: U32) -> U32:
  Bool.pick(U32, U32.is_eq(i, 0), 31599,
    Bool.pick(U32, U32.is_eq(i, 1), 29850,
    Bool.pick(U32, U32.is_eq(i, 2), 29671,
    Bool.pick(U32, U32.is_eq(i, 3), 31207,
    Bool.pick(U32, U32.is_eq(i, 4), 18925,
    Bool.pick(U32, U32.is_eq(i, 5), 31183,
    Bool.pick(U32, U32.is_eq(i, 6), 31695,
    Bool.pick(U32, U32.is_eq(i, 7), 18727,
    Bool.pick(U32, U32.is_eq(i, 8), 31727,
    Bool.pick(U32, U32.is_eq(i, 9), 31215,
    Bool.pick(U32, U32.is_eq(i, 10), 8192,
    Bool.pick(U32, U32.is_eq(i, 11), 0,
    Bool.pick(U32, U32.is_eq(i, 12), 23549,
    Bool.pick(U32, U32.is_eq(i, 13), 4815,
    Bool.pick(U32, U32.is_eq(i, 14), 5103,
    Bool.pick(U32, U32.is_eq(i, 15), 1488,
    0))))))))))))))))

def stat_cell(+c: U32, +ms: U32, +fps: U32) -> U32:
  Bool.pick(U32, U32.is_eq(c, 0), Bool.pick(U32, (ms < 100 : U32), 11, (ms / 100 : U32)),
    Bool.pick(U32, U32.is_eq(c, 1), (ms / 10 % 10 : U32),
    Bool.pick(U32, U32.is_eq(c, 2), 10,
    Bool.pick(U32, U32.is_eq(c, 3), (ms % 10 : U32),
    Bool.pick(U32, U32.is_eq(c, 4), 11,
    Bool.pick(U32, U32.is_eq(c, 5), 12,
    Bool.pick(U32, U32.is_eq(c, 6), 5,
    Bool.pick(U32, U32.is_eq(c, 7), 11,
    Bool.pick(U32, U32.is_eq(c, 8), Bool.pick(U32, (fps < 100 : U32), 11, (fps / 100 : U32)),
    Bool.pick(U32, U32.is_eq(c, 9), Bool.pick(U32, (fps < 10 : U32), 11, (fps / 10 % 10 : U32)),
    Bool.pick(U32, U32.is_eq(c, 10), (fps % 10 : U32),
    Bool.pick(U32, U32.is_eq(c, 11), 11,
    Bool.pick(U32, U32.is_eq(c, 12), 13,
    Bool.pick(U32, U32.is_eq(c, 13), 14,
    Bool.pick(U32, U32.is_eq(c, 14), 5,
    11)))))))))))))))

# whether the dot (x, y) of a glyph is lit; the fourth column is the gap
def dot(+g: U32, +x: U32, +y: U32) -> Bool:
  (x < 3 : U32) && Util.on(U32.shrn(g, U32.to_nat((y * 3 + x : U32))), 1)

def stat_px(inside: Bool, +stat: U32, +pxi: U32, +pyi: U32) -> U32:
  match inside:
    case False{}:
      0
    case True{}:
      +lx = (pxi - 4 : U32)
      +ly = (pyi - 4 : U32)
      +intext = (pxi >= 4 : U32) && (pxi < 124 : U32) && (pyi >= 4 : U32) && (pyi < 14 : U32)
      +g = glyph(stat_cell((lx / 8 : U32), stat_ms(stat), stat_fps(stat)))
      Bool.pick(U32, intext && dot(g, (lx % 8 / 2 : U32), (ly / 2 : U32)), Util.rgb(255, 255, 255), Util.rgb(16, 16, 24))

# a slot's count, on a dark strip that keeps each digit legible
def count_glyph(+n: U32, +cell: U32) -> U32:
  +v = U32.min(n, 99)
  Bool.pick(U32, U32.is_eq(cell, 0), Bool.pick(U32, (v < 10 : U32), 11, (v / 10 : U32)),
    Bool.pick(U32, U32.is_eq(cell, 1), (v % 10 : U32), Bool.pick(U32, (n > 99 : U32), 15, 11)))

def count_col(+n: U32, +lx: U32, +ly: U32) -> U32:
  +g = glyph(count_glyph(n, ((lx - 5) / 4 : U32)))
  +lit = (lx >= 5 : U32) && (lx < 16 : U32) && (ly >= 11 : U32) && (ly < 16 : U32) && dot(g, ((lx - 5) % 4 : U32), (ly - 11 : U32))
  Bool.pick(U32, lit, Bool.pick(U32, U32.is_eq(n, 0), Util.rgb(144, 144, 152), Util.rgb(255, 255, 255)), Util.rgb(16, 16, 24))

# the colour at (x, y) of the pictures: whether it lies in the lower half and in
# the right one, and s the half of a half
def spot(art: Art, low: Bool, right: Bool, +s: U32, +x: U32, +y: U32) -> U32:
  match art:
    case Dot{c}:
      c
    case Arts{a, b, c, d}:
      match low:
        case False{}:
          match right:
            case False{}: spot(a, Util.on(y, s), Util.on(x, s), (s / 2 : U32), x, y)
            case True{}: spot(b, Util.on(y, s), Util.on(x, s), (s / 2 : U32), x, y)
        case True{}:
          match right:
            case False{}: spot(c, Util.on(y, s), Util.on(x, s), (s / 2 : U32), x, y)
            case True{}: spot(d, Util.on(y, s), Util.on(x, s), (s / 2 : U32), x, y)

# the colour at (x, y) of pictures 2s a side
def dot_of(art: Art, +s: U32, +x: U32, +y: U32) -> U32: spot(art, Util.on(y, s), Util.on(x, s), (s / 2 : U32), x, y)

# a type's dot (x, y): its picture, 16 a side, lies among the sixteen as its
# number's bits say, across and down by turns (Skins.pictures)
def face_at(art: Art, +what: U32, +x: U32, +y: U32) -> U32:
  dot_of(art, 32, (x + (what .&. 1) * 16 + (what .&. 4) * 8 : U32), (y + (what .&. 2) * 8 + (what .&. 8) * 4 : U32))

# the bucket's swatch is the water's blue, its count the full cells it
# holds; the torch's is a torch, with no count
def slot_col(art: Art, +sel: U32, items: Util.Four, +slot: U32, +pxi: U32, +pyi: U32, +rw: U32, +rh: U32) -> U32:
  +i = (slot - 1 : U32)
  +lx = ((pxi - bar_x(rw)) % 24 : U32)
  +ly = (pyi - (rh - 30) : U32)
  +border = (lx < 2 : U32) || (lx >= 18 : U32) || (ly < 2 : U32) || (ly >= 18 : U32)
  +label = (lx >= 4 : U32) && (lx < 18 : U32) && (ly >= 10 : U32) && (ly < 17 : U32)
  Bool.pick(U32, border, Bool.pick(U32, U32.is_eq(i, sel), Util.rgb(255, 255, 255), Util.rgb(40, 40, 40)),
    Bool.pick(U32, U32.is_eq(i, Torch.slot()), Torch.icon((lx - 2 : U32), (ly - 2 : U32)),
      Bool.pick(U32, label, count_col(Inventory.hud_count(items, i), lx, ly),
        Bool.pick(U32, U32.is_eq(i, 8), Util.rgb(46, 110, 160), face_at(art, i, (lx - 2 : U32), (ly - 2 : U32))))))

# the game's, on the same screen as the one before
def of(was: Hud, stat: U32, me: Player.Me) -> Hud:
  Hud{w, h, s, i, t, f, art} = was
  Player.Me{px, py, pz, yaw, pit, vy, held, edge, +sel, res, clock, +bag} = me
  Hud{w, h, sel, Inventory.hud(bag), stat, Torch.flame(sel, clock), art}

# the slot at this pixel, or nothing
def slot_px(inside: Bool, art: Art, sel: U32, items: Util.Four, slot: U32, x: U32, y: U32, w: U32, h: U32) -> U32:
  match inside:
    case False{}:
      0
    case True{}:
      slot_col(art, sel, items, slot, x, y, w, h)

def first(+a: U32, b: U32) -> U32:
  Bool.pick(U32, (a > 0 : U32), a, b)

def colour(hud: Hud, +x: U32, +y: U32) -> U32:
  Hud{+w, +h, +sel, items, +stat, flame, art} = hud
  +slot = slot_at(x, y, w, h)
  first(stat_px(stat_on(stat) && (x < 128 : U32) && (y < 18 : U32), stat, x, y),
    first(Bool.pick(U32, cross_at(x, y, w, h), Util.rgb(255, 255, 255), 0),
      first(Torch.in_view(flame, x, y, w, h),
        slot_px((slot > 0 : U32), art, sel, items, slot, x, y, w, h))))

# solid where there is a colour (Window.overlay's top byte)
def ink(+c: U32) -> U32:
  Bool.pick(U32, (c > 0 : U32), (c .|. 4278190080 : U32), 0)

# whether the square of side s at (x, y) meets the box bw x bh at (bx, by)
def meets(+s: U32, +x: U32, +y: U32, +bx: U32, +by: U32, bw: U32, bh: U32) -> Bool:
  (x < (bx + bw : U32) : U32) && (bx < (x + s : U32) : U32) && (y < (by + bh : U32) : U32) && (by < (y + s : U32) : U32)

# whether it meets a part of the HUD: the readout, the crosshair, the
# hotbar or the torch
def touched(hud: Hud, +s: U32, +x: U32, +y: U32) -> Bool:
  Hud{+w, +h, sel, items, stat, flame, art} = hud
  +u = Torch.unit(h)
  (stat_on(stat) && meets(s, x, y, 0, 0, 128, 18))
    || meets(s, x, y, (w / 2 - 4 : U32), (h / 2 - 4 : U32), 9, 9)
    || meets(s, x, y, bar_x(w), (h - 30 : U32), bar(), 20)
    || ((flame > 0 : U32) && meets(s, x, y, (w - 18 * u : U32), (h - 22 * u : U32), (6 * u : U32), (22 * u : U32)))

# a square that meets no part is one clear pixel, so the tree is as small
# as what it shows
def tree(n: Nat, over: Bool, +hud: Hud, +s: U32, +x: U32, +y: U32) -> Image:
  match n:
    case 0n:
      Pix{ink(colour(hud, x, y))}
    case 1n++m:
      match over:
        case False{}:
          Pix{0}
        case True{}:
          +k = (s / 2 : U32)
          +r = (x + k : U32)
          +b = (y + k : U32)
          Qua{tree(m, touched(hud, k, x, y), hud, k, x, y), tree(m, touched(hud, k, r, y), hud, k, r, y),
              tree(m, touched(hud, k, x, b), hud, k, x, b), tree(m, touched(hud, k, r, b), hud, k, r, b)}

def image(+hud: Hud) -> Image:
  Hud{w, h, sel, items, stat, flame, art} = hud
  +d = Util.levels(1, U32.max(w, h))
  tree(d, True{}, hud, U32.shln(1, d), 0, 0)

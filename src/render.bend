import Base
import ./util.bend as Util
import ./world.bend as World
import ./heights.bend as Heights
import ./sky.bend as Sky
import ./water.bend as Water
import ./clouds.bend as Clouds
import ./rain.bend as Rain
import ./wet.bend as Wet
import ./grass.bend as Grass
import ./meadow.bend as Meadow
import ./torch.bend as Torch
import ./dark.bend as Dark
import ./walk.bend as Walk
import ./skin.bend as Skin
import ./leaves.bend as Leaves
import ./noise.bend as Noise
import ./glass.bend as Glass
import ./camera.bend as Camera
import ./lens.bend as Lens
import ./shafts.bend as Shafts
import ./looks.bend as Looks
import ./layout.bend as Layout

# THE RENDER: a ray per pixel through the ring of columns, on the GPU.
#
# RESOLUTION is a runtime value: the camera carries the render's width and
# height, and src/screen.bend deals its pixels to the lanes. The window may be
# bigger than the render by a power of two: its shader stops at the first Pix
# it meets, so a coarser image scales up by itself.

# ---------- the hit's look: sun, texture, ambient occlusion, fog ----------
# The hit point p = o + d t lies on a face of the block h, the cell the walk
# met (Walk.cell_word); the cell before the face, c, is the one beside it that
# the ray came from, and along the face p is held inside them, whatever a
# float's last bit says by their edges.
# u runs along z on an x face and along x otherwise, w along z on a y face
# and along y otherwise; the face's tone is 0.8 on x, 1.0 on top, 0.7 on
# z; da is the ray's step along the face's axis, so the face looks at the
# sun when the ray came against the sun's (`facing`).
type Face is Data:
  Face{px: F32, py: F32, pz: F32, ax: Bool, ay: Bool, hx: F32, hy: F32, hz: F32, cx: F32, cy: F32, cz: F32, da: F32, u: F32, wf: F32, tone: F32}

def beside(across: Bool, +h: F32, +d: F32) -> F32:
  Bool.pick(F32, across, (h - Util.sign(d) : F32), h)

def held(across: Bool, +h: F32, +p: F32) -> F32:
  Bool.pick(F32, across, p, F32.clamp(p, h, (h + 0.9999 : F32)))

def face(+hit: U32, +ln: Util.Line, +t: F32) -> Face:
  Util.Line{ox, +oy, oz, +dx, +dy, +dz} = ln
  +ax = U32.is_eq(Walk.side_met(hit), 1)
  +ay = U32.is_eq(Walk.side_met(hit), 2)
  +az = Bool.not(ax || ay)
  +hx = (U32.to_f32(Walk.x_met(hit)) - 64.0 : F32)
  +hy = U32.to_f32(Walk.y_met(hit))
  +hz = (U32.to_f32(Walk.z_met(hit)) - 64.0 : F32)
  +px = held(ax, hx, (ox + dx * t : F32))
  +py = held(ay, hy, (oy + dy * t : F32))
  +pz = held(az, hz, (oz + dz * t : F32))
  Face{px, py, pz, ax, ay, hx, hy, hz, beside(ax, hx, dx), beside(ay, hy, dy), beside(az, hz, dz), Bool.pick(F32, ax, dx, Bool.pick(F32, ay, dy, dz)),
       Bool.pick(F32, ax, pz, px), Bool.pick(F32, ay, pz, py), Bool.pick(F32, ax, 0.8, Bool.pick(F32, ay, 1.0, 0.7))}

# the cosine of the body's angle to the face's normal (l, the sun or the
# moon, Sky.side), 0 for a face turned from it or with it under the horizon
def facing(+da: F32, +ax: Bool, +ay: Bool, +lx: F32, +ly: F32, +lz: F32) -> F32:
  +l = Bool.pick(F32, ax, lx, Bool.pick(F32, ay, ly, lz))
  Bool.pick(F32, (ly > 0.0 : F32) && ((da * l : F32) < 0.0 : F32), F32.abs(l), 0.0)

# a line along d from a hair before the face, where its light is asked for
def ahead(fc: Face, +dx: F32, +dy: F32, +dz: F32) -> Util.Line:
  Face{px, py, pz, +ax, +ay, hx, hy, hz, cx, cy, cz, +da, u, wf, tone} = fc
  +d = (0.01 * Util.sign(da) : F32)
  Util.Line{(px - Bool.pick(F32, ax, d, 0.0) : F32), (py - Bool.pick(F32, ay, d, 0.0) : F32), (pz - Bool.pick(F32, ax || ay, 0.0, d) : F32), dx, dy, dz}

# A block of the far map (distant) is shaded as the window's are: its
# type from its column's word (World.far_type), its occlusion's cells
# and its shadow's walk read from the far map, in the window's
# coordinates plus 64 and the corner's remainders (fm). A far
# cell is solid under its column's solid top (World.far_solid_top) and in
# its canopy.
def far_solid(+y: F32, +word: U32) -> Bool:
  (y < U32.to_f32(World.far_solid_top(word)) : F32)
    || ((y >= U32.to_f32(World.far_low(word)) : F32) && (y < U32.to_f32(World.far_top(word)) : F32))

def solid_word(+far: Bool, +y: F32, r: Array<U32> & U32) -> Array<U32> & Bool:
  (w, +word) = r
  (w, Bool.pick(Bool, far, far_solid(y, word), (y < 0.0 : F32) || ((y < Heights.roof() : F32) && Util.on(word, Util.bit(F32.to_u32(y))))))

# a cell past the window's side is the far map's, for a block near it too
def solid_in(distant: Bool, w: Array<U32>, +base: U32, +fm: U32, +x: F32, +y: F32, +z: F32) -> Array<U32> & Bool:
  +far = distant || Bool.not(Walk.inside(128.0, x, z))
  solid_word(far, y, Array.get(U32, w, Bool.pick(U32, far,
    World.far_at(F32.to_u32((x + 320.0 + U32.to_f32((fm / 256 : U32)) : F32)), F32.to_u32((z + 320.0 + U32.to_f32((fm % 256 : U32)) : F32))),
    World.sec_at(base, F32.to_u32(x), F32.to_u32(y), F32.to_u32(z)))))

# what a block is: its type, and the green of the grass on its column
type Stuff is Data:
  Stuff{what: U32, green: U32}

def stuff_fin(+what: U32, r: Array<U32> & U32) -> Array<U32> & Stuff:
  (w, green) = r
  (w, Stuff{what, green})

# the type read from the far column's word, or from the window's own
def stuff_typed(+distant: Bool, +fl: U32, +fm: U32, +word: U32, +hx: F32, +hy: F32, +hz: F32, r: Array<U32> & U32) -> Array<U32> & Stuff:
  (w, own) = r
  +y = F32.to_u32(hy)
  stuff_fin(Bool.pick(U32, distant, World.far_type(word, y), World.nib_get(own, y)), Meadow.green(Util.on(fl, Looks.greens()), w, fm, hx, hz))

def stuff_of(+distant: Bool, w: Array<U32>, +fl: U32, +base: U32, +fm: U32, +word: U32, +hx: F32, +hy: F32, +hz: F32) -> Array<U32> & Stuff:
  +y = F32.to_u32(hy)
  stuff_typed(distant, fl, fm, word, hx, hy, hz, Array.get(U32, w, Layout.type_at(World.sec_at(base, F32.to_u32(hx), y, F32.to_u32(hz)), y)))

# the shadow: the sun's way from a hair before the face (Walk.way), and the
# far walk for a far block and past the window's side, to where the glance
# surely reaches (reach_of 21); a face turned away from the sun is in shadow
# without a walk, and with the shadow flag off every face is lit
def shadow_near(distant: Bool, +base: U32, +ln: Util.Line, +open: U32, +wind: U32, r: Array<U32> & U32) -> Array<U32> & Bool:
  match distant:
    case False{}:
      Walk.way(23.0, base, ln, open, wind, r)
    case True{}:
      (w, m) = r
      (w, U32.is_eq(m, 15))

def shadow_if(on: Bool, sunny: Bool, +distant: Bool, w: Array<U32>, +base: U32, +fm: U32,
              +ln: Util.Line, +open: U32, +wind: U32) -> Array<U32> & Bool:
  match on:
    case False{}:
      (w, False{})
    case True{}:
      match sunny:
        case False{}:
          (w, True{})
        case True{}:
          Util.Line{ox, oy, oz, lx, ly, lz} = ln
          Walk.shadow_fin(distant, fm, ln,
            shadow_near(distant, base, ln, open, wind, World.level_at(w, Layout.dark(), base, ox, oy, oz)))

# The eight cells around c along the face, one read each, as bits of m:
# 1 +u, 2 -u, 4 +w, 8 -w, 16 +u+w, 32 -u+w, 64 +u-w, 128 -u-w, the cell
# of bit i being c + su(i) u + sw(i) w. A vertex of the face is lit by its
# two sides and its corner: 3 steps of light, none when both sides are
# solid; the face blends its four vertices.
def su(+i: U32) -> F32:
  Bool.pick(F32, (i < 2 : U32) || (i >= 4 : U32), Bool.pick(F32, U32.is_eq((i % 2 : U32), 0), 1.0, (0.0 - 1.0 : F32)), 0.0)

def sw(+i: U32) -> F32:
  Bool.pick(F32, (i < 2 : U32), 0.0, Bool.pick(F32, U32.is_eq(i, 2) || U32.is_eq(i, 4) || U32.is_eq(i, 5), 1.0, (0.0 - 1.0 : F32)))

def vao(+s1: Bool, +s2: Bool, c: Bool) -> F32:
  +n = (Bool.pick(U32, s1, 1, 0) + Bool.pick(U32, s2, 1, 0) + Bool.pick(U32, c, 1, 0) : U32)
  Bool.pick(F32, s1 && s2, 0.4, (1.0 - 0.2 * U32.to_f32(n) : F32))

# A cell's two lights are nibbles of two planes of the array, as far apart
# as their parts (World.level_at): the torches' level and how dark the cell
# is of the sky's. Each is taken of the cell before a face
# and of the eight around it, in the order of the occlusion's bits; a vertex
# takes the mean of its open cells, the corner's unless both sides close it,
# and the face blends its four as the occlusion does. A cell outside the
# window holds none, so the torches' is out there and the sky's whole. The
# levels read are nibbles of a word, from o along u and e: the eight around
# it after o + u, or the four from o (four) at a point.
def levels(n: Nat, +four: Bool, +plane: U32, +base: U32, +acc: U32, +i: U32, +ox: F32, +oy: F32, +oz: F32, +ux: F32, +uz: F32, +ey: F32, +ez: F32,
           r: Array<U32> & U32) -> Array<U32> & U32:
  match n:
    case 0n:
      (w, +l) = r
      (w, (acc + U32.shln(l, World.nib_shift(i)) : U32))
    case 1n+k:
      (w, +l) = r
      +j = (i + 1 : U32)
      +a = Bool.pick(F32, four, U32.to_f32((j % 2 : U32)), su(j))
      +b = Bool.pick(F32, four, U32.to_f32((j / 2 : U32)), sw(j))
      levels(k, four, plane, base, (acc + U32.shln(l, World.nib_shift(i)) : U32), j, ox, oy, oz, ux, uz, ey, ez,
        World.level_at(w, plane, base, (ox + a * ux : F32), (oy + b * ey : F32), (oz + a * uz + b * ez : F32)))

# the mean at a vertex: the cell before the face and the three beside it
# there, those that are open
def vertex(+lc: U32, +ls: U32, +a: U32, +b: U32, +c: U32, +sa: Bool, +sb: Bool, +sc: Bool) -> F32:
  +na = Bool.pick(U32, sa, 0, 1)
  +nb = Bool.pick(U32, sb, 0, 1)
  +nc = Bool.pick(U32, sc || (sa && sb), 0, 1)
  (U32.to_f32((lc + na * World.nib_get(ls, a) + nb * World.nib_get(ls, b) + nc * World.nib_get(ls, c) : U32)) / U32.to_f32((1 + na + nb + nc : U32)) : F32)

def blend_fin(+lc: U32, +m8: U32, +fu: F32, +fw: F32, r: Array<U32> & U32) -> Array<U32> & F32:
  (w, +ls) = r
  +pp = vertex(lc, ls, 0, 2, 4, Util.on(m8, 1), Util.on(m8, 4), Util.on(m8, 16))
  +mp = vertex(lc, ls, 1, 2, 5, Util.on(m8, 2), Util.on(m8, 4), Util.on(m8, 32))
  +pm = vertex(lc, ls, 0, 3, 6, Util.on(m8, 1), Util.on(m8, 8), Util.on(m8, 64))
  +mm = vertex(lc, ls, 1, 3, 7, Util.on(m8, 2), Util.on(m8, 8), Util.on(m8, 128))
  (w, Util.across(mm, pm, mp, pp, fu, fw))

# how bright the placed torches burn at the window's (x, z)
def burning(+fm: U32, +ck: Clouds.Now, +x: F32, +z: F32) -> F32:
  Torch.burning(Clouds.clock(ck), (x + Clouds.corner_x(fm) + z + Clouds.corner_z(fm) : F32))

# The level over a face. Where the cell before it holds 0 none around it is
# over 1, and where it holds 15 none under 14: the lights there are their ends
# (Torch.glow, Dark.share), and the eight are not read.
def blend_if(go: Bool, w: Array<U32>, +plane: U32, +base: U32, +lc: U32, +m8: U32, +fu: F32, +fw: F32,
             +ox: F32, +oy: F32, +oz: F32, +ux: F32, +uz: F32, +ey: F32, +ez: F32) -> Array<U32> & F32:
  match go:
    case False{}:
      (w, U32.to_f32(lc))
    case True{}:
      blend_fin(lc, m8, fu, fw, levels(7n, False{}, plane, base, 0, 0, ox, oy, oz, ux, uz, ey, ez, World.level_at(w, plane, base, (ox + ux : F32), oy, (oz + uz : F32))))

def blended(+on: Bool, +plane: U32, +base: U32, +m8: U32, +fu: F32, +fw: F32,
            +ox: F32, +oy: F32, +oz: F32, +ux: F32, +uz: F32, +ey: F32, +ez: F32, r: Array<U32> & U32) -> Array<U32> & F32:
  (w, +l) = r
  blend_if(on && (l > 0 : U32) && (l < 15 : U32), w, plane, base, Bool.pick(U32, on, l, 0), m8, fu, fw, ox, oy, oz, ux, uz, ey, ez)

# A plane's level at a point, among the meadow's blades or on the water's
# top, between the four cells whose centres are around it, as the face's is
# between its vertices. A block, 0 of the torches' light and 15 of the sky's
# dark, counts there as the point's own cell does, which reads none of the
# four where it holds an end itself.
def quad_fin(+l: U32, +shut: U32, +fx: F32, +fz: F32, r: Array<U32> & U32) -> Array<U32> & F32:
  (w, +ls) = r
  +a = World.nib_get(ls, 0)
  +b = World.nib_get(ls, 1)
  +c = World.nib_get(ls, 2)
  +d = World.nib_get(ls, 3)
  (w, Util.across(U32.to_f32(Bool.pick(U32, U32.is_eq(a, shut), l, a)), U32.to_f32(Bool.pick(U32, U32.is_eq(b, shut), l, b)),
    U32.to_f32(Bool.pick(U32, U32.is_eq(c, shut), l, c)), U32.to_f32(Bool.pick(U32, U32.is_eq(d, shut), l, d)), fx, fz))

def quad_if(go: Bool, w: Array<U32>, +plane: U32, +base: U32, +l: U32, +x: F32, +y: F32, +z: F32) -> Array<U32> & F32:
  match go:
    case False{}:
      (w, U32.to_f32(l))
    case True{}:
      +bx = F32.floor((x - 0.5 : F32))
      +bz = F32.floor((z - 0.5 : F32))
      quad_fin(l, Bool.pick(U32, U32.is_eq(plane, Layout.dark()), 15, 0), (x - 0.5 - bx : F32), (z - 0.5 - bz : F32),
        levels(3n, True{}, plane, base, 0, 0, bx, y, bz, 1.0, 0.0, 0.0, 1.0, World.level_at(w, plane, base, bx, y, bz)))

def quad_read(+plane: U32, +base: U32, +x: F32, +y: F32, +z: F32, r: Array<U32> & U32) -> Array<U32> & F32:
  (w, +l) = r
  quad_if((l > 0 : U32) && (l < 15 : U32), w, plane, base, l, x, y, z)

def quad(on: Bool, w: Array<U32>, +plane: U32, +base: U32, +x: F32, +y: F32, +z: F32) -> Array<U32> & F32:
  match on:
    case False{}:
      (w, 0.0)
    case True{}:
      quad_read(plane, base, x, y, z, World.level_at(w, plane, base, x, y, z))

# the same over a face, from the cells before it: ln starts a hair before it
def middle(across: Bool, +p: F32) -> F32: Bool.pick(F32, across, (F32.floor(p) + 0.5 : F32), p)

def fronted(+on: Bool, w: Array<U32>, +plane: U32, +base: U32, +ax: Bool, +ay: Bool, ln: Util.Line) -> Array<U32> & F32:
  Util.Line{x, +y, z, dx, dy, dz} = ln
  quad(on, w, plane, base, middle(ax, x), y, middle(Bool.not(ax || ay), z))

# the colour under the sun a and the sky's share of the cell, the hand's
# torch (lamp) and the placed ones' g, which unit weighs over the day's
# level, as much of them as the day leaves; the haze before it as the cell's
# share lights it and the air nearer the eye (Dark.haze)
def lit_fin(held: Bool, +v: U32, +air: F32, +col: U32, +f: F32, +a: F32, +tint: Sky.Tint, +ao: F32, +lamp: F32, +unit: F32, +ly: F32, +g: F32, r: Array<U32> & F32) -> Array<U32> & U32:
  (w, +m) = r
  +s = Dark.share(m)
  (w, Util.mix(Torch.lit(held || (g > 0.0 : F32), col, (a * s : F32), tint, (ao * F32.max(lamp, (g * unit : F32)) * Torch.night(ly, s) : F32)), Util.dim(v, Dark.haze(s, air)), f))

def lit_dark(+held: Bool, +v: U32, +air: F32, +col: U32, +f: F32, +a: F32, +tint: Sky.Tint, +ao: F32, +lamp: F32, +unit: F32, +ly: F32, +base: U32, +m8: U32, +fu: F32, +fw: F32,
             +ox: F32, +oy: F32, +oz: F32, +ux: F32, +uz: F32, +ey: F32, +ez: F32, r: Array<U32> & F32) -> Array<U32> & U32:
  (w, +l) = r
  lit_fin(held, v, air, col, f, a, tint, ao, lamp, unit, ly, Torch.glow(l),
    blended(True{}, Layout.dark(), base, m8, fu, fw, ox, oy, oz, ux, uz, ey, ez, World.level_at(w, Layout.dark(), base, ox, oy, oz)))

def ao_fin(held: Bool, +v: U32, +air: F32, +col: U32, +f: F32, +sun: F32, +tint: Sky.Tint, +lamp: F32, +unit: F32, +ly: F32, +base: U32, +m: U32, +fu: F32, +fw: F32,
           +ox: F32, +oy: F32, +oz: F32, +ux: F32, +uz: F32, +ey: F32, +ez: F32, r: Array<U32> & Bool) -> Array<U32> & U32:
  (w, s) = r
  +m8 = Bool.pick(U32, s, (m .|. 128 : U32), m)
  +pp = vao(Util.on(m8, 1), Util.on(m8, 4), Util.on(m8, 16))
  +mp = vao(Util.on(m8, 2), Util.on(m8, 4), Util.on(m8, 32))
  +pm = vao(Util.on(m8, 1), Util.on(m8, 8), Util.on(m8, 64))
  +mm = vao(Util.on(m8, 2), Util.on(m8, 8), Util.on(m8, 128))
  +ao = Util.across(mm, pm, mp, pp, fu, fw)
  lit_dark(held, v, air, col, f, (ao * sun : F32), tint, ao, lamp, unit, ly, base, m8, fu, fw, ox, oy, oz, ux, uz, ey, ez,
    blended(Torch.lights(base), Layout.light(), base, m8, fu, fw, ox, oy, oz, ux, uz, ey, ez, World.level_at(w, Layout.light(), base, ox, oy, oz)))

def ao(n: Nat, +distant: Bool, +v: U32, +air: F32, +col: U32, +f: F32, +sun: F32, +tint: Sky.Tint, +lamp: F32, +unit: F32, +ly: F32, +base: U32, +fm: U32, +m: U32, +bit: U32, +i: U32,
       +ox: F32, +oy: F32, +oz: F32, +ux: F32, +uz: F32, +ey: F32, +ez: F32, +fu: F32, +fw: F32,
       r: Array<U32> & Bool) -> Array<U32> & U32:
  match n:
    case 0n:
      ao_fin(Torch.held(base), v, air, col, f, sun, tint, lamp, unit, ly, base, m, fu, fw, ox, oy, oz, ux, uz, ey, ez, r)
    case 1n+k:
      (w, s) = r
      +j = (i + 1 : U32)
      +sj = su(j)
      +wj = sw(j)
      ao(k, distant, v, air, col, f, sun, tint, lamp, unit, ly, base, fm, Bool.pick(U32, s, (m .|. bit : U32), m), (bit * 2 : U32), j, ox, oy, oz, ux, uz, ey, ez, fu, fw,
         solid_in(distant, w, base, fm, (ox + sj * ux : F32), (oy + wj * ey : F32), (oz + sj * uz + wj * ez : F32)))

# ---------- the relief's light ----------
# What a face's relief does to the light on it, over what a flat face takes:
# day to the sky's, sun to the sky's and the sun's together, lamp to the
# torch's in the eye's hand; and what of the sun it mirrors into the eye.
type Relief is Data:
  Relief{day: F32, sun: F32, lamp: F32, glint: F32}

# the sun a slope takes at the cosine n: some goes around through what is thin
def soft(+n: F32, +glow: F32) -> F32:
  F32.lerp(F32.max(n, 0.0), (F32.max((n + 0.5 : F32), 0.0) * 0.6666667 : F32), glow)

# the sun in a slope that looks half way between it and the eye, as tightly as
# the card says: how much the slope looks that way, and half the way's length
def glinted(+card: U32, +along: F32, +long: F32) -> F32:
  +k = Skin.tight(card)
  (Skin.gloss(card) * (k + 8.0) * 0.04 * F32.exp((k * F32.log(F32.clamp((along / F32.sqrt(F32.max(long, 0.0001)) : F32), 0.0001, 1.0)) : F32)) : F32)

# A slope turned to the sky, to the sun or to the eye takes more of each, and
# the deep of the relief less of all: up is how much the face looks up. The
# torch is by the eye, which would see every crack's far wall lit full on and
# the cracks brighter than the stone: so that gain is held, and the deep counts
# twice. Where the sun grazes the face a grain that looks at it is no brighter
# than a face that does.
def relief(s: Skin.Seen, p: Skin.Spot, +up: F32) -> Relief:
  Skin.Seen{rgb, +high, +su, +sv, +sun, +card} = s
  Skin.Spot{u, v, +du, +dv, +cosine, t, +lu, +lv, +ndl, wp, wq, grain, plane} = p
  +hu = (lu - du : F32)
  +hv = (lv - dv : F32)
  +hn = (ndl + cosine : F32)
  +one = (1.0 / F32.sqrt((1.0 + su * su + sv * sv : F32)) : F32)
  +hollow = (0.6 + 0.5 * F32.min((high * 1.3 : F32), 1.0) : F32)
  +sky = ((0.36 + 0.14 * one * Bool.pick(F32, F32.is_eq(up, 0.0), (0.0 - sv : F32), up)) * hollow : F32)
  +flat = (0.36 + 0.14 * up : F32)
  Relief{(sky / flat : F32), F32.min(((sky + soft(((ndl - su * lu - sv * lv) * one : F32), Skin.glow(card)) * sun) / (flat + ndl) : F32), 1.9),
    (F32.clamp(((cosine + su * du + sv * dv) * one / F32.max(cosine, 0.1) : F32), 0.0, 1.4) * hollow * hollow : F32), (sun * glinted(card, ((hn - su * hu - sv * hv) * one : F32), (hu * hu + hv * hv + hn * hn : F32)) : F32)}

# how much of the sun itself the light has, 0 in the shade
def direct(+lit: F32) -> F32: F32.clamp(((lit - 0.6) * 2.5 : F32), 0.0, 1.0)

def gleamed(+c: U32, +k: F32) -> U32:
  Util.rgb(Util.screen((c / 65536 : U32), k), Util.screen((c / 256 % 256 : U32), k), Util.screen((c % 256 : U32), k))

# after the sun: the first neighbour read, or none with the occlusion off;
# the sun the face takes and the light's colour from it (hue)
def after_sun(+distant: Bool, +v: U32, +air: F32, +col: U32, +f: F32, +base: U32, +fm: U32, +ox: F32, +oy: F32, +oz: F32,
              +ux: F32, +uz: F32, +ey: F32, +ez: F32, +fu: F32, +fw: F32,
              +hue: Bool, +ndl: F32, +ly: F32, +lamp: F32, +unit: F32, rl: Relief, aon: Bool, r: Array<U32> & F32) -> Array<U32> & U32:
  Relief{+day, +full, +eye, +glint} = rl
  match aon:
    case True{}:
      (w, +lit) = r
      +sun = Sky.sunned(hue, lit, ndl)
      ao(7n, distant, v, air, gleamed(col, (glint * direct(lit) : F32)), f, (sun * (day + (full - day) * direct(lit)) : F32), Sky.light(hue, sun, ly), (lamp * eye : F32), (unit * day : F32), ly, base, fm, 0, 1, 0, ox, oy, oz, ux, uz, ey, ez, fu, fw,
         solid_in(distant, w, base, fm, (ox + ux : F32), oy, (oz + uz : F32)))
    case False{}:
      (w, +lit) = r
      +sun = Sky.sunned(hue, lit, ndl)
      ao_fin(Torch.held(base), v, air, gleamed(col, (glint * direct(lit) : F32)), f, (sun * (day + (full - day) * direct(lit)) : F32), Sky.light(hue, sun, ly), (lamp * eye : F32), (unit * day : F32), ly, base, 0, fu, fw, ox, oy, oz, ux, uz, ey, ez, (w, False{}))

# ---------- the mirror: the world seen in the water's top ----------
# A glance from where the ray met the water or a puddle, along its
# mirrored direction, 32 steps. What it meets gets its skin's colour and
# its face's tone, with no occlusion and no shadow ray:
# ripples and fog blur the rest, and it fades into the sky towards the end
# of the walk's reach. Only a pixel that shows a water top or a puddle
# pays for it. The mirror shows the world where its ray met a block,
# fogged into the sky behind it, and that sky alone where it met none: the
# same arithmetic as before the world was in it, so a miss is the same
# byte.

# a block's colour, lit by tone, but for a grass top with the meadow on: the
# meadow seen from afar at (x, z), t from the eye
def meadow_top(meadow: Bool, +green: U32, +fm: U32, +x: F32, +z: F32, +t: F32, +c: U32, +tone: F32) -> U32:
  match meadow:
    case True{}:
      Util.dim(Grass.afar(green, fm, x, z, t), tone)
    case False{}:
      Util.dim(c, tone)

# The meadow the ray passed from its rim (Ray) to what it met
# (src/grass.bend), lit where it met the blades or else the floor under
# them: in the sun or the shadow of what stands between, fogged and wet
# as there, the fog seen from the eye at height eye; a torch in hand lights
# them as it lights a face it meets square, and the placed ones' g.
def rim_lit(+sc: Camera.Scene, +eye: F32, +ln: Util.Line, +v: U32, +c: U32, +at: F32, +g: F32, +s: F32, +sun: F32, lw: Grass.Meadow, r: Array<U32> & U32) -> Array<U32> & U32:
  Camera.Scene{fl, base, fm, ck, lx, ly, lz, grain} = sc
  Util.Line{ox, oy, oz, dx, dy, dz} = ln
  (w, +green) = r
  +sg = Sky.side(Sky.moon_on(fl), ly)
  +level = Sky.level(Sky.moon_on(fl), ly)
  (w, Grass.over(c, Util.dim(v, Dark.haze(s, Dark.before(Clouds.near(ck), at))), Sky.fog(fl, at, eye, (oy + dy * at : F32)), sun,
    Torch.lamp(Torch.held(base) || (g > 0.0 : F32), Sky.light(Util.on(fl, Looks.hue()), sun, ly),
      (F32.max(Torch.over(Torch.held(base), Clouds.clock(ck), at, 1.0, (level * 0.8 : F32)), (g / (level * 0.8) : F32)) * Torch.night(ly, s) : F32)), (level * s : F32),
    Wet.wetness(Util.on(fl, Looks.wet()), ck), green, dx, dy, dz, (sg * lx : F32), (sg * ly : F32), (sg * lz : F32), lw))

def rim_sunned(+sc: Camera.Scene, +eye: F32, +ln: Util.Line, +v: U32, +c: U32, +at: F32, +x: F32, +z: F32, +g: F32, +s: F32, lw: Grass.Meadow, r: Array<U32> & F32) -> Array<U32> & U32:
  Camera.Scene{fl, base, fm, ck, lx, ly, lz, grain} = sc
  (w, sun) = r
  rim_lit(sc, eye, ln, v, c, at, g, s, sun, lw, Meadow.green(Util.on(fl, Looks.greens()), w, fm, x, z))

def rim_shade(+sc: Camera.Scene, +eye: F32, +ln: Util.Line, +v: U32, +c: U32, +at: F32, +x: F32, +y: F32, +z: F32, +g: F32, lw: Grass.Meadow, r: Array<U32> & F32) -> Array<U32> & U32:
  Camera.Scene{fl, base, fm, ck, lx, ly, lz, grain} = sc
  (w, +m) = r
  +sg = Sky.side(Sky.moon_on(fl), ly)
  rim_sunned(sc, eye, ln, v, c, at, x, z, g, Dark.share(m), lw,
    Clouds.shade(Util.on(fl, Looks.cloud_shadow()), fm, ck, x, y, z, (sg * lx : F32), (sg * ly : F32), (sg * lz : F32),
      shadow_if(Util.on(fl, Looks.shadow()), ((sg * ly : F32) > 0.0 : F32), False{}, w, base, fm, Util.Line{x, y, z, (sg * lx : F32), (sg * ly : F32), (sg * lz : F32)}, Walk.sun_gaps(fl), Walk.wind_of(fl, ck))))

def rim_dark(+sc: Camera.Scene, +eye: F32, +ln: Util.Line, +v: U32, +c: U32, +at: F32, +x: F32, +y: F32, +z: F32, lw: Grass.Meadow, r: Array<U32> & F32) -> Array<U32> & U32:
  Camera.Scene{fl, base, fm, ck, lx, ly, lz, grain} = sc
  (w, +l) = r
  rim_shade(sc, eye, ln, v, c, at, x, y, z, (Torch.glow(l) * burning(fm, ck, x, z) : F32), lw, quad(True{}, w, Layout.dark(), base, x, y, z))

# The light there is the air's, a hundredth over the floor and before a wall:
# on their faces a float's last bit would read the block's, which has none.
def rim_seen(seen: Bool, +sc: Camera.Scene, +eye: F32, +ln: Util.Line, +v: U32, +c: U32, +at: F32, lw: Grass.Meadow, w: Array<U32>) -> Array<U32> & U32:
  match seen:
    case False{}:
      (w, c)
    case True{}:
      Camera.Scene{fl, base, fm, ck, lx, ly, lz, grain} = sc
      Util.Line{ox, oy, oz, dx, dy, dz} = ln
      +e = (at - 0.01 : F32)
      +x = (ox + dx * e : F32)
      +y = (oy + dy * e + 0.01 : F32)
      +z = (oz + dz * e : F32)
      rim_dark(sc, eye, ln, v, c, at, x, y, z, lw, quad(Torch.lights(base), w, Layout.light(), base, x, y, z))

# the word the image lays the sun's shafts over the pixel from (Shafts.air),
# at spot in the array, none for a mirror's ray (0)
def aired(on: Bool, +spot: U32, +air: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  match on:
    case False{}:
      r
    case True{}:
      (w, c) = r
      (Array.set(U32, w, spot, air), c)

# how much of the pixel shows what the ray met, at reach, through the
# blades at the distance at
def air_of(+spot: U32, +oy: F32, +dx: F32, +dy: F32, +dz: F32, +lx: F32, +ly: F32, +lz: F32, +tr: F32, +reach: F32, +at: F32, r: Array<U32> & U32) -> Array<U32> & U32:
  aired((spot > 0 : U32), spot,
    Shafts.air((Sky.side(True{}, ly) * (dx * lx + dy * ly + dz * lz) : F32), tr, F32.min(reach, Shafts.open_air(oy, dy)), at), r)

def rim_met(+sc: Camera.Scene, +eye: F32, +ln: Util.Line, +v: U32, +c: U32, +t1: F32, +spot: U32, +reach: F32, r: Array<U32> & Grass.Meadow) -> Array<U32> & U32:
  Camera.Scene{fl, base, fm, ck, lx, ly, lz, grain} = sc
  Util.Line{ox, oy, oz, dx, dy, dz} = ln
  (w, +lw) = r
  Grass.Meadow{tr, n, lit, s, head, heart, t, hue, low} = lw
  +at = ((t + 0.001 * t1) / (n + 0.001) : F32)
  air_of(spot, oy, dx, dy, dz, lx, ly, lz, tr, reach, at,
    rim_seen((tr < 0.999 : F32) || (low > 0.0 : F32), sc, eye, ln, v, c, at, lw, w))

# the meadow over what the ray met (where on)
def rimmed(on: Bool, +sc: Camera.Scene, +eye: F32, +ln: Util.Line, +rim: F32, +t1: F32, +v: U32, +spot: U32, +reach: F32, r: Array<U32> & U32) -> Array<U32> & U32:
  match on:
    case False{}:
      Camera.Scene{fl, base, fm, ck, lx, ly, lz, grain} = sc
      Util.Line{ox, oy, oz, dx, dy, dz} = ln
      air_of(spot, oy, dx, dy, dz, lx, ly, lz, 1.0, reach, reach, r)
    case True{}:
      Camera.Scene{fl, base, fm, ck, lx, ly, lz, grain} = sc
      (w, +c) = r
      +wet = Wet.wetness(Util.on(fl, Looks.wet()), ck)
      rim_met(sc, eye, ln, v, c, t1, spot, reach,
        Grass.march(Util.on(fl, Looks.wet()), w, base, fm, Clouds.clock(ck), wet, ln, rim, t1))

# the block the mirror's ray met: its skin's colour (a grass top the meadow
# seen from afar), the face's tone, darker when the face is turned from the
# sun, the placed torches' light from the cells before it, and the light of the
# one in hand; over far water the ray walks the far map, to the walk's reach.
# The eye's ray that came through ice (clear) is looked at the same way, but as
# far as the fog, as sharp as the eye is, and where the sun does not come it is
# dark: what ripples hide, ice shows. Ice itself is packed ice's skin to a
# glance, and half as bright: nearer the dark that the eye sees into.
def glance_lit(lit: Bool, +top: Bool, +green: U32, +fm: U32, +x: F32, +z: F32, +t: F32, +c: U32, +tone: F32, +sun: F32, +tint: Sky.Tint, +k: F32) -> U32:
  match lit:
    case False{}:
      Sky.tinted(meadow_top(top, green, fm, x, z, t, c, (tone * sun : F32)), tint)
    case True{}:
      Torch.lit(True{}, meadow_top(top, green, fm, x, z, t, c, tone), sun, tint, k)

def glance_skin(+sky: U32, +top: Bool, +green: U32, +fm: U32, +x: F32, +z: F32, +t: F32, +tone: F32, +sun: F32, +tint: Sky.Tint, +k: F32, +f: F32, r: Array<U32> & Skin.Seen) -> Array<U32> & U32:
  (w, s) = r
  Skin.Seen{rgb, high, su, sv, lit, card} = s
  (w, Util.mix(glance_lit((k > 0.0 : F32), top, green, fm, x, z, t, Skin.greened(rgb, card, high, green), tone, sun, tint, k), sky, f))

def glance_typed(+sky: U32, +fl: U32, +fm: U32, +up: F32, +u: F32, +wf: F32, +x: F32, +z: F32, +t: F32,
                 +tone: F32, +sun: F32, +tint: Sky.Tint, +k: F32, +f: F32, +grain: F32, r: Array<U32> & Stuff) -> Array<U32> & U32:
  (w, stuff) = r
  Stuff{+what, +green} = stuff
  glance_skin(sky, Util.on(fl, Looks.meadow()) && U32.is_eq(what, 0) && (up > 0.0 : F32), green, fm, x, z, t, (tone * Bool.pick(F32, U32.is_eq(what, 12) && Util.on(fl, Looks.ice()), 0.5, 1.0) : F32), sun, tint, k, f,
    Skin.glimpse(w, Util.on(fl, Looks.texture()), Skin.of(what, up), (u + 256.0 : F32), (wf + 256.0 : F32), t, grain))

def glance_fin(+distant: Bool, +word: U32, +sky: U32, +fl: U32, +base: U32, +fm: U32, +hx: F32, +hy: F32, +hz: F32, +up: F32, +u: F32, +wf: F32,
               +px: F32, +pz: F32, +t: F32, +tone: F32, +sun: F32, +tint: Sky.Tint, +lamp: F32, +burn: F32, +unit: F32, +f: F32, +grain: F32, r: Array<U32> & F32) -> Array<U32> & U32:
  (w, +g) = r
  glance_typed(sky, fl, fm, up, u, wf, px, pz, t, tone, sun, tint,
    (F32.max(lamp, (Torch.glow(g) * burn : F32)) * unit : F32), f, grain, stuff_of(distant, w, fl, base, fm, word, hx, hy, hz))

def glance_sunned(+distant: Bool, +word: U32, +sky: U32, +sc: Camera.Scene, +clear: Bool, +f: F32, +t: F32, +s: F32, +ndl: F32, fc: Face, ln: Util.Line, r: Array<U32> & Bool) -> Array<U32> & U32:
  Camera.Scene{fl, base, fm, ck, lx, ly, lz, grain} = sc
  Face{+px, py, +pz, +ax, +ay, +hx, +hy, +hz, cx, cy, cz, +da, u, wf, +tone} = fc
  (w, shut) = r
  +sun = Sky.sunned(Util.on(fl, Looks.hue()), Bool.pick(F32, shut || (ndl <= 0.0 : F32), 0.6, 1.0), ndl)
  +level = Sky.level(Sky.moon_on(fl), ly)
  glance_fin(distant, word, Util.dim(sky, Dark.haze(s, Dark.before(Clouds.near(ck), t))), fl, base, fm, hx, hy, hz, Bool.pick(F32, ay, (0.0 - Util.sign(da) : F32), 0.0),
    (u + Bool.pick(F32, ax, Clouds.corner_z(fm), Clouds.corner_x(fm)) : F32), (wf + Bool.pick(F32, ay, Clouds.corner_z(fm), 0.0) : F32), px, pz, t, (tone * level * s : F32), sun, Sky.light(Util.on(fl, Looks.hue()), sun, ly), Torch.over(Torch.held(base), Clouds.clock(ck), t, da, 1.0), burning(fm, ck, px, pz), (Torch.night(ly, s) / (level * s) : F32),
    f, (grain * Bool.pick(F32, clear, 0.25, 1.0) : F32), fronted(Torch.lights(base), w, Layout.light(), base, ax, ay, ln))

def glance_face(+distant: Bool, +word: U32, +sky: U32, +sc: Camera.Scene, +clear: Bool, +f: F32, +t: F32, +fc: Face, +ln: Util.Line, r: Array<U32> & F32) -> Array<U32> & U32:
  Camera.Scene{fl, base, fm, ck, lx, ly, lz, grain} = sc
  Face{px, py, pz, ax, ay, hx, hy, hz, cx, cy, cz, +da, u, wf, tone} = fc
  (w, m) = r
  +sg = Sky.side(Sky.moon_on(fl), ly)
  +ndl = facing(da, ax, ay, (sg * lx : F32), (sg * ly : F32), (sg * lz : F32))
  glance_sunned(distant, word, sky, sc, clear, f, t, Dark.share(m), ndl, fc, ln,
    shadow_if(clear && Util.on(fl, Looks.shadow()), (ndl > 0.0 : F32), distant, w, base, fm, ln, Walk.sun_gaps(fl), Walk.wind_of(fl, ck)))

# a torch the walk met at p: its look there, in the fog f towards the
# colour v, as bright as its cell
def torch_seen(+burn: F32, +v: U32, +f: F32, +px: F32, +py: F32, +pz: F32, +dx: F32, +dy: F32, +dz: F32, +air: F32, r: Array<U32> & U32) -> Array<U32> & U32:
  (w, m) = r
  (w, Util.mix(Torch.look(burn, px, py, pz, dx, dy, dz), Util.dim(v, Dark.haze(Dark.share(U32.to_f32(m)), air)), f))

def torch_or(torch: Bool, +base: U32, +fm: U32, +ck: Clouds.Now, +v: U32, +f: F32, +ln: Util.Line, +t: F32, r: Array<U32> & U32) -> Array<U32> & U32:
  match torch:
    case False{}:
      r
    case True{}:
      Util.Line{ox, oy, oz, dx, dy, dz} = ln
      (w, c) = r
      +px = (ox + dx * t : F32)
      +py = (oy + dy * t : F32)
      +pz = (oz + dz * t : F32)
      torch_seen(burning(fm, ck, px, pz), v, f, px, py, pz, dx, dy, dz, Dark.before(Clouds.near(ck), t), World.level_at(w, Layout.dark(), base, px, py, pz))

def glance_cell(+distant: Bool, +word: U32, +sky: U32, +sc: Camera.Scene, +clear: Bool, +f: F32, +t: F32, w: Array<U32>, +fc: Face) -> Array<U32> & U32:
  Camera.Scene{fl, base, fm, ck, lx, ly, lz, grain} = sc
  Face{px, py, pz, ax, ay, hx, hy, hz, cx, cy, cz, da, u, wf, tone} = fc
  +sg = Sky.side(Sky.moon_on(fl), ly)
  +ln = ahead(fc, (sg * lx : F32), (sg * ly : F32), (sg * lz : F32))
  glance_face(distant, word, sky, sc, clear, f, t, fc, ln, fronted(True{}, w, Layout.dark(), base, ax, ay, ln))

# Where the mirror's ray met nothing the sky is as bright as the air it ended in,
# the cell it was in a hair before t: in a cave, none. One that came through ice
# went on to the sky itself.
def glance_miss(+clear: Bool, +sky: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (w, m) = r
  (w, Util.dim(sky, Dark.share(U32.to_f32(Bool.pick(U32, clear, 0, m)))))

def glance_look(got: Bool, +distant: Bool, +word: U32, +sky: U32, +sc: Camera.Scene, +ln: Util.Line, +clear: Bool, +f: F32, +hit: U32, +t: F32, w: Array<U32>) -> Array<U32> & U32:
  match got:
    case False{}:
      Camera.Scene{fl, base, fm, ck, lx, ly, lz, grain} = sc
      Util.Line{ox, oy, oz, dx, dy, dz} = ln
      +e = (t - 0.001 : F32)
      glance_miss(clear, sky, World.level_at(w, Layout.dark(), base, (ox + dx * e : F32), (oy + dy * e : F32), (oz + dz * e : F32)))
    case True{}:
      glance_cell(distant, word, sky, sc, clear, f, t, w, face(hit, ln, t))

# The mirror's ray: the eye's own seen in the water, from the eye's image
# o under it, walked from the surface on, far along it, so its distances
# are the eye's and the meadow, the fog and a pixel's width read them as
# the eye's ray's. Past the window's side the far walk takes it on from
# there, t0, which its walk came to, and over far water from the surface.
def glance_past(past: Bool, +clear: Bool, +fm: U32, +ln: Util.Line, +far: F32, +t0: F32, +c: U32, +t: F32, w: Array<U32>) -> Array<U32> & Walk.Met:
  match past:
    case False{}:
      (w, Walk.Met{False{}, 0, c, t, Water.no_water()})
    case True{}:
      Util.Line{ox, oy, oz, dx, dy, dz} = ln
      Walk.run_far(128n, w, fm, ln, t0, Bool.pick(F32, clear, Sky.reach(), (far + Walk.reach_of(28.0, dx, dy, dz) : F32)), False{}, Water.no_water())

def mirror_met(+torch: Bool, +sky: U32, +sc: Camera.Scene, +ln: Util.Line, +clear: Bool, +far: F32, +eye: F32, r: Array<U32> & Walk.Met) -> Array<U32> & U32:
  Camera.Scene{fl, base, fm, ck, lx, ly, lz, grain} = sc
  Util.Line{ox, oy, oz, dx, dy, dz} = ln
  (w, m) = r
  Walk.Met{+distant, +word, +hit, +t, tr} = m
  +f = F32.max(Sky.fog(fl, t, eye, (oy + dy * t : F32)), Bool.pick(F32, clear, 0.0, Water.reach((t - far : F32), dx, dy, dz)))
  torch_or(torch, base, fm, ck, sky, f, ln, t, glance_look((Walk.side_met(hit) > 0 : U32) && Bool.not(torch), distant, word, sky, sc, ln, clear, f, hit, t, w))

# the mirror's walk: what it met, and the meadow it passed over (bit 16),
# without the blades' shadows or the shafts in the air
def mirror_open(+distant: Bool, +clear: Bool, +sky: U32, +sc: Camera.Scene, +ln: Util.Line, +far: F32, +eye: F32, r: Array<U32> & Walk.Ray) -> Array<U32> & U32:
  Camera.Scene{fl, base, fm, ck, lx, ly, lz, grain} = sc
  Util.Line{ox, oy, oz, dx, dy, dz} = ln
  (w, ray) = r
  Walk.Ray{+code, +t, +rim, +rim_end, tr} = ray
  +t0 = (far + Bool.pick(F32, distant, 0.0, Walk.window_exit((ox + dx * far : F32), (oz + dz * far : F32), dx, dz)) : F32)
  rimmed(Util.on(fl, Looks.meadow()) && Util.on(fl, Looks.mirror_meadow()) && (rim >= 0.0 : F32), Camera.Scene{(fl .&. U32.not(Looks.shadow()) : U32), base, fm, ck, lx, ly, lz, grain}, eye, ln,
    rim, F32.min(t, rim_end), sky, 0, 0.0,
    mirror_met(Walk.torch_met(code), sky, sc, ln, clear, far, eye,
      glance_past((Walk.side_met(code) < 1 : U32) && (t > t0 - 0.01 : F32), clear, fm, ln, far, t0, code, t, w)))

# over far water the window has nothing to walk
def mirror_near(distant: Bool, w: Array<U32>, +base: U32, +fl: U32, +ck: Clouds.Now, +ln: Util.Line, +far: F32) -> Array<U32> & Walk.Ray:
  match distant:
    case False{}:
      Walk.walk_from(~False{}, ~False{}, ~False{}, 32n, w, base, fl, Walk.wind_of(fl, ck), ln, far)
    case True{}:
      (w, Walk.Ray{0, far, (0.0 - 1.0 : F32), 0.0, Water.no_water()})

def mirror_walk(+distant: Bool, +sky: U32, +sc: Camera.Scene, +ln: Util.Line, +far: F32, +eye: F32, w: Array<U32>) -> Array<U32> & U32:
  Camera.Scene{fl, base, fm, ck, lx, ly, lz, grain} = sc
  Util.Line{px, py, pz, rx, ry, rz} = ln
  mirror_open(distant, False{}, sky, sc, Util.Line{(px - rx * far : F32), (py - ry * far : F32), (pz - rz * far : F32), rx, ry, rz}, far, eye,
    mirror_near(distant, w, base, fl, ck, ln, far))

def framed(bottom: U32, m: Water.Reflection, r: Array<U32> & U32) -> Array<U32> & Water.Mirror:
  (w, colour) = r
  (w, Water.Mirror{bottom, m, colour})

# the world in the mirror is a look of its own (bit 27 of the camera's
# base); its walk starts a hair over the water, in the air the ray came through
def mirror_world(world: Bool, +distant: Bool, +sc: Camera.Scene, +px: F32, +py: F32, +pz: F32, +far: F32, +eye: F32, +m: Water.Reflection, bottom: U32,
                 r: Array<U32> & U32) -> Array<U32> & Water.Mirror:
  match world:
    case False{}:
      framed(bottom, m, r)
    case True{}:
      Water.Reflection{+rx, +ry, +rz, cosine} = m
      (w, sky) = r
      framed(bottom, m, mirror_walk(distant, sky, sc, Util.Line{px, (py + 0.01 : F32), pz, rx, ry, rz}, far, eye, w))

# the sky behind the mirror at p, along its ray m
def behind(world: Bool, +distant: Bool, +sc: Camera.Scene, +px: F32, +py: F32, +pz: F32, +far: F32, +eye: F32, +m: Water.Reflection, r: Array<U32> & U32) -> Array<U32> & Water.Mirror:
  Camera.Scene{fl, base, fm, ck, lx, ly, lz, grain} = sc
  Water.Reflection{rx, ry, rz, cosine} = m
  (w, bottom) = r
  mirror_world(world, distant, sc, px, py, pz, far, eye, m, bottom,
    Clouds.mirrored(w, fl, fm, ck, Util.Line{px, py, pz, rx, ry, rz}, lx, ly, lz))

# the water's top at p under the rain, whose rings reach it only where no
# block is over its cell, under its column's roof, as the wet reaches a face
def sheltered(+distant: Bool, +sc: Camera.Scene, +rain: F32, +px: F32, +py: F32, +pz: F32, +dx: F32, +dy: F32, +dz: F32, +entry: F32, +oy: F32,
              +bottom: U32, r: Array<U32> & U32) -> Array<U32> & Water.Mirror:
  Camera.Scene{fl, base, fm, ck, lx, ly, lz, grain} = sc
  (w, roof) = r
  behind(Water.mirror_on(base), distant, sc, px, py, pz, entry, oy,
    Water.reflected(Water.ripples_on(fl), base, Clouds.clock(ck), Wet.reached(distant, rain, F32.floor((py - 0.01 : F32)), roof), px, pz, entry, dx, dy, dz),
    (w, bottom))

def mirrored(go: Bool, +distant: Bool, +sc: Camera.Scene, +rain: F32, +ln: Util.Line, +entry: F32, r: Array<U32> & U32) -> Array<U32> & Water.Mirror:
  match go:
    case False{}:
      Util.Line{ox, oy, oz, dx, dy, dz} = ln
      (w, bottom) = r
      (w, Water.Mirror{bottom, Water.flat(dx, dy, dz), 0})
    case True{}:
      Camera.Scene{fl, base, fm, ck, lx, ly, lz, grain} = sc
      Util.Line{ox, oy, oz, dx, dy, dz} = ln
      (w, bottom) = r
      +px = (ox + dx * entry : F32)
      +pz = (oz + dz * entry : F32)
      sheltered(distant, sc, rain, px, (oy + dy * entry : F32), pz, dx, dy, dz, entry, oy, bottom,
        World.roof_of(w, base, F32.to_u32(px), F32.to_u32(pz)))

# ---------- the wet: what the rain leaves on a face (src/wet.bend) ----------
# The air cell's column tells whether the rain reaches the face; a
# puddle's mirror walks the world as the lake's does, with the world in
# the mirror (bit 27 of the base), and any other face mirrors the sky.

def sheened(+v: U32, +f: F32, +soak: F32, +pud: F32, r: Array<U32> & Water.Mirror) -> Array<U32> & U32:
  (w, mi) = r
  Water.Mirror{c, m, shown} = mi
  Water.Reflection{x, y, z, cosine} = m
  (w, Wet.sheen(c, v, f, soak, pud, cosine, shown))

# its mirror stands where the ray met a puddle, and in the air cell's
# middle for the sky alone; the rain's rings fade over 32 blocks, as the
# lake's ripples do
def soaked(+distant: Bool, +wet: F32, +sc: Camera.Scene, +cx: F32, +cy: F32, +cz: F32, +puddly: Bool, +x: F32, +z: F32, +t: F32, +oy: F32,
           m: Water.Reflection, +v: U32, +f: F32, +c: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  Camera.Scene{fl, base, fm, ck, lx, ly, lz, grain} = sc
  (w, roof) = r
  +soak = Wet.reached(distant, wet, cy, roof)
  +pud = Bool.pick(F32, puddly, Wet.puddle(fm, x, z, soak), 0.0)
  sheened(v, f, soak, pud,
    behind((pud > 0.0 : F32) && Water.mirror_on(base), distant, sc,
      Bool.pick(F32, puddly, x, (cx + 0.5 : F32)), Bool.pick(F32, puddly, cy, (cy + 0.5 : F32)), Bool.pick(F32, puddly, z, (cz + 0.5 : F32)),
      t, oy,
      Wet.mirror_of(puddly, base, Clouds.clock(ck), Rain.falling(Util.on(fl, Looks.rain()), ck), x, z, (0.15 * pud * (1.0 - F32.clamp((t / 32.0 : F32), 0.0, 1.0)) : F32), m),
      (w, c)))

# the face soaked, or as it was in a dry world, whose air is not read
def soak(on: Bool, +distant: Bool, +wet: F32, +sc: Camera.Scene, +cx: F32, +cy: F32, +cz: F32, +puddly: Bool, +x: F32, +z: F32, +t: F32, +oy: F32,
         m: Water.Reflection, +v: U32, +f: F32, r: Array<U32> & U32) -> Array<U32> & U32:
  match on:
    case False{}:
      r
    case True{}:
      Camera.Scene{fl, base, fm, ck, lx, ly, lz, grain} = sc
      (w, c) = r
      soaked(distant, wet, sc, cx, cy, cz, puddly, x, z, t, oy, m, v, f, c,
        World.roof_of(w, base, F32.to_u32(cx), F32.to_u32(cz)))

def facing_up(m: Water.Reflection) -> Bool:
  Water.Reflection{x, y, z, cosine} = m
  (y > 0.0 : F32)

# ---------- the edges ----------
# How near an edge that meets the air a place of a face is, along u and along
# v: 0 from `wide` of a block on and 1 at it, under 0 where it lies the axis's
# way. Only the nearer side of each axis is asked, for the block beside this
# one, and only as near as a pixel is narrower than the edge.
type Edge is Data:
  Edge{u: F32, v: F32}

def near_side(+f: F32, +wide: F32, +much: F32, +beside: Bool) -> F32:
  Bool.pick(F32, beside, 0.0, (much * Bool.pick(F32, (f < 0.5 : F32), 1.0, (0.0 - 1.0 : F32)) * F32.max((1.0 - F32.min(f, (1.0 - f : F32)) / wide : F32), 0.0) : F32))

def edge_v(+fu: F32, +fv: F32, +wide: F32, +much: F32, +bu: Bool, r: Array<U32> & Bool) -> Array<U32> & Edge:
  (w, bv) = r
  (w, Edge{near_side(fu, wide, much, bu), near_side(fv, wide, much, bv)})

def edge_u(+distant: Bool, +base: U32, +fm: U32, +x: F32, +y: F32, +z: F32, +fu: F32, +fv: F32, +wide: F32, +much: F32, r: Array<U32> & Bool) -> Array<U32> & Edge:
  (w, bu) = r
  edge_v(fu, fv, wide, much, bu, solid_in(distant, w, base, fm, x, y, z))

def edge_if(go: Bool, w: Array<U32>, +distant: Bool, +base: U32, +fm: U32, +x: F32, +y: F32, +z: F32, +ux: F32, +uz: F32, +ey: F32, +ez: F32,
            +fu: F32, +fv: F32, +wide: F32, +much: F32) -> Array<U32> & Edge:
  match go:
    case False{}:
      (w, Edge{0.0, 0.0})
    case True{}:
      +i = Bool.pick(F32, (fu < 0.5 : F32), (0.0 - 1.0 : F32), 1.0)
      +j = Bool.pick(F32, (fv < 0.5 : F32), (0.0 - 1.0 : F32), 1.0)
      edge_u(distant, base, fm, x, (y + j * ey : F32), (z + j * ez : F32), fu, fv, wide, much, solid_in(distant, w, base, fm, (x + i * ux : F32), y, (z + i * uz : F32)))

# of the block behind a face that looks `out`, 1 or -1, along its axis, past the
# cell (cx, cy, cz) before it, u along (ux, 0, uz) and v along (0, ey, ez), a
# pixel so many blocks wide
def edge(w: Array<U32>, +distant: Bool, +base: U32, +fm: U32, +cx: F32, +cy: F32, +cz: F32, +out: F32, +ux: F32, +uz: F32, +ey: F32, +ez: F32,
         +fu: F32, +fv: F32, +pixel: F32, +wide: F32) -> Array<U32> & Edge:
  +much = F32.clamp((1.5 - pixel / F32.max(wide, 0.001) : F32), 0.0, 1.0)
  edge_if((much > 0.0 : F32) && (F32.min(F32.min(fu, (1.0 - fu : F32)), F32.min(fv, (1.0 - fv : F32))) < wide : F32), w, distant, base, fm,
    (cx + 0.5 - out * uz : F32), (cy + 0.5 - out * ez : F32), (cz + 0.5 - out * ux * ey : F32), ux, uz, ey, ez, fu, fv, wide, much)

# No stone has a razor's edge: by one the relief leans outwards, so that the
# edge takes the light of both its sides.
def leaned(s: Skin.Seen, r: Array<U32> & Edge) -> Array<U32> & Skin.Seen:
  Skin.Seen{rgb, high, su, sv, sun, card} = s
  (w, e) = r
  Edge{+u, +v} = e
  (w, Skin.Seen{rgb, high, (su + 0.8 * u * F32.abs(u) : F32), (sv + 0.8 * v * F32.abs(v) : F32), sun, card})

def edged(+distant: Bool, +base: U32, +fm: U32, +cx: F32, +cy: F32, +cz: F32, +out: F32, +ux: F32, +uz: F32, +ey: F32, +ez: F32, +fu: F32, +fv: F32, +pixel: F32,
          r: Array<U32> & Skin.Seen) -> Array<U32> & Skin.Seen:
  (w, s) = r
  Skin.Seen{rgb, high, su, sv, sun, +card} = s
  leaned(Skin.Seen{rgb, high, su, sv, sun, card}, edge(w, distant, base, fm, cx, cy, cz, out, ux, uz, ey, ez, fu, fv, pixel, Skin.round(card)))

# the skin read, then the light on it, soaked in a wet world; the ground's tops
# (grass, dirt, stone, sand, brick) hold puddles
def skinned(+distant: Bool, +v: U32, +sc: Camera.Scene, +what: U32, +green: U32, +side: Bool, +tone: F32, +f: F32, +cx: F32, +cy: F32, +cz: F32,
            +ux: F32, +uz: F32, +ey: F32, +ez: F32, +fu: F32, +fw: F32, +sx: F32, +sy: F32, +sz: F32, +oy: F32, +lamp: F32,
            +unit: F32, +m: Water.Reflection, +p: Skin.Spot, +up: F32, r: Array<U32> & Skin.Seen) -> Array<U32> & U32:
  Camera.Scene{fl, base, fm, ck, lx, ly, lz, grain} = sc
  Skin.Spot{pu, pv, du, dv, cosine, +t, lu, lv, +ndl, wp, wq, px, plane} = p
  (w, +s) = r
  Skin.Seen{rgb, high, su, sv, lit, card} = s
  +sg = Sky.side(Sky.moon_on(fl), ly)
  +col = meadow_top(Util.on(fl, Looks.meadow()) && U32.is_eq(what, 0) && (up > 0.0 : F32), green, fm, sx, sz, t, Skin.greened(rgb, card, high, green), tone)
  +wet = Wet.wetness(Util.on(fl, Looks.wet()), ck)
  soak(Util.on(fl, Looks.wet()), distant, wet, sc, cx, cy, cz,
    Bool.not(side) && ((what < 4 : U32) || U32.is_eq(what, 6)) && facing_up(m), sx, sz, t, oy, m, v, f,
    after_sun(distant, v, Dark.before(Clouds.near(ck), t), col, f, base, fm, cx, cy, cz, ux, uz, ey, ez, fu, fw,
              Util.on(fl, Looks.hue()), ndl, ly, lamp, unit, relief(s, p, up), Util.on(fl, Looks.occlusion()),
              Clouds.shade(Util.on(fl, Looks.cloud_shadow()), fm, ck, sx, sy, sz, (sg * lx : F32), (sg * ly : F32), (sg * lz : F32), shadow_if(Util.on(fl, Looks.shadow()), (ndl > 0.0 : F32), distant, w, base, fm, Util.Line{sx, sy, sz, (sg * lx : F32), (sg * ly : F32), (sg * lz : F32)}, Walk.sun_gaps(fl), Walk.wind_of(fl, ck)))))

def leafed_fin(at: Skin.At, p: Skin.Spot) -> Skin.Spot:
  Skin.At{u, v} = at
  Skin.Spot{pu, pv, du, dv, cosine, t, lu, lv, ndl, wp, wq, grain, plane} = p
  Skin.Spot{u, v, du, dv, cosine, t, lu, lv, ndl, wp, wq, grain, plane}

# where a leaf block's skin lies under the spot, as the walks that went through
# its holes saw it: the block in the column `slot` of the world at height y
def leafed(leaves: Bool, +wind: U32, +slot: U32, +y: U32, +axis: U32, +p: Skin.Spot) -> Skin.Spot:
  match leaves:
    case False{}:
      p
    case True{}:
      Skin.Spot{+u, +v, du, dv, cosine, t, lu, lv, ndl, wp, wq, grain, plane} = p
      leafed_fin(Leaves.under(wind, slot, y, axis, Util.fracf(u), Util.fracf(v), Util.fracf(Bool.pick(F32, U32.is_eq(axis, 1), v, u))), p)

# ---------- the ice ----------
# The ice is seen into (src/glass.bend). The light on its face first, white's:
# the sun's way, the air's share of the sky and the torches, as a block's is but
# for the face's tone, since what is white in it is lit from all around;
# then the face's own read, the walk through the ice and the water under it,
# what stands in it, and the world's mirror over it.

# a vector of the face's, (u, v) along it and n out of it, in the world's
def world_of(a: Glass.Vec, +ax: Bool, +ay: Bool, +out: F32) -> Util.Line:
  Glass.Vec{+u, +v, +n} = a
  Util.Line{0.0, 0.0, 0.0, Bool.pick(F32, ax, (n * out : F32), u), Bool.pick(F32, ay, (n * out : F32), v), Bool.pick(F32, ax, u, Bool.pick(F32, ay, v, (n * out : F32)))}

def sent(ln: Util.Line) -> Water.Reflection:
  Util.Line{x, y, z, dx, dy, dz} = ln
  Water.Reflection{dx, dy, dz, 1.0}

# where the ray went into the ice, the sky behind it there, in the haze, and
# how much of it all the fog leaves; and whether it is the far map's ice
type Pool is Data:
  Pool{px: F32, py: F32, pz: F32, ax: Bool, ay: Bool, out: F32, oy: F32, v: U32, f: F32, distant: Bool}

# What is known of it once its face is read: the face met, the pool behind it,
# the light on it, white's, what of the sun itself comes to it, and the face's
# own look.
type Iced is Data:
  Iced{sc: Camera.Scene, p: Glass.Pane, o: Pool, e: Noise.Rgb, sun: F32, fc: Glass.Face}

def iced_fin(i: Iced, +col: Noise.Rgb, +mouths: F32, r: Array<U32> & Water.Mirror) -> Array<U32> & U32:
  Iced{sc, Glass.Pane{pu, pv, +d, +l, t, wide, lake}, Pool{px, py, pz, ax, ay, out, oy, +v, +f, distant}, +e, +sun,
    Glass.Face{qu, qv, sa, sb, k, dust, +frost, lines, smooth, +rough}} = i
  (w, mi) = r
  Water.Mirror{c, m, seen} = mi
  (w, Util.mix(Noise.packed(Glass.over(col, Noise.of(seen), e, frost, mouths, d, rough, l, sun)), v, f))

def iced_skin(+i: Iced, col: Noise.Rgb, +mouths: F32, w: Array<U32>) -> Array<U32> & U32:
  Iced{+sc, p, o, +e, sun, fc} = i
  Camera.Scene{fl, base, fm, ck, lx, ly, lz, grain} = sc
  Glass.Pane{pu, pv, +d, l, +t, wide, lake} = p
  Pool{px, py, pz, ax, ay, out, oy, v, f, distant} = o
  Glass.Face{qu, qv, sa, sb, +k, dust, frost, lines, smooth, +rough} = fc
  iced_fin(i, Glass.skin(col, e, mouths, k, t), mouths,
    behind(Water.mirror_on(base), distant, sc, px, (py - 0.01 : F32), pz, t, oy, sent(world_of(Glass.back(d, rough), ax, ay, out)), (w, 0)))

# depth is the way through, of ice alone but under a lake's face
def iced_core(+i: Iced, +end: U32, +depth: F32, +cosr: F32, r: Array<U32> & Glass.Core) -> Array<U32> & U32:
  Iced{sc, +p, o, +e, sun, +fc} = i
  Glass.Pane{pu, pv, d, l, +t, wide, +lake} = p
  Glass.Face{qu, qv, +sa, +sb, +k, dust, frost, lines, smooth, rough} = fc
  (w, core) = r
  Glass.Core{+a, b, c} = core
  +in = Bool.pick(F32, (lake > 0.0 : F32), F32.min(depth, (1.0 / cosr : F32)), depth)
  iced_skin(i, Glass.within(Noise.of(end), e, (depth * 2.0 - in : F32), in, cosr, t, k, sa, sb, lake, a, b, c), Glass.mouths(p, fc, a), w)

# the ray goes on along the eye's, since it straightens where it leaves the ice;
# what stands in the ice it meets along the bent one, which is as deep sooner
def iced_ended(+i: Iced, +depth: F32, r: Array<U32> & U32) -> Array<U32> & U32:
  Iced{sc, +p, o, e, sun, +fc} = i
  Glass.Pane{pu, pv, +d, l, t, wide, lake} = p
  Glass.Face{qu, qv, sa, sb, k, dust, frost, lines, +smooth, rough} = fc
  (w, end) = r
  +bent = Glass.bent(d, smooth)
  +cosr = Glass.steep(bent)
  iced_core(i, end, (depth * Glass.steep(d) / cosr : F32), cosr, Glass.core(p, fc, bent, w))

def iced_end(+i: Iced, +ln: Util.Line, ray: Walk.Ray, r: Array<U32> & U32) -> Array<U32> & U32:
  Iced{sc, Glass.Pane{pu, pv, d, l, t, wide, lake}, Pool{px, py, pz, ax, ay, out, oy, v, f, distant}, e, sun, fc} = i
  Walk.Ray{code, far, rim, rim_end, tr} = ray
  Water.Trace{entry, depth} = tr
  (w, sky) = r
  iced_ended(i, depth, mirror_open(False{}, True{}, sky, sc, ln, t, oy, (w, Walk.Ray{code, far, rim, rim_end, Water.no_water()})))

def iced_met(+i: Iced, +ln: Util.Line, r: Array<U32> & Walk.Ray) -> Array<U32> & U32:
  Iced{Camera.Scene{fl, base, fm, ck, lx, ly, lz, grain}, p, o, e, sun, fc} = i
  (w, ray) = r
  iced_end(i, ln, ray, Clouds.mirrored(w, fl, fm, ck, ln, lx, ly, lz))

def iced_through(+i: Iced, d: Util.Line, w: Array<U32>) -> Array<U32> & U32:
  Iced{Camera.Scene{+fl, base, fm, ck, lx, ly, lz, grain}, Glass.Pane{pu, pv, dd, l, +t, wide, lake}, Pool{px, py, pz, +ax, +ay, +out, oy, v, f, distant}, e, sun, fc} = i
  Util.Line{x, y, z, +rx, +ry, +rz} = d
  +ix = (px - Bool.pick(F32, ax, (0.011 * out : F32), 0.0) : F32)
  +iy = (py - Bool.pick(F32, ay, (0.011 * out : F32), 0.0) : F32)
  +iz = (pz - Bool.pick(F32, ax || ay, 0.0, (0.011 * out : F32)) : F32)
  iced_met(i, Util.Line{(ix - rx * t : F32), (iy - ry * t : F32), (iz - rz * t : F32), rx, ry, rz},
    Walk.walk_from(~True{}, ~False{}, ~True{}, 260n, w, base, fl, Walk.wind_of(fl, ck), Util.Line{ix, iy, iz, rx, ry, rz}, t))

# far off, only the cracks' mouths are read, and then nothing
def iced_crust(+i: Iced, r: Array<U32> & Glass.Patch) -> Array<U32> & U32:
  Iced{sc, p, o, e, sun, fc} = i
  (w, a) = r
  iced_skin(i, Noise.Rgb{0.0, 0.0, 0.0}, Glass.mouths(p, fc, Glass.tapped(a)), w)

def iced_far(seen: Bool, +i: Iced, w: Array<U32>) -> Array<U32> & U32:
  match seen:
    case False{}:
      iced_skin(i, Noise.Rgb{0.0, 0.0, 0.0}, 0.0, w)
    case True{}:
      Iced{sc, p, o, e, sun, fc} = i
      iced_crust(i, Glass.crust(p, fc, w))

def iced_near(near: Bool, +i: Iced, w: Array<U32>) -> Array<U32> & U32:
  match near:
    case False{}:
      Iced{sc, Glass.Pane{pu, pv, d, l, t, wide, lake}, o, e, sun, fc} = i
      iced_far((t < 56.0 : F32), i, w)
    case True{}:
      Iced{sc, Glass.Pane{pu, pv, d, l, t, wide, lake}, Pool{px, py, pz, ax, ay, out, oy, v, f, distant}, e, sun,
        fc} = i
      iced_through(i, world_of(d, ax, ay, out), w)

def iced_faced(sc: Camera.Scene, +p: Glass.Pane, o: Pool, e: Noise.Rgb, sun: F32, +rim: F32, +k: F32, +l: U32, r: Array<U32> & Glass.Patch) -> Array<U32> & U32:
  Glass.Pane{pu, pv, d, lg, +t, wide, lake} = p
  (w, f) = r
  iced_near((t < 34.0 : F32), Iced{sc, p, o, e, sun, Glass.face(p, rim, k, l, f)}, w)

def iced_field(sc: Camera.Scene, +p: Glass.Pane, o: Pool, e: Noise.Rgb, sun: F32, +rim: F32, r: Array<U32> & Glass.Patch) -> Array<U32> & U32:
  Glass.Pane{+pu, +pv, d, lg, t, +wide, lake} = p
  (w, f) = r
  +k = Glass.field(f)
  +l = Skin.level((wide * 128.0 : F32))
  iced_faced(sc, p, o, e, sun, rim, k, l, Glass.patch(w, 9, l, (Glass.pushed_u(pu, k) * 0.5 : F32), (Glass.pushed_v(pv, k) * 0.5 : F32)))

# the light on the face, white's, and what of the sun comes to it; one turned
# from the sun takes it through the block
def iced_lit(+sc: Camera.Scene, +p: Glass.Pane, +o: Pool, +lamp: F32, +unit: F32, +level: F32, +air: F32, +rim: F32, +dark: F32, +g: F32, r: Array<U32> & F32) -> Array<U32> & U32:
  Camera.Scene{fl, base, fm, ck, lx, +ly, lz, grain} = sc
  Glass.Pane{pu, pv, d, Glass.Vec{lu, lv, +ndl}, t, wide, lake} = p
  Pool{px, py, pz, ax, ay, out, oy, v, f, distant} = o
  (w, +lit) = r
  +s = Dark.share(dark)
  +sun = Bool.pick(F32, (ndl <= 0.0 : F32), 0.9, Sky.sunned(Util.on(fl, Looks.hue()), lit, ndl))
  iced_field(sc, p, Pool{px, py, pz, ax, ay, out, oy, Util.dim(v, Dark.haze(s, air)), f, distant},
    Noise.lit(Noise.of(Torch.lit(True{}, 16777215, (level * sun * s : F32), Sky.light(Util.on(fl, Looks.hue()), sun, ly), (F32.max(lamp, (Torch.glow(g) * unit : F32)) * Torch.night(ly, s) * level : F32))), 0.003921569),
    (direct(lit) * s * (1.0 - Clouds.gloom(Clouds.heavy(ck))) : F32), rim, Glass.field_at(p, w))

def iced_shade(+sc: Camera.Scene, +p: Glass.Pane, +o: Pool, +lamp: F32, +unit: F32, +level: F32, +air: F32, +rim: F32, +dark: F32, +ln: Util.Line, r: Array<U32> & F32) -> Array<U32> & U32:
  Camera.Scene{fl, base, fm, ck, lx, ly, lz, grain} = sc
  Glass.Pane{pu, pv, d, Glass.Vec{lu, lv, +ndl}, t, wide, lake} = p
  Pool{+sx, +sy, +sz, ax, ay, out, oy, v, f, distant} = o
  (w, g) = r
  +sg = Sky.side(Sky.moon_on(fl), ly)
  iced_lit(sc, p, o, lamp, unit, level, air, rim, dark, g,
    Clouds.shade(Util.on(fl, Looks.cloud_shadow()), fm, ck, sx, sy, sz, (sg * lx : F32), (sg * ly : F32), (sg * lz : F32),
      shadow_if(Util.on(fl, Looks.shadow()), (ndl > 0.0 : F32), distant, w, base, fm, ln, Walk.sun_gaps(fl), Walk.wind_of(fl, ck))))

def iced_dark(+sc: Camera.Scene, +p: Glass.Pane, +o: Pool, +lamp: F32, +unit: F32, +level: F32, +air: F32, +rim: F32, +ln: Util.Line, r: Array<U32> & F32) -> Array<U32> & U32:
  Camera.Scene{fl, +base, fm, ck, lx, ly, lz, grain} = sc
  Pool{sx, sy, sz, +ax, +ay, out, oy, v, f, distant} = o
  (w, dark) = r
  iced_shade(sc, p, o, lamp, unit, level, air, rim, dark, ln, fronted(Torch.lights(base), w, Layout.light(), base, ax, ay, ln))

def iced(+sc: Camera.Scene, +p: Glass.Pane, +o: Pool, +lamp: F32, +unit: F32, +level: F32, +air: F32, r: Array<U32> & Edge) -> Array<U32> & U32:
  Camera.Scene{fl, +base, fm, ck, +lx, +ly, +lz, grain} = sc
  Pool{sx, sy, sz, +ax, +ay, out, oy, sky, f, distant} = o
  (w, e) = r
  Edge{u, v} = e
  +sg = Sky.side(Sky.moon_on(fl), ly)
  +ln : Util.Line = Util.Line{sx, sy, sz, (sg * lx : F32), (sg * ly : F32), (sg * lz : F32)}
  iced_dark(sc, p, o, lamp, unit, level, air, F32.max(F32.abs(u), F32.abs(v)), ln, fronted(True{}, w, Layout.dark(), base, ax, ay, ln))

# the block's skin read: on a side u runs along x or z and v up, on a top
# along x and z, all of them the world's, so that a skin goes on from block to
# block
def typed_as(ice: Bool, w: Array<U32>, +distant: Bool, +v: U32, +sc: Camera.Scene, +what: U32, green: U32, +side: Bool, +tone: F32, +f: F32, +cx: F32, +cy: F32, +cz: F32,
             +ux: F32, +uz: F32, +ey: F32, +ez: F32, +fu: F32, +fw: F32, +sx: F32, +sy: F32, +sz: F32, +oy: F32, +lamp: F32,
             +unit: F32, +m: Water.Reflection, +p: Skin.Spot, +out: F32, +slot: U32) -> Array<U32> & U32:
  match ice:
    case False{}:
      Camera.Scene{fl, base, fm, ck, lx, ly, lz, grain} = sc
      Skin.Spot{pu, pv, du, dv, cosine, +t, lu, lv, ndl, wp, wq, px, plane} = p
      +up = Bool.pick(F32, side, 0.0, out)
      +end = (U32.is_eq(what, 4) && Bool.not(side) : Bool)
      +h = Util.hash(slot, F32.to_u32(cy), 71)
      skinned(distant, v, sc, what, green, side, tone, f, cx, cy, cz, ux, uz, ey, ez, fu, fw, sx, sy, sz, oy, lamp, unit, m, p, up,
        edged(distant, base, fm, cx, cy, cz, out, ux, uz, ey, ez, fu, fw, (t * grain * 0.0078125 : F32),
          Skin.righted(end, h, Skin.look(w, Util.on(fl, Looks.texture()), Util.on(fl, Looks.relief()), Skin.of(what, up),
            leafed(U32.is_eq(what, 5), Walk.wind_of(fl, ck), slot, F32.to_u32((cy - up : F32)), Bool.pick(U32, side, Bool.pick(U32, (uz > 0.5 : F32), 0, 2), 1), Skin.turned(end, h, p))))))
    case True{}:
      Camera.Scene{fl, +base, fm, +ck, lx, ly, lz, grain} = sc
      Skin.Spot{pu, pv, du, dv, +cosine, +t, lu, lv, +ndl, wp, wq, px, plane} = p
      iced(sc, Glass.Pane{pu, pv, Glass.Vec{du, dv, (0.0 - cosine : F32)}, Glass.Vec{lu, lv, ndl}, t, (t * grain * 0.0078125 / F32.sqrt(F32.max(cosine, 0.05)) : F32), Bool.pick(F32, side, 0.0, 1.0)},
        Pool{sx, sy, sz, (uz > 0.5 : F32), Bool.not(side), out, oy, v, f, distant}, lamp, unit, Sky.level(Sky.moon_on(fl), ly), Dark.before(Clouds.near(ck), t),
        edge(w, distant, base, fm, cx, cy, cz, out, ux, uz, ey, ez, fu, fw, (t * grain * 0.0078125 : F32), Glass.edge()))

def typed(+distant: Bool, +v: U32, +sc: Camera.Scene, +side: Bool, +tone: F32, +f: F32, +cx: F32, +cy: F32, +cz: F32,
          +ux: F32, +uz: F32, +ey: F32, +ez: F32, +fu: F32, +fw: F32, +sx: F32, +sy: F32, +sz: F32, +oy: F32, +lamp: F32,
          +unit: F32, +m: Water.Reflection, +p: Skin.Spot, +out: F32, +slot: U32, r: Array<U32> & Stuff) -> Array<U32> & U32:
  Camera.Scene{fl, base, fm, ck, lx, ly, lz, grain} = sc
  (w, stuff) = r
  Stuff{+what, green} = stuff
  typed_as(U32.is_eq(what, 12) && Util.on(fl, Looks.ice()), w, distant, v, sc, what, green, side, tone, f, cx, cy, cz, ux, uz, ey, ez, fu, fw, sx, sy, sz, oy, lamp, unit, m, p, out, slot)

# the look of the block behind the face: its unit steps of u and w in
# space, where on the face for the blend of the four vertices, the
# shadow ray's start a hair before the face, in c, and the ray mirrored
# by the face, with how flat it meets it
def shade_face(+distant: Bool, w: Array<U32>, +sc: Camera.Scene, +word: U32, +v: U32, +oy: F32, +t: F32, +dx: F32, +dy: F32, +dz: F32, fc: Face) -> Array<U32> & U32:
  Camera.Scene{fl, base, fm, ck, lx, ly, lz, grain} = sc
  Face{+px, +py, +pz, +ax, +ay, +hx, +hy, +hz, +cx, +cy, +cz, +da, +u, +wf, +tone} = fc
  +nudge = Bool.pick(F32, (da > 0.0 : F32), (0.0 - 0.01 : F32), 0.01)
  +sg = Sky.side(Sky.moon_on(fl), ly)
  +level = Sky.level(Sky.moon_on(fl), ly)
  +wx = (px + Clouds.corner_x(fm) + 256.0 : F32)
  +wz = (pz + Clouds.corner_z(fm) + 256.0 : F32)
  typed(distant, v, sc, Bool.not(ay), (tone * level : F32), Sky.fog(fl, t, oy, py),
        cx, cy, cz, Bool.pick(F32, ax, 0.0, 1.0), Bool.pick(F32, ax, 1.0, 0.0), Bool.pick(F32, ay, 0.0, 1.0), Bool.pick(F32, ay, 1.0, 0.0),
        Util.fracf(u), Util.fracf(wf),
        Bool.pick(F32, ax, (px + nudge : F32), px),
        Bool.pick(F32, ay, (py + nudge : F32), py),
        Bool.pick(F32, Bool.not(ax) && Bool.not(ay), (pz + nudge : F32), pz),
        oy, Torch.over(Torch.held(base), Clouds.clock(ck), t, da, level), (burning(fm, ck, px, pz) / level : F32), Water.Reflection{Bool.pick(F32, ax, (0.0 - dx : F32), dx), Bool.pick(F32, ay, (0.0 - dy : F32), dy),
          Bool.pick(F32, Bool.not(ax) && Bool.not(ay), (0.0 - dz : F32), dz), F32.abs(da)},
        Skin.Spot{Bool.pick(F32, ax, wz, wx), Bool.pick(F32, ay, wz, py), Bool.pick(F32, ax, dz, dx), Bool.pick(F32, ay, dz, dy), F32.abs(da), t,
          (sg * Bool.pick(F32, ax, lz, lx) : F32), (sg * Bool.pick(F32, ay, lz, ly) : F32), facing(da, ax, ay, (sg * lx : F32), (sg * ly : F32), (sg * lz : F32)),
          (wx + 0.7 * py : F32), (wz + 256.0 - 0.6 * py : F32), grain,
          ((F32.to_u32((Bool.pick(F32, ax, wx, Bool.pick(F32, ay, py, wz)) + 0.5 : F32)) .&. 255) * 2 + Bool.pick(U32, ax, 1, 0) : U32)}, (0.0 - Util.sign(da) : F32),
        ((F32.to_u32((hx + Clouds.corner_x(fm) + 256.0 : F32)) % 128) * 128 + F32.to_u32((hz + Clouds.corner_z(fm) + 256.0 : F32)) % 128 : U32),
        stuff_of(distant, w, fl, base, fm, word, hx, hy, hz))

# the water over the bed: the wet path's height for an eye in the air,
# whole for a submerged one (its path starts at the eye, not the surface)
def thickness(+entry: F32, +depth: F32, +dy: F32) -> F32:
  Bool.pick(F32, (entry > 0.0 : F32), (depth * F32.abs(dy) : F32), 9.0)

# the bed's light under the water: the caustic, on a block a wet ray met,
# a look of its own (bit 28 of the camera's base), as much of it as of the
# sky's light (s). At night its factor is 1.0 (Sky.daylight is 0 from 0.12
# under the horizon), and the sun's height is the same for every pixel, so
# skipping it there costs no divergence and changes no byte.
def bed(on: Bool, +base: U32, +ck: Clouds.Now, +s: F32, +x: F32, +z: F32, +drop: F32, +dy: F32, +ly: F32, +thick: F32, r: Array<U32> & U32) -> Array<U32> & U32:
  match on:
    case False{}: r
    case True{}:
      (w, c) = r
      (w, Util.dim(c, (1.0 + (Water.caustic(base, Clouds.clock(ck), x, z, drop, dy, ly, thick) - 1.0) * s : F32)))

# ---------- the surface seen from under the water ----------
# A ray from a submerged eye that leaves the water up, with the look on
# (Looks.underside), shows the surface where it leaves, not what its straight
# walk met: Snell's window, the world out of the water along the bent ray
# as the lake's mirror walks it (`behind`), the rain falling in it, and
# past the window the underside's mirror, the world under the water seen
# in it. Fresnel weighs the two, a mirror at the window's edge. A ray
# that met a block under the water has a wet path its hit's distance long,
# less a rounding of its sum: it left the water only 0.01 short of the hit.
def rises(+fl: U32, +dy: F32, +t: F32, +entry: F32, +depth: F32) -> Bool:
  Util.on(fl, Looks.underside()) && (depth > 0.0 : F32) && (entry <= 0.0 : F32) && (dy > 0.0 : F32) && ((depth + 0.01 : F32) < t : F32)

def shown(r: Array<U32> & Water.Mirror) -> Array<U32> & U32:
  (w, m) = r
  Water.Mirror{bottom, x, colour} = m
  (w, colour)

def weighed(+f: F32, +ink: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (w, c) = r
  (w, Util.mix(c, ink, f))

# the underside's mirror: a glance down from the surface, what it met
# lit as deep as it lies and fogged by the water it went through, the
# deep water's colour where it met nothing
def under_lit(+light: F32, +fog: F32, +ink: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (w, c) = r
  (w, Util.mix(Util.dim(c, light), ink, fog))

def underside(+sc: Camera.Scene, +s: F32, +below: Util.Line, r: Array<U32> & Walk.Ray) -> Array<U32> & U32:
  Camera.Scene{fl, base, fm, ck, lx, ly, lz, grain} = sc
  Util.Line{px, py, pz, rx, ry, rz} = below
  (w, ray) = r
  Walk.Ray{+code, +t, rim, rim_end, tr} = ray
  +down = Water.drop(py, (py + ry * t : F32))
  +ink = Water.colour(ly)
  under_lit(Water.light(down), Water.opacity(False{}, t), Water.ink_at(Util.dim(ink, s), ly, s, down),
    glance_look((Walk.side_met(code) > 0 : U32), False{}, 0, ink, sc, below, False{}, Water.reach(t, rx, ry, rz), code, t, w))

# the rain past the surface over a submerged eye, about the bent ray
def rained(+sc: Camera.Scene, +out: Util.Line, +c: U32, r: Array<U32> & Rain.Drops) -> Array<U32> & U32:
  Camera.Scene{fl, base, fm, ck, lx, ly, lz, grain} = sc
  (w, +d) = r
  (w, Rain.fall(Rain.some(d), d, Clouds.clock(ck), base, out, 12.0, 12.0, 1.0, ly, c))

def raining(+sc: Camera.Scene, +rain: F32, +out: Util.Line, r: Array<U32> & U32) -> Array<U32> & U32:
  Camera.Scene{fl, base, fm, ck, lx, ly, lz, grain} = sc
  (w, c) = r
  rained(sc, out, c, Rain.about((rain > 0.0 : F32), w, rain, ck, fm, base, out, 0.0))

def window(inside: Bool, +sc: Camera.Scene, +rain: F32, +px: F32, +py: F32, +pz: F32, +tx: F32, +ty: F32, +tz: F32, +ct: F32, r: Array<U32> & U32) -> Array<U32> & U32:
  match inside:
    case False{}:
      r
    case True{}:
      Camera.Scene{fl, base, fm, ck, lx, ly, lz, grain} = sc
      (w, +mirror) = r
      weighed(Water.fresnel(Water.fresnel_on(fl), ct), mirror,
        raining(sc, rain, Util.Line{px, py, pz, tx, ty, tz},
          shown(behind(Water.mirror_on(base), False{}, sc, px, py, pz, 0.0, py,
            Water.Reflection{tx, ty, tz, ct}, (w, 0)))))

def looked_out(+sc: Camera.Scene, +s: F32, +rain: F32, +px: F32, +py: F32, +pz: F32, u: Water.Underside, w: Array<U32>) -> Array<U32> & U32:
  Camera.Scene{fl, base, fm, ck, lx, ly, lz, grain} = sc
  Water.Underside{+tx, +ty, +tz, +ct, +rx, +ry, +rz} = u
  window((ct > 0.0 : F32), sc, rain, px, py, pz, tx, ty, tz, ct,
    underside(sc, s, Util.Line{px, py, pz, rx, ry, rz}, Walk.walk_from(~False{}, ~False{}, ~False{}, 24n, w, base, 0, 0, Util.Line{px, (py - 0.01 : F32), pz, rx, ry, rz}, 0.0)))

# the rain's rings reach the surface where no block is over it, as over the
# lake
def surfaced(+sc: Camera.Scene, +s: F32, +rain: F32, +px: F32, +py: F32, +pz: F32, +dx: F32, +dy: F32, +dz: F32, +depth: F32, r: Array<U32> & U32) -> Array<U32> & U32:
  Camera.Scene{fl, base, fm, ck, lx, ly, lz, grain} = sc
  (w, roof) = r
  looked_out(sc, s, rain, px, py, pz,
    Water.refracted(Water.ripples_on(fl), base, Clouds.clock(ck), Wet.reached(False{}, rain, F32.floor((py - 0.01 : F32)), roof), px, pz, depth, dx, dy, dz), w)

# what the ray showed past its water: the surface over a submerged eye, the
# sky, or the block its walk met
def beyond(out: Bool, sky: Bool, +s: F32, +rain: F32, +sc: Camera.Scene, +depth: F32, +distant: Bool, +word: U32, w: Array<U32>, +v: U32,
           +ln: Util.Line, +hit: U32, +t: F32, +gl: U32) -> Array<U32> & U32:
  match out:
    case True{}:
      Camera.Scene{fl, base, fm, ck, lx, ly, lz, grain} = sc
      Util.Line{ox, oy, oz, dx, dy, dz} = ln
      +px = (ox + dx * depth : F32)
      +pz = (oz + dz * depth : F32)
      surfaced(sc, s, rain, px, (oy + dy * depth : F32), pz, dx, dy, dz, depth,
        World.roof_of(w, base, F32.to_u32(px), F32.to_u32(pz)))
    case False{}:
      match sky:
        case True{}:
          Camera.Scene{fl, base, fm, ck, lx, ly, lz, grain} = sc
          Clouds.above(w, gl, fm, ck, v, ln, lx, ly, lz)
        case False{}:
          Camera.Scene{fl, base, fm, ck, lx, ly, lz, grain} = sc
          Util.Line{ox, oy, oz, dx, dy, dz} = ln
          shade_face(distant, w, Camera.Scene{gl, base, fm, ck, lx, ly, lz, grain}, word, v, oy, t, dx, dy, dz, face(hit, ln, t))

# What the ray met, under the water it went through: the window's hit or
# the far walk's (distant), the water's surface met by either, and its
# mirror walked where the surface was met.
def seen_lit(+distant: Bool, +mirror_far: Bool, +word: U32, +hitw: U32, +top: Bool, +v: U32, +sc: Camera.Scene, +ln: Util.Line, +t: F32, +tr: Water.Trace, +g: F32,
             r: Array<U32> & F32) -> Array<U32> & U32:
  Camera.Scene{fl, base, fm, ck, lx, ly, lz, grain} = sc
  Util.Line{ox, oy, oz, dx, dy, dz} = ln
  Water.Trace{entry, depth} = tr
  (w, +m) = r
  +s = Dark.share(m)
  +wet = (depth > 0.0 : F32)
  +got = (Walk.side_met(hitw) > 0 : U32)
  +out = wet && rises(fl, dy, t, entry, depth)
  +ground_flags = Bool.pick(U32, wet, (fl .&. U32.not((Looks.fog() .|. Looks.height_fog() .|. Looks.wet() : U32)) : U32), fl)
  +rain = Rain.falling(Util.on(fl, Looks.rain()), ck)
  Water.shade(wet, fl, Util.dim(v, Dark.haze(s, Dark.before(Clouds.near(ck), entry))), Torch.ink(Torch.held(base) || (g > 0.0 : F32), Util.dim(Water.colour(ly), s), Water.colour(1.0), (F32.max(Torch.over(Torch.held(base), Clouds.clock(ck), entry, 1.0, 1.0), g) * Torch.night(ly, s) : F32)), s, oy, dy, ly, top, t, got && Bool.not(out), tr,
    mirrored(wet && top && Water.reflection_on(fl), mirror_far, sc, rain, ln, entry,
      bed(wet && got && Water.caustic_on(base) && (ly > (0.0 - 0.12 : F32) : F32), base, ck, s, (ox + dx * t : F32), (oz + dz * t : F32), Water.drop(Water.over(entry, oy, dy, s), (oy + dy * t : F32)), dy, ly, thickness(entry, depth, dy),
        beyond(out, Bool.not(got), s, rain, sc, depth, distant, word, w, v, ln, hitw, t, ground_flags))))

# the two lights on the water's top, where the ray went in
def seen_dark(+distant: Bool, +mirror_far: Bool, +word: U32, +hitw: U32, +top: Bool, +v: U32, +sc: Camera.Scene, +ln: Util.Line, +t: F32, +tr: Water.Trace, +wet: Bool,
              +x: F32, +y: F32, +z: F32, r: Array<U32> & F32) -> Array<U32> & U32:
  Camera.Scene{fl, base, fm, ck, lx, ly, lz, grain} = sc
  (w, l) = r
  seen_lit(distant, mirror_far, word, hitw, top, v, sc, ln, t, tr, (Torch.glow(l) * burning(fm, ck, x, z) : F32), quad(wet, w, Layout.dark(), base, x, y, z))

def seen(+distant: Bool, +mirror_far: Bool, +word: U32, +hitw: U32, +top: Bool, +v: U32, +sc: Camera.Scene, +ln: Util.Line, +t: F32, +tr: Water.Trace,
         w: Array<U32>) -> Array<U32> & U32:
  Camera.Scene{fl, base, fm, ck, lx, ly, lz, grain} = sc
  Util.Line{ox, oy, oz, dx, dy, dz} = ln
  Water.Trace{entry, depth} = tr
  +e = (F32.max(entry, 0.0) + F32.min(0.01, (depth * 0.5 : F32)) : F32)
  +x = (ox + dx * e : F32)
  +y = (oy + dy * e : F32)
  +z = (oz + dz * e : F32)
  +wet = (depth > 0.0 : F32)
  seen_dark(distant, mirror_far, word, hitw, top, v, sc, ln, t, tr, wet, x, y, z,
    quad(Torch.lights(base) && wet, w, Layout.light(), base, x, y, z))

# what the ray met past the window's walk, which left it at t0 with the
# trace of its water: the far walk's hit, under the water both crossed. A
# miss's distance is t0: the far walk's says nothing, and the water's ink
# is read at it.
def from_far(+t0: F32, r: Array<U32> & Walk.Met) -> Array<U32> & Walk.Met:
  (w, m) = r
  Walk.Met{distant, word, +hit, +t, tr} = m
  (w, Walk.Met{distant, word, hit, Bool.pick(F32, (Walk.side_met(hit) > 0 : U32), t, t0), tr})

# a hit and the surface over a submerged eye stay in the window; a ray its
# walk let go on walks the far map
def after_walk(near: Bool, +c: U32, +fl: U32, +fm: U32, +ln: Util.Line, +t: F32, tr: Water.Trace, w: Array<U32>) -> Array<U32> & Walk.Met:
  match near:
    case True{}:
      (w, Walk.Met{False{}, 0, c, t, tr})
    case False{}:
      Util.Line{ox, oy, oz, dx, dy, dz} = ln
      from_far(t, Walk.run_far(128n, w, fm, ln, F32.min(t, Walk.window_exit(ox, oz, dx, dz)), Sky.reach(), Util.on(fl, Looks.water()), tr))

# the look of what the ray met, a torch's stick before the rest; the
# water's surface is the far walk's where the window's stayed dry (dry)
def met_look(+dry: Bool, +c: U32, +v: U32, +sc: Camera.Scene, +ln: Util.Line, r: Array<U32> & Walk.Met) -> Array<U32> & U32:
  Camera.Scene{fl, base, fm, ck, lx, ly, lz, grain} = sc
  Util.Line{ox, oy, oz, dx, dy, dz} = ln
  (w, m) = r
  Walk.Met{+distant, +word, +hit, +t, tr} = m
  torch_or(Walk.torch_met(c), base, fm, ck, v, Sky.fog(fl, t, oy, (oy + dy * t : F32)), ln, t,
    seen(distant, distant && dry, word, hit, Water.top(c) || (distant && dry), v, sc, ln, t, tr, w))

# The grass stands from the rim to its end, what the ray met or the
# water it went into, which hides what it holds. A ray that met nothing has
# no end: its t is only where the walk let it go.
def shade(+v: U32, +sc: Camera.Scene, +ln: Util.Line, +spot: U32, r: Array<U32> & Walk.Ray) -> Array<U32> & U32:
  Camera.Scene{fl, base, fm, ck, lx, ly, lz, grain} = sc
  Util.Line{ox, oy, oz, dx, dy, dz} = ln
  (w, ray) = r
  Walk.Ray{+c, +t, +rim, +rim_end, +tr} = ray
  Water.Trace{entry, depth} = tr
  +met = (Walk.side_met(c) > 0 : U32)
  +end = Bool.pick(F32, (depth > 0.0 : F32), entry, Bool.pick(F32, met, t, Sky.reach()))
  rimmed(Util.on(fl, Looks.meadow()) && (rim >= 0.0 : F32),
    sc, oy, ln, rim, F32.min(rim_end, end), v, spot, end,
    met_look((depth <= 0.0 : F32), c, v, sc, ln,
      after_walk(met || rises(fl, dy, t, entry, depth), c, fl, fm, ln, t, tr, w)))

# the walk of the window, a copy of it for each of its waters: none,
# full cells alone, and partial ones too
def walked(on: Bool, part: Bool, w: Array<U32>, +base: U32, +fl: U32, +ck: Clouds.Now, +ln: Util.Line) -> Array<U32> & Walk.Ray:
  match on:
    case False{}:
      Walk.eye(~False{}, ~False{}, w, base, fl, Walk.wind_of(fl, ck), ln)
    case True{}:
      match part:
        case False{}:
          Walk.eye(~True{}, ~False{}, w, base, fl, Walk.wind_of(fl, ck), ln)
        case True{}:
          Walk.eye(~True{}, ~True{}, w, base, fl, Walk.wind_of(fl, ck), ln)

# a pixel's ray: the eye stands under the world's top, over the window's
# middle, so it starts among the window's columns (Player.step_bump)
def shoot(w: Array<U32>, +sc: Camera.Scene, +ln: Util.Line, +v: U32, +spot: U32) -> Array<U32> & U32:
  Camera.Scene{fl, base, fm, ck, lx, ly, lz, grain} = sc
  shade(v, sc, ln, spot,
    walked(Util.on(fl, Looks.water()), Util.on(base, Looks.partial()), w, base, fl, ck, ln))

def lensed(+seen: F32, +u: F32, +v: F32, +dx: F32, +dy: F32, +dz: F32, +fx: F32, +fy: F32, +fz: F32,
           +rx: F32, +rz: F32, +ex: F32, +ey: F32, +ez: F32, +lx: F32, +ly: F32, +lz: F32, r: Array<U32> & U32) -> Array<U32> & U32:
  (w, +c) = r
  (w, Lens.through(c, seen, u, v, dx, dy, dz, fx, fy, fz, rx, rz, ex, ey, ez, lx, ly, lz))

def shade_aim(+cam: Camera.Cam, +u: F32, +v: F32, +spot: U32, w: Array<U32>, a: Camera.Aim) -> Array<U32> & U32:
  Camera.Cam{ox, oy, oz, yaw, pit, rw, rh, seen, sc} = cam
  Camera.Scene{fl, base, fm, ck, lx, ly, lz, grain} = sc
  Camera.Aim{+dx, +dy, +dz, +fx, +fy, +fz, +rx, +rz, +ex, +ey, +ez} = a
  lensed(seen, u, v, dx, dy, dz, fx, fy, fz, rx, rz, ex, ey, ez, lx, ly, lz,
    shoot(w, sc, Util.Line{ox, oy, oz, dx, dy, dz}, Clouds.sky(fl, ck, dx, dy, dz, lx, ly, lz), spot))

# the pixel's colour, and at spot the word its shafts are laid from (aired)
def shade_px(+cam: Camera.Cam, w: Array<U32>, +pxi: U32, +pyi: U32, +spot: U32) -> Array<U32> & U32:
  Camera.Cam{px, py, pz, yaw, pit, rw, rh, seen, sc} = cam
  +u = Camera.p2f(pxi, rw, rh)
  +v = Camera.p2f(pyi, rh, rh)
  shade_aim(cam, u, v, spot, w, Camera.aim(yaw, pit, u, v))

# The camera with how much of the day's light the air about its eye takes,
# found on the host once a frame, for the haze (Dark.before). Under the sea's
# height open air is a pit's, whose haze ends with it: it counts for none.
def breathed_fin(+cam: Camera.Cam, r: Array<U32> & F32) -> Array<U32> & Camera.Cam:
  Camera.Cam{px, +py, pz, yaw, pit, rw, rh, seen, Camera.Scene{fl, base, fm, Clouds.Now{clock, weather, wet, air}, lx, ly, lz, grain}} = cam
  (w, m) = r
  (w, Camera.Cam{px, py, pz, yaw, pit, rw, rh, seen, Camera.Scene{fl, base, fm, Clouds.Now{clock, weather, wet, (Dark.share(m) * F32.clamp(((py - Heights.level()) * 0.25 + 1.0 : F32), 0.0, 1.0) : F32)}, lx, ly, lz, grain}})

def breathed(r: Array<U32> & Camera.Cam) -> Array<U32> & Camera.Cam:
  (w, +cam) = r
  Camera.Cam{px, py, pz, yaw, pit, rw, rh, seen, Camera.Scene{fl, base, fm, ck, lx, ly, lz, grain}} = cam
  breathed_fin(cam, quad(True{}, w, Layout.dark(), base, px, py, pz))

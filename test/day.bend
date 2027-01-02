import Base
import ../src/camera.bend as Camera
import ../src/walk.bend as Walk
import ./lib.bend as Lib
import ../src/day.bend as Day
import ../src/inventory.bend as Inventory
import ../src/sky.bend as Sky
import ../src/render.bend as Render
import ../src/looks.bend as Looks
import ../src/world.bend as World
import ../src/heights.bend as Heights
import ../src/layout.bend as Layout
import ../src/player.bend as Player
import ../src/save.bend as Save
import ../src/clouds.bend as Clouds
import ../src/rain.bend as Rain
import ../src/wet.bend as Wet
import ../src/util.bend as Util
import ../src/water.bend as Water
import ../src/lens.bend as Lens
import ../src/shafts.bend as Shafts
import ../src/torch.bend as Torch

def blocked(r: Array<U32> & Bool) -> Bool:
  (w, got) = r
  got

# Each blocker is five cells away, beyond the initial cell and in range
# of the glance, which never goes down: the light never does. Reversing
# the ray must leave it behind.
def probe(+x: U32, +y: U32, +z: U32, +dx: F32, +dy: F32, +dz: F32) -> Bool:
  w = Array.set(U32, [0 : U32^Layout.depth()], World.sec_at(0, x, 0, z), U32.shln(1, U32.to_nat(y)))
  blocked(Walk.shadow_fin(False{}, 0, 64.5, 10.5, 64.5, dx, dy, dz, Walk.run_glance(23.0, w, 0, Util.Line{64.5, 10.5, 64.5, dx, dy, dz}, 0, 0)))

def white(t: Sky.Tint) -> Bool:
  Sky.Tint{r, g, b} = t
  F32.is_eq(r, 1.0) && F32.is_eq(g, 1.0) && F32.is_eq(b, 1.0)

# how much redder than blue a light is
def warmth(t: Sky.Tint) -> F32:
  Sky.Tint{r, g, b} = t
  (r - b : F32)

def seen_in(r: Array<U32> & Camera.Cam) -> F32:
  (w, cam) = r
  Camera.Cam{px, py, pz, yaw, pit, rw, rh, seen, Camera.Scene{fl, base, fm, Clouds.Now{clock, weather, wet, air}, lx, ly, lz}} = cam
  seen

# a world of one slab, 8 x 8 blocks at the height y from (x, z)
def slab(n: Nat, +x: U32, +y: U32, +z: U32, w: World.World) -> Array<U32>:
  match n:
    case 0n:
      World.W{ring, meta} = w
      ring
    case 1n+ +k:
      +i = U32.from_nat(k)
      slab(k, x, y, z, World.edit(w, (x + i / 8 : U32), (z + i % 8 : U32), y, True{}, 2))

def under_slab(+x: U32, +y: U32, +z: U32) -> Array<U32>:
  slab(64n, x, y, z, World.bare(Layout.depth(), 0, 0))

# how much of the fixed sun (0.48, 0.8, 0.36) an eye at (64.5, 10.5, 64.5)
# of the world w sees, the lens on with the flags more; with the day's
# cycle (33554432) at night, of the moon, at the same place in the sky
def eye_sun(w: Array<U32>, +more: U32) -> F32:
  seen_in(Lens.sighted(w, Camera.camera(64.5, 10.5, 64.5, 0.0, 0.0, 0, 0, 0, 0,
    (524288 + more : U32), 64, 64, (524288 + Day.morning() : U32))))

def shafts_fin(r: Array<U32> & U32) -> U32:
  (w, bits) = r
  bits

# a pixel towards the body in the morning's haze, tr of it showing what its
# ray met at d, the rest blades
def hazed(+ly: F32, +prof: U32, +tr: F32, +d: F32, +blades: F32) -> U32:
  Shafts.over(Shafts.haze(True{}, Clouds.weather(Day.morning()), ly), prof, Shafts.air(1.0, tr, d, blades), 123456)

# the shafts along the ray from an eye at y 20 of the world w straight
# ahead, level, under the fixed sun, the clouds' shadows off
def shafts_in(w: Array<U32>) -> U32:
  shafts_fin(Shafts.corner(Camera.camera(64.5, 20.0, 64.5, 0.0, 0.0, 0, 0, Looks.all_base(), 0, 0, 64, 64, 0), w, 32, 32))

def clock(g: Player.Game) -> U32:
  Player.G{w, Player.Me{px, py, pz, yaw, pit, vy, held, edge, sel, res, t, bag}} = g
  t

def restored(r: Player.Game & String) -> U32:
  (g, text) = r
  clock(Save.parse(String.lines(text), Player.res512()))

def fixture(t: U32) -> Player.Game:
  Player.G{World.bare(Layout.depth(), 1048512, 1048512),
    Player.Me{64.5, 30.0, 64.5, 0.0, 0.0, 0.0, 0, 0, 0, Player.res512(), t, Inventory.empty()}}

# the game after n frames of `ms` each from the clock's `t`, as main.bend
# steps it: the steps due, and where the player stood before the last
def framed(n: Nat, +ms: Nat, +t: Nat, r: Player.Spot & Player.Game) -> Player.Spot & Player.Game:
  match n:
    case 0n:
      r
    case 1n+m:
      (from, g) = r
      +now = (t + ms : Nat)
      framed(m, ms, now, Player.steps(Day.due(t, now), from, g))

# where a walk of a second ends, W held, as the save writes it
def told(r: Player.Spot & Player.Game) -> Player.Game & String:
  (from, g) = r
  Save.text(g)

def ended(r: Player.Game & String) -> String:
  (g, s) = r
  s

def walked(n: Nat, ms: Nat) -> String:
  ended(told(framed(n, ms, 0n, (Player.Spot{64.5, 30.0, 64.5}, Player.on_key(fixture(0), 119, True{})))))

def same_walk(n: Nat, ms: Nat) -> Bool:
  String.eq(walked(n, ms), walked(1000n, 1n))

# the highest the eye of a player who jumps from a block three under the
# world's top stands
def highest(n: Nat, +top: F32, r: Player.Spot & Player.Game) -> F32:
  match n:
    case 0n:
      top
    case 1n+m:
      (Player.Spot{x, y, z}, g) = r
      highest(m, F32.max(top, y), Player.steps(1n, Player.Spot{x, 0.0, z}, g))

def stood(g: Player.Game) -> Player.Game:
  Player.G{w, Player.Me{px, py, pz, yaw, pit, vy, held, edge, sel, res, t, bag}} = g
  Player.G{World.edit(w, 64, 64, (Heights.top() - 3 : U32), True{}, 6), Player.Me{px, (Heights.roof() - 0.5 : F32), pz, yaw, pit, vy, held, edge, sel, res, t, bag}}

# where along z the player is
def ahead(r: Player.Spot & Player.Game) -> F32:
  (from, g) = r
  Player.G{w, Player.Me{px, py, pz, yaw, pit, vy, held, edge, sel, res, t, bag}} = g
  pz

def shown(r: Array<U32> & U32) -> U32:
  (w, c) = r
  c

def amount(r: Array<U32> & F32) -> F32:
  (w, x) = r
  x

def clouds_map() -> Array<U32>:
  Clouds.load(256n, [0 : U32^Layout.depth()], 0)

# a world whose every word is `word`, but for the clouds' columns the wind
# has brought over (64.5, 64.5) on the second morning
def clouded(word: U32) -> Array<U32>:
  Clouds.load(3n, [word : U32^Layout.depth()], 52)

# a ray from the eye at (64.5, 30, 64.5) of a window whose corner is 0
# mod 256, and the same ray from a window 10 columns further along x
def cloud_at(+fm: U32, +ox: F32, +dx: F32, +dy: F32, +dz: F32) -> U32:
  shown(Clouds.over(True{}, clouds_map(), fm, Wet.now(154747), 12345, Util.Line{ox, 30.0, 64.5, dx, dy, dz}, 0.48, 0.8, 0.36, 1.0, 6789))

# the march's step at the slab's bottom over the column x along a line of
# the clouds' columns, the bias a little under the broad octaves there, so
# that its height is far from both ends
def step_over(w: Array<U32>, +x: F32) -> Array<U32> & Clouds.Cover:
  +z = (x * 0.61 : F32)
  Clouds.coverage(w, x, z, 2.0, (0.0 - 1.5 : F32), 0.0, 1.0, 1.0, (Clouds.broad(x, z) - 0.14 : F32), 0.0)

# those steps along the line against the octaves the map holds: the broad
# within a byte's step, here and towards the sun, the fine within what
# blending between columns loses of its smaller cells
def agrees(n: Nat, +x: F32, +ok: Bool, r: Array<U32> & Clouds.Cover) -> Bool:
  match n:
    case 0n:
      ok
    case 1n+k:
      (w, cv) = r
      Clouds.Cover{+e, a, +lit} = cv
      +z = (x * 0.61 : F32)
      +b = (Clouds.broad(x, z) - 0.14 : F32)
      +c = Clouds.height((b + 0.025 + Clouds.fine(x, z) : F32), b)
      +good = Lib.near(e, (c * 12.0 : F32), 0.5) && Lib.near(lit, F32.clamp((0.25 + 0.75 * F32.exp((c * (0.0 - 3.0) : F32))
        + 1.2 * (0.49 - Clouds.height(Clouds.broad(Clouds.wrap((x + 2.0 : F32)), Clouds.wrap((z - 1.5 : F32))), b)) : F32), 0.0, 1.0), 0.05)
      agrees(k, (x + 1.37 : F32), ok && good, step_over(w, (x + 1.37 : F32)))

# the clouds the same eye's mirror, on the water at 12, shows
def glimpse_at(+fm: U32, +ox: F32, +dx: F32, +dy: F32, +dz: F32) -> U32:
  shown(Clouds.glimpsed(True{}, clouds_map(), fm, Wet.now(154747), 12345, Util.Line{ox, 12.0, 64.5, dx, dy, dz}, 0.48, 0.8, 0.36, 1.0, 6789))

def fixed(+dx: F32, +dy: F32, +dz: F32) -> Bool:
  U32.is_eq(cloud_at(0, 64.5, dx, dy, dz), cloud_at(2560, 54.5, dx, dy, dz))
    && U32.is_eq(glimpse_at(0, 64.5, dx, dy, dz), glimpse_at(2560, 54.5, dx, dy, dz))

# the sun's disc, looked at on the day t, with the clouds' looks or not
def sun_seen(on: Bool, +t: U32) -> U32:
  Clouds.heavens(on, 134217728, Wet.now(t), 12345, 0.48, 0.8, 0.36, 0.48, 0.8, 0.36)

# the sun's light at the clock t on the column x of a row, in a block's
# shadow or not
def sun_at(on: Bool, w: Array<U32>, +t: U32, +x: F32, dark: Bool) -> Array<U32> & F32:
  Clouds.shade(on, 0, Wet.now(t), x, 20.0, 64.5, 0.0, 1.0, 0.0, (w, dark))

# the sun's light on the ground along a row of columns (r, at x): the
# least of it, and whether every column's lies between a heavy cloud's
# and the open's
def shaded(n: Nat, +x: F32, +least: F32, +ok: Bool, r: Array<U32> & F32) -> F32 & Bool:
  match n:
    case 0n:
      (least, ok)
    case 1n+k:
      (w, +s) = r
      shaded(k, (x + 3.0 : F32), F32.min(least, s), ok && (s >= 0.55 : F32) && (s <= 1.0 : F32), sun_at(True{}, w, 154747, (x + 3.0 : F32), False{}))

def row(r: F32 & Bool) -> Bool:
  (least, ok) = r
  ok && (least < 0.95 : F32)

def same(+a: F32, r: Array<U32> & F32) -> Array<U32> & Bool:
  (w, b) = r
  (w, Lib.near(a, b, 0.005))

def later(+x: F32, r: Array<U32> & F32) -> Array<U32> & Bool:
  (w, +s) = r
  same(s, sun_at(True{}, w, 20480, (x + 10.0 : F32), False{}))

# the ground's sun along a row (r, at x so far), and along the row 10
# columns east 20.48 seconds later, when the wind has carried the clouds
# that far
def carried(n: Nat, +x: F32, r: Array<U32> & Bool) -> Bool:
  match n:
    case 0n:
      (w, ok) = r
      ok
    case 1n+k:
      (w, +ok) = r
      ok && carried(k, (x + 3.0 : F32), later((x + 3.0 : F32), sun_at(True{}, w, 0, (x + 3.0 : F32), False{})))

# the least and the most weather over n quarter days
def weathers(n: Nat, +t: U32, +lo: F32, +hi: F32) -> F32 & F32:
  match n:
    case 0n:
      (lo, hi)
    case 1n+k:
      +w = Clouds.weather(t)
      weathers(k, (t + 262144 : U32), F32.min(lo, w), F32.max(hi, w))

def spans(r: F32 & F32) -> Bool:
  (+lo, +hi) = r
  (lo >= 0.0 : F32) && (lo < 0.1 : F32) && (hi > 0.8 : F32) && (hi <= 1.0 : F32)

# the drops about the ray at the angle a, rising by dy, from an eye at
# (ox, 20.5, 64.5) of the window (fm, base) at the clock t, or about the
# rays within spread of it
def drops_at(w: Array<U32>, +fm: U32, +base: U32, +ox: F32, +t: U32, +a: F32, +dy: F32, +spread: F32) -> Array<U32> & Rain.Drops:
  Rain.about(True{}, w, Rain.falling(True{}, Wet.now(t)), Wet.now(t), fm, base, Util.Line{ox, 20.5, 64.5, F32.sin(a), dy, F32.cos(a)}, spread)

def rained(+base: U32, +ox: F32, +t: U32, +a: F32, +dy: F32, +reach: F32, +front: F32, +seen: F32, r: Array<U32> & Rain.Drops) -> Array<U32> & U32:
  (w, +d) = r
  (w, Rain.fall(Rain.some(d), d, t, base, Util.Line{ox, 20.5, 64.5, F32.sin(a), dy, F32.cos(a)}, reach, front, seen, 0.8, 6789))

# such rays all around the eye over a colour, each met reach blocks out
# and seeing seen through what stands past front: their colours summed,
# 128 times the colour where the rain touched none
def rays(n: Nat, +i: U32, +fm: U32, +base: U32, +ox: F32, +t: U32, +reach: F32, +front: F32, +seen: F32, +sum: U32, r: Array<U32> & U32) -> U32:
  match n:
    case 0n:
      (w, c) = r
      (sum + c : U32)
    case 1n+k:
      (w, c) = r
      +a = (U32.to_f32(i) * 0.049087385 : F32)
      rays(k, (i + 1 : U32), fm, base, ox, t, reach, front, seen, (sum + c : U32), rained(base, ox, t, a, 0.0, reach, front, seen, drops_at(w, fm, base, ox, t, a, 0.0, 0.0)))

# the rays of a corner (turn, rise) of tiles all around the eye, over the
# drops about the tile's middle, or about each ray alone: their colours
# summed
def corners(n: Nat, +tile: Bool, +i: U32, +turn: F32, +rise: F32, +sum: U32, r: Array<U32> & U32) -> U32:
  match n:
    case 0n:
      (w, c) = r
      (sum + c : U32)
    case 1n+k:
      (w, c) = r
      +a = (U32.to_f32(i) * 0.0061359232 : F32)
      corners(k, tile, (i + 1 : U32), turn, rise, (sum + c : U32), rained(0, 64.5, 1203323, (a + turn : F32), rise, 100.0, 100.0, 1.0,
        drops_at(w, 0, 0, 64.5, 1203323, (a + Bool.pick(F32, tile, 0.0, turn) : F32), Bool.pick(F32, tile, 0.0, rise), Bool.pick(F32, tile, 0.0083, 0.0))))

# whether the tile's drops show its corners' rays what their own would
def shared(+turn: F32, +rise: F32) -> Bool:
  +own = corners(1024n, False{}, 0, turn, rise, 0, (clouded(0), 0))
  U32.is_eq(corners(1024n, True{}, 0, turn, rise, 0, (clouded(0), 0)), own) && (own > 6951936 : U32)

def dry(+sum: U32) -> Bool:
  U32.is_eq(sum, 868992)

# a face of the colour 6789, a top of the ground or not, over the air cell
# (x, 20, 64.5) of a world whose every word is `word`, seen at a slant at
# the clock t
def wet_face(+t: U32, +puddly: Bool, +x: F32, +word: U32) -> U32:
  shown(Render.soak((Wet.left(t) > 0.0 : F32), False{}, Wet.left(t), Camera.Scene{Looks.all(), 0, 0, Wet.now(t), 0.48, 0.8, 0.36}, x, 20.0, 64.5, puddly, x, 64.5, 3.0, 23.0,
    Water.Reflection{0.3, 0.5, 0.2, 0.5}, 12345, 0.0, ([word : U32^Layout.depth()], 6789)))

# the same face, a puddle's, in the second morning's rain, beside a pillar
# standing a column along x from it (over z 64 and 65), with the looks in
# the camera's base: what it shows
def by_pillar(+more: U32, +x: F32) -> U32:
  shown(Render.soak(True{}, False{}, Wet.left(1203323), Camera.Scene{Looks.all(), Looks.in_base(0, more), 0, Wet.now(1203323), 0.48, 0.8, 0.36}, x, 20.0, 64.5, True{}, x, 64.5, 3.0, 23.0,
    Water.Reflection{0.3, 0.5, 0.2, 0.5}, 12345, 0.0,
    (Array.set(U32, Array.set(U32, [0 : U32^Layout.depth()], World.sec_at(0, (F32.to_u32(x) + 1 : U32), 0, 64), 4294967295),
      World.sec_at(0, (F32.to_u32(x) + 1 : U32), 0, 65), 4294967295), 6789)))

def bent(r: Array<U32> & Water.Mirror) -> F32:
  (w, m) = r
  Water.Mirror{bottom, n, colour} = m
  Water.Reflection{x, y, z, cosine} = n
  x

# how many of n points on water at 12 along z = 64.3, seen from 4 blocks
# over it in the second morning, mirror a ray the rain's rings bent, in a
# world whose every word is `word`
def ringed(n: Nat, +x: F32, +word: U32, +count: U32) -> U32:
  match n:
    case 0n:
      count
    case 1n+k:
      ringed(k, (x + 0.07 : F32), word, (count + Bool.pick(U32,
        F32.is_eq(bent(Render.mirrored(True{}, False{}, Camera.Scene{Looks.all(), 0, 0, Wet.now(1203323), 0.48, 0.8, 0.36}, 1.0, Util.Line{x, 16.0, 64.3, 0.0, (0.0 - 1.0 : F32), 0.0}, 4.0, ([word : U32^Layout.depth()], 0))),
          bent(Render.mirrored(True{}, False{}, Camera.Scene{Looks.all(), 0, 0, Wet.now(1203323), 0.48, 0.8, 0.36}, 0.0, Util.Line{x, 16.0, 64.3, 0.0, (0.0 - 1.0 : F32), 0.0}, 4.0, ([word : U32^Layout.depth()], 0)))), 0, 1) : U32))

# the first x along z = 64.5 from x where a puddle of the wettest ground
# covers the whole top
def puddled(n: Nat, +x: F32) -> F32:
  match n:
    case 0n:
      x
    case 1n+k:
      Bool.pick(F32, (Wet.puddle(0, x, 64.5, 1.0) >= 1.0 : F32), x, puddled(k, (x + 0.25 : F32)))

# how many of n points on a slant across the columns hold a puddle
def puddles(n: Nat, +x: F32, +wet: F32, +count: U32) -> U32:
  match n:
    case 0n:
      count
    case 1n+k:
      puddles(k, (x + 0.37 : F32), wet, (count + Bool.pick(U32, (Wet.puddle(0, x, (x * 0.61 : F32), wet) > 0.0 : F32), 1, 0) : U32))

def over_row(w: Array<U32>, +x: F32) -> Array<U32> & F32:
  Clouds.cover(w, 0, Wet.now(1203323), x, 64.5, 0.0, 0.0)

# the first column from x along the row z = 64.5 with no cloud over it (r)
# on the second morning
def gap(n: Nat, +x: F32, r: Array<U32> & F32) -> F32:
  match n:
    case 0n:
      x
    case 1n+k:
      (w, c) = r
      Bool.pick(F32, F32.is_eq(c, 0.0), x, gap(k, (x + 1.0 : F32), over_row(w, (x + 1.0 : F32))))

# the colour 6789 of the sky at noon under the weather of the clock t
def greyed(on: Bool, +t: U32) -> U32:
  Sky.packed(Clouds.overcast(on, Wet.now(t), 0.8, Sky.Tint{0.0, 26.0, 133.0}))

# the colour 1315860 of the sky along (dx, dy, dz) with the sun at the
# height sy
def night_sky(on: Bool, +dx: F32, +dy: F32, +dz: F32, +sy: F32) -> U32:
  Sky.packed(Sky.moonsky(on, Sky.Tint{20.0, 20.0, 20.0}, dx, dy, dz, 0.0, sy, 0.0))

# the colour 123456 of the sky along (dx, dy, 0) with the sun at (0.6, 0.8, 0)
def haloed(on: Bool, +dx: F32, +dy: F32) -> U32:
  Sky.packed(Sky.halo(on, Sky.Tint{1.0, 226.0, 64.0}, dx, dy, 0.0, 0.6, 0.8, 0.0))

# the looks the game's camera has at the clock t
def looks_of(cam: Camera.Cam) -> U32:
  Camera.Cam{px, py, pz, yaw, pit, rw, rh, seen, Camera.Scene{fl, base, fm, Clouds.Now{clock, weather, wet, air}, lx, ly, lz}} = cam
  fl

def looks_at(+t: U32) -> U32:
  looks_of(Camera.camera(64.5, 20.0, 64.5, 0.0, 0.0, 0, 0, 0, 0, Looks.all(), 64, 64, t))

def same_cam(a: Camera.Cam, r: Array<U32> & Camera.Cam) -> Bool:
  Camera.Cam{px, py, pz, yaw, pit, rw, rh, seen, Camera.Scene{fl, base, fm, Clouds.Now{clock, weather, wet, air}, lx, ly, lz}} = a
  (w, b) = r
  Camera.Cam{qx, qy, qz, qyaw, qpit, qrw, qrh, qseen, Camera.Scene{qfl, qbase, qfar, Clouds.Now{qclock, qweather, qwet, qair}, qlx, qly, qlz}} = b
  Lib.near(px, qx, 0.0) && Lib.near(py, qy, 0.0) && Lib.near(pz, qz, 0.0) && Lib.near((yaw + 6.2831853 : F32), qyaw, 0.000001) && Lib.near(pit, qpit, 0.0)
    && U32.is_eq(base, qbase) && U32.is_eq(fm, qfar) && U32.is_eq(fl, qfl) && U32.is_eq(rw, qrw) && U32.is_eq(rh, qrh)
    && Lib.near(lx, qlx, 0.0) && Lib.near(ly, qly, 0.0) && Lib.near(lz, qlz, 0.0) && U32.is_eq(clock, qclock)
    && Lib.near(weather, qweather, 0.0) && Lib.near(wet, qwet, 0.0) && Lib.near(air, qair, 0.0) && Lib.near(seen, qseen, 0.0)

# a camera written in the world's array and read from it
def cam_reads_back(+cam: Camera.Cam) -> Bool:
  same_cam(cam, Camera.cam_get(Camera.cam_put([0 : U32^Layout.depth()], cam)))

def main() -> IO(Unit):
  do IO<Unit>:
    Lib.expect(U32.is_ne(Sky.packed(Sky.gradient(True{}, 0.0, 0.8)), Sky.packed(Sky.gradient(True{}, 1.0, 0.8))), "sky has a vertical gradient")
    Lib.expect(fixed(0.0, 1.0, 0.0) && fixed(0.3, 0.6, 0.2) && fixed((0.0 - 0.5 : F32), 0.4, 0.7) && fixed(0.1, 0.9, (0.0 - 0.4 : F32))
      && (U32.is_ne(cloud_at(0, 64.5, 0.0, 1.0, 0.0), 6789) || U32.is_ne(cloud_at(0, 64.5, 0.3, 0.6, 0.2), 6789)
        || U32.is_ne(cloud_at(0, 64.5, (0.0 - 0.5 : F32), 0.4, 0.7), 6789))
      && (U32.is_ne(glimpse_at(0, 64.5, 0.0, 1.0, 0.0), 6789) || U32.is_ne(glimpse_at(0, 64.5, 0.3, 0.6, 0.2), 6789)
        || U32.is_ne(glimpse_at(0, 64.5, (0.0 - 0.5 : F32), 0.4, 0.7), 6789)),
      "a cloud, and its glimpse in a mirror, stays over its column when the window moves under it")
    Lib.expect(agrees(186n, 0.5, True{}, step_over(clouds_map(), 0.5)),
      "the clouds' map holds their coverage: the march reads it as the octaves give it")
    Lib.expect(U32.is_eq(shown(Clouds.over(False{}, clouds_map(), 0, Wet.now(154747), 12345, Util.Line{64.5, 30.0, 64.5, 0.3, 0.6, 0.2}, 0.48, 0.8, 0.36, 1.0, 6789)), 6789)
      && U32.is_eq(shown(Clouds.over(True{}, clouds_map(), 0, Wet.now(3145728), 12345, Util.Line{64.5, 30.0, 64.5, 0.3, (0.0 - 0.4 : F32), 0.2}, 0.48, 0.8, 0.36, 1.0, 6789)), 6789),
      "with the clouds off, or under the horizon on a fair day, the sky shows as it was")
    Lib.expect(row(shaded(86n, 0.0, 1.0, True{}, sun_at(True{}, clouds_map(), 154747, 0.0, False{})))
      && F32.is_eq(amount(sun_at(False{}, clouds_map(), 154747, 10.0, False{})), 1.0)
      && F32.is_eq(amount(sun_at(True{}, clouds_map(), 154747, 10.0, True{})), 0.6),
      "a cloud dims the sun on the ground under it, never below a heavy cloud's 0.55, and none with its look off, and a block's shadow leaves 0.6")
    Lib.expect(carried(86n, (0.0 - 3.0 : F32), (clouds_map(), True{})), "the wind carries the clouds along x, 10 columns in 20.48 seconds")
    Lib.expect(spans(weathers(64n, 0, 1.0, 0.0)) && Lib.near(Clouds.weather(4294967295), Clouds.weather(0), 0.001)
      && (Clouds.weather(Day.morning()) > 0.3 : F32) && (Clouds.weather(Day.morning()) < 0.6 : F32),
      "the weather goes from clear to overcast within sixteen days, with no jump at the clock's wrap, and the first morning is fair")
    Lib.expect(U32.is_ne(greyed(True{}, 1048576), 6789) && U32.is_eq(greyed(True{}, 3145728), 6789)
      && U32.is_eq(greyed(False{}, 1048576), 6789)
      && U32.is_ne(sun_seen(True{}, 1048576), sun_seen(False{}, 1048576)) && U32.is_eq(sun_seen(True{}, 3145728), sun_seen(False{}, 3145728)),
      "a heavy sky greys the sky and its fog and veils its sun, moon and stars, a fair one leaves them, and none with the clouds off")
    Lib.expect((Rain.falling(True{}, Wet.now(1203323)) > 0.0 : F32) && F32.is_eq(Rain.falling(True{}, Wet.now(3145728)), 0.0) && F32.is_eq(Rain.falling(True{}, Wet.now(Day.morning())), 0.0)
      && F32.is_eq(Rain.falling(False{}, Wet.now(1203323)), 0.0),
      "it rains on the second morning, overcast, and not on a fair day nor on the first morning")
    Lib.expect(Bool.not(dry(rays(128n, 0, 0, 0, 64.5, 1203323, 100.0, 100.0, 1.0, 0, (clouded(0), 0))))
      && dry(rays(128n, 0, 0, 0, 64.5, 1203323, 100.0, 100.0, 1.0, 0, (clouded(33554432), 0)))
      && dry(rays(128n, 0, 0, 0, 64.5, 1203323, 0.75, 0.75, 1.0, 0, (clouded(0), 0))),
      "rain falls around an eye under a cloud and the open sky, none under a roof over every column, none before a wall at arm's length")
    Lib.expect(dry(rays(128n, 0, 0, 0, 64.5, 1203323, 100.0, 0.0, 0.0, 0, (clouded(0), 0)))
      && U32.is_eq(rays(128n, 0, 0, 0, 64.5, 1203323, 100.0, 0.0, 1.0, 0, (clouded(0), 0)), rays(128n, 0, 0, 0, 64.5, 1203323, 100.0, 100.0, 1.0, 0, (clouded(0), 0)))
      && U32.is_ne(rays(128n, 0, 0, 0, 64.5, 1203323, 100.0, 3.0, 0.0, 0, (clouded(0), 0)), rays(128n, 0, 0, 0, 64.5, 1203323, 100.0, 0.0, 0.0, 0, (clouded(0), 0))),
      "the drops past the meadow's blades show as much as the ray sees through them, and those before the blades all of them")
    Lib.expect(U32.is_eq(rays(128n, 0, 0, 0, 64.5, 1203323, 100.0, 100.0, 1.0, 0, (clouded(0), 0)), rays(128n, 0, 256, 128, 63.5, 1203323, 100.0, 100.0, 1.0, 0, (clouded(0), 0)))
      && U32.is_ne(rays(128n, 0, 0, 0, 64.5, 1203323, 100.0, 100.0, 1.0, 0, (clouded(0), 0)), rays(128n, 0, 0, 0, 64.87, 1203323, 100.0, 100.0, 1.0, 0, (clouded(0), 0))),
      "the drops are the world's: the same when the window moves a column under the eye, others when the eye moves through them")
    Lib.expect(shared(0.00584, 0.00584) && shared((0.0 - 0.00584 : F32), 0.00584) && shared(0.00584, (0.0 - 0.00584 : F32)) && shared((0.0 - 0.00584 : F32), (0.0 - 0.00584 : F32)),
      "the drops gathered about a tile's middle are those its corners' rays would find")
    Lib.expect(U32.is_eq(looks_at(1203323), Looks.all()) && U32.is_eq(looks_at(1769472), Looks.all())
      && U32.is_eq((looks_at(Day.morning()) .|. Looks.rainy() : U32), Looks.all()) && Bool.not(Util.on(looks_at(Day.morning()), Looks.rainy())),
      "a dry world's camera leaves out the looks of the rain and of the wet, a wet one's keeps them after the rain too")
    Lib.expect((Wet.left(1203323) > 0.5 : F32) && F32.is_eq(Rain.amount(Clouds.weather(1769472)), 0.0) && (Wet.left(1769472) > 0.0 : F32)
      && F32.is_eq(Wet.left(2293760), 0.0) && F32.is_eq(Wet.left(3145728), 0.0) && F32.is_eq(Wet.left(Day.morning()), 0.0)
      && F32.is_eq(Wet.wetness(False{}, Wet.now(1203323)), 0.0),
      "the ground is wet in the rain and a while after it, dry on a fair day and on the first morning, and never with its look off")
    Lib.expect(U32.is_ne(wet_face(1203323, False{}, 64.5, 0), 6789)
      && U32.is_ne(wet_face(1203323, True{}, puddled(512n, 0.5), 0), wet_face(1203323, False{}, puddled(512n, 0.5), 0))
      && U32.is_eq(wet_face(1203323, True{}, puddled(512n, 0.5), 33554432), 6789) && U32.is_eq(wet_face(3145728, True{}, puddled(512n, 0.5), 0), 6789),
      "in the rain a face under the open sky darkens and shines and a puddle more, one under a roof stays as it was, and so does one on a fair day")
    Lib.expect((puddles(512n, 0.5, 1.0, 0) > 51 : U32) && (puddles(512n, 0.5, 1.0, 0) < 307 : U32)
      && (puddles(512n, 0.5, 0.4, 0) < puddles(512n, 0.5, 1.0, 0) : U32) && U32.is_eq(puddles(512n, 0.5, 0.0, 0), 0),
      "puddles cover some of the ground's tops in the rain, less as it dries, and none on dry ground")
    Lib.expect(U32.is_ne(by_pillar(Looks.all_base(), puddled(512n, 0.5)), by_pillar(0, puddled(512n, 0.5))),
      "a puddle mirrors a pillar standing by it with the world in the mirror, the sky alone without")
    Lib.expect((ringed(64n, 64.0, 0, 0) > 0 : U32) && U32.is_eq(ringed(64n, 64.0, 33554432, 0), 0),
      "the rain rings water under the open sky, and none under a roof")
    +open : F32 = gap(120n, 0.5, over_row(clouds_map(), 0.5))
    Lib.expect(F32.is_eq(amount(over_row(clouds_map(), open)), 0.0) && dry(rays(128n, 0, 0, 0, open, 1203323, 100.0, 100.0, 1.0, 0, (clouds_map(), 0))),
      "on the same morning, an eye under a gap in the clouds stays dry")
    Lib.expect((Sky.packed(Sky.gradient(True{}, 0.5, (0.0 - 1.0 : F32))) < Sky.packed(Sky.gradient(True{}, 0.5, 1.0)) : U32), "night sky is darker")
    Lib.expect(F32.is_eq(Sky.fog(0, 40.0, 5.0, 5.0), 0.0), "fog flags disable both terms")
    Lib.expect(F32.is_eq(Sky.fog(8, 120.0, 30.0, 30.0), 1.0), "distant terrain reaches sky colour")
    Lib.expect((Sky.fog(2147483648, 20.0, Heights.level(), Heights.level()) > Sky.fog(2147483648, 20.0, Heights.roof(), Heights.roof()) : F32), "mist is denser near the ground")
    Lib.expect(U32.is_ne(Sky.sun(True{}, 0, 1.0, 0.8, 0.8), 0), "sun disc")
    Lib.expect(U32.is_eq(Sky.sun(False{}, 123, 1.0, 0.8, 0.8), 123), "sun flag")
    Lib.expect(white(Sky.light(False{}, 1.0, 0.1)) && F32.is_eq(Sky.sunned(False{}, 0.83, 0.1), 0.83)
      && U32.is_eq(Sky.tinted(123456, Sky.light(False{}, 1.0, 0.1)), 123456), "the light's colour off leaves the light white and a face's sun as it was")
    Lib.expect((warmth(Sky.light(True{}, 1.0, 0.1)) > warmth(Sky.light(True{}, 1.0, 0.9)) : F32) && (warmth(Sky.light(True{}, 0.6, 0.9)) < 0.0 : F32)
      && (warmth(Sky.light(True{}, 1.0, 0.9)) > 0.0 : F32), "sunlight is warm and warmer as it sets, the shade's light blue")
    Lib.expect((Sky.sunned(True{}, 1.0, 0.05) < Sky.sunned(True{}, 1.0, 0.9) : F32) && F32.is_eq(Sky.sunned(True{}, 1.0, 0.9), 1.0)
      && F32.is_eq(Sky.sunned(True{}, 0.6, 0.9), 0.6), "a face the sun grazes takes less of it, one it meets square all, one in a shadow none")
    Lib.expect(F32.is_eq(Sky.side(True{}, 0.5), 1.0) && F32.is_eq(Sky.side(True{}, (0.0 - 0.5 : F32)), (0.0 - 1.0 : F32))
      && F32.is_eq(Sky.side(False{}, (0.0 - 0.5 : F32)), 1.0)
      && F32.is_eq(Sky.level(True{}, 0.8), Sky.level(False{}, 0.8)) && (Sky.level(True{}, (0.0 - 0.8 : F32)) > Sky.level(False{}, (0.0 - 0.8 : F32)) : F32),
      "once the sun has set the moon lights the world, from opposite it, and lifts the night's light; none by day, none with its look off")
    Lib.expect((night_sky(True{}, 0.0, 1.0, 0.0, (0.0 - 1.0 : F32)) > night_sky(True{}, 1.0, 0.0, 0.0, (0.0 - 1.0 : F32)) : U32)
      && (night_sky(True{}, 1.0, 0.0, 0.0, (0.0 - 1.0 : F32)) > 1315860 : U32)
      && U32.is_eq(night_sky(False{}, 0.0, 1.0, 0.0, (0.0 - 1.0 : F32)), 1315860)
      && U32.is_eq(night_sky(True{}, 0.0, 1.0, 0.0, 1.0), 1315860),
      "the full moon lifts the night's sky, most around it, and leaves the day's, and the sky with its look off")
    Lib.expect(Torch.held(Torch.in_hand(Looks.in_base(0, Looks.all_base()), Torch.slot()))
      && Bool.not(Torch.held(Torch.in_hand(Looks.in_base(0, Looks.all_base()), 8)))
      && Bool.not(Torch.held(Torch.in_hand(0, Torch.slot()))),
      "the torch is in hand when its slot is chosen with its look on, and not otherwise")
    Lib.expect((Torch.over(True{}, 0, 2.0, 1.0, 0.5) > Torch.over(True{}, 0, 8.0, 1.0, 0.5) : F32)
      && (Torch.over(True{}, 0, 8.0, 1.0, 0.5) > Torch.over(True{}, 0, 8.0, 0.0, 0.5) : F32)
      && F32.is_eq(Torch.over(True{}, 0, Torch.reach(), 1.0, 0.5), 0.0) && F32.is_eq(Torch.over(False{}, 0, 2.0, 1.0, 0.5), 0.0),
      "the torch's light fades with the distance and the angle, and ends at its reach")
    Lib.expect(U32.is_eq(Torch.lit(True{}, 8421504, 1.0, Sky.light(True{}, 1.0, 0.8), Torch.over(True{}, 0, 6.0, 1.0, Sky.level(True{}, 0.8))),
        Torch.lit(False{}, 8421504, 1.0, Sky.light(True{}, 1.0, 0.8), 0.0))
      && (Torch.lit(True{}, 8421504, 0.6, Sky.light(True{}, 0.6, (0.0 - 0.8 : F32)), Torch.over(True{}, 0, 3.0, 1.0, Sky.level(True{}, (0.0 - 0.8 : F32))))
        > Torch.lit(False{}, 8421504, 0.6, Sky.light(True{}, 0.6, (0.0 - 0.8 : F32)), 0.0) : U32),
      "a torch in hand leaves a face in the day's sun as it was and lights one near it at night")
    Lib.expect(U32.is_ne(haloed(True{}, 0.6, 0.8), 123456)
      && U32.is_eq(haloed(True{}, (0.0 - 0.6 : F32), (0.0 - 0.8 : F32)), 123456)
      && U32.is_eq(haloed(False{}, 0.6, 0.8), 123456), "the sun's halo brightens the sky at the sun and leaves it opposite as it was")
    Lib.expect(Lib.near(eye_sun([0 : U32^Layout.depth()], 0), 1.0, 0.001)
      && F32.is_eq(eye_sun(under_slab(64, 15, 63), 0), 0.0) && F32.is_eq(eye_sun(under_slab(84, 50, 78), 0), 0.0),
      "the eye sees the whole sun in an open sky, and none of it behind blocks on its line, near or eighty steps off")
    Lib.expect(Lib.near(eye_sun([0 : U32^Layout.depth()], (33554432 + 1073741824 : U32)), 0.35, 0.001)
      && F32.is_eq(eye_sun(under_slab(64, 15, 63), (33554432 + 1073741824 : U32)), 0.0)
      && F32.is_eq(eye_sun([0 : U32^Layout.depth()], 33554432), 0.0),
      "at night the lens sees the moon, a third as bright as the sun, none of it behind a block on its line, and none with the moon off")
    Lib.expect(F32.is_eq(eye_sun([0 : U32^Layout.depth()], (0 - 524288 : U32)), 0.0)
      && U32.is_eq(Lens.through(123456, 0.0, 0.0, 0.0, 0.48, 0.8, 0.36, 0.0, 0.0, 1.0, 1.0, 0.0, 0.0, 1.0, 0.0, 0.48, 0.8, 0.36), 123456)
      && U32.is_eq(Lens.through(123456, 1.0, 0.0, 0.0, (0.0 - 0.48 : F32), (0.0 - 0.8 : F32), 0.36, 0.0, 0.0, 1.0, 1.0, 0.0, 0.0, 1.0, 0.0, 0.48, 0.8, 0.36), 123456)
      && (Lens.through(123456, 1.0, 0.0, 0.0, 0.48, 0.8, 0.36, 0.0, 0.0, 1.0, 1.0, 0.0, 0.0, 1.0, 0.0, 0.48, 0.8, 0.36) > 123456 : U32),
      "the lens, whose eye sees no sun with its look off, leaves a pixel as it was where the sun is hidden or far from its ray, and brightens one towards a seen sun")
    Lib.expect(F32.is_eq(Shafts.lit(0, Shafts.left(50.0)), 0.0) && Lib.near(Shafts.lit(4294967295, Shafts.left(50.0)), (24.0 * (1.0 - Shafts.left(50.0)) : F32), 0.001)
      && Lib.near(Shafts.lit(15, Shafts.left(50.0)), (24.0 * (1.0 - Shafts.left(Shafts.edge(1))) : F32), 0.001)
      && Lib.near(Shafts.lit(4026531840, Shafts.left(200.0)), (24.0 * (Shafts.left(Shafts.edge(7)) - Shafts.left(Shafts.edge(8))) : F32), 0.001)
      && (Shafts.lit(4294967295, Shafts.left(10.0)) < Shafts.lit(4294967295, Shafts.left(50.0)) : F32),
      "the shafts' light grows with the haze the eye looks through, and none shines where the sun reaches none of it")
    Lib.expect(Lib.near(Shafts.far(Shafts.air(1.0, 0.7, 8.0, 3.0)), 8.0, 0.1) && Lib.near(Shafts.far(U32.shrn(Shafts.air(1.0, 0.7, 8.0, 3.0), 16n)), 3.0, 0.1)
      && Lib.near(Shafts.share(Shafts.air((0.0 - 1.0 : F32), 0.7, 8.0, 3.0)), 0.7, 0.05) && F32.is_eq(Shafts.far(Shafts.air(1.0, 1.0, 0.0, 0.0)), 0.0),
      "a pixel's air tells the rain how far its ray went, how far to the blades before it, and their share of the pixel, whatever the sun")
    Lib.expect(U32.is_eq(Shafts.over(Shafts.haze(False{}, 0.0, 0.8), 4294967295, Shafts.air(1.0, 1.0, 50.0, 50.0), 123456), 123456)
      && U32.is_eq(hazed(0.8, 0, 1.0, 50.0, 50.0), 123456) && (hazed(0.8, 4294967295, 1.0, 50.0, 50.0) > 123456 : U32),
      "the shafts leave a pixel as it was when off or when the haze before it is in the shade, and brighten it towards the sun")
    Lib.expect(U32.is_eq(hazed(0.8, 4294967295, 0.0, 50.0, 10.0), hazed(0.8, 4294967295, 1.0, 10.0, 50.0))
      && (hazed(0.8, 4294967295, 0.5, 50.0, 1.0) < hazed(0.8, 4294967295, 1.0, 50.0, 1.0) : U32),
      "what the ray met and the blades before it take the haze's light each to its own distance, by their share of the pixel")
    Lib.expect((hazed((0.0 - 0.8 : F32), 4294967295, 1.0, 50.0, 50.0) > 123456 : U32)
      && Shafts.on(1073741824, 1073741824, (0.0 - 0.8 : F32)) && Bool.not(Shafts.on(0, 1073741824, (0.0 - 0.8 : F32))),
      "under the moon the haze glows towards it, and with the moon's look off the shafts are off at night")
    Lib.expect(U32.is_eq(shafts_in([0 : U32^Layout.depth()]), 4294967295) && U32.is_eq(shafts_in([33554432 : U32^Layout.depth()]), 4278190080),
      "the sun reaches every point of a ray's shafts in an open world, and none of the six within the window under a roof")
    Lib.expect(U32.is_ne(Sky.moon(True{}, 0, (0.0 - 1.0 : F32), 0.0, 1.0, 0.0, (0.0 - 1.0 : F32)), 0), "moon disc")
    Lib.expect(U32.is_eq(Sky.moon(False{}, 123, (0.0 - 1.0 : F32), 0.0, 1.0, 0.0, (0.0 - 1.0 : F32)), 123), "moon flag")
    Lib.expect(probe(69, 10, 64, 1.0, 0.0, 0.0), "shadow +x")
    Lib.expect(probe(59, 10, 64, (0.0 - 1.0 : F32), 0.0, 0.0), "shadow -x")
    Lib.expect(cam_reads_back(Camera.camera(64.43, 20.71, 0.5, (0.0 - 0.7 : F32), (0.0 - 0.55 : F32), 12345, 678, Looks.all_base(), 9, Looks.all(), 735, 462, (1048576 + 300000 : U32))), "the camera reads back from the world's array")
    Lib.expect(probe(64, 15, 64, 0.0, 1.0, 0.0), "shadow +y")
    Lib.expect(probe(64, 10, 69, 0.0, 0.0, 1.0), "shadow +z")
    Lib.expect(probe(64, 10, 59, 0.0, 0.0, (0.0 - 1.0 : F32)), "shadow -z")
    Lib.expect(probe(80, 17, 64, 0.9, 0.43, 0.0) && Bool.not(probe(80, 18, 64, 0.9, 0.43, 0.0)), "a shadow's glance ends 23 cells on, a side or a floor crossed into each")
    Lib.expect(Bool.not(probe(69, 10, 64, (0.0 - 1.0 : F32), 0.0, 0.0)), "block behind ray")
    Lib.expect(probe(59, 18, 60, (0.0 - 0.48 : F32), 0.8, (0.0 - 0.36 : F32)), "afternoon shadow")
    Lib.expect(U32.is_eq(Day.phase(clock(Player.advance(fixture(1048575), 2))), 1)
      && U32.is_eq(clock(Player.advance(fixture(1048575), 2)), 1048577), "the sun wraps to dawn and the clock counts the day")
    Lib.expect(U32.is_eq(clock(Player.advance(Player.advance(fixture(1234), 16), 17)),
                     clock(Player.advance(fixture(1234), 33))), "frame rate independent clock")
    Lib.expect(same_walk(50n, 20n) && same_walk(40n, 25n) && same_walk(20n, 50n) && same_walk(125n, 8n),
      "a second's walk ends at the same place at 20, 40, 50, 125 and 1000 frames a second")
    Lib.expect(Lib.near(highest(40n, 0.0, (Player.Spot{0.0, 0.0, 0.0}, Player.on_key(stood(fixture(0)), 32, True{}))), (Heights.roof() - 0.4 : F32), 0.0)
      && (ahead(Player.steps(5n, Player.Spot{0.0, 0.0, 0.0}, Player.on_key(stood(fixture(0)), 119, True{}))) > 64.8 : F32),
      "the eye stays under the world's top, where every ray starts, jump as the player may, and the player walks on the highest floor it fits over")
    Lib.expect(U32.is_eq(clock(Player.advance(Player.on_key(fixture(1000), 104, True{}), 16)), 2024)
      && U32.is_eq(clock(Player.advance(Player.on_key(fixture(5000), 71, True{}), 16)), 3976)
      && U32.is_eq(clock(Player.advance(Player.on_key(Player.on_key(fixture(1000), 104, True{}), 104, False{}), 16)), 1016),
      "H held runs the day 64 times as fast, G as fast back, and let go the clock runs as ever")
    Lib.expect(U32.is_eq(clock(Player.on_key(fixture(Day.morning()), 99, True{})), 1203323)
      && U32.is_eq(clock(Player.on_key(fixture(1203323), 67, True{})), 2251899)
      && U32.is_eq(clock(Player.on_key(fixture(1203323), 99, False{})), 1203323),
      "C turns the weather at the same time of day: the fair first morning to the second's rain, that rain to a dry morning")
    Lib.expect(U32.is_eq(restored(Save.text(fixture(786432))), 786432), "save restores night")
    Lib.expect(U32.is_eq(restored(Save.text(fixture(3932160))), 3932160), "save keeps the days, the weather's")

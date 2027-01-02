import Base
import ./util.bend as Util
import ./day.bend as Day
import ./clouds.bend as Clouds
import ./wet.bend as Wet
import ./torch.bend as Torch
import ./looks.bend as Looks
import ./layout.bend as Layout

# THE SCENE: what all the pixels of a frame share but the camera's place.
# fl and base's high bits hold the looks (src/looks.bend), base's low 14
# the ring; fm is the far map's base (World.far_cam), ck the moment, and
# (lx, ly, lz) the way to the sun. grain is how many of the finest texels of a
# block's skin a pixel spans a block away (src/skin.bend).
type Scene is Data:
  Scene{fl: U32, base: U32, fm: U32, ck: Clouds.Now, lx: F32, ly: F32, lz: F32, grain: F32}

# THE CAMERA: Data, shared down the fork; the world is the array, threaded.
# seen is how much of the sun, or the moon, the eye sees (Lens.sighted).
type Cam is Data:
  Cam{px: F32, py: F32, pz: F32, yaw: F32, pit: F32, rw: U32, rh: U32, seen: F32, sc: Scene}

def camera(px: F32, py: F32, pz: F32, yaw: F32, pit: F32, base: U32, fm: U32, more: U32, sel: U32,
           +fl: U32, rw: U32, +rh: U32, +clock: U32) -> Cam:
  +cycle = Util.on(fl, Looks.day())
  +now = Wet.now(clock)
  Cam{px, py, pz, yaw, pit, rw, rh, 0.0,
      Scene{Bool.pick(U32, (Wet.wetness(True{}, now) > 0.0 : F32), fl, (fl .&. U32.not(Looks.rainy()) : U32)), Torch.in_hand(Looks.in_base(base, more), sel), fm, now,
        Bool.pick(F32, cycle, Day.sun_x(clock), 0.48),
        Bool.pick(F32, cycle, Day.sun_y(clock), 0.8), Bool.pick(F32, cycle, Day.sun_z(clock), 0.36), (230.4 / U32.to_f32(rh) : F32)}}

# A frame's camera is words of the world's array, 32 from here, which every
# task of the frame reads for itself: a word more that a task hands on is
# written and read again at each of the splits down to it.
def cam_word() -> U32: Layout.camera()

def cam_put(w: Array<U32>, cam: Cam) -> Array<U32>:
  Cam{px, py, pz, yaw, pit, rw, rh, seen, Scene{fl, base, fm, Clouds.Now{clock, weather, wet, air}, lx, ly, lz, grain}} = cam
  Util.put_four(Util.put_four(Util.put_four(Util.put_four(Util.put_four(w,
    cam_word(), Util.Four{Util.wide(px), Util.wide(py), Util.wide(pz), Util.wide(Util.wrap(yaw))}),
    (cam_word() + 4 : U32), Util.Four{Util.fine(pit), base, fm, fl}),
    (cam_word() + 8 : U32), Util.Four{rw, rh, Util.fine(lx), Util.fine(ly)}),
    (cam_word() + 12 : U32), Util.Four{Util.fine(lz), clock, Util.fine(weather), Util.fine(wet)}),
    (cam_word() + 16 : U32), Util.Four{Util.fine(seen), Util.fine(air), Util.wide(grain), 0})

def cam_e(a: Util.Four, b: Util.Four, c: Util.Four, d: Util.Four, r: Array<U32> & Util.Four) -> Array<U32> & Cam:
  Util.Four{px, py, pz, yaw} = a
  Util.Four{pit, base, fm, fl} = b
  Util.Four{rw, rh, lx, ly} = c
  Util.Four{lz, clock, weather, wet} = d
  (w, e) = r
  Util.Four{seen, air, grain, e3} = e
  (w, Cam{Util.unwide(px), Util.unwide(py), Util.unwide(pz), Util.unwide(yaw), Util.unfine(pit), rw, rh, Util.unfine(seen),
    Scene{fl, base, fm, Clouds.Now{clock, Util.unfine(weather), Util.unfine(wet), Util.unfine(air)}, Util.unfine(lx), Util.unfine(ly), Util.unfine(lz), Util.unwide(grain)}})

def cam_d(a: Util.Four, b: Util.Four, c: Util.Four, r: Array<U32> & Util.Four) -> Array<U32> & Cam:
  (w, d) = r
  cam_e(a, b, c, d, Util.four(w, (cam_word() + 16 : U32), (cam_word() + 18 : U32)))

def cam_c(a: Util.Four, b: Util.Four, r: Array<U32> & Util.Four) -> Array<U32> & Cam:
  (w, c) = r
  cam_d(a, b, c, Util.four(w, (cam_word() + 12 : U32), (cam_word() + 14 : U32)))

def cam_b(a: Util.Four, r: Array<U32> & Util.Four) -> Array<U32> & Cam:
  (w, b) = r
  cam_c(a, b, Util.four(w, (cam_word() + 8 : U32), (cam_word() + 10 : U32)))

def cam_a(r: Array<U32> & Util.Four) -> Array<U32> & Cam:
  (w, a) = r
  cam_b(a, Util.four(w, (cam_word() + 4 : U32), (cam_word() + 6 : U32)))

def cam_get(w: Array<U32>) -> Array<U32> & Cam:
  cam_a(Util.four(w, cam_word(), (cam_word() + 2 : U32)))

def look_x(+yaw: F32, +pit: F32) -> F32: (F32.cos(pit) * F32.sin(yaw) : F32)
def look_y(+pit: F32) -> F32: F32.sin(pit)
def look_z(+yaw: F32, +pit: F32) -> F32: (F32.cos(pit) * F32.cos(yaw) : F32)

def norm3(+x: F32, +y: F32, +z: F32) -> F32:
  F32.sqrt((x * x + y * y + z * z : F32))

# the screen in the camera's units: the height spans -1..1, the width by
# its aspect
def p2f(+p: U32, +size: U32, +rh: U32) -> F32:
  ((U32.to_f32((p * 2 : U32)) - U32.to_f32(size)) / U32.to_f32(rh) : F32)

# the eye's ray through the screen's point (u, v), normalised, with the
# camera's forward f, its level right r (f across the world's up) and its
# up e (r across f), which the lens reads
type Aim is Data:
  Aim{dx: F32, dy: F32, dz: F32, fx: F32, fy: F32, fz: F32, rx: F32, rz: F32, ex: F32, ey: F32, ez: F32}

def aim(+yaw: F32, +pit: F32, +u: F32, +v: F32) -> Aim:
  +fx = look_x(yaw, pit)
  +fy = look_y(pit)
  +fz = look_z(yaw, pit)
  +rl = F32.max(norm3(fz, 0.0, (0.0 - fx : F32)), 0.00001)
  +rx = (fz / rl : F32)
  +rz = ((0.0 - fx) / rl : F32)
  +ex = (0.0 - rz * fy : F32)
  +ey = (rz * fx - rx * fz : F32)
  +ez = (rx * fy : F32)
  +dx = (fx + 0.9 * u * rx + 0.9 * v * ex : F32)
  +dy = (fy + 0.9 * v * ey : F32)
  +dz = (fz + 0.9 * u * rz + 0.9 * v * ez : F32)
  +n = F32.max(norm3(dx, dy, dz), 0.00001)
  Aim{(dx / n : F32), (dy / n : F32), (dz / n : F32), fx, fy, fz, rx, rz, ex, ey, ez}

# the camera with the game's own looks but for `less`, spelt out for the
# compiler, which leaves out of the GPU's program what only another look
# would run
def plain(+less: U32, cam: Cam) -> Cam:
  Cam{px, py, pz, yaw, pit, rw, rh, seen, Scene{fl, base, fm, ck, lx, ly, lz, grain}} = cam
  Cam{px, py, pz, yaw, pit, rw, rh, seen, Scene{(Looks.all() .&. U32.not(less) : U32), (base .|. Looks.all_base() : U32), fm, ck, lx, ly, lz, grain}}

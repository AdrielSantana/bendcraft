import Base
import ./util.bend as Util
import ./sky.bend as Sky
import ./water.bend as Water
import ./clouds.bend as Clouds
import ./walk.bend as Walk
import ./camera.bend as Camera
import ./looks.bend as Looks

# THE LENS: the sun in the camera (Looks.lens), and the moon once the
# sun has set (Sky.side), over what a pixel shows, as much as the eye sees of it
# (seen, 0 to 1, a third for the moon, sighted). The glare is its
# light spilled around it in the lens, in its colour, over what stands
# before it too: a bright core, a glow, a wide veil and a thin streak
# across it. The flare is the lens's ghosts of it along the line from it
# through the screen's middle, soft hexagons in the coatings' colours.
# Both are on the screen's coordinates as the ray is cast
# (Render.shade_px): the pixel's (u, v) and the body's (su, sv).

def glare(+d: F32) -> F32:
  (0.8 * F32.exp(((d - 1.0) * 3000.0 : F32)) + 0.3 * F32.exp(((d - 1.0) * 80.0 : F32)) + 0.08 * F32.exp(((d - 1.0) * 6.0 : F32)) : F32)

# a ghost: a soft hexagon, the aperture's shape turned a little, of
# inradius radius at the point `at` of the way from the screen's middle to
# the sun, its rim a little brighter than its middle
def ghost(+u: F32, +v: F32, +su: F32, +sv: F32, +at: F32, +radius: F32, +k: F32) -> F32:
  +x = (u - su * at : F32)
  +y = (v - sv * at : F32)
  +ax = F32.abs((0.966 * x - 0.259 * y : F32))
  +ay = F32.abs((0.259 * x + 0.966 * y : F32))
  +d = (F32.max(ay, (0.866 * ax + 0.5 * ay : F32)) / radius : F32)
  (k * F32.clamp(((1.0 - d) * 5.0 : F32), 0.0, 1.0) * (0.55 + 0.45 * F32.min(d, 1.0)) : F32)

# a ghost of the colour (r, g, b), its red a little wider than its blue,
# so its rim splits as a lens's glass does
def hued(+u: F32, +v: F32, +su: F32, +sv: F32, +at: F32, +radius: F32, +k: F32, +r: F32, +g: F32, +b: F32) -> Sky.Tint:
  Sky.Tint{(r * ghost(u, v, su, sv, at, (radius * 1.05 : F32), k) : F32), (g * ghost(u, v, su, sv, at, radius, k) : F32),
    (b * ghost(u, v, su, sv, at, (radius * 0.95 : F32), k) : F32)}

def plus(a: Sky.Tint, b: Sky.Tint) -> Sky.Tint:
  Sky.Tint{+ar, +ag, +ab} = a
  Sky.Tint{+br, +bg, +bb} = b
  Sky.Tint{(ar + br : F32), (ag + bg : F32), (ab + bb : F32)}

def flare(+u: F32, +v: F32, +su: F32, +sv: F32) -> Sky.Tint:
  plus(plus(plus(hued(u, v, su, sv, 0.55, 0.035, 0.35, 1.0, 0.78, 0.47), hued(u, v, su, sv, (0.0 - 0.25 : F32), 0.06, 0.26, 0.55, 1.0, 0.75)),
    plus(hued(u, v, su, sv, (0.0 - 0.55 : F32), 0.13, 0.18, 0.63, 0.55, 1.0), hued(u, v, su, sv, (0.0 - 0.9 : F32), 0.05, 0.22, 1.0, 0.7, 0.35))),
    hued(u, v, su, sv, (0.0 - 1.25 : F32), 0.22, 0.11, 0.47, 0.75, 1.0))

def streak(+u: F32, +v: F32, +su: F32, +sv: F32) -> F32:
  (0.28 * F32.exp((0.0 - F32.abs((v - sv : F32)) * 90.0 : F32)) * F32.exp((0.0 - F32.abs((u - su : F32)) * 1.2 : F32)) : F32)

# the glare g in the body's colour and the flare f, k of it, over c
def lit(+c: U32, +g: F32, body: Sky.Tint, +k: F32, f: Sky.Tint) -> U32:
  Sky.Tint{br, bg, bb} = body
  Sky.Tint{r, gr, b} = f
  Sky.screened(c, 1.0, Sky.Tint{(g * br / 255.0 + k * r : F32), (g * bg / 255.0 + k * gr : F32), (g * bb / 255.0 + k * b : F32)})

def spilled(some: Bool, +c: U32, +seen: F32, +u: F32, +v: F32, +su: F32, +sv: F32, +near: F32, +d: F32, +ly: F32) -> U32:
  match some:
    case False{}:
      c
    case True{}:
      lit(c, (seen * (glare(d) + near * streak(u, v, su, sv)) : F32), Sky.tint(Sky.body_colour(ly)), (seen * near : F32), flare(u, v, su, sv))

# the body's place on the screen from its direction s l on the camera's
# forward f, right r and up e, as the ray is cast (d = f + 0.9 u r + 0.9 v e).
# A body behind the eye or far off the screen shows no ghosts, and past 67
# degrees from one its glare is under half a level: nothing is spilled there,
# nor where the eye sees none of it (seen is 0 with the look off).
def through(+c: U32, +seen: F32, +u: F32, +v: F32, +dx: F32, +dy: F32, +dz: F32,
            +fx: F32, +fy: F32, +fz: F32, +rx: F32, +rz: F32, +ex: F32, +ey: F32, +ez: F32,
            +lx: F32, +ly: F32, +lz: F32) -> U32:
  +s = Sky.side(True{}, ly)
  +lf = (s * (lx * fx + ly * fy + lz * fz) : F32)
  +k = (s / (0.9 * F32.max(lf, 0.05)) : F32)
  +su = ((lx * rx + lz * rz) * k : F32)
  +sv = ((lx * ex + ly * ey + lz * ez) * k : F32)
  +near = Bool.pick(F32, (lf > 0.05 : F32), F32.clamp((1.5 - F32.sqrt((su * su + sv * sv : F32)) : F32), 0.0, 1.0), 0.0)
  +d = (s * (dx * lx + dy * ly + dz * lz) : F32)
  spilled((seen > 0.0 : F32) && ((near > 0.0 : F32) || (d > 0.38 : F32)), c, seen, u, v, su, sv, near, d, ly)

# ---------- the sun as the eye sees it ----------
# How much of the sun, or of the moon once it has set (Sky.side), the eye
# sees, for the lens (src/lens.bend), found on the host once a frame:
# thirteen rays from the eye, to the body's middle and to two rings of six
# points within its disc, each walked as a pixel's ray is, through the
# window, the leaves' gaps and the water, and on over the far map; a ray
# that meets a block or water hides its share, so the body fades in steps
# of a thirteenth as it goes behind an edge. The clouds the sky shows on
# its line dim what is left (Clouds.unveiled), and it sets and rises
# (Sky.strength).
def wet_path(tr: Water.Trace) -> Bool:
  Water.Trace{entry, +depth} = tr
  (depth > 0.0 : F32)

def clear_ray(+fm: U32, +ln: Util.Line, r: Array<U32> & Walk.Ray) -> Array<U32> & F32:
  Util.Line{ox, oy, oz, dx, dy, dz} = ln
  (w, ray) = r
  Walk.Ray{+code, +t, rim, rim_end, tr} = ray
  +met = (Walk.side_met(code) > 0 : U32) || wet_path(tr)
  Walk.clear(Walk.shadow_past(Bool.not(met), met, 128n, w, fm, ox, oy, oz, dx, dy, dz, F32.min(t, Walk.window_exit(ox, oz, dx, dz)), Sky.reach()))

def added(+sum: F32, r: Array<U32> & F32) -> Array<U32> & F32:
  (w, +s) = r
  (w, (sum + s : F32))

# the ray to the body's middle (i 0), then to six points 0.013 off it and
# six 0.027 off it between them, along a and b across its line; the disc
# is 0.036 across its middle, the moon's 0.047
def body_rays(n: Nat, +base: U32, +fm: U32, +fl: U32, +ck: Clouds.Now, +ox: F32, +oy: F32, +oz: F32, +lx: F32, +ly: F32, +lz: F32,
              +ax: F32, +az: F32, +bx: F32, +by: F32, +bz: F32, +i: U32, r: Array<U32> & F32) -> Array<U32> & F32:
  match n:
    case 0n:
      r
    case 1n+k:
      (w, +sum) = r
      +ring = Bool.pick(F32, (i < 1 : U32), 0.0, Bool.pick(F32, (i < 7 : U32), 0.013, 0.027))
      +angle = (U32.to_f32(i) * 1.0471976 + Bool.pick(F32, (i < 7 : U32), 0.0, 0.5235988) : F32)
      +sa = (ring * F32.cos(angle) : F32)
      +sb = (ring * F32.sin(angle) : F32)
      +dx = (lx + sa * ax + sb * bx : F32)
      +dy = (ly + sb * by : F32)
      +dz = (lz + sa * az + sb * bz : F32)
      body_rays(k, base, fm, fl, ck, ox, oy, oz, lx, ly, lz, ax, az, bx, by, bz, (i + 1 : U32),
        added(sum, clear_ray(fm, Util.Line{ox, oy, oz, dx, dy, dz}, Walk.walk_from(~True{}, ~False{}, 60n, w, base, fl, Walk.wind_of(fl, ck), Util.Line{ox, oy, oz, dx, dy, dz}, 0.0))))

def seen_fin(+k: F32, r: Array<U32> & F32) -> Array<U32> & F32:
  (w, s) = r
  (w, (s * k : F32))

def seen_of(+fl: U32, +fm: U32, +ck: Clouds.Now, +ox: F32, +oy: F32, +oz: F32, +lx: F32, +ly: F32, +lz: F32, +k: F32, r: Array<U32> & F32) -> Array<U32> & F32:
  (w, rays) = r
  seen_fin((rays / 13.0 * k : F32), Clouds.unveiled(Util.on(fl, Looks.clouds()), w, fm, ck, ox, oy, oz, lx, ly, lz))

# the body l, as bright as k
def sight(on: Bool, w: Array<U32>, +base: U32, +fm: U32, +fl: U32, +ck: Clouds.Now, +ox: F32, +oy: F32, +oz: F32, +lx: F32, +ly: F32, +lz: F32, +k: F32) -> Array<U32> & F32:
  match on:
    case False{}:
      (w, 0.0)
    case True{}:
      +al = F32.max(F32.sqrt((lx * lx + lz * lz : F32)), 0.0001)
      +ax = (lz / al : F32)
      +az = ((0.0 - lx) / al : F32)
      seen_of(fl, fm, ck, ox, oy, oz, lx, ly, lz, k,
        body_rays(13n, base, fm, fl, ck, ox, oy, oz, lx, ly, lz, ax, az, (0.0 - az * ly : F32), (az * lx - ax * lz : F32), (ax * ly : F32), 0, (w, 0.0)))

def seen_into(cam: Camera.Cam, r: Array<U32> & F32) -> Array<U32> & Camera.Cam:
  Camera.Cam{px, py, pz, yaw, pit, rw, rh, old, sc} = cam
  (w, seen) = r
  (w, Camera.Cam{px, py, pz, yaw, pit, rw, rh, seen, sc})

# the camera with the sun or the moon it sees, the lens on (Looks.lens)
def sighted(w: Array<U32>, +cam: Camera.Cam) -> Array<U32> & Camera.Cam:
  Camera.Cam{px, py, pz, yaw, pit, rw, rh, seen, Camera.Scene{fl, base, fm, ck, lx, ly, lz}} = cam
  +s = Sky.side(Sky.moon_on(fl), ly)
  seen_into(cam, sight(Util.on(fl, Looks.lens()), w, base, fm, fl, ck, px, py, pz, (s * lx : F32), (s * ly : F32), (s * lz : F32), Sky.strength(Sky.moon_on(fl), ly)))

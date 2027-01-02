import Base
import ../src/looks.bend as Looks
import ../src/player.bend as Player
import ../src/frame.bend as Frame

# The profile: what costs what in a frame. A place (test/tour.bend) is
# rendered five times with every look on, then with each look off in turn,
# then with the rays alone; the time of the `!` a frame, on the GPU, whose
# clock some frames before wake.

# a render of the place: its line's name, and the flags and the base's looks
# it renders with
type Run is Type:
  Run{name: String, fl: U32, more: U32}

# a look turned off: the flags' bits and the base's it clears
def off(name: String, +fl: U32, +more: U32) -> Run:
  Run{name, (Looks.all() .&. U32.not(fl) : U32), (Looks.all_base() .&. U32.not(more) : U32)}

def plan() -> List<Run>:
  [off("all on           ", 0, 0),
   off("shadow off       ", Looks.shadow(), 0),
   off("occlusion off    ", Looks.occlusion(), 0),
   off("texture off      ", Looks.texture(), 0),
   off("relief off       ", Looks.relief(), 0),
   off("ice off          ", Looks.ice(), 0),
   off("distance fog off ", Looks.fog(), 0),
   off("day cycle off    ", Looks.day(), 0),
   off("sky gradient off ", Looks.gradient(), 0),
   off("sun disc off     ", Looks.sun(), 0),
   off("horizon glow off ", Looks.horizon(), 0),
   off("stars off        ", Looks.stars(), 0),
   off("moon off         ", Looks.moon(), 0),
   off("height fog off   ", Looks.height_fog(), 0),
   off("water off        ", Looks.water(), 0),
   off("water fog off    ", Looks.water_fog(), 0),
   off("Fresnel off      ", Looks.fresnel(), 0),
   off("sky reflection off", Looks.sky_mirror(), 0),
   off("ripples off      ", Looks.ripples(), 0),
   off("clouds off       ", Looks.clouds(), 0),
   off("cloud shadows off", Looks.cloud_shadow(), 0),
   off("rain off         ", Looks.rain(), 0),
   off("wet off          ", Looks.wet(), 0),
   off("meadow off       ", Looks.meadow(), 0),
   off("leaves' holes off", Looks.holes(), 0),
   off("leaf light off   ", Looks.leaf_light(), 0),
   off("leaf wind off    ", Looks.leaf_wind(), 0),
   off("underside off    ", Looks.underside(), 0),
   off("mirror meadow off", Looks.mirror_meadow(), 0),
   off("light colour off ", Looks.hue(), 0),
   off("greens off       ", Looks.greens(), 0),
   off("sun halo off     ", Looks.halo(), 0),
   off("lens off         ", Looks.lens(), 0),
   off("world mirror off ", 0, Looks.world_mirror()),
   off("caustic off      ", 0, Looks.caustic()),
   off("shafts off       ", 0, Looks.shafts()),
   off("torch light off  ", 0, Looks.torches()),
   Run{"rays alone       ", 0, 0}]

# the milliseconds of n frames' `!`, a frame, with a decimal
def per_frame(+ms: Nat, +n: Nat) -> String:
  +t = Nat.div(Nat.mul(ms, 10n), n)
  Nat.show(Nat.div(t, 10n)) ++ "." ++ Nat.show(Nat.mod(t, 10n))

# n more of `all` frames, and the line once they are done
law frames:
  for n: Nat
  for +all: Nat
  for name: String
  for +fl: U32
  for +more: U32
  for +ms: Nat
  for g: Player.Game
  IO(Player.Game)

@unsafe
def frames_fin(n: Nat, +all: Nat, name: String, +fl: U32, +more: U32, +ms: Nat, +t0: Nat, +t1: Nat, r: Player.Game & Image) -> IO(Player.Game):
  (g, img) = r
  frames(n, all, name, fl, more, (ms + (t1 - t0 : Nat) : Nat), g)

@unsafe
def frames(n, all, name, fl, more, ms, g):
  match n:
    case 0n:
      do IO<Player.Game>:
        IO.print("  " ++ name ++ " " ++ per_frame(ms, all) ++ " ms a frame")
        IO.pure(Player.Game, g)
    case 1n+m:
      do IO<Player.Game>:
        +t0 : Nat <- IO.now()
        r : Player.Game & Image = Frame.view_more(Pix{0}, g, fl, more)
        +t1 : Nat <- IO.now()
        frames_fin(m, all, name, fl, more, ms, t0, t1, r)

def runs(rs: List<Run>, g: Player.Game) -> IO(Player.Game):
  match rs:
    case Nil{}:
      IO.pure(Player.Game, g)
    case Con{Run{name, fl, more}, rest}:
      do IO<Player.Game>:
        next : Player.Game <- frames(5n, 5n, name, fl, more, 0n, g)
        runs(rest, next)

# a place's profile, by test/tour.bend
def profiled(name: String, +res: U32, g: Player.Game) -> IO(Player.Game):
  do IO<Player.Game>:
    IO.print(name ++ ", " ++ U32.show((res / 65536 : U32)) ++ " x " ++ U32.show((res % 65536 : U32)))
    warm : Player.Game <- frames(24n, 24n, "warm-up          ", Looks.all(), Looks.all_base(), 0n, g)
    runs(plan(), warm)

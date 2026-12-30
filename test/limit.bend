import Base
import ../src/player.bend as Player
import ../src/frame.bend as Frame
import ../src/save.bend as Save
import ./profile.bend as Profile
import ./sky.bend as Export

# The limit's bench: eight views, the camera turning, the `!` alone.
#   limit time W H SKIP N     a line a view: name, us a frame (N timed after
#                             SKIP), the hash of its first picture
#   limit shots W H PREFIX    each view's first picture, PREFIX<view>.tree

def mix(+a: U32, b: U32) -> U32:
  ((a .^. U32.shrn(a, 15n)) * 2246822519 + b : U32)

def hash(+k: Nat, img: Image) -> U32:
  match k:
    case 0n:
      match img:
        case Pix{c}:
          mix((c + 1 : U32), 7)
        case Qua{tl, tr, bl, br}:
          0
    case 1n+j:
      match img:
        case Pix{c}:
          mix((c + 1 : U32), 7)
        case Qua{tl, tr, bl, br}:
          a b c d = hash(j, tl) hash(j, tr) hash(j, bl) hash(j, br)
          mix(mix(mix(mix(17, a), b), c), d)

def turn(g: Player.Game) -> Player.Game:
  Player.G{w, px, py, pz, yaw, pit, vy, held, edge, sel, res, clock, bag} = g
  Player.G{w, px, py, pz, (yaw + 0.01 : F32), pit, vy, held, edge, sel, res, (clock + 16 : U32), bag}

def hill(g: Player.Game) -> Player.Game:
  Player.G{w, px, py, pz, yaw, pit, vy, held, edge, sel, res, clock, bag} = g
  Player.G{w, px, 27.0, pz, 2.4, (0.0 - 0.3 : F32), vy, held, edge, sel, res, clock, bag}

def pick(n: Nat, g: Player.Game) -> Player.Game:
  match n:
    case 0n: g
    case 1n: Profile.meadow(g)
    case 2n: hill(g)
    case 3n: Profile.lake(g)
    case 4n: Profile.rain_lake(g)
    case 5n: Profile.torch(g)
    case 6n: Profile.night_lake(g)
    case 1n+m: Profile.night(g)

def view(+i: U32, g: Player.Game) -> Player.Game:
  pick(U32.to_nat(i), g)

def name(+i: U32) -> String:
  Bool.pick(String, U32.is_eq(i, 0), "start", Bool.pick(String, U32.is_eq(i, 1), "meadow", Bool.pick(String, U32.is_eq(i, 2), "hill",
    Bool.pick(String, U32.is_eq(i, 3), "lake", Bool.pick(String, U32.is_eq(i, 4), "rainlake", Bool.pick(String, U32.is_eq(i, 5), "torch",
      Bool.pick(String, U32.is_eq(i, 6), "nightlake", "nightsky")))))))

law frames:
  for n: Nat
  for skip: Nat
  for +all: Nat
  for +ms: Nat
  for +h: U32
  for +i: U32
  for g: Player.Game
  IO(Unit)

@unsafe
def timed(skip: Nat, n: Nat, +all: Nat, sum: Nat, old: Nat, +h: U32, +i: U32, g: Player.Game) -> IO(Unit):
  match skip:
    case 0n:
      frames(n, 0n, all, sum, h, i, g)
    case 1n+m:
      frames((1n + n : Nat), m, all, old, h, i, g)

@unsafe
def frames_fin(n: Nat, skip: Nat, +all: Nat, +ms: Nat, +h: U32, +i: U32, +t0: Nat, +t1: Nat, r: Player.Game & Image) -> IO(Unit):
  (g, img) = r
  do IO<Unit>:
    +s : U32 = hash(12n, img)
    IO.pure(Unit, Unit{})
    timed(skip, n, all, (ms + (t1 - t0 : Nat) : Nat), ms, Bool.pick(U32, U32.is_eq(h, 0), s, h), i, turn(g))

@unsafe
def frames(n, skip, all, ms, h, i, g):
  match n:
    case 0n:
      IO.print("view " ++ name(i) ++ " us " ++ Nat.show(Nat.div(Nat.mul(ms, 1000n), all)) ++ " hash " ++ U32.show(h))
    case 1n+m:
      do IO<Unit>:
        +t0 : Nat <- IO.now()
        r : Player.Game & Image = Frame.view(g)
        +t1 : Nat <- IO.now()
        frames_fin(m, skip, all, ms, h, i, t0, t1, r)

def views(n: Nat, +i: U32, +w: U32, +h: U32, +skip: U32, +count: U32) -> IO(Unit):
  match n:
    case 0n: IO.pure(Unit, Unit{})
    case 1n+m:
      do IO<Unit>:
        frames(U32.to_nat(count), U32.to_nat(skip), U32.to_nat(count), 0n, 0, i, view(i, Player.start_at(Player.res_of(w, h))))
        views(m, (i + 1 : U32), w, h, skip, count)

def shots(n: Nat, +i: U32, +w: U32, +h: U32, +to: String) -> IO(Unit):
  match n:
    case 0n: IO.pure(Unit, Unit{})
    case 1n+m:
      do IO<Unit>:
        g : Player.Game <- Export.save((to ++ name(i) ++ ".tree"), Frame.view(view(i, Player.start_at(Player.res_of(w, h)))))
        shots(m, (i + 1 : U32), w, h, to)

def go(time: Bool, +w: U32, +h: U32, rest: List<String>) -> IO(Unit):
  match time:
    case True{}:
      match rest:
        case Con{a, Con{b, r}}: views(8n, 0, w, h, Save.num(a), Save.num(b))
        case r: IO.print("time W H SKIP N")
    case False{}:
      match rest:
        case Con{a, r}: shots(8n, 0, w, h, a)
        case r: IO.print("shots W H PREFIX")

def asked(xs: List<String>) -> IO(Unit):
  match xs:
    case Con{p, Con{what, Con{w, Con{h, rest}}}}: go(String.eq(what, "time"), Save.num(w), Save.num(h), rest)
    case r: IO.print("time W H SKIP N | shots W H PREFIX")

def main() -> IO(Unit):
  do IO<Unit>:
    xs : List<String> <- IO.args()
    asked(xs)

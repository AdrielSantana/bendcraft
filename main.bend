import Base
import ./src/player.bend as Player
import ./src/frame.bend as Frame
import ./src/save.bend as Save
import ./src/util.bend as Util

# Bendcraft: an endless voxel world you can walk, jump, break and build,
# written in Bend and rendered by a `!` on the GPU (Metal) or on every core
# (WebAssembly). The modules under src/ hold the world, the render and the
# player; test/ holds the windowless tests and the benches; LAWS.bend the
# rules the checker proves.

# `bendcraft [W H [S [full]]]`: a window of W x H, the render S times smaller
# on each side (a power of two: the window's shader scales it up); 512 512 1
# when nothing is said. A fourth word opens it in full screen, where the
# window's shader scales W x H to the screen: `1920 1080 2 full` fills one of
# 1920 x 1080 with 960 x 540 rays. The arguments start after the program's
# name; `on` is the switches on at the start, Stat's.
type Opening is Data:
  Opening{w: U32, h: U32, s: U32, on: U32}

def size_of(xs: List<String>) -> Opening:
  match xs:
    case Con{p, Con{w, Con{h, Con{s, Con{full, rest}}}}}:
      Opening{Save.num(w), Save.num(h), U32.max(Save.num(s), 1), 65536}
    case Con{p, Con{w, Con{h, Con{s, rest}}}}:
      Opening{Save.num(w), Save.num(h), U32.max(Save.num(s), 1), 0}
    case Con{p, Con{w, Con{h, rest}}}:
      Opening{Save.num(w), Save.num(h), 1, 0}
    case ys:
      Opening{512, 512, 1, 0}

# ---------- the loop, with the readout ----------
# App.run's loop written out, so the `!` is timed apart from the wait for
# the screen: a clock read on each side of the view. `on` holds the switches,
# each its key's bit of Player.kmask: F, 512, the readout in the frame's
# corner, and T, 65536, full screen. Twice a second it takes the mean of the
# `!` over the frames since, in tenths of a millisecond, and the frames a
# second.

type Stat is Data:
  Stat{on: U32, t0: Nat, n: U32, sum: U32, ms10: U32, fps: U32, last: Nat}

def stat_ms(st: Stat) -> U32:
  Stat{on, t0, n, sum, ms10, fps, last} = st
  Bool.pick(U32, Util.on(on, 512), ms10, 0)

def stat_fps(st: Stat) -> U32:
  Stat{on, t0, n, sum, ms10, fps, last} = st
  Bool.pick(U32, Util.on(on, 512), fps, 0)

def stat_new(now: Bool, on: U32, t0: Nat, tb: Nat, +n: U32, +sum: U32, +span: U32, ms10: U32, fps: U32, last: Nat) -> Stat:
  match now:
    case True{}:
      Stat{on, tb, 0, 0, (sum * 10 / n : U32), (n * 1000 / span : U32), last}
    case False{}:
      Stat{on, t0, n, sum, ms10, fps, last}

def stat_add(st: Stat, +ta: Nat, +tb: Nat) -> Stat:
  Stat{on, +t0, n, sum, ms10, fps, last} = st
  +span = U32.from_nat(Nat.min((tb - t0 : Nat), 9999n))
  stat_new((span >= 500 : U32), on, t0, tb, (n + 1 : U32),
    (sum + U32.from_nat(Nat.min((tb - ta : Nat), 999n)) : U32), span, ms10, fps, ta)

def stat_flip(st: Stat, hit: U32) -> Stat:
  Stat{on, t0, n, sum, ms10, fps, last} = st
  Stat{(on .^. hit : U32), t0, n, sum, ms10, fps, last}

def next(window: Window, st: Stat, rest: Window -> Stat -> Player.Game -> IO(Unit), got: Maybe<Player.Game>) -> IO(Unit):
  match got:
    case None{}:
      Window.close(window)
    case Some{g}:
      rest(window, st, g)

def kept(r: Window & Result<&1, &1, U32 & String, Unit>) -> Window:
  (window, done) = r
  window

# asks for full screen, or to leave it, when T's switch went over
def filled(hit: Bool, window: Window, st: Stat) -> IO(Window):
  match hit:
    case False{}:
      IO.pure(Window, window)
    case True{}:
      Stat{on, t0, n, sum, ms10, fps, last} = st
      do IO<Window>:
        r : Window & Result<&1, &1, U32 & String, Unit> <- Window.fullscreen(window, Util.on(on, 65536))
        IO.pure(Window, kept(r))

def keyed(window: Window, st: Stat, r: Player.Game & U32, rest: Window -> Stat -> Player.Game -> IO(Unit)) -> IO(Unit):
  (g, +hit) = r
  +now = stat_flip(st, hit)
  do IO<Unit>:
    shown : Window <- filled(Util.on(hit, 65536), window, now)
    got : Maybe<Player.Game> <- Save.tick(Nil{}, g)
    next(shown, now, rest, got)

# the window holds the mouse while it has the focus and lets it go when the
# focus leaves; asked every frame, it takes the mouse back when it returns
def after(shown: Window & Image & List<Event>, st: Stat, g: Player.Game, rest: Window -> Stat -> Player.Game -> IO(Unit)) -> IO(Unit):
  (window, image, evs) = shown
  do IO<Unit>:
    Unit <- IO.pure(Unit, Image.drop!(image))
    held : Window <- Window.grab(window, True{})
    keyed(held, st, Player.pressed(Player.feed(evs, g), 66048), rest)

def show(window: Window, st: Stat, r: Player.Game & Image, rest: Window -> Stat -> Player.Game -> IO(Unit)) -> IO(Unit):
  (g, image) = r
  do IO<Unit>:
    shown : Window & Image & List<Event> <- Window.frame(window, image)
    after(shown, st, g, rest)

def elapsed(st: Stat, now: Nat) -> U32:
  Stat{on, t0, n, sum, ms10, fps, last} = st
  U32.from_nat(Nat.min(Nat.mod((now - last : Nat), 1048576n), 1048575n))

def turn(window: Window, +st: Stat, g: Player.Game, rest: Window -> Stat -> Player.Game -> IO(Unit)) -> IO(Unit):
  do IO<Unit>:
    +ta : Nat <- IO.now()
    r : Player.Game & Image = Frame.view_stat(Player.advance(g, elapsed(st, ta)), stat_ms(st), stat_fps(st))
    tb : Nat <- IO.now()
    show(window, stat_add(st, ta, tb), r, rest)

def loop(fuel: Nat, window: Window, st: Stat, g: Player.Game) -> IO(Unit):
  match fuel:
    case 0n:
      Window.close(window)
    case 1n+f:
      turn(window, st, g, w => s => h => loop(f, w, s, h))

def run(o: Opening) -> IO(Unit):
  Opening{+w, +h, +s, +on} = o
  do IO<Unit>:
    g : Player.Game <- Save.load(Player.res_of((w / s : U32), (h / s : U32)))
    window : Window <- IO.try(Window, Window.open("Bendcraft", w, h))
    +t : Nat <- IO.now()
    +st : Stat = Stat{on, t, 0, 0, 0, 0, t}
    shown : Window <- filled(Util.on(on, 65536), window, st)
    loop(U32.to_nat(4294967295), shown, st, g)

def main() -> IO(Unit):
  do IO<Unit>:
    IO.print("WASD move | space jump | mouse look | click break | right click place | J/L break/place | 1-9 or wheel choose | P save | F frame time | T full screen | Esc quit")
    xs : List<String> <- IO.args()
    run(size_of(xs))

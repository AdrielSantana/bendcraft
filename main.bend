import Base
import ./src/player.bend as Player
import ./src/frame.bend as Frame
import ./src/day.bend as Day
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
# system smooths W x H up to the screen: `960 540 1 full` fills one of
# 1920 x 1080 with 960 x 540 rays. The arguments start after the program's
# name; `on` is the switches on at the start, Run's.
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

# ---------- the readout ----------
# App.run's loop written out, so a frame's work is timed apart from the wait
# for the screen: a clock read before the steps and one after the view.
# Twice a second the readout takes the mean of it over the frames since, in
# tenths of a millisecond, and the frames a second.

type Stat is Data:
  Stat{t0: Nat, n: U32, sum: U32, ms10: U32, fps: U32}

def stat_new(now: Bool, t0: Nat, tb: Nat, +n: U32, +sum: U32, +span: U32, ms10: U32, fps: U32) -> Stat:
  match now:
    case True{}:
      Stat{tb, 0, 0, (sum * 10 / n : U32), (n * 1000 / span : U32)}
    case False{}:
      Stat{t0, n, sum, ms10, fps}

def stat_add(st: Stat, ta: Nat, +tb: Nat) -> Stat:
  Stat{+t0, n, sum, ms10, fps} = st
  +span = U32.from_nat(Nat.min((tb - t0 : Nat), 9999n))
  stat_new((span >= 500 : U32), t0, tb, (n + 1 : U32),
    (sum + U32.from_nat(Nat.min((tb - ta : Nat), 999n)) : U32), span, ms10, fps)

# ---------- the loop ----------
# What a frame hands the next beside the game. `on` holds the switches, each
# its key's bit of Player.kmask: F, 512, the readout in the frame's corner,
# and T, 65536, full screen; `last` the time the frame began, `from` where
# the player stood before the last step.
type Run is Data:
  Run{on: U32, last: Nat, from: Player.Spot, stat: Stat}

def flipped(run: Run, hit: U32) -> Run:
  Run{on, last, from, stat} = run
  Run{(on .^. hit : U32), last, from, stat}

def kept(r: Window & Result<&1, &1, U32 & String, Unit>) -> Window:
  (window, done) = r
  window

# asks for full screen, or to leave it, when T's switch went over
def filled(hit: Bool, window: Window, run: Run) -> IO(Window):
  match hit:
    case False{}:
      IO.pure(Window, window)
    case True{}:
      Run{on, last, from, stat} = run
      do IO<Window>:
        r : Window & Result<&1, &1, U32 & String, Unit> <- Window.fullscreen(window, Util.on(on, 65536))
        IO.pure(Window, kept(r))

def keyed(window: Window, run: Run, r: Player.Game & U32, rest: Window -> Run -> Player.Game -> IO(Unit)) -> IO(Unit):
  (g, +hit) = r
  +now = flipped(run, hit)
  do IO<Unit>:
    shown : Window <- filled(Util.on(hit, 65536), window, now)
    rest(shown, now, g)

# the window holds the mouse while it has the focus and lets it go when the
# focus leaves; asked every frame, it takes the mouse back when it returns
def after(shown: Window & Image & List<Event>, run: Run, g: Player.Game, rest: Window -> Run -> Player.Game -> IO(Unit)) -> IO(Unit):
  (window, image, evs) = shown
  do IO<Unit>:
    Unit <- IO.pure(Unit, Image.drop!(image))
    held : Window <- Window.grab(window, True{})
    keyed(held, run, Player.pressed(Player.feed(evs, g), 66048), rest)

def show(window: Window, run: Run, r: Player.Game & Image, rest: Window -> Run -> Player.Game -> IO(Unit)) -> IO(Unit):
  (g, image) = r
  do IO<Unit>:
    shown : Window & Image & List<Event> <- Window.frame(window, image)
    after(shown, run, g, rest)

def draw(got: Maybe<Player.Game>, window: Window, run: Run, rest: Window -> Run -> Player.Game -> IO(Unit)) -> IO(Unit):
  match got:
    case None{}:
      Window.close(window)
    case Some{g}:
      Run{+on, +last, +from, +stat} = run
      Stat{t0, n, sum, ms10, fps} = stat
      +lit = Util.on(on, 512)
      do IO<Unit>:
        r : Player.Game & Image = Frame.view_between(from, Day.phase_of(last), Bool.pick(U32, lit, ms10, 0), Bool.pick(U32, lit, fps, 0), Player.spot(g))
        tb : Nat <- IO.now()
        show(window, Run{on, last, from, stat_add(stat, last, tb)}, r, rest)

def stepped(window: Window, on: U32, stat: Stat, now: Nat, r: Player.Spot & Player.Game, rest: Window -> Run -> Player.Game -> IO(Unit)) -> IO(Unit):
  (from, g) = r
  do IO<Unit>:
    got : Maybe<Player.Game> <- Save.alive(g)
    draw(got, window, Run{on, now, from, stat}, rest)

def turn(window: Window, run: Run, g: Player.Game, rest: Window -> Run -> Player.Game -> IO(Unit)) -> IO(Unit):
  Run{on, +last, from, stat} = run
  do IO<Unit>:
    +now : Nat <- IO.now()
    +ms : U32 = U32.from_nat(Nat.min(Nat.mod((now - last : Nat), 1048576n), 1048575n))
    stepped(window, on, stat, now, Player.steps(Day.due(last, now), from, Player.advance(g, ms)), rest)

def loop(fuel: Nat, window: Window, run: Run, g: Player.Game) -> IO(Unit):
  match fuel:
    case 0n:
      Window.close(window)
    case 1n+f:
      turn(window, run, g, w => s => h => loop(f, w, s, h))

# the switches on at the start go over as if their keys were pressed
def started(window: Window, on: U32, +t: Nat, r: Player.Game & Player.Spot) -> IO(Unit):
  (g, at) = r
  keyed(window, Run{0, t, at, Stat{t, 0, 0, 0, 0}}, (g, on), w => s => h => loop(U32.to_nat(4294967295), w, s, h))

def run(o: Opening) -> IO(Unit):
  Opening{+w, +h, +s, on} = o
  do IO<Unit>:
    g : Player.Game <- Save.load(Player.res_of((w / s : U32), (h / s : U32)))
    window : Window <- IO.try(Window, Window.open("Bendcraft", w, h))
    t : Nat <- IO.now()
    started(window, on, t, Player.spot(g))

def main() -> IO(Unit):
  do IO<Unit>:
    IO.print("WASD move | space jump | mouse look | click break | right click place | J/L break/place | 1-9 or wheel choose | P save | F frame time | T full screen | Esc quit")
    xs : List<String> <- IO.args()
    run(size_of(xs))

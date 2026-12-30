import Base
import ./src/player.bend as Player
import ./src/frame.bend as Frame
import ./src/hud.bend as Hud
import ./src/day.bend as Day
import ./src/save.bend as Save
import ./src/util.bend as Util

# Bendcraft: an endless voxel world you can walk, jump, break and build,
# written in Bend and rendered by a `!` on the GPU (Metal) or on every core
# (WebAssembly). The modules under src/ hold the world, the render and the
# player; test/ holds the windowless tests and the benches; LAWS.bend the
# rules the checker proves.

# `bendcraft [W H [S [screen]]]`: a window of W x H, the render S times
# smaller on each side (a power of two: the window's shader scales it up);
# 512 512 1 when nothing is said. A fourth number, the screen's width in
# points, opens it in full screen, where the system smooths W x H up to the
# screen: `960 540 1 1920` fills one of 1920 x 1080 with 960 x 540 rays. The
# arguments start after the program's name; `on` is the switches on at the
# start and `hud` the HUD's screen, Run's.
type Opening is Data:
  Opening{w: U32, h: U32, s: U32, on: U32, hud: Hud.Hud}

# the HUD's screen over a render w x h shown `wide` points across: a pixel is
# a point of a small window and whole points of a wide one, so that the
# hotbar keeps its size on the glass whatever the scale
def laid(+w: U32, +h: U32, +wide: U32) -> Hud.Hud:
  +a = (wide / U32.max((wide / 735 : U32), 1) : U32)
  Hud.blank(a, (h * a / w : U32))

def opening(+w: U32, +h: U32, s: U32) -> Opening:
  Opening{w, h, U32.max(s, 1), 0, laid(w, h, w)}

def filling(+w: U32, +h: U32, s: U32, wide: U32) -> Opening:
  Opening{w, h, U32.max(s, 1), 65536, laid(w, h, wide)}

def size_of(xs: List<String>) -> Opening:
  match xs:
    case Con{p, Con{w, Con{h, Con{s, Con{wide, rest}}}}}:
      filling(Save.num(w), Save.num(h), Save.num(s), Save.num(wide))
    case Con{p, Con{w, Con{h, Con{s, rest}}}}:
      opening(Save.num(w), Save.num(h), Save.num(s))
    case Con{p, Con{w, Con{h, rest}}}:
      opening(Save.num(w), Save.num(h), 1)
    case ys:
      opening(512, 512, 1)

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
# the player stood before the last step, `hud` the HUD on the window.
type Run is Data:
  Run{on: U32, last: Nat, from: Player.Spot, stat: Stat, hud: Hud.Hud}

def flipped(run: Run, hit: U32) -> Run:
  Run{on, last, from, stat, hud} = run
  Run{(on .^. hit : U32), last, from, stat, hud}

def kept(r: Window & Result<&1, &1, U32 & String, Unit>) -> Window:
  (window, done) = r
  window

# asks for full screen, or to leave it, when T's switch went over
def filled(hit: Bool, window: Window, run: Run) -> IO(Window):
  match hit:
    case False{}:
      IO.pure(Window, window)
    case True{}:
      Run{on, last, from, stat, hud} = run
      do IO<Window>:
        r : Window & Result<&1, &1, U32 & String, Unit> <- Window.fullscreen(window, Util.on(on, 65536))
        IO.pure(Window, kept(r))

def keyed(window: Window, old: Image, run: Run, r: Player.Game & U32, rest: Window -> Image -> Run -> Player.Game -> IO(Unit)) -> IO(Unit):
  (g, +hit) = r
  +now = flipped(run, hit)
  do IO<Unit>:
    shown : Window <- filled(Util.on(hit, 65536), window, now)
    rest(shown, old, now, g)

# the window holds the mouse while it has the focus and lets it go when the
# focus leaves; asked every frame, it takes the mouse back when it returns
def after(shown: Window & Image & List<Event>, run: Run, g: Player.Game, rest: Window -> Image -> Run -> Player.Game -> IO(Unit)) -> IO(Unit):
  (window, image, evs) = shown
  do IO<Unit>:
    held : Window <- Window.grab(window, True{})
    keyed(held, image, run, Player.pressed(Player.feed(evs, g), 66048), rest)

def show(window: Window, run: Run, r: Player.Game & Image, rest: Window -> Image -> Run -> Player.Game -> IO(Unit)) -> IO(Unit):
  (g, image) = r
  do IO<Unit>:
    shown : Window & Image & List<Event> <- Window.frame(window, image)
    after(shown, run, g, rest)

def bare(r: Window & Image) -> Window:
  (window, image) = r
  window

# the HUD drawn again, when a word of it changed
def overlaid(same: Bool, window: Window, +hud: Hud.Hud) -> IO(Window):
  match same:
    case True{}:
      IO.pure(Window, window)
    case False{}:
      Hud.Hud{w, h, sel, items, stat, flame} = hud
      do IO<Window>:
        r : Window & Image <- Window.overlay(window, w, h, Hud.image(hud))
        IO.pure(Window, bare(r))

def drawn(window: Window, old: Image, run: Run, r: Player.Game & Hud.Hud, rest: Window -> Image -> Run -> Player.Game -> IO(Unit)) -> IO(Unit):
  Run{on, +last, +from, +stat, was} = run
  (g, +hud) = r
  do IO<Unit>:
    over : Window <- overlaid(Hud.same(was, hud), window, hud)
    v : Player.Game & Image = Frame.view_between(old, from, Day.phase_of(last), Player.spot(g))
    tb : Nat <- IO.now()
    show(over, Run{on, last, from, stat_add(stat, last, tb), hud}, v, rest)

def draw(got: Maybe<Player.Game>, window: Window, old: Image, +run: Run, rest: Window -> Image -> Run -> Player.Game -> IO(Unit)) -> IO(Unit):
  match got:
    case None{}:
      Window.close(window)
    case Some{g}:
      Run{on, last, from, stat, hud} = run
      Stat{t0, n, sum, ms10, fps} = stat
      drawn(window, old, run, Hud.of(hud, Bool.pick(U32, Util.on(on, 512), Hud.stat_of(ms10, fps), 0), g), rest)

def stepped(window: Window, old: Image, on: U32, stat: Stat, hud: Hud.Hud, now: Nat, r: Player.Spot & Player.Game, rest: Window -> Image -> Run -> Player.Game -> IO(Unit)) -> IO(Unit):
  (from, g) = r
  do IO<Unit>:
    got : Maybe<Player.Game> <- Save.alive(g)
    draw(got, window, old, Run{on, now, from, stat, hud}, rest)

def turn(window: Window, old: Image, run: Run, g: Player.Game, rest: Window -> Image -> Run -> Player.Game -> IO(Unit)) -> IO(Unit):
  Run{on, +last, from, stat, hud} = run
  do IO<Unit>:
    +now : Nat <- IO.now()
    +ms : U32 = U32.from_nat(Nat.min(Nat.mod((now - last : Nat), 1048576n), 1048575n))
    stepped(window, old, on, stat, hud, now, Player.steps(Day.due(last, now), from, Player.advance(g, ms)), rest)

def loop(fuel: Nat, window: Window, old: Image, run: Run, g: Player.Game) -> IO(Unit):
  match fuel:
    case 0n:
      Window.close(window)
    case 1n+f:
      turn(window, old, run, g, w => i => s => h => loop(f, w, i, s, h))

# the switches on at the start go over as if their keys were pressed
def started(window: Window, on: U32, hud: Hud.Hud, +t: Nat, r: Player.Game & Player.Spot) -> IO(Unit):
  (g, at) = r
  keyed(window, Pix{0}, Run{0, t, at, Stat{t, 0, 0, 0, 0}, hud}, (g, on), w => i => s => h => loop(U32.to_nat(4294967295), w, i, s, h))

def run(o: Opening) -> IO(Unit):
  Opening{+w, +h, +s, on, hud} = o
  do IO<Unit>:
    g : Player.Game <- Save.load(Player.res_of((w / s : U32), (h / s : U32)))
    window : Window <- IO.try(Window, Window.open("Bendcraft", w, h))
    t : Nat <- IO.now()
    started(window, on, hud, t, Player.spot(g))

def main() -> IO(Unit):
  do IO<Unit>:
    IO.print("WASD move | space jump | mouse look | click break | right click place | J/L break/place | 1-9 or wheel choose | P save | F frame time | T full screen | Esc quit")
    xs : List<String> <- IO.args()
    run(size_of(xs))

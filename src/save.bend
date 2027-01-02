import Base
import ./util.bend as Util
import ./world.bend as World
import ./player.bend as Player
import ./inventory.bend as Inventory

# SAVE AND LOAD: the edited sections and where the player stands, as text.
#
# The file is file() in the working directory: a first line with
# the corner, position, look, chosen block, day clock and the sixteen
# counts (Inventory.empty), then a line per edited section: its key "x,z,s" and its fourteen words. The
# game loads it at start and writes it on P and on quit; a line that does
# not fit is skipped. Floats travel as thousandths, offset by a thousand so
# they stay positive. `bendcraft.save` is the first world's, 32 blocks tall:
# what stands in it has no place in this one, so it is neither read nor
# written over.

def file() -> String: "bendcraft-2.save"

def enc(+v: F32) -> U32:
  F32.to_u32(((v + 1000.0) * 1000.0 : F32))

def dec(+n: U32) -> F32:
  (U32.to_f32(n) / 1000.0 - 1000.0 : F32)

def num(s: String) -> U32:
  Maybe.default(&2, U32, U32.read(s), 0)

# the player's place along x or z, which is in the window's middle column
# (Player.step_bump): a number the file lost would march the window there
def middle(s: String) -> F32:
  F32.clamp(dec(num(s)), 64.0, 64.999)

# --- writing ---------------------------------------------------------------

# a section's line, before the lines after it
def col_line(kv: Sigma<&2, &2, String, _ => World.Col>, rest: String) -> String:
  (k, c) = kv
  World.Col{m, Util.Four{a, b, cc, d}, water, World.Levels{l0, l1, l2, l3, l4, l5, l6, l7}} = c
  String.join([k, U32.show(m), U32.show(a), U32.show(b), U32.show(cc), U32.show(d), U32.show(water),
    U32.show(l0), U32.show(l1), U32.show(l2), U32.show(l3), U32.show(l4), U32.show(l5), U32.show(l6), U32.show(l7)], " ") ++ rest

def col_lines(kvs: List<&2, Sigma<&2, &2, String, _ => World.Col>>) -> String:
  match kvs:
    case Nil{}:
      ""
    case Con{kv, rest}:
      "\n" ++ col_line(kv, col_lines(rest))

def counts_text(xs: List<&2, Nat>) -> String:
  match xs:
    case Nil{}:
      ""
    case Con{h, t}:
      " " ++ Nat.show(h) ++ counts_text(t)

def text(g: Player.Game) -> Player.Game & String:
  Player.G{World.W{ring, +meta}, +me} = g
  World.Meta{m, ox, oz, q, np, gone} = meta
  Player.Me{px, py, pz, yaw, pit, vy, held, edge, sel, res, clock, bag} = me
  (Player.G{World.W{ring, meta}, me},
   String.join(["bendcraft", "2", U32.show(ox), U32.show(oz), U32.show(enc(px)), U32.show(enc(py)), U32.show(enc(pz)),
     U32.show(enc(Util.wrap(yaw))), U32.show(enc(pit)), U32.show(sel), U32.show(clock)], " ") ++ counts_text(bag)
   ++ col_lines(Map.to_list(&2, World.Col, m)))

def told(r: Result<&1, &1, U32 & String, Unit>) -> IO(Unit):
  match r:
    case Fail{e}:
      IO.print("could not save")
    case Done{u}:
      IO.pure(Unit, u)

def written(fr: File & Result<&1, &1, U32 & String, Unit>) -> IO(Unit):
  (f, r) = fr
  do IO<Unit>:
    File.close(f)
    told(r)

def opened_w(s: String, r: Result<&1, &1, U32 & String, File>) -> IO(Unit):
  match r:
    case Fail{e}:
      told(Fail{e})
    case Done{f}:
      IO.bind(File & Result<&1, &1, U32 & String, Unit>, Unit, File.write(f, s), written)

def save_text(path: String, r: Player.Game & String) -> IO(Player.Game):
  (g, s) = r
  do IO<Player.Game>:
    o : Result<&1, &1, U32 & String, File> <- File.open(path, "w")
    opened_w(s, o)
    IO.pure(Player.Game, g)

def save_to(path: String, g: Player.Game) -> IO(Player.Game):
  save_text(path, text(g))

def save(g: Player.Game) -> IO(Player.Game):
  save_to(file(), g)

# --- reading ---------------------------------------------------------------

def col_of(fs: List<&2, String>, m: Map<&2, World.Col>) -> Map<&2, World.Col>:
  match fs:
    case Con{k, Con{ms, Con{a, Con{b, Con{c, Con{d, Con{water, Con{l0, Con{l1, Con{l2, Con{l3, Con{l4, Con{l5, Con{l6, Con{l7, rest}}}}}}}}}}}}}}}:
      Map.set(&2, World.Col, m, k, World.Col{num(ms), Util.Four{num(a), num(b), num(c), num(d)}, num(water),
        World.Levels{num(l0), num(l1), num(l2), num(l3), num(l4), num(l5), num(l6), num(l7)}})
    case short:
      m

def cols_of(ls: List<&2, String>, m: Map<&2, World.Col>) -> Map<&2, World.Col>:
  match ls:
    case Nil{}:
      m
    case Con{l, rest}:
      cols_of(rest, col_of(String.split(l, ' '), m))

# the counts, zero where the header is short
def counts_of(n: Nat, fs: List<&2, String>) -> List<&2, Nat>:
  match n:
    case 0n:
      Nil{}
    case 1n+p:
      match fs:
        case Nil{}:
          Con{0n, counts_of(p, Nil{})}
        case Con{h, t}:
          Con{Maybe.default(&2, Nat, Nat.read(h), 0n), counts_of(p, t)}

def game_of(fs: List<&2, String>, ls: List<&2, String>, +res: U32) -> Player.Game:
  match fs:
    case Con{tag, Con{ver, Con{ox, Con{oz, Con{px, Con{py, Con{pz, Con{yaw, Con{pit, Con{sel, Con{clock, counts}}}}}}}}}}}:
      Player.G{World.load_world(World.edited(Player.room_for(res), cols_of(ls, Map.new(&2, World.Col)), num(ox), num(oz))),
               Player.Me{middle(px), dec(num(py)), middle(pz), dec(num(yaw)), dec(num(pit)), 0.0, 0, 0, (num(sel) % 16 : U32), res, num(clock), counts_of(Inventory.slots(), counts)}}
    case short:
      Player.start_at(res)

def parse(ls: List<&2, String>, +res: U32) -> Player.Game:
  match ls:
    case Nil{}:
      Player.start_at(res)
    case Con{head, rest}:
      game_of(String.split(head, ' '), rest, res)

def load_text(r: Result<&1, &1, U32 & String, String>, +res: U32) -> Player.Game:
  match r:
    case Fail{e}:
      Player.start_at(res)
    case Done{s}:
      parse(String.lines(s), res)

def read_fin(+res: U32, fr: File & Result<&1, &1, U32 & String, String>) -> IO(Player.Game):
  (f, r) = fr
  do IO<Player.Game>:
    File.close(f)
    IO.pure(Player.Game, load_text(r, res))

def sized_r(+res: U32, f: File, r: Result<&1, &1, U32 & String, U32>) -> IO(Player.Game):
  match r:
    case Fail{e}:
      do IO<Player.Game>:
        File.close(f)
        IO.pure(Player.Game, Player.start_at(res))
    case Done{n}:
      IO.bind(File & Result<&1, &1, U32 & String, String>, Player.Game, File.read(f, n), read_fin(res))

def sized(+res: U32, fr: File & Result<&1, &1, U32 & String, U32>) -> IO(Player.Game):
  (f, r) = fr
  sized_r(res, f, r)

def opened_r(+res: U32, r: Result<&1, &1, U32 & String, File>) -> IO(Player.Game):
  match r:
    case Fail{e}:
      IO.pure(Player.Game, Player.start_at(res))
    case Done{f}:
      IO.bind(File & Result<&1, &1, U32 & String, U32>, Player.Game, File.size(f), sized(res))

def load_from(path: String, +res: U32) -> IO(Player.Game):
  IO.bind(Result<&1, &1, U32 & String, File>, Player.Game, File.open(path, "r"), opened_r(res))

def load(+res: U32) -> IO(Player.Game):
  load_from(file(), res)

# --- the file after the steps: P saves, quitting saves ----------------------

def after_save(quit: Bool, g: Player.Game) -> IO(Maybe<Player.Game>):
  match quit:
    case True{}:
      IO.pure(Maybe<Player.Game>, None{})
    case False{}:
      IO.pure(Maybe<Player.Game>, Some{g})

def alive_go(act: Bool, +quit: Bool, path: String, g: Player.Game) -> IO(Maybe<Player.Game>):
  match act:
    case True{}:
      IO.bind(Player.Game, Maybe<Player.Game>, save_to(path, g), after_save(quit))
    case False{}:
      IO.pure(Maybe<Player.Game>, Some{g})

def alive_at(path: String, g: Player.Game) -> IO(Maybe<Player.Game>):
  Player.G{w, Player.Me{px, py, pz, yaw, pit, vy, held, +edge, sel, res, clock, bag}} = g
  +quit = Util.on(edge, 4096)
  alive_go(quit || Util.on(edge, 256), quit, path, Player.G{w, Player.Me{px, py, pz, yaw, pit, vy, held, (edge .&. U32.not(4352) : U32), sel, res, clock, bag}})

def alive(g: Player.Game) -> IO(Maybe<Player.Game>):
  alive_at(file(), g)

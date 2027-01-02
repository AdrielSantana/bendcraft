import Base
import ../src/skins.bend as Skins
import ../src/skin.bend as Skin
import ../src/util.bend as Util
import ../src/player.bend as Player
import ../src/world.bend as World
import ../src/layout.bend as Layout
import ../src/save.bend as Save

# What the windowless tests share: a check that prints ok or dies, a world of
# no blocks, the game stepped, pressed and loaded again, what a read says
# without the world it read, and a picture's hash.

def expect(ok: Bool, name: String) -> IO(Unit):
  match ok:
    case True{}: IO.print("ok " ++ name)
    case False{}: IO.die(Unit, 1, "failed " ++ name)

def near(a: F32, b: F32, epsilon: F32) -> Bool:
  (F32.abs((a - b : F32)) <= epsilon : F32)

# no terrain, the window's corner at o on both axes
def empty(+o: U32) -> World.World:
  World.bare(Layout.depth(), o, o)

def word(r: Array<U32> & U32) -> U32:
  (w, x) = r
  x

def ring(r: Array<U32> & U32) -> Array<U32>:
  (w, x) = r
  w

def yes(r: Array<U32> & Bool) -> Bool:
  (w, x) = r
  x

def cell(r: World.World & U32) -> U32:
  (w, x) = r
  x

def solid(r: World.World & Bool) -> Bool:
  (w, x) = r
  x

# a game's world, without who plays it
def world(g: Player.Game) -> World.World:
  Player.G{w, me} = g
  w

# a world the program is done with
def spent(w: World.World) -> IO(Unit):
  World.W{ring, meta} = w
  IO.pure(Unit, Unit{})

# the camera a hundredth of a radian round, ms later
def turned(+ms: U32, g: Player.Game) -> Player.Game:
  Player.G{w, me} = g
  Player.Me{px, py, pz, yaw, pit, vy, held, edge, sel, res, clock, bag} = me
  Player.G{w, Player.Me{px, py, pz, (yaw + 0.01 : F32), pit, vy, held, edge, sel, res, (clock + ms : U32), bag}}

def ticks(n: Nat, g: Player.Game) -> Player.Game:
  match n:
    case 0n:
      g
    case 1n+m:
      ticks(m, Player.step(g))

def one(e: Event) -> List<Event>:
  Con{e, Nil{}}

def say(tag: String, r: Player.Game & String) -> IO(Player.Game):
  (g, s) = r
  do IO<Player.Game>:
    IO.print(tag ++ s)
    IO.pure(Player.Game, g)

# the game after a key's press and a step
def press(code: U32, g: Player.Game) -> Player.Game:
  Player.step(Player.feed(one(Key{code, True{}}), g))

# the game its save's text loads
def restored(r: Player.Game & String) -> Player.Game:
  (g, text) = r
  Save.parse(String.lines(text), Player.res512())

# the level of a local cell in one of the lights' planes (src/layout.bend)
def level_fin(+y: U32, r: World.World & U32) -> World.World & U32:
  (w, word) = r
  (w, World.nib_get(word, y))

def level(w: World.World, +plane: U32, +x: U32, +y: U32, +z: U32) -> World.World & U32:
  level_fin(y, World.word_at(w, x, y, z, Layout.level_at(plane, 0, y)))

def mix(+a: U32, b: U32) -> U32:
  ((a .^. U32.shrn(a, 15n)) * 2246822519 + b : U32)

def four(+a: U32, +b: U32, +c: U32, +d: U32) -> U32:
  mix(mix(mix(mix(17, a), b), c), d)

# the picture's hash, the same however its tree is cut: a square of one
# colour is hashed as the four it could be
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
          +h = hash(j, Pix{c})
          four(h, h, h, h)
        case Qua{tl, tr, bl, br}:
          a b c d = hash(j, tl) hash(j, tr) hash(j, bl) hash(j, br)
          four(a, b, c, d)

# a game in its skins, as main.bend plays it
def clad(g: Player.Game) -> Player.Game:
  Player.G{w, me} = g
  Player.G{Skins.clad(w), me}

# Each skin its one colour alone, so that a pixel with the texture off says
# which it read: a height that leaves the light as it is, and the climate's
# green in the grass's top.
def hue(+skin: U32) -> U32: Util.rgb((90 + skin * 6 : U32), (200 - skin * 4 : U32), (60 + skin * 5 : U32))

def hued_go(n: Nat, w: Array<U32>, +skin: U32) -> Array<U32>:
  match n:
    case 0n:
      Array.set(U32, w, Skin.card_at(16), Skin.card(0, 0, 0, 0, 0, 0, 0, 1))
    case 1n+m:
      hued_go(m, Array.set(U32, w, Skin.begin(skin, 8), (157 * 16777216 + hue(skin) : U32)), (skin + 1 : U32))

def hued(w: Array<U32>) -> Array<U32>: hued_go(23n, w, 0)

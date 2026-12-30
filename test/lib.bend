import Base
import ../src/player.bend as Player

# What every windowless test needs: a check that prints ok or dies, two
# floats near each other, ticks of the game, one event, a line said with
# its game, and a picture's hash.

def expect(ok: Bool, name: String) -> IO(Unit):
  match ok:
    case True{}: IO.print("ok " ++ name)
    case False{}: IO.die(Unit, 1, "failed " ++ name)

def near(a: F32, b: F32, epsilon: F32) -> Bool:
  (F32.abs((a - b : F32)) <= epsilon : F32)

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

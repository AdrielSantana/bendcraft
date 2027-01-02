import Base

# Counts stay on the host as naturals. Every accepted edit transfers one
# item between a cell and its type's count; an occupied placement or an
# empty break changes neither. The receipt gates the actual world write.
type Transfer is Data:
  Transfer{solid: Bool, count: Nat, changed: Bool}

def transfer(put: Bool, solid: Bool, n: Nat) -> Transfer:
  match put solid:
    case False{} False{}:
      Transfer{False{}, n, False{}}
    case False{} True{}:
      Transfer{False{}, 1n+n, True{}}
    case True{} True{}:
      Transfer{True{}, n, False{}}
    case True{} False{}:
      match n:
        case 0n:
          Transfer{False{}, 0n, False{}}
        case 1n+p:
          Transfer{True{}, p, True{}}

def stock(m: Transfer) -> Nat:
  Transfer{solid, +n, changed} = m
  Bool.pick(Nat, solid, 1n+n, n)

def again(put: Bool, m: Transfer) -> Transfer:
  Transfer{solid, n, changed} = m
  transfer(put, solid, n)

def trace(actions: List<Bool>, m: Transfer) -> Transfer:
  match actions:
    case Nil{}:
      m
    case Con{put, rest}:
      trace(rest, again(put, m))

# The game creates sixteen counts, one a type: water's, the ninth, is the
# bucket's units, and the torch's, the tenth, stays 0. An edit preserves
# their number, and an invalid slot is rejected.
def slots() -> Nat: 16n

def empty() -> List<&2, Nat>:
  List.replicate(Nat, slots(), 0n)

def count(xs: List<&2, Nat>, i: Nat) -> Nat:
  Maybe.default(&2, Nat, List.get(&2, Nat, xs, i), 0n)

type Edit is Data:
  Edit{counts: List<&2, Nat>, changed: Bool}

def replace(t: List<&2, Nat>, m: Transfer) -> Edit:
  Transfer{solid, n, changed} = m
  Edit{Con{n, t}, changed}

def prepend(h: Nat, e: Edit) -> Edit:
  Edit{xs, changed} = e
  Edit{Con{h, xs}, changed}

def edit(xs: List<&2, Nat>, i: Nat, put: Bool, solid: Bool) -> Edit:
  match xs:
    case Nil{}:
      Edit{Nil{}, False{}}
    case Con{h, t}:
      match i:
        case 0n:
          replace(t, transfer(put, solid, h))
        case 1n+p:
          prepend(h, edit(t, p, put, solid))

def edited(e: Edit) -> List<&2, Nat>:
  Edit{xs, changed} = e
  xs

# What the HUD shows, in words that say at a glance whether it changed:
# four seven-bit display counts a word, the bucket's its full cells.
# 100 means "99+" in the HUD, without truncating the saved natural count.
def display(n: Nat) -> U32:
  U32.from_nat(Nat.min(n, 100n))

# the bucket's full cells, the pours it holds
def pail(units: Nat) -> U32:
  U32.min((U32.from_nat(units) / 255 : U32), 100)

def shown(+slot: Nat, bag: List<&2, Nat>) -> U32:
  +n = count(bag, slot)
  Bool.pick(U32, Nat.is_eq(slot, 8n), pail(n), display(n))

type Shown is Data:
  Shown{a: U32, b: U32, c: U32, d: U32}

def pack4(a: U32, b: U32, c: U32, d: U32) -> U32:
  (a % 128 + 128 * (b % 128 + 128 * (c % 128 + 128 * (d % 128))) : U32)

def shown4(+slot: Nat, +bag: List<&2, Nat>) -> U32:
  pack4(shown(slot, bag), shown((1n + slot : Nat), bag), shown((2n + slot : Nat), bag), shown((3n + slot : Nat), bag))

def hud(+bag: List<&2, Nat>) -> Shown:
  Shown{shown4(0n, bag), shown4(4n, bag), shown4(8n, bag), shown4(12n, bag)}

def hud_count(s: Shown, +slot: U32) -> U32:
  Shown{a, b, c, d} = s
  (U32.shrn(Bool.pick(U32, (slot < 8 : U32), Bool.pick(U32, (slot < 4 : U32), a, b), Bool.pick(U32, (slot < 12 : U32), c, d)), U32.to_nat((slot % 4 * 7 : U32))) % 128 : U32)

def hud_same(s: Shown, t: Shown) -> Bool:
  Shown{a, b, c, d} = s
  Shown{e, f, g, h} = t
  U32.is_eq(a, e) && U32.is_eq(b, f) && U32.is_eq(c, g) && U32.is_eq(d, h)

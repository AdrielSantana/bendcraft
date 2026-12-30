import Base

# One turn is 2^20 milliseconds (17 minutes 28.576 seconds). The clock
# counts milliseconds across the days, the weather's input, and its word
# wraps after 4096 whole turns, so the phase, the sun's, never jumps.
def length() -> U32: 1048576

def phase(t: U32) -> U32: (t .&. 1048575 : U32)

def advance(t: U32, ms: U32) -> U32: (t + ms : U32)

# the clock ms on, 64 times as fast forward (fast) or back (back), and
# back no further than the first dawn: the keys H and G held, for a demo
def run(+t: U32, +ms: U32, +fast: Bool, +back: Bool) -> U32:
  Bool.pick(U32, back, (t - U32.min(t, (ms * 64 : U32)) : U32), advance(t, Bool.pick(U32, fast, (ms * 64 : U32), ms)))

def morning() -> U32: 154747

# the player's steps run at sixty a second of the clock on the wall (ms),
# whatever the frames a second: the steps due between two frames are the
# sixtieths that ended between them, at most six, so that a game slower than
# ten frames a second slows down in place of falling ever further behind
def tick_of(t: Nat) -> Nat:
  Nat.div(Nat.mul(t, 3n), 50n)

def due(last: Nat, now: Nat) -> Nat:
  Nat.min(Nat.sub(tick_of(now), tick_of(last)), 6n)

# how far into the next step a frame is, 0 to 1
def phase_of(t: Nat) -> F32:
  (U32.to_f32(U32.from_nat(Nat.mod(Nat.mul(t, 3n), 50n))) / 50.0 : F32)

def angle(t: U32) -> F32:
  (U32.to_f32(phase(t)) * (6.2831853 / 1048576.0) : F32)

def sun_x(t: U32) -> F32: (0.8 * F32.cos(angle(t)) : F32)
def sun_y(t: U32) -> F32: F32.sin(angle(t))
def sun_z(t: U32) -> F32: (0.6 * F32.cos(angle(t)) : F32)

# Buying frame time

What a ray caster can do to cost less, borrowed from the industry and
shaped for Bend, each tried alone and kept only for what it measures.
The budget itself is in [roadmap.md](roadmap.md) ("The budget").

## Where the time goes

The baseline, 2026-09-28, the meadow's grass and flowers before
techniques 1 and 4 (three walks to 40 blocks, cupped flowers): the least
of six runs, ms a frame.

| | meadow | bench's view | hill | night, all sky |
|---|---|---|---|---|
| all on, 1470×796 | 57.8 | 44.2 | 45.4 | 21.0 |
| grass off | 20.8 | 27.4 | 26.2 | 21.6 |
| rays alone | 10.4 | 13.2 | 11.8 | 9.8 |
| all on, 735×398 | 17.0 | 13.0 | 12.4 | 6.4 |
| grass off | 6.0 | 7.8 | 7.8 | 6.2 |
| rays alone | 3.0 | 3.8 | 3.6 | 3.0 |

The meadow (test/profile.bend's `meadow`, py 21.6, looking down the
field) is past 60 frames a second at the player's scale 2, and the grass
is two thirds of it. Its walks' steps are most of that: taking every
blade out of the coarse walk read 58.4 → 54.2 at 1470×796. The rays that
skim the grass towards the horizon cross dozens of cells each.

After techniques 1 and 4, six alternated rounds against that baseline:
the meadow 59.8 → 55.2 ms at 1470×796 and 16.6 → 15.8 at 735×398, back
under 60 frames a second; the bench's view 47.6 → 41.8 and 12.2 → 11.8,
the hill 46.6 → 44.4 and 12.6 → 12.4.

The meadow's grass, split (2026-09-28, six rotated rounds, the meadow at
1470×796, 54.6 ms all on, 19.8 with the walks off): the fine walk 19.4,
the coarse 7.8, the broad 4.8; the rim's bookkeeping nothing. Of the
blades' tests, some 15 ms: the three more blades of the near cells 3.6,
the flowers nothing, and a blade's setup (its hash, root, lean, height
and push) some 60% of a test, the ray against it the rest (setup made
trivial: 53.0 → 44.2; no test at all 38.0). A map of each pixel's steps
says the fine walk's tested cells lie over the whole near carpet, some 3
a pixel, each of up to six blades, and the skimming rays' extra steps
are mostly empty. The frame is throughput-bound: techniques 5, 17 and
22, each cutting the skimming rays' work, gave a millisecond at most.
The lanes of a SIMD group run their pixels together, so a step pays the
tests whenever one sibling tests: from the step maps, a group's fine walk
takes about twice its pixels' mean (1.7 to 2.1 in three views, walks
merged into one loop or not). Every blade near the eye is set up again
for each of the some 500 rays that cross its cell.

Split again on the frame of 20 (2026-12-30, 735×462, the mean of eight views
8.36 ms): the whole meadow 2.24, 2.75 where the view is all meadow and 3.87
at the lake in the rain; of it the fine walk 0.91, the coarse 0.34, the
broad 0.25, the mirrors' 0.40, the rain's own copy 0.07 (0.62 at the lake in
the rain); by work, the blades' tests 1.24, the shading 0.42 with its glance
at the sun 0.20, the flowers 0.21. After 50 and 51 the meadow is 1.6 of 6.0,
2.1 where it fills the view, the mirrors' 0.28 of that.

## Bend against Metal by hand

`limit/` writes the game's pixel, all of it, in Metal: `port.py` turns
`src/` into it def for def, and `fast.metal` holds what a Metal programmer
would then change without the picture showing it. Beside them Bend's own
pixel, the C its compiler writes, runs under a plain dispatch, with none of
the runtime's rings and turns and no tree; it draws Bend's picture bit for
bit. The port parts from it in at most 0.6% of the pixels, some 30 of 340
thousand by over 8 levels, where a sum rounds the other way. On an M5 of 8
cores (2026-12-30), ms a frame with the camera turning, the medians of six
and five alternated rounds:

| | 735×462: Bend | its pixel, plain | by hand | 1470×924: Bend | its pixel, plain | by hand |
|---|---|---|---|---|---|---|
| start | 4.12 | 2.78 | 2.13 | 11.3 | 9.4 | 7.2 |
| meadow | 4.31 | 2.99 | 2.17 | 12.5 | 10.4 | 7.3 |
| hill | 4.19 | 2.86 | 2.09 | 12.0 | 9.9 | 7.1 |
| lake | 4.62 | 3.27 | 2.38 | 13.7 | 11.4 | 8.3 |
| lake in the rain | 5.88 | 4.28 | 3.12 | 17.5 | 14.9 | 10.8 |
| meadow by torchlight | 4.22 | 2.85 | 2.17 | 12.2 | 9.9 | 7.3 |
| night lake | 4.47 | 3.13 | 2.26 | 13.2 | 10.9 | 7.8 |
| night sky | 2.75 | 1.41 | 0.82 | 7.0 | 4.7 | 2.4 |
| mean | 4.32 | 2.95 | 2.14 | 12.4 | 10.2 | 7.3 |

The whole difference, by parts that sum to it within 0.05, each measured by a build
that has the part and one that has not, or by the GPU's clock around each
of the runtime's passes (`test/trace.py`):

| the mean of the views | 735×462 | 1470×924 |
|---|---|---|
| by hand | 2.14 | 7.29 |
| no function constants (no rain, no torch, no night where the frame has none) | 0.16 | 0.57 |
| no half floats, no hop in the grass's walk, calls where Bend has them | 0.14 | 0.51 |
| pixels as words read back by a second pass, 128 lanes a group | 0.06 | 0.23 |
| Bend's C against the port | 0.09 | 0.22 |
| the camera read from memory, not a constant of the frame | 0.36 | 1.36 |
| the image as a tree: its turn, less the plain pass that reads the pixels | 0.91 | 1.78 |
| the growth of the pixels' tasks | 0.26 | 0.28 |
| what the runtime runs around a lane's work | 0.17 | 0.23 |
| from the host to the GPU and back, over a plain dispatch's | 0.03 | 0 |
| Bend | 4.32 | 12.4 |

With no pixel traced a frame takes 1.5 and 2.7 ms; a plain dispatch, 0.2.

What `src/` can still take of it is little, and "Tried" below has the
numbers. The rest belongs to the runtime and the compiler, which this frame
leaves as they are. Bounds for each, measured:

- **A window that takes the array of pixels** in place of a tree: the same
  frame without its second turn reads 3.29 and 10.5 ms, and the haze and
  the rain, laid on in the pixels' own turn, 0.05 and 0.19 more.
- **A frame's constants in a constant buffer**: Metal finds once a frame
  what follows from them alone. 0.36 and 1.36 ms, by the numbers that ride
  there: the sun's direction 0.16 and 0.63, the camera's angles and size
  0.08 and 0.32, the clock and the weather 0.04 and 0.17, the maps' corners
  0.03 and 0.12, the eye and the lens nothing.
- **A cheaper turn**: at most the 0.43 and 0.51 of the growth and of what
  runs around a lane.
- **Half floats**, alone: 0 to 0.1, and 0.2.

**The frames a second it holds.** 480 frames, 60 a view, the `!` alone, none
over the budget, run twice: 880×553 rays at 120 frames a second and 1380×868
at 60. The lake in the rain sets both (7.7 and 15.6 ms on the mean, 8.1 and
16.2 at worst); every other view holds 940×590 at 120 with 1.5 ms to spare
and 1440×905 at 60 with 3.

## How to try one

- One technique a build, against the build before, six alternated rounds
  with the game closed (`pgrep -fl build/bendcraft` first), the least of
  each row; at 1470×796 and at 735×398, the player's scale 2.
- Views: the meadow, the bench's, the hill (py 27 over the valley) and
  the night's all sky for the clouds.
- The picture: the bench's digest when the technique should not change
  it; when it does, renders beside the build before, judged by eye.
- Each result goes in its line below, kept or dropped, with its numbers.

## Cheaper steps

A step is the unit of cost: the near DDA's 60, the far walk's up to 128
with its cell skip, a shadow's 24, a mirror's 32, the clouds' 16, the
grass's three walks of up to 64.

- **1. The grass's patch from a map** — kept (2026-09-28). A block
   column's patch computed a lattice noise, two sines, two divisions and
   a hash at every new block of a walk. The split first, four rotated
   rounds at 1470×796: the patch constant read the meadow 58.6 → 52.8 ms
   and the hill 46.6 → 42.8; without its divisions, 56.4 and 46.6. Its
   lasting part is a function of the column mod 256, so `src/meadow.bend`
   writes it in 2^16 words past the clouds' map at the world's birth (how
   wild the meadow grows, the flower's kind, the wind's phase along z), and
   the patch reads a word and keeps one sine for the wind. Six alternated
   rounds: the meadow 56.4 → 54.8, the bench's view 47.6 → 44.0, the hill
   46.2 → 44.4. The wind no longer jumps where the window's columns wrap
   past 256.
- **2. No division in a step** — worth nothing here (2026-09-28): the
   patch's two, taken out, read the meadow 58.6 → 56.4 and the hill the
   same, within the noise. The far walk's three a step took 9 of its 31
   ms; these run once a block, not once a step.
- **3. Uniform steps** — worth nothing (2026-12-30). The patch read at every
   step, `refetch`'s match gone: the mean of eight views 8.63 → 8.68 ms at
   735×462, the meadow 0.25 more, and a pixel's width, no longer found once a
   block, moves up to 7% of the pixels. No patch read at all gains 0.1.
- **4. Fewer hashes** — kept (2026-09-28), within the noise. The cell's
   hash was an argument, so every step paid it, the ray near the cell or
   not; `blades` now hashes it in its branch. Six rotated rounds against
   the map alone: the meadow 54.4 → 54.6 ms, the bench's view 44.8 →
   42.0, the hill 43.2 → 42.6. The wind's sine, taken out, read the
   meadow 54.6 → 52.2 in that run and 54.4 → 53.0 in the next, and a
   smoothed triangle in its place 53.8: noise, so the sine stays.

- **15. What a frame shares, computed once.** The camera's basis takes
    five sines and cosines, two divisions and a root a pixel from the
    yaw and the pitch. Taken once a frame on the host instead (four camera
    words for two), worth nothing (2026-09-28): the rays alone 10.2 →
    10.2 ms at 1470×796, the meadow 54.2 → 53.8, within the noise; a sine
    is not dear here. The weather and the wet, functions of the clock
    alone that a pixel hashed up to a dozen times, are found on the host
    since 2026-12-30 (`Clouds.Now`): the mean of `test/limit.bend`'s eight
    views 17.2 → 16.6 ms at 735×462 on the frame before 20, 6.32 → 6.25 on
    this one, in every view, the same picture.
- **16. A narrower walk** — the level as a template, worth nothing
    (2026-09-28). The shaders guide: a wide record round-trips the stack,
    and a constant passed as a `~` template rides in no task. The walk
    carries some forty words a step, eight of them its level's constants;
    handing the level as `~fine()` and opening it in a helper each step
    compiled a walk per level and read slower in every view: the meadow
    54.4 → 60.0 ms, the bench's view 44.0 → 47.4, the hill 44.0 → 47.0,
    the picture byte for byte the same. Three copies of the walk and all
    it calls cost more than eight words.
- **29. The far walk's ends found once a ray** — kept (2026-12-30). Every
    step asked whether the ray had left the map or climbed over the
    world's top; both are distances, so the walk's end holds the least of
    them, and its state loses the map's corner. The same picture byte for
    byte. On the frame as it was, 17.4 → 16.8 ms at 735×462, the mean of
    test/limit.bend's eight views, most of it from reading a column's heights
    by shifts and not by divisions, which the compiler now does (30); with
    that, 8.35 → 8.31, five alternated rounds, no view slower.
- **30. A division by a constant is Metal's own** — kept (2026-12-30), in
    the compiler. Metal takes a constant within 128 of 2^32 through an f32
    and divides it wrong by a divisor known only as it runs, so Bend spelt
    every U32 division with two of them, some fifteen operations
    (`U32_QUO`); ours leaves a constant divisor to Metal, which shifts,
    masks or multiplies. Six alternated rounds, the mean of eight views at
    735×462: the game as it was 19.1 → 14.9 ms, the frame of 20 9.7 → 8.1,
    that of 36, whose dear divisions were shifts already, 7.5 → 7.4 and 21.9
    → 21.5 at 1470×924. The same pictures. A test for a power of two as it
    runs cost the other divisors 18% and gave the frame nothing.
- **31. A shadow a column a step** — kept (2026-12-30). The glance
    towards the sun walked 24 cells, a branch on whether to read its
    column again at each. The light never goes down, so the heights a ray
    passes in a column are a run of bits, and one AND says whether a block
    stands in it (`Render.glance`). The leaves' and torches' plane took the
    flow's marks' place among the column's sixteen words, so it comes in the
    line of memory the solid mask came in. Five alternated rounds, the mean
    of eight views at 735×462: 8.31 → 7.93 ms. The columns in reach are one
    count for the whole frame, and the walk takes them all: out at the
    block, or at the world's top too, or at the window's side, it read 0.1
    slower at 735×462 and the same at 1470×924, since its steps are few and
    each then asks. With the leaves' word read only where the run holds a
    block, the night's lake, whose moon is low, read 0.6 ms over the old
    walk on the old frame, and 1.4 under it with both words read every step.
    Points of the shafts inside a leaf block may read the other way: up to
    0.5% of the pixels move by a level, near leaves under a low sun by 14.
    The columns of its reach go on past the cell the old walk ended at, so
    under a low sun the tips of shadows moved, up to 0.6% of the pixels by
    as much as 82 levels, until the last cell's height went down a block a
    column with the walk: the old tips, for no time.
- **32. A lean walk for the eye** — kept (2026-12-30). The walk's state lost
    the cell's three floats, its axis as a float and the count of steps:
    the column's place in the ring and how far the window's sides are ride
    in one word that a step moves by one sum (`Render.place`), and the
    height is the mask's own bit, 0 once the walk is over. The column's
    words, all in one line of memory, are read every step, with no match on
    whether they changed. Five alternated rounds, the mean of eight views:
    7.95 → 7.54 ms at 735×462, 22.8 → 21.2 at 1470×924, the lake in the rain
    11.2 → 10.4 and 34.3 → 31.3; the picture the same but for four pixels.
    On the old frame, where lanes left a loop apart, the exit at the hit
    lost 2 ms with the old state and gained with this one.
- **34. One shading for both walks** — kept (2026-12-30), for the code. The
    window's hit and the far map's each had a copy of the shading, and so
    did the mirror's and each of the eye's three walks; what a walk met is
    now a record (`Render.Met`) that one copy shades. The program is 40%
    smaller, its build 8 s and not 23, and the picture the same: 7.53 → 7.55 ms
    at 735×462, 21.2 → 21.4 at 1470×924, which 35 took back.
- **35. A cell's word read once, whichever map holds it** — kept
    (2026-12-30). Each of the eight cells round a face asked whether it was the
    window's or the far map's and read its word in that branch; now the
    address is picked and one read serves both, and so with the block's
    type. The picture the same: 7.55 → 7.48 ms at 735×462, 22.0 → 21.7 at
    1470×924, five and four alternated rounds.
- **36. A type's nibble by a shift** — kept (2026-12-30). The device's
    own reads (`nib_at`, `byte_at`) picked a power by selects and divided
    by it, since a shift by a variable was a loop until 2.0.40; now the
    host's reads serve both. The picture the same: 7.45 → 7.28 ms at
    735×462, 21.7 → 21.2 at 1470×924.
- **37. The shafts' sums in words** — kept (2026-12-30). A pixel weighed its
    tile's four corners a nibble at a time, 32 of them made floats, and then
    took sixteen exponentials for the haze its light crosses, once at its
    hit and once at its blades. The weights are sixteenths, so four points
    fit a word as bytes and two sums do it (`Shafts.profile`); of the
    exponentials all but one are constants (`Shafts.lit`). A point of a
    corner's ray that stands in a block or over the world's top walks no
    glance. Five and four alternated rounds, the mean of eight views:
    7.27 → 7.09 ms at 735×462, 21.8 → 21.3 at 1470×924; a dozen pixels a
    level off.
- **38. Two turns, not three** — kept (2026-12-30). With 37 the shafts off
    still read 0.8 ms less, and the corners given a constant 0.04: their
    turn cost the rest before any work, by tasks 0.8 ms with 2^14, 0.6 with
    2^12, 0.4 with 2^10, 0.3 with 2^7, and nearly the same with tasks of
    four words as of 22. So the corners go with the pixels, whose lanes
    draw a share of each, and the light is laid on where the image is
    built, from a word a pixel leaves of its ray (`Shafts.air`). Five and
    three alternated rounds, the mean of eight views: 7.43 → 6.72 ms at
    735×462, 21.2 → 19.5 at 1470×924. The light lies over the blades, the rain
    and the lens at once, and the word holds bytes: a tenth of the pixels
    move by a level, none by more than two but a handful, by seven at most.
- **39. No torch's light read by day** — worth nothing (2026-12-30). Every
    lit face, blade and water top reads the placed torches' levels, whose
    light the day has faded out; asking the sun's height first took 0.2 ms
    of the old frame and nothing of this one, seven alternated rounds.
- **40. Fewer copies of the walks, and more** — neither (2026-12-30). One
    eye's walk for full and partial water cost 0.23 ms at 735×462, one
    grass walk for dry and wet 0.19, both 0.44, so the copies stay. A
    grass walk a level (16, tried again on this frame) and a walk that does
    not ask whether leaves have holes gave nothing, at either size. Five
    and three alternated rounds.
- **42. The clouds' march lights only the cloud there is** — kept
    (2026-12-30). A step read the map a third time, towards the sun, and took
    two exponentials whether it met a cloud or not; now where one of its ends
    is under a cloud's top. A ray that meets the slab past 430 blocks, where
    the haze has hidden the clouds, marches none. The start's view and the
    hill's, whose sky holds few clouds, 0.2 ms less at 735×462 and 0.6 at
    1470×924, the others the same (eight and five alternated rounds); a few
    pixels a level off. That is about all there is: with no march at all the
    mean of eight views reads 6.20 → 5.94, the night's sky 3.69 → 3.06. Out
    of the march once nothing shows through the cloud, or the two words a
    step reads side by side in memory: nothing.
- **43. A single read of the clouds is a word of their map** — kept
    (2026-12-30). The ground's shadow, a mirror's glimpse, a shaft's point
    and the rain's cloud each hashed eight lattice corners, which the map the
    march reads holds in a word (`Clouds.cover`). Six and four alternated
    rounds, the mean of eight views: 6.22 → 6.16 ms at 735×462, 18.4 → 18.1
    at 1470×924, the lake in the rain 9.00 → 8.88 and 28.3 → 27.7. 1 to 11%
    of the pixels move by a level or two, four at most; in the rain a drop in
    some hundreds comes or goes, since the cloud over the eye, which says how
    many fall, is rounded to the map's byte.
- **44. The sky's colour packed once** — kept (2026-12-30). Its gradient,
    glow, halo, moonlight and gloom each unpacked the colour before it and
    packed it again, up to eight mixes, for every pixel, since the fog takes
    it too; they hand on three floats now (`Sky.Tint`). Six and four
    alternated rounds, every view faster: the mean of the eight 6.16 → 6.09 ms
    at 735×462, 18.1 → 17.8 at 1470×924; 4 to 35% of the pixels move by a
    level, a few by two. The clouds' own colour, nine mixes, the same way:
    5.76 → 5.70 and 16.5 → 16.3, five and four alternated rounds. The sun's,
    the moon's and the stars' after it: nothing more.
- **45. The rain laid on by the image** — kept (2026-12-30). Each pixel
    walked the eleven columns its ray crosses first, three drops a column,
    for the one it might show: 0.9 ms of the lake in the rain at 735×462,
    and none of it to be saved where a pixel is drawn alone. Out of the
    walk at the ray's end, one hash a column for three: nothing. The
    column's mask read only where a drop stands on the ray's line: 1.0 ms
    slower, since a ray passes 1.3 such lines on its way, and one of a SIMD
    group's 32 at nearly every column. The turn that builds the image has
    the pixels by tiles of 4×4 and the word each leaves of its ray (38), so
    the tile's middle ray gathers the drops there, a word each, and a pixel
    tests one or two. Five and four alternated rounds, the lake in the rain:
    8.69 → 8.06 ms at 735×462, 27.2 → 24.8 at 1470×924; eight more views in
    the rain 0.35 to 0.6 less, the dry ones the same. The rain now falls
    over the haze's light, not under it: 1 to 8% of the pixels move by a
    level, and one in 5000, where a drop ends at a surface, by more than 8.
- **50. The grass's step does what every step needs** — kept (2026-12-30).
    A cell the ray passes over, or that grows nothing, was summed into what
    it saw all the same; the shade at the blades' feet was asked at every
    cell, and is found once, where the ray ends; the walk stops at the cell
    that hides the rest, not the one after; a cell is met if the ray's lowest
    point in it is under the grass's top, not by a circle round it; and its
    place in the hash is a mask. Six alternated rounds, the mean of eight
    views 6.09 → 5.94 ms at 735×462, the lake in the rain 8.75 → 8.31. Up to
    0.28% of the pixels move, 0.01% by over 8 levels: the shade no longer
    bleeds past a ledge.
- **51. The flower goes into the walk** — kept (2026-12-30). Its C passed
    the 8192 characters of 23, so the walk made a real call at every cell it
    met, for the four in a hundred that flower. Four small defs in its place:
    5.94 → 5.79, the meadow 6.00 → 5.75, 0.02% of the pixels off by a
    rounding. With 50, 18.0 → 17.0 at 1470×924, the lake in the rain
    27.6 → 25.4.
- **52. A cell's blades for less** — worth nothing (2026-12-30), the mean of
    eight views at 735×462. A table of blades in place of the hashes: with the
    set-up nearly free the mean falls 0.28, before the table's loads and the
    0.8 of a turn to fill it, so it was not built. Blades set up only where the
    ray passes under their tips, or the flower's reach kept out of the cell's
    bound: 6.03 → 6.00. The later blades skipped once the first three hide the
    pixel: 5.95 → 5.99, and up to 5% of the pixels move. Roots and tips counted
    from the cell's corner: 0.02.

## Fewer steps

- **5. The grass skips blocks** — worth nothing (2026-09-28). A map of each
   pixel's steps at 735×398 found the fine walk's in the slowest regions
   85% empty: cells over a floor with no grass, or under the ray's pass
   over the blades, and the top 1% of the meadow's pixels ran the fine
   walk to its fuel's end. Crossing the rest of such a block in one step,
   the sides passed along each axis counted, halved those regions' steps
   (the meadow's worst 76 → 40 a pixel, the bench's 40 → 25, the hill's
   32 → 25) and moved no picture past a level but one pixel's. Six
   alternated rounds: the meadow 54.4 → 53.4 ms at 1470×796 and 16.2 →
   15.4 at 735×398, the bench's view 43.2 → 44.4 and 12.4 → 12.4, the hill
   44.2 → 44.6 and 12.6 → 12.8. An empty step is cheap; the cells the ray
   meets blades in are the cost.
- **22. The grass's walk stops sooner** — worth nothing (2026-09-28). It
    stops once the ray sees 5% through the blades; at 20%: the meadow 54.8
    → 53.4 ms at 1470×796 and 16.4 → 15.6 at 735×398, the others within
    the noise, and a meadow a little more see-through.
- **53. The grass's walk by hand's way** — worth nothing (2026-12-30). A
    walk that hops to the next cell with blades and only then tests them, so
    that a group's lanes test together: 8.35 → 8.44 ms at 735×462, the mean of
    eight views, at best, 8.47 → 8.66 as a call, the meadow 0.25 to 0.6 more.
    The lanes are neighbours since 20 and meet their cells at the same steps
    already: a pixel tests 2.58 cells in the meadow's fine walk, a block of 32
    waits for 3.08. A walk's fuel at 24, 32, 48 or 64 reads the same, and 24
    changes the picture.
- **54. The grass before the ground** — worth nothing (2026-12-30). A pixel
    whose blades hide the ground shaded none: 8.61 → 8.67 ms at 735×462, 8.62
    where they leave 5% of it.
- **6. A column's top for the near DDA, and 7. a tile's beam** (Laine and
   Karras) — not built: there is too little left to win (2026-12-30).
   The eye's whole walk (32) is 0.9 ms of a frame at 735×462: the rays
   alone read 3.11 ms with 60 steps, 2.70 with 24, 2.35 with 8 and 2.19
   with one. A beam is a walk of its own and must keep the water and the
   grass's rim the rays pass before it.
- **33. Fewer near steps, the far walk taking over sooner** — worth
   nothing (2026-12-30): 45 steps in place of 60 gained 0.1 ms and moved 8%
   of the start's pixels, some by a hundred levels, since the far map knows
   no edit, no grass and no hole in the leaves.
- **41. More steps, now that only the rays that take them pay** — not taken
   (2026-12-30). The eye's walk to the window's side whatever it crosses,
   160 steps at most, costs 0.1 ms at 735×462, 0.3 in the start's view, and
   shows edits, grass and holes past the sixtieth cell: 1% of the start's
   pixels by more than 8 levels. That is a look to choose, not time. The
   mirror's 64 for 32 costs 0.25 where there is water and moves 0.2% of
   the night lake's pixels; 16 saves as much and moves 3 to 5% of a lake's
   view, most of them by more than 8 levels.

## Fewer rays

- **8. Adaptive 2×2 in the tile** (variable rate shading, the classic
   adaptive sampling) — dropped (2026-09-28). A tile
   shades one ray per 2×2 first; where the four agree within 8 levels a
   channel, each paints its 2×2, and elsewhere the other twelve are
   shaded, none wasted. No pass and no buffer: the tile's own recursion.
   It coarsens a quarter of the pixels of
   the meadow's views, in the sky and inside the blades too; what it loses
   is a two-pixel step on some edges, of leaves and blades, and features
   under two pixels between the samples. Six runs, the flag off → on:
   at 1470×796 the meadow 56.4 → 52.4 ms, the bench's view 46.0 → 41.4,
   the hill 45.2 → 42.2, the night's all sky 21.0 → 14.6; at 735×398
   16.2 → 16.0, 12.4 → 11.6, 12.2 → 12.2, 6.6 → 5.2. It pays at full size
   and in the sky; at scale 2 the grass's slowest lanes are left as they
   were, and a 2×2 is four screen pixels a side. Dropped: seen in the
   game, the corners of blocks and leaves read strange, for too little
   at the player's scale.
- **9. The dear looks at a lower rate than the rays.** A ray a pixel keeps
   the blocks' edges sharp; the clouds' march, a mirror or a soft shadow
   is smooth, so a 2×2 of sky can share one march.
- **10. Dynamic resolution.** The host reads the frame's time and picks the
    next frame's scale to hold the budget, as most AAA games do. Host
    state, no pass. Scale 2 is already there, with a floor of about 3 ms
    of growing and packing a dispatch; a window scales by a power of two,
    but full screen smooths any size up to the screen (`make full
    SCALE=1.5`), so the steps between are open.

## Level of detail

- **11. The grass's ranges by their cost.** Fine to 12 blocks, coarse 10
    to 22, broad 20 to 40: each walk's share per view, and the ranges moved
    where the look and the cost meet.
- **12. Looks off where the fog hides them.** Texture, occlusion and the
    shadow's ray for hits the fog nearly covers; the far band is one
    region, so its lanes agree.
- **13. Quality presets.** The flags are there; a key or a menu picks the
    grass's walks and the clouds.
- **17. The grass's detail by a ray's budget** — worth nothing
    (2026-09-28). The fine walk handed over to the coarse one once it had
    crossed some 24 cells (6 blocks over the ray's rate across the ground
    after its rim), not at 10 blocks; it changed under 1% of the pixels,
    the tips in the skimming band. Six alternated rounds: the meadow 54.4 →
    54.6 ms at 1470×796 and 16.2 → 16.0 at 735×398, the bench's view 45.2
    → 44.6 and 12.2 → 12.0, the hill 41.8 → 45.0 and 12.2 → 12.2. With
    technique 5, it says the skimming rays are not the slowest lanes: the
    fine walk's cost is spread over the whole near carpet (the split, in
    "Where the time goes").

## Precomputed light

- **14. A horizon map.** Per column, the sun's lowest height that reaches
    its top, refreshed on the host as the day turns: a top's shadow
    becomes a read. State updated by the tick, like the flow, not a
    frame's cache; the sun moves every frame, so how often to refresh is
    the question.

## Reading the last frame

The industry's largest savings are temporal: Horizon Zero Dawn renews
one cloud pixel in sixteen a frame, checkerboarding shades half the
pixels, TAA and DLSS or FSR rebuild a frame from the last ones, and
path tracers and Teardown filter their noise over frames. Each needs the
last frame, a cache keyed by frame, which AGENTS.md rules out; trying one
means revisiting that rule first. What the runtime allows:

- *Any pixel of the last frame is a word.* The pixels lie in the world's
  array (20) until this frame's second turn writes over them; two grids of
  them, taken in turn, would keep the last frame whole, and a ray reads any
  old pixel by its index and reprojects exactly, since it knows where it hit.
  The image itself is no help: it rides down the frame's tree owned, a tile
  handed its own square alone (26), and shared whole every node pays a count
  (the guide measured 8.0 → 16.5 ms on its frame).
- A denoiser only once a look is stochastic, and on the light alone,
  never on the texture, or the pixel art smears.

## Passes and primitives

- **18. A beam through the grass** — worth nothing at scale 2 (2026-12-30).
    A turn before the pixels' walked the beam of each block of 8×4 pixels,
    set up once each blade it could meet and left a list of up to 32, six
    words each, front to back; a pixel met its list and walked on alone from
    where that ended. The lists take 0.64 ms off the mean of eight views at
    735×462, 1.1 off the meadow, and cost 1.31: 0.8 the turn, the one 38
    took away, and 0.5 the beams. At 1470×924 they take 2.2 and cost 2.1:
    23.1 → 23.0, the meadow and the torch 2 less, the start's view and the
    night's sky 1 more. The try was not finished, 3% of the meadow's pixels
    wrong where a list filled up. No blade walk by the eye at all would gain
    0.9, so nothing that needs a turn of its own can pay here.
- **19. Rasterised grass,** the industry's way: blades as triangles, binned
    into the screen's tiles (the lists and flat loops of the shaders
    guide's 120 FPS demo), each tile drawing its own over the ray's depth.
    A blade is set up once a frame where the walks set it up once for
    each of the some 500 rays crossing its cell, and a pixel tests the
    blades over its tile, not the cells its ray crosses. A second renderer
    beside the ray caster, and a pass to bin. Estimated and not built
    (2026-09-28): a pixel of the near carpet would still test the 16 to 20
    blades whose boxes cover its tile, about as many as the walk tests, so
    the saving is the setup and the walk's steps, while binning on the
    host costs some 2 ms a frame whatever the size: 1 to 2 ms at scale 2,
    10 to 13 at 1470×796.
- **20. Pixels apart from the image** — kept (2026-12-30). A lane drew a
    4×4 tile of the image and handed it back, and the 32 lanes of a SIMD
    group held tiles up to sixty pixels apart. Now a turn of the `!` draws
    the pixels into words of the world's array, 32 lanes a block of 8×4,
    and a later one reads the image back from them (`src/screen.bend`).
    The same picture, eight alternated rounds, ms a frame: 17.5 → 10.3 at
    735×462, 65.3 → 32.3 at 1470×924, the mean of eight views; the lake in the
    rain 28.5 → 15.0, the night's sky, which was coherent before, 7.3 → 6.8.
    The parts, at 735×462:
    - The lanes' neighbours alone: 17.25 → 13.73 with the old tree's tiles
      dealt so, a scrambled picture.
    - The shafts of a tile's corners in a turn of their own, once for the
      four tiles that share each: with it 17.7 → 10.4. A turn more costs
      0.3 ms of the GPU, the whole `!` 0.7 before any work, not the 3 this
      note once said.
    - A group's blocks far apart, not side by side: 11.6 → 10.4. The blocks
      16×8 and 32×16 in place of 8×4: 0.2 and 1.1 worse.
    - The image by 8×8 tiles, a task each: 0.72 ms of the GPU, 1.06 by a
      four-way tree, 0.87 by tiles of 16×16. Its 2×2 squares of one colour
      kept as one Pix or not: the same, so they are not.
    - No gain: the second `!` in place of a turn, the bottom half forked
      first, a tile's sixteen rays as one loop (17.63 against 17.25).
    How much is left in it: with all 32 lanes on one same pixel, no lane ever
    waiting for another, the frame read 9.4 where it read 10.7. That is the
    most that hits and shading in passes of their own, a sort of the rays
    or a program for each kind of pixel could buy together, at 0.3 a turn
    and more. The shading's copies in the program do not matter: six times
    less code after inlining, one shading for the near and the far walks'
    hits and one for the mirrors', read 8.0 to 8.1 ms of the GPU against 8.0.

- **26. The last image freed where the next is built** — kept
    (2026-12-30). `main.bend` gave the shown image back with an
    `Image.drop!` of its own, a fork at every node, which the bench never
    timed: 1.5 to 1.9 ms a frame at 735×462, 4.9 to 5.7 at 1470×924. Now it
    comes back into the frame and goes down the image's tree beside the
    new one, a tile letting its 8×8 go (the shaders guide's dead `Four`):
    the frame and the image given back, eight alternated rounds, the mean
    of eight views, 12.5 → 11.1 ms and 39.7 → 35.8.
- **27. A walk ends at its answer** — kept (2026-12-30). The eye's walk, the
    mirrors' and the sun's glances took all their steps whatever they met,
    since lanes that left a loop apart cost more than the steps they saved
    (15 → 17 ms at 1470×796, 2026-09-21). With a SIMD group's rays side by
    side (20) they leave nearly together: out at the hit and over the
    world's top, eight alternated rounds, the mean of eight views, 10.55 →
    10.29 ms at 735×462 and 33.2 → 31.5 at 1470×924; the night's sky 7.3 →
    6.1 and 20.8 → 15.8, the meadow by torchlight 10.8 → 10.2 and 35.0 →
    31.3, the lake 0.1 slower and the lake in the rain 0.2 at the small size.
- **28. Looks the compiler knows** — kept (2026-12-30). The game draws with
    every look on, yet each pixel tested their bits. `Render.plain` spells
    the looks out in the camera, and the compiler folds the tests away;
    only the profile and the tests, which turn looks off, run the program
    that asks (`Screen.pixel`). Eight alternated rounds, the mean of eight
    views, 10.29 → 10.03 ms at 735×462 and 31.5 → 30.1 at 1470×924. Both
    programs in one kernel, the game's chosen as it runs, gained nothing.
- **46. A program for a dry world** — kept (2026-12-30). With 45 the wet's
    code still cost a dry frame 0.16 to 0.25 ms without running: the soaked
    face with its mirror walk, the puddles in the meadow. The host knows
    whether the world is wet, so the game has two copies of the pixel's
    program in its kernel, one without the rain's looks and one that need not
    ask for them (`Screen.dry`, `Screen.wet`). The same picture dot for dot;
    six and four alternated rounds, the mean of eight views: 6.00 → 5.83 ms
    at 735×462, 17.5 → 16.8 at 1470×924, every dry view 3 to 6% less and the
    lake in the rain the same and 1% less; the build 18 s and not 10. A third
    copy, for a dry day, with no stars, no moon and no torch's light, would
    save its views 0.09 more alone, but with the other two in the kernel every
    view read 0.3 slower: past two copies the compilers make calls of what
    they inlined.
- **47. The lens where it shows** — kept (2026-12-30). Every pixel took the
    glare's five exponentials and the five ghosts' fifteen hexagons whether
    the eye saw the sun or not. Past 67 degrees from the sun the glare is
    under half a level, and a sun far off the screen has no ghosts, so such a
    pixel asks no more. The same picture dot for dot; five and four
    alternated rounds, the mean of eight views: 5.83 → 5.77 ms at 735×462,
    16.8 → 16.5 at 1470×924. While a lane drew a tile this was nothing: a
    look skipped pays now that a SIMD group's rays lie together.
- **48. The sky's constants, and its idle parts** — dropped (2026-12-30). A
    sky of one colour, no arithmetic at all, would read 0.15 ms less at
    735×462. Three ways to some of it, each against the build before it,
    four and more alternated rounds: its colours that hold for the whole
    frame folded once a lane, before the lane's pixels, 0.12 ms *slower* and
    0.44 at 1470×924, though a third of the arithmetic went, since nineteen
    more words then live in registers under every walk; the glow, the halo
    and the moon's light each asked whether the hour has any of it, 0.06 and
    0.18 slower, a branch where there was a sum; the lens laid on in the
    image's turn, so that no walk carries the camera's axes, 0.03 slower and
    0.11 faster. What a pixel carries costs more than what it computes.
- **49. One mirror for the lake and the puddles** — dropped (2026-12-30). A
    pixel mirrors the world in one thing at most, so the water's top and a
    wet face could walk one mirror, after the shading, and the lanes over a
    shore walk it together. Every view slower, the dry ones too, whose
    program has no puddle left: the mean of eight 5.70 → 5.93 ms at 735×462,
    16.2 → 17.2 at 1470×924. What there is to save at the lake in the rain,
    of its 7.8 and 23.5 ms: the wet's look on the faces 0.8 and 2.7, of
    which the puddles' walks 0.6 and 1.8, the puddles among the blades 0.7
    and 2.0, the drops 0.25 and 0.3.

## The runtime

- **21. Lanes that share the work** — kept (2026-12-30). Since 20 each of the
    512 SIMD groups had some twenty blocks of the screen, spread over it,
    and this note held that there was little of a tail left. There was: a
    block's cost is its own, and the frame waited for the group with the
    dearest. Now a group done with a block takes the next one: 32 words
    before the grid count the blocks taken, one for each place in a block,
    and a lane adds to its place's (`Array.atomic.add`, `Screen.take`). The
    32 lanes of a group add together, so they get one block, and whoever
    draws a pixel draws the same: the same picture bit for bit. Six
    alternated rounds, the mean of eight views 5.03 → 4.45 ms at 735×462,
    14.94 → 12.59 at 1470×924; the lake in the rain 6.97 → 6.00 and 21.3 →
    17.7. It leans on 55: the lanes of a group must stand in the order of
    their places, and with the pixels' tasks split two ways, 14 times, the
    frame read 4.94, four ways 5.60, since the last tasks to split were then
    lanes of two groups, which deal out of turn. No gain, tried on the port by
    hand: the blocks from the foot of the screen up, two or four taken at
    once, one counter for all. A frame drawn by the CPU's ten cores
    (`--gpu off`) loses by it, 49 → 53 ms, wherever the counts lie.
- **23. No call at every step** — kept (2026-09-30), in Bend since 2.0.37.
    Bend emitted a def whose C passed 256 lines (`SPIN_FAR` in comp.ts) as
    a real call, and the grass walk called a cell's blades (434 lines) at
    every step; on Metal the call spills the walk's state around it and
    passes the blades' outputs through memory. Our branch inlined what a
    loop calls, whatever its size, until Bend's cap became 8192 characters,
    under which the blades come. Eight
    alternated rounds at 1470×796, the same checksums: the meadow 68.8 →
    59.4 ms, the bench's view 58.2 → 54.4, the rain 66.4 → 64.2, the lake
    70.8 → 67.2; the bench 54 → 51 and 95 → 93 at 1920×1080. The puddles'
    3 ms on a dry day, unexplained since 7122825, were this call: under
    the rule the build before them and theirs read alike (meadow 62.0 and
    62.2, lake 69.2 and 68.4). Every one of the frame's 20 calls inlined
    on Metal was slower (meadow 66.0 → 69.8): a call into a long walk
    gives the walk the registers to itself. Each of the render's nine
    inlined alone, the blades were the one gain, and the shadow's glance
    cost 2 ms; the six walks still inlined, made calls, gained nothing.
    Metal's spilled bytes (xctrace's compiler spill events) fell as
    the frame slowed (3312 → 2208 all inlined) and say nothing of time.
- **24. An error check a loop, not a turn** — kept (2026-09-30), in the
    compiler. Every turn of a loop on the GPU counted towards a read of
    the error word (`err_spun`: a count, a mask and a branch a turn, a read
    every 4096), so that a lane stops soon after another fails: 2 to 5% of
    every view. The read's volatile local, the 64-bit fuel and the return
    through every caller, each taken away alone, cost nothing. The check
    cannot just go: a lane out of heap goes on at one shared cell, and a
    list built there is a cycle. A loop of a checked def whose one Nat is
    all it can descend on, its other parameters words, records of words and
    arrays, ends within that Nat's count whatever an error leaves, so our
    branch reads the error word once, as it enters; 26 of the frame's 33
    loops, every one of the render's. Ten alternated rounds at 1470×796,
    the same checksums: the meadow 61.2 → 58.0 ms, the bench's view 54.6 →
    53.2, the rain 63.8 → 60.6, the lake 67.4 → 64.8, as fast as no check
    at all. On 2.0.40, the medians of ten rounds: the meadow 60 → 57, the
    rain 62 → 57.5, the lake 64 → 60.5, the start's view the same.
- **25. Metal's relaxed floats** — kept (2026-10-01), in the compiler.
    Bend asks Metal to compute every float as written
    (`MTLMathModeSafe`); our branch's `--relaxed-math`, in the Makefile's
    `BEND`, asks for `MTLMathModeRelaxed`, which may reorder and fuse them
    and keeps infinities. Eight alternated rounds at 1470×796: the meadow
    60.8 → 57.8 ms, the start's view 52.6 → 48.6, the rain 64.8 → 61.2,
    the lake 70.4 → 61.8; the bench 55 → 48. `MTLMathModeFast`, which
    assumes no infinity, read slower than Relaxed (58.6, 52.0, 63.6,
    66.0). The two modes' pictures differed in 1 to 11% of the pixels, by
    one level of blue, which no eye could tell. `Util.lerp` cut its float
    off, and far from the sun its halo mixes the sky's blue (236) toward
    the sun's (216) by a weight near 3e-7: a last bit chose 235 or 236,
    and the fog carried that colour over the frame (the rays alone agree
    in every pixel; with the sky's gradient or the halo off, 0.7% differ).
    A channel now takes the nearest level (`Util.near`), at no cost in
    eight alternated rounds (the bench 46 → 44 ms at 1470×796, 80 → 80 at
    1920×1080), and the modes differ in 0.01 to 0.26% of the pixels, some
    by more than a level at a blade's or a mirror's edge. The checksums
    hold from run to run and build to build, but a GPU frame is no longer
    the CPU's bit for bit.

- **55. Splits of eight** — kept (2026-12-30). The runtime grows a turn's
    tasks to 128 in one group, then each of those to 128 in a group of its
    own, a round a split, and a round costs the same whatever it makes. The
    pixels' 2^14 tasks came of fourteen halvings; six splits, 2, 8 and 8 ways
    and again, take a third off that growth: 5.43 → 5.27 ms at 735×462 and
    15.48 → 15.39 at 1470×924, six alternated rounds, the mean of eight views,
    the same picture. Four ways in eight splits gave as much, until 21; 16
    and 8 ways in four less than none.

- **56. The camera out of the tasks** — kept (2026-12-30). A task carries
    its def's arguments, written by the task that splits and read by the one
    that runs, at every split: the camera's 17 words and the haze's two were
    most of a task of the pixels (25 words) and of the image (30). They are
    words of the world's array now, written by the host before the `!`, and
    a lane or a tile reads them once (`Render.cam_get`): 5.27 → 5.03 ms at
    735×462, 15.37 → 14.94 at 1470×924, half of it in each turn. Six of the
    eight pictures are the same bit for bit; at the two lakes some 300 of
    340 thousand pixels move, six by over 8 levels, since a yaw is now taken
    within a turn. A float goes in as its parts of 2^-23 or of
    2^-30: Bend reads a float's bits, and makes no float of them. Read again
    after a pixel's walks, for the registers it held through them: 0.1
    slower.

- **57. Half the lanes** — kept (2026-12-30). While the blocks were dealt
    every lane of the runtime's 128 groups had to draw, or the others drew
    for it. Taken (21), they are drawn by the groups there are, and the M5's
    8 cores hold some 32 at once: 64 of the 128 groups now stay without
    tasks, which halves the pixels' growth. Eight alternated rounds, every
    view, the mean of eight 4.45 → 4.32 ms at 735×462, 12.63 → 12.43 at
    1470×924, the same picture. With 32 groups 4.28 and 12.6; a GPU of more
    than 16 cores may want the 128 back.

## Tried, and worth nothing here

- Typed picks, `pick(c, a: F32, b: F32)` and `word` for U32, in place of
  the 159 generic `Bool.pick` of the renderer, the world and the player,
  which `bend guide shaders` says box their words (2026-09-21): same
  checksums, same fastest frame at all six sizes, four alternated rounds.
- The puddles' noise hashed once a block column (2026-09-30): the grass's
  rain copy hashes the noise's two cells at every cell it tests, some 10
  ms of the lake in the rain; the walk's patch carried the eight corners
  instead, each cell only blending them, the same checksums. Ten
  alternated rounds at 1470×796: the meadow dry 60.8 → 64.8 ms, the rain
  63.2 → 79.4, the lake in the rain 108.4 → 122.2. Eight more words in
  the walk's state cost more than the hashes they spare, even in the dry
  copy, which never reads them.
- The shafts' points halved, four a corner by turns, each found at two of
  a tile's corners (2026-12-30): 5.68 and 5.68 ms, 16.24 and 16.21 at
  1470×924, now that a corner serves the four tiles around it.
- One copy of the sky's shading in the program (2026-12-30): a ray that
  never comes under the world's top, which only an eye over it shoots,
  has a copy of its own of the clouds and the heavens. Sent through the
  walks' ends instead, the same picture, every view 0.1 ms slower at
  735×462 and 0.3 at 1470×924.
- The image's turn in other shapes (2026-12-30), at 735×462 where it takes
  0.95 ms and 1470×924 where it takes 1.95, three rounds each. Tiles of 8×4
  or 4×4: 0.1 slower in both; of 16×16: 0.4 slower and 0.15 faster. A tree
  that splits four ways: 1.7 slower, since its tiles are left to the pass
  after the growth, where some lanes hold several; the same tree with empty
  tiles is as fast as the two-way one, 0.7. Tiles left to that pass on
  purpose, and a split's words packed from 13 to 9: the same. Its floor is
  that 0.7: of the rest, the last image given back is 0.1, the haze and the
  rain 0.1 (0.2 and 0.45 at the large size), the nodes and the reads the
  rest. The haze's blades' part skipped where a pixel has none: the same.
- The camera held in fewer registers (2026-12-30), now that a word of the
  array gives it back: the lens reading its own axes after the walks, or
  every pixel reading the camera, the same time to a hundredth.
- The sun's numbers found once (2026-12-30). With a fixed sun in the source,
  all its arithmetic folded away, the sky reads 0.05 and 0.19 ms less, the
  light on the faces 0.01 and 0.05, the daylight everywhere 0.06 and 0.2:
  the most that words found on the host could give, before their reads.
- The GPU's own lessons (the fork's shape, early exits, divisions in a
  walk) are in AGENTS.md.

# Buying frame time

What a ray caster can do to cost less, borrowed from the industry and
shaped for Bend, each tried alone and kept only for what it measures.
The budget itself is in [roadmap.md](roadmap.md) ("The budget").

## Where the time goes

The game's own frame, the mean of eight views of the world of 32 heights on an
M5 of 8 cores, the camera turning and the last image given back (2026-12-30),
beside the same frame, every look in it, written by hand in Metal (59 has the
world of today):

| ms a frame | 735×462 | 1470×924 |
|---|---|---|
| the game that morning | 19.1 | 66.9 |
| the game that night | 4.2 | 12.3 |
| its pixel under a plain dispatch, without Bend's runtime | 2.9 | 10.2 |
| by hand | 2.1 | 7.3 |
| the game with no pixel traced | 1.5 | 2.7 |
| a plain dispatch of an empty pixel | 0.2 | 0.2 |

[engine.md](engine.md), "What costs what", splits the game's by look. The
dearest is the meadow: when the frame was 6.0 ms at 735×462 it took 1.6, 2.1
where it fills the view, its copy in the mirrors 0.28 of that. On the frame
of 20, before 50 and 51, it was 2.24: the fine walk 0.91, the coarse 0.34,
the broad 0.25, the mirrors' 0.40, the rain's own copy 0.07 (0.62 at the lake
in the rain); by work, the blades' tests 1.24, the shading 0.42, the flowers
0.21. A blade's
setup, its hash, root, lean, height and push, is some 60% of a test (made
trivial at 1470×796 in September: 53.0 → 44.2 ms, no test at all 38.0), and
some 500 rays cross each near cell and set its blades up again.

## Bend against Metal by hand

The pixel by hand was written from `src/`, def for def, and then changed as
a Metal programmer would where the picture does not show it; beside it Bend's
own pixel, the C its compiler writes, ran under a plain dispatch, with none
of the runtime's rings and turns and no tree, and drew Bend's picture bit for
bit. The port parts from it in at most 0.6% of the pixels, some 30 of 340
thousand by over 8 levels, where a sum rounds the other way. It is not in the
tree, since it follows `src/` and would have to go on following it: `limit/`
of the commit "The frame by hand in Metal, and where every part of the
difference goes" holds it. Six and five alternated rounds of that commit, ms
a frame:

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

The whole difference, by parts that sum to it within 0.05, each measured by a
build that has the part and one that has not, or by the GPU's clock around
each of the runtime's passes (`test/trace.py`):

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

- One technique a build, against the build before, in six alternated rounds
  with the game closed (`pgrep -fl build/bendcraft` first): `make limit`
  prints nine places at 735×462, the player's scale 2, and at 1470×924.
- The picture: the bench's digest when the technique should not change it;
  when it does, renders beside the build before, judged by eye.
- Each result goes in its line below, kept or dropped, with its numbers.
  One measured before 20 was measured with lanes that lay apart: exits, and
  looks skipped, changed sign since.

## Cheaper steps

A step costs a SIMD group what its slowest lane takes: at most the near
DDA's 260, the far walk's 128 with its cell skip, a mirror's 32, the clouds'
16 and the grass's three walks of 64, each out at its answer, and the
glance's columns, all of them.

- **1. The grass's patch from a map** — kept (2026-09-28). A block column's
    patch computed a lattice noise, two sines, two divisions and a hash at
    every new block of a walk; its lasting part is a function of the column
    mod 256, so it is a word of `src/meadow.bend`'s map, written at the
    world's birth, and one sine is left for the wind. At 1470×796 the meadow
    56.4 → 54.8 ms, the bench's view 47.6 → 44.0, the hill 46.2 → 44.4.
- **2. No division in a step** — worth nothing here (2026-09-28): the
    patch's two, taken out, read within the noise. The far walk's three a
    step took 9 of its 31 ms; these run once a block.
- **3. Uniform steps** — worth nothing (2026-12-30). The patch read at every
   step, `refetch`'s match gone: the mean of eight views 8.63 → 8.68 ms at
   735×462, the meadow 0.25 more, and a pixel's width, no longer found once a
   block, moves up to 7% of the pixels. No patch read at all gains 0.1.
- **4. Fewer hashes** — kept (2026-09-28), within the noise. The cell's hash
    was an argument, which every step paid, the ray near the cell or not;
    `blades` hashes it in its branch. The wind's sine taken out, or a
    triangle in its place: noise, so it stays.

- **15. What a frame shares, computed once.** The camera's basis takes
    five sines and cosines, two divisions and a root a pixel from the
    yaw and the pitch. Taken once a frame on the host instead (four camera
    words for two), worth nothing (2026-09-28): the rays alone 10.2 →
    10.2 ms at 1470×796, the meadow 54.2 → 53.8, within the noise; a sine
    is not dear here. The weather and the wet, functions of the clock
    alone that a pixel hashed up to a dozen times, are found on the host
    since 2026-12-30 (`Clouds.Now`): the mean of the eight
    views 17.2 → 16.6 ms at 735×462 on the frame before 20, 6.32 → 6.25 on
    this one, in every view, the same picture.
- **16. A narrower walk** — the level as a template, worth nothing
    (2026-09-28). The grass's walk carries some forty words a step, eight of
    them its level's constants; a walk compiled per level read slower in
    every view (the meadow 54.4 → 60.0 ms at 1470×796), the picture the same:
    three copies of the walk and all it calls cost more than eight words.
- **29. The far walk's ends found once a ray** — kept (2026-12-30). Every
    step asked whether the ray had left the map or climbed over the
    world's top; both are distances, so the walk's end holds the least of
    them, and its state loses the map's corner. The same picture byte for
    byte. On the frame as it was, 17.4 → 16.8 ms at 735×462, the mean of
    the eight views, most of it from reading a column's heights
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
    → 21.5 at 1470×924, and the frame at the day's end 4.87 → 4.23 and 14.31
    → 12.33. The same pictures. A test for a power of two as it
    runs cost the other divisors 18% and gave the frame nothing.
- **31. A shadow a column a step** — kept (2026-12-30). The glance
    towards the sun walked 24 cells, a branch on whether to read its
    column again at each. The light never goes down, so the heights a ray
    passes in a column are a run of bits, and one AND says whether a block
    stands in it (`Walk.glance`). The leaves' and torches' plane took the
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
    in one word that a step moves by one sum (`Walk.place`), and the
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
    now a record (`Walk.Met`) that one copy shades. The program is 40%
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

- **5. The grass skips blocks** — worth nothing (2026-09-28). The fine walk's
    steps in the slowest regions were 85% empty: cells over a floor with no
    grass, or under the ray's pass over the blades. Crossing the rest of such
    a block in one step halved those regions' steps and moved the meadow
    54.4 → 53.4 ms at 1470×796, the others nothing. An empty step is cheap;
    the cells the ray meets blades in are the cost.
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
- **6. A column's top for the near DDA: the span** — kept (2027-01-01), once
   the world was 128 tall. Nearly every ray starts in open air, tens of steps
   over the ground. Each 8×8 places of the ring know how high anything in
   them reaches (`World.crest_at`), a ray crosses the window by those squares,
   and the walk runs from where it first dips under one to where a rising ray
   last leaves one. At 735×462, before → after, the mean ratio of five close
   pairs: the start 4.92 → 4.12 ms (0.84), the badlands 4.25 → 3.08 (0.73), the
   jungle 4.38 → 3.38 (0.77), a mountain's foot 3.62 → 3.62, from its top 3.62
   → 3.12, the rain 7.58 → 5.67 (0.77), a view of clouds 4.92 → 5.04. In the
   world 32 tall there was nothing to win: the eye's whole walk was 0.9 ms.
- **7. A tile's beam** (Laine and Karras) — not built: it is a walk of its
   own, and must keep the water and the grass's rim the rays pass before it.
- **33. Fewer near steps, the far walk taking over sooner** — worth
   nothing (2026-12-30): 45 steps in place of 60 gained 0.1 ms and moved 8%
   of the start's pixels, some by a hundred levels, since the far map knows
   no edit, no grass and no hole in the leaves.
- **41. More steps, now that only the rays that take them pay** — the eye's
   since taken, 260 (2027-01-01), the mirror's not (2026-12-30). The eye's walk
   to the window's side whatever it crosses cost 0.1 ms at 735×462 over 60
   steps, 0.3 in the start's view, and shows edits, grass and holes past the
   sixtieth cell: 1% of the start's pixels by more than 8 levels. The
   mirror's 64 for 32 costs 0.25 where there is water and moves 0.2% of
   the night lake's pixels; 16 saves as much and moves 3 to 5% of a lake's
   view, most of them by more than 8 levels.

- **58. The sections** — the price of 128 heights (2027-01-01). The same world
   and the same picture, its 32 heights a column one section of four: 4.43 →
   4.96 ms at 735×462, the median of the eight views 1.10 of what it was, the
   night's sky 1.64, since a ray of sky climbed 96 heights more before it was
   let go. The span gives that back.

- **59. The new land** — the price of what stands in it (2027-01-01): hills
    that fold, caves, the sky's light, the climates' greens, a texture of
    its own a block. The old world's eight views against the new one's nine,
    three alternated rounds on a warm machine, each view's fastest: a mean
    of 4.45 and 4.94 ms at 735×462, 13.7 and 15.5 at 1470×924, a ninth and
    an eighth more. The texture a block, alone: nothing (0.97 to 1.02).

## Fewer rays

- **8. Adaptive 2×2 in the tile** (variable rate shading) — dropped
    (2026-09-28). One ray a 2×2 first; where the four agree within 8 levels a
    channel each paints its square, elsewhere the other twelve are shaded. At
    1470×796 the meadow 56.4 → 52.4 ms, the night's sky 21.0 → 14.6; at
    735×398 16.2 → 16.0 and 6.6 → 5.2. Seen in the game, the corners of
    blocks and leaves read strange, for too little at the player's scale.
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
    crossed some 24 cells, not at 10 blocks: under 1% of the pixels changed
    and no view's time. With 5, it says the skimming rays are not the slowest
    lanes: the fine walk's cost lies over the whole near carpet.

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
  never on the skins, or their grain smears.

## The blocks' skins

- **60. Skins read from the array** — kept (2027-01-02), for the look. A
    texel worked out in the pixel, sixteen dots a side, became a read of a
    tile of 256×256 in the world's array with a relief to go down into
    ([engine.md](engine.md), "The blocks' skins"). Over the nine places of
    `make limit`, four alternated rounds, the mean 4.75 → 5.31 ms at 735×462
    and two rounds 14.5 → 16.7 at 1470×924; the sky alone is the same. With a
    piece out of the program, over the same places: no skin at all gives back
    0.2 to 0.5 ms at the start, in the west, in the cave and in the rain, the
    way down into the relief and its shadow half of that, the edges under 0.1,
    the ice's branch where no ice is seen 0.1. Where the whole frame is ice,
    4.1 → 7.1 to 8.2, a tenth of it the way to the sun from what is seen through
    it and the walk as far as the fog.
- **The height between four texels** at every step down — free, and a
    cliff between two texels shows no teeth. A last step back to where the ray
    crossed the relief, with the nearest texel, left them as they were.
- **A tone wide over the tile** — dropped. Light and dark as broad as a
    block, drawn in the tile to break its grid, are what shows the grid: from
    15 blocks the eye finds them every two. What is wider than a stone comes
    from the world's place.
- **Every skin on a core** — dropped the same day. The twenty-three take 310
    ms on one, the leaves 40 of it, and 55 on the M5's ten; but a program whose
    host forks has every frame's image brought home from a page's GPU
    ([engine.md](engine.md), the page), and the birth comes once.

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
    into the screen's tiles, each tile drawing its own over the ray's depth,
    so that a blade is set up once a frame. Estimated and not built
    (2026-09-28): a pixel of the near carpet would still test the 16 to 20
    blades whose boxes cover its tile, about as many as the walk tests, and
    18 says what a turn to bin them costs.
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
    every look on, yet each pixel tested their bits. `Camera.plain` spells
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
    Bend emitted a def whose C passed 256 lines as a real call, and the grass
    walk called a cell's blades at every step; on Metal the call spills the
    walk's state around it. Our branch inlined what a loop calls, until
    Bend's cap became 8192 characters, under which the blades come. At
    1470×796, the same checksums: the meadow 68.8 → 59.4 ms, the bench's view
    58.2 → 54.4, the rain 66.4 → 64.2, the lake 70.8 → 67.2. Every one of the
    frame's 20 calls inlined was slower (the meadow 66.0 → 69.8): a call into
    a long walk gives the walk the registers to itself. Metal's spilled bytes
    (xctrace's compiler spill events) fell as the frame slowed and say
    nothing of time.
- **24. An error check a loop, not a turn** — kept (2026-09-30), in the
    compiler. Every turn of a loop on the GPU counted towards a read of the
    error word, so that a lane stops soon after another fails: 2 to 5% of
    every view. The check cannot just go: a lane out of heap goes on at one
    shared cell, and a list built there is a cycle. A loop of a checked def
    whose one Nat is all it can descend on, its other parameters words,
    records of words and arrays, ends within that Nat's count whatever an
    error leaves, so our branch reads the error word once, as it enters; 26
    of the frame's 33 loops, every one of the render's. On 2.0.40 at
    1470×796, the medians of ten rounds: the meadow 60 → 57 ms, the rain 62 →
    57.5, the lake 64 → 60.5, the start's view the same, as fast as no check
    at all.
- **25. Metal's relaxed floats** — kept (2026-10-01), in the compiler. Bend
    asks Metal to compute every float as written (`MTLMathModeSafe`); our
    branch's `--relaxed-math`, in the Makefile's `BEND`, asks for
    `MTLMathModeRelaxed`, which may reorder and fuse them and keeps
    infinities. At 1470×796 the meadow 60.8 → 57.8 ms, the start's view 52.6
    → 48.6, the rain 64.8 → 61.2, the lake 70.4 → 61.8. `MTLMathModeFast`,
    which assumes no infinity, read slower. The two modes' pictures differ in
    0.01 to 0.26% of the pixels since a channel takes the nearest level
    (`Util.near`) and is not cut off, 1 to 11% before. The checksums hold
    from run to run and build to build, but a GPU frame is no longer the
    CPU's bit for bit.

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
    a lane or a tile reads them once (`Camera.cam_get`): 5.27 → 5.03 ms at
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
- The puddles' noise hashed once a block column (2026-09-30), its eight
  corners carried by the walk's patch, each cell only blending them: the
  same checksums, the meadow dry 60.8 → 64.8 ms at 1470×796, the lake in the
  rain 108.4 → 122.2. Eight more words in the walk's state cost more than the
  hashes they spare, even in the dry copy, which never reads them.
- The shafts' points halved, four a corner by turns, each found at two of
  a tile's corners (2026-12-30): 5.68 and 5.68 ms, 16.24 and 16.21 at
  1470×924, now that a corner serves the four tiles around it.
- A ray starting at the eye (2026-12-30), not where it comes down to the
  world's top, with a branch and a copy of the sky for one that never does:
  the eye is held under it. 4.29 → 4.25 ms and 12.33 → 12.31 at 1470×924,
  kept for the code that went, and since a start 0.002 of a block on put an
  eye as near a wall inside it, an arc of another face's colour.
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

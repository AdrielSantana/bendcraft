# Roadmap

Four tracks: the look, the game, the laws, and the Bend compiler, where
some steps wait on a decision that is not ours. How each finished piece
works is in [engine.md](engine.md). This file keeps what comes next, and
what was tried and failed, with its numbers, so the next attempt does not
repeat it.

## The vision

Bendcraft is Minecraft in spirit, not a clone of it. The base is the one
everybody knows: day and night, water that flows, survival, collecting,
crafting, mobs and entities. What it adds is what a Minecraft player
installs mods for, there from the first screen: the light of a shader pack
and the horizon of Distant Horizons. And one thing no mod can add: the
rules of the game are proved, so no update breaks them.

The point of it is Bend. Three things the game should show at a glance:

- **It is beautiful.** A sky, water, clouds, fog and a far horizon, all of
  them pure functions of a ray, run on the GPU by `!` alone: no shader
  language, no engine, no draw calls.
- **It is far.** A view of a kilometre from a world that is a function of
  its seed.
- **It is proved.** `LAWS.bend` holds the rules; `bend PROOF.bend` is the
  gate. A rule that a change breaks stops the build.

## The order

The look is finished before the game's loop (decided 2026-09-26): it is
what a visitor sees, and survival, crafting and mobs then play in the
finished world.

1. sky, sun, fog and the day cycle — done, 2026-09-21
2. collecting and the inventory, with laws for every count — done, 2026-09-21
3. water: its look, its flow, the bucket and swimming — done, 2026-09-22
4. the far horizon: a word a column to the fog — done 2026-09-22, seamless 2026-09-25
5. clouds and their shadows — done, 2026-09-27
6. the weather over the days, the wind, rain from heavy clouds and the
   wet it leaves — done, 2026-09-27
7. vegetation: the meadow, the leaves' holes and the wind in them — done, 2026-09-28
8. light: the sun's colour, the sun in the camera, its light in the haze
   and the moonlit night; the torch in the hand, as a block, and its
   light — done, 2026-09-29
9. a taller world, 128 heights with the sea at 64, and a varied one: ten
   climates, mountains that fold over, caves, ores, and the dark under a
   roof (asked for before survival, 2027-01-01) — done, 2027-01-01
10. blocks of real stuff: stone with veins, bark, earth, soft snow, each
   with its relief, and ice that is seen into — done, 2027-01-02
11. survival and crafting
12. mobs and entities

The page in the browser runs on its GPU since 2026-12-31, at
<https://adrielsantana.github.io/bendcraft/>.

## What is left of the look

- **The rain:** splashes, and the rain in the water's mirror.
- **The far horizon:** a coarser level where its cell is a few pixels, and
  the fog farther out. The far map carries neither the edits nor the
  water's amounts: past the window a built tower is the noise's ground and
  a lake is its plane.
- **The mirror**, when the budget asks: walk the far map instead (a step a
  column and a word a step, where the window's walk steps every block's
  face).
- **Shadows**: the glance towards the sun gives up some eleven blocks over
  the point it lights, so a cliff taller than that casts a short shadow. And
  in the wild land a few pixels a frame, up to six of 340 thousand, are dark
  at the edge of a lit step: the cell before the face is found again from the
  distance, and a float rounds it into the block beside.
- **The skins**: the glitter of snow under the sun, and sand whose ripples
  fade in places, by the world's place as the stains are.
- **The page's opening**: the shader takes Chrome 16 s the first time, and the
  skins are born on one core, 0.3 s on the host, for what stays on the GPU is
  ruled by the whole program ([engine.md](engine.md), the page). Ruled by the
  step of `IO`, a fork where no `!` follows would harm nothing.
- **The bucket** scoops from the bottom, the cell before the solid the
  crosshair meets; a scoop at the surface waits for the next change to the
  water.

## What was tried and failed

- **The far horizon.** The first far map was a ring of 64² cells of 4×4
  columns, each its highest block and the type of its top, 32 steps: 2 ms
  less at 1470×796, and it looked wrong (a tree a pillar of leaves four
  wide, the walls the grass's green, a cell four blocks wide where the
  window's walk ends); its first A/B read "free" from a script that took
  old rounds for new ones. A coarser level belongs where its cell is a few
  pixels, not where the window's walk ends. The line at the seam (reports
  of 2026-09-22 and 2026-09-25) had five causes: the far walk named the
  face it started on an x side whatever it was; a lake across the seam
  was two waters; a ray that left the window by its side stepped on over
  columns the window does not hold; a block near the side found air past
  it for its shadow, its mirror and its corners; and west and north of the
  window, where the coordinates are negative, the far look floored through
  U32, which takes a negative to 0. The last hid under the fog, and the
  far walk from the eye, the oracle of the others, shared it: judge the
  far look with the fog off.
- **The clouds' stripes.** A ray almost level stepped over many columns,
  and one read a step showed the slab in layers. A start jittered by the
  ray's hash turned the layers into grain; 24 steps thinned them; the
  density's mean at 12 steps left a few. Both showed the ramp's flaw, half
  its density at the slab's bottom under no cloud, which 12 steps from
  their middles never read: a veil over the whole sky. Sixteen averaged
  steps of a block each are what stayed.
- **The rain.** Streaks on cylinders about the eye, placed by the ray's
  bearing, walked with the player and read as a filter on the screen. The
  roof's test was a pow a drop, 3 of its 8 ms at 1470×796; a log2 of the
  column's mask does it once a column.
- **The puddles in the meadow.** A cell's blades thinned by the puddle at
  its middle left the broad walk's cells as squares in the distance; each
  blade thinned by its root costs the same hashes.
- **The meadow.** Crossed planes inside a voxel were the plan and never
  were: a blade anywhere in its cell, met where the ray passes it nearest,
  keeps its edge soft at any angle and shows no quad. Dropped on seeing
  them: the blades' shadows on each other, and flowers as balls. What was
  tried to make it cheaper is in [perf.md](perf.md).
- **The leaves' holes.** At the eye's 30 in a hundred a tree's shadow held
  almost no fleck of light, the sun crossing three or four leaf blocks; at
  55 the shadow was lost, so the sun's glance sees more of them than the eye:
  40 then, and of the skin's 24 and 35 now. Three divisions in a
  leaf's test in place of three rates the walk carries were no cheaper.
- **The sun's light in the haze.** Three prototypes of rays did not read
  as rays: the same points out to 240 blocks over a haze of 60 read as a
  wash, and a beam through the leaves needs a point every texel; the halo
  weighed by the lit air read too faint, the halo being a fifth of the sky
  near the sun; 32 rays from the host in a ring around the sun gave a
  glow; shaded air that darkens as lit air brightens greyed the whole sky
  under the clouds. Light laid on a bright sky has no room left: rays need
  something dark close to the sun's line. They chose the haze ("uma névoa
  atmosférica mesmo").
- **The mist** in the low ground, lit as the haze is (2026-09-29, "prefiro
  sem do que desse jeito"): a density whole at the lake's plane and
  thinning upward, a closed form along a ray, in drifting patches,
  thickest from the evening to the morning, in the height fog's place, 1
  to 6 ms at 1470×796. Thinning by e every 3 blocks it lay over a lake as
  an opaque white band; every 12 blocks in the sky's colour it read as a
  thicker haze, and it moved in steps as the player walked. The height fog
  stays.
- **The torch.** Its light in the hand first fell as the square of what
  was left of its 14 blocks and showed within six under the full moon,
  which lights the night at 0.48 of the day. The stick's test in the walk's
  step first stood apart from the leaves' pierce, a second match, and cost
  1 to 5 ms at 1470×796 with no torch anywhere; in one match with the
  leaves but computed for every leaf cell, 1 to 2. Since the leaves' skins the
  walk reads a leaf's hole as it steps in, and the stick's test has the match
  alone (`Walk.stopped`). The light grid first
  outshone the sun at noon (a cell beside a torch gave 1.08 of the sun's
  white in red, 1.35 on a blade), so the day now fades the torches' light.
- **The water's unit.** The design said eight units a cell, a nibble; the
  rule moves nothing between neighbours a unit apart, so a breached lake
  stopped at `8 8 8 7 6 5 4 3 2 1 0` along its top row, a terrace an eighth
  of a block a cell. A byte made it 1/255, invisible.
- **Springs.** Cells that refilled themselves (2026-09-22) filled their
  terrace and spilled a film of a few units over every flat reach, for
  ever: 400 ticks on, 18777 units made and 1212 wet cells, growing a cell a
  tick. The sink stopped the film; the springs then went whole for the
  bucket, so water is only moved.
- **The tall terrain.** Caves sampled at every level of the lattice, and a
  column's words built by strict picks of records: a shift of the window
  cost 0.9 to 1.2 ms, where a value every sixteen heights and a match cost
  0.54 and look the same. The far map's ground taken as its highest rock
  made a wall of every arch past the window.
- **Swimming** first had no way out of a river (2026-09-22): a rule of no
  jump off the bed went, since the water's clamp already held that jump,
  and a wall met swimming became a bank.

## The game

1. **Breaking.** Time to break by block type, and tools.
2. **Survival.** Health, falling hurts, hunger, breath under the water, death
   and a place to come back to.
3. **Crafting.** A recipe is a vector over the counts: what it takes, what
   it gives. A grid in the HUD.
4. **Mobs and entities.** An entity is a few boxes a ray tests, binned by
   column so a ray tests only those of the cells it crosses; a dropped
   item is an entity too. Their physics is the player's.

**What only Bend gives**, candidates, not decided. The game's step is a
pure function, so the whole game is a function of its seed and its
inputs. That makes a replay a list of inputs, a save as small as one, a
rewind key that walks back through kept states (the Map of edits shares
its structure, so a past state costs little), and two players in lockstep
without a server deciding who is right.

## The water's open question

The rule halves a difference a tick, so a lake levels by diffusion, in about
as many ticks as the square of its length: a breached lake took 1300 ticks
(2026-09-22), five and a half minutes of the clock, with 640 columns active
the whole way, 2.5 times the tick's budget, and its whole surface a layer of
partial cells after, which costs the frame the plane's clip (30.3 → 39.4 ms
at 1470×796 on a lake partial everywhere). The options, each costed: a
budget spread over the frames, so many columns a millisecond of the clock
rather than 256 a tick (1024 columns a tick would be 10 ms if paid at once,
a hitch every quarter second; a column a millisecond is 0.1 ms a frame); a
rest threshold of a few units, which cuts the tail of the levelling but
brings a terrace back, (t − 1)/255 of a block a cell; and communicating
vessels, one level per connected body of still water found by a flood fill
each tick, the right model for a lake and a step of its own. Their call
(2026-09-22): none of this needs deciding now; the frame's budget is
comfortable.

## The laws to come

Every rule the game adds gets its law in `LAWS.bend` before the feature is
done. Next:

- *For every input:* a cell's word reads back for every cell
  (2026-10-01); a type's nibble, the ring's column, the far map's address
  and the water's bytes still check the values the game uses. The digits'
  lemmas in `PROOF.bend` are there for them.
- *Crafting:* a recipe changes the counts by exactly its vector, and does
  nothing when an input is short.
- *Water:* a tick never raises the amount of water; water never moves up.
- *Survival:* health stays within its bounds; the dead do not act.
- *Entities:* none ends a tick inside a solid block, the player's law.
- *The picture:* the bench's thirty checksums. A change that should not
  change the image cannot.

## The budget

At 1470×796 a frame is 15 ms with a ray for every pixel and 4 at scale 2
(the bench's fastest frames, 2027-01-02). At 60
frames a second that leaves 12 ms at scale 2 for the looks still to
come, and 4 at 120. What each look took is in engine.md; what a ray
caster can do to cost less, and what was tried, in [perf.md](perf.md).

## Bend: waiting on a decision

The game builds with 2.0.40 and the five changes below, from the `bendcraft`
branch of AdrielSantana/bend (the Makefile's `BEND`), which holds the page's
target too; once they are released it goes back to the stock `bend`.

| | what it is | state | if yes | if no |
|---|---|---|---|---|
| 8010e3ab, our branch's | a loop over a Nat checks the error word as it enters, not every turn; 5 to 7% of the meadow, the rain and the lake ([perf.md](perf.md), 24) | not yet proposed | the stock `bend` | our branch |
| ef10ac88, our branch's | `--relaxed-math`: Metal may reorder and fuse floats; 5 to 13% a frame, nearly every pixel within two levels ([perf.md](perf.md), 25) | not yet proposed: Bend computes floats as written on purpose | the stock `bend`, the flag kept | our branch |
| f29082d8, our branch's | the Mac's window smooths an image it enlarges, where 2.0.40 repeats its pixels, and a grabbed mouse moves in the screen's points, whatever the image's size: 735×462 rays fill a 1470×924 screen without squares, at the same 0.54 ms of GPU | not yet proposed: a filter asked of `Window.fullscreen`, say | the stock `bend`, the filter asked for | our branch |
| f5e20210, our branch's | `Window.overlay` shows a second image over the frames, its own size and never smoothed, a colour's top byte its opacity: the HUD is sharp over 367×231 rays on a 2940×1848 screen, on the Mac alone | not yet proposed | the stock `bend`, an image over the frame | our branch |
| 8ee07314, our branch's | Metal divides a U32 by a constant itself, a shift, a mask or a multiplication, and only a divisor known as it runs pays for the guard of #824: 4.87 to 4.23 ms at 735×462 and 14.31 to 12.33 at 1470×924 ([perf.md](perf.md), 30) | not yet proposed; tested over every dividend by some 800 constants, on an M5 | the stock `bend` | our branch |
| 2.0.41 | its d60b4c68 (#2087) puts a pointer in every lane's `Env`: Metal builds the game in 27 s where it took 10, and `test/readout.bend` passes 4 GB and does not end. Its `Nat.div` also opens as another term, which breaks bend-collections 1.0.0.0, PROOF.bend's import | not yet reported | the next release | 2.0.40 |

The page is built by the same branch (`--library`, the shape asked for when
[#866](https://github.com/bendlang/bend/pull/866) was closed), whose `!` goes
to the browser's GPU by WebGPU ([engine.md](engine.md)).

**The routine, for every `bend update`:** `make check test test-native bench profile`;
the thirty checksums and the physics hash stay the same, or the update
says why; `test/trace.py` once, whose snippets match the runtime's text
and may need an update. A build whose Metal compile passes a minute is
stopped before it fills the memory.

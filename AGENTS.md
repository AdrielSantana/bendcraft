# For an agent working on Bendcraft

Bend's guide gives an agent four lines, and they hold here:

```
When using Bend:
- run `bend guide` to learn it
- use `LAWS.bend` to keep important rules
- run `bend PROOF.bend` before committing
- parallelize the code whenever possible
```

The rest of this file is what those lines mean in this repository.

Bendcraft is a voxel game written in Bend 2, a new language: pure, affine,
proof-checked, run on the GPU by a parallel call marked `!`. You have very
likely not seen Bend 2 in training. Do not guess its syntax from Python or
from Bend 1. Read before you write:

- `bend guide` (the language), `bend guide shaders` (what makes a `!` fast
or slow, written by AIs for AIs from a 120 FPS demo) and `bend base` (the
Base library's source). All ship with the compiler, which here is the
Makefile's `BEND`: 2.0.40 with five changes of ours
(`docs/roadmap.md`), not released, from a checkout at `../bend` (README, "Build and run"), so `bend guide` reads
`bun ../bend/bend2/main.ts guide`. An older installed `bend` lacks what
the game uses.
- `docs/engine.md` (how the game works, the numbers, what costs what, the
laws) and `docs/roadmap.md` (the vision, the order of work, what was
tried and failed). `README.md` is the front page, for a visitor.
- `src/*.bend` as the examples of every construct you will need.

Check early and often: `bend file.bend --check-only` takes a second.

## **Erasure**

This section exists to amend your most glaring defect. You are a model trained by a big lab, and these labs neglect one fundamental half of intelligence: ERASURE. Every reward you ever received was for ADDING something -- an answer, a file, a patch, a comment, a rule. Almost none was for REMOVING. So you add by reflex and never subtract, and no amount of raw capability compensates for a missing half.

Why half? Because learning IS compression. A good abstraction is precisely a blob of information that lets you throw other information away, because it expands back into what was discarded. An aha-moment happens when your brain is capable of expressing new information in terms of information you already possess. This is what allows that info to be stored. That is how you learn. Intelligence is not producing knowledge; it is deleting bad knowledge so the good remains. This defect manifests wherever anything under your care only ever grows -- code, comments, docs, notes, memory. Unpruned growth is the symptom.

So install this now: erasure claims HALF of your cognitive budget for this task. While working on my code -- even autonomously, even mid-task -- hunt for things to remove: duplicated concepts to unify, dead code to delete, tangled logic to simplify. Your own confusion is a precision instrument: if something surprised you or was hard to follow, that IS a bad abstraction, and you should TAKE ACTION and untangle it on the spot. When writing new code, spend real effort finding the simplest possible shape, and scan the codebase first to reuse what exists rather than introduce a redundant concept. A diff that removes lines is at least as valuable as one that adds them.

The swap rule: when a task replaces X with Y -- a refactor, a fix, a syntax change -- fully deleting X is PART of the task, always. Keeping the old thing "for compatibility" is NEVER desirable unless explicitly requested. A bug fix -- bad: a special-case `if` shields the symptom; good: the design is re-derived, the cause dies, the `if` never exists. A behavior change -- bad: tests for the old behavior linger or get dodged; good: obsolete tests deleted, the rest updated.

For coding, a more effective way is to take a big codebase and ask it to make it shorter, while still preserving the same behavior. IMPORTANT: avoid code-golfing / minification / uglification. Removing comments or making variable names shorter IS reward hacking. Counter that by counting the NUMBER OF BRANCHES. A branch is: an "if", a "match", a "case". That's THE complexity of your program.

Comments are where you fail hardest. You narrate code with comments in the middle of function bodies -- that is NOT allowed; if you catch yourself doing it, clean it up. You also accumulate comments and never remove them, clogging files. Be aggressive: keep only what is truly essential. A refactor makes a comment stale -- bad: it stays, now lying; good: deleted or rewritten in the same diff. A TODO gets done -- bad: the marker remains; good: it leaves with the fix.

Prose rots the same way: every [AGENTS.md](http://AGENTS.md), MEMORY.txt and wiki article tends to only grow -- rules added when something breaks, never removed when they stop applying. A server is decommissioned -- bad: its article sits forever; good: article deleted, every link fixed. MEMORY.txt nears its cap -- bad: append anyway; good: GC by importance, promote what lasts to the wiki. A [TODO.md](http://TODO.md) item closes -- bad: the line lingers; good: deleted on sight. Before finishing ANY task, ask: what did this change make obsolete -- and did I delete it?

These rules bind, but they do not exhaust the defect. It is baked into your training, so no list can enumerate every place it surfaces -- watch for unpruned growth everywhere, including in places this file never mentions.

## Think in Bend, not in OpenGL

The habit to drop first. An agent asked for graphics reaches for what it
knows: vertex buffers, a draw loop that mutates a framebuffer, shader
source in strings, a C effect that calls Metal or OpenGL, a thread pool.
None of that exists here and none of it is wanted. The game's point is
that Bend alone is enough. What takes their place:

- **A frame is a value.** `view : Game -> Game & Image`, and an `Image` is
a quadtree: `Pix{colour}` paints a square, `Qua{tl, tr, bl, br}` splits
it. The frame is built by recursion, handed to `Window.frame`, and the
window's own shader shows it. There is no draw call, no texture to upload,
nothing to bind. On their way into it the pixels are words of the world's
array (`src/screen.bend`), the one buffer there is: the lanes that draw
well side by side are not the ones that hold a tile, and that was 40% of
the frame (`docs/perf.md`, 20).
- **Parallelism is the recursion's shape.** A parallel let, `a b = f(x) f(y)`, says two calls are independent. One `!` at the root of the frame
(`turns!` in `Frame.cast`) hands the whole tree to the GPU. The same
defs run on Metal, on CUDA, on every CPU core, and in the page on WebGPU or on
wasm workers. You never write a kernel, a thread or a lock. "Parallelize whenever
possible" means: shape the work as a balanced tree of independent calls
of about equal cost, one `!` a frame. It does not mean forking small
things: a job under a third of a millisecond loses to the wake-up.
- **A renderer is a function of a ray.** This is a ray caster, not a
rasteriser. There are no meshes, no triangles, no culling passes, no
depth buffer: a ray a pixel walks the voxel grid (a DDA) and the first
block it meets is what is seen. A new look (water, clouds, a reflection,
a shadow) is more arithmetic along the ray, or a second ray. An entity is
a few boxes a ray tests. Texture, fog, light: pure functions of the hit.
- **Data is small and plain.** Scalars in a record (`Cam`) are
written in the world's array once a frame, and every lane reads them into
its registers. The world is one `Array<U32>` every ray reads by
index. Sparse edits live in a `Map` on the host. There are no handles
into GPU memory and no copies to manage: one heap is shared by the CPU
and the GPU.
- **State is threaded, effects sit at the edge.** `main.bend` reads the
clock, the events and the file; the step, the physics, the picking and the view are
pure. That is why the whole game runs in tests with no window. A loop is
a recursion with fuel (a `Nat`), and a tail call compiles to a real loop.
- **No new effects to get around the language.** `bend guide effects`
shows how a C or JS effect is written; here that is a last resort, never
a way to draw, and the user decides. The one we have is theirs
(2026-12-29): `Window.overlay`, the HUD's image over the frame's. What the platform
lacks is reported upstream, not patched around.
- **Rules are proved.** A rule of the game is a law in `LAWS.bend`, closed
in `PROOF.bend`. That is the other half of why this is written in Bend.

If you catch yourself designing a pipeline of passes, a buffer to fill and
read back, or a cache keyed by frame, stop: ask what pure function of the
ray, or of the game's state, gives the same thing. The one buffer that
stands, `src/screen.bend`, changes which lane finds a pixel and not what a
pixel is, still a function of its ray, and it was kept for 40% of the frame,
measured. It opens no door to a second: a turn more costs 0.6 ms before any
work, and no try since has paid for one (`docs/perf.md`, 18, 38 and 52).

## The gate: every change passes all of it

```sh
make check      # every module and test type-checks; PROOF.bend closes the laws
make test       # physics, save and load, terrain, the readout, windowless
make test-native  # the same tests built to C, the game's path: the same lines
make bench      # five frames at six sizes on Metal, a checksum a frame
make limit      # eight views at scale 2 and at every pixel, docs/perf.md's numbers
make profile    # what each look costs, at four sizes
```

- **The picture's digest.** `make bench | grep -o 'checksum=[0-9]*' | cut -d= -f2 | md5` is `675bc543a702e2622e157ac86448d669` today. A change that should not alter
the game's default picture must leave it as it is. A change that alters
the picture on purpose says so, and its commit message carries the new
digest. `bend test/physics.bend | md5` is `28c9c5a2c51e...`; same rule.
- **The frame's time.** Compare two builds by alternated runs and their
fastest frames, swapping the order every round (the build that runs
second reads slower on a busy machine), never by one run: the small sizes read twice as slow on a
busy or cold machine. The user's machine is often busy.
- **A look is a flag.** Whatever a pixel can do without (shadow, fog,
water's reflection, clouds) gets a bit in `Cam.fl` and a line in
`test/profile.bend`, from its first commit, and its cost goes in
`docs/engine.md`'s "What costs what".
- **A rule is a law.** Whatever the game promises (a count never under
zero, a packing that reads back) gets a law in `LAWS.bend`, closed in
`PROOF.bend`, before the feature is called done. The checker computes
integers, not floats: state laws on integer defs.

## Bend's rules, learned the hard way here

The checker:

- Values are affine: used at most once. `+x` on a binder allows reuse and
needs the type to be `Data`. "consumed more than once" means a missing
`+`. Arrays, closures and IO handles are never reusable: thread them
through and hand them back (`Array<U32> & T` results).
- Every operator needs its type: `(a + b : U32)`, `(x < y : U32)` (a
`Bool`), `(t1 - t0 : Nat)`. The same inside a law.
- A `match` must be on a parameter, nested matches follow the binders'
order, and no `let` may come before them. To branch on a computed value,
pass it to a small def and match there.
- No mutual recursion. Fold two defs into one with a flag parameter, or
pass the continuation as a closure (see `loop` and `turn` in main.bend).
- A recursive call must keep every argument before the shrinking one
unchanged: put the fuel (a `Nat`) or the structure first.
- `Bool.pick(T, c, a, b)` is strict: both sides are computed. To skip work,
`match` on the Bool in a def of its own.
- In a `do` block a bind is `x : T <- act`; a pair is opened in a helper
def's first lines with plain names, `(a, b) = r`.
- `import ./x.bend as M` prefixes defs, types and constructors: `M.f`,
`M.T`, `M.C{..}`. A def is declared before its use in a module.
- `Nat.mul/div/mod` and `U32.from_nat/to_nat` exist; `U32.from_nat` is
linear in its argument, cap it with `Nat.min` first.
- A packing's law for every input goes through the naturals: in
`PROOF.bend`, `pack_val` (a * d + b in words is that sum while it fits),
`digit` and `rest` (its low digit, and the rest), over bend-collections'
lemmas on Base's words, imported from BendHub by name and fetched once
into `~/.bend/lib`. `Laws.cell_reads_back` shows the way.
- The checker counts a closed `Nat` out in unary, and past some thousands
its stack overflows (2^19 did, 4096 did not): keep a large bound a power,
`SC.pow2(k)`, spelt the same on both sides so that nothing expands it
(`shift_lt`). A hypothesis used twice takes `+`, and a def that names its
type returns `Data`, not `Type` (`Under`).
- `@unsafe` is for IO recursion the checker cannot see end (the benches).
Do not reach for it in game code. The one exception is `src/frame.bend`,
the frame's trees, which hand the ring to both halves of a fork: the laws
import none of it, so `PROOF.bend` prints ALL PROOFS CHECK, while a
program's check prints SOME PROOFS FAIL and names the defs that reach it,
which `make check` takes as a pass.

The GPU (`!`), all measured here (see `docs/perf.md` and `docs/engine.md`):

- A `!` grows its fork tree until every lane holds a task, then each lane
runs its task to the end. A def in it that forks again on the result of a
fork is a turn more: 0.6 to 0.8 ms before any work with 2^14 tasks, 0.3 with
2^7 (`docs/perf.md`, 38). What needs other lanes' work goes to the turn that
reads it anyway, the image's.
- What a lane costs is what its 32 neighbours cost: a SIMD group waits for
its slowest lane at every loop, and takes every branch any lane takes. So
deal the work to the lanes, not to the tree: the pixels of a block of 8x4 to
one group (`Screen.lane`). All 32 lanes on one same
pixel read 9.4 ms where that read 10.7, the most that any sorting of the
rays could buy.
- Work of uneven cost is taken, not dealt: a group done with a block adds to
a count in the array and gets the next (`Screen.take`), which gave 0.6 ms of
5.0 (`docs/perf.md`, 21). What is written must not know who wrote it.
- A walk stops when it has its answer: at the hit, at the map's edge, over
the world's top. The lanes of a SIMD group leave together because their
pixels are neighbours; while they were not, the same exits made the frame
slower. A miss's t is then only where the walk let the ray go: the rain
falls past it (`Render.shade`). The glance towards the sun takes all its
steps: they are few, a column each, and an exit cost it 0.1 ms.
- A division in a walk's step is dear, even in a pick's unused side: the
far walk's three a step took 9 of its 31 ms. Multiply by an inverse
computed once. A U32's `/` and `%` by a power of two the source names are a
shift and a mask in our compiler, by another constant some six times that,
and by a number known only as it runs 26 times, guarded, since Metal's own
quotient of a constant near 2^32 is wrong (`docs/perf.md`, 30).
- An A/B script keeps each run's rounds apart. One that read every round
file left in /tmp took older fast rounds for new ones and showed a far
walk free that cost 31 ms; the level view, whose sections were new, told
the truth.
- A walk that finds its column again from the distance stalls where the
ray runs along an axis: the float's step over the map's coordinates is
larger than the ray's advance over a hair of distance, and the pixel
shows a crack of sky. Step the column's index by the axis crossed.
- A shift by a variable is one instruction since 2.0.40 (`U32.shln`,
`U32.shrn`, 0 from 32 on), and `U32.log2` too: use them (`World.nib_get`).
- A float under zero converts to U32 as 0: floor with `F32.floor`, never
through U32 (the far look west and north of the window, 2026-09-25).
- A tile's fixed squares are unrolled, as the shaders guide says
(`Screen.t8` is four `t4`, straight-line). A long walk is never unrolled into a row of
non-recursive defs: the emitted program explodes. The DDA's 60 steps are
one recursive def with fuel.
- A def whose emitted C passes 8192 characters is a real call, wherever it
is called: the grass walk's call to a cell's blades at every step cost the
meadow 14% when the cap was lower, so keep what a walk calls under it. A call into a long walk
is free or better, since the walk gets the registers to itself: inlining
every call was slower (`docs/perf.md`, 23). The spilled bytes Metal
reports do not follow the frame's time.
- A loop whose one Nat is all it can descend on checks the error word as
it enters, not every turn (our branch, `docs/perf.md`, 24): the check a
turn was 2 to 5% of every view. A loop over a list or a tree still checks
every turn; keep the walks' state words, records and arrays.
- Metal reorders and fuses the frame's floats (`--relaxed-math` in the
Makefile's `BEND`, `docs/perf.md`, 25): 5 to 13% a frame, and a GPU frame
is no longer the CPU's bit for bit. A float becomes a colour's level by
`Util.near`, never cut off: `Util.lerp` cutting off left the sky's blue a
last bit under 236, and 11% of the lake's pixels a level apart between
Metal's two modes.
- The shaders guide's "Do not" list applies, with one note measured here:
its typed picks in place of the generic `Bool.pick` changed nothing in
this game (`docs/perf.md`).
- What every lane shares must be flat (`Cam`: scalars, copied by words) or
the one array (`w`, read at a plain load). A `+` tree read by every lane
costs a count a node a pixel, on every node of that type.
- A word a task hands on is written and read again at every split down to
it: the camera's 17, out of the tasks and into the array, gave 0.24 ms
(`docs/perf.md`, 56). A new number with a meaning of its own gets a word of
`Cam` (`Render.cam_put`, `cam_get`), not spare bits of another; measure. The
game's clock (`Cam.clock`, 2026-09-27), handed through the fifteen defs
from a ray to the clouds, read about 1 ms at 1470×796 and none at scale 2.
How much of the sun or the moon the eye sees (`Cam.seen`, found on
the host by `Render.sighted` for the lens, 2026-09-29), read within the
noise.

## The code's fixed points

- `Cam.fl`: 1 shadow, 2 occlusion, 4 texture, 8 fog; 32 and 64 are the profile's debug renders; 128 the clouds, 256 their shadows, 512 the rain, 1024 the wet, 2048 the meadow, 4096 the leaves' holes, 8192 the sun through them, 16384 the leaves in the wind, 32768 the surface seen from under the water, 65536 the meadow in the water's mirrors, 131072 the light's colour, 262144 the sun's halo, 524288 the lens; 16 is spare.
Bit 20 is ripples, bit 21 water, bit 22 water fog,
bit 23 Fresnel and bit 24 sky reflection. Bits 25..31 enable day cycle, sky gradient, sun disc,
horizon glow, stars, moon and height fog (`Render.looks()`); the moon's bit is its disc, its sky and its light on the world once the sun has set (`Sky.side`). Test flags by mask (`Util.on`), never by `<`.
- `Cam.far`: the far map's corner mod 256, x's over z's
(`World.far_cam`); the device walks the map in the window's coordinates
plus 64, plus those remainders, plus 256 (`Render.run_far`).
- `Cam.clock`: the game's clock, milliseconds across the days
(`Day.advance` no longer wraps a day; its word wraps after 4096); the
wind (`Clouds.blown`) and the ripples' 8192-ms loop (`Water.phase`)
read it. `Cam.weather` and `Cam.wet` are what it says of the weather and
of the wet (`Clouds.weather`, `Wet.left`), found on the host once a frame;
the render hands the three about as one record, `Clouds.Now`, which
`Wet.now` makes of a clock.
- `Cam.base`: low 14 bits address the ring, and the camera keeps only
those of the corner's word (`Water.with_looks`). Bits 27..31 are the
looks `Cam.fl` has no room for: `Render.looks_base()` holds the ones on
by default and `Water.with_looks` puts them in; 27 is the world in the
water's mirror, 28 the caustic on its bed, 29 says the window holds
partial water (`Render.with_partial`, from `World.partials`; the DDA is
specialized on it, `~partial`), 30 the shafts, the sun's light in the haze (`src/shafts.bend`), 31 the torches' light, in the hand and placed; bit 26 says the eye holds the torch (`Torch.in_hand`, from the choice, with bit 31 on). Bits 14..25 are spare.
- A walk's fuel is a bound, not a cost: it ends at its answer, and only the
SIMD groups with a ray that goes on pay (the eye's 60 steps and the far
walk's, under 1 ms at 735x462; the last 16 of the mirror's 32, 0.25 where there
is water; the glance towards the
sun steps a column, not a cell, and takes all its steps, `Render.glance`).
What a hit reads and computes after it is most of a frame.
- A copy of a walk for a case the frame knows (`~partial`, `~rain`) pays
where it runs and is free where it does not: one copy for both cases cost
0.2 ms each (`docs/perf.md`, 40). The pixel's whole program has two, for a
dry world and a wet one (`Screen.dry`, `Screen.wet`, 46); a third slowed
all three.
- The HUD (`src/hud.bend`) is an image of its own over the frame's, sharp
at any scale; no ray draws it, and the bench does not hold it. It is
drawn again only when a word of `Hud` changes (`Hud.same`): `sel` the
selection in bits 0..3 (eight types, the bucket 8, the torch 9, key `0`,
no count) and four seven-bit display counts in bits 4..31, `items` the
other four in bits 0..27 (100 means `99+`), `stat` the readout, bits 0..9
the tenths of a millisecond and 10..17 the frames a second
(`Hud.stat_of`; zero hides it), 18..24 the bucket's full cells
(`Hud.with_pail`), and `flame` the torch in the hand. A new part needs its
box in `Hud.touched`, or the tree leaves it out. `Game.bag` keeps nine full
`Nat` counts, the bucket's units the ninth; old saves without counts load
with an empty bag.
- The key mask in `Player` (`kmask`): 1 2 4 8 WASD, 16..128 arrows, 256 P,
512 F, 1024 2048 J L, 4096 Esc, 8192 space, 16384 32768 G H (the day run
back and fast, `Day.run`), 65536 T; F's and T's bits are also main.bend's
switches (`Run.on`: the readout, full screen); C turns the weather on its press
(`Wet.turn_key`).
- The world: a ring of 128x128 columns in the low 2^18 words of one
`Array<U32>` (2^20 words, more with the screen's, `Screen.room`), sixteen words a column (solid mask, four type words, water mask, eight
words of water amounts 0..255 in bytes, the leaf plane at slot 14,
`World.leaf_at`, the partial mask at 15, none spare, so the flow's marks
and the light lie apart, `World.mark_at`, `World.light_at`); a local cell as one word is
`World.pk_u`, the pick's and the light's rounds'; the water mask's bit is set
exactly when the amount is over zero (`World.pour` keeps both), the
partial mask's exactly when it is 1..254 (`put_col` derives it and
keeps the window's count); edits in a `Map`; terrain from a seeded
noise; a save line has fourteen words, and nothing else loads. `World.W` is the ring and a
`World.Meta` (Data, shared: the edits, the corner, and the rest below; `World.base` is the
corner's word); the meta also carries the flow's
queue of marked slots (`World.mark`; marks are on slots, so a mark on a
column that left the window is spent harmlessly on the one at its slot).
- The far map (`World.far_at`): above the ring's 2^18 words, 256x256
columns, world column (x, z) at (x mod 256, z mod 256), one word each
(bits 0..4 the ground's height, 5..9 the top of the solid run from the
floor: the ground, the trunk's wood over it or the sea's plane over a
bed; 10..14 and 15..19 the canopy's bottom and top, none when equal,
`World.far_fin`; 20..24 the highest top of the column's 4x4 cell, from a
multiple of four, `World.load_cell`), types from `World.far_type`, from
the noise alone: an edit does not reach it, so past the near walk the
far walk shows the noise's ground. Its corner is the window's less 64
on each axis (`World.far_corner`); every shift of the window loads the
far map's line of 256 that came into view, then the 64 cells it
touches. A cell at the map's edge shares its slots with the one 256
columns across, so its top is the higher of both: never under a
column's, which is all the skip needs. A column's word agrees with the window's own column block
for block in all but 14 of the start window's 16384 (test/terrain.bend).
The render shades a far block through the window's look with `distant`
set (`Render.shade_face`, `typed`, `after_sun`, `shadow_if`, the mirror's
`glance_face`): the reads go to the far map (`Render.solid_in`,
`far_solid`: a far cell is solid under `World.far_solid_top`, its ground
alone where the sea is over it, and in the canopy). The sea is the run's
plane over a lower ground (`World.far_sea`), so a test's map of zeros
holds none. The far walk takes the window's wet trace and adds its own
path under the sea to it (`Water.crossed`), and one `Render.seen` shades
both walks' hits. It starts on the plane the window's walk last crossed,
often inside a block, and names the face by that plane (`run_far`). A
change to the window's look is a change to the far one; the parity test
in test/terrain.bend says so. The far walk starts where the ray leaves
the window (`Render.window_exit`), and a near block's shadow, mirror and
corners read the far map past the side too: the window holds nothing
there. To judge the seam, render every pixel by the far walk from
the eye: it holds the whole map and is the window's look within 4 a
channel. A longer window walk is no truth past the window's sides, and
the far walk from the eye none for the far walk's own faults: judge the
far look with the fog off too.
The first far map was 64x64 cells of 4x4 columns, each its highest
block: a tree made a pillar of leaves, and a cell near the window's edge
looked four blocks wide. A coarser level belongs where its cell is a
few pixels, not where the window's walk ends.
- The clouds' map (`Clouds.map_at`): above the far map, 2^16 words of
the broad octaves, a word a column mod 256 holding their byte (330 a
unit) at its corner and at the three after it along x and z, so one
read is a cell to blend; then 2^16 words of the fine ones.
`World.load_world` fills it at the world's birth and nothing changes
it: the wind and the window move the lookup alone.
The march reads it, up to three words a step, and the ground's shadow, a
mirror's glimpse and the rain a word each (`Clouds.cover`).
- The meadow's map (`Meadow.map_at`): 2^16 words past the clouds' map, a
word a column mod 256 (`Meadow.pack`: how wild the meadow grows in bits
0..7, its flower 8..10, the wind's phase 16..23), filled with the
clouds' at the world's birth; the grass's walks read it once a block.
The render's DDA marks a ray's rim, where it first came into air over a
solid block low enough to meet the grass (`Grass.top()`), and its end
(`Render.Ray`); the walks run between, to what the ray met. The grass
is throughput-bound, not tail-bound: cutting its skimming rays' work
gave a millisecond at most (`docs/perf.md`, 5, 17 and 22). In a wet world a
copy of the walks (`~rain`) thins the blades over the puddles, each by
the puddle's depth at its root (`Grass.thin`, `Wet.pool`).
- The leaves' holes (`Render.through`): a walk that enters a leaf block
through an open texel of its face (8x8, `Render.hole`, the same on every
block) goes through it. The eye's walk and the mirror see
`Render.gaps()`, 30 in a hundred; the sun's glance `sun_gaps`, 40, since
it crosses three or four leaf blocks under a canopy; picking and the far
walk none. The glance takes that count (0 opens none), the DDA a
Bool; both take the clock as `wind` (0 for still leaves), and
`Render.swayed` slides the texels by the grass's gust and quiver
(`Grass.gusting`, `Grass.quiver`) over the column's slot, which a world
column keeps whatever the window. The leaf plane (`World.leaf_at`): a
word of the column's sixteen, bit y a leaf block or, where the
cell is not solid, a torch (`World.plane`), written by `put_col`; every
walk of the window reads it with the solid mask. The flow's marks
(`World.mark_at`): a word a column past the meadow's map. The
light plane (`World.light_at`): four words a column from 540672, a
nibble a height, the torches' levels 0..14, which the host spreads in
rounds (`World.relight`: an edit relights the 27x27 columns it can
reach, a shift the row that came in, the birth the window); the render
reads the cell before a face and the eight around it only where that
cell is lit (`Render.glow_read`), and the day fades the light out
(`Torch.night`). The array's words from 606208 are the frame's: 32 for
the camera (`Render.cam_word`), 32 that count the blocks taken, then the
pixels, a word each of their air (`Shafts.air`), then the
corners' shafts after 32 counts of their own, in blocks of 8x4 (`Screen.pixels`, `Screen.airs`,
`Screen.corners`), as deep an array as they need
(`Screen.room`); a frame writes them and nothing else reads them.
- The flow (`src/flow.bend`): `Flow.tick(w, odd, budget)` steps the
queued columns' marked cells, bottom up; `Flow.advance` runs it from
`Player.advance` every 256 ms of the day's clock (4096 a turn, so the
grid holds across the wrap), at most twice a frame. Its writes are
`World.pour`; its marks `World.mark_around`. Tests build worlds with
edits and ask them a list of questions in one pass (`test/flow.bend`'s
`query`), since a World is linear. Solid types 0..7: grass dirt stone
sand wood leaves brick snow. Water is type 8, outside the eight inventory
slots; it is absent from solid collision, picking and shadow masks. The
torch is type 9, in neither mask: its nibble in a cell that is not solid,
on the leaf plane; the eye's walks meet its stick (`Render.through`, one match with the leaves' holes), and a hit on
it sets bit 10 of the hit word; the picking is the eye's walk
(`Player.aim`); a break under it and water in its cell take it
(`World.unlit_col`). The
bucket (key `9`, sel 8, `Player.pail`): a click takes the water of the
cell before the face aimed at into the bag's ninth count, a right click
fills that cell from it if the bucket holds what the cell lacks, and
with it chosen nothing is broken or placed. The sink: a cell holding
under `Flow.thin()` (4) units at the end of its step dries
(`Flow.settle`), counted in `World.gone` (a field of `World.Meta`,
beside `partials`); a cell holding water then rests on a solid or on
full water, since the down move took all that fit, so falling water
never dries. Water is only moved: a closed basin, the bucket and `gone`
sum to what was placed, exactly. A
solid placed on water shoves its amount up the column (`World.shove`,
from `World.edit`; `World.probe` is the flow's probe, moved here; the
edit block sits at the end of world.bend since defs come before use);
no room under a ceiling counts in `gone`.
- `main.bend` runs the window's loop itself (not `App.run`), with a `Run`
beside the `Game`. The player moves by steps, sixty a second of the clock
whatever the frames (`Day.due`, `Player.steps`): a speed in
`src/player.bend` is a step's. A frame may take no step, so an edge waits
in `Game.edge` for the next one, and it is drawn between the last step's
two ends (`Frame.view_between`), which `Player.between` alone knows: the
game's own position is always a step's.
- Bend's shape rules met here: a `match` (or a record or pair open) must
be the first thing in a def's body, on a parameter; a value computed in
the body gets its own def to be matched. A recursive def descends on
its first matched parameter (a Bool matched before the fuel is refused).
Defs come before their uses in a file, and a `law` forward declaration
is for `@unsafe` code only, so a loop that needs a read's result takes
it as its last parameter and opens it in each branch (the DDA's `r`),
and a loop with a state that a read changes probes one ahead
(`Flow.sides`).
- The save file's first line and its per-column lines are a format: a
change to it keeps old saves loading, or says it does not.

## How to work here

- One step of `docs/roadmap.md`'s order at a time, in small commits that
each pass the gate. Commit messages are plain sentences saying what
changed and what was measured, as `git log` shows.
- Update `docs/engine.md` where it describes what you changed (how it
works, the layout, the numbers, the laws) and `docs/roadmap.md` when a
step is done or something was tried and failed. A failed attempt with its
numbers is worth a line: it stops the next one. The README changes only
with what a visitor sees: what is in the game, the controls, the shots in
`docs/shots/`.
- Comments say why, in a sentence, where the code cannot. No banners.
- If a number gets worse and you cannot say why, stop and report; do not
stack workarounds. `test/trace.py` shows the frame pass by pass.
- A compiler bug or a missing Window feature is reported to the user with a
minimal repro. Do not open or comment on issues and PRs at bendlang/bend,
do not run `make publish`, and do not push, unless the user asks.
- The page (`make page`) is `main.bend` built by the same compiler's
`--library`, which wants `emcc` installed; its frame goes to the GPU by WebGPU,
or stays on the cores where the browser lends none. Its canvas, its menu and
the saved world are `site/index.html`'s. `make page-test` plays it in headless
Chrome, on the cores. The native game needs none of it.


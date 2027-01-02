# How Bendcraft works

How each part is built, what each look costs, what the laws promise and
where the files are. The [README](../README.md) says what the game is,
[roadmap.md](roadmap.md) where it goes, and [AGENTS.md](../AGENTS.md) the
rules of working here and every word's layout, bit by bit.

## The frame

The render is a DDA through the world's window, one ray per pixel, on the
part of it that can meet something. The loop returns the solid hit and its
distance, plus the first wet entry and the total wet distance. The look is a
`match` after the walk: a glance toward the sun for shadows, the block's
skin with the light on its relief ([the blocks' skins](#the-blocks-skins)),
ambient occlusion per vertex from the eight cells around the hit, distance
haze and a height fog into the sky along the ray. Every look is a bit, of
the camera's `fl` or of the high bits of its `base` (`src/looks.bend`), and
with a look off every pixel takes the path it took before it, byte for byte;
`make profile` measures each.

The host writes the camera in the world's array, a word a number, and each
task of the frame reads it there (`Camera.cam_put`, `Camera.cam_get`): handed
from task to task it was copied at every split.

The `!` takes two turns on the GPU, each a tree of tasks that starts
where the one before it ended (`src/frame.bend`). The first finds the
pixels, and the shafts at the corners of their 4×4 tiles, in words of their
own past the maps in the world's array, which `Screen.room` makes
deep enough for the render (`src/screen.bend`). The second reads the pixels
back into the image, a quadtree, 8×8 a task, over the last frame's image,
whose nodes each task gives back to the heap, and lays over them there the
two looks a tile finds once for its pixels, the haze's light and the rain.

The first has 64 groups of 128 lanes, more than the GPU runs at once, and
what a lane draws is chosen for the lanes beside it. The GPU runs its lanes 32 at
a time, and the 32 wait for the slowest of them at every loop and take
every branch any of them takes: they draw the 32 pixels of a block of 8×4
together, whose rays meet the same things. A group done with its block takes
the next one nobody has, by a count in the array each of its lanes adds to
(`Screen.take`), so all end within a block of each other, whatever a block
of sky and one of meadow cost. Until 2026-12-30 a lane drew a 4×4 tile of
its own and gave it back as a leaf of the image: no buffer, but the 32 tiles
of a group lay up to sixty pixels apart, every tile found its own four
corners, and the frame took 1.7 times as long. [perf.md](perf.md), 20 and 21,
has the parts.

A ray's walk stops at its hit, over the world's top, under its floor or at the window's side.
Its state is small, since the loop carries it at every step: the section's
slot and what is left to the window's sides in one word a step adds to
(`Walk.place`), the height as the one bit of its mask, which goes round into
the next section, and the distances to the next sides.

**The span** (`Walk.span`) is that part. The world is 128 tall and most rays
spend their way in empty air, so before the walk a ray crosses the window by
squares of 8×8 places, and reads for each how high anything in it reaches,
its crest (`World.crest_at`, 256 words, kept by loads and edits). The walk
starts where the ray first dips under a crest, and for a ray that climbs it
ends where it last rises over one; a ray of sky walks nothing. It gave
16 to 27% of the frame where the ground fills the view, and nothing where the
frame is all clouds ([perf.md](perf.md)).

The glance toward the sun, or the moon, steps a column and not a cell
(`Walk.glance`): the light never goes down, so the heights a ray passes
in a column are a run of bits, and a block stands in its way where the
column's mask meets that run. It is under 32 cells long, so a column is to it
the 32 heights from the one it starts at, spliced of two sections' masks
(`Walk.spliced`). Every ray of a frame climbs at one rate, so
all take one count of steps, whatever they meet. Twenty-three cells climb
some eleven blocks by the morning's sun, and a cave's roof may be higher: from
a cell more than 3 steps from the sky a second glance goes on from where the
first surely reached, and from one the sky does not come to none goes
(`Walk.way`).

## The world

**One array, shared by every pixel.** `Array` in Bend has one owner. Since
2.0.22 an `@unsafe` def may hand one array to both sides of a fork anyway,
two handles to one block that `Array.join` gives back, so the world is one
`Array<U32>` of 2^23 words, with room for a ray at every point of a 14"
MacBook's screen (`Screen.room`; `src/frame.bend` holds all that relies on it).
Its low 2^21 words are the columns around the player, 128 heights each, in
four sections of 32, one over another, thirty-two words a section: a mask
whose bit `y` says "there is a block at my height `y`", four words of the
types of its blocks, four bits each, the water's mask, eight words of its
amounts, a byte a cell, and what follows from them for a ray to read: the
leaves and torches, the ice, the mask of partial cells, the air that stands on a
block, and the solid mask and the leaves of the section over it. Thirty-two
heights in one word is what makes it cheap: the ray sees a section as a
machine word, and break or place is one bit. The lowest section also holds
its column's roof, one over its highest block, which the rain and the wet
ask for. Above the columns lie the far map, the clouds', the meadow's and its greens, the
crests, the blocks' skins, the frame's camera and its pixels (`src/layout.bend`). An edit is a few `Array.set` on the host; a built world
costs what an untouched one does.

**It is endless.** The terrain is a pure function of `(x, z)` and a seed, in
whole numbers from end to end (`src/terrain.bend`), so no coordinate is ever
a float. The ground is a density, rock where it is high enough, known at the
points of a lattice four blocks apart each way and blended between them: at
each point what broad noises say of how far inland it is, how hilly, how
mountainous and how near a river gives a height, and where the land is wild
a 3D noise is added, strong enough to fold the ground into cliffs, ledges
and arches. Caves run where two more noises cross their middles; under y =
68 they keep their distance from any air, so no water ever lies against a
cave's. What is asked for is a plot, the 4×4 columns between four points of
the lattice, and a window's column and a far one read the same plot.

**A column's look** is one number of sixteen: a climate, from a temperature
and a humidity (plains, forest, birch grove, taiga, savanna, jungle, tundra,
snowy taiga, desert, badlands), or what height and slope make of one (bare
stone, a snowed peak, the shore, a sandstone butte, the sea's bed, a frozen
sea). One table says its blocks by depth (`Terrain.type_at`), for the sections
when they load and for the far map's word, which keeps the look. A plot holds one tree at the most,
of six kinds by the look; a column takes its wood and leaves from the trees of
the nine plots around it, so a crown crosses columns without anyone writing
across.

The array holds a ring of 128×128
columns around the player, and a `Map` holds the columns the player
edited, a section at a time. World column `(x, z)` is the `(x·128 + z) mod
2^14` th of the ring, its sections 2^19 words apart (`World.sec_at`), so any
128×128 window falls one-to-one on the 16384 places, and a reader carries
one word,
`base = ox·128 + oz`, to find local column `(lx, lz)`. The render and the
physics only see local coordinates in `[0, 128)`. The corner follows the
player one column at a time, loading the row that came into view, from
the map if it was edited and from the noise if not; an edit is a bit and
a nibble in the ring and the whole section in the map, so it is there when
you come back.

**The far horizon.** A ray that met nothing goes on over the far map from
where it left the window's columns (`Walk.window_exit`): a word a column
for 256×256 columns around the window, holding the column's run from the
floor (its ground, a trunk or the sea over it), what hangs over that, its
canopy or a ledge of the ground under sixteen blocks thick, its look, and
the highest top of the column's 4×4 cell. This walk (`Walk.run_far`)
takes 128 steps at most: a step crosses a cell where the ray stays over
the cell's highest top, a column elsewhere, and it stops at its hit, at
the map's edge, over the world's top, under its floor and where the fog is whole, 120
blocks out. What it meets is shaded by the window's own look with the far
map in place of the window's columns: its type from the column's word,
the corners' occlusion from the eight cells around it, the shadow by the
far walk towards the sun. The sea is no block to it: it adds the ray's
path under the sea's plane to the window's wet trace and walks on to the
bed, so the far sea is the window's water across the seam, its mirror
walked over the far map. A block near the window's side reads past it the
same way. So the ground, its trees and its lakes go on to the horizon
block for block where the land is calm, and a block looks the same on either
side of the seam (`test/terrain.bend`: all 192 rays from over the start within
4 a channel; the top block is another in 11 columns of the start's window and
in 392, 2.4%, of a jungle's over arches, where a word has room for the ledge
and not for the leaves over it). The far map is the noise's alone: an edit does not reach it, so
past the window a tower someone built shows as the ground under it.

**It is saved.** `bendcraft-2.save` in the working directory holds the
corner, position, look, chosen block, day clock and sixteen counts on its
first line, then one line per edited section: its key and fourteen of its
words. The game loads it at start, if it is there, and writes it on `P`
and on quit, after that frame's edits; the untouched sections are never
stored, they come back from the noise; a line that does not fit the
format is skipped. A world of the older terrain, 32 tall, is another world: its
`bendcraft.save` is neither read nor written.

## Water

**Its look.** Water is type 8, with a mask word of its own, so collisions,
picking, shadows and occlusion read the solid mask alone; the seed fills
what the rock leaves open under y = 64 with it, but for the caves. The ray crosses water and sees the
ground; its wet distance gives the tint its depth. Seen from the air the
water is dense: the tint takes 1 − 0.88 / (1 + 0.35 d)² of the colour (an
exponential's shape, which Bend has no function for: a half at one block,
0.85 at four), and d counts the light's way down to the bed as well as
the ray's way up, so a look straight down doubles it. A clear lake showed
its bed through every mirror; a dense one leaves the surface to the sky,
the ripples and the bank. An eye under the water keeps the clear tint
(0.18 + 0.72 d / (d + 4)), or a diver would see two blocks. What lies deep
is lit by what little light got down to it: the light left at a point's
depth under the sea's level (all of it at the level, a sixth six blocks
down) dims whatever a wet ray meets there, from the air or from under the
water alike, so a diver at the bed sees the bed as the bank does; the
tint darkens with that depth to a near-black blue, and the fog a
submerged eye sees converges to the colour at its own depth. The depth
counts from the top the ray went in by, and over a submerged eye from the
sea's level, as far as the sky's light comes to the eye (`Water.over`). All
of it, the tint and the caustic too, takes the sky's share of the top's cell:
a pool in a cave is as dark as the cave.

The fog takes the whole path to the solid hit, the air after a lake
included, so going into water never resets it, and it colours the
background before the water tints it: a far block the fog hides matches
the sky seen through the same water. A water fog fades to the water's
colour by 24 wet blocks, before the ray leaves the window. A top reflects
the analytic sky, its sun, stars and moon, greyed and veiled by the
weather as the sky is, and a glimpse of the clouds (`Clouds.mirrored`).
Fresnel raises the reflection from about 2% head-on toward a mirror at
grazing angles, by a cube where Schlick has a fifth power, so the mirror
shows at the angles a player sees a lake from (14% at 30 degrees, not 5).
The DDA marks the first entry down through a water top in a bit of its hit
word, so sides and a submerged eye keep absorption alone.
Ripples tilt the surface's normal with value noise on the world's
lattice, moved by the game's clock and looping every 8192 ms of it, so
loading columns never drags the pattern; its gradient takes four hashes
and no world read; the normal fades with distance and in the last degrees
before the horizon, and a mirrored ray that a steep ripple would send
under the water is lifted back over it.

**The world in the mirror.** A pixel that shows a water top walks the ring
again from where it met the water, along the mirrored and rippled
direction: the eye's own DDA, dry, for 32 steps (`Walk.walk_from`), as
the ray of the eye's image under the water, so its distances count from
that image and the meadow's levels, the fog and a pixel's width read them
as the eye's ray's; the blades it passes over stand upside down in the
lake. What it meets gets the block's colour, texture and face tone, no
occlusion and no shadow of its own, is fogged by the whole path and laid
over the mirrored sky before Fresnel weighs the two. A step crosses one
face, so a ray of direction d meets what lies within
28 / (|dx| + |dy| + |dz|) blocks, 16 to 28 of them; over the last quarter
of that reach the mirror fades into the sky, and nothing pops in where the
walk ends. This is a function of the ray, which a ray caster gets for the
price of a walk; a screen-space reflection would be a function of the
image, which a pixel of the fork tree cannot read.

**From under the water** the surface is Snell's window. A ray from a
submerged eye that leaves the water up shows the surface where it leaves
(`Render.surfaced`). Snell's law, 1.33 to 1, bends it into the air through
the normal the ripples and the rain's rings tilt, at about half the tilt
the lake shows from above, and inside the window the bent ray sees the
sky, the clouds, the world and the rain as the lake's mirror walks them
(`Render.behind`): the whole sky in a cone of 97 degrees, the banks
crowding its rim, as a diver sees them. Past 49 degrees from the normal
the surface is a mirror, total internal reflection, and a glance of 24
steps down from it shows the world under the water. Fresnel weighs the
two, and the water between the eye and the surface tints the whole.

**The caustic.** Seen from above, where the mirror is 2% of the colour,
the water shows its bed, and the bed a caustic: threads of light the
rippled surface gathered. The real one follows the surface's curvature
down to the bed; this one is false: the ripples' own noise read at the
bed's point, at twice and three times their scale and moving with their
clock, the product of the two ridges squared so the threads are thin,
with a mean near zero so a shallow bed keeps its brightness. It is
strongest just under the surface and gone six blocks down, in daylight
alone, grows with the water over the bed (`Render.thickness`), and fades
where the eye looks along the surface. Four hashes an octave, on the
pixels of a wet hit alone.

**Amounts.** A cell holds 0 to 255 units of water; `World.pour` sets one,
and the mask's bit follows. A cell holding less than 255 is water only
under its plane at y + amount / 255, and the DDA clips its wet segment to
that plane: a ray coming down enters at the plane, a ray over the water
passes, a ray under it meets the side face whole, and the reflection, the
ripples, Fresnel, the mirror and the caustic happen on the plane. Between
two neighbours' planes there is a step, a unit tall on a lake at rest,
and a ray that crosses it enters the surface, not a wall
(`Walk.keep_wet`); from the air a side entry stays a wall, the wedge of
a stream. The loop is specialized on whether the window holds a partial
cell (`World.partials`), so a frame without one pays nothing for them.

**The flow** (`src/flow.bend`) steps the marked cells every 256 ms of the
day's clock. A cell holding a > 0 units first gives the cell below what
fits, min(a, 255 − b), then each of its four sides that holds less takes
floor((a − n) / 2) of what is left, in an order that reverses on odd
ticks; every transfer is two `World.pour` at once, so the volume is kept
by construction and no cell leaves 0..255. A neighbour outside the window
is solid, so a lake that reaches the edge holds, and goes on when a move of
the window brings the next column in (`World.meet`). An edit marks its cell,
the one above and the four sides; a move marks the cell that lost water,
the one above it and its sides, and the one that gained. A marked
column's slot is queued once, oldest first, and a tick steps at most 256
columns (`Flow.budget`), the rest waiting their turn, so a tick costs a
few milliseconds on the host whatever the lake (`make host`: 2.4
ms with a lake of 1728 cells falling). A tick steps a column's four sections
together, from the floor up, so water falls over a section's edge as it
falls within one. After a stall the flow catches up at
two ticks a frame. A difference of one unit does not move, so a surface
at rest slopes a unit a cell toward where it drained, 1/255 of a block,
nothing to the eye; and the rule halves a difference a tick, so a lake
levels by diffusion, in about as many ticks as the square of its length
(roadmap.md has the options).

**The bucket, the sink and the shove.** The ninth slot is a bucket: a
click takes all the water of the cell before the face aimed at, a partial
cell for what it holds, and the units add up (the bag's ninth count,
saved); a right click fills that cell from the bucket if it holds what the
cell lacks, 255 for air. The pick ignores water, so the cell taken is the
one before the solid the crosshair meets, the bed's under a lake: a scoop
from the bottom, and the water above falls into the gap. Thin water dries:
a cell that holds under four units at the end of its step loses them,
counted (`World.gone`). A cell still holding water then rests on a solid
or on full water, so falling water never dries, and a lake at rest, ten
units a cell and more, is untouched; without the sink a spill spreads as
a film of a unit or two over every flat reach and stays. A solid placed in
water shoves the cell's water up its column into the first cells with
room, marked, so a lake rises by what the block took (`World.shove`);
what finds no room under a ceiling is gone, counted. Water is only moved,
never made: the world, the bucket and what went sum to what was placed,
and the tests carry that ledger through the flow.

## Sky, sun and moon

**The day** is an integer clock in `Game`, advanced by the elapsed
milliseconds, apart from the physics and the frame rate. A day is 1048576
ms (17 minutes 28.576 seconds); phase zero is dawn, a quarter noon, a half
dusk and three quarters midnight. The clock counts the days too, for the
weather, and its word wraps after 4096 of them, whole turns. The game
starts in the morning. `H` held runs the clock 64 times as fast and `G`
back, no further than the first dawn (`Day.run`). The sun's sine and
cosine are computed on the host and ride in `Cam`. A sky gradient follows
the sun's height, with a warm glow toward dawn and dusk, a sun disc, fixed
stars at night and a moon opposite the sun. The fog takes the sky's
colour, without the discs, and reaches the sky at 120 blocks
(`Sky.reach`); a height fog thickens in the low ground.

**The light** has a colour (`Sky.light`): a lit colour takes a factor a
channel, the sun's where the face is in the sun, warm white overhead and
gold as it sets, and the sky's in the shade, blue by day, violet at dusk,
deeper under the moon; a face takes between the two as much sun as the
shadow and the clouds leave it. The sun falls on a face as the cosine of
its angle to the face's normal, never under 0.4 of it (`Sky.sunned`), so
at sunset the sides turned to it glow and the tops it grazes take the
sky's violet. Around the sun (`Sky.halo`) the air takes a tight white
glare and a wide warm glow, fading as it sets, and the fog takes its
colour from it, so what stands against the sun melts into a bright haze.
Once the sun has set the moon lights the world in its place (`Sky.side`),
in a silver light: the faces turned to it, its shadows and the clouds'
shade, as the sun's by day. The night's light rises from 0.18 of the
day's to 0.48 (`Sky.level`), and the sky takes the full moon's blue and a
wide glow around it (`Sky.moonsky`).

**The lens** (`src/lens.bend`) puts the sun in the camera, and the moon
once the sun has set, a third as bright in a cool white. How much of it
the eye sees, 0 to 1, is found on the host once a frame
(`Lens.sighted`, into `Cam.seen`): thirteen rays from the eye, to the
body's middle and to two rings of six points within its disc, each walked
as a pixel's ray is, through the window and the leaves' gaps and on over the
far map, each that meets neither block nor water a thirteenth, so it fades in
small steps as it goes behind an edge; the clouds on its line dim it
(`Clouds.unveiled`), and a heavy sky veils it. Over every pixel it lays
the glare, the body's light spilled around it in the lens, over what
stands before it too: a bright core, a glow, a wide veil and a thin streak
across it; and the flare, five ghosts of it along the line from it
through the screen's middle, soft hexagons, the aperture's shape, in
amber, jade, violet, orange and blue, their red a little wider than their
blue so the rim splits as glass does. Both are laid on as a screen does,
towards white, never past it. Behind a canopy the sun comes and goes with
the wind in the leaves' gaps, and the glare with it.

**The shafts** (`src/shafts.bend`) are the sun's light in the haze. At
every corner of the pixels' 4×4 tiles, once for the four tiles around it,
eight points along the ray through it, out to 96
blocks and denser near the eye, are tested against the sun
(`Shafts.corner`): the clouds' shadow at each, and within the window a
glance over 15 cells towards it, through the leaves' gaps in the wind, and
none from a cell the sky does not come to (`Walk.way`): a cave has no
shafts but those of its openings. A pixel weighs its tile's corners by its place and sums the haze it looks
through to what it met, the far dimmed by the near (`Shafts.lit`), where
the sun reaches it. The corners are found with the pixels, so the light is
laid on as the image is built, from a word the pixel leaves beside its
colour (`Shafts.air`): how far its ray went, how far to the meadow's blades
before it, and their share of the pixel. It is laid on in the sun's colour,
most towards the sun, thicker as it sets, veiled by a heavy sky: at sunset the far trees stand
in a golden haze, and the shade of a canopy, a hill or a cloud cuts darker
air out of it. The moon's haze glows silver at 0.7 of the sun's; the
mirror sees none. Beams through the leaves it cannot draw: eight points on
a ray miss a beam a texel wide, and the sky near the sun is too bright to
take more light.

## Clouds, weather, rain and the wet

**The clouds** are cumulus in a slab from y = 130 to 146, over the world's
columns, not the window's (`src/clouds.bend`). A coverage over the ground,
value noise of four octaves that repeats every 256 columns, raises each
cloud's top from a flat base. A sky pixel's ray marches the slab in 16
steps, a block of its height each; a step reads the coverage at its end
and, where that finds a cloud, its two broad octaves again five blocks
towards the sun, which light the side the sun sees, while the cloud above
a step dims it. A ray that meets the slab past 430 blocks marches none:
the haze would hide it. Under a
cloud's top the density is a ramp, and a step takes its mean between the
step's two ends: a flat ray's step spans many columns, and read at one
point the slab showed in layers. The octaves are written into the world's
array at its birth (`Clouds.map_at`), a word a column holding the broad
ones' byte at its corner and at the three after it along x and z, and
another word the fine ones', so a read blends a cell in place of the
eight hashes that computing it takes. The fine octaves fade as a step
grows, at a flat ray, where they would alias into stripes. Their colour
follows the sun: white by day, rose and gold at its rising and setting,
grey-blue under the moon; from 180 blocks they fade into the horizon's
haze. The ground reads the broad coverage once, where the sun's line from
it crosses the slab's middle, and loses to a thin cloud a little of its
sun, to a heavy one down to 0.55 of it. A mirror, the lake's or a
puddle's, glimpses them in one read where its ray crosses the slab's
middle (`Clouds.glimpsed`).

**The weather**, 0 clear to 1 overcast, is a noise over half days of the
clock, squared so that fair days are the most (`Clouds.weather`): it sets
how much of the sky the clouds cover and how much light a block of them
stops, and a heavy sky greys the sky and its fog and veils the sun, the
moon and the stars. The first morning is fair with some clouds, and the
second day brings the first overcast. The wind carries the clouds along x,
their 256 columns in half a day. None of it is state: the weather is the
clock's, so `C` turns it by moving the clock whole days on, to the same
hour of the next day of rain or of dry ground (`Wet.turn_key`).

**The rain** falls when the weather passes 0.62, from the cloud over the
eye: as much as that cloud holds, so a gap between clouds stays dry
(`src/rain.bend`). Its drops are in the world, three a column, thin
streaks at places the column's hashes choose, falling 12 blocks a second.
The image lays it on, over the haze's light: a 4×4 tile's middle ray walks
the 11 columns it crosses first and keeps the drops its sixteen may show,
one or two as a rule and six at most (`Rain.about`); each pixel shows the
one it passes closest to, within 0.02 of a block, in front of what it met
or of the water's surface, and only over the column's roof. It falls over the
meadow's blades, and past them it shows as much as the ray sees through
them: the pixel's word of its ray says how far, and how much. A drop
near the eye is wide and a far one thin, and walking passes them by. On
still water under the open sky the drops ring (`Water.rings`): in every
half of a block one falls in 0.8 seconds, in as many halves as it rains,
and its ring's steep wave spreads 0.17 of a block and fades, tilting the
mirror as the ripples do.

**The wet** is what the rain leaves (`src/wet.bend`). A face with no block
over the air before it, by that column's roof, darkens where it is lit and
takes a sheen of the sky it mirrors, more the flatter it is seen. On the
ground's tops (grass, dirt, stone, sand, brick) puddles gather where a noise
over the world's columns passes a level the wetness lowers: darker still,
they mirror the sky and the world, walked as the lake's mirror walks it, and
shiver with the rain's rings. In the meadow a puddle thins the blades at
their roots, and the shade at their feet, as it covers the ground there
(`Grass.thin`, from the puddle's depth and its slope, `Wet.pool`), so it
shows among them. The wetness is the rain's amount, or 0.7 of what fell a
quarter day before, or 0.4 of what fell half a day before, so the ground
stays wet after the rain and dries, its puddles shrinking first. A dry world
reads nothing.

## The meadow and the leaves

**The meadow** is tall grass on the grass tops (`src/grass.bend`). The
render's walk marks a ray's rim, where it first came into air over a solid
block low enough to meet its grass (under `Grass.top()`, 0.6 of a block
over the floor) and where it last left such air, and after it the ray
walks the grass between, as far as what it met, on three grids of cells:
four a block with six blades each to 12 blocks, two a block with three
wider blades from 10 to 22, and one a block with six wider still from 20
to 40, each fading into the next over two blocks. A cell's hash roots its
blades anywhere in it, tapered stalks each leaning its own way, their tips
pushed by the wind's gusts, and now and then a flower, a cup of five
petals on a stem (dandelion, daisy, poppy, cornflower and clover, one kind
to 8×8 blocks). A blade stays inside its cell and under the grass's top,
so a ray that crosses a cell meets all of it; it meets a blade where it
passes it nearest, its edge as soft as the pixel is wide, and the walk
stops once it sees no more than 5% through; the shade at the blades' feet
is found once, where the ray ends (`Grass.feet`). The blades are lit where the
ray met them, in the sun or a block's shadow, yellower at their tips, the
sun shining through them when it is ahead; past them, and past 40 blocks,
a grass top is the meadow seen from afar, darker or lighter by how wild the
meadow grows. The green of it all is the column's climate's
(`Terrain.green`): straw where it is warm and dry, deep in the jungle, cold in
the taiga, with no step where a biome ends. The host finds it once a column,
with the far map's (`Meadow.green_at`), and a pixel reads it in a word; the
leaves of the trees are a shade of the same. Each column's patch, how tall
and thick its blades, how often they flower and in what, and the wind's
phase, is a word of the meadow's map (`Meadow.map_at`), written at the
world's birth as the clouds' is and read once a block a walk.

**The leaves** have holes (`src/leaves.bend`): where their skin's relief is
under a height there is no leaf, a quarter of it, and a ray that enters a leaf
block there goes on through the block, so a canopy shows the sky and the
leaves behind it between its leaves, and its edge is ragged. Each leaf block
starts the skin at a place of its own. The eye's walk
reads a column's leaf mask with its solid mask (`Layout.leaf_at`), and a texel
where a ray enters one of its blocks. The
sun's glance goes through under a greater height: under a canopy it enters
three or four leaf blocks, and through the eye's gaps alone a tree's shadow
held almost no fleck of light. So a tree's shadow is
dappled. The mirror sees the eye's holes, picking none, and past the
window the far walk's canopies are solid, where the fog has taken most of
them. The wind sways them: a leaf block's skin slides
along the wind with the gusts that push the grass, quivering at the
block's own phase, over the column's slot in the world, so the sway never
jumps as the window moves and the flecks of light under the trees dance.

## The blocks' skins

**A skin** is what a face is made of: a tile of 256×256 texels over two blocks
or one, a word a texel, the relief's height over the colour's three bytes
(`src/skin.bend`). There is no picture file: each is a pure function of
`(u, v)`, a few dozen noises (`src/noise.bend`) in a module a family
(`src/rock.bend`, `src/soil.bend`, `src/plant.bend`, `src/brick.bend`,
`src/ice.bend`), run once a texel when the world is born, one skin after
another (`src/skins.bend`). After a skin's texels come their halved levels,
down to one texel, and its card: how deep it is, what it mirrors and how
tightly, how round its edges are, what light comes through it, how it may be
laid, what of it takes the climate's green. A type has a skin for its sides
and some a second for the top (`Skin.of`).

**A pixel** reads the level whose texels are as wide as it is, so a skin never
shimmers from afar; where one level gives way to the next their texels mix, or a
line between sharp and soft would walk the ground before the player. Within 14 blocks the ray goes down into the relief, twelve
steps until the skin stands over it, and from there six steps towards the sun
find the relief's own shadow: cracks have sides, and stones hide what is
behind them. The four texels around the place give the colour and the slopes,
and the slopes the light: what a slope takes of the sun, of the sky and of the
torch in the hand, over what the flat face would (`Render.relief`), and the
sun it mirrors. By an edge that meets the air the slopes lean outwards, so no
block is cut by a razor.

**No two places are alike.** A tile laid over and over shows its grid from
afar. A noise of some four blocks cuts every face into pieces that read the
tile each from a place of its own, another in every plane of the world, so that
the two walls of a tunnel are not one picture twice, and two pieces meet where the relief of one
stands over the other's, as stones do; beds and bricks move by what keeps them
whole. A wider noise stains the ground lighter and darker, warmer and colder,
and a log's end is turned by its place.

**The ice** is seen into (`src/glass.bend`). Its two skins are not colours:
one is its surface, a field that says where the cracks are strong and where a
little snow lies, and one what stands in it, how far the nearest crack is and
how white, and the bubbles. The eye's ray walks on through the face, through
ice and the water under it, to what is solid (`~clear`), as far as the fog, and
what it meets is looked at as the mirror looks (`glance_look`), but sharp and in
the shade where it stands in it. Its colour the way through the ice drinks, red
first. What stands in the ice is seen along the ray as the face bends it, at
three depths: a crack that changes sides between two of them was crossed, and where,
so it hangs there as a sheet; a bubble is a cone cut by each. Over them lie the
cracks' mouths, the frost, the world's mirror and the sun's glint. Ice lets the
sky's light by as leaves do (`src/dark.bend`). Past 34 blocks no ray goes in: it
is one colour under the cracks' mouths, and past 56 that colour alone, in the
window and in the far map alike. To a glance, in water or through other ice, it
is a block with the skin of packed ice.

## Torches

**In the hand** (`src/torch.bend`) the torch is the hotbar's tenth slot,
key `0`, with no count. Chosen, it stands in the screen's bottom right
corner, its flame flickering, and lights what lies within 14 blocks of
the eye in a warm light. The light stands at the eye, so every point the
eye sees it reaches: it casts no shadow and walks nothing. It is near the
day's within a few blocks and gone smoothly at 14, less on a face the ray
grazes, and it flickers with the flame. A lit colour takes the brighter of
its own light and the torch's, channel by channel, as Minecraft takes the
brighter of the sky's light and a block's. The day fades it out as far as
the sky comes to the cell (`Torch.night`): in the open it is whole once the
sun is 0.12 under the horizon and gone from 0.17 over it, and deep in a cave
it burns at noon.

**As a block.** A right click stands a torch, block type 9, in the cell
before the face aimed at, if that cell is open and dry and a solid block
is under it; a click takes it and gives nothing. It is a stick of 2 by 10
texels of 16 in the middle of its cell, its top three the flame, white,
gold, then orange, which flickers with the light it gives. It is in
neither mask: the player walks through it, it casts no shadow and darkens
no corner, and the flow's water puts it out, as the break of the block
under it takes it. Its bit rides the leaf plane where the cell is not
solid (`World.plane`): a walk that comes into a torch's cell crosses the
stick's box or goes on (`Walk.stopped`), and a hit on the stick says so
in a bit of the hit word, with its distance inside the cell, so the
meadow's blades before it stand over it. The picking is the eye's walk,
so the crosshair finds a torch and a click on the ground behind it passes
it by; nothing is placed against a torch.

**Its light** is Minecraft's block light: a level a cell, 0 to 14, a nibble
a height in four words of each of a column's four sections
(`Layout.light`). A torch's cell holds
14, and the light spreads through the cells that are not solid, one less a
step, a cell holding the most any path brings it: it goes around a block
and not through a wall. A leaf hands it on as the air does. A face takes the
level of the cell before it and of the
eight around it, a vertex the mean of its open cells, blended as the
occlusion is (`Render.blended`); the meadow's blades, the water's
top, the ice and what a glance meets in a mirror take the four cells around their
point (`Render.quad`). A level l lights as the torch in
the hand does 14 − l blocks away (`Torch.glow`), and fades by day as it does. It
flickers with the torches' flames, and not all of them together: the flicker
goes over the land as a breath of wind would, 32 blocks a second
(`Torch.burning`).

## The sky's light

**The dark of a cell** (`src/dark.bend`) is 15 less Minecraft's light of the
sky: 0 in a cell with nothing over it, one more a step through the cells
that let light by, 15 where no sky comes and in the blocks that stop it. A
leaf lets it by at a step's cost and water as the air does, so the flow never
touches it. Its words stand after the torches' in each section
(`Layout.dark`), and a world of no blocks is one of zeros. Night changes
nothing in it.

**One rule keeps it**, and the torches' light with it, 15 less their dark
(`Dark.settled`): a cell is one darker than its least neighbour. It works on
a word, eight cells at once, and a word that changes names the neighbours
that may now be wrong (`Dark.around`), the word over a section's last in the
section over it, until none is. The world's birth
names the words with a cell under the sky's reach that lets light by, a row
that came into view its own and its neighbours', an edit the one it touched.
Two passes, for two cells that lost their light would lend it to each other:
first what a light that is gone had lit goes to 15, then what is too dark is
lit. Only one world of light keeps the rule at every cell, so
`test/dark.bend` asks it of each, by reads that know nothing of the machine,
after the birth and after 300 edits and 40 moves. Within 14 columns of
the window's side a cell may keep a light that came from a column gone.

**What takes it.** A face takes `Dark.share` of the day's light, of the dark
blended over it as the torches' level is, and the water's top and the
meadow's blades, the ice and what the mirror meets of the four cells around their
point, and the sky behind it the air's its glance ended in. All of
the day a step from the sky, 0.73 at 4, a half at 7, 0.29 at 10 and the
least, 0.06, from 14 on: Minecraft's light at its middle brightness, within
0.03. Since a cell of 0 or 15 stands beside none past those ends, a ray that
reads one leaves the cells around it unread.

**The haze** before what a ray met is as bright as its cell, or a cave would
glow. Seen from the day only its last 15 blocks are, and the day lights the
rest as far as it does the air about the eye (`Dark.haze`): a cave's mouth
stands in the mist as its hill does. The host finds the eye's share once a
frame, none in a pit under the sea's height, where the open air ends with the
pit (`Render.breathed`).

## The player

**Sixty steps a second.** The player moves by steps, a sixtieth of a
second each on the machine's clock, however many frames are drawn: a
frame takes the steps that ended since the one before (`Day.due`), none
or several, and a second's walk ends at the same place at 20 frames a
second or 1000 (`test/day.bend`). Walking is 4.8 blocks a second,
swimming half of it. It is drawn a part of the way through
the last step (`Player.between`), so a 120 Hz screen moves on every frame,
a step behind; the mouse turns the camera at once. Six steps a frame at
most: under ten frames a second the player slows down. The day and the
water keep the same clock by its milliseconds (`Player.advance`).

**Moving.** The player is 1.8 blocks tall with the eye at 1.6. Walking
tests the feet, the waist and the head per axis, under a block apart, so that
no block that hangs between two of them lets the player in, and stops at walls; gravity pulls,
landing snaps the feet onto the block, space pushes off it. In water at
the waist the player swims (`Player.step_swim`, `World.wet_at`): the
water's lift nearly balances gravity, so they sink at a fiftieth of a
block a step and drag; space swims up, to a bob at the surface with the
eye eight tenths over it; a stroke is half a step; and a wall met swimming
is a bank: the player pushes off it a little harder than off the ground, a
push the water holds down until the waist is out, where it carries them over
a bank as high as a block over the water, as the ice's is about a hole in it.

**Collecting and building** use sixteen natural counts in `Me`, a type a
slot, the bucket's units in the ninth and the torch, which is not counted, in the
tenth. A break
reads the cell's actual type and credits that slot; a placement debits
the chosen slot. Spending from zero, occupied cells and a placement
anywhere through the player's height are refused without changing either
side, and a block is never placed on the player. The world's floor, its lowest
block, does not break: under it is nothing, no ground to stand on and the
sky's light in the dark. A break and a place in
the same step run in that order, so the new item may fund the placement.
The HUD shows each count to 99, then `99+`. The bar shows the sixteen slots, frames the
chosen one, and writes each block's count under its picture and the full
cells the bucket holds under its own. The digits choose the first ten, the wheel
goes around them all.

**The HUD is a second image** (`src/hud.bend`): the hotbar, the
crosshair, the readout and the torch in the hand, on a screen of their own
735 to 1469 wide (a smaller window's own width, and no less than the bar's
380, `Hud.across`), which the window lays over the frame with its pixels whole
(`Window.overlay`, our compiler branch's). So it is sharp and of one size
whatever the scale of the render, and no ray pays for it. It is a quadtree
like the frame, a clear pixel for every square that meets no part of it,
11 to 22 thousand nodes, built on the host in 0.6 ms; it and its showing
take 3 ms, only when a count, the choice, the readout or the flame
changes.

**The frame's time.** `F` puts a readout in the frame's corner:
`16.4 MS  60 FPS`. The first number is the game's work for a frame, the
steps and the render, nearly all of it the `!`; the second is the frames
that reached the screen, which the display's rate caps, so a render of 5 ms still reads 60 or 120.
`main.bend` runs the window's loop itself, in `App.run`'s shape, to read
the clock before the steps and after the view and not around the wait for the
screen; twice a second it publishes the mean since (`Hud.stat`).

## The laws

`LAWS.bend` states what the checker can decide: integer and bit rules on the
values the game uses, stated on integer defs since the checker computes no
floats. `bend PROOF.bend` closes them, and `make check` runs it. Eleven hold
for every input: every cell of the window reads back from its word (through
the naturals, a word's product, sum, quotient and remainder being theirs:
lemmas of
[bend-collections](https://github.com/Giulio2002/bend-collections), which
`bend PROOF.bend` fetches from BendHub once); for every `U32` clock word the
day's phase returns after a whole turn (by induction over its low 20 bits),
the ripples' too, and with no key held the clock runs as ever; no
block of the world's floor breaks; and six of the inventory's, for every count and every list of actions, among them that
a transfer conserves a cell plus its count. The rest check the exact values
the game uses.

| the laws of | what they say | how many |
|---|---|---|
| the world's words | a cell's word packs and unpacks; a 128×128 window spans the ring's 16384 slots exactly; a break or a place is one bit; a type's nibble reads back without touching its neighbours; each look's blocks by depth, a soil and a tree over a section's edge, a bed, ice and a cave; the far map's addresses, columns, ledges and sea; the meadow's map reads back; a walk's place is its column's slot, to the window's side, and a hit word holds the cell met | 39 |
| water | generation, displacement and banks; a cell's amount is a byte whose writes read back and whose mask follows; one transfer of the flow; the bucket moves water and never makes it; a solid placed in water shoves it up | 45 |
| water's looks | the surface's bit beside every hit word; the ripples' period; each look has its own bit and is on by default | 15 |
| the inventory | conservation for every list of actions; nothing spent from zero; break then place restores; the world's floor does not break, and every block over it does; the HUD's packed counts; save and quit survive the step | 12 |
| the clock | the day returns after a turn; `H` runs it 64 times as fast and `G` back no further than the first dawn; a second is sixty steps, and a long frame takes six | 7 |
| the array's last parts | the skins' levels and cards, one after another, lie past the crests, a card's numbers each in bits of its own; the frame's camera, its pixels, their air and their corners lie past them, and the array holds them; a pixel's shafts are its tile's corners by its place; a drop of rain reads back from its word | 6 |
| the torches | a torch is in neither mask, rides the leaf plane, goes with water; its cell holds light 14, and a world with none no light | 6 |
| the sky's light | the rule is right for every pair of nibbles of a word; a block is dark and the open sky is not, whatever is beside them; the sky stops at the highest block; its plane follows the torches'; a word is its neighbour's neighbour | 6 |
| the HUD, the keys, the wheel | the readout's numbers read back and stop at their room; the HUD is solid where it draws and clear elsewhere, and its bar fits every window; an unknown key sets no bit; the wheel goes around the sixteen slots | 8 |

The float physics, a player never inside a block or a jump that lands, is
checked by `test/physics.bend`, whose output's hash is fixed, and by a player
who moves at random (`test/play.bend`); the water's
volume through the flow by the tests in `test/flow.bend`, which sum a
basin over ticks.

## What costs what

**The bench.** `make bench` times the `!` alone, five frames a size with
the camera turning, on an Apple M5 with the game closed; its thirty
checksums are the same on every build that changes nothing visible. The
fastest of the five (2027-01-02, a warm machine):

| render | a frame |
|---|---|
| 512×512 | 6 ms |
| 512×512, 300 blocks placed | 4 ms |
| 735×398, a 14" MacBook at scale 2 | 4 ms |
| 960×540, a 1920×1080 window at scale 2 | 7 ms |
| 1470×796, a 14" MacBook at every pixel | 15 ms |
| 1920×1080 | 25 ms |

**The profile.** `make profile` renders each place of `make limit` five times with every look
on, then with each look off in turn, then the rays alone, and prints the
`!` a frame. The least of three rounds at 735×462 (2027-01-02), ms a frame,
half a millisecond over the game's own, whose looks the compiler knows
([perf.md](perf.md), 28). The looks that are not here read within the clock's
noise everywhere, half a millisecond too:

| | start | jungle | mountain | cave | rain | night | all sky |
|---|---|---|---|---|---|---|---|
| all on | 6.6 | 6.2 | 5.0 | 4.2 | 10.0 | 5.8 | 3.4 |
| shadow off | 5.8 | 5.6 | 5.0 | 4.4 | 9.4 | 5.6 | 3.6 |
| texture off | 6.0 | 6.2 | 4.6 | 4.0 | 9.8 | 5.8 | 3.6 |
| wet off | 6.6 | 7.0 | 5.2 | 4.4 | 8.2 | 6.4 | 3.6 |
| meadow off | 5.0 | 6.0 | 5.0 | 4.0 | 6.0 | 5.0 | 3.8 |
| mirror's meadow off | 6.8 | 7.0 | 5.0 | 4.2 | 9.4 | 6.4 | 3.6 |
| world mirror off | 7.0 | 6.8 | 5.2 | 4.6 | 9.0 | 6.6 | 3.8 |
| rays alone | 4.0 | 4.8 | 4.0 | 3.8 | 4.2 | 4.0 | 2.8 |

A frame that traces nothing is 1.5 ms at 735×462 and 2.7 at 1470×924; the
rest is the look. What was read more closely:

- **The meadow** is the dearest look: 1.6 ms at the start, 4 in the rain,
  nothing where it is sky; its fine walk is most of it, and
  [perf.md](perf.md) splits it.
- **The skins** up to 0.5 ms, the relief half of it, and the ice 3 to 4
  where all the frame is ice ([perf.md](perf.md), 60).
- **The water** 2 at a lake, nearly all of it its mirror; of that the
  world in the mirror 1, 3 in the rain, where the puddles mirror too,
  and the meadow in the mirror under 1, 2 in the rain.
- **The clouds** up to 1, and 1.8 where the whole frame is sky.
- **The rain** 0.2 to 0.3 at 735×462 where it rains
  ([perf.md](perf.md), 45), and 1 at the lake; **the wet** 2 there.
- **The shadow** 0.4 to 1.2.
- **The rest** (the occlusion, the leaves' holes, light and
  wind, the clouds' shadows, the shafts, the lens, the torches, the fogs,
  the day, the sky's gradient, sun, glow, stars and moon, the caustic, the
  water's fog, Fresnel, the ripples, the light's colour and the halo) read
  within the noise each, or a little over it where they fill the view.
- **Partial water** in the window 1 at a lake.

On the host an edit takes what its light does: a block in the open
0.03 ms, a torch 0.2, a hole in the roof of a hall 0.5 at a height of 100
and 0.8 at the world's top. A shift of the window takes 0.6, 2000
edits or none, the world's birth 50 and its skins 310.

`test/trace.py` goes one level down: it patches the emitted C so that the
GPU's clock is read around each turn of the `!`, or around each of a turn's
passes, and sums what a run prints. What Bend itself costs was found by
writing the same frame by hand in Metal ([perf.md](perf.md), "Bend against
Metal by hand").

## Layout

```
main.bend           the window's loop, the elapsed time, the steps due, the view
src/frame.bend      the frame's two turns, its one `!` and the game's view: all that relies on @unsafe
src/camera.bend     what the pixels of a frame share, the camera and its words in the world's array, a pixel's ray
src/looks.bend      what a pixel can do without, a bit each, by name
src/walk.bend       what a ray meets: the eye's DDA, the glance towards the sun, the far map's walk
src/leaves.bend     where the leaves' skin lies as the wind moves it, and its holes
src/skin.bend       the blocks' skins as a pixel reads them: levels, cards, relief, pieces, and which skin a face wears
src/glass.bend      the ice's pixel: the bent ray, the sheets and bubbles in it, the frost, the glint
src/skins.bend      the skins drawn at the world's birth, their halved levels, the hotbar's pictures of them
src/noise.bend      the noises and colours skins are made of
src/rock.bend       the skins of stone, the ores, red rock and sandstone
src/soil.bend       of dirt, turf, sand and snow
src/plant.bend      of bark, logs, leaves and cactus
src/brick.bend      of bricks
src/ice.bend        of the ice, its surface and what stands in it, and packed ice
src/render.bend     a pixel's look: the face met, its light and occlusion, the wet, the mirror, under the water
src/screen.bend     how the lanes take the pixels, their words in the world's array, the image's tile read from them, the rain over it
src/layout.bend     where each part of the world's array starts, and what a section's words hold
src/heights.bend    how many heights a column has, the sea's height and its surface
src/terrain.bend    what the seed says of a column: climate, ground, caves, trees, ores, the far map's view of it
src/world.bend      the ring, the map, loads, shifts, edits, the crests, the far map
src/hud.bend        the HUD's image: the hotbar, the crosshair, the readout, the torch in the hand
src/player.bend     Game and Me, events, picking, physics, the step, where a frame sees the player
src/flow.bend       the water's flow: marked cells stepped bottom up
src/water.bend      wet intervals, tint, fog, Fresnel, reflected sky, ripples, the rain's rings, the mirror, the caustic
src/sky.bend        the sky's gradient, sun, glow and halo, stars, moon, fogs, the light's colour
src/day.bend        the integer day and the sun's direction, the day run by keys, the steps due
src/clouds.bend     the clouds' coverage and map, their march, their shadow, the weather
src/rain.bend       the rain's drops in the world
src/wet.bend        how wet the world is, the puddles, the sheen
src/meadow.bend     the meadow's map: how wild it grows, its flowers, the wind's phase, the climate's green
src/grass.bend      the meadow's blades and flowers, the walks that meet them, the meadow from afar
src/lens.bend       the sun in the camera: the glare, the flare, how much of it the eye sees
src/shafts.bend     the sun's light in the haze, from a tile's corners
src/dark.bend       how far each cell lies from the sky and from the torches, kept by one rule
src/torch.bend      the torch in the hand and as a block, its light's fall, the day's fade
src/inventory.bend  natural counts, conserved transfers, the HUD's packed counts
src/save.bend       the save file, and the keys that write it
src/util.bend       bit tests, a line of sight, the start of a walk, smoothstep, a colour mixed, dimmed or lit
LAWS.bend           the rules the checker proves; PROOF.bend closes them
test/lib.bend       what the windowless tests share: expect, a world of no blocks, steps, a press, a load; the benches' hash
test/*.bend         the windowless tests, one file a part: physics, play, save, inventory, day, water,
                    ripples, mirror, flow, terrain, far, meadow, leaves, torch, light, dark, cave, readout, screen, sections
test/bench.bend     five frames on the GPU with checksums, untouched and built
test/tour.bend      any place of the world drawn, timed or profiled; test/tour.py has the places, and makes the sheets
test/profile.bend   what costs what: each look off in turn, then the rays alone
test/host.bend      what the host pays: the birth, a shift, an edit, a turn of the flow
test/trace.py       the frame's turns, pass by pass, on the GPU's clock, from the emitted C
test/page.mjs       the page played in headless Chrome: look, walk, break, place, save, come back, hide
site/               the page: its canvas, its menu and the saved world; `make page` builds the game into it
```

```sh
make check      # the modules, the tests, the laws
make test       # the windowless tests
make test-native  # the same tests built to C, the game's path: the same lines
make bench      # five frames on Metal at six sizes, untouched and with 300 blocks placed
make limit      # nine places at 735×462 and 1470×924, ms a frame, what perf.md's numbers are the mean of
make profile    # each look off in turn at those places
make host       # what the host pays, on one core
make lands      # the world's places, build/lands/sheet.png (Pillow, numpy); so sky, clouds, water, caves, blocks
```

The page, the game in the browser, is `main.bend` built by our branch of Bend:
its frame's `!` in WGSL for the browser's GPU, all of it as WebAssembly (`make page`, which needs Emscripten; `make
page-test` plays it in headless Chrome). `site/index.html` calls the module's
`run` with its canvas, hands it the world kept in the browser's storage and
keeps the one it saves; Bend's `guide/EFFECTS.md` has the rest. The page
presses the game's own save key when it is hidden, which saves in about a
second, and every ten seconds, for a tab closed outright: no frame shows it
with 300 columns edited, and one is some 30 ms late with 3000. On an M5's
ten cores the start view runs at 29 frames a second with 367×231 rays and at
10 with 735×462.

The cores draw the first frames, while the browser compiles the shader, and
all of them where it lends no GPU; the tab's title says which. The page's GPU
shares no memory with the game, so each side keeps the world's array and a
frame sends the words stored since the last, 1.4 kB when nothing is built, at
any size. What comes home is 33 kB, the marks of what the lanes stored, and the
game reads none of that. The one large copy is the whole array's, in the frame
that takes over from the cores: 40 ms.

The image stays on the GPU, which draws it too, as long as the program's host
opens no `Image` and forks nothing (a `!` after a fork may run on a core, which
would open the last one). The hotbar's pictures are a tree of their own
(`Hud.Art`) and the skins are born one after another for that: with either as it
was, every frame sent 42 kB and brought 1.1 MB home at 64×40. `make page-test`
asks the module for it.

On an M5 in Chrome 159, on battery, `make limit`'s nine places, the frozen
lake, the yard, a pool and a river, the real clock, 120 frames each
(2027-01-02):

| rays | frames a second | the wait for the GPU, unhurried |
|---|---|---|
| 367×231 | 56 to 64, the screen's own | |
| 735×462 | 58 to 70, the screen's own | 4.1 to 10.5 ms |
| 1470×924 | 26 to 59, the frozen lake underfoot the least | 12 to 36 ms |

The last column is of a page that does not wait for the screen: under the real
clock a GPU with time to spare slows itself down, and 735×462 reads 14 ms. When
everything was copied both ways 1470×924 ran at 14 frames a second. The Mac's
pictures are the cores' but for 0.1 pixels in a thousand over 8 levels at most
from 735×462 up, from the floats that Metal reorders; a play of 1600 frames that walks, digs,
builds and moves water leaves the same save, to the byte; and 8000 frames at
64×40, 4500 at 735×462 and 4000 over the ice ran without a fault.

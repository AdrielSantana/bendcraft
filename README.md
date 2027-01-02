# Bendcraft

A voxel world you can walk, dig and build in, with water that flows,
clouds that bring rain, grass that bends in the wind and torches that
light the night. It is written in [Bend 2](https://github.com/bendlang/bend),
a pure, proof-checked functional language, and each frame is one parallel
call of it on the GPU: no OpenGL, no shader code, no engine.

![The sun setting over a frozen lake in the mountains](docs/shots/evening.jpg)

## Written by an AI, checked by a compiler

Bendcraft was written by Claude (Anthropic), with Adriel Santana directing.
Bend 2 is newer than Claude's training data, so the model learned it as
any agent here does: from `bend guide`, the compiler's own guide, and from
the code already written. [AGENTS.md](AGENTS.md) is the whole brief. Adriel
judged each look from renders and in the game, and the commit log keeps
every decision with its measurements.

What makes that safe is the other half of Bend. The rules the game
promises are laws in [`LAWS.bend`](LAWS.bend), and `bend PROOF.bend`
proves all 144 of them before every commit. Eleven hold for every input;
the rest are checked on the exact values the game uses. For example:

- every cell of the window reads back from the one word that names it;
- a cell and its inventory count keep the same total after any list of
  breaks and places;
- the sun comes back to the same place after a whole day, for every value
  of the clock's word, overflow included;
- a block placed in water shoves its water up the column;
- a torch's cell holds light 14, and a column with no torch holds no light
  of its own.

The AI writes; the compiler proves. What the checker cannot decide, the
float physics (a player never inside a block, a jump that lands) and the
water's volume through the flow, is checked by windowless tests, 307 of
them.

## What is in it

- **An endless world** from a seeded noise, 128 blocks tall: plains, forests,
  birch groves, taigas, savannas, jungles, tundras, deserts and badlands,
  rivers that find the sea, mountains folded into cliffs and arches, and
  under them dark caves with coal and diamonds. Past the loaded window a far
  map carries the land to the fog, 120 blocks away.
- **Water that flows**: a byte of water a cell, moved down and sideways
  by a rule that keeps the volume; a bucket to carry it; swimming. It
  mirrors the sky and the world, ripples, and from under it shows Snell's
  window.
- **Days, nights and weather**: the sun and the moon light the world in
  their colours, clouds with volume drift in the wind, and heavy days
  bring rain that rings the water, wets the ground and leaves puddles.
- **A meadow**: tall grass and flowers to 40 blocks, and leaves with holes
  that let the sun through, all moving with the wind.
- **Light**: shadows, soft corners, a lens flare, the sun's light in the
  haze, and torches whose light spreads cell by cell, around a block and
  not through it.
- **Blocks of real stuff**: veined stone, cracked bark, crumbling earth and
  soft snow, each with a relief that the light and the eye go into, and clear
  ice with its cracks and bubbles hanging in it. No picture is loaded: every
  texel is a function, and no two places look alike.
- **A game**: break and place fourteen kinds of block, an inventory that
  counts them, saves that keep your world.

| | |
|---|---|
| ![A lagoon in the jungle](docs/shots/jungle.jpg) | ![The badlands at sunset](docs/shots/badlands.jpg) |
| ![Clear ice on a lake, cracks and bubbles in it](docs/shots/ice.jpg) | ![Snow, sandstone, cactus, ice, red rock, ores, earth, stone, sand, wood, leaves and brick](docs/shots/blocks.jpg) |
| ![Rain on a stone arch over the savanna](docs/shots/rain.jpg) | ![Out of a cave, onto a lake between cliffs](docs/shots/cave.jpg) |
| ![Torches in the meadow at night](docs/shots/night.jpg) | ![Under a river: the surface a mirror, the sky in Snell's window](docs/shots/underwater.jpg) |

## Play

`W A S D` walk · `space` jumps, and swims up in water · the mouse looks
(or the arrows) · click breaks · right click places (or `J` / `L`) ·
`1`–`8` or the wheel choose the block to place (grass, dirt, stone, sand,
wood, leaves, brick, snow, and past the torch, by the wheel, sandstone,
cactus, ice, red rock, coal, diamond) · `9` the bucket: a click takes a cell of
water, a right click pours one · `0` the torch: in the hand it lights
what is near, and a right click stands one on the ground · `P` saves ·
`F` shows the frame's time · `T` full screen, and back · `Esc` quits and saves. For a demo: `H` held
runs the day 64 times as fast and `G` back, and `C` turns the weather at
the same hour, to the next day of rain or, from rain or wet ground, of
dry.

You start with an empty inventory. Break a block to collect its type;
placing spends one of the chosen type.

## Build and run

The game needs our branch of Bend, 2.0.40 with five changes: a loop over a
Nat checks for errors once, as it enters, `--relaxed-math` lets Metal
reorder and fuse floats, a division by a constant is Metal's own, the Mac's window smooths an image it enlarges, and
it lays a second image, the HUD, over the frame. A frame takes about a
quarter less than on stock 2.0.40, and the game stays off 2.0.41 for now
([docs/roadmap.md](docs/roadmap.md)). The Makefile runs it with `bun` from a
checkout beside this one:

```sh
git clone -b bendcraft https://github.com/AdrielSantana/bend ../bend
```

On a Mac with Metal:

```sh
make            # bend main.bend -o build/bendcraft
make run        # a 512 x 512 window
make full       # full screen, half as many rays a side
./build/bendcraft +RTS --gpu 2GB -RTS 1470 796 2    # by hand: a 14" MacBook, half the rays a side
```

The first two numbers are the window in points, the third how many times
fewer pixels a side the render has (a power of two, 1 when left out). The
window scales a coarser render up in squares; full screen smooths it, at the
same cost, so `make full` gives the window the render's own size. `make full
SCALE=1.5` draws more rays, `SCALE=1` one a point.

In the browser, on WebGPU: <https://adrielsantana.github.io/bendcraft/>. To
build it, with `emcc`, Emscripten's compiler:

```sh
make page
python3 -m http.server 8123 -d site    # http://localhost:8123, or /?scale=1
```

On the same M5 Chrome keeps 60 frames a second at half the rays a side, and 26
to 59 at a ray every point. The first time Chrome compiles the shader, some 16
seconds that start while the menu is read; if Play comes first the processor
draws until it is done, at about 8. From then on it takes under a second.

How fast, on an Apple M5, the fastest of five frames with the camera
turning (`make bench`, 2027-01-02):

| render | a frame |
|---|---|
| 735×398, a 14" MacBook at half the rays a side | 4 ms |
| 960×540, a 1920×1080 window at half the rays a side | 7 ms |
| 1470×796, a 14" MacBook at a ray every pixel | 15 ms |

## How it works, briefly

- **A frame is a value.** `view : Game -> Game & Image`, and an `Image` is
  a quadtree of colours. There is no draw call: the window shows the tree
  the game returns.
- **One parallel call a frame.** The frame's work forks into thousands
  of tasks, one a GPU lane, and one `!` hands it all to the GPU.
  Nobody writes a kernel, a thread or a lock.
- **A ray a pixel.** It is a ray caster, not a rasteriser: a ray walks the
  voxel grid and the first block it meets is what the pixel shows.
  Shadows, reflections, clouds, rain and grass are more walks and more
  arithmetic along the ray.
- **The world is one array** every ray reads. Thirty-two blocks of a column
  are one 32-bit word, so breaking or placing a block flips a bit.
- **State is threaded, effects sit at the edge.** The step, the physics,
  the picking and the render are pure functions, so the whole game runs
  in tests with no window.

## Read more

- [docs/engine.md](docs/engine.md): how each part works, what each look
  costs, the laws, the files.
- [docs/roadmap.md](docs/roadmap.md): where it goes next, and what was
  tried and failed.
- [docs/perf.md](docs/perf.md): what a ray caster can do to cost less,
  each technique measured.
- [AGENTS.md](AGENTS.md): the brief an agent works from here.

## History

Bendcraft began as `gfx/05_craft.bend` in
[metal-bending](https://github.com/AdrielSantana/metal-bending), a notebook
of what Bend costs on Metal. The wall it hit there, an editable world read
through a shared tree, was
[bendlang/bend#885](https://github.com/bendlang/bend/issues/885); Bend
2.0.22 answered it with the array fork, and this repository carries that
file's history from its first commit.

Written by Claude (Anthropic) with Adriel Santana.

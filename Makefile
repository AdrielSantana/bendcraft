# Bendcraft. `make` builds the native game; `make run` starts it on the GPU.
# Bend 2.0.40 with five changes of ours, until they are released
# (docs/roadmap.md, "Bend: waiting on a decision"); one is --relaxed-math,
# Metal's floats reordered and fused. The page's target, --library, is on the
# same branch:
# git clone -b bendcraft https://github.com/AdrielSantana/bend ../bend
BEND ?= bun ../bend/bend2/main.ts --relaxed-math
PYTHON ?= python3

build/bendcraft: main.bend src/*.bend
	@mkdir -p build
	$(BEND) main.bend -o build/bendcraft

# make run SIZE="1470 796 2" for a window of that size in points, half as
# many rays a side; make full is full screen, a ray for every SCALE points a
# side of the screen less the camera's notch (a Retina screen has two pixels a
# point), which the window smooths up to it
SIZE ?=
run: build/bendcraft
	./build/bendcraft +RTS --gpu 2GB -RTS $(SIZE)

SCALE ?= 2
full: build/bendcraft
	./build/bendcraft +RTS --gpu 2GB -RTS $$(swift -e 'import AppKit; let s = NSScreen.main!; print(Int(s.frame.width / $(SCALE)), Int((s.frame.height - s.safeAreaInsets.top) / $(SCALE)), 1, Int(s.frame.width))')

# the checker: the modules, the tests and the laws. A program relies on
# @unsafe (src/frame.bend shares the ring with the GPU), so its verdict is
# SOME PROOFS FAIL by design and a type error is anything else; the laws'
# verdict must be ALL PROOFS CHECK
check:
	@for f in main.bend test/*.bend; do \
	  out=$$($(BEND) $$f --check-only 2>&1) || echo "$$out" | grep -q 'on unsafe or foreign code:$$' \
	    || { echo "$$f: $$out"; exit 1; }; \
	done
	$(BEND) PROOF.bend

TESTS = physics save day inventory water flow ripples mirror terrain readout far meadow leaves torch light screen sections

# the game without a window: events through feed and step
test:
	@mkdir -p build
	@for t in $(TESTS); do $(BEND) test/$$t.bend || exit 1; done

# the same tests built to C, the path the game's host runs on: each prints
# the lines it prints above, since a compiler can be right in one backend
# and wrong in the other. The `!` runs on the cores: the GPU's frame is the
# bench's digest
test-native:
	@mkdir -p build/native
	@for t in $(TESTS); do \
	  $(BEND) test/$$t.bend -o build/native/$$t || exit 1; \
	  ./build/native/$$t +RTS --gpu off -RTS > build/native/$$t.out 2>&1; \
	  $(BEND) test/$$t.bend 2>/dev/null | cmp -s - build/native/$$t.out \
	    || { echo "test/$$t.bend: the native build prints other lines"; exit 1; }; \
	  echo "ok test/$$t.bend, native"; \
	done

# five frames on the GPU, untouched and with 300 blocks placed, with checksums
bench: test/bench.bend src/*.bend
	@mkdir -p build
	$(BEND) test/bench.bend -o build/bench
	./build/bench

# the profile: a view rendered with each look off in turn, the rays alone,
# and the rays' hits and steps, per size; what costs what
profile: test/profile.bend src/*.bend
	@mkdir -p build
	$(BEND) test/profile.bend -o build/profile
	./build/profile

# eight views, the camera turning and the last image given back, as the game
# gives it, in microseconds a frame: what docs/perf.md's numbers are the mean of
limit: test/limit.bend src/*.bend
	@mkdir -p build
	$(BEND) test/limit.bend -o build/limit
	./build/limit +RTS --gpu 2GB -RTS time 735 462 6 16
	./build/limit +RTS --gpu 2GB -RTS time 1470 924 3 6

# Inspect dawn, morning, noon, dusk, night and the default frame (Pillow).
sky: test/sky.bend src/*.bend
	@mkdir -p build
	$(BEND) test/sky.bend -o build/sky
	./build/sky
	$(PYTHON) test/sky.py

# the clouds by day, at sunset, overhead and at night, and the ground under
# their shadows, each look off beside it (Pillow)
clouds: test/clouds_view.bend test/sky.bend src/*.bend
	@mkdir -p build
	$(BEND) test/clouds_view.bend -o build/clouds-view
	./build/clouds-view
	$(PYTHON) test/clouds.py

# the water's mirror on and off, four views, as a sheet of PNGs (Pillow)
mirror: test/mirror_view.bend test/profile.bend test/sky.bend src/*.bend
	@mkdir -p build
	$(BEND) test/mirror_view.bend -o build/mirror-view
	./build/mirror-view
	$(PYTHON) test/mirror.py

# Inspect the lake, surface flags, submerged views and reflected sky (Pillow).
water: test/water_view.bend test/profile.bend test/sky.bend src/*.bend
	@mkdir -p build
	$(BEND) test/water_view.bend -o build/water-view
	./build/water-view
	$(PYTHON) test/water.py

# the flow: the lake breached into a pit, filling and settled, and a
# partial cell from the side (Pillow)
flow: test/flow_view.bend test/sky.bend src/*.bend
	@mkdir -p build
	$(BEND) test/flow_view.bend -o build/flow-view
	./build/flow-view
	$(PYTHON) test/flow.py

# the flow's cost on the host: a lake draining through shafts, ms a tick
flow-bench: test/flow_bench.bend src/*.bend
	@mkdir -p build
	$(BEND) test/flow_bench.bend -o build/flow_bench
	./build/flow_bench

# the page, site/: the game as WebAssembly, a worker a core (Emscripten), its
# frame in WGSL for the browser's GPU, under a page of its own. Straight-line
# SIMD, which the compiler leaves off, takes 3 to 7% from the cores' frame
page: main.bend src/*.bend
	EMCC_CFLAGS=-fslp-vectorize $(BEND) main.bend --library -o site/bendcraft.wasm.js

# the page onto the gh-pages branch (a worktree under build/)
publish: page
	@test -d build/ghp || git worktree add build/ghp gh-pages
	cd build/ghp && git rm -rq --ignore-unmatch . && touch .nojekyll
	cp site/* build/ghp/
	cd build/ghp && git add -A && git commit -q -m "page: $$(git -C ../.. log --format=%s -1)" && git push -q origin gh-pages

# the page in headless Chrome: look, walk, break, place, save, come back, hide
page-test:
	@mkdir -p build
	node test/page.mjs site build/page-

.PHONY: mirror run full check test test-native bench limit profile sky clouds water page publish page-test

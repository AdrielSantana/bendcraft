#!/bin/zsh
# build.sh [EMITTED.c]: the port (build/port.metal), its programs (build/a.metal), the fast one (build/fast.metal), the
# harness, and Bend's own pixel (build/bend.metal) from the C it writes for test/limit.bend
cd "${0:h}/.."; mkdir -p build
python3 limit/port.py > build/port.metal || exit 1
cat limit/prelude.metal build/port.metal limit/kernels.metal > build/a.metal
at=$(grep -n '^// ---- the defs' build/port.metal | cut -d: -f1)
{ print '#define FAST'; cat limit/prelude.metal; head -n $at build/port.metal; cat limit/fast.metal; tail -n +$at build/port.metal; cat limit/fast_kernels.metal } > build/fast.metal
[[ build/hand -nt limit/hand.swift ]] || swiftc -O limit/hand.swift -o build/hand
[[ -z $1 ]] || cat $1 limit/bend_kernel.metal > build/bend.metal

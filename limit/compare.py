#!/usr/bin/env python3
"""compare.py PREFIX WxH [BASE [OUT]]: the port's pictures (PREFIX<view>.raw, words) against Bend's, a line a view: the
pixels that differ, by over 2 and over 8 levels, the worst and the mean; with OUT, OUT<view>.png: Bend's over the port's
over the difference x8. BASE<view>.png are Bend's, by default limit/shots' base ones. uv run --with numpy --with pillow"""
import os, sys
import numpy as np
from PIL import Image
pre, size = sys.argv[1:3]
w, h = map(int, size.split('x'))
shots = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', '..', 'shots')
base = sys.argv[3] if len(sys.argv) > 3 and sys.argv[3] != '-' else f'{shots}/base-{size}-'
for v in 'start meadow hill lake rainlake torch nightlake nightsky'.split():
    if not os.path.exists(pre + v + '.raw'): continue
    a = np.fromfile(pre + v + '.raw', np.uint32).reshape(h, w)
    a = np.dstack([a >> 16 & 255, a >> 8 & 255, a & 255]).astype(int)
    b = np.fromfile(base + v + '.raw', np.uint32).reshape(h, w) if os.path.exists(base + v + '.raw') else np.array(Image.open(base + v + '.png')).astype(int)
    if b.ndim == 2: b = np.dstack([b >> 16 & 255, b >> 8 & 255, b & 255]).astype(int)
    d = np.abs(a - b).max(2)
    print(f'{v:10} {100 * (d > 0).mean():6.2f}% differ, {(d > 2).sum():6d} ({100 * (d > 2).mean():.3f}%) by over 2 levels, {(d > 8).sum():5d} by over 8, worst {d.max()}, mean {d.mean():.3f}')
    if len(sys.argv) > 4:
        Image.fromarray(np.vstack([b, a, np.repeat(np.clip(d * 8, 0, 255)[..., None], 3, 2)]).astype(np.uint8)).save(sys.argv[4] + v + '.png')

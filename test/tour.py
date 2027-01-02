#!/usr/bin/env python3
"""The world's places, drawn or timed by test/tour.bend (Pillow, numpy).
    python3 test/tour.py SHEET [W H]    its places as PNGs and one sheet, build/SHEET/
    python3 test/tour.py time [W H]     ms a frame at each place of `limit`, the camera turning
    python3 test/tour.py profile [W H]  what each look costs at each place of `limit`
    python3 test/tour.py words SHEET    the words tour takes, for a program test/trace.py made
A sheet with looks turned off in it also says how many pixels each changes."""
import subprocess, sys
from pathlib import Path

MORNING, NOON, DUSK, NIGHT, RAIN, CLEAR, DRYING = 154747, 262144, 524288, 786432, 1203323, 3300475, 5400000
TORCH, LAMPS, POOL, YARD = 1, 2, 4, 8


def place(name, x=0, z=0, up=16, yaw=0, pitch=0, clock=MORNING, extra=0, off=0, more=0, y=None):
    """x and z from the start, up in tenths over the ground or y blocks over the floor, the angles in hundredths."""
    return [name, x + 4096, z + 4096, up if y is None else 10000 + round(y * 10), yaw % 628, pitch + 150, clock, extra, off, more]


SUN, AWAY, WEST = 93, 407, 471
LANDS = [place('mountain', -324, -913, 47, 400, -7, NOON), place('cliffs', -660, -738, 43, 560, -5, NOON),
         place('jungle', -156, -616, 43, 260, -5), place('badlands', -443, 300, 63, 480, -5, NOON),
         place('desert', -616, 404, 63, 160, -5, 500000), place('river', 254, -406, 103, 320, -15, 500000),
         place('forest', 14, 317, 53, 200, -3, NOON), place('taiga', 690, -167, 87, 40, -7), place('shore', -636, 544, 43, 560, -5)]
SHEETS = {
    'limit': [place('start'), place('west', yaw=WEST, pitch=-30), LANDS[3], LANDS[0], LANDS[2],
              place('cave', -2, -37, y=40.6, yaw=589, pitch=-8, extra=TORCH), place('sky', yaw=100, pitch=80), place('night', yaw=100, pitch=30, clock=NIGHT, extra=LAMPS + TORCH),
              place('rain', pitch=-30, clock=RAIN)],
    'lands': LANDS,
    'caves': [place('mouth', -639, -760, y=74.6, yaw=550, pitch=-8, clock=NOON), place('ledge', -167, -620, y=80.6, yaw=236, pitch=-8, clock=NOON),
              place('inlet', 642, -138, y=64.6, yaw=314, pitch=-8, clock=NOON), place('cove', -288, -874, y=67.6, yaw=589, pitch=-8, clock=NOON),
              place('hall', -2, -37, y=40.6, yaw=589, pitch=-8, extra=TORCH), place('dark', -2, -37, y=40.6, yaw=589, pitch=-8)],
    'blocks': [place('yard', y=112, pitch=-5, clock=NOON, extra=YARD), place('left', y=111.6, yaw=560, pitch=-12, clock=100000, extra=YARD),
               place('right', y=111.6, yaw=70, pitch=-12, clock=NOON, extra=YARD), place('torch', y=111.6, pitch=-15, clock=NIGHT, extra=YARD + TORCH)],
    'water': [place('lagoon', -156, -616, 43, 260, -25), place('lagoon-off', -156, -616, 43, 260, -25, more=134217728),
              place('river', 254, -406, 103, 320, -45), place('river-off', 254, -406, 103, 320, -45, off=1048576),
              place('pool', pitch=-60, extra=POOL), place('rain', 254, -406, 103, 320, -45, clock=RAIN)],
    'sky': [place('dawn', yaw=SUN, pitch=10, clock=0), place('morning', yaw=SUN, pitch=10),
            place('noon', yaw=SUN, pitch=110, clock=NOON), place('dusk', yaw=AWAY, pitch=10, clock=DUSK),
            place('night', yaw=SUN, pitch=110, clock=NIGHT), place('ground', pitch=-55)],
    'clouds': [place('morning', yaw=SUN, pitch=35), place('morning-off', yaw=SUN, pitch=35, off=128),
               place('clear', yaw=SUN, pitch=35, clock=CLEAR), place('overcast', yaw=SUN, pitch=35, clock=RAIN),
               place('sunset', yaw=AWAY, pitch=25, clock=510000), place('night', yaw=SUN, pitch=50, clock=NIGHT),
               place('ground', yaw=240, pitch=-60, clock=200000), place('ground-off', yaw=240, pitch=-60, clock=200000, off=256),
               place('wet', yaw=240, pitch=-25, clock=RAIN), place('wet-off', yaw=240, pitch=-25, clock=RAIN, off=1024),
               place('drying', yaw=240, pitch=-25, clock=DRYING)],
}


def words(sheet):
    return [str(w) for p in SHEETS[sheet] for w in p]


def run(w, h, *rest):
    return subprocess.run(['build/tour', '+RTS', '--gpu', '2GB', '-RTS', str(w), str(h), *rest], capture_output=True, text=True, check=True).stdout


def picture(path, w, h):
    import numpy as np
    side = 1
    while side < max(w, h):
        side *= 2
    a, left = np.zeros((side, side), np.uint32), [(0, 0, side)]
    for line in path.read_text().splitlines():
        x, y, s = left.pop()
        if line[0] == 'P':
            a[y:y + s, x:x + s] = int(line[2:])
        else:
            k = s // 2
            left += [(x + k, y + k, k), (x, y + k, k), (x + k, y, k), (x, y, k)]
    path.unlink()
    return np.stack([a >> 16 & 255, a >> 8 & 255, a & 255], -1)[:h, :w].astype(np.uint8)


def draw(sheet, w, h):
    import numpy as np
    from PIL import Image, ImageDraw
    to = Path('build') / sheet
    to.mkdir(parents=True, exist_ok=True)
    print(run(w, h, 'shots', f'{to}/', *words(sheet)), end='')
    names = [p[0] for p in SHEETS[sheet]]
    images = {n: picture(to / f'{n}.tree', w, h) for n in names}
    page = Image.new('RGB', (2 * w, (len(names) + 1) // 2 * h))
    for i, name in enumerate(names):
        image = Image.fromarray(images[name])
        image.save(to / f'{name}.png')
        ImageDraw.Draw(image).text((8, 5), name, fill='white')
        page.paste(image, (i % 2 * w, i // 2 * h))
        if name.endswith('-off'):
            moved = np.abs(images[name].astype(int) - images[name[:-4]]).max(-1)
            print(f'{name[:-4]}: {moved.max()} levels at most, {np.mean(moved > 3) * 100:.1f}% of the pixels')
    page.save(to / 'sheet.png')
    print(to / 'sheet.png')


def time(w, h):
    lines = [l.split() for l in run(w, h, 'time', '6', '16', *words('limit')).splitlines()]
    for _, name, _, us, *_ in lines:
        print(f'{name:10}{int(us) / 1000:7.2f} ms')
    print(f'{"mean":10}{sum(int(l[3]) for l in lines) / len(lines) / 1000:7.2f} ms at {w} x {h}')


if __name__ == '__main__':
    what, rest = sys.argv[1], sys.argv[2:]
    if what == 'words':
        print(*words(rest[0]))
    else:
        w, h = map(int, rest or (735, 462))
        if what == 'time':
            time(w, h)
        elif what == 'profile':
            print(run(w, h, 'profile', '_', *words('limit')), end='')
        else:
            draw(what, w, h)

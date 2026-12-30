#!/usr/bin/env python3
"""ab.py [-r ROUNDS] [-s 735x462,1470x924] [-v views] NAME...: Bend's builds and the port's programs timed in
alternated rounds, alone on the GPU. A NAME is `bend:BUILD` (limit/bin/BUILD) or a line of limit/programs.txt:
NAME METAL KERNELS [options]. A table a size: ms a frame on the wall by view, the median of the rounds, and for the
port the GPU's own ms in brackets."""
import argparse, os, re, statistics as st, subprocess, sys
L = os.path.dirname(os.path.abspath(__file__)); H = os.path.dirname(L); W = os.path.dirname(os.path.dirname(H))
a = argparse.ArgumentParser(); a.add_argument('-r', type=int, default=4); a.add_argument('-s', default='735x462'); a.add_argument('-v', default='')
a.add_argument('--inner', action='store_true'); a.add_argument('names', nargs='+'); o = a.parse_args()
if not o.inner:
    sys.exit(subprocess.run([sys.executable, W + '/tools/lock.py', 'gpu', '900', sys.executable, os.path.abspath(__file__), '--inner', *sys.argv[1:]]).returncode)
prog = {l.split()[0]: l.split()[1:] for l in open(L + '/programs.txt') if l.strip() and l[0] != '#'}
T = {}
for r in range(o.r):
    for n in (o.names if r % 2 == 0 else o.names[::-1]):
        for s in o.s.split(','):
            w, h = s.split('x'); big = int(w) > 1000; skip, count = ('3', '6') if big else ('6', '16')
            if n.startswith('bend:'):
                cmd = [f'{W}/bin/{n[5:]}', '+RTS', '--gpu', '2GB', '-RTS', 'time', w, h, skip, count]
            else:
                p = prog[n]
                cmd = [H + '/build/hand', 'time', f'{H}/build/{p[0]}', p[1], H + '/build/in', w, h, skip, count, *p[2:]] + (['--views', o.v] if o.v else [])
            q = subprocess.run(cmd, capture_output=True, text=True, timeout=120)
            rows = re.findall(r'view (\w+) us (\d+)(?: gpu (\d+))? hash (\d+)', q.stdout)
            if not rows: sys.exit(f'{n} at {s}: {q.stdout[-400:]} {q.stderr[-1000:]}')
            for v, us, g, x in rows: T.setdefault((s, v), {}).setdefault(n, []).append((int(us) / 1000, int(g or 0) / 1000))
k = max(16, *(len(n) + 1 for n in o.names))
print(f'ms a frame, median of {o.r} rounds; load {os.getloadavg()[0]:.1f}')
for s in o.s.split(','):
    print(s.ljust(12), *[n.rjust(k) for n in o.names]); mean = {n: [] for n in o.names}
    for (q, v), t in T.items():
        if q != s or (o.v and v not in o.v.split(',')): continue
        line = [v.ljust(12)]
        for n in o.names:
            x, g = st.median(e[0] for e in t[n]), st.median(e[1] for e in t[n]); mean[n].append((x, g))
            line.append((f'{x:.2f}' + (f' [{g:.2f}]' if g else '')).rjust(k))
        print(*line)
    print('mean'.ljust(12), *[(f'{st.mean(m[0] for m in mean[n]):.2f}' + (f' [{st.mean(m[1] for m in mean[n]):.2f}]' if mean[n][0][1] else '')).rjust(k) for n in o.names])

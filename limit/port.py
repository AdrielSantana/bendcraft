#!/usr/bin/env python3
"""port.py [SRC] > port.metal: the frame of src/*.bend, function by function, as Metal functions of the same names
(render.shade_px is render_shade_px). Only what the pixel, a corner's shafts and the image's tile reach is written. Bend
threads the world's array through every def and hands it back; here it is a pointer, W, given first, and a pair of the
array and a value is the value. CTX is a place for what the fast port hands to every def (prelude.metal), nothing in the
faithful one. A def that calls itself is a loop on its fuel. Nothing else changes: the same reads in the same order, the
same strict picks, the same fixed steps."""
import os, re, sys

ROOTS = [('screen', 'dry'), ('screen', 'wet'), ('screen', 'corner'), ('screen', 'corners'), ('screen', 'pixels'), ('util', 'four'), ('screen', 'lit'),
         ('render', 'drops_about'), ('render', 'aim'), ('shafts', 'haze'), ('shafts', 'on')]
SRC = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'src')
RESERVED = set('''half thread device constant kernel fragment vertex texture sampler in out bool int uint float char short long
signed unsigned void if else for while do switch case default break continue return struct class union enum typedef using
namespace template typename const static auto register volatile this new delete true false operator public private
near far level gradient min max clamp mix sign fract floor sqrt log2 exp sin cos select any all not and or xor W ray ramp'''.split())

# the defs Bend's own compiler keeps as calls in the game's program
FAR = {('render', 'dda'), ('render', 'far'), ('grass', 'walk')}

# ---- lines ----

def logical_lines(text):
    out, cur, depth, indent = [], '', 0, 0
    for raw in text.split('\n'):
        line = re.sub(r'(^|\s)#.*$', '', raw).rstrip()
        if not line.strip():
            continue
        s = line.strip()
        if cur and (depth > 0 or re.search(r'(&&|\|\|)$', cur) or re.match(r'(&&|\|\||\+\+|[*/%+-]|\.[&|^]\.) ', s)):
            cur += ' ' + s
        else:
            if cur:
                out.append((indent, cur))
            cur, indent = s, len(line) - len(line.lstrip())
        depth = sum(cur.count(c) for c in '([{') - sum(cur.count(c) for c in ')]}')
    if cur:
        out.append((indent, cur))
    return out

# ---- expressions ----

TOKEN = re.compile(r'\s*(?:(\d+\.\d+)|(\d+)n\b|(\d+)|([A-Za-z_]\w*(?:\.[A-Za-z_]\w*)*)|(\.&\.|\.\|\.|\.\^\.|&&|\|\||<=|>=|[-+*/%<>(){},:~!&]))')

def tokens(s):
    out, i = [], 0
    while i < len(s):
        m = TOKEN.match(s, i)
        if not m:
            if not s[i:].strip():
                break
            raise SyntaxError(s[i:i + 60])
        out.append(('flt', m[1]) if m[1] else ('nat', m[2]) if m[2] else ('int', m[3]) if m[3] else ('id', m[4]) if m[4] else ('op', m[5]))
        i = m.end()
    return out

LEVELS = [['||'], ['&&'], ['<', '<=', '>', '>='], ['.&.', '.|.', '.^.'], ['+', '-'], ['*', '/', '%']]

class Parser:
    def __init__(self, s):
        self.t, self.i, self.s = tokens(s), 0, s

    def peek(self, k=0):
        return self.t[self.i + k] if self.i + k < len(self.t) else ('end', '')

    def take(self, v=None):
        t = self.peek()
        if v is not None and t[1] != v:
            raise SyntaxError(f'{v} wanted, {t} met in {self.s[:120]}')
        self.i += 1
        return t

    def infix(self, k=0):
        if k == len(LEVELS):
            return self.prim()
        a = self.infix(k + 1)
        while self.peek()[0] == 'op' and self.peek()[1] in LEVELS[k]:
            o = self.take()[1]
            a = ('bin', o, a, self.infix(k + 1))
        return a

    def args(self, close):
        out = []
        while self.peek()[1] != close:
            if self.peek() == ('op', '~'):
                self.take()
            if out == [] and self.is_type():
                out.append(('type', self.type(',')))
            else:
                self.i += self.peek() == ('op', '+')
                out.append(self.infix())
            if self.peek()[1] == ',':
                self.take()
        self.take(close)
        return out

    def is_type(self):
        return self.peek()[1] in ('U32', 'F32', 'Bool', 'Nat', 'Array') and self.peek(1)[1] in (',', '<', '&')

    def type(self, *stop):
        out, depth = '', 0
        while self.peek()[0] != 'end' and not (depth == 0 and self.peek()[1] in stop):
            v = self.take()[1]
            depth += (v == '<') - (v == '>')
            out += v
        return out

    def prim(self):
        kind, v = self.take()
        if kind in ('flt', 'int', 'nat'):
            return (kind, v)
        if kind == 'id':
            if self.peek()[1] == '(':
                self.take()
                return ('call', v, self.args(')'))
            if self.peek()[1] == '{':
                self.take()
                return ('make', v, self.args('}'))
            return ('var', v)
        if v == '(':
            a = self.infix()
            if self.peek()[1] == ',':
                self.take()
                b = self.infix()
                self.take(')')
                return ('pair', a, b)
            t = None
            if self.peek()[1] == ':':
                self.take()
                t = self.type(')')
            self.take(')')
            return ('par', a, t)
        if v == '{':
            a = self.infix()
            self.take(':')
            self.type('}')
            self.take('}')
            return a
        raise SyntaxError(f'{kind} {v} in {self.s[:120]}')

def expr(s):
    p = Parser(s)
    e = p.infix()
    if p.peek()[0] != 'end':
        raise SyntaxError(f'left over at {p.peek()} in {s[:160]}')
    return e

# ---- modules ----

class Def:
    pass

def split_top(s):
    out, depth, cur = [], 0, ''
    for c in s:
        depth += (c in '(<{') - (c in ')>}')
        if c == ',' and depth == 0:
            out.append(cur)
            cur = ''
        else:
            cur += c
    return [x.strip() for x in out + [cur] if x.strip()]

def parse_module(name):
    lines, mod = logical_lines(open(os.path.join(SRC, name + '.bend')).read()), {'imports': {}, 'defs': {}, 'types': {}, 'ctors': {}}
    i = 0
    while i < len(lines):
        ind, s = lines[i]
        i += 1
        m = re.match(r'import \./(\w+)\.bend as (\w+)', s)
        if m:
            mod['imports'][m[2]] = m[1]
            continue
        m = re.match(r'type (\w+) is Data:$', s)
        if m:
            c = re.match(r'(\w+)\{(.*)\}$', lines[i][1])
            fields = [tuple(x.strip() for x in f.split(':')) for f in split_top(c[2])]
            mod['types'][m[1]] = fields
            mod['ctors'][c[1]] = m[1]
            i += 1
            continue
        m = re.match(r'def (\w+)\(', s)
        body = []
        while i < len(lines) and lines[i][0] > ind:
            body.append(lines[i])
            i += 1
        if not m:
            continue
        depth, j = 1, m.end()
        while depth:
            depth += (s[j] == '(') - (s[j] == ')')
            j += 1
        r = re.match(r'\s*->\s*(.*?):(\s.*|)$', s[j:])
        d = Def()
        d.mod, d.name, d.ret = name, m[1], r[1].strip()
        if r[2].strip():
            body = [(ind + 2, r[2].strip())]
        d.params = []
        for p in split_top(s[m.end():j - 1]):
            n, t = p.split(':', 1)
            d.params.append((n.strip().lstrip('+~'), t.strip(), n.strip().startswith('~')))
        d.body = body
        mod['defs'][m[1]] = d
    return mod

MODS = {}

def mod_of(name):
    if name not in MODS:
        MODS[name] = parse_module(name)
    return MODS[name]

# ---- Metal ----

BASE = {'F32.max': 'fmax_', 'F32.min': 'fmin_', 'F32.clamp': 'fclamp_', 'F32.floor': 'floor', 'F32.sqrt': 'SQRT', 'F32.sin': 'fast::sin',
        'F32.cos': 'fast::cos', 'F32.exp': 'EXP', 'F32.log2': 'LOG2', 'F32.to_u32': 'to_u32', 'F32.to_nat': 'to_u32', 'U32.to_f32': 'float',
        'U32.max': 'max', 'U32.min': 'min', 'U32.to_nat': 'uint', 'Bool.not': '!', 'U32.not': '~', 'U32.shln': 'shln', 'U32.shrn': 'shrn', 'U32.log2': 'log2_', 'F32.log': 'LOG', 'F32.from_nat': 'float', 'U32.from_nat': 'uint'}
INFIX = {'U32.is_eq': '==', 'F32.is_eq': '==', 'U32.xor': '^'}
OPS = {'.&.': '&', '.|.': '|', '.^.': '^'}
SCALAR = {'U32': 'uint', 'F32': 'float', 'Bool': 'bool', 'Nat': 'uint'}

def is_array(t):
    return re.sub(r'\s', '', t) == 'Array<U32>'

def value_of(t):
    t = re.sub(r'\s', '', t)
    return t[len('Array<U32>&'):] if t.startswith('Array<U32>&') else t

def resolve(mod, name):
    if '.' in name:
        a, b = name.split('.', 1)
        return mod_of(mod)['imports'][a], b
    return mod, name

def ctype(mod, t):
    t = value_of(t)
    if t in SCALAR:
        return SCALAR[t]
    m, n = resolve(mod, t)
    need_type(m, n)
    return f'{m}_{n}'

TYPES, HEADS, DEFS, DONE = [], [], [], set()

def need_type(m, n):
    if ('t', m, n) in DONE:
        return
    DONE.add(('t', m, n))
    fields = mod_of(m)['types'][n]
    TYPES.append(f'struct {m}_{n} {{ ' + ' '.join(f'{ctype(m, t)} {f}_;' for f, t in fields) + ' };')

def takes_world(d):
    return 'Array<' in d.ret or any('Array<' in t for _, t, _ in d.params)

class Emit:
    def __init__(self, d):
        self.d, self.env, self.used, self.out = d, {}, set(), []
        self.loop = False

    def fresh(self, n):
        base = n + '_' if n in RESERVED else n
        c, k = base, 1
        while c in self.used:
            c, k = f'{base}_{k}', k + 1
        self.used.add(c)
        self.env[n] = c
        return c

    def x(self, e, t=None):
        k = e[0]
        if k == 'flt':
            return e[1] + 'f'
        if k in ('int', 'nat'):
            return e[1] + 'u'
        if k == 'var':
            if e[1] not in self.env:
                raise NameError(f'{self.d.mod}.{self.d.name}: {e[1]}')
            return self.env[e[1]]
        if k == 'par':
            return '(' + self.x(e[1], e[2] or t) + ')'
        if k == 'pair':
            if e[1][0] == 'call' and e[1][1] == 'Array.set':
                return f'(WRITE({self.x(e[1][2][2])}, {self.x(e[1][2][3])}), {self.x(e[2], t)})'
            assert e[1][0] == 'var' and self.env[e[1][1]] == 'W', e
            return self.x(e[2], t)
        if k == 'bin':
            o, a, b = e[1:]
            if o in ('&&', '||'):
                return f'{self.x(a)} {o} {self.x(b)}' if o == '&&' else f'({self.x(a)} {o} {self.x(b)})'
            assert t in ('U32', 'F32'), (self.d.name, e)
            if o in '/%' and t == 'U32':
                return f'{"DIV" if o == "/" else "MOD"}({self.x(a, t)}, {self.x(b, t)})'
            return f'({self.x(a, t)} {OPS.get(o, o)} {self.x(b, t)})'
        if k == 'make':
            if e[1] in ('True', 'False'):
                return e[1].lower()
            m, n = resolve(self.d.mod, e[1])
            ty = mod_of(m)['ctors'][n]
            need_type(m, ty)
            return f'{m}_{ty}{{' + ', '.join(self.x(a) for a in e[2]) + '}'
        if k == 'call':
            return self.call(e[1], e[2])
        raise NotImplementedError(e)

    def call(self, f, args):
        if f == 'Bool.pick':
            return f'PICK({self.x(args[1])}, {self.x(args[2])}, {self.x(args[3])})'
        if f == 'Array.get':
            return f'READ({self.x(args[2])})'
        if f in ('U32.shl', 'U32.shr'):
            return f'({self.x(args[0])} {"<<" if f == "U32.shl" else ">>"} 1u)'
        if f in INFIX:
            return f'({self.x(args[0])} {INFIX[f]} {self.x(args[1])})'
        if f in BASE:
            return f'{BASE[f]}(' + ', '.join(self.x(a) for a in args) + ')'
        m, n = resolve(self.d.mod, f)
        d = mod_of(m)['defs'][n]
        need_def(d)
        targs = [self.x(a) for a, p in zip(args, d.params) if p[2]]
        vals = ['W'] * takes_world(d) + [self.x(a) for a, p in zip(args, d.params) if not p[2] and not is_array(p[1])]
        assert len(args) == len(d.params), (self.d.name, f)
        return f'{m}_{n}' + (f'<{", ".join(targs)}>' if targs else '') + (f'(CTX {", ".join(vals)})' if vals else '(CTX0)')

    def put(self, ind, s):
        self.out.append('  ' * ind + s)

    def block(self, lines, ind):
        """the statements of one body, ending in a value or a match"""
        env = dict(self.env)
        i = 0
        while i < len(lines):
            depth, s = lines[i]
            m = re.match(r'match (\w+):$', s)
            if m:
                self.match(m[1], lines[i + 1:], ind)
                break
            m = re.match(r'(\+?\w+|\([^=]*?\)|[\w.]+\{[^=]*?\})\s+= (.*)$', s)
            if m:
                self.bind(m[1], expr(m[2]), ind)
                i += 1
                continue
            assert i == len(lines) - 1, (self.d.name, s, lines[i + 1:])
            self.value(expr(s), ind)
            i += 1
        self.env = env

    def bind(self, pat, e, ind):
        v = None if is_world(self, e) else self.x(e)
        if pat[0] == '(':
            a, b = [p.strip().lstrip('+') for p in pat[1:-1].split(',')]
            self.env[a] = 'W'
            self.put(ind, f'const auto {self.fresh(b)} = {v};')
        elif '{' in pat:
            c, names = pat[:-1].split('{')
            m, n = resolve(self.d.mod, c)
            fields = mod_of(m)['types'][mod_of(m)['ctors'][n]]
            if not re.match(r'\w+$', v):
                t = self.fresh('v')
                self.put(ind, f'const auto {t} = {v};')
                v = t
            for x, (f, _) in zip([p.strip().lstrip('+') for p in names.split(',')], fields):
                self.put(ind, f'const auto {self.fresh(x)} = {v}.{f}_;')
        else:
            self.put(ind, f'const auto {self.fresh(pat.lstrip("+"))} = {v};')

    def match(self, name, lines, ind):
        cases, depth = [], lines[0][0]
        for d, s in lines:
            if d == depth:
                p, rest = re.match(r'case ([^:]+):\s*(.*)$', s).groups()
                cases.append((p.strip(), [(d + 2, rest)] if rest else []))
            else:
                cases[-1][1].append((d, s))
        v = self.env[name]
        if re.match(r'\d+n$', cases[0][0]):
            assert cases[0][0] == '0n' and len(cases) == 2, cases
            f = re.match(r'1n\+(\w+)$', cases[1][0])[1]
            self.put(ind, f'if ({v} == 0u) {{')
            self.block(cases[0][1], ind + 1)
            self.put(ind, '}')
            env = dict(self.env)
            self.put(ind, f'const uint {self.fresh(f)} = {v} - 1u;')
            self.block(cases[1][1], ind)
            self.env = env
            return
        assert {c[0] for c in cases} == {'True{}', 'False{}'}, (self.d.name, cases)
        self.put(ind, f'if ({v if cases[0][0] == "True{}" else "!" + v}) {{')
        self.block(cases[0][1], ind + 1)
        self.put(ind, '} else {')
        self.block(cases[1][1], ind + 1)
        self.put(ind, '}')

    def value(self, e, ind):
        if e[0] == 'call' and e[1] == self.d.name and e[1] in mod_of(self.d.mod)['defs']:
            sets = []
            for a, (p, t, tmpl) in zip(e[2], self.d.params):
                if tmpl or is_array(t):
                    continue
                v, c = self.x(a), self.top[p]
                if v != c:
                    n = self.fresh('n_' + p)
                    self.put(ind, f'const auto {n} = {v};')
                    sets.append(f'{c} = {n};')
            self.put(ind, ' '.join(sets) + ' continue;')
            return
        self.put(ind, f'return {self.x(e)};')

    def run(self):
        d = self.d
        loop = any(re.search(r'(?<![\w.])' + d.name + r'\(', s) for _, s in d.body)
        tm = [f'bool {self.fresh(p)}' for p, t, tmpl in d.params if tmpl]
        ps = ['RING W'] * takes_world(d)
        for p, t, tmpl in d.params:
            if is_array(t):
                self.env[p] = 'W'
            elif not tmpl:
                ps.append(f'{ctype(d.mod, t)} {self.fresh(p)}')
        self.top = dict(self.env)
        head = (f'template<{", ".join(tm)}> ' if tm else '') + f'{"FAR" if (d.mod, d.name) in FAR else "NEAR"} {ctype(d.mod, d.ret)} {d.mod}_{d.name}(' + (f'CTXD {", ".join(ps)})' if ps else 'CTXD0)')
        HEADS.append(head + ';')
        self.put(0, f'#ifndef OWN_{d.mod}_{d.name}')
        self.put(0, head + ' {')
        if loop:
            self.put(1, 'for (;;) {')
        self.block(d.body, 2 if loop else 1)
        if loop:
            self.put(1, '}')
        self.put(0, '}')
        self.put(0, '#endif')
        return '\n'.join(self.out)

def is_world(em, e):
    return e[0] == 'var' and em.env.get(e[1]) == 'W'

def need_def(d):
    if (d.mod, d.name) in DONE:
        return
    DONE.add((d.mod, d.name))
    DEFS.append(Emit(d).run())

if __name__ == '__main__':
    for m, n in ROOTS:
        need_def(mod_of(m)['defs'][n])
    need_type('render', 'Cam')
    print('// Written by limit/port.py from src/*.bend: do not edit.\n')
    print('\n'.join(TYPES) + '\n')
    print('\n'.join(HEADS) + '\n')
    print('// ---- the defs: one is left out where OWN_<name> says another file writes it\n')
    print('\n\n'.join(DEFS))

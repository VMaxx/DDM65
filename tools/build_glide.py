"""The pictures on the way from square to square (src\\glide.asm): tables made in advance.

A step or a quarter turn takes 12 ticks. After k of them the party's eyes are k/12 of the way; there
are only 33 such places, so where their rays go and where monsters stand is worked out here. A
step back is one forward, seen from the old square, with the places in reverse; the same with
steps and turns to the left and those to the right.
Places are in the base frame: r squares to the right and f ahead of the base square, turned
to the right by an angle. A square's key is (f + 7) * 16 + r + 8.

Each place has two banks of attic RAM (from megabyte $83 on, 8 places a megabyte), laid out like the
first two of megabyte $80 for the still picture:
  even  its floors with a pit, a plate, ... on every square        odd  $0000 floor and ceiling, $8000 rays
glide_init fills them when the game starts, so that the disk need not hold them. It works from
gen\\glide.bin, which goes to megabyte $82 behind the big textures:
  $80000 floor textures   $b0000 for each place LINES and LISTS
  $bb000 the pits' walls   $c0000 rays and what is seen in the pits, not for places that are another one's mirror image
Writes gen\\glide.asm too, the tables that say where.
"""
import math
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_cast as bc                                                             # noqa: E402

N = 12                                                          # ticks of a move (STEP_TIME)
EPS = 1e-4                                                      # (not exactly between two squares)
PLACES = ([(0, -(N - k) / N + EPS, 0) for k in range(1, N)]     # a step forward to the base square
          + [(-(N - k) / N + EPS, 0, 0) for k in range(1, N)]   # one to the right, to the base square
          + [(0, 0, 90 * k / N + EPS) for k in range(1, N)])    # a turn to the right
# the place whose mirror image each one is, or itself
MIRROR = [p if p < N - 1 or p % (N - 1) < N // 2 else p // (N - 1) * (N - 1) + N - 2 - p % (N - 1) for p in range(3 * (N - 1))]
MAXD = 3                                                        # the light reaches so far (`light`)
# half heights of walls: they can be nearer than when standing, and the bright ones (from the big textures) smaller
HALF = bc.HALF + list(range(bc.HALF[-1] + 1, 125)) + list(range(12, bc.FULL[0]))
TEX, LISTS, WALLS, RAYS = 0x80000, 0xb0000, 0xbb000, 0xc0000    # in megabyte $82
LIST = 0x500                                                    # a place's LINES ($300) and LISTS
ZPIC = (.65, 1, 2, 3)                                           # how far away a picture of each size is
COLS = np.arange(192)


def camera(p):
    r0, f0, deg = PLACES[p]
    return r0, f0, deg, math.sin(math.radians(deg)), math.cos(math.radians(deg))


def rays(p, ids):
    """the 192 rays: triples as in build_cast.rays. ids: {square: number}"""
    r0, f0, deg, s, c = camera(p)

    def dist(f, r):
        return math.floor((f - f0) * c + (r - r0) * s + .5)
    out = []
    for col in COLS:
        a = (col + .5 - 96) / 64
        dr, df = s + a * c, c - a * s                           # one ahead: so much to the right and forward
        r, f, ray, own = math.floor(r0 + .5), math.floor(f0 + .5), [], True
        nr = (r + math.copysign(.5, dr) - r0) / dr if abs(dr) > 1e-9 else 1e9
        nf = (f + math.copysign(.5, df) - f0) / df if abs(df) > 1e-9 else 1e9
        while True:
            side = nr < nf
            z = nr if side else nf
            if own and z > .5:                                  # what is on the floor under the party
                ray.append(['own', HALF.index(64), 0])
            own = False
            if side:
                r += 1 if dr > 0 else -1
                nr += 1 / abs(dr)
                u = f0 + z * df
                u = .5 - u if dr > 0 else u + .5                # u runs to the right on every face
            else:
                f += 1 if df > 0 else -1
                nf += 1 / abs(df)
                u = r0 + z * dr
                u = u + .5 if df > 0 else .5 - u
            u = int(u % 1 * 64)
            n = min(max(HALF), max(5, int(round(32 / z))))
            sh = min(5, int(bc.band(z)) + (side if deg < 45 else not side))       # sides are darker
            if sh < 2:
                q, x = HALF.index(n, bc.NMIP + 1), u + 64 * sh
            elif n <= 21:
                q, x = HALF.index(n), u // 2 + 32 * (sh - 2)
            else:
                q, x = HALF.index(n), u + 64
            if dist(f, r) > MAXD:
                ray.append(['end', q, 0])
                break
            ray.append([ids.setdefault((f, r), len(ids)), q, x])
        out.append(ray)
    return out


def pack_rays(rs, n):
    """192 numbers of bytes, then the rays, less the bytes of the ray before: that packs well"""
    num = {'own': n, 'end': n + 1}
    data = [num.get(v, v) for r in rs for t in r for v in t]
    assert 384 + len(data) <= 0x1f00
    out, at = bytearray(3 * len(r) for r in rs), 0
    for k, r in enumerate(rs):
        prev = 3 * len(rs[k - 1]) if k else 0
        out += bytes((data[at + j] - (data[at + j - prev] if k else 0)) & 255 for j in range(3 * len(r)))
        at += 3 * len(r)
    return bytes(out)


def flip(rs):
    """the rays of a mirror image: glide_init does the same"""
    return [[[i, q, x if i in ('own', 'end') else x ^ (63 if q > bc.NMIP else 31)] for i, q, x in r] for r in rs[::-1]]


def flip_square(p, f, r):
    return (f, -r - 1) if p < 2 * (N - 1) else (r, f)


def key(f, r):
    assert -7 <= f < 9 and -8 <= r < 8, (f, r)
    return (f + 7) * 16 + r + 8


def stand(p):
    """where monsters and items can stand, far to near, by the same rule as when standing still"""
    r0, f0, deg, s, c = camera(p)
    if deg:
        can = {(f, r) for f in (1, 2, 3) for r in (-1, 0, 1)} | {(f, r) for r in (1, 2, 3) for f in (-1, 0, 1)} | {(0, 0)}
    elif r0:
        can = {(f, r) for f in (1, 2, 3) for r in (-2, -1, 0, 1)} | {(0, 0), (0, -1)}
    else:
        can = {(f, r) for f in (0, 1, 2, 3) for r in (-1, 0, 1)} | {(-1, 0)}
    out = []
    for f, r in can:
        z = (f - f0) * c + (r - r0) * s
        x = (r - r0) * c - (f - f0) * s
        own = (f, r) == (0, 0) and (deg or r0 or z < 1) or (f, r) == (0, -1) and r0
        if deg and own:                                         # what the party stands on turns with it
            x = z = 0
        if own:                                                 # that is shown a little ahead
            z = .65 + .35 * z
        if z < .42 or abs(x / z) > 2.2 or z < .65 and own:
            continue
        k = min(range(0 if own else 1, 4), key=lambda k: abs(math.log(z / ZPIC[k])))      # (monsters have no size 0)
        step = z / ZPIC[k]                                      # texels a line, and lines a texel
        out.append((-z, key(f, r), max(0, math.floor((f - f0) * c + (r - r0) * s + .5)), int(round(96 + 64 * x / z)),
                    int(round(64 + 32 / z)), min(64, int(round(32 / z))), k, int(round(step * 256)), int(round(256 / step))))
    b = bytearray()
    for _, k, d, x, y, lim, size, st, sc in sorted(out):
        b += bytes([k, d, x & 255, x >> 8 & 255, y, lim, size, st & 255, st >> 8, sc & 255, sc >> 8])
    return bytes(b) + b'\xff'


def lines(p):
    """for the 64 lines of the floor from the horizon down: where in the textures it starts, the way to the
    next column, texture size and shade"""
    r0, f0, deg, s, c = camera(p)
    z = 32 / (np.arange(64) + .5)
    r, f = r0 + z * (s - 95.5 / 64 * c), f0 + z * (c + 95.5 / 64 * s)
    dr, df = z * c / 64, -z * s / 64
    if deg > 45:                                                # (the right way up for who looks at it)
        r, f, dr, df = -f, r, -df, dr
    level = np.clip(np.rint(np.log2(np.maximum(1, z * 1.6))), 0, 5).astype(int)
    size = 64 >> level
    u, v = (r + .5) * 64, -(f + .5) * size
    du, dv = dr * 64, -df * size
    first = 128 - (128 >> level)                                # page of that size
    out = b''
    for w in (u, du, v, dv):
        w = np.rint(w * 256).astype(int)
        out += (w & 255).astype(np.uint8).tobytes() + (w >> 8 & 255).astype(np.uint8).tobytes()
    out += first.astype(np.uint8).tobytes() + (size - 1).astype(np.uint8).tobytes()
    return out + (np.minimum(bc.band(z), 6)).astype(np.uint8).tobytes()


def textures(flat):
    """ceiling, floor, pit, plate, teleporters: 32K each. A page a row, 4 times the texture side by side; its sizes one after
    another: 64 pages, 32, ... Values: 0-31 colour (0: none), 32 + colour: glows"""
    out = []
    for n in ('ceiling', 'floor', 'pit', 'plate', 'teleporter', 'teleporter2'):
        p, on = flat[n if n != 'pit' else 'floor']
        plain = np.isin(p.r, ('floor', 'wall'))
        val = p.v if n in ('ceiling', 'floor', 'pit') else np.where(plain, p.v, 0)
        glow = np.zeros((64, 64), bool) if n in ('ceiling', 'floor', 'pit') else on & ~plain
        col = p.colours(64)
        if n == 'pit':                                          # its rim: the walls come later
            d = np.maximum(*np.meshgrid(*[abs(np.arange(64) - 31.5) / 64] * 2))
            val = np.where(d < PIT + RIM, .82, val)
        t = bytearray()
        for level in range(6):
            m = 1 << level
            k = 64 // m
            v = val.reshape(k, m, k, m).mean((1, 3))
            base, count = bc.RAMPS['floor']
            pic = base + np.clip((v * count).astype(int), 0, count - 1)
            for y, x in np.ndindex(k, k):
                g = glow[y * m:y * m + m, x * m:x * m + m]
                if g.mean() >= .5:
                    c = np.bincount(col[y * m:y * m + m, x * m:x * m + m][g]).argmax()
                    pic[y, x] = 32 + c if c < 32 else 0
            t += np.tile(pic.repeat(m, 1), (1, 4)).astype(np.uint8).tobytes()
        out.append(bytes(t) + bytes(0x8000 - len(t)))
    return out


def shades(perm):
    """7 x 64: a texture's value -> palette entry, by distance"""
    t = np.zeros((7, 64), int)
    for s in range(6):
        for c in range(1, 32):
            t[s, c] = perm[bc.ENTRY[s][c]]
        for c in range(32):
            t[s, 32 + c] = perm[bc.ENTRY[max(0, s - 1)][c]]
    return t.ravel()


PIT, RIM = .37, .05                                             # as in build_cast.flat_pictures


def pit_walls(perm):
    """what the walls of a pit look like: 12 sorts (distance * 2, + 1: seen from the side), 16 columns of 64 bytes each"""
    d, along = np.meshgrid((np.arange(64) + .5) / 64, (np.arange(16) + .5) / 64, indexing='xy')
    brick = np.where((d * 8 % 1 < .14) | ((along * 4 + np.floor(d * 8) * .5) % 1 < .07), .1, 1.0)
    base, count = bc.RAMPS['floor']
    out = b''
    for sort in range(12):
        val = np.clip(.62 - d * 1.1, 0, 1) * brick * (.7 if sort & 1 else 1)
        out += perm[bc.ENTRY[sort >> 1, base + np.clip((val * count).astype(int), 0, count - 1)]].astype(np.uint8).tobytes()
    return out


def pits(p):
    """the walls in the pits, column by column: column, line, lines, sort * 16 + texture column, texels a line * 256,
    each less the one before"""
    r0, f0, deg, s, c = camera(p)
    found = {}
    for col in COLS:
        a = (col + .5 - 96) / 64
        dr, df = s + a * c, c - a * s
        seen = {(math.floor(r0 + z * dr + .5), math.floor(f0 + z * df + .5)) for z in np.arange(.5, 4, .02)}
        for r, f in seen:
            z0, z1, side = .5, 4., False
            for o, d, m, lateral in ((r0, dr, r, True), (f0, df, f, False)):
                if abs(d) < 1e-9:
                    z1 = z1 if abs(o - m) < PIT else 0
                    continue
                t = sorted(((m - PIT - o) / d, (m + PIT - o) / d))
                z0 = max(z0, t[0])
                if t[1] < z1:
                    z1, side = t[1], lateral
            if z1 <= z0:
                continue
            j0, j1 = math.ceil(32 / z1 - .5), min(64, math.ceil(32 / z0 - .5))
            if j1 <= j0:
                continue
            u = (f0 + z1 * df - f if side else r0 + z1 * dr - r) * 64
            sort = min(5, int(bc.band(64 / (j0 + j1)))) * 2 + (side if deg < 45 else not side)
            step = int(round(z1 * 256))
            found.setdefault((f, r), []).append(bytes([col, j0, j1 - j0, sort * 16 + int(u % 16), step & 255, step >> 8]))
    d = b''.join(b''.join(v) for v in found.values()) + b'\xff'
    return bytes((v - (d[k - 6] if k >= 6 else 0)) & 255 for k, v in enumerate(d))


def build(flat, perm, tab, tab3, asm):
    """-> the data for $8280000"""
    out = bytearray()

    def at(a, d):
        assert len(out) <= a - TEX, hex(a)
        out.extend(bytes(a - TEX - len(out)) + d)
    for k, t in enumerate(textures(flat)):
        at(TEX + k * 0x8000, t)
    packed, squares, things, biggest = {}, 0, 0, 0
    for p in range(len(PLACES)):
        ids, q = {}, MIRROR[p]
        r = rays(p, ids)
        if q == p:
            packed[p] = pack_rays(r, len(ids)), pits(p)
            biggest = max(biggest, 384 + sum(packed[p][0][:192]))
        else:                                                   # is it really its mirror image?
            other = {}
            got = flip(rays(q, other))
            other = {flip_square(p, *k): v for k, v in other.items()}
            here, there = ({v: k for k, v in i.items()} for i in (ids, other))
            same = np.mean([[there.get(t[0], t[0]) for t in g] == [here.get(t[0], t[0]) for t in w] for g, w in zip(got, r)])
            assert same > .97 and len(set(other) ^ set(ids)) < 2, (p, same)
            ids = other
        r0, f0, deg, s, c = camera(p)
        squares, st = max(squares, len(ids)), stand(p)
        assert len(ids) < 62
        things = max(things, len(st))
        assert len(st) <= LIST - 0x380 - 1
        d = [max(0, math.floor((f - f0) * c + (r - r0) * s + .5)) for f, r in ids]
        own = key(math.floor(f0 + .5), math.floor(r0 + .5))
        at(LISTS + p * LIST, lines(p).ljust(0x300, b'\0') + bytes([len(ids), own] + [key(*k) for k in ids]).ljust(64, b'\0')
           + bytes(d).ljust(64, b'\0') + st)
    at(WALLS, pit_walls(perm))
    assert len(out) <= RAYS - TEX
    out.extend(bytes(RAYS - TEX - len(out)))
    where = [{}, {}]
    for k in range(2):
        for p, d in packed.items():
            if (len(out) & 0xffff) + len(d[k]) > 0x10000:       # (none crosses a 64K border)
                out.extend(bytes(-len(out) & 0xffff))
            where[k][p] = TEX + len(out)
            out.extend(d[k])
    assert TEX + len(out) <= 0x100000
    tab('gl_shade', shades(perm))
    tab('gl_mirror', MIRROR)
    tab3('glr', [where[0][q] for q in MIRROR])
    tab3('glp', [where[1][q] for q in MIRROR])
    tab3('gli', [LISTS + p * LIST for p in range(len(PLACES))])
    assert biggest <= 0x1f00 and max(len(d[1]) for d in packed.values()) < 0x1f00
    asm.append('GL_N = %d\nGL_PLACES = %d\nGL_RAYS = %d' % (N, len(PLACES), -(-biggest // 256)))
    print('glide: %d places, up to %d squares, rays up to %d bytes, %d things' % (len(PLACES), squares, biggest, things // 11))
    return bytes(out)

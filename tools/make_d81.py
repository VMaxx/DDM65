"""Puts DarkDelve MEGA65 on a disk image (D81, 800K).

  make_d81.py IMAGE [KEYS]    KEYS: the key script of a test build

The disk has one real program, AUTOBOOT.C65, which the MEGA65 starts by itself. The
rest is one packed stream, sector after sector without a file system, for the game's own loader
(src\\boot.asm has the format). So that nothing overwrites it, those tracks belong to
two partitions in the directory: DDDATA1 and DDDATA2.
"""
import os
import re
import subprocess
import sys

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))
GEN, BUILD = os.path.join(ROOT, 'gen'), os.path.join(ROOT, 'build')
TASS = os.environ.get('TASS64', '64tass.exe')
PROG = os.environ.get('DD_PROG', 'ddm65')       # the name of the assembled program in build\
SEC = 512
SAVE_SEC, UNLOCK_SEC = 1580, 1579               # the last track: as in src\m65.inc
DIR, NEXT = 780, 820                            # physical track 39: the directory, then AUTOBOOT.C65
ATTIC, SAMPLES, GLIDE = 0x8000000, 0x8100000, 0x8280000


def pack(d, search=True):
    """LZ: see src\\boot.asm"""
    out, lit, last, k, n = bytearray(), bytearray(), {}, 0, len(d)

    def flush():
        for q in range(0, len(lit), 127):
            out.append(len(lit[q:q + 127]))
            out.extend(lit[q:q + 127])
        lit.clear()

    def longest(k):
        best, at = 0, 0
        for p in reversed(last.get(d[k:k + 4], ())):
            if k - p > 65535:
                break
            m = 4
            while m < 130 and k + m < n and d[p + m] == d[k + m]:
                m += 1
            if m > best:
                best, at = m, p
                if m == 130:
                    break
        return best, at

    def note(k):
        c = last.setdefault(d[k:k + 4], [])
        c.append(k)
        if len(c) > 12:
            del c[0]
    if not search:
        lit.extend(d)
        k = n
    while k < n:
        m, p = longest(k)
        note(k)
        if m >= 4 and m < 130 and k + 1 < n and longest(k + 1)[0] > m + 1:
            m = 0
        if m < 4:
            lit.append(d[k])
            k += 1
            continue
        flush()
        out += bytes([0x80 + m - 3, k - p & 255, k - p >> 8])
        for q in range(k + 1, min(k + m, n - 3), 1 if m < 40 else 7):
            note(q)
        k += m
    flush()
    out.append(0)
    return bytes(out)


def unpack(s):
    out, k = bytearray(), 0
    while s[k]:
        c = s[k]
        if c < 128:
            out += s[k + 1:k + 1 + c]
            k += 1 + c
        else:
            o = s[k + 1] | s[k + 2] << 8
            for _ in range(c - 125):
                out.append(out[-o])
            k += 3
    return bytes(out)


def packed(name, d, search=True):
    """from build\\NAME.lz if that is newer than gen\\NAME"""
    src, lz = os.path.join(GEN, name), os.path.join(BUILD, name + '.lz')
    if os.path.exists(lz) and os.path.getmtime(lz) >= max(os.path.getmtime(src), os.path.getmtime(os.path.abspath(__file__))):
        return open(lz, 'rb').read()
    s = pack(d, search)
    assert unpack(s) == d, name
    open(lz, 'wb').write(s)
    return s


def main():
    labels = dict((n, int(a, 16)) for a, n in re.findall(r'^al ([0-9a-f]+) \.(\w+)$', open(os.path.join(BUILD, PROG + '.lbl')).read(), re.M))

    def gen(name):
        return open(os.path.join(GEN, name), 'rb').read()

    def bytes_of(text, label):
        part = text[text.index('\n' + label) + 1:]
        part = part[:re.search(r'\n[A-Za-z_]', part).start()] if re.search(r'\n[A-Za-z_]', part) else part
        return bytes(int(v, 16) for v in re.findall(r'\$([0-9a-f]{2})', part))
    font = bytes_of(open(os.path.join(GEN, 'font.asm')).read(), 'font_text')
    font = font[:512] + bytes_of(open(os.path.join(GEN, 'glyphs.asm')).read(), 'glyphdata')
    assert len(font) > 512
    game = open(os.path.join(BUILD, PROG + '.prg'), 'rb').read()
    assert game[:2] == b'\x00\x08'
    s = b''

    def part(addr, data):
        nonlocal s
        s += addr.to_bytes(4, 'little') + data
    part(0x4e000, pack(font.ljust(2048, b'\0')))
    part(0x50000, packed('splash.bin', gen('splash.bin')))
    part(0xffd3100, pack(gen('splash.pal')))
    s += b'\0\0\0\xfe'
    part(ATTIC, packed('attic.bin', gen('attic.bin')))
    part(SAMPLES, packed('samples.bin', gen('samples.bin')))
    part(GLIDE, packed('glide.bin', gen('glide.bin')))
    part(0x4c000, pack(gen('chip.bin')))
    if len(sys.argv) > 2:
        part(ATTIC + 0xf0000, pack(open(sys.argv[2], 'rb').read()))
    part(0x800, pack(game[2:]))
    s += b'\0\0\0\xff'
    image = bytearray(1600 * SEC)
    free = [k for k in range(UNLOCK_SEC) if not DIR <= k < NEXT]
    need = -(-len(s) // SEC)
    assert need <= len(free), 'the disk is full: %dK too much' % ((need - len(free)) // 2 + 1)
    s += b'\0' * (-len(s) % SEC)
    for k in range(need):
        image[free[k] * SEC:(free[k] + 1) * SEC] = s[k * SEC:(k + 1) * SEC]
    boot = os.path.join(BUILD, PROG + '_boot.prg')
    subprocess.run([TASS, '-q', '-C', '-B', '-D', 'GAME_START=%d' % labels['start'], '-D', 'DIR_FIRST=%d' % DIR, '-D', 'DIR_NEXT=%d' % NEXT,
                    '-o', boot, os.path.join(ROOT, 'src', 'boot.asm')], check=True)

    # the 1581's directory: 80 tracks of 40 sectors of 256 bytes, tracks from 1
    def at(t, s):
        return ((t - 1) * 40 + s) * 256
    prg = open(boot, 'rb').read()
    chunks = [prg[k:k + 254] for k in range(0, len(prg), 254)]
    assert len(chunks) <= 40
    for k, c in enumerate(chunks):
        last = k == len(chunks) - 1
        o = at(41, k)
        image[o:o + 2] = bytes([0, len(c) + 1]) if last else bytes([41, k + 1])
        image[o + 2:o + 2 + len(c)] = c

    def name(n):
        return n.encode('ascii').ljust(16, b'\xa0')
    o = at(40, 0)
    image[o:o + 4] = bytes([40, 3, 0x44, 0])
    image[o + 4:o + 29] = name('DARKDELVE MEGA65') + b'\xa0\xa0DD\xa03D\xa0\xa0'
    left = {t: set(range(40)) for t in range(1, 81)}
    for t in range(1, 81):
        if t < 40 or t > 41:
            left[t] = set()
    left[40] -= {0, 1, 2, 3}
    left[41] -= set(range(len(chunks)))
    for side, first in ((1, 1), (2, 41)):
        o = at(40, side)
        image[o:o + 7] = bytes([40, 2] if side == 1 else [0, 255]) + b'D\xbbDD\xc0'
        for k in range(40):
            f = left[first + k]
            image[o + 16 + k * 6:o + 22 + k * 6] = bytes([len(f)]) + sum(1 << s for s in f).to_bytes(5, 'little')
    o = at(40, 3)
    image[o:o + 2] = b'\0\xff'
    for k, (kind, t, n, size) in enumerate(((0x82, 41, 'AUTOBOOT.C65', len(chunks)),
                                            (0x85, 1, 'DDDATA1', 39 * 40), (0x85, 42, 'DDDATA2', 39 * 40))):
        image[o + k * 32 + 2:o + k * 32 + 21] = bytes([kind, t, 0]) + name(n)
        image[o + k * 32 + 30:o + k * 32 + 32] = size.to_bytes(2, 'little')
    open(sys.argv[1], 'wb').write(image)
    print('%s: %dK used of 800K, loader %d bytes, game $0800-$%04x, buffers and state to $%04x, %d bytes free'
          % (os.path.basename(sys.argv[1]), (need + 61) // 2, len(prg), labels['low_end'], labels['state_end'], 0x9f00 - labels['state_end']))


if __name__ == '__main__':
    main()

"""Reads a MIDI file, for build_music.py."""
import struct


def read(path):
    """-> [(seconds, order, kind, channel, a, b)]: note-ons, note-offs, controllers"""
    d = open(path, 'rb').read()
    n, div = struct.unpack('>HH', d[10:14])
    p, ev = 8 + struct.unpack('>I', d[4:8])[0], []

    def var(q):
        v = 0
        while True:
            v = v << 7 | d[q] & 127
            q += 1
            if d[q - 1] < 128:
                return v, q
    for _ in range(n):
        q = p + 8
        p = end = q + struct.unpack('>I', d[p + 4:p + 8])[0]
        t = st = 0
        while q < end:
            dt, q = var(q)
            t += dt
            if d[q] & 128:
                st = d[q]
                q += 1
            if st == 0xff:
                kind = d[q]
                ln, q = var(q + 1)
                if kind == 0x51:
                    ev.append((t, 0, 'tempo', 0, int.from_bytes(d[q:q + 3], 'big'), 0))
                q += ln
            elif st >= 0xf0:
                ln, q = var(q)
                q += ln
            elif st >> 4 in (12, 13):
                q += 1
            else:
                a, b, k, c = d[q], d[q + 1], st >> 4, st & 15
                q += 2
                if k == 9 and b:
                    ev.append((t, 3, 'on', c, a, b))
                elif k in (8, 9):
                    ev.append((t, 1, 'off', c, a, 0))
                elif k == 11 and a in (7, 10):
                    ev.append((t, 2, 'cc', c, a, b))
    ev.sort(key=lambda e: e[:2])
    out, last, sec, us = [], 0, 0.0, 500000
    for t, o, kind, c, a, b in ev:
        sec += (t - last) * us / 1e6 / div
        last = t
        if kind == 'tempo':
            us = a
        else:
            out.append((sec, o, kind, c, a, b))
    return out

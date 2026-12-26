"""Arranges the three songs for the MEGA65's four SIDs: 12 voices.

  music\\marche_funebre.mid -> gen\\song0.bin   game over (Chopin)
  music\\opening_02.mid     -> gen\\song1.bin   victory   (Fantasy Musica)
  music\\opening_03.mid     -> gen\\song2.bin   title     (Fantasy Musica)

Every MIDI channel has its own instrument and voices (SONGS below), so all the parts
play. Voices 0-5 are on one side (SIDs $d400 and $d420), 6-11 on the other ($d440, $d460).
The player is src\\music.asm. Song format:

  0      1: starts again at the end
  1-60   5 bytes for each voice: waveform, attack/decay, sustain/release, pulse width (12 bits)
  61-    events:
         $00+v n     note n (0 = C-0)       $10+v     note off
         $20+v sr    sustain/release        $80+n     wait n ticks (1/50 s)     $ff  end
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from midi_read import read                                                          # noqa: E402

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))
FPS, VOICES = 50, 12
NOISE, PULSE, SAW, TRI = 0x80, 0x40, 0x20, 0x10
# waveform, attack/decay, release, pulse width, transpose, loudest sustain level
INST = {
    'strings': (SAW, 0x5a, 7, 0, 0, 9), 'choir': (TRI, 0x6a, 8, 0, 0, 15), 'horn': (PULSE, 0x3a, 6, 0x700, 0, 12),
    'piano': (PULSE, 0x09, 6, 0x300, 0, 0), 'pluck': (SAW, 0x08, 6, 0, 0, 0), 'harp': (TRI, 0x0a, 8, 0, 0, 0),
    'reed': (PULSE, 0x28, 5, 0x480, 0, 9), 'flute': (TRI, 0x38, 6, 0, 0, 14), 'bass': (TRI, 0x1a, 6, 0, 0, 15),
    'timpani': (TRI, 0x09, 8, 0, 0, 0), 'drums': (NOISE, 0x06, 6, 0, 0, 0),
}
LEFT, RIGHT = range(0, 6), range(6, 12)
# channel: [(instrument, voices, side: L, R or W for both by turns)]
SONGS = [
    ('song0.bin', 'marche_funebre.mid', False, {
        0: [('horn', 2, 'L'), ('strings', 2, 'R')], 1: [('horn', 1, 'R'), ('strings', 1, 'L')],
        2: [('bass', 2, 'L'), ('bass', 2, 'R')]}),
    ('song1.bin', 'opening_02.mid', False, {
        0: [('strings', 2, 'W')], 9: [('drums', 1, 'L')], 2: [('choir', 3, 'W')], 4: [('pluck', 1, 'L')],
        6: [('pluck', 1, 'R')], 8: [('reed', 1, 'L')], 11: [('reed', 2, 'R')], 13: [('flute', 1, 'L')]}),
    ('song2.bin', 'opening_03.mid', True, {
        0: [('choir', 2, 'W')], 2: [('piano', 3, 'W')], 4: [('strings', 2, 'R')], 6: [('bass', 1, 'L')],
        8: [('timpani', 1, 'R')], 11: [('strings', 2, 'L')], 13: [('harp', 1, 'W')]}),
]


def arrange(events, conf, loop):
    free = {'L': list(LEFT), 'R': list(RIGHT)}
    head, parts, turn = [bytes(5)] * VOICES, {}, 0
    for ch, insts in conf.items():
        for inst, count, side in insts:
            slots = []
            for _ in range(count):
                s = side
                if s == 'W':
                    s = 'LR'[turn % 2]
                    turn += 1
                if not free[s]:
                    s = 'R' if s == 'L' else 'L'
                v = free[s].pop(0)
                wave, ad, rel, pw, _, top = INST[inst]
                head[v] = bytes([wave, ad, top << 4 | rel, pw & 255, pw >> 8])
                slots.append(dict(v=v, note=None, t=-1))
            parts.setdefault(ch, []).append((inst, slots))
    vol, sr, out, t0, stolen, frame = {c: 100 for c in range(16)}, {}, [], None, 0, 0
    for sec, _, kind, ch, a, b in events:
        if kind == 'cc':
            if a == 7:
                vol[ch] = b
            continue
        if t0 is None:
            if kind != 'on':
                continue
            t0 = sec
        frame = round((sec - t0) * FPS)
        for inst, slots in parts.get(ch, []):
            if kind == 'off':
                held = [s for s in slots if s['note'] == a]
                if held:
                    s = min(held, key=lambda s: s['t'])
                    s['note'], s['t'] = None, frame
                    out.append((frame, bytes([0x10 + s['v']])))
                continue
            if any(s['note'] == a and s['t'] == frame for s in slots):
                continue
            idle = [s for s in slots if s['note'] is None]
            stolen += not idle
            s = min(idle or slots, key=lambda s: s['t'])
            s.update(note=a, t=frame)
            v, (_, _, rel, _, up, top) = s['v'], INST[inst]
            if top:                                         # louder and softer: the sustain level
                n = max(1, round(top * (b / 127 * vol[ch] / 127) ** .7)) << 4 | rel
                if sr.get(v) != n:
                    sr[v] = n
                    out.append((frame, bytes([0x20 + v, n])))
            n = a + up - 12
            while n < 0:
                n += 12
            out.append((frame, bytes([v, min(n, 95)])))
    data, now = bytearray([1 if loop else 0]) + b''.join(head), 0
    for f, b in out + [(frame + (30 if loop else 120), b'')]:
        while f > now:
            n = min(126, f - now)
            data.append(0x80 + n)
            now += n
        data += b
    data.append(0xff)
    return bytes(data), frame / FPS, VOICES - len(free['L']) - len(free['R']), stolen


def main():
    for out, mid, loop, conf in SONGS:
        d, secs, n, stolen = arrange(read(os.path.join(ROOT, 'music', mid)), conf, loop)
        open(os.path.join(ROOT, 'gen', out), 'wb').write(d)
        print('%-20s %5d bytes, %.0f s, %d voices, %d notes cut short' % (mid, len(d), secs, n, stolen))


if __name__ == '__main__':
    main()

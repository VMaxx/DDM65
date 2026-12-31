"""Plays keys in the emulator and saves pictures: build\\test\\00.png, ... and sheet.png.

  test.py [options] 'SPACE wait:50 SPACE wait:50 SPACE W W snap go:2,20,2,E snap'
      --prog NAME      a program that tools\\asm.sh made (ddm65)     --out DIR   (build\\test)
      --wait N         n/50 s before each key (25)                  --timeout S  (12)
      --emulator PATH  --opts '...'  more options for it

Words: a character, SPACE RETURN DEL F1 F3 F5 F7, wait:n (n/50 s, at most 250), snap (a picture),
go:LEVEL,X,Y,N|E|S|W[,TORCH 0-255], die, win,
hold:n (every step and turn stays at picture n, 1-11, of the way; 0: as always). The first SPACE leaves the splash picture, the
second the credits, the third starts a game.

The emulator saves its picture when the program ends it, so every snap is a run of its own, with the
keys up to there; they run without a window, at full speed, a few at a time. Each has its own disk.
"""
import argparse
import os
import re
import subprocess
import sys
import threading
import time
from concurrent.futures import ThreadPoolExecutor

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from artfile import read_png, write_png                                             # noqa: E402

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))
NAMES = {'SPACE': 0x20, 'RETURN': 13, 'DEL': 0x14, 'F1': 0x85, 'F3': 0x86, 'F5': 0x87, 'F7': 0x88}

START = threading.Lock()


def script(words, wait):
    b = bytearray()
    for w in words:
        m = re.match(r'go:(\d+),(\d+),(\d+),([NESW])(?:,(\d+))?$', w)
        if m:
            b += bytes([1, 0xf2, 0, int(m[1]) - 1, 0, int(m[2]), 0, int(m[3]), 0, 'NESW'.index(m[4]), 0, int(m[5] or 255), 45, 0])
        elif w.startswith('wait:'):
            b += bytes([int(w[5:]), 0])
        elif w.startswith('hold:'):
            b += bytes([1, 0xf3 + int(w[5:])])
        elif w in ('die', 'win'):
            b += bytes([1, 0xf0 + (w == 'win')])
        else:
            b += bytes([wait, NAMES[w] if w in NAMES else ord(w.upper())])
    return b + bytes([wait, 0xff])


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('keys')
    ap.add_argument('--prog', default='ddm65')
    ap.add_argument('--out', default=os.path.join(ROOT, 'build', 'test'))
    ap.add_argument('--wait', type=int, default=25)
    ap.add_argument('--timeout', type=float, default=12)
    ap.add_argument('--emulator', default='xmega65.exe')
    ap.add_argument('--opts', default='')
    a = ap.parse_args()
    os.makedirs(a.out, exist_ok=True)
    runs, words = [], []
    for w in a.keys.split() + ([] if a.keys.split()[-1] == 'snap' else ['snap']):
        if w == 'snap':
            runs.append(script(words, a.wait))
        else:
            words.append(w)

    def run(k):
        p = os.path.join(a.out, '%02d' % k)
        if os.path.exists(p + '.png'):
            os.remove(p + '.png')               # (last time's)
        open(p + '.key', 'wb').write(runs[k])
        subprocess.run([sys.executable, os.path.join(ROOT, 'tools', 'make_d81.py'), p + '.d81', p + '.key'], check=True,
                       env=dict(os.environ, DD_PROG=a.prog), stdout=subprocess.DEVNULL)
        with open(p + '.log', 'w') as log:
            with START:                         # (two that start at the same moment can hang)
                time.sleep(.5)
            q = subprocess.Popen([a.emulator, '-besure', '-testing', '-headless', '-sleepless', '-nosound', '-8', p + '.d81', '-autoload',
                                  '-screenshot', p + '.png'] + a.opts.split(), stdout=log, stderr=log)
            try:
                return q.wait(a.timeout)
            except subprocess.TimeoutExpired:
                q.kill()
                return 'timed out'
    with ThreadPoolExecutor(max(1, min(6, (os.cpu_count() or 2) // 2))) as ex:
        res = list(ex.map(run, range(len(runs))))
    bad = [(k, r) for k, r in enumerate(res) if r != 66]                    # (66: what the program ends it with)
    names = [os.path.join(a.out, '%02d.png' % k) for k in range(len(runs))]
    pics = [np.array(read_png(f)[2], np.uint8)[..., :3] for f in names if os.path.exists(f)]
    if pics:
        pics = [p[::2, ::2] if p.shape[1] > 500 else p for p in pics]
        n = min(3, len(pics))
        pics += [np.zeros_like(pics[0])] * (-len(pics) % n)
        write_png(os.path.join(a.out, 'sheet.png'), np.concatenate([np.concatenate(pics[k:k + n], 1) for k in range(0, len(pics), n)], 0))
    print('%d pictures in %s%s' % (len(runs) - len(bad), a.out, ''.join('\nrun %d: %s' % b for b in bad)))
    return bool(bad)


if __name__ == '__main__':
    sys.exit(main())

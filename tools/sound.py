"""Records what the emulator plays: sound.py KEYS SECONDS OUT.wav [PROG]   (key words as in test.py; runs at normal
speed, its window off the screen). Prints the loudness of each second, left and right."""
import os
import subprocess
import sys
import wave

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from test import ROOT, script                                                       # noqa: E402

keys, secs, out = sys.argv[1], float(sys.argv[2]), os.path.abspath(sys.argv[3])
prog = sys.argv[4] if len(sys.argv) > 4 else 'ddm65'
base = os.path.splitext(out)[0]
open(base + '.key', 'wb').write(script(keys.split(), 25))
subprocess.run([sys.executable, os.path.join(ROOT, 'tools', 'make_d81.py'), base + '.d81', base + '.key'], check=True, env=dict(os.environ, DD_PROG=prog))
raw = base + '.raw'
p = subprocess.Popen([os.environ.get('XMEGA65', 'xmega65.exe'), '-besure', '-testing', '-gui', 'none', '-winpos', '3000,2000', '-8', base + '.d81', '-autoload'], stdout=open(base + '.log', 'w'),
                     stderr=subprocess.STDOUT, env=dict(os.environ, SDL_AUDIODRIVER='disk', SDL_DISKAUDIOFILE=raw))
try:
    print('ended:', p.wait(secs))
except subprocess.TimeoutExpired:
    p.kill()
a = np.fromfile(raw, '<i2')
a = a[:len(a) // 2 * 2].reshape(-1, 2)
with wave.open(out, 'wb') as w:
    w.setnchannels(2), w.setsampwidth(2), w.setframerate(44100)
    w.writeframes(a.tobytes())
b = a.astype(float)
for s in range(len(a) // 44100 + 1):
    c = b[s * 44100:(s + 1) * 44100]
    if len(c):
        print('%2d s: rms %5d %5d  peak %5d %5d' % ((s,) + tuple(np.sqrt((c ** 2).mean(0)).astype(int)) + tuple(abs(c).max(0).astype(int))))

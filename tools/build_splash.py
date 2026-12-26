"""splash.jpg -> the MEGA65's 320x200 picture in 252 of 16 million colours.

Writes gen\\splash.bin (40 x 25 characters of 64 bytes, row by row), gen\\splash.pal (palette
registers) and gen\\splash_preview.png. Colour 1 is white, for the line of text that the loader
and the game write over it. Does nothing if they are newer than the picture and this file.
"""
import os
import struct
import subprocess
import sys
import tempfile

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))
GEN = os.path.join(ROOT, 'gen')
SRC = os.path.join(ROOT, 'splash.jpg')
OUTS = [os.path.join(GEN, n) for n in ('splash.bin', 'splash.pal', 'splash_preview.png')]
W, H = 320, 200
if all(os.path.exists(p) and os.path.getmtime(p) > max(os.path.getmtime(q) for q in (SRC, os.path.abspath(__file__))) for p in OUTS):
    print('splash: up to date')
    sys.exit()

import numpy as np  # noqa: E402
sys.path.insert(0, os.path.join(ROOT, 'tools'))
from artfile import write_png  # noqa: E402

BOX = (40, 40, 1112, 826)                       # inside the picture's frame (of 1152 x 864)
tmp = os.path.join(tempfile.gettempdir(), 'ddm65_splash_%d.bmp' % os.getpid())
ps = ("Add-Type -AssemblyName System.Drawing; $b=[Drawing.Bitmap]::new('%s'); "
      "$c=[Drawing.Bitmap]::new(%d,%d,[Drawing.Imaging.PixelFormat]::Format24bppRgb); "
      "$g=[Drawing.Graphics]::FromImage($c); $g.InterpolationMode='HighQualityBicubic'; "
      "$g.PixelOffsetMode='HighQuality'; $sx=$b.Width/1152; $sy=$b.Height/864; "
      "$g.DrawImage($b,[Drawing.Rectangle]::new(0,0,%d,%d),[single](%d*$sx),[single](%d*$sy),"
      "[single](%d*$sx),[single](%d*$sy),[Drawing.GraphicsUnit]::Pixel); "
      "$c.Save('%s',[Drawing.Imaging.ImageFormat]::Bmp)"
      % (SRC, W, H, W, H, BOX[0], BOX[1], BOX[2] - BOX[0], BOX[3] - BOX[1], tmp))
subprocess.run(['powershell', '-NoProfile', '-Command', ps], check=True)
d = open(tmp, 'rb').read()
os.remove(tmp)
off = struct.unpack_from('<I', d, 10)[0]
img = np.frombuffer(d, np.uint8, W * 3 * H, off).reshape(H, W, 3)[::-1, :, ::-1].astype(np.float64)
ty0, ty1 = [round((y - BOX[1]) * H / (BOX[3] - BOX[1])) for y in (269, 305)]
img[ty0:ty1, 60:260] = 0                        # its own "LOADING... PLEASE WAIT"
img[2:64] = img[:62].copy()                     # the title, a little lower
img[64:72] = 0                                  # row 8 is for our own line of text

px, wt = img.reshape(-1, 3), np.array([0.8, 1.2, 0.6])
rng = np.random.default_rng(1)
cent = np.unique(np.round(px / 8), axis=0)
cent = cent[rng.permutation(len(cent))][:250] * 8
sample = px[rng.permutation(len(px))[:20000]]
for _ in range(14):
    near = ((sample[:, None] * wt - cent[None] * wt) ** 2).sum(-1).argmin(1)
    n = np.bincount(near, minlength=len(cent))
    s = np.stack([np.bincount(near, sample[:, k], len(cent)) for k in range(3)], 1)
    cent = np.where(n[:, None] > 0, s / np.maximum(n, 1)[:, None], cent)
rgb = np.clip(np.rint(np.concatenate([[[0, 0, 0], [225, 240, 255]], cent])), 0, 255)
work, idx, prgb = img.copy(), np.zeros((H, W), np.uint8), rgb * wt
for y in range(H):                              # Floyd-Steinberg
    row = work[y]
    for x in range(W):
        k = ((prgb - row[x] * wt) ** 2).sum(1).argmin()
        idx[y, x] = k
        e = (row[x] - rgb[k]) * 0.7 / 16
        if x + 1 < W:
            row[x + 1] += e * 7
        if y + 1 < H:
            if x:
                work[y + 1, x - 1] += e * 3
            work[y + 1, x] += e * 5
            if x + 1 < W:
                work[y + 1, x + 1] += e
open(OUTS[0], 'wb').write(b''.join(idx[y:y + 8, x:x + 8].tobytes() for y in range(0, H, 8) for x in range(0, W, 8)))
full = np.zeros((256, 3), int)
full[:len(rgb)] = rgb
open(OUTS[1], 'wb').write(bytes((v & 15) << 4 | v >> 4 for v in full.T.ravel().tolist()))
write_png(OUTS[2], full[idx].astype(np.uint8).repeat(2, 0).repeat(2, 1))
print('splash: %d colours' % len(rgb))

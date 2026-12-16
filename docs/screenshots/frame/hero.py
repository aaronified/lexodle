"""Three framed phones side by side: python hero.py <screens-dir> <out.png>"""
import sys, pathlib
from PIL import Image

BG = (0x14, 0x15, 0x0F)
d = pathlib.Path(sys.argv[1])
names = ['quartet', 'game', 'today']
ims = [Image.open(d / f'{n}.png').convert('RGB') for n in names]
h = max(i.height for i in ims)
gap, pad = 40, 60
w = sum(i.width for i in ims) + gap * 2 + pad * 2
out = Image.new('RGB', (w, h + pad * 2), BG)
x = pad
for i in ims:
    out.paste(i, (x, pad))
    x += i.width + gap
out.save(sys.argv[2], optimize=True)

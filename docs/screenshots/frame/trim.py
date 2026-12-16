"""Trims the framed captures to the phone and shrinks them: python trim.py <in-dir> <out-dir>"""
import sys, pathlib
from PIL import Image, ImageChops

BG = (0x14, 0x15, 0x0F)
src, dst = pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2])
dst.mkdir(parents=True, exist_ok=True)
for f in sorted(src.glob('*.png')):
    im = Image.open(f).convert('RGB')
    box = ImageChops.difference(im, Image.new('RGB', im.size, BG)).point(lambda v: 255 if v > 12 else 0).getbbox()
    im = im.crop(box)
    im.thumbnail((560, 1200), Image.LANCZOS)
    im.save(dst / f.name, optimize=True)

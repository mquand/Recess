#!/usr/bin/env python3
"""Generate Recess.app icon — macOS Big Sur style: full-bleed gradient squircle
(system applies the mask) + white coffee cup glyph. Also emits a Windows .ico
with transparent corners."""
import math
from PIL import Image, ImageDraw

S = 1024
img = Image.new("RGBA", (S, S), (0, 0, 0, 0))
d = ImageDraw.Draw(img)

# --- diagonal gradient: soft blue -> indigo (fresh, healthy vibe) ---
c1 = (100, 210, 255)   # #64D2FF
c2 = (94, 92, 230)     # #5E5CE6
for y in range(S):
    for x in range(0, S, 4):  # step 4px then stretch — fast enough
        t = (x / S + y / S) / 2
        r = int(c1[0] + (c2[0] - c1[0]) * t)
        g = int(c1[1] + (c2[1] - c1[1]) * t)
        b = int(c1[2] + (c2[2] - c1[2]) * t)
        d.rectangle([x, y, x + 4, y + 1], fill=(r, g, b, 255))
img = img.resize((S, S), Image.BILINEAR)
d = ImageDraw.Draw(img)

W = (255, 255, 255, 255)

# --- glyph: coffee cup with steam, centered ~ (512, 540) ---
# saucer
d.rounded_rectangle([330, 790, 694, 836], radius=23, fill=W)
# cup body
d.rounded_rectangle([356, 520, 640, 800], radius=56, fill=W)
# cup opening (subtle inner rect to suggest hollow top)
d.rounded_rectangle([356, 520, 640, 590], radius=35, fill=(255, 255, 255, 90))
# handle: arc ring on the right
handle_bbox = [636, 580, 812, 760]
d.arc(handle_bbox, start=-78, end=78, fill=W, width=58)
# steam: two slim vertical strokes, slightly tilted
steam = Image.new("RGBA", (S, S), (0, 0, 0, 0))
sd = ImageDraw.Draw(steam)
sd.rounded_rectangle([415, 330, 455, 500], radius=20, fill=W)
sd.rounded_rectangle([565, 330, 605, 500], radius=20, fill=W)
steam = steam.rotate(-8, resample=Image.BICUBIC, center=(512, 415))
img.alpha_composite(steam)

img.save("/tmp/recess_icon_1024.png")

# --- Windows .ico: same squircle on transparent bg ---
R = 230  # corner radius ~22%
sq = Image.new("RGBA", (S, S), (0, 0, 0, 0))
sqd = ImageDraw.Draw(sq)
# squircle mask
mask = Image.new("L", (S, S), 0)
ImageDraw.Draw(mask).rounded_rectangle([0, 0, S - 1, S - 1], radius=R, fill=255)
# gradient into squircle
sq.paste(img, (0, 0), mask)
sq.save("/tmp/recess_icon_win.png")
sizes = [(16, 16), (24, 24), (32, 32), (48, 48), (64, 64), (128, 128), (256, 256)]
sq.save("/tmp/Recess.ico", format="ICO", sizes=sizes)
print("done")

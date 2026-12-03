#!/usr/bin/env python3
"""Generate the Recess app icon.

Draws a Big Sur style squircle (aqua -> indigo gradient) with a white coffee
cup + leaf glyph, then writes:
  - Recess.icns                     (macOS, via iconutil)
  - ../../windows/RecessWin/Recess.ico
  - icon-1024.png                   (preview / source)

Usage: python3 macos/Resources/gen_icon.py
Requires Pillow (pip install pillow); iconutil is part of macOS.
"""
from pathlib import Path
import subprocess
import tempfile

from PIL import Image, ImageDraw

HERE = Path(__file__).resolve().parent
WIN_ICO = HERE.parents[1] / "windows" / "RecessWin" / "Recess.ico"

S = 1024        # output size
SS = 4          # supersampling factor for smooth edges
N = S * SS


def box(x0, y0, x1, y1):
    return [x0 * SS, y0 * SS, x1 * SS, y1 * SS]


# --- background: diagonal aqua -> indigo gradient ---
c1, c2 = (61, 218, 215), (94, 92, 230)      # #3DDAD7 -> #5E5CE6
grad = Image.new("RGB", (256, 256))
px = grad.load()
for y in range(256):
    for x in range(256):
        t = (x + y) / 510.0
        px[x, y] = tuple(round(a + (b - a) * t) for a, b in zip(c1, c2))
bg = grad.resize((N, N), Image.BICUBIC).convert("RGBA")

# --- squircle mask (Apple icon corner radius ~22.37%) ---
mask = Image.new("L", (N, N), 0)
ImageDraw.Draw(mask).rounded_rectangle(
    [0, 0, N - 1, N - 1], radius=int(0.2237 * N), fill=255)
icon = Image.new("RGBA", (N, N), (0, 0, 0, 0))
icon.paste(bg, (0, 0), mask)

W = (255, 255, 255, 255)
d = ImageDraw.Draw(icon)


def quad(p0, p1, p2, steps=80):
    pts = []
    for i in range(steps + 1):
        t = i / steps
        x = (1 - t) ** 2 * p0[0] + 2 * (1 - t) * t * p1[0] + t * t * p2[0]
        y = (1 - t) ** 2 * p0[1] + 2 * (1 - t) * t * p1[1] + t * t * p2[1]
        pts.append((x * SS, y * SS))
    return pts


# saucer
d.rounded_rectangle(box(300, 792, 724, 846), radius=27 * SS, fill=W)
# handle: full ring, the cup body drawn after hides its left half
d.ellipse(box(620, 548, 800, 742), outline=W, width=52 * SS)
# cup body
d.rounded_rectangle(box(352, 492, 648, 792), radius=62 * SS, fill=W)

# leaf rising like steam: two quadratic curves meeting at pointed tips
leaf_pts = quad((512, 232), (706, 336), (512, 472)) + quad((512, 472), (318, 336), (512, 232))
leaf = Image.new("L", (N, N), 0)
ImageDraw.Draw(leaf).polygon(leaf_pts, fill=255)
leaf = leaf.rotate(-16, resample=Image.BICUBIC, center=(512 * SS, 352 * SS))
icon.paste(W, (0, 0), leaf)

# --- export ---
icon1024 = icon.resize((S, S), Image.LANCZOS)
icon1024.save(HERE / "icon-1024.png")

with tempfile.TemporaryDirectory() as tmp:
    iconset = Path(tmp) / "Recess.iconset"
    iconset.mkdir()
    for size in (16, 32, 128, 256, 512):
        icon1024.resize((size, size), Image.LANCZOS).save(
            iconset / f"icon_{size}x{size}.png")
        icon1024.resize((size * 2, size * 2), Image.LANCZOS).save(
            iconset / f"icon_{size}x{size}@2x.png")
    subprocess.run(
        ["iconutil", "-c", "icns", str(iconset), "-o", str(HERE / "Recess.icns")],
        check=True)

WIN_ICO.parent.mkdir(parents=True, exist_ok=True)
icon1024.save(
    WIN_ICO, format="ICO",
    sizes=[(16, 16), (24, 24), (32, 32), (48, 48), (64, 64), (128, 128), (256, 256)])

print(f"wrote {HERE / 'Recess.icns'}")
print(f"wrote {WIN_ICO}")

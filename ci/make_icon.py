#!/usr/bin/env python3
"""BetaDrop app icon: dark glass background, glowing droplet (cyan -> violet)."""
import math
from PIL import Image, ImageDraw, ImageFilter

S = 1024
img = Image.new("RGB", (S, S), (3, 4, 12))
px = img.load()
# vertical gradient: deep navy top -> indigo bottom
top = (4, 6, 20)
bot = (16, 14, 46)
for y in range(S):
    t = y / (S - 1)
    row = tuple(int(top[i] + (bot[i] - top[i]) * t) for i in range(3))
    for x in range(0, S, 8):
        for dx in range(8):
            px[x + dx, y] = row
img = img.resize((S, S))

# soft radial glow behind droplet
glow = Image.new("L", (S, S), 0)
gd = ImageDraw.Draw(glow)
gd.ellipse([S * 0.18, S * 0.10, S * 0.82, S * 0.78], fill=110)
glow = glow.filter(ImageFilter.GaussianBlur(120))
glow_img = Image.new("RGB", (S, S), (30, 90, 200))
img = Image.composite(glow_img, img, glow.point(lambda v: int(v * 0.55)))

def droplet_points(cx, top_y, r):
    """Teardrop: circle bottom + pointed top."""
    pts = []
    # circle part (from angle 35deg .. 505deg going the long way under)
    for a in range(0, 361, 3):
        rad = math.radians(a)
        # shape: radius modulated so the top pinches to a point
        x = cx + r * math.sin(rad)
        y = top_y + r + r * math.cos(rad) * 0.92
        pts.append((x, y))
    return pts

# droplet mask via two shapes: circle + triangle-ish tip, smoothed
mask = Image.new("L", (S * 2, S * 2), 0)
md = ImageDraw.Draw(mask)
cx, cy, r = S, S * 1.06, S * 0.56
md.ellipse([cx - r, cy - r, cx + r, cy + r], fill=255)
md.polygon([(cx - r * 0.62, cy - r * 0.42), (cx + r * 0.62, cy - r * 0.42), (cx, cy - r * 1.72)], fill=255)
mask = mask.resize((S, S), Image.LANCZOS).filter(ImageFilter.GaussianBlur(6))

# droplet gradient fill: cyan top -> violet bottom
grad = Image.new("RGB", (S, S))
gp = grad.load()
c_top = (64, 224, 255)
c_bot = (150, 84, 255)
for y in range(S):
    t = y / (S - 1)
    row = tuple(int(c_top[i] + (c_bot[i] - c_top[i]) * t) for i in range(3))
    for x in range(S):
        gp[x, y] = row
img = Image.composite(grad, img, mask)

# droplet glow (outer)
outer = mask.filter(ImageFilter.GaussianBlur(28))
img = Image.composite(Image.new("RGB", (S, S), (70, 140, 255)), img, outer.point(lambda v: int(v * 0.35)))

# highlight ellipse inside droplet
hl = Image.new("L", (S, S), 0)
hd = ImageDraw.Draw(hl)
hd.ellipse([S * 0.36, S * 0.30, S * 0.52, S * 0.52], fill=150)
hl = hl.filter(ImageFilter.GaussianBlur(18))
hl = Image.composite(hl, Image.new("L", (S, S), 0), mask)
img = Image.composite(Image.new("RGB", (S, S), (235, 250, 255)), img, hl)

img.save("/home/hatch/workspace/beta-drop/BetaDrop/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png")
print("icon written")

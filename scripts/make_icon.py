"""Generates the app icon: a shutter-speed dial with an orange aperture in the centre."""
import math
import sys
from PIL import Image, ImageDraw, ImageFont

S = 1024
SS = 2  # supersample
N = S * SS
img = Image.new("RGB", (N, N))
d = ImageDraw.Draw(img)

# Background gradient
for y in range(N):
    t = y / N
    c = tuple(int(a + (b - a) * t) for a, b in zip((44, 44, 48), (16, 16, 18)))
    d.line([(0, y), (N, y)], fill=c)

cx = cy = N / 2
R = 0.40 * N

# Knurled outer ring
d.ellipse([cx - R, cy - R, cx + R, cy + R], fill=(150, 150, 155))
for i in range(120):
    a = 2 * math.pi * i / 120
    w = 0.012 * N
    p = [(cx + math.cos(a + da) * r, cy + math.sin(a + da) * r)
         for r, da in ((R, -w / R / 2), (R, w / R / 2), (R * 0.95, w / R / 2), (R * 0.95, -w / R / 2))]
    d.polygon(p, fill=(95, 95, 100))

# Dial face
r2 = R * 0.9
d.ellipse([cx - r2, cy - r2, cx + r2, cy + r2], fill=(30, 30, 33))

# Ticks and numbers
font = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf", int(0.04 * N))
labels = ["A", "4000", "1000", "250", "60", "15", "4", "1", "T"]
for i, lab in enumerate(labels):
    a = math.radians(-90 + (i - 4) * 28)
    r_in, r_out = r2 * 0.84, r2 * 0.95
    d.line([(cx + math.cos(a) * r_in, cy + math.sin(a) * r_in),
            (cx + math.cos(a) * r_out, cy + math.sin(a) * r_out)], fill=(235, 235, 235), width=int(0.008 * N))
    rt = r2 * 0.66
    tx, ty = cx + math.cos(a) * rt, cy + math.sin(a) * rt
    colour = (255, 149, 0) if lab == "A" else (235, 235, 235)
    d.text((tx, ty), lab, font=font, fill=colour, anchor="mm")

# Orange aperture in the centre
ra = r2 * 0.42
d.ellipse([cx - ra, cy - ra, cx + ra, cy + ra], fill=(255, 149, 0))
hexr = ra * 0.55
pts = [(cx + math.cos(math.radians(30 + 60 * k)) * hexr, cy + math.sin(math.radians(30 + 60 * k)) * hexr)
       for k in range(6)]
d.polygon(pts, fill=(24, 24, 26))
for k in range(6):
    a0 = math.radians(30 + 60 * k)
    p0 = (cx + math.cos(a0) * hexr, cy + math.sin(a0) * hexr)
    a1 = a0 + math.radians(40)
    p1 = (cx + math.cos(a1) * ra * 0.97, cy + math.sin(a1) * ra * 0.97)
    d.line([p0, p1], fill=(200, 110, 0), width=int(0.007 * N))

img = img.resize((S, S), Image.LANCZOS)
img.save(sys.argv[1])

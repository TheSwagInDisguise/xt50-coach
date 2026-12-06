"""Generates the app icon in the "spec sheet" style: a sketched shutter-speed dial on an aluminium drafting
grid, with blue-grey construction lines and a signal-orange index mark. Usage: make_icon.py out.png"""
import math
import random
import sys
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

S = 1024
SS = 3  # supersample
N = S * SS
GROUND = (230, 230, 227)
GRID = (214, 214, 209)
INK = (17, 17, 17)
CONS = (142, 153, 166)
SIGNAL = (255, 106, 0)
rng = random.Random(50)

img = Image.new("RGB", (N, N), GROUND)
d = ImageDraw.Draw(img)

# Drafting grid
step = N / 16
for i in range(17):
    w = 3 * SS if i % 4 == 0 else SS
    d.line([(i * step, 0), (i * step, N)], fill=GRID, width=w)
    d.line([(0, i * step), (N, i * step)], fill=GRID, width=w)

cx, cy = N / 2, N * 0.53
R = N * 0.33


def pencil_line(p0, p1, colour=INK, width=7, passes=2, over=0.02):
    (x0, y0), (x1, y1) = p0, p1
    L = math.hypot(x1 - x0, y1 - y0) or 1
    ux, uy = (x1 - x0) / L, (y1 - y0) / L
    for k in range(passes):
        o = over * N * (0.5 + rng.random())
        j = lambda: (rng.random() - 0.5) * 0.004 * N
        a = (x0 - ux * o + j(), y0 - uy * o + j())
        b = (x1 + ux * o + j(), y1 + uy * o + j())
        d.line([a, b], fill=colour, width=int((width if k == 0 else width * 0.55) * SS))


def pencil_circle(c, r, colour=INK, width=7, passes=2):
    for k in range(passes):
        pts = []
        start = rng.random() * 6
        for i in range(0, 122):
            a = start + i / 120 * 2 * math.pi
            rr = r + (rng.random() - 0.5) * 0.006 * N + (k * 0.004 * N)
            pts.append((c[0] + math.cos(a) * rr, c[1] + math.sin(a) * rr))
        d.line(pts, fill=colour, width=int((width if k == 0 else width * 0.55) * SS), joint="curve")


# Construction lines and circle
pencil_line((N * 0.06, cy), (N * 0.94, cy), CONS, 3, passes=1, over=0)
pencil_line((cx, N * 0.08), (cx, N * 0.94), CONS, 3, passes=1, over=0)
pencil_circle((cx, cy), R * 1.18, CONS, 3, passes=1)

# Dial
pencil_circle((cx, cy), R, INK, 12)
pencil_circle((cx, cy), R * 0.80, INK, 7)
for i in range(48):  # knurled edge
    a = 2 * math.pi * i / 48
    pencil_line((cx + math.cos(a) * R * 0.86, cy + math.sin(a) * R * 0.86),
                (cx + math.cos(a) * R * 0.99, cy + math.sin(a) * R * 0.99), INK, 5, passes=1, over=0)

font_path = Path(__file__).resolve().parent.parent / "XT50Coach" / "Fonts" / "JetBrainsMono-Bold.ttf"
font = ImageFont.truetype(str(font_path), int(0.066 * N))
labels = ["A", "4000", "1000", "250", "60", "15", "T"]
for i, lab in enumerate(labels):
    a = math.radians(-90 + (i - 3) * 36)
    rt = R * 0.60
    d.text((cx + math.cos(a) * rt, cy + math.sin(a) * rt), lab, font=font, fill=INK, anchor="mm")

# Signal-orange index mark and highlighted "250"
pencil_line((cx, cy - R * 1.02), (cx, cy - R * 0.80), SIGNAL, 14, passes=1, over=0)
tag = int(0.10 * N)
d.rectangle([N * 0.07, N * 0.07, N * 0.07 + tag * 1.5, N * 0.07 + tag], fill=SIGNAL)
small = ImageFont.truetype(str(font_path), int(0.06 * N))
d.text((N * 0.07 + tag * 0.75, N * 0.07 + tag / 2), "02", font=small, fill=INK, anchor="mm")
pencil_line((N * 0.07 + tag * 1.5, N * 0.07 + tag), (cx - R * 0.42, cy - R * 0.72), SIGNAL, 5, passes=1, over=0)

img = img.resize((S, S), Image.LANCZOS)
img.save(sys.argv[1])
